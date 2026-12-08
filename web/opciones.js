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
// Reglas de Quetzal, en el mismo orden que su menu de partida nueva. n: posicion de la primera en la memoria del juego. Cada regla: [nombre, valores, el de siempre]
export const QUETZAL = [
  {g: 'Aleatorio', n: 0, l: [
    ['Modo aleatorio', ['No', 'Sí'], 0],
    ['Pokémon inicial', ['No', 'Al azar'], 0],
    ['Iniciales para elegir', ['Uno', 'Tres', 'La lista completa'], 2],
    ['Pokémon salvajes', ['No', 'Al azar'], 0],
    ['Pokémon de entrenadores', ['No', 'Al azar'], 0],
    ['Pokémon estáticos', ['No', 'Al azar'], 0],
    ['Huevos', ['No', 'Al azar'], 0],
    ['De fuerza parecida', ['Sí', 'No'], 0],
    ['Incluir legendarios', ['No', 'Sí'], 0],
    ['Tipos', ['No', 'Al azar'], 0],
    ['Movimientos', ['No', 'Al azar'], 0],
    ['Habilidades', ['No', 'Al azar'], 0],
    ['Evoluciones', ['No', 'Al azar'], 0],
    ['Capacidad de evolucionar', ['No', 'Al azar'], 0],
    ['Tabla de tipos', ['No', 'Al azar'], 0],
    ['Objetos', ['No', 'Al azar'], 0],
    ['Modo caos (no recomendado)', ['No', 'Sí'], 0],
  ]},
  {g: 'Nuzlocke', n: 18, l: [
    ['Nuzlocke', ['No', 'Normal', 'Difícil: perder borra la región'], 0],
    ['Vidas', ['Ilimitadas', '1', '2', '3', '4', '5', '6', '7', '8', '9', '10', '11', '12', '13', '14', '15', '16', '17', '18', '19', '20', '21', '22', '23', '24', '25'], 0],
    ['No contar los repetidos', ['Sí', 'No'], 0],
    ['Capturar siempre los shiny', ['Sí', 'No'], 1],
    ['Capturar siempre los radiantes', ['Sí', 'No'], 1],
    ['Ocultar salvajes hasta el primer encuentro', ['Sí', 'No'], 0],
    ['Combates coop del juego', ['Sí', 'No'], 0],
    ['Intercambios', ['Sí', 'No'], 1],
    ['Motes obligatorios', ['Sí', 'No'], 1],
    ['Los debilitados', ['Van al PC', 'Se liberan'], 0],
    ['Revivir uno con cada medalla', ['Sí', 'No'], 1],
  ]},
  {g: 'Desafíos', n: 30, l: [
    ['Dificultad', ['Muy fácil', 'Fácil', 'Normal', 'Difícil', 'Muy difícil'], 2],
    ['Equipos de los gimnasios', ['Normales', 'Con legendarios'], 0],
    ['Escalado de nivel de los rivales', ['Automático', 'Sí', 'No'], 0],
    ['Cambiar la dificultad', ['Con restricciones', 'Se ajusta sola', 'Cuando quieras'], 0],
    ['Monotipo', ['Normal', 'Lucha', 'Volador', 'Veneno', 'Tierra', 'Roca', 'Bicho', 'Fantasma', 'Acero', 'Fuego', 'Agua', 'Planta', 'Eléctrico', 'Psíquico', 'Hielo', 'Dragón', 'Siniestro', 'Hada', 'Al azar', 'Ninguno'], 19],
    ['Solo shiny', ['No', 'Sí'], 0],
    ['Solo radiantes', ['No', 'Sí'], 0],
    ['Modo espejo', ['No', 'Equipo del rival', 'Con mi equipo'], 0],
    ['Equipo al azar', ['No', 'Sí'], 0],
    ['Límite de equipo', ['No', '5', '4', '3', '2', '1'], 0],
    ['Límite de nivel', ['No', 'Normal', 'Difícil'], 1],
    ['Objetos en combate', ['Sí', 'No'], 0],
    ['Límite de evolución', ['No', 'Solo una', 'No evolucionan'], 0],
  ]},
  {g: 'Pokémon', n: 44, l: [
    ['Variedad de salvajes', ['Completa tras la Liga', 'Desde el principio'], 1],
    ['Restricción', ['Estándar', 'Al azar'], 0],
    ['Pokémon ocultos', ['No aparecen', 'Siempre los mismos', 'Van cambiando'], 1],
    ['Legendarios', ['Ocultos', 'Visibles'], 0],
    ['Salvajes de dos en dos', ['No', 'Sí'], 1],
    ['Probabilidad de shiny', ['Muy baja', 'Baja', 'Normal', 'Alta', 'Muy alta', 'Siempre'], 2],
    ['Probabilidad de radiante', ['Muy baja', 'Baja', 'Normal', 'Alta', 'Muy alta', 'Siempre'], 2],
    ['Ubicaciones en la Pokédex', ['Al verlos', 'Todas tras la Liga', 'Todas desde el principio'], 0],
  ]},
  {g: 'Más rápido', n: 53, l: [
    ['Dinero al empezar', ['10.000', '100.000', '1.000.000', '10.000.000', '100.000.000', '500.000.000', '999.999.999'], 0],
    ['Subir de nivel gratis', ['No', 'Sí'], 0],
    ['Editar IV, EV y naturaleza gratis', ['No', 'Sí'], 0],
    ['Tutores gratis', ['No', 'Sí'], 0],
    ['Tienda extra', ['No', 'Sí'], 0],
    ['Captura segura', ['No', 'Sí'], 0],
  ]},
  {g: 'Varios', n: 60, l: [
    ['Trucos', ['No', 'Sí'], 0],
    ['Repartir experiencia', ['Al completar la Liga', 'Desde el principio'], 1],
    ['Multiplicar experiencia', ['No', 'Al completar la Liga', 'Desde el principio'], 0],
    ['Teletransporte', ['Con la medalla de Vuelo', 'Al completar la Liga', 'Desde el principio'], 0],
    ['Reaparecen los objetos', ['Al completar la Liga', 'Desde el principio'], 1],
    ['Se recuperan los objetos equipados', ['No', 'Al completar la Liga', 'Desde el principio'], 1],
    ['Revanchas', ['Al completar la Liga', 'Desde el principio'], 0],
    ['El PC portátil cura', ['Al completar la Liga', 'Desde el principio'], 0],
    ['Los entrenadores te curan', ['No', 'Al completar la Liga', 'Desde el principio'], 0],
    ['Combatir con ayudantes', ['No', 'Sí'], 1],
    ['Movimientos de tutor', ['Con las medallas', 'Desde el principio'], 0],
    ['Megaevoluciones', ['Una por combate', 'Permanentes'], 0],
    ['Bicicleta', ['Según la historia', 'Desde el principio'], 0],
    ['Maximuñequera', ['Tras la historia', 'Desde el principio'], 0],
    ['Orbe Teracristal', ['Tras la historia', 'Desde el principio'], 0],
  ]},
]
export const REGIONES = ['Kanto', 'Johto', 'Hoenn', 'La que quiera cada uno']
// en un texto: region y una letra por regla, segun su posicion
export function textoQuetzal(region, valor) {
  const t = Array(75).fill('0')
  for (const {n, l} of QUETZAL) l.forEach((r, i) => { t[n + i] = (valor(n + i) ?? r[2]).toString(36) })
  return region + t.join('')
}
export function leerQuetzal(t) {
  const bien = /^[0-3][0-9a-z]{75}$/.test(t || '')
  return {region: bien ? +t[0] : 0, v: i => { for (const {n, l} of QUETZAL) if (i >= n && i < n + l.length) { const x = bien ? parseInt(t[i + 1], 36) : NaN; return x < l[i - n][1].length ? x : l[i - n][2] } return 0 }}
}
export const cambiosQuetzal = t => { const q = leerQuetzal(t); return ['Región: ' + REGIONES[q.region].toLowerCase().replace(/^[kjh]/, x => x.toUpperCase()), ...QUETZAL.flatMap(({n, l}) => l.flatMap((r, i) => q.v(n + i) === r[2] ? [] : [r[0] + ': ' + r[1][q.v(n + i)].toLowerCase()]))].map(x => x + '.') }
