# Plantillas de OBS (Gyarados)

Plantillas libres para emitir Pokémon. Todas son PNG de 1920x1080 con los huecos **transparentes**: en OBS se ponen **encima** del juego.

| Archivo | Para qué |
|---|---|
| `gyarados-rojo-transparente.png` | Directo en solitario: juego, chat, equipo y recientes (rojo) |
| `gyarados-negro-transparente.png` | Lo mismo, en negro |
| `gyarados-dorado-transparente.png` | Lo mismo, en dorado |
| `gyarados-azul-chat-ancho-transparente.png` | Azul, con el chat ancho |
| `gyarados-azul-chat-grande-transparente.png` | Azul, con el chat grande |
| `con-amigos-transparente.png` | Con amigos: tu juego grande y Jugador 1 y Jugador 2 al lado, cada uno con su equipo |
| `pantalla-dividida-transparente.png` | Pantalla dividida: tu juego y el de Jugador 1, cada uno con su equipo debajo |

## Cómo montarlas en OBS

Las fuentes, de abajo arriba:

1. **El juego** (captura de ventana o de navegador), colocado en el hueco.
2. **Las pantallas de tus amigos** (por ejemplo, la transmisión de Discord), en los huecos «Jugador 1» y «Jugador 2».
3. **La plantilla**: fuente *Imagen* con el PNG.
4. **Tu equipo**: fuente *Navegador* con el enlace de la capa (en la web, panel **Twitch → «Copiar enlace para OBS»**) y `&equipo&limpio` al final. Tamaño 1092x160.
5. **El equipo de cada amigo**: igual que el tuyo, añadiendo `&jugador1` o `&jugador2` al final. Sale solo, con el equipo de los demás de tu sala: primero los de tu mismo color y luego por número de sitio. Tus amigos no tienen que hacer nada, solo estar en la sala.

Para colocar cada fuente: clic derecho → **Transformar → Editar transformación**, en «Tipo de caja delimitadora» la opción que escala por dentro de la caja manteniendo la proporción, y estos valores (X, Y, ancho, alto):

**Con amigos**

| Fuente | X | Y | Ancho | Alto |
|---|---|---|---|---|
| Tu juego | 94 | 207 | 1072 | 603 |
| Tu equipo | 95 | 893 | 1092 | 160 |
| Jugador 1 | 1274 | 98 | 550 | 309 |
| Equipo de Jugador 1 | 1260 | 454 | 590 | 86 |
| Jugador 2 | 1274 | 596 | 550 | 309 |
| Equipo de Jugador 2 | 1260 | 952 | 590 | 86 |

**Pantalla dividida**

| Fuente | X | Y | Ancho | Alto |
|---|---|---|---|---|
| Tu juego | 80 | 241 | 862 | 485 |
| Tu equipo | 82 | 802 | 874 | 128 |
| Jugador 1 | 1014 | 241 | 862 | 485 |
| Equipo de Jugador 1 | 1016 | 802 | 874 | 128 |

Las mismas medidas están en `huecos.json`.

## Poner tu nombre en vez de «STREAMER»

Las plantillas de amigos se hacen con `crear_amigos.py` (necesita Python con Pillow y numpy). En una terminal, dentro de esta carpeta:

```
set NOMBRE=TU NOMBRE
python crear_amigos.py
```

Crea otra vez `con-amigos-transparente.png` y `pantalla-dividida-transparente.png` con tu nombre, y además unas `*-vista.png` con los huecos en verde para ver dónde cae cada cosa.
