# encoding: utf-8
# Combates en equipo en Añil. Los dos hacen el mismo combate, con los mismos puestos y los mismos dados: quien lo empezó
# es el entrenador 0 y quien se une, el 1. Cada uno manda en su Pokémon y le envía al otro lo que elige. De los rivales
# decide el juego de quien lo empezó. Si uno se va, el otro sigue y el juego lleva al compañero.
module Juntos
  class Equipo < Battle
    attr_reader :fin
    COPIAR = %w[backdrop backdropBase time environment canLose showAnims expGain moneyGain disablePokeBalls sendToBoxes internalBattle switchStyle]

    def initialize(pant, foto, yop, correo, rivales, contra)
      @yop = yop; @correo = correo; @amigo = foto["duenos"][1 - yop]; @pide = Hash.new(0); @solo = false; @yavistos = {}
      suyos = foto["equipos"][1 - yop].map { |p| Datos.pokemon(p) }
      otro = Datos.hacer_entrenador(foto["gente"][1 - yop]); otro.party = suyos
      gente = yop == 0 ? [$player, otro] : [otro, $player]
      super(pant, gente[0].party + gente[1].party, rivales, gente, contra)
      @party1starts = [0, gente[0].party.length]
      n = 0; @party2starts = contra.map { |t| a = n; n += t.party.length; a }
      @items = foto["objetos"].map { |l| l.map { |x| x.to_sym } }; @ally_items = [[], []]
      # si un entrenador rival solo tiene un Pokémon en pie, son dos contra uno
      @sideSizes = [2, contra.length == 1 && rivales.select { |p| p.able? }.length < 2 ? 1 : 2]
      @z_rng = ZCable::BattleRNG.new(foto["semilla"])
      v = foto["como"]
      COPIAR.each { |c| instance_variable_set("@" + c, Equipo.leer(v[c])) if v.key?(c) }
      self.defaultWeather = v["clima"].to_sym; self.defaultTerrain = v["campo"].to_sym
      @canRun = false; @controlPlayer = false; @debug = false
    end
    # Las palabras de Ruby (:Cave) viajan como texto con dos puntos delante
    def self.poner(x); x.is_a?(Symbol) ? ":" + x.to_s : x.is_a?(Array) ? x.map { |y| poner(y) } : [nil, true, false].include?(x) || x.is_a?(Integer) || x.is_a?(String) ? x : nil; end
    def self.leer(x); x.is_a?(String) && x[0] == ":" ? x[1..-1].to_sym : x.is_a?(Array) ? x.map { |y| leer(y) } : x; end

    def manda?; @solo || @yop == 0; end
    def pbPlayer; $player; end
    def pbOwnedByPlayer?(i); !opposes?(i) && (@todos || pbGetOwnerIndexFromBattlerIndex(i) == @yop); end
    # Hay habilidades (Alerta, Cacheo, Anticipación) y un ataque que solo actúan si el Pokémon es «tuyo»: que actúen para los dos
    def de_todos; v = @todos; @todos = true; yield; ensure; @todos = v; end
    def pbGetOwnerName(i); opposes?(i) ? super : @player[pbGetOwnerIndexFromBattlerIndex(i)].name; end
    def aparte                                             # lo que decide el juego de uno solo no gasta los dados comunes
      d, @z_rng = @z_rng, nil; yield
    ensure
      @z_rng = d
    end

    # ---------------------------------------------- hablar con el compañero
    def decirle(que, x); n = (@pide["mio" + que] += 1); @correo.mandar(@amigo, "#{que}#{n}", x) unless @solo; end
    def oirle(que)
      n = (@pide["suyo" + que] += 1); return :ido if @solo
      r = @correo.esperar(self, "Esperando a #{@player[1 - @yop].name}...") do
        x = @correo.coger(@amigo, "#{que}#{n}")
        x.nil? && !@correo.esta?(@amigo) ? :ido : x
      end
      if r == :ido
        @solo = true; @fin = :ido; @correo.mandar(@amigo, "ADIOS", 1)
        pbDisplayPaused("#{@player[1 - @yop].name} se ha ido. Su equipo sigue luchando solo.")
      end
      r
    end
    def pbGraphicsUpdate; @scene.pbGraphicsUpdate; end     # para la espera del correo
    def pbInputUpdate; @scene.pbInputUpdate; end
    def pbFrameUpdate(x); @scene.pbFrameUpdate(x); end

    # ---------------------------------------------- órdenes de cada turno
    def orden(i)
      c = @choices[i]
      return [i, Equipo.poner(c[0]), Equipo.poner(c[1]), c[0] == :UseMove ? (c[2] ? 1 : 0) : Equipo.poner(c[2]), Equipo.poner(c[3])]
    end
    def poner_orden(o)
      i = Datos.entero(o[0], 0, 3); b = @battlers[i]; return unless b
      q = Equipo.leer(o[1]); raise Datos::Malo, "orden" unless [:None, :UseMove, :SwitchOut, :UseItem, :Shift, :Call].include?(q)
      a = Equipo.leer(o[2])
      m = q == :UseMove && o[3] == 1 ? (a.is_a?(Integer) && a >= 0 ? b.moves[a] : @struggle) : nil
      raise Datos::Malo, "ataque" if q == :UseMove && o[3] == 1 && !m
      raise Datos::Malo, "cambio" if q == :SwitchOut && !pbIsOwner?(i, Datos.entero(a, 0, pbParty(i).length - 1))
      @choices[i] = [q, a, q == :UseMove ? m : Equipo.leer(o[3]), Equipo.leer(o[4])] + [nil] * [@choices[i].length - 4, 0].max
    end
    def mis_puestos(lado, quien); (0...@battlers.length).select { |i| @battlers[i] && i % 2 == lado && (lado == 1 || pbGetOwnerIndexFromBattlerIndex(i) == quien) }; end
    def huella
      @battlers.map { |b| b ? [b.pokemonIndex, b.hp, b.status.to_s, b.level, b.stages.values.sum, b.item_id.to_s] : 0 }.flatten.join(",") + "/" + @z_rng.call_count.to_s
    end
    def pbCommandPhaseLoop(jugador)
      if jugador
        super(true)
        return decirle("O", [@turnCount, huella, [], -1, nil, nil]).tap { @solo = true } if @decision != 0
        return
      end
      if manda?
        aparte do
          mis_puestos(1, 0).each { |i| @battleAI.pbDefaultChooseEnemyCommand(i) if @choices[i][0] == :None && pbCanShowCommands?(i) }
          mis_puestos(0, 1 - @yop).each { |i| @battleAI.pbDefaultChooseEnemyCommand(i) if @choices[i][0] == :None && pbCanShowCommands?(i) } if @solo
        end
      end
      return if @solo
      h = huella
      riv = @yop == 0 ? [mis_puestos(1, 0).map { |i| orden(i) }, @megaEvolution[1], @items.map { |l| (l || []).map { |x| x.to_s } }] : nil
      decirle("O", [@turnCount, h, mis_puestos(0, @yop).map { |i| orden(i) }, @megaEvolution[0][@yop], riv])
      r = oirle("O")
      if r == :ido                                          # se acaba de ir: el juego elige por él, y por los rivales si hace falta
        return aparte do
          mis_puestos(0, 1 - @yop).each { |i| @battleAI.pbDefaultChooseEnemyCommand(i) if @choices[i][0] == :None && pbCanShowCommands?(i) }
          mis_puestos(1, 0).each { |i| @battleAI.pbDefaultChooseEnemyCommand(i) if @choices[i][0] == :None && pbCanShowCommands?(i) } if @yop == 1
        end
      end
      if r[1] != h
        Juntos.aviso(RuntimeError.new("DIFERENCIA turno #{@turnCount}: mío #{h} / suyo #{r[1]}")); @distinto = true
      end
      r[2].each { |o| raise Datos::Malo, "ajeno" unless mis_puestos(0, 1 - @yop).include?(o[0]); poner_orden(o) }
      @megaEvolution[0][1 - @yop] = r[3]
      if r[4] && @yop == 1
        r[4][0].each { |o| raise Datos::Malo, "ajeno" unless o[0] % 2 == 1; poner_orden(o) }
        r[4][1].each_with_index { |x, k| @megaEvolution[1][k] = x }
        @items = r[4][2].map { |l| l.map { |x| x.to_sym } }
      end
    end

    # ---------------------------------------------- quién sale cuando hay que cambiar en mitad del combate
    def pbSwitchInBetween(i, lax = false, cancel = false)
      if pbOwnedByPlayer?(i)
        r = pbPartyScreen(i, lax, cancel); decirle("C", r); r
      elsif opposes?(i)
        return aparte { @battleAI.pbDefaultChooseNewEnemy(i) } if @solo
        if @yop == 0 then r = aparte { @battleAI.pbDefaultChooseNewEnemy(i) }; decirle("R", r); r
        else r = oirle("R"); r == :ido ? aparte { @battleAI.pbDefaultChooseNewEnemy(i) } : r end
      else
        r = oirle("C"); r == :ido ? aparte { @battleAI.pbDefaultChooseNewEnemy(i) } : r
      end
    end

    # ---------------------------------------------- experiencia: cada uno la de los suyos, y luego se cuentan cómo han quedado
    def eachInTeam(lado, quien, &c); super(lado, @reparto && lado == 0 && quien == 0 ? @yop : quien, &c); end
    def pbIsOwner?(i, k); @reparto && i == 0 ? pbGetOwnerIndexFromPartyIndex(0, k) == @yop : super; end
    def pbFindBattler(k, i = 0); super(k + (@corre || 0), i); end
    def pbGainExp_evo_en_combate; super; @corre = @party1starts[@yop]; end      # después de esto Añil cuenta desde el equipo propio
    def pbGainExp
      nuevos = @battlers.select { |b| b && b.opposes? && (b.fainted? || b.captured) && !@yavistos[b.pokemonIndex] }
      return if nuevos.empty? || @decision == 2
      nuevos.each { |b| @yavistos[b.pokemonIndex] = true }
      ini = @party1starts[@yop]; mios = $player.party
      antes = mios.map { |p| [p.exp, p.species] }
      begin
        @reparto = true
        aparte { super }
      ensure
        @reparto = false; @corre = nil
      end
      nuevos.each { |b| b.participants = [] }
      return if @solo
      decirle("E", mios.each_index.select { |k| antes[k] != [mios[k].exp, mios[k].species] || mios[k].ev.values.sum > 0 }.map { |k| [k, Datos.de(mios[k])] })
      r = oirle("E"); return if r == :ido
      otro = @party1starts[1 - @yop]
      r.each { |k, d| actualizar(otro + Datos.entero(k, 0, 5), Datos.pokemon(d)) }
      # el orden de velocidad se rehace con todo ya igual en los dos lados
      @priority.each { |e| e[1] = e[0].pbSpeed if e }
    end
    def actualizar(k, nuevo)
      p = @party1[k]; vida = p.totalhp - p.hp; caido = p.hp <= 0; estado = [p.status, p.statusCount]; especie = p.species
      nuevo.instance_variables.each { |v| p.instance_variable_set(v, nuevo.instance_variable_get(v)) unless [:@hp, :@item, :@owner, :@form, :@forced_form].include?(v) }
      p.calc_stats; p.hp = caido ? 0 : [p.totalhp - vida, 1].max; p.status, p.statusCount = estado
      b = (0...@battlers.length).step(2).map { |i| @battlers[i] }.find { |x| x && x.pokemonIndex == k }
      return unless b && !b.fainted?
      if especie != p.species then @scene.pbChangePokemon(b, p); b.name = p.name end
      p.moves.each_with_index { |m, j| b.moves[j] = Battle::Move.from_pokemon_move(self, m) if !b.moves[j] || b.moves[j].id != m.id }
      b.pbUpdate(especie != p.species); @scene.pbRefreshOne(b.index)
    end

    # ---------------------------------------------- textos desde el lado de quien se une
    def pbStartBattleSendOut(s); @saliendo = true; super; ensure; @saliendo = false; end
    def pbDisplayBrief(m, &c)
      if @saliendo && @yop == 1 && m.include?("¡Adelante,") && @battlers[0] && @battlers[2]
        m = "¡#{@player[0].name} saca a #{@battlers[0].name}!\n¡Adelante, #{@battlers[2].name}!"
      end
      super(m, &c)
    end
  end

  # Los pocos sitios donde el juego tira sus propios dados en mitad de un ataque: aquí, los comunes
  module DadosComunes
    def rand(*a)
      b = @battle; return super unless b.is_a?(Juntos::Equipo) && b.z_rng && a[0].is_a?(Integer)
      b.z_rng.rand(a[0])
    end
  end
  module GolpesComunes
    def pbNumHits(u, t)
      return super unless @battle.is_a?(Juntos::Equipo) && @battle.z_rng && u.hasActiveItem?(:LOADEDDICE)
      Kernel.srand(@battle.z_rng.rand(1 << 29)); super
    end
  end

  module EntradaComun
    def triggerOnSwitchIn(a, b, c, *r); c.is_a?(Juntos::Equipo) ? c.de_todos { super } : super; end
  end
  module JuicioComun
    def pbGetJudgmentType(*a); @battle.is_a?(Juntos::Equipo) ? @battle.de_todos { super } : super; end
  end
  class << self
    def juega_en_equipo?; !ajustes["solo"]; end
    def combate_especial?; COMBATES_SOLO.any? { |n| $game_switches[n] }; end
    def enganchar_equipo
      Battle::Move.prepend(DadosComunes); Battle::Battler.prepend(DadosComunes)
      Battle::Battler.prepend(JuicioComun); Battle::AbilityEffects.singleton_class.prepend(EntradaComun)
      ObjectSpace.each_object(Class) { |c| c.prepend(GolpesComunes) if c < Battle::Move && c.instance_methods(false).include?(:pbNumHits) }
      Battle::Battler.class_eval do
        alias_method :juntos_obedece, :pbObedienceCheck?
        def pbObedienceCheck?(*a); @battle.is_a?(Juntos::Equipo) ? true : juntos_obedece(*a); end   # depende de las medallas de cada uno
      end
      m = class << BattleCreationHelperMethods; self; end
      m.class_eval do
        alias_method :juntos_preparar, :prepare_battle
        def prepare_battle(b); juntos_preparar(b); Juntos.pedir_ayuda(b); end
      end
      Battle.class_eval do
        attr_accessor :juntos
        alias_method :juntos_empezar, :pbStartBattle
        def pbStartBattle(*a); @juntos ? Juntos.en_equipo(self) : juntos_empezar(*a); end
      end
      Object.class_eval do
        alias_method :juntos_animacion, :pbBattleAnimation
        def pbBattleAnimation(*a, &c); Juntos.en_combate { juntos_animacion(*a, &c) }; end
      end
    end
    def pedir_ayuda(b)
      return unless b.instance_of?(Battle) && b.opponent && b.opponent.length <= 2 && b.player.length == 1 && b.internalBattle && en_sala? && juega_en_equipo? && !combate_especial?
      return if b.midbattleScript                          # combates con guion propio (jefes): a solas
      amigos = de_mi_equipo.select { |n| libre?(n) && @gente[n].equipo }
      return if amigos.empty?
      viejo = @metido; @metido = true
      id, r, si = preguntar(amigos, "equipo", b.opponent.map { |t| t.full_name }.join(" y "), "Avisando a tu equipo... (X: empezar sin ayuda)", 20, true)
      if si.empty?
        no = r.keys[0]
        letrero_corto(no ? "#{nombre_de(no)} prefiere no unirse a este combate." : "Nadie ha contestado a tiempo: luchas sin ayuda.")
      else b.juntos = [id, si[0], r[si[0]][1]]
      end
    rescue StandardError => e
      aviso(e); b.juntos = nil
    ensure
      @metido = viejo
    end
    def en_equipo(b)                                       # quien ha empezado el combate
      id, q, suyo = b.juntos; b.juntos = nil
      begin
        como = {"clima" => b.field.defaultWeather.to_s, "campo" => b.field.defaultTerrain.to_s}
        Equipo::COPIAR.each { |c| como[c] = Equipo.poner(b.instance_variable_get("@" + c)) }
        foto = {"duenos" => [@yo, q], "semilla" => rand(0x3FFFFFFF), "pvp" => false,
                "equipos" => [$player.party.map { |p| Datos.de(p) }, suyo[0]], "gente" => [Datos.entrenador($player), suyo[1]],
                "rivales" => b.opponent.map { |t| t.party.map { |p| Datos.de(p) } }, "contra" => b.opponent.map { |t| Datos.entrenador(t) },
                "dicen" => b.opponent.map { |t| [t.lose_text.to_s, t.win_text.to_s] }, "objetos" => b.opponent.each_index.map { |i| ((b.items || [])[i] || []).map { |x| x.to_s } }, "como" => como}
        c = Equipo.new(b.scene, foto, 0, Correo.new(id), b.pbParty(1), b.opponent)
      rescue StandardError => e
        aviso(e); mandar(q, "K", [id]); return b.juntos_empezar
      end
      mandar(q, "B", [id, "FOTO", foto])
      d = c.juntos_empezar
      @ultimo = [d, c.fin, c.turnCount]
      levantar if d == 1
      b.decision = d
      d
    end
    def ayudar(foto, id)                                   # quien se une
      d = 0; b = nil
      EventHandlers.trigger(:on_start_battle)
      contra = foto["contra"].each_with_index.map do |x, i|
        t = Datos.hacer_entrenador(x); t.party = foto["rivales"][i].map { |p| Datos.pokemon(p) }
        t.lose_text = Datos.texto(foto["dicen"][i][0], 300); t.win_text = Datos.texto(foto["dicen"][i][1], 300); t
      end
      pant = BattleCreationHelperMethods.create_battle_scene
      b = Equipo.new(pant, foto, 1, Correo.new(id), contra.map { |t| t.party }.flatten, contra)
      $game_temp.clear_battle_rules
      pbBattleAnimation(pbGetTrainerBattleBGM(contra), 3, contra) do
        pbSceneStandby { d = b.juntos_empezar }
        levantar if d == 1
        BattleCreationHelperMethods.after_battle(d, false)
      end
      Input.update
      @ultimo = [d, b.fin, b.turnCount]
    end
    # Se ha ganado, pero con todos los propios debilitados: el compañero ha acabado el trabajo
    def levantar
      return if $player.able_pokemon_count > 0
      $player.party.each { |p| p.heal unless Datos.caido?(p) }
      decir("Tu compañero ha terminado el combate por los dos. Tus Pokémon se han recuperado.") if $player.able_pokemon_count > 0
    end
  end
end
