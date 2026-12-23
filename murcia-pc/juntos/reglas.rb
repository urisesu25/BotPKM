# encoding: utf-8
# Nuzlocke, Pokémon al azar y Cápsula Maestra. Todo se guarda con la partida, en datos sencillos: si se quita el añadido, la partida sigue valiendo.
module Juntos
  LEGENDARIOS = %w[ARTICUNO ZAPDOS MOLTRES MEWTWO MEW RAIKOU ENTEI SUICUNE LUGIA HOOH CELEBI REGIROCK REGICE REGISTEEL LATIAS LATIOS KYOGRE GROUDON RAYQUAZA JIRACHI DEOXYS
    UXIE MESPRIT AZELF DIALGA PALKIA HEATRAN REGIGIGAS GIRATINA CRESSELIA PHIONE MANAPHY DARKRAI SHAYMIN ARCEUS VICTINI COBALION TERRAKION VIRIZION TORNADUS THUNDURUS RESHIRAM ZEKROM
    LANDORUS KYUREM KELDEO MELOETTA GENESECT XERNEAS YVELTAL ZYGARDE DIANCIE HOOPA VOLCANION TYPENULL SILVALLY TAPUKOKO TAPULELE TAPUBULU TAPUFINI COSMOG COSMOEM SOLGALEO LUNALA NIHILEGO
    BUZZWOLE PHEROMOSA XURKITREE CELESTEELA KARTANA GUZZLORD NECROZMA MAGEARNA MARSHADOW POIPOLE NAGANADEL STAKATAKA BLACEPHALON ZERAORA MELTAN MELMETAL ZACIAN ZAMAZENTA ETERNATUS KUBFU
    URSHIFU ZARUDE REGIELEKI REGIDRAGO GLASTRIER SPECTRIER CALYREX]
  HABILIDADES = %w[INTIMIDATE SPEEDBOOST HUGEPOWER PUREPOWER ADAPTABILITY TECHNICIAN SHEERFORCE MAGICGUARD REGENERATOR MULTISCALE PROTEAN LIBERO MOXIE BEASTBOOST DRIZZLE DROUGHT SANDSTREAM
    SNOWWARNING LEVITATE MAGICBOUNCE PRANKSTER UNAWARE CONTRARY GUTS SERENEGRACE TOUGHCLAWS STRONGJAW SKILLLINK TINTEDLENS SHARPNESS IRONFIST MOLDBREAKER WATERABSORB VOLTABSORB FLASHFIRE
    SAPSIPPER LIGHTNINGROD STORMDRAIN MOTORDRIVE THICKFAT FURCOAT FILTER SOLIDROCK STURDY NATURALCURE POISONHEAL SWIFTSWIM CHLOROPHYLL SANDRUSH SLUSHRUSH COMPETITIVE DEFIANT ELECTRICSURGE
    PSYCHICSURGE GRASSYSURGE MISTYSURGE PIXILATE AERILATE REFRIGERATE GALVANIZE NOGUARD SHADOWSHIELD PRISMARMOR ICESCALES FLUFFY WATERBUBBLE]
  PRECIO = 200000
  DEPENDIENTE = [28, 57]

  class << self
    def regla(k); $PokemonGlobal && $PokemonGlobal.instance_variable_get("@juntos_" + k); end
    def poner_regla(k, v); $PokemonGlobal.instance_variable_set("@juntos_" + k, v); end
    def nuzlocke?; !!regla("nuzlocke"); end
    def azar_del_juego?; $game_switches[105] == true; end     # el modo aleatorio que ya trae el Murcia: cambia los salvajes en cada encuentro
    def azar?; !!regla("azar"); end
    def legendario?(sp); (@legendarios ||= LEGENDARIOS.select { |x| hasConst?(PBSpecies, x.to_sym) }.map { |x| getID(PBSpecies, x.to_sym) }).include?(sp); end

    def menu_reglas
      loop do
        n = elegir("Reglas de esta partida.", ["Nuzlocke: " + (nuzlocke? ? "sí" : "no"), "Pokémon al azar: " + (azar? ? "sí" : "no"), "Volver"])
        case n
        when 0
          if nuzlocke? then poner_regla("nuzlocke", nil) if si?("¿Quitar el Nuzlocke? Los Pokémon caídos volverán a poder curarse.")
          else activar_nuzlocke if si?("Si un Pokémon se debilita, ya no se recupera. Solo vale el primero que captures en cada zona; los legendarios siempre valen. ¿Activarlo?") end
        when 1
          if azar? then poner_regla("azar", nil) if si?("¿Volver a los Pokémon de siempre?")
          elsif azar_del_juego? && !si?("Tu partida ya usa el modo aleatorio del Murcia, que cambia los salvajes en cada encuentro. Esto cambiaría además los de los entrenadores. ¿Activarlo?") then next
          else activar_azar(@sala || ajustes["codigo"]) if si?("Los Pokémon salvajes y los de los entrenadores serán otros. Los de la misma sala tendréis los mismos cambios. ¿Activarlo?") end
        else return
        end
      end
    end
    def activar_nuzlocke; poner_regla("nuzlocke", true); poner_regla("zonas", regla("zonas") || []); end
    def activar_azar(codigo)
      codigo = (codigo || rand(1 << 30)).to_s.split("-")[-1]
      s = 7; codigo.each_byte { |b| s = (s * 131 + b) & 0x3FFFFFFF }
      poner_regla("azar", s); @cambios = {}
    end
    def proponer_reglas(codigo)
      return unless codigo =~ /\AMU(N?)(A?)-/
      n, a = $1 != "", $2 != ""
      activar_nuzlocke if n && !nuzlocke? && si?("Esta sala juega con Nuzlocke. ¿Activarlo en tu partida?")
      activar_azar(codigo) if a && !azar? && si?("Esta sala juega con Pokémon al azar. ¿Activarlo en tu partida?")
    end

    # -------------------------------------------------- Pokémon al azar: siempre el mismo cambio para cada especie, según la sala
    def fuerza(sp)
      (@fuerzas ||= {})[sp] ||= begin
        p = PokeBattle_Pokemon.new(sp, 5, $Trainer)
        PBSpecies.getName(sp).to_s != "" && pbResolveBitmap(sprintf("Graphics/Battlers/%03d", sp)) ? p.baseStats.inject(0) { |a, b| a + b } : 0
      rescue StandardError
        0
      end
    end
    def otra_especie(sp)
      return sp if legendario?(sp)
      @cambios ||= {}
      @cambios[sp] ||= begin
        s = (regla("azar") + sp * 7919) & 0x3FFFFFFF; f = fuerza(sp); r = sp
        300.times do |i|
          s = (s * 1103515245 + 12345) & 0x7FFFFFFF
          n = 1 + (s >> 8) % PBSpecies.maxValue
          g = fuerza(n)
          next if g <= 0 || legendario?(n)
          if (g - f).abs <= 40 + i then r = n; break end   # de fuerza parecida, para que el juego siga siendo jugable
        end
        r
      end
    end
    def cambiar_especie(p)
      n = otra_especie(p.species)
      return if n == p.species
      p.species = n; p.name = PBSpecies.getName(n); p.form = 0 rescue nil
      p.resetMoves; p.calcStats; p.hp = p.totalhp
    end

    # -------------------------------------------------- Nuzlocke
    def familia(sp); pbGetBabySpecies(sp); rescue StandardError; sp; end
    def captura(p)                                        # nil si vale; si no, por qué no
      return nil if !nuzlocke? || legendario?(p.species)
      z = pbGetMapNameFromId($game_map.map_id); zonas = regla("zonas") || []
      f = familia(p.species)
      tengo = $Trainer.party.compact
      (0...$PokemonStorage.maxBoxes).each { |b| (0...$PokemonStorage[b].length).each { |i| tengo << $PokemonStorage[b, i] if $PokemonStorage[b, i] } }
      return "Ya tienes uno de esta familia: #{p.name} no cuenta y queda caído. La zona sigue libre." if tengo.any? { |x| !x.equal?(p) && !x.isEgg? && familia(x.species) == f }
      return "Ya capturaste uno en #{z}: #{p.name} no cuenta y queda caído." if zonas.include?(z)
      poner_regla("zonas", zonas + [z])
      nil
    end
    def cae(p)
      return if !nuzlocke? || @amistoso || !$Trainer || !$Trainer.party.any? { |x| x.equal?(p) } || p.isEgg?
      return if $Trainer.party.length < 2 && !regla("empezado")
      p.instance_variable_set("@juntos_caido", true)
    end

    # Con los canjes de Twitch: en Nuzlocke, revivir levanta de verdad a un caído, y a quien mata un espectador cae para siempre
    def enganchar_twitch
      return unless defined?(TwitchCanjes)
      k = class << TwitchCanjes; self; end
      k.class_eval do
        alias_method :juntos_vida, :c_vida
        def c_vida(n, dato, quien)
          p = Juntos.nuzlocke? && $Trainer.party.find { |x| x && !x.isEgg? && x.hp <= 0 }
          if p then p.instance_variable_set("@juntos_caido", nil); p.juntos_hp = 0 end   # puede tener PS de un Centro Pokémon por debajo
          juntos_vida(n, dato, quien)
        end
        alias_method :juntos_matar, :c_matar
        def c_matar(n, dato, quien)
          juntos_matar(n, dato, quien)
          p = $Trainer.party.find { |x| x && x.personalID.to_s == dato }
          Juntos.cae(p) if p && p.hp <= 0
        end
      end
    end

    # -------------------------------------------------- Cápsula Maestra
    def habilidad_nueva(sp); t = regla("capsulas"); t && t[sp]; end
    def capsula
      return decir("Cuesta $#{PRECIO}. Aún no te llega.") if $Trainer.money < PRECIO
      v = [$game_variables[1], $game_variables[2]]
      pbChoosePokemon(1, 2, proc { |p| !p.isEgg? })
      i = $game_variables[1]; $game_variables[1], $game_variables[2] = v
      p = i.is_a?(Integer) && i >= 0 ? $Trainer.party[i] : nil
      return unless p
      sp = p.species; nom = PBSpecies.getName(sp)
      ofertas = regla("ofertas") || {}
      l = ofertas[sp]                                     # las seis se quedan fijas hasta comprar: no vale entrar y salir hasta que salga la buena
      if !l
        ya = p.getAbilityList.map { |x| x[0] }
        t = HABILIDADES.select { |x| hasConst?(PBAbilities, x.to_sym) }.map { |x| getID(PBAbilities, x.to_sym) } - ya
        l = (0...6).map { t.delete_at(rand(t.length)) }
        poner_regla("ofertas", ofertas.merge(sp => l))
      end
      n = elegir("¿Qué habilidad quieres para #{nom}?", l.map { |x| PBAbilities.getName(x) } + ["Dejarlo"])
      return if n > 5
      return unless si?("Todos los #{nom} de tu partida tendrán #{PBAbilities.getName(l[n])} como primera habilidad. Las otras no cambian. Cuesta $#{PRECIO}. ¿La quieres?")
      $Trainer.money -= PRECIO
      poner_regla("capsulas", (regla("capsulas") || {}).merge(sp => l[n]))
      poner_regla("ofertas", (regla("ofertas") || {}).reject { |k, x| k == sp })
      p.setAbility(0)
      decir("¡Hecho! #{p.name} tiene ahora #{PBAbilities.getName(p.ability)}.")
    end

    def enganchar_reglas
      enganchar_twitch
      PokeBattle_Pokemon.class_eval do
        alias juntos_hp hp
        alias juntos_hp= hp=
        alias juntos_habs getAbilityList
        alias juntos_ability ability
        def hp; @juntos_caido && Juntos.nuzlocke? ? 0 : juntos_hp; end
        def hp=(x); self.juntos_hp = x; Juntos.cae(self) if x <= 0; end
        def getAbilityList
          l = juntos_habs; n = Juntos.habilidad_nueva(@species)
          return l if !n || (isMega? rescue false) || (isPrimal? rescue false)
          l.map { |x| x[1] == 0 ? [n, 0] : x }
        end
        def ability                                        # en las copias de un combate, la que tiene en la partida de su dueño
          @juntos_hab && !(isMega? rescue false) && !(isPrimal? rescue false) ? @juntos_hab : juntos_ability
        end
      end
      Events.onWildPokemonCreate += proc { |s, e| Juntos.cambiar_especie(e[0]) if Juntos.azar? && !Juntos.azar_del_juego? }
      Events.onTrainerPartyLoad += proc { |s, e| e[0][2].each { |p| Juntos.cambiar_especie(p) if p } if e[0] && Juntos.azar? }
      Events.onEndBattle += proc { |s, e| Juntos.tras_combate }
      Events.onMapCreate += proc { |s, e| Juntos.poner_dependiente(e[0], e[1]) }
      PokeBattle_Battle.class_eval do
        alias juntos_guardar_captura pbStorePokemon
        def pbStorePokemon(p)
          m = Juntos.captura(p)
          if m then p.instance_variable_set("@juntos_caido", true); pbDisplayPaused(m) end
          juntos_guardar_captura(p)
        end
      end
      Object.class_eval do
        alias juntos_combate_entrenador pbTrainerBattle
        def pbTrainerBattle(*a)
          if Juntos.nuzlocke? && $Trainer.pokemonCount > 0 && $Trainer.ablePokemonCount == 0
            Kernel.pbMessage("No te queda ningún Pokémon que pueda luchar. Saca otro del PC.")
            return false
          end
          juntos_combate_entrenador(*a)
        end
      end
    end
    # Un dependiente en Nueva Condomina, en el mismo sitio que en la versión de GBA. No se toca ningún archivo: se añade al cargar el mapa
    def poner_dependiente(id, mapa)
      return unless pbGetMapNameFromId(id) == "Nueva Condomina" && mapa.width > DEPENDIENTE[0] && mapa.height > DEPENDIENTE[1]
      ev = RPG::Event.new(*DEPENDIENTE); ev.id = 990; ev.name = "Dependiente"
      pg = ev.pages[0]
      pg.graphic.character_name = "NPC 07"; pg.graphic.direction = 2; pg.trigger = 0
      pg.list = [RPG::EventCommand.new(355, 0, ["Juntos.dependiente if defined?(Juntos)"]), RPG::EventCommand.new(0, 0, [])]
      mapa.events[990] = ev
    rescue StandardError => e
      aviso(e)
    end
    def dependiente
      return decir("¡Vuelve cuando quieras!") unless si?("¡Hola! Vendo la Cápsula Maestra por $#{PRECIO}. Eliges una habilidad entre seis y la tendrá toda la especie en tu partida. ¿La quieres?")
      capsula
    end
    def tras_combate
      return unless nuzlocke?
      poner_regla("empezado", true) if $Trainer.party.length > 1
      return unless $Trainer.pokemonCount > 0 && $Trainer.party.all? { |p| p.isEgg? || p.instance_variable_get("@juntos_caido") }
      decir("Todo tu equipo ha caído. Si te quedan Pokémon en el PC, puedes seguir con ellos; si no, un amigo puede darte alguno.")
    end
  end
end
