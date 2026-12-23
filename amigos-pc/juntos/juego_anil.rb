# encoding: utf-8
# Lo que es propio de Pokémon Añil
module Juntos
  JUEGO = "Pokémon Añil"
  SIGLAS = "AN"
  COMBATES_SOLO = []
  # Dibujos de personajes que ya trae el juego
  ASPECTOS = [["El de siempre", nil], ["Azul", "azul"], ["Brock", "brock"], ["Misty", "misty"], ["Surge", "surge"], ["Erika", "erika"], ["Koga", "koga"], ["Sabrina", "sabrina"], ["Blaine", "blaine"],
    ["Giovanni", "giovanni"], ["Lorelei", "lorelei"], ["Bruno", "bruno"], ["Agatha", "agatha"], ["Lance", "lance"], ["Cintia", "cintia"], ["Ash", "ash"], ["Bill", "bill"], ["Atenea", "atenea"],
    ["Atlas", "atlas"], ["Eusine", "eusine"], ["Guzmán", "guzman"], ["Gala", "gala"], ["Eric", "eric"], ["Exorcista", "exorcista"], ["Capitán", "capitan"]].select { |n, d| !d || File.exist?("Graphics/Characters/" + d + ".png") }
  BICI = "ciclisto"
  SURF = "Followers/GYARADOS"
  VUELO = "STARAPTOR"
end
