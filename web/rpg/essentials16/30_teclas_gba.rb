# encoding: utf-8
# Teclas como las del Quetzal de la web (las de una GBA) para juegos de Pokémon Essentials v16 con su propio módulo Input
# (el que lee el teclado con GetAsyncKeyState). Se carga con "preloadScript" en mkxp.json, igual que twitch.rb.
#   X = A (aceptar, hablar)        Z = B (cancelar; mantenido, correr)        Intro = START (menú)
#   Retroceso = SELECT (objeto registrado)        A / S = L / R        flechas = moverse
# Se quedan también Esc (cancelar), Mayús (correr) y F5 (objeto registrado), por costumbre.

module TeclasGBA
  # Códigos de tecla de Windows para cada botón del juego
  MAPA = {
    11 => [0x5A, 0x10],        # Input::A  (correr):            Z, Mayús
    12 => [0x5A, 0x1B],        # Input::B  (cancelar):          Z, Esc
    13 => [0x58],              # Input::C  (aceptar):           X
    14 => [0x51],              # Input::X:                      Q   (antes A, que ahora es L)
    15 => [0x57],              # Input::Y:                      W   (antes S, que ahora es R)
    16 => [0x44],              # Input::Z:                      D
    17 => [0x41],              # Input::L:                      A
    18 => [0x53],              # Input::R:                      S
    25 => [0x08, 0x74],        # Input::F5 (objeto registrado): Retroceso, F5
  }
  START = 0x0D                 # Intro: abre el menú en el mapa
  @mapa = nil

  class << self
    attr_accessor :mapa

    def enganchar
      return if @hecho || !$scene || !defined?(Scene_Map) || !Input.respond_to?(:buttonToKey)
      @hecho = true
      class << Input
        alias_method :teclas_gba_vieja, :buttonToKey
        def buttonToKey(b)
          TeclasGBA::MAPA[b] || teclas_gba_vieja(b)
        end
        # En el mapa, Z ya no abre el menú (en una GBA, B solo sirve para correr): lo abre Intro.
        # Solo mientras sigue el mismo fotograma en el que empezó Scene_Map#update: los menús, mensajes y combates que se
        # abren desde ahí pasan fotogramas, y en ellos Z sigue cancelando como siempre.
        alias_method :teclas_gba_trigger, :trigger?
        def trigger?(b)
          return false if b == Input::B && TeclasGBA.mapa == Graphics.frame_count
          teclas_gba_trigger(b)
        end
      end
      Scene_Map.class_eval do
        alias_method :teclas_gba_update, :update
        def update
          TeclasGBA.mapa = Graphics.frame_count
          begin
            teclas_gba_update
          ensure
            TeclasGBA.mapa = nil
          end
          if $scene == self && Input.triggerex?(TeclasGBA::START) && !$game_temp.message_window_showing &&
             !pbMapInterpreterRunning? && !$game_system.menu_disabled && !$game_player.moving?
            $game_temp.menu_calling = true
            $game_temp.menu_beep = true
          end
        end
      end
    end
  end
end

module Graphics
  class << self
    alias_method :teclas_gba_graficos, :update
    def update(*a)
      r = teclas_gba_graficos(*a)
      TeclasGBA.enganchar rescue nil
      r
    end
  end
end
