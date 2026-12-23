# encoding: utf-8
# Intercambios, retos entre jugadores y combates en equipo
module Juntos
  class << self
    # -------------------------------------------------- intercambio
    def elegir_companero(gente, titulo)
      return (decir("No hay nadie libre para eso ahora mismo."); nil) if gente.empty?
      n = elegir(titulo, gente.map { |x| nombre_de(x) } + ["Dejarlo"])
      n < gente.length ? gente[n] : nil
    end
    def menu_cambio
      q = elegir_companero(companeros.select { |n| libre?(n) }, "¿Con quién quieres intercambiar?")
      return false unless q
      id, r, si = preguntar([q], "cambio", nil, "Esperando a #{nombre_de(q)}...", 30)
      if si.empty? then decir(r[q] ? "#{nombre_de(q)} prefiere no intercambiar ahora." : "#{nombre_de(q)} no ha contestado."); return true end
      cambiar(q, id)
      true
    end
    def esperar_carta(q, id, clave, texto, se_puede_dejar = true)      # nil: se ha ido o se ha dejado
      letrero(texto); t0 = Time.now.to_f
      loop do
        x = carta(id, clave, q)
        return x unless x.nil?
        return nil if !sigue?(q) || carta(id, "DEJO", q)
        if se_puede_dejar && Time.now.to_f - t0 > 1 && Input.trigger?(Input::B)
          mandar(q, "B", [id, "DEJO", 1]); return nil
        end
        tic
      end
    ensure
      letrero(nil)
    end
    # Un Pokémon con carta, fusionado u oscuro lleva dentro cosas que no se mandan
    def se_puede_dar?(p); p && !p.isEgg? && !p.mail && !p.fused && !(p.isShadow? rescue false) && !p.instance_variable_get("@juntos_caido"); end
    def cambiar(q, id)
      nom = nombre_de(q); mio = nil
      case elegir("Intercambio con #{nom}. ¿Qué le das?", ["Elegir un Pokémon", "Nada", "Dejarlo"])
      when 0
        v = [$game_variables[1], $game_variables[2]]
        pbChoosePokemon(1, 2, proc { |p| Juntos.se_puede_dar?(p) })
        i = $game_variables[1]; $game_variables[1], $game_variables[2] = v
        mio = $Trainer.party[i] if i.is_a?(Integer) && i >= 0
        if !mio then mandar(q, "B", [id, "DEJO", 1]); return decir("Intercambio cancelado.") end
      when 1 then mio = nil
      else mandar(q, "B", [id, "DEJO", 1]); return decir("Intercambio cancelado.")
      end
      mandar(q, "B", [id, "DOY", [mio ? Datos.de(mio) : 0]])
      r = esperar_carta(q, id, "DOY", "#{nom} está eligiendo...")
      return decir("Intercambio cancelado.") unless r
      begin
        suyo = r[0] == 0 ? nil : Datos.pokemon(r[0])
      rescue StandardError => e
        aviso(e); mandar(q, "B", [id, "DEJO", 1]); return decir("El Pokémon de #{nom} no vale en este juego.")
      end
      vale = mio || suyo
      vale = false if mio && !suyo && $Trainer.party.select { |p| !p.isEgg? && p.hp > 0 && !p.equal?(mio) }.empty?
      if !vale
        mandar(q, "B", [id, "DEJO", 1])
        return decir(mio ? "No puedes quedarte sin ningún Pokémon que pueda luchar." : "Nadie da nada: no hay intercambio.")
      end
      decir(describir(suyo, nom))
      if !si?((mio ? "Tú le das a #{mio.name}. " : "Tú no le das nada. ") + "¿Aceptas? Después se guardará la partida.")
        mandar(q, "B", [id, "DEJO", 1]); return decir("Intercambio cancelado.")
      end
      mandar(q, "B", [id, "VALE", 1])
      return decir("#{nom} no ha aceptado. No se ha cambiado nada.") unless esperar_carta(q, id, "VALE", "Esperando a que #{nom} acepte...", false)
      hacer_cambio(mio, suyo, nom)
    end
    def describir(suyo, nom)
      suyo ? "#{nom} te da a #{suyo.name} (#{PBSpecies.getName(suyo.species)}#{suyo.isShiny? ? ', variocolor' : ''}), nivel #{suyo.level}#{suyo.item > 0 ? ', con ' + PBItems.getName(suyo.item) : ''}. Aquí tendrá #{PBAbilities.getName(suyo.ability)}." : "#{nom} no te da nada a cambio."
    end
    def hacer_cambio(mio, suyo, nom)
      i = mio && (0...$Trainer.party.length).find { |k| $Trainer.party[k].equal?(mio) }
      if suyo
        suyo.obtainMode = 2; suyo.pbRecordFirstMoves
        $Trainer.seen[suyo.species] = true; $Trainer.owned[suyo.species] = true; pbSeenForm(suyo)
      end
      if mio && suyo then $Trainer.party[i] = suyo
      elsif mio then $Trainer.party.delete_at(i)
      elsif $Trainer.party.length < 6 then $Trainer.party << suyo
      else
        c = $PokemonStorage.pbStoreCaught(suyo)
        decir(c >= 0 ? "Tu equipo está completo: #{suyo.name} va al PC." : "No te queda sitio en el PC.")
      end
      if mio && suyo
        pbFadeOutInWithMusic(99999) do
          e = PokemonTradeScene.new
          e.pbStartScreen(mio, suyo, $Trainer.name, nom); e.pbTrade; e.pbEndScreen
        end
      else decir(suyo ? "¡Has recibido a #{suyo.name}!" : "Has enviado a #{mio.name}.")
      end
      decir(pbSave ? "Intercambio hecho y partida guardada." : "Intercambio hecho, pero no se ha podido guardar: guarda tú.")
    end

    # -------------------------------------------------- retos
    def equipo_curado; $Trainer.party.select { |p| !p.isEgg? }.map { |p| h = Datos.de(p); h["hp"] = 9999; h["status"] = h["statusCount"] = 0; h["mov"].each { |m| m[1] = 99 }; h }; end
    def menu_reto
      return (decir("No llevas ningún Pokémon."); false) if equipo_curado.empty?
      aliados = de_mi_equipo.select { |n| libre?(n) }; contra = rivales.select { |n| libre?(n) }
      parejas = (0...4).map { |e| contra.select { |n| equipo_de(n) == e } }.select { |l| l.length >= 2 }
      modo = 0
      if !aliados.empty? && !parejas.empty?
        modo = elegir("¿Qué tipo de combate?", ["Uno contra uno", "Dos contra dos", "Dejarlo"])
        return false if modo > 1
      end
      if modo == 0
        q = elegir_companero(companeros.select { |n| libre?(n) }, "¿A quién retas?")
        return false unless q
        puestos = [@yo, q, nil, nil]
      else
        a = aliados.length == 1 ? aliados[0] : elegir_companero(aliados, "¿Quién lucha contigo?")
        return false unless a
        l = parejas.length == 1 ? parejas[0] : (n = elegir("¿Contra qué equipo?", parejas.map { |x| "Equipo " + COLORES[equipo_de(x[0])] } + ["Dejarlo"]); parejas[n])
        return false unless l
        puestos = [@yo, l[0], a, l[1]]
      end
      gente = puestos.compact - [@yo]
      id, r, si = preguntar(gente, "reto", gente.length + 1, "Esperando respuesta...", 30)
      if si.length < gente.length
        no = gente.find { |n| r[n] && !r[n][0] } || gente.find { |n| !r[n] }
        gente.each { |n| mandar(n, "K", [id]) }
        decir(r[no] ? "#{nombre_de(no)} prefiere no luchar ahora." : "#{nombre_de(no)} no ha contestado.")
        return true
      end
      eq = puestos.map { |n| n && (n == @yo ? equipo_curado : r[n][1][0]) }; ge = puestos.map { |n| n && (n == @yo ? Datos.entrenador($Trainer) : r[n][1][1]) }
      foto = {"duenos" => puestos, "semilla" => rand(0x3FFFFFFF), "pvp" => true, "doble" => gente.length == 3, "equipos" => eq, "gente" => ge,
              "tiempo" => [0, 0], "sitio" => pbGetEnvironment, "dicen" => ["", "", "", ""], "objetos" => []}
      gente.each { |n| mandar(n, "B", [id, "FOTO", foto]) }
      pelear(foto, id)
      true
    end
    # Quien ha dicho que sí espera a que quien monta el combate mande cómo es
    def esperar_foto(q, id)
      f = esperar_foto_de(q, id)
      return decir("Al final no hay combate.") unless f
      f["pvp"] ? pelear(f, id) : ayudar(f, id)
    end
    def esperar_foto_de(q, id)
      letrero("Preparando el combate..."); t0 = Time.now.to_f
      loop do
        x = carta(id, "FOTO", q)
        return x if x
        return nil if !sigue?(q) || @retiradas.delete(id) || Time.now.to_f - t0 > 60
        tic
      end
    ensure
      letrero(nil)
    end
    def con_animacion(foto, k)
      en = [0, 1, 2, 3].select { |x| foto["duenos"][x] && x % 2 != k % 2 }.map { |x| Datos.hacer_entrenador(foto["gente"][x]) }
      en = foto["contra"].map { |x| Datos.hacer_entrenador(x) } unless foto["pvp"]
      bgm = pbGetTrainerBattleBGM(en.length == 1 ? en[0] : en)
      pbBattleAnimation(bgm, en[0].trainertype, en[0].name) { yield }
      Input.update
    end
    def pelear(foto, id)
      k = foto["duenos"].index(@yo); b = nil; d = 0
      equipo, dinero = $Trainer.party, $Trainer.money
      begin
        mios = Datos.equipo(foto["equipos"][k], true)
        $Trainer.party = mios                              # el juego toca los objetos del equipo al acabar: que toque estas copias
        b = Combate.new(pbNewBattleScene, foto, k, mios, Correo.new(id))
        con_animacion(foto, k) { pbSceneStandby { d = b.pbStartBattle(true) } }
      ensure
        $Trainer.party = equipo; $Trainer.money = dinero
      end
      @ultimo = [d, b.fin, b.turncount]
      decir(b.fin == :ido ? "El combate se ha cortado: se ha perdido la conexión con alguien." : b.fin == :distinto ? "El combate se ha parado porque dejó de ser igual para todos. No cuenta." : d == 1 ? "¡Has ganado el combate!" : d == 2 ? "Has perdido el combate. Era amistoso: tu equipo sigue como estaba." : "El combate ha quedado en empate.")
    end

    # -------------------------------------------------- combates en equipo contra entrenadores
    def juega_en_equipo?; !ajustes["solo"]; end
    def combate_especial?; COMBATES_SOLO.any? { |n| $game_switches[n] }; end
    def enganchar_combates
      @retiradas = {}
      Object.class_eval do
        alias juntos_preparar pbPrepareBattle
        alias juntos_animacion pbBattleAnimation
        def pbBattleAnimation(*a, &c); Juntos.en_combate { juntos_animacion(*a, &c) }; end
        def pbPrepareBattle(b); juntos_preparar(b); Juntos.pedir_ayuda(b); end
      end
      PokeBattle_Battle.class_eval do
        attr_accessor :juntos
        alias juntos_empezar pbStartBattle
        def pbStartBattle(*a); @juntos ? Juntos.en_equipo(self, *a) : juntos_empezar(*a); end
      end
      m = class << self; self; end
      m.class_eval do
        alias carta_vieja carta_nueva
        def carta_nueva(de, tipo, d); @retiradas[d[0]] = true if tipo == "K"; carta_vieja(de, tipo, d); end
      end
    end
    def en_combate; v = @en_combate; @en_combate = true; yield; ensure @en_combate = v; end
    def pedir_ayuda(b)
      return unless b.instance_of?(PokeBattle_Battle) && b.opponent && !b.player.is_a?(Array) && en_sala? && juega_en_equipo? && b.internalbattle && !combate_especial?
      amigos = de_mi_equipo.select { |n| libre?(n) && @gente[n].equipo }
      return if amigos.empty?
      rival = (b.opponent.is_a?(Array) ? b.opponent : [b.opponent]).map { |t| t.fullname }.join(" y ")
      viejo = @metido; @metido = true
      id, r, si = preguntar(amigos, "equipo", rival, "Avisando a tu equipo... (X: empezar sin ayuda)", 20, true)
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
    def en_equipo(b, *a)                                   # quien ha empezado el combate
      id, q, suyo = b.juntos; b.juntos = nil
      v = lambda { |x| b.instance_variable_get("@" + x) }
      riv = b.opponent.is_a?(Array) ? b.opponent : [b.opponent]
      begin
        foto = {"duenos" => [@yo, nil, q, nil], "semilla" => rand(0x3FFFFFFF), "pvp" => false, "doble" => true,
                "equipos" => [$Trainer.party.map { |p| Datos.de(p) }, nil, suyo[0], nil], "gente" => [Datos.entrenador($Trainer), nil, suyo[1], nil],
                "rivales" => b.party2.map { |p| p && Datos.de(p) }, "contra" => riv.map { |t| Datos.entrenador(t) }, "lleno2" => !!b.fullparty2,
                "tiempo" => [v["weather"].to_i, v["weatherduration"].to_i], "sitio" => v["environment"].to_i,
                "dicen" => %w[endspeech endspeech2 endspeechwin endspeechwin2].map { |x| v[x].to_s }, "objetos" => v["items"] || []}
        c = Combate.new(b.scene, foto, 0, $Trainer.party, Correo.new(id))
      rescue StandardError => e
        aviso(e); mandar(q, "K", [id]); return b.juntos_empezar(*a)
      end
      mandar(q, "B", [id, "FOTO", foto])
      d = c.pbStartBattle(*a)
      @ultimo = [d, c.fin, c.turncount]
      levantar if d == 1
      d
    end
    def ayudar(foto, id)                                   # quien se une
      d = 0; b = nil
      Events.onStartBattle.trigger(nil, nil)
      con_animacion(foto, 2) do
        b = Combate.new(pbNewBattleScene, foto, 2, $Trainer.party, Correo.new(id))
        pbSceneStandby { d = b.pbStartBattle(false) }
        $Trainer.party.each { |p| (p.makeUnmega rescue nil); (p.makeUnprimal rescue nil) }
        levantar if d == 1
        Events.onEndBattle.trigger(nil, d, false)
      end
      @ultimo = [d, b.fin, b.turncount]
    end
    # Se ha ganado, pero con todos los propios debilitados: el compañero ha acabado el trabajo
    def levantar
      return if $Trainer.ablePokemonCount > 0
      $Trainer.party.each { |p| p.heal }
      decir("Tu compañero ha terminado el combate por los dos. Tus Pokémon se han recuperado.") if $Trainer.ablePokemonCount > 0
    end
  end
end
