# encoding: utf-8
# Combates entre personas y en equipo. Todos los juegos llevan el mismo combate a la vez: misma semilla y mismas órdenes. Por la red
# solo van las órdenes de cada turno, los cambios de Pokémon y, tras ganar experiencia, cómo queda el equipo de cada uno.
# Cada uno se ve a sí mismo en el puesto 0. Los puestos "de todos" son 0 y 2 (quien monta el combate y su compañero) y 1 y 3 (enfrente).
module Juntos
  VER = {0 => [0, 1, 2, 3], 2 => [2, 1, 0, 3], 1 => [1, 0, 3, 2], 3 => [1, 2, 3, 0]}      # mi puesto => dónde veo cada puesto de todos

  # Dónde se dejan y se esperan los mensajes de un combate. Las pruebas ponen otro
  class Correo
    def initialize(id); @id = id; end
    def mandar(a, clave, datos); Juntos.mandar(a, "B", [@id, clave, datos]); end
    def coger(de, clave)
      x = Juntos.carta(@id, clave, de)
      x.nil? && Juntos.carta(@id, "ADIOS", de) ? :ido : x
    end
    def esta?(quien); Juntos.aguanta?(quien); end
    def esperar(escena, texto)
      t0 = Time.now.to_f; puesto = false
      loop do
        r = yield
        return r unless r.nil?
        if !puesto && Time.now.to_f - t0 > 0.7
          puesto = true
          Juntos.letrero(texto + " (Tras 45 segundos, X para no esperar)")
        end
        escena.pbGraphicsUpdate; escena.pbInputUpdate; escena.pbFrameUpdate(nil)
        return :ido if Time.now.to_f - t0 > 45 && Input.trigger?(Input::B)
      end
    ensure
      Juntos.letrero(nil) if puesto
    end
  end

  # (La clase llega hasta la siguiente, no hasta el primer «end» sin sangrar: en Ópalo hay alguno mal colocado.)
  # De los scripts del juego se cogen los métodos que recorren los cuatro puestos, para recorrerlos en el orden de todos
  def self.metodo(nombre)
    r = nil
    fuentes.each { |t| next if t.include?("__clauses__aliased"); t.scan(/^class PokeBattle_Battle[ \t]*\n.*?(?=^class |^module |\z)/m) { |c| m = c[/^  def #{Regexp.escape(nombre)}(?![A-Za-z0-9_?]).*?^  end[ \t]*$/m]; r = m if m } }
    raise "no encuentro #{nombre}" unless r
    r
  end
  def self.fuentes; @fuentes ||= $RGSS_SCRIPTS.map { |x| (x[3] || Zlib::Inflate.inflate(x[2])).gsub("\r", "") }; end

  # Lo mismo con los Pokémon y los ataques: donde el juego recorre los puestos 0, 1, 2 y 3, aquí se recorren en el orden de todos.
  # En los combates normales el orden es el de siempre.
  NORMAL = [0, 1, 2, 3]
  def self.orden(b); b.is_a?(Combate) ? b.ver : NORMAL; end
  # Equipos juntos (dos personas en un lado): primero el del puesto más bajo, lo mire quien lo mire
  def self.orden_equipo(b, i, equipo)
    t = (0...equipo.length).to_a
    return t unless b.is_a?(Combate) && equipo.length > 6 && b.pbSecondPartyBegin(i) == 6
    b.canon[i & 1] > b.canon[(i & 1) + 2] ? t[6..-1] + t[0, 6] : t
  end
  def self.orden_puestos(b); b.is_a?(Combate) ? b.ver.map { |i| b.battlers[i] } : b.battlers; end
  def self.ordenar_ataques
    n = 0
    fuentes.each do |t|
      next unless t =~ /^class PokeBattle_(Battler|Move)/
      t.scan(/^class (PokeBattle_(?:Battler|Move)\w*)[^\n]*\n(.*?)(?=^class |^module |\z)/m) do |clase, cuerpo|
        cuerpo.scan(/^  def [^\n]*\n.*?^  end[ \t]*$/m) do |m|
          next unless m =~ /^[^#\n]*(attacker\.lastTarget = |ownside=@battle\.sides|in 0(\.\.\.4|\.\.3)\b|[^.\w]rand\(7\)|0\.\.\.?party\.length|in @battle\.battlers\b)/
          k = Object.const_get(clase); nombre = m[/def ([\w?!=]+)/, 1]
          viejo = ["__clauses__", "__shadow_"].map { |x| x + nombre }.find { |x| k.method_defined?(x) || k.private_method_defined?(x) }
          # Los bucles que recorren los cuatro ataques de un Pokémon se quedan como están: su orden ya es igual para todos
          m = m.gsub(/for (\w+) in 0(?:\.\.\.4|\.\.3)\b/) do
            todo, i, sigue = $&, $1, $'.split("\n")[1, 5].join("\n")
            sigue.include?("moves[#{i}]") ? todo : "for #{i} in Juntos.orden(@battle)"
          end
          m = m.gsub(/in @battle\.battlers[ \t]*$/, "in Juntos.orden_puestos(@battle)")
          m = m.gsub(/(party=@battle\.pbParty\((\w+(?:\.index)?)\)[^\n]*\n(?:[^\n]*\n)?\s*for \w+ in )0\.\.\.?party\.length(-1)?/) { $1 + "Juntos.orden_equipo(@battle,#{$2},party)" }
          m = m.gsub("=1+rand(7)", "=1+(@battle.is_a?(Juntos::Combate) ? @battle.pbRandom(7) : rand(7))")
          # Cambio de Cancha: el juego copia un lado sobre otro en vez de cambiarlos, y el lado copiado depende de quién mire
          m = m.sub("ownside=@battle.sides[0]; oppside=@battle.sides[1]", "ownside=@battle.sides[0]; oppside=@battle.sides[1]; return Juntos.cambiar_lados(@battle,attacker) if @battle.is_a?(Juntos::Combate)")
          m = m.gsub("attacker.lastTarget = opponent.index", "attacker.lastTarget = opponent.index; attacker.apuntado if attacker.is_a?(Juntos::Luchador)")
          m = m.sub("def " + nombre, "def " + viejo) if viejo
          k.class_eval(m); n += 1
        end
      end
    end
    n
  end

  def self.cambiar_lados(b, quien)
    x, y = b.sides[0].effects, b.sides[1].effects
    %w[Spikes ToxicSpikes StealthRock StickyWeb Reflect LightScreen AuroraVeil Tailwind].select { |n| PBEffects.const_defined?(n) }.each { |n| k = PBEffects.const_get(n); x[k], y[k] = y[k], x[k] }
    b.pbDisplay("¡#{quien.pbThis} intercambió los efectos de cada lado del campo!")
    0
  end

  def self.crear_combate
    ordenar_ataques
    luchador = Class.new(PokeBattle_Battler) do
      def de_todos(c); @battle.battlers[@battle.ver[c]]; end
      def pbOpposing1; de_todos((@battle.canon[@index] & 1) ^ 1); end
      def pbOpposing2; de_todos(((@battle.canon[@index] & 1) ^ 1) + 2); end
      def pbOppositeOpposing; de_todos(@battle.canon[@index] ^ 1); end
      def pbOppositeOpposing2; de_todos((@battle.canon[@index] ^ 1) ^ 2); end
      # Mandato repite sobre el último objetivo. Sin ninguno, el juego usa el puesto 0, que no es el mismo para todos: aquí, uno al azar
      def lastTarget=(x); @apuntado = false; super; end
      def pbInitEffects(*a); @apuntado = false; super; end
      def apuntado; @apuntado = true; end
      def lastTarget; @apuntado ? super : -1; end
      def pbTooHigh?(s); super(s.is_a?(Symbol) ? getConst(PBStats, s) : s); end
      def fainted=(x); end                                   # Ópalo lo apunta en el puesto vacío, pero no existe: ya cuenta como debilitado
      def pbGetLastPokeInTeam(i); @battle.pbGetLastPokeInTeam(i); end      # Ópalo la llama aquí, pero la función es del combate
      def pbObedienceCheck?(c); true; end                    # depende de las medallas de cada uno: aquí obedecen siempre
      def pbAbilitiesOnSwitchIn(*a); @battle.como_dueno { super }; end
    end
    const_set(:Luchador, luchador)

    c = Class.new(PokeBattle_Battle) do
      attr_reader :ver, :canon, :orden, :fin
      # foto: lo que ha montado quien empieza.  yo: mi puesto de todos.  mios: mis Pokémon de verdad (en equipo) o copias (entre personas)
      def initialize(escena, foto, yo, mios, correo)
        @foto = foto; @yo = yo; @correo = correo
        @ver = Juntos::VER[yo]; @canon = []; @ver.each_with_index { |l, k| @canon[l] = k }; @orden = @ver
        @duenos = foto["duenos"].dup                         # puesto de todos => quién lo lleva (nil: la máquina)
        @semilla = foto["semilla"]; @cambio = 0; @ganadas = 0; @manda = yo == 0
        pvp = @pvp = foto["pvp"]
        eq = lambda { |k| k == yo ? mios : Juntos::Datos.equipo(foto["equipos"][k], true) }
        en = lambda { |k| k == yo ? $Trainer : Juntos::Datos.hacer_entrenador(foto["gente"][k]) }
        juntar = lambda { |a, b| r = []; a.each_with_index { |x, i| r[i] = x }; b.each_with_index { |x, i| r[6 + i] = x } if b; r }
        @companero = @canon[2]
        doble = foto["doble"]
        con = doble && @duenos[@companero]
        p1 = juntar.call(eq.call(yo), con && eq.call(@companero)); j1 = con ? [en.call(yo), en.call(@companero)] : en.call(yo)
        if pvp
          a, b = @canon[1], @canon[3]
          p2 = juntar.call(eq.call(a), doble && eq.call(b)); j2 = doble ? [en.call(a), en.call(b)] : en.call(a)
          lleno2 = doble
        else
          p2 = Juntos::Datos.equipo(foto["rivales"], true); lleno2 = foto["lleno2"]
          j2 = foto["contra"].map { |x| Juntos::Datos.hacer_entrenador(x) }; j2 = j2[0] if j2.length == 1
        end
        PokeBattle_Battler.class_eval("@@miniorform=0")
        super(escena, p1, p2, j1, j2)
        for i in 0...4; @battlers[i] = Juntos::Luchador.new(self, i); end
        @fullparty1 = !!con; @fullparty2 = !!lleno2; @doublebattle = !!doble
        @internalbattle = !pvp; @shiftStyle = false
        @battlescene = $PokemonSystem.battlescene == 0 rescue true
        @weather = foto["tiempo"][0]; @weatherduration = foto["tiempo"][1]; @environment = foto["sitio"]
        d = foto["dicen"]
        @endspeech, @endspeech2, @endspeechwin, @endspeechwin2 = d[0], d[1], d[2], d[3]
        @items = foto["objetos"]
      end
      # quien empieza el combate pasa por pbTrainerBattle, que luego pone estas cosas: aquí ya están decididas
      def fullparty1=(x); end
      def fullparty2=(x); end
      def doublebattle=(x); end
      def shiftStyle=(x); end
      def internalbattle=(x); end
      def pbDoubleBattleAllowed?; true; end

      def pbDisplayPaused(m, *a, &c); super unless m.to_s.strip == ""; end      # entre personas no hay frase de despedida

      # Ópalo hace hablar al rival en su último Pokémon, pero solo sabe hacerlo con un entrenador enfrente
      def pbSendOut(i, p)
        return super unless pbIsOpposing?(i) && (@pvp || @opponent.is_a?(Array))
        pbSetSeen(p); @peer.pbOnEnteringBattle(self, p)
        @scene.pbTrainerSendOut(i, p); @scene.pbResetMoveIndex(i)
      end

      # ---------------------------------------------------- azar común
      def pbRandom(x)
        return 0 if x <= 1
        @semilla = (@semilla * 1103515245 + 12345) & 0x7FFFFFFF
        (@semilla >> 8) % x
      end
      def sin_gastar; s = @semilla; yield; ensure @semilla = s; end

      # -1 es "a quien sea": si no queda nadie más, no hay cambio (el juego normal te deja atascado con la Mochila Escape)
      def pbCanSwitch?(i, n, *a); n == -1 && !pbCanChooseNonActive?(i) ? false : super; end

      # Las medallas dan ventaja en el juego normal, pero solo a los Pokémon propios: aquí nadie la tiene
      def pbPlayer; return super if @al_final; @sin_medallas ||= Juntos.sin_medallas(super); end
      def como_dueno; v = @como; @como = true; yield; ensure @como = v; end
      def pbOwnedByPlayer?(i); return true if @como; super; end

      def dueno(i); @duenos[@canon[i]]; end
      def mio?(i); @canon[i] == @yo; end
      def otros; @duenos.values_at(0, 1, 2, 3).compact.reject { |x| x == @duenos[@yo] }; end
      def ini(i); lado = pbIsOpposing?(i) ? @opponent : @player; lado.is_a?(Array) && i >= 2 ? pbSecondPartyBegin(i) : 0; end
      def nombre(i); pbGetOwner(i).name; end
      def avisar(clave, datos); otros.each { |q| @correo.mandar(q, clave, datos) }; end

      # Espera lo que tiene que mandar quien lleva el puesto i. nil: se ha ido
      def esperar(quien, clave, texto)
        r = @correo.esperar(@scene, texto) { x = @correo.coger(quien, clave); x.nil? && !@correo.esta?(quien) ? :ido : x }
        r == :ido ? (se_ha_ido(quien); nil) : r
      end
      def se_ha_ido(quien)
        otros.each { |q| @correo.mandar(q, "ADIOS", 1) }
        if @pvp then @fin = :ido; pbAbort end
        solo
      end
      def solo                                               # el resto del combate, cada uno por su cuenta con la máquina de compañero
        return if @solo
        @solo = true; @manda = true
        for k in 0...4; @duenos[k] = nil if k != @yo; end
        pbDisplayPaused("Se ha perdido la conexión. La máquina seguirá luchando a tu lado.")
      end

      # ---------------------------------------------------- órdenes
      def mando_ajeno(i)
        return unless !dueno(i) && @manda
        begin
          sin_gastar { @scene.pbChooseEnemyCommand(i) }
        rescue StandardError => e                            # la máquina del juego falla con algunos ataques: que use uno cualquiera, para que nadie espere
          Juntos.aviso(e); n = (0...4).select { |k| pbCanChooseMove?(i, k, false) }
          n.empty? ? pbAutoChooseMove(i, false) : pbRegisterMove(i, n[rand(n.length)], false)
          pbRegisterTarget(i, -1)
        end
      end
      def pbRun(i, durante = false)
        return super unless @pvp
        return 0 unless pbDisplayConfirm("¿Quieres rendirte?")
        @rendido = true; @decision = 2
        1
      end
      def pbCommandPhase
        @huella = huella
        ordenes_del_juego
        intercambiar
      end
      def orden_de(i)
        c = @choices[i]; b = c[2]; t = -1
        case c[0]
        when 1 then b = nil; t = c[3] >= 0 ? @canon[c[3]] : -1
        when 2 then return [@canon[i], 2, c[1] - ini(i), nil, -1, false, false]
        when 3
          u = $ItemData[c[1]][ITEMBATTLEUSE]
          b = pbIsOpposing?(i) || !b ? nil : (u == 1 || u == 3) ? b - ini(i) : @canon[b]
        else b = nil
        end
        l = pbIsOpposing?(i) ? 1 : 0; o = pbGetOwnerIndex(i)
        [@canon[i], c[0], c[1], b, t, @megaEvolution[l][o] == i, !!@ultraBurst && @ultraBurst[l][o] == i]
      end
      def poner_orden(o)
        i = @ver[o[0]]; c = @choices[i]
        c[0] = o[1]; c[1] = o[2]; c[2] = nil; c[3] = -1
        case o[1]
        when 1
          raise Juntos::Malo, "ataque" unless o[2].is_a?(Integer) && o[2] >= -1 && o[2] < 4
          c[2] = o[2] >= 0 ? @battlers[i].moves[o[2]] : @struggle; c[3] = o[4] >= 0 ? @ver[o[4]] : -1
        when 2
          c[1] = o[2] + ini(i)
          raise Juntos::Malo, "cambio" unless o[2] >= 0 && pbParty(i)[c[1]]
        when 3
          raise Juntos::Malo, "objeto" unless $ItemData[o[2]]
          u = $ItemData[o[2]][ITEMBATTLEUSE]
          c[2] = o[3] && ((u == 1 || u == 3) ? o[3] + ini(i) : @ver[o[3]])
        end
        l = pbIsOpposing?(i) ? 1 : 0; q = pbGetOwnerIndex(i)
        @megaEvolution[l][q] = i if o[5]
        @ultraBurst[l][q] = i if o[6] && @ultraBurst
      end
      def intercambiar
        return if otros.empty?
        t = "T#{@turncount}"
        mias = (0...4).select { |i| (mio?(i) || (!dueno(i) && @manda)) && (@doublebattle || i < 2) && @elige[i] }
        avisar(t, [@rendido ? 1 : 0, @huella, mias.map { |i| orden_de(i) }])
        otros.each do |q|
          i = @ver[@duenos.values_at(0, 1, 2, 3).index(q)]
          r = esperar(q, t, "Esperando a #{nombre(i)}...")
          return if r.nil?                                   # se ha ido: ya elige la máquina
          if r[0] == 1 then @fin = :rendido; @decision = pbIsOpposing?(i) ? 1 : 2; return end
          if r[1] != @huella
            Juntos.apuntar("combate distinto, turno #{@turncount}: #{r[1].inspect} / #{@huella.inspect}")
            if @pvp then @fin = :distinto; pbAbort end
            solo; return elegir_maquina
          end
          r[2].each { |o| poner_orden(o) }
        end
      end
      def elegir_maquina; for i in 0...4; mando_ajeno(i) if !mio?(i) && @elige[i] && @choices[i][0] == 0; end; end
      alias solo_viejo solo
      def solo; v = @solo; solo_viejo; elegir_maquina if !v && @en_ordenes; end

      # Cómo está el combate, visto igual por todos
      def huella
        r = [@semilla, pbWeather, @weatherduration]
        @ver.each do |l|
          b = @battlers[l]
          next if !@doublebattle && l >= 2
          r << [b.hp, b.totalhp, b.status, b.species.to_i, b.item.to_i, b.ability.to_i, b.stages.inject(0) { |a, x| a * 13 + x.to_i + 6 }, b.moves.map { |m| m ? m.pp : 0 }.inject(0) { |a, x| a * 65 + x }]
        end
        h = 0
        r.flatten.each { |x| h = (h * 31 + x.to_i) & 0x3FFFFFFF }
        h
      end

      # ---------------------------------------------------- cambios de Pokémon
      def pbSwitchInBetween(i, lax, cancelar)
        clave = "C#{@cambio += 1}"
        q = dueno(i)
        if !mio?(i) && (q || !@manda)
          r = esperar(q || @duenos[0], clave, "#{nombre(i)} elige Pokémon...")
          if r
            n = r[0] + ini(i)
            raise Juntos::Malo, "cambio" unless r[0] >= 0 && pbParty(i)[n] && pbParty(i)[n].hp > 0
            return n
          end
        end
        n = mio?(i) ? pbSwitchPlayer(i, lax, cancelar) : sin_gastar { @scene.pbChooseNewEnemy(i, pbParty(i)) rescue (0...pbParty(i).length).find { |k| pbCanSwitchLax?(i, k, false) } }
        avisar(clave, [n - ini(i)])
        n
      end

      # ---------------------------------------------------- experiencia: cada uno la de los suyos, y luego se cuentan cómo quedan
      def pbGainEXP
        toca = @internalbattle && [1, 3].any? { |i| (i < 2 || @doublebattle) && @battlers[i].participants.length > 0 && (@battlers[i].isFainted? || @battlers[i].captured) }
        super
        return if !toca || otros.empty?
        clave = "X#{@ganadas += 1}"
        avisar(clave, @party1[0, @fullparty1 ? 6 : @party1.length].map { |x| x && Juntos::Datos.de(x) })
        otros.each do |q|
          k = @duenos.values_at(0, 1, 2, 3).index(q); i = @ver[k]
          r = esperar(q, clave, "Esperando a #{nombre(i)}...")
          next if r.nil?
          Juntos::Datos.equipo(r, true).each_with_index do |nuevo, n|
            pk = @party1[ini(i) + n]
            next if !pk || !nuevo || pk.exp == nuevo.exp
            b = pbFindPlayerBattler(ini(i) + n)
            transf = b && b.effects[PBEffects::Transform]
            %w[exp ev happiness hp totalhp attack defense speed spatk spdef].each { |v| pk.instance_variable_set("@" + v, nuevo.instance_variable_get("@" + v)) }
            nuevo.moves.each_with_index do |m, j|
              next if pk.moves[j] && pk.moves[j].id == m.id
              pk.moves[j] = m
              b.moves[j] = PokeBattle_Move.pbFromPBMove(self, m) if b && !transf
            end
            b.pbUpdate(false) if b
          end
          @scene.pbRefresh
        end
      end

      def pbEndOfBattle(*a); @al_final = true; super; end
    end
    const_set(:Combate, c)
    texto = metodo("pbCommandPhase").sub("def pbCommandPhase", "def ordenes_del_juego").sub("@scene.pbBeginCommandPhase", "@elige=(0...4).map{|k| pbCanShowCommands?(k) && !@battlers[k].isFainted?}; @scene.pbBeginCommandPhase").gsub("@scene.pbChooseEnemyCommand(i)", "mando_ajeno(i)")
    raise "pbCommandPhase ha cambiado" unless texto.include?("mando_ajeno") && texto.include?("@elige")
    c.class_eval(texto)
    %w[pbPriority pbAttackPhase pbEndOfRoundPhase pbOnActiveAll pbStartBattleCore pbSwitch pbCheckGlobalAbility].each do |n|
      t = metodo(n)
      t = t.gsub(/for (\w+) in 0\.\.\.4/) { "for #{$1} in @orden" }
      t = t.gsub(/for (\w+) in battlers\b/) { "for #{$1} in Juntos.orden_puestos(self)" }      # Premonición sobre dos a la vez
      t = t.sub(/if i==0(\s+minpri=pri)/) { "if i==@orden[0]#{$1}" } if n == "pbPriority"
      if n == "pbStartBattleCore" && !t.include?("sendout2 = nil")                              # un entrenador con un solo Pokémon contra dos personas
        a = t.length
        t = t.sub(/if sendout1<0 \|\| sendout2<0(\s+raise _INTL\("El oponente no tiene dos)/) { "if sendout1<0#{$1}" }
        t = t.sub("@battlers[3].pbInitialize(@party2[sendout2],sendout2,false)\n        pbDisplayBrief(_INTL(\"¡{1} envió\\r\\na {2} y {3}!\",\n           @opponent.fullname,@battlers[1].name,@battlers[3].name))\n        pbSendOut(1,@party2[sendout1])\n        pbSendOut(3,@party2[sendout2])",
          "@battlers[3].pbInitialize(@party2[sendout2],sendout2,false) if sendout2>=0\n        pbDisplayBrief(sendout2>=0 ? _INTL(\"¡{1} envió\\r\\na {2} y {3}!\",@opponent.fullname,@battlers[1].name,@battlers[3].name) : _INTL(\"¡{1} envió\\r\\na {2}!\",@opponent.fullname,@battlers[1].name))\n        pbSendOut(1,@party2[sendout1])\n        pbSendOut(3,@party2[sendout2]) if sendout2>=0")
        raise "pbStartBattleCore ha cambiado" if t.length == a || !t.include?("if sendout2>=0")
      end
      c.class_eval(t)
    end
    # Octopresa y Mandíbula Cepo guardan el puesto de quien sujeta, pero el juego lo compara con su número en el equipo, que cambia según quién mire
    %w[pbCanSwitch? pbCanRun?].each do |n|
      t = metodo(n); v = t.gsub(/i\.pokemonIndex==(thispkmn\.effects\[PBEffects::(?:Octolock|JawLock)User\])/) { "i.index==#{$1}" }
      v = v.sub(/\A.*\n/) { $& + "return false if pkmnidxTo==-1 && !pbCanChooseNonActive?(idxPokemon)\n" } if n == "pbCanSwitch?" && v != t      # lo mismo que arriba, que aquí queda tapado
      c.class_eval(v) if v != t
    end
    c.class_eval do
      alias ordenes_viejas pbCommandPhase
      def pbCommandPhase; @en_ordenes = true; ordenes_viejas; ensure @en_ordenes = false; end
    end
  end

  # El mismo entrenador, pero sin medallas
  def self.sin_medallas(t)
    t = t.dup
    def t.numbadges; 0; end
    t
  end
end
