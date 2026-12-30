"""只读学院首飞探针的窗口日志或回环试玩服报告，逐轮保留峰值，避免小样本平均掉首次事件。"""

import argparse
import importlib.util
import sys
import json
import math
import re
from pathlib import Path


def require(condition, note):
    if not condition:
        raise ValueError(note)


def route_with_links():
    # 原探针只给超过 60 毫秒的链接报签名，学院首飞实测 8～25 毫秒。复用其源码表与命名逻辑，
    # 仅在隔离路线记录程序序号，等两段取样结束才拼签名，不同步查询驱动或逐个发送请求。
    path = Path(__file__).resolve().parents[1] / "web_probe" / "route_probe.py"
    spec = importlib.util.spec_from_file_location("pf127_base", path)
    route = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(route)
    start = "P.linkProgram = function (p) { M.prog++; M.links++;"
    post = "window.__pfRoutePost = r => {"
    require(route.HOOK.count(start) == route.HOOK.count(post) == 1, "原路线注入点已变化")
    route.HOOK = route.HOOK.replace(start, "const pending127=new Map(); let column127; " + start + """
      if (window.__pf127stat?.prev) pending127.set(M.links, () => name(p));
    """).replace(post, post + """
      if (r.seg==='boot' && r.fields) column127=r.fields.indexOf('links');
      if (r.seg==='pf127.flight' && r.trace && column127>=0) {
        const end=window.__pf127stat.prev.links;
        const count=r.trace.reduce((n,row)=>n+row[column127],0);
        r.link_names=Array.from({length:count},(_,i)=>pending127.get(end-count+i+1)?.() || '');
      }
      if (r.seg==='pf127.flight' || r.seg==='done') pending127.clear();
    """)
    return route


def capture(path):
    text = path.read_text(encoding="utf-8-sig")
    if text.lstrip().startswith("{"):
        doc = json.loads(text)
        require(doc["status"] == "ok" and not doc.get("events"), "采集失败或页面异常")
        require(not any("SCRIPT ERROR" in str(s) or "ERROR:" in str(s) for s in doc["logs"]), "引擎报错")
        return doc["segs"]
    require(not re.search(r"SCRIPT ERROR|ERROR:", text), "引擎报错")
    # Godot 可能加日志前后缀，解析首个完整 JSON 对象，截断或缺段一律拒收。
    return [json.JSONDecoder().raw_decode(m[1])[0]
            for m in re.finditer(r"PFROUTE \S+ (\{[^\r\n]+)", text)]


def inspect(rows):
    require([s["seg"] for s in rows] == ["boot", "pf127.idle", "pf127.flight", "done"], "缺段或重复")
    boot, idle, flight, done = rows
    require(done["ok"], done.get("reason", "起飞失败"))
    if boot["web"]:
        require(all(r["page"]["lost"] == 0 and r["page"]["vis"] == "visible" for r in rows), "网页采集无效")
    print({k: boot[k] for k in ("web", "win", "scale3d", "realm", "hero", "audio_prefetch", "bank_original", "load_ms")})
    for segment in (idle, flight):
        trace = [dict(zip(boot["fields"], row, strict=True)) for row in segment["trace"]]
        frames = segment["frames"]
        require(len(trace) == frames["n"] > 0, "样本数不符")
        fts = sorted(r["ms"] for r in trace)
        require(frames["max"] == fts[-1] and frames["p95"] == fts[math.ceil(len(fts)*.95) - 1], "帧时分位不符")
        require(all(abs(r["ms"] - r["update_ms"] - r["submit_ms"] - r["rest_ms"]) < .04 for r in trace),
                "帧阶段不闭合")
        by_phase = {}
        elapsed = 0.0
        previous = segment["bank_before"]
        # 保留无签名的旧日志。若新探针漏掉一个程序，拒绝把后续签名错配到前一帧。
        names = segment.get("link_names")
        if names is not None:
            require(len(names) == sum(row["links"] for row in trace) and all(names), "程序签名与链接数不符")
        cursor = 0
        for i, row in enumerate(trace):
            phase = boot["phases"][row["phase"]]
            by_phase.setdefault(phase, []).append(row["ms"])
            if row["bank"] != previous or row["links"] or row["link_ms"] or i == segment["worst"]:
                print("  %4d %7.2f ms %s" % (i, elapsed, phase), row)
            if names is not None and row["links"]:
                for name in names[cursor:cursor + row["links"]]:
                    print("    程序", name)
                cursor += row["links"]
            elapsed += row["ms"]
            previous = row["bank"]
        require(previous == segment["bank_after"], "音效缓存状态不符")
        require(segment["phase_counts"] == {k: len(v) for k, v in by_phase.items()}, "阶段样本数不符")
        require(fts[-1] == trace[segment["worst"]]["ms"], "峰值定位不符")
        if segment is idle:
            require(set(by_phase) == {"idle"} and elapsed >= 1180, "静止样本无效")
        else:
            require(list(by_phase) == ["crouch", "blast", "rise", "fly"] and len(by_phase["blast"]) == 1
                    and segment["rise_m"] >= .5 and elapsed >= 1980, "首飞不完整")
            require(previous == 7 and (not boot["audio_prefetch"] or segment["bank_before"] == 7), "音效未全部取到")
        print(segment["seg"], frames, "输入分发 ms", segment["input_ms"], "各阶段峰值",
              {k: max(v) for k, v in by_phase.items()})
    # 一次起飞中的链接、首次加载和节点增长只作为定位线索，不能据同帧出现签收根因。
    print("首飞峰值减静止峰值 ms", round(flight["frames"]["max"] - idle["frames"]["max"], 2))


if __name__ == "__main__":
    # 只在显式 --route 时启动原路线。普通日志分析不会触碰设备、服务器或通用探针。
    if sys.argv[1:2] == ["--route"]:
        del sys.argv[1]
        raise SystemExit(route_with_links().main())
    parser = argparse.ArgumentParser(description=__doc__, epilog="采集首飞程序签名用 --route 加原 route_probe.py 参数")
    parser.add_argument("logs", type=Path, nargs="+")
    for log in parser.parse_args().logs:
        print(log)
        inspect(capture(log))
