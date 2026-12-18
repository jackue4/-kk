"""PF-55f：对比几份 city_web_probe.py 结果（改前 / 改后、冷 / 热缓存），列出进涩谷黑场的几项关键读数。

用法（在 游戏源码/ 下）：
  python -I _tasks/perf/pf55f_web_compare.py <结果1.json>[=标签] [<结果2.json>[=标签] ...] [--gl N]

每个结果文件的每一遍（runs[i]）打一行：
  黑场 ms、黑场单帧最长、黑场内超过 100 ms 的帧数、p99、关卡 prewarm 段（「出生点与镜头」→「@关卡prewarm完成」）、
  Warm.run 段（→「@Warm.run完成」）、Warm 分项（控制台「[warm] … 预热 … ms」那一行）、页面到可玩。
带 --gl-trace 跑出来的结果再打 GL 汇总（进涩谷窗口内链接数 / 毫秒、≥100 ms 帧里 GL 占多少），--gl N 列出前 N 个长帧和签名排行。
只读 JSON，不跑游戏、不开浏览器。
"""
import json
import re
import sys


def marks_ms(ready: dict) -> dict:
    """enter_marks = [[步骤, 距触发 ms, 本步 ms], …]，取关卡 prewarm 和 Warm.run 两段。"""
    out = {}
    m = {str(x[0]): float(x[1]) for x in (ready.get("enter_marks") or []) if isinstance(x, list) and len(x) >= 2}
    if "出生点与镜头" in m and "@关卡prewarm完成" in m:
        out["prewarm_ms"] = round(m["@关卡prewarm完成"] - m["出生点与镜头"])
    if "@关卡prewarm完成" in m and "@Warm.run完成" in m:
        out["warm_ms"] = round(m["@Warm.run完成"] - m["@关卡prewarm完成"])
    pre = [v for k, v in m.items() if k.startswith("预读 ")]
    if pre:
        out["preload_end_ms"] = round(max(pre))
    return out


def warm_line(run: dict) -> str:
    for line in reversed(run.get("console_tail") or []):
        if re.search(r"\[warm\] (ex|city)：预热", line):
            return line.split("[warm]", 1)[1].strip()[:200]
    return "-"


def row(label: str, run: dict) -> list:
    pf = run.get("pfcity") or {}
    entry = pf.get("entry") or {}
    ready = pf.get("ready") or {}
    bf = entry.get("black_frames") or {}
    mk = marks_ms(ready)
    boot = pf.get("boot") or {}
    return [label, run.get("cache", "?"), run.get("status", "?"), entry.get("black_ms"), bf.get("max_ms"), bf.get("long100"),
            bf.get("p99_ms"), ready.get("load_wall_ms"), mk.get("prewarm_ms"), mk.get("warm_ms"), boot.get("page_ms"), warm_line(run)]


def fmt(v) -> str:
    if v is None:
        return "-"
    if isinstance(v, float):
        return "%.0f" % v
    return str(v)


def main() -> None:
    try:
        sys.stdout.reconfigure(encoding="utf-8")      # Windows 控制台缺省 GBK，-I 下 PYTHONIOENCODING 不生效
    except Exception:
        pass
    args = sys.argv[1:]
    n_gl = 0
    if "--gl" in args:
        i = args.index("--gl")
        n_gl = int(args[i + 1])
        del args[i:i + 2]
    if not args:
        print(__doc__)
        sys.exit(1)
    head = ["标签", "缓存", "状态", "黑场ms", "单帧最长", ">100ms帧", "p99", "load_wall", "关卡prewarm", "Warm.run", "页面到可玩", "Warm 分项"]
    rows = []
    gl_runs = []
    for spec in args:
        path, _, label = spec.partition("=")
        with open(path, encoding="utf-8") as f:
            d = json.load(f)
        for i, r in enumerate(d.get("runs", [])):
            lb = (label or path.replace("\\", "/").split("/")[-1]) + ("#%d" % i if len(d.get("runs", [])) > 1 else "")
            rows.append(row(lb, r))
            if r.get("gl"):
                gl_runs.append((lb, r["gl"]))
    print(" | ".join(head))
    for r in rows:
        print(" | ".join(fmt(v) for v in r))
    for lb, g in gl_runs:
        c = g.get("city") or {}
        b = g.get("boot") or {}
        print("\n[GL] %s：全程链接 %s 个、编译 %s 次；合计 compile %s / link %s / 慢 draw %s ms" % (
            lb, g.get("n_link"), g.get("n_compile"), *(fmt((g.get("sum") or {}).get(k)) for k in ("compile", "link", "draw_slow"))))
        print("     开机窗口：链接 %s 个 %s ms｜≥100 ms 帧 %s 个 %s ms（GL %s ms）" % (
            b.get("links"), b.get("link_ms"), b.get("long100"), b.get("long100_ms"), b.get("long100_gl_ms")))
        print("     进涩谷窗口（%s ms）：链接 %s 个 %s ms｜≥100 ms 帧 %s 个 %s ms（GL %s ms）｜最长 %s ms" % (
            c.get("span_ms"), c.get("links"), c.get("link_ms"), c.get("long100"), c.get("long100_ms"), c.get("long100_gl_ms"), c.get("worst")))
        if n_gl:
            for f in sorted(c.get("frames_long") or [], key=lambda x: -x["ms"])[:n_gl]:
                print("       +%6d ms 帧 %5d ms｜编译 %d 链接 %d 慢draw %d（%d 程序）｜前一行：%s" % (
                    f["at_ms"], f["ms"], f["compile"], f["link"], f["draw_slow"], f["n_link"], f["after"][:90]))
                for ms, sig in f["top"][:3]:
                    print("           %5d ms  %s" % (ms, sig[:150]))
            print("     签名排行（进涩谷窗口，ms / 次数 / 签名）：")
            for ms, n, sig in (c.get("by_sig") or [])[:n_gl]:
                print("       %6d ms %3d 次  %s" % (ms, n, sig[:150]))


if __name__ == "__main__":
    main()
