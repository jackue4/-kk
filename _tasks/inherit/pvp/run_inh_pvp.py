"""传承双开 PvP 实测（2026-12-02 灵阶批量；说明 .claude/skills/inherit-forge/references/framework.md 第十三节）。
同时起两个隐藏窗口（a = 用传承的人、b = 真人号），走擂台联机（端口隔离：自检模式整体 +100，再按 --pvp-port 每组错开 10×N，几组同时跑不会配错人），
等它们跑完，把两边的 [inhpvp] 行、每一步的判定、报错数（SCRIPT ERROR / Lambda capture）打出来，并写一份 _shots/inhpvp_<标签>.md。

用法（在工程根目录）：
  python -I _tasks/inherit/pvp/run_inh_pvp.py <传承 id> [--tag=标签] [--only=e,z,...] [--port=N] [--realm=5] [--gl] [--shots]
例：python -I _tasks/inherit/pvp/run_inh_pvp.py yinhun_ling
    python -I _tasks/inherit/pvp/run_inh_pvp.py zhusha_pilidan --only=look,e,e_shake --shots
剧本：_tasks/inherit/<id>/pvp_spec.gd 的 const STEPS（没有就用 inh_pvp.gd 的默认剧本）。
--gl = 手机那套渲染（gl_compatibility + --touch）；--shots = b 每一步拍一张 _shots/preview/inhpvp_<标签>_<步>.jpg（看远端画面）。
退出码：两边 RESULT 都 PASS 且 0 个 SCRIPT ERROR → 0，否则 1。
"""
import os, re, subprocess, sys, time, zlib, random

# 2026-12-02 显卡排队：这台机器是 GTX 1050 Ti，好几个会话同时双开会把显卡跑挂（DXGI_ERROR_DEVICE_HUNG）。
# 同一时间最多 SLOTS 组双开（环境变量 INH_PVP_SLOTS 可改，默认 2）；排不上就等。锁用 msvcrt 文件锁，进程退出 / 崩了系统自动放锁。
SLOTS = max(1, int(os.environ.get("INH_PVP_SLOTS", "2")))


def gpu_slot(tag):
    import msvcrt
    d = os.path.join(PROJ, "_shots", ".pvp_slots")
    os.makedirs(d, exist_ok=True)
    t0 = time.time()
    said = False
    while True:
        for i in range(SLOTS):
            f = open(os.path.join(d, "slot%d.lock" % i), "a+")
            try:
                f.seek(0)
                msvcrt.locking(f.fileno(), msvcrt.LK_NBLCK, 1)
            except OSError:
                f.close()
                continue
            if said:
                print("排到了显卡位 %d（等了 %.0f 秒）" % (i, time.time() - t0), flush=True)
            return f          # 别关：关了就放锁
        if not said:
            print("显卡位满了（同时最多 %d 组双开），排队等……" % SLOTS, flush=True)
            said = True
        time.sleep(3)

PROJ = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
RUN = os.path.join(PROJ, "_tasks", "trailer", "run_hidden.py")


def opt(args, key, default=None):
    for a in args:
        if a.startswith(key + "="):
            return a.split("=", 1)[1]
    return default


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    if len(sys.argv) < 2 or sys.argv[1].startswith("--"):
        print(__doc__)
        sys.exit(2)
    inh = sys.argv[1]
    args = sys.argv[2:]
    tag = opt(args, "--tag", inh)
    only = opt(args, "--only", "")
    port = opt(args, "--port", str(zlib.crc32(tag.encode("utf-8")) % 39 + 1))
    realm = opt(args, "--realm", "5")
    gl = "--gl" in args
    shots = "--shots" in args
    run_id = "%d%04d" % (int(time.time()), random.randint(0, 9999))
    extra = ["--pvp-rules=inh", "--pvp-inh=" + inh, "--pvp-tag=" + tag, "--pvp-run=" + run_id, "--pvp-port=" + port, "--pvp-realm=" + realm]
    if only:
        extra.append("--pvp-only=" + only)
    if shots:
        extra.append("--pvp-shots")
    slot = gpu_slot(tag)
    procs = []
    t0 = time.time()
    for role in "ab":
        log = os.path.join(PROJ, "_shots", "inhpvp_%s_%s" % (tag, role))
        res = "960x540" if (role == "b" and shots) else "640x360"      # 隐藏窗口双开时攻方帧率会掉，640×360 够用；b 拍图时给大一点
        a = [sys.executable, "-I", RUN, PROJ, log, "--resolution", res]
        if gl:
            a += ["--rendering-method", "gl_compatibility"]
        a += ["--", "--hub-shot", "--arena-duel", "--arena-net=" + role] + extra + (["--touch"] if gl else [])
        procs.append(subprocess.Popen(a, stdout=subprocess.DEVNULL))
    for p in procs:
        p.wait()
    lines = []
    total_err = 0
    ok_all = True
    for role in "ab":
        base = os.path.join(PROJ, "_shots", "inhpvp_%s_%s" % (tag, role))
        out = open(base + "_out.txt", encoding="utf-8", errors="replace").read()
        err = open(base + "_err.txt", encoding="utf-8", errors="replace").read()
        res_line = None
        for ln in out.splitlines():
            if ln.startswith("[inhpvp]") or ln.startswith("[pvp]"):
                print(role, ln)
                lines.append("%s %s" % (role, ln))
                if "RESULT" in ln and ln.startswith("[inhpvp]"):
                    res_line = ln
        n_err = len(re.findall(r"SCRIPT ERROR", out + "\n" + err))
        n_lam = len(re.findall(r"Lambda capture", out + "\n" + err))
        total_err += n_err
        print("%s 报错：SCRIPT ERROR %d 行 · Lambda capture %d 行（日志 %s_out.txt / _err.txt）" % (role, n_err, n_lam, base))
        lines.append("%s 报错：SCRIPT ERROR %d · Lambda capture %d" % (role, n_err, n_lam))
        if n_err:
            seen = set()
            for ln in (out + "\n" + err).splitlines():
                if "SCRIPT ERROR" in ln and ln not in seen:
                    seen.add(ln)
                    print("   ", ln[:260])
                    if len(seen) >= 6:
                        break
        if res_line is None or "PASS" not in res_line:
            ok_all = False
    md = os.path.join(PROJ, "_shots", "inhpvp_%s.md" % tag)
    with open(md, "w", encoding="utf-8") as f:
        f.write("# PvP 实测 %s（%s，%.0f 秒）\n\n```\n%s\n```\n" % (inh, time.strftime("%Y-%m-%d %H:%M"), time.time() - t0, "\n".join(lines)))
    ok = ok_all and total_err == 0
    print("总结：%s（报告 %s）" % ("PASS" if ok else "FAIL", md))
    sys.exit(0 if ok else 1)


main()
