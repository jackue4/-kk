"""keep only the stand.py defects where the 0.42 m body really fits (no blocking solid within BODY_R), print clusters
python standf.py <part> float|sunk|void [n] [lim] [layer]"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../../.."))      # 默认查自己所在的工程
from gnd import *
from stand import UPL
A8 = np.arange(12) * np.pi / 6


def fits(x, z, s, r=.42):
    ok = np.ones(len(x), bool)
    for a in A8:
        qx, qz = x + r * np.cos(a), z + r * np.sin(a)
        y, _ = ow.solid_top(qx, qz, s + 1.6)
        ok &= y <= s + 1.2
    return ok


def load(part, lim=.12):
    d = np.load(CD + "stand_%s.npz" % part)
    v = d["s"] - d["r"]
    k = np.isnan(v) | (np.abs(v) > lim)
    D = {q: d[q][k] for q in d.files}
    D["v"] = v[k]
    f = fits(D["x"], D["z"], np.fmin(D["s"], np.where(np.isnan(D["r"]), D["s"], D["r"]))) if k.any() else np.zeros(0, bool)
    return {q: D[q][f] for q in D}, len(v)


def sel(D, kind, lim=.12):
    v = D["v"]
    k = {"float": v > lim, "sunk": v < -lim, "void": np.isnan(v)}[kind]
    return {q: D[q][k] for q in D}


def show(D, n=20, r=1.6):
    if not len(D["x"]):
        return print("  none")
    L = cluster(np.stack([D["x"], D["z"]], 1), r)
    c0 = np.bincount(L)
    print("  clusters", len(c0), "points", len(L))
    for c in np.argsort(-c0)[:n]:
        i = np.nonzero(L == c)[0]
        t = i[np.argmax(np.abs(np.nan_to_num(D["v"][i], nan=9)))]
        x, z = D["x"][i], D["z"][i]
        q = sorted({UPL[int(a)] if a >= 0 else "none" for a in D["rl"][i]})
        wh, wc = np.unique(D["who"][i], return_counts=True)
        print("  n%5d box %.1f %.1f %.1f %.1f med %.2f max %.2f at (%.1f, %.2f, %.1f) r2 %.2f %s | %s | %s" % (len(i), x.min(), z.min(), x.max(), z.max(), np.median(D["v"][i]), D["v"][t], D["x"][t], D["s"][t], D["z"][t], D["r2"][t], q, dict(zip(wh.tolist(), wc.tolist())), np.unique(D["blk"][i])[:3].tolist()))


if __name__ == "__main__":
    a = sys.argv[1:]
    lim = float(a[3]) if len(a) > 3 else .12
    D, N = load(a[0], .12)
    say(a[0], "points", N, "defects after body filter", len(D["x"]))
    for kind in ([a[1]] if len(a) > 1 and a[1] != "all" else ["float", "sunk", "void"]):
        S = sel(D, kind, lim)
        print(kind, dict(zip(*[q.tolist() for q in np.unique([UPL[int(b)] if b >= 0 else "none" for b in S["rl"]], return_counts=True)])) if len(S["x"]) else "")
        show(S, int(a[2]) if len(a) > 2 else 12)
