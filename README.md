# BotPKM

Pokémon en pareja: hasta 4 amigos por el mismo mapa, desde el navegador, con los combates de entrenador de dos en dos. Trae un bot de Discord con la orden `/sala`.

**No incluye ningún juego.** Cada jugador elige el suyo en su ordenador y no se sube a ningún sitio.

- `web/`: la página, el emulador (mGBA 0.10.5 compilado a WebAssembly, licencia MPL 2.0) y los guiones. El mapa compartido usa GBA-PK.
- `servidor/`: las salas y el bot, para Cloudflare Workers con Durable Objects.
- `fuente/`: el envoltorio en C del emulador y cómo compilarlo.

Opciones de cada sala (van en su código, ver `web/opciones.js`): Nuzlocke, parejas por sorteo y Pokémon aleatorios, iguales para todos o distintos para cada jugador. Con aleatorio hay además 19 casillas, con los nombres de un randomizador normal: iniciales con 2 evoluciones, rival, Pokémon fijos, legendarios, movimientos, habilidades, tipos, estadísticas, MT, MO, objetos, gimnasios por tipos, dificultad… Las evoluciones por intercambio pasan a nivel o piedra. Se puede añadir a los juegos LGPika y Rojo Fuego en español; Quetzal trae el suyo.

Para probarlo en local: `npm install` y `npm start`.
