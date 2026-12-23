// Pasa el juego del jugador (su .zip o su carpeta) a un paquete sin comprimir dentro del navegador. No sale nada del dispositivo.
importScripts('marshal.js')
const SIRVE = /^(Audio|Data|Fonts|Graphics|Plugins|Ruby Library [\d.]+)\/|^(Game\.ini|soundfont\.sf2|preload\.rb)$/i, FUERA = /copia en conflicto|conflicted copy|(^|\/)(thumbs\.db|desktop\.ini)$/i
const T = new Uint32Array(256).map((_, n) => { for (let k = 0; k < 8; k++) n = n & 1 ? n >>> 1 ^ 0xEDB88320 : n >>> 1; return n })
const crc = d => { let c = -1; for (let i = 0; i < d.length; i++) c = T[(c ^ d[i]) & 255] ^ c >>> 8; return ~c >>> 0 }
const DOS = 'ÇüéâäàåçêëèïîìÄÅÉæÆôöòûùÿÖÜø£Ø×ƒáíóúñÑªº¿®¬½¼¡«»░▒▓│┤ÁÂÀ©╣║╗╝¢¥┐└┴┬├─┼ãÃ╚╔╩╦╠═╬¤ðÐÊËÈıÍÎÏ┘┌█▄¦Ì▀ÓßÔÒõÕµþÞÚÛÙýÝ¯´­±‗¾¶§÷¸°¨·¹³²■ '
function nombre(b, utf) { if (utf) return new TextDecoder().decode(b); try { return new TextDecoder('utf-8', {fatal: true}).decode(b) } catch { return [...b].map(c => c < 128 ? String.fromCharCode(c) : DOS[c - 128]).join('') } }

function indice(L, vacios) {
  const b = [], num = n => { for (let k = 0; k < 5; k++) if (n < 2 ** (7 * (k + 1))) { b.push(0xFF00 >> k & 0xFF | Math.floor(n / 2 ** (8 * k))); for (let i = 0; i < k; i++) b.push(Math.floor(n / 2 ** (8 * i)) & 255); return } }
  const bits = v => { for (let i = 0; i < v.length; i += 8) b.push(v.slice(i, i + 8).reduce((t, x, j) => t | x << 7 - j, 0)) }, N = L.length, V = vacios.length
  b.push(1, 4, 6); num(0); num(N); b.push(9); for (const x of L) num(x[1]); b.push(0, 7, 11); num(N); b.push(0); for (let i = 0; i < N; i++) b.push(1, 1, 0)
  b.push(12); for (const x of L) num(x[1]); b.push(0, 0, 5); num(N + V)
  if (V) { b.push(14); num(Math.ceil((N + V) / 8)); bits([...Array(N).fill(0), ...Array(V).fill(1)]); b.push(15); num(Math.ceil(V / 8)); bits(Array(V).fill(1)) }
  const T = [...L, ...vacios]; b.push(17); num(1 + T.reduce((a, x) => a + 2 * x[0].length + 2, 0)); b.push(0)
  for (const [n] of T) { for (let i = 0; i < n.length; i++) { const c = n.charCodeAt(i); b.push(c & 255, c >> 8) } b.push(0, 0) }
  b.push(0, 0); return new Uint8Array(b)
}

async function leerZip(f) {
  const cola = new Uint8Array(await f.slice(Math.max(0, f.size - 66000)).arrayBuffer()); let p = cola.length - 22
  while (p >= 0 && !(cola[p] === 80 && cola[p + 1] === 75 && cola[p + 2] === 5 && cola[p + 3] === 6)) p--
  if (p < 0) throw Error('Ese archivo no es un .zip. Si es .rar o .7z, descomprímelo y vuelve a comprimirlo en .zip.')
  const v = new DataView(cola.buffer, p), largo = v.getUint32(12, true), en = v.getUint32(16, true)
  if (en === 0xFFFFFFFF) throw Error('Ese .zip es demasiado grande.')
  const c = new Uint8Array(await f.slice(en, en + largo).arrayBuffer()), d = new DataView(c.buffer), r = []
  for (let i = 0; i + 46 <= c.length && d.getUint32(i, true) === 0x02014b50;) {
    const n = d.getUint16(i + 28, true), x = d.getUint16(i + 30, true), k = d.getUint16(i + 32, true), flags = d.getUint16(i + 8, true), met = d.getUint16(i + 10, true), pide = d.getUint32(i + 20, true), tam = d.getUint32(i + 24, true), sitio = d.getUint32(i + 42, true), suma = d.getUint32(i + 16, true)
    const ruta = nombre(c.subarray(i + 46, i + 46 + n), flags & 2048).replaceAll('\\', '/')
    if (!ruta.endsWith('/')) r.push({ruta, tam, suma, sitio, leer: async () => {
      if (flags & 1) throw Error('Ese .zip tiene contraseña.')
      const h = new DataView(await f.slice(sitio, sitio + 30).arrayBuffer()), en = sitio + 30 + h.getUint16(26, true) + h.getUint16(28, true), b = f.slice(en, en + pide)
      if (met === 0) return new Uint8Array(await b.arrayBuffer())
      if (met !== 8) throw Error('Ese .zip usa una compresión que el navegador no sabe abrir.')
      return new Uint8Array(await new Response(b.stream().pipeThrough(new DecompressionStream('deflate-raw'))).arrayBuffer())
    }})
    i += 46 + n + x + k
  }
  return r
}

onmessage = async ({data: {archivos, propios}}) => {
  let s
  try {
    let L = archivos.length === 1 && /\.zip$/i.test(archivos[0].f.name) ? await leerZip(archivos[0].f) : archivos.map(({f, ruta}) => ({ruta, tam: f.size, leer: async () => new Uint8Array(await f.arrayBuffer())}))
    const ini = L.filter(x => /(^|\/)Game\.ini$/i.test(x.ruta)).sort((a, b) => a.ruta.length - b.ruta.length)[0]
    if (!ini) throw Error('Ahí no está el juego: falta Game.ini. Elige la carpeta donde está Game.exe, o el .zip que la contiene.')
    const base = ini.ruta.slice(0, -8)
    L = L.filter(x => x.ruta.startsWith(base)).map(x => ({...x, ruta: x.ruta.slice(base.length)})).filter(x => SIRVE.test(x.ruta) && !FUERA.test(x.ruta))
    const texto = new TextDecoder('latin1').decode(await ini.leer()), titulo = /^Title=(.*)$/mi.exec(texto)?.[1].trim() || ''
    if (!L.some(x => /^Data\/(Scripts\.rxdata|PluginScripts\.rxdata|System\.rxdata)$/i.test(x.ruta))) throw Error('Este juego no es de los que se pueden abrir aquí (no tiene Data/Scripts.rxdata a la vista).')
    const anil = L.some(x => /^Data\/PluginScripts\.rxdata$/i.test(x.ruta)), id = anil ? 'anil' : /[oó]palo/i.test(titulo) ? 'opalo' : L.some(x => /^Graphics\/Titles\/intro1\./i.test(x.ruta)) && /essentials|murcia/i.test(titulo) ? 'murcia' : titulo.toLowerCase().normalize('NFD').replace(/[^a-z0-9]+/g, '').slice(0, 24) || 'juego'
    const t = 'BotPKM ' + id, cod = new TextEncoder()
    L = L.filter(x => !/^Game\.ini$/i.test(x.ruta))
    const mios = {'Game.ini': texto.replace(/^Title=.*$/mi, 'Title=' + t), 'mkxp.json': JSON.stringify({rgssVersion: 1, preloadScript: ['movil/movil.rb'], ...propios.config}), 'movil/movil.rb': propios.arranque}
    for (const k in mios) { const d = cod.encode(mios[k]); L.push({ruta: k, tam: d.length, leer: async () => d}) }
    const an = L.find(x => /^Data\/PkmnAnimations\.rxdata$/i.test(x.ruta))
    if (an) try { for (const [ruta, d] of separarAnimaciones(await an.leer())) L.push({ruta, tam: d.length, leer: async () => d}) } catch (e) { console.warn('animaciones sin separar', e.message) }      // si no se puede, el juego las carga enteras, más despacio
    const raiz = await navigator.storage.getDirectory(), total = L.reduce((a, x) => a + x.tam, 0)
    const est = await navigator.storage.estimate?.(); if (est?.quota && est.quota - est.usage < total * 1.05) throw Error(`No hay sitio: hacen falta ${Math.ceil(total / 1e6)} MB libres.`)
    s = await (await raiz.getFileHandle(id + '.7z', {create: true})).createSyncAccessHandle(); s.truncate(0)
    // Paquete .7z sin comprimir: el motor lee su índice de una vez (con un .zip tardaba medio minuto más en abrirse)
    let en = 32, hecho = 0, aviso = 0; const hechos = [], vacios = [], w = d => { let n = 0; while (n < d.length) n += s.write(d.subarray(n), {at: en + n}); en += d.length }
    const cola = []; let i = 0      // se leen varios a la vez para que no tarde, pero se escriben en orden
    while (i < L.length || cola.length) {
      while (i < L.length && cola.length < 12) { const x = L[i++]; cola.push(x.leer().then(d => [x, d])) }
      const [x, d] = await cola.shift()
      if (x.suma !== undefined && x.suma !== crc(d)) throw Error('El .zip está dañado: ' + x.ruta)
      if (d.length) { w(d); hechos.push([x.ruta, d.length]) } else vacios.push([x.ruta, 0])
      hecho += d.length
      if (performance.now() - aviso > 200) { aviso = performance.now(); postMessage({van: hecho / total}) }
    }
    const N = hechos.length, donde = en, h = indice(hechos, vacios), cab = new Uint8Array(32), v = new DataView(cab.buffer)
    w(h); cab.set([0x37, 0x7A, 0xBC, 0xAF, 0x27, 0x1C, 0, 4]); v.setUint32(12, donde - 32, true); v.setUint32(20, h.length, true); v.setUint32(28, crc(h), true); v.setUint32(8, crc(cab.subarray(12)), true); s.write(cab, {at: 0})
    s.flush(); s.close(); postMessage({listo: {id, titulo, carpeta: t, anil, tam: en, archivos: N}})
  } catch (e) { try { s?.truncate(0); s?.close() } catch {} postMessage({error: e.name === 'QuotaExceededError' ? 'No hay sitio en el dispositivo.' : e.message}) }
}
