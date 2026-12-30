"""PF-134 离线核对同一站点的开机及首进窗口。传入同一端的完整路线 JSON，可同时传多个独立样本。"""
import argparse
from collections import Counter, defaultdict
import hashlib
import json
import re
from math import isfinite
from pathlib import Path

OLD = "--pf134-baseline"


def check(ok, message):
    if not ok:
        raise ValueError(message)


def split_logs(logs, pages):
    # 原探针未给日志标组号。仅在时钟回绕次数与整页数一致、各页都未越界时按回绕推断，不用全局时间排序。
    groups = [[]]
    for stamp, text in logs:
        if groups[-1] and stamp < groups[-1][-1][0]:
            groups.append([])
        groups[-1].append((stamp, text))
    if len(groups) != len(pages) or any(rows and rows[-1][0] > pages[i]["done"]["page_ms"]
                                        for i, rows in enumerate(groups)):
        return [None] * len(pages)
    return groups


def pss(sample):
    if not sample or not sample.get("by"):
        return None
    vals = sample["by"].values()
    check(all(type(n) in (float, int) and isfinite(n) and n >= 0 for n in vals)
          and round(sum(vals), 1) == sample["total_mb"], "PSS 明细与合计不符")
    return sample["total_mb"]


def pk(page):
    if not page.get("pk"):
        return {}
    return json.JSONDecoder().raw_decode(page["pk"])[0]


def window(start, end, logs):
    a, b = start["page"], end["page"]
    pa, pb = pk(a), pk(b)
    lo, hi = start["page_ms"], end["page_ms"]
    duration = round(end["t_ms"] - start["t_ms"], 2)
    frames = end["frames"]
    check(frames["n"] > 0 and 0 <= frames["over100"] <= frames["n"] and
          0 < frames["p50"] <= frames["p95"] <= frames["p99"] <= frames["max"], "帧样本异常")
    check(hi > lo and duration > 0 and b["links"] >= a["links"] and b["link_ms"] >= a["link_ms"], "时钟或链接倒退")
    # 只关联报告边界之间的慢链接，整数时钟恰落边界时无法分辨，不归给任一帧。
    slow = None if logs is None else [[stamp, stamp - lo, text] for stamp, text in logs
                                     if lo < stamp < hi and text.startswith("GLSLOW ")]
    # 首尾按 process_frame 切换，最后一次跨界卡顿可能落在计帧外。用已取整的 FPS 反推已记帧总长，单独列出。
    check(frames["fps"] > 0, "无有效帧率")
    out = dict(seg=end["seg"], page_ms=[lo, hi], elapsed_ms=duration, frames=frames,
               recorded_span_est_ms=round(1000 * frames["n"] / frames["fps"], 1),
               links=b["links"] - a["links"], link_ms=b["link_ms"] - a["link_ms"], glslow=slow,
               scale=end["scale3d"], mode=pb.get("mode"), pk_lv=end.get("pk_lv"))
    # 手机 scissor 不走并行队列，统计里的零不能当作没有同步耗时。
    if pa.get("mode") == pb.get("mode") == "parallel":
        out["pk_delta"] = {k: round(pb[k] - pa[k], 3) for k in ("made", "ready", "sync", "syncMs", "hid")}
    if end["seg"] != "hub":
        out.update(enter_ms=start["total_ms"], black_ms=start["black_ms"], eye=end["eye"],
                   nodes_delta=end["nodes"] - start["mem"]["nodes"], draws=end["draws"], prims=end["prims"])
    return out


def run(data):
    check(data["status"] == "ok" and not data["events"] and
          not any("SCRIPT ERROR" in text for _, text in data["logs"]), "路线异常")
    check(all(r["snap"]["vis"] == "visible" and not r["snap"]["lost"] for r in data["beats"]),
          "心跳出现后台状态或上下文丢失")
    pages = [{} for _ in data["args"]]
    counts = Counter(s["seg"] for s in data["segs"])
    check(pages and len(pages) == counts["boot"] == counts["done"], "页面缺失")
    for s in data["segs"]:
        group, name, page = s["group"], s["seg"], s["page"]
        check(0 <= group < len(pages) and name not in pages[group] and s.get("ok", True), "重复段或未完成 " + name)
        check(page["vis"] == "visible" and not page["lost"], "页面不可见或图形上下文丢失")
        pages[group][name] = s
    hints = split_logs(data["logs"], pages)
    # 内容包超时后仍可能收到完成报告。保留真实采样用于诊断，但显式标脏整轮，防止拿重试后的总时长当干净对照。
    errors = [[stamp, text] for stamp, text in data["logs"] if "ERROR:" in text]
    baseline = OLD in data["args"][0]
    key = [data["site"], data["pck_bytes"], data["target"], data.get("phone", {}).get("model")]
    result = []
    # 多页同名段会被原 pss 表覆盖，不能将最后一次收到的大厅读数填到第一页。
    legacy = data.get("pss", {})
    # 同名大厅在两页各采一次，只有旧原件无法确定归属时才把聚合值放在未分配项。
    per_page = data.get("pss_by_group", {})
    unknown = {k: pss(v) for k, v in legacy.items() if counts[k] != 1 and not per_page}
    for i, (flags, rows) in enumerate(zip(data["args"], pages)):
        boot, done = rows["boot"], rows["done"]
        current_pss = per_page.get(str(i), {})
        device = boot["device"]
        check(boot["web"] and boot["room"] and done["ok"] and device["inner"][0] > device["inner"][1]
              and flags[flags.index("--")+1:] == boot["args"] and (OLD in flags) == baseline, "页面与参数不符")
        maps, = [f.split("=")[1].split(",") for f in flags if f.startswith("--map-route=")]
        secs, = [float(f.split("=")[1]) for f in flags if f.startswith("--mr-secs=")]
        check("--mr-rounds=1" in flags and secs > 0, "只核对单轮首进")
        key.append([[f for f in flags if f != OLD], [device[k] for k in ("ua", "inner", "canvas", "dpr")],
                    [boot[k] for k in ("mobile", "renderer", "adapter", "view", "win", "scale3d")]])
        # 不重排原件。以段名取首尾，按游戏和页内两个时钟核对，不以 HTTP 线程的到达顺序判定。
        pairs = [("boot", "hub")] + [(m + ".enter1", m + ".near") for m in maps]
        values = []
        previous = boot
        for left, right in pairs:
            start, end = rows[left], rows[right]
            check(all(previous[k] <= start[k] < end[k] <= done[k] for k in ("page_ms", "t_ms")), "组内时间异常")
            item = window(start, end, hints[i])
            check(item["elapsed_ms"] + 0.1 >= secs * 1000, "采样窗口不足")
            item["first_6s"] = "--mr-reveal" in flags and secs == 6
            item["pss_mib"] = pss(end.get("pf82_pss", current_pss.get(right, legacy.get(right) if counts[right] == 1 else None)))
            values.append(item)
            previous = end
        returns = {k: pss(v.get("pf82_pss", current_pss.get(k, legacy.get(k) if counts[k] == 1 else None)))
                   for k, v in rows.items() if k.endswith(".back1")}
        page_errors = None if hints[i] is None else [[t, msg] for t, msg in hints[i] if "ERROR:" in msg]
        result.append(dict(group=i, boot_page_ms=boot["page_ms"], windows=values, page_errors=page_errors,
                           return_pss_mib=returns, logs_inferred=hints[i] is not None))
    return key, dict(baseline=baseline, log_errors=errors, pages=result, unassigned_pss_mib=unknown)


def verify_run(data, report, seen_pages):
    # 默认比较仍可查看失败后重试的原件。验收应先核两页和全部阶段，再看开启组的六个首窗。
    check(data["target"] in ("edge", "phone") and data["site"] and data["pck_bytes"] > 0, "缺少端或站点信息")
    check(len(data["args"]) == 2 and data["logs"] and data["beats"], "应有两页完整路线、日志和心跳")
    check(not report["log_errors"] and not any(
        re.search(r"\berror\b|\bretr(?:y|ied|ies)\b|重试|超时|人工干预|手动介入", text, re.I)
        for _, text in data["logs"]), "有报错、超时或重试记录")
    for item in [data, *data["segs"]]:
        check(item.get("valid", True) is True and not any(item.get(k) for k in (
            "failed_seg", "retry", "retried", "retries", "manual_retry", "intervention", "manual_intervention")),
            "有无效段、重试或人工干预")
    # 只改开关字段不能把开启页变成基线。原联机入口分别打印两次大厅和四次进图预热完成日志。
    warm = tuple(sum(line.startswith(tag) for _, line in data["logs"])
                 for tag in ("[warm] hall：预热 ", "[warm] ex：预热 "))
    check(warm == ((0, 0) if report["baseline"] else (2, 4)), "预热实报与回退开关不符")
    maps = []
    versions = []
    for i, (flags, page) in enumerate(zip(data["args"], report["pages"])):
        by = {s["seg"]: s for s in data["segs"] if s["group"] == i}
        args = by["boot"]["args"]
        check(flags.count("--") == 1 and args.count(OLD) == flags.count(OLD) == int(report["baseline"])
              and args.count("--mr-reveal") == 1 and args.count("--mr-rounds=1") == 1
              and sum(a.startswith("--mr-rounds=") for a in args) == 1
              and sum(a.startswith("--mr-secs=") for a in args) == 1
              and all(w["first_6s"] for w in page["windows"]), "需从揭幕开始六秒，开关必须在游戏参数中且唯一")
        ids, = [arg.split("=", 1)[1].split(",") for arg in args if arg.startswith("--map-route=")]
        maps.extend(ids)
        check(ids[-1] in ("sfgate", "tokyo_tower"), "每页须以需要重开的地图收尾")
        stages = ["boot", "hub"]
        for name in ids:
            stages.extend([name + ".enter1", name + ".near"])
            if "--mr-first-only" not in args:
                stages.extend([name + ".mid", name + ".far"])
            if name not in ("sfgate", "tokyo_tower"):
                stages.append(name + ".back1")
        stages.append("done")
        check(set(by) == set(stages), f"第 {i} 页缺段或多段 {sorted(set(by) ^ set(stages))}")
        # 手机的 done 可能先于 far 到达，用两个采样时钟核顺序。复制页面或只重排 JSON 不能算新样本。
        clock = tuple((by[k]["page_ms"], by[k]["t_ms"]) for k in stages)
        check(all(a[0] <= b[0] and a[1] <= b[1] for a, b in zip(clock, clock[1:])), "段时钟倒退")
        check(clock not in seen_pages, "重复采样页")
        seen_pages.add(clock)
        resources = by["boot"]["device"]["res"]
        pck, = [r["bytes"] for r in resources if r["n"] == "index.pck"]
        wasm, = [r["bytes"] for r in resources if r["n"] == "index.wasm"]
        check(pck == data["pck_bytes"] and wasm > 0, "首包实测字节与站点不符")
        versions.append((pck, wasm, pk(by["boot"]["page"]).get("mode"), "--mr-first-only" in args))
        for w in page["windows"]:
            # 页内时钟只保留整数毫秒，给取整边界留 1 ms。不能要求由取整 FPS 反算的帧总长等于六秒。
            check(w["page_ms"][1] - w["page_ms"][0] >= 5999, "页面首窗不足六秒")
            f = w["frames"]
            check(type(f["n"]) is int and type(f["over100"]) is int
                  and all(isfinite(f[k]) for k in ("max", "fps"))
                  and (w["seg"] == "hub" or (by[w["seg"].split(".")[0] + ".enter1"]["ok"]
                                             and w["black_ms"] >= 0 and w["enter_ms"] > 0)), "首窗统计不完整")
            if data["target"] == "phone":
                check((w["pss_mib"] or 0) > 0, f"第 {i} 页 {w['seg']} 缺少独立 PSS")
    check(sorted(maps) == ["city", "nyc", "sfgate", "tokyo_tower"], "四图须各完整出现一次")
    check(versions[0] == versions[1], "两页包体、引擎、编译或机位采样模式不符")
    return versions[0]


def verdict(runs, target):
    # 基线的长帧用于对照。原始超百计数比一位小数的最大值精确，两者任一越线均不能通过。
    need = 3 if target == "edge" else 1
    counts = Counter("baseline" if r["baseline"] else "enabled" for r in runs)
    missing = {name: max(0, need - counts[name]) for name in ("baseline", "enabled")}
    excess = [dict(file=r["file"], group=p["group"], seg=w["seg"], max_ms=w["frames"]["max"],
                   over100=w["frames"]["over100"])
              for r in runs if not r["baseline"] for p in r["pages"] for w in p["windows"]
              if w["frames"]["over100"] or w["frames"]["max"] > 100]
    return dict(passed=not any(missing.values()) and not excess, required_each=need,
                baseline=counts["baseline"], enabled=counts["enabled"], missing=missing,
                enabled_over100=excess, scope="仅核本端两页大厅和四图揭幕首窗。未记录的人工操作无法从原件排除。")


def compare(paths, verify=False):
    seen_pages, version = set(), None
    key, runs, seen = None, [], set()
    views, levels = defaultdict(set), defaultdict(set)
    for path in paths:
        raw = path.read_bytes()
        digest = hashlib.sha256(raw).hexdigest()
        check(digest not in seen, "重复路线原件")
        seen.add(digest)
        try:
            data = json.loads(raw)
            sample, report = run(data)
            if verify:
                current = verify_run(data, report, seen_pages)
                check(version is None or current == version, "实测首包、引擎大小、编译或机位采样模式混用")
                version = current
        except (ValueError, KeyError, TypeError, IndexError, AttributeError) as exc:
            raise ValueError(f"{path.name} 原件异常 {exc}") from exc
        check(key is None or key == sample, "站点名、包体、平台、启动参数或窗口不一致，请分开核对")
        key = sample
        for page in report["pages"]:
            for w in page["windows"]:
                label = f"{page['group']}/{w['seg']}"
                views[label].add(tuple(w.get("eye", [])))
                levels[label].add((w["scale"], w["pk_lv"]))
        runs.append(dict(file=path.name, **report))
    result = dict(no_logged_errors=all(not r["log_errors"] for r in runs), conditions=key, runs=runs,
                different_views=[k for k, v in views.items() if len(v) > 1],
                different_levels=[k for k, v in levels.items() if len(v) > 1],
                note="first_6s 表示从揭幕开始请求六秒窗口，首尾以帧为界。GLSLOW 依页时钟回绕推断，列页时刻、距窗口起点毫秒和原文。空值表示不可归页。"
                     "PSS 为浏览器进程组段后异步抽样。站点名和字节数相同不能证明包哈希一致。")

    if verify:
        result = {"verification": verdict(runs, key[2]), **result}
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("files", nargs="+", type=Path)
    parser.add_argument("--verify", action="store_true", help="严格核验同端独立原件，PC 改前改后各至少三轮，手机各至少一轮")
    args = parser.parse_args()
    try:
        result = compare(args.files, args.verify)
        print(json.dumps(result, ensure_ascii=False, indent=2))
        if args.verify and not result["verification"]["passed"]:
            raise SystemExit(1)
    except (ValueError, KeyError, TypeError, IndexError, OSError) as exc:
        raise SystemExit(f"核对失败 {exc}") from exc
