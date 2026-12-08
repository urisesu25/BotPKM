import {aleatorio, cual} from './aleatorio.js'
import {CLASES, comoEs, sacarJuegos} from './archivos.js'
import {AZAR, CON_GEN, QUETZAL, REGIONES, leerCodigo, leerQuetzal, nuevoCodigo, reglasAzar, textoQuetzal} from './opciones.js'
import {Red, Presentes} from './red.js'
const $ = id => document.getElementById(id)
const q = new URLSearchParams(location.search)
const perfil = q.get('perfil') || ''                         // para abrir varias ventanas de prueba en el mismo navegador
const LUAS = ['web', 'arranque', 'inicio', 'letras', 'GBA-PK_parejas', 'parejas', 'quetzal', 'datos', 'nuzlocke']
const decir = t => { $('aviso').textContent = t }

// ------------------------------------------------------------------ almacen del navegador (juego y partidas)
const bd = new Promise((si, no) => {
  const r = indexedDB.open('pokemon' + perfil, 1)
  r.onupgradeneeded = () => r.result.createObjectStore('c')
  r.onsuccess = () => si(r.result); r.onerror = () => no(r.error)
})
const pide = async (modo, f) => { const t = (await bd).transaction('c', modo), r = f(t.objectStore('c')); return new Promise((si, no) => { t.oncomplete = () => si(r.result); t.onerror = t.onabort = () => no(t.error) }) }
const leer = k => pide('readonly', c => c.get(k)), guardar = (k, v) => pide('readwrite', c => c.put(v, k))
const hex = b => [...new Uint8Array(b)].map(x => x.toString(16).padStart(2, '0')).join('')

// ------------------------------------------------------------------ sala
for (const [k, n0] of [['rojo', 0], ['azul', 6]]) for (let i = 1; i <= 6; i++) { const b = document.createElement('button'); b.dataset.p = n0 + i; document.querySelector('.equipo.' + k).append(b) }
const JUEGOS = {LGPIKA: 'LGPika', ROJOFUEGO: 'Rojo Fuego', QUETZAL: 'Quetzal'}
let op = leerCodigo(''), genSala = 0, tam = 2, juegoSala = '', reglasQ = ''       // lo ultimo, elegido en la sala para todos
const gen = () => genSala || op.gen || 9                      // Quetzal: hasta que generacion
let ws, codigo = '', puesto = 0, nombre = '', jugadores = {}, jugando = false, M, entrada = []
let llave = sessionStorage.llave || (sessionStorage.llave = hex(crypto.getRandomValues(new Uint8Array(12))))
try { $('nombre').value = localStorage['nombre' + perfil] || '' } catch {}
function conectar() {
  const w = ws = new WebSocket((location.protocol === 'https:' ? 'wss://' : 'ws://') + location.host + '/sala?codigo=' + encodeURIComponent(codigo))
  w.binaryType = 'arraybuffer'
  w.onopen = () => { visto = Date.now(); $('dentro').hidden = false; decir(''); if (puesto) sentar(puesto); red.repetir() }
  w.onmessage = ({data}) => {
    if (typeof data !== 'string') { if (M && jugando) { red.recibir(new Uint8Array(data), performance.now()); tic() } return }
    visto = Date.now()
    if (data === 'pong') return
    const m = JSON.parse(data)
    if (m.t === 'estado') { jugadores = m.jugadores; genSala = m.gen || 0; tam = m.tam || 2; reglasQ = m.quetzal || ''; corte = 0; const otro = (m.juego || '') !== juegoSala; juegoSala = m.juego || ''; if (puesto && !jugando && !jugadores[puesto]) puesto = 0; pintar(); mirarGen(); if (otro && !jugando) sacarJuego() }
    else if (m.t === 'sentado') { puesto = m.puesto; nombre = m.nombre; if (m.sorteo) decir('¡Sorteo hecho! Te ha tocado el equipo ' + (m.puesto < 7 ? 'rojo.' : 'azul.')); pintar(); w.send(JSON.stringify({t: 'tiene', tiene: tiene()})); if (jugando) w.send('{"t":"jugando"}') }
    else if (m.t === 'nopuede') decir(m.k === 'tam' ? 'Hay alguien sentado en un hueco que desaparecería. Que se cambie de sitio primero.' : 'No se puede cambiar mientras alguien está jugando.')
    else if (m.t === 'ocupado') decir(m.puesto ? 'Ese sitio ya está ocupado.' : 'La sala está llena.')
  }
  w.onclose = e => {
    if (ws !== w) return
    corte ||= Date.now()
    if (e.code === 4003) { corte = 1; decir('Has abierto la partida en otra ventana.'); $('red').textContent = 'Abierta en otra ventana'; return }
    $('red').textContent = 'Reconectando…'; if (!jugando) decir('No consigo entrar en la sala. Sigo probando…')
    setTimeout(() => { if (ws === w) conectar() }, 1500)
  }
}
// Los mensajes se juntan en paquetes: pocos y grandes en el mapa, mas seguidos en combate
let visto = 0, corte = 0                                       // corte: desde cuando no hay conexion con la sala
const vez = crypto.getRandomValues(new Uint32Array(1))[0] || 1, gente = new Presentes()
const red = new Red(vez, (de, d) => entrada.push([de, d]))
function echar() {
  if (ws?.readyState !== 1 || corte) return
  const b = red.echar(performance.now(), lucha ? 30 : 90)
  if (b) ws.send(b)
}
setInterval(() => {                                          // si el servidor no contesta en un rato, se vuelve a conectar
  if (ws?.readyState !== 1) return
  if (Date.now() - visto > 45000) { const v = ws; v.onclose({code: 1006}); v.onclose = null; v.close() } else ws.send('ping')
}, 15000)
function entrar(c) {
  c = c.trim().toUpperCase()
  if (!c) { decir('Escribe el código o crea una sala nueva.'); return }
  if (!/^(?=.{4,15}$)[A-Z0-9]{1,8}(-[A-Z0-9]{1,6})?$/.test(c)) { decir('Ese código no vale. Son letras y números, como PIKA-7K2M9Q.'); return }
  $('codigo').value = codigo = c; op = leerCodigo(c); verOpciones(); if (rom) mirarPartida()
  if (ws) { const v = ws; ws = null; v.close() }
  puesto = 0; genSala = 0; tam = 2; reglasQ = ''; jugadores = {}; pintar()
  const u = new URL(location); u.searchParams.set('sala', c); history.replaceState(null, '', u)
  conectar()
}
const sentar = n => {
  nombre = $('nombre').value.replace(/[^A-Za-z0-9]/g, '')
  if (!nombre) { decir('Primero escribe tu nombre (letras y números).'); $('nombre').focus(); return }
  try { localStorage['nombre' + perfil] = nombre } catch {}
  decir(''); ws.send(JSON.stringify({t: 'sentarse', puesto: n, nombre, llave, vez, tiene: tiene()}))
}
let ultimos = null
function presentes() {                                       // dice a los guiones quien esta. Un corte corto (12 s) no cuenta
  if (!M || !jugando) return
  const sinSala = corte && Date.now() - corte > 12000, {todos, nuevos} = corte && !sinSala ? {todos: ultimos, nuevos: []} : gente.mirar(sinSala ? {} : jugadores, puesto, Date.now(), red)
  if (todos === null || (todos === ultimos && !nuevos.length)) return
  if (nuevos.length) lua(`_presentes("${[...todos].filter(n => !nuevos.includes(parseInt(n, 16))).join('')}")`)
  ultimos = todos; lua(`_presentes("${todos}")`)
}
setInterval(presentes, 1000)
function pintar() {
  for (const b of document.querySelectorAll('[data-p]')) {
    const j = jugadores[b.dataset.p]
    b.hidden = (b.dataset.p - 1) % 6 >= tam
    b.textContent = ((b.dataset.p - 1) % 6 + 1) + '. ' + (j ? j.nombre + (j.jugando ? ' (jugando)' : j.conectado ? '' : ' (se ha ido)') : 'Libre')
    const e = j?.conectado && !j.jugando && juegoSala && j.tiene ? +j.tiene[CLASES.indexOf(juegoSala)] : -1
    if (e >= 0) { const s = document.createElement('small'); s.textContent = ['Le falta el juego', '✔ Tiene el juego', '✘ Versión distinta'][e]; b.append(s) }
    b.disabled = op.sorteo
    b.classList.toggle('mio', +b.dataset.p === puesto)
  }
  const sentados = Object.values(jugadores).filter(j => j.conectado)
  $('apuntar').hidden = !op.sorteo || !!puesto; $('sortear').hidden = !op.sorteo || !puesto
  $('sortear').disabled = sentados.length < 2 || sentados.some(j => j.jugando)
  for (const b of document.querySelectorAll('[data-t]')) { b.classList.toggle('mio', +b.dataset.t === tam); b.setAttribute('aria-pressed', +b.dataset.t === tam); b.disabled = !puesto }
  $('tamAyuda').textContent = {2: 'Dos por equipo: cada uno lucha con 3 Pokémon.', 3: 'Tres por equipo: cada uno lucha con 2 Pokémon.', 4: 'Cuatro por equipo: los dos primeros luchan con 2 Pokémon y los otros con 1.', 6: 'Seis por equipo: cada uno lucha con 1 Pokémon.'}[tam] + ' Si sois menos, os tocan más a cada uno.' + (puesto ? '' : ' Para cambiarlo, siéntate primero en un sitio.')
  presentes(); pintarGen(); pintarFaltan()
  $('quien').textContent = 'Sala ' + codigo
  $('red').textContent = Object.keys(jugadores).filter(n => jugadores[n].jugando).map(n => jugadores[n].nombre).join(', ')
  listo()
}
function pintarFaltan() {                                    // a quien le falta el juego de la sala
  const i = CLASES.indexOf(juegoSala), g = Object.values(jugadores).filter(j => j.conectado && !j.jugando && j.tiene), l = e => i < 0 ? [] : g.filter(j => j.tiene[i] === e).map(j => j.nombre)
  const no = l('0'), otra = l('2'), t = []
  if (no.length) t.push('Todavía no tienen ' + JUEGOS[juegoSala] + ': ' + no.join(', ') + '.')
  if (otra.length) t.push('Tienen una versión distinta de ' + JUEGOS[juegoSala] + ': ' + otra.join(', ') + '. Con versiones distintas, los combates en equipo fallan.')
  const s = t.join(' '); $('faltan').hidden = !s
  if ($('faltan').textContent !== s) $('faltan').textContent = s
}
const ajuste = (k, v) => ws.send(JSON.stringify({t: 'ajuste', k, v}))
for (const b of document.querySelectorAll('[data-t]')) b.onclick = () => { decir(''); ajuste('tam', +b.dataset.t) }
$('cualJuego').onchange = () => ajuste('juego', $('cualJuego').value)
REGIONES.forEach((r, i) => $('region').add(new Option(r, i)))
for (const {g, n, l} of QUETZAL) {
  const d = document.createElement('details'), t = document.createElement('summary'); t.textContent = g; d.append(t)
  l.forEach(([nom, v], i) => { const e = document.createElement('label'), x = document.createElement('select'); x.dataset.q = n + i; v.forEach((o, k) => x.add(new Option(o, k))); x.onchange = mandarReglas; e.append(nom, x); d.append(e) })
  $('reglasQ').append(d)
}
const suQ = i => document.querySelector(`[data-q="${i}"]`)
function mandarReglas() { ajuste('quetzal', textoQuetzal($('region').value, i => +suQ(i).value)) }
$('region').onchange = mandarReglas
$('reglasNormales').onclick = () => ajuste('quetzal', '')
function pintarGen() {
  const alguien = Object.values(jugadores).find(j => j.jugando), no = !puesto || !!alguien, q = leerQuetzal(reglasQ)
  $('cualJuego').value = juegoSala; $('cualJuego').disabled = no
  $('genQuetzal').hidden = (juegoSala || tipo) !== 'QUETZAL'
  $('gen').value = gen(); $('gen').disabled = $('region').disabled = $('reglasNormales').disabled = no
  $('region').value = q.region
  for (const x of document.querySelectorAll('[data-q]')) { x.value = q.v(+x.dataset.q); x.disabled = no }
  $('genAyuda').textContent = !puesto ? 'Para elegir, entra en la sala y siéntate en un sitio.' : alguien ? 'No se puede cambiar mientras alguien de la sala está jugando (' + alguien.nombre + ').'
    : 'Valen para todos los de la sala al empezar una partida nueva: el juego ya no las pregunta. Una partida ya empezada sigue con las suyas.'
}
for (let g = 9; g; g--) $('gen').add(new Option(g === 9 ? 'de todas las generaciones (1.ª a 9.ª)' : g === 1 ? 'solo de la 1.ª generación' : 'de la 1.ª a la ' + g + '.ª generación', g))
$('gen').onchange = () => ajuste('gen', +$('gen').value)
let genUsada = 0
function mirarGen() {                                        // la han cambiado justo mientras se abria el juego
  if (jugando && tipo === 'QUETZAL' && genUsada !== gen()) { genUsada = gen(); orden('@aviso Han cambiado las generaciones de la sala. Recarga la página para jugar todos igual.') }
}
const listo = () => { $('jugar').disabled = !(puesto && rom && (!juegoSala || juegoSala === tipo)) }
$('entrar').onclick = () => entrar($('codigo').value)
$('codigo').onkeydown = e => { if (e.key === 'Enter') entrar($('codigo').value) }
for (const g of new Set(AZAR.map(x => x.g))) { const f = document.createElement('fieldset'), t = document.createElement('legend'); t.textContent = g; f.append(t); f.dataset.g = g; $('masAzar').append(f) }
for (const x of AZAR) {
  const l = document.createElement('label'), c = document.createElement('input')
  c.type = 'checkbox'; c.id = 'o_' + x.id; c.checked = !!x.si
  l.append(c, ' ' + x.nombre + (x.rf ? ' (Rojo Fuego)' : '')); $('masAzar').querySelector(`[data-g="${x.g}"]`).append(l)
}
$('crear').onclick = () => entrar(nuevoCodigo($('oAzar').value, x => $('o_' + x.id).checked, $('oNuz').checked, $('oSorteo').checked, +$('oGen').value))
for (const g of CON_GEN) $('oGen').add(new Option('Hasta la ' + g + '.ª', g))
$('oAzar').onchange = () => { $('masAzar').hidden = !$('oAzar').value }
$('oAzar').onchange()
$('copiar').onclick = async () => {
  const u = new URL(location); u.searchParams.delete('perfil')
  try { await navigator.clipboard.writeText(u.href); $('copiar').textContent = 'Copiado' } catch { prompt('Copia este enlace:', u.href) }
  setTimeout(() => { $('copiar').textContent = 'Copiar enlace' }, 1500)
}
for (const b of document.querySelectorAll('[data-p]')) b.onclick = () => sentar(+b.dataset.p)
$('apuntar').onclick = () => sentar(0)
$('sortear').onclick = () => ws.send('{"t":"sortear"}')
function verOpciones() {
  const l = []
  if (op.azar) l.push('Aleatorio: los Pokémon salvajes y de entrenadores están cambiados, ' + (op.distinto ? 'y cada jugador tiene los suyos. En los combates en equipo salen los de quien empieza el combate.' : 'igual para todos los de la sala.'))
  if (op.azar) l.push(...reglasAzar(op))
  if (op.nuz) l.push('Nuzlocke: el Pokémon que cae no vuelve a luchar, y solo cuenta una captura por zona.')
  if (op.sorteo) l.push('Equipos por sorteo: apuntaos todos y pulsad «Sortear equipos».')
  if (op.azar || op.nuz) l.push('Esta sala tiene su propia partida, aparte de la normal. Guarda el enlace para seguir otro día.')
  $('reglas').replaceChildren(...l.map(t => { const x = document.createElement('li'); x.textContent = t; return x }))
  $('comoSitio').textContent = (op.sorteo ? '' : 'Elige tu sitio. ') + 'Los del mismo equipo lucháis juntos contra los entrenadores. Para luchar contra el otro equipo hay un botón durante la partida.'
}

// ------------------------------------------------------------------ juego y partida guardada
let rom, sello, sav, tipo, cajon = ''                          // cajon: nombre con el que se guarda la partida
async function miAzar() {                                    // la clave de su mundo: sala y nombre la primera vez, y ya no cambia aunque cambie de nombre
  const k = 'azar' + cajon
  let c = await leer(k)
  if (!c) await guardar(k, c = codigo + '/' + $('nombre').value.replace(/[^A-Za-z0-9]/g, '').toUpperCase())
  return c
}
async function mirarPartida() {
  const c = cajon = sello + (op.azar || op.nuz ? '-' + codigo : ''), s = await leer('sav' + c)
  if (c !== cajon) return
  sav = s
  $('partida').textContent = sav ? 'Hay una partida guardada' : 'Empezarás de cero'
  if ((op.azar || op.nuz) && tipo === 'QUETZAL') decir('En Quetzal, el Nuzlocke y el modo aleatorio se eligen más abajo, en «Reglas de Quetzal».')
  else if ((op.azar || op.nuz) && !tipo) decir('Con este juego no funcionan el Nuzlocke ni el modo aleatorio de la sala.')
}
const sellos = {}                                            // los juegos que tiene este navegador: clase -> huella
const tiene = () => CLASES.map(k => comoEs(k, sellos[k])).join('')
async function mirarMios() {                                 // la huella se apunta aparte para no leer los juegos enteros cada vez
  for (const k of CLASES) {
    let s = await leer('sello' + k)
    if (!s) { const r = await leer('rom' + k); if (r) await guardar('sello' + k, s = hex(await crypto.subtle.digest('SHA-256', r.datos))) }
    if (s) sellos[k] = s
  }
  pintarMios()
}
function pintarMios() {
  $('misJuegos').replaceChildren(...CLASES.map(k => {
    const x = document.createElement('li'), e = comoEs(k, sellos[k])
    x.className = 'm' + e; x.textContent = ['– ' + JUEGOS[k] + ': sin añadir', '✔ ' + JUEGOS[k] + ': versión correcta', '✘ ' + JUEGOS[k] + ': versión distinta de la que usa esta web'][e]
    return x
  }))
  if (puesto && ws?.readyState === 1) ws.send(JSON.stringify({t: 'tiene', tiene: tiene()}))
}
const codigo0 = () => ($('codigo').value || codigo).trim().toUpperCase()
async function ponerJuego(datos, titulo) {
  rom = datos; sello = hex(await crypto.subtle.digest('SHA-256', datos))
  tipo = cual(datos); $('juego').textContent = 'Listo: ' + (JUEGOS[tipo] || titulo); $('juego').title = titulo; pintarGen()
  await mirarPartida()
  listo()
}
async function sacarJuego() {                                // el juego de la sala, si este navegador ya lo tiene
  const j = juegoSala, r = j && await leer('rom' + j)
  if (j !== juegoSala || jugando || (j && rom && tipo === j)) { listo(); return }
  if (r) await ponerJuego(r.datos, r.titulo)
  else if (j) { rom = tipo = null; $('juego').textContent = 'Este navegador aún no tiene ' + JUEGOS[j] + '. Añádelo una vez y ya está.'; $('partida').textContent = '' }
  pintarGen(); listo()
}
$('elegir').onclick = () => $('rom').click()
$('rom').onchange = async () => { const l = [...$('rom').files]; $('rom').value = ''; await anadir(l) }
let anadiendo = false
async function anadir(archivos) {
  if (jugando || anadiendo || !archivos.length) return
  anadiendo = true; $('elegir').disabled = true; decir('Mirando los archivos…')
  const dicho = [], puestos = []; let ultimo
  try {
    for (const f of archivos) {
      let l
      try { l = await sacarJuegos(f) } catch (e) { dicho.push(e instanceof TypeError || e.name === 'NotReadableError' ? 'No he podido leer ' + f.name + '.' : e.message); continue }
      for (const {nombre: n, datos} of l) {
        const k = cual(datos), s = hex(await crypto.subtle.digest('SHA-256', datos))
        if (k && sellos[k] && sellos[k] !== s) {
          if (comoEs(k, sellos[k]) === 1) { dicho.push(n + ' es otra versión de ' + JUEGOS[k] + '. Me quedo con la correcta, que ya la tenías.'); continue }
          if (!confirm('Ya tienes otra versión de ' + JUEGOS[k] + '. ¿La cambio por ' + n + '?\nLa partida guardada va con cada versión: con la nueva empezarás de cero.')) continue
        }
        try { await guardar('rom' + (k || ''), {titulo: n, datos}); if (k) await guardar('sello' + k, s) } catch { dicho.push('El navegador no tiene sitio para recordar ' + n + ': tendrás que añadirlo cada vez.') }
        if (k) { sellos[k] = s; puestos.push(JUEGOS[k]) } else dicho.push(n + ': este juego no está preparado para jugar en equipo.')
        if (juegoSala ? juegoSala === k : k || !ultimo) ultimo = [datos, n]
      }
    }
    if (puestos.length) dicho.unshift('Añadido: ' + [...new Set(puestos)].join(', ') + '.')
    if (puestos.length && juegoSala && !sellos[juegoSala]) dicho.push('En esta sala jugáis a ' + JUEGOS[juegoSala] + ', que aún te falta.')
    pintarMios()
    if (ultimo) { await ponerJuego(...ultimo); if (!juegoSala && tipo && puesto && puestos.length === 1) ajuste('juego', tipo) }
    decir(dicho.join(' '))
  } finally { anadiendo = false; $('elegir').disabled = false }
}
const conArchivos = e => e.dataTransfer?.types.includes('Files')
let quita
document.addEventListener('dragover', e => {                 // se pueden soltar en cualquier parte de la pagina
  if (!conArchivos(e)) return
  e.preventDefault(); e.dataTransfer.dropEffect = jugando ? 'none' : 'copy'
  document.body.classList.toggle('arrastrando', !jugando); clearTimeout(quita); quita = setTimeout(() => document.body.classList.remove('arrastrando'), 300)
})
document.addEventListener('drop', e => { if (conArchivos(e)) { e.preventDefault(); document.body.classList.remove('arrastrando'); anadir([...e.dataTransfer.files]) } })
$('traer').onclick = () => rom ? $('sav').click() : decir('Primero elige el juego.')
$('sav').onchange = async () => {
  const f = $('sav').files[0]; if (!f) return
  if (f.size < 0x8000 || f.size > 0x20100) { decir('Eso no parece una partida guardada.'); return }
  if (sav && !confirm('Ya tienes una partida de este juego en el navegador. ¿La cambio por la del archivo?')) return
  if (sav) await guardar('anterior' + cajon, sav)
  sav = new Uint8Array(await f.arrayBuffer()); await guardar('sav' + cajon, sav)
  $('partida').textContent = 'Partida traída: ' + f.name
}
leer('rom').then(async r => {                                // (antes solo se recordaba un juego)
  if (!r) return
  const k = cual(r.datos)
  if (k && !await leer('rom' + k)) await guardar('rom' + k, r)
  if (!rom && (!juegoSala || juegoSala === k)) await ponerJuego(r.datos, r.titulo)
}).catch(() => {}).then(mirarMios).catch(() => {})

function copiaGuardada() {
  const p = M._malloc(4), n = M._web_guardada(p), d = M.HEAPU32[p >> 2]
  M._free(p)
  return M.HEAPU8.slice(d, d + n)
}
const iguales = (a, b) => { if (!a || a.length !== b.length) return false; for (let i = 0; i < a.length; i++) if (a[i] !== b[i]) return false; return true }
let dudosa
async function vigilarPartida() {                            // se guarda cuando lleva dos vueltas sin cambiar
  const s = copiaGuardada()
  if (iguales(sav, s)) { dudosa = null; return }
  if (!iguales(dudosa, s)) { dudosa = s; return }
  sav = s; dudosa = null
  if (s.every(x => x === 255)) return
  let h = new Uint8Array()                                   // rivales que ya gano ayudando (va siempre con la partida guardada)
  try { h = M.FS.readFile('hechos.txt') } catch {}
  try { await guardar('sav' + cajon, s); await guardar('hechos' + cajon, h) } catch { $('red').textContent = '¡No se ha podido guardar! Descarga la partida.' }
}
$('bajar').onclick = () => {
  const a = document.createElement('a')
  a.href = URL.createObjectURL(new Blob([copiaGuardada()])); a.download = $('juego').title.replace(/\.gba$/i, '') + '.sav'
  a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 5000)
}

// ------------------------------------------------------------------ emulador
export const lua = s => M.ccall('web_lua', 'number', ['string'], [s])
const pon = b => { const p = M._malloc(b.length); M.HEAPU8.set(b, p); return p }
function huellas(d) {                                        // una marca por cada KB, para comparar juegos aleatorios distintos
  const n = Math.ceil(d.length / 1024), r = new Uint32Array(n)
  for (let b = 0; b < n; b++) { let h = 2166136261; const f = Math.min(d.length, (b + 1) * 1024); for (let i = b * 1024; i < f; i++) h = Math.imul(h ^ d[i], 16777619); r[b] = h }
  return new Uint8Array(r.buffer)
}
let ctx, son, vol, img, lienzo, registro = []
window.registro = registro
$('jugar').onclick = async () => {
  $('jugar').disabled = true; decir('Preparando…')
  try {
    ctx = new AudioContext({sampleRate: 48000, latencyHint: 'interactive'})
    ctx.resume()
    await ctx.audioWorklet.addModule('sonido.js')
    son = new AudioWorkletNode(ctx, 'sonido', {outputChannelCount: [2]})
    vol = ctx.createGain(); son.connect(vol).connect(ctx.destination); ponerVolumen()
  } catch (e) { console.warn('sin sonido', e) }
  try {
    M = await Nucleo({alLog: t => { if (t[0] === '@') { orden(t); return } registro.push(t); if (registro.length > 400) registro.shift(); console.log(t) }, alEnviar: (para, d) => red.enviar(para, d)})
    await Promise.all(LUAS.map(async f => { const r = await fetch('lua/' + f + '.lua'); if (!r.ok) throw Error(f); M.FS.writeFile(f + '.lua', new Uint8Array(await r.arrayBuffer())) }))
    const reglas = tipo === 'LGPIKA' || tipo === 'ROJOFUEGO', clave = op.distinto && reglas ? await miAzar() : codigo, juego = op.azar && reglas ? aleatorio(rom, clave, op) : rom
    if (op.nuz && reglas) { const l = await leer('nuz' + cajon); if (l) M.FS.writeFile('nuzlocke.txt', l); $('nuz').hidden = false }
    const h = await leer('hechos' + cajon); if (h) M.FS.writeFile('hechos.txt', h)
    M.FS.writeFile('huellas.sum', huellas(juego))
    const s = sav || new Uint8Array(0x20000).fill(255)
    if (M._web_abrir(pon(juego), juego.length, pon(s), s.length, 48000)) throw Error('no arranca')
    lua(`GENERACION=${genUsada = gen()} REGLASQ="${reglasQ || textoQuetzal(0, () => undefined)}" NUZLOCKE=${op.nuz && reglas} NOMBRE_JUGADOR="${nombre}" Duo={yo=${puesto}, ip="sala", archivo="${sello + (op.distinto && reglas ? clave : '')}", huellas="huellas.sum"} dofile("arranque.lua")`)
    M._web_enganchar()
  } catch (e) { console.error(e); decir('No se ha podido abrir el juego. Recarga la página y prueba otra vez.'); return }
  lienzo = $('pantalla').getContext('2d'); img = lienzo.createImageData(240, 160)
  window.M = M; window.lua = lua
  jugando = true
  $('sala').hidden = true; $('partidaVista').hidden = false
  ws.send('{"t":"jugando"}'); mirarGen()
  antes = performance.now()
  const r = new Worker('reloj.js'); r.onmessage = tic           // sigue aunque la pestana este tapada
  setInterval(vigilarPartida, 1500)
  requestAnimationFrame(dibujar)
}
const carteles = []
function orden(t) {                                          // avisos de los guiones a la pagina
  if (t === '@lucha') lucha = true
  else if (t === '@mapa') lucha = false
  else if (t.startsWith('@aviso ')) { carteles.push(t.slice(7)); if (carteles.length === 1) cartel() }
  else if (t === '@poniendoreglas') { poniendo = true; tapa('Poniendo las reglas de la sala…') }
  else if (t === '@listoreglas') { poniendo = false; setTimeout(() => { if (!poniendo) tapa('') }, 500) }
  else if (t.startsWith('@reto')) avisoReto(t)
  else if (t.startsWith('@elige ')) elegir(JSON.parse(t.slice(7)))
  else if (t === '@elegido') cuadro()
  else if (t === '@tapa') { congelada = true; tapa('') }
  else if (t === '@destapa') { congelada = false; tapa(''); cuadro() }
  else if (t.startsWith('@nuz ')) {
    const i = t.indexOf('\n'), [, n, z] = t.slice(0, i).split(' ')
    $('nuz').textContent = `Nuzlocke: ${n} ${n === '1' ? 'caído' : 'caídos'}, ${z} ${z === '1' ? 'zona usada' : 'zonas usadas'}`
    $('nuz').title = 'Caídos: ' + ([...t.matchAll(/^c \d+ (.*)$/gm)].map(x => x[1]).join(', ') || 'ninguno')
    guardar('nuz' + cajon, t.slice(i + 1)).catch(() => {})
  }
}
// ------------------------------------------------------------------ equipo contra equipo
// El equipo azul elige en un cuadro encima del juego (con las mismas teclas, el mando, el raton o el dedo). Mientras se eligen los ataques, su imagen
// se queda parada, para que no vean lo que escogen los rojos
let poniendo = false, congelada = false, atras = null
const tapa = t => { $('tapa').textContent = t; $('tapa').hidden = !t }
function cuadro(titulo, ops, volver) {                       // ops: [texto, detalle, funcion].  Sin nada: lo cierra
  $('cuadro').hidden = !titulo; atras = volver || null
  if (!titulo) { $('cuadro').replaceChildren(); return }
  const h = document.createElement('h4'), d = document.createElement('div'); h.textContent = titulo; d.className = 'ops'
  for (const [t, det, f] of ops) { const b = document.createElement('button'), s = document.createElement('small'); b.textContent = t; if (det) { s.textContent = det; b.append(s) } b.disabled = !f; b.onclick = f; d.append(b) }
  $('cuadro').replaceChildren(h, d); teclas = toque = 0
  d.querySelector('button:not(:disabled)')?.focus()
}
function teclaCuadro(k) {                                    // true: esa pulsacion era para el cuadro
  if ($('cuadro').hidden) return false
  const l = [...$('cuadro').querySelectorAll('button:not(:disabled)')], i = Math.max(0, l.indexOf(document.activeElement)), mueve = {4: 1, 5: -1, 6: -2, 7: 2}[k]
  if (mueve) l[Math.min(l.length - 1, Math.max(0, i + mueve))]?.focus()
  else if (k === 0) l[i]?.click()
  else if (k === 1) atras?.()
  return true
}
const ps = m => `Nv. ${m.niv} · ${m.ps}/${m.max} PS`
function elegir(e) {
  const manda = (c, n, o = 0) => { lua(`Duo.elegir(${c},${e.b},${n},${o})`); cuadro() }
  const cambiar = volver => cuadro(e.ataques.length ? '¿A quién sacas en vez de ' + e.yo.n + '?' : e.yo.n + ' no puede seguir. ¿A quién sacas?', [...e.banco.map(m => [m.n, ps(m), () => manda(2, m.i)]), ...(volver ? [['Atrás', '', volver]] : [])], volver)
  const principio = () => cuadro(`¿Qué hace ${e.yo.n}? (${e.yo.ps}/${e.yo.max} PS)`, [
    ...e.ataques.map(a => [a.n, `PP ${a.pp}/${a.max}`, a.pp ? () => a.elige && e.objetivos.length > 1 ? cuadro(a.n + ': ¿a quién?', [...e.objetivos.map(m => [m.n + (m.i % 2 ? ' (tu equipo)' : ''), ps(m), () => manda(1, a.i, m.i)]), ['Atrás', '', principio]], principio) : manda(1, a.i, e.objetivos[0]?.i) : null]),
    ...(e.banco.length ? [['Cambiar de Pokémon', '', () => cambiar(principio)]] : [])])
  if (e.ataques.length) principio(); else cambiar()
}
function avisoReto(t) {
  const [o, n] = t.split(' '), quien = jugadores[n]?.nombre || 'Alguien'
  if (o === '@reto') cuadro(quien + ' propone un combate: equipo rojo contra equipo azul', [['Aceptar', 'Es amistoso: no pierdes nada', () => { lua('Duo.aceptar(true)'); cuadro() }], ['Ahora no', '', () => { lua('Duo.aceptar(false)'); cuadro() }]])
  else if (o === '@retono') orden('@aviso ' + quien + ' no puede o no quiere luchar ahora.')
  else if (o === '@retoespero') orden('@aviso Se lo hemos preguntado a todos. El combate empieza cuando contesten.')
  else if (o === '@retoempieza') { cuadro(); $('rendirse').hidden = false; $('retar').hidden = true }
  else if (o === '@retofin') { congelada = false; tapa(''); cuadro(); $('rendirse').hidden = true; $('retar').hidden = false }
}
$('retar').onclick = () => { $('retar').blur(); lua('Duo.retar()') }
$('rendirse').onclick = () => { $('rendirse').blur(); if (confirm('¿Seguro? Si te rindes, gana el otro equipo.')) lua('Duo.elegir(3)') }
function cartel() {
  $('cartel').textContent = carteles[0]; $('cartel').hidden = false
  setTimeout(() => { carteles.shift(); if (carteles.length) cartel(); else $('cartel').hidden = true }, 6000)
}
let lucha = false, vuelta = 0
const CUADRO = 1000 / 59.7275
let antes = 0, debe = 0, nuevo = false, teclas = 0, toque = 0, dentro = false      // toque: para que no se pierda una pulsacion muy corta
window.cuenta = {cuadros: 0, esperas: 0, peor: 0}
function tic() {
  if (!jugando || dentro) return
  dentro = true
  try {
    for (const [de, d] of entrada.splice(0)) { const p = pon(d); M._web_recibir(de, p, d.length); M._free(p) }
    if (++vuelta % 16 === 0) lua('_log(Duo.activo and "@lucha" or "@mapa")')
    const ya = performance.now()
    debe = Math.min(debe + (ya - antes) / CUADRO, 6); antes = ya
    while (debe >= 1) {
      if (window.programa) window.programa()
      if (M._web_cuadro(teclas | toque | mando() | (window.autoteclas || 0))) { cuenta.esperas++; break }
      toque = 0; debe--; nuevo = true; cuenta.cuadros++
      const n = M._web_sonido()
      if (son && n && !callado) { const p = M._web_audio() >> 1; const a = M.HEAP16.slice(p, p + n * 2); son.port.postMessage(a, [a.buffer]) }
    }
    echar()
    cuenta.peor = Math.max(cuenta.peor, performance.now() - ya)
  } finally { dentro = false }
}
function dibujar() {
  requestAnimationFrame(dibujar)
  if (!nuevo || congelada) return
  nuevo = false
  const p = M._web_video(); img.data.set(M.HEAPU8.subarray(p, p + 153600))
  for (let i = 3; i < 153600; i += 4) img.data[i] = 255
  lienzo.putImageData(img, 0, 0)
}

// ------------------------------------------------------------------ botones
const recuerda = (k, v) => { try { if (v === undefined) return localStorage[k]; localStorage[k] = v } catch {} }
const BOTONES = [[6, 'Arriba'], [7, 'Abajo'], [5, 'Izquierda'], [4, 'Derecha'], [0, 'Botón A (aceptar, hablar)'], [1, 'Botón B (cancelar, correr)'], [3, 'START (menú)'], [2, 'SELECT'], [9, 'L'], [8, 'R']]
const DE_SERIE = [['KeyX', 'X'], ['KeyZ', 'Z'], ['Backspace', 'Retroceso'], ['Enter', 'Intro'], ['ArrowRight', '→'], ['ArrowLeft', '←'], ['ArrowUp', '↑'], ['ArrowDown', '↓'], ['KeyS', 'S'], ['KeyA', 'A']]
const NOMBRES = {' ': 'Espacio', Enter: 'Intro', Backspace: 'Retroceso', Shift: 'Mayús', Control: 'Ctrl', Alt: 'Alt', AltGraph: 'Alt Gr', Tab: 'Tabulador', CapsLock: 'Bloq Mayús', Delete: 'Supr', Insert: 'Insertar', Home: 'Inicio', End: 'Fin', PageUp: 'Re Pág', PageDown: 'Av Pág', ArrowRight: '→', ArrowLeft: '←', ArrowUp: '↑', ArrowDown: '↓', Dead: 'Tilde'}
let mias = DE_SERIE, MAPA = {}, espera = -1                   // mias[boton] = [tecla, nombre].  espera: boton al que se le esta cambiando la tecla
try { const m = JSON.parse(recuerda('teclas') || 'null'); if (m?.length === 10 && m.every(x => typeof x[0] === 'string' && typeof x[1] === 'string')) mias = m } catch {}
function verTeclas() {
  MAPA = Object.fromEntries(mias.map(([c], i) => [c, i]))
  const n = i => mias[i][1]
  $('teclas').textContent = `Moverse: ${n(6)} ${n(7)} ${n(5)} ${n(4)} · Botón A: ${n(0)} · Botón B: ${n(1)} · START: ${n(3)} · SELECT: ${n(2)} · L: ${n(9)} · R: ${n(8)}`
  for (const b of $('listaTeclas').querySelectorAll('button')) { const i = +b.dataset.b; b.textContent = espera === i ? 'Pulsa una tecla…' : n(i); b.classList.toggle('mio', espera === i) }
}
for (const [i, t] of BOTONES) {
  const f = document.createElement('div'), s = document.createElement('span'), b = document.createElement('button')
  s.textContent = t; b.className = 'suave'; b.dataset.b = i; b.setAttribute('aria-label', 'Cambiar la tecla de ' + t); b.onclick = () => { espera = espera === i ? -1 : i; verTeclas() }
  f.append(s, b); $('listaTeclas').append(f)
}
for (const id of ['cambiarTeclas', 'cambiarTeclas2']) $(id).onclick = () => { $(id).blur(); teclas = 0; espera = -1; verTeclas(); $('ventanaTeclas').showModal() }
$('deSerie').onclick = () => { mias = DE_SERIE; espera = -1; recuerda('teclas', JSON.stringify(mias)); verTeclas() }
$('cerrarTeclas').onclick = () => $('ventanaTeclas').close()
$('ventanaTeclas').onclose = () => { espera = -1; verTeclas() }
$('ventanaTeclas').addEventListener('keydown', e => {
  if (espera < 0) return
  e.preventDefault(); e.stopPropagation()
  if (e.code !== 'Escape' && e.code) {
    const otra = mias.findIndex(x => x[0] === e.code), m = [...mias]
    if (otra >= 0) m[otra] = mias[espera]                       // ya la usaba otro boton: se cambian entre ellos
    m[espera] = [e.code, (/^Numpad\d/.test(e.code) ? 'Num ' : '') + (NOMBRES[e.key] || (e.key.length === 1 ? e.key.toUpperCase() : e.key))]
    mias = m; recuerda('teclas', JSON.stringify(m))
  }
  espera = -1; verTeclas()
})
$('ventanaTeclas').addEventListener('keyup', e => { if (e.code === 'Space') e.preventDefault() })      // que soltar el espacio no vuelva a pulsar el boton
verTeclas()
addEventListener('keydown', e => { if (jugando && !$('ventanaTeclas').open && e.code in MAPA) { e.preventDefault(); if (teclaCuadro(MAPA[e.code])) return; teclas |= 1 << MAPA[e.code]; toque |= 1 << MAPA[e.code] } })
addEventListener('keyup', e => { if (e.code in MAPA) teclas &= ~(1 << MAPA[e.code]) })
addEventListener('blur', () => { teclas = 0 })
for (const b of document.querySelectorAll('[data-k]')) {
  const k = 1 << b.dataset.k
  b.onpointerdown = e => { e.preventDefault(); if (teclaCuadro(+b.dataset.k)) return; teclas |= k; toque |= k }
  b.onpointerup = b.onpointercancel = b.onpointerleave = () => { teclas &= ~k }
  b.oncontextmenu = e => e.preventDefault()
}
let mandoAntes = 0
function mando() {
  let t = 0
  for (const g of navigator.getGamepads?.() || []) if (g) {
    const b = i => g.buttons[i]?.pressed, x = g.axes[0] || 0, y = g.axes[1] || 0
    t |= (b(0) && 1) | (b(1) || b(2) ? 2 : 0) | (b(8) && 4) | (b(9) && 8) | (b(15) || x > .5 ? 16 : 0) | (b(14) || x < -.5 ? 32 : 0) | (b(12) || y < -.5 ? 64 : 0) | (b(13) || y > .5 ? 128 : 0) | (b(5) && 256) | (b(4) && 512)
  }
  const nuevas = t & ~mandoAntes; mandoAntes = t
  if (!$('cuadro').hidden) { for (let k = 0; k < 8; k++) if (nuevas & 1 << k) teclaCuadro(k); return 0 }
  return t
}
let callado = false
function ponerVolumen() { const v = +$('volumen').value; $('cuanto').textContent = v + ' %'; if (vol) vol.gain.value = (v / 100) ** 2 }
$('volumen').value = recuerda('volumen') ?? 50; ponerVolumen()
$('volumen').oninput = () => { ponerVolumen(); recuerda('volumen', $('volumen').value); if (callado) $('silencio').onclick() }
$('volumen').onchange = () => $('volumen').blur()
$('silencio').onclick = () => { callado = !callado; $('silencio').textContent = callado ? 'Poner sonido' : 'Silenciar'; $('silencio').blur() }
$('grande').onclick = () => { $('grande').blur(); document.fullscreenElement ? document.exitFullscreen() : $('partidaVista').requestFullscreen().catch(() => {}) }
addEventListener('beforeunload', e => { if (jugando) e.preventDefault() })
if (q.get('sala')) entrar(q.get('sala'))
