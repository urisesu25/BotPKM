# encoding: utf-8
# Las animaciones de combate (12 MB) se cargaban todas al empezar: 10 segundos y mucha memoria. La página las deja separadas y aquí se carga solo la que se usa.
module Movil
  Sombra = Struct.new(:n, :name)
  class Animaciones
    attr_accessor :selected
    def initialize
      t = File.open("Data/anim/indice.txt", "rb") { |f| f.read }
      @s = []; t.split("\n", -1).each_with_index { |x, i| @s << (x[0, 1] == "-" ? nil : Sombra.new(i, Movil.texto(x[1..-1]))) }
      @selected = 0; @listas = {}
    end
    def length; @s.length; end
    alias size length
    def [](i); @s[i]; end
    def each; @s.each { |x| yield x }; end
    include Enumerable
    def entera(s)
      a = @listas.delete(s.n) || File.open("Data/anim/#{s.n}.dat", "rb") { |f| Marshal.load(f.read) }
      @listas[s.n] = a
      @listas.shift if @listas.length > 8
      a
    end
  end
end
module Kernel
  alias_method :movil_load_data, :load_data
  def load_data(f)
    f =~ /\AData\/PkmnAnimations\.rxdata\z/ && FileTest.exist?("Data/anim/indice.txt") ? Movil::Animaciones.new : movil_load_data(f)
  end
end
Movil.al_cargar do
  PokeBattle_Scene.class_eval do
    alias movil_animacion pbAnimationCore
    def pbAnimationCore(a, *b)
      a = $pkmn_animations.entera(a) if Movil::Sombra === a
      movil_animacion(a, *b)
    end
  end
end
