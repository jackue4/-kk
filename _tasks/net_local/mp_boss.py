"""世界首领对账：两边看到的位置、气血、招式差多少。用法：python -X utf8 mp_boss.py artifacts/mp-1230/<轮次>"""
import bisect, json, math, sys
from pathlib import Path
out = Path(sys.argv[1])
ev = {c: [json.loads(x.split("EV ", 1)[1]) for x in (out / f"{c}.log").read_text(encoding="utf-8", errors="replace").splitlines() if x.startswith("EV ")] for c in "ab"}
pct = lambda v, q: sorted(v)[min(len(v) - 1, int(len(v) * q))]
def track(c, k): return [(e["t"], e["v"], e.get("hp")) for e in ev[c] if e["k"] == k]
A, B = track("a", "boss_pos"), track("b", "boss_pos")
print("首领采样", len(A), len(B))
ts = [x[0] for x in B]
gap, hp = [], []
for t, p, h in A:
    i = bisect.bisect_left(ts, t)
    c = [B[j] for j in (i - 1, i) if 0 <= j < len(B) and abs(B[j][0] - t) < 250]
    if c:
        n = min(c, key=lambda x: abs(x[0] - t))
        gap.append(math.dist(p, n[1])); hp.append(abs(h - n[2]) / max(A[0][2], 1) * 100)
if gap:
    print(f"同一时刻首领位置差 中位 {pct(gap,.5):.2f} 米 / 95% {pct(gap,.95):.2f} / 最大 {max(gap):.2f}；气血差 中位 {pct(hp,.5):.2f}% / 95% {pct(hp,.95):.2f}%")
for c in "ab":
    st = track(c, "boss_state"); acts = track(c, "boss_st"); h = track(c, "boss_hp"); me = track(c, "me_hp")
    lost = sum(max(0, a[1] - b[1]) for a, b in zip(me, me[1:]))
    print(c, "导演状态", [s[1] for s in st], "出招切换", len(acts), "首领血", (h[0][1], h[-1][1]) if h else None, "回升次数", sum(1 for a, b in zip(h, h[1:]) if b[1] > a[1] + 1), "本人掉血合计", round(lost, 1))
