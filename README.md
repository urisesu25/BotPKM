# BotPKM

Pokémon en pareja: hasta 4 amigos por el mismo mapa, desde el navegador, con los combates de entrenador de dos en dos. Trae un bot de Discord con la orden `/sala`.

**No incluye ningún juego.** Cada jugador elige el suyo en su ordenador y no se sube a ningún sitio.

- `web/`: la página, el emulador (mGBA 0.10.5 compilado a WebAssembly, licencia MPL 2.0) y los guiones. El mapa compartido usa GBA-PK.
- `servidor/`: las salas y el bot, para Cloudflare Workers con Durable Objects.
- `fuente/`: el envoltorio en C del emulador y cómo compilarlo.

Para probarlo en local: `npm install` y `npm start`.
