"""UI-01 跑自检和截图。同时最多五个窗口（文件锁排队），几个代理一起用也不会把机器压垮。
用法（在 游戏源码 目录）：
  python -I _tasks/metro/run.py <脚本.gd> [--head] [--web] [--size 1600x900] [--secs 100] [--sheet 前缀] [-- 传给脚本的参数…]
--head = 无窗口只跑逻辑（自动带 --check）；--web = gl_compatibility + --web-fonts；--sheet lo_pc = 跑完把 _shots/preview/lo_pc_*.jpg 拼成 _shots/preview/sheet_lo_pc.jpg
打印：脚本自己的 [xx] 行、SCRIPT ERROR 和它的位置、用时。退出码 0 = 脚本说 PASS 且没有脚本报错。"""
import glob, msvcrt, os, re, subprocess, sys, time

GODOT = r"D:\ugc-ai\tools\godot\Godot_v4.7.2-stable_win64_console.exe"
SLOTS = 5 if "--head" not in sys.argv else 8      # 没窗口的不占显卡，多开几个


def opt(a, k, d=None):
    if k in a:
        i = a.index(k)
        v = a[i + 1]
        del a[i:i + 2]
        return v
    return d


def flag(a, k):
    if k in a:
        a.remove(k)
        return True
    return False


def slot():
    os.makedirs("_shots/log", exist_ok=True)
    while True:
        for i in range(SLOTS):
            f = open(f"_shots/log/slot{i}.lock", "a+")
            try:
                f.seek(0)
                msvcrt.locking(f.fileno(), msvcrt.LK_NBLCK, 1)
                return f
            except OSError:
                f.close()
        time.sleep(0.3)


def main():
    a = sys.argv[1:]
    rest = []
    if "--" in a:
        i = a.index("--")
        a, rest = a[:i], a[i + 1:]
    head, web = flag(a, "--head"), flag(a, "--web")
    size, secs, sheet = opt(a, "--size", "1600x900"), float(opt(a, "--secs", "100")), opt(a, "--sheet")
    script = a[0]
    res = script if script.startswith("res://") else "res://" + script.replace("\\", "/")
    log = "_shots/log/%s_%d" % (os.path.basename(script).split(".")[0], os.getpid())
    if head:
        cmd = [GODOT, "--headless", "--path", ".", "-s", res, "--", "--check"] + rest
    else:
        cmd = [sys.executable, "-I", "_tasks/trailer/run_hidden.py", ".", log, "--resolution", size]
        cmd += ["--rendering-method", "gl_compatibility"] if web else []
        cmd += ["-s", res, "--"] + (["--web-fonts"] if web else []) + rest
    lock = slot()
    t = time.time()
    try:
        if head:
            with open(log + "_out.txt", "w", encoding="utf-8") as fo:
                p = subprocess.Popen(cmd, stdout=fo, stderr=subprocess.STDOUT)
                p.wait(secs)
        else:
            p = subprocess.Popen(cmd, stdout=subprocess.DEVNULL)
            p.wait(secs)
    except subprocess.TimeoutExpired:
        subprocess.run(["taskkill", "/T", "/F", "/PID", str(p.pid)], capture_output=True)
        print("超时 %.0f 秒，停了" % secs)
    finally:
        lock.close()
    text = ""
    time.sleep(0.3)      # 刚停掉的进程过一会儿才松开日志
    for k in ("_out.txt", "_err.txt"):
        if os.path.exists(log + k):
            text += open(log + k, encoding="utf-8", errors="replace").read() + "\n"
            os.remove(log + k)
    lines = text.splitlines()
    n = 0
    for i, l in enumerate(lines):
        if re.match(r"\[(?!PF|0\]|1\])", l):
            print(l)
        elif ("SCRIPT ERROR" in l or "Parse Error" in l or l.startswith("ERROR")) and n < 12:
            n += 1
            print(l)
            print("\n".join(x for x in lines[i + 1:i + 6] if x.strip().startswith(("at:", "[0]", "[1]", "[2]"))))
    if time.time() - t >= secs and lines:      # 停在哪一步：不留这几行，超时就无从查起
        print("最后几行：\n" + "\n".join("    " + x[:200] for x in [x for x in lines if x.strip()][-12:]))
    ok = " PASS" in text and "SCRIPT ERROR" not in text
    print("%s %.0f 秒" % ("OK" if ok else "NOT OK", time.time() - t))
    if not ok and "[焦点]" in text and not os.environ.get("UI_AGAIN"):
        print("中途被别的窗口抢走焦点，按着的那下没算，重跑一遍", flush=True)
        sys.exit(subprocess.run([sys.executable, "-X", "utf8", "-I"] + sys.argv, env=dict(os.environ, UI_AGAIN="1")).returncode)
    if sheet:
        from PIL import Image
        fs = sorted((f for f in glob.glob("_shots/preview/%s_*.jpg" % sheet) if os.path.getmtime(f) >= t), key=os.path.getmtime)
        if fs:
            ims = [Image.open(f) for f in fs]
            w = 800
            h = round(w * ims[0].height / ims[0].width)
            out = Image.new("RGB", (w * 2, h * ((len(ims) + 1) // 2)))
            for i, m in enumerate(ims):
                out.paste(m.resize((w, h)), ((i % 2) * w, (i // 2) * h))
            out.save("_shots/preview/sheet_%s.jpg" % sheet, quality=85)
            print("拼图 _shots/preview/sheet_%s.jpg：" % sheet, "、".join(os.path.basename(f)[len(sheet) + 1:-4] for f in fs))
    sys.exit(0 if ok else 1)


main()
