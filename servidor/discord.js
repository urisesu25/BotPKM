// El bot de Discord: /sala crea una sala con sus opciones y da el enlace. Discord llama aqui; no hay ningun programa encendido.
import {AZAR, CON_GEN, cambiosQuetzal, leerCodigo, nuevoCodigo, reglasAzar, textoQuetzal} from '../web/opciones.js'
const JSONR = d => new Response(JSON.stringify(d), {headers: {'content-type': 'application/json'}})
const bytes = h => Uint8Array.from(h.match(/../g) || [], x => parseInt(x, 16))
export const COMANDO = {
  name: 'sala', description: 'Crea una sala para jugar a Pokémon en equipo', options: [
    {type: 3, name: 'juego', description: 'El juego que vais a usar (cada uno con el suyo, de su ordenador)', required: true, choices: ['LGPika', 'Rojo Fuego', 'Quetzal', 'Pokémon Murcia'].map(x => ({name: x, value: x}))},
    {type: 3, name: 'equipos', description: 'Cómo se hacen los equipos', choices: [{name: 'Cada uno elige sitio', value: 'elegir'}, {name: 'Por sorteo', value: 'sorteo'}]},
    {type: 4, name: 'huecos', description: 'Huecos en cada equipo (si no, 2)', choices: [2, 3, 4, 6].map(x => ({name: String(x), value: x}))},
    {type: 5, name: 'nuzlocke', description: 'El Pokémon que cae no vuelve, y solo una captura por zona'},
    {type: 3, name: 'aleatorio', description: 'Pokémon salvajes y de entrenadores cambiados al azar', choices: [{name: 'Sí, iguales para todos', value: 'A'}, {name: 'Sí, distintos para cada uno', value: 'D'}]},
    {type: 4, name: 'generacion', description: 'Hasta qué generación salen Pokémon al azar (también en el aleatorio de Quetzal)', choices: CON_GEN.map(g => ({name: 'Hasta la ' + g + '.ª', value: g}))},
    // lo demas solo cuenta con aleatorio
    ...AZAR.map(x => ({type: 5, name: x.bot, description: x.nombre + (x.rf ? ' (Rojo Fuego)' : '') + (x.si ? '. Ya viene puesto' : '')})),
  ],
}
const api = async (env, metodo, ruta, datos) => {
  const r = await fetch('https://discord.com/api/v10' + ruta, {method: metodo, headers: {authorization: 'Bot ' + env.DISCORD_TOKEN.trim(), 'content-type': 'application/json', 'user-agent': 'DiscordBot (https://example.com, 1.0)'}, body: datos && JSON.stringify(datos)})
  return [r.status, await r.json().catch(() => ({}))]
}
let clave                                                    // la clave publica de la aplicacion: se le pide a Discord una vez
async function miClave(env) {
  if (env.DISCORD_CLAVE) return env.DISCORD_CLAVE
  if (!clave && env.DISCORD_TOKEN) { const [e, a] = await api(env, 'GET', '/applications/@me'); if (e === 200) clave = a.verify_key }
  return clave
}
let ultima = 0
const pagina = (t, e = 200) => new Response('<!doctype html><html lang="es"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>Bot de Discord</title><body style="font:18px/1.5 system-ui;max-width:34em;margin:40px auto;padding:0 20px">' + t, {status: e, headers: {'content-type': 'text/html; charset=utf-8', 'cache-control': 'no-store'}})
// Se abre una vez en el navegador: apunta la orden /sala y le dice a Discord donde esta la web. Se puede repetir sin problema
export async function preparar(env, origen) {
  if (!env.DISCORD_TOKEN) return pagina('<h1>Falta el token</h1><p>En Cloudflare, dentro de este proyecto, entra en <b>Settings</b> → <b>Variables and Secrets</b> → <b>Add</b>. Tipo: <b>Secret</b>. Nombre: <b>DISCORD_TOKEN</b>. Valor: el token del bot. Pulsa <b>Deploy</b> y vuelve a abrir esta página.')
  if (Date.now() - ultima < 15000) return pagina('<h1>Espera un poco</h1><p>Prueba otra vez dentro de 15 segundos.', 429)
  ultima = Date.now()
  const [e, a] = await api(env, 'GET', '/applications/@me')
  if (e === 401) return pagina('<h1>Ese token no vale</h1><p>En la página de Discord, en <b>Bot</b>, pulsa <b>Reset Token</b>, cópialo entero y cámbialo en Cloudflare.')
  if (e !== 200) return pagina('<h1>Discord no contesta bien (' + e + ')</h1><p>Prueba dentro de un rato.', 502)
  clave = a.verify_key
  const [e2] = await api(env, 'PUT', `/applications/${a.id}/commands`, [COMANDO])
  const [e3] = await api(env, 'PATCH', '/applications/@me', {interactions_endpoint_url: origen + '/discord'})
  if (e2 !== 200 || e3 !== 200) return pagina(`<h1>Casi</h1><p>Discord no lo ha aceptado todo (órdenes: ${e2}, dirección: ${e3}). Espera un minuto y recarga esta página.`, 502)
  return pagina(`<h1>¡El bot está listo!</h1><p><a href="https://discord.com/oauth2/authorize?client_id=${a.id}&scope=applications.commands&integration_type=0">Meterlo en nuestro servidor de Discord</a></p><p>Después, escribid <b>/sala</b> en cualquier canal.`)
}
async function firmado(q, clave, texto) {
  try {
    const k = await crypto.subtle.importKey('raw', bytes(clave), {name: 'Ed25519'}, false, ['verify'])
    return await crypto.subtle.verify({name: 'Ed25519'}, k, bytes(q.headers.get('X-Signature-Ed25519') || ''), new TextEncoder().encode(q.headers.get('X-Signature-Timestamp') + texto))
  } catch { return false }
}
export async function discord(q, env, origen) {
  const texto = await q.text()
  const k = await miClave(env)
  if (!k || !await firmado(q, k, texto)) return new Response('Firma no valida', {status: 401})
  const i = JSON.parse(texto)
  if (i.type === 1) return JSONR({type: 1})
  if (i.type !== 2 || i.data.name !== 'sala') return JSONR({type: 4, data: {content: 'No conozco esa orden.', flags: 64}})
  const o = Object.fromEntries((i.data.options || []).map(x => [x.name, x.value])), quetzal = o.juego === 'Quetzal'
  const azar = !quetzal && {A: 'A', D: 'D'}[o.aleatorio] || ''
  const codigo = nuevoCodigo(azar, x => o[x.bot] ?? x.si, o.nuzlocke && !quetzal, o.equipos === 'sorteo', azar || quetzal ? o.generacion || 0 : 0)
  const tam = o.huecos || 2, qz = quetzal ? textoQuetzal(0, i => i === 18 && o.nuzlocke || o.aleatorio && [0, 1, 3, 4].includes(i) ? 1 : undefined) : ''
  try { await env.SALAS.get(env.SALAS.idFromName(codigo)).prepara({tam, juego: {LGPika: 'LGPIKA', 'Rojo Fuego': 'ROJOFUEGO', Quetzal: 'QUETZAL', 'Pokémon Murcia': 'MURCIA'}[o.juego] || '', quetzal: qz}) } catch (e) { console.error(e) }
  const reglas = [`Equipos rojo y azul, con ${tam} huecos cada uno. ` + (o.equipos === 'sorteo' ? 'Van por sorteo: apuntaos todos y pulsad «Sortear equipos».' : 'Cada uno elige su sitio.')]
  if (quetzal) reglas.push(...cambiosQuetzal(qz), ...(o.generacion && o.aleatorio ? ['Al azar, solo salen Pokémon hasta la ' + o.generacion + '.ª generación.'] : []), 'En la página podéis cambiar la región y todas las demás reglas antes de jugar.')
  else {
    if (o.nuzlocke) reglas.push('Nuzlocke: el Pokémon que cae no vuelve a luchar, y solo cuenta una captura por zona.')
    if (o.aleatorio) reglas.push(o.aleatorio === 'D' ? 'Aleatorio: cada jugador tiene sus propios Pokémon cambiados.' : 'Aleatorio: Pokémon cambiados al azar, los mismos para todos los de la sala.')
    if (azar) reglas.push(...reglasAzar(leerCodigo(codigo), o.juego === 'Rojo Fuego'))
  }
  // Los días de fútbol las operadoras bloquean Cloudflare y la web normal no carga: entonces el botón lleva a la entrada de reserva
  const espejo = (env.ESPEJO || '').replace(/\/$/, ''), futbol = await hayFutbol(espejo)
  const normal = origen + '/?sala=' + codigo, reserva = espejo && espejo + '/?sala=' + codigo
  const botones = futbol && reserva
    ? [{type: 2, style: 5, label: 'Entrar en la sala', url: reserva}, {type: 2, style: 5, label: 'Entrada normal', url: normal}]
    : [{type: 2, style: 5, label: 'Entrar en la sala', url: normal}, ...(reserva ? [{type: 2, style: 5, label: 'Entrada de reserva (si no carga)', url: reserva}] : [])]
  const aviso = futbol && reserva ? '\n\n⚽ Ahora hay fútbol y algunas operadoras bloquean la web normal: el botón usa la entrada de reserva.' : ''
  return JSONR({type: 4, data: {
    allowed_mentions: {parse: []},
    embeds: [{title: 'Sala ' + codigo + ' · ' + o.juego, color: 0xFFCF3F, description: reglas.map(x => '• ' + x).join('\n') + '\n\nEntrad, sentaos y pulsad «Jugar». La primera vez, cada uno añade el juego desde su ordenador.' + aviso}],
    components: [{type: 1, components: botones}],
  }})
}
// ¿Hay fútbol ahora? Se lo pregunta a la entrada de reserva (espejo/servidor.js), que lo mira en hayahora.futbol.
// Si no contesta a tiempo (Discord solo espera 3 segundos), se da por no sabido y salen los dos botones.
async function hayFutbol(espejo) {
  if (!espejo) return false
  try { const r = await fetch(espejo + '/futbol', {signal: AbortSignal.timeout(1500)}); return r.ok && (await r.json()).bloqueo === true } catch { return false }
}
