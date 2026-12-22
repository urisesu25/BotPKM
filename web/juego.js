import {aleatorio, cual, NO_MURCIA} from './aleatorio.js'
import {CLASES, comoEs, sacarJuegos} from './archivos.js'
import {AZAR, CON_GEN, QUETZAL, REGIONES, leerCodigo, leerQuetzal, nuevoCodigo, reglasAzar, textoQuetzal} from './opciones.js'
import {Partidas, dueno} from './partidas.js'
import {Red, Presentes} from './red.js'
import {twitch, alDecir, copiaFuera, equipoCapa, equipoDe, companerosCapa} from './twitchpanel.js'
const $ = id => document.getElementById(id)
const q = new URLSearchParams(location.search)
const perfil = q.get('perfil') || ''                         // para abrir varias ventanas de prueba en el mismo navegador
const LUAS = ['web', 'arranque', 'inicio', 'letras', 'GBA-PK_parejas', 'parejas', 'quetzal', 'datos', 'nuzlocke', 'twitch', 'capsula']
const decir = t => { $('aviso').textContent = t }

// ------------------------------------------------------------------ almacen del navegador (juego y partidas)
const bd = new Promise((si, no) => {
  const r = indexedDB.open('pokemon' + perfil, 1)
  r.onupgradeneeded = () => r.result.createObjectStore('c')
  r.onsuccess = () => si(r.result); r.onerror = () => no(r.error)
})
const pide = async (modo, f) => { const t = (await bd).transaction('c', modo), r = f(t.objectStore('c')); return new Promise((si, no) => { t.oncomplete = () => si(r.result); t.onerror = t.onabort = () => no(t.error) }) }
const leer = k => pide('readonly', c => c.get(k)), guardar = (k, v) => pide('readwrite', c => c.put(v, k)), borrar = k => pide('readwrite', c => c.delete(k))
const hex = b => [...new Uint8Array(b)].map(x => x.toString(16).padStart(2, '0')).join('')

// ------------------------------------------------------------------ sala
const COLORES = ['rojo', 'azul', 'verde', 'amarillo'], LETRA = 'ravm'           // sitios 1-6, 7-12, 13-18 y 19-24.  La letra es la de los guiones
const colorDe = n => COLORES[Math.floor((n - 1) / 6)]
for (const [k, n0] of COLORES.map((c, i) => [c, i * 6])) for (let i = 1; i <= 6; i++) { const b = document.createElement('button'); b.dataset.p = n0 + i; document.querySelector('.equipo.' + k).append(b) }
const JUEGOS = {LGPIKA: 'LGPika', ROJOFUEGO: 'Rojo Fuego', QUETZAL: 'Quetzal', MURCIA: 'Pokémon Murcia'}
let op = leerCodigo(''), genSala = 0, tam = 2, equipos = 2, juegoSala = '', reglasQ = ''       // lo ultimo, elegido en la sala para todos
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
    if (m.t === 'estado') { jugadores = m.jugadores; genSala = m.gen || 0; tam = m.tam || 2; equipos = m.equipos || 2; reglasQ = m.quetzal || ''; corte = 0; const otro = (m.juego || '') !== juegoSala; juegoSala = m.juego || ''; if (puesto && !jugando && !jugadores[puesto]) puesto = 0; pintar(); mirarGen(); if (otro && !jugando) sacarJuego(); companerosCapa(jugadores, puesto) }
    else if (m.t === 'sentado') { puesto = m.puesto; nombre = m.nombre; if (m.sorteo) decir('¡Sorteo hecho! Te ha tocado el equipo ' + colorDe(m.puesto) + '.'); pintar(); w.send(JSON.stringify({t: 'tiene', tiene: tiene()})); if (jugando) w.send('{"t":"jugando"}') }
    else if (m.t === 'equipo') equipoDe(m.de, m.s)
    else if (m.t === 'nopuede') decir(m.k === 'equipos' ? 'Hay alguien sentado en un equipo que desaparecería. Que se cambie de sitio primero.' : m.k === 'tam' ? 'Hay alguien sentado en un hueco que desaparecería. Que se cambie de sitio primero.' : 'No se puede cambiar mientras alguien está jugando.')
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
  puesto = 0; genSala = 0; tam = 2; equipos = 2; reglasQ = ''; jugadores = {}; pintar()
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
  if (nuevos.length) lua(`_presentes("${[...todos].filter(n => !nuevos.includes(parseInt(n, 36))).join('')}")`)
  ultimos = todos; lua(`_presentes("${todos}")`)
}
setInterval(presentes, 1000)
function pintar() {
  for (const b of document.querySelectorAll('[data-p]')) {
    const j = jugadores[b.dataset.p]
    b.hidden = (b.dataset.p - 1) % 6 >= tam
    b.parentNode.hidden = (b.dataset.p - 1) / 6 >= equipos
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
  $('numEq').textContent = equipos; $('menosEq').disabled = !puesto || equipos <= 2; $('masEq').disabled = !puesto || equipos >= 4
  $('retar').textContent = equipos > 2 ? 'Retar a otro equipo' : 'Retar al otro equipo'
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
$('menosEq').onclick = () => { decir(''); ajuste('equipos', equipos - 1) }
$('masEq').onclick = () => { decir(''); ajuste('equipos', equipos + 1) }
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
  if (op.azar && tipo === 'MURCIA') { const no = AZAR.filter(x => op[x.id] && NO_MURCIA.includes(x.id)).map(x => x.nombre.toLowerCase()); if (no.length) l.push('En Pokémon Murcia esto no cambia: ' + no.join('; ') + '.') }
  if (op.nuz) l.push('Nuzlocke: el Pokémon que cae no vuelve a luchar, y solo cuenta una captura por zona.')
  if (op.sorteo) l.push('Equipos por sorteo: apuntaos todos y pulsad «Sortear equipos».')
  if (op.azar || op.nuz) l.push('Esta sala tiene su propia partida, aparte de la normal. Guarda el enlace para seguir otro día.')
  $('reglas').replaceChildren(...l.map(t => { const x = document.createElement('li'); x.textContent = t; return x }))
  $('comoSitio').textContent = (op.sorteo ? '' : 'Elige tu sitio. ') + 'Los del mismo equipo lucháis juntos contra los entrenadores. Para luchar contra otro equipo hay un botón durante la partida. Con + y − elegís cuántos equipos hay (de 2 a 4).'
}

// ------------------------------------------------------------------ juego y partida guardada
let rom, sello, sav, tipo, cajon = ''                          // cajon: la lista de partidas que toca (la del juego o, si es aleatorio o Nuzlocke, la de la sala)
const partidas = new Partidas(leer, guardar, borrar, () => pide('readonly', c => c.getAllKeys()))
async function miAzar() {                                    // la clave de su mundo: sala y nombre la primera vez, y ya no cambia aunque cambie de nombre
  const k = 'azar' + cajon
  let c = await leer(k)
  if (!c) await guardar(k, c = codigo + '/' + $('nombre').value.replace(/[^A-Za-z0-9]/g, '').toUpperCase())
  return c
}
async function mirarPartida() {
  const c = cajon = sello + (op.azar || op.nuz ? '-' + codigo : '')
  await partidas.abrir(c, codigo)
  if (c !== cajon) { await mirarPartida(); return }
  pintarPartidas()
  if ((op.azar || op.nuz) && tipo === 'QUETZAL') decir('En Quetzal, el Nuzlocke y el modo aleatorio se eligen más abajo, en «Reglas de Quetzal».')
  else if ((op.azar || op.nuz) && !tipo) decir('Con este juego no funcionan el Nuzlocke ni el modo aleatorio de la sala.')
}
const hace = t => { const d = new Date(t), dias = Math.round((new Date().setHours(0, 0, 0, 0) - new Date(t).setHours(0, 0, 0, 0)) / 864e5); return (dias === 0 ? 'hoy' : dias === 1 ? 'ayer' : 'el ' + d.toLocaleDateString('es-ES', {day: 'numeric', month: 'long'})) + ' a las ' + d.toLocaleTimeString('es-ES', {hour: '2-digit', minute: '2-digit'}) }
function pintarPartidas() {
  const l = [...partidas.lista].sort((a, b) => b.cuando - a.cuando), elige = id => { partidas.actual = id; pintarPartidas() }
  const boton = (t, f) => { const b = document.createElement('button'); b.className = 'suave'; b.textContent = t; b.onclick = f; return b }
  $('tusPartidas').hidden = !rom
  const como = (x, sala) => { const o = leerCodigo(sala || ''); return [tipo === 'QUETZAL' ? x.nuzQ && 'Nuzlocke' : sala && o.nuz && 'Nuzlocke', tipo !== 'QUETZAL' && sala && o.azar && 'Aleatorio'].filter(Boolean) }
  const fila = (x, f, mia, propia) => {                      // x: la partida, o nada para empezar una nueva
    const li = document.createElement('li'), b = document.createElement('button'), t = document.createElement('span'), d = document.createElement('small')
    b.className = 'partida' + (mia ? ' mio' : ''); if (propia) b.setAttribute('aria-pressed', mia); b.onclick = f
    if (x?.foto) { const i = document.createElement('img'); i.src = x.foto; i.alt = ''; b.append(i) }
    t.textContent = x ? x.titulo || (x.quien || 'Partida') + (x.con ? ' con ' + x.con : '') : 'Partida nueva'
    d.textContent = x ? [...como(x, propia ? cajon.split('-').slice(1).join('-') : x.suelta ? '' : x.sala), x.nota, x.cuando > 1 && (x.nota ? 'Añadida ' : 'Guardada ') + hace(x.cuando), x.sala && 'Sala ' + x.sala].filter(Boolean).join(' · ') : 'Empiezas de cero. Las otras no se tocan.'
    t.append(d); b.append(t); li.append(b)
    return li
  }
  $('partidas').replaceChildren(...[...l, null].map(x => {
    const mia = partidas.actual === (x?.id || null), li = fila(x, () => elige(x?.id || null), mia, true)
    if (x && mia) {
      const f = document.createElement('div'); f.className = 'fila'
      f.append(boton('Cambiar nombre', async () => { const n = prompt('¿Cómo se llama esta partida?', x.titulo || ''); if (n !== null) { await partidas.llamar(x.id, n.trim().slice(0, 40)); pintarPartidas() } }))
      f.append(boton('Descargar', async () => bajar((await partidas.datos(x.id)).sav)))
      if (x.antes) f.append(boton('Volver a la copia anterior' + (x.antes > 1 ? ' (' + hace(x.antes) + ')' : ''), async () => { await partidas.volver(x.id); pintarPartidas() }))
      f.append(boton('Borrar', async () => { if (confirm('¿Borro esta partida para siempre? No se puede recuperar.')) { await partidas.quitar(x.id); pintarPartidas() } }))
      li.append(f)
    }
    return li
  }))
  $('deOtras').hidden = !partidas.otras.length
  $('otras').replaceChildren(...partidas.otras.map(x => fila(x, () => { entrar(x.sala); scrollTo(0, 0) }, false)))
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
  tipo = cual(datos); $('juego').textContent = 'Listo: ' + (JUEGOS[tipo] || titulo); $('juego').title = titulo; pintarGen(); verOpciones()
  await mirarPartida()
  listo()
}
async function sacarJuego() {                                // el juego de la sala, si este navegador ya lo tiene
  const j = juegoSala, r = j && await leer('rom' + j)
  if (j !== juegoSala || jugando || (j && rom && tipo === j)) { listo(); return }
  if (r) await ponerJuego(r.datos, r.titulo)
  else if (j) { rom = tipo = null; $('juego').textContent = 'Este navegador aún no tiene ' + JUEGOS[j] + '. Añádelo una vez y ya está.'; $('tusPartidas').hidden = true }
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
          if (!confirm('Ya tienes otra versión de ' + JUEGOS[k] + '. ¿La cambio por ' + n + '?\nLas partidas guardadas van con cada versión: con la nueva empezarás de cero.')) continue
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
  const f = $('sav').files[0]; $('sav').value = ''
  if (!f || jugando) return
  const d = new Uint8Array(await f.arrayBuffer())
  if (d.length < 0x8000 || d.length > 0x20100 || !dueno(d)) { decir('Ese archivo no es una partida guardada de este juego.'); return }
  await partidas.traer(d, 'Del archivo ' + f.name); pintarPartidas()
  decir('Partida añadida y elegida. Las que ya tenías siguen en la lista.')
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
let dudosa, nuzAhora, guardadaA = 0, enPausa = false              // enPausa: hubo un combate de legendario y desde entonces solo guarda el jugador
function conEso() {                                          // lo que acompana a la partida: rivales ganados ayudando, y la lista del Nuzlocke
  const r = {}
  try { r.hechos = M.FS.readFile('hechos.txt') } catch {}
  try { r.habs = M.FS.readFile('habilidades.txt') } catch {}
  if (nuzAhora) r.nuz = nuzAhora
  return r
}
async function apuntar(s, eso) {
  copiaFuera(s)
  const con = Object.entries(jugadores).filter(([n, j]) => +n !== puesto && j?.nombre).map(([, j]) => j.nombre).join(', ')
  let foto
  try { foto = lienzo.canvas.toDataURL('image/webp', .8) } catch {}
  try { await partidas.apuntar({sav: s, ...eso}, {sala: codigo, cuando: Date.now(), ...(con && {con}), ...(foto && {foto})}); guardadaA = Date.now(); verGuardada() } catch (e) { console.error(e); $('guardada').textContent = '¡No se ha podido guardar! Descarga la partida.' }
}
const verGuardada = () => { if (enPausa) { $('guardada').textContent = 'Legendario: guarda tú'; return } if (guardadaA) { const m = Math.floor((Date.now() - guardadaA) / 60000); $('guardada').textContent = m ? `Guardada hace ${m} min` : 'Guardada' } }
async function vigilarPartida() {                            // si la guarda el desde el menu del juego: cuando lleva dos vueltas sin cambiar
  const s = copiaGuardada()
  if (iguales(sav, s)) { dudosa = null; return }
  if (!iguales(dudosa, s)) { dudosa = s; return }
  sav = s; dudosa = null; enPausa = false
  if (!s.every(x => x === 255)) await apuntar(s, conEso())
}
// Ademas se guarda sola cada minuto, cuando el jugador esta por el mapa sin nada a medias (lo hace guarda.js aparte, sin parar el juego)
let ayudante, pedida = null, ultima = 0
function prepararGuarda(juego) {
  if (comoEs(tipo, sello) !== 1) return
  ayudante = new Worker('guarda.js')
  ayudante.onerror = e => { console.warn('guarda', e.message); ayudante = null; pedida?.si(null); pedida = null }
  ayudante.onmessage = ({data: d}) => {
    if (d.error) console.warn('guarda', d.error)
    if (!pedida) return
    const p = pedida; pedida = null
    if (d.sav && p.apunta) apuntar(d.sav, p.eso).then(() => p.si(d.sav)); else p.si(d.sav || null)
  }
  const copia = juego.slice(), f = tipo === 'MURCIA' && pregunta('MPPareja and MPPareja.guardarMapa and (MPPareja.guardarMapa .. "," .. MPPareja.guardarTodo)')
  ayudante.postMessage({rom: copia, tipo, funciones: f && f !== 'nil' ? f.split(',').map(Number) : null}, [copia.buffer])         // Murcia: las dice su ficha
}
let dicho = ''
const pregunta = s => { dicho = ''; lua('_log("@dice "..tostring(' + s + '))'); return dicho }
function guardarAhora(apunta = true) {                       // la partida de este momento, o null si ahora no se puede
  if (!ayudante || !jugando) return Promise.resolve(null)
  if (pedida) { if (apunta) pedida.apunta = true; return pedida.fin }
  const cb = +pregunta('Duo.momento()')
  if (!cb) return Promise.resolve(null)
  const estado = M.FS.readFile('momento'), p = pedida = {eso: conEso(), apunta}
  p.fin = new Promise(si => { p.si = si })
  ultima = Date.now()
  ayudante.postMessage({estado, cb}, [estado.buffer])
  return p.fin
}
setInterval(() => { if (!jugando) return; verGuardada(); if (!enPausa && Date.now() - ultima > 60000) guardarAhora() }, 1000)
addEventListener('visibilitychange', () => { if (document.hidden && jugando && !enPausa && Date.now() - ultima > 5000) guardarAhora() })
$('salvar').onclick = async () => {
  $('salvar').blur()
  const bien = await guardarAhora()
  if (bien) { enPausa = false; verGuardada() }
  orden('@aviso ' + (bien ? 'Partida guardada.' : ayudante ? 'Ahora no se puede: sal al mapa, sin menús ni combates, y prueba otra vez.' : 'Con esta versión del juego, guarda desde el menú del propio juego.'))
}
function bajar(s) {
  const a = document.createElement('a')
  a.href = URL.createObjectURL(new Blob([s])); a.download = $('juego').title.replace(/\.gba$/i, '') + '.sav'
  a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 5000)
}
$('bajar').onclick = async () => {
  $('bajar').blur()
  let s = await guardarAhora(!enPausa)                       // en pausa se descarga, pero no pisa la guardada
  if (!s) {
    s = (await partidas.datos())?.sav
    if (!s) { orden('@aviso Todavía no hay nada guardado. Sal al mapa y prueba otra vez.'); return }
    orden('@aviso Te descargas la última copia guardada, ' + hace(partidas.una().cuando) + '. Para la de ahora mismo, sal al mapa y prueba otra vez.')
  }
  bajar(s)
}

// ------------------------------------------------------------------ emulador
export const lua = s => M.ccall('web_lua', 'number', ['string'], [s])
const pon = b => { const p = M._malloc(b.length); M.HEAPU8.set(b, p); return p }
function crc32(d) {                                         // la del juego sin cambiar: con ella se reconoce el Pokemon Murcia aunque sea aleatorio
  const t = new Uint32Array(256)
  for (let n = 0; n < 256; n++) { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xEDB88320 ^ c >>> 1 : c >>> 1; t[n] = c }
  let c = -1
  for (let i = 0; i < d.length; i++) c = t[(c ^ d[i]) & 255] ^ c >>> 8
  return ((c ^ -1) >>> 0).toString(16).toUpperCase().padStart(8, '0')
}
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
    const reglas = tipo === 'LGPIKA' || tipo === 'ROJOFUEGO' || tipo === 'MURCIA', clave = op.distinto && reglas ? await miAzar() : codigo, juego = op.azar && reglas ? aleatorio(rom, clave, op) : rom
    const mia = await partidas.datos() || {}
    sav = mia.sav
    if (op.nuz && reglas) { if (mia.nuz) M.FS.writeFile('nuzlocke.txt', nuzAhora = mia.nuz); $('nuz').hidden = false }
    if (mia.hechos) M.FS.writeFile('hechos.txt', mia.hechos)
    if (mia.habs) M.FS.writeFile('habilidades.txt', mia.habs)
    M.FS.writeFile('huellas.sum', huellas(juego))
    const s = sav || new Uint8Array(0x20000).fill(255)
    if (M._web_abrir(pon(juego), juego.length, pon(s), s.length, 48000)) throw Error('no arranca')
    lua(`${juego !== rom && tipo === 'MURCIA' ? `CRC_ORIGINAL="${crc32(rom)}" ` : ''}GENERACION=${genUsada = gen()} REGLASQ="${reglasQ || textoQuetzal(0, () => undefined)}" NUZLOCKE=${op.nuz && reglas} NOMBRE_JUGADOR="${nombre}" Duo={yo=${puesto}, juntos=${juntos}, ip="sala", archivo="${sello + (op.distinto && reglas ? clave : '')}", huellas="huellas.sum"} dofile("arranque.lua")`)
    M._web_enganchar()
    prepararGuarda(juego)
  } catch (e) { console.error(e); decir('No se ha podido abrir el juego. Recarga la página y prueba otra vez.'); return }
  lienzo = $('pantalla').getContext('2d'); img = lienzo.createImageData(240, 160)
  window.M = M; window.lua = lua
  jugando = true; ultima = Date.now() - 30000; twitch.juega(lua)
  $('sala').hidden = true; $('partidaVista').hidden = false
  ws.send('{"t":"jugando"}'); mirarGen()
  antes = performance.now()
  const r = new Worker('reloj.js'); r.onmessage = tic           // sigue aunque la pestana este tapada
  setInterval(vigilarPartida, 1500)
  requestAnimationFrame(dibujar)
}
const carteles = []
alDecir(t => orden('@aviso ' + t))
function orden(t) {                                          // avisos de los guiones a la pagina
  if (t.startsWith('@dice ')) dicho = t.slice(6)
  else if (t === '@lucha') { lucha = true; puedeX2 = false }
  else if (t === '@mapa' || t === '@mapa2') { lucha = false; puedeX2 = t === '@mapa2' }
  else if (t.startsWith('@aviso ')) { carteles.push(t.slice(7)); if (carteles.length === 1) cartel() }
  else if (t === '@poniendoreglas') { poniendo = true; tapa('Poniendo las reglas de la sala…') }
  else if (t === '@listoreglas') { poniendo = false; setTimeout(() => { if (!poniendo) tapa('') }, 500) }
  else if (t.startsWith('@equipo')) { const s = t.slice(8); miEquipoTxt = s; equipoCapa(s); if (puesto && ws?.readyState === 1) ws.send(JSON.stringify({t: 'equipo', s})) }      // y a la sala, para las capas de los demas
  else if (t.startsWith('@tw')) twitch.oye(t)
  else if (t.startsWith('@reto')) avisoReto(t)
  else if (t === '@legendario') { enPausa = true; verGuardada(); orden('@aviso ¡Legendario! Ya no se guarda solo. Cuando acabes, guarda tú con «Guardar» o desde el menú del juego.') }
  else if (t.startsWith('@unirse')) avisoUnirse(t)
  else if (t.startsWith('@trato ')) avisoTrato(t)
  else if (t === '@huir') cuadro('¿Os rendís? Ganará el otro equipo', [['No, seguimos', '', () => cuadro()], ['Sí, nos rendimos', '', () => { lua('Duo.elegir(3)'); cuadro() }]], () => cuadro())
  else if (t === '@aliado') {                                  // en el combate en equipo, el cursor esta en el companero
    const no = () => { lua('Duo.aliado(false)'); cuadro() }
    cuadro('⚠ ¡CUIDADO! Vas a atacar a tu compañero. ¿Seguro?', [['Sí, atacarle', '', () => { lua('Duo.aliado(true)'); cuadro() }], ['No', 'Elijo otro objetivo', no]], no)
    $('cuadro').classList.add('grande'); $('cuadro').querySelectorAll('button')[1].focus()
  }
  else if (t === '@espero') { $('turno').textContent = 'Esperando a que elija el otro equipo…'; $('turno').hidden = false }
  else if (t === '@yaestan') $('turno').hidden = true
  else if (t.startsWith('@nuz ')) {
    const i = t.indexOf('\n'), [, n, z] = t.slice(0, i).split(' ')
    $('nuz').textContent = `Nuzlocke: ${n} ${n === '1' ? 'caído' : 'caídos'}, ${z} ${z === '1' ? 'zona usada' : 'zonas usadas'}`
    $('nuz').title = 'Caídos: ' + ([...t.matchAll(/^c \d+ (.*)$/gm)].map(x => x[1]).join(', ') || 'ninguno')
    nuzAhora = t.slice(i + 1); partidas.apuntar({nuz: nuzAhora}, {}).catch(() => {})
  }
}
// ------------------------------------------------------------------ equipo contra equipo
// Se juega con los menus del propio juego. La pagina solo pregunta si se acepta el reto y si de verdad se rinden, en un cuadro que se maneja con las mismas teclas
let poniendo = false, atras = null, desde = 0      // desde: cuando salio el cuadro (quien venia pulsando A para pasar los textos no debe contestar sin querer)
const tapa = t => { $('tapa').textContent = t; $('tapa').hidden = !t }
function cuadro(titulo, ops, volver) {                       // ops: [texto, detalle, funcion].  Sin nada: lo cierra
  if ($('cuadro').hidden && titulo) desde = performance.now()
  $('cuadro').hidden = !titulo; atras = volver || null
  $('cuadro').classList.remove('grande')
  if (!titulo) { $('cuadro').replaceChildren(); return }
  const h = document.createElement('h4'), d = document.createElement('div'); h.textContent = titulo; d.className = 'ops'
  for (const [t, det, f] of ops) { const b = document.createElement('button'), s = document.createElement('small'); b.textContent = t; if (det) { s.textContent = det; b.append(s) } b.disabled = !f; b.onclick = f; d.append(b) }
  $('cuadro').replaceChildren(h, d); teclas = toque = 0
  d.querySelector('button:not(:disabled)')?.focus()
}
function teclaCuadro(k, repetida) {                          // true: esa pulsacion era para el cuadro
  if ($('cuadro').hidden) return false
  if (k < 2 && (repetida || performance.now() - desde < 700)) { if (!repetida) desde = performance.now() - 300; return true }      // hay que dejar de pulsar un momento
  const l = [...$('cuadro').querySelectorAll('button:not(:disabled)')], i = Math.max(0, l.indexOf(document.activeElement)), mueve = {4: 1, 5: -1, 6: -2, 7: 2}[k]
  if (mueve) l[Math.min(l.length - 1, Math.max(0, i + mueve))]?.focus()
  else if (k === 0) l[i]?.click()
  else if (k === 1) atras?.()
  return true
}
// ------------------------------------------------------------------ intercambios (lo lleva parejas.lua: Duo.ofrecer, Duo.responder, Duo.confirmar)
let miEquipoTxt = '', cajaTrato, tratoMio = ''
const misPokemon = () => miEquipoTxt.split(';').filter(Boolean).map(e => { const [, nv, , , , vc, mote] = e.split(','); return mote === 'Huevo' ? 'Huevo' : `${mote} Nv ${nv}${vc === '1' ? ' ✨' : ''}` })
const luaTxt = s => JSON.stringify(String(s).replace(/["\\\n\r]/g, ''))
function cuadroTrato(titulo, ops, volver) { cuadro(titulo, ops, volver); cajaTrato = $('cuadro').firstChild }
$('trueque').onclick = () => {
  $('trueque').blur()
  const otros = Object.keys(jugadores).filter(n => +n !== puesto && jugadores[n].jugando)
  if (!otros.length) return orden('@aviso No hay nadie más jugando en la sala para intercambiar.')
  if (!misPokemon().length) return orden('@aviso Espera un momento: aún no se ve tu equipo.')
  const cerrar = () => cuadro()
  const elegir = (n, regalo) => cuadro(regalo ? `¿Qué Pokémon le regalas a ${jugadores[n].nombre}?` : `¿Qué Pokémon le ofreces a ${jugadores[n].nombre}?`,
    [...misPokemon().map((d, i) => [d, '', () => { tratoMio = d; lua(`Duo.ofrecer(${n}, ${i + 1}, ${regalo}, ${luaTxt(d)})`); cuadro(); orden(`@aviso Se lo hemos preguntado a ${jugadores[n].nombre}. Espera su respuesta…`) }]), ['Cancelar', '', cerrar]], cerrar)
  const modo = n => cuadro(`¿Qué quieres hacer con ${jugadores[n].nombre}?`, [['Cambiar un Pokémon', 'Le ofreces uno tuyo y elige cuál te da', () => elegir(n, false)], ['Regalar un Pokémon', 'Para un amigo que se ha quedado sin Pokémon', () => elegir(n, true)], ['Cancelar', '', cerrar]], cerrar)
  if (otros.length === 1) modo(otros[0])
  else cuadro('¿Con quién quieres intercambiar?', [...otros.map(n => [jugadores[n].nombre, 'Equipo ' + colorDe(+n), () => modo(n)]), ['Cancelar', '', cerrar]], cerrar)
}
function avisoTrato(t) {
  const [, o, n, r, ...resto] = t.split(' '), desc = resto.join(' '), quien = jugadores[n]?.nombre || 'Tu amigo'
  if (o === 'oferta' && r === '1') {
    const no = () => { lua('Duo.responder(-1, "")'); cuadro() }
    cuadroTrato(`🎁 ${quien} te regala ${desc}. ¿Lo aceptas?`, [['Sí, gracias', 'Va a tu equipo', () => { lua('Duo.responder(0, "")'); cuadro() }], ['No', '', no]], no)
  }
  else if (o === 'oferta') {
    const no = () => { lua('Duo.responder(-1, "")'); cuadro() }
    cuadroTrato(`🔄 ${quien} te ofrece ${desc}. ¿Qué le das a cambio?`, [...misPokemon().map((d, i) => [d, '', () => { lua(`Duo.responder(${i + 1}, ${luaTxt(d)})`); cuadro(); orden(`@aviso Esperando a que ${quien} confirme el cambio…`) }]), ['No, gracias', '', no]], no)
  }
  else if (o === 'confirma') {
    const no = () => { lua('Duo.confirmar(false)'); cuadro() }
    cuadroTrato(`🔄 ${quien} te da ${desc} por tu ${tratoMio}. ¿Hacemos el cambio?`, [['Sí, cambiar', '', () => { lua('Duo.confirmar(true)'); cuadro() }], ['No', '', no]], no)
  }
  else if (o === 'fin') {
    if (cajaTrato && $('cuadro').firstChild === cajaTrato) cuadro()
    cajaTrato = null
    const guarda = ' Guarda la partida para no perderlo.'
    const m = {hecho: '¡Intercambio hecho con ' + quien + '!' + guarda, regalado: 'Le has regalado el Pokémon a ' + quien + '.' + guarda, recibido: '¡' + quien + ' te ha regalado un Pokémon! Ya está en tu equipo.' + guarda,
      no: quien + ' ha dicho que no.', ocupado: quien + ' está ocupado ahora (en un combate, un menú o en otro intercambio). Probad cuando esté andando por el mapa.',
      ocupadoyo: 'Ahora no se puede: tienes que estar andando por el mapa, sin menús ni combates.', juego: quien + ' juega a otro juego: no podéis intercambiar.',
      lleno: quien + ' ya lleva 6 Pokémon: tiene que dejar uno en el PC antes.', llenoyo: 'Ya llevas 6 Pokémon: deja uno en el PC antes de aceptar.',
      cambio: 'Se ha cancelado el intercambio: algo cambió en el equipo antes de terminar. No se ha cambiado nada.', tarde: 'Se ha cancelado el intercambio: nadie contestó a tiempo.',
      lejos: quien + ' no está andando por el mapa ahora.', ya: 'Ya tienes otro intercambio a medias.', ultimo: 'No puedes regalar tu último Pokémon.', hueco: 'Ese Pokémon ya no está en tu equipo.'}[r]
    if (m) orden('@aviso ' + m)
  }
}
let cajaUnirse                                                // el titulo del cuadro "¿te unes?", para cerrarlo solo a el
function avisoUnirse(t) {
  const [o, n] = t.split(' '), quien = jugadores[n]?.nombre || 'Tu compañero'
  if (o === '@unirse') {
    const no = () => { lua('Duo.unirme(false)'); cuadro() }
    cuadro('⚔ ' + quien + ' ha empezado un combate. ¿Te unes?', [['Sí, me uno', 'Lucháis juntos en un combate doble', () => { lua('Duo.unirme(true)'); cuadro() }], ['Ahora no', 'Sigues jugando por tu cuenta', no]], no)
    cajaUnirse = $('cuadro').firstChild
  }
  else if (o === '@unirsefin') { if (cajaUnirse && $('cuadro').firstChild === cajaUnirse) cuadro(); cajaUnirse = null }
  else if (o === '@unirseno') orden('@aviso ' + quien + ' prefiere no unirse a este combate.')
  else if (o === '@unirsetarde') orden('@aviso ' + quien + ' no ha contestado a tiempo: el combate sigue sin su ayuda.')
}
function avisoReto(t) {
  const [o, n, c1, c2] = t.split(' '), quien = jugadores[n]?.nombre || 'Alguien', nom = c => COLORES[LETRA.indexOf(c)] || COLORES[0]
  if (o === '@reto') cuadro(quien + ' propone un combate: equipo ' + nom(c1 || 'r') + ' contra equipo ' + nom(c2 || 'a'), [['Aceptar', 'Es amistoso: no pierdes nada', () => { lua('Duo.aceptar(true)'); cuadro() }], ['Ahora no', '', () => { lua('Duo.aceptar(false)'); cuadro() }]])
  else if (o === '@retono') orden('@aviso ' + quien + ' no puede o no quiere luchar ahora.')
  else if (o === '@retoespero') orden('@aviso Se lo hemos preguntado a todos. El combate empieza cuando contesten.')
  else if (o === '@retoempieza') { cuadro(); $('rendirse').hidden = false; $('retar').hidden = true; }
  else if (o === '@retofin') { cuadro(); $('turno').hidden = true; $('rendirse').hidden = true; $('retar').hidden = false }
}
$('retar').onclick = () => {                                 // con mas de dos equipos, se elige contra cual (de los que tienen a alguien jugando)
  $('retar').blur()
  const mio = colorDe(puesto), otros = [...new Set(Object.keys(jugadores).filter(n => jugadores[n].jugando).map(colorDe))].filter(c => c && c !== mio)
  if (otros.length < 2) { lua(`Duo.retar(${otros.length ? `"${LETRA[COLORES.indexOf(otros[0])]}"` : ''})`); return }
  cuadro('¿Contra qué equipo?', [...otros.map(c => ['Equipo ' + c, '', () => { cuadro(); lua(`Duo.retar("${LETRA[COLORES.indexOf(c)]}")`) }]), ['Ahora no', '', () => cuadro()]], () => cuadro())
}
$('rendirse').onclick = () => { $('rendirse').blur(); if (confirm('¿Seguro? Si te rindes, gana el otro equipo.')) lua('Duo.elegir(3)') }
function cartel() {
  $('cartel').textContent = carteles[0]; $('cartel').hidden = false
  setTimeout(() => { carteles.shift(); if (carteles.length) cartel(); else $('cartel').hidden = true }, 6000)
}
let lucha = false, puedeX2 = false, vuelta = 0      // puedeX2: lo dice _prisa, en web.lua
const X2 = 10                                                // el boton de acelerar: va detras de los diez de la consola
const CUADRO = 1000 / 59.7275
let antes = 0, debe = 0, nuevo = false, teclas = 0, toque = 0, dentro = false      // toque: para que no se pierda una pulsacion muy corta
window.cuenta = {cuadros: 0, esperas: 0, peor: 0}
function tic() {
  if (!jugando || dentro) return
  dentro = true
  try {
    for (const [de, d] of entrada.splice(0)) { const p = pon(d); M._web_recibir(de, p, d.length); M._free(p) }
    if (++vuelta % 16 === 0) lua('_log(_prisa())')
    const ya = performance.now()
    const x2 = puedeX2 && ((teclas | mando(true)) >> X2 & 1) === 1
    debe = Math.min(debe + (ya - antes) / CUADRO * (x2 ? 2 : 1), 6); antes = ya
    while (debe >= 1) {
      if (window.programa) window.programa()
      if (M._web_cuadro((teclas | toque | mando() | (window.autoteclas || 0)) & 1023)) { cuenta.esperas++; break }
      toque = 0; debe--; nuevo = true; cuenta.cuadros++
      const n = M._web_sonido()
      if (son && n && !callado) { const p = M._web_audio() >> 1; const a = x2 ? mitad(M.HEAP16.subarray(p, p + n * 2)) : M.HEAP16.slice(p, p + n * 2); son.port.postMessage(a, [a.buffer]) }
    }
    echar()
    cuenta.peor = Math.max(cuenta.peor, performance.now() - ya)
  } finally { dentro = false }
}
function mitad(a) {                                          // a x2 sale el doble de sonido: se junta de dos en dos para que no se amontone
  const r = new Int16Array((a.length >> 2) * 2)
  for (let i = 0, k = 0; i < r.length; i += 2, k += 4) { r[i] = (a[k] + a[k + 2]) >> 1; r[i + 1] = (a[k + 1] + a[k + 3]) >> 1 }
  return r
}
function dibujar() {
  requestAnimationFrame(dibujar)
  if (!nuevo) return
  nuevo = false
  const p = M._web_video(); img.data.set(M.HEAPU8.subarray(p, p + 153600))
  for (let i = 3; i < 153600; i += 4) img.data[i] = 255
  lienzo.putImageData(img, 0, 0)
}

// ------------------------------------------------------------------ botones
const recuerda = (k, v) => { try { if (v === undefined) return localStorage[k]; localStorage[k] = v } catch {} }
let juntos = recuerda('juntos' + perfil) !== 'no'          // false: ni llamo a mi equipo a mis combates ni entro en los suyos
function pintarJuntos() {
  $('juntos').textContent = 'Luchar en equipo: ' + (juntos ? 'sí' : 'no')
  $('juntos').title = juntos ? 'Cuando empiezas un combate, a tus compañeros les sale la pregunta de si se unen (y a ti, cuando lo empiezan ellos)' : 'Luchas tú solo: no llamas a tu equipo ni te llaman a sus combates'
}
$('juntos').onclick = () => {
  juntos = !juntos; recuerda('juntos' + perfil, juntos ? 'si' : 'no'); pintarJuntos(); $('juntos').blur()
  try { lua(`Duo.juntos=${juntos}`) } catch {}
  orden('@aviso ' + (juntos ? 'Luchar en equipo: sí. Cuando empieces un combate, tu equipo podrá unirse.' : 'Luchar en equipo: no. Tus combates son solo tuyos y no te llamarán a los de tu equipo.'))
}
pintarJuntos()
const BOTONES = [[6, 'Arriba'], [7, 'Abajo'], [5, 'Izquierda'], [4, 'Derecha'], [0, 'Botón A (aceptar, hablar)'], [1, 'Botón B (cancelar, correr)'], [3, 'START (menú)'], [2, 'SELECT'], [9, 'L'], [8, 'R'], [X2, 'Acelerar x2 (mantener)']]
const DE_SERIE = [['KeyX', 'X'], ['KeyZ', 'Z'], ['Backspace', 'Retroceso'], ['Enter', 'Intro'], ['ArrowRight', '→'], ['ArrowLeft', '←'], ['ArrowUp', '↑'], ['ArrowDown', '↓'], ['KeyS', 'S'], ['KeyA', 'A'], ['Space', 'Espacio']]
const NOMBRES = {' ': 'Espacio', Enter: 'Intro', Backspace: 'Retroceso', Shift: 'Mayús', Control: 'Ctrl', Alt: 'Alt', AltGraph: 'Alt Gr', Tab: 'Tabulador', CapsLock: 'Bloq Mayús', Delete: 'Supr', Insert: 'Insertar', Home: 'Inicio', End: 'Fin', PageUp: 'Re Pág', PageDown: 'Av Pág', ArrowRight: '→', ArrowLeft: '←', ArrowUp: '↑', ArrowDown: '↓', Dead: 'Tilde'}
let mias = DE_SERIE, MAPA = {}, espera = -1                   // mias[boton] = [tecla, nombre].  espera: boton al que se le esta cambiando la tecla
try { const m = JSON.parse(recuerda('teclas') || 'null'); if (m?.length === X2) m.push([['Space', 'Espacio'], ['KeyC', 'C'], ...DE_SERIE].find(t => !m.some(x => x[0] === t[0])) || ['KeyV', 'V']); if (m?.length === X2 + 1 && m.every(x => typeof x[0] === 'string' && typeof x[1] === 'string')) mias = m } catch {}      // las guardadas antes de haber x2 tenian una menos
function verTeclas() {
  MAPA = Object.fromEntries(mias.map(([c], i) => [c, i]))
  const n = i => mias[i][1]
  $('teclas').textContent = `Moverse: ${n(6)} ${n(7)} ${n(5)} ${n(4)} · Botón A: ${n(0)} · Botón B: ${n(1)} · START: ${n(3)} · SELECT: ${n(2)} · L: ${n(9)} · R: ${n(8)} · Acelerar x2: mantén ${n(X2)}`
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
addEventListener('keydown', e => { if (jugando && !$('ventanaTeclas').open && e.code in MAPA) { e.preventDefault(); if (MAPA[e.code] === X2) { teclas |= 1 << X2; return } if (teclaCuadro(MAPA[e.code], e.repeat)) return; teclas |= 1 << MAPA[e.code]; toque |= 1 << MAPA[e.code] } })
addEventListener('keyup', e => { if (jugando && !$('ventanaTeclas').open && e.code === 'Space' && MAPA.Space === X2) e.preventDefault(); if (e.code in MAPA) teclas &= ~(1 << MAPA[e.code]) })
addEventListener('blur', () => { teclas = 0; document.querySelector('#mando .x2')?.classList.remove('activo') })
// ------------------------------------------------------------------ mando del movil
const ajusteMando = (() => { try { return JSON.parse(recuerda('mando') || '{}') } catch { return {} } })()
let moviendo = false
const atrapa = (el, e) => { try { el.setPointerCapture(e.pointerId) } catch {} }      // que el dedo siga siendo de ese boton aunque se salga
const vibra = () => { if (ajusteMando.vibra) navigator.vibrate?.(12) }
function pulsar(n) { if (teclaCuadro(n)) return; teclas |= 1 << n; toque |= 1 << n; vibra() }
for (const b of document.querySelectorAll('[data-k]')) {
  const n = +b.dataset.k, k = 1 << n
  b.onpointerdown = e => {
    e.preventDefault()
    if (moviendo) return
    if (n === X2) { if (e.pointerType === 'mouse' && !b.closest('#mando')) teclas |= k; else { teclas ^= k; b.classList.toggle('activo', !!(teclas & k)); vibra() } return }      // en el movil, x2 se queda puesto hasta volver a tocarlo
    atrapa(b, e); b.classList.add('pulsado'); pulsar(n)
  }
  b.onpointerup = b.onpointercancel = () => { b.classList.remove('pulsado'); if (n !== X2) teclas &= ~k }
  b.oncontextmenu = e => e.preventDefault()
}
{ // la cruceta: un solo dedo que se puede deslizar, con diagonales
  const c = document.querySelector('#mando .cruz'), DIR = [[4, 0], [4, 7], [7, 0], [5, 7], [5, 0], [5, 6], [6, 0], [4, 6]]      // derecha, abajo-derecha, abajo... (bits: 4 der, 5 izq, 6 arriba, 7 abajo)
  let dedo = null, puestas = 0
  const poner = m => {
    const nuevas = m & ~puestas
    teclas = teclas & ~(0xF0 & ~m) | m; puestas = m
    for (let n = 4; n < 8; n++) if (nuevas & 1 << n) { teclas &= ~(1 << n); pulsar(n) }
    c.classList.toggle('pulsada', !!m)
  }
  const mirar = e => {
    const r = c.getBoundingClientRect(), x = e.clientX - r.left - r.width / 2, y = e.clientY - r.top - r.height / 2
    if (Math.hypot(x, y) < r.width * .12) { poner(0); return }
    const d = DIR[Math.round(Math.atan2(y, x) / (Math.PI / 4) + 8) % 8]
    poner(d.reduce((t, n) => n ? t | 1 << n : t, 0))
  }
  c.onpointerdown = e => { e.preventDefault(); if (moviendo || dedo !== null) return; dedo = e.pointerId; atrapa(c, e); mirar(e) }
  c.onpointermove = e => { if (e.pointerId === dedo) mirar(e) }
  c.onpointerup = c.onpointercancel = e => { if (e.pointerId !== dedo) return; dedo = null; poner(0) }
  c.oncontextmenu = e => e.preventDefault()
}
function aplicarMando() {
  const m = $('mando'), a = ajusteMando
  m.style.setProperty('--t', (a.tam || 100) / 100)
  if (a.opa) m.style.setProperty('--o', a.opa / 100); else m.style.removeProperty('--o')
  m.classList.toggle('zurdo', !!a.zurdo)
  for (const p of m.querySelectorAll('.pieza')) { const [x, y] = a.sitio?.[p.dataset.g] || [0, 0]; p.style.setProperty('--x', x + 'px'); p.style.setProperty('--y', y + 'px') }
  $('mTam').value = a.tam || 100; $('mTamVer').textContent = (a.tam || 100) + ' %'
  $('mOpa').value = a.opa || 100; $('mOpaVer').textContent = (a.opa || 100) + ' %'
  $('mZurdo').checked = !!a.zurdo; $('mVibra').checked = !!a.vibra
}
const guardarMando = () => { recuerda('mando', JSON.stringify(ajusteMando)); aplicarMando() }
$('ajusteMando').onclick = () => { teclas = 0; $('ventanaMando').showModal() }
$('mCerrar').onclick = () => $('ventanaMando').close()
$('mTam').oninput = () => { ajusteMando.tam = +$('mTam').value; guardarMando() }
$('mOpa').oninput = () => { ajusteMando.opa = +$('mOpa').value; guardarMando() }
$('mZurdo').onchange = () => { ajusteMando.zurdo = $('mZurdo').checked; guardarMando() }
$('mVibra').onchange = () => { ajusteMando.vibra = $('mVibra').checked; guardarMando(); vibra() }
$('mDeSerie').onclick = () => { for (const k in ajusteMando) delete ajusteMando[k]; guardarMando() }
$('mMover').onclick = () => { $('ventanaMando').close(); moviendo = true; teclas = 0; $('mando').classList.add('moviendo'); $('finMover').hidden = false; $('ajusteMando').hidden = true }
$('finMover').onclick = () => { moviendo = false; $('mando').classList.remove('moviendo'); $('finMover').hidden = true; $('ajusteMando').hidden = false; guardarMando() }
for (const p of document.querySelectorAll('#mando .pieza')) p.addEventListener('pointerdown', e => {      // mover: arrastrar la pieza
  if (!moviendo) return
  e.preventDefault(); e.stopPropagation()
  const g = p.dataset.g, [x0, y0] = ajusteMando.sitio?.[g] || [0, 0], sx = e.clientX, sy = e.clientY
  atrapa(p, e)
  p.onpointermove = ev => { (ajusteMando.sitio ||= {})[g] = [Math.round(x0 + ev.clientX - sx), Math.round(y0 + ev.clientY - sy)]; aplicarMando() }
  p.addEventListener('pointerup', () => { p.onpointermove = null; if (g === 'cruz') p.onpointermove = cruzMueve }, {once: true})
}, true)
const cruzMueve = document.querySelector('#mando .cruz').onpointermove
aplicarMando()
{ // la flechita: esconde el menu de debajo del juego. En vertical se ve si no se ha escondido; tumbado, solo si se abre
  const tumbado = matchMedia('(orientation:landscape)'), v = $('partidaVista'), f = $('plegar')
  const ver = () => { const abierto = tumbado.matches ? v.classList.contains('abierto') : !v.classList.contains('plegado'); f.textContent = abierto ? '▲' : '▼'; f.setAttribute('aria-label', abierto ? 'Ocultar el menú' : 'Ver el menú'); f.setAttribute('aria-expanded', abierto) }
  v.classList.toggle('plegado', recuerda('plegado') === '1')
  f.onclick = () => { if (tumbado.matches) v.classList.toggle('abierto'); else recuerda('plegado', v.classList.toggle('plegado') ? '1' : '0'); f.blur(); ver() }
  tumbado.addEventListener?.('change', ver); ver()
}
let mandoAntes = 0
function mando(soloMirar) {                                  // soloMirar: sin dar por leidas las pulsaciones
  let t = 0
  for (const g of navigator.getGamepads?.() || []) if (g) {
    const b = i => g.buttons[i]?.pressed, x = g.axes[0] || 0, y = g.axes[1] || 0
    t |= (b(0) && 1) | (b(1) || b(2) ? 2 : 0) | (b(8) && 4) | (b(9) && 8) | (b(15) || x > .5 ? 16 : 0) | (b(14) || x < -.5 ? 32 : 0) | (b(12) || y < -.5 ? 64 : 0) | (b(13) || y > .5 ? 128 : 0) | (b(5) && 256) | (b(4) && 512) | (b(7) && 1 << X2)
  }
  if (soloMirar) return t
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
