// Guarda la partida sin que el jugador haga nada: recibe el momento exacto del juego (hecho cuando esta andando por el mapa), lo abre aparte y le pide
// al propio juego que guarde. Sale una partida normal (.sav), igual que si se hubiera guardado desde el menu. El juego de verdad ni se entera
importScripts('nucleo.js')
const FUNCIONES = {QUETZAL: [0x80C7A19, 0x81DAC25], ROJOFUEGO: [0x80591AD, 0x80DA671], LGPIKA: [0x80590D9, 0x80DA365]}      // guardar lo que se ve del mapa, guardar la partida
let M, hueco, por, res = ''                                  // por: trozos que ocupa cada copia
const pon = b => { const p = M._malloc(b.length); M.HEAPU8.set(b, p); return p }
const lua = s => { res = ''; M.ccall('web_lua', 'number', ['string'], [s]); return res }
async function abrir(rom, tipo, funciones) {
  por = tipo === 'QUETZAL' ? 16 : 14
  hueco = rom.length - 64
  while (hueco > 0 && !rom.subarray(hueco, hueco + 64).every(x => x === 255)) hueco -= 64
  const v = new DataView(rom.buffer, rom.byteOffset + hueco, 64), [mapa, todo] = funciones || FUNCIONES[tipo] || [];
  if (!mapa || !todo) throw Error('no sé guardar este juego');
  [0x4B04, 0xF000, 0xF805, 0x2000, 0x4B03, 0xF000, 0xF801, 0xE7FE, 0x4718, 0x46C0].forEach((x, i) => v.setUint16(i * 2, x, true))      // llama a las dos y se queda parado
  v.setUint32(0x14, mapa, true); v.setUint32(0x18, todo, true)
  M = await Nucleo({alLog: t => { res = t }, alEnviar: () => {}})
  const s = new Uint8Array(0x20000).fill(255)
  if (M._web_abrir(pon(rom), rom.length, pon(s), s.length, 48000)) throw Error('no arranca')
}
function guardada() {
  const p = M._malloc(4), n = M._web_guardada(p), d = M.HEAPU32[p >> 2]
  M._free(p)
  return M.HEAPU8.slice(d, d + n)
}
function vuelta(s) {                                         // cual es la ultima vez que se guardo, si esa copia esta entera
  const v = new DataView(s.buffer); let mejor = -1
  for (const desde of [0, 1]) {
    let n = -1; const hay = new Set()
    for (let i = 0; i < por; i++) {
      const o = (desde * por + i) * 4096
      if (v.getUint32(o + 0xFF8, true) !== 0x8012025) continue
      const c = v.getUint32(o + 0xFFC, true)
      if (n < 0) n = c
      if (n === c) hay.add(v.getUint16(o + 0xFF4, true))
    }
    if (hay.size === por) mejor = Math.max(mejor, n)
  }
  return mejor
}
function guardar({estado, cb}) {
  M.FS.writeFile('m', estado)
  if (lua('local f=io.open("m","rb") local s=f:read("a") f:close() return emu:loadStateBuffer(s,2)') !== 'true') throw Error('momento')
  const antes = vuelta(guardada())
  lua(`emu:write32(${cb},${0x8000001 + hueco})`)
  for (let f = 0, quieto = 0; f < 900 && quieto < 5; f++) {
    M._web_cuadro(0); M._web_sonido()
    const pc = +lua('return emu:readRegister("pc")') - 0x8000000 - hueco
    if (pc >= 0xE && pc <= 0x12) quieto++
  }
  const s = guardada(), v = vuelta(s)
  if (v !== antes + 1 && !(antes < 0 && v >= 0)) throw Error(`no ha guardado (${antes}, ${v})`)
  return s
}
let cola = Promise.resolve()
onmessage = ({data: d}) => {
  cola = cola.then(async () => { if (d.rom) await abrir(d.rom, d.tipo, d.funciones); else { const s = guardar(d); postMessage({n: d.n, sav: s}, [s.buffer]) } }).catch(e => postMessage({n: d.n, error: String(e)}))
}
