"""把 cpu_profile.py --out 存下的采样按「谁占主线程」汇总（PF-182）。

用法：python -X utf8 cpu_sum.py x.cpuprofile [--from 秒 --to 秒] [--top 40]
先列每帧入口（音频回调、requestAnimationFrame、垃圾回收……）各占百分之几，再列浏览器接口和 wasm 函数的自身耗时，
最后列「某个 wasm 函数及其下属合计」。发布版 wasm 没有函数名，只能看编号，同一份 wasm 之间编号可比。
"""
import argparse
from collections import Counter
import json


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("file")
    ap.add_argument("--from", dest="a", type=float, default=0)
    ap.add_argument("--to", dest="b", type=float, default=1e9)
    ap.add_argument("--top", type=int, default=40)
    o = ap.parse_args()
    prof = json.load(open(o.file, encoding="utf-8"))
    nodes = {n["id"]: n for n in prof["nodes"]}
    parent = {c: n["id"] for n in prof["nodes"] for c in n.get("children", [])}

    def label(i):
        f = nodes[i]["callFrame"]
        return f["functionName"] or f"匿名@{f['url'].rsplit('/', 1)[-1][:24]}:{f['lineNumber']}:{f['columnNumber']}"

    names = {i: label(i) for i in nodes}
    self_ms = Counter()
    t = 0
    for i, dt in zip(prof["samples"], prof["timeDeltas"]):
        t += dt
        if o.a * 1e6 <= t <= o.b * 1e6:
            self_ms[i] += dt / 1000
    whole = sum(self_ms.values()) or 1
    top, own, total, edge = Counter(), Counter(), Counter(), Counter()
    for i, v in self_ms.items():
        chain, j = [i], i
        while j in parent:
            j = parent[j]
            chain.append(j)
        path = [names[k] for k in chain]            # 从叶子到根
        own[path[0]] += v
        head = [p for p in reversed(path) if p != "(root)"]
        top[" > ".join(head[:2])] += v
        for p in set(path):
            total[p] += v
        for k in range(len(path) - 1):
            if not path[k].startswith("wasm-function") and path[k + 1].startswith("wasm-function"):
                edge[path[k + 1] + " -> " + path[k]] += v
                break
    pc = lambda v: f"{v / whole * 100:5.1f}%"
    print("合计", round(whole), "ms")
    for title, c, n in (("入口", top, 14), ("自身", own, o.top), ("含下属", total, o.top)):
        print("==", title)
        for k, v in c.most_common(n):
            print(pc(v), k[:110])


if __name__ == "__main__":
    main()
