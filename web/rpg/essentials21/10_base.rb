# encoding: utf-8
# Diferencias entre el Ruby 1.8 de estos juegos y el del navegador.
module Movil
  class << self
    attr_reader :listo
    # Lo que hay que cambiar cuando el código del juego ya está cargado
    def al_cargar(&b); (@pendiente ||= []) << b; end
    def cargado
      return if @listo
      @listo = true
      (@pendiente || []).each { |b| begin; b.call; rescue Exception; puts "MOVIL FALLO al cargar: #{$!.class} #{$!.message} #{$!.backtrace[0, 3].inspect}"; end }
      puts "MOVIL: juego cargado"
    end
  end
end
class Object
  # mainFunction es lo último que define el juego antes de empezar
  def self.method_added(n); Movil.cargado if n == :mainFunction; end
end


# Hilos: el motor del navegador no los tiene. Cada uno es una fibra que sigue en el siguiente fotograma cuando le toca
module Movil
  class Hilo
    @todos = []
    class << self
      attr_reader :actual, :todos
      def paso; @todos.dup.each { |h| h.seguir if h.toca? }; end
    end
    attr_accessor :hasta
    def initialize(*a, &b)
      @t = {}; @hasta = 0
      @f = Fiber.new do
        begin; catch(self) { @valor = b.call(*a) }; rescue Exception; puts "MOVIL hilo: #{$!.class} #{$!.message}"; end
        @fin = true; Hilo.todos.delete(self)
      end
      Hilo.todos << self
    end
    def toca?; !@fin && Time.now.to_f >= @hasta; end
    def seguir; v = Hilo.actual; Hilo.instance_variable_set(:@actual, self); @f.resume; ensure Hilo.instance_variable_set(:@actual, v); end
    def alive?; !@fin; end
    def status; @fin ? false : "run"; end
    def join(*); until @fin; Graphics.update; end; self; end
    def value; join; @valor; end
    def kill; @fin = true; Hilo.todos.delete(self); end
    def [](k); @t[k]; end
    def []=(k, v); @t[k] = v; end
  end
end
class << Thread
  def new(*a, &b); Movil::Hilo.new(*a, &b); end
  alias start new
  alias fork new
  alias movil_salir exit
  def exit; Movil::Hilo.actual ? throw(Movil::Hilo.actual) : movil_salir; end
end
module Kernel
  alias_method :movil_sleep, :sleep
  def sleep(n = 0); h = Movil::Hilo.actual; return movil_sleep(n) unless h; h.hasta = Time.now.to_f + n; Fiber.yield; n.to_i; end
  alias_method :movil_require, :require
  def require(f)                                         # la red va por la página; de lo demás, lo que falte aquí no detiene el juego
    return false if f =~ /\A(socket|io\/wait|net\/)/
    movil_require(f)
  rescue LoadError
    puts "MOVIL falta #{f}"; false
  end
end
module Graphics
  class << self
    alias_method :movil_update_h, :update
    def update(*a); r = movil_update_h(*a); Movil::Hilo.paso unless Movil::Hilo.actual; r; end
  end
end
# El servidor propio del juego no se puede usar desde un navegador: contesta que no hay conexión
class SocketError < StandardError; end unless defined?(SocketError)
class BasicSocket < IO; end unless defined?(BasicSocket)
class Socket < BasicSocket; end unless defined?(Socket)
class TCPSocket < BasicSocket; def self.open(*); raise Errno::ECONNREFUSED; end; def self.new(*); raise Errno::ECONNREFUSED; end; end unless defined?(TCPSocket)
class UDPSocket < BasicSocket; end unless defined?(UDPSocket)
# Lo que el motor de ordenador trae para internet y para leer JSON, y el del navegador no
unless defined?(HTTPLite)
  module HTTPLite
    def self.get(*) = {:status => 0, :body => "", :headers => {}}
    def self.post(*) = get
    def self.post_body(*) = get
    module JSON
      class ParserError < StandardError; end
      T = /\s+|[\[\]{}:,]|"(?:[^"\\]|\\.)*"|-?\d+(?:\.\d+)?(?:[eE][-+]?\d+)?|true|false|null|(.)/m
      ESC = {"n" => "\n", "t" => "\t", "r" => "\r", "b" => "\b", "f" => "\f"}
      def self.parse(t)
        l = []; t.to_s.scan(T) { raise ParserError, "carácter #{$1}" if $1; l << $& unless $& =~ /\A\s/ }
        r = valor(l); raise ParserError, "sobra algo" unless l.empty?; r
      end
      def self.valor(l)
        case x = l.shift
        when "{"
          h = {}; return h.tap { l.shift } if l[0] == "}"
          loop { k = valor(l); raise ParserError, "falta :" unless l.shift == ":"; h[k] = valor(l); s = l.shift; return h if s == "}"; raise ParserError, "objeto" unless s == "," }
        when "["
          a = []; return a.tap { l.shift } if l[0] == "]"
          loop { a << valor(l); s = l.shift; return a if s == "]"; raise ParserError, "lista" unless s == "," }
        when /\A"/ then x[1..-2].gsub(/\\(?:u(\h{4})|(.))/) { $1 ? [$1.hex].pack("U") : ESC[$2] || $2 }
        when "true" then true
        when "false" then false
        when "null" then nil
        when /\A-?\d+\z/ then x.to_i
        when /\A-?\d/ then x.to_f
        else raise ParserError, "falta un valor"
        end
      end
      def self.stringify(o)
        case o
        when Hash then "{" + o.map { |k, v| stringify(k.to_s) + ":" + stringify(v) }.join(",") + "}"
        when Array then "[" + o.map { |v| stringify(v) }.join(",") + "]"
        when Numeric, true, false then o.to_s
        when nil then "null"
        else '"' + o.to_s.gsub(/["\\\x00-\x1f]/) { |c| c == '"' || c == "\\" ? "\\" + c : "\\u%04x" % c.ord } + '"'
        end
      end
    end
  end
end
class << File; alias_method :exists?, :exist?; end unless File.respond_to?(:exists?)
class << Dir; alias_method :exists?, :exist?; end unless Dir.respond_to?(:exists?)
