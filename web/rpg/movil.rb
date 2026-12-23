# encoding: utf-8
# Arranque dentro del navegador: el resto de lo nuestro lo deja la página en la carpeta de partidas antes de empezar.
puts "MOVIL: ruby #{RUBY_VERSION}"
Dir["/Save/movil/*.rb"].sort.each { |f| begin; eval(File.open(f, "rb") { |x| x.read }.force_encoding("UTF-8"), TOPLEVEL_BINDING, f); rescue Exception; puts "MOVIL FALLO #{f}: #{$!.class} #{$!.message} #{$!.backtrace[0, 3].inspect}"; end }
