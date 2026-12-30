"""给 route_probe.py --target edge --cdp-port N 打开的页面抓一段 CPU 采样，列出长帧里时间花在哪（PF-134）。

用法：先起 route_probe.py，再 python -X utf8 cpu_profile.py --port N --secs 40 [--out x.cpuprofile]
输出：把采样按 250 毫秒切片，合并成忙的区段，各列自身耗时最多的函数和调用链里的浏览器接口名。
"""
import argparse
import asyncio
from collections import Counter
import json
import sys
import time

sys.dont_write_bytecode = True
from city_web_probe import Cdp, http_json
import websockets


async def grab(port, secs):
    for _ in range(100):
        try:
            page = next(t for t in http_json(port, "/json/list") if t["type"] == "page" and "route_probe" in t["url"])
            break
        except (OSError, StopIteration):
            await asyncio.sleep(0.1)
    cdp = Cdp(await websockets.connect(page["webSocketDebuggerUrl"], max_size=None))
    await cdp.call("Profiler.enable")
    await cdp.call("Profiler.setSamplingInterval", {"interval": 2000})
    await cdp.call("Profiler.start")
    began = await cdp.ev("performance.now()")
    await asyncio.sleep(secs)
    r = await cdp.call("Profiler.stop", timeout=120)
    return began, r["result"]["profile"]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", type=int, required=True)
    ap.add_argument("--secs", type=float, default=40)
    ap.add_argument("--out", default="")
    a = ap.parse_args()
    began, prof = asyncio.run(grab(a.port, a.secs))
    if a.out:
        json.dump(prof, open(a.out, "w"))
    nodes = {n["id"]: n for n in prof["nodes"]}
    parent = {c: n["id"] for n in prof["nodes"] for c in n.get("children", [])}

    def label(i):
        f = nodes[i]["callFrame"]
        return f["functionName"] or f"匿名@{f['url'].rsplit('/', 1)[-1]}:{f['lineNumber']}:{f['columnNumber']}"

    t, slices = 0, {}
    for i, dt in zip(prof["samples"], prof["timeDeltas"]):
        t += dt
        slices.setdefault(t // 1000000, Counter())[i] += dt / 1000
    for sec in sorted(slices):
        c = slices[sec]
        busy = sum(v for i, v in c.items() if label(i) not in ("(idle)", "(program)"))
        own = Counter()
        for i, v in c.items():
            chain, j = [label(i)], i
            while j in parent and len(chain) < 4:
                j = parent[j]
                chain.append(label(j))
            own[" < ".join(chain)] += v
        print(f"{began / 1000 + sec:6.1f}s 忙 {busy:5.0f} ms  " + " ｜ ".join(f"{v:.0f} {k}" for k, v in own.most_common(3))[:420])


if __name__ == "__main__":
    main()
