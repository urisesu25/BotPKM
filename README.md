# BotPKM

Pokémon en equipo: hasta 12 amigos por el mismo mapa, desde el navegador. Los del mismo equipo luchan juntos contra los entrenadores, y el equipo rojo puede retar al azul. Trae un bot de Discord con la orden `/sala`.

**No incluye ningún juego.** Cada jugador añade los suyos una vez desde su ordenador; su navegador los recuerda y no se suben a ningún sitio. En la sala solo se elige a cuál se juega. Se pueden arrastrar a la página, en `.gba` o `.zip`; la página dice si cada uno tiene la versión correcta (compara su huella SHA-256, en `web/archivos.js`) y en la sala se ve a quién le falta.

- `web/`: la página, el emulador (mGBA 0.10.5 compilado a WebAssembly, licencia MPL 2.0) y los guiones. El mapa compartido usa GBA-PK.
- `servidor/`: las salas y el bot, para Cloudflare Workers con Durable Objects.
- `fuente/`: el envoltorio en C del emulador y cómo compilarlo.

## Equipos

- En la sala se eligen los huecos de cada equipo: 2, 3, 4 o 6. Los 6 Pokémon del combate se reparten entre quienes estén: 3 cada uno si son dos, 1 cada uno si son seis.
- **Equipo contra equipo**: botón «Retar al otro equipo». Es un combate doble amistoso: todos empiezan curados y al acabar cada uno sigue como estaba. Los rojos eligen en el menú del juego y los azules en un cuadro de la página.

## Opciones

Opciones de cada sala (van en su código, ver `web/opciones.js`): Nuzlocke, parejas por sorteo y Pokémon aleatorios, iguales para todos o distintos para cada jugador. Con aleatorio hay además 19 casillas, con los nombres de un randomizador normal: iniciales con 2 evoluciones, rival, Pokémon fijos, legendarios, movimientos, habilidades, tipos, estadísticas, MT, MO, objetos, gimnasios por tipos, dificultad… Las evoluciones por intercambio pasan a nivel o piedra. Se puede añadir a los juegos LGPika y Rojo Fuego en español; Quetzal trae el suyo.

También se elige hasta qué generación salen los Pokémon al azar (de la 1.ª a la 8.ª, o todas). En Quetzal el aleatorio es el del propio juego, pero la sala limita sus listas (se elige en la página, encima de «Jugar», y es igual para todos) y hace que los iniciales tengan dos evoluciones de verdad (`web/lua/quetzal.lua`, que también enseña a los demás el aspecto de cada personaje).

Las reglas de Quetzal (región, aleatorio, Nuzlocke, dificultad…) se eligen en la sala y son iguales para todos: al empezar una partida nueva, la página las pone sola y el juego no las pregunta.

En la página hay un control de volumen y una ventana para elegir las teclas; se recuerdan en cada navegador.

Para probarlo en local: `npm install` y `npm start`.

Los combates de la historia (rival, líderes, jefes) que se ganan ayudando al compañero no se repiten: al llegar a ese rival, el juego sigue como si lo acabaras de ganar, con su escena, su medalla y su premio. La lista se guarda en el navegador junto a la partida. También vale en la Liga al volver a intentarla, y en Quetzal en sus tres regiones (Hoenn, Johto y Kanto).
