"""录一段宣传片素材：在「录制专用工程」里以隐藏窗口 + 离线录像模式跑一个镜头脚本。

用法：python rec.py <镜头名> [-- 传给游戏的参数…]
  镜头名 = shots/<镜头名>.gd（extends "res://_tasks/promo/promo_base.gd"）
  产物：raw/<镜头名>.avi（1920×1080 60 帧 MJPEG + PCM 声音）、logs/<镜头名>_out.txt / _err.txt
录完自动按日志里的 [clip] 行把每个片段切成 clips/<镜头名>__<片段名>.mp4（H.264 近无损 + AAC），然后删掉原始 AVI（很大，约 20 MB/秒）；
加 --keep-raw 留着 AVI。看画面用 sheet.py。
同一时间只让 MAX_PAR 个录制在跑（显卡是 1050 Ti）：靠 logs/slot_N.lock 排队。
"""
import ctypes, ctypes.wintypes as wt, os, re, subprocess, sys, time

GODOT = r"D:\ugc-ai\tools\godot\Godot_v4.7.2-stable_win64_console.exe"
PROMO = r"D:\GodotProjects\xiuxian_promo"
HERE = os.path.dirname(os.path.abspath(__file__))
MAX_PAR = 3
TIMEOUT = 3600
user32 = ctypes.windll.user32
EnumWindowsProc = ctypes.WINFUNCTYPE(ctypes.c_bool, wt.HWND, wt.LPARAM)


def windows_of(pid):
    out = []
    def cb(hwnd, _):
        p = wt.DWORD()
        user32.GetWindowThreadProcessId(hwnd, ctypes.byref(p))
        if p.value == pid:
            out.append(hwnd)
        return True
    user32.EnumWindows(EnumWindowsProc(cb), 0)
    return out


def pid_alive(pid):
    h = ctypes.windll.kernel32.OpenProcess(0x1000, False, pid)
    if not h:
        return False
    code = wt.DWORD()
    ctypes.windll.kernel32.GetExitCodeProcess(h, ctypes.byref(code))
    ctypes.windll.kernel32.CloseHandle(h)
    return code.value == 259


def take_slot():
    os.makedirs(os.path.join(HERE, "logs"), exist_ok=True)
    while True:
        for i in range(MAX_PAR):
            p = os.path.join(HERE, "logs", "slot_%d.lock" % i)
            try:
                if os.path.exists(p):
                    try:
                        owner = int(open(p).read().strip() or "0")
                    except Exception:
                        owner = 0
                    if owner and pid_alive(owner):
                        continue
                    os.remove(p)
                fd = os.open(p, os.O_CREAT | os.O_EXCL | os.O_WRONLY)
                os.write(fd, str(os.getpid()).encode())
                os.close(fd)
                return p
            except OSError:
                continue
        time.sleep(2.0)


def cut_clips(shot, movie, log_out):
    import imageio_ffmpeg
    ff = imageio_ffmpeg.get_ffmpeg_exe()
    os.makedirs(os.path.join(HERE, "clips"), exist_ok=True)
    n = 0
    for line in open(log_out, encoding="utf-8", errors="replace"):
        mm = re.match(r"\[clip\] (\S+) (\d+) (\d+)", line)
        if not mm:
            continue
        name, f0, f1 = mm.group(1), int(mm.group(2)), int(mm.group(3))
        if f1 <= f0:
            continue
        out = os.path.join(HERE, "clips", "%s__%s.mp4" % (shot, name))
        cmd = [ff, "-y", "-hide_banner", "-loglevel", "error", "-ss", "%.5f" % (f0 / 60.0), "-i", movie,
               "-frames:v", str(f1 - f0), "-t", "%.5f" % ((f1 - f0) / 60.0),
               "-vf", "scale=in_color_matrix=bt601:in_range=full:out_color_matrix=bt709:out_range=tv,format=yuv420p",
               "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709",
               "-c:v", "libx264", "-preset", "veryfast", "-crf", "14", "-r", "60", "-c:a", "aac", "-b:a", "256k", out]
        r = subprocess.run(cmd, capture_output=True, text=True)
        if r.returncode != 0:
            print("cut failed:", name, r.stderr[-400:])
        else:
            n += 1
            print("clip %-28s %5.1fs  %5.1f MB" % (name, (f1 - f0) / 60.0, os.path.getsize(out) / 1e6))
    return n


def main():
    argv = sys.argv[1:]
    preview = False
    keep_raw = "--keep-raw" in argv
    if keep_raw:
        argv.remove("--keep-raw")
    shot = argv[0]
    extra = argv[1:]
    if extra and extra[0] == "--":
        extra = extra[1:]
    tag = shot + ("_pv" if preview else "")
    movie = os.path.join(HERE, "raw", tag + ".avi")
    log = os.path.join(HERE, "logs", tag)
    slot = take_slot()
    try:
        if os.path.exists(movie):
            os.remove(movie)
        args = [GODOT, "--path", PROMO, "--position", "-30000,-30000", "--disable-vsync", "--fixed-fps", "60",
                "--write-movie", movie, "-s", "res://_tasks/promo/shots/%s.gd" % shot, "--",
                "--qa-promo", "--promo-shot=" + shot] + (["--promo-preview"] if preview else []) + extra
        si = subprocess.STARTUPINFO()
        si.dwFlags |= subprocess.STARTF_USESHOWWINDOW
        si.wShowWindow = 0
        t0 = time.time()
        with open(log + "_out.txt", "w", encoding="utf-8") as fo, open(log + "_err.txt", "w", encoding="utf-8") as fe:
            p = subprocess.Popen(args, stdout=fo, stderr=fe, startupinfo=si, creationflags=subprocess.CREATE_NO_WINDOW)
            while p.poll() is None:
                if time.time() - t0 > TIMEOUT:
                    p.kill()
                    print("timeout: killed")
                    break
                for h in windows_of(p.pid):
                    if user32.IsWindowVisible(h):
                        user32.ShowWindow(h, 0)
                time.sleep(0.05)
        size = os.path.getsize(movie) / 1e6 if os.path.exists(movie) else 0.0
        print("exit %s  %.0fs  raw %.0f MB" % (p.wait(), time.time() - t0, size))
        err = open(log + "_err.txt", encoding="utf-8", errors="replace").read()
        n_err = err.count("SCRIPT ERROR")
        if n_err:
            print("!! SCRIPT ERROR x%d （看 logs/%s_err.txt）" % (n_err, tag))
        if size > 0:
            n = cut_clips(shot, movie, log + "_out.txt")
            if not keep_raw and n > 0:
                os.remove(movie)
    finally:
        try:
            os.remove(slot)
        except OSError:
            pass


main()
