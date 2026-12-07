// Las opciones de una sala van dentro de su codigo, delante del guion. Lo usan la web y el bot de Discord.
//   Sin aleatorio: N nuzlocke, S parejas por sorteo, G y un numero: hasta esa generacion, para Quetzal (por ejemplo, NSG3-K3F9QX).  Con aleatorio: R y cinco letras que guardan todas las marcas (R0A1ZK-K3F9QX)
// El orden de esta lista no se puede cambiar: las opciones nuevas, al final. Ya no caben mas: despues de las 19 marcas va la generacion.  si: viene puesta.  rf: solo en Rojo Fuego
export const AZAR = [
  {id: 'dosEvo', bot: 'iniciales', g: 'Iniciales, rival y fijos', si: 1, rf: 1, nombre: 'Iniciales básicos con 2 evoluciones', regla: 'Iniciales al azar que evolucionan dos veces (en LGPika se empieza con Pikachu)'},
  {id: 'legendarios', bot: 'legendarios', g: 'Salvajes y entrenadores', nombre: 'Que puedan salir legendarios', regla: 'Pueden salir legendarios'},
  {id: 'ataques', bot: 'movimientos', g: 'Pokémon', si: 1, nombre: 'Movimientos al azar al subir de nivel', regla: 'Movimientos al azar al subir de nivel'},
  {id: 'habilidades', bot: 'habilidades', g: 'Pokémon', si: 1, nombre: 'Habilidades al azar', regla: 'Habilidades al azar'},
  {id: 'tipos', bot: 'tipos', g: 'Pokémon', nombre: 'Tipos al azar', regla: 'Tipos al azar'},
  {id: 'fuerza', bot: 'estadisticas', g: 'Pokémon', nombre: 'Estadísticas mezcladas', regla: 'Estadísticas mezcladas (suman lo mismo)'},
  {id: 'mts', bot: 'mt', g: 'MT y objetos', si: 1, nombre: 'MT al azar, y quién las aprende', regla: 'MT al azar, y quién las aprende'},
  {id: 'objetos', bot: 'objetos', g: 'MT y objetos', si: 1, nombre: 'Objetos del suelo mezclados', regla: 'Objetos del suelo mezclados (los que hacen falta para avanzar no se tocan)'},
  {id: 'duros', bot: 'entrenadores_fuertes', g: 'Salvajes y entrenadores', nombre: 'Entrenadores con un 20 % más de nivel', regla: 'Entrenadores con un 20 % más de nivel'},
  {id: 'captura', bot: 'captura_facil', g: 'Salvajes y entrenadores', nombre: 'Captura más fácil', regla: 'Captura más fácil'},
  {id: 'salvTotal', bot: 'salvajes_total', g: 'Salvajes y entrenadores', si: 1, nombre: 'Salvajes al azar total (sin marcar: de fuerza parecida)', regla: 'Salvajes al azar total: puede salir cualquiera en cualquier sitio'},
  {id: 'entrTotal', bot: 'entrenadores_total', g: 'Salvajes y entrenadores', si: 1, nombre: 'Entrenadores al azar total (sin marcar: de fuerza parecida)', regla: 'Entrenadores al azar total'},
  {id: 'rival', bot: 'rival', g: 'Iniciales, rival y fijos', si: 1, rf: 1, nombre: 'El rival conserva su inicial', regla: 'El rival conserva su inicial y lo evoluciona'},
  {id: 'gimnasios', bot: 'gimnasios', g: 'Salvajes y entrenadores', nombre: 'Gimnasios y Alto Mando por tipos', regla: 'Cada líder y cada miembro del Alto Mando usa un solo tipo, al azar'},
  {id: 'ultima', bot: 'ultima_evolucion', g: 'Salvajes y entrenadores', nombre: 'Entrenadores: última evolución desde el nivel 40', regla: 'Los entrenadores llevan la última evolución desde el nivel 40'},
  {id: 'llevan', bot: 'objetos_salvajes', g: 'MT y objetos', si: 1, nombre: 'Objetos al azar en los salvajes', regla: 'Los salvajes pueden llevar objetos al azar'},
  {id: 'mo', bot: 'mo', g: 'MT y objetos', si: 1, nombre: 'Todos aprenden todas las MO', regla: 'Todos aprenden todas las MO'},
  {id: 'fijos', bot: 'fijos', g: 'Iniciales, rival y fijos', si: 1, rf: 1, nombre: 'Pokémon fijos, regalados e intercambios al azar', regla: 'Pokémon fijos, regalados e intercambios al azar'},
  {id: 'correr', bot: 'correr', g: 'Varios', si: 1, nombre: 'Correr en interiores', regla: 'Se puede correr en interiores'},
]
export function leerCodigo(c) {
  const r = /^R([0-9A-Z]{5})-[A-Z2-9]{6}$/.exec(c), o = {}
  if (!r) { const m = /^([AD]?)(N?)(S?)(?:G([1-8]))?-/.exec(c); return {gen: +m?.[4] || 0, azar: !!m?.[1], distinto: m?.[1] === 'D', nuz: !!m?.[2], sorteo: !!m?.[3]} }   // A y D: salas antiguas
  const n = parseInt(r[1], 36)
  AZAR.forEach((x, i) => { o[x.id] = !!(n & 8 << i) })
  return {...o, azar: true, nuevo: true, gen: n >> 22, distinto: !!(n & 1), nuz: !!(n & 2), sorteo: !!(n & 4)}
}
// Pokemon hasta que generacion salen al azar (0: todas)
export const CON_GEN = [1, 2, 3, 4, 5, 6, 7, 8]
export const generacion = dex => [151, 251, 386, 493, 649, 721, 809, 905].findIndex(x => dex <= x) + 1 || 9
// azar: '', 'A' (igual para todos) o 'D' (distinto para cada uno).  marca(x): si esa opcion esta puesta
export function nuevoCodigo(azar, marca, nuz, sorteo, gen = 0) {
  const l = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789', fin = '-' + [...crypto.getRandomValues(new Uint8Array(6))].map(x => l[x % 32]).join('')
  if (!azar) return ((nuz ? 'N' : '') + (sorteo ? 'S' : '') + (gen ? 'G' + gen : '') || 'PIKA') + fin
  const n = AZAR.reduce((t, x, i) => t | (marca(x) ? 8 << i : 0), (azar === 'D' ? 1 : 0) | (nuz ? 2 : 0) | (sorteo ? 4 : 0) | gen << 22)
  return 'R' + n.toString(36).toUpperCase().padStart(5, '0') + fin
}
// rojo: si se sabe que el juego es Rojo Fuego (true) u otro (false)
export function reglasAzar(o, rojo) {
  const l = AZAR.filter(x => o[x.id] && !(x.rf && rojo === false)).map(x => x.regla + (x.rf && rojo === undefined && x.id !== 'dosEvo' ? ' (Rojo Fuego)' : ''))
  if (o.gen) l.push('Pokémon al azar solo hasta la ' + o.gen + '.ª generación')
  if (!o.legendarios) l.unshift('Sin legendarios salvajes ni en los entrenadores' + (o.fijos && rojo ? '' : '. Los que esperan en su sitio, como Mewtwo, ' + (o.fijos && rojo === undefined ? 'solo siguen en LGPika' : 'siguen ahí')))
  return l.map(x => x + '.')
}
