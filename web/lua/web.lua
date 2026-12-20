-- Lo que mGBA de escritorio da a los guiones, para la version de navegador. La red pasa por la sala (cada mensaje: de, para, datos)
WEB = true
setmetatable(emu, {__index = function() return nil end})
local function zona(b, t)
  return setmetatable({_b = b, size = function() return t end, base = function() return b end, bound = function() return b + t end}, {__index = _zona})
end
emu.memory = {cart0 = zona(0x8000000, 0x2000000), vram = zona(0x6000000, 0x18000), wram = zona(0x2000000, 0x40000), iwram = zona(0x3000000, 0x8000),
  oam = zona(0x7000000, 0x400), palette = zona(0x5000000, 0x400), io = zona(0x4000000, 0x400)}
C = {CHECKSUM = {CRC32 = 0}, PLATFORM = {GBA = 0, GB = 1}, GBA_KEY = {A = 0, B = 1, SELECT = 2, START = 3, RIGHT = 4, LEFT = 5, UP = 6, DOWN = 7, R = 8, L = 9}, SOCKERR = {}}

console = {}
function console:log(t) _log(tostring(t)) end
console.warn, console.error = console.log, console.log
local nada = setmetatable({}, {__index = function() return function() return 0 end end})
function console:createBuffer() return nada end
util = {makeBitmask = function(t) local m = 0 for _, v in ipairs(t) do m = m | 1 << v end return m end}

local lista, num = {}, 0
callbacks = {}
function callbacks:add(tipo, f)
  num = num + 1
  lista[#lista + 1] = {id = num, tipo = tipo, f = f}
  return num
end
function callbacks:remove(id) for i, c in ipairs(lista) do if c.id == id then table.remove(lista, i) return end end end
local function avisar(tipo)
  local t = {}
  for _, c in ipairs(lista) do if c.tipo == tipo then t[#t + 1] = c.f end end
  for _, f in ipairs(t) do
    local ok, e = xpcall(f, debug.traceback)
    if not ok and ULTIMO_ERROR ~= e then ULTIMO_ERROR = e _log("ERROR: " .. tostring(e)) end
  end
end
function _teclas() avisar("keysRead") end
function _cuadro() avisar("frame") end

-- ------------------------------------------------------------------ conexiones: tramas  orden(1) puerto(2) numero de conexion(2) datos
-- orden: A abrir, D datos, C cerrar.  El numero lo pone quien abre; la conexion se reconoce por (jugador, puerto, numero)
local escuchas, vivas, cuenta, abiertos = {}, {}, 0, {}      -- abiertos[jugador][puerto]: ya espera gente ahi
local function anunciar() for n in pairs(PRESENTES or {}) do for p in pairs(escuchas) do _enviar(n, "E" .. string.pack("<BI2I2", 1, p, 0)) end end end
local MT = {}
MT.__index = MT
local function clave(de, puerto, n, mia) return de .. ":" .. puerto .. ":" .. n .. (mia and "s" or "e") end
local function trama(s, orden, datos) _enviar(s.con, orden .. string.pack("<BI2I2", s.mia and 1 or 0, s.puerto, s.n) .. (datos or "")) end
function MT:bind(_, p) if escuchas[p] then return nil, "address in use" end self.puerto = p return 1 end
function MT:listen() escuchas[self.puerto] = self self.cola = {} anunciar() return 1 end
function MT:accept() local s = table.remove(self.cola, 1) if s then return s end return nil, "temporary failure" end
function MT:connect(a, p)                   -- a: numero del jugador que lleva el mapa
  if not (abiertos[a] and abiertos[a][p]) then return nil, "connection refused" end
  cuenta = cuenta + 1
  self.con, self.puerto, self.n, self.mia, self.ent, self.largo = a, p, (cuenta + os.time()) % 65536, true, {}, 0
  vivas[clave(a, p, self.n, true)] = self
  trama(self, "A")
  return 1
end
function MT:send(d, i, j)
  if self.cerrada or not self.con then return nil, "disconnected" end
  if i then d = d:sub(i, j) end
  trama(self, "D", d)
  return #d + (i and i - 1 or 0)
end
function MT:receive(max)
  local d = self.ent and self.ent[1]
  if not d then if self.cerrada or not self.con then return nil, "disconnected" end return nil, "temporary failure" end
  if #d > max then self.ent[1] = d:sub(max + 1) return d:sub(1, max) end
  table.remove(self.ent, 1)
  return d
end
function MT:hasdata() if self.cola then return #self.cola > 0 end return self.cerrada or (self.ent and #self.ent > 0) or false end
function MT:close()
  if self.cola then escuchas[self.puerto] = nil self.cola = nil return end
  if self.con and not self.cerrada then trama(self, "C") end
  self.cerrada = true
  if self.con then vivas[clave(self.con, self.puerto, self.n, self.mia)] = nil end
end
function MT:poll() end
function MT:add() return 0 end
MT.remove = MT.add
socket = {ERRORS = {AGAIN = "temporary failure"}}
function socket.tcp() return setmetatable({}, MT) end

function _recibir(de, t)
  if t:sub(1, 1) == "P" then if Duo.directos then table.insert(Duo.directos, {de, t}) end return end
  local orden, suya, p, n, pos = string.unpack("<c1BI2I2", t)
  local k = clave(de, p, n, suya == 0)
  if orden == "E" then abiertos[de] = abiertos[de] or {} abiertos[de][p] = true
  elseif orden == "A" then
    local e = escuchas[p]
    local s = setmetatable({con = de, puerto = p, n = n, mia = false, ent = {}}, MT)
    if not e then trama(s, "C") return end
    vivas[k] = s
    e.cola[#e.cola + 1] = s
  elseif vivas[k] then
    if orden == "D" then table.insert(vivas[k].ent, t:sub(pos)) else vivas[k].cerrada = true vivas[k] = nil end
  elseif orden == "D" then
    _enviar(de, "C" .. string.pack("<BI2I2", 1 - suya, p, n))
  end
end
function _presentes(t)                    -- la sala avisa de quien esta
  PRESENTES = {}
  for x in t:gmatch("%w") do PRESENTES[tonumber(x, 36)] = true end      -- una cifra por jugador: 1..9, a..o (hasta 24)
  if Duo and Duo.seHanIdo then Duo.seHanIdo() end
  for n in pairs(abiertos) do if not PRESENTES[n] then abiertos[n] = nil end end
  anunciar()
  for k, s in pairs(vivas) do if not PRESENTES[s.con] then s.cerrada = true vivas[k] = nil end end
end

-- Para la pagina: si se esta en un combate compartido y si se puede acelerar (@mapa2). Con mas gente no se acelera andando: los demas lo verian a saltos
function _prisa()
  if Duo.activo then return "@lucha" end
  if Duo.reto or Duo.fase() ~= "nil" then return "@mapa" end
  local g = GameID and gAddress[GameID]
  if not g or not g.gLockControls or IsInMenu() ~= 0 or emu:read8(g.gLockControls) ~= 0 then return "@mapa2" end
  for n = 1, Duo.MAX do if n ~= Duo.yo and Duo.hay(n) then return "@mapa" end end
  return "@mapa2"
end
