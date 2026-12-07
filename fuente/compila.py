import os,subprocess,glob,sys,concurrent.futures as cf
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)));H=R+'/herramientas';M=H+'/mgba/mgba-0.10.5';LU=H+'/lua/lua-5.4.7/src';E=H+'/emscripten/install'
O=R+'/obj';os.makedirs(O,exist_ok=True)
cfg=E+'/emscripten/.emscripten'
node=subprocess.check_output('where node',shell=True,text=True).splitlines()[0]
open(cfg,'w').write(f"LLVM_ROOT=r'{E}/bin'\nBINARYEN_ROOT=r'{E}'\nNODE_JS=r'{node}'\n")
s=open(M+'/src/core/version.c.in').read()
for k,v in dict(GIT_COMMIT='26b7884bc25a5933960f3cdcd98bac1ae14d42e2',GIT_COMMIT_SHORT='26b7884',GIT_BRANCH='0.10',GIT_REV='0',BINARY_NAME='mgba',PROJECT_NAME='mGBA',VERSION_STRING='0.10.5').items(): s=s.replace('${%s}'%k,v)
open(O+'/version.c','w').write(s)
def lista(p):
    t=open(p).read();t=t[t.index('set(SOURCE_FILES'):];return [x for x in t[:t.index(')')].split()[1:] if x.endswith('.c')]
f=[M+'/src/core/'+x for x in lista(M+'/src/core/CMakeLists.txt') if x not in('library.c','thread.c')]
f+=[M+'/src/gba/'+x for x in lista(M+'/src/gba/CMakeLists.txt') if x not in('renderers/gl.c',)]
f+=[M+'/src/arm/'+x for x in lista(M+'/src/arm/CMakeLists.txt')]
f+=[M+'/src/util/'+x for x in 'circle-buffer.c configuration.c crc32.c formatting.c gbk-table.c hash.c string.c table.c vfs.c patch.c patch-fast.c patch-ips.c patch-ups.c ring-fifo.c text-codec.c convolve.c vfs/vfs-mem.c vfs/vfs-fifo.c vfs/vfs-fd.c vfs/vfs-dirent.c'.split()]
f+=[M+'/src/gba/extra/audio-mixer.c',M+'/src/gba/extra/proxy.c',M+'/src/feature/video-logger.c']
f+=[M+'/src/platform/posix/memory.c',M+'/src/third-party/blip_buf/blip_buf.c',M+'/src/third-party/inih/ini.c',O+'/version.c',R+'/fuente/web.c']
f+=[x.replace('\\','/') for x in glob.glob(LU+'/*.c') if os.path.basename(x) not in('lua.c','luac.c')]
D='-DM_CORE_GBA -DDISABLE_THREADING -DENABLE_VFS -DENABLE_DIRECTORIES -DHAVE_STRDUP -DHAVE_STRNDUP -DHAVE_STRLCPY -DHAVE_LOCALTIME_R -DHAVE_LOCALE -DHAVE_STRTOF_L -D_GNU_SOURCE '.split()
I=['-I'+M+'/include','-I'+M+'/src','-I'+M+'/src/third-party/blip_buf','-I'+M+'/src/third-party/inih','-I'+LU,'-I'+O]
F=['-O3','-flto','-w','-sSUPPORT_LONGJMP=wasm']
emcc=E+'/emscripten/emcc.exe'
env=dict(os.environ,EM_CONFIG=cfg)
def uno(c):
    o=O+'/'+c.replace(R,'').replace('/','_').replace('\\','_').replace(':','')+'.o'
    if os.path.exists(o) and os.path.getmtime(o)>os.path.getmtime(c): return o,''
    r=subprocess.run([emcc,'-c',c,'-o',o]+F+D+I,capture_output=True,text=True,env=env)
    return o,(c+'\n'+r.stderr if r.returncode else '')
uno(f[-1])
with cf.ThreadPoolExecutor(12) as p: rs=list(p.map(uno,f))
er=[e for _,e in rs if e]
if er: print('\n'.join(er)[:6000]);sys.exit(1)
open(O+'/lista.rsp','w').write('\n'.join('"%s"'%o.replace('\\','/') for o,_ in rs))
r=subprocess.run([emcc,'@'+O+'/lista.rsp','-o',R+'/web/nucleo.js']+F+['-sMODULARIZE','-sEXPORT_NAME=Nucleo','-sALLOW_MEMORY_GROWTH','-sINITIAL_MEMORY=134217728','-sSTACK_SIZE=1048576','-sFORCE_FILESYSTEM','-sENVIRONMENT=web,worker,node','-sEXPORTED_FUNCTIONS=_malloc,_free','-sEXPORTED_RUNTIME_METHODS=FS,ccall,HEAPU8,HEAP16,HEAPU32,UTF8ToString'],capture_output=True,text=True,env=env)
print(r.stderr[:6000],r.returncode)

# que no quede el nombre de usuario del ordenador dentro del programa (mismo largo, para no mover nada)
import getpass
u = getpass.getuser().encode()
p = __import__('os').path.join(__import__('os').path.dirname(__import__('os').path.abspath(__file__)), '..', 'web', 'nucleo.wasm')
b = open(p, 'rb').read()
open(p, 'wb').write(b.replace(u, b'x' * len(u)))
