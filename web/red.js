// Correo seguro entre jugadores: numera los paquetes, y si hay un corte vuelve a mandar lo que no ha llegado, en orden y sin repetir.
// Paquete: mi vez(4) su vez(4) numero(4) recibido hasta(4) y trozos [largo(3) datos]...   numero 0: solo avisa de lo recibido.
// "vez" es un numero al azar por cada vez que alguien abre la partida: si recarga la pagina, se empieza de cero con esa persona.
const junta = t => { const b = new Uint8Array(t.reduce((s, x) => s + x.length, 0)); let o = 0; for (const x of t) { b.set(x, o); o += x.length } return b }
const largo = (b, o) => b[o] | b[o + 1] << 8 | b[o + 2] << 16
export class Red {
  constructor(vez, entregar) { this.vez = vez >>> 0; this.entregar = entregar; this.pares = {}; this.ultimo = -1e9; this.repetidos = 0 }
  poner(n, vez) {                                            // quien esta y con que vez (0: se ha ido). Devuelve true si es alguien nuevo
    vez >>>= 0
    if (!vez) { delete this.pares[n]; return false }
    if (this.pares[n]?.vez === vez) return false
    this.pares[n] = {vez, num: 0, cola: [], pend: [], hasta: 0, debo: 0}
    return true
  }
  enviar(n, d) { this.pares[n]?.cola.push(d.slice()) }
  repetir(n) { for (const k in this.pares) if (!n || +k === +n) for (const x of this.pares[k].pend) x.t = -1e9 }
  paquete(p, num, datos) {
    const c = new Uint8Array(16), v = new DataView(c.buffer)
    v.setUint32(0, this.vez, true); v.setUint32(4, p.vez, true); v.setUint32(8, num, true); v.setUint32(12, p.hasta, true)
    p.debo = 0
    return datos ? junta([c, datos]) : c
  }
  echar(ya, cada) {                                          // lo que toca mandar ahora, listo para la sala: para(1) largo(3) paquete...  o null
    if (ya - this.ultimo < cada) return null
    const t = []
    for (const n in this.pares) {
      const p = this.pares[n], sal = []
      if (p.pend[0] && ya - p.pend[0].t > 2500) for (const x of p.pend) { x.t = ya; this.repetidos++; sal.push(this.paquete(p, x.num, x.datos)) }
      if (p.cola.length) {
        const d = junta(p.cola.flatMap(x => [new Uint8Array([x.length, x.length >> 8, x.length >> 16]), x]))
        p.cola = []; p.pend.push({num: ++p.num, datos: d, t: ya}); sal.push(this.paquete(p, p.num, d))
      }
      if (!sal.length && p.debo && ya - p.debo > 600) sal.push(this.paquete(p, 0))
      for (const x of sal) t.push(new Uint8Array([n, x.length, x.length >> 8, x.length >> 16]), x)
    }
    if (!t.length) return null
    this.ultimo = ya
    return junta(t)
  }
  recibir(b, ya) {                                           // de(1) largo(3) paquete...
    for (let o = 0; o + 4 <= b.length;) {
      const de = b[o], f = o + 4 + largo(b, o + 1), q = b.subarray(o + 4, f), p = this.pares[de]
      o = f
      if (!p || q.length < 16) continue
      const v = new DataView(q.buffer, q.byteOffset), num = v.getUint32(8, true), hasta = v.getUint32(12, true)
      if (v.getUint32(0, true) !== p.vez || v.getUint32(4, true) !== this.vez) continue
      while (p.pend[0]?.num <= hasta) p.pend.shift()
      if (!num) continue
      p.debo ||= ya
      if (num !== p.hasta + 1) continue                      // repetido, o falta uno de antes (ya lo volvera a mandar)
      p.hasta = num
      for (let k = 16; k + 3 <= q.length;) { const g = k + 3 + largo(q, k); this.entregar(de, q.slice(k + 3, g)); k = g }
    }
  }
}
// Quien esta: aguanta 12 segundos a quien se le corta la conexion. Devuelve los presentes y, en "nuevos", a quien hay que dar de baja y alta
export class Presentes {
  constructor() { this.v = {} }
  mirar(jugadores, yo, ya, red) {
    const nuevos = []
    for (let n = 1; n <= 24; n++) {
      const j = jugadores[n], x = this.v[n]
      if (n === yo || (j && x && j.vez !== x.vez)) { delete this.v[n]; red.poner(n, 0) }
      if (n === yo) continue
      if (j?.jugando) {
        if (red.poner(n, j.vez)) nuevos.push(n); else if (this.v[n]?.fuera) red.repetir(n)
        this.v[n] = {vez: j.vez, fuera: 0}
      } else if (this.v[n]) {
        this.v[n].fuera ||= ya
        if (!j || ya - this.v[n].fuera > 12000) { delete this.v[n]; red.poner(n, 0) }
      }
    }
    return {todos: Object.keys(this.v).map(n => (+n).toString(36)).join(''), nuevos}      // una cifra por jugador: 1..9, a..o
  }
}
