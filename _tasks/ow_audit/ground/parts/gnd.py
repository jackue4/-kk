"""SCN-11 audit, key ground: shared helpers of check.py. The project copy is chosen by OW_SRC (see ../../lib/owio.py)."""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../../.."))      # 默认查自己所在的工程
import sys, os, json, time
sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__))).replace("\\", "/") + "/"
LIB = os.path.abspath(HERE + "../lib").replace("\\", "/")
sys.path.insert(0, LIB)
import owio
import numpy as np
import owlib as ow
FIX = bool(os.environ.get("OW_SRC"))
CD = HERE + ("cache_fix/" if FIX else "cache/")
os.makedirs(CD, exist_ok=True)
SRC, DATA = owio.SRC, owio.DATA
T0 = time.time()


def say(*a):
    print("[%5.1f]" % (time.time() - T0), *a, flush=True)


REC = []


def add(cat, x, y, z, size, measure, block, fix="", sev="minor", note="", dist=""):
    REC.append(dict(id="", category=cat, severity=sev, district=dist or district(x, z), x=round(float(x), 2), y=round(float(y), 2), z=round(float(z), 2),
                    size=round(float(size), 2), measure=measure, block=block, fix=fix, note=note))


def district(x, z):
    x, z = float(x), float(z)
    if abs(x) <= 960 and abs(z) <= 960:
        for k, (a, b, w, d) in ow.CE_SITES.items():
            if a <= x < a + w and b <= z < b + d:
                return k
        for k, (cx, cz, h) in ow.CE_POCKETS.items():
            if abs(x - cx) <= h / 2 + 4 and abs(z - cz) <= h / 2 + 4:
                return "pocket"
        r = _mrect()
        if r[0] <= x <= r[0] + r[2] and r[1] <= z <= r[1] + r[3]:
            return "machi"
        return "core" if abs(x) < 330 and abs(z) < 330 else "outer"
    if x > 1250 and -720 < z < 420:
        return "island"
    if z > 1270 and -70 < x < 1870:
        return "harbor"
    if 960 < z < 1270 and -760 < x < 760:
        return "hamacho"
    return "coast"


_mr = None


def _mrect():
    global _mr
    if _mr is None:
        _mr = [int(v) for v in owio.pack("machi.bin").head["rect"]]
    return _mr


def cluster(p, r):
    """greedy grid clustering: label (N,) of points within r (single link on a grid of r)"""
    p = np.asarray(p, float)
    if not len(p):
        return np.zeros(0, int)
    k = np.floor(p / r).astype(np.int64)
    u, inv = np.unique(k, axis=0, return_inverse=True)
    inv = inv.ravel()
    idx = {tuple(v): i for i, v in enumerate(u)}
    lab = -np.ones(len(u), int)
    n = 0
    from itertools import product
    off = [o for o in product((-1, 0, 1), repeat=p.shape[1])]
    for i in range(len(u)):
        if lab[i] >= 0:
            continue
        st = [i]
        lab[i] = n
        while st:
            a = st.pop()
            for o in off:
                b = idx.get(tuple(u[a] + o))
                if b is not None and lab[b] < 0:
                    lab[b] = n
                    st.append(b)
        n += 1
    return lab[inv]


def save(name):
    json.dump(REC, open(HERE + "part_%s.json" % name, "w", encoding="utf-8"), ensure_ascii=False, indent=0)
    say("saved part_%s.json" % name, len(REC))
