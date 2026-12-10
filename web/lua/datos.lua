-- DATOS DE LA AVENTURA (LGPika y Rojo Fuego): cuenta lo que pasa en la partida y lo ensena en la parte de atras de la ficha de
-- entrenador (izquierda / derecha cambia de pagina) y al ganar la Liga, antes de los creditos.
-- Los contadores nuevos se guardan en huecos sin usar de las estadisticas del propio juego, dentro de la partida guardada.
local D = Duo
local DIR = ({
  BPR1 = {texto = 0x812E5A4, copia = 0x8003F20, ficha = 0x8089070, mostrar = 0x808B698, creditos = 0x80F39B4, encreditos = 0x80F39E8, ptr = 0x20397A4, ventanas = 0x20204B4},
  BPRS = {texto = 0x812E720, copia = 0x8003E8C, ficha = 0x8089228, mostrar = 0x808B870, creditos = 0x80F3D24, encreditos = 0x80F3D58, ptr = 0x20397A4, ventanas = 0x20204B4},
})[GameID]
Datos = {}
if not DIR then return end
local g, a = gAddress[GameID], MPBattleAddress[GameID]
local function log(t) D.registro(t) end
local FIRMA = 0x31544144
local RIVALES, MIOS, PERDIDOS, GANADO, GASTADO, PAREJAS, GANADOS = 53, 54, 55, 56, 57, 58, 59
local NUEVOS = {RIVALES, MIOS, PERDIDOS, GANADO, GASTADO, PAREJAS, GANADOS}

-- ------------------------------------------------------------------ leer y escribir
local function sb1() return emu:read32(g.gSaveBlock1Ptr) end
local function sb2() return emu:read32(g.gSaveBlock2Ptr) end
local function clave() return emu:read32(sb2() + 0xF20) end
local function leer(i) return emu:read32(sb1() + 0x1200 + i * 4) ~ clave() end
local function poner(i, v) emu:write32(sb1() + 0x1200 + i * 4, (v & 0xFFFFFFFF) ~ clave()) end
local function sumar(i, n) if n ~= 0 then poner(i, math.min(leer(i) + n, 99999999)) end end
local function dinero() return emu:read32(sb1() + 0x290) ~ clave() end
local function bits(dir, n)
  local t = 0
  for i = 0, n - 1 do local b = emu:read8(dir + i) while b > 0 do t = t + (b & 1) b = b >> 1 end end
  return t
end
local function entrenadores()
  local f = MPCoopFlags[g.sGameVersion]
  return bits(sb1() + f.offset + f.first // 8, 93)
end
local function medallas() return bits(sb1() + MPCoopFlags[g.sGameVersion].offset + 0x820 // 8, 1) end
function Datos.leer()
  return {combates = leer(7), salvajes = leer(8), contra = leer(9), atrapados = leer(11), pasos = leer(5), evoluciones = leer(14),
    centro = leer(15), ligas = leer(10), entrenadores = entrenadores(), medallas = medallas(), especies = bits(sb2() + 0x28, 52),
    rivales = leer(RIVALES), mios = leer(MIOS), perdidos = leer(PERDIDOS), ganado = leer(GANADO), gastado = leer(GASTADO),
    parejas = leer(PAREJAS), ganados = leer(GANADOS), horas = emu:read16(sb2() + 0xE), minutos = emu:read8(sb2() + 0x10)}
end

-- ------------------------------------------------------------------ contar
local pend, mapa, plata, id = {}, 0, nil, nil
local sinFirma, vistaPlata, quieta = 0, nil, 0
local function apuntar(i, n) pend[i] = (pend[i] or 0) + (n or 1) end
local psMio, psRival, enLucha, resultado, conPareja, eraA = {}, {}, false, 0, false, false
local function vigilar(base, antes, alCaer)
  for i = 0, 5 do
    local d = base + i * 100
    local pers, ps, tope = emu:read32(d), emu:read16(d + 0x56), emu:read16(d + 0x58)
    local v = antes[i]
    if v and v[1] == pers and v[2] > 0 and ps == 0 and tope > 0 and tope == v[3] then alCaer(pers) end
    antes[i] = {pers, ps, tope}
  end
end
local function contar()
  local cb = emu:read32(g.gMainCallback)
  vigilar(g.gParty, psMio, function(pers)
    if not D.activo or D.esMio(pers) then apuntar(MIOS) end
  end)
  if cb & ~1 == g.BattleMainCB2 & ~1 then
    if not enLucha then enLucha, resultado, conPareja, eraA, psRival = true, 0, D.activo, D.soyA and D.soyA(), {} end
    vigilar(g.gEnemyParty, psRival, function() apuntar(RIVALES) end)
    resultado = emu:read8(a.outcome)
  end
  if IsInMenu() ~= 0 or D.activo or D.fase() ~= "nil" then mapa = 0 return end
  mapa = mapa + 1
  if mapa < 8 then return end
  local yo = emu:read32(sb2() + 10)
  if id ~= yo then id, plata, pend, enLucha = yo, nil, {}, false end          -- otra partida
  if leer(52) ~= FIRMA then                                                   -- partida sin estos contadores (se espera por si aun esta cargando)
    sinFirma = sinFirma + 1
    if sinFirma < 60 then return end
    for _, i in ipairs(NUEVOS) do poner(i, 0) end
    poner(52, FIRMA)
  end
  sinFirma = 0
  if enLucha then
    enLucha = false
    if resultado == 1 then apuntar(GANADOS) elseif resultado == 2 then apuntar(PERDIDOS) end
    if conPareja then
      apuntar(PAREJAS)
      if not eraA then apuntar(7) apuntar(9) end                              -- el juego solo se lo cuenta a quien empezo
    end
  end
  local m = dinero()
  if m ~= vistaPlata then vistaPlata, quieta = m, 0 else quieta = quieta + 1 end
  if quieta >= 20 then
    if plata and m ~= plata then apuntar(m > plata and GANADO or GASTADO, math.abs(m - plata)) end
    plata = m
  end
  if next(pend) then for i, n in pairs(pend) do sumar(i, n) end pend = {} end
end

-- ------------------------------------------------------------------ los demas jugadores
local grupo = {}
Datos.grupo = grupo
D.manejar.D = function(de, d)
  local nombre, at, ri, mi, en, me = string.unpack("<s1I4I4I4I4I4", d)
  grupo[de] = {nombre = nombre, atrapados = at, rivales = ri, mios = mi, entrenadores = en, medallas = me}
end
local function repartir()
  if D.activo or mapa < 8 then return end
  local t = Datos.leer()
  t.nombre = NOMBRE_JUGADOR or ("J" .. D.yo)
  grupo[D.yo] = t
  local d = string.pack("<s1I4I4I4I4I4", t.nombre, t.atrapados, t.rivales, t.mios, t.entrenadores, t.medallas)
  for n = 1, D.MAX do if n ~= D.yo and D.hay(n) then D.mandar(n, "D", d) end end
end

-- ------------------------------------------------------------------ escribir con la letra del juego
local LETRA = {[" "] = 0, ["."] = 0xAD, ["-"] = 0xAE, ["/"] = 0xBA, [":"] = 0xF0, [","] = 0xB8, ["!"] = 0xAB, ["?"] = 0xAC, ["¡"] = 0x52, ["¿"] = 0x51,
  ["á"] = 0x17, ["é"] = 0x1B, ["í"] = 0x6F, ["ó"] = 0x23, ["ú"] = 0x27, ["ñ"] = 0x29, ["Á"] = 2, ["É"] = 6, ["Ó"] = 0xE, ["<"] = 0x7B, [">"] = 0x7C}
for i = 0, 25 do LETRA[string.char(65 + i)] = 0xBB + i LETRA[string.char(97 + i)] = 0xD5 + i end
for i = 0, 9 do LETRA[string.char(48 + i)] = 0xA1 + i end
local function codificar(t)
  local s = {}
  for _, c in utf8.codes(t) do s[#s + 1] = string.char(LETRA[utf8.char(c)] or 0) end
  return table.concat(s) .. string.char(255)
end
local hueco
local function espacio()                  -- 4 KB sin usar del cartucho (lejos de los que usan los otros modulos)
  if hueco then return hueco end
  local ff = string.rep(string.char(255), 4096)
  for o = emu:romSize() - 0x20000, 0x400000, -0x1000 do
    if emu.memory.cart0:readRange(o, 4096) == ff then hueco = o return o end
  end
end
local function bytes(o, s) for i = 1, #s do emu.memory.cart0:write8(o + i - 1, s:byte(i)) end end
-- el juego ejecuta esto en lugar de su funcion principal durante un fotograma
local function ejecutar(cod, lit)         -- cod: instrucciones; {"L", registro, valor} carga un valor, {"C"} llama a r4, {"B", cond, etiqueta}
  local o, c, pos, n, etq = espacio(), emu.memory.cart0, {}, 0, {}
  for i, x in ipairs(cod) do
    pos[i] = n
    if type(x) == "string" then etq[x] = n elseif type(x) == "table" and x[1] == "C" then n = n + 2 else n = n + 1 end
  end
  local tramp = n
  n = n + 1
  if n % 2 == 1 then n = n + 1 end
  local k = 0
  for i, x in ipairs(cod) do
    local p = pos[i]
    if type(x) == "number" then c:write16(o + p * 2, x)
    elseif type(x) == "table" then
      if x[1] == "L" then
        local dir = n * 2 + k * 4
        c:write16(o + p * 2, 0x4800 | x[2] << 8 | (dir - ((p * 2 + 4) & ~3)) // 4)
        c:write32(o + dir, x[3])
        k = k + 1
      elseif x[1] == "C" then
        local d = (tramp - p) * 2 - 4
        c:write16(o + p * 2, 0xF000 | ((d >> 12) & 0x7FF)) c:write16(o + p * 2 + 2, 0xF800 | ((d >> 1) & 0x7FF))
      elseif x[1] == "B" then
        local d = etq[x[3]] - p - 2
        c:write16(o + p * 2, x[2] == 14 and (0xE000 | (d & 0x7FF)) or (0xD000 | x[2] << 8 | (d & 0xFF)))
      end
    end
  end
  c:write16(o + tramp * 2, 0x4720)                                            -- bx r4
  emu:write32(g.gMainCallback, 0x8000000 + o + 1)
end
local VENTANA, FUENTE = 1, 2
local function escribir(lineas)           -- lineas: {x, y, texto, derecha}
  local o = espacio()
  local tabla, textos = o + 0x200, o + 0x900
  bytes(textos, GameID == "BPRS" and string.char(0, 2, 3, 0) or string.char(0, 1, 2, 0))                                      -- colores: fondo, letra, sombra
  local t, p = {}, textos + 4
  for _, l in ipairs(lineas) do
    local s = codificar(l[3])
    bytes(p, s)
    local x = l[1]
    if l[4] then x = x - (#s - 1) * (l[5] and 5 or 6) end
    t[#t + 1] = string.pack("<I4I4I4I4I4I4I4I4I4", VENTANA, l[5] or FUENTE, x, l[2], 0, 0, 0x8000000 + textos, 0xFF, 0x8000000 + p)
    p = p + #s
  end
  t[#t + 1] = string.rep("\0", 36)
  bytes(tabla, table.concat(t))
  -- se borra lo que hubiera debajo del titulo
  local w = DIR.ventanas + VENTANA * 12
  local ancho, alto, datos = emu:read8(w + 3), emu:read8(w + 4), emu:read32(w + 8)
  for i = ancho * 32 * 3, ancho * alto * 32 - 4, 4 do emu:write32(datos + i, 0) end
  ejecutar({0xB530, 0xB085, {"L", 5, 0x8000000 + tabla}, "otra", 0x6A2C, 0x2C00, {"B", 0, "fin"}, 0x9404,
    0x6928, 0x9000, 0x6968, 0x9001, 0x69A8, 0x9002, 0x69E8, 0x9003,
    0x6828, 0x6869, 0x68AA, 0x68EB, {"L", 4, DIR.texto | 1}, {"C"}, 0x3524, {"B", 14, "otra"},
    "fin", 0x2000 | VENTANA, 0x2103, {"L", 4, DIR.copia | 1}, {"C"},
    {"L", 0, emu:read32(g.gMainCallback)}, {"L", 1, g.gMainCallback}, 0x6008, 0xB005, 0xBC30, 0xBC01, 0x4700})
end

-- ------------------------------------------------------------------ paginas
local function miles(n) local s = tostring(n) while true do local k s, k = s:gsub("^(%d+)(%d%d%d)", "%1.%2") if k == 0 then return s end end end
local FINAL = false
local function paginas()
  local d = Datos.leer()
  local p = {
    {"COMBATES", {"Combates", d.combates}, {"Entrenadores vencidos", d.entrenadores}, {"Pokémon derrotados", d.rivales},
      {"Tus Pokémon debilitados", d.mios}, {"Combates perdidos", d.perdidos}},
    {"AVENTURA", {"Pokémon atrapados", d.atrapados}, {"Especies conseguidas", d.especies}, {"Dinero ganado", d.ganado}, {"Dinero gastado", d.gastado},
      {"Pasos", d.pasos}},
    {"Y ADEMÁS", {"Combates por parejas", d.parejas}, {"Evoluciones", d.evoluciones}, {"Visitas al Centro", d.centro}, {"Medallas", d.medallas},
      {"Tiempo de juego", string.format("%d:%02d", d.horas, d.minutos)}},
    {"EL GRUPO", grupo = true},
  }
  return p
end
local function pintar(n)
  local ps = paginas()
  local p = ps[n]
  local l = {{6, 34, (FINAL and "¡CAMPEÓN! " or "") .. p[1]}, {204, 34, "< " .. n .. "/" .. #ps .. " >", true}}
  if p.grupo then
    for i, t in ipairs({"Atrap.", "Derrot.", "Debil.", "Entren."}) do l[#l + 1] = {60 + i * 38, 52, t, true, 0} end
    local y, cuantos = 66, 0
    for _ in pairs(grupo) do cuantos = cuantos + 1 end
    for j = 1, D.MAX do
      local x = grupo[j]
      if x then
        l[#l + 1] = {6, y, x.nombre:sub(1, 10)}
        for i, v in ipairs({x.atrapados, x.rivales, x.mios, x.entrenadores}) do l[#l + 1] = {60 + i * 38, y, tostring(v), true} end
        y = y + (cuantos > 5 and 8 or 16)
      end
    end
  else
    for i = 2, #p do
      local y = 50 + (i - 2) * 16
      l[#l + 1] = {6, y, p[i][1]}
      l[#l + 1] = {210, y, type(p[i][2]) == "number" and miles(p[i][2]) or p[i][2], true}
    end
  end
  escribir(l)
  return #ps
end

-- ------------------------------------------------------------------ ficha y final de la Liga
local pagina, pintada, antes, pulso, hecho, total = 1, false, 0, 0, false, 4
local vista, salir = 0, false
local function ficha()
  local cb = emu:read32(g.gMainCallback)
  if hueco and cb == 0x8000000 + hueco + 1 then return end                     -- aun esta escribiendo
  if cb == DIR.encreditos + 1 and not hecho then                                -- acaba de ganar la Liga: primero, sus datos
    hecho, FINAL = true, true
    ejecutar({0xB510, {"L", 0, DIR.creditos + 1}, {"L", 4, DIR.mostrar | 1}, {"C"}, 0xBC10, 0xBC01, 0x4700})
    log("Liga superada: datos de la aventura")
    return
  end
  if hecho and cb == DIR.creditos + 1 then                                    -- que no queden letras debajo de los creditos
    for i = 0x6000000, 0x600FFFC, 4 do emu:write32(i, 0) end
  end
  if cb ~= DIR.ficha + 1 then
    pintada = false
    if pulso > 0 then emu:clearKey(0) pulso = 0 end
    salir = false
    if IsInMenu() == 0 and mapa > 60 then FINAL, hecho = false, false end
    return
  end
  local p = emu:read32(DIR.ptr)
  if p < 0x2000000 or p >= 0x2040000 then return end
  local estado = emu:read8(p)
  if FINAL and estado == 10 then                                              -- se da la vuelta sola
    pulso = pulso + 1
    if pulso == 20 then emu:addKey(0) elseif pulso == 26 then emu:clearKey(0) elseif pulso > 60 then pulso = 1 end
    return
  elseif pulso > 0 and not salir then emu:clearKey(0) pulso = 0 end
  if FINAL and salir then                                                     -- vistas todas las paginas: siguen los creditos
    if estado == 99 then emu:write8(p, 11) elseif estado ~= 11 then emu:clearKey(0) return end
    pulso = pulso + 1
    if pulso % 12 == 2 then emu:addKey(0) elseif pulso % 12 == 8 then emu:clearKey(0) end
    return
  end
  if FINAL and estado == 11 then emu:write8(p, 99) estado = 99 vista = 0 end    -- el juego no hace caso a los botones: asi nadie se lo salta sin querer
  if estado ~= 11 and estado ~= 99 then pintada = false return end
  local k = emu:getKeys()
  local nueva = k & ~antes
  vista = vista + 1
  antes = k
  if not pintada then pagina, pintada = 1, true total = pintar(1)
  elseif estado == 99 and nueva & 3 ~= 0 then
    if vista > 40 then
      if pagina == total then salir, pulso = true, 0 else pagina, vista = pagina + 1, 0 pintar(pagina) end
    end
  elseif nueva & 0x10 ~= 0 then pagina = pagina % total + 1 pintar(pagina)
  elseif nueva & 0x20 ~= 0 then pagina = (pagina - 2) % total + 1 pintar(pagina) end
end

local n = 0
callbacks:add("frame", function()
  n = n + 1
  local ok, e = xpcall(function()
    if sb1() < 0x2000000 or sb2() < 0x2000000 then return end
    if D.reto then psMio, enLucha, mapa = {}, false, 0 return end                     -- equipo contra equipo: es amistoso, no cuenta
    contar()
    if not D.activo then ficha() end
    if n % 300 == 0 then repartir() end
  end, debug.traceback)
  if not ok and Datos.error ~= e then Datos.error = e log("ERROR datos: " .. e) end
end)
