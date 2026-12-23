# encoding: utf-8
# Pokémon Añil: Essentials 21 con Ruby 3. Aquí está lo que cambia respecto a los otros juegos: nombres de funciones, red, menú,
# aspecto, intercambios y retos. Nunca se usa el servidor propio de Añil: todo va por nuestra sala.
alias $Trainer $player
alias $MapFactory $map_factory
alias $PokemonBag $bag

module Kernel                                             # los juegos viejos escriben Kernel.pbMessage; aquí es pbMessage a secas
  PRINCIPAL = TOPLEVEL_BINDING.receiver
  def self.method_missing(n, *a, &b)
    return super unless n.to_s.start_with?("pb") && PRINCIPAL.respond_to?(n, true)
    PRINCIPAL.send(n, *a, &b)
  end
  def self.respond_to_missing?(n, p = false); n.to_s.start_with?("pb") || super; end
end

class Trainer                                             # nombres de antes
  def pokemonCount; pokemon_count; end
  def ablePokemonCount; able_pokemon_count; end
end
class Pokemon
  def isEgg?; egg?; end
end

module Juntos
  remove_const(:Red)
  class Red                                               # Ruby 3 ya sabe hablar por la red sin ayuda
    def initialize(puerto)
      require "socket"
      @s = UDPSocket.new; @s.bind("127.0.0.1", 0); @s.connect("127.0.0.1", puerto)
      @s.setsockopt(Socket::SOL_SOCKET, Socket::SO_RCVBUF, 1 << 20) rescue nil
    end
    def enviar(t); @s.send(t.b, 0); rescue SystemCallError; nil; end      # el puente aún no ha abierto
    def leer
      m = @s.recv_nonblock(65536, :exception => false)
      m.is_a?(String) ? m.force_encoding("UTF-8") : nil
    rescue SystemCallError
      nil
    end
  end

  # ------------------------------------------------------ Pokémon: se usa el empaquetado que trae Añil, campo a campo
  module Datos
    def self.de(pk)
      w = RecordWriter.new; CableClub.write_pkmn(w, pk)
      w.instance_variable_get(:@fields).map { |x| x.to_s } +          # y lo que Añil no manda: vida, estado y PP
        ["VIDA", pk.hp.to_s, pk.status.to_s, pk.statusCount.to_s, caido?(pk) ? "1" : "0", pk.moves.map { |m| m.pp }.join(" ")]
    end
    def self.caido?(p); p.respond_to?(:perma_faint) && p.perma_faint; end
    def self.registro(l)
      raise Malo, "registro" unless l.is_a?(Array) && l.length < 4000 && l.all? { |x| x.is_a?(String) }
      r = RecordParser.new(""); r.instance_variable_set(:@fields, l.reverse); r
    end
    def self.pokemon(l, combate = false)
      raise Malo, "no es un Pokémon" unless l.is_a?(Array) && l[0].is_a?(String) && GameData::Species.exists?(l[0].to_sym)
      v = l.rindex("VIDA"); raise Malo, "vida" unless v && v == l.length - 6
      vida = l[v + 1, 5]
      pk = CableClub.parse_pkmn(registro(l[0, v]))
      raise Malo, "nivel" unless pk.level.between?(1, GameData::GrowthRate.max_level)
      GameData::Stat.each_main { |s| entero(pk.iv[s.id], 0, 31); entero(pk.ev[s.id], 0, 255) }
      raise Malo, "EV" if pk.ev.values.sum > 510
      raise Malo, "movimientos" unless pk.moves.length.between?(0, 4)
      pk.name = texto(pk.name.to_s, 24); pk.owner.name = texto(pk.owner.name.to_s, 24)
      pk.calc_stats
      raise Malo, "estado" unless vida[1] == "NONE" || GameData::Status.exists?(vida[1].to_sym)
      pp = vida[4].split(" ").map { |x| x.to_i }
      pk.moves.each_with_index { |m, i| m.pp = [[pp[i] || m.total_pp, 0].max, m.total_pp].min }
      pk.instance_variable_set(:@perma_faint, vida[3] == "1") if pk.respond_to?(:perma_faint)
      pk.instance_variable_set(:@hp, [[vida[0].to_i, 0].max, pk.totalhp].min)          # sin pasar por el Nuzlocke de quien recibe
      pk.status = vida[1].to_sym if pk.hp > 0; pk.statusCount = vida[2].to_i if pk.hp > 0
      pk
    ensure
      RandomizedChallenge.resume_random_species if defined?(RandomizedChallenge) && RandomizedChallenge.enabled? && RandomizedChallenge.wild_paused?
    end
    def self.entrenador(t); [t.name.to_s, t.trainer_type.to_s, t.id, t.respond_to?(:outfit) ? t.outfit.to_i : 0]; end
    def self.hacer_entrenador(l)
      raise Malo, "entrenador" unless l.is_a?(Array) && l[1].is_a?(String) && GameData::TrainerType.exists?(l[1].to_sym)
      t = NPCTrainer.new(texto(l[0], 24), l[1].to_sym); t.id = entero(l[2], 0, 0xFFFFFFFF); t
    end
  end

  # ------------------------------------------------------ lo que Añil espera de una conexión, por nuestra sala
  class Conexion
    def initialize(id, quien); @id = id; @q = quien; @voy = 0; @leo = 1; end
    def can_send?; true; end
    def send
      w = RecordWriter.new; yield w
      Juntos.mandar(@q, "B", [@id, "L#{@voy += 1}", w.instance_variable_get(:@fields).map { |x| x.to_s }])
    end
    def update
      x = Juntos.carta(@id, "L#{@leo}", @q)
      if x then @leo += 1; yield Datos.registro(x); return end
      raise Connection::Disconnected.new("sin conexión") if Juntos.carta(@id, "ADIOS", @q) || !Juntos.aguanta?(@q)
    end
    def discard(n); end
    def dispose; end
  end

  class << self
    def crear_combate                                       # las sombras y las huellas de Añil preguntan esto a cada personaje
      Companero.class_eval do
        def name; ""; end
        def id; 0; end
      end
    end
    def enganchar_combates
      load CARPETA + "anil_equipo.rb"                      # la clase de combate del juego ya existe ahora, no antes
      enganchar_equipo
      @retiradas = {}
      m = class << self; self; end
      m.class_eval do
        alias_method :carta_vieja, :carta_nueva
        def carta_nueva(de, tipo, d); @retiradas[d[0]] = true if tipo == "K"; carta_vieja(de, tipo, d); end
      end
    end
    def enganchar_reglas; end
    def reglas_de_sala; 0; end
    def proponer_reglas(c); end
    def menu_reglas; decir("Añil ya trae su Nuzlocke y su modo aleatorio. Se eligen al empezar la partida."); end

    # -------------------------------------------------- menú de pausa: una línea más. Se juntan un poco para que quepan todas
    def enganchar_menu
      t = nil
      load_data("Data/PluginScripts.rxdata").each { |pl| pl[2].each { |f| x = Zlib::Inflate.inflate(f[1]).force_encoding("UTF-8").gsub("\r", ""); t = x if x =~ /^class DP_PauseMenu\b/ && x.include?("# BOTÓN DE OPCIONES") } }
      raise "no encuentro el menú" unless t
      t = t[/^class DP_PauseMenu.*?^end[ \t]*$/m]
      %w[initialize main].each do |n|
        m = t[/^  def #{n}\b.*?^  end[ \t]*$/m]
        m = m.gsub(/\b48 \*/, "42 *").sub("    # BOTÓN DE OPCIONES\n", "    @options << [\"Amigos\", \"playercardA\", \"playercardB\", proc { @done = true; Juntos.pedir_menu }]\n    # BOTÓN DE OPCIONES\n")
        m = m.sub("bgMid].zoom_y = 42", "bgMid].zoom_y = 42")
        DP_PauseMenu.class_eval(m)
      end
      Scene_Map.class_eval do
        alias_method :juntos_update_viejo, :update
        def update(*a); r = juntos_update_viejo(*a); Juntos.en_el_mapa; r; end
      end
    end

    # -------------------------------------------------- aspecto
    def aspecto; x = ajustes["aspecto"]; x && ASPECTOS.any? { |n, d| d == x } ? x : nil; end
    def poner_aspecto(d)
      ajustes["aspecto"] = d; guardar_ajustes
      $game_player.charsetData = nil; pbUpdateVehicle
    end
    def enganchar_aspecto
      Game_Player.class_eval do
        alias_method :juntos_moverse, :set_movement_type
        def set_movement_type(t); r = juntos_moverse(t); juntos_vestir(t.to_s); r; end
        alias_method :juntos_refrescar, :refresh_charset
        def refresh_charset; r = juntos_refrescar; juntos_vestir($PokemonGlobal.surfing || $PokemonGlobal.diving ? "surf" : $PokemonGlobal.bicycle ? "cycl" : ""); r; end
        def juntos_vestir(t)
          return unless Juntos.aspecto && $player
          @character_name = t =~ /surf|div|waterfall/ ? Juntos::SURF : t =~ /^cycl/ ? Juntos::BICI : Juntos.aspecto
        end
      end
      if $game_player then $game_player.charsetData = nil; pbUpdateVehicle end
    end
    def menu_aspecto
      n = elegir("¿Con qué aspecto quieres que te vean?", ASPECTOS.map { |x, d| x } + ["Dejarlo"])
      poner_aspecto(ASPECTOS[n][1]) if n < ASPECTOS.length
    end

    # -------------------------------------------------- intercambio
    def se_puede_dar?(p); p && !p.egg? && !p.mail && !p.fused && !p.shadowPokemon? && !Datos.caido?(p); end
    def describir(p, nom)
      return "#{nom} no te da nada." unless p
      "#{nom} te da a #{p.name} (#{p.speciesName}#{p.shiny? ? ', variocolor' : ''}), nivel #{p.level}#{p.item ? ', con ' + p.item.name : ''}. Tiene #{p.ability ? p.ability.name : 'su habilidad de siempre'}."
    end
    def hacer_cambio(mio, suyo, nom)
      i = mio && $player.party.index { |x| x.equal?(mio) }
      if suyo
        suyo.obtain_method = 2; suyo.record_first_moves
        $player.pokedex.register(suyo); $player.pokedex.set_owned(suyo.species)
      end
      if mio && suyo
        pbFadeOutInWithMusic do
          e = PokemonTrade_Scene.new
          e.pbStartScreen(mio, suyo, $player.name, nom); e.pbTrade; e.pbEndScreen
        end
        $player.party[i] = suyo
      elsif mio then $player.party.delete_at(i); decir("Has enviado a #{mio.name}.")
      elsif $player.party.length < 6 then $player.party << suyo; decir("¡Has recibido a #{suyo.name}!")
      else decir($PokemonStorage.pbStoreCaught(suyo) >= 0 ? "Tu equipo está completo: #{suyo.name} va al PC." : "No te queda sitio en el PC.")
      end
      decir(Game.save ? "Intercambio hecho y partida guardada." : "Intercambio hecho, pero no se ha podido guardar: guarda tú.")
    end

    # -------------------------------------------------- retos: el combate en línea de Añil, con copias de los Pokémon
    def equipo_curado; $player.party.reject { |p| p.egg? || Datos.caido?(p) }.map { |p| Datos.de(p) }; end
    def pbGetEnvironment; 0; end
    def pelear(foto, id)
      k = foto["duenos"].index(@yo); r = 0; fin = nil
      sitio = [$player.party, $player.money]
      begin
        mios = Datos.equipo(foto["equipos"][k], true); suyos = Datos.equipo(foto["equipos"][1 - k], true)
        (mios + suyos).each { |p| p.heal }
        rival = Datos.hacer_entrenador(foto["gente"][1 - k]); rival.party = suyos
        $player.party = mios
        pant = BattleCreationHelperMethods.create_battle_scene
        b = Battle_CableClub.new(Conexion.new(id, foto["duenos"][1 - k]), k, pant, mios, suyos, rival, foto["semilla"])
        b.items = []; b.internalBattle = false
        setBattleRule("single"); setBattleRule("environment", :None); setBattleRule("weather", :None); setBattleRule("terrain", :None)
        BattleCreationHelperMethods.prepare_battle(b)
        $game_temp.clear_battle_rules; b.time = 0
        en_combate do
          pbBattleAnimation(pbGetTrainerBattleBGM([rival]), 1, [rival]) do
            pbSceneStandby do
              begin
                r = b.pbStartBattle
              rescue Connection::Disconnected
                fin = :ido; pant.pbEndBattle(0)
              end
            end
          end
        end
      ensure
        $player.party, $player.money = sitio
        $game_temp.clear_battle_rules
        mandar(foto["duenos"][1 - k], "B", [id, "ADIOS", 1]) if fin == :ido || $!
        Input.update
      end
      @ultimo = [r, fin, b.turnCount]
      decir(fin == :ido ? "El combate se ha cortado: se ha perdido la conexión." : r == 1 ? "¡Has ganado el combate!" : r == 2 ? "Has perdido el combate. Era amistoso: tu equipo sigue como estaba." : "El combate ha acabado en empate.")
    end
    def en_combate; v = @en_combate; @en_combate = true; yield; ensure @en_combate = v; end
  end
end
module Juntos                                             # el mismo que en combate.rb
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
end


# En esta copia el juego no se actualiza solo: la actualización pisaría el modo juntos. El juego normal se actualiza como siempre
module Graphics
  class << self
    alias_method :juntos_update_anil, :update
    def update(*a)
      r = juntos_update_anil(*a)
      if !@sin_actualizar && defined?(PokeUpdater) && PokeUpdater.respond_to?(:validate_game_version_and_update)
        @sin_actualizar = true
        def (PokeUpdater).check_for_updates(*a); end
        def (PokeUpdater).validate_game_version_and_update(*a)
          pbMessage("Esta es tu copia para jugar con amigos. Actualiza tu Pokémon Añil normal, cambia el nombre a esta carpeta y vuelve a pasar el instalador. Tu partida se conserva.")
        end
      end
      r
    end
  end
end
