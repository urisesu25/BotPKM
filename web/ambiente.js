// Fondo con vida y música. Solo fuera del juego: al empezar la partida se para la música y se quita el fondo.
const DE = 'https://pokeprimos.netlify.app/'
const CANCIONES = ['Battle_ Gym Leader - Remix Cover.mp3', 'POKEMON THEME REMIX _ GAMING MUSIC.mp3', 'Pokémon Songs.mp3']
const recuerda = {
  get si() { try { return localStorage.getItem('musica') === 'si' } catch { return false } },
  set si(v) { try { localStorage.setItem('musica', v ? 'si' : 'no') } catch {} }
}

const capa = document.createElement('div')
capa.id = 'ambiente'; capa.setAttribute('aria-hidden', 'true')
for (let i = 0; i < (innerWidth < 700 ? 6 : 12); i++) {
  const b = document.createElement('img'), t = 22 + Math.random() * 34, dura = 18 + Math.random() * 20
  b.src = 'bola-mini.webp'; b.alt = ''; b.width = b.height = t
  b.style.cssText = `left:${Math.random() * 96}%;animation-duration:${dura}s;animation-delay:${-Math.random() * dura}s;--dx:${Math.random() * 160 - 80}px;--giro:${Math.random() < .5 ? '-' : ''}${360 + Math.random() * 360}deg`
  capa.append(b)
}

const audio = new Audio(), boton = document.createElement('button')
audio.preload = 'none'; audio.volume = .25
boton.id = 'musica'; boton.type = 'button'
let cual = 0, fallos = 0
const rotulo = t => { boton.innerHTML = '♫<span></span>'; boton.lastChild.textContent = ' ' + t; boton.title = t; boton.setAttribute('aria-label', t) }
const pintar = () => { const suena = !audio.paused; rotulo(suena ? 'Quitar música' : 'Poner música'); boton.classList.toggle('suena', suena) }
const poner = () => { if (!audio.src) audio.src = DE + encodeURIComponent(CANCIONES[cual]); return audio.play() }
const siguiente = () => { cual = (cual + 1) % CANCIONES.length; audio.src = DE + encodeURIComponent(CANCIONES[cual]); audio.play().catch(() => {}) }
audio.onplay = audio.onpause = pintar
audio.onplaying = () => { fallos = 0 }
audio.onended = siguiente
audio.onerror = () => { if (audio.src && ++fallos < CANCIONES.length) siguiente(); else { audio.pause(); rotulo('La música no carga') } }
boton.onclick = () => { if (audio.paused) { recuerda.si = true; poner().catch(() => {}) } else { recuerda.si = false; audio.pause() } }
pintar()

const partida = document.getElementById('partidaVista')
const jugando = () => partida && !partida.hidden
function ajustar() {
  const j = jugando()
  document.body.classList.toggle('fuera', !j); capa.hidden = boton.hidden = j
  if (j) audio.pause()
}
document.body.prepend(capa); document.body.append(boton)
ajustar()
if (partida) new MutationObserver(ajustar).observe(partida, {attributes: true, attributeFilter: ['hidden']})

// El navegador no deja sonar nada hasta el primer toque. Si la dejaste puesta, vuelve con él.
if (recuerda.si) poner().catch(() => addEventListener('pointerdown', e => { if (recuerda.si && !jugando() && !boton.contains(e.target)) poner().catch(() => {}) }, {once: true}))
