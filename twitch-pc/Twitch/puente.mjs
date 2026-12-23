// Puente entre Twitch y un juego de Pokémon Essentials (mkxp-z) que se juega en el ordenador, sin la web.
// Usa el mismo twitch.js que la web: las mismas recompensas de puntos del canal, la misma cola y los mismos avisos para OBS.
// Habla con el juego por archivos de su carpeta Twitch/ (ver twitch.rb).
//   node Twitch/puente.mjs .                 conecta Twitch y espera a que se abra el juego
//   node Twitch/puente.mjs . --sin-twitch    solo pruebas: escribe «prueba balls», «prueba horda»...
import {Twitch, CANJES} from './twitch.mjs'
import fs from 'node:fs'
import path from 'node:path'
import os from 'node:os'
import crypto from 'node:crypto'
import readline from 'node:readline'

const WEB = 'https://botpkm.pokeamigos.workers.dev'
const JUEGO = path.resolve(process.argv[2] || '.'), SIN = process.argv.includes('--sin-twitch')
const T = path.join(JUEGO, 'Twitch'), PEDIDOS = path.join(T, 'pedidos.txt'), RESPUESTA = path.join(T, 'respuestas.txt'), EQUIPO = path.join(T, 'equipo.txt'), VIVO = path.join(T, 'vivo.txt')
// La cuenta de Twitch se guarda fuera de la carpeta del juego, para que no se vaya con él si alguien lo copia
const GUARDA = path.join(process.env.APPDATA || os.homedir(), 'BotPKM-Essentials'), CUENTA = path.join(GUARDA, 'cuenta.json'), AJUSTES = path.join(GUARDA, 'ajustes.json')
fs.mkdirSync(GUARDA, {recursive: true}); fs.mkdirSync(T, {recursive: true})
const leerJson = f => { try { return JSON.parse(fs.readFileSync(f, 'utf8')) } catch { return null } }
const hora = () => new Date().toLocaleTimeString('es-ES')
const decir = t => console.log(`[${hora()}] ${t}`)

// ------------------------------------------------------------------ la capa de OBS (la misma de la web: /obs#huella)
const ajustes = leerJson(AJUSTES) || {}
if (!ajustes.llave) { ajustes.llave = crypto.randomBytes(16).toString('hex'); fs.writeFileSync(AJUSTES, JSON.stringify(ajustes)) }
const huella = crypto.createHash('sha256').update(ajustes.llave).digest().subarray(0, 16).toString('hex')
let hilo = null, porMandar = []
function capa(m) {
  const t = JSON.stringify(m)
  if (hilo?.readyState === 1) { hilo.send(t); return }
  porMandar.push(t); if (porMandar.length > 20) porMandar.shift()
  if (hilo?.readyState === 0) return
  const w = hilo = new WebSocket(`${WEB.replace('https', 'wss')}/avisos?llave=${ajustes.llave}`)
  creado = Date.now()
  w.onopen = () => { oido = Date.now(); for (const x of porMandar.splice(0)) w.send(x) }
  w.onmessage = e => { if (e.data === 'pong') oido = Date.now() }
  w.onclose = () => { if (hilo === w) hilo = null }
  w.onerror = () => {}
}
// Un toque cada 20 s: si la conexión se ha muerto sin avisar (pasa tras un rato o un corte de internet), se abre otra
// y se vuelve a mandar el equipo
// Tampoco vale quedarse "conectando" para siempre (pasa si internet falla justo al abrirla): a los 20 s se abre otra
let oido = 0, creado = 0
function tirar() { const w = hilo; hilo = null; try { w.close() } catch {} equipoVisto = 0 }
setInterval(() => {
  if (!hilo) return
  if (hilo.readyState === 0) { if (Date.now() - creado > 20000) tirar(); return }
  if (hilo.readyState !== 1) { hilo = null; equipoVisto = 0; return }
  if (Date.now() - oido > 50000) { tirar(); return }
  try { hilo.send('ping') } catch {}
}, 20000)
// El "pong" lo contesta Cloudflare aunque la conexión ya no reparta nada (pasó en directo): por si acaso,
// el equipo se vuelve a mandar cada 30 s y la conexión se renueva cada 10 min
setInterval(() => { equipoVisto = 0 }, 30000)
setInterval(() => { if (hilo?.readyState === 1) tirar() }, 600000)
const listaEquipo = t => t ? t.split(';').map(x => { const [n, nv, ps, max, caido, vario, ...mote] = x.split(','); return {n: +n, nv: +nv, ps: +ps, max: +max, caido: caido === '1', estado: /^[A-Z]{3}$/.test(caido) ? caido : '', vario: vario === '1', mote: mote.join(',')} }) : []

// ------------------------------------------------------------------ Twitch
let antes = ''
const t = new Twitch({
  leer: () => leerJson(CUENTA), guardar: d => fs.writeFileSync(CUENTA, JSON.stringify(d)), decir, capa,
  ver: () => {
    const ahora = JSON.stringify([t.estado, t.codigo, t.escucha, !!t.lua, t.cola.length])
    if (ahora === antes) return
    antes = ahora
    if (t.codigo) decir(`Para conectar tu canal entra en ${t.codigo.enlace} y escribe el código ${t.codigo.codigo}`)
    if (t.estado) decir(t.estado)
  },
})

// ------------------------------------------------------------------ el juego: pedidos y respuestas por archivo
fs.writeFileSync(PEDIDOS, ''); fs.writeFileSync(RESPUESTA, '')
const limpio = s => String(s ?? '').replace(/[|\r\n]/g, ' ')
function enviar(orden) {                                       // twitch.js manda lo mismo que a twitch.lua: Tw.pedir("n","canje","dato")
  const [, n, que, dato] = /Tw\.pedir\("(\d+)","(\w+)","(.*)"\)/.exec(orden) || []
  if (!n) return
  fs.appendFileSync(PEDIDOS, `${n}|${que}|${limpio(dato)}|${limpio(t.actual?.quien || 'Alguien')}\n`)
}
let leido = 0
function respuestas() {
  let tam = 0
  try { tam = fs.statSync(RESPUESTA).size } catch { return }
  if (tam < leido) leido = 0
  if (tam === leido) return
  const b = Buffer.alloc(tam - leido), fd = fs.openSync(RESPUESTA, 'r')
  fs.readSync(fd, b, 0, b.length, leido); fs.closeSync(fd)
  const texto = b.toString('utf8'), fin = texto.lastIndexOf('\n')
  if (fin < 0) return
  leido += Buffer.byteLength(texto.slice(0, fin + 1))
  for (const l of texto.slice(0, fin).split('\n')) if (l.trim()) t.oye(l.trim())
}
let equipoVisto = 0
function equipo() {
  try {
    const m = fs.statSync(EQUIPO).mtimeMs
    if (m === equipoVisto) return
    equipoVisto = m
    const s = fs.readFileSync(EQUIPO, 'utf8').replace(/^@equipo ?/, '')
    capa({t: 'equipo', l: listaEquipo(s)})
  } catch {}
}
let abierto = false
function vivo() {                                              // el juego escribe la hora cada 2 s: si no, está cerrado
  let s = 0
  try { s = +fs.readFileSync(VIVO, 'utf8') } catch {}
  if (!s && fs.existsSync(VIVO)) return                       // leído justo mientras el juego lo reescribe: vacío
  const ahora = Date.now() / 1000 - s < 15
  if (ahora === abierto) return
  abierto = ahora
  decir(abierto ? 'Juego abierto: se abren los canjes.' : 'Juego cerrado: se pausan los canjes.')
  t.juega(abierto ? enviar : null)
}
setInterval(() => { respuestas(); equipo(); vivo() }, 500)

// ------------------------------------------------------------------ arrancar, y probar desde la consola
console.log(`\nPuente Twitch ↔ ${JUEGO}`)
console.log(`Capa de OBS (avisos):  ${WEB}/obs#${huella}`)
console.log(`Capa de OBS (equipo):  ${WEB}/obs#${huella}&equipo&limpio`)
console.log(`Para probar sin gastar puntos escribe: prueba ${Object.keys(CANJES).join(' | prueba ')}`)
console.log('Para salir: Ctrl+C (se pausan las recompensas del canal).\n')
if (!SIN) { if (t.conectado) t.empezar(); else t.conectar() }
readline.createInterface({input: process.stdin}).on('line', l => {
  const [orden, q] = l.trim().split(/\s+/)
  if (orden === 'prueba' && CANJES[q]) { t.probar(q); decir(`Prueba: ${CANJES[q].titulo}`) }
  else if (l.trim()) decir('No entiendo. Escribe por ejemplo: prueba balls')
})
let saliendo = false
process.on('SIGINT', async () => {
  if (saliendo) process.exit(0)
  saliendo = true; decir('Pausando las recompensas…')
  if (t.conectado) await Promise.all(Object.values(t.d.recompensas).map(id => t.pedir('PATCH', '/channel_points/custom_rewards', {broadcaster_id: t.d.canal, id}, {is_enabled: false}).catch(() => {})))
  process.exit(0)
})
