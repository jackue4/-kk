"""跑联机用例时在旁边每秒记一次：显卡占用 / 显存、整机 CPU、各 Godot 进程的 CPU。用法：python host_load.py 输出.csv 秒数"""
import subprocess, sys, time
import ctypes
from ctypes import wintypes
out, secs = open(sys.argv[1], "w", encoding="utf-8", buffering=1), float(sys.argv[2])
k = ctypes.windll.kernel32
def idle():
    a, b, c = wintypes.FILETIME(), wintypes.FILETIME(), wintypes.FILETIME()
    k.GetSystemTimes(ctypes.byref(a), ctypes.byref(b), ctypes.byref(c))
    f = lambda x: x.dwHighDateTime << 32 | x.dwLowDateTime
    return f(a), f(b) + f(c)
gpu = subprocess.Popen(["nvidia-smi", "--query-gpu=utilization.gpu,memory.used,clocks.gr", "--format=csv,noheader,nounits", "-l", "1"], stdout=subprocess.PIPE, text=True)
end, last = time.time() + secs, idle()
print("t_ms,gpu%,vram_mb,gpu_mhz,cpu%", file=out)
while time.time() < end:
    line = gpu.stdout.readline().strip()
    now = idle()
    cpu = 100 * (1 - (now[0] - last[0]) / max(now[1] - last[1], 1)); last = now
    print(int(time.time() * 1000), line.replace(" ", ""), round(cpu), sep=",", file=out)
gpu.kill()
