"""万仙乱斗：录各枚可玩传承的出招片段（brawl_rec.gd），分 N 个隐藏窗口并行跑，最后合成 scripts/brawl/brawl_clips.res。
用法：python -I _tasks/brawl/run_rec.py [--n=4] [--ids=a,b,c]
"""
import os, re, subprocess, sys, time

PROJ = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
RUN = os.path.join(PROJ, "_tasks", "trailer", "run_hidden.py")
GODOT = r"D:\ugc-ai\tools\godot\Godot_v4.7.2-stable_win64_console.exe"


def opt(args, k, d=""):
    for a in args:
        if a.startswith(k + "="):
            return a.split("=", 1)[1]
    return d


def playable_ids():
    """名录里能装配的：scripts/inherit/<id>/def_<id>.gd 存在的 + 化龙 + 金刚佛掌"""
    src = open(os.path.join(PROJ, "scripts", "inherit", "inherit_defs.gd"), encoding="utf-8").read()
    ids = re.findall(r'\{"id":\s*"([a-z_0-9]+)"', src)
    out = []
    for i in ids:
        if i in ("hualong", "jingang_fozhang") or os.path.exists(os.path.join(PROJ, "scripts", "inherit", i, "def_%s.gd" % i)):
            out.append(i)
    return out


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    args = sys.argv[1:]
    n = int(opt(args, "--n", "4"))
    ids = opt(args, "--ids", "")
    heroes = opt(args, "--heroes", "")      # 2026-12-03 第二轮：英雄本身的招（一位英雄一个窗口）；只给 --heroes 不给 --ids 时不重录传承
    ids = ids.split(",") if ids else ([] if heroes else playable_ids())
    print("录 %d 枚：%s · 英雄 %s" % (len(ids), ",".join(ids), heroes))
    os.makedirs(os.path.join(PROJ, "_shots", "brawl"), exist_ok=True)
    jobs = []
    for gi, g in enumerate([ids[i::n] for i in range(n)]):
        if g:
            jobs.append(("g%d" % gi, "--rec-ids=" + ",".join(g)))
    for h in [x for x in heroes.split(",") if x]:
        jobs.append(("h_" + h, "--rec-heroes=" + h))
    procs = []
    t0 = time.time()
    for tag, sel in jobs:
        log = os.path.join(PROJ, "_shots", "brawl_rec_" + tag)
        a = [sys.executable, "-I", RUN, PROJ, log, "--resolution", "640x360", "--",
             "--brawl-rec", sel, "--rec-tag=" + tag, "--rec-out=res://_shots/brawl/clips_%s.res" % tag]
        procs.append((tag, log, subprocess.Popen(a, stdout=subprocess.DEVNULL)))
        time.sleep(1.5)
    for tag, log, p in procs:
        p.wait()
    errs = 0
    for tag, log, p in procs:
        out = open(log + "_out.txt", encoding="utf-8", errors="replace").read()
        err = open(log + "_err.txt", encoding="utf-8", errors="replace").read()
        for ln in out.splitlines():
            if ln.startswith("[brawl-rec]") and ("RESULT" in ln or "存" in ln or "录了" in ln or "跳过" in ln or "吃不下" in ln or "hero:" in ln):
                print(tag, ln)
        e = re.findall(r"SCRIPT ERROR[^\n]*\n[^\n]*", out + "\n" + err)
        errs += len(e)
        seen = set()
        for x in e:
            if x not in seen:
                seen.add(x)
                print("   ", tag, x.replace("\n", " | ")[:300])
    print("录完 %.0f 秒，SCRIPT ERROR %d 条" % (time.time() - t0, errs))
    r = subprocess.run([GODOT, "--headless", "--path", PROJ, "--script", "res://_tasks/brawl/merge_clips.gd"],
                       capture_output=True, text=True, encoding="utf-8", errors="replace")
    for ln in r.stdout.splitlines():
        if ln.startswith("[merge]"):
            print(ln)


main()
