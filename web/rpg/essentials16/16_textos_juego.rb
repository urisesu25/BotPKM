# encoding: utf-8
# Los textos que da el juego, siempre como UTF-8
module Movil
  def self.limpio(x); String === x ? texto(x.frozen? && !x.ascii_only? ? x.dup : x) : x; end
end
Movil.al_cargar do
  Object.class_eval do
    alias movil_intl _INTL
    def _INTL(*a); Movil.limpio(movil_intl(*a.map { |x| Movil.limpio(x) })); end
  end
  class << MessageTypes
    [:get, :getFromHash, :getFromMapHash].each do |n|
      v = instance_method(n)
      define_method(n) { |*a| Movil.limpio(v.bind(self).call(*a)) }
    end
  end
end
