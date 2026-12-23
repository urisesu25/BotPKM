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

class String
  def each(*a, &b); each_line(*a, &b); end
  def to_a; lines; end
end
class Array
  def nitems; count { |x| !x.nil? }; end
  def indexes(*a); values_at(*a); end
  alias_method :indices, :indexes
  alias_method :choice, :sample
end
class Hash
  alias_method :movil_select, :select
  def select(&b); b ? movil_select(&b).to_a : movil_select; end      # en 1.8 devuelve una lista
end
class Thread
  class << self; attr_accessor :critical; end
end

Movil.al_cargar do
  Object.send(:remove_const, :WeakRef) if defined?(WeakRef)
  class ::WeakRef
    def initialize(o); __setobj__(o); end
    def __setobj__(o); @m = ObjectSpace::WeakMap.new; @m[:o] = o; end
    def __getobj__; @m[:o]; end
    def weakref_alive?; !@m[:o].nil?; end
  end
end
