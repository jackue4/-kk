"""UI-01 全部页面自检一次跑完：每套拆成几段，几段几段并着跑（run.py 自己排队）。
用法（在 游戏源码 目录）：python -I _tasks/metro/all.py [--only gear,shop] [给 run.py 的开关：--head / --web / --size 844x390] [-- 传给脚本的参数…]
不写 --head 就是带窗口、会出图。最后只列没过的，退出码 0 = 全过。
真大厅、真对局里的手指自检 hand_test.gd 一定要窗口、一段要两分钟，不在这里面，单独跑（用法写在它开头）。"""
import subprocess, sys, time
from concurrent.futures import ThreadPoolExecutor

PARTS = {
    "hub": ["look", "act", "bare", "real"], "gear": ["look", "act", "edge", "real"], "pack": ["a", "m", "b", "c", "g"],
    "arms": ["data", "look", "act", "cut", "none"], "grow": ["text", "look", "move", "acts", "edge"],
    "shop": ["look", "buy", "blade", "order", "gate", "esc", "room"], "lo": [""], "boost": ["solo", "boost", "recal", "edge"],
    "gate": [""], "kit": [""], "ledger": ["unsure", "fail", "move", "shell"], "entry": ["dock", "page", "edge", "back", "walk"],
    "rank": ["low", "mid", "edge", "top", "act"], "magic": ["look", "act", "none", "shut"],
    "touch": ["lo", "shop", "season", "quest", "lost"],
    "break": ["shop2", "pass", "daily", "modes", "offline"], "type": ["words", "pages", "pass", "clean", "look"], "raid_look": ["items", "hp", "look"],
}


def one(job):
    name, part, opts, rest = job
    t = time.time()
    cmd = [sys.executable, "-X", "utf8", "-I", "_tasks/metro/run.py", "_tasks/metro/%s_test.gd" % name, "--secs", "170"] + opts + ["--"] + rest
    p = subprocess.run(cmd + (["--part=" + part] if part else []), capture_output=True, text=True, encoding="utf-8", errors="replace")
    return name, part, p.returncode == 0, time.time() - t, p.stdout


def main():
    sys.stdout.reconfigure(encoding="utf-8", errors="replace", line_buffering=True)      # 接管道时默认是 GBK，有的字印不出来
    a, rest = sys.argv[1:], []
    if "--" in a:
        i = a.index("--")
        a, rest = a[:i], a[i + 1:]
    only = []
    if "--only" in a:
        i = a.index("--only")
        only = a[i + 1].split(",")
        bad = [n for n in only if n not in PARTS]
        if bad:      # 名字打错了就一段都不会跑，还显示「没过 0 段」
            sys.exit("没有这几页：%s；有的是 %s" % (" ".join(bad), " ".join(PARTS)))
        del a[i:i + 2]
    jobs = [(n, p, a, rest) for n in PARTS for p in PARTS[n] if not only or n in only]
    t, bad, note, took = time.time(), [], set(), []
    with ThreadPoolExecutor(8) as ex:
        for name, part, ok, secs, out in ex.map(one, jobs):
            note |= {l for l in out.splitlines() if "大字没烘" in l}
            took += [(int(l.split()[-2]), "%s %s" % (name, part)) for l in out.splitlines() if l.startswith(("OK ", "NOT OK "))]
            if not ok:
                bad.append("%s %s" % (name, part))
                print("---- 没过：%s %s（%.0f 秒）\n%s" % (name, part, secs, "\n".join(out.splitlines()[-14:])))
    for l in sorted(note):
        print(l)
    print("最慢的几段（不算排队）：" + "，".join("%s %d 秒" % (n, s) for s, n in sorted(took, reverse=True)[:6]))
    print("%d 段，没过 %d 段 %s，用时 %.0f 秒" % (len(jobs), len(bad), bad or "", time.time() - t))
    sys.exit(1 if bad else 0)


main()
