"""对账：甲自己走过的路线，和乙屏幕上看到的甲，差多少米、晚多少毫秒、动作和气血一不一致。

用法：python -X utf8 mp_track.py artifacts/mp-1230/<轮次>      读两边日志里 play_case.gd 打的 TRK 行
"""
import bisect
import json
import math
from pathlib import Path
import sys

out = Path(sys.argv[1])
rows = {p.stem: [json.loads(x.split("TRK ", 1)[1]) for x in p.read_text(encoding="utf-8", errors="replace").splitlines() if x.startswith("TRK ")]
        for p in out.glob("*.log") if p.stem != "server"}


def at(track, t):
    """按时刻在自己的路线上取点。"""
    i = bisect.bisect_left(track, t, key=lambda r: r["t"])
    if not 0 < i < len(track):
        return None
    a, b = track[i - 1], track[i]
    if b["t"] - a["t"] > 600:
        return None
    k = (t - a["t"]) / max(b["t"] - a["t"], 1)
    return [x + (y - x) * k for x, y in zip(a["p"], b["p"])]


# 联机画面里别人按「道友N」显示，对不上本机代号。两个人对账时，看到的那一个就是对方。
if len(rows) == 2:
    x, y = rows
    for me, him in ((x, y), (y, x)):
        for r in rows[me]:
            if len(r.get("o", {})) == 1:
                r["o"] = {him: next(iter(r["o"].values()))}

pct = lambda v, q: sorted(v)[min(len(v) - 1, int(len(v) * q))]
for who, mine in rows.items():
    for eye, seen in rows.items():
        if eye == who:
            continue
        pts = [(r["t"], *r["o"][who]) for r in seen if who in r.get("o", {})]
        alone = sum(1 for r in seen if who not in r.get("o", {}))
        if len(pts) < 10:
            print(f"{eye} 看 {who}：只看到 {len(pts)} 次，没看到 {alone} 次")
            continue
        best = None
        for lag in range(0, 1001, 20):
            e = [math.dist(q, p[1]) for p in pts if (q := at(mine, p[0] - lag))]
            if len(e) > 10 and (best is None or sum(e) / len(e) < best[1]):
                best = (lag, sum(e) / len(e), e)
        raw = [math.dist(q, p[1]) for p in pts if (q := at(mine, p[0]))]
        if not best or not raw:
            print(f"{eye} 看 {who}：两边没有重叠时段")
            continue
        jump = [math.dist(a[1], b[1]) for a, b in zip(pts, pts[1:]) if b[0] - a[0] < 250]
        hp = [abs(p[2] - mine[min(bisect.bisect_left(mine, p[0] - best[0], key=lambda r: r["t"]), len(mine) - 1)]["hp"]) for p in pts if p[2] >= 0]
        print(f"{eye} 看 {who}：看到 {len(pts)} 次、缺 {alone} 次；画面晚 {best[0]} 毫秒；同一时刻差 中位 {pct(raw, .5):.2f} 米 / 95% {pct(raw, .95):.2f}；"
              f"扣掉延迟后差 中位 {pct(best[2], .5):.2f} / 95% {pct(best[2], .95):.2f} / 最大 {max(best[2]):.2f}；单步最大 {max(jump, default=0):.1f} 米；"
              f"动作见过 {len({p[3] for p in pts})} 种（本人 {len({r['pose'] for r in mine})} 种）；气血差中位 {pct(hp, .5) if hp else '-'}")
