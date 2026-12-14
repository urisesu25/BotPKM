# Capas de OBS "Con amigos" y "Pantalla dividida" con el estilo de la plantilla roja de Gyarados.
# Se montan a partir de trozos de gyarados-rojo-transparente.png; los huecos quedan transparentes.
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import math, os, json, statistics
AQUI = os.path.dirname(os.path.abspath(__file__))
NOMBRE = os.environ.get('NOMBRE', 'STREAMER')              # el nombre que sale en tu marco (NOMBRE=... python crear_amigos.py)
SALIDA = os.environ.get('SALIDA', AQUI)                    # carpeta donde se guardan las imágenes
T = Image.open(os.environ.get('PLANTILLA', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'gyarados-rojo-transparente.png'))).convert('RGBA')
# quitar el reflejo verde del croma que quedó en los bordes
import numpy as np
_a = np.array(T).astype(int); _m = np.maximum(_a[..., 0], _a[..., 2]); _a[..., 1] = np.minimum(_a[..., 1], _m + 6); T = Image.fromarray(_a.astype('uint8'), 'RGBA')
W, H = 1920, 1080
FUENTE = ImageFont.truetype(r'C:\Windows\Fonts\segoeuib.ttf', 33)

def fondo():
    # patrón de olas japonés (seigaiha) oscuro, como el de la plantilla
    f = Image.new('RGBA', (W, H), (38, 22, 25, 255)); d = ImageDraw.Draw(f)
    R, dx, dy = 44, 88, 22
    for j in range(-2, H // dy + 4):
        for i in range(-2, W // dx + 3):
            cx = i * dx + (dx // 2 if j % 2 else 0); cy = j * dy
            for k, r in enumerate((R, R - 11, R - 22, R - 33)):
                d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=(38, 22, 25, 255) if k == 0 else None, outline=(56, 33, 38, 255), width=2)
    f = f.filter(ImageFilter.GaussianBlur(0.6))
    # borde exterior de la plantilla (marco dorado y olas de los lados)
    m = Image.new('L', (W, H), 0); ImageDraw.Draw(m).rectangle((0, 0, W, H), fill=255); ImageDraw.Draw(m).rectangle((58, 40, W - 58, H - 40), fill=0)
    f.paste(T, (0, 0), m.filter(ImageFilter.GaussianBlur(6)))
    return f

def placa(texto):
    P = T.crop((415, 170, 846, 227)).copy()
    izq, der = P.crop((0, 0, 58, P.height)), P.crop((P.width - 58, 0, P.width, P.height))
    # centro sin letras: en cada fila, el color mediano del centro de la placa original
    filas = [tuple(int(statistics.median(P.getpixel((x, y))[c] for x in range(65, 370, 3))) for c in range(4)) for y in range(P.height)]
    tw = int(FUENTE.getlength(texto)) + 56
    out = Image.new('RGBA', (tw + 116, P.height), (0, 0, 0, 0))
    mid = Image.new('RGBA', (tw, P.height)); dm = ImageDraw.Draw(mid)
    for y, c in enumerate(filas): dm.line([(0, y), (tw, y)], fill=c)
    out.paste(izq, (0, 0)); out.paste(mid, (58, 0)); out.paste(der, (58 + tw, 0))
    ImageDraw.Draw(out).text((out.width / 2, out.height / 2 - 1), texto, font=FUENTE, anchor='mm', fill=(58, 30, 18, 255))
    return out

G = T.crop((72, 183, 1189, 830))  # marco de juego (sin la placa: la placa tapa x 343-773 arriba)
ML, MT, MR, MB = 22, 24, 23, 26

def marco(hw, hh, s, texto=None):
    """Marco del tamaño justo para un hueco de hw x hh, escalando las piezas por s."""
    g = G.resize((round(G.width * s), round(G.height * s)), Image.LANCZOS)
    c = round(230 * s); cb = round(200 * s)
    ow, oh = hw + round((ML + MR) * s), hh + round((MT + MB) * s)
    o = Image.new('RGBA', (ow, oh), (0, 0, 0, 0))
    gw, gh = g.size
    def tramo(box, size): return g.crop(box).resize(size, Image.LANCZOS)
    o.paste(g.crop((0, 0, c, cb)), (0, 0)); o.paste(g.crop((gw - c, 0, gw, cb)), (ow - c, 0))
    cw = round(390 * s)
    o.paste(g.crop((0, gh - cb, cw, gh)), (0, oh - cb)); o.paste(g.crop((gw - cw, gh - cb, gw, gh)), (ow - cw, oh - cb))
    t0, t1 = round(240 * s), round(335 * s); b0, b1 = round(430 * s), round(690 * s)
    o.paste(tramo((t0, 0, t1, cb), (ow - 2 * c, cb)), (c, 0))
    o.paste(tramo((b0, gh - cb, b1, gh), (ow - 2 * cw, cb)), (cw, oh - cb))
    l0, l1 = round(220 * s), round(420 * s)
    o.paste(tramo((0, l0, c, l1), (c, oh - 2 * cb)), (0, cb)); o.paste(tramo((gw - c, l0, gw, l1), (c, oh - 2 * cb)), (ow - c, cb))
    # el hueco, transparente del todo
    a = o.getchannel('A'); ImageDraw.Draw(a).rectangle((round(ML * s), round(MT * s), ow - round(MR * s) - 1, oh - round(MB * s) - 1), fill=0)
    # las olas de las esquinas de abajo se quedan (son parte del diseño)
    for box in ((0, oh - cb, cw, oh), (ow - cw, oh - cb, ow, oh)):
        pz = o.crop(box); a.paste(pz.getchannel('A'), box[:2])
    o.putalpha(a)
    return o, (round(ML * s), round(MT * s))

def caja_chat(w, h):
    B = T.crop((71, 55, 428, 148)); bw, bh = B.size; k = 46
    o = Image.new('RGBA', (w, h)); d = ImageDraw.Draw(o)
    top, bot = (122, 34, 40), (82, 22, 28)
    for y in range(h): t = y / h; d.line([(0, y), (w, y)], fill=tuple(int(top[i] + (bot[i] - top[i]) * t) for i in range(3)) + (255,))
    o.paste(B.crop((0, 0, k, k)), (0, 0)); o.paste(B.crop((bw - k, 0, bw, k)), (w - k, 0))
    o.paste(B.crop((0, bh - k, k, bh)), (0, h - k)); o.paste(B.crop((bw - k, bh - k, bw, bh)), (w - k, h - k))
    o.paste(B.crop((k, 0, k + 20, 12)).resize((w - 2 * k, 12)), (k, 0))
    o.paste(B.crop((150, bh - 14, 300, bh)).resize((w - 2 * k, 14)), (k, h - 14))
    o.paste(B.crop((0, k, 12, bh - k)).resize((12, h - 2 * k)), (0, k)); o.paste(B.crop((bw - 12, k, bw, bh - k)).resize((12, h - 2 * k)), (w - 12, k))
    return o

def poner_placa(img, texto, cx, y, e=1.0):
    p = placa(texto)
    if e != 1.0: p = p.resize((round(p.width * e), round(p.height * e)), Image.LANCZOS)
    img.alpha_composite(p, (int(cx - p.width / 2), int(y - p.height / 2)))

def separador(img, x, y0, y1):
    # línea dorada vertical, que se difumina en los extremos, con un rombo en el centro
    capa = Image.new('RGBA', img.size, (0, 0, 0, 0)); d = ImageDraw.Draw(capa)
    for y in range(y0, y1):
        a = int(255 * min(1, (y - y0) / 60, (y1 - y) / 60))
        d.line([(x - 2, y), (x + 2, y)], fill=(40, 18, 10, a // 2)); d.line([(x - 1, y), (x + 1, y)], fill=(214, 172, 104, a))
    cy = (y0 + y1) // 2
    for r, c in ((13, (40, 18, 10, 200)), (10, (214, 172, 104, 255)), (5, (120, 40, 30, 255))):
        d.polygon([(x, cy - r), (x + r, cy), (x, cy + r), (x - r, cy)], fill=c)
    img.alpha_composite(capa)

huecos = {}
def hexagonos(img, k, x, y, solos=True):
    # fila de hexágonos de la plantilla, para el equipo Pokémon. solos: solo los hexágonos, sin las olas de detrás
    h = T.crop((66, 842, 1196, 1045))
    if solos:
        m = Image.new('L', h.size, 0); dm = ImageDraw.Draw(m)
        for cx in (157, 346, 536, 726, 916, 1106):
            cx -= 66; cy = 944 - 842; rx, ry = 86, 99
            dm.polygon([(cx, cy - ry), (cx + rx, cy - ry / 2), (cx + rx, cy + ry / 2), (cx, cy + ry), (cx - rx, cy + ry / 2), (cx - rx, cy - ry / 2)], fill=255)
        h.putalpha(Image.composite(h.getchannel('A'), Image.new('L', h.size, 0), m.filter(ImageFilter.GaussianBlur(1))))
    h = h.resize((round(h.width * k), round(h.height * k)), Image.LANCZOS)
    if not solos:
        m = Image.new('L', h.size, 0); ImageDraw.Draw(m).rounded_rectangle((round(10 * k), round(18 * k), h.width - 1 - round(10 * k), h.height - 1 - round(18 * k)), round(30 * k), fill=255)
        h.putalpha(Image.composite(h.getchannel('A'), Image.new('L', h.size, 0), m.filter(ImageFilter.GaussianBlur(max(4, round(12 * k))))))
    img.alpha_composite(h, (x, y))

def poner_marco(img, fr, X, Y, hx, hy, hw, hh):
    img.alpha_composite(fr, (X, Y))
    img.paste(fr.crop((hx, hy, hx + hw, hy + hh)), (X + hx, Y + hy))

def recientes(img, dx, dy=0):
    for x0, x1 in ((71, 429), (452, 809), (833, 1190)):
        img.alpha_composite(T.crop((x0, 55, x1, 149)), (x0 + dx, 55 + dy))

def recientes_columna(img, x, y, gap):
    for i, (x0, x1) in enumerate(((71, 429), (452, 809), (833, 1190))):
        img.alpha_composite(T.crop((x0, 55, x1, 149)), (x, y + i * (94 + gap)))

def placa_chat(img, cx, y):
    p = T.crop((1392, 52, 1711, 107)); img.alpha_composite(p, (int(cx - p.width / 2), y))
def guarda(img, nombre, hs):
    img.save(os.path.join(SALIDA, nombre + '-transparente.png'))
    v = img.copy(); dv = ImageDraw.Draw(v)
    for n, (x, y, w, h) in hs.items(): dv.rectangle((x, y, x + w - 1, y + h - 1), outline=(0, 255, 255, 255) if n.startswith('equipo') else None, width=2)
    bg = Image.new('RGBA', (W, H), (0, 255, 0, 255)); bg.alpha_composite(img); bg.convert('RGB').save(os.path.join(SALIDA, nombre + '-vista.png'))
    huecos[nombre] = hs


# ---------- 1) Con amigos: mi juego grande + jugador 1 y 2 a la derecha + chat abajo ----------
img = fondo(); hs = {}
recientes(img, 0)
fr, (hx, hy) = marco(1072, 603, 1.0); X, Y = 72, 183
poner_marco(img, fr, X, Y, hx, hy, 1072, 603); hs['juego'] = (X + hx, Y + hy, 1072, 603)
poner_placa(img, NOMBRE, X + fr.width / 2, Y + 15)
hexagonos(img, 1.0, 66, 842, solos=False); hs['equipo'] = (95, 893, 1092, 160)
for i, nom in enumerate(('JUGADOR 1', 'JUGADOR 2')):
    s = 0.55; hw, hh = 550, 309
    f2, (hx, hy) = marco(hw, hh, s); X = 1235 + (630 - f2.width) // 2; Y = 85 + i * 498
    poner_marco(img, f2, X, Y, hx, hy, hw, hh); hs[nom] = (X + hx, Y + hy, hw, hh)
    poner_placa(img, nom, X + f2.width / 2, Y + 8)
    k = 0.54; hx0 = X + (f2.width - round(1130 * k)) // 2; hy0 = Y + f2.height + 4
    hexagonos(img, k, hx0, hy0); hs['equipo ' + nom] = (round(hx0 + 29 * k), round(hy0 + 51 * k), round(1092 * k), round(160 * k))
guarda(img, 'con-amigos', hs)

# ---------- 2) Pantalla dividida: mi juego y el de mi amigo, lado a lado, cada uno con su equipo debajo ----------
img = fondo(); hs = {}
recientes(img, 0)                     # arriba, en el mismo sitio que en la plantilla (ahí caen los textos de StreamElements)
s = 0.8; hw, hh = 862, 485; k = 0.80
f2, (hx, hy) = marco(hw, hh, s)
Y = 222
for i, nom in enumerate((NOMBRE, 'JUGADOR 1')):
    X = 62 + i * (f2.width + 36)
    poner_marco(img, f2, X, Y, hx, hy, hw, hh); hs['juego' if i == 0 else nom] = (X + hx, Y + hy, hw, hh)
    poner_placa(img, nom, X + f2.width / 2, Y + 12)
    hx0 = X + (f2.width - round(1130 * k)) // 2; hy0 = Y + f2.height + 14
    hexagonos(img, k, hx0, hy0); hs['equipo' if i == 0 else 'equipo JUGADOR 1'] = (round(hx0 + 29 * k), round(hy0 + 51 * k), round(1092 * k), round(160 * k))
    poner_placa(img, ('EQUIPO DEL ' if nom == 'STREAMER' else 'EQUIPO DE ') + nom, X + f2.width / 2, hy0 + round(203 * k) + 22, e=0.8)   # de quién es cada equipo
separador(img, 62 + f2.width + 18, Y + 20, hy0 + round(203 * k) + 40)                    # raya entre los dos jugadores
guarda(img, 'pantalla-dividida', hs)
json.dump(huecos, open(os.path.join(SALIDA, 'huecos.json'), 'w'), indent=1)
print(json.dumps(huecos))
