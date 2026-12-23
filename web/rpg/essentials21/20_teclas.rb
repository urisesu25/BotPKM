# encoding: utf-8
# Botones, como en la GBA: A = aceptar, B = atrás y correr, START = menú (fuera del mapa, acción), SELECT = especial, L y R = página arriba y abajo (L también es el turbo del juego)
module Input
  MOVIL = {23 => [], 11 => [11, 23], 16 => [16, 14], 14 => [17], 15 => [18], 17 => [17], 18 => [18]}
  class << self
    [:press?, :trigger?, :repeat?, :release?].each do |n|
      v = instance_method(n)
      define_method(n) { |k| l = MOVIL[k]; l ? l.any? { |x| v.bind(self).call(x) } : v.bind(self).call(k) }
    end
  end
end
# En el mapa el menú lo abre START y no B. Solo en el fotograma en que empieza Scene_Map#update: en los menús B sigue siendo atrás
Movil.al_cargar do
  class << Input
    attr_accessor :movil_mapa
    alias_method :movil_trigger, :trigger?
    def trigger?(k) = movil_trigger(k == Input::BACK && @movil_mapa == Graphics.frame_count ? Input::ACTION : k)
  end
  Scene_Map.class_eval do
    alias_method :movil_update, :update
    def update; Input.movil_mapa = Graphics.frame_count; movil_update; ensure; Input.movil_mapa = nil; end
  end
end
