# encoding: utf-8
# Jugar juntos en juegos de Pokémon Essentials que arrancan con mkxp-z (se carga con "preloadScript" en mkxp.json).
# No cambia ningún archivo del juego. Sin entrar en una sala, el juego es el de siempre.
module Juntos
  CARPETA = "../juntos/" unless const_defined?(:CARPETA)
  ANIL = $juntos_juego == "anil"                          # Añil usa un Essentials mucho más nuevo: lo suyo está en anil.rb
  (["juego_" + ($juntos_juego || "murcia"), "datos", "red"] + (ANIL ? ["cambio"] : ["combate", "cambio", "reglas", "aspecto"])).each { |f| load CARPETA + f + ".rb" }

  class << self
    # Se engancha cuando ya están cargados los scripts del juego
    def enganchar
      return if @enganchado
      @enganchado = true
      crear_companero; crear_combate; enganchar_combates; enganchar_reglas; enganchar_aspecto; enganchar_menu
      Spriteset_Map.class_eval do
        alias_method :juntos_update_viejo, :update
        alias_method :juntos_dispose_viejo, :dispose
        def update(*a)
          r = juntos_update_viejo(*a)
          juntos_dibujar
          r
        end
        def dispose(*a)
          (@juntos || {}).each_value { |s| s.each { |x| x.dispose } }
          @juntos = nil
          juntos_dispose_viejo(*a)
        end
        def juntos_dibujar
          @juntos ||= {}
          hay = {}
          Juntos.gente.each { |id, g| hay[id] = g if g.mapa == @map.map_id && g.dibujo? }
          @juntos.keys.each { |id| @juntos.delete(id).each { |x| x.dispose } unless hay[id] && @juntos[id][0].character.equal?(hay[id]) }
          hay.each do |id, g|
            g.en(@map)
            v = Juntos::ANIL ? Spriteset_Map.viewport : @viewport1
            s = (@juntos[id] ||= [Sprite_Character.new(v, g), Juntos::Cartel.new(v, g)])
            s.each { |x| x.update }
            s[0].oy = s[0].src_rect.height - 16 if g.character_name == Juntos::SURF      # metido en el agua, como se ve él
          end
        rescue StandardError => e
          Juntos.aviso(e)
        end
      end
    end

    # ---------------------------------------------- textos encima del juego, sin parar nada
    def letrero(t); poner_letrero(t, nil); end
    def letrero_corto(t); poner_letrero(t, Time.now.to_f + 4); end
    def poner_letrero(t, hasta)
      return if t == @letra && @hasta.nil? && hasta.nil?
      @letra = t; @hasta = hasta
      if @dibujo then @dibujo.bitmap.dispose; @dibujo.dispose; @dibujo = nil end
      return unless t
      b = Bitmap.new(Graphics.width, 32)
      b.fill_rect(0, 0, Graphics.width, 32, Color.new(20, 24, 40, 215))
      b.font.name = MessageConfig.pbGetSystemFontName rescue nil
      b.font.size = 24; b.font.color = Color.new(255, 255, 255)
      b.draw_text(8, 0, Graphics.width - 16, 32, t, 1)
      @dibujo = Sprite.new; @dibujo.bitmap = b; @dibujo.z = 999999
    end
    def cuidar_letrero; poner_letrero(nil, nil) if @hasta && Time.now.to_f > @hasta; end

    # ---------------------------------------------- menú
    def enganchar_menu
      if defined?(MenuHandlers)
        MenuHandlers.addEntry(:JUNTOS, "Jugar juntos", "menuPokegear", proc { |menu|
          menu.pbEndScene; menu.endscene = false; menu.close = true
          Juntos.pedir_menu
        }, proc { true })
      else                                                # menú clásico de Essentials: se añade una línea antes de «Opciones»
        PokemonMenu_Scene.class_eval do
          alias_method :juntos_elegir_viejo, :pbShowCommands
          def pbShowCommands(l)
            n = l.index { |x| x == _INTL("Opciones") } || l.length
            r = juntos_elegir_viejo(l[0, n] + ["Jugar juntos"] + l[n..-1])
            return r if r < n
            return r - 1 if r > n
            Juntos.pedir_menu
            -1
          end
        end
      end
      Scene_Map.class_eval do
        alias_method :juntos_update_viejo, :update
        def update(*a)
          r = juntos_update_viejo(*a)
          Juntos.en_el_mapa
          r
        end
      end
    end
    def pedir_menu; @menu = true; end
    def tranquilo?
      $scene.is_a?(Scene_Map) && !@metido && !@en_combate && !pbMapInterpreterRunning? && !$game_temp.in_battle && !$game_temp.message_window_showing &&
        !$game_temp.in_menu && !$game_temp.player_transferring && !$game_temp.menu_calling && !$game_player.moving? && !$game_player.move_route_forcing
    end
    def en_el_mapa                                        # solo cuando el jugador no está haciendo nada
      return unless tranquilo?
      if @menu then @menu = nil; return metido { menu } end
      ahora = Time.now.to_f
      @peticiones.delete_if { |x| ahora - x[:cuando] > 30 || !@jugadores[x[:de]] }
      x = @peticiones.shift
      metido { atender(x) } if x
    rescue StandardError => e
      aviso(e); letrero(nil)
      Kernel.pbMessage("Algo ha fallado al jugar juntos. Tu partida sigue bien.")
    end
    def metido; @metido = true; yield; ensure @metido = false; letrero(nil) unless @hasta; end
    def elegir(t, l); Kernel.pbMessage(t, l, l.length) ; end
    def si?(t); Kernel.pbConfirmMessage(t); end
    def decir(t); Kernel.pbMessage(t); end

    def menu
      return menu_entrar unless en_sala?
      loop do
        l = ["Quién hay", "Intercambiar", "Retar", "Luchar en equipo: " + (juega_en_equipo? ? "sí" : "no"), "Cambiar de equipo", "Más o menos equipos", "Sortear equipos", "Reglas", "Aspecto", "Salir de la sala", "Cerrar"]
        t = !@conectado ? "Sala #{@sala}: conectando..." : @yo == 0 ? (lleno? ? "Sala #{@sala}: ese equipo está lleno." : "Sala #{@sala}: entrando...") : "Sala #{@sala}. Eres del equipo #{COLORES[equipo_de(@yo)]}."
        case elegir(t, l)
        when 0 then quien_hay
        when 1 then return if menu_cambio
        when 2 then return if menu_reto
        when 3 then ajustes["solo"] = juega_en_equipo?; guardar_ajustes; decir(juega_en_equipo? ? "Avisarás a tu equipo cuando empieces un combate contra un entrenador, y te preguntarán si quieres unirte a los suyos." : "Lucharás solo: ni avisas ni te avisan.")
        when 4 then menu_equipo
        when 5
          n = elegir("Ahora hay #{@equipos} equipos.", ["2 equipos", "3 equipos", "4 equipos", "Dejarlo"])
          ajustar("equipos", n + 2) if n < 3
        when 6
          if companeros.any? { |x| !libre?(x) } then decir("Hay alguien ocupado. Prueba cuando estén todos en el mapa.")
          else sortear if si?("¿Repartir los equipos al azar?") end
        when 7 then menu_reglas
        when 8 then menu_aspecto
        when 9 then if si?("¿Salir de la sala?") then salir; return decir("Has salido de la sala.") end
        else return
        end
      end
    end
    def quien_hay
      l = @jugadores.keys.sort.map do |n|
        g = @gente[n]
        s = n == @yo ? "tú" : !g ? (sigue?(n) ? "ocupado" : "con otro juego") : g.ocupado ? "ocupado" : pbGetMapNameFromId(g.mapa)
        "#{@jugadores[n]} (#{COLORES[equipo_de(n)]}): #{s}"
      end
      return decir("Aún no hay nadie.") if l.empty?
      elegir("Código de la sala: #{@sala}", l + ["Volver"])
    end
    def menu_equipo
      n = elegir("¿De qué equipo quieres ser?", COLORES[0, @equipos].map { |c| "Equipo " + c } + ["Dejarlo"])
      return if n >= @equipos || n == equipo_de(@yo)
      p = (1..@tam).map { |i| n * 6 + i }.find { |i| !@jugadores[i] }
      p ? (sentar(p); decir("Ahora eres del equipo #{COLORES[n]}.")) : decir("Ese equipo está lleno.")
    end
    CODIGO = /\A(?=.{4,15}\z)[A-Z0-9]{1,8}(-[A-Z0-9]{1,6})?\z/
    def menu_entrar
      l = ["Crear una sala", "Entrar con un código", "Reglas", "Aspecto", "Cerrar"]
      viejo = ajustes["codigo"]
      l.unshift("Volver a #{viejo}") if viejo
      n = elegir("Juega con tus amigos por internet.", l); n += 1 unless viejo
      case n
      when 0 then codigo = viejo
      when 1
        r = reglas_de_sala
        return if r > 3
        codigo = SIGLAS + (r & 1 == 1 ? "N" : "") + (r >= 2 ? "A" : "") + "-" + (0...6).map { "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"[rand(32), 1] }.join
      when 2
        codigo = Kernel.pbMessageFreeText("Escribe el código de la sala.", "", false, 15, 260).to_s.upcase.gsub(/\s/, "")
        return if codigo == ""
        return decir("Ese código no vale. Es como #{SIGLAS}-ABC234.") unless codigo =~ CODIGO
        return decir("Esa sala es de otro juego. Las de #{JUEGO} empiezan por #{SIGLAS}.") if codigo =~ /\A(MU|OP|AN)N?A?-/ && $1 != SIGLAS
      when 3 then return menu_reglas
      when 4 then return menu_aspecto
      else return
      end
      nombre = ajustes["nombre"]
      if !nombre
        nombre = Kernel.pbMessageFreeText("¿Con qué nombre te verán?", limpio($Trainer.name), false, 14, 260)
        nombre = limpio(nombre); nombre = "JUGADOR" if nombre == ""
      end
      entrar(codigo, nombre)
      t0 = Time.now.to_f
      letrero("Entrando en #{codigo}...")
      tic until @yo.to_i > 0 || Time.now.to_f - t0 > 12
      letrero(nil)
      return decir("No se ha podido entrar todavía. Se seguirá intentando mientras juegas.") if @yo.to_i == 0
      decir("Estás en la sala #{codigo}, en el equipo #{COLORES[equipo_de(@yo)]}. Pasa el código a tus amigos.")
      proponer_reglas(codigo)
    end
    def reglas_de_sala; elegir("¿Con qué reglas?", ["Normal", "Nuzlocke", "Pokémon al azar", "Nuzlocke y al azar", "Dejarlo"]); end
    def limpio(t); t.to_s.tr("áéíóúüñÁÉÍÓÚÜÑ", "aeiouunAEIOUUN").gsub(/[^A-Za-z0-9]/, "")[0, 14]; end
    def tic; Graphics.update; Input.update; pbUpdateSceneMap; end

    # Preguntar a otros. Devuelve {puesto => [sí o no, datos]} de quienes han contestado
    #   basta: con el primer sí ya vale.   Con la tecla de volver se deja de esperar
    def preguntar(gente, que, datos, texto, segundos, basta = false)
      id = nuevo_id; r = {}; t0 = Time.now.to_f
      gente.each { |n| mandar(n, "Q", [id, que, datos]) }
      letrero(texto)
      loop do
        tic
        gente.each { |n| x = @contestan.delete([n, id]); r[n] = x if x }
        break if r.length == gente.length || (basta ? r.values.any? { |x| x[0] } : r.values.any? { |x| !x[0] })
        break if Time.now.to_f - t0 > segundos || Input.trigger?(Input::B) || gente.all? { |n| r[n] || !sigue?(n) }
      end
      si = gente.select { |n| r[n] && r[n][0] }
      si = si[0, 1] if basta
      gente.each { |n| mandar(n, "K", [id]) unless si.include?(n) || (r[n] && !r[n][0]) }
      [id, r, si]
    ensure
      letrero(nil)
    end
    def contestar(x, si, datos = nil); mandar(x[:de], "R", [x[:id], si, datos]); end

    def atender(x)
      q = x[:de]; nom = nombre_de(q)
      case x[:que]
      when "cambio"
        return contestar(x, false) unless si?("#{nom} quiere intercambiar Pokémon contigo. ¿Aceptas?")
        contestar(x, true); cambiar(q, x[:id])
      when "reto"
        return contestar(x, false) if $Trainer.pokemonCount == 0
        t = x[:datos] == 4 ? "#{nom} os reta a un combate de dos contra dos. ¿Aceptas?" : "#{nom} te reta a un combate. ¿Aceptas?"
        return contestar(x, false) unless si?(t + " Es amistoso: no pierdes nada.")
        contestar(x, true, [equipo_curado, Datos.entrenador($Trainer)]); esperar_foto(q, x[:id])
      when "equipo"
        return contestar(x, false) if !juega_en_equipo? || combate_especial? || $Trainer.ablePokemonCount == 0
        return contestar(x, false) unless si?("#{nom} ha empezado un combate contra #{Datos.texto(x[:datos], 40)}. ¿Te unes?")
        contestar(x, true, [$Trainer.party.map { |p| Datos.de(p) }, Datos.entrenador($Trainer)]); esperar_foto(q, x[:id])
      else contestar(x, false)
      end
    end
  end

  # El nombre encima de la cabeza
  class Cartel < Sprite
    def initialize(vista, quien); super(vista); @quien = quien; end
    def update
      super
      if @texto != @quien.nombre || @equipo != @quien.color
        @texto = @quien.nombre; @equipo = @quien.color
        self.bitmap.dispose if self.bitmap
        b = self.bitmap = Bitmap.new(160, 24)
        b.font.name = MessageConfig.pbGetSystemFontName rescue nil
        b.font.size = 22
        b.font.color = Color.new(40, 40, 40)
        [[-1, 0], [1, 0], [0, -1], [0, 1], [1, 1]].each { |x, y| b.draw_text(x, y, 160, 24, @texto, 1) }
        b.font.color = @color = [Color.new(255, 150, 140), Color.new(150, 200, 255), Color.new(150, 240, 150), Color.new(255, 235, 120)][@equipo]
        b.draw_text(0, 0, 160, 24, @texto, 1)
        self.ox = 80; self.oy = 24
      end
      self.x = @quien.screen_x; self.y = @quien.screen_y - 54; self.z = 2000
      self.opacity = @quien.ocupado ? 130 : 255
      self.visible = !@quien.transparent
    end
    def dispose; self.bitmap.dispose if self.bitmap && !self.bitmap.disposed?; super; end
  end
end

# El compañero en el mapa: un personaje que no choca ni piensa, solo va a donde le dicen. La clase base la define el
# juego después de cargar este archivo, así que se crea al engancharse.
module Juntos
  def self.crear_companero
    c = Class.new(Game_Character) do
      attr_reader :nombre, :mapa, :visto, :ocupado, :equipo, :aspecto
      def en(m); @map = m; end
      def color; Juntos.equipo_de((Juntos.gente.find { |n, g| g.equal?(self) } || [1])[0]) % 4; end
      def dibujo?
        return @hay if @mirado == @character_name
        @mirado = @character_name
        @hay = @character_name.to_s != "" && (!@character_name[/[\/\\:]|\.\./] || @character_name == Juntos::SURF) && !!pbResolveBitmap("Graphics/Characters/" + @character_name)
      end
      def poner(c)
        @visto = Time.now.to_f
        @nombre = c[0][0, 14]
        mapa = c[1].to_i; @fx = c[2].to_i; @fy = c[3].to_i
        d = c[4].to_i; @direction = d if [2, 4, 6, 8].include?(d)
        @pattern = c[5].to_i & 3
        @character_name = c[6]; @character_hue = c[7].to_i % 360
        @aspecto = @character_name unless [Juntos::BICI, Juntos::SURF].include?(@character_name) || @character_name == Juntos::VUELO
        @transparent = c[8] == "1"; @ocupado = c[9].to_i == 1; @equipo = c[10].to_i == 1
        if mapa != @mapa || (@fx - @real_x).abs > 4 * Juntos::CASILLA || (@fy - @real_y).abs > 4 * Juntos::CASILLA
          @mapa = mapa; @real_x = @fx; @real_y = @fy
        end
        @quedan = Juntos::CADA + 1
        casilla
      end
      def avanzar
        return if !@quedan || @quedan <= 0
        @real_x += (@fx - @real_x) / @quedan.to_f
        @real_y += (@fy - @real_y) / @quedan.to_f
        @quedan -= 1
        if @quedan == 0 then @real_x = @fx; @real_y = @fy end
        casilla
      end
      def casilla; @x = (@real_x / Juntos::CASILLA.to_f).round; @y = (@real_y / Juntos::CASILLA.to_f).round; end
    end
    const_set(:Companero, c)
  end
end

module Graphics
  class << self
    alias_method :juntos_update_viejo, :update
    def update(*a)
      r = juntos_update_viejo(*a)
      Juntos.cuidar_letrero
      Juntos.fotograma
      r
    end
  end
end
load Juntos::CARPETA + "anil.rb" if Juntos::ANIL
