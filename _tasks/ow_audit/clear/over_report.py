"""Summary of overhead.py tiles. python over_report.py -> raw_over.json (clusters below the standard)"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../.."))      # 默认查自己所在的工程
from clearlib import *
import glob
from collections import Counter

if __name__ == "__main__":
    F = [np.load(f, allow_pickle=True) for f in sorted(glob.glob(os.path.join(HERE, "raw_over_*.npz")))]
    S = np.concatenate([f["S"] for f in F]); cs = np.concatenate([f["cs"] for f in F]); src = np.concatenate([f["src"] for f in F]); cm = np.concatenate([f["cm"] for f in F]); ln = np.concatenate([f["ln"] for f in F]); bl = np.concatenate([f["bl"] for f in F]); nm = F[0]["names"]
    print("samples", len(S), "of", int(F[0]["N"]), {k: int((S[:, 0] == k).sum()) for k in (0, 1, 2)})
    hs, hm = cs - S[:, 3], cm - S[:, 3]
    for k, name, lim in ((0, "lanes", 6.), (1, "coast roads", 6.), (2, "paths", 2.6)):
        m = S[:, 0] == k
        for t, h in (("solid", hs), ("mesh", hm)): print(name, t, "covered", int((h[m] < 60).sum()), {("<%.1f" % q): int((h[m] < q).sum()) for q in (2.2, 2.6, 3.5, 4.5, 5.0, 5.5, 6.0)})
    rows = []
    for k, lim in ((0, 6.), (1, 6.), (2, 2.6)):
        for t, h, who in (("solid", hs, src), ("mesh", hm, np.array([(nm[i] + "|" + b) if i >= 0 else "" for i, b in zip(ln, bl)]))):
            I = np.flatnonzero((S[:, 0] == k) & (h < lim)); left = {}
            for i in I: left.setdefault((who[i],), []).append(i)
            for (w,), v in left.items():
                v = np.array(v); P = S[v][:, [2, 4]]; done = np.zeros(len(v), bool)
                for a in np.argsort(h[v]):
                    if done[a]: continue
                    n = np.hypot(*(P - P[a]).T) < 14; c = n & ~done; done |= n
                    rows.append(dict(kind=("lane", "coast_road", "path")[k], by=t, who=w, clear=round(float(h[v[a]]), 2), at=r2(S[v[a], 2:5]), under=round(float(S[v[a], 3] + h[v[a]]), 2), samples=int(c.sum()), lane=int(S[v[a], 1])))
    rows.sort(key=lambda r: (r["kind"], r["by"], r["clear"])); save("raw_over.json", rows)
    print(Counter((r["kind"], r["by"], r["who"].split("|")[0]) for r in rows).most_common(80))
    for r in rows:
        if r["by"] == "solid" or r["clear"] < (4.5 if r["kind"] != "path" else 2.6): print(r["kind"], r["by"], r["who"], "clear", r["clear"], "at", r["at"], "n", r["samples"], "id", r["lane"])
