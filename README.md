# BotPKM

Pokémon en equipo: hasta 12 amigos por el mismo mapa, desde el navegador. Los del mismo equipo luchan juntos contra los entrenadores, y el equipo rojo puede retar al azul. Trae un bot de Discord con la orden `/sala`.

**No incluye ningún juego.** Cada jugador añade los suyos una vez desde su ordenador; su navegador los recuerda y no se suben a ningún sitio. En la sala solo se elige a cuál se juega. Se pueden arrastrar a la página, en `.gba` o `.zip`; la página dice si cada uno tiene la versión correcta (compara su huella SHA-256, en `web/archivos.js`) y en la sala se ve a quién le falta.

- `web/`: la página, el emulador (mGBA 0.10.5 compilado a WebAssembly, licencia MPL 2.0) y los guiones. El mapa compartido usa GBA-PK.
- `servidor/`: las salas y el bot, para Cloudflare Workers con Durable Objects.
- `fuente/`: el envoltorio en C del emulador y cómo compilarlo.

- `amigos-pc/`: el modo juntos para los juegos de ordenador Pokémon Murcia, Pokémon Ópalo y Pokémon Añil (página `/amigos`). No incluye los juegos; se instala sobre una copia del de cada uno.

- `twitch-pc/`: los canjes de Twitch para juegos de ordenador de Pokémon Essentials con mkxp. `python empaquetar.py <puente.exe>` hace las dos descargas.

## Equipos

- En la sala se eligen los huecos de cada equipo: 2, 3, 4 o 6. Los 6 Pokémon del combate se reparten entre quienes estén: 3 cada uno si son dos, 1 cada uno si son seis.
- **Equipo contra equipo**: botón «Retar al otro equipo». Es un combate doble amistoso: todos empiezan curados y al acabar cada uno sigue como estaba. Los dos equipos eligen en los menús del propio juego.

## Opciones

Opciones de cada sala (van en su código, ver `web/opciones.js`): Nuzlocke, parejas por sorteo y Pokémon aleatorios, iguales para todos o distintos para cada jugador. Con aleatorio hay además 19 casillas, con los nombres de un randomizador normal: iniciales con 2 evoluciones, rival, Pokémon fijos, legendarios, movimientos, habilidades, tipos, estadísticas, MT, MO, objetos, gimnasios por tipos, dificultad… Las evoluciones por intercambio pasan a nivel o piedra. Se puede añadir a los juegos LGPika y Rojo Fuego en español; Quetzal trae el suyo.

También se elige hasta qué generación salen los Pokémon al azar (de la 1.ª a la 8.ª, o todas). En Quetzal el aleatorio es el del propio juego, pero la sala limita sus listas (se elige en la página, encima de «Jugar», y es igual para todos) y hace que los iniciales tengan dos evoluciones de verdad (`web/lua/quetzal.lua`, que también enseña a los demás el aspecto de cada personaje).

Las reglas de Quetzal (región, aleatorio, Nuzlocke, dificultad…) se eligen en la sala y son iguales para todos: al empezar una partida nueva, la página las pone sola y el juego no las pregunta.

En la página hay un control de volumen y una ventana para elegir las teclas; se recuerdan en cada navegador. Manteniendo Espacio (o el gatillo derecho del mando) el juego va a x2: en textos, menús y combates propios, y también andando si no hay nadie más en la sala. En los combates compartidos no, porque van sincronizados.

Para probarlo en local: `npm install` y `npm start`.

Los combates de la historia (rival, líderes, jefes) que se ganan ayudando al compañero no se repiten: al llegar a ese rival, el juego sigue como si lo acabaras de ganar, con su escena, su medalla y su premio. La lista se guarda en el navegador junto a la partida. También vale en la Liga al volver a intentarla, y en Quetzal en sus tres regiones (Hoenn, Johto y Kanto).

## Guardado

Además de guardar desde el juego, la página guarda sola cada minuto cuando el jugador está por el mapa (`web/guarda.js`), y deja elegir con qué partida seguir (`web/partidas.js`).

## Canjes de Twitch

Los espectadores de un canal cambian sus puntos del canal por ayudas (Poké Balls, Superpoción, curar, una vida) o faenas (dejar a uno a 1 PS, encuentro forzado, horda, matar a uno). Se aplican cuando quien juega está andando por el mapa; si alguno no se puede cumplir, se devuelven los puntos.

- `web/twitch.js` habla con Twitch desde el navegador; nuestro servidor nunca ve la llave de la cuenta. Hace falta poner en `APLICACION` el Client ID de una aplicación de tipo público registrada en https://dev.twitch.tv/console. Sin él solo funcionan los botones de prueba.
- `web/lua/twitch.lua` hace los canjes dentro del juego. `web/twitchpanel.js` es la ventana de la página.
- `web/obs.html` es la capa de avisos: en OBS, una fuente Navegador con el enlace que da la página.
- Para enseñar el equipo con [Nuzlocke Overlay](https://github.com/pokejgameryt-ship-it/nuzlocke-overlay), un programa aparte, la página puede ir dejando una copia de la partida en un `.sav` (Chrome o Edge; ese programa no entiende las de Quetzal).

- Contra los salvajes que manda Twitch solo se puede luchar (ni huir ni capturar) y no cuentan para el Nuzlocke. Salen algo por debajo del nivel del equipo.

Probado en un canal real con Quetzal y Rojo Fuego.

## Directo ya montado en OBS

En `obs/plantillas/` hay plantillas libres de Gyarados (rojo, negro, dorado y azul), y dos para jugar con amigos (con el equipo de cada uno debajo de su pantalla). Cómo montarlas: `obs/plantillas/LEEME.md`.

En `obs/Directo Pokemon.json` hay una escena lista para emitir: el juego en un marco azul, dos huecos para las pantallas de los compañeros del equipo rojo (transmisiones de Discord), la barra con tu equipo Pokémon, los avisos de los canjes y el sonido del juego. El fondo y los marcos están en `web/directo/` y la barra del equipo es `obs.html#código&equipo`: se pone sola con el equipo de la partida.

1. En OBS: menú **Colección de escenas → Importar**, elige `Directo Pokemon.json` y después, en el mismo menú, la colección «Directo Pokémon».
2. En la web, panel **Twitch → «Copiar enlace para OBS»**. En OBS, doble clic en **«Equipo Pokémon»** y en **«Avisos Pokémon»** y cambia `PEGA-AQUI-TU-CODIGO` por lo que va detrás de `#` en tu enlace (en «Equipo Pokémon» deja el `&equipo` del final).
3. Juega en Chrome con **Pantalla completa**: así el juego entra justo en su marco.
4. Cuando tus compañeros transmitan por Discord, saca cada transmisión a su propia ventana y elígela en **«Pantalla Rojo 1»** y **«Pantalla Rojo 2»** (doble clic, «Ventana»). No las minimices.
5. El sonido coge solo el de Chrome. Si también usas «Audio del escritorio», silencia uno de los dos para que no suene doble.

La Poké Ball de los huecos vacíos (`web/bola.png`) es la Poké Ball murciana del autor del directo.
