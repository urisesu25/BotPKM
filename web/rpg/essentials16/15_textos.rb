# encoding: utf-8
# Las partidas y los datos hechos en el ordenador traen los textos sin decir que son UTF-8: sin esto, juntar un nombre con ñ y una frase con tilde cierra el juego
module Movil
  def self.texto(s)
    if s.encoding == Encoding::BINARY && !s.frozen? && !s.ascii_only?
      s.force_encoding(Encoding::UTF_8)
      s.force_encoding(Encoding::BINARY) unless s.valid_encoding?
    end
    s
  end
  TEXTOS = lambda { |o| String === o ? texto(o) : o }
end
module Marshal
  class << self
    alias_method :movil_load, :load
    def load(d, p = nil, **k)
      return movil_load(d, Movil::TEXTOS) unless p
      movil_load(d, lambda { |o| p.call(Movil::TEXTOS.call(o)) })
    end
    alias_method :restore, :load
  end
end
