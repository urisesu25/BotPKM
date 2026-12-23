# encoding: utf-8
# Los botones llegan del motor; el juego los pide como teclas de Windows.
SELECT_MOVIL = 14
module Input
  class << self
    alias_method :movil_update, :update
    alias_method :movil_press, :press?
  end
end
module Graphics
  class << self
    alias_method :movil_update, :update
    def update; r = movil_update; Input.movil_update; r; end
  end
end
Movil.al_cargar do
  # Tecla de Windows => botón del motor. Son las teclas de 30_teclas_gba.rb: X = A, Z = B, Intro = START, Retroceso = SELECT, A y S = L y R
  TECLAS_MOVIL = {0x28 => 2, 0x25 => 4, 0x27 => 6, 0x26 => 8, 0x5A => 12, 0x58 => 13, 0x0D => 23, 0x08 => SELECT_MOVIL, 0x41 => 17, 0x53 => 18}
  def Input.getstate(k); b = TECLAS_MOVIL[k]; b ? !!movil_press(b) : false; end
  def pbSameThread(w); true; end
  module ::RTP; def self.getSaveFolder; "/Save"; end; end
  ENV["TEMP"] ||= "/Save"
end
