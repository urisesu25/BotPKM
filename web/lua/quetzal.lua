-- Quetzal: cada jugador ve la skin que llevan los demas. Todos tienen el mismo juego, asi que basta con decir
-- donde estan los dibujos dentro de la ROM y los 16 colores; cada uno los lee de su propia copia
local D = Duo
local skins, mia, antes, n = {}, "", "", 0         -- skins[id del jugador] = {tablas = {[clase] = direccion}, clave = paleta}

local function tabla(p) return MPInRom(p) and MPInRom(emu:read32(p)) and (emu:read16(p + 4) == 0x100 or emu:read16(p + 4) == 0x200) end

-- lo que llevo puesto: id, clase (0 a pie, 1 bici, 2 surf, 5 bici acro), direccion de los dibujos y colores
local function leer()
  local g = gAddress[GameID]
  local av, s = g.gPlayerAvatar, emu:read8(g.gPlayerAvatar + 4)
  if s >= 64 or PositionData.Underwater then return nil end
  local sp = g.gSpriteData + s * (MPSpriteSize or 0x44)
  local p = emu:read32(sp + 0xC)
  local f = emu:read8(av)
  if not tabla(p) then return nil end
  return string.pack("<BBI4", PlayerID, (f & 8) ~= 0 and 2 or (f & 2) ~= 0 and 1 or (f & 4) ~= 0 and 5 or 0, p) .. emu:readRange(g.gPaletteUnfaded + 0x200 + 32 * (emu:read8(sp + 5) >> 4), 32)
end

callbacks:add("frame", function()
  n = n + 1
  if n % 15 ~= 0 or not MPCompat.Skins or D.activo or not GameID or not gAddress[GameID] or (PlayerID or 0) == 0 or IsInMenu() ~= 0 then return end
  local t = leer()
  if t and t == antes and (t ~= mia or n % 240 == 0) then            -- dos veces igual: no es un momento de cambio
    mia = t
    for k = 1, D.MAX do if k ~= D.yo and D.hay(k) then D.mandar(k, "K", t) end end
  end
  antes = t
end)

D.manejar.K = function(_, t)
  if not MPCompat.Skins or #t ~= 38 then return end
  local id, clase, p = string.unpack("<BBI4", t)
  if not tabla(p) then return end
  local s = skins[id] or {tablas = {}}
  skins[id] = s
  if clase == 0 and s.tablas[0] ~= p then s.tablas = {} end           -- otra skin
  s.tablas[clase] = p
  s.clave = "SKIN" .. id
  OGSPalettes[s.clave] = {string.unpack("<" .. ("H"):rep(16), t, 7)}
  OGSPalettes[s.clave][17] = nil
  OGSTags[s.clave] = 0xFB20 + id
end

-- numero de dibujo en la tabla del juego para cada postura de GBA-PK
local PIE = {2, 1, 0, 7, 8, 5, 6, 3, 4, [19] = 11, [20] = 16, [21] = 17, [22] = 10, [23] = 14, [24] = 15, [25] = 9, [26] = 12, [27] = 13}
local BICI = {[10] = 2, [11] = 1, [12] = 0, [13] = 7, [14] = 8, [15] = 5, [16] = 6, [17] = 3, [18] = 4}
for i = 54, 65 do BICI[i] = i < 58 and 2 or i < 62 and 0 or 1 end
local SURF = {[34] = 0, [35] = 1, [36] = 2}

function MPSkinDibujo(id, hueco, item)
  local s = skins[id]
  if not s then return false end
  local a, p, k = item.Animation
  if PIE[a] then p, k = s.tablas[0], PIE[a]
  elseif BICI[a] then p, k = s.tablas[1] or s.tablas[5], BICI[a]
  elseif SURF[a] then p, k = s.tablas[2], SURF[a] end
  if not p then return false end
  local d, t = emu:read32(p + 8 * k), emu:read16(p + 8 * k + 4)
  if emu:read8(p + 6) == 1 then                                        -- pokeemerald-expansion: una sola entrada con las posturas seguidas
    d, t = emu:read32(p) + k * emu:read16(p + 4), emu:read16(p + 4)   -- (overworld_ascending_frames, relativeFrames)
  end
  if not MPInRom(d) or (t ~= 0x100 and t ~= 0x200) then return false end
  local v = MPHw.OBJ_TILES + MPBankTile(hueco) * 32
  if SURF[a] and t == 0x100 then                                      -- sobre la montura va de pie: centrado en el dibujo de 32x32
    for i = 0, 15 do
      local c = i % 4
      for j = 0, 28, 4 do emu:write32(v + 32 * i + j, (c == 1 or c == 2) and emu:read32(d + 32 * (2 * (i // 4) + c - 1) + j) or 0) end
    end
    return true
  end
  for i = 0, t - 4, 4 do emu:write32(v + i, emu:read32(d + i)) end
  item.SpriteSize = t == 0x100 and "16x32" or "32x32"
  return true
end

-- hueco de colores para la skin: el que ya tiene, uno igual que haya cargado el juego, o uno libre
function MPSkinPaleta(id)
  local s, o = skins[id], OGSAddress[GameID]
  if not s or not o then return nil end
  local c, mio, libre = s.clave, nil, nil
  for h = 15, 0, -1 do
    local t = emu:read16(o.tags + h * (o.paso or 2))
    if t == OGSTags[c] then mio = h elseif t == 0xFFFF and not libre then libre = h end
  end
  if not mio then
    for h = 0, 15 do if emu:read16(o.tags + h * (o.paso or 2)) ~= 0xFFFF and OGSSlotHolds(h, OGSPalettes[c]) then return h end end
    if not libre then return OGSNearestLoaded(OGSPalettes[c]) end
    mio = libre
    emu:write16(o.tags + mio * (o.paso or 2), OGSTags[c])
  end
  OGSClaimed[c], OGSUsed[c] = mio, true
  ApplyPalette(OGSPalettes[c], mio)
  return mio
end
function MPSkinVer() local t = {} for i, s in pairs(skins) do for k, p in pairs(s.tablas) do t[#t + 1] = string.format("%d:%d=%08X", i, k, p) end end return table.concat(t, " ") end

-- El aleatorio de Quetzal saca los Pokemon de unas listas. Aqui se quitan los de generaciones de mas (GENERACION, opcion de la sala),
-- y a los iniciales se les da otra lista: los que evolucionan dos veces, sin contar formas de Alola, Galar, Hisui o Paldea
-- Tampoco evolucionan a uno de una generacion de mas. Quetzal trae ya tres iniciales de la 10: no salen nunca
local LIMITES = {151, 251, 386, 493, 649, 721, 809, 905, 1025}
local function ajustar()
  local rom, max = emu.memory.cart0, GENERACION or 9
  local EVO, FASE, DEX = 0x5A8600, 0x5D2CF0, 0x555F08                   -- 11 evoluciones de 8 bytes por especie; fase (0, 1, 2); numero nacional
  local function dex(e) return rom:read16(DEX + 2 * e) end
  local function forma(e) return e > 898 and dex(e) < 899 or e > 1222 and dex(e) < 906 end
  local function gen(e)
    if e > 898 and e < 949 then return 6 end                            -- megaevoluciones
    if e > 1380 and e < 1469 then return 8 end                          -- Alcremie de colores y Gigamax
    if forma(e) then if e < 967 then return 7 elseif e < 986 or e > 1222 and e < 1244 then return 8 elseif e > 1243 then return 9 end end
    for g, d in ipairs(LIMITES) do if dex(e) <= d then return g end end
    return 10
  end
  local function sube(e, fase)
    for k = 0, 10 do
      local o = EVO + 88 * e + 8 * k
      local a = rom:read16(o + 4)
      if rom:read16(o) ~= 0 and a > 0 and a < 1529 and rom:read8(FASE + a) == fase and not forma(a) and gen(a) <= max and dex(a) ~= dex(e)
        and (fase == 2 or sube(a, 2)) then return true end
    end
    return false
  end
  local t = {}
  for i = 0, 459 do
    local e = rom:read16(0x5D4306 + 2 * i)
    if not forma(e) and gen(e) <= max and sube(e, 1) then t[#t + 1] = e end
  end
  if #t < 9 then return 0 end
  for i = 0, 0x43F do rom:write16(0x1FFC000 + 2 * i, t[i % #t + 1]) end
  for _, p in ipairs {0xA59C4, 0xA5A24, 0xA5AB8, 0xA5BD4, 0xA5C48, 0xA5CA0} do rom:write32(p, 0x9FFC000) end
  -- listas: segunda evolucion, todos, sin legendarios, basicos, primera evolucion, megas, legendarios
  local finales
  for _, l in ipairs {{0x5D499A, 130}, {0x5D3A86, 0x440}, {0x5D32EA, 0x3CE}, {0x5D4306, 460}, {0x5D469E, 382}, {0x5D4A9E, 95}, {0x5D4B5C, 114}} do
    local bien, k = {}, 0
    for i = 0, l[2] - 1 do local e = rom:read16(l[1] + 2 * i) if gen(e) <= max then bien[#bien + 1] = e end end
    finales = finales or bien
    if #bien == 0 then bien = finales end                               -- antes de la 6 no hay megas
    for i = 0, l[2] - 1 do if gen(rom:read16(l[1] + 2 * i)) > max then rom:write16(l[1] + 2 * i, bien[k % #bien + 1]) k = k + 1 end end
  end
  if max < 9 then
    for e = 1, 1528 do                                                  -- evoluciones que cruzan el limite (tambien las de bebe, para los huevos)
      local dentro = gen(e) <= max
      for k = 0, 10 do
        local o = EVO + 88 * e + 8 * k
        local a = rom:read16(o + 4)
        if rom:read16(o) ~= 0 and a > 0 and a < 1529 and (gen(a) <= max) ~= dentro then rom:write32(o, 0) rom:write32(o + 4, 0) end
      end
    end
  end
  return #t
end
-- Nuzlocke de Quetzal, "no contar los repetidos": el juego solo mira si ya tienes ese mismo Pokemon. Aqui cuenta toda su linea evolutiva (y sus formas),
-- y en el primer encuentro de cada ruta, andando o pescando, se vuelve a elegir hasta que salga uno que no tengas. Si todos los de la ruta
-- estan repetidos, sale uno, pero no gasta la ruta. Ademas, en la arena nunca salen salvajes (suelo 0x21; el juego lo lleva como opcion)
local function repetidos()
  local rom = emu.memory.cart0
  local EVO, DEX, FAM, LISTA2, COD = 0x5A8600, 0x555F08, 0x1FFD000, 0x1FFE000, 0x1FFDC00
  if rom:read32(0x11041C) ~= 0x4657B5F0 or rom:read32(0x110F88) ~= 0x1C06B570 or rom:read16(0xC8676) ~= 0xD101 then return false end
  local jefe, numero = {}, {}                                       -- jefe[especie]: cabeza de su familia
  for e = 1, 1528 do jefe[e] = e end
  local function raiz(e) while jefe[e] ~= e do e = jefe[e] end return e end
  for e = 1, 1528 do
    local d = rom:read16(DEX + 2 * e)
    if d > 0 then if numero[d] then jefe[raiz(e)] = raiz(numero[d]) else numero[d] = e end end
    for k = 0, 10 do
      local o = EVO + 88 * e + 8 * k
      local a = rom:read16(o + 4)
      if rom:read16(o) ~= 0 and a > 0 and a < 1529 then jefe[raiz(a)] = raiz(e) end
    end
  end
  local fam = {}
  for d, e in pairs(numero) do local r = raiz(e) fam[r] = fam[r] or {} table.insert(fam[r], d) end
  rom:write16(LISTA2, 0)
  local sitio, p = {}, 2
  for r, l in pairs(fam) do
    sitio[r] = p
    for _, d in ipairs(l) do rom:write16(LISTA2 + p, d) p = p + 2 end
    rom:write16(LISTA2 + p, 0) p = p + 2
  end
  if p > 0x1800 then return false end
  rom:write16(FAM, 0)
  for e = 1, 1528 do rom:write16(FAM + 2 * e, sitio[raiz(e)] or 0) end
  local c =                                                            -- (codigo del procesador, hecho con un ensamblador)
    "10b50004c00b4949085a49490c182088002808d00121474b00f008f8000601d10234f4e7012010bc02bc0847184700b541490968414a895c10221142" ..
    "03d0fff7dfff400000e0002002bc084700b53c4bfff7ecff000610d037490968374a895c1022114209d0374bfff7e0ff364bfff7ddff000601d10120" ..
    "00e0002002bc084787b002900391049205930c9c00940d9d01950026fff7daff070002980399049a059b00f012f80006050e09d0002f07d02088fff7" ..
    "a5ff002802d001363c2eecd3280007b0f0bc02bc0847f0b557464e464546e0b481b01d4c2047f0b581b004000d001600fff7b2ff0090002720002900" ..
    "320000f014f80004030c0099002909d008b41800fff77cff08bc002802d001373c2febd3180001b0f0bc02bc084770b506000d0010000a4b18470000" ..
    "00d0ff0900e0ff0979cf1108c0550003d4020000691c29085d1e29084120290829041108910f1108"
  for i = 0, #c // 4 - 1 do local x = tonumber(c:sub(4 * i + 1, 4 * i + 4), 16) rom:write16(COD + 2 * i, (x & 255) << 8 | x >> 8) end
  local function salta(o, t) for i, x in ipairs(t) do rom:write16(o + 2 * i - 2, x) end end
  salta(0x1075F0, {0x4900, 0x4708, 0xDC2F, 0x9FF})                     -- ¿lo tienes ya?
  salta(0x11041C, {0xB5F0, 0x4C01, 0x4720, 0x46C0, 0xDC81, 0x9FF})     -- elegir el salvaje, andando
  salta(0x110F88, {0x4B00, 0x4718, 0xDCDB, 0x9FF})                     -- y pescando
  rom:write16(0xC8676, 0x46C0)                                         -- la arena
  return true
end
-- Fosiles con el Nuzlocke de Quetzal: el juego no da ningun Pokemon regalado en una zona ya estrenada y el cientifico dice "las CAJAS
-- estan llenas". Aqui el cientifico de los fosiles (special 0x237) pasa 0xFF al dar el Pokemon, como los regalos que el juego si permite,
-- asi que todos los fosiles se pueden regenerar (y en modo aleatorio salen al azar, como siempre)
local function fosiles()
  local rom = emu.memory.cart0
  local antes = {0x4C09, 0x4808, 0x8800, 0x2100, 0x9100, 0x9101}
  for i, x in ipairs(antes) do if rom:read16(0x20DC90 + 2 * i - 2) ~= x then return false end end
  if rom:read16(0x20DCAA) ~= 0x8020 or rom:read32(0x20DCB4) ~= 0x020390C8 then return false end
  for i, x in ipairs({0x4C08, 0x8820, 0x21FF, 0x9100, 0x2100, 0x9101}) do rom:write16(0x20DC90 + 2 * i - 2, x) end
  rom:write16(0x20DCAA, 0x80A0)                                        -- el resultado va a VAR_RESULT, 4 bytes despues de VAR_0x8004
  return true
end
-- Legendarios con el Nuzlocke de Quetzal: se pueden capturar siempre, aunque la zona ya este gastada, y no gastan la captura de la zona.
-- El juego ya tiene un caso en el que perdona la zona (0x82B0A1C): aqui entran tambien los combates marcados como legendario (0x2000) o errante (0x400)
local function legendarios()
  local rom = emu.memory.cart0
  local COD, GASTA = 0x1FFDE00, 0x48044
  if rom:read16(0x10770A) ~= 0x2800 or rom:read32(0x10770C) ~= 0x4802D006 or rom:read32(GASTA) ~= 0x02C0837A then return false end
  for i, x in ipairs({0x4809, 0x7801, 0x2900, 0xD002, 0x7881, 0x2900, 0xD108, 0x4807, 0x6800, 0x2124, 0x0209, 0x4208, 0xD102, 0x4805, 0x4700, 0x46C0,
    0x2100, 0x4804, 0x4700, 0x46C0}) do rom:write16(COD + 2 * i - 2, x) end
  for i, x in ipairs({0x0203EE8C, 0x02022FBC, 0x0810771D, 0x08107775}) do rom:write32(COD + 0x24 + 4 * i, x) end
  rom:write16(0x107706, 0x4801) rom:write16(0x107708, 0x4700) rom:write16(0x10770A, 0x46C0) rom:write32(0x10770C, 0x8000001 + COD)
  rom:write32(GASTA, 0x02C0A77A)                                       -- combates que no gastan la zona
  return true
end
local puesto, familias, fosil, legend
callbacks:add("frame", function() if not puesto and MPCompat.Skins then familias = repetidos() fosil = fosiles() legend = legendarios() puesto = ajustar() end end)
-- Al empezar un combate de legendario se avisa a la pagina, para que deje de guardar sola
local conLegendario = false
callbacks:add("frame", function()
  if emu:currentFrame() % 10 ~= 0 then return end
  local ahora = IsInMenu() == 2 and emu:read32(0x2022FBC) & 0x2400 ~= 0
  if ahora and not conLegendario then _log("@legendario") end
  conLegendario = ahora
end)
function MPLegendariosVer() return tostring(legend) end
function MPFosilesVer() return tostring(fosil) end
function MPFamiliasVer() return tostring(familias) end
function MPInicialesVer() return tostring(puesto) end

-- Partida nueva: las reglas y la region se eligen en la web (REGLASQ: region y una letra por regla). Al llegar a esas dos pantallas del
-- juego, se rellenan y se aceptan solas
local REGION, MENU, LISTA, REGLAS = 0x82B4675, 0x802CB79, 0x203EE68, 0x828B621
local nueva, pantalla, t, pulsada, listo = false, 0, 0, nil, false
local function pulsar(b) pulsada = {b, 6} end
local A, DER, ARR, R = 0, 4, 6, 8
callbacks:add("frame", function()
  if not REGLASQ or #REGLASQ ~= 76 or not MPCompat.Skins then return end
  local cb = emu:read32(0x3002664)
  if cb ~= pantalla then
    pantalla, t = cb, 0
    if cb == MENU then nueva = true elseif cb ~= REGION and cb ~= REGLAS then if listo then listo = false _log("@listoreglas") end if IsInMenu() == 0 then nueva = false end end
  end
  t = t + 1
  if not nueva then return end
  if cb == REGION then
    local r = tonumber(REGLASQ:sub(1, 1))
    if r > 2 then return end
    if not listo then listo = true _log("@poniendoreglas") end
    if t >= 60 and t % 30 == 0 then
      local k = (t - 60) // 30
      if k < r then pulsar(DER) elseif k == r then pulsar(A) end
    end
  elseif cb == REGLAS then
    if not listo then listo = true _log("@poniendoreglas") end
    if t < 40 then return end
    local p = emu:read32(LISTA)
    if p >> 24 ~= 2 then return end
    for i = 0, 74 do emu:write8(p + 1 + i, tonumber(REGLASQ:sub(i + 2, i + 2), 36)) end
    if t % 50 == 0 then
      local k = t // 50
      if k <= 5 then pulsar(R) elseif k == 6 then pulsar(ARR) elseif k == 7 then pulsar(A) end
    end
  end
end)
callbacks:add("keysRead", function()
  if not pulsada then return end
  emu:addKey(pulsada[1])
  pulsada[2] = pulsada[2] - 1
  if pulsada[2] == 0 then pulsada = nil end
end)
