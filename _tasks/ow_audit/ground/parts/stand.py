"""Standing height against drawn surfaces. For a grid of points: g = ground(), s = highest solid top reachable from the ground (bottom under g+1.6),
r = highest drawn up-facing surface at or under s+0.45, r2 = lowest drawn surface above that (within 2.2 m), with layer ids. Also decks: points on solid tops higher than 1.6 m.
python stand.py <part> ...   parts: core outer_n outer_s outer_w outer_e machi coast_n coast_s coast_w coast_e island harbor
Writes cache/stand_<part>.npz"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../../.."))      # 默认查自己所在的工程
from gnd import *
PART = {"core": (-330, -330, 330, 330, 1.), "outer_n": (-960, -960, 960, -330, 2.), "outer_s": (-960, 330, 960, 960, 2.), "outer_w": (-960, -330, -330, 330, 2.), "outer_e": (330, -330, 960, 330, 2.),
        "machi": (-124, 240, 124, 604, .5), "coast_n": (-2008, -2008, 2008, -962, 3.), "coast_w": (-2008, -962, -962, 2008, 3.), "coast_e": (962, -962, 1250, 1270, 2.), "hama": (-962, 962, 962, 1270, 1.),
        "island": (1250, -720, 1960, 420, 1.), "harbor": (-66, 1270, 1860, 1972, 1.), "coast_s": (-962, 1270, -66, 2008, 3.),
        "border": None, "shrine": (-840, -840, -600, -600, .5), "take": (600, -712, 840, -488, .5), "dogen": (-840, 488, -600, 712, .5)}
UPL = ["ground_core", "machi_st", "machi_inst", "ce_room", "coast_land", "coast_road", "coast_st", "hama", "hama_strand", "tide_clock", "cu_st", "cu_dt", "cu_towers", "fair", "harbor_land", "harbor_base", "harbor_mid",
       "platform", "center", "plaza", "festival", "girder", "hero", "haru", "boulevard", "coast_inst"]
SKIPP = ("sakura", "palm", "tree", "bush", "grass", "flower", "leaf", "pine", "wire", "ivy", "azalea", "maple", "pot", "planter", "hedge", "home", "shop", "rf_", "gpost", "park:", "hb_retail", "~")


def walk0(x, z):
    """height people walk on without looking at solids: terrain, and the deck plane on the bay island (solids over water, cu_sites.gd:163)"""
    a, b, c, d = [float(v) for v in owio.pack("cu_sites.bin").head["rect"]]
    x, z = np.broadcast_arrays(np.asarray(x, float), np.asarray(z, float))
    return np.where((x >= a) & (z >= b) & (x < c) & (z < d), 6.15, ow.ground(x, z))


def surf(box, layers=UPL, up=.4):
    """joined up-facing triangles of the layers inside box; aux = layer index, lay = block / prototype index"""
    ms = []
    for i, nm in enumerate(layers):
        L = ow.layer(nm)
        if isinstance(L, ow.Inst):
            m = L.expand(box, lambda s: not any(q in s.lower() for q in SKIPP))
        else:
            m = L.clip(box)
        if not len(m):
            continue
        f, a = m.face()
        k = (f[:, 1] > up) & (a > 1e-5)
        if nm == "ground_core":
            k &= m.lay != 1
        m = m.pick(k)
        m.lay = m.blk.astype(np.float32)
        m.aux = np.full(len(m), i, np.float32)
        ms.append(m)
    return ow.join(ms, "surf") if ms else None


def solve(x, z, s, D, m, up=.45):
    """r (nan none), layer, tri normal y ; r2 = lowest surface over s+up within 2.2"""
    p, y, t = D.hits(x, z)
    k = y <= s[p] + up
    o = np.lexsort((y[k], p[k]))
    r, rl, rt = np.full(len(x), np.nan), np.full(len(x), -1, np.int16), np.full(len(x), -1, np.int32)
    r[p[k][o]] = y[k][o]
    rl[p[k][o]] = m.aux[t[k][o]]
    rt[p[k][o]] = m.blk[t[k][o]]
    k = (y > s[p] + up) & (y < s[p] + 2.2)
    o = np.lexsort((-y[k], p[k]))
    r2, l2 = np.full(len(x), np.nan), np.full(len(x), -1, np.int16)
    r2[p[k][o]] = y[k][o]
    l2[p[k][o]] = m.aux[t[k][o]]
    return r, rl, rt, r2, l2


def run(part):
    x0, z0, x1, z1, st = PART[part]
    out = []
    T = 128.
    for zz in np.arange(z0, z1, T):
        for xx in np.arange(x0, x1, T):
            X, Z = np.meshgrid(np.arange(xx + st * .37, min(xx + T, x1), st), np.arange(zz + st * .61, min(zz + T, z1), st))
            x, z = X.ravel(), Z.ravel()
            g = walk0(x, z)
            k = (ow.bid_at(x, z) == 0) & (g > ow.SEA - .15)
            x, z, g = x[k], z[k], g[k]
            if not len(x):
                continue
            sy, who = ow.solid_top(x, z, g + 1.6)
            inw = sy > g + 1.25        # a wall / building volume: nobody stands here from the ground
            x, z, g, sy, who = x[~inw], z[~inw], g[~inw], sy[~inw], who[~inw]
            if not len(x):
                continue
            s = np.maximum(g, sy)
            m = surf((xx, zz, min(xx + T, x1), min(zz + T, z1)))
            if m is None:
                r = np.full(len(x), np.nan); rl = np.full(len(x), -1); rt = rl; r2 = r; l2 = rl
            else:
                r, rl, rt, r2, l2 = solve(x, z, s, ow.Drop(m), m)
            blk = np.array([m.blocks[int(i)] if i >= 0 else "" for i in rt]) if m is not None else np.full(len(x), "")
            out.append((x, z, g, s, r, rl, r2, l2, who, blk))
    A = [np.concatenate([o[i] for o in out]) for i in range(10)]
    np.savez_compressed(CD + "stand_%s.npz" % part, x=A[0], z=A[1], g=A[2], s=A[3], r=A[4], rl=A[5], r2=A[6], l2=A[7], who=A[8], blk=A[9])
    d = A[3] - A[4]
    say(part, "points", len(d), "no surface", int(np.isnan(d).sum()), "above >.12", int((d > .12).sum()), ">.3", int((d > .3).sum()), "below >.12", int((d < -.12).sum()), ">.3", int((d < -.3).sum()))
    ok = ~np.isnan(d)
    for sg, k in (("float", ok & (d > .12)), ("sunk", ok & (d < -.12)), ("void", ~ok)):
        if k.any():
            q, c = np.unique(np.array([UPL[int(i)] if i >= 0 else "none" for i in A[5][k]]), return_counts=True)
            print("   ", sg, dict(zip(q.tolist(), c.tolist())))


if __name__ == "__main__":
    for p in sys.argv[1:]:
        run(p)
