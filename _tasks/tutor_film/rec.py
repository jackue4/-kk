"""录新手教学里的视频（2026-12-08）。
Godot --write-movie 按固定帧率离线录 1280x720 AVI（隐藏窗口，run_hidden.py 同款）→ ffmpeg（imageio_ffmpeg 自带，有 libtheora）转 Theora .ogv，
游戏里 VideoStreamPlayer 播。
  python _tasks/tutor_film/rec.py            「主城与星球」介绍片 → assets/tutor/planets.ogv（镜头 scripts/tutor/tutor_film.gd，854x480）
  python _tasks/tutor_film/rec.py derive     变招派生示范 → assets/tutor/derive.ogv（教学场里录，scripts/tutor/tutor_clip.gd，576x324）
  python _tasks/tutor_film/rec.py skills     四个技能示范 → assets/tutor/skills.ogv
  python _tasks/tutor_film/rec.py clips      教学卡右边全部示范小视频（名单见 CLIPS / tutor_clip.gd，576x324）
  加 --keep-avi 留着原始录像
"""
import os, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


def ffmpeg():
    import imageio_ffmpeg
    return imageio_ffmpeg.get_ffmpeg_exe()


CLIPS = ["fly", "ram", "dash", "combo", "derive", "smash", "guard", "clash", "skills", "weapon", "sword", "awaken", "finisher", "fajue", "inherit"]


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if args and args[0] == "clips":
        # 一次录全部示范小视频：三个一起跑（离线固定帧率，互不影响）
        import concurrent.futures
        with concurrent.futures.ThreadPoolExecutor(3) as ex:
            list(ex.map(lambda w: subprocess.run([sys.executable, os.path.abspath(__file__), w] + [a for a in sys.argv[1:] if a.startswith("--")]), CLIPS))
        return
    which = args[0] if args else "planets"
    if which == "planets":
        game_args, tag, mark, scale, q = ["--tutor-film"], "tutor_film", "[tutor-film]", "854:480", "6"
    else:
        game_args, tag, mark, scale, q = ["--tutorial", "--tutor-clip=" + which], "tutor_clip_" + which, "[tutor-clip]", "576:324", "4"
    avi = os.path.join(os.environ.get("TEMP", "."), "tutor_%s.avi" % which)
    out = os.path.join(ROOT, "assets", "tutor", which + ".ogv")
    if os.path.exists(avi):
        os.remove(avi)
    run = [sys.executable, os.path.join(ROOT, "_tasks", "trailer", "run_hidden.py"), ROOT, os.path.join(ROOT, "_shots", tag),
           "--resolution", "1280x720", "--write-movie", avi, "--fixed-fps", "30", "--"] + game_args
    subprocess.run(run, check=False)
    if not os.path.exists(avi):
        raise SystemExit("没录出来，看 _shots/%s_out.txt / _err.txt" % tag)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    # 开拍那一帧之前（载入、摆位）的不要：日志里「开拍 ... frame=N」
    start = 0.0
    log = os.path.join(ROOT, "_shots", tag + "_out.txt")
    for ln in open(log, encoding="utf-8", errors="ignore"):
        if mark in ln and "frame=" in ln:
            start = int(ln.split("frame=")[1].split()[0]) / 30.0
    print("start at %.2fs" % start)
    subprocess.run([ffmpeg(), "-y", "-loglevel", "error", "-ss", "%.2f" % start, "-i", avi, "-an",
                    "-vf", "scale=%s:flags=lanczos" % scale, "-c:v", "libtheora", "-q:v", q, "-g", "30", out], check=True)
    print("ok", out, os.path.getsize(out), "bytes")
    if "--keep-avi" not in sys.argv:
        os.remove(avi)


if __name__ == "__main__":
    main()
