// Los botones del móvil, los mismos que en los juegos de GBA (juego.js): tamaño, sitio y transparencia se guardan juntos
import {$, recuerda} from './comun.js'
const X2 = 10
let teclas = 0, toque = 0
export const mirarMando = () => { const t = teclas | toque; toque = 0; return t }
export const soltarMando = () => { teclas = toque = 0; document.querySelector('#mando .x2')?.classList.remove('activo') }
addEventListener('blur', soltarMando)
const ajusteMando = (() => { try { return JSON.parse(recuerda('mando') || '{}') } catch { return {} } })()
let moviendo = false
const atrapa = (el, e) => { try { el.setPointerCapture(e.pointerId) } catch {} }      // que el dedo siga siendo de ese boton aunque se salga
const vibra = () => { if (ajusteMando.vibra) navigator.vibrate?.(12) }
function pulsar(n) { teclas |= 1 << n; toque |= 1 << n; vibra() }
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
