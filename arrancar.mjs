// «npm start»: en Render arranca la entrada de reserva (espejo/servidor.js); en tu ordenador, la web de prueba con wrangler.
// Así Render funciona aunque se olvide poner la carpeta «espejo» en sus ajustes.
if (process.env.RENDER) await import('./espejo/servidor.js')
else {
  const {spawn} = await import('node:child_process')
  spawn('npx wrangler dev --port 8787', {stdio: 'inherit', shell: true}).on('exit', c => process.exit(c ?? 0))
}
