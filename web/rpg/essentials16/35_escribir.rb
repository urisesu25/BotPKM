# encoding: utf-8
# Los nombres se escriben en un cuadro de la página, con el teclado del móvil
module Movil
  def self.pedir_texto(titulo, minimo, maximo, inicial, &b)
    Canal.mandar("T", [titulo.to_s.gsub(/[\t\n]/, " "), minimo, maximo, inicial.to_s].join("\t"))
    loop do
      Graphics.update; Input.update; b.call if b
      t = Canal.leer("T")
      return t.force_encoding("UTF-8") if t
    end
  end
end
Movil.al_cargar do
  def Kernel.pbMessageFreeText(m, inicial, clave, maximo, ancho = 240, &b); Movil.pedir_texto(m.to_s.gsub(/\\\w+(\[[^\]]*\])?/, "").gsub(/<[^>]*>/, ""), 0, maximo, inicial, &b); end
  Object.class_eval do
    def pbEnterText(titulo, minimo, maximo, inicial = "", modo = 0, pokemon = nil, sin = false); Movil.pedir_texto(titulo, minimo, maximo, inicial); end
  end
end
