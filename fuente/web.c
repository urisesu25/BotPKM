// Nucleo mGBA + Lua para el navegador. Solo lo que usan nuestros guiones (emu, callbacks, console; la red va en web.lua)
#include <emscripten.h>
#include <mgba/core/core.h>
#include <mgba/core/blip_buf.h>
#include <mgba/core/config.h>
#include <mgba/core/log.h>
#include <mgba/core/serialize.h>
#include <mgba/gba/core.h>
#include <mgba-util/vfs.h>
#include "lua.h"
#include "lauxlib.h"
#include "lualib.h"
#include <string.h>

static struct mCore* core;
static lua_State* L;
static color_t* video;
static void* sav;
static struct VFile* savVf;
static int hilo = LUA_NOREF, refTeclas = LUA_NOREF, refCuadro = LUA_NOREF;
static int16_t audio[16384];
static int saveCambia;

EM_JS(void, js_log, (const char* t), { Module.alLog(UTF8ToString(t)); });
EM_JS(void, js_enviar, (int para, const char* d, int n), { Module.alEnviar(para, HEAPU8.slice(d, d + n)); });

static void silencio(struct mLogger* l, int c, enum mLogLevel n, const char* f, va_list a) { }
static struct mLogger registro = { .log = silencio };

// ---------------------------------------------------------------- emu
#define DIRE(i) ((uint32_t) luaL_checkinteger(S, i))
#define LEER(n) static int l_read##n(lua_State* S) { lua_pushinteger(S, core->busRead##n(core, DIRE(2))); return 1; }
#define PONER(n) static int l_write##n(lua_State* S) { core->busWrite##n(core, DIRE(2), (uint##n##_t) (lua_isinteger(S, 3) ? lua_tointeger(S, 3) : (lua_Integer) luaL_checknumber(S, 3))); return 0; }
LEER(8) LEER(16) LEER(32) PONER(8) PONER(16) PONER(32)
static int l_readRange(lua_State* S) {
	uint32_t d = DIRE(2), n = DIRE(3), i;
	luaL_Buffer b;
	char* p = luaL_buffinitsize(S, &b, n);
	for (i = 0; i < n; ++i) p[i] = core->busRead8(core, d + i);
	luaL_pushresultsize(&b, n);
	return 1;
}
static int l_addKey(lua_State* S) { core->addKeys(core, 1 << luaL_checkinteger(S, 2)); return 0; }
static int l_clearKey(lua_State* S) { core->clearKeys(core, 1 << luaL_checkinteger(S, 2)); return 0; }
static int l_getKeys(lua_State* S) { lua_pushinteger(S, core->getKeys(core)); return 1; }
static int l_getKey(lua_State* S) { lua_pushinteger(S, core->getKeys(core) >> luaL_checkinteger(S, 2) & 1); return 1; }
static int l_romSize(lua_State* S) { lua_pushinteger(S, core->romSize(core)); return 1; }
static int l_currentFrame(lua_State* S) { lua_pushinteger(S, core->frameCounter(core)); return 1; }
static int l_platform(lua_State* S) { lua_pushinteger(S, core->platform(core)); return 1; }
static int l_getGameCode(lua_State* S) { char t[16] = {0}; core->getGameCode(core, t); lua_pushstring(S, t); return 1; }
static int l_getGameTitle(lua_State* S) { char t[32] = {0}; core->getGameTitle(core, t); lua_pushstring(S, t); return 1; }
static int l_checksum(lua_State* S) {
	uint32_t c = 0;
	core->checksum(core, &c, mCHECKSUM_CRC32);
	c = __builtin_bswap32(c);
	lua_pushlstring(S, (char*) &c, 4);
	return 1;
}
static int l_readRegister(lua_State* S) {
	int32_t v;
	if (!core->readRegister(core, luaL_checkstring(S, 2), &v)) return 0;
	lua_pushinteger(S, v);
	return 1;
}
static int l_saveStateBuffer(lua_State* S) {
	struct VFile* vf = VFileMemChunk(NULL, 0);
	if (!mCoreSaveStateNamed(core, vf, luaL_optinteger(S, 2, 0))) { vf->close(vf); return 0; }
	size_t n = vf->size(vf);
	lua_pushlstring(S, vf->map(vf, n, MAP_READ), n);
	vf->close(vf);
	return 1;
}
static int l_loadStateBuffer(lua_State* S) {
	size_t n;
	const char* d = luaL_checklstring(S, 2, &n);
	struct VFile* vf = VFileFromConstMemory(d, n);
	lua_pushboolean(S, mCoreLoadStateNamed(core, vf, luaL_optinteger(S, 3, 0)));
	vf->close(vf);
	return 1;
}
// zonas de memoria (cart0, vram...): self._b = direccion base
static uint32_t zona(lua_State* S) { lua_getfield(S, 1, "_b"); uint32_t b = lua_tointeger(S, -1); lua_pop(S, 1); return b + DIRE(2); }
#define ZLEER(n) static int z_read##n(lua_State* S) { lua_pushinteger(S, core->rawRead##n(core, zona(S), -1)); return 1; }
#define ZPONER(n) static int z_write##n(lua_State* S) { core->rawWrite##n(core, zona(S), -1, (uint##n##_t) luaL_checkinteger(S, 3)); return 0; }
ZLEER(8) ZLEER(16) ZLEER(32) ZPONER(8) ZPONER(16) ZPONER(32)
static int z_readRange(lua_State* S) {
	uint32_t d = zona(S), n = DIRE(3), i;
	luaL_Buffer b;
	char* p = luaL_buffinitsize(S, &b, n);
	for (i = 0; i < n; ++i) p[i] = core->rawRead8(core, d + i, -1);
	luaL_pushresultsize(&b, n);
	return 1;
}
static int l_log(lua_State* S) { js_log(luaL_tolstring(S, 1, NULL)); return 0; }
static int l_enviar(lua_State* S) { size_t n; const char* d = luaL_checklstring(S, 2, &n); js_enviar(luaL_checkinteger(S, 1), d, n); return 0; }

static const luaL_Reg EMU[] = {
	{"read8", l_read8}, {"read16", l_read16}, {"read32", l_read32}, {"write8", l_write8}, {"write16", l_write16}, {"write32", l_write32},
	{"readRange", l_readRange}, {"addKey", l_addKey}, {"clearKey", l_clearKey}, {"getKeys", l_getKeys}, {"getKey", l_getKey}, {"romSize", l_romSize},
	{"currentFrame", l_currentFrame}, {"platform", l_platform}, {"getGameCode", l_getGameCode}, {"getGameTitle", l_getGameTitle},
	{"checksum", l_checksum}, {"readRegister", l_readRegister}, {"saveStateBuffer", l_saveStateBuffer}, {"loadStateBuffer", l_loadStateBuffer}, {NULL, NULL}};
static const luaL_Reg ZONA[] = {
	{"read8", z_read8}, {"read16", z_read16}, {"read32", z_read32}, {"write8", z_write8}, {"write16", z_write16}, {"write32", z_write32},
	{"readRange", z_readRange}, {NULL, NULL}};

// ---------------------------------------------------------------- callbacks del nucleo
static void alLeerTeclas(void* c) {
	if (refTeclas == LUA_NOREF) return;
	lua_rawgeti(L, LUA_REGISTRYINDEX, refTeclas);
	if (lua_pcall(L, 0, 0, 0) != LUA_OK) { js_log(lua_tostring(L, -1)); lua_pop(L, 1); }
}
static void alGuardar(void* c) { saveCambia = 1; }
static struct mCoreCallbacks cbs = { .keysRead = alLeerTeclas, .savedataUpdated = alGuardar };

// ---------------------------------------------------------------- lo que llama la pagina
EMSCRIPTEN_KEEPALIVE int web_abrir(void* rom, int tam, void* guardada, int tamG, int frecuencia) {
	mLogSetDefaultLogger(&registro);
	core = GBACoreCreate();
	if (!core || !core->init(core)) return 1;
	mCoreInitConfig(core, NULL);
	struct mCoreOptions o = { .useBios = false, .skipBios = true, .volume = 0x100, .audioBuffers = 2048, .sampleRate = frecuencia };
	mCoreConfigLoadDefaults(&core->config, &o);
	mCoreLoadForeignConfig(core, &core->config);
	video = malloc(240 * 160 * BYTES_PER_PIXEL);
	core->setVideoBuffer(core, video, 240);
	if (!core->loadROM(core, VFileFromMemory(rom, tam))) return 2;
	savVf = VFileMemChunk(guardada, tamG);
	core->loadSave(core, savVf);
	core->addCoreCallbacks(core, &cbs);
	core->reset(core);
	blip_set_rates(core->getAudioChannel(core, 0), core->frequency(core), frecuencia);
	blip_set_rates(core->getAudioChannel(core, 1), core->frequency(core), frecuencia);
	L = luaL_newstate();
	luaL_openlibs(L);
	luaL_newlib(L, EMU); lua_setglobal(L, "emu");
	luaL_newlib(L, ZONA); lua_setglobal(L, "_zona");
	lua_register(L, "_log", l_log);
	lua_register(L, "_enviar", l_enviar);
	return 0;
}
EMSCRIPTEN_KEEPALIVE int web_lua(const char* codigo) {            // para arrancar y para pruebas: deja el resultado en el registro
	int r = luaL_dostring(L, codigo);
	if (lua_gettop(L)) { js_log(luaL_tolstring(L, -1, NULL)); lua_settop(L, 0); }
	return r;
}
EMSCRIPTEN_KEEPALIVE void web_enganchar(void) {
	lua_getglobal(L, "_teclas"); refTeclas = luaL_ref(L, LUA_REGISTRYINDEX);
	lua_getglobal(L, "_cuadro"); refCuadro = luaL_ref(L, LUA_REGISTRYINDEX);
}
EMSCRIPTEN_KEEPALIVE void web_recibir(int de, const char* d, int n) {
	lua_getglobal(L, "_recibir");
	lua_pushinteger(L, de); lua_pushlstring(L, d, n);
	if (lua_pcall(L, 2, 0, 0) != LUA_OK) { js_log(lua_tostring(L, -1)); lua_pop(L, 1); }
}
// los guiones corren en una corrutina: si tienen que esperar a la red devuelven el control a la pagina. 1 = esperando
static int guiones(void) {
	int n;
	if (hilo == LUA_NOREF) {
		lua_State* c = lua_newthread(L);
		hilo = luaL_ref(L, LUA_REGISTRYINDEX);
		lua_rawgeti(c, LUA_REGISTRYINDEX, refCuadro);
	}
	lua_rawgeti(L, LUA_REGISTRYINDEX, hilo);
	lua_State* c = lua_tothread(L, -1);
	lua_pop(L, 1);
	int r = lua_resume(c, L, 0, &n);
	if (r == LUA_YIELD) { lua_pop(c, n); return 1; }
	if (r != LUA_OK) js_log(lua_tostring(c, -1));
	luaL_unref(L, LUA_REGISTRYINDEX, hilo);
	hilo = LUA_NOREF;
	return 0;
}
EMSCRIPTEN_KEEPALIVE int web_cuadro(int teclas) {                 // 0 = fotograma completo, 1 = esperando a la red
	if (hilo == LUA_NOREF) {
		core->setKeys(core, teclas);
		core->runFrame(core);
	}
	return refCuadro == LUA_NOREF ? 0 : guiones();
}
EMSCRIPTEN_KEEPALIVE void* web_video(void) { return video; }
EMSCRIPTEN_KEEPALIVE void* web_audio(void) { return audio; }
EMSCRIPTEN_KEEPALIVE int web_sonido(void) {
	struct blip_t* a = core->getAudioChannel(core, 0);
	struct blip_t* b = core->getAudioChannel(core, 1);
	int n = blip_samples_avail(a);
	if (n > 8192) n = 8192;
	blip_read_samples(a, audio, n, 1);
	blip_read_samples(b, audio + 1, n, 1);
	return n;
}
EMSCRIPTEN_KEEPALIVE int web_guardada(void** donde) {             // copia de la partida guardada
	free(sav);
	sav = NULL;
	saveCambia = 0;
	int n = core->savedataClone(core, &sav);
	*donde = sav;
	return n;
}
EMSCRIPTEN_KEEPALIVE int web_hay_guardada(void) { return saveCambia; }
