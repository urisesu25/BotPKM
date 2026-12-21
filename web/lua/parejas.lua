-- COMBATES EN EQUIPO (se carga despues de GBA-PK_Multiplayer.lua)
-- Un combate de entrenador de un jugador se convierte en un combate doble con los companeros de su equipo (de 2 a 6 personas).
--  1. El que empieza (A) se detiene justo antes del combate y pide ayuda a su equipo.
--  2. Cada companero, cuando esta libre, guarda su momento actual y manda sus Pokemon. En la web antes se le pregunta si quiere unirse
--     (D.unirme), y quien tiene "Luchar en equipo: no" (D.juntos = false) ni llama a los suyos ni entra en los combates de ellos.
--  3. A monta el equipo de 6 por turnos (A1 B1 C1 A2 B2 C2), hace una foto completa del juego y la manda.
--  4. Todos los emuladores siguen desde esa foto, fotograma a fotograma, con las mismas teclas.
--  5. Al acabar, cada uno recupera lo suyo con los Pokemon actualizados.
-- Equipo contra equipo: lo mismo, pero el equipo azul ocupa el sitio del entrenador y sus ordenes se eligen en la pagina (ver RETO).
-- Todos necesitan exactamente el mismo archivo de juego.

Duo = Duo or {}
local D = Duo
D.yo = D.yo or 1                 -- numero de jugador 1..12
D.ip = D.ip or "127.0.0.1"
D.puerto = D.puerto or 4097
D.retardo = D.retardo or 8       -- fotogramas entre pulsar y que se note (tapa el retraso de internet)
D.activo = false                 -- true mientras se comparte el combate (GBA-PK se queda quieto)
D.registro = D.registro or function(t) console:log("[Parejas] " .. t) end

D.MAX = 24                       -- sitios 1 a 6: equipo rojo.  7 a 12: azul.  13 a 18: verde.  19 a 24: amarillo
function D.equipoDe(n) local i = (n - 1) // 6 + 1 return i >= 1 and i <= 4 and ("ravm"):sub(i, i) or "r" end
local compat = {}                -- numero de jugador -> si nuestros juegos valen para luchar juntos (nil: aun no se sabe)
D.compat = compat
function D.companeros()          -- los de mi equipo que estan, de menor a mayor
  local t = {}
  for n = 1, D.MAX do if n ~= D.yo and D.equipoDe(n) == D.equipoDe(D.yo) and D.hay(n) and compat[n] ~= false then t[#t + 1] = n end end
  return t
end
local log = function(...) D.registro(string.format(...)) end

-- ------------------------------------------------------------------ red: tramas  para(1) de(1) tipo(1) largo(4) datos
local conex = {}                 -- numero de jugador -> {s=, ent=, sal=}
local sinNombre = {}
local servidor, aServidor
local manejar = {}
D.manejar = manejar

local vaciar
local function nueva(s) return {s = s, ent = "", sal = "", vaciar = vaciar} end
vaciar = function(c)
  if D.lag and not c.soltando then              -- solo para pruebas: retraso de ida en segundos
    if #c.sal > 0 then c.cola = c.cola or {} c.cola[#c.cola + 1] = {os.clock() + D.lag * (0.8 + 0.4 * math.random()), c.sal} c.sal = "" end
    while c.cola and c.cola[1] and c.cola[1][1] <= os.clock() do c.pend = (c.pend or "") .. table.remove(c.cola, 1)[2] end
    c.sal, c.pend = c.pend or "", nil
    c.soltando = true
    c.vaciar(c)
    c.soltando = false
    c.pend, c.sal = c.sal, ""
    return
  end
  while #c.sal > 0 do
    local n, err = c.s:send(c.sal)
    if not n or n <= 0 then
      if err and err ~= socket.ERRORS.AGAIN then c.rota = true end
      return
    end
    c.sal = c.sal:sub(n + 1)
  end
end
local function leer(c)
  local trozos = {}
  while c.s:hasdata() do
    local d, err = c.s:receive(65536)
    if not d then if err ~= socket.ERRORS.AGAIN then c.rota = true end break end
    if #d == 0 then c.rota = true break end
    trozos[#trozos + 1] = d
  end
  if #trozos > 0 then c.ent = c.ent .. table.concat(trozos) end
end
local presentes = {}              -- (los que no son el anfitrion) quien mas esta conectado
-- En la web todo va directo por la sala: si se va el jugador 1, los demas siguen juntos. Al entrar en el mapa, cada uno saluda al resto
local abierto, saludado, enMapa = false, {}, {}
function D.seHanIdo() for n = 1, D.MAX do if not (PRESENTES and PRESENTES[n]) then saludado[n], enMapa[n] = nil, nil end end end
local function saludar()
  for n in pairs(PRESENTES or {}) do if n ~= D.yo and not saludado[n] then saludado[n] = true _enviar(n, "PH") end end
end
-- Cada saludo se contesta una vez ("PHr", que ya no se contesta): al entrar alguien, la pagina avisa primero sin el y luego con el,
-- y eso borra un saludo suyo recien llegado; sin la respuesta, uno de los dos se quedaba sin ver al otro
if WEB then manejar.H = function(de, d)
  enMapa[de] = true
  if d ~= "r" then saludado[de] = true _enviar(de, "PHr") end
end end
local function ruta(para)
  if WEB then return abierto and enMapa[para] and PRESENTES and PRESENTES[para] or nil end
  if D.yo == 1 then return conex[para] end
  return aServidor and (para == 1 or presentes[para]) and aServidor or nil
end
D.hay = function(n) return ruta(n) ~= nil end
function D.anfitrion()                    -- quien lleva el mapa: en la web, el primero de los que ya estan andando (no hace falta que este el jugador 1)
  if not WEB then return 1 end
  for n = 1, D.yo - 1 do if enMapa[n] and PRESENTES and PRESENTES[n] then return n end end
  return D.yo
end
local function mandar(para, tipo, datos)
  local c = ruta(para)
  if not c then return false end
  if WEB then _enviar(para, "P" .. tipo .. datos) return true end
  c.sal = c.sal .. string.char(48 + para, 48 + D.yo) .. tipo .. string.pack("<I4", #datos) .. datos
  vaciar(c)
  return true
end
D.mandar = mandar

local function procesar(c)
  local p = 1
  while #c.ent - p + 1 >= 7 do
    local largo = string.unpack("<I4", c.ent, p + 3)
    if #c.ent - p + 1 < 7 + largo then break end
    local para, de, tipo = c.ent:byte(p) - 48, c.ent:byte(p + 1) - 48, c.ent:sub(p + 2, p + 2)
    if tipo == "H" then
      c.num = de
      conex[de] = c
      log("Jugador %d conectado", de)
      D.avisarLista()
    elseif para == D.yo then
      local f = manejar[tipo]
      if f then f(de, c.ent:sub(p + 7, p + 6 + largo)) end
    elseif D.yo == 1 and conex[para] then
      conex[para].sal = conex[para].sal .. c.ent:sub(p, p + 6 + largo)
      vaciar(conex[para])
    end
    p = p + 7 + largo
  end
  if p > 1 then c.ent = c.ent:sub(p) end
end

function D.avisarLista()                  -- el anfitrion dice a todos quien esta
  local t = {}
  for n in pairs(conex) do t[#t + 1] = string.char(n) end
  for n in pairs(conex) do mandar(n, "L", table.concat(t)) end
end
manejar.L = function(_, d) presentes = {} for i = 1, #d do presentes[d:byte(i)] = true end end

local function atender(c) leer(c) procesar(c) vaciar(c) return not c.rota end
D.directos = {}
function D.red()
  while D.directos[1] do
    local m = table.remove(D.directos, 1)
    local f = manejar[m[2]:sub(2, 2)]
    if f and (ruta(m[1]) or m[2]:sub(2, 2) == "H") then f(m[1], m[2]:sub(3)) end
  end
  if WEB then if abierto then saludar() end return end
  if D.yo == 1 then
    if not servidor then return end
    while servidor:hasdata() do
      local s = servidor:accept()
      if not s then break end
      sinNombre[#sinNombre + 1] = nueva(s)
    end
    for i = #sinNombre, 1, -1 do
      local c = sinNombre[i]
      if not atender(c) or c.num then table.remove(sinNombre, i) end
    end
    for n, c in pairs(conex) do
      if not atender(c) then pcall(c.s.close, c.s) conex[n] = nil log("Jugador %d desconectado", n) D.avisarLista() end
    end
  elseif aServidor and not atender(aServidor) then
    pcall(aServidor.s.close, aServidor.s)
    aServidor = nil
    presentes = {}
    log("Se ha perdido la conexion con el anfitrion")
  end
end
function D.conectado() return abierto or servidor ~= nil or aServidor ~= nil end
function D.abrir()
  if WEB then abierto = true return true end
  if D.yo == 1 then
    local s = socket.tcp()
    local ok, err = s:bind(nil, D.puerto)
    if not ok then log("No se pudo abrir el puerto %d: %s", D.puerto, tostring(err)) return false end
    s:listen()
    servidor = s
    return true
  end
  local s = socket.tcp()
  local ok, err = s:connect(D.ip, D.puerto)
  if not ok then log("No se pudo conectar: %s", tostring(err)) return false end
  aServidor = nueva(s)
  mandar(1, "H", "")
  return true
end

-- ------------------------------------------------------------------ foto del juego (con los ceros comprimidos)
local function comprimir(s)
  local t, p, n = {}, 1, #s
  while p <= n do
    local a, b = s:find("%z%z%z%z%z%z%z%z%z%z%z%z%z%z%z%z+", p)
    if not a then a, b = n + 1, n end
    t[#t + 1] = string.pack("<I4I4", a - p, b - a + 1)
    t[#t + 1] = s:sub(p, a - 1)
    p = b + 1
  end
  return table.concat(t)
end
local function descomprimir(s)
  local t, p = {}, 1
  while p <= #s do
    local a, z = string.unpack("<I4I4", s, p)
    t[#t + 1] = s:sub(p + 8, p + 7 + a)
    t[#t + 1] = string.rep("\0", z)
    p = p + 8 + a
  end
  return table.concat(t)
end
D.comprimir, D.descomprimir = comprimir, descomprimir

-- ------------------------------------------------------------------ Pokemon
local TAM = 100
-- Quetzal guarda los Pokemon de otra manera (104 bytes, sin cifrar, los PS repartidos en tres bytes)
local QUETZAL
-- X: un juego hecho con pokeemerald-expansion moderna (Pokemon Murcia). Su ficha (MPPareja) dice donde esta lo que aqui hace falta
local X
local OA, OM, OP, R2, RM = 18, 20, 22, 33, 34    -- ordenes del combate: elegir accion, ataque y Pokemon.  Respuestas: dos valores, Pokemon elegido
local function comprobarJuego()
  if QUETZAL ~= nil or not GameID or GameID == "" then return end
  QUETZAL = GameID == "BPEE" and MPCompat.PosEnPartida == 0x470
  X = not QUETZAL and MPPareja or nil
  if QUETZAL then
    TAM = 104
    D.finCodigo = 0x300000
    D.menuEquipo = 0x203E9FC
  end
  if X then
    D.finCodigo, D.menuEquipo, D.claseReto = X.finCodigo, X.menuEquipo, X.claseReto
    OA, OM, OP, R2, RM = 17, 19, 21, 32, 33
  end
  D.TAM = TAM
end
local function psDe(s)                    -- puntos de salud
  if QUETZAL then return s:byte(0x24) | (s:byte(0x25) & 3) << 8 | (s:byte(0x23) >> 6) << 10 end
  return (string.unpack("<H", s, 0x57))
end
local function psMax(s) return (string.unpack("<H", s, QUETZAL and 0x5B or 0x59)) end
local function nivel(s) return s:byte(QUETZAL and 0x59 or 0x55) end
local function G() return gAddress[GameID] end
local function leerMon(dir) return emu:readRange(dir, TAM) end
local function ponerMon(dir, s)
  for i = 0, TAM // 4 - 1 do emu:write32(dir + i * 4, (string.unpack("<I4", s, i * 4 + 1))) end
end
-- el mismo Pokemon con otro entrenador original (si no, desobedece al no ser suyo)
local function cambiarEO(s, id, nombre)
  if QUETZAL then return s:sub(1, 4) .. string.pack("<I4", id) .. s:sub(9, 20) .. nombre .. s:sub(28) end
  local pers, ot = string.unpack("<I4I4", s)
  local x = ot ~ id
  local t = {string.pack("<I4I4", pers, id), s:sub(9, 20), nombre, s:sub(28, 32)}
  for i = 0, 11 do t[#t + 1] = string.pack("<I4", string.unpack("<I4", s, 33 + i * 4) ~ x) end
  t[#t + 1] = s:sub(81)
  return table.concat(t)
end
local function vale(s) return #s == TAM and (s:byte(20) & 6) == 2 and psDe(s) > 0 end
local function exper(s)        -- experiencia guardada en el bloque cifrado
  if QUETZAL then return (string.unpack("<I4", s, 0x2D)) end
  local pers, ot = string.unpack("<I4I4", s)
  local pos
  for j, v in ipairs(MPSubOrder[pers % 24]) do if v == 1 then pos = j - 1 end end
  local e = string.unpack("<I4", s, 33 + pos * 12 + 4) ~ pers ~ ot
  return X and e & 0x1FFFFF or e
end
-- (X) pone otra experiencia a un Pokemon del equipo: hay que descifrar su bloque, cambiarlo y rehacer la suma de comprobacion
local function ponerExp(d, nueva)
  local s = leerMon(d)
  local pers, ot = string.unpack("<I4I4", s)
  local k, w, pos, suma = pers ~ ot, {}, 0, 0
  for j, v in ipairs(MPSubOrder[pers % 24]) do if v == 1 then pos = j - 1 end end
  for i = 0, 11 do w[i] = string.unpack("<I4", s, 33 + i * 4) ~ k end
  w[pos * 3 + 1] = w[pos * 3 + 1] & ~0x1FFFFF | nueva & 0x1FFFFF
  for i = 0, 11 do suma = suma + (w[i] & 0xFFFF) + (w[i] >> 16) end
  emu:write16(d + 0x1C, suma & 0xFFFF)
  for i = 0, 11 do emu:write32(d + 0x20 + i * 4, w[i] ~ k) end
  return w[pos * 3] & 0x7FF                         -- la especie
end
local function miEO()
  local b = emu:read32(G().gSaveBlock2Ptr)
  return emu:read32(b + 10), emu:readRange(b, 7)
end
local function miEquipo()
  local t = {}
  for i = 0, 5 do t[i + 1] = leerMon(G().gParty + i * TAM) end
  return table.concat(t)
end
local function partir(s) local t = {} for i = 0, 5 do t[i + 1] = s:sub(i * TAM + 1, (i + 1) * TAM) end return t end
-- los primeros que pueden luchar: {puesto, datos}
local function elegidos(eq, tope)
  local t = {}
  for i, m in ipairs(eq) do if #t < tope and vale(m) then t[#t + 1] = {i, m} end end
  return t
end

-- ------------------------------------------------------------------ botones
-- Durante el combate el juego no lee los botones de la consola sino una casilla libre del cartucho que se escribe aqui:
-- asi los dos juegos reciben las mismas pulsaciones y el teclado de cada uno no se toca.
local lecturas
local function buscarLecturas()
  if lecturas then return end
  lecturas = {}
  local c = emu.memory.cart0
  if not D.casilla then                 -- 64 bytes sin usar (0xFF), buscando desde el final
    local libre64 = string.rep(string.char(255), 4096)
    for o = emu:romSize() - 0x2000, 0x200000, -0x1000 do
      if c:readRange(o, 4096) == libre64 then D.casilla = o + 2048 break end
    end
  end
  local tope = math.min(emu:romSize(), D.finCodigo or 0x200000)
  local bloque = 0x4000
  for o = 0, tope - bloque, bloque do
    local t, p = c:readRange(o, bloque), 1
    while true do
      p = t:find(string.char(0x30, 1, 0, 4), p, true)
      if not p then break end
      if (p - 1) % 4 == 0 then lecturas[#lecturas + 1] = o + p - 1 end
      p = p + 1
    end
  end
end
local function botones(k) emu.memory.cart0:write16(D.casilla, (~k) & 0x3FF) end
local function desviar(si)
  buscarLecturas()
  botones(0)
  for _, o in ipairs(lecturas) do emu.memory.cart0:write32(o, si and 0x8000000 + D.casilla or 0x4000130) end
end
D.desviar = desviar

-- ------------------------------------------------------------------ estado del combate
local fase = nil       -- nil, "pido" (A espera), "voy" (B espera la foto), "monta" (reto: se prepara el combate), "lucha"
local soyA, esperaDesde, propio, F, misPuestos, antes, sumas, trainer
local anfitrion        -- a quien he mandado mi equipo ("voy")
local recib = {}       -- A: los equipos que van llegando
local sinEl = {}       -- A: companeros que no pueden venir
local gente, rojos, azules = {}, {}, {}        -- quien lucha (A el primero), y de que lado
local clave            -- numero al azar de este combate: los mensajes de otro no cuentan
local buzon = {}       -- clave -> {[jugador] = {[fotograma] = {teclas, eleccion}}, z = {}}   (pueden llegar teclas antes que la foto)
local expAntes = {}    -- la experiencia de cada Pokemon al empezar
local cortes = {}      -- quien se ha ido a mitad
local reto             -- equipo contra equipo: {de = quien reta, ...}
local cont = 0
local quieto
local reparto
local mapaLucha        -- B: donde esta A luchando
local congelado        -- B: su propio combate, parado justo antes de empezar para entrar en el de A

local function libre()
  local g = G()
  if not QUETZAL and GameID:sub(1, 3) == "BPR" and emu:read8(0x203ADFA) > 1 then return false end      -- "Hagamos memoria...", al continuar la partida
  return g and IsInMenu() == 0 and emu:read8(g.gLockControls) == 0 and emu:read8(g.gScriptLoad) == 2 and LockFromScript == 0
end
function D.momento()                     -- (la pagina) apunta como esta el juego, para guardar la partida aparte. Solo andando por el mapa y sin nada a medias
  if fase or reto or D.activo or reparto or not D.suelto or not GameID or not G() or not libre() or emu:read8(G().gPlayerAvatar + 3) == 1 then return "no" end
  local f = io.open("momento", "wb")
  f:write(emu:saveStateBuffer(2)) f:close()
  return tostring(G().gMainCallback)
end
local function buscarQuieto()           -- una instruccion "bx lr": una funcion que no hace nada
  if quieto then return quieto end
  for a = 0x8000400, 0x8040000, 2 do if emu:read16(a) == 0x4770 then quieto = a + 1 return quieto end end
end

local ROTULO_PIE = "L + R + SELECT: no esperar"
local function rotulo(lineas)            -- texto a pantalla completa (solo con el juego detenido)
  if not LETRAS then return end
  local v = emu.memory.vram
  emu:write16(0x4000050, 0)
  emu:write16(0x4000000, 0x0403)
  emu:write16(0x4000020, 0x100) emu:write16(0x4000022, 0) emu:write16(0x4000024, 0) emu:write16(0x4000026, 0x100)
  emu:write32(0x4000028, 0) emu:write32(0x400002C, 0)
  if D.rotulado == lineas then return end
  D.rotulado = lineas
  for i = 0, 240 * 160 * 2 - 4, 4 do v:write32(i, 0x28002800) end
  for n, t in ipairs(lineas) do
    local cod = {}
    for _, c in utf8.codes(t) do cod[#cod + 1] = c end
    local x0, y0 = (240 - #cod * 6) // 2, 40 + (n - 1) * 18
    for i, c in ipairs(cod) do
      local g = LETRAS[c]
      if g then for y = 0, 10 do for x = 0, 5 do if g[y + 1] & (1 << x) ~= 0 then v:write16(((y0 + y) * 240 + x0 + (i - 1) * 6 + x) * 2, 0x7FFF) end end end end
    end
  end
end

-- dinero: el premio del combate llega tambien al companero
local function dineroDir()
  local g = G()
  local a, b = emu:read32(g.gSaveBlock1Ptr), emu:read32(g.gSaveBlock2Ptr)
  if QUETZAL then return a + 0x918, emu:read32(b + 0x2C) end
  if g.sGameVersion == "FRLG" then return a + 0x290, emu:read32(b + 0xF20) end
  if X then return a + 0x490, emu:read32(b + 0xAC) end
  return nil
end
local function dinero() local d, k = dineroDir() return d and emu:read32(d) ~ k end
local dineroAntes

local function deHistoria()
  -- clase de combate: 0, 4, 5, 7 = entrenador normal. En los demas (lideres, rival, jefes) hay un guion detras que da la medalla o
  -- sigue la historia: el companero tiene que hacerlo tambien, asi que para el no se marca como vencido
  if X then return emu:read8(X.param) & 0x50 ~= 0 or emu:read32(X.param + 12) ~= 0 end     -- seguir el guion / primer rival / guion de despues
  local modo = emu:read8(MPBattleAddress[GameID].opp - (QUETZAL and 4 or 2))
  return not (modo == 0 or modo == 4 or modo == 5 or modo == 7)
end
local function mapa() return emu:read16(emu:read32(G().gSaveBlock1Ptr) + (MPCompat.PosEnPartida or 0) + 4) end
-- Quetzal tiene tres regiones. Entrenadores: Hoenn desde 0, Johto desde 0x1000, Kanto desde 0x2000 (como en Rojo Fuego). Cada una tiene
-- su tabla y su trozo de la partida. En Kanto, los 13 primeros son lideres y Liga en otra dificultad: cuentan como el numero normal
local function numero(t)
  if QUETZAL and t >= 0x2000 and t <= 0x200C then return emu:read16(0x99A7776 + (t - 0x2000) * 2) end
  return t
end
local function claseCara(t)
  if X then local f = X.entr + t * 52 return emu:read8(f + 28), emu:read8(f + 32) end
  if not QUETZAL then
    local f = MPBattleAddress[GameID].trainers + t * 40
    return emu:read8(f + 1), emu:read8(f + 3)
  end
  local f = (t < 0x1000 and 0x851C23C or t < 0x2000 and 0x9996218 or 0x99A176C) + (t & 0xFFF) * 32
  return emu:read8(f + 16), emu:read8(f + 18)
end
-- El rival es otro entrenador segun el inicial (y en Quetzal segun seas chico o chica), y los lideres de Quetzal segun la dificultad.
-- Esto dice "quien es" de verdad, para reconocerlo aunque el numero cambie; nil: solo vale el numero
local function quienEs(t)
  if X then return nil end
  local clase, cara = claseCara(t)
  if QUETZAL then
    if t < 0x1000 and clase == 0x32 and (cara == 0x47 or cara == 0x48) then return "rival" end
    return (clase == 0x1F or clase == 0x20 or clase == 0x26 or t >= 0x1000 and clase == 0x49) and (t >> 12) * 256 + cara or nil
  end
  return clase == 0x51 and 1 or (clase == 0x59 or clase == 0x5A) and 2 or nil
end
local function mismoRival(t1, m1, t2, m2)
  t1, t2 = numero(t1), numero(t2)
  return t1 == t2 or m1 == m2 and quienEs(t1) ~= nil and quienEs(t1) == quienEs(t2)
end
local function marca(f)                   -- una marca de la partida
  local b = emu:read32(G().gSaveBlock1Ptr)
  if not QUETZAL then b = b + MPCoopFlags[G().sGameVersion].offset
  elseif f >= 0x2000 then b = b + 0x312C f = f - 0x2000
  elseif f >= 0x1000 then b = b + 0x2F2C f = f - 0x1000 end
  return emu:read8(b + f // 8) & 1 << f % 8 ~= 0
end
local function yaVencido(t) return marca(0x500 + numero(t)) end
-- La Liga se repite: al perder (o al acabarla) hay que volver a vencerlos a todos, pero el juego los sigue teniendo como vencidos de la
-- otra vez. Para ellos vale la marca propia de la Liga, que el juego borra al volver a empezar. Quien ya es campeon solo cuenta si esta
-- en la Liga: si ayuda desde lejos, su proxima Liga la juega entera
local LIGAS = {                           -- caras del Alto Mando, su marca, campeones y mapas (grupo y numeros)
  frlg = {clase = 0x57, caras = {0x70, 0x71, 0x72, 0x73}, marcas = {0x4B8, 0x4B9, 0x4BA, 0x4BB}, campeones = {438, 439, 440, 739, 740, 741}, mapas = {1, 75, 80}},
  [0] = {clase = 0x1F, caras = {0x24, 0x25, 0x26, 0x27}, marcas = {0x4FB, 0x4FC, 0x4FD, 0x4FE}, campeones = {335, 973}, mapas = {16, 0, 255}},
  [1] = {clase = 0x1F, caras = {0xCF, 0x81, 0xCD, 0xCE}, campeones = {0x10F9, 0x10FA, 0x1379, 0x137A}, mapas = {35, 14, 19}},
  [2] = {clase = 0x1F, caras = {0x13, 0x11, 0x10, 0x12}, marcas = {0x2121, 0x211C, 0x2119, 0x211F}, campeones = {0x21B6, 0x21B7, 0x21B8}, mapas = {36, 75, 80}},
}
local function yaHecho(t)                 -- si a mi ya no me queda este combate
  t = numero(t)
  local liga = not X and LIGAS[QUETZAL and t >> 12 or "frlg"]
  if not liga then return yaVencido(t) end
  local esCampeon, soyCampeon, sala = false, false, nil
  for _, c in ipairs(liga.campeones) do
    if c == t then esCampeon = true end
    if yaVencido(c) then soyCampeon = true end
  end
  if not esCampeon then
    local clase, cara = claseCara(t)
    for i, c in ipairs(liga.caras) do if clase == liga.clase and cara == c then sala = i end end
    if not sala then return yaVencido(t) end
    if liga.marcas then
      if marca(liga.marcas[sala]) then return true end
    elseif emu:read16(emu:read32(G().gSaveBlock1Ptr) + 0x3380) > sala then return true end     -- Johto: por que sala vas (variable 0x502A)
  end
  local m = mapa()
  local enLiga = m & 255 == liga.mapas[1] and m >> 8 >= liga.mapas[2] and m >> 8 <= liga.mapas[3]
  return soyCampeon and not enLiga
end

-- Combates de historia (rival, lideres, jefes) que B ya ha ganado ayudando a A. Cuando B llega a ese combate no se repite: el juego
-- sigue como si lo acabara de ganar (la escena, la medalla...). La pagina guarda esta lista a la vez que la partida.
local ganados                             -- lista de {id de la partida, entrenador, mapa}
local HECHOS = "hechos.txt"
local function misGanados()
  if ganados then return ganados end
  ganados = {}
  local f = WEB and io.open(HECHOS)
  if f then
    for l in f:lines() do
      local i, t, m = l:match("^(%d+) (%d+) (%d+)$")
      if i then ganados[#ganados + 1] = {tonumber(i), tonumber(t), tonumber(m)} end
    end
    f:close()
  end
  return ganados
end
local function apuntarGanados()
  local f = WEB and io.open(HECHOS, "w")
  if not f then return end
  for _, v in ipairs(ganados) do f:write(v[1], " ", v[2], " ", v[3], string.char(10)) end
  f:close()
end
local function yaGanado(t, m, quitar)
  local id = miEO()
  for i, v in ipairs(misGanados()) do
    if v[1] == id and mismoRival(v[2], v[3], t, m) then
      if quitar then table.remove(ganados, i) apuntarGanados() end
      return true
    end
  end
  return false
end

local function buz(c) buzon[c] = buzon[c] or {z = {}} return buzon[c] end
local function teclasDe(b, n) b[n] = b[n] or {} return b[n] end
local function empezar()
  dineroAntes = dinero()
  D.normal = not deHistoria()
  F = 0
  D.abandonado = false
  D.rivalNuevo()
  desviar(true)
  sumas, cortes, expAntes = {}, {}, {}
  for i = 0, 5 do
    local m = leerMon(G().gParty + i * TAM)
    if m:byte(20) & 2 ~= 0 then expAntes[(string.unpack("<I4", m))] = exper(m) end
  end
  buzon = {[clave] = buz(clave)}
  for _, n in ipairs(gente) do for i = 0, D.retardo - 1 do teclasDe(buzon[clave], n)[i] = {0, 0} end end
  D.activo = true
  fase = "lucha"
end

-- reparte los 6 huecos por turnos: {jugador, puesto en su equipo, datos}
local function repartir(lista, equipos)
  local t, tope, el = {}, (5 + #lista) // math.max(#lista, 1), {}
  for _, n in ipairs(lista) do el[n] = elegidos(partir(equipos[n]), tope) end
  for k = 1, tope do for _, n in ipairs(lista) do if el[n][k] and #t < 6 then t[#t + 1] = {n, el[n][k][1], el[n][k][2]} end end end
  return t
end
local function conAlguno(lista, equipos)       -- quita a quien no tiene Pokemon para luchar
  local t = {}
  for _, n in ipairs(lista) do if #elegidos(partir(equipos[n]), 1) > 0 then t[#t + 1] = n elseif n ~= D.yo then mandar(n, "X", "") end end
  return t
end
local function ponerEquipo(dir, t, id, nombre)
  for i = 0, 5 do
    local e = t[i + 1]
    ponerMon(dir + i * TAM, not e and string.rep("\0", TAM) or (e[1] == D.yo or not id) and e[3] or cambiarEO(e[3], id, nombre))
  end
end
local function duenosDe(t) local s = {} for i = 1, 6 do s[i] = string.char(t[i] and t[i][1] or 0) end return table.concat(s) end
local function puestosDe(t, n)
  local s = {}
  for i, e in ipairs(t) do if e[1] == n then s[#s + 1] = string.char(i - 1, e[2]) end end
  return table.concat(s)
end
local function ponerGente(s)                   -- s: jugador, lado, jugador, lado...
  gente, rojos, azules = {}, {}, {}
  for i = 1, #s, 2 do
    local n = s:byte(i)
    gente[#gente + 1] = n
    local l = s:sub(i + 1, i + 1) == "a" and azules or rojos
    l[#l + 1] = n
  end
end
local function mandarFoto(tr, ta, s)
  clave = math.random(1, 0x7FFFFFFF)
  ponerGente(s)
  local foto = emu:saveStateBuffer(0)
  local z = comprimir(foto)
  log("Foto: %d KB (%d comprimida)", #foto // 1024, #z // 1024)
  for _, n in ipairs(gente) do
    if n ~= D.yo then mandar(n, "F", string.pack("<I4BHBs1s1s1s1s1", clave, reto and 1 or 0, trainer, D.retardo, s, duenosDe(tr), duenosDe(ta), puestosDe(tr, n), reto and reto.caras or "") .. z) end
  end
  emu:loadStateBuffer(foto, 0)
  soyA = true
  D.apuntarDuenos(duenosDe(tr), duenosDe(ta))
end

manejar.E = function(de, datos)
  if fase == "pido" and D.equipoDe(de) == D.equipoDe(D.yo) then recib[de] = datos
  elseif reto and reto.de == D.yo and reto.pide[de] == false then reto.pide[de] = datos
  else mandar(de, "X", "") end                 -- ya no hace falta
end

-- A: ya estan los equipos
local function montar()
  local g, a = G(), MPBattleAddress[GameID]
  local id, nombre = miEO()
  local l = {D.yo}
  for n = 1, D.MAX do if recib[n] then l[#l + 1] = n end end
  recib[D.yo] = miEquipo()
  l = conAlguno(l, recib)
  if #l < 2 or l[1] ~= D.yo then D.solo("no hay Pokemon para todos") return end
  antes = partir(recib[D.yo])
  local t, s = repartir(l, recib), {}
  for i, n in ipairs(l) do s[i] = string.char(n) .. "r" end
  for _, n in ipairs(D.companeros()) do if not recib[n] then mandar(n, "X", "") end end
  ponerEquipo(g.gParty, t, id, nombre)
  emu:write8(g.gPartyCount, #t)
  misPuestos = puestosDe(t, D.yo)
  if not X then ponerEquipo(g.gEnemyParty, {}) end              -- (la expansion ya ha creado el equipo rival antes de este momento)
  emu:write32(g.gBattleTypeFlags, emu:read32(g.gBattleTypeFlags) | 1)
  emu:write32(g.gMainCallback, a.initbattle + 1)
  trainer = emu:read16(a.opp)
  recib = {}
  mandarFoto(t, {}, table.concat(s))
  empezar()
end

-- B: A empieza un combate
-- ------------------------------------------------------------------ juegos distintos (aleatorios) en la pareja
-- El lanzador deja una huella de cada trozo de 1 KB del juego. Al conectarse, los companeros se comparan las huellas y se mandan los
-- trozos que no coinciden. En el combate de A, B usa prestados los trozos de A; al acabar vuelve a los suyos.
local TROZO = 1024
local huellas
local enviada, prestados, repetida = {}, {}, {}   -- por jugador. prestados: lista de {posicion, valor de A}
local function misHuellas()
  if huellas == nil then
    local f = D.huellas and io.open(D.huellas, "rb")
    huellas = f and f:read("a") or ""
    if f then f:close() end
  end
  return huellas
end
local function presentarse(n)
  if not D.hay(n) then enviada[n], repetida[n] = nil, nil return end
  if enviada[n] then return end
  enviada[n] = true
  compat[n], prestados[n] = nil, nil
  mandar(n, "R", string.pack("<I4s1s1", emu:romSize(), GameID, D.crc()) .. misHuellas())
end
manejar.R = function(de, d)
  local tam, juego, crc, p = string.unpack("<I4s1s1", d)
  if not enviada[de] then presentarse(de)
  elseif prestados[de] == nil and not repetida[de] then        -- la mia se perdio (aun no tenia el juego abierto): otra vez, una sola
    repetida[de], enviada[de] = true, nil
    presentarse(de)
  end
  if crc == D.crc() then compat[de], prestados[de] = true, {} return end
  local suyas, mias = d:sub(p), misHuellas()
  if juego ~= GameID or tam ~= emu:romSize() or #suyas ~= #mias or #mias == 0 then
    compat[de] = false
    log("Tu companero tiene un juego distinto: en los combates ireis cada uno por su lado")
    return
  end
  local t, n, c = {}, 0, emu.memory.cart0
  for k = 0, #mias // 4 - 1 do
    if mias:sub(k * 4 + 1, k * 4 + 4) ~= suyas:sub(k * 4 + 1, k * 4 + 4) then
      n = n + 1
      if n > 2048 then break end
      t[n] = string.pack("<I4", k * TROZO) .. c:readRange(k * TROZO, TROZO)
    end
  end
  if n > 2048 then compat[de] = false log("Los dos juegos se parecen demasiado poco") return end
  mandar(de, "B", table.concat(t))
end
manejar.B = function(de, d)
  local t, c = {}, emu.memory.cart0
  for p = 1, #d, TROZO + 4 do
    local o = string.unpack("<I4", d, p)
    local mio = c:readRange(o, TROZO)
    for k = 0, TROZO - 4, 4 do
      local a = string.unpack("<I4", d, p + 4 + k)
      if a ~= string.unpack("<I4", mio, k + 1) then t[#t + 1] = {o + k, a} end
    end
  end
  prestados[de] = t
  compat[de] = true
  log("Juegos distintos pero compatibles: %d diferencias", #t)
end
local devolver
local function prestar(n)
  local prestado = prestados[n]
  if not prestado or #prestado == 0 then return end
  local c, v = emu.memory.cart0, {}
  for i, w in ipairs(prestado) do v[i] = {w[1], c:read32(w[1])} c:write32(w[1], w[2]) end
  devolver = v
end
local function devolverJuego()
  if D.habsDevolver then D.habsDevolver() end
  if not devolver then return end
  local c = emu.memory.cart0
  for _, w in ipairs(devolver) do c:write32(w[1], w[2]) end
  devolver = nil
end
D.prestar, D.devolverJuego = prestar, devolverJuego

-- los dos empiezan un combate a la vez: B deja el suyo parado y entra en el de A
local function unirse(de)
  for n in pairs(recib) do mandar(n, "X", "") end          -- los que venian al mio
  recib, anfitrion = {}, de
  local g, a = G(), MPBattleAddress[GameID]
  congelado = {opp = emu:read16(a.opp), opp2 = emu:read16(a.opp + 2), mapa = mapa(), historia = deHistoria()}
  emu:write32(g.gMainCallback, a.initbattle + 1)
  propio = emu:saveStateBuffer(0)
  emu:write32(g.gMainCallback, quieto)
  fase, D.rotulado = "voy", nil
  mandar(de, "E", miEquipo())
  log("Los dos empezais un combate a la vez: entras en el de tu companero")
end
local function descongelar()             -- A ya no esta: sigue con el suyo
  fase, propio, D.antesCb = nil, nil, nil
  if congelado then congelado = nil emu:write32(G().gMainCallback, MPBattleAddress[GameID].initbattle + 1) end
end
manejar.P = function(de)
  if D.equipoDe(de) ~= D.equipoDe(D.yo) then return end
  if compat[de] == false then mandar(de, "N", "") return end
  if not compat[de] then return end                                     -- aun no se sabe: A vuelve a preguntar
  if fase == "pido" and D.yo > de then unirse(de) return end
  if fase then return end
  if WEB and D.juntos == false then mandar(de, "N", "q") return end
  if WEB then                                    -- se pregunta primero; la pagina contesta con D.unirme
    if not D.pregunta then D.pregunta = de _log("@unirse " .. de) end
    if D.pregunta ~= de then mandar(de, "N", "q") end            -- ya tiene otra pregunta abierta
    return
  end
  fase, anfitrion, propio = "voy", de, nil
end
function D.unirme(si)                            -- (la pagina) la respuesta a "¿te unes al combate?"
  local de = D.pregunta
  D.pregunta = nil
  if not de then return end
  if not si or fase or not ruta(de) then mandar(de, "N", "q") return end
  fase, anfitrion, propio = "voy", de, nil
  mandar(de, "Q", "")
end
manejar.Q = function(de) if fase == "pido" and D.acepta then D.acepta[de] = true end end          -- ha dicho que si: ya no se le deja de esperar
function D.sinPregunta() if D.pregunta then D.pregunta = nil if WEB then _log("@unirsefin") end end end
manejar.N = function(de, d)
  if reto and reto.de == D.yo and reto.pide[de] == false then
    reto.pide[de] = "no"
    if WEB then _log("@retono " .. de) end
  elseif fase == "pido" and not sinEl[de] then
    sinEl[de] = true
    if WEB and d == "q" then _log("@unirseno " .. de) end
  end
end
function D.crc()
  if not D.crcJuego then
    D.crcJuego = D.archivo or (MPCompat.Crc and MPCompat.Crc()) or ""
  end
  return D.crcJuego
end
manejar.X = function(de)                 -- A sigue sin mi
  if D.pregunta == de then D.sinPregunta() end
  if fase == "voy" and anfitrion == de then descongelar() end
  if reto and reto.de == de then
    reto = nil
    if WEB then _log("@retofin") _log("@aviso Se ha cancelado el combate entre equipos.") end
  end
end
manejar.F = function(de, datos)
  if fase ~= "voy" or de ~= anfitrion then return end
  local p, esReto, quienes, dr, da, caras
  clave, esReto, trainer, D.retardo, quienes, dr, da, misPuestos, caras, p = string.unpack("<I4BHBs1s1s1s1s1", datos)
  ponerGente(quienes)
  if D.habsPrestar then D.habsPrestar(de) end           -- Cápsula Maestra: las habilidades de quien monta el combate
  if esReto == 0 then prestar(de) end
  emu:loadStateBuffer(descomprimir(datos:sub(p)), 0)
  soyA = false
  D.apuntarDuenos(dr, da)
  if esReto == 1 then D.ponerLado(caras) end
  empezar()
  if esReto == 1 then D.empezarReto() return end
  local c = congelado
  mapaLucha = mapa()
  if c then c.mismo = mismoRival(trainer, mapaLucha, c.opp, c.mapa) end
end
manejar.T = function(de, datos)
  local c, f, k, e = string.unpack("<I4I4HH", datos)
  if c == clave and cortes[de] then return end
  teclasDe(buz(c), de)[f] = {k, e}
end
manejar.S = function(de, datos)
  local c, f, s = string.unpack("<I4I4I4", datos)
  if fase ~= "lucha" or c ~= clave then return end
  if sumas[f] and sumas[f] ~= s then
    D.fallos = (D.fallos or 0) + 1
    log("AVISO: los combates no coinciden (fotograma %d, con %d)", f, de)
  end
end
-- Alguien se ha ido a mitad. Para que a todos les siga saliendo lo mismo, los que quedan se pasan las ultimas teclas que les llegaron de esa
-- persona; a partir de ahi cuenta como que no pulsa nada, y sus Pokemon los lleva otro de su equipo
local function seFue(x)
  if cortes[x] then return end
  cortes[x] = true
  local t = {}
  for f, v in pairs(teclasDe(buzon[clave], x)) do t[#t + 1] = string.pack("<I4HH", f, v[1], v[2]) end
  local d = string.pack("<I4B", clave, x) .. table.concat(t)
  for _, n in ipairs(gente) do if n ~= D.yo and not cortes[n] then mandar(n, "Z", d) end end
  log("El jugador %d se ha ido: el combate sigue sin el", x)
end
manejar.Z = function(de, datos)
  local c, x, p = string.unpack("<I4B", datos)
  local b = buz(c)
  if x ~= D.yo then
    local t = teclasDe(b, x)
    while p <= #datos do
      local f, k, e
      f, k, e, p = string.unpack("<I4HH", datos, p)
      t[f] = t[f] or {k, e}
    end
    b.z[x] = b.z[x] or {}
    b.z[x][de] = true
  end
  if fase == "lucha" and c == clave then seFue(x == D.yo and de or x) end
end
local function hayTeclas(n)
  if buzon[clave][n][F] then return true end
  if not cortes[n] then return false end
  for _, m in ipairs(gente) do if m ~= D.yo and not cortes[m] and not (buzon[clave].z[n] or {})[m] then return false end end
  buzon[clave][n][F] = {0, 0}
  return true
end
local reloj = os.clock
local function esperarTeclas(n)
  local t0 = reloj()
  while not hayTeclas(n) do
    D.red()
    if WEB and not hayTeclas(n) then coroutine.yield() end               -- navegador: deja que lleguen los mensajes
    local tarde = reloj() - t0 > 15
    if not cortes[n] then if tarde or not ruta(n) then seFue(n) t0 = reloj() end
    else for _, m in ipairs(gente) do if m ~= D.yo and not cortes[m] and (tarde or not ruta(m)) and not (buzon[clave].z[n] or {})[m] then seFue(m) end end end
  end
end

-- A sigue solo (el companero no esta o no puede)
function D.solo(porque)
  if fase ~= "pido" then return end
  fase = nil
  D.saltar = true
  emu:write32(G().gMainCallback, MPBattleAddress[GameID].initbattle + 1)
  recib = {}
  for n = 1, D.MAX do if n ~= D.yo and D.equipoDe(n) == D.equipoDe(D.yo) and D.hay(n) then mandar(n, "X", "") end end
  log("Combate en solitario: %s", tostring(porque))
end

-- el rival lleva siempre 2, 4 o 6: si son impares se repite el primero, justo antes del ultimo (que suele ser el mas fuerte)
local rivalVisto
local function completarRival()
  local g = G()
  if emu:read32(g.gMainCallback) == MPBattleAddress[GameID].initbattle + 1 then return end   -- aun se esta creando el equipo rival
  if emu:read8(g.gMainCallback + 0x435) & 2 == 0 then return end                             -- gMain.inBattle: se pone al acabar de crearlo
  local uno = leerMon(g.gEnemyParty)
  if not vale(uno) or psMax(uno) == 0 then return end
  rivalVisto = true
  local n = 1
  while n < 6 and psMax(leerMon(g.gEnemyParty + n * TAM)) > 0 do n = n + 1 end
  D.rivales = n
  if n % 2 == 0 then return end
  local fin = g.gEnemyParty + (n - 1) * TAM
  ponerMon(fin + TAM, leerMon(fin))
  ponerMon(fin, uno)
  if (QUETZAL or X) and emu:read8(g.gEnemyPartyCount) == n then emu:write8(g.gEnemyPartyCount, n + 1) end
  log("El rival tenia %d Pokemon: ahora tiene %d", n, n + 1)
end

function D.rivalNuevo() rivalVisto = false end

-- Quien lleva cada Pokemon del campo. Con uno o dos en el equipo, cada uno su sitio; con mas, el dueno del Pokemon que esta luchando
local duenos, duenosA, lleva = {}, {}, {}
local vuelto, solos = false, false             -- (reto) vuelto: soy del equipo azul y mis luchadores son el 1 y el 3.  solos: es de uno contra uno
local function mio(b) return (b % 2 == 0) ~= vuelto end
local function heredero(n)
  if not cortes[n] then return n end
  for _, l in ipairs({rojos, azules}) do
    local mio, otro
    for _, m in ipairs(l) do if m == n then mio = true elseif not cortes[m] then otro = otro or m end end
    if mio then return otro end
  end
end
local function indices() return X and X.indices or G().gBattleControllerExecFlags + 6 end          -- gBattlerPartyIndexes
local function indice(b) if X then return emu:read8(X.indices + b) end return emu:read16(indices() + b * 2) end
local function quienLleva(b)
  local l, g = mio(b) and rojos or azules, G()
  if #l < 3 and not solos then return heredero(l[#l == 2 and b // 2 + 1 or 1] or 0) end
  if IsInMenu() ~= 3 then                                                        -- (en la pantalla del equipo el orden cambia)
    local i = indice(b)
    local n = i < 6 and (mio(b) and duenos or duenosA)[emu:read32((mio(b) and g.gParty or g.gEnemyParty) + i * TAM)]
    if n then lleva[b] = n end
  end
  return heredero(lleva[b] or l[1])
end
D.quienLleva = quienLleva
-- numero del jugador que maneja ahora, 0 = cualquiera
local function turno()
  local g = G()
  local enCombate = emu:read32(g.gMainCallback) & ~1 == g.BattleMainCB2 & ~1
  if enCombate and emu:read32(g.gBattleMainFunc) & ~1 ~= g.HandleTurnActionSelectionState & ~1 then return 0 end
  local k = vuelto and 1 or 0
  local e = emu:read32(g.gBattleControllerExecFlags) >> k & 5
  return e == 1 and quienLleva(k) or e == 4 and quienLleva(k + 2) or 0
end
D.turno = turno

-- Que Pokemon del banquillo puede sacar q: los suyos. Si son tres o mas en el equipo, tambien los de un companero que no tiene ninguno
-- luchando. Si no le queda ninguno, cualquiera.   banco: {[i] = dueno}, enCampo: {[dueno] = true}
local function permitidos(q, lado, banco, enCampo)
  local t, hay = {}, false
  for i, d in pairs(banco) do if d == q or #lado > 2 and not enCampo[d] then t[i] = true hay = true end end
  return hay and t or banco
end
-- en la pantalla del equipo no se puede sacar a un Pokemon del companero
local function filtrar(k, q)
  if q == 0 or k & 1 == 0 or IsInMenu() ~= 3 then return k end
  local g = G()
  local puesto = emu:read8((D.menuEquipo or 0x203B0A0) + 9)
  if puesto > 5 then return k end
  local function de(i) return heredero(duenos[emu:read32(g.gParty + i * TAM)] or 0) end
  if de(puesto) == q or not de(puesto) then return k end
  local banco, campo = {}, {}
  for i = 0, 5 do
    if de(i) and psDe(leerMon(g.gParty + i * TAM)) > 0 then if i < (solos and 1 or 2) then campo[de(i)] = true else banco[i] = de(i) end end
  end
  return (puesto < (solos and 1 or 2) or not next(banco) or permitidos(q, rojos, banco, campo)[puesto]) and k or k & ~1
end
function D.esMio(pers) return duenos[pers] == D.yo end
function D.soyA() return soyA end
function D.apuntarDuenos(dr, da)
  duenos, duenosA, lleva = {}, {}, {}
  for i = 0, 5 do
    if dr:byte(i + 1) > 0 then duenos[emu:read32(G().gParty + i * TAM)] = dr:byte(i + 1) end
    if da:byte(i + 1) > 0 then duenosA[emu:read32(G().gEnemyParty + i * TAM)] = da:byte(i + 1) end
  end
end

local function suma()
  local g = G()
  local s = emu:read32(g.gMainCallback)
  for i = 0, 5 do
    for _, o in ipairs(QUETZAL and {0x20, 0x24, 0x58} or {0x54}) do
      s = (s * 31 + emu:read32(g.gParty + i * TAM + o) + emu:read32(g.gEnemyParty + i * TAM + o)) & 0xFFFFFFFF
    end
  end
  return (s * 31 + emu:read32(X and X.rng or g.gSaveBlock1Ptr - 8)) & 0xFFFFFFFF
end

-- Quetzal: se le pide al propio juego que haga las cuentas (limite de nivel, nivel, estadisticas y entrenador vencido).
-- Durante un fotograma, en vez de su funcion principal se ejecuta una lista de llamadas a funciones suyas.
local function llamar(lista)             -- lista: {funcion, parametro, donde guardar el resultado}
  local g, c = G(), emu.memory.cart0
  local o = (D.casilla & ~0xFFF) + 0x100
  local cod, lit = {0xB500}, {}
  local function L(r, v) lit[#lit + 1] = {#cod + 1, r, v} cod[#cod + 1] = 0 end
  local saltos = {}
  for _, f in ipairs(lista) do
    L(0, f[2] or 0)
    L(3, f[1] | 1)
    saltos[#saltos + 1] = #cod + 1
    cod[#cod + 1] = 0 cod[#cod + 1] = 0
    if f[3] then L(1, f[3]) cod[#cod + 1] = 0x6008 end          -- str r0,[r1]
  end
  L(0, emu:read32(g.gMainCallback)) L(1, g.gMainCallback)
  cod[#cod + 1] = 0x6008
  cod[#cod + 1] = 0xBC01 cod[#cod + 1] = 0x4700                  -- pop {r0}  bx r0
  local tramp = #cod + 1
  cod[#cod + 1] = 0x4718                                         -- bx r3
  if #cod % 2 == 1 then cod[#cod + 1] = 0 end
  for _, p in ipairs(saltos) do
    local d = (tramp - p) * 2 - 4
    cod[p], cod[p + 1] = 0xF000 | ((d >> 12) & 0x7FF), 0xF800 | ((d >> 1) & 0x7FF)
  end
  for i, l in ipairs(lit) do
    local dir = (#cod + (i - 1) * 2) * 2
    cod[l[1]] = 0x4800 | l[2] << 8 | (dir - (((l[1] - 1) * 2 + 4) & ~3)) // 4
  end
  for i, h in ipairs(cod) do c:write16(o + (i - 1) * 2, h) end
  for i, l in ipairs(lit) do c:write32(o + #cod * 2 + (i - 1) * 4, l[3]) end
  emu:write32(g.gMainCallback, 0x8000000 + o + 1)
end
function D.repartoQuetzal(n, mejor, ganado, vencido)
  reparto = {n = n, mejor = mejor, ganado = ganado, vencido = vencido, paso = 1, espera = 10}
end
local function seguirReparto()
  if not reparto then return end
  local g, r = G(), reparto
  if r.espera > 0 then r.espera = r.espera - 1 return end
  if IsInMenu() ~= 0 and not r.ya then return end
  local NOTA = g.gBuffer1 + 0xF8
  if r.paso == 1 and X then r.paso = 2 end                       -- (sin limite de nivel)
  if r.paso == 1 then
    llamar({{0x8292408, 0, NOTA}})                                -- limite de nivel de la partida
    r.paso, r.espera = 2, 3
  elseif r.paso == 2 then
    local tope = X and 100 or math.min(emu:read32(NOTA) & 0xFF, 100)
    local lista = {}
    for i = 1, r.n do
      local d = g.gParty + (i - 1) * TAM
      local m = leerMon(d)
      local falta = r.mejor - (r.ganado[i] or 0)
      if falta > 0 and (m:byte(20) & 6) == 2 and nivel(m) < tope and X then
        local ahora = exper(m)
        local especie = ponerExp(d, ahora)
        local curva = emu:read8(X.especies + especie * 264 + 21)
        local maximo = emu:read32(X.expTablas + (curva * 101 + tope) * 4)
        if curva < 8 and maximo > ahora then
          ponerExp(d, math.min(ahora + falta, maximo))
          lista[#lista + 1] = {X.calcular, d}                     -- recalcula nivel y estadisticas
        end
      elseif falta > 0 and (m:byte(20) & 6) == 2 and nivel(m) < tope then
        local especie = string.unpack("<H", m, 0x29)
        local curva = emu:read8(g.gSpeciesInfo + especie * 36 + 0x15)
        local maximo = emu:read32(g.gExperienceTables + curva * 404 + tope * 4)
        local ahora = exper(m)
        if curva < 6 and maximo > ahora then
          emu:write32(d + 0x2C, math.min(ahora + falta, maximo))
          lista[#lista + 1] = {0x809D71C, d}                      -- recalcula nivel y estadisticas
        end
      end
    end
    if r.vencido then
      emu:write16(MPBattleAddress[GameID].opp, r.vencido)
      emu:write16(MPBattleAddress[GameID].opp + 2, 0)
      lista[#lista + 1] = {0x8106980}                             -- entrenador vencido
    end
    if #lista > 0 then llamar(lista) end
    r.paso, r.espera = 3, 3
  else
    log("Experiencia repartida")
    reparto = nil
  end
end

-- un combate contra un entrenador normal (doble o no). En la expansion ya viene marcado quien lleva el combate (BATTLE_TYPE_IS_MASTER)
local function esEntrenador() return emu:read32(G().gBattleTypeFlags) & (X and ~5 or ~1) == 8 end
local function pedir()
  fase, esperaDesde, D.rotulado, recib, sinEl = "pido", cont, nil, {}, {}
  D.acepta = {}
  D.sinPregunta()
  for _, n in ipairs(D.companeros()) do mandar(n, "P", "") end
end
-- B iba a empezar otro combate a la vez: vuelve a ese momento. Si era el mismo rival, ya cuenta como hecho para los dos
local function seguirMio()
  local g, a, c = G(), MPBattleAddress[GameID], congelado
  emu:write16(a.opp, c.opp) emu:write16(a.opp + 2, c.opp2)
  local puede = false
  for i = 0, 5 do puede = puede or vale(leerMon(g.gParty + i * TAM)) end
  fase, congelado, D.antesCb = nil, nil, nil
  if c.mismo or not puede then
    emu:write8(a.outcome, c.mismo and c.resultado or 2)
    emu:write32(g.gMainCallback, emu:read32(g.gMainCallback + 4))          -- gMain.savedCallback: lo que hace el juego al acabar el combate
    log("Era el mismo rival: cuenta para los dos")
  elseif #D.companeros() > 0 then pedir()                                   -- era otro: ahora les toca a los demas entrar en el mio
  else emu:write32(g.gMainCallback, a.initbattle + 1) end
end

-- fin: cada uno recupera lo suyo
local function terminar()
  local g = G()
  local resultado = emu:read8(MPBattleAddress[GameID].outcome)
  local luchado = partir(miEquipo())
  local premio = dineroAntes and resultado == 1 and dinero() - dineroAntes or 0
  local base, id, nombre
  if soyA then
    base = antes
  else
    desviar(false)
    devolverJuego()
    emu:loadStateBuffer(propio, 0)
    if congelado then emu:write32(g.gMainCallback, quieto) congelado.resultado = resultado end
    base = partir(miEquipo())
    if premio > 0 then
      local d, k = dineroDir()
      emu:write32(d, math.min(dinero() + premio, 999999) ~ k)
    end
  end
  local mejor = 0
  local ganado = {}
  for i = 1, #misPuestos, 2 do
    local hueco, puesto = misPuestos:byte(i) + 1, misPuestos:byte(i + 1)
    -- dentro del combate el orden puede cambiar: se busca por su numero de personalidad
    local viejo = base[puesto]
    local pers, ot = string.unpack("<I4I4", viejo)
    for _, m in ipairs(luchado) do
      if string.unpack("<I4", m) == pers and (m:byte(20) & 2) ~= 0 then
        if not soyA then m = cambiarEO(m, ot, viejo:sub(21, 27)) end
        ganado[puesto] = exper(m) - exper(viejo)
        mejor = math.max(mejor, ganado[puesto])
        base[puesto] = m
        break
      end
    end
  end
  if #rojos > 2 then                       -- con tres o mas, quien no ha llegado a salir gana lo mismo que el resto
    for _, m in ipairs(luchado) do
      local e = expAntes[(string.unpack("<I4", m))]
      if e and m:byte(20) & 2 ~= 0 then mejor = math.max(mejor, exper(m) - e) end
    end
  end
  local n = 0
  for i = 1, 6 do
    ponerMon(g.gParty + (i - 1) * TAM, base[i])
    if (base[i]:byte(20) & 2) ~= 0 then n = i end
  end
  emu:write8(g.gPartyCount, n)
  -- todo el equipo gana la misma experiencia que el que mas ha ganado
  if QUETZAL or X then
    D.repartoQuetzal(n, mejor, ganado, QUETZAL and not soyA and resultado == 1 and D.normal and not (congelado and congelado.mismo) and trainer or nil)
    reparto.ya = congelado
  elseif mejor > 0 then
    for i = 1, n do
      local falta = mejor - (ganado[i] or 0)
      if falta > 0 and (base[i]:byte(20) & 4) == 0 then
        local ok, e = pcall(MPCoopGiveExp, g.gParty + (i - 1) * TAM, falta)
        if not ok then log("Experiencia: %s", tostring(e)) end
      end
    end
  end
  if not QUETZAL and not soyA and resultado == 1 and D.normal then    -- B: el entrenador tambien cuenta como vencido
    local f = MPCoopFlags[g.sGameVersion]
    local d = emu:read32(g.gSaveBlock1Ptr) + f.offset + (f.first + trainer) // 8
    emu:write8(d, emu:read8(d) | (1 << ((f.first + trainer) % 8)))
  end
  if not soyA and resultado == 1 and not D.normal and not (congelado and congelado.mismo) and not yaHecho(trainer) and not yaGanado(trainer, mapaLucha) then
    ganados[#ganados + 1] = {(miEO()), trainer, mapaLucha}
    apuntarGanados()
    log("Este combate de la historia tambien cuenta para ti")
  end
  log("Fin del combate (resultado %d). Experiencia para el resto: %d", resultado, mejor)
  desviar(false)
  D.activo, fase, propio, antes = false, congelado and "sigo" or nil, nil, nil
  D.ultimo = resultado
end

-- ------------------------------------------------------------------ cada fotograma
local aplicar = 0
function D.fotograma()
  cont = cont + 1
  D.red()
  local g = G()
  if not g or not MPBattleAddress or not MPBattleAddress[GameID] then return end
  comprobarJuego()
  seguirReparto()
  if D.trato then D.mirarTrato() end
  local a = MPBattleAddress[GameID]
  if fase == "lucha" then
    if F > 60 and IsInMenu() == 0 and not D.reto then terminar() return end      -- de vuelta en el mapa
    if not rivalVisto and F < 600 and not D.reto then completarRival() end
    local b, ahora, orden = buzon[clave], D.pulsadas and D.pulsadas() or emu:getKeys(), D.orden or 0
    if D.cuidarAliado then ahora = D.cuidarAliado(ahora, F, b[D.yo]) end
    D.orden = nil
    b[D.yo][F + D.retardo] = {ahora, orden}
    local d = string.pack("<I4I4HH", clave, F + D.retardo, ahora, orden)
    for _, n in ipairs(gente) do if n ~= D.yo and not cortes[n] then mandar(n, "T", d) end end
    if F % 60 == 30 then
      sumas[F] = suma()
      for _, n in ipairs(gente) do if n ~= D.yo and not cortes[n] then mandar(n, "S", string.pack("<I4I4I4", clave, F, sumas[F])) end end
    end
    for _, n in ipairs(gente) do if n ~= D.yo then esperarTeclas(n) end end
    local k = 0
    for _, n in ipairs(rojos) do k = k | b[n][F][1] end
    if D.reto and D.llevarReto(b, F) then return end
    local q = turno() or 0
    aplicar = filtrar(q > 0 and b[q][F][1] or k, q)
    botones(aplicar)
    for _, n in ipairs(gente) do b[n][F - 300] = nil end
    sumas[F - 600] = nil
    F = F + 1
    D.F = F
    return
  end
  if fase == "monta" then                 -- (al hacer la foto, sigue ya con el primer fotograma, como los demas)
    D.montarReto()
    if fase == "lucha" then return D.fotograma() end
    return
  end
  if cont % 60 == 0 then for n = 1, D.MAX do if n ~= D.yo then if D.equipoDe(n) == D.equipoDe(D.yo) then presentarse(n) else enviada[n] = nil end end end end
  if reto then D.mirarReto() end
  if D.pregunta and cont % 60 == 0 and not ruta(D.pregunta) then D.sinPregunta() end
  local cb = emu:read32(g.gMainCallback)
  if (not fase or fase == "voy" and not propio) and cb == a.initbattle + 1 and D.antesCb ~= cb and esEntrenador() and deHistoria()
    and yaGanado(emu:read16(a.opp), mapa(), true) then
    emu:write8(a.outcome, 1)
    emu:write32(g.gMainCallback, emu:read32(g.gMainCallback + 4))          -- gMain.savedCallback: lo que hace el juego al acabar el combate
    log("A este rival ya lo ganasteis juntos: sigue la historia")
    if WEB then _log("@aviso A este rival ya lo ganasteis juntos: no hay que repetir el combate.") end
  elseif not fase and cb == a.initbattle + 1 and D.antesCb ~= cb then
    if D.saltar then D.saltar = false
    elseif esEntrenador() and #D.companeros() > 0 and D.juntos ~= false and buscarQuieto() then
      emu:write32(g.gMainCallback, quieto)
      pedir()
      log("Esperando a tu equipo para el combate...")
    end
  elseif fase == "pido" then
    rotulo(D.ROTULO)
    local l, faltan = D.companeros(), 0
    for _, n in ipairs(l) do
      if WEB and not recib[n] and not sinEl[n] and not D.acepta[n] and cont - esperaDesde > 1800 then         -- 30 s sin contestar: sin el
        sinEl[n] = true
        mandar(n, "X", "")
        _log("@unirsetarde " .. n)
      end
    end
    for _, n in ipairs(l) do if not recib[n] and not sinEl[n] then faltan = faltan + 1 if (cont - esperaDesde) % 120 == 0 then mandar(n, "P", "") end end end
    for n in pairs(recib) do if not ruta(n) then recib[n] = nil end end
    if faltan > 0 and cont - esperaDesde > 120 and emu:getKeys() & 0x304 == 0x304 then faltan = 0 end
    if faltan == 0 then if next(recib) then montar() if fase == "lucha" then return D.fotograma() end else D.solo(#l == 0 and "el companero se ha desconectado" or "has pulsado L + R + SELECT") end end
  elseif fase == "voy" and not ruta(anfitrion) then
    descongelar()
  elseif fase == "voy" and congelado then rotulo(D.ROTULO2)
  elseif fase == "sigo" then
    rotulo(D.ROTULO2)
    if not reparto then seguirMio() end
  elseif fase == "voy" and cb == a.initbattle + 1 and D.antesCb ~= cb and D.equipoDe(anfitrion) == D.equipoDe(D.yo) and esEntrenador() and buscarQuieto() then
    unirse(anfitrion)
  elseif fase == "voy" and not propio and not reparto and libre() then
    local eq = miEquipo()
    propio = emu:saveStateBuffer(0)
    mandar(anfitrion, "E", eq)
    log("Entras en el combate del jugador %d", anfitrion)
  end
  D.antesCb = cb
end
-- ------------------------------------------------------------------ RETO: equipo rojo contra equipo azul
-- Es un combate de entrenador (doble, o individual si algun equipo solo tiene un Pokemon), amistoso: al acabar, todos vuelven al momento de antes.
-- Cada equipo lo juega desde su lado, con los menus del juego. Todos parten de la misma foto; a los azules se les da la vuelta nada mas crearse los
-- luchadores: los suyos (el 1 y el 3) pasan a los sitios de abajo. Los numeros de los luchadores son los mismos en los dos lados, asi que las cuentas
-- salen igual. Los de un mismo equipo van a la vez fotograma a fotograma, como siempre; entre los dos equipos solo se pasan lo que elige cada uno
-- (mensajes J), y antes de cada turno se pone el mismo numero al azar en todos.
-- Aqui dentro "rojos" son los de mi equipo y "azules" los rivales, sea cual sea su color.
local ENTRENADOR = 142                      -- de el solo se usan el dibujo y la musica
local DATOS = {                             -- ctl: que lleva a cada luchador.  rnd: la funcion del azar.  IA: tabla con lo que hace el rival ante cada orden.  nom: nombres de los ataques
  BPRS = {com = 0x2023E82, ctl = 0x3004F30, rnd = 0x8044EA0, clase = 1, cara = 3, IA = 0x824C1FC, A = 0x2022BC4, B = 0x20233C4, mov = 0x824C3CC, tam = 12, obj = 6, nom = 0x8242800, largo = 13, ent = 40, ennom = 4},
  BPR1 = {com = 0x2023E82, ctl = 0x3004FE0, rnd = 0x8044EC8, clase = 1, cara = 3, IA = 0x8250A34, A = 0x2022BC4, B = 0x20233C4, mov = nil, tam = 12, obj = 6, nom = 0x8901800, largo = 13, ent = 40, ennom = 4},
  BPEE = {com = 0x202339C, ctl = 0x3005580, rnd = 0x80A69D0, clase = 16, cara = 18, IA = 0x854E920, ptr = 0x2023538, mov = 0x854FB48, tam = 24, obj = 8, nom = 0x853156E, largo = 17, ent = 32, ennom = 19, entr = 0x851C23C},
}
local function dat()
  if X then          -- (los buferes A y B van dentro de gBattleResources, detras de 4 punteros)
    X.datos = X.datos or {com = X.com, ctl = X.ctl, rnd = X.rnd, clase = 28, cara = 32, IA = X.IA, ptr = X.ptr, offA = 0x10, offB = 0x810, ent = 52, ennom = 33, entr = X.entr}
    return X.datos
  end
  return DATOS[GameID]
end

-- Aviso al apuntar al companero: al elegir a quien atacar, si el cursor esta en el aliado y se pulsa A, ese A no se manda
-- y la pagina pregunta (@aliado). Si: se manda el A.  No: se sigue eligiendo.
-- {funcion del juego que elige el objetivo, donde guarda el cursor}
local ELEGIR_OBJ = {BPRS = {0x802E5F9, 0x3004F44}, BPR1 = {0x802E675, 0x3004FF4}, BPEE = {0x808E04D, 0x3005570}}
local al = {antes = 0}                      -- estado: nil, "pregunta" o fotogramas de A que quedan por mandar
function D.aliado(si) if al.estado == "pregunta" then al.estado = si and 2 or nil end end
function D.cuidarAliado(k, f, mias)
  local antes = al.antes
  al.antes = k
  if al.estado == "pregunta" then return 0 end
  if al.estado then al.estado = al.estado > 1 and al.estado - 1 or nil return k | 1 end
  local x = X and {X.objetivo, X.cursor} or ELEGIR_OBJ[GameID]
  if not x or turno() ~= D.yo then al.pend = nil return k end
  local c, b = dat().ctl, nil
  for i = 0, 3 do if emu:read32(c + i * 4) == x[1] then b = i end end
  if not b then al.pend = nil return k end
  if k & 1 ~= 0 and antes & 1 == 0 then al.pend = true end
  if not al.pend then return k end
  for g = f, f + D.retardo - 1 do local t = mias[g] if t and t[1] ~= 0 then return k & ~1 end end      -- aun quedan teclas mias por llegar al juego
  al.pend = nil
  if emu:read8(x[2]) == b ~ 2 then
    al.estado = "pregunta"
    if WEB then _log("@aliado") end
    log("¡Cuidado! Vas a atacar a tu companero")
    return 0
  end
  al.estado = 1
  return k | 1
end
local RARAS = {[0] = " ", [1] = "À", [2] = "Á", [6] = "É", [0xE] = "Ó", [0x12] = "Ú", [0x14] = "Ñ", [0x5A] = "Í", [0x17] = "á", [0x1B] = "é", [0x6F] = "í", [0x23] = "ó", [0x27] = "ú", [0x28] = "ü",
  [0x29] = "ñ", [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xAE] = "-", [0xB4] = "'", [0xB5] = "♂", [0xB6] = "♀", [0xB8] = ",", [0xBA] = "/", [0xF0] = ":"}
local function texto(s)
  local t = {}
  for i = 1, #s do
    local c = s:byte(i)
    if c == 255 then break end
    t[#t + 1] = c >= 0xBB and c < 0xD5 and string.char(c - 0xBB + 65) or c >= 0xD5 and c < 0xEF and string.char(c - 0xD5 + 97) or c >= 0xA1 and c < 0xAB and string.char(c - 0xA1 + 48) or RARAS[c] or ""
  end
  return (table.concat(t):gsub("%s+$", ""))
end
local function curado(s)                    -- empieza con todos los PS y sin problemas de estado
  local m = psMax(s)
  if QUETZAL then return s:sub(1, 0x22) .. string.char(s:byte(0x23) & 0x3F | (m >> 10 & 3) << 6, m & 255, s:byte(0x25) & 0xFC | m >> 8 & 3) .. s:sub(0x26) end
  return s:sub(1, 0x50) .. string.pack("<I4", 0) .. s:sub(0x55, 0x56) .. string.pack("<H", m) .. s:sub(0x59)
end

local cambiado                              -- lo que se ha tocado del cartucho: {posicion, valor de antes}
local caras                                 -- de los rojos y de los azules: {nombre (letras del juego), skin, cuantos son}
local ROJOS, AZULES = {0xC6, 0xC9, 0xCD, 0, 0xCC, 0xC9, 0xC4, 0xC9, 0xCD, 0xFF}, {0xC6, 0xC9, 0xCD, 0, 0xBB, 0xD4, 0xCF, 0xC6, 0xBF, 0xCD, 0xFF}
local function miCara() local b = emu:read32(G().gSaveBlock2Ptr) return emu:readRange(b, 7) .. string.char(emu:read8(b + 8)) end
local function retrato(skin)                -- el dibujo de frente de una skin
  if X then return skin == 1 and 2 or 1 end                 -- (Esmeralda: TRAINER_PIC_MAY / BRENDAN)
  if not QUETZAL then return skin == 1 and 136 or 135 end
  local c = emu.memory.cart0
  if skin > 0x70 then return nil end
  local d = c:read32(0xA46B0 + 4 * skin) - 0x8000000
  if d < 0xA4694 or d > 0xA4A80 then return nil end
  local h = c:read16(d)
  return h >> 8 == 0x20 and c:read8(0x55CBF8 + (h & 255)) or nil
end
local function cartucho(si, otro)           -- otro: la cara del equipo rival
  local c, d = emu.memory.cart0, dat()
  if cambiado then for i = #cambiado, 1, -1 do c:write8(cambiado[i][1], cambiado[i][2]) end cambiado = nil end
  if not si then return end
  cambiado = {}
  local function pon(o, v) cambiado[#cambiado + 1] = {o, c:read8(o)} c:write8(o, v) end
  local q = buscarQuieto()
  for _, orden in ipairs({OA, OM, OP}) do for i = 0, 3 do pon(d.IA - 0x8000000 + orden * 4 + i, q >> i * 8 & 255) end end
  if X then                                 -- (expansion: el azar avanza en la interrupcion de cada fotograma, VBlankIntr)
    for o = X.vblank - 0x8000000, X.vblankfin - 0x8000004, 2 do
      local x, y = c:read16(o), c:read16(o + 2)
      if x >> 11 == 30 and y >> 11 == 31 and (o + 4 + (((x & 0x7FF) << 12 | (y & 0x7FF) << 1) ~ 0x400000) - 0x400000) == d.rnd - 0x8000000 then
        pon(o, 0xC0) pon(o + 1, 0x46) pon(o + 2, 0xC0) pon(o + 3, 0x46)
      end
    end
    -- En la expansion el equipo de cada luchador va por su numero (GetBattlerTrainer: battler & 1), no por su lado como en el
    -- Esmeralda. A los azules se les dan la vuelta los lados y los equipos: para que cada uno vea los suyos abajo, durante el reto
    -- GetBattlerTrainer pasa a mirar el lado (gBattlerPositions[b] & 1; si aun no tiene sitio, b & 1). A los rojos les sale lo mismo
    local o, p = X.dueno and X.dueno - 0x8000000, X.posiciones
    if vuelto and o and o % 4 == 0 then
      for i, v in ipairs({0x03, 0x49, 0x09, 0x5C, 0xFF, 0x29, 0x00, 0xD0, 0x08, 0x00, 0x01, 0x21, 0x08, 0x40, 0x70, 0x47,
        p & 255, p >> 8 & 255, p >> 16 & 255, p >> 24 & 255}) do pon(o + i - 1, v) end
    end
  end
  for o = 0x200, X and 0 or QUETZAL and 0x1000 or 0x12000, 2 do      -- el azar no avanza solo con el tiempo (en cada fotograma): cada equipo va a su ritmo
    local x, y = c:read16(o), c:read16(o + 2)
    if x >> 11 == 30 and y >> 11 == 31 and (o < 0x1000 or c:read16(o - 2) == 0xB500) and (o + 4 + (((x & 0x7FF) << 12 | (y & 0x7FF) << 1) ~ 0x400000) - 0x400000) == d.rnd - 0x8000000 then
      pon(o, 0xC0) pon(o + 1, 0x46) pon(o + 2, 0xC0) pon(o + 3, 0x46)
    end
  end
  if not otro then return end
  local o = (d.entr or MPBattleAddress[GameID].trainers) - 0x8000000 + ENTRENADOR * d.ent
  local n = otro.cuantos > 1 and (vuelto and ROJOS or AZULES) or {otro.nombre:byte(1, 7)}
  if otro.cuantos == 1 then n[8] = 0xFF end
  for i, v in ipairs(n) do pon(o + d.ennom + i - 1, v) end
  pon(o + d.clase, QUETZAL and 0x32 or D.claseReto or 0)
  local r = retrato(otro.skin)
  if r then pon(o + d.cara, r) end
end

local lanzado, finDesde, rendido = nil, nil, nil
local miColor = "r"
local ROTULO_RETO = {"¡EQUIPO CONTRA EQUIPO!", "Esperando a los demás...", "", "L + R + SELECT: no esperar"}
local ROTULO_RETO2 = {"¡EQUIPO CONTRA EQUIPO!", "Esperando a los demás..."}
local function aviso(t) if WEB then _log("@aviso " .. t) end log("%s", t) end
-- Con mas de dos equipos lucha el de quien reta (lado "r") contra el que elige (lado "a"). Los demas siguen a lo suyo
-- (van dentro de D y no como "local": el archivo ya esta en el limite de 200 variables locales de Lua)
D.colores = {r = "r", a = "a"}             -- el color de verdad de cada lado del reto
function D.lado(n) local e = D.equipoDe(n) return e == D.colores.r and "r" or e == D.colores.a and "a" or nil end
local function presentes()                  -- los de los dos lados que estan, yo incluido
  local r, a = {}, {}
  for n = 1, D.MAX do if n == D.yo or D.hay(n) then local l = D.lado(n) if l then table.insert(l == "a" and a or r, n) end end end
  return r, a
end
local function soltarReto()                 -- vuelve a donde estaba
  if propio then emu:loadStateBuffer(propio, 0) end
  fase, propio, reto, D.antesCb = nil, nil, nil, nil
  if WEB then _log("@retofin") end
end
local descongelarAntes = descongelar
function descongelar()
  if reto and reto.parado then soltarReto() else descongelarAntes() end
end
function D.retar(rival)                     -- lo pide la pagina.  rival: la letra del otro equipo (sin ella, el primero que haya)
  if reto or fase or D.activo then aviso("Ahora no se puede: estás en otro combate.") return end
  local mio = D.equipoDe(D.yo)
  if not rival or rival == mio then
    rival = nil
    for n = 1, D.MAX do if not rival and D.hay(n) and D.equipoDe(n) ~= mio then rival = D.equipoDe(n) end end
  end
  D.colores = {r = mio, a = rival or (mio == "a" and "r" or "a")}
  local r, a = presentes()
  if reto or fase or D.activo then aviso("Ahora no se puede: estás en otro combate.") return end
  if not dat() then aviso("Con este juego no se puede.") return end
  if #r == 0 or #a == 0 then aviso("Tiene que haber alguien jugando en cada equipo.") return end
  reto = {de = D.yo, pide = {}, desde = cont}
  for n = 1, D.MAX do if n ~= D.yo and D.hay(n) and D.lado(n) then reto.pide[n] = false mandar(n, "V", string.pack("<I4s1", emu:romSize(), GameID) .. D.colores.r .. D.colores.a) end end
  if WEB then _log("@retoespero") end
end
manejar.V = function(de, d)
  local tam, juego, p = string.unpack("<I4s1", d)
  if reto or tam ~= emu:romSize() or juego ~= GameID or not dat() then mandar(de, "N", "") return end
  D.colores = {r = d:sub(p, p) ~= "" and d:sub(p, p) or "r", a = d:sub(p + 1, p + 1) ~= "" and d:sub(p + 1, p + 1) or "a"}
  reto = {de = de}
  if WEB then _log("@reto " .. de .. " " .. D.colores.r .. " " .. D.colores.a) end
end
function D.aceptar(si)
  if not reto or reto.de == D.yo then return end
  if si then reto.si = true else mandar(reto.de, "N", "") reto = nil end
end
local function parar()
  propio = emu:saveStateBuffer(0)
  reto.parado = true
  emu:write32(G().gMainCallback, buscarQuieto())
  D.rotulado = nil
end
function D.mirarReto()                      -- cada fotograma, mientras se espera a la gente
  local r = reto
  if r.de ~= D.yo then
    if not ruta(r.de) then
      aviso("Se ha cancelado el combate entre equipos.")
      if r.parado then soltarReto() else reto = nil if WEB then _log("@retofin") end end
    elseif r.parado then rotulo(ROTULO_RETO2)
    elseif r.si and not fase and not reparto and libre() then
      local eq = miEquipo() .. miCara()
      parar()
      fase, anfitrion = "voy", r.de
      mandar(r.de, "E", eq)
    end
    return
  end
  if not r.parado then
    if not fase and not reparto and libre() then r.eq = miEquipo() .. miCara() r.desde = cont parar() fase = "reto" end
    return
  end
  rotulo(ROTULO_RETO)
  local faltan, l = 0, {}
  for n, v in pairs(r.pide) do if not ruta(n) then r.pide[n] = nil elseif v == false then faltan = faltan + 1 end end
  local yaEsta = cont - r.desde > 120 and emu:getKeys() & 0x304 == 0x304 or cont - r.desde > 5400
  if faltan > 0 and not yaEsta then return end
  local lados, eqs = {r = {}, a = {}}, {[D.yo] = r.eq}
  for n = 1, D.MAX do
    if n == D.yo or r.pide[n] and r.pide[n] ~= "no" then eqs[n] = eqs[n] or r.pide[n] l[#l + 1] = n elseif r.pide[n] == false then mandar(n, "X", "") end
  end
  for _, n in ipairs(conAlguno(l, eqs)) do local s = D.lado(n) if s then table.insert(lados[s], n) end end
  if #lados.r == 0 or #lados.a == 0 then
    for _, n in ipairs(l) do if n ~= D.yo then mandar(n, "X", "") end end
    aviso("No hay combate: falta gente de uno de los equipos.")
    soltarReto()
    return
  end
  r.lados, r.eqs = lados, eqs
  r.caras = eqs[lados.r[1]]:sub(6 * TAM + 1, 6 * TAM + 8) .. string.char(#lados.r) .. eqs[lados.a[1]]:sub(6 * TAM + 1, 6 * TAM + 8) .. string.char(#lados.a)
  -- el propio juego lanza el combate, con su musica: se le da un guion "trainerbattle"
  emu:loadStateBuffer(propio, 0)
  buscarLecturas()
  local g, c, o = G(), emu.memory.cart0, (D.casilla & ~0xFFF) + 0x400
  if X then     -- trainerbattle: musica + sin mirar si ya se le gano; luego releaseall, end.  Su texto al perder: vacio (o + 64)
    for i = 0, 42 do c:write8(o + i, 0) end
    for i, v in ipairs({0x5C, 0x84, 0, ENTRENADOR & 255, ENTRENADOR >> 8}) do c:write8(o + i - 1, v) end
    for i = 0, 3 do c:write8(o + 9 + i, 0x8000000 + o + 64 >> 8 * i & 255) end
    c:write8(o + 41, 0x6B) c:write8(o + 42, 2) c:write8(o + 64, 0xFF)
  else
    for i, v in ipairs({0x5C, 3, ENTRENADOR, 0, 0, 0, 0, 0, 0, 0, 0x6C, 2}) do c:write8(o + i - 1, v) end
    for i = 0, 3 do c:write8(o + 6 + i, 0x8000000 + o + 32 >> 8 * i & 255) end
    c:write8(o + 32, 0xFF)
  end
  cartucho(true)
  emu:write8((g.gScriptContext or g.gScriptLoad + 8), 0) emu:write8((g.gScriptContext or g.gScriptLoad + 8) + 1, 1) emu:write32((g.gScriptContext or g.gScriptLoad + 8) + 4, 0) emu:write32((g.gScriptContext or g.gScriptLoad + 8) + 8, 0x8000000 + o)
  emu:write8(g.gScriptLoad, 0) emu:write8(g.gLockControls, 1)
  fase, lanzado, D.reto, r.lanza = "monta", nil, true, cont
end
function D.montarReto()                     -- quien reta: prepara el combate y hace la foto
  local g, a = G(), MPBattleAddress[GameID]
  if not lanzado then
    if emu:read32(g.gMainCallback) ~= a.initbattle + 1 then
      if cont - reto.lanza > 900 then                                          -- no deberia pasar: se cancela y todos siguen donde estaban
        for n in pairs(reto.eqs) do if n ~= D.yo then mandar(n, "X", "") end end
        cartucho(false)
        D.reto = false
        soltarReto()
        aviso("No se ha podido empezar el combate. Prueba otra vez.")
      end
      return
    end
    local id, nombre = miEO()
    local tr, ta = repartir(reto.lados.r, reto.eqs), repartir(reto.lados.a, reto.eqs)
    for _, t in ipairs({tr, ta}) do for _, e in ipairs(t) do e[3] = curado(e[3]) end end
    lanzado = {tr, ta}
    ponerEquipo(g.gParty, tr, id, nombre)
    emu:write8(g.gPartyCount, #tr)
    ponerEquipo(g.gEnemyParty, X and ta or {})                  -- (la expansion ya lo ha creado: se cambia ya por el del otro equipo)
    if X then emu:write8(g.gEnemyPartyCount, #ta) end
    emu:write32(g.gBattleTypeFlags, emu:read32(g.gBattleTypeFlags) | 1)
    -- la octava medalla (solo durante este combate): asi todos obedecen, sean de quien sean y del nivel que sean
    local m, d = (QUETZAL or X) and 0x86E or 0x827, emu:read32(g.gSaveBlock1Ptr) + (QUETZAL and 0 or MPCoopFlags[g.sGameVersion].offset)
    emu:write8(d + m // 8, emu:read8(d + m // 8) | 1 << m % 8)
    D.activo = true
    return
  end
  if emu:read32(g.gMainCallback) == a.initbattle + 1 or emu:read8(g.gMainCallback + 0x435) & 2 == 0 then return end
  local tr, ta = lanzado[1], lanzado[2]
  ponerEquipo(g.gEnemyParty, ta)
  if QUETZAL or X then emu:write8(g.gEnemyPartyCount, #ta) end
  trainer = ENTRENADOR
  local s = {}
  for _, n in ipairs(reto.lados.r) do s[#s + 1] = string.char(n) .. "r" end
  for _, n in ipairs(reto.lados.a) do s[#s + 1] = string.char(n) .. "a" end
  mandarFoto(tr, ta, table.concat(s))
  D.ponerLado(reto.caras)
  empezar()
  D.empezarReto()
end
-- ordenes: clase (1 atacar, 2 cambiar, 3 rendirse) | luchador << 2 | ataque (con sus marcas) o Pokemon << 4 | objetivo << 12 | numero de orden (2 cifras) << 14
-- Las mias salen de lo que contesta el juego a los menus. Las del rival llegan por la red (recibidas) y las mete en la partida uno de mi equipo, con sus
-- teclas, para que a todo el equipo le lleguen en el mismo fotograma
local recibidas, puestas, metida, mandadas = {}, 0, 0, 0
local quiere, cual, dichas, enviado = {}, {}, {}, false      -- dichas[luchador mio] = orden ya elegida.  cual: lo que se le estaba preguntando
local turnos, mainAntes, girado, sinRival, finRival = 0, 0, false, 0, nil
local orden0, veces, quieto = 0, {}, 0                  -- por donde va el guion del combate y cuantas veces ha pasado por ahi en este turno
local guardadas = {}                        -- mensajes que llegan antes que la foto
manejar.J = function(de, d)
  local c, k, v = string.unpack("<I4HH", d)
  if c ~= clave or fase ~= "lucha" then guardadas[c .. "." .. k] = v return end
  recibidas[k] = recibidas[k] or v
end
local function decir(v)                     -- a todos los del otro equipo (lo mandan todos los del mio: si alguien se va, llega igual)
  if D.traza then D.traza(string.format("dice %d,%d,%d", v & 3, v >> 2 & 3, v >> 4 & 255)) end
  mandadas = mandadas + 1
  for _, n in ipairs(azules) do mandar(n, "J", string.pack("<I4HH", clave, mandadas, v)) end
end
function D.ponerLado(c)                     -- antes de empezar, con la foto recien puesta: cada equipo pasa a verlo desde su lado
  local g = G()
  caras = {r = {nombre = c:sub(1, 7), skin = c:byte(8), cuantos = c:byte(9)}, a = {nombre = c:sub(10, 16), skin = c:byte(17), cuantos = c:byte(18)}}
  miColor = "r"
  for _, n in ipairs(azules) do if n == D.yo then miColor = "a" end end
  vuelto = miColor == "a"
  local nr, na = 0, 0
  for i = 0, 5 do
    local x, y = leerMon(g.gParty + i * TAM), leerMon(g.gEnemyParty + i * TAM)
    if vale(x) then nr = nr + 1 end
    if vale(y) then na = na + 1 end
    if vuelto then ponerMon(g.gParty + i * TAM, y) ponerMon(g.gEnemyParty + i * TAM, x) end
  end
  solos = math.min(nr, na) < 2
  if vuelto then
    rojos, azules, duenos, duenosA = azules, rojos, duenosA, duenos
    emu:write8(g.gPartyCount, na)
    if QUETZAL or X then emu:write8(g.gEnemyPartyCount, nr) end
  end
  gente = rojos
  local yo, b = caras[miColor], emu:read32(g.gSaveBlock2Ptr)
  for i = 1, 7 do emu:write8(b + i - 1, yo.nombre:byte(i)) end
  emu:write8(b + 7, 0xFF)
  emu:write8(b + 8, yo.skin)
end
function D.empezarReto()
  D.reto, reto, finDesde, rendido = true, nil, nil, nil
  recibidas, puestas, metida, mandadas, quiere, cual, dichas, enviado = {}, 0, 0, 0, {}, {}, {}, false
  turnos, mainAntes, girado, sinRival, finRival = 0, 0, false, 0, nil
  for k, v in pairs(guardadas) do local c, n = k:match("^(%d+)%.(%d+)$") if tonumber(c) == clave then recibidas[tonumber(n)] = v end end
  guardadas = {}
  cartucho(true, caras[vuelto and "r" or "a"])
  if WEB then _log("@retoempieza " .. miColor) end
end
function D.miLado() return miColor end

local function terminarReto(gana)           -- gana mi equipo (true), el otro (false) o nadie (nil)
  local color = gana == nil and "x" or gana and miColor or miColor == "r" and "a" or "r"
  desviar(false)
  cartucho(false)
  if D.habsDevolver then D.habsDevolver() end
  emu:loadStateBuffer(propio, 0)
  vuelto, solos = false, false
  D.activo, D.reto, fase, propio, D.antesCb, D.ultimoReto = false, false, nil, nil, nil, color
  if WEB then _log("@retofin") end
  local nombre = ({r = "rojo", a = "azul", v = "verde", m = "amarillo"})[D.colores[color] or ""]
  aviso(nombre and "¡Gana el equipo " .. nombre .. "!" or "El combate acaba en empate.")
end

function D.elegir(clase) D.orden = clase end              -- (la pagina) 3: me rindo
local function buf(b, cual)
  local d = dat()
  return (d.ptr and emu:read32(d.ptr) + (cual == "A" and (d.offA or 0x24) or (d.offB or 0x824)) or d[cual]) + b * 0x200
end
local function contestar(b, t)              -- lo mismo que hace el juego cuando el rival ya ha decidido
  local p, f = buf(b, "B"), G().gBattleControllerExecFlags
  t[1] = t[1] == 33 and R2 or t[1] == 34 and RM or t[1]
  for i, v in ipairs(t) do emu:write8(p + i - 1, v) end
  emu:write32(f, emu:read32(f) & ~(1 << b))
end
local function obedecer(n, v, f)               -- lo que viene con las teclas de los de mi equipo
  if v == 0 then return end
  if v == 3 then rendido = "yo" return end
  if v >> 14 ~= (puestas + 1) & 3 then return end         -- (repetida)
  puestas = puestas + 1
  if v == 3 | 1 << 2 | v >> 14 << 14 then rendido = "ellos" return end
  if v & 3 == 3 then finRival = {f, v >> 2 & 3 == 3} return end            -- a ellos ya se les ha acabado: si a mi no, es que algo ha salido distinto
  quiere[v >> 2 & 3] = v
  if D.traza then D.traza(string.format("llega %d,%d,%d", v & 3, v >> 2 & 3, v >> 4 & 255)) end
end
local function azar(x)                      -- el mismo numero para los dos equipos
  local v = ((clave ~ turnos * 0x9E3779B1) * 0x41C64E6D + x * 0x6073 + 0x3039) & 0xFFFFFFFF
  local p = G().gSaveBlock1Ptr
  if X then                                 -- SFC32: a, b, c y el contador
    emu:write32(X.rng, v) emu:write32(X.rng + 4, v ~ 0x5A5A5A5A) emu:write32(X.rng + 8, v * 0x9E3779B1 & 0xFFFFFFFF) emu:write32(X.rng + 12, 1)
  elseif QUETZAL then emu:write32(p - 12, v) emu:write32(p - 8, v ~ 0x5A5A5A5A) else emu:write32(p - 8, v) end
end
local function vuelta()                     -- nada mas crearse los luchadores
  if girado then return end
  local g, d = G(), dat()
  local x = g.gBattleControllerExecFlags
  local pos, cuantos = X and X.posiciones or x + 14, X and X.cuantos or x + 4
  if emu:read8(pos) == 255 or X and emu:read8(cuantos) == 0 then           -- todavia no estan: aun se puede decidir si es doble
    local t = emu:read32(g.gBattleTypeFlags)
    if solos and t & 1 ~= 0 then emu:write32(g.gBattleTypeFlags, t & ~1) end
    return
  end
  if emu:read8(cuantos) == 0 then return end
  girado = true
  if not vuelto then return end
  for b = 0, solos and 0 or 2, 2 do
    emu:write8(pos + b, b + 1) emu:write8(pos + 1 + b, b)
    for _, t in ipairs(X and {d.ctl, X.ctlfin} or {d.ctl}) do
      local u, v = emu:read32(t + b * 4), emu:read32(t + b * 4 + 4)
      emu:write32(t + b * 4, v) emu:write32(t + b * 4 + 4, u)
    end
    if X then local u, v = emu:read8(X.tipoctl + b), emu:read8(X.tipoctl + b + 1) emu:write8(X.tipoctl + b, v) emu:write8(X.tipoctl + b + 1, u) end
  end
end
D.mensajes = {}
local function estadoTurno()                -- para comprobar que a los dos equipos les sale lo mismo
  local g, t = G(), {}
  for _, p in ipairs(vuelto and {g.gEnemyParty, g.gParty} or {g.gParty, g.gEnemyParty}) do for i = 0, 5 do t[#t + 1] = psDe(leerMon(p + i * TAM)) end end
  return table.concat(t, ",")
end
local function mandarElegido()
  if enviado then return end
  enviado = true
  for b = 0, 3 do if dichas[b] then decir(dichas[b]) end end
end
function D.llevarReto(bz, f)                -- cada fotograma del combate. Devuelve true si se ha acabado
  local g = G()
  vuelta()
  for _, n in ipairs(gente) do obedecer(n, bz[n][f][2], f) end
  -- las ordenes del rival las mete el primero de mi equipo que quede
  if heredero(rojos[1]) == D.yo and not D.orden then
    metida = math.max(metida, puestas)
    local s = recibidas[metida + 1]
    if s and metida == puestas and (s & 3 == 3 or not quiere[s >> 2 & 3]) then metida = metida + 1 D.orden = recibidas[metida] & 0x3FFF | (metida & 3) << 14 D.metidaEn = f
    elseif metida > puestas and f - (D.metidaEn or 0) > D.retardo + 60 then metida = puestas end
    local queda = false
    for _, n in ipairs(azules) do queda = queda or ruta(n) end
    sinRival = queda and 0 or sinRival + 1
    if sinRival == 900 then recibidas[metida + 1] = recibidas[metida + 1] or 7 end        -- 15 segundos sin nadie del otro equipo
  end
  if rendido then
    if rendido == "yo" then decir(7) end
    terminarReto(rendido ~= "yo")
    return true
  end
  local res = f > 600 and emu:read8(MPBattleAddress[GameID].outcome) or 0
  if res ~= 0 then
    finDesde = finDesde or f
    if f - finDesde > 60 then decir(res == 2 and 15 or 11) local r = nil if res == 1 then r = true elseif res == 2 then r = false end terminarReto(r) return true end
  end
  if finRival and not finDesde and f - finRival[1] > 1800 then D.fallos = (D.fallos or 0) + 1 log("AVISO: los dos equipos no acaban igual") terminarReto(finRival[2]) return true end
  local main = emu:read32(g.gBattleMainFunc) & ~1
  local elige = main == g.HandleTurnActionSelectionState & ~1
  if main ~= mainAntes then
    if D.traza and (elige or mainAntes == g.HandleTurnActionSelectionState & ~1) then D.traza(elige and "TURNO " .. turnos + 1 or "sale") end
    if elige then
      turnos, dichas, cual, enviado = turnos + 1, {}, {}, false
      veces = {}
      azar(1)
      if D.registro then D.mensajes[turnos] = estadoTurno() end
    elseif mainAntes == g.HandleTurnActionSelectionState & ~1 then mandarElegido() quiere, quieto, orden0 = {}, nil, 0 azar(2) if WEB then _log("@yaestan") end end
    mainAntes = main
  end
  if elige then                              -- como en la Torre Batalla: sin experiencia, sin objetos y sin ventaja por medallas
    local t = emu:read32(g.gBattleTypeFlags)
    if t & 0x100 == 0 then emu:write32(g.gBattleTypeFlags, t | 0x100) end
  end
  local ex = emu:read32(g.gBattleControllerExecFlags)
  if not QUETZAL and not X and not elige and ex == 0 then          -- (aqui los dibujos de los ataques tambien gastan azar: se iguala antes de cada orden del guion)
    local p = emu:read32(0x2023D74)
    if not quieto then quieto = p end          -- lo que quedaba apuntado de los menus no es igual en los dos lados: no se mira hasta que se mueva alguien
    if p ~= quieto then quieto = 0 end
    if quieto ~= 0 then azar(5 + main % 0x10000 * 3)
    else
      if p ~= orden0 then orden0, veces[p] = p, (veces[p] or 0) + 1 if D.guion then D.guion(p, turnos) end end
      azar(10 + p % 0x100000 + main % 0x10000 * 3 + emu:read8(0x2023D6B) * 0x200000 + (veces[p] or 0) * 0x1000000)
    end
  end
  local listos = true
  for b = 0, solos and 1 or 3 do
    local orden = ex & 1 << b ~= 0 and emu:read8(buf(b, "A"))
    if mio(b) then                           -- lo que voy contestando en los menus
      if orden then
        if orden == OA then dichas[b] = nil end
        cual[b] = orden
      elseif cual[b] then
        local r = buf(b, "B")
        local a1, a2, a3 = emu:read8(r + 1), emu:read8(r + 2), emu:read8(r + 3)
        if cual[b] == OA then
          if a1 == 1 or a1 == 3 then          -- la bolsa y huir
            emu:write8(dat().com + b, (QUETZAL or X) and 1 or 0)        -- que vuelva a salir el mismo menu
            if WEB and quienLleva(b) == D.yo then _log(a1 == 3 and "@huir" or "@aviso En los retos no se usan objetos.") end
          end
          dichas[b] = a1 == 0 and 1 | b << 2 or nil         -- (si no le quedan ataques o esta obligado a repetir, el juego no pregunta cual)
        elseif cual[b] == OM then
          dichas[b] = a1 == 10 and not (a2 == 255 and a3 == 255) and 1 | b << 2 | a2 << 4 | (a3 & 3) << 12 or nil
        elseif cual[b] == OP then
          if a1 < 6 then
            local v = 2 | b << 2 | a1 << 4
            if elige then dichas[b] = v else decir(v) end
          elseif elige then dichas[b] = nil end
        end
        cual[b] = nil
      end
      if elige and emu:read8(dat().com + b) ~= ((QUETZAL or X) and 5 or 4) then listos = false end          -- elegido del todo: ya no se puede volver atras
    else                                     -- lo que ha elegido el rival
      local q = quiere[b]
      if orden == OA then
        if q then contestar(b, {33, q & 3 == 2 and 2 or 0, 0, 0}) end
      elseif orden == OM then
        if q then contestar(b, {33, 10, q >> 4 & 255, q >> 12 & 3}) quiere[b] = nil end
      elseif orden == OP then
        if emu:read8(buf(b, "A") + 1) & 15 > 1 then contestar(b, {34, 6, 0, 0, 0}) quiere[b] = nil      -- no se puede cambiar (atrapado)
        elseif q then contestar(b, {34, q >> 4 & 255, 0, 0, 0}) quiere[b] = nil end
      end
    end
  end
  if elige and not enviado and listos and next(dichas) then              -- cuando ya han elegido todos los de mi equipo
    mandarElegido()
    if WEB then _log("@espero") end
  end
end

-- ------------------------------------------------------------------ INTERCAMBIOS
-- Desde la pagina (boton "Intercambiar"), con cualquiera de la sala que juegue al mismo juego, los dos andando por el mapa:
--   A ofrece uno de su equipo (I o), para cambiarlo o regalarlo -> B elige cual le da o acepta el regalo (I s) -> A lo ve y confirma (I c)
--   -> B comprueba que todo sigue igual, pone el suyo y avisa (I h) -> A pone el suyo.  Cualquiera puede cancelar (I n + motivo).
-- Nadie toca su equipo hasta el final. Si algo se corta en el ultimo paso, como mucho queda repetido: nunca se pierde.
function D.claveJuego() return string.format("%s/%d/%s/%s", tostring(GameID), TAM, tostring(QUETZAL), tostring(MPPareja ~= nil)) end
function D.ocupado() return fase or reto or D.activo or reparto or not GameID or not G() or not libre() end
function D.monEn(i) return leerMon(G().gParty + (i - 1) * TAM) end
function D.cuantos() return emu:read8(G().gPartyCount) end
function D.tratoFin(motivo, avisarle)
  local t = D.trato
  D.trato = nil
  if not t then return end
  if avisarle then mandar(t.con, "I", "n" .. avisarle) end
  if WEB then _log(string.format("@trato fin %d %s", t.con, motivo or "")) end
end
function D.ofrecer(n, i, regalo, desc)            -- (la pagina) i: 1..6
  local por = D.trato and "ya" or D.ocupado() and "ocupado" or not ruta(n) and "lejos" or (i < 1 or i > D.cuantos()) and "hueco" or regalo and D.cuantos() < 2 and "ultimo"
  if por then if WEB then _log(string.format("@trato fin %d %s", n, por)) end return end
  D.trato = {con = n, da = true, slot = i, regalo = regalo, mio = D.monEn(i), desde = cont}
  mandar(n, "I", "o" .. string.pack("<s1Bs1", D.claveJuego(), regalo and 1 or 0, desc or "") .. D.trato.mio)
end
function D.responder(i, desc)                     -- (la pagina) B: que da a cambio (0: acepta el regalo.  -1: no)
  local t = D.trato
  if not t or t.da or t.slot then return end
  if i < 0 then D.tratoFin("", "no") return end
  if D.ocupado() then D.tratoFin("ocupadoyo", "ocupado") return end
  if t.regalo then
    if D.cuantos() >= 6 then D.tratoFin("llenoyo", "lleno") return end
    t.slot, t.mio = 0, ""
  else
    if i < 1 or i > D.cuantos() then return end
    t.slot, t.mio = i, D.monEn(i)
  end
  t.desde = cont
  mandar(t.con, "I", "s" .. string.pack("<Bs1", t.slot, desc or "") .. t.mio)
end
function D.confirmar(si)                          -- (la pagina) A: si de verdad hace el cambio
  local t = D.trato
  if not t or not t.da or not t.suyo or t.confirmado then return end
  if not si then D.tratoFin("", "no") return end
  if D.ocupado() or D.monEn(t.slot) ~= t.mio then D.tratoFin("cambio", "cambio") return end
  t.confirmado, t.desde = true, cont
  mandar(t.con, "I", "c")
end
function D.poner(t)                               -- cada uno cambia su equipo
  local g, n = G(), D.cuantos()
  if t.regalo and t.da then
    for i = t.slot, n - 1 do ponerMon(g.gParty + (i - 1) * TAM, D.monEn(i + 1)) end
    ponerMon(g.gParty + (n - 1) * TAM, string.rep("\0", TAM))
    emu:write8(g.gPartyCount, n - 1)
  elseif t.regalo then
    ponerMon(g.gParty + n * TAM, t.suyo)
    emu:write8(g.gPartyCount, n + 1)
  else ponerMon(g.gParty + (t.slot - 1) * TAM, t.suyo) end
end
manejar.I = function(de, d)
  local k, r, t = d:sub(1, 1), d:sub(2), D.trato
  if k == "o" then
    local clave, regalo, desc, p = string.unpack("<s1Bs1", r)
    local mon = r:sub(p)
    if t then mandar(de, "I", "nocupado")
    elseif clave ~= D.claveJuego() or #mon ~= TAM then mandar(de, "I", "njuego")
    elseif regalo == 1 and D.cuantos() >= 6 then mandar(de, "I", "nlleno")
    else
      D.trato = {con = de, da = false, regalo = regalo == 1, suyo = mon, desde = cont}
      if WEB then _log(string.format("@trato oferta %d %d %s", de, regalo, desc)) end
    end
    return
  end
  if not t or t.con ~= de then return end
  if k == "n" then D.tratoFin(r ~= "" and r or "no")
  elseif k == "s" and t.da and not t.suyo then
    local _, desc, p = string.unpack("<Bs1", r)
    t.suyo, t.desde = r:sub(p), cont
    if t.regalo then D.confirmar(true)
    elseif #t.suyo ~= TAM then D.tratoFin("juego", "juego")
    elseif WEB then _log(string.format("@trato confirma %d 0 %s", de, desc)) end
  elseif k == "c" and not t.da and t.slot then
    if D.ocupado() or (t.regalo and D.cuantos() >= 6) or (not t.regalo and D.monEn(t.slot) ~= t.mio) then D.tratoFin("cambio", "cambio") return end
    D.poner(t)
    mandar(de, "I", "h")
    D.tratoFin(t.regalo and "recibido" or "hecho")
  elseif k == "h" and t.da and t.confirmado then
    if D.monEn(t.slot) == t.mio then D.poner(t) end
    D.tratoFin(t.regalo and "regalado" or "hecho")
  end
end
function D.mirarTrato()                           -- cada fotograma, mientras hay uno a medias
  local t = D.trato
  if not ruta(t.con) then D.tratoFin("lejos") elseif cont - t.desde > 3600 then D.tratoFin("tarde", "tarde") end
end

D.ROTULO2 = {"¡COMBATE EN EQUIPO!", "Entras con tu equipo..."}
D.ROTULO = {"¡COMBATE EN EQUIPO!", "Esperando a tu equipo...", WEB and "(les preguntamos si se unen)" or "(tienen que estar libres en el mapa)", "", ROTULO_PIE}
function D.fase() return tostring(fase) end
callbacks:add("frame", function()
  local ok, e = xpcall(D.fotograma, debug.traceback)
  if not ok and D.error ~= e then D.error = e log("ERROR: %s", e) end
end)
