# encoding: utf-8
# La sala: entrar y salir, quién hay, posiciones y mensajes que tienen que llegar sí o sí (con número, acuse y repetición)
module Juntos
  PUERTO  = 47810
  CADA    = 4                        # fotogramas entre envíos andando
  LATIDO  = 30                       # fotogramas entre envíos parado
  CADUCA  = 5                        # segundos sin noticias para quitar a alguien del mapa
  PERDIDO = 25                       # ... y para darlo por perdido en un combate o un intercambio
  CASILLA = 128                      # una casilla en unidades del juego (32 píxeles x 4)
  COLORES = ["rojo", "azul", "verde", "amarillo"]
  WEB     = "wss://botpkm.pokeamigos.workers.dev"
  @vuelta = 0; @gente = {}; @antes = nil; @cuando = 0; @errores = {}; @vistos = {}; @sala = nil
  @fuera = {}; @dentro = {}; @cartas = {}; @peticiones = []; @contestan = {}; @jugadores = {}

  # Conexión sin esperas con el puente, con la red de Windows
  class Red
    def initialize(puerto)
      api = lambda { |n, a| Win32API.new("ws2_32", n, a, "l") }
      api.call("WSAStartup", "lp").call(0x202, "\0" * 512)
      @s = api.call("socket", "lll").call(2, 2, 17)
      raise "sin red" if @s == -1 || @s == 0xFFFFFFFF
      @envia = api.call("sendto", "lpllpl")
      @coge  = api.call("recvfrom", "lpllll")
      @a = [2].pack("S") + [puerto].pack("n") + [127, 0, 0, 1].pack("C4") + "\0" * 8
      api.call("ioctlsocket", "llp").call(@s, 0x8004667E - 0x100000000, [1].pack("L"))
      api.call("setsockopt", "lllpl").call(@s, 0xFFFF, 0x1002, [1 << 20].pack("L"), 4) rescue nil
      @buf = "\0" * 65536
    end
    def enviar(t); @envia.call(@s, t, t.length, 0, @a, 16); end
    def leer                                              # nil si no hay nada
      n = @coge.call(@s, @buf, 65536, 0, 0, 0)
      n > 0 && n <= 65536 ? @buf[0, n] : nil              # el -1 de Windows llega como 4294967295
    end
  end

  class << self
    attr_reader :gente, :jugadores, :yo, :codigo, :tam, :equipos, :conectado, :peticiones, :contestan

    def aviso(e)
      t = "#{e.class}: #{e.message}"
      return if @errores[t]
      @errores[t] = true
      apuntar("#{t}\n#{(e.backtrace || [])[0, 8].join("\n")}")
    end
    def apuntar(t); File.open("juntos-errores.txt", "ab") { |f| f.write("#{Time.now} #{t}\n") }; rescue StandardError; nil; end
    def puerto; @puerto ||= File.exist?("puerto.txt") ? File.open("puerto.txt", "rb") { |f| f.read.to_i } : PUERTO; end
    def web; @web ||= File.exist?("web.txt") ? File.open("web.txt", "rb") { |f| f.read.strip } : WEB; end

    # -------------------------------------------------- sala
    def ajustes                                           # código, nombre y llave, en un archivo junto al juego
      @ajustes ||= (Datos.leer(File.open("juntos-ajustes.txt", "rb") { |f| f.read }) rescue {})
      @ajustes["llave"] ||= (0...24).map { "abcdefghijkmnpqrstuvwxyz23456789"[rand(32), 1] }.join
      @ajustes
    end
    def guardar_ajustes; File.open("juntos-ajustes.txt", "wb") { |f| f.write(Datos.poner(ajustes)) }; end
    def en_sala?; !!@sala; end
    def entrar(codigo, nombre, puesto = 0)
      @sala = codigo; @pedido = puesto; ajustes["codigo"] = codigo; ajustes["nombre"] = nombre; guardar_ajustes
      abrir_puente; @yo = 0; @conectado = false; @lleno = false; @jugadores = {}; @cuando_c = 0; olvidar
    end
    def sentar(puesto); @pedido = puesto; @lleno = false; @cuando_c = 0; end
    def salir; @red.enviar("X") if @red; @sala = nil; @yo = 0; @conectado = false; @jugadores = {}; olvidar; end
    def olvidar; @gente = {}; @vistos = {}; @fuera = {}; @dentro = {}; @cartas = {}; @peticiones = []; @contestan = {}; end
    def abrir_puente
      exe = [CARPETA + "puente.exe", "juntos/puente.exe"].find { |x| File.exist?(x) }
      raise "falta puente.exe" unless exe
      Win32API.new("shell32", "ShellExecuteA", "lppppl", "l").call(0, "open", File.expand_path(exe).gsub("/", "\\"), puerto.to_s, nil, 0)
      @abierto = Time.now.to_f
      @red ||= Red.new(puerto)
    end
    def ajustar(k, v); @red.enviar("J\t#{k}\t#{v}"); end
    def sortear; @red.enviar("S"); end
    def equipo_de(n); (n - 1) / 6; end
    def nombre_de(n); @jugadores[n] || "alguien"; end
    # Los que están en la sala con este mismo juego (en la sala puede haber gente con otros)
    def companeros; @jugadores.keys.select { |n| n != @yo && sigue?(n) }.sort; end
    def de_mi_equipo; companeros.select { |n| equipo_de(n) == equipo_de(@yo) }; end
    def rivales; companeros.select { |n| equipo_de(n) != equipo_de(@yo) }; end
    def sigue?(n); @jugadores[n] && @vistos[n] && Time.now.to_f - @vistos[n] < PERDIDO; end
    # En un combate o un intercambio se espera un poco más: un corte corto se arregla solo y los mensajes que faltan se repiten
    def aguanta?(n); @vistos[n] && Time.now.to_f - @vistos[n] < PERDIDO; end
    def libre?(n); g = @gente[n]; g && !g.ocupado; end

    # -------------------------------------------------- mensajes que tienen que llegar
    def sesion; @sesion ||= rand(1 << 29) + 1; end
    def mandar(n, tipo, datos)
      f = (@fuera[n] ||= {:n => 0, :l => []})
      f[:l] << [f[:n] += 1, tipo + "\t" + Datos.poner(datos), 0]
      repartir(n)
    end
    def repartir(n)
      f = @fuera[n]; ahora = Time.now.to_f
      f[:l][0, 8].each { |x| next if ahora - x[2] < 1.2; x[2] = ahora; @red.enviar("P\t#{n}\tM\t#{sesion}\t#{x[0]}\t#{x[1]}") }
    end
    def llega(de, resto)
      c = resto.split("\t", 5)
      if c[0] == "A"
        return unless c[1].to_i == sesion && @fuera[de]
        @fuera[de][:l].delete_if { |x| x[0] <= c[2].to_i }
        return repartir(de)
      end
      return unless c[0] == "M" && c.length == 5
      ses, num = c[1].to_i, c[2].to_i
      d = @dentro[de]
      d = @dentro[de] = [ses, num - 1] if !d || d[0] != ses
      if num == d[1] + 1
        d[1] = num
        begin; carta_nueva(de, c[3], Datos.leer(c[4])); rescue StandardError => e; aviso(e); end
      end
      @red.enviar("P\t#{de}\tA\t#{ses}\t#{d[1]}")
    end
    def carta_nueva(de, tipo, d)
      case tipo
      when "B" then @cartas[[d[0], d[1], de]] = [d[2]]                  # algo de un combate o un intercambio
      when "Q" then @peticiones << {:de => de, :id => d[0], :que => d[1], :datos => d[2], :cuando => Time.now.to_f}      # pregunta
      when "R" then @contestan[[de, d[0]]] = [d[1], d[2]]               # respuesta: sí/no y datos
      when "K" then @peticiones.delete_if { |x| x[:de] == de && x[:id] == d[0] }                                        # ya no hace falta
      end
      @cartas.shift while @cartas.length > 400
    end
    def carta(id, clave, de); x = @cartas.delete([id, clave, de]); x && x[0]; end
    def nuevo_id; "#{sesion}-#{@ids = (@ids || 0) + 1}"; end

    # -------------------------------------------------- cada fotograma
    def fotograma
      return unless $Trainer && $game_player && $game_map && $MapFactory && $scene
      enganchar
      return unless @sala && @red
      @vuelta += 1
      40.times { m = @red.leer; break unless m; recibir(m) }
      ahora = Time.now.to_f
      if ahora - (@cuando_c || 0) > 2                      # latido con el puente; si se ha cerrado, se abre otra vez
        @cuando_c = ahora
        @red.enviar(["C", @sala, ajustes["nombre"], @pedido.to_i, ajustes["llave"], web].join("\t"))
        calla = ahora - (@puente ||= ahora)
        @conectado = false if calla > 4
        if calla > 4 && ahora - @abierto.to_f > 6 then @pedido = @yo if @yo.to_i > 0; abrir_puente end
      end
      @fuera.keys.each { |n| repartir(n) } if @vuelta % 15 == 0
      @gente.delete_if { |id, g| ahora - g.visto > CADUCA || !@jugadores[id] }
      @gente.each_value { |g| g.avanzar }
      enviar if @vuelta % CADA == 0 && @yo.to_i > 0
    rescue Exception => e
      raise if e.is_a?(SystemExit) || e.class.to_s == "Hangup" || e.class.to_s == "Reset"
      aviso(e)
    end

    def ocupado?; !$scene.is_a?(Scene_Map) || $game_temp.in_battle || !!@metido || !!@en_combate; end
    def enviar
      j = $game_player
      datos = ["Y", ajustes["nombre"], $game_map.map_id, j.real_x.to_i, j.real_y.to_i, j.direction, j.pattern,
               j.character_name, j.character_hue, j.transparent ? 1 : 0, ocupado? ? 1 : 0, juega_en_equipo? ? 1 : 0].join("\t")
      return if datos == @antes && @vuelta - @cuando < LATIDO
      @antes = datos; @cuando = @vuelta
      @red.enviar(datos)
    end

    def recibir(m)
      c, resto = m.split("\t", 2)
      case c
      when "Y"
        x = resto.split("\t"); return if x.length < 12
        n = x[0].to_i; @vistos[n] = Time.now.to_f
        (@gente[n] ||= Companero.new).poner(x[1, 11])
      when "P"
        n, r = resto.split("\t", 2); @vistos[n.to_i] = Time.now.to_f; llega(n.to_i, r)
      when "E"
        x = resto.split("\t", -1); @puente = Time.now.to_f
        return if x[2] != @sala
        yo = x[0].to_i
        if yo != @yo && @yo.to_i > 0 && yo > 0 then @fuera = {}; @dentro = {} end
        @yo = yo; @conectado = x[1] == "1"; @tam = x[3].to_i; @equipos = x[4].to_i; @lleno = x[5] == "1"
        @jugadores = {}
        x[6].to_s.split(";").each { |y| n, nom = y.split(":"); @jugadores[n.to_i] = nom.to_s }
      when "Z" then @pedido = resto.to_i; letrero_corto("Sorteo: ahora eres del equipo #{COLORES[equipo_de(resto.to_i)]}.")
      when "N" then letrero_corto("No se puede: quedaría gente sin sitio.")
      end
    end
    def lleno?; @lleno; end
  end
end
