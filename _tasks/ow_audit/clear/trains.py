"""Train body envelopes against everything drawn. python trains.py coast|harbor [step]"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../.."))      # 默认查自己所在的工程
from clearlib import *
import time


def coast_parts():
    """every edge of the network once, with 40 m of overlap at the joints"""
    tr = ow.coast_train(); out = []
    for r, names in ((0, None), (1, ("isle", "n2e"))):
        R = tr.routes[r]; acc = 0.
        for e in R["names"]:
            q = tr.edges[e]; ln = np.linalg.norm(np.diff(q, axis=0), axis=1).sum()
            if names is None or e in names: out.append((e, r, max(acc - 40, 0), min(acc + ln + 40, R["len"])))
            acc += ln
    return tr, out


if __name__ == "__main__":
    which = sys.argv[1]; step = float(sys.argv[2]) if len(sys.argv) > 2 else 2.
    rows = []
    if which == "coast":
        tr, parts = coast_parts()
        if len(sys.argv) > 3: parts = [p for p in parts if p[0] in sys.argv[3].split(",")]
        for e, r, a, b in parts:
            t = time.time(); B = ow.sweep(tr, r, step=step, s0=a, s1=b)
            s = np.arange(a, b + 1e-6, step)
            G = group(sweep_hits(sheared(B), s))
            print("==", e, "route", r, "boxes", len(B), "hits", len(G), "%.1fs" % (time.time() - t), flush=True)
            for g in G:
                p = tr.point(r, [(g["s0"] + g["s1"]) / 2])[0]
                print("   s %.0f-%.0f at %s  %s %s aux %g n %d deep %.1f y %.2f..%.2f box %s %s" % (g["s0"] - a, g["s1"] - a, r2(p), g["layer"], g["block"], g["aux"], g["n"], g["deep"], g["lo"][1], g["hi"][1], r2(g["lo"][[0, 2]]), r2(g["hi"][[0, 2]])))
                rows.append(dict(edge=e, route=r, at=r2(p), **{k: (r2(v) if isinstance(v, np.ndarray) else sorted(v) if isinstance(v, set) else v) for k, v in g.items()}))
    else:
        tr = ow.harbor_train()
        for r in (0, 1):
            B = ow.sweep(tr, r, step=step); s = np.arange(len(B)) * step
            G = group(sweep_hits(sheared(B), s)); a = tr.reach(r)[0] - tr.pitch
            print("== track", r, "boxes", len(B), "hits", len(G))
            for g in G:
                p = tr.point(r, [a + (g["s0"] + g["s1"]) / 2])[0]
                print("   s %.0f-%.0f at %s  %s %s aux %g n %d deep %.1f y %.2f..%.2f box %s %s" % (g["s0"], g["s1"], r2(p), g["layer"], g["block"], g["aux"], g["n"], g["deep"], g["lo"][1], g["hi"][1], r2(g["lo"][[0, 2]]), r2(g["hi"][[0, 2]])))
                rows.append(dict(edge="shiosai%d" % r, route=r, at=r2(p), **{k: (r2(v) if isinstance(v, np.ndarray) else sorted(v) if isinstance(v, set) else v) for k, v in g.items()}))
    save("raw_train_%s.json" % (which + (("_" + sys.argv[3].replace(",", "_")) if len(sys.argv) > 3 else "")), rows)
