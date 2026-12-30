"""录教学卡里的实机小视频（2026-12-22，导演 clip_dir.gd）。
  python _tasks/newbie/rec.py                    全部重录
  python _tasks/newbie/rec.py attack dodge       只录这几段
  加 --desktop 用桌面档渲染录（默认网页档，和正式版一致）；每段另出一张 9 格缩略图 _shots/preview/nqv_<名>.jpg
隐藏窗口 1280x640、固定步长 30 帧、自己的测试存档；导演逐帧存图 → 这里合成 640x320 24 帧 Theora → content/common_newbie/data/<名>.ogv。
一次只开一个实例：涩谷一份就要 1 GB 多显存，4 GB 的显卡开三份会撑满，反而慢十倍。
"""
import os, re, shutil, subprocess, sys, tempfile, time

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "content", "common_newbie", "data")
ALL = ["gear", "inherit", "attack", "dodge", "skill", "dragon", "inherit_use", "search", "bag", "extract", "gates", "scan", "danger", "car"]


def main():
    import imageio_ffmpeg
    ff = imageio_ffmpeg.get_ffmpeg_exe()
    want = [a for a in sys.argv[1:] if not a.startswith("--")] or ALL
    os.makedirs(OUT, exist_ok=True)
    t0 = time.time()
    # 装备那段绑了假账号，绑过的那一局回不到本机存档，后面几段会变成一个空号：单独开一局录
    done = []
    for part in [[n for n in want if n != "gear"], [n for n in want if n == "gear"]]:
        if part:
            done += record(ff, part)
    print("没录到：", [n for n in want if n not in done], "用时 %d 秒" % (time.time() - t0))


def record(ff, want):
    tmp = tempfile.mkdtemp(prefix="nqv_")
    log = os.path.join(ROOT, "_shots", "nqv")
    rend = [] if "--desktop" in sys.argv else ["--rendering-method", "gl_compatibility"]
    subprocess.run([sys.executable, os.path.join(ROOT, "_tasks", "trailer", "run_hidden.py"), ROOT, log, "--resolution", "1280x640",
                    "--fixed-fps", "30"] + rend + ["res://_tasks/newbie/clip_dir.tscn", "--", "--qa-nq", "--profile-tag=nqv",
                    "--city-hour=14", "--out=" + tmp.replace("\\", "/"), "--clips=" + ",".join(want)], check=False)
    done = []
    for ln in open(log + "_out.txt", encoding="utf-8", errors="ignore"):
        if ln.startswith("[dir]"):
            print(ln.rstrip())
        mm = re.match(r"\[clip\] (\S+) (\d+)", ln)
        if not mm:
            continue
        nm, n = mm.group(1), int(mm.group(2))
        src = ["-framerate", "30", "-i", os.path.join(tmp, nm, "%04d.jpg")]
        dst = os.path.join(OUT, nm + ".ogv")
        subprocess.run([ff, "-y", "-loglevel", "error"] + src + ["-an", "-vf", "fps=24,scale=640:320:flags=lanczos,hqdn3d=1.5:1.5:4:4,format=yuv420p", "-c:v", "libtheora", "-q:v", "4", "-g", "120", dst], check=True)
        subprocess.run([ff, "-y", "-loglevel", "error"] + src + ["-frames:v", "1", "-vf", "fps=%.4f,scale=480:240,tile=3x3" % (270.0 / n),
                        os.path.join(ROOT, "_shots", "preview", "nqv_%s.jpg" % nm)], check=False)
        done.append(nm)
        print("%s  %.1f 秒  %d KB" % (nm, n / 30.0, os.path.getsize(dst) // 1024))
    shutil.rmtree(tmp, ignore_errors=True)
    return done


if __name__ == "__main__":
    main()
