# encoding: utf-8
# El juego hace las fotos de la pantalla con rubyscreen.dll, que aquí no existe: se queda la del motor
module Graphics; class << self; alias_method :movil_foto, :snap_to_bitmap; alias_method :movil_tamano, :resize_screen; end; end
Movil.al_cargar do
  def Graphics.snap_to_bitmap; movil_foto; end
  Graphics.movil_tamano(DEFAULTSCREENWIDTH, DEFAULTSCREENHEIGHT)      # el motor empieza en 640x480 y el juego se quedaba en una esquina
end
