// Puntos del canal de Twitch: los espectadores los cambian por ayudas o faenas dentro del juego. Todo pasa entre este navegador y Twitch;
// nuestro servidor solo lleva los avisos hasta la capa de OBS (obs.html) y nunca ve la llave de la cuenta.
// APLICACION: el "Client ID" de la aplicacion dada de alta en dev.twitch.tv (tipo publico). No es secreto. Vale el mismo para todos los canales.
export const APLICACION = 'pqlgrzfm26wqn05gjm2aabg8i7ou4q'
const PERMISO = 'channel:manage:redemptions'
const AVISO_MATAR = 60                                        // segundos entre que se anuncia y que cae
export const CANJES = {                                       // titulo (no se repite en un canal, 45 letras), puntos, espera en segundos, veces por directo
  balls: {titulo: 'Pokémon: 5 Poké Balls', coste: 150, espera: 60, texto: 'Recibe 5 Poké Balls.'},
  pocion: {titulo: 'Pokémon: Superpoción', coste: 150, espera: 60, texto: 'Recibe una Superpoción.'},
  curar: {titulo: 'Pokémon: curar al equipo', coste: 400, espera: 120, texto: 'Cura a todo el equipo (a los caídos no).'},
  vida: {titulo: 'Pokémon: una vida', coste: 3000, espera: 300, texto: 'Revive a un caído o suma una vida al Nuzlocke.'},
  golpe: {titulo: 'Pokémon: dejar a uno a 1 PS', coste: 400, espera: 120, mala: true, texto: 'Deja a uno del equipo con 1 PS.'},
  encuentro: {titulo: 'Pokémon: encuentro forzado', coste: 500, espera: 120, mala: true, texto: 'Le sale un salvaje donde esté.'},
  horda: {titulo: 'Pokémon: horda', coste: 1500, espera: 600, mala: true, texto: 'Tres salvajes, uno detrás de otro.'},
  matar: {titulo: 'Pokémon: matar a uno del equipo', coste: 5000, espera: 600, veces: 1, mala: true, pide: true, texto: 'Escribe el nombre de uno del equipo, o «azar». Nunca cae el último que quede en pie.'},
}
const dormir = ms => new Promise(r => setTimeout(r, ms))
const limpio = t => String(t || '').normalize('NFC').replace(/[^\p{L}\p{N} _-]/gu, '').trim().slice(0, 25)

export class Twitch {
  // guardar/leer: donde se recuerda.  ver: avisa de que algo ha cambiado.  decir: cartel para quien juega.  capa: manda un aviso a OBS
  constructor({app = APLICACION, leer, guardar, ver = () => {}, decir = () => {}, capa = () => {}, id = 'https://id.twitch.tv/oauth2', api = 'https://api.twitch.tv/helix', eventos = 'wss://eventsub.wss.twitch.tv/ws', aviso = AVISO_MATAR, espera = 300}) {
    Object.assign(this, {app, guardarFuera: guardar, ver, decir, capa, id, api, eventos, aviso, espera})
    this.d = Object.assign({llave: null, refresco: null, canal: null, nombre: '', precios: {}, hechos: {}, recompensas: {}}, leer() || {})
    this.cola = []; this.actual = null; this.lua = null; this.pausa = false; this.vistos = new Set(); this.estado = ''; this.codigo = null; this.n = 0; this.sinPuntos = false
  }
  guardar() { this.guardarFuera(this.d) }
  pon(t) { this.estado = t; this.ver() }
  get conectado() { return !!this.d.canal }
  ajuste(q) { return {si: true, coste: CANJES[q].coste, ...this.d.precios[q]} }

  // ---------------------------------------------------------------- la cuenta: se aprueba en twitch.tv con un codigo, y aqui no se escribe ninguna clave
  form(ruta, datos) { return fetch(this.id + ruta, {method: 'POST', body: new URLSearchParams({client_id: this.app, ...datos})}) }
  async conectar() {
    const turno = this.turno = {}
    try {
      const r = await this.form('/device', {scopes: PERMISO})
      if (!r.ok) throw Error('Twitch no ha dado el código')
      const c = await r.json()
      this.codigo = {codigo: c.user_code, enlace: c.verification_uri}; this.pon('')
      for (const fin = Date.now() + c.expires_in * 1000; Date.now() < fin;) {
        await dormir((c.interval || 5) * 1000)
        if (this.turno !== turno) return
        const t = await this.form('/token', {scopes: PERMISO, device_code: c.device_code, grant_type: 'urn:ietf:params:oauth:grant-type:device_code'})
        if (!t.ok) { const m = (await t.json().catch(() => ({}))).message || ''; if (/pending/i.test(m)) continue; throw Error('Twitch no ha aceptado el código') }
        this.codigo = null
        this.apuntar(await t.json())
        await this.quien()
        this.guardar()
        await this.empezar()
        return
      }
      throw Error('El código ha caducado. Prueba otra vez')
    } catch (e) { if (this.turno === turno) { this.codigo = null; this.pon(e.message) } }
  }
  cancelar() { this.turno = null; this.codigo = null; this.pon('') }
  apuntar(t) { this.d.llave = t.access_token; if (t.refresh_token) this.d.refresco = t.refresh_token; this.guardar() }
  async quien() {                                              // Twitch pide comprobarla al empezar y cada hora
    let r = await fetch(this.id + '/validate', {headers: {Authorization: 'OAuth ' + this.d.llave}})
    if (r.status === 401) { await this.refrescar(); r = await fetch(this.id + '/validate', {headers: {Authorization: 'OAuth ' + this.d.llave}}) }
    if (!r.ok) throw Error('No se ha podido comprobar la cuenta')
    const q = await r.json(); this.d.canal = q.user_id; this.d.nombre = q.login
  }
  refrescar() {                                                // la de refresco vale una sola vez: nunca dos a la vez
    return this.refrescando ||= (async () => {
      const r = await this.form('/token', {grant_type: 'refresh_token', refresh_token: this.d.refresco})
      if (r.status === 400 || r.status === 401) { this.olvidar(); this.pon('Twitch ha cerrado la sesión. Vuelve a conectar el canal.'); throw Error('sesión cerrada') }
      if (!r.ok) throw Error('Twitch no contesta')
      this.apuntar(await r.json())
    })().finally(() => { this.refrescando = null })
  }
  async pedir(metodo, ruta, datos, cuerpo, mas = {}) {
    const q = new URLSearchParams(datos)
    for (let vez = 0; ; vez++) {
      const llave = this.d.llave
      const r = await fetch(`${this.api}${ruta}?${q}`, {method: metodo, headers: {'Client-Id': this.app, Authorization: 'Bearer ' + this.d.llave, ...cuerpo && {'Content-Type': 'application/json'}}, body: cuerpo && JSON.stringify(cuerpo), ...mas})
      if (r.status === 401 && !vez) { if (llave === this.d.llave) await this.refrescar(); continue }      // si ya la ha renovado otra peticion, basta con repetir
      if (r.status === 429 && vez < 3) { await dormir(2000 * (vez + 1)); continue }
      if (!r.ok) throw Object.assign(Error((await r.json().catch(() => ({}))).message || 'Error ' + r.status), {status: r.status})
      return r.status === 204 ? {} : r.json()
    }
  }
  olvidar() { this.parar(); this.sinPuntos = this.escucha = false; Object.assign(this.d, {llave: null, refresco: null, canal: null, nombre: '', recompensas: {}}); this.cola = this.cola.filter(c => c.prueba); this.guardar() }
  async desconectar() {                                        // quita del canal lo que pusimos, devolviendo lo pendiente
    for (const c of this.cola.splice(0)) await this.cerrar(c, false).catch(() => {})
    await this.cerrarPendientes()
    for (const id of Object.values(this.d.recompensas)) await this.pedir('DELETE', '/channel_points/custom_rewards', {broadcaster_id: this.d.canal, id}).catch(() => {})
    await this.form('/revoke', {token: this.d.llave}).catch(() => {})
    this.olvidar(); this.pon('')
  }

  // ---------------------------------------------------------------- las recompensas del canal
  abierta() { return !!this.lua && !this.pausa }
  cuerpo(q) {
    const c = CANJES[q], a = this.ajuste(q)
    return {title: c.titulo, cost: a.coste, prompt: c.texto, is_enabled: a.si && !!this.lua, is_paused: !this.abierta(), is_user_input_required: !!c.pide, background_color: c.mala ? '#B3261E' : '#2E7D32',
      is_global_cooldown_enabled: true, global_cooldown_seconds: c.espera, is_max_per_stream_enabled: !!c.veces, max_per_stream: c.veces || 1, should_redemptions_skip_request_queue: false}
  }
  poner() { return this.poniendo = (this.poniendo || Promise.resolve()).catch(() => {}).then(() => this.ponerYa()) }      // de una en una: si no, se crearian dobles
  async ponerYa() {
    const b = {broadcaster_id: this.d.canal}
    const hay = new Map((await this.pedir('GET', '/channel_points/custom_rewards', {...b, only_manageable_rewards: true})).data.map(r => [r.title, r.id]))
    const ids = {}
    for (const q in CANJES) {
      const id = hay.get(CANJES[q].titulo)
      if (id) { await this.pedir('PATCH', '/channel_points/custom_rewards', {...b, id}, this.cuerpo(q)); ids[q] = id }
      else if (this.ajuste(q).si) { const {is_paused, ...c} = this.cuerpo(q); ids[q] = (await this.pedir('POST', '/channel_points/custom_rewards', b, c)).data[0].id; if (is_paused) await this.pedir('PATCH', '/channel_points/custom_rewards', {...b, id: ids[q]}, {is_paused}) }
    }
    this.d.recompensas = ids; this.guardar()
  }
  async actualizar() { if (this.sinPuntos) return this.empezar(); if (this.conectado) try { await this.poner(); this.pon('') } catch (e) { this.pon(this.explica(e)) } }
  explica(e) {
    if (e.status === 403) return 'Twitch dice que este canal todavía no puede usar los puntos del canal con esta web: pide ser afiliado o socio. Si acabas de activarlos, puede tardar. Se vuelve a intentar solo cada pocos minutos.'
    if (/DUPLICATE/i.test(e.message)) return 'Ya hay en el canal una recompensa con el mismo nombre. Bórrala en Twitch y vuelve a probar.'
    if (/TOO_MANY/i.test(e.message)) return 'El canal ya tiene las 50 recompensas que permite Twitch.'
    return 'No se ha podido hablar con Twitch. ' + e.message
  }
  cerrarAlSalir() {                                            // se cierra la pagina: que nadie gaste puntos sin juego
    if (!this.conectado || !this.lua) return
    for (const id of Object.values(this.d.recompensas)) this.pedir('PATCH', '/channel_points/custom_rewards', {broadcaster_id: this.d.canal, id}, {is_enabled: false}, {keepalive: true}).catch(() => {})
  }

  // ---------------------------------------------------------------- escuchar los canjes
  async empezar() {
    if (!this.conectado) return
    this.parar(); this.escucha = false; const vez = this.vez
    try { await this.quien(); this.guardar(); await this.poner(); this.sinPuntos = false; this.pon('') } catch (e) { if (!this.conectado || vez !== this.vez) return; if (e.status === 403) { this.faltanPuntos(e); return } this.sinPuntos = false; this.pon(this.explica(e)) }
    if (!this.conectado || vez !== this.vez) return
    this.hora = setInterval(() => this.quien().catch(() => {}), 3600e3)
    this.escuchar(this.eventos)
  }
  faltanPuntos(e) {                                            // el canal aun no tiene puntos: se prueba otra vez dentro de un rato, o al empezar a jugar
    this.parar(); this.escucha = false; this.sinPuntos = true; this.pon(this.explica(e))
    this.otra = setTimeout(() => this.empezar(), this.espera * 1000)
  }
  parar() { this.vez = (this.vez || 0) + 1; clearInterval(this.hora); clearTimeout(this.reloj); clearTimeout(this.otra); const w = this.ws; this.ws = null; try { w?.close() } catch {} }
  escuchar(url, viejo) {
    const w = this.ws = new WebSocket(url)
    let tope = 30
    const vivo = () => { clearTimeout(this.reloj); this.reloj = setTimeout(() => { if (this.ws === w) { w.onclose = null; try { w.close() } catch {} this.volver() } }, (tope + 10) * 1000) }
    vivo()
    w.onclose = () => { if (this.ws === w) this.volver() }
    w.onmessage = async ({data}) => {
      if (this.ws === w) vivo()
      const {metadata: {message_type: t, message_id}, payload: p} = JSON.parse(data)
      if (t === 'session_welcome') {
        tope = p.session.keepalive_timeout_seconds || 30; vivo()
        if (viejo) { viejo.onclose = null; viejo.close(); viejo = null; return }      // Twitch nos ha cambiado de sitio: las suscripciones siguen
        try {
          await this.pedir('POST', '/eventsub/subscriptions', {}, {type: 'channel.channel_points_custom_reward_redemption.add', version: '1', condition: {broadcaster_user_id: this.d.canal}, transport: {method: 'websocket', session_id: p.session.id}})
          this.intentos = 0; this.escucha = true; this.pon('')
          await this.atrasados()
        } catch (e) { if (this.ws === w && e.status === 403) this.faltanPuntos(e); else if (this.ws === w) { this.pon(this.explica(e)); w.onclose = null; try { w.close() } catch {} if (this.conectado) this.volver() } }
      } else if (t === 'session_reconnect') this.escuchar(p.session.reconnect_url, w)
      else if (t === 'revocation') { this.olvidar(); this.pon('Twitch ha retirado el permiso. Vuelve a conectar el canal.') }
      else if (t === 'notification' && !this.vistos.has(message_id)) { this.vistos.add(message_id); this.llega(p.event) }
    }
  }
  volver() {
    this.ws = null; this.escucha = false; this.ver(); clearTimeout(this.otra); clearTimeout(this.reloj)
    this.intentos = (this.intentos || 0) + 1
    this.otra = setTimeout(() => this.escuchar(this.eventos), Math.min(60, 2 ** this.intentos) * 1000)
  }
  async atrasados() {                                          // los pedidos mientras no escuchabamos
    await this.cerrarPendientes()
    for (const id of Object.values(this.d.recompensas)) {
      const r = await this.pedir('GET', '/channel_points/custom_rewards/redemptions', {broadcaster_id: this.d.canal, reward_id: id, status: 'UNFULFILLED', first: 50})
      for (const e of r.data) this.llega(e)
    }
  }
  llega(e) {
    const q = Object.keys(this.d.recompensas).find(k => this.d.recompensas[k] === e.reward.id)
    if (!q || this.vistos.has(e.id) || this.d.hechos[e.id]) return
    this.vistos.add(e.id)
    this.cola.push({id: e.id, recompensa: e.reward.id, que: q, quien: e.user_name || e.user_login || 'Alguien', dato: limpio(e.user_input)})
    this.ver(); this.sigue()
  }
  probar(q, quien = 'Prueba') { this.cola.push({id: 'p' + Date.now() + this.n++, que: q, quien, dato: '', prueba: true}); this.ver(); this.sigue() }

  // Cumplido o devuelto. Se apunta antes de decirselo a Twitch: si falla la red no se repite el canje, solo el aviso
  async cerrar(c, bien) {
    if (c.prueba) return
    this.d.hechos[c.id] = {r: c.recompensa, s: bien ? 'FULFILLED' : 'CANCELED', t: Date.now()}; this.guardar()
    await this.cerrarPendientes()
  }
  cerrarPendientes() { return this.cerrando = (this.cerrando || Promise.resolve()).then(() => this.cerrarYa()) }
  async cerrarYa() {
    for (const [id, h] of Object.entries(this.d.hechos)) {
      if (h.ok) { if (Date.now() - h.t > 7 * 864e5) delete this.d.hechos[id]; continue }
      try { await this.pedir('PATCH', '/channel_points/custom_rewards/redemptions', {id, broadcaster_id: this.d.canal, reward_id: h.r}, {status: h.s}); h.ok = 1 }
      catch (e) { if (e.status === 404 || e.status === 400) h.ok = 1; else break }
    }
    if (this.conectado) this.guardar()
  }

  // ---------------------------------------------------------------- la cola: de uno en uno
  juega(lua) { this.lua = lua; if (this.conectado) this.actualizar(); this.sigue() }
  pausar(si) { this.pausa = si; this.ver(); this.actualizar(); this.sigue() }
  devolver(c) { const i = this.cola.indexOf(c); if (i < 0) return; this.cola.splice(i, 1); this.cerrar(c, false); this.ver() }
  sigue() {
    if (!this.lua || this.pausa || this.actual) return
    const i = this.cola.findIndex(c => !c.hasta || Date.now() >= c.hasta)      // los condenados esperan su minuto sin parar a los demas
    if (i < 0) return
    const c = this.actual = this.cola.splice(i, 1)[0]
    const que = c.que === 'matar' ? c.victima ? 'matar' : 'elegir' : c.que, dato = c.victima || (c.que === 'horda' ? '3' : c.dato)
    c.n = ++this.n; c.paso = que
    this.lua(`Tw.pedir("${c.n}","${que}","${dato}")`)
    this.ver()
  }
  oye(t) {                                                     // lo que contesta twitch.lua
    if (t === '@twfin') { this.sigue(); return }
    const [, n, r, x] = /^@tw (\d+) (ok|no) ?(.*)$/s.exec(t) || [], c = this.actual
    if (!c || +n !== c.n) return
    this.actual = null
    if (r === 'no' && x === 'ocupado') { this.cola.unshift(c); setTimeout(() => this.sigue(), 2000); return }
    if (r === 'no') { this.decir(`${c.quien}: no se puede (${x}).${c.prueba ? '' : ' Se le devuelven los puntos.'}`); this.capa({t: 'no', que: c.que, quien: c.quien, texto: x}); this.cerrar(c, false) }
    else if (c.paso === 'elegir') {
      const i = x.indexOf(' '); c.victima = x.slice(0, i); c.nombre = x.slice(i + 1); c.hasta = Date.now() + this.aviso * 1000
      this.cola.push(c); this.decir(`${c.quien} ha condenado a ${c.nombre}. Le queda ${this.aviso === 60 ? 'un minuto' : this.aviso + ' segundos'}.`); this.capa({t: 'condena', quien: c.quien, texto: c.nombre, seg: this.aviso})
      setTimeout(() => this.sigue(), this.aviso * 1000 + 50)
    } else { this.decir(frase(c.que, c.quien, x)); this.capa({t: 'canje', que: c.que, quien: c.quien, texto: x}); this.cerrar(c, true) }
    this.ver(); setTimeout(() => this.sigue(), 1500)
  }
}
export function frase(q, quien, x) {
  return {balls: `${quien} te regala 5 Poké Balls.`, pocion: `${quien} te regala una Superpoción.`, curar: `${quien} cura a tu equipo.`, vida: /vidas$/.test(x) ? `${quien} te da una vida: ${x}.` : `${quien} revive a ${x}.`,
    golpe: `${quien} deja a ${x} con 1 PS.`, encuentro: `¡${quien} te ha mandado un salvaje!`, horda: `¡${quien} te ha mandado una horda de ${x}!`, matar: `${quien} ha matado a ${x}.`}[q]
}
