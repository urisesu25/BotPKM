# encoding: utf-8
# Mensajes entre el juego y la página. Del juego salen por la consola (BP y base 64); de la página llegan en archivos numerados de /System/canal, que está en memoria.
module Canal
  @n = 0; @llegan = Hash.new { |h, k| h[k] = [] }
  class << self
    def mandar(tipo, t)
      b = [t.dup.force_encoding("BINARY")].pack("m0"); id = @id = (@id || 0) + 1; i = 0
      begin; q = b[i, 3000]; i += 3000; puts "@BP #{id} #{i >= b.length ? 1 : 0} #{tipo}#{q}"; end while i < b.length
      $stdout.flush
    end
    def mirar
      20.times do
        t = File.open("/System/canal/#{@n}", "rb") { |f| f.read } rescue return
        return unless t && t[-3, 3] == "\nFN"
        @n += 1; p = 0; mandar("A", @n.to_s) if @n % 10 == 0
        while p < t.length - 3
          f = t.index(" ", p); n = t[p + 1...f].to_i; @llegan[t[p, 1]] << t[f + 1, n]; p = f + 1 + n
        end
      end
    end
    def leer(tipo); mirar if @llegan[tipo].empty?; @llegan[tipo].shift; end
  end
end
