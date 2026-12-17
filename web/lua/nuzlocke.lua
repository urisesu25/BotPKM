-- Reglas Nuzlocke (LGPika, Rojo Fuego y Pokemon Murcia; Quetzal trae las suyas):
--  * el Pokemon que se debilita ya no vuelve a luchar      * solo vale uno atrapado por zona
--  * mientras la zona esta por estrenar no sale nadie de la familia (evoluciones) de los que ya se han tenido
-- La lista la guarda la pagina (linea "@nuz ..."), y se reconoce cada Pokemon por su numero de personalidad.
local D, g, a = Duo, gAddress[GameID], MPBattleAddress[GameID]
local MU = GameID == "BPEE" and not QUETZAL and MPPareja          -- Pokemon Murcia (pokeemerald-expansion): sus tablas son otras
if GameID ~= "BPR1" and GameID ~= "BPRS" and not MU then return end
Nuz = {caidos = {}, zonas = {}, fam = {}, id = nil, n = 0, z = 0}
local N = Nuz
local function avisar(t) _log("@aviso " .. t) end
local function guardar()
  local t = {"id " .. (N.id or 0)}
  for p, v in pairs(N.caidos) do t[#t + 1] = "c " .. p .. " " .. v end
  for z, p in pairs(N.zonas) do t[#t + 1] = "z " .. z .. " " .. p end
  for e in pairs(N.fam) do t[#t + 1] = "e " .. e end
  N.n, N.z = 0, 0
  for _ in pairs(N.caidos) do N.n = N.n + 1 end
  for _ in pairs(N.zonas) do N.z = N.z + 1 end
  _log("@nuz " .. N.n .. " " .. N.z .. "\n" .. table.concat(t, "\n"))
end
local f = io.open("nuzlocke.txt")
if f then
  for l in f:lines() do
    local k, x, y = l:match("^(%a+) (%d+) ?(.*)$")
    if k == "id" then N.id = tonumber(x) elseif k == "c" then N.caidos[tonumber(x)] = y elseif k == "z" then N.zonas[tonumber(x)] = tonumber(y) elseif k == "e" then N.fam[tonumber(x)] = true end
  end
  f:close()
end
guardar()
N.guardar = guardar

local RARAS = {[0x17] = "á", [0x1B] = "é", [0x6F] = "í", [0x23] = "ó", [0x27] = "ú", [0x29] = "ñ", [0] = " ", [0xB5] = "♂", [0xB6] = "♀", [0xAD] = ".", [0xAE] = "-"}
local function mote(dir)
  local t = {}
  for i = 0, 9 do
    local c = emu:read8(dir + 8 + i)
    if c == 255 then break end
    t[#t + 1] = c >= 0xBB and c < 0xD5 and string.char(c - 0xBB + 65) or c >= 0xD5 and c < 0xEF and string.char(c - 0xD5 + 97) or c >= 0xA1 and c < 0xAB and string.char(c - 0xA1 + 48) or RARAS[c] or ""
  end
  return (table.concat(t):gsub("%s+$", ""))
end
local function cuantos() return math.min(emu:read8(g.gPartyCount), 6) end

-- Familias. N.fam: la primera especie de cada familia que ya se ha tenido
local T = MU and {n = 1585} or GameID == "BPR1" and {wild = 0x736860, evo = 0xAA19D0, n = 978, dex = 0xA9E40A} or {wild = 0x3C53A8, evo = 0x254F1C, n = 412, dex = 0x24D7B4}
local ROM, padre = 0x8000000, {}
local function ficha(s) return MU.especies + 264 * s end            -- (Murcia) gSpeciesInfo: n.º de la Pokedex en +60, evoluciones en +160
for s = 1, T.n - 1 do
  if MU then
    local p = emu:read32(ficha(s) + 160)
    if p >= ROM and p < ROM + 0x2000000 then
      for k = 0, 15 do
        local o = p + 12 * k
        local m, h = emu:read16(o), emu:read16(o + 4)
        if m == 0xFFFF then break end
        if m > 0 and h > 0 and h < T.n and h ~= s and not padre[h] then padre[h] = s end
      end
    end
  else
    for k = 0, 4 do
      local o = ROM + T.evo + 40 * s + 8 * k
      local m, h = emu:read16(o), emu:read16(o + 4)
      if m > 0 and m < 31 and h > 0 and h < T.n and h ~= s and not padre[h] then padre[h] = s end
    end
  end
end
local nacional = {}                                                 -- (Murcia) especie -> n.º de la Pokedex, para mirar las atrapadas
if MU then for s = 1, T.n - 1 do local d = emu:read16(ficha(s) + 60) if d > 0 and d <= 1032 then nacional[s] = d end end end
local function familia(s)
  for _ = 1, 4 do if not padre[s] then break end s = padre[s] end
  return s
end
N.familia = familia
local function especie(d)
  local p, o = emu:read32(d), emu:read32(d + 4)
  for j, v in ipairs(MPSubOrder[p % 24]) do if v == 1 then return (emu:read32(d + 32 + (j - 1) * 12) ~ p ~ o) & (MU and 0x7FF or 0xFFFF) end end
end
local function apuntarFamilias()             -- las del equipo y las que la Pokedex da por atrapadas
  local hay = false
  local function una(s) if s and s > 0 and s < T.n then local f = familia(s) if not N.fam[f] then N.fam[f] = true hay = true end end end
  for i = 0, math.min(emu:read8(g.gPartyCount), 6) - 1 do
    local d = g.gParty + i * 100
    if not N.caidos[emu:read32(d)] then una(especie(d)) end        -- (los que no valen, como los de Twitch, no cuentan)
  end
  if MU then                                                         -- la Pokedex de atrapados va en SaveBlock1 (dexCaught, +13849)
    local b = emu:read32(g.gSaveBlock1Ptr) + 13849
    for s, d in pairs(nacional) do if emu:read8(b + (d - 1) // 8) >> (d - 1) % 8 & 1 ~= 0 then una(s) end end
  else
    local b = emu:read32(g.gSaveBlock2Ptr) + 0x28
    for s = 1, T.n - 1 do
      local d = emu:read16(ROM + T.dex + 2 * s)
      if d > 0 and d < 387 and emu:read8(b + (d - 1) // 8) >> (d - 1) % 8 & 1 ~= 0 then una(s) end
    end
  end
  if hay then guardar() end
end
local cambiadas, puesto = {}, ""
local function dejarComoEstaban()
  for o, e in pairs(cambiadas) do emu.memory.cart0:write16(o, e) end
  cambiadas = {}
end
local function salvajes()                     -- en una zona por estrenar, los repetidos dejan su sitio a otros de la misma lista
  local sb = emu:read32(g.gSaveBlock1Ptr)
  local mg, mn, z = emu:read8(sb + 4), emu:read8(sb + 5), emu:read8(g.gMapHeader + 0x14)
  local c = 0
  for _ in pairs(N.fam) do c = c + 1 end
  local ahora = table.concat({mg, mn, z, N.zonas[z] and 1 or 0, c, N.id or 0}, ".")
  if ahora == puesto then return end
  puesto = ahora
  dejarComoEstaban()
  if N.zonas[z] then return end
  local function lista(l, n)                                         -- cambia en la ROM los de una lista de salvajes
    local buenos = {}
    for i = 0, n - 1 do local e = emu:read16(l + 4 * i + 2) if not N.fam[familia(e)] then buenos[#buenos + 1] = e end end
    if #buenos == 0 then return end
    local q = 0
    for i = 0, n - 1 do
      local d = l + 4 * i + 2
      local e = emu:read16(d)
      if N.fam[familia(e)] and not cambiadas[d - ROM] then
        cambiadas[d - ROM] = e
        emu.memory.cart0:write16(d - ROM, buenos[q % #buenos + 1])
        q = q + 1
      end
    end
  end
  if MU then                                                         -- gWildMonHeaders: 84 bytes; 4 horas del dia x 5 listas
    local o = MU.salvajes
    while o and emu:read8(o) ~= 255 do
      if emu:read8(o) == mg and emu:read8(o + 1) == mn then
        for t = 0, 3 do for k, n in ipairs({12, 5, 5, 10, 3}) do
          local info = emu:read32(o + 4 + 20 * t + 4 * (k - 1))
          local l = info ~= 0 and emu:read32(info + 4) or 0
          if l ~= 0 then lista(l, n) end
        end end
      end
      o = o + 84
    end
    return
  end
  local o = ROM + T.wild
  while emu:read8(o) ~= 255 do
    if emu:read8(o) == mg and emu:read8(o + 1) == mn then
      for k, n in ipairs({12, 5, 5, 10}) do
        local info = emu:read32(o + 4 * k)
        local l = info ~= 0 and emu:read32(info + 4) or 0
        if l ~= 0 then
          local buenos = {}
          for i = 0, n - 1 do local e = emu:read16(l + 4 * i + 2) if not N.fam[familia(e)] then buenos[#buenos + 1] = e end end
          if #buenos > 0 then
            local q = 0
            for i = 0, n - 1 do
              local d = l + 4 * i + 2
              local e = emu:read16(d)
              if N.fam[familia(e)] then
                cambiadas[d - ROM] = e
                emu.memory.cart0:write16(d - ROM, buenos[q % #buenos + 1])
                q = q + 1
              end
            end
          end
        end
      end
    end
    o = o + 20
  end
end

local antes, mapa, enLucha, resultado, rival, zona, avisado, conPareja, nuevos = {}, 0, false, 0, 0, 0, false, false, {}
local function paso()
  if D.reto then antes, mapa, enLucha = {}, 0, false return end          -- equipo contra equipo: es amistoso, no cuenta
  if not D.activo and D.fase() == "nil" and N.id and emu:read32(emu:read32(g.gSaveBlock2Ptr) + 10) ~= N.id and IsInMenu() ~= 0 then antes = {} mapa = 0 return end
  for i = 0, 5 do                                        -- quien acaba de caer (en combate, o por veneno andando)
    local d = g.gParty + i * 100
    local p, ps, tope = emu:read32(d), emu:read16(d + 0x56), emu:read16(d + 0x58)
    local v = antes[i]
    if v and p ~= 0 and v[1] == p and v[2] > 0 and ps == 0 and tope > 0 and tope == v[3] and not N.caidos[p] and (not D.activo or D.esMio(p)) then nuevos[p] = mote(d) end
    antes[i] = {p, ps, tope}
  end
  if emu:read32(g.gMainCallback) & ~1 == g.BattleMainCB2 & ~1 then
    if not enLucha then enLucha, zona, conPareja, rival = true, emu:read8(g.gMapHeader + 0x14), D.activo, 0 end
    resultado = emu:read8(a.outcome)
    local p = emu:read32(g.gEnemyParty)             -- el ultimo que se ha visto: al atrapar, Murcia lo borra antes de acabar el combate
    if p ~= 0 then rival, N.raza, N.mote = p, especie(g.gEnemyParty), mote(g.gEnemyParty) end
  end
  if IsInMenu() == 0 and not D.activo and not enLucha and N.id == emu:read32(emu:read32(g.gSaveBlock2Ptr) + 10) then salvajes() end
  if IsInMenu() ~= 0 or D.activo or D.fase() ~= "nil" or emu:read8(g.gLockControls) ~= 0 then mapa = 0 return end
  mapa = mapa + 1
  if mapa < 10 then return end
  local yo = emu:read32(emu:read32(g.gSaveBlock2Ptr) + 10)
  if N.id ~= yo then N.id, N.caidos, N.zonas, N.fam, nuevos, enLucha = yo, {}, {}, {}, {}, false guardar() end       -- partida nueva
  if enLucha then
    enLucha = false
    local deTwitch = N.twitch
    N.twitch = nil
    if resultado == 7 and not conPareja and rival ~= 0 then
      local repe = not N.zonas[zona] and N.raza and N.fam[familia(N.raza)]
      if deTwitch then N.caidos[rival] = N.mote or "?" avisar("Los salvajes que manda Twitch no valen para el reto: " .. (N.mote or "este") .. " no puede luchar.")
      elseif repe then N.caidos[rival] = N.mote or "?" avisar("Ya tenías uno de la familia de " .. (N.mote or "este") .. ": no puede luchar, pero la zona sigue libre.")
      elseif not N.zonas[zona] then N.zonas[zona] = rival avisar("Primera captura de esta zona: " .. (N.mote or "") .. " se une al reto.")
      else N.caidos[rival] = N.mote or "?" avisar("En esta zona ya habías atrapado uno: " .. (N.mote or "este") .. " no puede luchar.") end
      guardar()
    end
  end
  if mapa == 10 or mapa % 120 == 0 then apuntarFamilias() end
  local n = cuantos()
  if next(nuevos) then
    local solo = n < 2 and N.n == 0 and not next(N.zonas)             -- el primer combate, con un solo Pokemon, no cuenta
    for p, m in pairs(nuevos) do if not solo then N.caidos[p] = m avisar(m .. " ha caído. Ya no podrá volver a luchar.") end end
    nuevos = {}
    guardar()
  end
  local vivos, caido = 0, false
  for i = 0, n - 1 do
    local d = g.gParty + i * 100
    if N.caidos[emu:read32(d)] then caido = caido or emu:read16(d + 0x56) > 0 elseif emu:read16(d + 0x56) > 0 then vivos = vivos + 1 end
  end
  if vivos == 0 then
    if caido and not avisado then avisado = true avisar("Todo tu equipo ha caído. Deja a esos Pokémon en el PC y saca otros; si no te queda ninguno, el reto ha terminado.") end
    return
  end
  avisado = false
  if caido then
    for i = 0, n - 1 do
      local d = g.gParty + i * 100
      if N.caidos[emu:read32(d)] then emu:write16(d + 0x56, 0) emu:write32(d + 0x50, 0) antes[i] = nil end
    end
  end
end
callbacks:add("frame", function()
  local ok, e = pcall(paso)
  if not ok and N.error ~= e then N.error = e _log("ERROR nuzlocke: " .. tostring(e)) end
end)
