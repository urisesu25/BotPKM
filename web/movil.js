// Juegos de RPG Maker en el navegador: guarda el del jugador, lo arranca y le pasa los botones
import {Nostalgist} from './nostalgist.js'
import {$, recuerda} from './comun.js'
import {canal} from './canal-pc.js'
import {mirarMando, soltarMando} from './mando.js'
const RAIZ = '/nostalgist/persistent', NOMBRE = {murcia: 'Pokémon Murcia', opalo: 'Pokémon Ópalo', anil: 'Pokémon Añil'}
const BOTON = ['a', 'b', 'y', 'start', 'right', 'left', 'up', 'down', 'r', 'l'], q = new URLSearchParams(location.search)
const juegos = () => { try { return JSON.parse(recuerda('juegosPC') || '{}') } catch { return {} } }
const avisar = t => { $('aviso').textContent = t }, bien = j => NOMBRE[j.id] || j.titulo || j.id
const raiz = () => navigator.storage.getDirectory()
async function carpeta(j, crear) { let d = await raiz(); for (const c of ['saves', 'mkxp-z', 'mkxp-z', 'mkxp-z', 'Saves', j.carpeta + '-']) d = await d.getDirectoryHandle(c, {create: crear}); return d }
async function escribir(d, n, dato) { const w = await (await d.getFileHandle(n, {create: true})).createWritable(); await w.write(dato); await w.close() }
const leer = async (d, n) => { try { return await (await d.getFileHandle(n)).getFile() } catch { return null } }

// Las partidas de un juego, la más nueva primero. Añil tiene varias («Partida 1.rxdata»...); los demás, una
async function partidas(j) {
  const L = []; try { for await (const [n, h] of (await carpeta(j)).entries()) if (/\.rxdata$/.test(n) && !/antes|^Backup/i.test(n)) L.push(await h.getFile()) } catch {}
  return L.filter(f => f.size).sort((a, b) => b.lastModified - a.lastModified)
}
async function pintar() {
  const L = juegos(), r = await raiz()
  for (const k in L) if ((await leer(r, k + '.7z'))?.size !== L[k].tam) delete L[k]
  recuerda('juegosPC', JSON.stringify(L)); $('misJuegos').hidden = !Object.keys(L).length
  $('lista').replaceChildren(...await Promise.all(Object.values(L).map(async j => {
    const d = document.createElement('div'), b = document.createElement('b'), f = (await partidas(j))[0]
    const bot = (t, c, al) => { const x = document.createElement('button'); x.textContent = t; x.className = c; x.onclick = al; return x }
    d.className = 'juego'; b.textContent = bien(j)
    d.append(b, bot('Jugar', 'jugar', () => jugar(j)), bot('Meter una partida', 'suave', () => meter(j)))
    if (f) d.append(bot('Sacar la partida', 'suave', () => sacar(j)))
    d.append(bot('Quitar', 'suave', () => quitar(j))); return d
  })))
}
async function quitar(j) {
  if (!confirm(`¿Quitar ${bien(j)} de este dispositivo? Tu partida no se borra.`)) return
  await (await raiz()).removeEntry(j.id + '.7z').catch(() => {}); pintar()
}
async function sacar(j) {
  const f = (await partidas(j))[0]
  if (!f) { alert('Todavía no hay ninguna partida guardada.'); return }
  const a = document.createElement('a'); a.href = URL.createObjectURL(new Blob([await f.arrayBuffer()])); a.download = f.name; a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 60000)
}
function meter(j) {
  const i = document.createElement('input'); i.type = 'file'
  i.onchange = async () => {
    const f = i.files[0]; if (!f) return
    const d = new Uint8Array(await f.arrayBuffer())
    if (d[0] !== 4 || d[1] !== 8) { avisar('Ese archivo no es una partida. Se llama ' + (j.anil ? '«Partida 1.rxdata» o parecido.' : 'Game.rxdata.')); return }
    const n = !j.anil ? 'Game.rxdata' : 'Partida ' + (/^Partida (\d+)/i.exec(f.name)?.[1] || 1) + '.rxdata', c = await carpeta(j, true), vieja = await leer(c, n)
    if (vieja && !confirm('Ya hay una partida en este juego. ¿Cambiarla por esta? La de antes se guarda aparte.')) return
    if (vieja) await escribir(c, n.replace('.rxdata', '.antes'), await vieja.arrayBuffer())
    await escribir(c, n, d); avisar('Partida puesta.'); pintar()
  }
  i.click()
}
async function importar(archivos) {
  if (!archivos.length) return
  $('progreso').hidden = false; $('progreso').value = 0; $('ponerZip').disabled = $('ponerCarpeta').disabled = true; avisar('Preparando el juego…')
  navigator.storage.persist?.()
  let luz; try { luz = await navigator.wakeLock?.request('screen') } catch {}
  const w = new Worker('importar.js'), fin = t => { w.terminate(); luz?.release(); $('progreso').hidden = true; $('ponerZip').disabled = $('ponerCarpeta').disabled = false; avisar(t); pintar() }
  w.onerror = e => fin('No se ha podido: ' + e.message)
  w.onmessage = ({data: m}) => {
    if (m.van !== undefined) { $('progreso').value = m.van; avisar(`Preparando el juego… ${Math.floor(m.van * 100)} %`) }
    if (m.error) fin(m.error)
    if (m.listo) { recuerda('juegosPC', JSON.stringify({...juegos(), [m.listo.id]: m.listo})); fin(`${bien(m.listo)} ya está listo.`) }
  }
  w.postMessage({archivos, propios: {arranque: await (await fetch('rpg/movil.rb')).text(), config: q.has('sincache') ? {pathCache: false} : {}}})
}
$('ponerZip').onclick = () => $('zip').click(); $('ponerCarpeta').onclick = () => $('carpeta').click()
$('zip').onchange = e => { importar([...e.target.files].map(f => ({f, ruta: f.name}))); e.target.value = '' }
$('carpeta').onchange = e => { importar([...e.target.files].map(f => ({f, ruta: f.webkitRelativePath || f.name}))); e.target.value = '' }
if (!('webkitdirectory' in document.createElement('input')) || matchMedia('(pointer:coarse)').matches) $('ponerCarpeta').hidden = true

let hilo, nos, actual, acabado = false
const cartel = t => { $('cartel').hidden = !t; $('cartel').textContent = t || '' }
function oir(t) {
  if (t.includes('MOVIL: juego cargado')) cartel('')
  if (/Game threw an exception/.test(t) && !acabado) { acabado = true; cartel('El juego se ha cerrado por un fallo. Vuelve a entrar: sigues desde la última vez que guardaste.') }
}
const reg = window.reg = []
for (const k of ['log', 'warn', 'error', 'info']) { const o = console[k]; console[k] = (...a) => { const t = a.join(' '); if (/SET_HW_RENDER|\[HW\]|warning:/.test(t)) return; const bp = t.indexOf('@BP '); if (bp >= 0) { hilo?.llega(t.slice(bp + 4).trim()); return } reg.push((performance.now() / 1000 | 0) + ' ' + t); if (reg.length > 3000) reg.splice(200, 1000); oir(t); o(...a) } }
async function jugar(j) {
  actual = j; $('entrada').hidden = true; $('partidaVista').hidden = false; $('quien').textContent = bien(j); cartel('Cargando el motor…')
  try {
    if (!crossOriginIsolated) throw Error('este navegador no deja usar el motor. Actualízalo o prueba con Chrome, Edge o Safari.')
    const r = await fetch('motor/mkxp-z_libretro.wasm.gz'); if (!r.ok) throw Error('no se ha podido descargar el motor.')
    const wasm = new Blob([await new Response(r.body.pipeThrough(new DecompressionStream('gzip'))).arrayBuffer()], {type: 'application/wasm'})
    const js = new Blob([await (await fetch('motor/mkxp-z_libretro.js')).arrayBuffer()], {type: 'text/javascript'})
    nos = window.nos = await Nostalgist.prepare({core: {name: 'mkxp-z', js, wasm}, element: document.querySelector('#marco canvas'), emscriptenModule: {preRun: [m => { m.ENV.OPFS_MOUNT = RAIZ }]},
      retroarchConfig: {savefile_directory: RAIZ + '/saves/mkxp-z', savestate_directory: RAIZ + '/states/mkxp-z', system_directory: '/sistema', log_verbosity: true, libretro_log_level: 1, frontend_log_level: 1, audio_mute_enable: q.has('callado') || recuerda('calladoPC') === '1', fastforward_ratio: 2,
        input_player1_a: 'x', input_player1_b: 'z', input_player1_x: 'nul', input_player1_y: 'backspace', input_player1_start: 'enter', input_player1_select: 'nul', input_player1_l: 'a', input_player1_r: 's'},
      retroarchCoreConfig: {...(j.anil ? {} : {'mkxp-z_syntaxTransform': '2'}), 'mkxp-z_saveStateSize': '256'}})
    const op = await raiz()
    for (const d of ['saves', 'states', 'system']) await (await op.getDirectoryHandle(d, {create: true})).getDirectoryHandle('mkxp-z', {create: true})
    const c = await carpeta(j, true), d = await c.getDirectoryHandle('movil', {create: true}), de = j.anil ? 'essentials21' : 'essentials16'
    for await (const k of d.keys()) await d.removeEntry(k, {recursive: true}).catch(() => {})
    for (const f of (await (await fetch('rpg/lista.json')).json())[de].filter(f => !(q.get('sin') || '-').split(',').some(x => f.startsWith(x)))) await escribir(d, f, await (await fetch(`rpg/${de}/${f}`)).arrayBuffer())
    const dj = await d.getDirectoryHandle('juntos', {create: true})
    for (const f of (await (await fetch('rpg/lista.json')).json()).juntos) await escribir(dj, f, await (await fetch('rpg/juntos/' + f)).arrayBuffer())
    await escribir(d, 'web.txt', (location.protocol === 'https:' ? 'wss://' : 'ws://') + location.host)
    window.carpetaMovil = d
    hilo = canal(nos.getEmscriptenFS())
    const m = nos.getEmscripten().Module; m.arguments = [...(m.arguments || []), RAIZ + '/' + j.id + '.7z']
    cartel('Abriendo el juego… la primera vez tarda un poco más.'); soltarMando()
    await nos.start(); navigator.wakeLock?.request('screen').catch(() => {}); requestAnimationFrame(botones)
  } catch (e) { cartel('No se ha podido empezar: ' + e.message); console.error(e) }
}
let antes = 0; const hasta = []
function botones(ya) {
  let t = mirarMando()
  for (let n = 0; n < BOTON.length; n++) { if (t >> n & 1 && !(antes >> n & 1)) hasta[n] = ya + 70; else if (hasta[n] > ya) t |= 1 << n }      // un toque muy corto dura lo bastante para que el juego lo vea
  const c = t ^ antes
  if (c) for (let n = 0; n < BOTON.length; n++) if (c >> n & 1) (t >> n & 1 ? nos.pressDown : nos.pressUp).call(nos, {button: BOTON[n]})
  if (c >> 10 & 1) { nos.sendCommand('FAST_FORWARD'); if (actual.anil) hilo.prisa(t >> 10 & 1) }
  antes = t; requestAnimationFrame(botones)
}
$('sacar').onclick = () => sacar(actual)
$('silencio').onclick = () => { nos?.sendCommand('MUTE'); const c = recuerda('calladoPC') !== '1'; recuerda('calladoPC', c ? '1' : '0'); $('silencio').textContent = c ? 'Poner sonido' : 'Silenciar'; $('silencio').blur() }
$('silencio').textContent = recuerda('calladoPC') === '1' ? 'Poner sonido' : 'Silenciar'
$('grande').onclick = () => { $('grande').blur(); document.fullscreenElement ? document.exitFullscreen() : $('partidaVista').requestFullscreen().catch(() => {}) }
$('salir').onclick = () => { if (confirm('¿Salir? Lo que no hayas guardado en el juego se pierde.')) { acabado = true; location.reload() } }
addEventListener('beforeunload', e => { if (nos && !acabado) e.preventDefault() })
document.addEventListener('visibilitychange', () => { if (!document.hidden && nos) navigator.wakeLock?.request('screen').catch(() => {}) })
window.importar = importar; pintar()
