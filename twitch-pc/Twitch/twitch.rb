# encoding: utf-8
# Canjes de Twitch para juegos de Pokémon Essentials que arrancan con mkxp-z (se carga con "preloadScript" en mkxp.json).
# El puente (essentials/puente.mjs) escucha Twitch y escribe los pedidos en Twitch/pedidos.txt: "n|canje|dato|quien".
# Aquí se hacen cuando el jugador está andando por el mapa (nunca en un menú, un diálogo o un combate) y se contesta
# en Twitch/respuestas.txt igual que twitch.lua del BotPKM: "@tw n ok texto" o "@tw n no motivo".
# También deja el equipo en Twitch/equipo.txt para la capa de OBS, y en Twitch/vivo.txt la hora, para que el puente
# sepa que el juego está abierto.

module TwitchCanjes
  CARPETA   = "Twitch"
  PEDIDOS   = CARPETA + "/pedidos.txt"
  RESPUESTA = CARPETA + "/respuestas.txt"
  EQUIPO    = CARPETA + "/equipo.txt"
  VIVO      = CARPETA + "/vivo.txt"
  QUIETO    = 45                     # fotogramas seguidos andando libre antes de hacer un canje
  @pos = nil; @cola = []; @quieto = 0; @vuelta = 0; @equipo = nil; @cuando = 0; @salvaje = false; @error = nil

  class << self
    attr_accessor :salvaje

    def carpeta
      Dir.mkdir(CARPETA) unless File.directory?(CARPETA)
    rescue
    end

    # ------------------------------------------------------------------ cada fotograma (también en combates y menús)
    def fotograma
      @vuelta += 1
      if @vuelta % 120 == 1
        carpeta
        File.open(VIVO, "wb") { |f| f.write(Time.now.to_i.to_s) } rescue nil
      end
      equipo if @vuelta % 30 == 0
      leer if @vuelta % 20 == 0
    rescue Exception => e
      aviso(e)
    end

    def leer
      return unless File.exist?(PEDIDOS)
      tam = File.size(PEDIDOS)
      @pos = tam if @pos.nil?                         # lo de antes de abrir el juego ya lo vuelve a pedir el puente
      @pos = 0 if tam < @pos                          # el puente ha empezado el archivo de nuevo
      return if tam == @pos
      datos = File.open(PEDIDOS, "rb") { |f| f.seek(@pos); f.read }
      fin = datos.rindex("\n")
      return unless fin
      @pos += fin + 1
      datos = datos[0..fin]
      datos.force_encoding("UTF-8") if datos.respond_to?(:force_encoding)   # Ruby 1.9 o más; el de algunos juegos es 1.8
      datos.split("\n").each do |l|
        l = l[3..-1] if l.unpack("C3") == [0xEF, 0xBB, 0xBF]                # marca BOM de algunos editores
        n, que, dato, quien = l.strip.split("|", 4)
        @cola.push([n, que, dato.to_s, quien.to_s]) if n && que
      end
    end

    def contestar(n, bien, texto)
      carpeta
      File.open(RESPUESTA, "ab") { |f| f.write("@tw #{n} #{bien ? 'ok' : 'no'} #{texto}\n") }
    end

    def fin_horda
      File.open(RESPUESTA, "ab") { |f| f.write("@twfin\n") }
    end

    def aviso(e)
      t = "#{e.class}: #{e.message}"
      return if @error == t
      @error = t
      File.open(CARPETA + "/errores.txt", "ab") { |f| f.write("#{Time.now} #{t}\n#{(e.backtrace || [])[0, 5].join("\n")}\n") } rescue nil
    end

    # El estado para la capa: PAR, DOR, ENV, QUE o CON (0 si no tiene). Vale para estados con numero (Essentials viejos) o con simbolo
    ESTADOS = {1 => "DOR", 2 => "ENV", 3 => "QUE", 4 => "PAR", 5 => "CON",
               :SLEEP => "DOR", :POISON => "ENV", :BURN => "QUE", :PARALYSIS => "PAR", :FROZEN => "CON"}
    def estado(p)
      ESTADOS[p.status] || 0
    rescue
      0
    end

    # ------------------------------------------------------------------ el equipo, para la capa de OBS ("@equipo n,nv,ps,max,caido,vario,mote;...")
    def equipo
      return unless defined?($Trainer) && $Trainer && $Trainer.party
      l = []
      $Trainer.party.each do |p|
        next if !p || p.isEgg?
        n = p.species <= 1008 ? p.species : -1         # los inventados no tienen dibujo en la capa (0 seria un huevo)
        l.push([n, p.level, p.hp, p.totalhp, p.hp <= 0 ? 1 : estado(p), (p.isShiny? rescue false) ? 1 : 0, p.name.to_s.gsub(/[;,]/, "")].join(","))
      end
      s = l.join(";")
      ahora = Time.now.to_i
      return if s == @equipo && ahora - @cuando < 10
      @equipo = s; @cuando = ahora
      File.open(EQUIPO, "wb") { |f| f.write("@equipo " + s) }
    end

    # ------------------------------------------------------------------ dentro del mapa: ¿se puede hacer algo ya?
    def libre?
      return false unless $scene.is_a?(Scene_Map)
      return false unless $Trainer && $Trainer.party && $Trainer.party.length > 0
      return false if $game_temp.message_window_showing || $game_temp.in_menu || $game_temp.player_transferring
      return false if $game_temp.transition_processing || $game_temp.in_battle
      return false if pbMapInterpreterRunning?
      return false if $game_player.moving? || $game_player.move_route_forcing
      true
    end

    def en_mapa
      @quieto = libre? ? @quieto + 1 : 0
      return if @quieto < QUIETO || @cola.empty?
      @quieto = 0
      n, que, dato, quien = @cola.shift
      begin
        m = "c_" + que
        if respond_to?(m) then send(m, n, dato, quien) else contestar(n, false, "no existe") end
      rescue Exception => e
        aviso(e)
        contestar(n, false, "no se ha podido")
      end
    end

    # ------------------------------------------------------------------ los canjes
    def vivos; $Trainer.party.select { |p| p && !p.isEgg? && p.hp > 0 }; end
    def parecido(a, b); a.to_s.downcase.gsub(/[^[:alnum:]]/, "") == b.to_s.downcase.gsub(/[^[:alnum:]]/, ""); end
    def decir(t); Kernel.pbMessage(t); end
    def objeto(nombre, cuantos)
      id = getConst(PBItems, nombre)
      return false unless id && $PokemonBag.pbStoreItem(id, cuantos)
      true
    end

    def c_balls(n, dato, quien)
      return contestar(n, false, "la mochila está llena") unless objeto(:POKEBALL, 5)
      decir("¡#{quien} te regala 5 Poké Balls!")
      contestar(n, true, "5 Poké Balls")
    end

    def c_pocion(n, dato, quien)
      return contestar(n, false, "la mochila está llena") unless objeto(:SUPERPOTION, 1)
      decir("¡#{quien} te regala una Superpoción!")
      contestar(n, true, "una Superpoción")
    end

    def c_curar(n, dato, quien)
      l = vivos.select { |p| p.hp < p.totalhp || p.status != 0 }
      return contestar(n, false, "el equipo ya está sano") if l.empty?
      l.each { |p| p.healHP; p.healStatus }
      decir("¡#{quien} cura a tu equipo!")
      contestar(n, true, "equipo curado")
    end

    def c_vida(n, dato, quien)
      p = $Trainer.party.find { |x| x && !x.isEgg? && x.hp <= 0 }
      return contestar(n, false, "no hay nadie a quien revivir") unless p
      p.heal
      decir("¡#{quien} revive a #{p.name}!")
      contestar(n, true, p.name)
    end

    def c_golpe(n, dato, quien)
      l = vivos.select { |p| p.hp > 1 }
      return contestar(n, false, "no hay a quién debilitar") if l.empty?
      p = l.find { |x| parecido(x.name, dato) } || l[rand(l.length)]
      p.hp = 1
      decir("¡#{quien} deja a #{p.name} con 1 PS!")
      contestar(n, true, p.name)
    end

    def c_elegir(n, dato, quien)                     # matar, primera parte: a quién le toca (el puente da un minuto de aviso)
      l = vivos
      return contestar(n, false, "solo le queda un Pokémon en pie") if l.length < 2
      p = l.find { |x| parecido(x.name, dato) } || l[rand(l.length)]
      decir("#{quien} ha condenado a #{p.name}. Le queda un minuto...")
      contestar(n, true, "#{p.personalID} #{p.name}")
    end

    def c_matar(n, dato, quien)                      # segunda parte: dato es el ID personal
      l = vivos
      return contestar(n, false, "solo le queda un Pokémon en pie") if l.length < 2
      p = l.find { |x| x.personalID.to_s == dato }
      return contestar(n, false, "ese Pokémon ya no está en el equipo") unless p
      p.hp = 0
      p.status = 0 rescue nil
      decir("¡#{quien} ha acabado con #{p.name}!")
      contestar(n, true, p.name)
    end

    def c_encuentro(n, dato, quien); luchar(n, quien, 1); end
    def c_horda(n, dato, quien); luchar(n, quien, [[dato.to_i, 2].max, 5].min); end

    def nivel
      l = vivos.map { |p| p.level }
      return 5 if l.empty?
      [(l.inject(0) { |a, b| a + b } / l.length) - 2 - rand(3), 2].max
    end

    def especie
      e = $PokemonEncounters
      if e
        t = (e.pbEncounterType rescue -1)
        r = (t && t >= 0) ? (e.pbEncounteredPokemon(t) rescue nil) : nil
        return r[0] if r
        for t in 0...EncounterTypes::EnctypeChances.length
          next unless (e.hasEncounter?(t) rescue false)
          r = (e.pbEncounteredPokemon(t) rescue nil)
          return r[0] if r
        end
      end
      1 + rand([(PBSpecies.maxValue rescue 649), 1008].min)  # aquí no salen salvajes: uno cualquiera
    end

    def luchar(n, quien, cuantos)
      return contestar(n, false, "no tiene con qué luchar") if vivos.empty?
      decir(cuantos > 1 ? "¡#{quien} te ha mandado una horda de #{cuantos}!" : "¡#{quien} te ha mandado un salvaje!")
      contestar(n, true, cuantos.to_s)
      cuantos.times do |i|
        break if vivos.empty?
        @salvaje = true
        begin
          r = pbWildBattle(especie, nivel, nil, false, false)
        ensure
          @salvaje = false
        end
        break if vivos.empty?
      end
      fin_horda
    end

    # ------------------------------------------------------------------ se engancha al juego cuando ya está todo cargado
    def enganchar
      return if @enganchado || !$scene || !defined?(Scene_Map)        # $scene: ya se han cargado todos los scripts del juego
      @enganchado = true
      Scene_Map.class_eval do
        alias_method :twitch_update_viejo, :update
        def update
          twitch_update_viejo
          begin
            TwitchCanjes.en_mapa if $scene == self
          rescue Exception => e
            TwitchCanjes.aviso(e)
          end
        end
      end
      if defined?(PokeBattle_Battle) && PokeBattle_Battle.method_defined?(:pbThrowPokeBall)
        PokeBattle_Battle.class_eval do
          alias_method :twitch_ball_vieja, :pbThrowPokeBall
          def pbThrowPokeBall(*a)
            if TwitchCanjes.salvaje
              $PokemonBag.pbStoreItem(a[1], 1) rescue nil  # el juego ya la ha quitado de la mochila antes de lanzarla
              pbDisplayPaused("¡A los salvajes de Twitch no se les puede capturar! Te devuelvo la ball.") rescue nil
              return
            end
            twitch_ball_vieja(*a)
          end
        end
      end
    end
  end
end

module Graphics
  class << self
    alias_method :twitch_update_viejo, :update
    def update(*a)
      r = twitch_update_viejo(*a)
      TwitchCanjes.enganchar
      TwitchCanjes.fotograma
      r
    end
  end
end

# Juegos más nuevos (Essentials 21): lo que cambia va en otro archivo
load "Twitch/twitch21.rb" if File.exist?("Twitch/twitch21.rb")
