"""Every elevated deck: structure volume against foreign things, traffic space over the deck against everything drawn and solid.
python decks.py [name,...] -> raw_decks_<tag>.json"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../.."))      # 默认查自己所在的工程
from clearlib import *
from lines import lines
import time


def frames(b, lo, hi, side):
    """chain boxes -> frames of a slab parallel to the deck from top+lo to top+hi, narrowed by side"""
    s = b.copy(); s[:, 5] -= side; s[:, 4] += .02; s[:, 8] = np.minimum(b[:, 6], b[:, 7]) + lo; s[:, 6] += hi; s[:, 7] += hi
    return sheared(s)


if __name__ == "__main__":
    L = lines(); names = sys.argv[1].split(",") if len(sys.argv) > 1 else list(L); rows = []
    allS = ow.solids()
    for n in names:
        d = L[n]; b, s = d["box"], d["s"]; t = time.time(); dep = float((np.minimum(b[:, 6], b[:, 7]) - b[:, 8]).mean())
        for what, f, skip in (("space", frames(b, .3, d["head"], d["side"]), ("trees", "hama_plants")), ("body", frames(b, -dep + .15, -.12, .25), d["own"] + ("trees", "hama_plants"))):
            G = group(sweep_hits(f, s, skip=skip))
            by = {}
            for g in G: by.setdefault((g["layer"], g["block"]), []).append(g)
            for (l, k), v in by.items():
                a, z = min(q["s0"] for q in v), max(q["s1"] for q in v); lo = np.min([q["lo"] for q in v], 0); hi = np.max([q["hi"] for q in v], 0); i = int(np.argmin(np.abs(s - (a + z) / 2)))
                rows.append(dict(deck=n, what=what, layer=l, block=k, owners=len(v), tris=sum(q["n"] for q in v), s0=round(a, 1), s1=round(z, 1), deep=max(q["deep"] for q in v), lo=r2(lo), hi=r2(hi), deck_at=r2([b[i, 0], (b[i, 6] + b[i, 7]) / 2, b[i, 1]]), aux=sorted({q["aux"] for q in v})[:6]))
        # crowns
        C = ow.tree_canopy(); x = C[:, [0, 2]]
        for j in np.flatnonzero((x[:, 0] > b[:, 0].min() - 20) & (x[:, 0] < b[:, 0].max() + 20) & (x[:, 1] > b[:, 1].min() - 20) & (x[:, 1] < b[:, 1].max() + 20)):
            r = x[j] - b[:, :2]; al = np.abs((r * b[:, 2:4]).sum(1)) - b[:, 4]; ac = np.abs(r[:, 0] * -b[:, 3] + r[:, 1] * b[:, 2]) - b[:, 5] + d["side"]; e = np.hypot(np.maximum(al, 0), np.maximum(ac, 0)); i = int(e.argmin())
            top = (b[i, 6] + b[i, 7]) / 2
            if e[i] < C[j, 3] * .8 and C[j, 5] > b[i, 8] + .2 and C[j, 4] < top + d["head"]:
                rows.append(dict(deck=n, what="crown", layer="trees", block="%s" % ("trunk under deck" if e[i] == 0 else "crown"), owners=1, tris=0, s0=float(s[i]), s1=float(s[i]), deep=round(float(C[j, 3] - e[i]), 1), lo=r2(C[j, [0, 4, 2]]), hi=r2(C[j, [0, 5, 2]]), deck_at=r2([b[i, 0], top, b[i, 1]]), aux=[int(j)]))
        print("==", n, "len %.0f %.0fs" % (s[-1], time.time() - t))
        for r in rows:
            if r["deck"] == n: print("  ", r["what"], r["layer"], r["block"], "owners", r["owners"], "tris", r["tris"], "s %.0f-%.0f" % (r["s0"], r["s1"]), "deep", r["deep"], r["lo"], r["hi"], "deck", r["deck_at"], r["aux"])
        sys.stdout.flush()
    save("raw_decks_%s.json" % (sys.argv[2] if len(sys.argv) > 2 else "all"), rows)
