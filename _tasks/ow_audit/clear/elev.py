"""OSM bridge records (meta.json props.elevated, drawn by hb_girder.bin): buildings on the line, open ends, height steps, piers.
python elev.py   -> raw_elev.json + table"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../.."))      # 默认查自己所在的工程
from clearlib import *
NAME = {0: "rail", 1: "highway", 2: "road", 3: "foot"}      # city_bake.py:1450 (owlib KIND has 1..3 mislabelled)


def rows():
    raw = np.asarray(ow.meta()["props"]["elevated"], float)
    keep = np.flatnonzero(raw[:, 6] != 1)
    return raw, keep


def bldg_runs(a, b, hw, top, bot, step=.25):
    """[(s0, s1, bid, share of width inside)] for building volumes met by the deck volume (runtime prisms on the 1 m id grid)"""
    B = ow.buildings(); L = np.hypot(*(b - a)); u = (b - a) / L; v = np.array([-u[1], u[0]])
    s = np.arange(0, L + 1e-6, step); w = np.linspace(-hw + .05, hw - .05, int(max(3, round(2 * hw / .25))))
    P = a + s[:, None, None] * u + w[None, :, None] * v
    i = ow.bid_at(P[..., 0].ravel(), P[..., 1].ravel()).reshape(len(s), len(w))
    ok = (i > 0) & (B["base"][i] < top) & (B["top"][i] > bot + .05)
    out = []
    for q in np.unique(i[ok]):
        m = (i == q) & ok; f = m.mean(1); k = np.flatnonzero(f > 0)
        for r in np.split(k, np.flatnonzero(np.diff(k) > 4) + 1): out.append((float(s[r[0]]), float(s[r[-1]]), int(q), float(f[r].mean()), float(B["top"][q] - top)))
    return sorted(out), ok


if __name__ == "__main__":
    raw, keep = rows(); B = ow.buildings(); out = []
    ends = {}
    for i in keep:
        for e, p in ((0, raw[i, :2]), (1, raw[i, 2:4])): ends.setdefault((round(p[0], 1), round(p[1], 1)), []).append((int(i), e))
    # walk each record
    for i in keep:
        ax, az, bx, bz, w, top, k = raw[i]; a, b = np.array([ax, az]), np.array([bx, bz]); L = np.hypot(*(b - a))
        if L < .5: continue
        th = 1.6 if k == 0 else .8; hw = w / 2
        runs, ok = bldg_runs(a, b, hw, top, top - th)
        g = ow.ground(np.linspace(ax, bx, 9), np.linspace(az, bz, 9))
        st = []
        for e, p in ((0, a), (1, b)):
            n = [q for q in ends[(round(p[0], 1), round(p[1], 1))] if q[0] != i and raw[q[0], 6] == k]
            c = p + (b - a) / L * (.3 if e == 0 else -.3); inb = int(ow.bid_at(*c)[0] if np.ndim(ow.bid_at(*c)) else ow.bid_at(*c))
            inb = inb if inb and B["top"][inb] > top - th else 0
            st.append(dict(at=r2(p), joined=[[int(q[0]), round(float(raw[q[0], 5] - top), 2)] for q in n], bid=inb))
        out.append(dict(i=int(i), kind=NAME[int(k)], L=round(L, 1), top=top, ground=r2([g.min(), g.max()]), a=r2(a), b=r2(b), inside=round(float(ok.mean()), 3), any=round(float(ok.any(1).mean()), 3),
                        runs=[[round(q[0], 1), round(q[1], 1), q[2], round(q[3], 2), round(q[4], 1), str(B["state"][q[2]])] for q in runs], ends=st))
    save("raw_elev.json", out)
    for o in out:
        e = ["%s%s" % ("B%d " % q["bid"] if q["bid"] else "", "J" + ",".join("%d%+.1f" % tuple(z) for z in q["joined"]) if q["joined"] else "OPEN") for q in o["ends"]]
        print("%3d %-4s L%5.1f top %5.2f g %5.2f..%5.2f  %s->%s in %.2f any %.2f  [%s | %s]  %s" % (o["i"], o["kind"], o["L"], o["top"], *o["ground"], o["a"], o["b"], o["inside"], o["any"], e[0], e[1], " ".join("%d(%s):%.0f-%.0f w%.1f +%.0f" % (q[2], q[5], q[0], q[1], q[3], q[4]) for q in o["runs"])))
    print("segments", len(out), "with building contact", sum(bool(o["runs"]) for o in out), "all inside", sum(o["any"] == 1 and o["inside"] > .95 for o in out))
