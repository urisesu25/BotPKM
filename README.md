# BotPKM

Pokémon en pareja: hasta 4 amigos por el mismo mapa, desde el navegador, con los combates de entrenador de dos en dos. Trae un bot de Discord con la orden `/sala`.

**No incluye ningún juego.** Cada jugador elige el suyo en su ordenador y no se sube a ningún sitio.

- `web/`: la página, el emulador (mGBA 0.10.5 compilado a WebAssembly, licencia MPL 2.0) y los guiones. El mapa compartido usa GBA-PK.
- `servidor/`: las salas y el bot, para Cloudflare Workers con Durable Objects.
- `fuente/`: el envoltorio en C del emulador y cómo compilarlo.

Opciones de cada sala (van en su código, ver `web/opciones.js`): Nuzlocke, parejas por sorteo y Pokémon aleatorios, iguales para todos o distintos para cada jugador. Con aleatorio hay además 19 casillas, con los nombres de un randomizador normal: iniciales con 2 evoluciones, rival, Pokémon fijos, legendarios, movimientos, habilidades, tipos, estadísticas, MT, MO, objetos, gimnasios por tipos, dificultad… Las evoluciones por intercambio pasan a nivel o piedra. Se puede añadir a los juegos LGPika y Rojo Fuego en español; Quetzal trae el suyo.

También se elige hasta qué generación salen los Pokémon al azar (de la 1.ª a la 8.ª, o todas). En Quetzal el aleatorio es el del propio juego, pero la sala limita sus listas (se elige en la página, encima de «Jugar», y es igual para todos) y hace que los iniciales tengan dos evoluciones de verdad (`web/lua/quetzal.lua`, que también enseña a los demás el aspecto de cada personaje).

En la página hay un control de volumen y una ventana para elegir las teclas; se recuerdan en cada navegador.

Para probarlo en local: `npm install` y `npm start`.

Los combates de la historia (rival, líderes, jefes) que se ganan ayudando al compañero no se repiten: al llegar a ese rival, el juego sigue como si lo acabaras de ganar, con su escena, su medalla y su premio. La lista se guarda en el navegador junto a la partida. También vale en la Liga al volver a intentarla, y en Quetzal en sus tres regiones (Hoenn, Johto y Kanto).
