// Servidor en Cloudflare: la pagina (carpeta web), las salas y el bot de Discord. No guarda juegos ni partidas: solo hace de cartero.
import {DurableObject} from 'cloudflare:workers'
import {discord, preparar} from './discord.js'

const CODIGO = /^(?=.{4,15}$)[A-Z0-9]{1,8}(-[A-Z0-9]{1,6})?$/
export default {
  async fetch(q, env) {
    const u = new URL(q.url)
    if (u.pathname === '/sala') {
      const codigo = (u.searchParams.get('codigo') || '').toUpperCase()
      if (q.headers.get('Upgrade') !== 'websocket') return new Response('Solo para el juego', {status: 426})
      const o = q.headers.get('Origin')
      if (o && new URL(o).host !== u.host) return new Response('No', {status: 403})
      if (!CODIGO.test(codigo)) return new Response('Codigo', {status: 400})
      return env.SALAS.get(env.SALAS.idFromName(codigo)).fetch(q)
    }
    if (u.pathname === '/avisos') {                  // capa de OBS.  ?llave=: quien juega y manda.  ?ver=: la capa, que solo mira
      if (q.headers.get('Upgrade') !== 'websocket') return new Response('Solo para el juego', {status: 426})
      const o = q.headers.get('Origin'), llave = u.searchParams.get('llave')
      if (o && new URL(o).host !== u.host) return new Response('No', {status: 403})
      const ver = llave ? await huella(llave) : u.searchParams.get('ver') || ''
      if (!/^[0-9a-f]{32}$/.test(ver)) return new Response('Codigo', {status: 400})
      return env.AVISOS.get(env.AVISOS.idFromName(ver)).fetch(q)
    }
    if (u.pathname === '/discord' && q.method === 'POST') return discord(q, env, u.origin)
    if (u.pathname === '/preparar-bot' && q.method === 'GET') return preparar(env, u.origin)
    return env.ASSETS.fetch(q)
  },
  // Cada 10 minutos: un toque a la entrada de reserva (espejo/servidor.js, en Render) para que no se duerma.
  // Render apaga lo gratis tras 15 minutos sin visitas y luego tarda un minuto en despertar.
  async scheduled(e, env, ctx) {
    const espejo = (env.ESPEJO || '').replace(/\/$/, '')
    if (espejo) ctx.waitUntil(fetch(espejo + '/futbol', {signal: AbortSignal.timeout(60000)}).catch(() => {}))
  },
}
const huella = async t => [...new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(t)))].slice(0, 16).map(x => x.toString(16).padStart(2, '0')).join('')
// Lleva los avisos de los canjes de Twitch desde la pagina de quien juega hasta su capa de OBS. No guarda nada. Con el enlace de la capa solo se puede mirar
export class Avisos extends DurableObject {
  constructor(ctx, env) { super(ctx, env); ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair('ping', 'pong')) }
  fetch(q) {
    if (this.ctx.getWebSockets().length >= 10) return new Response('Demasiados', {status: 429})
    const [suyo, mio] = Object.values(new WebSocketPair())
    this.ctx.acceptWebSocket(mio, [new URL(q.url).searchParams.has('llave') ? 'manda' : 'mira'])
    return new Response(null, {status: 101, webSocket: suyo})
  }
  webSocketMessage(ws, d) {
    if (typeof d !== 'string' || d.length > 1000 || !this.ctx.getTags(ws).includes('manda')) return
    for (const w of this.ctx.getWebSockets('mira')) try { w.send(d) } catch {}
  }
  webSocketClose(ws) { try { ws.close() } catch {} }
}
// Lo que se elige en la sala, igual para todos.  tam: huecos por equipo.  equipos: cuantos colores (2 a 4).  juego: con cual se juega.  gen: Quetzal, hasta que generacion (0: lo que diga
// el codigo).  quetzal: sus reglas (una cifra por regla)
const VALE = {tam: v => [2, 3, 4, 6].includes(v), equipos: v => [2, 3, 4].includes(v), juego: v => ['', 'LGPIKA', 'ROJOFUEGO', 'QUETZAL', 'MURCIA'].includes(v), gen: v => Number.isInteger(v) && v >= 1 && v <= 9, quetzal: v => typeof v === 'string' && /^([0-3][0-9a-z]{75})?$/.test(v)}
const SITIOS = Array.from({length: 24}, (_, i) => i + 1)     // 1 a 6, equipo rojo; 7 a 12, azul; 13 a 18, verde; 19 a 24, amarillo. Se usan los primeros de cada uno
const ORDEN = Array.from({length: 24}, (_, i) => (i % 4) * 6 + (i >> 2) + 1)      // al sentarse sin elegir: el primero de cada equipo, luego el segundo...
const TIENE = v => /^[012]{3}$/.test(v) ? v : ''                // que juegos tiene cada uno en su navegador (ver web/archivos.js)
const limpio = x => String(x || '').replace(/[^A-Za-z0-9]/g, '').slice(0, 16)

export class Sala extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env)
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair('ping', 'pong'))
    this.puestos = {}                                // 1..24: {ws, nombre, llave, jugando, desde}
    this.aj = {tam: 2, equipos: 2, juego: '', gen: 0, quetzal: ''}
    ctx.blockConcurrencyWhile(async () => { const g = await ctx.storage.get('gen'); Object.assign(this.aj, g && {gen: g}, await ctx.storage.get('ajustes')) })
    for (const ws of ctx.getWebSockets()) { const a = ws.deserializeAttachment(); if (a?.puesto) this.puestos[a.puesto] = {...a, ws} }
  }
  fetch() {
    if (this.ctx.getWebSockets().length >= 30) return new Response('Sala llena', {status: 429})
    const [suyo, mio] = Object.values(new WebSocketPair())
    this.ctx.acceptWebSocket(mio)
    mio.serializeAttachment({})
    mio.send(this.texto())
    return new Response(null, {status: 101, webSocket: suyo})
  }
  async prepara(aj) { for (const k in aj) if (Object.hasOwn(VALE, k) && VALE[k](aj[k])) this.aj[k] = aj[k]; await this.ctx.storage.put('ajustes', this.aj) }       // la crea el bot de Discord
  jugadores() {
    const j = {}
    for (const n in this.puestos) { const p = this.puestos[n]; j[n] = {nombre: p.nombre, jugando: p.jugando, conectado: !!p.ws, vez: p.vez, tiene: p.tiene} }
    return j
  }
  texto() { return JSON.stringify({t: 'estado', jugadores: this.jugadores(), ...this.aj}) }
  estado() { const t = this.texto(); for (const w of this.ctx.getWebSockets()) try { w.send(t) } catch {} }
  apunta(n) { const {ws, nombre, llave, jugando, vez, tiene} = this.puestos[n]; ws?.serializeAttachment({puesto: +n, nombre, llave, jugando, vez, tiene}) }
  abierto(n) { return n >= 1 && n <= 24 && (n - 1) / 6 < (this.aj.equipos || 2) && (n - 1) % 6 < this.aj.tam }
  mio(ws) { for (const n in this.puestos) if (this.puestos[n].ws === ws) return +n; return 0 }
  webSocketMessage(ws, d) {
    const yo = this.mio(ws)
    if (typeof d !== 'string') {                     // varias cartas juntas: para(1) largo(3) datos...   ->   de(1) largo(3) datos...
      if (!yo || d.byteLength > 8 << 20) return
      const b = new Uint8Array(d), para = {}
      for (let p = 0; p + 4 <= b.length;) {
        const n = b[p], f = p + 4 + (b[p + 1] | b[p + 2] << 8 | b[p + 3] << 16)
        if (f > b.length) return
        b[p] = yo; (para[n] ||= []).push(b.subarray(p, f)); p = f
      }
      for (const n in para) {
        const w = +n !== yo && this.puestos[n]?.ws
        if (!w) continue
        let t = para[n][0]
        if (para[n].length > 1) { t = new Uint8Array(para[n].reduce((s, x) => s + x.length, 0)); let o = 0; for (const x of para[n]) { t.set(x, o); o += x.length } }
        try { w.send(t) } catch {}
      }
      return
    }
    let m
    try { m = JSON.parse(d) } catch { return }
    if (m.t === 'sentarse') {
      let n = m.puesto | 0
      const llave = String(m.llave || '').slice(0, 64), vale = o => !o || o.llave === llave || (!o.ws && Date.now() - o.desde > 30000)
      if (!n) n = yo || SITIOS.find(k => this.puestos[k]?.llave === llave) || ORDEN.find(k => this.abierto(k) && vale(this.puestos[k])) || 0       // el primero libre
      const o = this.puestos[n]
      if (!(this.abierto(n) && vale(o))) { ws.send(JSON.stringify({t: 'ocupado', puesto: n})); return }
      if (o?.ws && o.ws !== ws) { o.ws.serializeAttachment({}); try { o.ws.close(4003, 'otra ventana') } catch {} }
      if (yo && yo !== n) delete this.puestos[yo]
      let nombre = limpio(m.nombre) || 'JUGADOR' + n
      for (const k in this.puestos) if (+k !== n && this.puestos[k].nombre.toLowerCase() === nombre.toLowerCase()) nombre = nombre.slice(0, 14) + n
      this.puestos[n] = {ws, nombre, llave, jugando: false, vez: m.vez >>> 0, tiene: TIENE(m.tiene)}
      this.apunta(n)
      ws.send(JSON.stringify({t: 'sentado', puesto: n, nombre}))
    } else if (m.t === 'jugando' && yo) { this.puestos[yo].jugando = true; this.apunta(yo) }
    else if (m.t === 'tiene' && yo) { this.puestos[yo].tiene = TIENE(m.tiene); this.apunta(yo) }
    else if (m.t === 'ajuste' && yo && Object.hasOwn(VALE, m.k) && VALE[m.k](m.v)) {      // lo del juego no se cambia si alguien ya juega; el tamano, si caben los que estan
      const ya = Object.values(this.puestos).some(p => p.jugando)
      const fuera = n => m.k === 'tam' ? (n - 1) % 6 >= m.v : (n - 1) / 6 >= m.v
      if (m.k === 'tam' || m.k === 'equipos' ? Object.keys(this.puestos).some(n => this.puestos[n].ws && fuera(n)) : ya) { ws.send(JSON.stringify({t: 'nopuede', k: m.k})); ws.send(this.texto()); return }
      this.aj[m.k] = m.v; this.ctx.storage.put('ajustes', this.aj)
      for (const n in this.puestos) if (!this.abierto(+n)) delete this.puestos[n]
    } else if (m.t === 'equipo' && yo) {             // el equipo de cada uno, para las capas de OBS de los demas (Jugador 1, Jugador 2...)
      const t = JSON.stringify({t: 'equipo', de: yo, s: String(m.s ?? '').slice(0, 800)})
      for (const n in this.puestos) { const w = +n !== yo && this.puestos[n].ws; if (w) try { w.send(t) } catch {} }
      return
    } else if (m.t === 'levantarse' && yo) { delete this.puestos[yo]; ws.serializeAttachment({}) }
    else if (m.t === 'sortear' && yo) {              // reparte los sitios al azar entre quienes estan, si nadie ha empezado
      const g = Object.values(this.puestos).filter(p => p.ws)
      if (g.length < 2 || g.some(p => p.jugando)) return
      for (let i = g.length - 1; i; i--) { const k = crypto.getRandomValues(new Uint32Array(1))[0] % (i + 1); [g[i], g[k]] = [g[k], g[i]] }
      this.puestos = {}
      const e = this.aj.equipos || 2       // uno a cada equipo, por turnos
      g.forEach((p, i) => { const n = (i % e) * 6 + Math.floor(i / e) + 1; this.puestos[n] = p; this.apunta(n); try { p.ws.send(JSON.stringify({t: 'sentado', puesto: n, nombre: p.nombre, sorteo: true})) } catch {} })
    } else return
    this.estado()
  }
  fuera(ws) {
    const n = this.mio(ws)
    if (n) Object.assign(this.puestos[n], {ws: null, jugando: false, desde: Date.now()})
    this.estado()
  }
  webSocketClose(ws, c) { try { ws.close(c > 1000 && c !== 1005 && c !== 1006 && c !== 1015 ? c : 1000) } catch {} this.fuera(ws) }
  webSocketError(ws) { this.fuera(ws) }
}
