"""离线核对 PF-107 同页双时钟与四图十二机位。退出码 0 过线，1 超限，2 无效，3 仅历史比较。"""
import argparse
import json
import math
from pathlib import Path
import re

# 两张撤离图不能在房间里直接返厅。冻结现行分组，避免只跑前一页就被算成完整路线。
GROUPS = (("city", "nyc", "sfgate"), ("tokyo_tower",))
VIEWS = ("near", "mid", "far")
BAD_LOG = re.compile(r"SCRIPT ERROR|(?:^|\n)\s*(?:ERROR:|FATAL\b)|(?:人工|手动)(?:干预|介入|操作|重试)|manual[ _-]?(?:retry|intervention)", re.I)


def check(ok, reason):
    if not ok:
        raise ValueError(reason)


def number(x):
    return type(x) in (float, int) and math.isfinite(x)


def clean(row, label):
    # 自动重试的普通告警允许保留，失败后的手动重试和明确标无效的记录不能恢复资格。
    check(row.get("valid", True) is True and row.get("ok", True) is True and not row.get("failed_seg")
          and not any(BAD_LOG.search(str(row.get(k, ""))) for k in ("reason", "note", "notes"))
          and not any(v for k, v in row.items() if re.search("manual|interven|人工|手动", k, re.I)),
          label + " 有失败或人工介入标记")


def page_state(page):
    check(page["vis"] == "visible" and page["lost"] == 0, "页面隐藏或丢失上下文")
    pk = json.JSONDecoder().raw_decode(page["pk"])[0]
    check(pk["fail"] == 0 and pk["mode"] in ("parallel", "scissor")
          and pk["khr"] is (pk["mode"] == "parallel"), "着色器失败或绘图模式异常")
    check(type(page["links"]) is int and page["links"] >= 0 and number(page["link_ms"]) and page["link_ms"] >= 0,
          "链接计数异常")
    return pk["mode"]


def sample(a, b, view):
    seg, f = b["seg"], b["frames"]
    duration = round(b["t_ms"] - a["t_ms"], 2)
    lo, hi = a["page_ms"], b["page_ms"]
    # 页面整数毫秒与引擎十分之一毫秒各允许末位取整。返厅前另有切图等待，不作机位长度推断。
    check(duration >= 5999.9 and hi - lo >= 5999, seg + " 不足六秒")
    n, over = f["n"], f["over100"]
    check(type(n) is int and n > 0 and type(over) is int and 0 <= over <= n
          and all(number(f[k]) for k in ("fps", "p50", "p95", "p99", "max"))
          and f["fps"] > 0 and 0 < f["p50"] <= f["p95"] <= f["p99"] <= f["max"]
          and (f["max"] >= 100 if over else f["max"] <= 100), seg + " 帧分布异常")
    if not view:
        return
    # 帧数量与取整帧率也需容得下这些帧。两端允许跨一帧，避免把短诊断的帧表配到六秒时间戳上。
    check(1000 * n / (f["fps"] + 0.05) <= duration + f["max"] + 1
          and (f["fps"] <= 0.05 or 1000 * n / (f["fps"] - 0.05) + f["max"] + 1 >= 6000),
          seg + " 帧率、帧数与计时窗口不符")
    check(len(b["eye"]) == 3 and all(map(number, b["eye"])) and number(b["scale3d"]) and b["scale3d"] > 0,
          seg + " 机位异常")
    # 最慢帧可能跨越上一个报告边界。保留原始相对值，不夹到零或事后丢掉这帧。
    peak = None
    if "peak_index" in f or "peak_ago_ms" in f:
        ago, idx = f["peak_ago_ms"], f["peak_index"]
        check(number(ago) and 0 <= ago <= duration + 0.2 and type(idx) is int and 0 <= idx < n, seg + " 峰值位置异常")
        peak = {"index": idx, "start_ms": round(duration - ago - f["max"], 2), "end_ms": round(duration - ago, 2)}
    # KHR 并行时首查 LINK_STATUS 可能比 linkProgram 晚一个窗口，不能将两种记录逐条配对。
    status = lost = None
    if "view_links" in b or "view_links_dropped" in b:
        records, lost = b["view_links"], b["view_links_dropped"]
        check(isinstance(records, list) and len(records) <= 24 and type(lost) is int and lost >= 0
              and (not lost or len(records) == 24), seg + " 链接状态丢弃数异常")
        status, prev = [], lo
        for r in records:
            t = r["page_ms"]
            check(number(t) and prev <= t <= hi and number(r["ms"]) and r["ms"] >= 0
                  and isinstance(r["material"], str) and r["material"], seg + " 状态查询越界")
            status.append(dict(at_ms=t-lo, ms=r["ms"], material=r["material"]))
            prev = t
    return dict(seg=seg, group=b["group"], elapsed_ms=duration, scale3d=b["scale3d"], eye=b["eye"],
                frames=f, peak=peak, link_program=b["page"]["links"]-a["page"]["links"],
                link_ms=b["page"]["link_ms"]-a["page"]["link_ms"], link_status=status, dropped=lost)


def analyze(data):
    clean(data, "路线")
    check(data["status"] == "ok" and data["events"] == [] and data["target"] in ("edge", "phone")
          and data["site"] and data["pck_bytes"] > 0, "状态、事件或站点异常")
    for _, line in data["logs"]:
        check(not BAD_LOG.search(line), "异常日志 " + line[:160])
    check(data["beats"] and len(data["args"]) == 2, "缺心跳或缺页")
    for beat in data["beats"]:
        clean(beat, "心跳")
        page_state(beat["snap"])
    pages, out, hubs = [{}, {}], [], []
    for row in data["segs"]:
        g, name = row["group"], row["seg"]
        clean(row, name)
        check(type(g) is int and 0 <= g < 2 and name not in pages[g], "页号不合法或重复段 " + name)
        pages[g][name] = row
    modes = []
    for i, (maps, flags, rows) in enumerate(zip(GROUPS, data["args"], pages, strict=True)):
        # 回报可能先后抵达，用预期段名及两个时钟还原，不能仅依赖 HTTP 到达顺序。
        order = ["boot", "hub"]
        for m in maps:
            order.extend([m+".enter1", *(m+"."+v for v in VIEWS)])
            if m not in ("sfgate", "tokyo_tower"):
                order.append(m+".back1")
        order.append("done")
        check(set(rows) == set(order), f"第 {i+1} 页多段或少段 {sorted(set(rows)^set(order))}")
        boot = rows["boot"]
        expected = ["--e01-on", "--", "--max-lv", "--quality=none", "--map-route="+",".join(maps),
                    "--mr-rounds=1", "--mr-secs=6", "--mr-reveal"]
        check(flags == expected and boot["args"] == flags[2:] and boot["room"] and boot["web"] and boot["mobile"]
              and boot["device"]["inner"][0] > boot["device"]["inner"][1] > 0 and rows["done"]["ok"] is True,
              "非标准横屏房间或非六秒揭幕路线")
        modes.append(page_state(boot["page"]))
        check(all(number(boot[k]) and boot[k] >= 0 for k in ("t_ms", "page_ms")), "启动时间异常")
        for left, right in zip(order, order[1:]):
            a, b = rows[left], rows[right]
            check(page_state(b["page"]) == modes[-1] and all(number(b[k]) and b[k] >= a[k] for k in ("t_ms", "page_ms"))
                  and all(b["page"][k] >= a["page"][k] for k in ("links", "link_ms")), "时钟或计数回退 " + right)
            if right.endswith(".enter1"):
                check(b["ok"] is True and number(b["total_ms"]) and b["total_ms"] > 0, "入图失败 " + right)
            elif right == "hub" or right.endswith(".back1"):
                sample(a, b, False)
                hubs.append(dict(group=i, seg=right, frames=b["frames"]))
            elif right != "done":
                out.append(sample(a, b, True))
    layout = {(r["peak"] is not None, r["link_status"] is not None) for r in out}
    check(len(out) == 12 and len(layout) == 1, "机位或诊断字段不完整")
    formal = layout == {(True, True)}
    bad = [r["seg"] for r in out if r["frames"]["over100"]]
    return dict(site=data["site"], pck_bytes=data["pck_bytes"], target=data["target"], modes=modes,
                formal=formal, views_pass_100=(not bad if formal else None), over100_views=bad,
                hub_and_returns=hubs, views=out)


def invalid_number(text):
    # 标准 JSON 不允许非有限数，不能让异常的帧时间穿过比较后再破坏输出。
    raise ValueError("非法数值 " + text)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("files", nargs="+", type=Path)
    parser.add_argument("--json", action="store_true", help="保留完整材质、机位与大厅帧分布")
    opts = parser.parse_args()
    reports, code = [], 0
    for path in opts.files:
        try:
            r = analyze(json.loads(path.read_bytes(), parse_constant=invalid_number))
            status = 3 if not r["formal"] else int(not r["views_pass_100"])
        except (ValueError, TypeError, KeyError, IndexError, AttributeError, OverflowError, OSError) as exc:
            r, status = {"error": str(exc)}, 2
        reports.append(dict(file=str(path), status=status, **r))
        code = 2 if 2 in (status, code) else max(status, code)
        if not opts.json:
            print(path.name, ("十二机位过线", "有超限机位", "无效", "历史比较，不判过线")[status],
                  r.get("error", r.get("over100_views")))
            for v in r.get("views", []):
                f = v["frames"]
                print(v["seg"], "最长", f["max"], "超100", f["over100"], "峰末毫秒", (v["peak"] or {}).get("end_ms"),
                      "linkProgram", v["link_program"], "LINK_STATUS(相对毫秒,耗时)",
                      None if v["link_status"] is None else [(x["at_ms"], x["ms"]) for x in v["link_status"]],
                      "丢弃", v["dropped"])
    if opts.json:
        print(json.dumps(reports, ensure_ascii=False, allow_nan=False, indent=2))
    return code


if __name__ == "__main__":
    raise SystemExit(main())
