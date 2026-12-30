"""PF-82 离线读数。默认校验 pf82_route，逐段详情加 --stages。手机多页路线用 --route 单独读取。"""
import argparse
import hashlib
import json
import re
from collections import Counter
from itertools import groupby
from math import isfinite
from pathlib import Path
from statistics import median


# 固定整行与字段单位，避免前半截合法、后半截丢失时把缺失数误判成 0。
LINE = re.compile(
    r"PF82 STAGE (\S+)｜([^｜]+)｜t=(\d+) ms 帧 (\d+)｜静态 ([\d.]+) 峰值 ([\d.]+) MB"
    r"｜贴图 ([\d.]+) 缓冲 ([\d.]+) 显存 ([\d.]+) MB｜节点 (\d+) 对象 (\d+) 资源 (\d+) 孤儿 (-?\d+)"
    r"｜留住材质 (-?\d+)｜wasm ([\d.]+) MB GL程序 (\d+) 链接 (\d+)"
)
KEYS = "t_ms frame static_mib peak_mib tex_mib buf_mib video_mib nodes objects resources orphans keep wasm_mib prog links".split()
OLD = "--pf82-baseline"


def check(ok, msg):
    if not ok:
        raise ValueError(msg)


def parse(row, prev):
    m = LINE.fullmatch(row["raw"].strip())
    check(m, f"行 {row['n']} 缺字段或网页计数不可用")
    env, step, *vals = m.groups()
    out = dict(zip(KEYS, (float(x) if "." in x else int(x) for x in vals), strict=True))
    out.update(env=env, step=step, at_ms=row["at_ms"], raf=row["raf"],
               js_mib=None if row["js_bytes"] is None else round(row["js_bytes"] / 1048576, 3))
    # 引擎会先把 wasm 容量保留两位再输出一位，允许两次舍入。GL 取自同一闭包，必须逐个相等。
    check(row["wasm_bytes"] and abs(out["wasm_mib"] - row["wasm_bytes"] / 1048576) <= .061
          and out["prog"] == row["prog"] and out["links"] == row["links"], f"{step} 网页计数不符")
    if not out["static_mib"] and not out["peak_mib"]:
        out["static_mib"] = out["peak_mib"] = None
    if prev:
        check(all(out[k] >= prev[k] for k in ("t_ms", "frame", "at_ms", "links", "wasm_mib")), f"{step} 顺序异常")
        out["delta"] = {k: round(out[k] - prev[k], 3) for k in KEYS
                        if out[k] is not None and prev[k] is not None and min(out[k], prev[k]) >= 0}
    return out


def sequence(rows, flags, logs):
    # 首次预热先以 hall 进场，再切学院环境。仅按真实特效列表校验，英雄批次每次可以合并多项。
    check(rows and (rows[0]["env"], rows[0]["step"]) == ("hall", "开始"), "缺 hall 开始")
    end = next((i for i, s in enumerate(rows) if s["step"] == "收尾"), 0)
    check(end and all(s["env"] == "academy" for s in rows[1:end+1])
          and all(s["env"] == "hall-bg" for s in rows[end+1:]), "学院收尾缺失或混入其他场景")
    steps = [s["step"] for s in rows]
    check(re.fullmatch(r"着色器文件 \d+ 个", steps[2]), "着色器文件数缺失")
    fx = [s for s in steps if s.startswith("特效 ")]
    check(fx and fx == [f"特效 {i+1}/{len(fx)}" for i in range(len(fx))], "特效批次不完整")

    def units(tag, full):
        labels = [s for s in steps if s.startswith(tag + " ")]
        n = total = 0
        for s in labels:
            m = re.fullmatch(tag + r" (\d+)/(\d+) 项（到 .+）", s)
            check(m, "进度缺失 " + s)
            i, size = map(int, m.groups())
            check(n < i <= size and total in (0, size), "进度异常 " + s)
            n, total = i, size
        if full:
            check(n and n == total, tag + " 未完整")
        return labels

    hero = units("英雄招式", True)
    check(steps[:end+1] == ["开始", "音效", steps[2], "藏着的部件和皮肤", "兵刃和法术弹",
                            *fx, "文字", *hero, "英雄招式", "环视", "收尾"], "学院阶段不完整")
    bg = steps[end+1:]
    enabled = "--pf11d-nobg" not in flags and (OLD in flags or ("--pf93-bg-warm" in flags and "--low-mem" not in flags))
    if bg:
        final = bg[-1] in ("后台完成", "后台中止")
        check(enabled and bg == ["后台开始", *units("后台", bg[-1] == "后台完成"), *([bg[-1]] if final else [])],
              "后台与开关或顺序不符")
        status = bg[-1] if final else "采样结束时仍在后台"
    elif enabled:
        status = "未观察到后台开始"
    elif "--pf11d-nobg" in flags:
        status = "全量前台"
    else:
        check(any("主城后台补建关闭" in text for _, text in logs), "缺后台关闭日志")
        status = "后台关闭"
    return rows[:end+1], status


def analyze(d, details=False):
    check(d["status"] == "ok" and not d["events"] and not any("SCRIPT ERROR" in l for _, l in d["logs"]), "运行失败或有异常")
    check(len(d["segs"]) == 3 and len(d["args"]) == 1, "需要同页零轮数据")
    by = {s["seg"]: s for s in d["segs"]}
    boot, hub, done = segs = [by[s] for s in ("boot", "hub", "done")]
    check(boot["room"] and boot["web"] and done["ok"] and hub["frames"]["n"] > 0, "未完成联机学院采样")
    flags = d["args"][0]
    check(flags[flags.index("--")+1:] == boot["args"] and "--pf82-stages" in flags
          and "--mr-rounds=0" in flags and "--map-route=city" in flags, "参数未生效")
    secs, = [float(f.split("=")[1]) for f in flags if f.startswith("--mr-secs=")]
    check(secs > 0 and hub["t_ms"] - boot["t_ms"] >= secs * 1000, "大厅静置不足")
    src = boot["pf82_source"]
    for key in ("index.html", "index.js", "index.wasm", "index.pck", "content_manifest.json"):
        check(re.fullmatch("[a-f0-9]{64}", src[key]), "缺少散列 " + key)
    device = boot["device"]
    model = d.get("phone", {}).get("model")
    check(d["target"] == "edge" or (d["target"] == "phone" and model == "SHARK PRS-A0"), "非指定机型")
    # 参数除 PF-82 外完全相同才能归为一组，避免 E-01、视口、低内存档或强制前台混入。
    key = [src, d["target"], model, [f for f in flags if f != OLD],
           [boot[k] for k in ("mobile", "renderer", "adapter", "view", "win", "scale3d")],
           [device[k] for k in ("ua", "dpr", "inner", "canvas")], hub["scale3d"]]
    rows = []
    for seg in segs:
        p = seg["pf82"]
        check(not p["hidden"] and seg["group"] == 0, "页面隐藏或换页")
        for r in p["rows"]:
            check(r["n"] == len(rows) + 1, "阶段丢失或重复")
            rows.append(parse(r, rows[-1] if rows else None))
        check(len(rows) == p["seen"], "回包阶段数不符")
    fg, status = sequence(rows, flags, d["logs"])
    start, end = fg[0], fg[-1]
    check(end["t_ms"] <= boot["engine_ms"] and end["links"] > 0, "开机早于收尾或未捕获链接")
    samples = [s["page"] for s in segs] + [s["snap"] for s in d["beats"]]
    check(all(s["vis"] == "visible" and s["lost"] == 0 for s in samples), "后台页或 WebGL 丢失")
    # 心跳只覆盖浏览器数据，不用它估算引擎的显存。首尾是 boot 和 hub，含起头约 2 秒稳定期。
    beats = sorted((s for s in d["beats"] if boot["page_ms"] < s["page_ms"] < hub["page_ms"]), key=lambda s: s["page_ms"])
    trace = [(boot["page_ms"], boot["page"]), *((s["page_ms"], s["snap"]) for s in beats), (hub["page_ms"], hub["page"])]
    gap = max(b[0] - a[0] for a, b in zip(trace, trace[1:]))
    measures = {"boot_page_ms": boot["page_ms"], "warm_ms": end["t_ms"] - start["t_ms"],
                "shader_ms": fg[2]["delta"]["t_ms"], "links_added": end["links"] - start["links"],
                "boot_links": boot["page"]["links"], "fg_prog_max": max(x["prog"] for x in fg),
                "fg_video_max_mib": max(x["video_mib"] for x in fg), "fg_static_peak_mib": end["peak_mib"],
                "fg_raf_max_ms": max((x["raf"]["max_ms"] for x in fg[1:] if x["raf"]), default=None),
                "idle_p95_ms": hub["frames"]["p95"], "idle_max_ms": hub["frames"]["max"],
                "idle_video_mib": hub["video_mb"], "idle_static_mib": hub["static_mb"] or None}
    for k in ("wasm_mb", "js_mb", "prog", "links"):
        values = [s[k] for _, s in trace]
        label = k.replace("_mb", "_mib")
        measures.update({"boot_"+label:values[0], "idle_"+label:values[-1],
                         "sampled_max_"+label:None if None in values else max(values),
                         "idle_delta_"+label:None if None in values else round(values[-1] - values[0], 3)})
    report = {"mode":"baseline" if OLD in flags else "current", "seconds":secs, "stages":len(rows),
              "background":status, "shader_files":fg[2]["step"], "keep_end":end["keep"], "idle_beats":len(beats),
              "max_beat_gap_ms":gap, "metrics":measures, "full_window":secs >= 300 and gap <= 20000
              and status in ("后台完成", "后台关闭", "全量前台")}
    if details:
        report["rows"] = rows
        report["idle"] = [[ms, s["wasm_mb"], s["js_mb"], s["prog"], s["links"]] for ms, s in trace]
    return key, report


def compare(paths, details):
    runs, seen, key = [], set(), None
    for p in paths:
        try:
            b = p.read_bytes()
            digest = hashlib.sha256(b).digest()
            check(digest not in seen, "重复样本")
            seen.add(digest)
            sample, report = analyze(json.loads(b), details)
            check(key is None or key == sample, "包、设备、视口或参数不一致")
            key = sample
            runs.append({"file":p.name, **report})
        except (ValueError, KeyError, OSError, TypeError, IndexError) as e:
            raise SystemExit(f"{p}: {e}") from e
    out = {"conditions":key, "runs":runs}
    return pair_stats(out)


def pair_stats(out):
    # 常规与进程静置沿用同一统计口径。单组、单对及任何短窗都不能表示三对已齐。
    runs = out["runs"]
    old, new = [[r for r in runs if r["mode"] == mode] for mode in ("baseline", "current")]
    if old and new:
        # 短采样只看方向，缺失项保持空。三个独立窗口仅表示样本数够，无法确认冷启动或设备状态等价。
        delta = {}
        for k in old[0]["metrics"]:
            a, b = [[r["metrics"][k] for r in g] for g in (old, new)]
            delta[k] = None if None in a + b else round(median(b) - median(a), 3)
        out["median_current_minus_baseline"] = delta
        out["three_full_windows_each"] = min(len(old), len(new)) >= 3 and all(r["full_window"] for r in runs)
    return out


# 多页路线的心跳没有组号，页面时钟又会重置。只计算带组号的段回报，不能从心跳先后猜测所属页面。
ROUTE_METRICS = ("pss_mib", "wasm_capacity_mib", "js_heap_mib", "video_mib", "tex_mib", "buf_mib")


def route_delta(row, base):
    # 不把缺失值当零，也不拿前一页或另一进程的数据填补。
    return {k: round(row[k] - base[k], 1) if None not in (row[k], base[k]) else None for k in ROUTE_METRICS}


def route_pss(label, sample):
    # 安卓读数由各进程的 MiB 明细相加再取一位小数。布尔值、负数或无穷大不能拿来凑合计。
    def amount(v):
        return type(v) in (int, float) and isfinite(v) and v >= 0

    check(isinstance(sample, dict), f"{label} PSS 样本结构异常")
    by, value = sample.get("by"), sample.get("total_mb")
    check(isinstance(by, dict) and all(name.strip() and amount(v) for name, v in by.items()),
          f"{label} PSS 进程明细无效")
    check(amount(value) and round(sum(by.values()), 1) == value, f"{label} PSS 合计与明细不符")
    return value if by else None


def route_page(group, segs, pss):
    check(segs[0]["seg"] == "boot" and segs[0]["web"] and segs[-1]["seg"] == "done"
          and segs[-1]["ok"], f"页面 {group} 未完整结束")
    rows = []
    lobby = near = None
    for s in segs:
        name, page, mem = s["seg"], s["page"], s.get("mem", s)
        check(page["vis"] == "visible" and page["lost"] == 0 and s.get("ok", True), f"{name} 页面或切图异常")
        check(not rows or s["page_ms"] >= rows[-1]["page_ms"], f"{name} 页内时间倒退")
        # 异步读数只认采样时关联的原段。即使段名和页号都相同，也不能把后一次读数补到前一次。
        value = route_pss(f"页面 {group} {name}", s["pf82_pss"]) if "pf82_pss" in s else pss.get(name)
        row = {"seg": name, "page_ms": s["page_ms"], "pss_mib": value,
               "wasm_capacity_mib": page["wasm_mb"], "js_heap_mib": page["js_mb"],
               "video_mib": mem.get("video_mb"), "tex_mib": mem.get("tex_mb"), "buf_mib": mem.get("buf_mb"),
               "nodes": mem.get("nodes"), "objects": mem.get("objects")}
        for key in ROUTE_METRICS:
            v = row[key]
            check(v is None or (isfinite(v) and v >= 0), f"{name} 的 {key} 无效")
        # 用同页最近的大厅实采段作基准。返厅再减本次近景，才能比较实际有 PSS 的两点。
        # 热进没有 near，旧金山和东京塔可能没有 back，均保留实际缺口。
        if name == "hub":
            lobby = row
        elif re.fullmatch(r"\w+\.(?:enter\d+|near|back\d+)", name):
            check(lobby is not None, f"{name} 缺同页大厅")
            row["from_lobby"] = lobby["seg"]
            row["minus_lobby"] = route_delta(row, lobby)
            if ".enter" in name:
                near = None
            elif name.endswith(".near"):
                near = row
            else:
                if near and near["seg"].split(".")[0] == name.split(".")[0]:
                    row["minus_near"] = route_delta(row, near)
                lobby, near = row, None
        rows.append(row)
    maxima = {}
    for key in ROUTE_METRICS:
        valid = [r for r in rows if r[key] is not None]
        if valid:
            top = max(valid, key=lambda r: r[key])
            maxima[key] = {"value": top[key], "seg": top["seg"], "samples": len(valid)}
        else:
            maxima[key] = None
    return {"group": group, "sampled_max": maxima, "rows": rows}


def route_run(path):
    d = json.loads(path.read_bytes())
    check(d["target"] == "phone" and d["status"] == "ok" and not d["events"] and not d.get("errors"),
          "需要完整、无错误的手机路线")
    counts = Counter(s["seg"] for s in d["segs"])
    pss, unassigned = {}, {}
    attached = {}
    for seg in d["segs"]:
        if "pf82_pss" in seg:
            attached.setdefault(seg["seg"], []).append(seg["pf82_pss"])
    # 旧表按段名覆盖，可能只剩任意一页的大厅。两处引用同一份采样时只计一次，不能按完成顺序猜页号。
    legacy = d.get("pss", {})
    check(isinstance(legacy, dict), "PSS 汇总结构异常")
    for name, sample in legacy.items():
        check(isinstance(sample, dict), f"{name} PSS 样本结构异常")
        if not sample.get("by") and name not in attached:
            continue  # 无段内字段的旧报告沿用缺测口径。
        value = route_pss(name, sample)
        copies = attached.get(name, [])
        if copies:
            if sample in copies:
                continue
            # 只有部分同名段带字段时，剩余汇总仍可能属于缺测段，只能列为未分配。
            check(len(copies) < counts[name], f"{name} PSS 汇总与所有段内样本冲突")
        if value is not None:
            (pss if counts[name] == 1 else unassigned)[name] = value
    pages = []
    for group, items in groupby(d["segs"], key=lambda s: s["group"]):
        check(group == len(pages), "页面编号缺失或交错")
        pages.append(route_page(group, list(items), pss))
    check(pages and len(pages) == len(d["args"]), "页面数量不符")
    return {"file": str(path), "site": d["site"], "started": d["started"], "phone": d["phone"]["model"],
            "unassigned_pss_mib": unassigned, "pages": pages,
            **({"attached_pss_segments": sum(map(len, attached.values()))} if attached else {})}


def routes(paths):
    runs = []
    for path in paths:
        try:
            runs.append(route_run(path))
        except (ValueError, KeyError, OSError, TypeError, IndexError, OverflowError) as e:
            raise SystemExit(f"{path}: {e}") from e
    # 全是旧文件时保留原说明，方便核对历史读数。
    note = ("按原段附带样本归页，旧表同名段不分配。" if any("attached_pss_segments" in r for r in runs)
            else "同名段无法归页。")
    return {"note": "单位 MiB。PSS 为段后浏览器及匹配的 WebView 进程异步合计，" + note +
                    "Wasm 为线性内存容量，JS 为已用堆，显存为引擎统计，口径重叠，不可相加。"
                    "最大值仅取本页有组号的离散段回报，不含心跳，不能当作进程峰值。空值表示未采到或无法归页。",
            "runs": runs}


def gpu_run(data, report):
    # 显卡进程采样单独归组，不能替代五分钟长稳。只接受同一页的一次完整首进与返厅。
    flags, = data["args"]
    by = {s["seg"]: s for s in data["segs"]}
    names = ["boot", "hub", "city.enter1", "city.near", "city.back1"]
    check(data["status"] == "ok" and data["target"] == "edge" and not data["events"] and not report["errors"]
          and len(data["segs"]) == len(by) and set(by) == set(names + ["done"])
          and by["done"]["ok"] and by["city.enter1"]["ok"], "路线或采样器异常")
    boot, hub, entry, near, back = [by[n] for n in names]
    check(boot["web"] and boot["room"] and flags[flags.index("--")+1:] == boot["args"]
          and {"--pf82-stages", "--mr-rounds=1", "--map-route=city", "--mr-reveal", "--mr-first-only"} <= set(flags),
          "参数未生效或未走房间首进")
    src = boot["pf82_source"]
    for key in ("index.html", "index.js", "index.wasm", "index.pck", "content_manifest.json"):
        check(re.fullmatch("[a-f0-9]{64}", src[key]), "缺少散列 " + key)
    check(all(s["group"] == 0 and not s["pf82"]["hidden"] and s["page"]["vis"] == "visible"
              and s["page"]["lost"] == 0 for s in by.values()), "页面隐藏、换页或上下文丢失")
    check(all(s["frames"]["n"] > 0 for s in (hub, near, back)), "缺少帧样本")
    # 用原始字节重新核对分窗和峰值，整窗无读数不作零值参与比较。
    windows = report["windows"]
    start = 0
    for name in names:
        w = windows[name]
        end = by[name]["pf82_host_ms"]
        valid = [(pid, size) for ms, pid, size in report["rows"] if start <= ms < end and size is not None]
        check(w["start_ms"] == start and w["end_ms"] == end and end > start and valid
              and len(valid) == w["samples"] and all(pid > 0 and size > 0 for pid, size in valid)
              and round(max(size for _, size in valid) / 1048576, 3) == w["sampled_peak_mib"], "私有内存样本异常 " + name)
        start = end
    device = boot["device"]
    key = [src, [f for f in flags if f != OLD], report["interval_ms"],
           [boot[k] for k in ("mobile", "renderer", "adapter", "view", "win", "scale3d")],
           [device[k] for k in ("ua", "dpr", "inner", "canvas")], hub["scale3d"], near["scale3d"], near["eye"]]
    return key, dict(mode="baseline" if OLD in flags else "current", boot_page_ms=boot["page_ms"],
                     enter_ms=entry["total_ms"], black_ms=entry["black_ms"], near_frames=near["frames"],
                     enter_links=entry["page"]["links"] - hub["page"]["links"],
                     near_links=near["page"]["links"] - entry["page"]["links"], windows=windows)


def gpu_idle_run(data, report):
    # 零轮仍须过原有阶段、参数、五份摘要、可见性、心跳和后台判据，不把首进或空白网页算成大厅。
    key, result = analyze(data)
    flags, = data["args"]
    check(data["target"] == "edge" and not report["errors"] and not any("ERROR:" in l for _, l in data["logs"])
          and [s for s in flags if s.startswith("--mr-")] == ["--mr-rounds=0", "--mr-secs=%g" % result["seconds"]]
          and set(report["windows"]) == {"boot", "hub"} and report["interval_ms"] == 100,
          "需要 pf82_gpu --idle 的完整 Edge 零轮原件")
    by = {s["seg"]: s for s in data["segs"]}
    rows, windows = report["rows"], report["windows"]
    check(all(type(ms) is int and ms >= 0 and (size is None or
              (type(pid) is int and pid > 0 and type(size) is int and size > 0)) for ms, pid, size in rows)
          and all(b[0] > a[0] for a, b in zip(rows, rows[1:])), "采样行或系统时钟异常")
    # 两端盲区也参与复核。显卡进程启动前没有读数，单列首点；首点之后空行、进程切换或跨两周期不计完整。
    start = 0
    for name in ("boot", "hub"):
        end, w = by[name]["pf82_host_ms"], windows[name]
        part = [row for row in rows if start <= row[0] < end]
        valid = [row for row in part if row[2] is not None]
        check(valid and type(end) is int, "没有有效私有内存样本 " + name)
        times = [start, *(r[0] for r in valid), end]
        peak = max(valid, key=lambda r: r[2])
        check(w == dict(start_ms=start, end_ms=end, samples=len(valid), missing=len(part)-len(valid),
                        max_gap_ms=max(b-a for a, b in zip(times, times[1:])), pids=sorted({r[1] for r in valid}),
                        sampled_peak_mib=round(peak[2]/1048576, 3), peak_ms=peak[0], last_mib=round(valid[-1][2]/1048576, 3)),
              "私有内存原始行与窗口不符 " + name)
        start = end
    # map_route 在 boot 后默认先等两秒。只拿实际采到的首末点算增长，末点后不外推，也不拿退出时的行补满五分钟。
    boot, hub = windows["boot"], windows["hub"]
    stamps = [ms for ms, _, size in rows if ms < end and size is not None]
    gap = max(b-a for a, b in zip(stamps, stamps[1:] + [end]))
    idle = [(ms, size) for ms, _, size in rows if boot["end_ms"] + 2000 <= ms < end and size is not None]
    span = idle[-1][0] - idle[0][0] if idle else 0
    first, last = (idle[0][1], idle[-1][1]) if len(idle) > 1 else (None, None)
    continuous = not (boot["missing"] or hub["missing"]) and len(set(boot["pids"] + hub["pids"])) == 1 and gap <= 200
    # 同机收包时钟与页面、游戏时钟不能互相补时，避免把上报延迟计成静置。
    page_ms = by["hub"]["page_ms"] - by["boot"]["page_ms"] - 2000
    engine_ms = round(by["hub"]["t_ms"] - by["boot"]["t_ms"] - 2000, 1)
    result.update(windows=windows, first_gpu_ms=stamps[0], max_after_first_gap_ms=gap, continuous=continuous,
                  boot_to_hub_ms=hub["end_ms"]-hub["start_ms"], sampled_idle_ms=span,
                  page_idle_ms=page_ms, engine_idle_ms=engine_ms,
                  full_window=result["full_window"] and continuous and min(page_ms, engine_ms, span) >= 300000)
    result["metrics"].update(gpu_boot_peak_mib=boot["sampled_peak_mib"],
                             gpu_idle_peak_mib=round(max(x[1] for x in idle)/1048576, 3) if idle else None,
                             gpu_idle_start_mib=round(first/1048576, 3) if first else None,
                             gpu_idle_end_mib=round(last/1048576, 3) if last else None,
                             gpu_idle_delta_mib=round((last-first)/1048576, 3) if continuous and first else None,
                             gpu_idle_delta_pct=round(100*(last-first)/first, 3) if continuous and first else None)
    return key + [report["interval_ms"]], result


def gpu_routes(paths, idle=False):
    runs, seen, key = [], set(), None
    launches = set()
    for path in paths:
        try:
            raw = path.read_bytes()
            report = json.loads(path.with_suffix(".gpu.json").read_bytes())
            digest = hashlib.sha256(raw).hexdigest()
            check(digest == report["route_sha256"] and digest not in seen, "路线摘要不符或重复样本")
            seen.add(digest)
            if idle:
                # 相同启动不能换文件名重复计次，即使重新排版了路线 JSON 也一样。
                launch = (report["started_unix_ms"], report["edge_pid"])
                check(launch not in launches and all(type(x) is int and x > 0 for x in launch), "重复或无效的启动")
                launches.add(launch)
            sample, result = (gpu_idle_run if idle else gpu_run)(json.loads(raw), report)
            check(key is None or key == sample, "包、参数、设备、视口或近景机位不一致")
            key = sample
            runs.append({"file":path.name, **result})
        except (ValueError, KeyError, OSError, TypeError, IndexError, OverflowError) as exc:
            raise SystemExit(f"{path}: {exc}") from exc
    out = {"conditions":key, "note":"同机收报分窗的 Edge 显卡子进程私有内存抽样峰值，单位 MiB。"
           "不能代表物理显存、游戏独占内存或采样间隙的瞬时峰值。", "runs":runs}
    if idle:
        out["note"] += "常驻取大厅起始两秒后实采首末点，首个进程样本后超过 200 毫秒判断档。三对完整仅代表数量和覆盖。"
        out["three_full_windows_each"] = False
        return pair_stats(out)
    return out


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("files", nargs="+", type=Path)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--stages", action="store_true")
    mode.add_argument("--route", action="store_true", help="按文件、页面分别汇总手机 route_probe 段采样")
    mode.add_argument("--gpu", action="store_true", help="传 pf82_gpu 首进路线原件，自动核对同名 .gpu.json")
    # 两种进程路线的覆盖要求不同，不允许在同一组里混算。
    mode.add_argument("--gpu-idle", action="store_true", help="核对 pf82_gpu --idle 零轮静置与同名 .gpu.json")
    args = parser.parse_args()
    if args.gpu or args.gpu_idle:
        result = gpu_routes(args.files, args.gpu_idle)
    else:
        result = routes(args.files) if args.route else compare(args.files, args.stages)
    print(json.dumps(result, ensure_ascii=False, indent=2))
