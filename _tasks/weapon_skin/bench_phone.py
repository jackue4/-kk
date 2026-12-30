# 黑鲨 4S 跑特效压测：python -I bench_phone.py 网页包目录 结果.json 截图.png
# 拿设备锁，横屏，只用系统浏览器，跑完把屏幕设置和端口映射还原。
import ctypes, os, subprocess, sys, time
web, out, shot = [os.path.abspath(p) for p in sys.argv[1:4]]
S, APP, PORT = "1614ce4a", "com.ume.browser.hs", "2631"
def sh(*a):
    r = subprocess.run(["adb", "-s", S, "shell", *a], capture_output=True, text=True, encoding="utf-8", errors="replace"); return r.stdout.strip()
k = ctypes.windll.kernel32
h = k.CreateMutexW(None, False, r"Local\MagnoliaGames.Android.WebTest")
if k.WaitForSingleObject(h, 30000) not in (0, 0x80): sys.exit("手机正被别的会话占用")
if os.path.exists(out): os.remove(out)
srv = subprocess.Popen([sys.executable, "-I", os.path.join(os.path.dirname(os.path.abspath(__file__)), "bench_serve.py"), web, PORT, out])
keys = ("accelerometer_rotation", "user_rotation")
old = {n: sh("settings", "get", "system", n) for n in keys}
stay = sh("settings", "get", "global", "stay_on_while_plugged_in")
try:
    subprocess.run(["adb", "-s", S, "reverse", "tcp:" + PORT, "tcp:" + PORT], check=True, capture_output=True)
    sh("svc", "power", "stayon", "usb"); sh("settings", "put", "system", keys[0], "0"); sh("settings", "put", "system", keys[1], "1")
    print("温度前", sh("dumpsys battery | grep temperature"))
    print(sh("am", "start", "-W", "-a", "android.intent.action.VIEW", "-d", "http://127.0.0.1:%s/index.html?t=%d" % (PORT, time.time()), APP).splitlines()[-2:])
    t = time.time()
    while srv.poll() is None and time.time() - t < 100:
        time.sleep(0.5)
        if shot and time.time() - t > 32:
            open(shot, "wb").write(subprocess.run(["adb", "-s", S, "exec-out", "screencap", "-p"], capture_output=True).stdout); shot = None
    print("收到结果" if os.path.exists(out) else "没收到结果", "%.0f 秒" % (time.time() - t)); print("温度后", sh("dumpsys battery | grep temperature"))
    print(sh("dumpsys SurfaceFlinger | grep -iE 'refresh-rate|active mode' | head -3"))
finally:
    if srv.poll() is None: srv.kill()
    for n in keys: sh("settings", "put", "system", n, old[n])
    sh("settings", "put", "global", "stay_on_while_plugged_in", stay)
    sh("input", "keyevent", "HOME"); subprocess.run(["adb", "-s", S, "reverse", "--remove", "tcp:" + PORT], capture_output=True)
    k.ReleaseMutex(h)
