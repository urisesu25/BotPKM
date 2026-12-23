# encoding: utf-8
# El motor entrega los scripts sin decir que son UTF-8, y sus frases con tilde no se podían juntar con las demás
(movil_sin = ($RGSS_SCRIPTS || []).select { |s| String === s[3] && s[3].encoding != Encoding::UTF_8 }).each { |s| s[3].force_encoding("UTF-8"); s[3].force_encoding("BINARY") unless s[3].valid_encoding? }
puts "MOVIL guiones #{($RGSS_SCRIPTS || []).length}, sin marcar #{movil_sin.length}, raros #{movil_sin.count { |s| s[3].encoding != Encoding::UTF_8 }}"
