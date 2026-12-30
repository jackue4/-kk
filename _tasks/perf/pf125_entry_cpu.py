"""只读复核首次涩谷进场同一次回调中的字形样本，输入 trace40 等路线文件所在目录。"""
import argparse
from collections import Counter
from itertools import accumulate
import json
from pathlib import Path
import re


def inspect(path):
    route = json.loads(path.read_bytes())
    mark = next(s["page_ms"] for s in route["segs"] if s["seg"] == "city.enter1")
    # 任务结束后才会通知观察器，故跨过标记的任务可能收在后一段，不能只查进场段本身。
    windows = {(a, dt) for seg in route["segs"] for a, dt in seg["pf66"]["timing"]["longtask"]
               if a <= mark < a + dt}
    if len(windows) != 1:
        raise ValueError(f"{path.name} 未找到唯一跨进场标记的长任务")
    start, duration = windows.pop()
    raw = json.loads(path.with_suffix(".cpu.json").read_bytes())
    prof = raw["prof"]
    frames = {x["id"]: x["callFrame"] for x in prof["nodes"]}
    # 函数编号只适用于 PF-66 已定位的模板，换包时先核实入口偏移。
    callbacks = {(f["url"], f["columnNumber"]) for f in frames.values()
                 if f["functionName"] == "wasm-function[27700]"}
    if callbacks != {("wasm://wasm/096bc24a", 21401567)}:
        raise ValueError(f"{path.name} 模板不符，需重新定位函数")
    parents = {c: node["id"] for node in prof["nodes"] for c in node.get("children", [])}
    names = {i: re.sub(r"wasm-function\[(\d+)\]", r"\1", f["functionName"]) for i, f in frames.items()}
    # 结束页时与剖析时长同锚，避免把启动剖析本身的延迟错算进目标帧。
    origin = raw["end"] - (prof["endTime"] - prof["startTime"]) / 1000
    hits = Counter()
    for i, us in zip(prof["samples"], accumulate(prof["timeDeltas"]), strict=True):
        if not start <= origin + us / 1000 < start + duration:
            continue
        stack = set()
        while i:
            stack.add(names[i])
            i = parents.get(i)
        hits["samples"] += 1
        for key in ("22294", "1964", "27700", "6378", "(garbage collector)", "window.__pfRoutePost"):
            hits[key] += key in stack
        hits["joint"] += {"22294", "1964", "27700"} <= stack
    print(path.stem, mark, round(start - mark, 1), duration, dict(hits))
    return hits


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    args = parser.parse_args()
    total = Counter()
    for trace in (40, 41, 42, 43, 45, 47, 49):
        total.update(inspect(args.folder / f"trace{trace}.json"))
    print("合计", dict(total))
