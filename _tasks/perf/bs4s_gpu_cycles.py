#!/usr/bin/env python3
"""单项对照按显卡周期比（高通手机，k20_route.py 跑出来的结果）。
场内脚本每换一种写法就打印一对 [perf] gpu+ 名字 / [perf] gpu- 名字 帧数；这里把这段时间里的占用 × 主频加起来除以帧数，
得到一帧花了显卡多少百万周期，再折成 442 MHz 下的毫秒。帧时间受主线程和排队影响，周期不受。
用法：python bs4s_gpu_cycles.py 结果.json [基准名=base]"""
import json
import sys
from collections import defaultdict
from pathlib import Path

run = Path(sys.argv[1])
base = sys.argv[2] if len(sys.argv) > 2 else "base"
d, g = json.loads(run.read_text(encoding="utf-8")), json.loads(run.with_suffix(".gpu.json").read_text(encoding="utf-8"))
lag = sorted(s["host_t"] - s["page_ms"] / 1000 for s in d["segs"] + d["events"] if isinstance(s, dict) and s.get("page_ms") and s.get("host_t"))[0]
steps, busy = g["steps"], g["busy"]


def mhz(t):
    v = steps[0][1] if steps else 0
    for at, m in steps:
        if at > t:
            break
        v = m
    return v


begin, order, rows, seq = {}, [], defaultdict(list), []
for at, text in d["logs"]:
    w = text.split()
    if len(w) > 2 and w[1] == "gpu+":
        begin[w[2]] = at / 1000 + lag
    elif len(w) > 3 and w[1] == "gpu-" and w[2] in begin:
        t0, t1, n = begin.pop(w[2]), at / 1000 + lag, int(w[3])
        got = [(b, mhz(t)) for t, b in busy if t0 + 0.15 <= t <= t1]
        if len(got) < 5 or n < 5:
            continue
        cyc = sum(b * m for b, m in got) / len(got) / 100 * (t1 - t0) / n
        seq.append((w[2], cyc / 442 * 1000, (t1 - t0) / n * 1000, sum(b for b, _ in got) / len(got), sum(m for _, m in got) / len(got)))

# 场面一直在变，每个写法只和紧挨着它前后的基准比；名字带 @ 的找同一后缀的基准
mid = lambda v: sorted(v)[len(v) // 2] if len(v) % 2 else sum(sorted(v)[len(v) // 2 - 1:len(v) // 2 + 1]) / 2
for i, r in enumerate(seq):
    ref = base + ("@" + r[0].split("@")[1] if "@" in r[0] else "")
    near = [next((x[1] for x in side if x[0] == ref), None) for side in (reversed(seq[:i]), seq[i + 1:])]
    near = [x for x in near if x is not None]
    if r[0] not in rows:
        order.append(r[0])
    rows[r[0]].append(r[1:] + ((r[1] - sum(near) / len(near)) if near and r[0] != ref else 0.0,))
print(f"{'写法':<18}{'毫秒@442':>9}{'差(中位)':>9}   每轮的差                      帧时间 占用 主频")
for k in order:
    r = rows[k]
    print(f"{k:<18}{mid([x[0] for x in r]):9.2f}{mid([x[4] for x in r]):+9.2f}   " + " ".join(f"{x[4]:+6.2f}" if not k.startswith(base) else f"{x[0]:6.2f}" for x in r)
          + f"   {mid([x[1] for x in r]):6.1f} {mid([x[2] for x in r]):4.0f} {mid([x[3] for x in r]):4.0f}")
