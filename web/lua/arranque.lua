dofile("web.lua")
AQUI = ""
local ok, e = xpcall(dofile, debug.traceback, "inicio.lua")
if not ok then _log("ERROR: " .. tostring(e)) end
if NUZLOCKE then dofile("nuzlocke.lua") end
dofile("twitch.lua")
dofile("capsula.lua")                 -- solo hace algo en el Quetzal
