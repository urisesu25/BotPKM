# encoding: utf-8
# Jugar con amigos: el mismo código que en el ordenador (juntos/), con otra forma de llegar a la sala
$juntos_juego = File.open("Game.ini", "rb") { |f| f.read }[/^Title=BotPKM (\w+)/, 1]
if %w[murcia opalo anil].include?($juntos_juego)
  module Juntos
    CARPETA = "/Save/movil/juntos/"
    def self.load(f); eval(File.open(f, "rb") { |x| x.read }.force_encoding("UTF-8").gsub(/^load /, "Juntos.load "), TOPLEVEL_BINDING, f); end
  end
  Juntos.load(Juntos::CARPETA + "juntos.rb")
  module Juntos
    class RedWeb
      def enviar(t); Canal.mandar("J", t); end
      def leer; m = Canal.leer("J"); m && Juntos::ANIL ? m.force_encoding("UTF-8") : m; end
    end
    class << self
      def fuentes; @fuentes ||= $RGSS_SCRIPTS.map { |x| t = (x[3] || Zlib::Inflate.inflate(x[2])).dup.force_encoding("UTF-8"); (t.valid_encoding? ? t : t.scrub("?")).gsub("\r", "") }; end
      def abrir_puente; @abierto = Time.now.to_f; @red ||= RedWeb.new; end
      def web; @web ||= (File.open("/Save/movil/web.txt", "rb") { |f| f.read.strip } rescue WEB); end
      def ajustes
        @ajustes ||= (Datos.leer(File.open("/Save/juntos-ajustes.txt", "rb") { |f| f.read }) rescue {})
        @ajustes["llave"] ||= (0...24).map { "abcdefghijkmnpqrstuvwxyz23456789"[rand(32), 1] }.join
        @ajustes
      end
      def guardar_ajustes; File.open("/Save/juntos-ajustes.txt", "wb") { |f| f.write(Datos.poner(ajustes)) }; end
      def apuntar(t); puts "MOVIL JUNTOS " + t.to_s.dup.force_encoding("BINARY").gsub("\n", " | "); end
    end
  end
end
