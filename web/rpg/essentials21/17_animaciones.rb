# encoding: utf-8
# Las animaciones de combate (15 MB): la página las deja separadas y aquí se carga solo la que se usa
module Movil
  class Sombra
    attr_reader :n, :name
    def initialize(n, name, todas); @n = n; @name = name; @todas = todas; end
    def entera; @todas.entera(@n); end
    def method_missing(m, *a, &b); entera.send(m, *a, &b); end
    def respond_to_missing?(m, p = false); entera.respond_to?(m, p); end
  end
  class Animaciones
    include Enumerable
    attr_accessor :selected
    def initialize
      @s = []; @listas = {}; @selected = 0
      File.binread("Data/anim/indice.txt").force_encoding("UTF-8").split("\n", -1).each_with_index { |x, i| @s << (x[0] == "-" ? nil : Sombra.new(i, x[1..-1], self)) }
    end
    def length; @s.length; end
    alias size length
    def [](i); @s[i]; end
    def each(&b); @s.each(&b); end
    def entera(n)
      a = @listas.delete(n) || Marshal.load(File.binread("Data/anim/#{n}.dat"))
      @listas[n] = a; @listas.shift if @listas.length > 8
      a
    end
  end
end
Movil.al_cargar do
  Object.class_eval do
    def pbLoadBattleAnimations
      $game_temp ||= Game_Temp.new
      $game_temp.battle_animations_data ||= FileTest.exist?("Data/anim/indice.txt") ? Movil::Animaciones.new : load_data("Data/PkmnAnimations.rxdata")
    end
  end
end
