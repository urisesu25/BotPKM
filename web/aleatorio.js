// Cambia los Pokemon de un juego. Con la misma clave (el codigo de la sala) sale siempre lo mismo, asi que todos tienen el mismo mundo.
// Solo usa especies que el propio juego ya hace aparecer, y cada una se cambia por otra de fuerza parecida.
const JUEGOS = {
  LGPIKA: {salvajes: 0x736860, entrenadores: 0x23EAC8, nentr: 743, especies: 0xA02B50, mapas: 0x3526A8},
  ROJOFUEGO: {salvajes: 0x3C53A8, entrenadores: 0x23A234, nentr: 743, especies: 0x24FF4C, nombres: 0x24164C,
    iniciales: [{o: 0x169C49, s: 1, texto: 0x18E583, rival: 327}, {o: 0x169E16, s: 7, texto: 0x18E51C, rival: 326}, {o: 0x169E4C, s: 4, texto: 0x18E4AD, rival: 328}]},
}
const LEGENDARIOS = new Set([144, 145, 146, 150, 151])
export function cual(rom) {
  const c = String.fromCharCode(...rom.subarray(0xAC, 0xB0))
  if (c === 'BPEE') return 'QUETZAL'
  if (c === 'BPRS') return 'ROJOFUEGO'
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
export function aleatorio(original, clave) {
  const G = JUEGOS[cual(original)]
  if (!G) throw Error('Este juego no admite el modo aleatorio')
  const rom = original.slice(), v = new DataView(rom.buffer), u16 = o => v.getUint16(o, true), u32 = o => v.getUint32(o, true), w16 = (o, x) => v.setUint16(o, x, true)
  const azar = dado(clave), fuerza = s => { let t = 0; for (let i = 0; i < 6; i++) t += rom[G.especies + 28 * s + i]; return t }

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
  const vistos = G.mapas ? objetos(v, rom, G.mapas) : []            // LGPika: los que se ven andando por la hierba

  const todas = new Set()
  const apunta = s => { if (s && s < 1300 && fuerza(s) > 150 && !LEGENDARIOS.has(s)) todas.add(s) }
  zonas.flat().forEach(o => apunta(u16(o)))
  for (const [p, e] of equipos) for (let i = 0; i < e.n; i++) apunta(u16(p - 0x8000000 + i * (e.modo & 1 ? 16 : 8) + 4))
  vistos.forEach(x => apunta(x.especie))
  const lista = [...todas].sort((a, b) => a - b)
  const parecida = (s, de = lista) => {
    if (!todas.has(s)) return s
    const f = fuerza(s)
    for (let m = .08; ; m += .04) { const c = de.filter(x => Math.abs(fuerza(x) - f) <= f * m); if (c.length >= Math.min(10, de.length)) return c[azar(c.length)] }
  }

  const hecho = new Set()
  for (const z of zonas) {
    const cambio = new Map()
    for (const o of z) {
      if (hecho.has(o)) continue
      hecho.add(o)
      const s = u16(o)
      if (!s) continue
      if (!cambio.has(s)) cambio.set(s, parecida(s))
      w16(o, cambio.get(s))
    }
  }
  for (const [p, e] of equipos) {
    const b = p - 0x8000000, largo = e.modo & 1 ? 16 : 8
    for (let i = 0; i < e.n; i++) {                                 // sin ataques fijos: cada uno lleva los de su especie y nivel
      const o = b + i * largo, d = b + i * 8, iv = u16(o), nivel = u16(o + 2), s = u16(o + 4), obj = e.modo === 3 || e.modo === 2 ? u16(o + 6) : 0
      w16(d, iv); w16(d + 2, nivel); w16(d + 4, parecida(s)); w16(d + 6, obj)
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
    if (!porMapa.has(k)) porMapa.set(k, parecida(x.especie, conDibujo))
    const s = guion.get(x.guion) || porMapa.get(k)
    guion.set(x.guion, s)
    w16(x.guion + 20, s); w16(x.guion + 27, grito.get(s)); rom[x.objeto + 1] = dibujo.get(s)
  }
  const I = G.iniciales
  if (I?.every(x => rom[x.o] === 0x16 && u16(x.o + 1) === 0x4002 && u16(x.o + 3) === x.s)) {
    const nuevo = new Map()                                         // tres iniciales distintos; el rival coge el de la bola que le toca
    for (const x of I) { let n; do n = parecida(x.s); while ([...nuevo.values()].includes(n)); nuevo.set(x.s, n) }
    for (const x of I) {
      const n = nuevo.get(x.s), p = u32(G.entrenadores + 40 * x.rival + 36) - 0x8000000
      w16(x.o + 3, n)
      if (nuevo.has(u16(x.o + 8))) w16(x.o + 8, nuevo.get(u16(x.o + 8)))
      w16(p + 4, n)                                                 // el primer combate contra el rival
      const m = []; for (let k = 0; k < 10 && rom[G.nombres + 11 * n + k] !== 255; k++) m.push(rom[G.nombres + 11 * n + k])
      // "¡Así que NOMBRE!  Bueno, <jugador>, ¿te lo quedas?"
      rom.set([0x52, ...letras('As'), 0x6F, 0, ...letras('que'), 0, ...m, 0xAB, 0xFB, ...letras('Bueno'), 0xB8, 0, 0xFD, 1, 0xB8, 0xFE, 0x51, ...letras('te'), 0, ...letras('lo'), 0, ...letras('quedas'), 0xAC, 0xFF], x.texto)
    }
  }
  return rom
}
const letras = t => [...t].map(c => c >= 'a' ? c.charCodeAt(0) - 97 + 0xD5 : c.charCodeAt(0) - 65 + 0xBB)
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
        if (rom[q] !== 0x25 || rom[q + 19] !== 0xB6 || rom[q + 25] !== 0x30 || rom[q + 26] !== 0xA1 || [66, 92, 140].includes(d) || LEGENDARIOS.has(especie)) continue
        r.push({mapa: m, objeto: o, guion: q, especie, dibujo: d, grito: v.getUint16(q + 27, true)})
      }
    }
  }
  return r
}
