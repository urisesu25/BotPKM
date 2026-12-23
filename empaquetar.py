# Hace las descargas para ordenador: una por juego (web/murcia|opalo|anil-con-amigos.zip) y web/twitch-pc.zip.   python empaquetar.py <puente.exe>
import os, sys, zipfile
def zip_de(nombre, carpeta, dentro, extra, sin=()):
    with zipfile.ZipFile(nombre, 'w', zipfile.ZIP_DEFLATED) as z:
        for r, _, fs in os.walk(carpeta):
            for f in (x for x in fs if x not in sin): z.write(os.path.join(r, f), dentro + '/' + os.path.relpath(os.path.join(r, f), carpeta).replace(os.sep, '/'))
        for de, a in extra: z.write(de, dentro + '/' + a)
        print(nombre, len(z.namelist()), 'archivos')
# Cada descarga lleva solo la ficha de su juego: el instalador no acepta otros
SOLO = {'murcia': ['juego_murcia.rb'], 'opalo': ['juego_opalo.rb'], 'anil': ['juego_anil.rb', 'anil.rb', 'anil_equipo.rb']}
for juego, nombre in (('murcia', 'Murcia'), ('opalo', 'Opalo'), ('anil', 'Anil')):
    zip_de(f'web/{juego}-con-amigos.zip', 'amigos-pc', f'{nombre} con amigos', [(sys.argv[1], 'juntos/puente.exe')], [f for k, v in SOLO.items() if k != juego for f in v])
zip_de('web/twitch-pc.zip', 'twitch-pc', 'Twitch para tu juego', [('web/twitch.js', 'Twitch/twitch.mjs')])
