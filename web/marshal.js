// Lee y escribe datos de Ruby (Marshal 4.8), lo justo para separar un archivo enorme en trozos
function leerRuby(b) {
  let p = 2; const S = [], O = [], T = new TextDecoder('latin1')
  const ent = () => { let c = b[p++]; if (c > 127) c -= 256; if (!c) return 0; if (c > 4) return c - 5; if (c < -4) return c + 5; const n = Math.abs(c); let v = c > 0 ? 0 : -1; for (let i = 0; i < n; i++) v = c > 0 ? v + b[p++] * 2 ** (8 * i) : v - (255 - b[p++]) * 2 ** (8 * i); return v }
  const bytes = () => { const n = ent(), d = b.subarray(p, p + n); p += n; return d }, lista = n => { const r = []; for (let i = 0; i < n; i++) r.push(nodo()); return r }
  const sim = () => { const c = b[p++]; if (c === 58) { const s = T.decode(bytes()); S.push(s); return s } if (c === 59) return S[ent()]; if (c === 73) { const s = sim(); for (let n = ent(); n--;) { sim(); nodo() } return s } throw Error('símbolo ' + c) }
  const pares = () => { const r = []; for (let n = ent(); n--;) r.push([sim(), nodo()]); return r }, apunta = o => (O.push(o), o)
  function nodo() {
    const t = String.fromCharCode(b[p++])
    switch (t) {
      case '0': case 'T': case 'F': return {t}
      case 'i': return {t, v: ent()}
      case ':': case ';': p--; return {t: ':', v: sim()}
      case '@': return O[ent()]
      case 'I': { const o = nodo(); o.iv = pares(); return o }
      case 'C': { const c = sim(), o = nodo(); o.cl = c; return o }
      case 'e': { const c = sim(), o = nodo(); (o.ex ||= []).unshift(c); return o }
      case '"': case 'f': case 'c': case 'm': return apunta({t, v: bytes()})
      case '/': { const o = apunta({t, v: bytes()}); o.op = b[p++]; return o }
      case 'l': { const o = apunta({t, s: b[p++]}), n = ent(); o.v = b.subarray(p, p += n * 2); return o }
      case '[': { const o = apunta({t}); o.v = lista(ent()); return o }
      case '{': case '}': { const o = apunta({t}); o.v = lista(ent() * 2); if (t === '}') o.d = nodo(); return o }
      case 'o': case 'S': { const o = apunta({t}); o.c = sim(); o.v = pares(); return o }
      case 'u': { const o = {t, c: sim(), v: bytes()}; return apunta(o) }
      case 'U': { const o = apunta({t}); o.c = sim(); o.v = nodo(); return o }
    }
    throw Error('dato ' + t + ' en ' + p)
  }
  return nodo()
}
function escribirRuby(raiz) {
  let b = new Uint8Array(1 << 16), p = 0; const S = new Map(), O = new Map(), sitio = n => { if (p + n > b.length) { const c = new Uint8Array(Math.max(b.length * 2, p + n)); c.set(b); b = c } }
  const un = c => { sitio(1); b[p++] = c }, tipo = t => un(t.charCodeAt(0)), crudo = d => { sitio(d.length); b.set(d, p); p += d.length }
  const ent = v => { if (!v) return un(0); if (v > 0 && v < 123) return un(v + 5); if (v < 0 && v > -124) return un(v - 5 & 255); const r = []; let x = v; for (let i = 0; i < 4; i++) { r.push(x & 255); x >>= 8; if (x === 0 || x === -1 && v < 0) { if (v > 0 && x === 0 || v < 0) break } } un(v > 0 ? r.length : 256 - r.length); r.forEach(un) }
  const sim = s => { if (S.has(s)) { tipo(';'); ent(S.get(s)) } else { S.set(s, S.size); tipo(':'); ent(s.length); for (let i = 0; i < s.length; i++) un(s.charCodeAt(i)) } }
  const pares = L => { ent(L.length); for (const [k, v] of L) { sim(k); nodo(v) } }
  function nodo(o) {
    if ('0TF'.includes(o.t)) return tipo(o.t)
    if (o.t === 'i') { tipo('i'); return ent(o.v) }
    if (o.t === ':') return sim(o.v)
    if (O.has(o)) { tipo('@'); return ent(O.get(o)) }
    if (o.iv) tipo('I'); for (const e of o.ex || []) { tipo('e'); sim(e) } if (o.cl) { tipo('C'); sim(o.cl) }
    tipo(o.t); if (o.t !== 'u') O.set(o, O.size)
    if ('"fcm/'.includes(o.t)) { ent(o.v.length); crudo(o.v); if (o.t === '/') un(o.op) }
    else if (o.t === 'l') { un(o.s); ent(o.v.length / 2); crudo(o.v) }
    else if (o.t === '[') { ent(o.v.length); o.v.forEach(nodo) }
    else if (o.t === '{' || o.t === '}') { ent(o.v.length / 2); o.v.forEach(nodo); if (o.d) nodo(o.d) }
    else if (o.t === 'o' || o.t === 'S') { sim(o.c); pares(o.v) }
    else if (o.t === 'u') { sim(o.c); ent(o.v.length); crudo(o.v); O.set(o, O.size) }
    else { sim(o.c); nodo(o.v) }
    if (o.iv) pares(o.iv)
  }
  un(4); un(8); nodo(raiz); return b.slice(0, p)
}
// Las animaciones de combate: cada una en su archivo, y un índice con los nombres
function separarAnimaciones(d) {
  const r = leerRuby(d), L = (r.iv || r.v).find?.(x => x[0] === '@array')?.[1].v || r.v, nombres = [], T = []
  if (!Array.isArray(L) || L.length < 5) return []
  const lat = new TextDecoder('latin1')
  L.forEach((a, i) => { const n = (a.iv || (a.t === 'o' ? a.v : [])).find(x => x[0] === '@name')?.[1]; nombres.push(a.t === '0' ? '-' : '+' + (n?.v ? lat.decode(n.v) : '')); if (a.t !== '0') T.push([`Data/anim/${i}.dat`, escribirRuby(a)]) })
  T.push(['Data/anim/indice.txt', Uint8Array.from(nombres.join('\n'), c => c.charCodeAt(0))]); return T
}
