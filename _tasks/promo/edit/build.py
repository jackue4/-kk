"""按剪辑表（edl.py 里的 EDL / MUSIC）把片段剪成成片。

用法：python build.py [--only=起序号-止序号] [--draft] [--out=文件名]
  --draft：最后一遍用快编码（看节奏用）；默认慢编码出成片
流程：
  1. 每条剪辑表项先单独渲染成中间段 work/seg_NNN.mp4（1920×1080、60 帧、统一音轨）。参数没变的段直接复用（按参数哈希）。
  2. 所有段首尾相接 → 画面 + 游戏原声轨。
  3. 按 MUSIC 表排背景音乐（淡入淡出、原声大的地方自动压一点音乐），混音、响度归一，出成片。

剪辑表项（dict）：
  画面段：{"clip": "镜头名__片段名", "in": 秒, "out": 秒, "speed": 1.0, "vol": 原声音量(默认 0.9),
           "fi": 淡入秒, "fo": 淡出秒, "fi_col"/"fo_col": "black"|"white",
           "cap": ("题字", "说明"[, "印"[, "位置 bl/br/tl"]]), "cap_at": 字幕出现时刻(默认 0.25), "cap_dur": 字幕停留(默认 整段-0.6),
           "tag": "角标字", "zoom": 0.04(整段缓推的比例，0 关), "dim": 0~1(整段压暗，叠大字时用), "over": ("大字", "小字"[, "章序"]) 压在画面上的章节题字}
  黑场题字卡：{"card": ("大字", "小字"[, "章序"]), "dur": 秒, "fi": .., "fo": .., "sfx": "音效文件名(assets/audio 下相对路径)", "line": "一行字(代替大字卡)"}
  每项都可以有 "sfx": [("相对 assets/audio 的路径", 起始秒, 音量), …] 额外叠音效。
"""
import hashlib, json, os, subprocess, sys
import imageio_ffmpeg
import titles

HERE = os.path.dirname(os.path.abspath(__file__))
CLIPS = os.path.join(HERE, "..", "clips")
WORK = os.path.join(HERE, "work")
OUT = os.path.join(HERE, "..", "out")
AUDIO = r"D:/GodotProjects/修仙游戏/assets/audio"
FF = imageio_ffmpeg.get_ffmpeg_exe()
FPS = 60
VENC = ["-c:v", "libx264", "-preset", "veryfast", "-crf", "12", "-pix_fmt", "yuv420p", "-r", str(FPS),
        "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709"]
AENC = ["-c:a", "pcm_s16le", "-ar", "48000", "-ac", "2"]
TIMELINE_KEYS = ("cap", "cap_at", "cap_len", "tag", "tag_len", "mark", "note")


def run(cmd):
    r = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")
    if r.returncode != 0:
        print("ffmpeg failed:\n", " ".join(str(c) for c in cmd)[:3000], "\n", r.stderr[-3000:])
        raise SystemExit(1)
    return r


def probe_dur(path):
    r = subprocess.run([FF, "-hide_banner", "-i", path], capture_output=True, text=True, encoding="utf-8", errors="replace").stderr
    for l in r.splitlines():
        if "Duration:" in l:
            h, m, s = l.split("Duration:")[1].split(",")[0].strip().split(":")
            return int(h) * 3600 + int(m) * 60 + float(s)
    return 0.0


def has_audio(path):
    r = subprocess.run([FF, "-hide_banner", "-i", path], capture_output=True, text=True, encoding="utf-8", errors="replace").stderr
    return "Audio:" in r


def _png(kind, key, maker):
    h = hashlib.md5(json.dumps([kind, key], ensure_ascii=False).encode()).hexdigest()[:12]
    p = os.path.join(WORK, "%s_%s.png" % (kind, h))
    if not os.path.exists(p):
        maker(p)
    return p


def seg_duration(it):
    if "clip" in it:
        return (it["out"] - it["in"]) / it.get("speed", 1.0)
    return it["dur"]


def render_seg(i, it):
    core = {k: v for k, v in it.items() if k not in TIMELINE_KEYS}
    key = hashlib.md5(json.dumps(core, ensure_ascii=False, sort_keys=True).encode()).hexdigest()[:14]
    out = os.path.join(WORK, "seg_%s.mkv" % key)
    dur = round(seg_duration(it) * FPS) / FPS
    if os.path.exists(out) and abs(probe_dur(out) - dur) < 0.05:
        return out, dur
    inputs = []
    fc = []
    n_in = 0
    if "clip" in it:
        src = os.path.join(CLIPS, it["clip"] + ".mp4")
        if not os.path.exists(src):
            raise SystemExit("缺片段：" + src)
        sp = it.get("speed", 1.0)
        inputs += ["-ss", "%.4f" % it["in"], "-t", "%.4f" % (it["out"] - it["in"]), "-i", src]
        v = "[0:v]setpts=(PTS-STARTPTS)/%.5f,fps=%d,scale=1920:1080:flags=lanczos,setsar=1" % (sp, FPS)
        z = it.get("zoom", 0.0)
        if z:
            v += ",scale=w='trunc(1920*(1+%.4f*t/%.4f)/2)*2':h=-2:eval=frame:flags=bicubic,crop=1920:1080" % (z, dur)
        dim = it.get("dim", 0.0)
        if dim:
            v += ",eq=brightness=%.3f:saturation=%.3f" % (-0.35 * dim, 1.0 - 0.45 * dim)
        fc.append(v + "[v0]")
        if has_audio(src) and it.get("vol", 0.9) > 0 and abs(sp - 1.0) < 0.26:
            a = "[0:a]asetpts=PTS-STARTPTS"
            if abs(sp - 1.0) > 0.001:
                a += ",atempo=%.5f" % sp
            a += ",volume=%.3f,aresample=48000,afade=t=in:st=0:d=0.04,apad=whole_dur=%.4f,atrim=0:%.4f,afade=t=out:st=%.4f:d=0.06[a0]" % (it.get("vol", 0.9), dur, dur, max(dur - 0.06, 0))
            fc.append(a)
        else:
            fc.append("anullsrc=r=48000:cl=stereo,atrim=0:%.4f[a0]" % dur)
        n_in = 1
    else:
        fc.append("color=c=black:s=1920x1080:r=%d:d=%.4f[v0]" % (FPS, dur))
        fc.append("anullsrc=r=48000:cl=stereo,atrim=0:%.4f[a0]" % dur)
    vcur = "v0"
    # 叠字
    overlays = []      # (png, 出现时刻, 停留, 淡入, 淡出, 缓推)
    for k in ("card", "over"):
        if k in it:
            c = it[k]
            png = _png("card", list(c) + [it.get("card_size", 200)], lambda p: titles.card(c[0], c[1] if len(c) > 1 else "", p, tag=c[2] if len(c) > 2 else "", big_size=it.get("card_size", 200)))
            at = it.get("card_at", 0.15)
            overlays.append((png, at, it.get("card_dur", dur - at - 0.2), 0.35, 0.35, 0.05))
    if "line" in it:
        png = _png("line", [it["line"], it.get("line_size", 64)], lambda p: titles.line(it["line"], p, size=it.get("line_size", 64)))
        at = it.get("line_at", 0.2)
        overlays.append((png, at, it.get("line_dur", dur - at - 0.25), 0.5, 0.4, 0.03))
    for (png, at, hold, fin, fout, push) in overlays:
        idx = n_in
        inputs += ["-loop", "1", "-framerate", str(FPS), "-t", "%.4f" % dur, "-i", png]
        n_in += 1
        o = "[%d:v]format=rgba" % idx
        if push:
            o += ",scale=w='trunc(1920*(1+%.4f*t/%.4f)/2)*2':h=-2:eval=frame:flags=bicubic,crop=1920:1080" % (push, dur)
        o += ",fade=t=in:st=%.3f:d=%.3f:alpha=1,fade=t=out:st=%.3f:d=%.3f:alpha=1[o%d]" % (at, fin, at + hold - fout, fout, idx)
        fc.append(o)
        fc.append("[%s][o%d]overlay=0:0:format=auto[v%d]" % (vcur, idx, idx))
        vcur = "v%d" % idx
    # 整段的淡入淡出（在字之后做：黑 / 白场连字一起盖住）
    tail = "[%s]format=yuv420p" % vcur
    if it.get("fi", 0) > 0:
        tail += ",fade=t=in:st=0:d=%.3f:color=%s" % (it["fi"], it.get("fi_col", "black"))
    if it.get("fo", 0) > 0:
        tail += ",fade=t=out:st=%.3f:d=%.3f:color=%s" % (dur - it["fo"], it["fo"], it.get("fo_col", "black"))
    tail += ",trim=0:%.4f,setpts=PTS-STARTPTS[vout]" % dur
    fc.append(tail)
    # 额外音效
    amix = ["[a0]"]
    for (path, at, vol) in it.get("sfx", []):
        idx = n_in
        inputs += ["-i", os.path.join(AUDIO, path)]
        n_in += 1
        fc.append("[%d:a]aresample=48000,aformat=channel_layouts=stereo,volume=%.3f,adelay=%d:all=1[s%d]" % (idx, vol, int(at * 1000), idx))
        amix.append("[s%d]" % idx)
    if len(amix) > 1:
        fc.append("%samix=inputs=%d:normalize=0:duration=longest,atrim=0:%.4f[aout]" % ("".join(amix), len(amix), dur))
    else:
        fc.append("[a0]atrim=0:%.4f[aout]" % dur)
    cmd = [FF, "-y", "-hide_banner", "-loglevel", "error"] + inputs + ["-filter_complex", ";".join(fc), "-map", "[vout]", "-map", "[aout]",
            "-t", "%.4f" % dur] + VENC + AENC + [out]
    run(cmd)
    return out, dur


def main():
    import edl
    os.makedirs(WORK, exist_ok=True)
    os.makedirs(OUT, exist_ok=True)
    draft = "--draft" in sys.argv
    name = "修仙_宣传片"
    full_edl, music_fn = edl.EDL, edl.music
    if "--short" in sys.argv:
        full_edl, music_fn, name = edl.SHORT, edl.music_short, "修仙_宣传片_精华版"
    lo, hi = 0, len(full_edl)
    for a in sys.argv[1:]:
        if a.startswith("--only="):
            lo, hi = [int(x) for x in a[7:].split("-")]
        if a.startswith("--out="):
            name = a[6:]
    items = full_edl[lo:hi]
    segs = []
    t = 0.0
    marks = []
    spans = []          # (png, 起, 长, 淡入, 淡出)
    marks_t = {}
    for i, it in enumerate(items):
        p, d = render_seg(i, it)
        segs.append(p)
        if "mark" in it:
            marks_t[it["mark"]] = t
        if "cap" in it:
            c = it["cap"]
            png = _png("cap", list(c), lambda q: titles.caption(c[0], c[1] if len(c) > 1 else "", q, seal=c[2] if len(c) > 2 else "", pos=c[3] if len(c) > 3 else "bl"))
            at = it.get("cap_at", 0.3)
            spans.append((png, t + at, it.get("cap_len", max(d - at - 0.3, 1.0)), 0.3, 0.3))
        if "tag" in it:
            png = _png("tag", it["tag"], lambda q: titles.tag(it["tag"], q))
            spans.append((png, t + 0.1, it.get("tag_len", d - 0.2), 0.2, 0.2))
        label = it.get("clip") or ("[卡] " + str(it.get("card", it.get("line", ""))))
        marks.append((t, d, label))
        t += d
    total = t
    with open(os.path.join(WORK, "timeline.txt"), "w", encoding="utf-8") as f:
        for (a, d, label) in marks:
            f.write("%7.2f  %5.2f  %s\n" % (a, d, label))
        f.write("total %.2f\n" % total)
    lst = os.path.join(WORK, "concat.txt")
    with open(lst, "w", encoding="utf-8") as f:
        for p in segs:
            f.write("file '%s'\n" % p.replace("\\", "/"))
    joined = os.path.join(WORK, "joined.mkv")
    run([FF, "-y", "-hide_banner", "-loglevel", "error", "-f", "concat", "-safe", "0", "-i", lst, "-c", "copy", joined])
    # 跨段字幕（按时间线叠在接好的画面上）
    inputs = ["-i", joined]
    fc = []
    vcur = "0:v"
    n_in = 1
    for (png, t0, ln, fin, fout) in spans:
        ln = min(ln, total - t0 - 0.05)
        if ln <= 0.3:
            continue
        inputs += ["-loop", "1", "-framerate", str(FPS), "-t", "%.3f" % ln, "-itsoffset", "%.3f" % t0, "-i", png]
        fc.append("[%d:v]format=rgba,fade=t=in:st=%.3f:d=%.3f:alpha=1,fade=t=out:st=%.3f:d=%.3f:alpha=1[c%d]" % (n_in, t0, fin, t0 + ln - fout, fout, n_in))
        fc.append("[%s][c%d]overlay=0:0:eof_action=pass:enable='between(t,%.3f,%.3f)'[v%d]" % (vcur, n_in, t0, t0 + ln, n_in))
        vcur = "v%d" % n_in
        n_in += 1
    # 背景音乐
    mus = []
    music = music_fn(marks_t, total) if (lo, hi) == (0, len(full_edl)) else []
    n_mus0 = n_in
    for k, mu in enumerate(music):
        # {"file": "bgm/hub.mp3", "at": 成片时刻, "in": 曲内起点, "dur": 用多长, "vol": 音量, "fi": 淡入, "fo": 淡出}
        inputs += ["-ss", "%.3f" % mu.get("in", 0.0), "-t", "%.3f" % mu["dur"], "-i", os.path.join(AUDIO, mu["file"])]
        d = mu["dur"]
        fc.append("[%d:a]aresample=48000,aformat=channel_layouts=stereo,volume=%.3f,afade=t=in:st=0:d=%.3f,afade=t=out:st=%.3f:d=%.3f,adelay=%d:all=1[m%d]"
                  % (n_mus0 + k, mu.get("vol", 0.6), mu.get("fi", 0.5), max(d - mu.get("fo", 1.0), 0), mu.get("fo", 1.0), int(mu["at"] * 1000), k))
        mus.append("[m%d]" % k)
    if mus:
        fc.append("%samix=inputs=%d:normalize=0:duration=longest,apad=whole_dur=%.3f,atrim=0:%.3f[mus]" % ("".join(mus), len(mus), total, total))
        # 原声响的地方把音乐压一点（侧链），再合在一起
        fc.append("[0:a]asplit=2[sfx1][sfx2]")
        fc.append("[mus][sfx1]sidechaincompress=threshold=0.06:ratio=2.5:attack=15:release=350[musd]")
        fc.append("[sfx2][musd]amix=inputs=2:normalize=0:duration=first,loudnorm=I=-15:TP=-1.2:LRA=11[aout]")
    else:
        fc.append("[0:a]loudnorm=I=-15:TP=-1.2:LRA=11[aout]")
    final = os.path.join(OUT, name + ("_草稿" if draft else "") + ".mp4")
    venc = ["-c:v", "libx264", "-preset", "veryfast" if draft else "medium", "-crf", "20" if draft else "17", "-pix_fmt", "yuv420p",
            "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709", "-movflags", "+faststart"]
    run([FF, "-y", "-hide_banner", "-loglevel", "error"] + inputs + ["-filter_complex", ";".join(fc), "-map", ("[%s]" % vcur) if vcur != "0:v" else "0:v", "-map", "[aout]"]
        + venc + ["-c:a", "aac", "-b:a", "320k", "-ar", "48000", "-t", "%.3f" % total, final])
    print("ok %s  %.1fs  %.1f MB" % (final, total, os.path.getsize(final) / 1e6))
    if titles.missing:
        print("毛笔字体缺字（落到后备字体）：", "".join(sorted(titles.missing)))


main()
