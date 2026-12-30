"""只读检测涩谷联机首进。每页独立分段，绝对时间来自页面时钟；不用于真机签收。"""
import argparse
import json
from pathlib import Path
import re
import runpy


def require(ok, message):
    if not ok:
        raise ValueError(message)


def union_ms(rows):
    # 资源首尾跨度包含校验、挂载和排队。这里只取网络或读库区间并集，不能由首尾跨度声称下载耗时。
    end = elapsed = 0
    for row in sorted(rows, key=lambda r: r["start"]):
        require(0 <= row["start"] <= row["end"], "资源时序不完整")
        elapsed += max(0, row["end"] - max(end, row["start"]))
        end = max(end, row["end"])
    return round(elapsed, 2) if rows else None


def page(rows, logs, args):
    by = {s["seg"]: s for s in rows}
    boot, hub, enter, near, back = (by[k] for k in ("boot", "hub", "city.enter1", "city.near", "city.back1"))
    require([s["seg"] for s in rows[:4]] == ["boot", "hub", "city.enter1", "city.near"]
            and boot["room"] and boot["web"] and enter["ok"] and by["done"]["ok"]
            and "--mr-reveal" in args and "--mr-rounds=1" in args, "只处理揭幕后开始首窗的单进路线")
    require(all(s["page"]["vis"] == "visible" and not s["page"]["lost"] for s in rows), "非前台或丢失上下文")
    end, total = enter["page_ms"], enter["total_ms"]
    start = end - total
    require(abs(hub["page_ms"] - start) < 100, "大厅与入场时间不连续")
    within = [(t, line) for t, line in logs if start <= t <= end]

    def one(prefix):
        found = [(t, line) for t, line in within if line.startswith(prefix)]
        require(len(found) == 1, "缺少或重复标记 " + prefix)
        return found[0]

    # 同一页内用 js 的结束时点反推请求时刻；首个预读标记已经包含第一个文件。
    marks = enter["marks"]
    require(marks and all(k.startswith("预读 ") for k, v in marks)
            and all(a[1] <= b[1] for a, b in zip(marks, marks[1:])), "预读次序不明")
    building, _ = one("[city] 楼体预热 ")
    props, line = one("[city] 道具分帧")
    work = json.loads(line.split("分项微秒=", 1)[1].split("｜", 1)[0])
    warm_end, detail = one("[warm] ex：预热 ")
    warm = int(re.search(r"预热 (\d+) ms", detail)[1])
    edges = [start, start + marks[0][1], start + marks[-1][1], building, props, warm_end - warm, warm_end, end]
    require(edges == sorted(edges), "阶段倒序或重叠，不能拆账")
    names = ["请求至首预读完成", "首末预读之间", "末预读至楼体预热标记", "楼体标记至道具完成", "道具后至通用预热", "通用预热", "预热后至可操作"]
    spans = {name: round(b - a, 1) for name, a, b in zip(names, edges, edges[1:])}
    require(abs(sum(spans.values()) - total) < 0.11, "分段无法闭合")
    # 总黑场与着色器调用耗时均为旁证，和道具、图集、下载一样已落在上述区间，不再相加。
    info = json.JSONDecoder().raw_decode(enter["page"]["pk"])[0]
    result = dict(group=boot["group"], khr=info["khr"], size=enter["page"]["size"], total_ms=total,
                  black_ms=enter["black_ms"], black_peak_ms=enter["black"]["max"], stages_ms=spans,
                  props_work_ms=sum(work.values()) / 1000, atlas_ms=work["图集"] / 1000,
                  enter_links=enter["page"]["links"] - hub["page"]["links"],
                  enter_link_ms=enter["page"]["link_ms"] - hub["page"]["link_ms"],
                  near_links=near["page"]["links"] - enter["page"]["links"])
    if "pf66" in enter:
        perf = enter["pf66"]
        require(not perf["hidden"] and not perf["incomplete"], "采样无效")
        network = [r for r in perf["resources"] if r["path"].startswith("/content/")]
        reads = perf["reads"]
        require(reads and all(r["ok"] for r in reads), "缺少完整的内容缓存读记录")
        result["observed"] = dict(content_requests=len(network), body_bytes=sum(r["body"] for r in network),
                                  network_union_ms=union_ms(network), idb_reads=len(reads),
                                  idb_union_ms=union_ms(reads),
                                  last_read_to_first_mark_ms=round(edges[1] - max(r["end"] for r in reads), 1))
    if "--mr-content-trace" in args:
        probe, exit_probe = near["content_probe"], back["content_probe"]
        require(probe["ready"] and probe["refs"] > 0 and probe["static_ok"] and not probe["viewport"]
                and all(probe[k]["match"] for k in ("minimap", "boards_atlas"))
                and exit_probe["refs"] == 0 and not exit_probe["ready"], "取图或释放不符")
        result["texture_sizes"] = [probe[k]["size"] for k in ("minimap", "boards_atlas")]
        result["back_refs"] = exit_probe["refs"]
    return result


def report(data, site=None):
    require(data["status"] == "ok" and not data["events"], "无效路线 " + data["status"])
    # 原始 logs 无 group，同档重开页时 page_ms 会归零。先按每次大厅预热结束定位，再在页内按时刻找入场。
    logs = data["logs"]
    starts = [i for i, (_, line) in enumerate(logs) if line.startswith("[warm] hall：预热 ")]
    require(len(starts) == len(data["args"]), "缺页或大厅预热重复")
    starts.append(len(logs))
    pages = []
    for i, args in enumerate(data["args"]):
        if not any(arg.startswith("--map-route=city") for arg in args):
            continue
        rows = [s for s in data["segs"] if s["group"] == i]
        pages.append(page(rows, logs[starts[i]:starts[i + 1]], args))
    require(pages, "未找到涩谷首进")
    out = dict(site=data["site"], pages=pages)
    if len(pages) == 2 and len(data["args"]) == 2:
        # 无清单时只给分段，不能用组号或短时长推断冷热。内容命中与着色器热缓存也不能等同。
        require(data["args"][0] == data["args"][1]
                and all(pages[0][k] == pages[1][k] for k in ("size", "khr")), "两页条件不一致")
        if not site:
            out["cache"] = "未提供 --site，冷热未核"
            return out
        audit = runpy.run_path(str(Path(__file__).with_name("pf62_lan_read.py")))
        proof = audit["report"](data, (site / "content_manifest.json").read_bytes())
        for row, check in zip(pages, proof["pages"]):
            row.update({k: check[k] for k in ("gets", "bytes", "reads", "span_ms")})
        a, b = pages
        out["origin"] = proof["source"]["origin"]
        out["cold_minus_hot_ms"] = {key: round(a["stages_ms"][key] - val, 1) for key, val in b["stages_ms"].items()}
    return out


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("results", type=Path, nargs="+")
    parser.add_argument("--site", type=Path)
    options = parser.parse_args()
    for path in options.results:
        try:
            print(path.name, json.dumps(report(json.loads(path.read_bytes()), options.site), ensure_ascii=False, indent=2))
        except (ValueError, TypeError, KeyError, IndexError) as exc:
            raise SystemExit(f"{path}: {exc}") from exc
