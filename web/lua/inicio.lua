-- Lo carga el lanzador (JUGAR.bat). Antes ha definido: NOMBRE_JUGADOR, Duo (yo, ip) y AQUI (esta carpeta)
pcall(dofile, AQUI .. "letras.lua")
dofile(AQUI .. "GBA-PK_parejas.lua")
dofile(AQUI .. "parejas.lua")
dofile(AQUI .. "datos.lua")
if WEB then dofile(AQUI .. "quetzal.lua") end
do local f, e = loadfile(AQUI .. "extra.lua") if f then f() elseif not e:find("cannot open") then error(e) end end      -- (opcional, para pruebas)

local n, libre, proximo, intentos, lleva = 0, 0, 0, 0, nil      -- lleva: con quien estoy conectado en el mapa
local function decir(t) console:log(t) end

-- Conecta solo en cuanto estas andando por el mapa. Si se corta, vuelve a probar (4 veces; despues, con L + R + START)
callbacks:add("frame", function()
  n = n + 1
  if n % 30 ~= 0 or Duo.activo or Duo.fase() ~= "nil" or not GameID or GameID == "" or not gAddress[GameID] then return end
  if (emu:getKeys() & 0x308) == 0x308 then intentos, proximo = 0, 0 end
  local ok, menu = pcall(IsInMenu)
  if not ok or menu ~= 0 or emu:read8(gAddress[GameID].gLockControls) ~= 0 then libre = 0 Duo.suelto = false return end
  libre = libre + 1
  if libre < 4 then return end
  Duo.suelto = true
  if WEB and Duo.conectado() and lleva and lleva ~= Duo.anfitrion() then      -- ahora lo lleva otro: me cambio
    if lleva == Duo.yo then MPStopHost() else MPDisconnect() end
    lleva, proximo = nil, n + 30
    return
  end
  if n < proximo or (intentos >= 4 and not WEB) then return end
  local falta = false
  if not Duo.conectado() then falta = true Duo.abrir() end
  if PlayerID == 0 or PlayerID == nil then
    falta = true
    lleva = Duo.anfitrion()
    if lleva == Duo.yo then MPHost() else MPConnect(WEB and lleva or Duo.ip, 4096) end
  end
  if falta then
    intentos = intentos + 1
    proximo = n + (WEB and 240 or 900)
    decir(Duo.anfitrion() == Duo.yo and "Partida abierta. Ya pueden entrar los demas." or "Conectando con el anfitrion " .. Duo.ip .. "...")
  else
    intentos, proximo = 0, n + 300
  end
end)
decir("Listo. Cuando estes andando por el mapa te conectaras solo.")
