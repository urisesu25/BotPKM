// Capa de avisos para OBS: recibe los canjes y los ensena de uno en uno. En un navegador normal, obs.html#...&demo ensena ejemplos
const $ = i => document.getElementById(i), [ver, ...extra] = location.hash.slice(1).split('&'), demo = extra.includes('demo'), soloEquipo = extra.includes('equipo')
if (soloEquipo) document.body.classList.add('equipo')
const limpio = soloEquipo && extra.includes('limpio')
const jugador = +(extra.find(x => /^jugador\d$/.test(x)) || 'jugador0').slice(7)      // &jugador1, &jugador2: el equipo de otro de la sala (0: el mio)
if (limpio) document.body.classList.add('limpio')
const bola = '<circle cx="24" cy="24" r="20" fill="#fff" stroke="#111" stroke-width="3"/><path d="M4 24a20 20 0 0 1 40 0z" fill="#e8453c" stroke="#111" stroke-width="3"/><circle cx="24" cy="24" r="6" fill="#fff" stroke="#111" stroke-width="3"/>'
const DIBUJO = {
  balls: bola,
  pocion: '<path d="M18 6h12v6h4v8l4 4v18H12V22l6-4z" fill="#b48cf2" stroke="#111" stroke-width="3" stroke-linejoin="round"/><path d="M25 24v12M19 30h12" stroke="#fff" stroke-width="4"/>',
  curar: '<rect x="5" y="5" width="38" height="38" rx="9" fill="#fff" stroke="#111" stroke-width="3"/><path d="M24 12v24M12 24h24" stroke="#e8453c" stroke-width="8"/>',
  vida: '<path d="M24 42C8 30 4 22 6 14c3-9 14-9 18 0 4-9 15-9 18 0 2 8-2 16-18 28z" fill="#ff5d73" stroke="#111" stroke-width="3" stroke-linejoin="round"/>',
  golpe: '<path d="M27 3 9 27h12l-4 18 22-26H26z" fill="#ffd75e" stroke="#111" stroke-width="3" stroke-linejoin="round"/>',
  encuentro: '<path d="M21 5h7l-1 25h-5z" fill="#ffd75e" stroke="#111" stroke-width="3" stroke-linejoin="round"/><circle cx="24.5" cy="39" r="4.5" fill="#ffd75e" stroke="#111" stroke-width="3"/>',
  horda: [[-9, 8], [9, 8], [0, -7]].map(([x, y]) => `<g transform="translate(${12 + x} ${12 + y}) scale(.5)">${bola}</g>`).join(''),
  matar: '<path d="M8 22a16 16 0 1 1 32 0c0 6-3 9-6 11v8H14v-8c-3-2-6-5-6-11z" fill="#fff" stroke="#111" stroke-width="3"/><circle cx="17" cy="23" r="4.5"/><circle cx="31" cy="23" r="4.5"/><path d="M20 35v6M24 35v6M28 35v6" stroke="#111" stroke-width="2"/>',
}
const TEXTO = {
  balls: () => 'regala 5 Poké Balls', pocion: () => 'regala una Superpoción', curar: () => 'cura a todo el equipo', vida: x => /vidas$/.test(x) ? '¡da una vida! ' + x[0].toUpperCase() + x.slice(1) : `revive a ${x}`,
  golpe: x => `deja a ${x} con 1 PS`, encuentro: () => '¡manda un salvaje!', horda: x => `¡manda una horda de ${x}!`, matar: x => `ha matado a ${x}`,
}
const MALAS = ['golpe', 'encuentro', 'horda', 'matar'], cola = []
let ocupado = false, ctx
function tono(notas, forma) {                                  // en OBS suena solo; en un navegador normal hace falta haber pulsado antes
  try {
    ctx ||= new AudioContext()
    notas.forEach((f, i) => { const o = ctx.createOscillator(), g = ctx.createGain(), t = ctx.currentTime + i * .11; o.type = forma; o.frequency.value = f; g.gain.setValueAtTime(.12, t); g.gain.exponentialRampToValueAtTime(.001, t + .25); o.connect(g).connect(ctx.destination); o.start(t); o.stop(t + .26) })
  } catch {}
}
const espera = ms => new Promise(r => setTimeout(r, ms))
async function sigue() {
  if (ocupado) return
  ocupado = true
  for (let m; (m = cola.shift());) {
    const mala = m.t === 'condena' || MALAS.includes(m.que), que = m.t === 'condena' ? 'matar' : m.que
    if (!DIBUJO[que]) continue
    $('aviso').className = m.t === 'no' ? 'no' : mala ? 'mala' : ''
    $('aviso').querySelector('svg').innerHTML = DIBUJO[que]
    $('quien').textContent = String(m.quien).slice(0, 30)
    const x = String(m.texto || '').slice(0, 60)
    $('que').textContent = m.t === 'condena' ? `condena a ${x}` : m.t === 'no' ? `canje anulado: ${x}` : TEXTO[que](x)
    await espera(30)
    $('aviso').classList.add('sale')
    if (m.t !== 'no') mala ? tono([392, 311, 233, 175], 'square') : tono([523, 659, 784, 1047], 'triangle')
    await espera(cola.length > 3 ? 2500 : 5000)
    $('aviso').classList.remove('sale')
    await espera(650)
  }
  ocupado = false
}
function condena(m) {
  const d = document.createElement('div'), b = document.createElement('b'), fin = Date.now() + Math.min(600, +m.seg || 60) * 1000
  d.className = 'condena'; d.append(String(m.texto).slice(0, 12), b); $('condenas').append(d)
  const pinta = () => { const s = Math.max(0, Math.ceil((fin - Date.now()) / 1000)); b.textContent = `${s / 60 | 0}:${String(s % 60).padStart(2, '0')}`; if (!s) { clearInterval(r); setTimeout(() => d.remove(), 1500) } }, r = setInterval(pinta, 250)
  pinta()
}
// ------------------------------------------------------------------ barra del equipo
const SPR = 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/'
function equipo(l) {
  const b = $('barra'); if (!b) return
  if (!b.children.length) for (let i = 0; i < 6; i++) b.insertAdjacentHTML('beforeend', '<div class="hueco"><div class="bola"></div><div class="nv"></div><div class="nv2"></div><div class="vida"><i></i></div><b class="estado"></b></div>')
  ;[...b.children].forEach((h, i) => {
    const p = l[i], img = h.querySelector('img')
    h.className = 'hueco' + (p ? ' lleno' : '') + (p && !p.n ? ' huevo' : '') + (p?.caido || (p && p.max && !p.ps) ? ' caido' : '')
    const es = h.querySelector('.estado'), e = p && p.ps > 0 && !p.caido && p.estado || ''         // PAR, DOR, ENV, QUE, CON
    es.textContent = e; es.className = 'estado ' + e
    if (!p) { img?.remove(); return }
    const huevo = !p.n, clave = huevo ? 'huevo' : p.n + (p.vario ? 's' : '')
    if (h.dataset.clave !== clave) {
      h.dataset.clave = clave; img?.remove()
      const im = new Image(); im.alt = ''
      const quieta = SPR + (p.vario ? 'shiny/' : '') + p.n + '.png'
      im.src = huevo ? SPR + 'egg.png' : p.n <= 649 ? SPR + 'versions/generation-v/black-white/animated/' + (p.vario ? 'shiny/' : '') + p.n + '.gif' : quieta
      im.onerror = () => { if (!huevo && im.src !== quieta) im.src = quieta; else im.remove() }
      h.querySelector('.bola').append(im)
    }
    if (limpio) { h.querySelector('.nv').textContent = huevo ? 'Huevo' : (p.mote || '').slice(0, 12); h.querySelector('.nv2').textContent = huevo ? '' : `Nv. ${p.nv}` }
    else h.querySelector('.nv').textContent = huevo ? 'Huevo' : `${p.mote ? p.mote.slice(0, 12) + ' ' : ''}Nv${p.nv}`
    const f = p.max ? p.ps / p.max : 0, v = h.querySelector('.vida i')
    v.style.width = Math.round(f * 100) + '%'; v.className = f <= .2 ? 'poca' : f <= .5 ? 'media' : ''
  })
}
equipo([])
function llega(m) {
  if (m.t === 'equipo') { if ((m.jugador || 0) === jugador && Array.isArray(m.l)) equipo(m.l); return }
  if (soloEquipo) return
 if (m.t === 'condena') condena(m); cola.push(m); if (cola.length > 30) cola.shift(); sigue() }
let intento = 0
function conectar() {
  const w = new WebSocket(`${location.protocol === 'https:' ? 'wss' : 'ws'}://${location.host}/avisos?ver=${ver}`)
  // Un toque cada 30 s. Si en 75 s no contesta nadie, la conexión se ha muerto sin avisar (pasa tras un corte o un rato
  // largo): se cierra y se abre otra. Si no, la capa se quedaba para siempre con lo último que le llegó
  let oido = Date.now()
  const p = setInterval(() => {
    if (w.readyState !== 1) return
    if (Date.now() - oido > 75000) { clearInterval(p); w.onclose = null; try { w.close() } catch {} conectar(); return }   // sin esperar a su cierre, que puede tardar
    w.send('ping')
  }, 30000)
  w.onopen = () => { intento = 0; oido = Date.now() }
  w.onmessage = ({data}) => { oido = Date.now(); if (data === 'pong') return; try { llega(JSON.parse(data)) } catch {} }
  w.onclose = () => { clearInterval(p); setTimeout(conectar, Math.min(30, 2 ** intento++) * 1000) }
}
if (/^[0-9a-f]{32}$/.test(ver)) conectar()
else if (!demo) $('falta').hidden = false
if (demo && soloEquipo) equipo([{n: 6, nv: 36, ps: 90, max: 110, mote: 'Charizard'}, {n: 25, nv: 30, ps: 10, max: 70, vario: true}, {n: 908, nv: 28, ps: 40, max: 80}, {n: 143, nv: 31, ps: 0, max: 150, caido: true}, {n: 0}])
else if (demo) [{t: 'canje', que: 'balls', quien: 'Ana'}, {t: 'canje', que: 'vida', quien: 'Luis', texto: 'Pikachu'}, {t: 'canje', que: 'horda', quien: 'Marta', texto: '3'}, {t: 'condena', quien: 'Pepe', texto: 'Charmander', seg: 60}].forEach(llega)
