# encoding: utf-8
# Ficha del juego: lo que cambia de un juego a otro. El resto del modo juntos es común.
module Juntos
  JUEGO = "Pokémon Murcia"; SIGLAS = "MU"
  INTERRUPTORES_AZAR = [105]              # el aleatorio propio del juego
  COMBATES_SOLO = []                      # con estos interruptores puestos, el combate es especial: cada uno lucha solo
  TIENDA = "Nueva Condomina"; DIBUJO_DEPENDIENTE = "NPC 07"
  DEPENDIENTE = [28, 57]
  ASPECTOS = [
    ["El de siempre", nil],
    ["Blanca", "A-Blanca"], ["Cristian", "A-Cristian"], ["Irene", "Irene_walk"],
    ["Ángel", "Angel"], ["Ángel Carlos", "aNGEL cARLOS"], ["Arturo", "BW011"], ["Emilio", "A-Emilio"], ["Iván", "A-Ivan"],
    ["Jonatan", "Jonatan"], ["Jose Antonio", "A-Joseantonio"], ["Montoya", "BW2 (16)"], ["Paco", "A-PacoJoven"],
    ["Paco mayor", "APaco"], ["Pedro", "BW (31)"], ["Verónica", "A-Veronica"], ["Luis", "A-Luis"], ["Padre de Blanca", "A-PadreBlanca"],
    ["Aladin", "Aladin"], ["Capitanazo", "A-LiderTeamC"], ["Maximiliano", "001LteamLider"],
    ["Team A", "00Ateam"], ["Team C", "A-TeamC Subdito"], ["Team L", "00Lteam"], ["Team M", "00Mteam"]
  ]
  BICI = "dp_biker_01"; SURF = "130s"; VUELO = "521"
end
