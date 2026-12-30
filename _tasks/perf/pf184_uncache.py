"""python uncache.py <工程目录>：让系统忘掉这份工程的文件（等于刚开机、盘上的东西还没读过）。
只读方式、不走系统缓存地打开一次再关上，系统就把它留在内存里的那份丢掉；不改文件。"""
import ctypes, ctypes.wintypes as wt, os, sys, time
sys.stdout.reconfigure(encoding='utf-8')
k=ctypes.windll.kernel32; k.CreateFileW.restype=wt.HANDLE
k.CreateFileW.argtypes=[wt.LPCWSTR,wt.DWORD,wt.DWORD,ctypes.c_void_p,wt.DWORD,wt.DWORD,wt.HANDLE]
root=os.path.abspath(sys.argv[1]); n=bad=0
def drop(p):
    h=k.CreateFileW('\\\\?\\'+p,0x80000000,7,None,3,0x20000000,None)      # GENERIC_READ，全共享，OPEN_EXISTING，NO_BUFFERING
    if h in (None,wt.HANDLE(-1).value): return False
    k.CloseHandle(wt.HANDLE(h)); return True
def speed(p):
    t=time.perf_counter(); d=open(p,'rb').read(); return len(d)/1e6/(time.perf_counter()-t)
probe=os.path.join(root,'content','map_shibuya','data','coast.bin')
speed(probe); warm=speed(probe); drop(probe); cold=speed(probe)
for d in ('content','assets','fx','scripts','shaders','anim','fonts','.godot'):
    for a,_,fs in os.walk(os.path.join(root,d)):
        for f in fs:
            if drop(os.path.join(a,f)): n+=1
            else: bad+=1
print('丢掉 %d 个文件，打不开 %d 个；试读一份：在内存里 %.0f MB/秒，丢掉后 %.0f MB/秒'%(n,bad,warm,cold))
