-- Canjes de Twitch dentro del juego. La pagina (twitch.js) pide de uno en uno con Tw.pedir y aqui se hacen cuando el jugador esta andando:
-- nunca en un menu, en una escena ni en un combate, para no descuadrar los combates en equipo.
-- Respuesta: "@tw <canje> ok <texto>" o "@tw <canje> no <motivo>" (la pagina devuelve los puntos)
local D = Duo
Tw = {}
local pedido, quieto, horda, espera = nil, 0, nil, 0

local function quetzal() return D.TAM == 104 end
local function g() return gAddress[GameID] end
local function libre()
  if not GameID or not g() or D.activo or D.reto or D.fase() ~= "nil" then return false end
  if not quetzal() and GameID:sub(1, 3) == "BPR" and emu:read8(0x203ADFA) > 1 then return false end      -- "Hagamos memoria..."
  return IsInMenu() == 0 and emu:read8(g().gLockControls) == 0 and emu:read8(g().gScriptLoad) == 2 and LockFromScript == 0
    and emu:read8(g().gPlayerAvatar + 3) ~= 1                                                              -- ni a medio paso
end

-- ------------------------------------------------------------------ el equipo
local RARAS = {[0] = " ", [1] = "À", [2] = "Á", [6] = "É", [0xE] = "Ó", [0x12] = "Ú", [0x14] = "Ñ", [0x5A] = "Í", [0x17] = "á", [0x1B] = "é", [0x6F] = "í", [0x23] = "ó", [0x27] = "ú", [0x28] = "ü",
  [0x29] = "ñ", [0xAD] = ".", [0xAE] = "-", [0xB5] = "♂", [0xB6] = "♀"}
local function mote(d)
  local t = {}
  for i = 0, 9 do
    local c = emu:read8(d + 8 + i)
    if c == 255 then break end
    t[#t + 1] = c >= 0xBB and c < 0xD5 and string.char(c - 0xBB + 65) or c >= 0xD5 and c < 0xEF and string.char(c - 0xD5 + 97) or c >= 0xA1 and c < 0xAB and string.char(c - 0xA1 + 48) or RARAS[c] or ""
  end
  return (table.concat(t):gsub("%s+$", ""))
end
local function ps(d)
  if quetzal() then return emu:read8(d + 0x23) | (emu:read8(d + 0x24) & 3) << 8 | (emu:read8(d + 0x22) >> 6) << 10 end
  return emu:read16(d + 0x56)
end
local function tope(d) return emu:read16(d + (quetzal() and 0x5A or 0x58)) end
local function ponerPs(d, n)
  if quetzal() then
    emu:write8(d + 0x22, emu:read8(d + 0x22) & 0x3F | (n >> 10 & 3) << 6)
    emu:write8(d + 0x23, n & 255)
    emu:write8(d + 0x24, emu:read8(d + 0x24) & 0xFC | n >> 8 & 3)
  else emu:write16(d + 0x56, n) end
end
local function huevo(d) return emu:read8(d + 0x13) & 4 ~= 0 end
local function caido(d) return Nuz and Nuz.caidos[emu:read32(d)] end
local function equipo()                     -- direcciones de los que pueden luchar, y de todos los que no son huevos
  local vivos, todos = {}, {}
  for i = 0, math.min(emu:read8(g().gPartyCount), 6) - 1 do
    local d = g().gParty + i * D.TAM
    if not huevo(d) and tope(d) > 0 then
      todos[#todos + 1] = d
      if ps(d) > 0 and not caido(d) then vivos[#vivos + 1] = d end
    end
  end
  return vivos, todos
end
local function nivel(d) return emu:read8(d + (quetzal() and 0x58 or 0x54)) end

-- El equipo para la capa de OBS (obs.html#...&equipo): "@equipo nacional,nivel,ps,tope,caido,variocolor,mote;..." cuando cambia, y cada 10 s por si la capa se acaba de abrir
local function nacional(d)
  local e
  if quetzal() then e = emu:read16(d + 0x28) return emu:read16(0x8000000 + 0x555F08 + 2 * e), false end
  local p, o = emu:read32(d), emu:read32(d + 4)
  for j, v in ipairs(MPSubOrder[p % 24]) do if v == 1 then e = (emu:read32(d + 32 + (j - 1) * 12) ~ p ~ o) & 0xFFFF end end
  local brilla = ((o >> 16) ~ (o & 0xFFFF) ~ (p >> 16) ~ (p & 0xFFFF)) < 8
  if MPPareja then                          -- pokeemerald-expansion (Murcia): especie de 11 bits; su numero de la Pokedex nacional va en su ficha (gSpeciesInfo, 264 bytes, en +60)
    e = e and e & 0x7FF
    return e and e > 0 and emu:read16(MPPareja.especies + e * 264 + 60) or 0, brilla or emu:read16(d + 0x1E) & 0x4000 ~= 0
  end
  local t = GameID == "BPR1" and 0xA9E40A or 0x24D7B4
  return e and e > 0 and emu:read16(0x8000000 + t + 2 * e) or 0, brilla
end
-- El estado para la capa (en el sitio de "caido"): PAR, DOR, ENV, QUE o CON, o 0. En los juegos de 100 bytes va en +0x50
local function estado(d)
  if quetzal() or ps(d) == 0 then return 0 end
  local e = emu:read32(d + 0x50)
  return e & 7 ~= 0 and "DOR" or e & 0x88 ~= 0 and "ENV" or e & 0x10 ~= 0 and "QUE" or e & 0x20 ~= 0 and "CON" or e & 0x40 ~= 0 and "PAR" or 0
end
local dichoEquipo, cuandoEquipo, vueltaEquipo = nil, 0, 0
local function mandarEquipo()
  vueltaEquipo = vueltaEquipo + 1
  if vueltaEquipo % 30 ~= 0 or not GameID or not g() or not D.TAM then return end
  -- En los combates en equipo (parejas.lua) el juego lleva mezclados mis Pokemon y los del companero:
  -- mientras dure, la capa sigue con mi equipo de antes del combate
  if Duo and Duo.activo then
    if dichoEquipo and vueltaEquipo - cuandoEquipo >= 600 then cuandoEquipo = vueltaEquipo _log("@equipo " .. dichoEquipo) end
    return
  end
  local t = {}
  for i = 0, math.min(emu:read8(g().gPartyCount), 6) - 1 do
    local d = g().gParty + i * D.TAM
    if huevo(d) then t[#t + 1] = "0,0,0,0,0,0,Huevo"
    elseif tope(d) > 0 then
      local n, v = nacional(d)
      t[#t + 1] = string.format("%d,%d,%d,%d,%s,%d,%s", n, nivel(d), ps(d), tope(d), caido(d) and 1 or estado(d), v and 1 or 0, (mote(d):gsub("[,;]", "")))
    end
  end
  local s = table.concat(t, ";")
  if s ~= dichoEquipo or vueltaEquipo - cuandoEquipo >= 600 then dichoEquipo, cuandoEquipo = s, vueltaEquipo _log("@equipo " .. s) end
end

-- ------------------------------------------------------------------ guiones del juego, en un hueco vacio del cartucho
local function guion(...)
  local b, c, o = {...}, emu.memory.cart0, GameID == "BPRS" and 0xA90900 or 0x1FFB200
  for i, v in ipairs(b) do c:write8(o + i - 1, v) end
  local s = g().gScriptLoad
  local x = g().gScriptContext or s + 8          -- el estado del guion y, detras (o donde diga la ficha), el guion en marcha
  emu:write8(x, 0) emu:write8(x + 1, 1) emu:write32(x + 4, 0) emu:write32(x + 8, 0x8000000 + o) emu:write8(s, 0)
  emu:write8(g().gLockControls, 1)
end
local function objeto(n, cuantos)           -- a la mochila, con la orden del propio juego
  guion(0x44, n & 255, n >> 8, cuantos, 0, 0x6C, 2)
end
local LEGENDARIOS = {[144] = true, [145] = true, [146] = true}
local function salvaje()
  local vivos = equipo()
  -- Nivel: el del que va primero o la media del equipo (el mas bajo de los dos), de 2 a 5 por debajo, y algo menos en las hordas largas.
  -- Asi molesta sin hundir al que juega (no puede huir)
  local suma = 0
  for _, d in ipairs(vivos) do suma = suma + nivel(d) end
  local base = #vivos > 0 and math.min(nivel(vivos[1]), suma // #vivos) or 5
  local n = base - math.random(2, 5) - (base > 12 and ((horda and horda.total or 1) - 1) // 2 or 0)
  n = math.max(2, math.min(100, n))
  local e
  if quetzal() then
    e = emu.memory.cart0:read16(0x5D32EA + 2 * math.random(0, 0x3CD))       -- su lista sin legendarios, ya recortada a las generaciones de la sala
    guion(0xB6, e & 255, e >> 8, n, 0, 0, 0, 0, 0, 0, 0, 0xB7, 0x6C, 2)
  else
    repeat e = math.random(1, 149) until not LEGENDARIOS[e]
    guion(0xB6, e, 0, n, 0, 0, 0xB7, 0x6C, 2)
  end
  if Nuz then Nuz.twitch = true end                                          -- no gasta la captura de la zona
end
local function enCombate() return IsInMenu() ~= 0 end

-- En los combates que manda Twitch solo se lucha: ni huir, ni la mochila (asi tampoco se captura). Si se elige otra cosa, el juego vuelve a preguntar
local preguntado, puesto, visto = {}, false, false
local function soloLuchar()
  local G = g()
  if emu:read32(G.gMainCallback) & ~1 ~= G.BattleMainCB2 & ~1 then preguntado, visto = {}, false return end
  -- Si cae el tuyo, el juego pregunta «¿Usar el siguiente?» y al decir que no intenta huir. Mientras tanto se le dice que es de entrenador:
  -- asi salta directamente a elegir otro, como contra un entrenador
  local hp = quetzal() and emu:read16(0x202305C + 0x2A) or emu:read16(0x2023BE4 + 0x28)
  local t = emu:read32(G.gBattleTypeFlags)
  if hp > 0 then visto = true end
  local caido = visto and hp == 0 and emu:read8(MPBattleAddress[GameID].outcome) == 0
  if caido and t & 8 == 0 then emu:write32(G.gBattleTypeFlags, t | 8) puesto = true
  elseif not caido and puesto then emu:write32(G.gBattleTypeFlags, t & ~8) puesto = false end
  local ex = emu:read32(G.gBattleControllerExecFlags)
  for b = 0, 2, 2 do
    local base = quetzal() and emu:read32(0x2023538) or nil
    local A = (base and base + 0x24 or 0x2022BC4) + b * 0x200
    local B = (base and base + 0x824 or 0x20233C4) + b * 0x200
    if ex & 1 << b ~= 0 then preguntado[b] = emu:read8(A) == 18 or nil
    elseif preguntado[b] then
      preguntado[b] = nil
      local a = emu:read8(B + 1)
      if a ~= 0 and a ~= 2 then
        emu:write8((quetzal() and 0x202339C or 0x2023E82) + b, quetzal() and 1 or 0)
        _log("@aviso Contra los salvajes de Twitch solo se puede luchar: ni huir ni capturar.")
      end
    end
  end
end

-- ------------------------------------------------------------------ los canjes.  Devuelven true y un texto, o false y el motivo. nil: ya contestara
local function parecido(a, b) return a:lower():gsub("[^%w]", "") == b:lower():gsub("[^%w]", "") end
local function elegido(dato)
  local vivos = equipo()
  if #vivos < 2 then return nil, "solo le queda un Pokémon en pie" end
  if dato and dato:find("%w") then for _, d in ipairs(vivos) do if parecido(mote(d), dato) then return d end end end
  return vivos[math.random(#vivos)]
end
local H = {}
function H.balls() objeto(quetzal() and 1 or 4, 5) return true, "5 Poké Balls" end
function H.pocion() objeto(quetzal() and 29 or 22, 1) return true, "una Superpoción" end
function H.curar()
  local vivos, n = equipo(), 0
  for _, d in ipairs(vivos) do if ps(d) < tope(d) then n = n + 1 ponerPs(d, tope(d)) end if not quetzal() and emu:read32(d + 0x50) ~= 0 then n = n + 1 emu:write32(d + 0x50, 0) end end
  if n == 0 then return false, "el equipo ya está sano" end
  return true, "equipo curado"
end
function H.vida()
  if quetzal() then                         -- su Nuzlocke con las vidas contadas: una mas (las que quedan estan en 0x3784; el tope elegido, en las reglas)
    local b, v = emu:read32(g().gSaveBlock2Ptr), emu:read32(g().gSaveBlock1Ptr) + 0x3784
    if emu:read8(b + 0x2D1) & 0x40 ~= 0 and emu:read8(b + 0x2D6) >> 3 > 0 then
      local n = emu:read16(v)
      if n == 0 or n >= 99 then return false, "no se pueden sumar más vidas" end
      emu:write16(v, n + 1)
      return true, "ahora tiene " .. n + 1 .. " vidas"
    end
  end
  local _, todos = equipo()
  for _, d in ipairs(todos) do
    if caido(d) or ps(d) == 0 then
      local m = mote(d)
      if Nuz and caido(d) then Nuz.caidos[emu:read32(d)] = nil Nuz.guardar() end
      ponerPs(d, tope(d))
      return true, m
    end
  end
  if Nuz then local p, m = next(Nuz.caidos) if p then Nuz.caidos[p] = nil Nuz.guardar() return true, m end end       -- esta en el PC
  return false, "no hay nadie a quien revivir"
end
function H.golpe(dato)
  local vivos = equipo()
  local t = {}
  for _, d in ipairs(vivos) do if ps(d) > 1 then t[#t + 1] = d end end
  if #t == 0 then return false, "no hay a quién debilitar" end
  local d = t[math.random(#t)]
  if dato and dato:find("%w") then for _, x in ipairs(t) do if parecido(mote(x), dato) then d = x end end end
  ponerPs(d, 1)
  return true, mote(d)
end
function H.elegir(dato)                     -- matar, primera parte: a quien le toca (la pagina da un minuto de aviso)
  local d, m = elegido(dato)
  if not d then return false, m end
  return true, emu:read32(d) .. " " .. mote(d)
end
function H.matar(dato)                      -- segunda parte: dato es el numero de personalidad. En Nuzlocke lo apunta nuzlocke.lua al verlo caer
  local vivos, p = equipo(), tonumber(dato)
  if #vivos < 2 then return false, "solo le queda un Pokémon en pie" end
  for _, d in ipairs(vivos) do if emu:read32(d) == p then ponerPs(d, 0) return true, mote(d) end end
  return false, "ese Pokémon ya no está en el equipo"
end
function H.encuentro() if #equipo() == 0 then return false, "no tiene con qué luchar" end horda = {quedan = 1, total = 1} end
function H.horda(dato)
  if #equipo() == 0 then return false, "no tiene con qué luchar" end
  local n = math.max(2, math.min(5, tonumber(dato) or 3))
  horda = {quedan = n, total = n}
end

local function contestar(id, bien, t) _log("@tw " .. id .. (bien and " ok " or " no ") .. (t or "")) end
function Tw.pedir(id, que, dato)
  if pedido or horda then contestar(id, false, "ocupado") return end
  if not H[que] then contestar(id, false, "no existe") return end
  pedido = {id = id, que = que, dato = dato}
end
function Tw.quitar() pedido = nil end
function Tw.libre() return not pedido and not horda end

local function paso()
  if horda and horda.luchando then                                          -- dentro de un combate de la horda
    if enCombate() then
      horda.visto = true
      soloLuchar()
      if horda.id then contestar(horda.id, true, tostring(horda.total)) horda.id = nil end
      return
    end
    if not horda.visto then                                                  -- el guion no ha arrancado
      espera = espera + 1
      if espera > 600 then if horda.id then contestar(horda.id, false, "no se ha podido") end horda = nil end
      return
    end
  end
  quieto = libre() and quieto + 1 or 0
  if quieto < 45 then return end
  if horda then
    if horda.luchando then horda.luchando, horda.visto = false, false horda.quedan = horda.quedan - 1 end
    if horda.quedan <= 0 or #equipo() == 0 or horda.mapa and horda.mapa ~= emu:read32(g().gMapHeader) then horda = nil _log("@twfin") return end      -- si le ganan, aparece en otro mapa y se acaba
    horda.mapa = emu:read32(g().gMapHeader)
    salvaje()
    horda.luchando, espera, quieto = true, 0, 0
    return
  end
  if not pedido then return end
  if emu:read8(g().gPartyCount) == 0 then return end                         -- todavia no tiene inicial: se espera
  local p = pedido
  pedido, quieto = nil, 0
  local bien, t = H[p.que](p.dato)
  if bien == nil then horda.id = p.id else contestar(p.id, bien, t) end
end
callbacks:add("frame", function()
  pcall(mandarEquipo)
  local ok, e = pcall(paso)
  if not ok then
    if Tw.error ~= e then Tw.error = e _log("ERROR twitch: " .. tostring(e)) end
    local id = pedido and pedido.id or horda and horda.id
    pedido, horda = nil, nil
    if id then contestar(id, false, "fallo") end
  end
end)
