// El panel de Twitch de la pagina: conectar el canal, precios, probar, cola y enlace para OBS. Lo que habla con Twitch esta en twitch.js
import {Twitch, CANJES, APLICACION} from './twitch.js'
const K = 'twitch', el = (t, p = {}, ...h) => { const e = Object.assign(document.createElement(t), p); e.append(...h); return e }
const leer = () => { try { return JSON.parse(localStorage[K]) } catch { return null } }, guardar = d => { try { localStorage[K] = JSON.stringify(d) } catch {} }
let decir = () => {}
export const alDecir = f => { decir = f }

// ------------------------------------------------------------------ hilo con la capa de OBS
const llave = () => { let k = null; try { k = localStorage.twitchCapa ||= [...crypto.getRandomValues(new Uint8Array(16))].map(x => x.toString(16).padStart(2, '0')).join('') } catch {} return k }
const huella = async t => [...new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(t)))].slice(0, 16).map(x => x.toString(16).padStart(2, '0')).join('')
let hilo = null, porMandar = []
function capa(m) {
  const t = JSON.stringify(m)
  if (hilo?.readyState === 1) { hilo.send(t); return }
  porMandar.push(t); if (porMandar.length > 20) porMandar.shift()
  if (hilo?.readyState === 0 || !llave()) return
  const w = hilo = new WebSocket(`${location.protocol === 'https:' ? 'wss' : 'ws'}://${location.host}/avisos?llave=${llave()}`)
  w.onopen = () => { for (const x of porMandar.splice(0)) w.send(x) }
}
// El equipo, para la barra de la capa de OBS. Solo si se usa la capa (se ha copiado su enlace o mandado un aviso de prueba) o Twitch esta conectado
// Con varias pestanas del mismo navegador (misma llave de la capa), solo la primera manda los equipos a la capa;
// si se cierra, la siguiente toma el relevo. Asi no se pisan los equipos al probar con pestanas
let duena = !navigator.locks
navigator.locks?.request('capa-obs-equipos', () => { duena = true; orden = []; companerosCapa(jugadoresYa, puestoYa); return new Promise(() => {}) })
const usaCapaYa = () => { if (!duena) return false; let usa = false; try { usa = !!(localStorage.twitchObs || localStorage.twitchCapa) } catch {} return usa || twitch.conectado }      // twitchCapa: ya se copio el enlace alguna vez
const listaEquipo = t => t ? t.split(';').map(x => { const [n, nv, ps, max, caido, vario, ...mote] = x.split(','); return {n: +n, nv: +nv, ps: +ps, max: +max, caido: caido === '1', estado: /^[A-Z]{3}$/.test(caido) ? caido : '', vario: vario === '1', mote: mote.join(',')} }) : []
export function equipoCapa(t) {
  if (usaCapaYa()) capa({t: 'equipo', l: listaEquipo(t)})
}
// Los equipos de los demas de la sala, para la capa con &jugador1, &jugador2...
// Orden: primero los de mi mismo color (rojo, azul, verde o amarillo) y luego los demas, cada grupo por numero de sitio
const otros = {}
let orden = [], jugadoresYa = {}, puestoYa = 0
const color = n => Math.floor((n - 1) / 6)
function ordenar() {
  return Object.keys(jugadoresYa).map(Number).filter(n => n !== puestoYa && jugadoresYa[n].conectado)
    .sort((a, b) => (color(a) !== color(puestoYa)) - (color(b) !== color(puestoYa)) || a - b)
}
export function equipoDe(de, s) {             // llega cada vez que cambia y cada 10 s
  otros[de] = s
  const k = orden.indexOf(de)
  if (k >= 0 && usaCapaYa()) capa({t: 'equipo', jugador: k + 1, l: listaEquipo(s)})
}
export function companerosCapa(jugadores, puesto) {   // con cada cambio en la sala: si cambia quien es Jugador 1, 2... se repinta todo
  jugadoresYa = jugadores || {}; puestoYa = puesto
  const nuevo = ordenar()
  if (nuevo.join() === orden.join()) return
  const cuantos = Math.max(nuevo.length, orden.length)
  orden = nuevo
  if (usaCapaYa()) for (let k = 0; k < cuantos; k++) capa({t: 'equipo', jugador: k + 1, l: listaEquipo(otros[orden[k]] || '')})
}
export const twitch = new Twitch({leer, guardar, capa, decir: t => decir(t), ver: () => pintar()})
window.twitch = twitch
addEventListener('pagehide', () => twitch.cerrarAlSalir())
addEventListener('pageshow', e => { if (e.persisted) twitch.actualizar() })

// ------------------------------------------------------------------ copia de la partida en un archivo del ordenador, para programas que la leen (Nuzlocke Overlay)
// El navegador recuerda el archivo, pero puede pedir permiso otra vez al volver a entrar. Solo Chrome, Edge y parecidos saben hacerlo
let archivo = null, conPermiso = false, ultimaCopia = null, dichoCopia = ''
const caja = (modo, f) => new Promise((si, no) => { const o = indexedDB.open('copiafuera', 1); o.onupgradeneeded = () => o.result.createObjectStore('x'); o.onerror = () => no(o.error); o.onsuccess = () => { const r = f(o.result.transaction('x', modo).objectStore('x')); r.onsuccess = () => { o.result.close(); si(r.result) }; r.onerror = () => no(r.error) } })
export async function copiaFuera(s) {
  ultimaCopia = s
  if (!archivo || !conPermiso) return
  try { const w = await archivo.createWritable(); await w.write(s); await w.close(); dichoCopia = 'Última copia: ' + new Date().toLocaleTimeString('es-ES') } catch (e) { conPermiso = false; dichoCopia = 'No se ha podido escribir en el archivo. Vuelve a activarlo.' }
  pintar()
}
async function elegirArchivo() {
  try {
    if (archivo && !conPermiso) conPermiso = await archivo.requestPermission({mode: 'readwrite'}) === 'granted'
    else { archivo = await showSaveFilePicker({suggestedName: 'pokemon-web.sav', types: [{description: 'Partida', accept: {'application/octet-stream': ['.sav']}}]}); conPermiso = true; await caja('readwrite', c => c.put(archivo, 'archivo')) }
    if (conPermiso && ultimaCopia) await copiaFuera(ultimaCopia)
  } catch (e) { if (e.name !== 'AbortError') dichoCopia = 'No se ha podido usar ese archivo.' }
  pintar()
}

// ------------------------------------------------------------------ la ventana
const $ = {}
const v = el('dialog', {id: 'ventanaTwitch'}, el('h2', {textContent: 'Canjes de Twitch'}),
  el('p', {className: 'ayuda', textContent: 'Tus espectadores cambian los puntos del canal por ayudas o faenas en tu partida. Se aplican cuando estás andando por el mapa y solo te afectan a ti.'}),
  $.cuenta = el('div'), $.estado = el('p', {className: 'twEstado'}), $.cola = el('div'),
  el('h3', {textContent: 'Qué se puede canjear'}), $.lista = el('div', {className: 'twLista'}),
  el('h3', {textContent: 'Avisos en pantalla (OBS)'}),
  el('p', {className: 'ayuda', textContent: 'En OBS: Fuentes, +, Navegador. Pega este enlace y pon 1920 de ancho y 1080 de alto.'}),
  el('div', {className: 'fila'}, $.copiar = el('button', {className: 'suave', textContent: 'Copiar enlace para OBS'}), $.aviso = el('button', {className: 'suave', textContent: 'Mandar un aviso de prueba'})),
  el('h3', {textContent: 'Tu equipo en pantalla (Nuzlocke Overlay)'}),
  el('p', {className: 'ayuda'}, el('a', {href: 'https://github.com/pokejgameryt-ship-it/nuzlocke-overlay', target: '_blank', rel: 'noopener', textContent: 'Nuzlocke Overlay'}), ' es un programa aparte que enseña tu equipo en OBS. Elige aquí un archivo .sav y después ese mismo archivo en el programa: la web lo pone al día cada vez que se guarda la partida. No uses un archivo con una partida que quieras conservar: se escribe encima. Ese programa no entiende las partidas de Quetzal.'),
  el('div', {className: 'fila'}, $.archivo = el('button', {className: 'suave'}), $.copia = el('span')),
  $.pc = el('section', {id: 'twPC', hidden: true}, el('h3', {textContent: '¿Juegas al Murcia de ordenador (Game.exe)?'}),
    el('p', {className: 'ayuda', textContent: 'Ese no se abre en esta página, así que los canjes se ponen en el propio juego:'}),
    el('ol', {}, el('li', {}, 'Instala ', el('a', {href: 'https://nodejs.org/es', target: '_blank', rel: 'noopener', textContent: 'Node.js'}), ' (solo la primera vez).'),
      el('li', {}, el('a', {href: 'twitch-pc.zip', download: '', textContent: 'Descarga Twitch para tu juego (.zip)'}), ' y descomprímelo entero.'),
      el('li', {}, 'Abre ', el('b', {textContent: 'Instalar Twitch.bat'}), ' y elige la carpeta de tu juego.'),
      el('li', {}, 'Juega abriendo ', el('b', {textContent: 'Jugar con Twitch.bat'}), ', que estará en esa carpeta. Deja abierta la ventana negra.'),
      el('li', {textContent: 'La primera vez, esa ventana te da un código y un enlace para conectar tu canal. También enseña el enlace para OBS.'})),
    el('p', {className: 'ayuda', textContent: 'Para jugar con amigos, elige la carpeta «Pokemon Murcia con amigos». Sirve también para otros juegos de ordenador hechos con Pokémon Essentials que usen mkxp; si el tuyo no vale, el instalador te lo dice.'})),
  el('div', {className: 'fila'}, $.cerrar = el('button', {textContent: 'Listo'})))
v.setAttribute('aria-label', 'Canjes de Twitch')
v.addEventListener('keydown', e => e.stopPropagation())       // al escribir un precio no se mueve el personaje
v.addEventListener('keyup', e => e.stopPropagation())
document.body.append(v)
$.cerrar.onclick = () => v.close()
$.archivo.onclick = elegirArchivo
const usaCapa = () => { try { localStorage.twitchObs = '1' } catch {} }
$.aviso.onclick = () => usaCapa() || capa({t: 'canje', que: 'balls', quien: 'Prueba', texto: ''})
$.copiar.onclick = async () => {
  const t = `${location.origin}/obs#${await huella(llave())}`
  usaCapa()
  try { await navigator.clipboard.writeText(t); $.copiar.textContent = 'Copiado' } catch { prompt('Copia este enlace:', t) }
  setTimeout(() => { $.copiar.textContent = 'Copiar enlace para OBS' }, 2000)
}
const abrir = () => { $.pc.hidden = document.getElementById('cualJuego').value !== 'MURCIA'; pintar(); v.showModal() }
const boton = () => el('button', {className: 'suave', textContent: 'Twitch', onclick: e => { e.currentTarget.blur(); abrir() }})
document.getElementById('cambiarTeclas2').after(' ', Object.assign(boton(), {textContent: 'Canjes de Twitch'}))
document.getElementById('cambiarTeclas').after(boton())

for (const q in CANJES) {
  const c = CANJES[q], a = twitch.ajuste(q), id = 'tw_' + q
  const si = el('input', {type: 'checkbox', id, checked: a.si}), n = el('input', {type: 'number', min: 1, max: 1000000, value: a.coste}), p = el('button', {className: 'suave', textContent: 'Probar'})
  n.setAttribute('aria-label', 'Puntos: ' + c.titulo)
  const cambia = () => { const x = Math.min(1e6, Math.max(1, Math.round(+n.value) || c.coste)); n.value = x; twitch.d.precios[q] = {si: si.checked, coste: x}; twitch.guardar(); twitch.actualizar() }
  si.onchange = n.onchange = cambia
  p.onclick = () => twitch.probar(q)
  p.dataset.q = q
  $.lista.append(el('div', {className: c.mala ? 'mala' : 'buena'}, si, el('label', {htmlFor: id, textContent: c.titulo.replace('Pokémon: ', ''), title: c.texto}), n, p))
}
function pintar() {
  const t = twitch, c = []
  if (!t.app) c.push(el('p', {className: 'ayuda', textContent: 'La conexión con Twitch todavía no está dada de alta en esta web. Mientras tanto puedes probar los canjes y los avisos.'}))
  else if (t.codigo) c.push(el('p', {}, 'Entra en ', el('a', {href: /^https:\/\/([a-z]+\.)?twitch\.tv\//.test(t.codigo.enlace) ? t.codigo.enlace : 'https://www.twitch.tv/activate', target: '_blank', rel: 'noopener', textContent: 'twitch.tv/activate'}), ' con la cuenta de tu canal y comprueba que sale este código:'),
    el('p', {className: 'twCodigo', textContent: t.codigo.codigo}), el('button', {className: 'suave', textContent: 'Cancelar', onclick: () => t.cancelar()}))
  else if (!t.conectado) c.push(el('button', {textContent: 'Conectar mi canal', onclick: () => t.conectar()}))
  else c.push(el('div', {className: 'fila'}, el('span', {textContent: `Canal: ${t.d.nombre}${t.escucha ? t.lua ? '' : ' (los canjes se abren al empezar a jugar)' : t.sinPuntos ? ' (sin puntos del canal)' : ' (conectando…)'}`}),
    el('button', {className: 'suave', textContent: 'Desconectar', onclick: () => { if (confirm('Se quitarán de tu canal las recompensas de Pokémon y se devolverán los puntos pendientes. ¿Seguimos?')) t.desconectar() }})))
  if (t.lua) c.push(el('div', {className: 'fila'}, el('button', {className: 'suave', textContent: t.pausa ? 'Reanudar los canjes' : 'Parar los canjes', onclick: () => t.pausar(!t.pausa)})))
  $.cuenta.replaceChildren(...c)
  $.estado.textContent = t.estado; $.estado.hidden = !t.estado
  const l = [...t.actual ? [t.actual] : [], ...t.cola]
  $.cola.replaceChildren(...l.length ? [el('h3', {textContent: 'En espera'}), ...l.slice(0, 10).map(x => el('div', {className: 'fila'}, el('span', {textContent: `${x.quien}: ${CANJES[x.que].titulo.replace('Pokémon: ', '')}${x.nombre ? ' (' + x.nombre + ')' : ''}`}),
    ...x === t.actual ? [] : [el('button', {className: 'suave', textContent: x.prueba ? 'Quitar' : 'Devolver los puntos', onclick: () => t.devolver(x)})])), ...l.length > 10 ? [el('p', {className: 'ayuda', textContent: `y ${l.length - 10} más`})] : []] : [])
  const sabe = 'showSaveFilePicker' in window
  $.archivo.disabled = !sabe; $.archivo.textContent = !sabe ? 'Solo en Chrome o Edge' : !archivo ? 'Elegir archivo' : conPermiso ? 'Cambiar de archivo' : 'Volver a activar la copia'
  $.copia.textContent = dichoCopia || (archivo ? archivo.name : '')
  for (const b of $.lista.querySelectorAll('button')) { b.disabled = !t.lua; b.title = t.lua ? '' : 'Empieza a jugar para probarlo' }
}
pintar()
caja('readonly', c => c.get('archivo')).then(async a => { if (a && !archivo) { archivo = a; conPermiso = await a.queryPermission({mode: 'readwrite'}) === 'granted'; pintar() } }).catch(() => {})
if (APLICACION && twitch.conectado) twitch.empezar()
