// Saca los juegos (.gba) de los archivos que anade cada uno, tambien de dentro de un .zip. Todo pasa en el navegador: no se sube nada
export const CLASES = ['LGPIKA', 'ROJOFUEGO', 'QUETZAL', 'MURCIA']      // en este orden van las cifras de «tiene»: 0 le falta, 1 version correcta, 2 otra version
// SHA-256 de la copia con la que se ha probado todo. Solo es una huella: de aqui no se puede sacar el juego
const BUENAS = {
  LGPIKA: '9058b37c5851ae39c4ddcff66d1ff8a7ddeace8244dc054f2a36999b122bcc31',
  ROJOFUEGO: 'ab696c065639e4d73c3c3ed9d4fbf9c7fed593761f3b6746256ff82465596554',
  QUETZAL: '29862991591328edd0d1a35b6fd6064e996859dd3d8fe6c2159e6fd6daddf880',
  MURCIA: '8d276013deefcbd7ff453cc66850cc9a108f8f3b1608011511060a8de255ddeb',
}
export const comoEs = (k, sello) => !sello ? 0 : BUENAS[k] === sello ? 1 : 2

const MAX = 32 << 20, esGba = d => d.length >= 0x100000 && d.length <= MAX && d[0xB2] === 0x96
const trozo = async (f, a, b) => new Uint8Array(await f.slice(a, b).arrayBuffer())

async function delZip(f) {                                   // lee solo el indice y los .gba, asi no importa lo grande que sea el zip
  const cola = await trozo(f, Math.max(0, f.size - 65557), f.size), c = new DataView(cola.buffer)
  let p = cola.length - 22
  while (p >= 0 && c.getUint32(p, true) !== 0x06054b50) p--
  if (p < 0) throw Error('El archivo ' + f.name + ' está estropeado o no es un zip.')
  const largo = c.getUint32(p + 12, true), desde = c.getUint32(p + 16, true), ind = await trozo(f, desde, desde + largo), v = new DataView(ind.buffer), r = []
  for (let i = 0; i + 46 <= ind.length && v.getUint32(i, true) === 0x02014b50;) {
    const marcas = v.getUint16(i + 8, true), modo = v.getUint16(i + 10, true), dentro = v.getUint32(i + 20, true), fuera = v.getUint32(i + 24, true), n = v.getUint16(i + 28, true), sitio = v.getUint32(i + 42, true)
    const nombre = new TextDecoder().decode(ind.subarray(i + 46, i + 46 + n)).split(/[\\/]/).pop()
    i += 46 + n + v.getUint16(i + 30, true) + v.getUint16(i + 32, true)
    if (!/\.gba$/i.test(nombre) || fuera > MAX) continue
    if (marcas & 1) throw Error('El zip ' + f.name + ' tiene contraseña. Extráelo primero.')
    if (modo && modo !== 8) throw Error('No sé abrir el zip ' + f.name + '. Extráelo primero y añade el .gba.')
    const cab = new DataView((await trozo(f, sitio, sitio + 30)).buffer), a = sitio + 30 + cab.getUint16(26, true) + cab.getUint16(28, true), t = f.slice(a, a + dentro)
    let datos
    try { datos = new Uint8Array(await (modo ? new Response(t.stream().pipeThrough(new DecompressionStream('deflate-raw'))) : t).arrayBuffer()) } catch { throw Error('El zip ' + f.name + ' está estropeado.') }
    r.push({nombre, datos})
  }
  return r
}

export async function sacarJuegos(f) {                       // -> [{nombre, datos}], o un error con el motivo
  if (/\.nds$/i.test(f.name)) throw Error(f.name + ' es de Nintendo DS. Aquí solo funcionan juegos de Game Boy Advance (.gba).')
  if (/\.(7z|rar)$/i.test(f.name)) throw Error('No sé abrir ' + f.name + '. Extráelo primero y añade el .gba.')
  const c = await trozo(f, 0, 4), zip = c[0] === 0x50 && c[1] === 0x4B
  const l = (zip ? await delZip(f) : f.size <= MAX ? [{nombre: f.name, datos: await trozo(f, 0, f.size)}] : []).filter(x => esGba(x.datos))
  if (!l.length) throw Error(zip ? 'Dentro de ' + f.name + ' no hay ningún juego de Game Boy Advance (.gba).' : f.name + ' no es un juego de Game Boy Advance (.gba).')
  return l
}
