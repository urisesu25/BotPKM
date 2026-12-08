-- COMBATES POR PAREJAS (se carga despues de GBA-PK_Multiplayer.lua)
-- Un combate de entrenador de un jugador se convierte en un combate doble con su companero de equipo.
--  1. El que empieza (A) se detiene justo antes del combate y pide ayuda al companero (B).
--  2. B, cuando esta libre, guarda su momento actual y manda su equipo.
--  3. A monta el equipo A1 B1 A2 A3 B2 B3, hace una foto completa del juego y la manda.
--  4. Los dos emuladores siguen desde esa foto, fotograma a fotograma, con las mismas teclas.
--  5. Al acabar, cada uno recupera lo suyo con los Pokemon actualizados.
-- Los dos necesitan exactamente el mismo archivo de juego.

Duo = Duo or {}
local D = Duo
D.yo = D.yo or 1                 -- numero de jugador 1..4. 1 y 2 equipo rojo, 3 y 4 equipo azul
D.ip = D.ip or "127.0.0.1"
D.puerto = D.puerto or 4097
D.retardo = D.retardo or 8       -- fotogramas entre pulsar y que se note (tapa el retraso de internet)
D.activo = false                 -- true mientras se comparte el combate (GBA-PK se queda quieto)
D.registro = D.registro or function(t) console:log("[Parejas] " .. t) end

function D.companero() return ((D.yo - 1) ~ 1) + 1 end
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
local function ruta(para)
  if D.yo == 1 then return conex[para] end
  return aServidor and (para == 1 or presentes[para]) and aServidor or nil
end
D.hay = function(n) return ruta(n) ~= nil end
local function mandar(para, tipo, datos)
  local c = ruta(para)
  if not c then return false end
  if WEB and para ~= 1 and D.yo ~= 1 then _enviar(para, "P" .. tipo .. datos) return true end       -- en la web, directo por la sala (sin pasar por el jugador 1)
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
    if f and ruta(m[1]) then f(m[1], m[2]:sub(3)) end
  end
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
function D.conectado() return servidor ~= nil or aServidor ~= nil end
function D.abrir()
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
local function comprobarJuego()
  if QUETZAL ~= nil or not GameID or GameID == "" then return end
  QUETZAL = GameID == "BPEE" and MPCompat.PosEnPartida == 0x470
  if QUETZAL then
    TAM = 104
    D.finCodigo = 0x300000
    D.menuEquipo = 0x203E9FC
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
  return string.unpack("<I4", s, 33 + pos * 12 + 4) ~ pers ~ ot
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
-- los 3 primeros que pueden luchar: {puesto, datos}
local function elegidos(eq)
  local t = {}
  for i, m in ipairs(eq) do if #t < 3 and vale(m) then t[#t + 1] = {i, m} end end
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
local fase = nil       -- nil, "pido" (A espera), "voy" (B espera la foto), "lucha"
local soyA, esperaDesde, propio, teclasMias, teclasSuyas, F, misPuestos, antes, sumas, trainer
local cont = 0
local quieto
local reparto
local mapaLucha        -- B: donde esta A luchando
local congelado        -- B: su propio combate, parado justo antes de empezar para entrar en el de A

local function libre()
  local g = G()
  return g and IsInMenu() == 0 and emu:read8(g.gLockControls) == 0 and emu:read8(g.gScriptLoad) == 2 and LockFromScript == 0
end
local function buscarQuieto()           -- una instruccion "bx lr": una funcion que no hace nada
  if quieto then return quieto end
  for a = 0x8000400, 0x8040000, 2 do if emu:read16(a) == 0x4770 then quieto = a + 1 return quieto end end
end

local ROTULO_PIE = "L + R + SELECT: luchar sin el"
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
  return nil
end
local function dinero() local d, k = dineroDir() return d and emu:read32(d) ~ k end
local dineroAntes

local function deHistoria()
  -- clase de combate: 0, 4, 5, 7 = entrenador normal. En los demas (lideres, rival, jefes) hay un guion detras que da la medalla o
  -- sigue la historia: el companero tiene que hacerlo tambien, asi que para el no se marca como vencido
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
  local liga = LIGAS[QUETZAL and t >> 12 or "frlg"]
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

local function empezar()
  dineroAntes = dinero()
  D.normal = not deHistoria()
  F = 0
  D.abandonado = false
  D.rivalNuevo()
  desviar(true)
  teclasMias, teclasSuyas, sumas = {}, {}, {}
  for i = 0, D.retardo - 1 do teclasMias[i] = 0 teclasSuyas[i] = 0 end
  D.activo = true
  fase = "lucha"
end

-- A: el companero esta listo y manda su equipo
manejar.E = function(de, datos)
  if fase ~= "pido" or de ~= D.companero() then return end
  local g, a = G(), MPBattleAddress[GameID]
  local mio, suyo = partir(miEquipo()), partir(datos)
  local em, es = elegidos(mio), elegidos(suyo)
  if #em == 0 or #es == 0 then D.solo("no hay Pokemon para los dos") return end
  local id, nombre = miEO()
  -- orden: A1 B1 A2 A3 B2 B3
  local orden = {{"a", 1}, {"b", 1}, {"a", 2}, {"a", 3}, {"b", 2}, {"b", 3}}
  local pA, pB, n, huecosA = {}, {}, 0, 0
  antes = {}
  for i, m in ipairs(mio) do antes[i] = m end
  for _, o in ipairs(orden) do
    local e = (o[1] == "a" and em or es)[o[2]]
    if e then
      ponerMon(g.gParty + n * TAM, o[1] == "a" and e[2] or cambiarEO(e[2], id, nombre))
      if o[1] == "a" then pA[#pA + 1] = string.char(n, e[1]) huecosA = huecosA | (1 << n) else pB[#pB + 1] = string.char(n, e[1]) end
      n = n + 1
    end
  end
  for i = n, 5 do ponerMon(g.gParty + i * TAM, string.rep("\0", TAM)) end
  emu:write8(g.gPartyCount, n)
  misPuestos = table.concat(pA)
  for i = 0, 5 do ponerMon(g.gEnemyParty + i * TAM, string.rep("\0", TAM)) end
  emu:write32(g.gBattleTypeFlags, emu:read32(g.gBattleTypeFlags) | 1)
  emu:write32(g.gMainCallback, a.initbattle + 1)
  trainer = emu:read16(a.opp)
  local foto = emu:saveStateBuffer(0)
  local z = comprimir(foto)
  log("Foto: %d KB (%d comprimida)", #foto // 1024, #z // 1024)
  mandar(de, "F", string.pack("<BHBs1", huecosA, trainer, D.retardo, table.concat(pB)) .. z)
  emu:loadStateBuffer(foto, 0)
  soyA = true
  D.apuntarDuenos(huecosA)
  empezar()
end

-- B: A empieza un combate
-- ------------------------------------------------------------------ juegos distintos (aleatorios) en la pareja
-- El lanzador deja una huella de cada trozo de 1 KB del juego. Al conectarse, los companeros se comparan las huellas y se mandan los
-- trozos que no coinciden. En el combate de A, B usa prestados los trozos de A; al acabar vuelve a los suyos.
local TROZO = 1024
local huellas, enviada, prestado          -- prestado: lista de {posicion, valor de A}
D.compatible = nil                        -- nil: aun no se sabe, true / false
local function misHuellas()
  if huellas == nil then
    local f = D.huellas and io.open(D.huellas, "rb")
    huellas = f and f:read("a") or ""
    if f then f:close() end
  end
  return huellas
end
local function presentarse()
  if not D.hay(D.companero()) then enviada = false return end
  if enviada then return end
  enviada = true
  D.compatible, prestado = nil, nil
  mandar(D.companero(), "R", string.pack("<I4s1s1", emu:romSize(), GameID, D.crc()) .. misHuellas())
end
manejar.R = function(de, d)
  if de ~= D.companero() then return end
  local tam, juego, crc, p = string.unpack("<I4s1s1", d)
  if not enviada then presentarse() end
  if crc == D.crc() then D.compatible, prestado = true, {} return end
  local suyas, mias = d:sub(p), misHuellas()
  if juego ~= GameID or tam ~= emu:romSize() or #suyas ~= #mias or #mias == 0 then
    D.compatible = false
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
  if n > 2048 then D.compatible = false log("Los dos juegos se parecen demasiado poco") return end
  mandar(de, "B", table.concat(t))
end
manejar.B = function(de, d)
  if de ~= D.companero() then return end
  local t, c = {}, emu.memory.cart0
  for p = 1, #d, TROZO + 4 do
    local o = string.unpack("<I4", d, p)
    local mio = c:readRange(o, TROZO)
    for k = 0, TROZO - 4, 4 do
      local a = string.unpack("<I4", d, p + 4 + k)
      if a ~= string.unpack("<I4", mio, k + 1) then t[#t + 1] = {o + k, a} end
    end
  end
  prestado = t
  D.compatible = true
  log("Juegos distintos pero compatibles: %d diferencias", #t)
end
local devolver
local function prestar()
  if not prestado or #prestado == 0 then return end
  local c, v = emu.memory.cart0, {}
  for i, w in ipairs(prestado) do v[i] = {w[1], c:read32(w[1])} c:write32(w[1], w[2]) end
  devolver = v
end
local function devolverJuego()
  if not devolver then return end
  local c = emu.memory.cart0
  for _, w in ipairs(devolver) do c:write32(w[1], w[2]) end
  devolver = nil
end
D.prestar, D.devolverJuego = prestar, devolverJuego

-- los dos empiezan un combate a la vez: B deja el suyo parado y entra en el de A
local function unirse()
  local g, a = G(), MPBattleAddress[GameID]
  congelado = {opp = emu:read16(a.opp), opp2 = emu:read16(a.opp + 2), mapa = mapa(), historia = deHistoria()}
  emu:write32(g.gMainCallback, a.initbattle + 1)
  propio = emu:saveStateBuffer(0)
  emu:write32(g.gMainCallback, quieto)
  fase, D.rotulado = "voy", nil
  mandar(D.companero(), "E", miEquipo())
  log("Los dos empezais un combate a la vez: entras en el de tu companero")
end
local function descongelar()             -- A ya no esta: sigue con el suyo
  fase, propio, D.antesCb = nil, nil, nil
  if congelado then congelado = nil emu:write32(G().gMainCallback, MPBattleAddress[GameID].initbattle + 1) end
end
manejar.P = function(de)
  if de ~= D.companero() then return end
  if D.compatible == false then mandar(de, "N", "") return end
  if fase == "pido" and D.yo > de and D.compatible then unirse() return end
  if not fase and D.compatible then fase = "voy" propio = nil end       -- (si aun no se sabe, A vuelve a preguntar)
end
manejar.N = function(de) D.solo("tu companero tiene otro juego") end
function D.crc()
  if not D.crcJuego then
    D.crcJuego = D.archivo or (MPCompat.Crc and MPCompat.Crc()) or ""
  end
  return D.crcJuego
end
manejar.X = function(de)                 -- A ha seguido solo
  if fase == "voy" then descongelar() end
end
manejar.F = function(de, datos)
  if fase ~= "voy" then return end
  local p
  local huecosA
  huecosA, trainer, D.retardo, misPuestos, p = string.unpack("<BHBs1", datos)
  prestar()
  emu:loadStateBuffer(descomprimir(datos:sub(p)), 0)
  soyA = false
  D.apuntarDuenos(huecosA)
  empezar()
  local c = congelado
  mapaLucha = mapa()
  if c then c.mismo = mismoRival(trainer, mapaLucha, c.opp, c.mapa) end
end
manejar.T = function(de, datos)
  if not teclasSuyas then return end
  local f, k = string.unpack("<I4H", datos)
  teclasSuyas[f] = k
end
manejar.S = function(de, datos)
  if fase ~= "lucha" then return end
  local f, s = string.unpack("<I4I4", datos)
  if sumas[f] and sumas[f] ~= s then
    D.fallos = (D.fallos or 0) + 1
    log("AVISO: los dos combates no coinciden (fotograma %d)", f)
  end
end

-- A sigue solo (el companero no esta o no puede)
function D.solo(porque)
  if fase ~= "pido" then return end
  fase = nil
  D.saltar = true
  emu:write32(G().gMainCallback, MPBattleAddress[GameID].initbattle + 1)
  mandar(D.companero(), "X", "")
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
  if QUETZAL and emu:read8(g.gEnemyPartyCount) == n then emu:write8(g.gEnemyPartyCount, n + 1) end
  log("El rival tenia %d Pokemon: ahora tiene %d", n, n + 1)
end

function D.rivalNuevo() rivalVisto = false end

-- quien maneja ahora: 1 = A, 2 = B, 3 = cualquiera
local function turno()
  local g = G()
  local enCombate = emu:read32(g.gMainCallback) & ~1 == g.BattleMainCB2 & ~1
  if enCombate and emu:read32(g.gBattleMainFunc) & ~1 ~= g.HandleTurnActionSelectionState & ~1 then return 3 end
  local e = emu:read32(g.gBattleControllerExecFlags) & 5
  return e == 1 and 1 or e == 4 and 2 or 3
end
D.turno = turno

-- en la pantalla del equipo no se puede sacar a un Pokemon del companero (salvo que no te quede ninguno)
local duenos = {}
local function filtrar(k, q)
  if q == 3 or k & 1 == 0 or IsInMenu() ~= 3 then return k end
  local g = G()
  local puesto = emu:read8((D.menuEquipo or 0x203B0A0) + 9)
  if puesto > 5 then return k end
  local function de(i) return duenos[emu:read32(g.gParty + i * TAM)] end
  if de(puesto) == q or not de(puesto) then return k end
  for i = 2, 5 do
    if de(i) == q and psDe(leerMon(g.gParty + i * TAM)) > 0 then return k & ~1 end
  end
  return k
end
function D.esMio(pers) return duenos[pers] == (soyA and 1 or 2) end
function D.soyA() return soyA end
function D.apuntarDuenos(huecosA)
  duenos = {}
  for i = 0, 5 do
    local pers = emu:read32(G().gParty + i * TAM)
    if pers ~= 0 then duenos[pers] = huecosA & (1 << i) ~= 0 and 1 or 2 end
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
  return (s * 31 + emu:read32(g.gSaveBlock1Ptr - 8)) & 0xFFFFFFFF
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
  if r.paso == 1 then
    llamar({{0x8292408, 0, NOTA}})                                -- limite de nivel de la partida
    r.paso, r.espera = 2, 3
  elseif r.paso == 2 then
    local tope = math.min(emu:read32(NOTA) & 0xFF, 100)
    local lista = {}
    for i = 1, r.n do
      local d = g.gParty + (i - 1) * TAM
      local m = leerMon(d)
      local falta = r.mejor - (r.ganado[i] or 0)
      if falta > 0 and (m:byte(20) & 6) == 2 and nivel(m) < tope then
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
  elseif ruta(D.companero()) then                                          -- era otro: ahora le toca a A entrar en el de B
    fase, esperaDesde, D.rotulado = "pido", cont, nil
    mandar(D.companero(), "P", "")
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
  local n = 0
  for i = 1, 6 do
    ponerMon(g.gParty + (i - 1) * TAM, base[i])
    if (base[i]:byte(20) & 2) ~= 0 then n = i end
  end
  emu:write8(g.gPartyCount, n)
  -- todo el equipo gana la misma experiencia que el que mas ha ganado
  if QUETZAL then
    D.repartoQuetzal(n, mejor, ganado, not soyA and resultado == 1 and D.normal and not (congelado and congelado.mismo) and trainer or nil)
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
local reloj = os.clock
local aplicar = 0
function D.fotograma()
  cont = cont + 1
  D.red()
  local g = G()
  if not g or not MPBattleAddress or not MPBattleAddress[GameID] then return end
  comprobarJuego()
  seguirReparto()
  local a = MPBattleAddress[GameID]
  if fase == "lucha" then
    if F > 60 and IsInMenu() == 0 then terminar() return end      -- de vuelta en el mapa
    if not rivalVisto and F < 600 then completarRival() end
    local ahora = D.pulsadas and D.pulsadas() or emu:getKeys()
    teclasMias[F + D.retardo] = ahora
    mandar(D.companero(), "T", string.pack("<I4H", F + D.retardo, ahora))
    if F % 60 == 30 then
      sumas[F] = suma()
      mandar(D.companero(), "S", string.pack("<I4I4", F, sumas[F]))
    end
    local t0 = reloj()
    while not teclasSuyas[F] do
      D.red()
      if WEB and not teclasSuyas[F] then coroutine.yield() end           -- navegador: deja que lleguen los mensajes
      if reloj() - t0 > 15 or not ruta(D.companero()) then
        log("El companero se ha desconectado: sigues tu solo el combate")
        D.abandonado = true
        break
      end
    end
    local mia, suya = teclasMias[F] or 0, teclasSuyas[F] or 0
    if D.abandonado then setmetatable(teclasSuyas, {__index = function() return 0 end}) end
    local kA, kB = soyA and mia or suya, soyA and suya or mia
    local q = turno()
    if D.abandonado then q = 3 end
    aplicar = filtrar(q == 1 and kA or q == 2 and kB or (kA | kB), q)
    botones(aplicar)
    teclasMias[F], teclasSuyas[F] = nil, nil
    F = F + 1
    D.F = F
    return
  end
  if cont % 60 == 0 then presentarse() end
  local cb = emu:read32(g.gMainCallback)
  if (not fase or fase == "voy" and not propio) and cb == a.initbattle + 1 and D.antesCb ~= cb and emu:read32(g.gBattleTypeFlags) & ~1 == 8 and deHistoria()
    and yaGanado(emu:read16(a.opp), mapa(), true) then
    emu:write8(a.outcome, 1)
    emu:write32(g.gMainCallback, emu:read32(g.gMainCallback + 4))          -- gMain.savedCallback: lo que hace el juego al acabar el combate
    log("A este rival ya lo ganasteis juntos: sigue la historia")
    if WEB then _log("@aviso A este rival ya lo ganasteis juntos: no hay que repetir el combate.") end
  elseif not fase and cb == a.initbattle + 1 and D.antesCb ~= cb then
    if D.saltar then D.saltar = false
    elseif emu:read32(g.gBattleTypeFlags) & ~1 == 8 and ruta(D.companero()) and buscarQuieto() then
      fase = "pido"
      esperaDesde = cont
      emu:write32(g.gMainCallback, quieto)
      D.rotulado = nil
      mandar(D.companero(), "P", "")
      log("Esperando a tu companero para el combate...")
    end
  elseif fase == "pido" then
    rotulo(D.ROTULO)
    if (cont - esperaDesde) % 120 == 0 then mandar(D.companero(), "P", "") end
    if not ruta(D.companero()) then D.solo("el companero se ha desconectado")
    elseif cont - esperaDesde > 120 and emu:getKeys() & 0x304 == 0x304 then D.solo("has pulsado L + R + SELECT") end
  elseif fase == "voy" and not ruta(D.companero()) then
    descongelar()
  elseif fase == "voy" and congelado then rotulo(D.ROTULO2)
  elseif fase == "sigo" then
    rotulo(D.ROTULO2)
    if not reparto then seguirMio() end
  elseif fase == "voy" and cb == a.initbattle + 1 and D.antesCb ~= cb and D.compatible and emu:read32(g.gBattleTypeFlags) & ~1 == 8 and buscarQuieto() then
    unirse()
  elseif fase == "voy" and not propio and not reparto and libre() then
    local eq = miEquipo()
    propio = emu:saveStateBuffer(0)
    mandar(D.companero(), "E", eq)
    log("Tu companero empieza un combate: entras con el")
  end
  D.antesCb = cb
end
D.ROTULO2 = {"¡COMBATE POR PAREJAS!", "Entras con tu compañero..."}
D.ROTULO = {"¡COMBATE POR PAREJAS!", "Esperando a tu compañero...", "(tiene que estar libre en el mapa)", "", ROTULO_PIE}
function D.fase() return tostring(fase) end
callbacks:add("frame", function()
  local ok, e = xpcall(D.fotograma, debug.traceback)
  if not ok and D.error ~= e then D.error = e log("ERROR: %s", e) end
end)
