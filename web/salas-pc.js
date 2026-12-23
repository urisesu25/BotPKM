// Lo que en el ordenador hace puente.exe: une el juego con la sala de la web. Mismos mensajes (ver amigos-pc/puente.cs).
// alJuego(texto): cada carácter es un octeto. En la sala, lo nuestro empieza por MU1 para no mezclarse con los juegos de GBA.
export function puente(alJuego) {
  let sala = '', nombre = '', puesto = '0', llave = '', web = '', estado = '', lleno = '0', ws, yo = 0, tam = 3, equipos = 2, vuelta = 0, otros = [], pedido = 0, visto = Date.now()
  const limpio = s => s.replace(/[^A-Za-z0-9_-]/g, ''), octetos = t => Uint8Array.from(t, c => c.charCodeAt(0)), abierta = () => ws?.readyState === 1
  const texto = o => { if (abierta()) ws.send(JSON.stringify(o)) }
  const sentarse = () => { pedido = Date.now(); texto({t: 'sentarse', nombre: limpio(nombre), llave: limpio(llave), puesto: +puesto}) }
  const contar = () => alJuego(['E', yo, abierta() ? 1 : 0, sala, tam, equipos, lleno, estado].join('\t'))
  function carta(para, t, prescindible) {
    if (!abierta() || prescindible && ws.bufferedAmount > 20000) return
    const d = octetos('MU1\t' + t), b = new Uint8Array(d.length + 4); b.set([para, d.length & 255, d.length >> 8 & 255, d.length >> 16]); b.set(d, 4); ws.send(b)
  }
  function reconectar() {
    const v = ++vuelta; yo = 0; estado = ''; lleno = '0'; otros = []; const viejo = ws; ws = undefined; try { viejo?.close(1000) } catch {}
    if (!sala) return
    let espera = 1000
    const abrir = () => {
      if (v !== vuelta) return
      const w = new WebSocket(web + '/sala?codigo=' + encodeURIComponent(sala)); w.binaryType = 'arraybuffer'
      w.onopen = () => { if (v !== vuelta) { w.close(); return } ws = w; espera = 1000; sentarse() }
      w.onmessage = e => { if (v !== vuelta) return; typeof e.data === 'string' ? deLaSala(e.data) : cartas(new Uint8Array(e.data)) }
      w.onclose = () => { if (v !== vuelta) return; ws = undefined; yo = 0; estado = ''; otros = []; contar(); setTimeout(abrir, espera); espera = Math.min(espera * 2, 15000) }
    }
    abrir()
  }
  function cartas(b) {
    for (let p = 0; p + 4 <= b.length;) {
      const n = b[p], f = p + 4 + (b[p + 1] | b[p + 2] << 8 | b[p + 3] << 16); if (f > b.length) return
      let t = ''; for (let i = p + 4; i < f; i++) t += String.fromCharCode(b[i]); p = f
      if (!t.startsWith('MU1\t') || t.length > 60000) continue
      const i = t.indexOf('\t', 4), c = t.slice(4, i); if (i > 0 && (c === 'Y' || c === 'P')) alJuego(c + '\t' + n + t.slice(i))
    }
  }
  function deLaSala(t) {
    let m; try { m = JSON.parse(t) } catch { return }
    if (m.t === 'sentado') { yo = m.puesto; lleno = '0'; if (m.sorteo) alJuego('Z\t' + yo) }
    else if (m.t === 'ocupado') lleno = '1'
    else if (m.t === 'nopuede') alJuego('N')
    else if (m.t === 'estado') {
      const l = []; otros = []
      ;(function mirar(o) { for (const [k, x] of Object.entries(o || {})) if (/^\d+$/.test(k) && x && typeof x === 'object' && 'nombre' in x && 'jugando' in x) { if (x.conectado === true) { l.push(k + ':' + limpio(x.nombre || '')); if (+k !== yo) otros.push(+k) } } else if (x && typeof x === 'object') mirar(x) })(m)
      const busca = (o, c) => { for (const [k, x] of Object.entries(o || {})) { if (k === c && typeof x === 'number') return x; if (x && typeof x === 'object') { const r = busca(x, c); if (r !== undefined) return r } } }
      tam = busca(m, 'tam') ?? tam; equipos = busca(m, 'equipos') ?? equipos; estado = l.join(';')
    } else return
    contar()
  }
  setInterval(() => { if (abierta()) ws.send('ping'); if (sala && Date.now() - visto > 60000) { sala = ''; reconectar() } }, 25000)
  return t => {                                            // del juego
    visto = Date.now(); const i = t.indexOf('\t'), c = i < 0 ? t : t.slice(0, i), r = i < 0 ? '' : t.slice(i + 1)
    if (c === 'Y') for (const n of otros) carta(n, t, true)
    else if (c === 'P') { const j = r.indexOf('\t'), n = parseInt(r); if (j > 0 && n > 0 && n < 25) carta(n, 'P\t' + r.slice(j + 1)) }
    else if (c === 'C') {
      const p = r.split('\t'); if (p.length < 5) return
      const otra = p[0] !== sala || p[4] !== web || p[3] !== llave, cambio = String(parseInt(p[2]) || 0) !== puesto || p[1] !== nombre
      ;[sala, nombre, , llave, web] = p; puesto = String(parseInt(p[2]) || 0)
      if (otra) reconectar(); else if (cambio) { lleno = '0'; sentarse() } else if (yo === 0 && lleno === '0' && Date.now() - pedido > 4000) sentarse()
      contar()
    }
    else if (c === 'X') { sala = ''; reconectar() }
    else if (c === 'J') { const p = r.split('\t'); if (/^-?\d+$/.test(p[1])) texto({t: 'ajuste', k: limpio(p[0]), v: +p[1]}) }
    else if (c === 'S') texto({t: 'sortear'})
  }
}
