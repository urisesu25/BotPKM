// Mensajes entre la página y el juego. Del juego llegan por la consola; al juego van en archivos numerados de una carpeta que está en memoria.
// Tipos: J, la sala de amigos (salas-pc.js); T, escribir un texto; A, hasta qué archivo ha leído el juego.
import {puente} from './salas-pc.js'
import {$} from './comun.js'
export function canal(FS) {
  for (const d of ['/sistema', '/sistema/mkxp-z', '/sistema/mkxp-z/canal']) try { FS.mkdir(d) } catch {}
  let n = 0, leidos = 0, borrados = 0, cola = [], reloj, trozos = {}
  const F = Uint8Array.of(10, 70, 78), donde = i => '/sistema/mkxp-z/canal/' + i
  function soltar() {
    reloj = undefined; if (!cola.length) return
    if (n - leidos > 40) { if (cola.length > 300) cola = cola.filter(x => x[0] !== 'J' || x[1][0] !== 'Y'); reloj = setTimeout(soltar, 200); return }      // el juego está parado: las posiciones viejas ya no sirven
    const t = cola.map(([k, d]) => k + d.length + ' ' + d).join(''), b = new Uint8Array(t.length + 3); for (let i = 0; i < t.length; i++) b[i] = t.charCodeAt(i)
    b.set(F, t.length); cola = []; FS.writeFile(donde(n++), b)
  }
  const mandar = (tipo, t) => { cola.push([tipo, t]); reloj ??= setTimeout(soltar, 12) }
  const sala = puente(t => mandar('J', t))
  function pedirTexto(t) {
    const [titulo, minimo, maximo, inicial] = new TextDecoder().decode(Uint8Array.from(t, c => c.charCodeAt(0))).split('\t'), v = $('ventanaTexto'), e = $('texto')
    $('tituloTexto').textContent = titulo || 'Escribe un nombre'; e.maxLength = +maximo || 20; e.minLength = +minimo; e.required = +minimo > 0; e.value = inicial || ''
    for (const x of ['keydown', 'keyup', 'keypress']) v['on' + x] = k => k.stopPropagation()
    v.oncancel = k => { if (+minimo > 0) k.preventDefault() }
    v.onclose = () => mandar('T', String.fromCharCode(...new TextEncoder().encode(e.value.trim())))
    v.showModal(); e.focus(); e.select()
  }
  return {prisa: si => mandar('V', si ? '2' : '1'), llega(l) {                                       // «número último tipo+base64»; un mensaje largo viene en varios trozos
    const m = l.match(/^(\d+) ([01]) (.)([A-Za-z0-9+/=]*)/); if (!m) return
    const t = (trozos[m[1]] || '') + m[4]; if (m[2] === '0') { trozos[m[1]] = t; return }
    delete trozos[m[1]]; const d = atob(t)
    if (m[3] === 'J') sala(d); else if (m[3] === 'T') pedirTexto(d)
    else if (m[3] === 'A') { leidos = +d; while (borrados < leidos - 1) try { FS.unlink(donde(borrados++)) } catch {} }
  }}
}
