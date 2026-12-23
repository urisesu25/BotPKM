# encoding: utf-8
# Aspecto del jugador: un personaje importante del juego en vez del protagonista. Bici, surf y vuelo son iguales para todos.
# Solo usa dibujos que ya trae el juego, así que los demás lo ven sin tener que bajar nada.
module Juntos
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

  class << self
    def aspecto                                           # el dibujo elegido, o nil si va con el de siempre
      x = ajustes["aspecto"]
      x && ASPECTOS.any? { |n, d| d == x } ? x : nil
    end
    # parte: 1 andar, 2 bici, 3 surf, 4 correr, 5 buceo, 6 pescar, 7 pescar en el agua
    def aspecto_para(parte)
      return nil unless aspecto
      case parte
      when 2 then BICI
      when 3, 5, 7 then SURF
      else aspecto
      end
    end
    def poner_aspecto(d)
      ajustes["aspecto"] = d; guardar_ajustes
      Kernel.pbUpdateVehicle
    end

    def enganchar_aspecto
      Object.class_eval do
        alias_method :juntos_charset_viejo, :pbGetPlayerCharset
        def pbGetPlayerCharset(meta, parte, quien = nil)
          (Juntos.aspecto_para(parte) if quien.nil? || quien.equal?($Trainer)) || juntos_charset_viejo(meta, parte, quien)
        end
        alias_method :juntos_animacion_vieja, :pbHiddenMoveAnimation
        def pbHiddenMoveAnimation(p)
          r = juntos_animacion_vieja(p)
          Juntos.despegar if Juntos.volando
          r
        end
      end
      k = class << HiddenMoveHandlers; self; end
      k.class_eval do
        alias_method :juntos_usar_viejo, :triggerUseMove
        def triggerUseMove(m, p)
          return juntos_usar_viejo(m, p) unless Juntos.aspecto && $PokemonTemp.flydata && isConst?(m, PBMoves, :FLY)
          Juntos.volar { juntos_usar_viejo(m, p) }
        end
      end
      enganchar_espalda
      Kernel.pbUpdateVehicle if $PokemonGlobal && $game_player    # ya hay partida cargada
    end

    # ---------------------------------------------- el entrenador en combate
    # El perfil derecho del mapa (mirando al rival), ampliado. Los hace el instalador (trbackjuntos_*), porque el juego no ve los
    # archivos creados con él abierto. Si falta alguno, se ve al entrenador de siempre.
    def espalda(d)
      return nil unless d && ASPECTOS.any? { |n, x| x == d }
      f = "Graphics/Characters/trbackjuntos_" + d
      File.exist?(f + ".png") ? f : nil
    end
    # el compañero de un combate en equipo lleva la suya
    def espalda_companero(b)
      n = b.is_a?(Combate) && b.player.is_a?(Array) && b.dueno(2)
      g = n && @gente[n]
      g && espalda(g.aspecto)
    end
    # las skins son más anchas que las espaldas del juego: al compañero se le pone algo más a la derecha para que no se tapen
    def separar(si)
      c = PokeBattle_SceneConstants
      @sitio2 ||= c::PLAYERTRAINERD2_X
      c.send(:remove_const, :PLAYERTRAINERD2_X)
      c.const_set(:PLAYERTRAINERD2_X, @sitio2 + (si ? 36 : 0))
    end
    def enganchar_espalda
      Object.class_eval do
        alias_method :juntos_espalda_vieja, :pbPlayerSpriteBackFile
        def pbPlayerSpriteBackFile(t)
          v = Juntos.espalda_ajena; Juntos.espalda_ajena = nil   # la de siempre acaba en la función de abajo
          Juntos.espalda(Juntos.aspecto) || juntos_espalda_vieja(t)
        ensure
          Juntos.espalda_ajena = v
        end
        alias_method :juntos_espalda_otro, :pbTrainerSpriteBackFile
        def pbTrainerSpriteBackFile(t); Juntos.espalda_ajena || juntos_espalda_otro(t); end
      end
      PokeBattle_Scene.class_eval do
        alias_method :juntos_empezar_viejo, :pbStartBattle
        def pbStartBattle(b)
          Juntos.espalda_ajena = Juntos.espalda_companero(b)
          Juntos.separar(Juntos.espalda_ajena || Juntos.aspecto)
          juntos_empezar_viejo(b)
        ensure
          Juntos.espalda_ajena = nil
        end
      end
    end
    attr_accessor :espalda_ajena

    attr_reader :volando
    def volar
      @volando = true
      yield
    ensure
      @volando = false
      $game_player.setDefaultCharName(nil, 0)                      # al aterrizar, otra vez de pie
      Kernel.pbUpdateVehicle
    end
    def despegar                                          # sube hasta salir de la pantalla; el juego cambia de mapa después
      j = $game_player; y = j.real_y
      48.times do |i|
        j.setDefaultCharName(VUELO, i / 3 % 4)
        j.instance_variable_set(:@real_y, y - i * i) if i > 8
        Graphics.update; Input.update; $scene.updateSpritesets
      end
    ensure
      j.instance_variable_set(:@real_y, y)
      j.transparent = false
    end

    # ---------------------------------------------- elegir, viendo una muestra que anda y gira
    def menu_aspecto
      v = Viewport.new(0, 0, Graphics.width, Graphics.height); v.z = 99999
      nombres = ASPECTOS.map { |n, d| n }
      lista = Window_CommandPokemon.newWithSize(nombres, 0, 0, 260, Graphics.height, v)
      lista.index = ASPECTOS.index { |n, d| d == aspecto } || 0
      marco = Window_AdvancedTextPokemon.newWithSize("", 260, 0, Graphics.width - 260, Graphics.height, v)
      s = Sprite.new(v); s.z = 1000; s.zoom_x = s.zoom_y = 2
      puesto = nil; dibujo = nil; elegido = nil; n = 0
      loop do
        Graphics.update; Input.update; pbUpdateSceneMap; lista.update
        if puesto != lista.index
          puesto = lista.index; n = 0
          dibujo.dispose if dibujo
          dibujo = AnimatedBitmap.new("Graphics/Characters/" + (ASPECTOS[puesto][1] || dibujo_normal))
          s.bitmap = dibujo.bitmap
        end
        w = s.bitmap.width / 4; h = s.bitmap.height / 4
        s.src_rect.set(n / 8 % 4 * w, [0, 1, 3, 2][n / 64 % 4] * h, w, h)
        s.ox = w / 2; s.oy = h / 2; s.x = 260 + (Graphics.width - 260) / 2; s.y = Graphics.height / 2
        n += 1
        if Input.trigger?(Input::B) then pbPlayCancelSE(); return end
        if Input.trigger?(Input::C) then pbPlayDecisionSE(); elegido = puesto; break end
      end
      poner_aspecto(ASPECTOS[elegido][1])
    ensure
      [dibujo, s, lista, marco, v].each { |x| x.dispose if x }
      Input.update
    end
    def dibujo_normal; juntos_charset_viejo(pbGetMetadata(0, MetadataPlayerA + $PokemonGlobal.playerID), 1); end
  end
end
