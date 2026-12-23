# encoding: utf-8
# Lo que viaja entre jugadores, en texto propio. Nunca se usa Marshal con lo que llega de otro: solo se admiten números, textos,
# listas y tablas, y un Pokémon se rehace dato a dato, comprobando cada uno.
module Juntos
  class Malo < StandardError; end

  module Datos
    def self.poner(x)
      case x
      when nil then "n"
      when true then "t"
      when false then "f"
      when Integer then "i#{x};"
      when Float then "i#{x.to_i};"
      when String then "s#{x.respond_to?(:bytesize) ? x.bytesize : x.length}:#{x}"
      when Symbol then poner(x.to_s)
      when Array then "[" + x.map { |y| poner(y) }.join + "]"
      when Hash then "{" + x.map { |k, v| poner(k) + poner(v) }.join + "}"
      else raise Malo, "no se puede mandar #{x.class}"
      end
    end

    def self.leer(s)
      s = s.dup.force_encoding("BINARY") if s.respond_to?(:force_encoding)       # en Ruby 3 se cuenta en letras; aquí, en octetos
      p = [0]
      r = uno(s, p, 0)
      raise Malo, "sobra" if p[0] != s.length
      r
    end

    def self.uno(s, p, hondo)
      raise Malo, "demasiado hondo" if hondo > 12
      c = s[p[0], 1]; p[0] += 1
      case c
      when "n" then nil
      when "t" then true
      when "f" then false
      when "i"
        f = s.index(";", p[0]); raise Malo, "número" if !f || f - p[0] > 12
        t = s[p[0]...f]; raise Malo, "número" unless t =~ /\A-?\d+\z/
        p[0] = f + 1; t.to_i
      when "s"
        f = s.index(":", p[0]); raise Malo, "texto" if !f || f - p[0] > 6
        n = s[p[0]...f].to_i; raise Malo, "texto" if n < 0 || f + 1 + n > s.length
        p[0] = f + 1 + n; t = s[f + 1, n]
        t.respond_to?(:force_encoding) ? t.force_encoding("UTF-8") : t
      when "["
        l = []
        while s[p[0], 1] != "]"
          raise Malo, "lista" if p[0] >= s.length || l.length > 4000
          l << uno(s, p, hondo + 1)
        end
        p[0] += 1; l
      when "{"
        h = {}
        while s[p[0], 1] != "}"
          raise Malo, "tabla" if p[0] >= s.length || h.length > 1000
          k = uno(s, p, hondo + 1); h[k] = uno(s, p, hondo + 1)
        end
        p[0] += 1; h
      else raise Malo, "letra #{c.inspect}"
      end
    end

    def self.entero(x, a, b)
      raise Malo, "fuera de sitio: #{x.inspect}" unless x.is_a?(Integer) && x >= a && x <= b
      x
    end
    def self.texto(x, n); raise Malo, "texto" unless x.is_a?(String); raise Malo, "texto" if x.respond_to?(:valid_encoding?) && !x.valid_encoding?; x.gsub(/[\x00-\x1f\\<>]/, "")[0, n]; end

    # ---------------------------------------------------------------- Pokémon
    # nombre => [mínimo, máximo] (nil: puede faltar)
    ENTEROS = {
      "species" => [1, 5000], "personalID" => [0, 0xFFFFFFFF], "trainerID" => [0, 0xFFFFFFFF], "exp" => [0, 100_000_000],
      "hp" => [0, 9999], "item" => [0, 5000], "happiness" => [0, 255], "status" => [0, 10], "statusCount" => [-1, 100], "eggsteps" => [0, 100_000],
      "ballused" => [0, 200], "markings" => [0, 65535], "obtainMode" => [0, 10], "obtainMap" => [0, 5000], "obtainLevel" => [0, 255], "hatchedMap" => [0, 5000],
      "language" => [0, 50], "otgender" => [0, 3], "abilityflag" => [0, 10], "genderflag" => [0, 2], "natureflag" => [0, 30], "pokerus" => [0, 255], "form" => [0, 100],
      "cool" => [0, 255], "beauty" => [0, 255], "cute" => [0, 255], "smart" => [0, 255], "tough" => [0, 255], "sheen" => [0, 255],
      "timeReceived" => [0, 0xFFFFFFFF], "timeEggHatched" => [0, 0xFFFFFFFF],
    }
    TEXTOS = {"name" => 24, "ot" => 24, "obtainText" => 60}

    def self.de(pk)                                       # Pokémon -> tabla
      h = {}
      ENTEROS.keys.each do |k|
        v = pk.instance_variable_get("@" + k)
        v = v.to_i if v.is_a?(Time)
        h[k] = v if v.is_a?(Integer)
      end
      TEXTOS.keys.each { |k| v = pk.instance_variable_get("@" + k); h[k] = v if v.is_a?(String) }
      h["shiny"] = pk.instance_variable_get("@shinyflag")
      h["iv"] = pk.iv; h["ev"] = pk.ev
      h["mov"] = pk.moves.map { |m| m ? [m.id, m.pp, m.ppup.to_i] : [0, 0, 0] }
      h["prim"] = (pk.firstmoves || []).select { |x| x.is_a?(Integer) }[0, 8]
      h["cintas"] = (pk.ribbons || []).select { |x| x.is_a?(Integer) }[0, 80]
      h["hab"] = pk.ability                               # la que tiene de verdad en su partida
      h
    end

    def self.pokemon(h, combate = false)                   # tabla -> Pokémon.  combate: con la habilidad que tiene en la partida de su dueño
      raise Malo, "no es un Pokémon" unless h.is_a?(Hash)
      sp = entero(h["species"], 1, PBSpecies.maxValue)
      pk = PokeBattle_Pokemon.new(sp, 5, $Trainer)
      ENTEROS.each { |k, lim| pk.instance_variable_set("@" + k, h[k].nil? ? nil : entero(h[k], *lim)) if h.has_key?(k) || !["form", "language", "otgender"].include?(k) }
      TEXTOS.each { |k, n| pk.instance_variable_set("@" + k, h[k].nil? ? nil : texto(h[k], n)) }
      pk.name = PBSpecies.getName(sp) if !pk.name || pk.name == ""
      %w[pokerus eggsteps markings status statusCount happiness item hp trainerID personalID exp cool beauty cute smart tough sheen obtainMode obtainMap obtainLevel hatchedMap ballused].each { |k| pk.instance_variable_set("@" + k, 0) if pk.instance_variable_get("@" + k).nil? }
      pk.ot = "" if !pk.ot
      raise Malo, "objeto" if pk.item > 0 && !$ItemData[pk.item]
      pk.instance_variable_set("@shinyflag", [true, false].include?(h["shiny"]) ? h["shiny"] : nil)
      raise Malo, "IV" unless h["iv"].is_a?(Array) && h["iv"].length == 6 && h["ev"].is_a?(Array) && h["ev"].length == 6
      pk.iv = h["iv"].map { |x| entero(x, 0, 31) }
      pk.ev = h["ev"].map { |x| entero(x, 0, 255) }
      raise Malo, "EV" if pk.ev.inject(0) { |a, b| a + b } > 510
      raise Malo, "movimientos" unless h["mov"].is_a?(Array) && h["mov"].length <= 4
      pk.moves = (0...4).map do |i|
        id, pp, sube = h["mov"][i] || [0, 0, 0]
        m = PBMove.new(entero(id, 0, PBMoves.maxValue)); m.ppup = entero(sube, 0, 3)
        m.pp = id == 0 ? 0 : [entero(pp, 0, 99), m.totalpp].min
        m
      end
      pk.firstmoves = (h["prim"] || []).map { |x| entero(x, 0, PBMoves.maxValue) }
      pk.ribbons = (h["cintas"] || []).map { |x| entero(x, 0, 200) }
      ps = pk.hp
      raise Malo, "experiencia" if pk.level < 1 || pk.level > PBExperience::MAXLEVEL
      pk.calcStats
      pk.hp = [ps, pk.totalhp].min
      pk.instance_variable_set("@juntos_hab", entero(h["hab"], 0, PBAbilities.maxValue)) if combate && h["hab"]
      pk
    end

    def self.equipo(l, combate = false)
      raise Malo, "equipo" unless l.is_a?(Array) && l.length >= 1 && l.length <= 12
      l.map { |x| x && pokemon(x, combate) }
    end

    def self.entrenador(t); [t.name.to_s, t.trainertype, t.id, t.outfit.to_i]; end
    def self.hacer_entrenador(l)
      raise Malo, "entrenador" unless l.is_a?(Array)
      t = PokeBattle_Trainer.new(texto(l[0], 24), entero(l[1], 0, 2000))
      t.id = entero(l[2], 0, 0xFFFFFFFF); t.outfit = entero(l[3], 0, 50)
      t
    end
  end
end
