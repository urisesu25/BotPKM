# encoding: utf-8
# Seguro: si esta copia no tiene su propio título, usaría la partida de verdad. En ese caso no arranca.
unless File.open("Game.ini", "rb") { |f| f.read } =~ /^Title=Pokemon (Murcia|Opalo|Anil) (Prueba \d|con amigos)/
  File.open("no-arranca.txt", "wb") { |f| f.write("Game.ini sin titulo propio") }
  exit!
end
$juntos_juego = $1.downcase
module Juntos; CARPETA = File.exist?("juntos/juntos.rb") ? "juntos/" : "../juntos/"; end   # instalado: dentro del juego
load Juntos::CARPETA + (File.exist?("modo.txt") ? File.open("modo.txt", "rb") { |f| f.read.strip } : "juntos.rb")
