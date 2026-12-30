"""PF-66 定向复验。build 只构建一个新模拟站点，check 只读一份 route_probe.py 结果。"""
import argparse
import hashlib
import importlib.util
import json
import math
from pathlib import Path
import sys

TASKS = Path(__file__).resolve().parents[1]
PROBES = {
    "cut": ("pf110_web_cut.gd", "city,nyc", "--dk-tier=2 --mr-settle=1"),
    "quality": ("pf115_web.gd", "city,nyc", "--pf115-web"),
    "play": ("pf123_web.gd", "city", "--pf123-web --pf123-play"),
}
# 对照 pf110_web_cut.gd 固定事件与桌面金样。换楼表须先复核，不能从待验日志本身提取期望值。
GOLD = {
    "city": ([63, 114, 259, 619, 750, 141, 515, 516, 709, 560, 29, 1],
             [12, 1936, 754582507, 222527148, 246778579, 1796113385]),
    "nyc": ([1968, 1965, 1962, 1957, 1950, 1683, 1928, 1805, 1310, 1534, 843, 545],
            [12, 2715, 172545780, 644655499, 3894298964, 3433150462]),
}


def require(ok, what):
    if not ok:
        raise ValueError(what)


def install(project, probe):
    # 验证快照的路径和内容，拒绝链接、同文件和陈旧基类，以免写到源入口或误把探针继承成自己。
    stage = project / "_tasks/sim_test"
    entry, base = stage / "map_route.gd", stage / (probe[:5] + "_base.gd")
    source = TASKS / "sim_test/map_route.gd"
    require(entry.resolve() == entry and entry.stat().st_nlink == 1 and not entry.samefile(source)
            and not base.exists() and not base.is_symlink()
            and entry.read_bytes() == source.read_bytes(), "快照入口异常或基类已存在")
    wrapper = project / "_tasks/perf" / probe
    head = b'extends "res://_tasks/sim_test/map_route.gd"'
    raw = wrapper.read_bytes()
    require(raw == (TASKS / "perf" / probe).read_bytes() and raw.splitlines()[0] == head, "探针或继承入口有变化")
    base.write_bytes(entry.read_bytes().replace(b"\r\n", b"\n").replace(b"\n", b"\r\n"))
    entry.write_bytes(raw.replace(head, head.replace(b"map_route.gd", base.name.encode()), 1)
                      .replace(b"\r\n", b"\n").replace(b"\n", b"\r\n"))


def build(args):
    # 继续由统一构建处理互斥、目标目录、模板、补丁和整包门禁。同步动作改变时禁止退化为普通站点。
    spec = importlib.util.spec_from_file_location("pf66_sim", TASKS / "sim_test/build_sim.py")
    sim = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(sim)
    probe, maps, flags = PROBES[args.mode]
    original, installed = sim.run, False

    def run(command, *extra):
        nonlocal installed
        if installed:
            require(command[0] != "robocopy", "重复同步会覆盖定向入口")
            return original(command, *extra)
        require(command[:3] == ["robocopy", sim.GAME, sim.PROJECT], "统一快照构建顺序已变")
        original(command, *extra)
        install(sim.PROJECT, probe)
        installed = True

    sim.run = run
    saved = sys.argv
    try:
        sys.argv = [str(sim.HERE / "build_sim.py"), "--with-probe", "--out", str(args.out)]
        if args.godot:
            sys.argv.extend(["--godot", str(args.godot)])
        code = sim.main()
    finally:
        sys.argv, sim.run = saved, original
    if code:
        return code
    require(installed, "专用入口未挂接")
    print(f'只测不发。route_probe.py --target edge --site "{args.out}" --maps {maps} '
          f'--rounds 1 --secs 1 --gltime --args="{flags}" --out <新结果.json>')
    return 0


def nonnegative(*values):
    # 原始计时是同一只单调钟的整数微秒差。短同步段可为零，不要求所有机器都按百微秒取整。
    return all(type(value) is int and value >= 0 for value in values)


def frame(sync, interval):
    return nonnegative(sync, interval) and interval > 0 and sync <= interval


def cut(rows, *, pressure=False):
    # 单轮双图完整比对，避免各图内部正确但两图交错，或漏掉测量前的机位和返厅段。
    route = ["boot", "hub"]
    # 合测只接受夹具规定的压力段。学院机位由启动参数决定，不能从报告中随意剔除多余段。
    if pressure and "--pf109c-web" in rows["boot"]["args"]:
        route.extend(("academy.near", "notice.near"))
    extra = ("dk_ready", "dk", "rest") if pressure else ()
    for city in GOLD:
        route.extend(city + "." + name for name in ("enter1", "near", "mid", "far", "cut", *extra, "back1"))
    require(list(rows) == route + ["done"], "截断路线次序")
    require(all(rows[name]["frames"]["n"] > 0 for name in route
                if name == "hub" or name.endswith((".near", ".mid", ".far", ".back1"))), "机位或返厅帧数")
    result = {}
    for city, (ids, proof) in GOLD.items():
        s = rows[city + ".cut"]
        require(s["tier"] == 2 and s["budget_us"] == 1200 and
                s["evidence"] == dict(zip("cuts forced order geometry voxels signals".split(), proof)), city + " 截断摘要")
        require([r["b"] for r in s["rows"]] == ids, city + " 楼号或次序")
        keys = ("tick_us", "cut_us")
        if pressure:
            dk = rows[city + ".dk"]
            require(dk["ok"] is True and dk["frames"]["n"] > 0 and dk["issued"] == dk["consumed"] == dk["hit"] == 600,
                    city + " 压力回放不完整")
        # 旧单测仍可复核原有摘要。合测或出现部分新增字段时必须逐栋完整，不能将缺测当成零开销。
        if pressure or "enqueue_us" in s or any("enqueue_us" in r or "enqueue_candidates" in r for r in s["rows"]):
            require("enqueue_us" in s and all("enqueue_us" in r and "enqueue_candidates" in r for r in s["rows"]),
                    city + " 入桶分项缺测")
            keys += ("enqueue_us",)
        for r in s["rows"]:
            tag = f"{city} 楼 {r['b']}"
            tail, steps = r["prep_tail_us"], r["prep_steps"]
            require(nonnegative(tail, steps, r["cut_us"], r["other_us"], r["tick_us"],
                                r["prep_total_us"], r["ticks_total_us"])
                    and r["tick_us"] == tail + r["cut_us"] + r["other_us"], tag + " 截断明细")
            # 总调度含末步，准备累计也含末步准备。两边同时扣掉末步，剩余准备不能占到截断和其它工作。
            prior = r["prep_total_us"] - tail
            previous = r["ticks_total_us"] - r["tick_us"]
            # 未完成的准备步超过自身时限才返回。只用 dk_world 的 300 微秒硬下限，避免猜测预算覆盖值。
            require(0 <= prior <= previous and (prior >= 301 * steps if steps else previous == 0),
                    tag + " 累计调度与准备不符")
            if "enqueue_us" in keys:
                # 原余项已包含入桶，短段可能取整为零。候选包含重复键，不能按新增队位计数。
                require(nonnegative(r["enqueue_us"], r["enqueue_candidates"]) and r["enqueue_us"] <= r["other_us"]
                        and r["enqueue_candidates"] > 0, tag + " 入桶明细")
        for key in keys:
            # 对齐固定十二项的向上取整分位数。超过预算的次数如实报告，不用预算代替几何验收。
            v = sorted(r[key] for r in s["rows"])
            require(v[0] >= 0 and s[key] == dict(n=12, p50=v[5], p95=v[11], max=v[-1], over=sum(t > s["budget_us"] for t in v)),
                    city + " " + key)
        result[city] = {k: s[k] for k in keys}
        if "enqueue_us" in keys:
            totals = {k: sum(r[k] for r in s["rows"]) for k in (*keys, "prep_tail_us", "other_us", "enqueue_candidates")}
            require(totals["enqueue_candidates"] >= s["evidence"]["forced"], city + " 入桶候选少于强制队位")
            totals["residual_us"] = totals.pop("other_us") - totals["enqueue_us"]
            totals["over_us"] = sum(max(0, r["tick_us"] - s["budget_us"]) for r in s["rows"])
            result[city]["totals"] = totals
        else:
            result[city]["enqueue_us"] = "缺测"
    return result


def quality(rows):
    boot, done = rows["boot"], rows["done"]
    base, auto = boot["base"], boot["auto"]
    require(0 < base <= 1 and auto in ("low", "mid", "high") and (not boot["low_mem"] or auto == "low")
            and done["checks"] == 18 and done["failures"] == [], "切档总数或自动档")
    # 直接用档位、地图和栈深推导目标，防止日志里实际值和期望值同时写错。
    phases = [("none", "", 0, 1), ("auto_down", "auto", 3, 0.65), ("low", "low", 4, 0.4),
              ("auto_resume", "auto", 4, 0.4), ("auto_up", "auto", 0, 1), ("high_first", "high", 1, 0.65),
              ("high_down", "high", 2, 0.4), ("high_up", "high", 0, 1), ("exit_down", "", 3, 0.65)]
    # 进图和返厅也属于本轮顺序约束，单独筛状态前缀会漏掉进图前就开始切档的错误。
    route = ["boot"]
    for city in GOLD:
        route.append(city + ".enter1")
        route.extend(city + ".pf115.1." + key for key in [p[0] for p in phases] + ["back"])
    require(list(rows) == route + ["done"], "切档路线次序")
    for city, near, high in (("city", 80, 230), ("nyc", 200, 380)):
        prefix = city + ".pf115.1."
        for key, selected, lv, fx in phases:
            s = rows[prefix + key]
            target = auto if selected == "auto" else selected
            down = key in ("auto_down", "auto_resume", "exit_down")
            scale = (0.67 if target == "low" else base) * (0.85 if down else 1)
            meters = (high if target == "high" else near) * (0.55 if down else 1)
            require(s["mode"] == int(target == "high" or (not target and city == "nyc"))
                    and frame(s["sync_us"], s["first_frame_us"]) and frame(0, s["next_frame_us"])
                    and (not boot["low_mem"] or s["glow"] is False), prefix + key + " 阴影、辉光或计时")
            require((s["quality"], s["effective"], s["pk"], s["fx"]) == (selected, target, lv, fx)
                    and s["budget_us"] == int(1800 * fx) and s["load_k"] == (fx if s["dk_bound"] else -1)
                    and s["meters"] == s["want_m"] and math.isclose(s["meters"], meters)
                    and math.isclose(s["scale"], scale, abs_tol=1e-5)
                    and math.isclose(s["want_scale"], scale, abs_tol=1e-5), prefix + key)
        b = rows[prefix + "back"]
        require(b["ready"] is True and b["released"] is True and b["quality"] == "" and b["scale_k"] == 1
                and b["scale"] == base and b["sun_exit"] == {"k": 1, "meters": near}, city + " 返厅")
    return {"states": 18, "returns": 2, "auto": auto}


def play(rows):
    s, done = rows["pf123.sword"], rows["done"]
    cold = dict.fromkeys(("kit_canghong2.gd", "cg_oath.gd", "kit_canghong3.gd"), False)
    require(done["cold"] is True and done["released"] is True and s["complete"] is True and s["released"] is True
            and s["remaining"] == 0 and rows["pf123.before"]["cached"] == s["cached"] == cold
            and s["loaded"] == dict.fromkeys(cold, True) and s["loads_us"].keys() == cold.keys(), "预热或释放")
    # 12-28 剑的终结和蓄力换了特效，下面的分组、件数和摘要还是旧样本，下次上机前要重录。
    # 对照冻结的 29 项完整提交名和原序，防止丢一个样本后重复另一个仍被计为通过。
    ids = "\n".join(r["id"] for r in s["draws"]).encode()
    require(s["groups"] == [7, 3, 1, 6, 6, 5, 1] and len(s["draws"]) == 29
            and hashlib.sha256(ids).hexdigest() == "6518a7fd67fd27b847570fae19c8163b87f6d7e2a808604d0947bba5e79509df"
            and max(r["frame_us"] for r in s["draws"]) == s["draw_peak_frame_us"], "预热提交次序或峰值")
    # 计划、每步准备和每次绘制依次等到下一帧，计时间隔包含同步工作，不能再把同步时间加一次。
    require(frame(s["plan_us"], s["plan_frame_us"]), "预热计划计时")
    counted = s["plan_frame_us"]
    for r in s["steps"] + s["draws"]:
        require(frame(r["us"], r["frame_us"]), "预热步骤或逐项绘制计时")
        counted += r["frame_us"]
        if "light_frame_us" in r:
            require(frame(0, r["light_frame_us"]), "预热补光计时")
            counted += r["light_frame_us"]
    nodes = [r for r in s["steps"] if r["k"] in ("nodes", "part")]
    require([r["count"] for r in nodes] == s["groups"]
            and sum(r["us"] for r in nodes) == s["nodes_sum_us"]
            and max(r["us"] for r in nodes) == s["nodes_peak_us"]
            and nonnegative(s["elapsed_us"]) and counted <= s["elapsed_us"], "预热步骤与累计计时")
    peaks = []
    for key in ("pf123.play1", "pf123.play2"):
        p = rows[key]
        frames = p["frames_us"]
        require(p["cleared"] is True and p["environment"] == "camera" and p["nodes"] > 0
                and 0 < p["bounds_area"] < 384 * 216 and 0 < p["age"] <= 1 and 1 <= len(frames) <= 6
                and (len(frames) == 6 or p["age"] >= 0.45) and all(frame(0, t) for t in frames)
                # 播放首帧从创建前计时，还包含把本次剑迹移入隔离视口的同步工作。
                and nonnegative(p["sync_us"], p["isolate_us"]) and p["sync_us"] + p["isolate_us"] <= frames[0]
                and max(frames) == p["peak_us"], key)
        peaks.append(p["peak_us"])
    return {"draws": 29, "warm_peak_us": s["draw_peak_frame_us"], "play_peaks_us": peaks}


def check(mode, data):
    require(data["status"] == "ok" and not data.get("errors"), "路线未完成")
    segs = data["segs"]
    rows = {s["seg"]: s for s in segs}
    require(len(rows) == len(segs) and segs[0]["seg"] == "boot" and segs[-1]["seg"] == "done", "段重复或首尾缺失")
    # 引擎和网页分别按 0.1 毫秒、1 毫秒记时。相邻段允许同刻，不能跨时钟相减。
    for clock in ("t_ms", "page_ms"):
        require(all(0 <= a[clock] <= b[clock] for a, b in zip(segs, segs[1:])), clock + " 时间倒退")
    boot = rows["boot"]
    require(boot["web"] and boot["room"] and boot["mobile"] and boot["renderer"] == "gl_compatibility", "实景入口不符")
    # 同页新增链接单列，包含同帧其它系统的工作，不能全部归因给选中探针。
    links = {}
    last = boot["page"]["links"]
    for name, s in rows.items():
        page = s["page"]
        require(s["group"] == 0 and page["lost"] == 0 and page["vis"] == "visible" and page["links"] >= last, name)
        if page["links"] > last or name.endswith(".cut") or name.startswith("pf123.play"):
            links[name] = page["links"] - last
        last = page["links"]
        if name == "done" or ".enter" in name or ".pf115." in name or name.endswith(".cut") or name.startswith(("pf123.sword", "pf123.play")):
            require(s["ok"] is True, name)
    if mode == "play":
        require(list(rows) == ["boot", "pf123.before", "pf123.sword", "pf123.play1", "pf123.play2", "done"], "播放段")
    if mode in ("cut", "pressure-cut"):
        result = cut(rows, pressure=mode == "pressure-cut")
    else:
        result = {"quality": quality, "play": play}[mode](rows)
    return {"site": data["site"], "mode": mode, "links_added": links, **result, "note": "仅验证样本完整和功能断言，性能另判"}


def verify_late_return(mode, raw):
    # 大厅返程与结束由网页异步回报，后发可能先到。只接受同页末对，禁止全局排序掩盖漏段或时钟回退。
    data = json.loads(raw.decode("utf-8-sig"))
    rows = data["segs"]
    require(mode == "pressure-cut" and len(rows) >= 2, "仅适用于破坏合测末对")
    done, back = rows[-2:]
    require(done["seg"] == "done" and back["seg"] == "nyc.back1"
            and done["group"] == back["group"] == 0, "不是同页返厅延迟到达")
    for clock in ("t_ms", "page_ms"):
        start, end = back[clock], done[clock]
        require(all(type(t) in (int, float) and math.isfinite(t) for t in (start, end))
                and 0 <= start < end, clock + " 未证明返厅先于结束")
    # 仅在内存调整索引，再走完整原门禁。保留原件指纹和收件顺序，方便复核且不生成额外报告副本。
    result = check(mode, {**data, "segs": [*rows[:-2], back, done]})
    result["late_return"] = {"sha256": hashlib.sha256(raw).hexdigest(),
                             "received": [done["seg"], back["seg"]],
                             "sampled": [back["seg"], done["seg"]]}
    return result


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    commands = cli.add_subparsers(dest="action", required=True)
    make = commands.add_parser("build")
    make.add_argument("mode", choices=PROBES)
    make.add_argument("--out", required=True, type=Path, help="artifacts/web-pf58/site_sim 下的新一级目录")
    make.add_argument("--godot", type=Path)
    read = commands.add_parser("check")
    # 合测复用已有报告，不提供额外的构建入口，避免单独核对截断时再次出包。
    read.add_argument("mode", choices=(*PROBES, "pressure-cut"))
    read.add_argument("path", type=Path)
    read.add_argument("--verify-late-return", action="store_true",
                      help="仅复核压力合测纽约返厅晚到。保留原件并用游戏与网页时钟分别确认。")
    args = cli.parse_args()
    try:
        if args.action == "build":
            return build(args)
        # 由验收人显式选择复核，默认仍按原始接收顺序检查。
        if args.verify_late_return:
            result = verify_late_return(args.mode, args.path.read_bytes())
        else:
            result = check(args.mode, json.loads(args.path.read_text(encoding="utf-8-sig")))
        print(json.dumps(result, ensure_ascii=False, allow_nan=False))
        return 0
    except (OSError, KeyError, ValueError, TypeError, IndexError, AttributeError) as exc:
        print(f"PF-66 失败 {args.mode} {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
