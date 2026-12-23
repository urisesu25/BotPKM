# encoding: utf-8
# Ficha del juego: lo que cambia de un juego a otro. El resto del modo juntos es común.
module Juntos
  JUEGO = "Pokémon Ópalo"; SIGLAS = "OP"
  INTERRUPTORES_AZAR = [409, 802]         # el aleatorio propio del juego
  COMBATES_SOLO = [215, 855, 900]         # con estos interruptores puestos, el combate es especial (jefes, Vínculo Supremo...): cada uno lucha solo
  TIENDA = "Centro Comercial"; DIBUJO_DEPENDIENTE = "tendero"
  DEPENDIENTE = [12, 7]
  ASPECTOS = [
    ["El de siempre", nil],
    ["Gala", "galaow"], ["Mundánez", "mundanez"], ["Bermellón", "bermellon"], ["Apolo", "apolow"], ["Adián", "adian"], ["Ixia", "ixia"],
    ["Ébano", "ebanow"], ["Amaranta", "amaranta"], ["Loto", "papaloto"], ["Cayena", "cayena"], ["Platero", "platero"], ["Genista", "genista"],
    ["Carabina", "carabina"], ["Winchester", "winchester"], ["Derringer", "derringer"], ["Remington", "remington"], ["Curcu", "curcu"],
    ["Recluta Gatling", "gatling"], ["Recluta Volcanic", "volcanic"], ["Sheriff", "sheriff"], ["Eric", "eric"], ["Mandaloriano", "mandaloriano"]
  ]
  BICI = "ciclisto"; SURF = "130s"; VUELO = "018"
end
