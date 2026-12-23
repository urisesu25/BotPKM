# encoding: utf-8
# El reloj del motor del navegador se para durante los fundidos y dice que entre fotogramas pasan 0 segundos. Añil lo mueve todo con eso.
# Este va con la hora de verdad, y al doble cuando está puesto el x2 de la página.
module System
  @movil_t = Time.now.to_f; @movil_s = 0.0
  class << self
    attr_accessor :movil_prisa
    def movil_paso; t = Time.now.to_f; @movil_s += [[t - @movil_t, 0.0].max, 0.5].min * (@movil_prisa || 1); @movil_t = t; @movil_s; end
    def uptime; movil_paso; end
  end
end
module Graphics
  class << self
    alias_method :movil_update_t, :update
    def update(*a)
      r = movil_update_t(*a)
      while (v = Canal.leer("V")); System.movil_prisa = v.to_i == 2 ? 2 : 1; end
      t = System.movil_paso; @movil_delta = [t - (@movil_ut || t), 0.1].min; @movil_ut = t
      r
    end
    def delta; d = @movil_delta.to_f; d > 0 ? d : 1.0 / 60; end
  end
end
Graphics.frame_rate = 60
