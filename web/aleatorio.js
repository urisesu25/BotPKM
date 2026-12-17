// Cambia los Pokemon de un juego. Con la misma clave (el codigo de la sala) sale siempre lo mismo, asi que todos tienen el mismo mundo.
// En LGPika solo usa especies que el propio juego ya hace aparecer. Sin las opciones de azar total, cada una se cambia por otra de fuerza parecida.
// Rojo Fuego espanol: cada Pokemon fijo o regalado y los sitios de los guiones donde se nombra
const FIJOS = [[143, 0x160D2E, 0x160D34, 0x1680DD, 0x1680E3], [143, 0x1681E9, 0x1681EF], [131, 0x161B6A, 0x161B6D, 0x161BAF, 0x161BE5], [150, 0x16259C, 0x1625B0, 0x1625F6], [144, 0x163252, 0x163259, 0x1632AD, 0x170138, 0x170144],
  [145, 0x16385E, 0x163865, 0x1638B9], [101, 0x1638D2, 0x1638D9], [101, 0x163930, 0x163937], [146, 0x163BD9, 0x163BE0, 0x163C34], [97, 0x163D4E, 0x163D54], [250, 0x1650D0, 0x1650FF, 0x16514E, 0x165159],
  [249, 0x16521E, 0x165229, 0x165273, 0x16527E], [410, 0x16537A, 0x16538A, 0x1653D4, 0x1653DF], [133, 0x16C50A, 0x16C50D, 0x16C54D, 0x16C581], [63, 0x16CCB0, 0x16CD2C], [35, 0x16CCC0, 0x16CD37], [147, 0x16CCD0, 0x16CD42],
  [123, 0x16CCE0, 0x16CD4D], [137, 0x16CCF0, 0x16CD58], [138, 0x16E702, 0x16E7F3, 0x16E7F7, 0x16E802], [140, 0x16E740, 0x16E838, 0x16E83C, 0x16E847], [142, 0x16E77E, 0x16E87D, 0x16E881, 0x16E88C],
  [106, 0x16ECA4, 0x16ECAB], [107, 0x16ECEA, 0x16ECF1], [129, 0x16F85B, 0x16F85E, 0x16F920]]
const JUEGOS = {
  LGPIKA: {salvajes: 0x736860, entrenadores: 0x23EAC8, nentr: 743, especies: 0xA02B50, nesp: 978, evoluciones: 0xAA19D0, ataques: 0x900000, aprende: 0xA09744, mts: 0x45A80C, objetos: 0x3DB028, textos: 0x904000, mapas: 0x3526A8, visibles: true, dex: 0xA9E40A, quienmt: 0xA9F374},
  ROJOFUEGO: {salvajes: 0x3C53A8, entrenadores: 0x23A234, nentr: 743, especies: 0x24FF4C, nombres: 0x24164C, mapas: 0x34DE70, quienmt: 0x24E390, cambios: 0x268754, fijos: FIJOS, nesp: 412, evoluciones: 0x254F1C, ataques: 0x24C3C0, aprende: 0x258F7C, mts: 0x454E84, objetos: 0x3D4F50, textos: 0x47EF78,
    dex: 0x24D7B4, iniciales: [{o: 0x169C49, s: 1, texto: 0x18E583, rival: 327}, {o: 0x169E16, s: 7, texto: 0x18E51C, rival: 326}, {o: 0x169E4C, s: 4, texto: 0x18E4AD, rival: 328}]},
}
const HISTORIA = new Set([144, 145, 146, 150, 151])                 // los que esperan en su sitio: no se tocan
const tramos = (...l) => l.flatMap(([a, b]) => Array.from({length: b - a + 1}, (_, i) => a + i))
const CLASICOS = tramos([144, 146], [150, 151], [243, 245], [249, 251], [401, 410])
// y los demas legendarios, singulares y ultraentes de LGPika
const LEGENDARIOS = new Set([...CLASICOS, ...tramos([508, 508], [533, 547], [609, 609], [684, 684], [691, 701], [769, 773], [825, 826], [838, 854], [863, 867], [880, 885], [888, 889], [960, 963], [980, 983], [986, 987])])
// Formas de evolucionar que se pueden hacer jugando: amistad, nivel y piedras (ni intercambio ni belleza)
const SOLO = new Set([1, 4, 7, 8, 9, 10, 11, 12, 13])
import {generacion} from './opciones.js'
export function cual(rom) {
  const c = String.fromCharCode(...rom.subarray(0xAC, 0xB0))
  if (c === 'BPEE') return rom.length > 0x1000000 ? 'QUETZAL' : null       // el Esmeralda normal lleva el mismo codigo, pero ocupa la mitad
  if (c === 'BPRS') return 'ROJOFUEGO'
  if (c === 'PKMU') return 'MURCIA'                                    // Pokémon Murcia (pokeemerald-expansion)
  const v = new DataView(rom.buffer, rom.byteOffset, rom.byteLength)
  if (c === 'BPRE' && rom.length > 0xA10000 && cabecera(v, JUEGOS.LGPIKA.salvajes)) return 'LGPIKA'
  return null
}
const LARGO = [12, 5, 5, 10], esPtr = (v, p) => p >= 0x8000000 && p < 0x8000000 + v.byteLength - 64
function cabecera(v, o) {
  if (v.getUint8(o) === 255 || v.getUint16(o + 2, true)) return null
  const r = []
  for (let k = 0; k < 4; k++) {
    const p = v.getUint32(o + 4 + 4 * k, true)
    if (!p) { r.push(0); continue }
    if (!esPtr(v, p)) return null
    const l = v.getUint32(p - 0x8000000 + 4, true)
    r.push(v.getUint8(p - 0x8000000) && esPtr(v, l) ? l - 0x8000000 : 0)        // frecuencia 0: lista sin usar
  }
  return r
}
function dado(texto) {
  let h = 2166136261
  for (const c of texto) h = Math.imul(h ^ c.charCodeAt(0), 16777619)
  return n => { h = h + 0x6D2B79F5 | 0; let t = Math.imul(h ^ h >>> 15, 1 | h); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) % n }
}
// Los que no se pueden hacer jugando solo pasan a nivel o piedra: [de, a, metodo, valor]
const CAMBIOS = [[61, 186, 4, 37], [64, 65, 4, 37], [67, 68, 4, 37], [75, 76, 4, 37], [79, 199, 7, 97], [93, 94, 4, 37], [95, 208, 4, 30], [117, 230, 4, 40], [123, 212, 4, 30], [133, 196, 7, 93], [133, 197, 7, 94], [137, 233, 4, 30], [328, 329, 4, 35], [373, 374, 4, 30], [373, 375, 7, 97]]
// Las demas opciones estan en opciones.js.  dosEvo: los iniciales evolucionan dos veces.  legendarios: pueden salir salvajes y en entrenadores
export function aleatorio(original, clave, op = {}) {
  if (cual(original) === 'MURCIA') return murcia(original, clave, op)
  const {dosEvo, legendarios} = op, G = JUEGOS[cual(original)]
  if (!G) throw Error('Este juego no admite el modo aleatorio')
  const rom = original.slice(), v = new DataView(rom.buffer), u16 = o => v.getUint16(o, true), u32 = o => v.getUint32(o, true), w16 = (o, x) => v.setUint16(o, x, true)
  const azar = dado(clave), fuerza = s => { let t = 0; for (let i = 0; i < 6; i++) t += rom[G.especies + 28 * s + i]; return t }

  // Sin la Pokedex Nacional el juego corta las evoluciones que no son de Kanto: aqui se dejan seguir
  for (let o = 0xC0000; o < 0xE0000; o += 2) if (u16(o) === 0x2897 && rom[o + 3] === 0xDD && u16(o - 2) >> 8 === 0x5E) rom[o + 3] = 0xE0
  for (const [de, a, modo, valor] of CAMBIOS) for (let o = G.evoluciones + 40 * de, k = 0; k < 5; k++, o += 8)
    if ([2, 3, 5, 6, 15].includes(u16(o)) && u16(o + 4) === a) { w16(o, modo); w16(o + 2, valor) }
  especies(rom, v, G, op, clave.split('/')[0])
  if (op.correr) for (let o = 0x50000; o < 0x60000; o += 2) if (u32(o) === 0x28000600 && u32(o + 4) === 0x4A0AD023) w16(o + 4, 0)
  const evos = s => [0, 1, 2, 3, 4].map(k => G.evoluciones + 40 * s + 8 * k).filter(o => SOLO.has(u16(o))).map(o => u16(o + 4)).filter(x => x && x < G.nesp)

  const zonas = []                                                  // listas de sitios de la ROM que van juntos
  for (let o = G.salvajes; rom[o] !== 255; o += 20) {
    const c = cabecera(v, o)
    if (!c) throw Error('Tabla de salvajes desconocida')
    const z = []
    c.forEach((l, k) => { if (l) for (let i = 0; i < LARGO[k]; i++) z.push(l + 4 * i + 2) })
    zonas.push(z)
  }
  const equipos = new Map()                                         // los entrenadores pueden compartir equipo
  for (let t = 1; t < G.nentr; t++) {
    const o = G.entrenadores + 40 * t, n = rom[o + 32], p = u32(o + 36)
    if (!n || n > 6 || !esPtr(v, p)) continue
    if (!equipos.has(p)) equipos.set(p, {n, modo: rom[o] & 3, de: []})
    const e = equipos.get(p); e.n = Math.max(e.n, n); e.de.push(o)
  }
  const vistos = G.visibles ? objetos(v, rom, G.mapas) : []            // LGPika: los que se ven andando por la hierba

  // con limite de generacion: las formas nuevas de Pokemon antiguos (Alola, Galar) son de la 7.ª en adelante
  const gen = s => { const d = u16(G.dex + 2 * s); return s > 411 && d < 387 ? Math.max(7, generacion(d)) : generacion(d) }, vale = s => !op.gen || gen(s) <= op.gen
  const todas = new Set(), fuera = new Set()
  const apunta = s => { if (s && s < 1300 && fuerza(s) > 150 && (legendarios || !LEGENDARIOS.has(s))) (vale(s) ? todas : fuera).add(s) }
  if (legendarios) CLASICOS.forEach(apunta)
  if (op.nuevo && G.nesp === 412) for (let s = 1; s < 412; s++) if ((s < 252 || s > 276) && s !== 201) apunta(s)
  zonas.flat().forEach(o => apunta(u16(o)))
  for (const [p, e] of equipos) for (let i = 0; i < e.n; i++) apunta(u16(p - 0x8000000 + i * (e.modo & 1 ? 16 : 8) + 4))
  vistos.forEach(x => apunta(x.especie))
  const lista = [...todas].sort((a, b) => a - b)
  const parecida = (s, de = lista) => {
    if (!todas.has(s) && !fuera.has(s) && !LEGENDARIOS.has(s)) return s
    const f = fuerza(s)
    for (let m = .08; ; m += .04) { const c = de.filter(x => Math.abs(fuerza(x) - f) <= f * m); if (c.length >= Math.min(10, de.length)) return c[azar(c.length)] }
  }

  const nuevo = (s, total, de = lista) => !total ? parecida(s, de) : todas.has(s) || fuera.has(s) || LEGENDARIOS.has(s) ? de[azar(de.length)] : s
  const fin = s => { for (let k = 0, e; k < 3 && (e = evos(s).filter(x => todas.has(x))).length; k++) s = e[azar(e.length)]; return s }
  const hecho = new Set()
  for (const z of zonas) {
    const cambio = new Map()
    for (const o of z) {
      if (hecho.has(o)) continue
      hecho.add(o)
      const s = u16(o)
      if (!s) continue
      if (!cambio.has(s)) cambio.set(s, nuevo(s, op.salvTotal))
      w16(o, cambio.get(s))
    }
  }
  const temas = new Map(), T = s => [rom[G.especies + 28 * s + 6], rom[G.especies + 28 * s + 7]]
  if (op.gimnasios) {
    const libres = [...new Set(lista.flatMap(T))].filter(t => lista.filter(s => T(s).includes(t)).length > 7), d = dado(clave + '#gimnasios')
    let l = []
    for (const t of [414, 415, 416, 417, 418, 420, 419, 350, 410, 411, 412, 413]) {
      if (!l.length) l = [...libres]
      const tipo = l.splice(d(l.length), 1)[0], de = lista.filter(s => T(s).includes(tipo))
      temas.set(t, de); if (t > 409 && t < 414) temas.set(t + 325, de)           // y la revancha del Alto Mando
    }
  }
  const IN = G.iniciales, rivales = []                              // sitios donde el rival lleva su inicial: [sitio, cual de los tres, fase]
  const suNombre = IN && String(rom.subarray(G.entrenadores + 40 * 326 + 4, G.entrenadores + 40 * 326 + 16))
  for (const [p, e] of equipos) {
    const ids = e.de.map(o => (o - G.entrenadores) / 40), tema = temas.get(ids.find(t => temas.has(t))) || lista, esRival = IN && e.de.some(o => String(rom.subarray(o + 4, o + 16)) === suNombre)
    const b = p - 0x8000000, largo = e.modo & 1 ? 16 : 8
    for (let i = 0; i < e.n; i++) {                                 // sin ataques fijos: cada uno lleva los de su especie y nivel
      const o = b + i * largo, d = b + i * 8, iv = u16(o), nivel = u16(o + 2), s = u16(o + 4), obj = e.modo === 3 || e.modo === 2 ? u16(o + 6) : 0
      w16(d, iv); w16(d + 2, op.duros ? Math.min(100, Math.ceil(nivel * 1.2)) : nivel); w16(d + 6, obj)
      const x = nuevo(s, op.entrTotal, tema)
      w16(d + 4, op.ultima && nivel >= 40 ? fin(x) : x)
      if (esRival && s < 10) rivales.push([d + 4, s - (s - 1) % 3, (s - 1) % 3])
    }
    for (const t of e.de) rom[t] &= ~1
  }
  // dibujo de cada especie: el que mas se repite en el juego
  const dib = new Map()
  for (const x of vistos) { const m = dib.get(x.especie) || {}; m[x.dibujo] = (m[x.dibujo] || 0) + 1; dib.set(x.especie, m) }
  const dibujo = new Map([...dib].map(([s, m]) => [s, +Object.keys(m).sort((a, b) => m[b] - m[a])[0]])), grito = new Map(vistos.map(x => [x.especie, x.grito]))
  const conDibujo = [...dibujo.keys()].filter(s => todas.has(s)).sort((a, b) => a - b), porMapa = new Map()
  const guion = new Map()
  for (const x of vistos) {
    const k = x.mapa + ':' + x.especie
    if (!porMapa.has(k)) porMapa.set(k, nuevo(x.especie, op.salvTotal, conDibujo))
    const s = guion.get(x.guion) || porMapa.get(k)
    guion.set(x.guion, s)
    w16(x.guion + 20, s); w16(x.guion + 27, grito.get(s)); rom[x.objeto + 1] = dibujo.get(s)
  }
  const I = G.iniciales
  if (I?.every(x => rom[x.o] === 0x16 && u16(x.o + 1) === 0x4002 && u16(x.o + 3) === x.s)) {
    const toca = new Map()                                         // tres iniciales distintos; el rival coge el de la bola que le toca
    let bolsa = null
    if (dosEvo) {
      const hijos = new Set(); for (let s = 1; s < 412; s++) for (let k = 0; k < 5; k++) hijos.add(u16(G.evoluciones + 40 * s + 8 * k + 4))
      bolsa = []; for (let s = 1; s < 412; s++) if (!hijos.has(s) && fuerza(s) >= 240 && vale(s) && evos(s).some(e => vale(e) && evos(e).some(vale))) bolsa.push(s)
    }
    for (const x of I) { let n; do n = bolsa ? bolsa[azar(bolsa.length)] : parecida(x.s); while ([...toca.values()].includes(n)); toca.set(x.s, n) }
    for (const x of I) {
      const n = toca.get(x.s), p = u32(G.entrenadores + 40 * x.rival + 36) - 0x8000000
      w16(x.o + 3, n)
      if (toca.has(u16(x.o + 8))) w16(x.o + 8, toca.get(u16(x.o + 8)))
      w16(p + 4, n)                                                 // el primer combate contra el rival
      const m = []; for (let k = 0; k < 10 && rom[G.nombres + 11 * n + k] !== 255; k++) m.push(rom[G.nombres + 11 * n + k])
      // "¡Así que NOMBRE!  Bueno, <jugador>, ¿te lo quedas?"
      rom.set([0x52, ...letras('As'), 0x6F, 0, ...letras('que'), 0, ...m, 0xAB, 0xFB, ...letras('Bueno'), 0xB8, 0, 0xFD, 1, 0xB8, 0xFE, 0x51, ...letras('te'), 0, ...letras('lo'), 0, ...letras('quedas'), 0xAC, 0xFF], x.texto)
    }
  }
  if (op.rival && IN) for (const [o, s, fase] of rivales) {
    let x = u16(IN.find(y => y.s === s).o + 3)
    for (let k = 0; k < fase && evos(x).length; k++) x = evos(x)[0]
    w16(o, x)
  }
  if (op.fijos && G.fijos) {
    for (const [s, ...l] of G.fijos) if (l.every(o => u16(o) === s)) { const x = parecida(s); l.forEach(o => w16(o, x)) }
    for (let o = G.cambios, k = 0; k < 9; k++, o += 60) { const x = parecida(u16(o + 12)); w16(o + 12, x); rom.copyWithin(o, G.nombres + 11 * x, G.nombres + 11 * x + 11) }
  }
  if (op.objetos) suelo(rom, v, G.mapas, dado(clave + '#objetos'))
  return rom
}
// Lo que cuenta dentro del combate (ataques, habilidades, tipos, estadisticas y MT) sale igual para todos los de la sala
function especies(rom, v, G, op, sala) {
  const u16 = o => v.getUint16(o, true), w16 = (o, x) => v.setUint16(o, x, true), u32 = o => v.getUint32(o, true), E = s => G.especies + 28 * s, A = m => G.ataques + 12 * m
  const uno = (l, d) => l[d(l.length)], mezcla = (l, d) => { for (let i = l.length - 1; i > 0; i--) { const j = d(i + 1); [l[i], l[j]] = [l[j], l[i]] } return l }
  const vivas = []; for (let s = 1; s < G.nesp; s++) if (rom[E(s)] && rom[E(s) + 1] && !(s > 251 && s < 277 && G.nesp === 412)) vivas.push(s)
  const padre = new Map()                                           // las familias cambian juntas
  for (const s of vivas) for (let k = 0; k < 5; k++) { const o = G.evoluciones + 40 * s + 8 * k, m = u16(o), a = u16(o + 4); if (m && m < 31 && a && a < G.nesp && a !== s && !padre.has(a)) padre.set(a, s) }
  const orden = [], puesta = new Set(), pon = (s, n = 0) => { if (puesta.has(s)) return; if (padre.has(s) && n < 4) pon(padre.get(s), n + 1); if (!puesta.has(s)) { puesta.add(s); orden.push(s) } }
  vivas.forEach(s => pon(s))
  if (op.llevan) {
    const d = dado(sala + '#llevan'), hay = tramos([2, 4], [13, 25], [34, 38], [63, 71], [73, 79], [83, 86], [93, 98], [106, 111], [133, 142], [179, 221])
    for (const s of vivas) { const c = d(10) < 4 ? uno(hay, d) : 0, r = d(10) < 4 ? uno(hay, d) : 0; w16(E(s) + 12, c); w16(E(s) + 14, r) }
  }
  if (op.captura) for (const s of vivas) rom[E(s) + 8] = Math.max(rom[E(s) + 8], 100)
  if (op.fuerza) {
    const d = dado(sala + '#fuerza'), como = new Map()
    for (const s of orden) {
      const p = como.get(padre.get(s)) || mezcla([0, 1, 2, 3, 4, 5], d), x = [...rom.subarray(E(s), E(s) + 6)]
      como.set(s, p); if (x[0] > 1) p.forEach((q, i) => { rom[E(s) + i] = x[q] })
    }
  }
  if (op.tipos) {
    const d = dado(sala + '#tipos'), hay = [0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 11, 12, 13, 14, 15, 16, 17], t = new Map()
    if (vivas.filter(s => rom[E(s) + 6] === 23).length > 5) hay.push(23)        // hada
    for (const s of orden) {
      const doble = rom[E(s) + 6] !== rom[E(s) + 7], p = t.get(padre.get(s)), a = p ? p[0] : uno(hay, d)
      const b = !doble ? a : p && p[1] !== a ? p[1] : uno(hay.filter(x => x !== a), d)
      t.set(s, [a, b]); rom[E(s) + 6] = a; rom[E(s) + 7] = b
    }
  }
  if (op.habilidades) {
    // fuera las que estropean la partida: Superguarda, Ausente, Prediccion, y las que no dejan huir
    const d = dado(sala + '#habilidades'), NO = new Set([0, 23, 25, 54, 59, 71, 76]), n = {}, c = new Map()
    for (const s of vivas) for (const h of [rom[E(s) + 22], rom[E(s) + 23]]) n[h] = (n[h] || 0) + 1
    const hay = Object.keys(n).map(Number).filter(h => !NO.has(h) && h < 139 && n[h] > 1)
    for (const s of orden) {
      const o = E(s) + 22
      if (rom[o] === 25 || rom[o] === 59) continue
      const p = c.get(padre.get(s)) || [uno(hay, d), uno(hay, d)], dos = rom[o + 1] && rom[o + 1] !== rom[o]
      c.set(s, p); rom[o + 1] = !rom[o + 1] ? 0 : dos ? p[1] : p[0]; rom[o] = p[0]
    }
  }
  const listas = new Map()                                          // ataques por nivel: nivel en los 7 bits de arriba, ataque en los 9 de abajo
  for (const s of vivas) { const p = u32(G.aprende + 4 * s); if (esPtr(v, p) && !listas.has(p)) listas.set(p, s) }
  const usados = new Set(), recorre = (p, f) => { for (let o = p - 0x8000000, k = 0; k < 60 && u16(o) !== 0xFFFF; k++, o += 2) f(o, u16(o)) }
  for (const p of listas.keys()) recorre(p, (o, x) => usados.add(x & 511))
  const MO = new Set(Array.from({length: 8}, (_, k) => u16(G.mts + 100 + 2 * k)))
  const ataques = [...usados].filter(m => m && m !== 165 && !MO.has(m) && rom[A(m) + 4] && (rom[A(m) + 2] < 18 || rom[A(m) + 2] === 23)).sort((a, b) => a - b)
  const pega = m => rom[A(m) + 1] >= 30 && (rom[A(m) + 3] === 0 || rom[A(m) + 3] >= 75)
  if (op.ataques) {
    const d = dado(sala + '#ataques')
    for (const [p, s] of listas) {
      const ya = new Set(), t = [rom[E(s) + 6], rom[E(s) + 7]]
      let n = 0
      recorre(p, (o, x) => {
        const nivel = x >> 9, techo = nivel < 10 ? 60 : nivel < 25 ? 85 : 255
        let l = ataques.filter(m => !ya.has(m) && rom[A(m) + 1] <= techo)
        if (n++ === 0 || d(10) < 5) l = l.filter(pega)              // el primero siempre hace dano, y la mitad de los demas tambien
        if (d(10) < 4) { const suyos = l.filter(m => t.includes(rom[A(m) + 2])); if (suyos.length) l = suyos }
        const m = uno(l, d); ya.add(m); w16(o, nivel << 9 | m)
      })
    }
  }
  if (op.mo) for (const s of vivas) { rom[G.quienmt + 8 * s + 6] |= 0xFC; rom[G.quienmt + 8 * s + 7] |= 3 }
  if (op.mts) {
    const d = dado(sala + '#mts'), l = mezcla([...ataques], d), buenos = l.filter(pega), resto = l.filter(m => !pega(m))
    mezcla([...buenos.slice(0, 32), ...resto.slice(0, 18)], d).forEach((m, k) => { w16(G.mts + 2 * k, m); v.setUint32(G.objetos + 44 * (289 + k) + 20, u32(G.textos + 4 * (m - 1)), true) })
    for (const s of orden) for (let k = 0; k < 50; k++) {           // quien aprende cada MT: casi siempre las de su tipo, y lo que ya aprendia antes de evolucionar
      const t = rom[A(u16(G.mts + 2 * k)) + 2], o = G.quienmt + 8 * s + (k >> 3), b = 1 << (k & 7), p = padre.get(s)
      const si = d(100) < (t === rom[E(s) + 6] || t === rom[E(s) + 7] ? 90 : t === 0 ? 50 : 25) || p && rom[G.quienmt + 8 * p + (k >> 3)] & b
      rom[o] = si ? rom[o] | b : rom[o] & ~b
    }
  }
}
// Las bolas del suelo y los objetos escondidos: cada objeto cambia de sitio con otro; las MT, entre ellas
function suelo(rom, v, mapas, d) {
  const grupos = [[], []]
  for (let i = 0x160000; i < rom.length - 12; i++) {
    if (rom[i] !== 0x1A || rom[i + 1] || rom[i + 2] !== 0x80 || rom[i + 5] !== 0x1A || rom[i + 6] !== 1 || rom[i + 7] !== 0x80 || rom[i + 10] !== 9 || rom[i + 11] !== 1) continue
    const x = v.getUint16(i + 3, true)
    if (x && x < 259) grupos[0].push(i + 3); else if (x > 288 && x < 339) grupos[1].push(i + 3)
  }
  for (const ev of eventos(v, mapas)) {
    const n = rom[ev + 3], p = v.getUint32(ev + 16, true)
    if (n < 64 && esPtr(v, p)) for (let o = p - 0x8000000, k = 0; k < n; k++, o += 12) if (rom[o + 5] === 7 && v.getUint16(o + 8, true) && v.getUint16(o + 8, true) < 259 && !grupos[0].includes(o + 8)) grupos[0].push(o + 8)
  }
  for (const g of grupos) for (let i = g.length - 1; i > 0; i--) { const j = d(i + 1), a = v.getUint16(g[i], true); v.setUint16(g[i], v.getUint16(g[j], true), true); v.setUint16(g[j], a, true) }
}
const letras = t => [...t].map(c => c >= 'a' ? c.charCodeAt(0) - 97 + 0xD5 : c.charCodeAt(0) - 65 + 0xBB)
function eventos(v, grupos) {                                       // donde estan los personajes y objetos de cada mapa
  const u32 = o => v.getUint32(o, true), g = [], r = new Set()
  while (esPtr(v, u32(grupos + 4 * g.length)) && g.length < 60) g.push(u32(grupos + 4 * g.length) - 0x8000000)
  for (const a of g) { const fin = Math.min(...[...g, grupos].filter(x => x > a), a + 800); for (let m = a; m < fin && esPtr(v, u32(m)); m += 4) { const e = u32(u32(m) - 0x8000000 + 4); if (esPtr(v, e)) r.add(e - 0x8000000) } }
  return r
}
function objetos(v, rom, grupos) {
  const r = [], u32 = o => v.getUint32(o, true), g = []
  while (esPtr(v, u32(grupos + 4 * g.length)) && g.length < 60) g.push(u32(grupos + 4 * g.length) - 0x8000000)
  for (const a of g) {
    const fin = Math.min(...[...g, grupos].filter(x => x > a), a + 800)
    for (let m = a; m < fin && esPtr(v, u32(m)); m += 4) {
      const ev = u32(u32(m) - 0x8000000 + 4)
      if (!esPtr(v, ev)) continue
      const n = rom[ev - 0x8000000], ob = u32(ev - 0x8000000 + 4)
      if (n > 64 || !esPtr(v, ob)) continue
      for (let i = 0; i < n; i++) {
        const o = ob - 0x8000000 + 24 * i, s = u32(o + 16)
        if (!esPtr(v, s)) continue
        const q = s - 0x8000000, especie = v.getUint16(q + 20, true), d = rom[o + 1]
        // lock.. setwildbattle especie nivel objeto, sonido, grito.  66, 92 y 140 son disfraces (bola, ultraumbral)
        if (rom[q] !== 0x25 || rom[q + 19] !== 0xB6 || rom[q + 25] !== 0x30 || rom[q + 26] !== 0xA1 || [66, 92, 140].includes(d) || HISTORIA.has(especie)) continue
        r.push({mapa: m, objeto: o, guion: q, especie, dibujo: d, grito: v.getUint16(q + 27, true)})
      }
    }
  }
  return r
}

// ------------------------------------------------------------------ Pokemon Murcia (pokeemerald-expansion)
// Salvajes y entrenadores al azar, y lo que cuenta en combate (tipos, estadisticas, habilidades, captura). El resto de opciones no se aplican aqui.
export const NO_MURCIA = ['dosEvo', 'ataques', 'mts', 'objetos', 'rival', 'gimnasios', 'llevan', 'mo', 'fijos', 'correr']
const MU = {esp: 264, nEsp: 1585, cab: 84, ent: 52, mon: 36, nEnt: 855 * 3, pistas: {especies: 0xA4AF54, salvajes: 0xE20F94, entrenadores: 0xA10E00}}
function murcia(original, clave, op) {
  const rom = original.slice(), v = new DataView(rom.buffer), u16 = o => v.getUint16(o, true), u32 = o => v.getUint32(o, true), w16 = (o, x) => v.setUint16(o, x, true)
  const ptr = p => p >= 0x8000000 && p < 0x8000000 + rom.length - 64, R = p => p - 0x8000000
  const azar = dado(clave), {legendarios} = op
  // donde estan las tablas: la pista, y si el juego ha cambiado, se buscan
  const esEspecies = o => rom[o + MU.esp] === 45 && rom[o + MU.esp + 1] === 49 && rom[o + MU.esp + 2] === 49 && rom[o + 2 * MU.esp] === 60 && rom[o + 2 * MU.esp + 1] === 62
  const esCab = o => { if (rom[o] > 60 || rom[o + 2] || rom[o + 3]) return false; let hay = 0; for (let k = 0; k < 20; k++) { const p = u32(o + 4 + 4 * k); if (p && !ptr(p)) return false; if (p) hay++ } return hay > 0 }
  const esSalvajes = o => { let n = 0; for (; n < 30 && esCab(o + MU.cab * n); n++); return n === 30 }
  const esEnt = o => { const p = u32(o + 8), n = rom[o + 30] >> 5 & 7; return ptr(p) && n > 0 && n <= 6 && u16(R(p) + 20) > 0 && u16(R(p) + 20) < MU.nEsp && rom[R(p) + 26] > 0 && rom[R(p) + 26] <= 100 }
  const esEntrenadores = o => { let n = 0; for (let t = 1; t < 60; t++) if (esEnt(o + MU.ent * t)) n++; return n > 40 }
  const busca = (pista, f, paso = 4) => { if (f(pista)) return pista; for (let o = 0; o < rom.length - 0x10000; o += paso) if (f(o)) return o; throw Error('No encuentro las tablas del juego') }
  const E0 = busca(MU.pistas.especies, esEspecies), S0 = busca(MU.pistas.salvajes, esSalvajes), T0 = busca(MU.pistas.entrenadores, esEntrenadores)
  const E = s => E0 + MU.esp * s, fuerza = s => { let t = 0; for (let i = 0; i < 6; i++) t += rom[E(s) + i]; return t }
  const dex = s => u16(E(s) + 60), legend = s => (rom[E(s) + 140] & 0x1F) !== 0
  const vale = s => !op.gen || !dex(s) || generacion(dex(s)) <= op.gen
  const evos = s => { const p = u32(E(s) + 160), r = []; if (!ptr(p)) return r; for (let o = R(p), k = 0; k < 16 && u16(o) !== 0xFFFF; k++, o += 12) { const a = u16(o + 4); if (u16(o) && a > 0 && a < MU.nEsp && a !== s) r.push(a) } return r }
  const vivas = []; for (let s = 1; s < MU.nEsp; s++) if (rom[E(s)] && rom[E(s) + 2]) vivas.push(s)
  const padre = new Map(); for (const s of vivas) for (const a of evos(s)) if (!padre.has(a)) padre.set(a, s)
  const orden = [], puesta = new Set(), pon = (s, n = 0) => { if (puesta.has(s)) return; if (padre.has(s) && n < 4) pon(padre.get(s), n + 1); if (!puesta.has(s)) { puesta.add(s); orden.push(s) } }
  vivas.forEach(s => pon(s))
  const uno = (l, d) => l[d(l.length)], mezcla = (l, d) => { for (let i = l.length - 1; i > 0; i--) { const j = d(i + 1); [l[i], l[j]] = [l[j], l[i]] } return l }
  const sala = clave.split('/')[0]

  // lo que cuenta en combate: igual para todos los de la sala
  if (op.captura) for (const s of vivas) rom[E(s) + 8] = Math.max(rom[E(s) + 8], 100)
  if (op.fuerza) {
    const d = dado(sala + '#fuerza'), como = new Map()
    for (const s of orden) { const p = como.get(padre.get(s)) || mezcla([0, 1, 2, 3, 4, 5], d), x = [...rom.subarray(E(s), E(s) + 6)]; como.set(s, p); if (x[0] > 1) p.forEach((q, i) => { rom[E(s) + i] = x[q] }) }
  }
  if (op.tipos) {
    const d = dado(sala + '#tipos'), n = {}, t = new Map()
    for (const s of vivas) for (const x of new Set([rom[E(s) + 6], rom[E(s) + 7]])) n[x] = (n[x] || 0) + 1
    const hay = Object.keys(n).map(Number).filter(x => x && n[x] > 5).sort((a, b) => a - b)
    for (const s of orden) {
      const doble = rom[E(s) + 6] !== rom[E(s) + 7], p = t.get(padre.get(s)), a = p ? p[0] : uno(hay, d)
      const b = !doble ? a : p && p[1] !== a ? p[1] : uno(hay.filter(x => x !== a), d)
      t.set(s, [a, b]); rom[E(s) + 6] = a; rom[E(s) + 7] = b
    }
  }
  if (op.habilidades) {
    // fuera las que estropean la partida: Superguarda, Ausente, Predicción, y las que no dejan huir
    const d = dado(sala + '#habilidades'), NO = new Set([0, 23, 25, 42, 54, 59, 71]), n = {}, c = new Map()
    for (const s of vivas) for (let k = 0; k < 3; k++) { const h = u16(E(s) + 24 + 2 * k); n[h] = (n[h] || 0) + 1 }
    const hay = Object.keys(n).map(Number).filter(h => !NO.has(h) && n[h] > 3).sort((a, b) => a - b)
    for (const s of orden) {
      const o = E(s) + 24, h = [u16(o), u16(o + 2), u16(o + 4)]
      if (h.some(x => x === 25 || x === 59)) continue
      const p = c.get(padre.get(s)) || [uno(hay, d), uno(hay, d), uno(hay, d)]
      c.set(s, p); h.forEach((x, k) => { if (x) w16(o + 2 * k, p[k]) })
    }
  }

  // salvajes: cada lista, con sus Pokemon cambiados (el mismo cambiado igual en toda la zona)
  const LARGO = [12, 5, 5, 10, 3], zonas = []
  for (let o = S0; rom[o] !== 255 && esCab(o); o += MU.cab) {
    const z = []
    for (let t = 0; t < 4; t++) LARGO.forEach((n, k) => { const p = u32(o + 4 + 20 * t + 4 * k); if (!p) return; const l = u32(R(p) + 4); if (ptr(l)) for (let i = 0; i < n; i++) z.push(R(l) + 4 * i + 2) })
    zonas.push(z)
  }
  const equipos = new Map()                                         // los entrenadores pueden compartir equipo
  for (let t = 1; t < MU.nEnt; t++) {
    const o = T0 + MU.ent * t
    if (!esEnt(o)) continue
    const p = u32(o + 8), n = rom[o + 30] >> 5 & 7
    equipos.set(p, Math.max(equipos.get(p) || 0, n))
  }
  const todas = new Set(), fuera = new Set()
  const apunta = s => { if (s > 0 && s < MU.nEsp && fuerza(s) > 150 && (legendarios || !legend(s))) (vale(s) ? todas : fuera).add(s) }
  zonas.flat().forEach(o => apunta(u16(o)))
  for (const [p, n] of equipos) for (let i = 0; i < n; i++) apunta(u16(R(p) + MU.mon * i + 20))
  const lista = [...todas].sort((a, b) => a - b)
  if (lista.length < 20) throw Error('Hay muy pocos Pokémon para elegir')
  const parecida = (s, de = lista) => {
    if (!todas.has(s) && !fuera.has(s) && !legend(s)) return s
    const f = fuerza(s)
    for (let m = .08; ; m += .04) { const c = de.filter(x => Math.abs(fuerza(x) - f) <= f * m); if (c.length >= Math.min(10, de.length)) return c[azar(c.length)] }
  }
  const nuevo = (s, total) => !total ? parecida(s) : todas.has(s) || fuera.has(s) || legend(s) ? lista[azar(lista.length)] : s
  const fin = s => { for (let k = 0, e; k < 3 && (e = evos(s).filter(x => todas.has(x))).length; k++) s = e[azar(e.length)]; return s }
  const hecho = new Set()
  for (const z of zonas) {
    const cambio = new Map()
    for (const o of z) {
      if (hecho.has(o)) continue
      hecho.add(o)
      const s = u16(o)
      if (!s) continue
      if (!cambio.has(s)) cambio.set(s, nuevo(s, op.salvTotal))
      w16(o, cambio.get(s))
    }
  }
  // entrenadores: sin ataques ni habilidad fijos, cada uno lleva los de su especie y nivel
  for (const [p, n] of equipos) for (let i = 0; i < n; i++) {
    const o = R(p) + MU.mon * i, s = u16(o + 20), nivel = rom[o + 26]
    if (!s || s >= MU.nEsp) continue
    const x = nuevo(s, op.entrTotal), nv = op.duros ? Math.min(100, Math.ceil(nivel * 1.2)) : nivel
    w16(o + 20, op.ultima && nv >= 40 ? fin(x) : x)
    rom[o + 26] = nv
    for (let k = 0; k < 4; k++) w16(o + 12 + 2 * k, 0)
    w16(o + 24, 0)
    rom[o + 29] &= ~0x60                                            // sin sexo fijo
  }
  return rom
}
