# encoding: utf-8
# Lo que cambia en los juegos con Essentials 21 (Añil y otros nuevos): se carga detrás de twitch.rb y no toca los demás juegos.
module TwitchCanjes
  class << self
    alias_method :enganchar_viejo, :enganchar
    def enganchar
      return if @enganchado || !$scene || !defined?(Scene_Map)
      enganchar_viejo
      return unless defined?(GameData::Species) && defined?(Battle)
      nuevos
      Battle.class_eval do
        alias_method :twitch_ball_vieja, :pbThrowPokeBall
        def pbThrowPokeBall(i, ball, *a)
          if TwitchCanjes.salvaje
            $bag.add(ball, 1) rescue nil
            pbDisplayPaused("¡A los salvajes de Twitch no se les puede capturar! Te devuelvo la ball.") rescue nil
            return
          end
          twitch_ball_vieja(i, ball, *a)
        end
      end
    end
    def nuevos
      m = class << self; self; end
      m.class_eval do
        def mio; $player && $player.party ? $player.party.compact : []; end
        def muerto?(p); p.respond_to?(:perma_faint) && p.perma_faint; end
        def vivos; mio.select { |p| !p.egg? && p.hp > 0 }; end
        def decir(t); TOPLEVEL_BINDING.receiver.send(:pbMessage, t); end
        def objeto(nombre, cuantos); GameData::Item.exists?(nombre) && $bag.add(nombre, cuantos); end
        # el número de la Pokédex nacional, para los dibujos de la capa; -1 si es un inventado
        def numero(p)
          unless @numeros
            @numeros = {}; i = 0
            GameData::Species.each_species { |s| @numeros[s.id] = (i += 1) }
            @numeros = {} unless @numeros[:PIKACHU] == 25 && @numeros[:MEW] == 151
          end
          n = @numeros[p.species] || -1; n <= 1008 ? n : -1
        end
        def equipo
          return if mio.empty?
          s = mio.reject { |p| p.egg? }.map { |p| [numero(p), p.level, p.hp, p.totalhp, p.hp <= 0 ? 1 : estado(p), p.shiny? ? 1 : 0, p.name.to_s.gsub(/[;,]/, "")].join(",") }.join(";")
          ahora = Time.now.to_i
          return if s == @equipo && ahora - @cuando < 10
          @equipo = s; @cuando = ahora
          File.open(TwitchCanjes::EQUIPO, "wb") { |f| f.write("@equipo " + s) }
        end
        def libre?
          $scene.is_a?(Scene_Map) && !mio.empty? && !$game_temp.message_window_showing && !$game_temp.in_menu && !$game_temp.player_transferring && !$game_temp.in_battle &&
            !TOPLEVEL_BINDING.receiver.send(:pbMapInterpreterRunning?) && !$game_player.moving? && !$game_player.move_route_forcing
        end
        def c_curar(n, dato, quien)
          l = vivos.select { |p| p.hp < p.totalhp || p.status != :NONE }
          return contestar(n, false, "el equipo ya está sano") if l.empty?
          l.each { |p| p.heal_HP; p.heal_status }
          decir("¡#{quien} cura a tu equipo!"); contestar(n, true, "equipo curado")
        end
        def c_vida(n, dato, quien)
          p = mio.find { |x| !x.egg? && x.hp <= 0 }
          return contestar(n, false, "no hay nadie a quien revivir") unless p
          p.perma_faint = false if muerto?(p)              # el Nuzlocke de Añil
          p.heal
          decir("¡#{quien} revive a #{p.name}!"); contestar(n, true, p.name)
        end
        def c_matar(n, dato, quien)
          return contestar(n, false, "solo le queda un Pokémon en pie") if vivos.length < 2
          p = vivos.find { |x| x.personalID.to_s == dato }
          return contestar(n, false, "ese Pokémon ya no está en el equipo") unless p
          p.hp = 0; p.status = :NONE
          decir("¡#{quien} ha acabado con #{p.name}!"); contestar(n, true, p.name)
        end
        def especie
          t = $PokemonEncounters && $PokemonEncounters.encounter_type
          r = t && $PokemonEncounters.choose_wild_pokemon(t)
          return r[0] if r
          GameData::Species.keys.select { |k| k.is_a?(Symbol) && k.to_s !~ /_\d+$/ }.sample
        end
        def luchar(n, quien, cuantos)
          return contestar(n, false, "no tiene con qué luchar") if vivos.empty?
          decir(cuantos > 1 ? "¡#{quien} te ha mandado una horda de #{cuantos}!" : "¡#{quien} te ha mandado un salvaje!")
          contestar(n, true, cuantos.to_s)
          cuantos.times do
            break if vivos.empty?
            begin
              @salvaje = true; WildBattle.start(especie, nivel)
            ensure
              @salvaje = false
            end
          end
          fin_horda
        end
      end
    end
  end
end
