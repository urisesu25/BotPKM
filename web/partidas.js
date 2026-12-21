// Las partidas de este navegador. Cada juego (y cada sala aleatoria o Nuzlocke) tiene su lista, y se elige con cual seguir
const letra = c => c >= 0xBB && c <= 0xD4 ? String.fromCharCode(65 + c - 0xBB) : c >= 0xD5 && c <= 0xEE ? String.fromCharCode(97 + c - 0xD5) : c >= 0xA1 && c <= 0xAA ? String(c - 0xA1) : c ? '' : ' '
export function dueno(sav) {                                 // {id, nombre} de quien juega esa partida (nuzQ: si es de Quetzal, que es Nuzlocke), o nada si no es una partida
  const v = new DataView(sav.buffer, sav.byteOffset, sav.length); let r, mejor = -1
  for (let o = 0; o + 4096 <= sav.length; o += 4096) {
    if (v.getUint32(o + 0xFF8, true) !== 0x8012025 || v.getUint16(o + 0xFF4, true)) continue
    const n = v.getUint32(o + 0xFFC, true)
    if (n > mejor) { mejor = n; const b = sav.subarray(o, o + 14), t = [...b.subarray(0, 7)], f = t.indexOf(255); r = {id: String(b), nombre: t.slice(0, f < 0 ? 7 : f).map(letra).join(''), nuzQ: !!(sav[o + 0x2D1] & 0x40)} }
  }
  return r
}
export class Partidas {
  constructor(leer, guardar, borrar, claves) { Object.assign(this, {leer, guardar, borrar, claves, otras: [], cajon: '', lista: [], actual: null, cola: Promise.resolve()}) }
  async abrir(cajon, sala) {                                 // se queda elegida la ultima de esta sala o, si no hay, la ultima
    let l = await this.leer('lista' + cajon)
    if (!l) {                                                // de cuando solo habia una
      l = []
      const hechos = await this.leer('hechos' + cajon), nuz = await this.leer('nuz' + cajon)
      for (const [k, nota] of [['sav', ''], ['anterior', 'La que tenías antes de traer el archivo']]) {
        const sav = await this.leer(k + cajon)
        if (sav) l.push(await this.hacer({sav, hechos, nuz}, {nota}))
      }
      if (l.length) await this.guardar('lista' + cajon, l)
    }
    const otras = [], sello = cajon.split('-')[0]              // las de otras salas aleatorias o Nuzlocke del mismo juego: se juegan alli
    for (const k of await this.claves()) if (String(k).startsWith('lista' + sello) && k !== 'lista' + cajon) for (const x of await this.leer(k)) otras.push({...x, sala: k.slice(5 + sello.length + 1) || x.sala, suelta: k === 'lista' + sello})
    this.otras = otras.filter(x => x.sala).sort((a, b) => b.cuando - a.cuando)
    this.cajon = cajon; this.lista = l; this.empezada = false
    const orden = [...l].sort((a, b) => b.cuando - a.cuando)
    this.actual = (orden.find(x => x.sala === sala) || orden[0])?.id || null
  }
  async hacer(datos, mas) {
    const id = Date.now().toString(36) + Math.random().toString(36).slice(2, 8)
    await this.guardar('p' + id, datos)
    return {id, cuando: 0, quien: dueno(datos.sav)?.nombre || '', nuzQ: dueno(datos.sav)?.nuzQ, ...mas}
  }
  una(id = this.actual) { return this.lista.find(x => x.id === id) }
  datos(id = this.actual) { return id ? this.leer('p' + id) : undefined }
  traer(sav, nota) {                                         // una partida de un archivo: se anade, no cambia ninguna
    return this.turno(async () => {
      const yo = dueno(sav)?.id, d = {sav}
      for (const x of this.lista) { const v = await this.datos(x.id); if (v && dueno(v.sav)?.id === yo) { d.hechos = v.hechos; d.nuz = v.nuz; d.habs = v.habs; break } }
      const x = await this.hacer(d, {nota, cuando: Date.now()})
      this.lista.push(x); this.actual = x.id
      await this.guardar('lista' + this.cajon, this.lista)
    })
  }
  apuntar(cambios, mas) {                                    // lo que se va guardando al jugar
    return this.turno(async () => {
      let x = this.una(), d = x && await this.datos()
      if (!x) { if (!cambios.sav) return; x = await this.hacer(d = cambios, {}); this.lista.push(x); this.actual = x.id; this.empezada = true }
      else {
        if (!this.empezada) { this.empezada = true; x.antes = x.cuando || 1; await this.guardar('a' + x.id, {sav: d.sav, hechos: d.hechos, nuz: d.nuz, habs: d.habs}) }      // como estaba antes de esta vez
        await this.guardar('p' + x.id, {...d, ...cambios})
      }
      if (cambios.sav) { const d = dueno(cambios.sav); if (d) { x.quien = d.nombre; x.nuzQ = d.nuzQ } }
      Object.assign(x, mas, {nota: ''})
      await this.guardar('lista' + this.cajon, this.lista)
    })
  }
  llamar(id, titulo) { return this.turno(() => { this.una(id).titulo = titulo; return this.guardar('lista' + this.cajon, this.lista) }) }
  volver(id) {                                               // cambia la partida por la copia de antes de la ultima vez (y al reves)
    return this.turno(async () => {
      const x = this.una(id), a = await this.leer('a' + id), d = await this.datos(id)
      if (!a) return
      await this.guardar('p' + id, a); await this.guardar('a' + id, d)
      const c = x.cuando; x.cuando = x.antes; x.antes = c; x.foto = ''
      await this.guardar('lista' + this.cajon, this.lista)
    })
  }
  quitar(id) {
    return this.turno(async () => {
      this.lista = this.lista.filter(x => x.id !== id)
      if (this.actual === id) this.actual = null
      await this.guardar('lista' + this.cajon, this.lista); await this.borrar('p' + id); await this.borrar('a' + id)
    })
  }
  turno(f) { const r = this.cola.then(f); this.cola = r.catch(() => {}); return r }
}
