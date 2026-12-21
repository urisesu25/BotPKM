-- CÁPSULA MAESTRA (solo Quetzal Alpha 9 v1). En la tienda extra (los dos dependientes que venden la Cápsula y el Parche Habilidad),
-- el dependiente pregunta primero: COMPRAR / CÁPSULA MAESTRA / SALIR. Por 200.000 se elige un Pokémon del equipo y una habilidad
-- entre 6 al azar (de las buenas para combatir). La habilidad pasa a ser la primera de toda su especie en esta partida (la 2.ª y la
-- oculta se quedan), en la ficha de la que el juego saca las habilidades. Con las habilidades al azar del Quetzal, esa ficha la
-- comparten a veces varias especies: cambian todas.
-- Todo son guiones del propio juego que se ponen en un hueco libre del cartucho; los menús, en la lista de opciones n.º 1 del juego
-- (se cambia solo mientras se usa). Lo comprado se apunta en habilidades.txt, que la página guarda con la partida.
-- En los combates con otros (en equipo o entre equipos), todos usan las fichas de quien monta el combate, para que salga igual en todos.
local D = Duo
local C = {}
Capsula = C

local PRECIO = 200000
-- Hueco libre del cartucho del Quetzal: de 0x1FFA124 a 0x1FFAFFF. Desde 0x1FFB000 lo usan otros (Twitch, y parejas.lua necesita un
-- bloque entero sin tocar para los botones del compañero)
local GUION, TEXTOS, MENU, NOMBRES, NPC = 0x1FFA200, 0x1FFA300, 0x1FFA700, 0x1FFA780, 0x1FFAF00
local LISTAS = 0x120E598                   -- las listas de opciones del juego: {menú, cuántas}. Se usa la n.º 1
local HAB, LARGO_HAB = 0x54804B, 17        -- nombres de las habilidades
local INFO, TAM_INFO = 0x55DA18, 36        -- fichas de las especies: las 3 habilidades en +0x18
local AZAR = 0x5D3A86                      -- con habilidades al azar: la ficha que usa cada especie sale de aquí
local ESPECIES = 0x523BFC                  -- nombres de las especies, de 13 en 13
local DEPENDIENTES = {{0x114BC98, 0x8308C9A, 0x8308CA2}, {0x115CAB0, 0x83DD54A, 0x83DD552}}   -- dónde guarda el mapa el guion de cada uno, ese guion y su tienda
local SENAL = 0xCA00                       -- lo que deja el dependiente en la variable 0x8000 (más 1 o 2)
local VAR8000, RESULTADO = 0x20390B4, 0x20390CC   -- variables 0x8000 y 0x800D (lo elegido)
local ARCHIVO = "habilidades.txt"
-- las que pueden salir: buenas para combatir, sin las que rompen el juego (Superguarda, Potencia, Energía Pura, Disfraz, Sombra Trampa, Veleta...)
local BUENAS = {2, 3, 5, 10, 11, 18, 22, 26, 30, 31, 32, 33, 34, 45, 47, 61, 62, 63, 70, 78, 84, 86, 88, 89, 90, 91, 92, 98, 101, 104,
  109, 110, 111, 114, 116, 117, 125, 126, 128, 136, 144, 146, 153, 154, 156, 157, 158, 168, 169, 172, 173, 174, 178, 181, 182, 184,
  198, 202, 206, 224, 226, 227, 228, 229, 233, 234, 235, 236, 246, 255, 262, 263, 272, 281, 282, 290, 292, 299}

local function quetzal() return D.TAM == 104 and GameID and gAddress[GameID] end
local function rom() return emu.memory.cart0 end
local function g() return gAddress[GameID] end

-- ------------------------------------------------------------------ texto del juego
local LETRA = {[" "] = 0, ["À"] = 1, ["Á"] = 2, ["É"] = 6, ["Í"] = 0x5A, ["Ó"] = 0xE, ["Ú"] = 0x12, ["Ñ"] = 0x14, ["á"] = 0x17, ["é"] = 0x1B,
  ["í"] = 0x6F, ["ó"] = 0x23, ["ú"] = 0x27, ["ñ"] = 0x29, ["!"] = 0xAB, ["?"] = 0xAC, ["."] = 0xAD, ["-"] = 0xAE, [","] = 0xB8, ["¿"] = 0x51,
  ["¡"] = 0x52, ["$"] = 0xB7, [":"] = 0xF0, ["\n"] = 0xFE, ["\f"] = 0xFB}
local function aJuego(s)                   -- texto normal -> bytes del juego (sin el 0xFF del final)
  local t = {}
  for _, c in utf8.codes(s) do
    local ch = utf8.char(c)
    if c >= 65 and c <= 90 then t[#t + 1] = 0xBB + c - 65
    elseif c >= 97 and c <= 122 then t[#t + 1] = 0xD5 + c - 97
    elseif c >= 48 and c <= 57 then t[#t + 1] = 0xA1 + c - 48
    else t[#t + 1] = LETRA[ch] or 0 end
  end
  return string.char(table.unpack(t))
end
local function poner(dir, bytes) for i = 1, #bytes do rom():write8(dir + i - 1, bytes:byte(i)) end return dir + #bytes end
local function texto(dir, partes)          -- partes: textos normales o {bytes del juego}. Devuelve la dirección para el guion y la siguiente libre
  local s = {}
  for _, p in ipairs(partes) do s[#s + 1] = type(p) == "table" and p[1] or aJuego(p) end
  return 0x8000000 + dir, poner(dir, table.concat(s) .. "\255")
end
local function leer(dir, max)              -- bytes del juego hasta el 0xFF
  local t = {}
  for i = 0, max - 1 do local b = rom():read8(dir + i) if b == 255 then break end t[#t + 1] = string.char(b) end
  return table.concat(t)
end
local function ptr(p) return string.pack("<I4", p) end
local function nombreHab(a) return {leer(HAB + a * LARGO_HAB, LARGO_HAB)} end
local function miles(n) local s = tostring(n):reverse():gsub("(%d%d%d)", "%1."):reverse() return (s:gsub("^%.", "")) end

-- ------------------------------------------------------------------ guiones
local en = {}                              -- lo que se está haciendo: {paso = función que sigue al acabar el guion}
local listaOrig
local function lista(textos)               -- pone la lista de opciones n.º 1 (o la deja como estaba, sin nada)
  if not listaOrig then listaOrig = {rom():read32(LISTAS + 8), rom():read32(LISTAS + 12)} end
  if not textos then rom():write32(LISTAS + 8, listaOrig[1]) rom():write32(LISTAS + 12, listaOrig[2]) return end
  for i, p in ipairs(textos) do rom():write32(MENU + (i - 1) * 8, p) rom():write32(MENU + (i - 1) * 8 + 4, 0) end
  rom():write32(LISTAS + 8, 0x8000000 + MENU)
  rom():write32(LISTAS + 12, #textos)
end
local function correr(bytes, siguiente)   -- empieza un guion del juego; al acabar se llama a siguiente(lo elegido)
  poner(GUION, bytes)
  local s = g().gScriptLoad
  local x = g().gScriptContext or s + 8
  emu:write8(x, 0) emu:write8(x + 1, 1) emu:write32(x + 4, 0) emu:write32(x + 8, 0x8000000 + GUION) emu:write8(s, 0)
  emu:write8(g().gLockControls, 1)
  en.paso, en.desde = siguiente, 0
end
local function decir(partes, siguiente)   -- un mensaje normal (A para seguir)
  local t = texto(TEXTOS, partes)
  correr("\x6A\x0F\x00" .. ptr(t) .. "\x09\x04\x6C\x02", siguiente or function() end)
end
-- pregunta con opciones: textos son direcciones ya puestas. Devuelve el número elegido (0, 1...) o 127 si pulsa B
local function preguntar(partes, textos, siguiente)
  local t = texto(TEXTOS, partes)
  lista(textos)
  correr("\x6A\x5A\x67" .. ptr(t) .. "\x66\x6F\x00\x00\x01\x00\x68\x6C\x02", function(r) lista() siguiente(r) end)
end
local function siNo(partes, siguiente)    -- sí: 1
  local t = texto(TEXTOS, partes)
  correr("\x6A\x67" .. ptr(t) .. "\x66\x6E\x14\x08\x68\x6C\x02", siguiente)
end

-- ------------------------------------------------------------------ dinero, especies y fichas
local function dineroDir() local a, b = emu:read32(g().gSaveBlock1Ptr), emu:read32(g().gSaveBlock2Ptr) return a + 0x918, emu:read32(b + 0x2C) end
local function dinero() local d, k = dineroDir() return emu:read32(d) ~ k end
local function pagar(n) local d, k = dineroDir() emu:write32(d, (dinero() - n) ~ k) end
local function eleccion(key, v, n)          -- el mismo número al azar que el juego (0x80A6DCC)
  local lim = (~(0xFFFFFFFF % n)) & 0xFFFFFFFF
  local x, r = (key + v) & 0xFFFFFFFF, 0
  for _ = 1, 5 do
    r = ((x + r) * 0x41C64E6D + 0x6073) & 0xFFFFFFFF
    if r < lim then break end
  end
  return r % n
end
local function clave()                     -- el número de entrenador entero (en +0xA de la partida, sin alinear)
  local b = emu:read32(g().gSaveBlock2Ptr)
  return emu:read16(b + 10) | emu:read16(b + 12) << 16
end
local function ficha(especie)              -- la ficha de la que saca el juego las habilidades de esa especie (como hace el juego en 0x809FEEC)
  local b = emu:read32(g().gSaveBlock2Ptr)
  if especie ~= 0 and emu:read8(b + 0x2D0) & 0x80 ~= 0 then                 -- habilidades al azar
    return rom():read16(AZAR + 2 * eleccion(clave(), especie, 1088))
  end
  return especie
end
C.ficha = ficha
local function habs(f) return {rom():read16(INFO + f * TAM_INFO + 0x18), rom():read16(INFO + f * TAM_INFO + 0x1A), rom():read16(INFO + f * TAM_INFO + 0x1C)} end
local orig = {}                            -- lo que traía el cartucho en cada ficha tocada
local function conPrimera(f, a) local o = orig[f] or habs(f) return {a, o[2], o[3]} end   -- solo cambia la 1.ª
local function ponerHabs(f, t)
  orig[f] = orig[f] or habs(f)
  for i = 1, 3 do rom():write16(INFO + f * TAM_INFO + 0x16 + 2 * i, t[i]) end
end

-- ------------------------------------------------------------------ lo comprado: habilidades.txt (una línea por ficha: partida, ficha, habilidad)
C.mias = {}                                -- [ficha] = habilidad, de esta partida
local partida, puestas = nil, {}           -- puestas: [ficha] = habilidad que hay ahora en el cartucho por mí
local function leerArchivo()
  local t, f = {}, io.open(ARCHIVO)
  if f then
    for l in f:lines() do local p, fi, a = l:match("^(%d+) (%d+) (%d+)$") if p then t[#t + 1] = {tonumber(p), tonumber(fi), tonumber(a)} end end
    f:close()
  end
  return t
end
local function guardarArchivo()
  local t = {}
  for _, v in ipairs(leerArchivo()) do if v[1] ~= partida then t[#t + 1] = v end end         -- las de otras partidas se quedan
  for fi, a in pairs(C.mias) do t[#t + 1] = {partida, fi, a} end
  local f = io.open(ARCHIVO, "w")
  if not f then return end
  for _, v in ipairs(t) do f:write(v[1], " ", v[2], " ", v[3], "\n") end
  f:close()
end
local function aplicar()                   -- deja el cartucho con mis habilidades (y nada de otras partidas)
  for fi in pairs(puestas) do if not C.mias[fi] and orig[fi] then ponerHabs(fi, orig[fi]) end end
  puestas = {}
  for fi, a in pairs(C.mias) do ponerHabs(fi, conPrimera(fi, a)) puestas[fi] = a end
end
C.aplicar = aplicar
local function contar()                    -- a los demás de la sala: mis fichas cambiadas
  local t = {}
  for fi, a in pairs(C.mias) do t[#t + 1] = string.pack("<HH", fi, a) end
  local s = table.concat(t)
  for n = 1, D.MAX do if n ~= D.yo and D.hay(n) then D.mandar(n, "W", s) end end
end
C.de = {}                                  -- [jugador] = {[ficha] = habilidad}
D.manejar.W = function(de, s)
  local t = {}
  for p = 1, #s - 3, 4 do local fi, a = string.unpack("<HH", s, p) t[fi] = a end
  C.de[de] = t
end
-- combates con otros: mientras dura, las fichas de quien lo monta (n). Al acabar, las mías
local prestado
function D.habsPrestar(n)
  if not quetzal() then return end
  local suyas = C.de[n] or {}
  prestado = true
  for fi in pairs(puestas) do if not suyas[fi] and orig[fi] then ponerHabs(fi, orig[fi]) end end
  for fi, a in pairs(suyas) do ponerHabs(fi, conPrimera(fi, a)) end
end
function D.habsDevolver()
  if not prestado then return end
  prestado = nil
  for fi, t in pairs(orig) do ponerHabs(fi, t) end
  puestas = {}
  aplicar()
end

-- ------------------------------------------------------------------ la compra
local function nombreMon(d) local s = emu:readRange(d + 8, 10) local f = s:find("\255", 1, true) return f and s:sub(1, f - 1) or s end
local function especie(d) return emu:read16(d + 0x28) end
local function huevo(d) return emu:read8(d + 0x13) & 4 ~= 0 end
local function equipo()
  local t = {}
  for i = 0, math.min(emu:read8(g().gPartyCount), 6) - 1 do
    local d = g().gParty + i * D.TAM
    if especie(d) ~= 0 and not huevo(d) then t[#t + 1] = d end
  end
  return t
end
local CANCELAR
local function comprar(d)
  local sp, fi = especie(d), ficha(especie(d))
  local tiene, opciones = {}, {}
  for _, a in ipairs(habs(fi)) do tiene[a] = true end
  local bolsa = {}
  for _, a in ipairs(BUENAS) do if not tiene[a] then bolsa[#bolsa + 1] = a end end
  for _ = 1, 6 do opciones[#opciones + 1] = table.remove(bolsa, math.random(#bolsa)) end
  local textos = {}
  for i, a in ipairs(opciones) do textos[i] = 0x8000000 + HAB + a * LARGO_HAB end
  textos[#textos + 1] = CANCELAR
  local especieNombre = {leer(ESPECIES + sp * 13, 13)}
  preguntar({"\n¿Cuál para los ", especieNombre, "?"}, textos, function(r)
    local a = opciones[r + 1]
    if not a then decir({"¡Vuelve cuando quieras!"}) return end
    siNo({"¿Poner ", nombreHab(a), " de primera\nhabilidad a los ", especieNombre, "? ", miles(PRECIO), "$"}, function(si)
      if si ~= 1 then decir({"¡Vuelve cuando quieras!"}) return end
      if dinero() < PRECIO then decir({"No tienes dinero suficiente."}) return end
      pagar(PRECIO)
      C.mias[fi] = a
      aplicar()
      guardarArchivo()
      contar()
      if WEB then _log("@aviso Cápsula Maestra: guarda la partida para que no se pierda el cambio.") end
      decir({"¡Listo! La primera habilidad de\nlos ", especieNombre, " es ", nombreHab(a), ".\fGuarda la partida para no\nperder el cambio."})
    end)
  end)
end
local function capsula()
  if dinero() < PRECIO then
    decir({"La CÁPSULA MAESTRA cuesta ", miles(PRECIO), "$.\nNo tienes dinero suficiente."})
    return
  end
  local eq, textos, dir = equipo(), {}, NOMBRES
  for i, d in ipairs(eq) do textos[i], dir = texto(dir, {{nombreMon(d)}}) end
  textos[#textos + 1] = CANCELAR
  preguntar({"La CÁPSULA MAESTRA cambia la\nprimera habilidad de una especie.\f¿Para qué POKéMON?"}, textos, function(r)
    local d = eq[r + 1]
    if d then comprar(d) else decir({"¡Vuelve cuando quieras!"}) end
  end)
end
local function dependiente(k)              -- ha hablado con uno de los dos
  local comprarT, siguiente = texto(NOMBRES + 0x400, {"COMPRAR"})
  local capsulaT
  capsulaT, siguiente = texto(siguiente, {"CÁPSULA MAESTRA"})
  CANCELAR = texto(siguiente, {"SALIR"})
  preguntar({"¡Hola! ¿En qué puedo ayudarte?"}, {comprarT, capsulaT, CANCELAR}, function(r)
    if r == 0 then correr("\x6A\x05" .. ptr(DEPENDIENTES[k][3]), function() end)    -- la tienda de siempre (y su despedida)
    elseif r == 1 then capsula()
    else decir({"¡Vuelve cuando quieras!"}) end
  end)
end

-- ------------------------------------------------------------------ cada fotograma
local listo, vuelta = nil, 0
local function preparar()                  -- comprueba que es el cartucho esperado y pone los dependientes
  for _, x in ipairs(DEPENDIENTES) do if rom():read32(x[1]) ~= x[2] and rom():read32(x[1]) ~= 0x8000000 + NPC then return false end end
  if leer(HAB + 22 * LARGO_HAB, LARGO_HAB) ~= aJuego("Intimidación") then return false end
  for k, x in ipairs(DEPENDIENTES) do
    poner(NPC + (k - 1) * 8, "\x16\x00\x80" .. string.pack("<H", SENAL + k) .. "\x02")      -- setvar 0x8000 SENAL+k; end
    rom():write32(x[1], 0x8000000 + NPC + (k - 1) * 8)
  end
  return true
end
callbacks:add("frame", function()
  vuelta = vuelta + 1
  if not quetzal() then return end
  if listo == nil then listo = preparar() end
  if not listo then return end
  local s = emu:read8(g().gScriptLoad)
  if en.paso then                          -- esperando a que acabe el guion
    en.desde = en.desde + 1
    if s == 2 and en.desde > 2 then
      local p = en.paso
      en.paso = nil
      local ok, e = pcall(p, emu:read16(RESULTADO))
      if not ok then lista() log_capsula(e) end
    end
    return
  end
  local v = emu:read16(VAR8000)
  if (v == SENAL + 1 or v == SENAL + 2) and s == 2 and not D.activo and not D.reto then
    emu:write16(VAR8000, 0)
    local ok, e = pcall(dependiente, v - SENAL)
    if not ok then lista() log_capsula(e) end
    return
  end
  if vuelta % 60 == 0 then                 -- la partida (al cargar otra, o una nueva)
    local id = clave()
    if id ~= partida and id ~= 0 then
      partida, C.mias = id, {}
      for _, l in ipairs(leerArchivo()) do if l[1] == id then C.mias[l[2]] = l[3] end end
      if not prestado then aplicar() end
      contar()
    elseif vuelta % 600 == 0 and next(C.mias) then contar() end
  end
end)
function log_capsula(e) if WEB then _log("ERROR capsula: " .. tostring(e)) end end
