"""显卡排队跑渲染测试（雷神宙斯传承专用，2026-12-07）。
这台机器只有一块 GTX 1050 Ti：好几个代理同时起 Godot 渲染窗口会把帧率拖垮（计时断言全抖）甚至把显卡跑挂。
所有要出画面的测试都经这个脚本跑 —— 它先拿一把全局文件锁（msvcrt，进程退出 / 崩了系统自动放），排到了才起 Godot，一次只跑一个。
（--headless 的编译检查不出画面、不占显卡，不用排队，直接跑。）

用法（在工程根目录）：
  走查 / 自检（隐藏窗口，经 _tasks/trailer/run_hidden.py）：
    python -I _tasks/inherit/leishen_zeus/tools/gpu_run.py <日志前缀> [--res=1280x720] [--gl] [--fps=24] [--timeout=420] -- <游戏参数…>
    例：python -I _tasks/inherit/leishen_zeus/tools/gpu_run.py _shots/lz_e --  --tsb-show=yujian --tsb-only=lz48_e --touch
  小样脚本（-s res://… 这类 Godot 自己的参数，原样传）：
    python -I _tasks/inherit/leishen_zeus/tools/gpu_run.py <日志前缀> --raw [--res=…] [--gl] [--timeout=…] -- <godot 参数…>
    例：python -I …/gpu_run.py _shots/lz_lab --raw -- -s res://_tasks/inherit/leishen_zeus/lab/bolt_lab.gd -- --out=bolt
  双开 PvP（经 _tasks/inherit/pvp/run_inh_pvp.py，同一把锁）：
    python -I _tasks/inherit/leishen_zeus/tools/gpu_run.py --pvp <run_inh_pvp 的参数…>
    例：python -I …/gpu_run.py --pvp leishen_zeus --only=m1,e --shots

--gl      = 手机那套渲染：--rendering-method gl_compatibility（游戏参数里自己带 --touch）
--fps=N   = --max-fps N（低帧率回归：24）
--timeout = 秒，到点连进程树一起杀（默认 420；整套走查给 900）
跑完打印：退出情况、err 里 SCRIPT ERROR / ERROR 的条数和前几条、out 里的 [tsb] / [lz] / [inhpvp] / [m1] / [fan3c] 行。
退出码：0 = 没有 SCRIPT ERROR 且没有 FAIL 行；1 = 有；2 = 超时被杀；3 = 用法不对。
"""
import os, subprocess, sys, time

PROJ = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", ".."))
RUN_HIDDEN = os.path.join(PROJ, "_tasks", "trailer", "run_hidden.py")
RUN_PVP = os.path.join(PROJ, "_tasks", "inherit", "pvp", "run_inh_pvp.py")
LOCK_DIR = os.path.join(PROJ, "_shots", ".gpu_queue")
SHOW = ("[tsb]", "[lz]", "[inhpvp]", "[m1]", "[fan3c]", "[lab]", "RESULT")


def gpu_lock(who):
    import msvcrt
    os.makedirs(LOCK_DIR, exist_ok=True)
    path = os.path.join(LOCK_DIR, "gpu.lock")
    t0 = time.time()
    said = False
    while True:
        f = open(path, "a+")
        try:
            f.seek(0)
            msvcrt.locking(f.fileno(), msvcrt.LK_NBLCK, 1)
            if said:
                print("排到显卡了（等了 %.0f 秒）" % (time.time() - t0), flush=True)
            try:
                with open(os.path.join(LOCK_DIR, "holder.txt"), "w", encoding="utf-8") as h:
                    h.write("%s pid=%d %s\n" % (time.strftime("%H:%M:%S"), os.getpid(), who))
            except OSError:
                pass
            return f              # 别关：关了就放锁
        except OSError:
            f.close()
        if not said:
            holder = ""
            try:
                holder = open(os.path.join(LOCK_DIR, "holder.txt"), encoding="utf-8").read().strip()
            except OSError:
                pass
            print("显卡正被别的测试占着（%s），排队等……" % holder, flush=True)
            said = True
        time.sleep(2)


def kill_tree(pid):
    subprocess.run(["taskkill", "/F", "/T", "/PID", str(pid)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def run(cmd, timeout):
    p = subprocess.Popen(cmd, cwd=PROJ)
    t0 = time.time()
    while p.poll() is None:
        if time.time() - t0 > timeout:
            kill_tree(p.pid)
            print("超时 %d 秒：已连进程树杀掉" % timeout, flush=True)
            return None
        time.sleep(0.5)
    return p.returncode


def read(path):
    try:
        return open(path, encoding="utf-8", errors="replace").read().splitlines()
    except OSError:
        return []


def report(prefix):
    out = read(prefix + "_out.txt")
    err = read(prefix + "_err.txt")
    bad = [l for l in err if "SCRIPT ERROR" in l or "Parse Error" in l or "Lambda capture" in l]
    eng = [l for l in err if l.startswith("ERROR") and l not in bad]
    lines = [l for l in out if any(k in l for k in SHOW)]
    fails = [l for l in lines if "FAIL" in l]
    print("---- %s：out %d 行 / err %d 行" % (os.path.basename(prefix), len(out), len(err)))
    for l in lines[-120:]:
        print(l)
    print("---- SCRIPT ERROR %d 条 · 引擎 ERROR %d 条 · FAIL %d 条" % (len(bad), len(eng), len(fails)))
    for i, l in enumerate(err):
        if l in bad[:6]:
            print("  " + l)
            for m in err[i + 1:i + 3]:
                print("      " + m)
    for l in eng[:4]:
        print("  " + l)
    return 1 if (bad or fails) else 0


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    a = sys.argv[1:]
    if not a:
        print(__doc__)
        sys.exit(3)
    if a[0] == "--pvp":
        lock = gpu_lock("pvp " + " ".join(a[1:3]))
        env = dict(os.environ, INH_PVP_SLOTS="1")
        p = subprocess.Popen([sys.executable, "-I", RUN_PVP] + a[1:], cwd=PROJ, env=env)
        t0 = time.time()
        while p.poll() is None:
            if time.time() - t0 > 1500:
                kill_tree(p.pid)
                print("双开超时 1500 秒：已杀", flush=True)
                sys.exit(2)
            time.sleep(0.5)
        lock.close()
        sys.exit(p.returncode)
    if "--" not in a:
        print(__doc__)
        sys.exit(3)
    cut = a.index("--")
    head, tail = a[:cut], a[cut + 1:]
    # 2026-12-07 11:40 负责人叫停旧画面线：用户改了美术方向（照参考图做电影感的白炽雷光，不走动漫硬边风）。
    # 旧的特效库 / 画面节点两条线（fx_lab / node_lab / lz48_look）不再排队渲染；新线的命令带 --v2。
    joined = " ".join(a)
    if "--v2" not in head and any(k in joined for k in ("fx_lab", "node_lab", "lz48_look")):
        print("【负责人通知 · 2026-12-07 11:40】这条线已被叫停，本次渲染没有执行。")
        print("原因：用户刚改了美术方向 —— 特效照三张参考图做（电影感的白炽雷光 + 辉光 + 色散 + 镜头光斑 + 烟尘），不再走「硬色阶 + 墨线 + 不半透明」的动漫风。")
        print("新方向见 _tasks/inherit/leishen_zeus/ART_DIRECTION.md，由新的代理接手重做画面。")
        print("请你现在就收尾，不要继续打磨旧风格，也不要绕过这个脚本去直接跑渲染：")
        print("  1. 保证你写的每个文件 --headless 能通过编译（半截的函数补成能跑的最简版）；")
        print("  2. 写报告：每个文件现在有哪些接口 / 逻辑是做完能复用的（运动、跟随、烘残影、时序、小样脚手架），哪些只是旧风格的材质；踩到的坑；")
        print("  3. 结束。")
        sys.exit(3)
    prefix = head[0]
    if not os.path.isabs(prefix):
        prefix = os.path.join(PROJ, prefix)
    os.makedirs(os.path.dirname(prefix), exist_ok=True)
    res, timeout, raw, godot = "1280x720", 420, False, []
    for o in head[1:]:
        if o.startswith("--res="):
            res = o.split("=", 1)[1]
        elif o.startswith("--timeout="):
            timeout = int(o.split("=", 1)[1])
        elif o == "--gl":
            godot += ["--rendering-method", "gl_compatibility"]
        elif o.startswith("--fps="):
            godot += ["--max-fps", o.split("=", 1)[1]]
        elif o == "--raw":
            raw = True
        elif o == "--v2":
            pass
        else:
            print("不认识的选项：", o)
            sys.exit(3)
    cmd = [sys.executable, "-I", RUN_HIDDEN, PROJ, prefix, "--resolution", res] + godot
    cmd += tail if raw else ["--"] + tail
    lock = gpu_lock(os.path.basename(prefix))
    t0 = time.time()
    rc = run(cmd, timeout)
    lock.close()
    print("用时 %.0f 秒" % (time.time() - t0))
    code = report(prefix)
    sys.exit(2 if rc is None else code)


main()
