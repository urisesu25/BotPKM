# Hace las dos descargas para ordenador: web/murcia-con-amigos.zip y web/twitch-pc.zip.   python empaquetar.py <puente.exe>
import os, sys, zipfile
def zip_de(nombre, carpeta, dentro, extra):
    with zipfile.ZipFile(nombre, 'w', zipfile.ZIP_DEFLATED) as z:
        for r, _, fs in os.walk(carpeta):
            for f in fs: z.write(os.path.join(r, f), dentro + '/' + os.path.relpath(os.path.join(r, f), carpeta).replace(os.sep, '/'))
        for de, a in extra: z.write(de, dentro + '/' + a)
        print(nombre, len(z.namelist()), 'archivos')
zip_de('web/murcia-con-amigos.zip', 'murcia-pc', 'Murcia con amigos', [(sys.argv[1], 'juntos/puente.exe')])
zip_de('web/twitch-pc.zip', 'twitch-pc', 'Twitch para tu juego', [('web/twitch.js', 'Twitch/twitch.mjs')])
