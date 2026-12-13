// Entrada de reserva para los días de fútbol (en Render, fuera de Cloudflare).
// Durante los partidos de LaLiga, las operadoras españolas bloquean direcciones de Cloudflare
// y la web normal no carga. Este programa reenvía todo a la web de siempre: la página, las salas y el resto.
// No guarda nada: todos acaban en las mismas salas, entren por donde entren.
// Además contesta en /futbol si ahora hay bloqueos (lo mira en hayahora.futbol), para el bot de Discord.
import http from 'node:http'
import {Readable} from 'node:stream'
import {WebSocketServer, WebSocket} from 'ws'

const DESTINO = 'botpkm.pokeamigos.workers.dev'
const PUERTO = process.env.PORT || 10000

// ------------------------------------------------------------------ ¿hay fútbol?
// Los datos de hayahora.futbol pesan unos 6 MB: se miran como mucho cada 2 minutos y se guarda solo la respuesta
let futbol = {bloqueo: false, ips: 0, cuando: 0}, mirando = null
async function mirarFutbol() {
  try {
    const r = await fetch('https://hayahora.futbol/estado/data.json', {headers: {'user-agent': 'botpkm-espejo'}, signal: AbortSignal.timeout(20000)})
    if (!r.ok) throw new Error('estado ' + r.status)
    const d = await r.json()
    const fresco = Date.now() - Date.parse(String(d.lastUpdate).replace(' ', 'T')) < 30 * 60 * 1000
    const ips = new Set()
    for (const e of d.data || []) { const u = e.stateChanges?.at(-1); if (u?.state) ips.add(e.ip) }
    futbol = {bloqueo: fresco && ips.size > 0, ips: ips.size, cuando: Date.now()}
  } catch (e) {
    console.error('No se pudo mirar si hay fútbol:', e.message)
    futbol = {...futbol, cuando: Date.now()}          // se vuelve a intentar dentro de 2 minutos
  }
}
async function estadoFutbol() {
  if (Date.now() - futbol.cuando > 2 * 60 * 1000 && !mirando) mirando = mirarFutbol().finally(() => { mirando = null })
  if (futbol.cuando === 0 && mirando) await mirando   // la primera vez se espera a tener el dato
  return futbol
}

// ------------------------------------------------------------------ la página y lo demás
const QUITAR = new Set(['host', 'origin', 'referer', 'connection', 'upgrade', 'content-length', 'transfer-encoding', 'x-forwarded-for', 'x-forwarded-host', 'x-forwarded-proto', 'true-client-ip', 'cf-connecting-ip'])
const servidor = http.createServer(async (q, s) => {
  try {
    const u = new URL(q.url, 'http://x')
    if (u.pathname === '/futbol') {
      const f = await estadoFutbol()
      s.writeHead(200, {'content-type': 'application/json', 'cache-control': 'no-store', 'access-control-allow-origin': '*'})
      return s.end(JSON.stringify({bloqueo: f.bloqueo, ips: f.ips, hace: f.cuando ? Math.round((Date.now() - f.cuando) / 1000) : null}))
    }
    const cab = {}
    for (const [k, v] of Object.entries(q.headers)) if (!QUITAR.has(k)) cab[k] = v
    const conCuerpo = q.method !== 'GET' && q.method !== 'HEAD'
    const r = await fetch('https://' + DESTINO + u.pathname + u.search, {method: q.method, headers: cab, body: conCuerpo ? Readable.toWeb(q) : undefined, duplex: 'half', redirect: 'manual'})
    const fuera = {}
    r.headers.forEach((v, k) => { if (!['content-encoding', 'content-length', 'transfer-encoding', 'connection'].includes(k)) fuera[k] = v })
    if (fuera.location) fuera.location = fuera.location.replace('https://' + DESTINO, '')    // que siga por esta misma entrada
    s.writeHead(r.status, fuera)
    if (r.body && q.method !== 'HEAD') Readable.fromWeb(r.body).pipe(s); else s.end()
  } catch (e) {
    console.error('Fallo al reenviar', q.url, e.message)
    if (!s.headersSent) s.writeHead(502, {'content-type': 'text/plain; charset=utf-8'})
    s.end('No se ha podido llegar a la web. Prueba otra vez en un momento.')
  }
})

// ------------------------------------------------------------------ salas (WebSocket): un túnel con la web de siempre
const codigo = c => (c === 1000 || (c >= 3000 && c <= 4999)) ? c : 1011
const wss = new WebSocketServer({noServer: true, perMessageDeflate: false})
servidor.on('upgrade', (q, socket, cabeza) => {
  wss.handleUpgrade(q, socket, cabeza, cliente => {
    const fuera = new WebSocket('wss://' + DESTINO + q.url, {perMessageDeflate: false})
    const cola = []                                    // lo que llega antes de que la otra punta esté lista
    const cerrar = (w, c, r) => { if (w.readyState <= 1) try { w.close(codigo(c), String(r || '').slice(0, 120)) } catch { w.terminate() } }
    cliente.on('message', (d, bin) => fuera.readyState === 1 ? fuera.send(d, {binary: bin}) : cola.push([d, bin]))
    fuera.on('open', () => { for (const [d, bin] of cola.splice(0)) fuera.send(d, {binary: bin}) })
    fuera.on('message', (d, bin) => { if (cliente.readyState === 1) cliente.send(d, {binary: bin}) })
    cliente.on('close', (c, r) => cerrar(fuera, c, r))
    fuera.on('close', (c, r) => cerrar(cliente, c, r))
    cliente.on('error', () => cerrar(fuera, 1011))
    fuera.on('error', () => cerrar(cliente, 1011))
  })
})

servidor.listen(PUERTO, () => console.log('Entrada de reserva escuchando en el puerto', PUERTO))
