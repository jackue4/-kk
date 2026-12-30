"""Region borders: drawn floor and walk height on both sides of the city square (+-960), the machi mask, the ce sites, pockets, and the harbour DEM.
python border.py -> cache/border.npz + totals. step = drawn floor difference over 0.6 m, mis = drawn floor - walk height on either side, crack = nothing drawn within 0.6 m under the walk height"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../../.."))      # 默认查自己所在的工程
from gnd import *
import cols
from stand import walk0, surf, solve, UPL
G_ = ["ground_core", "machi_st", "ce_room", "coast_land", "coast_road", "coast_st", "harbor_land", "cu_st", "plaza"]


def drawn(x, z, s):
    r = np.full(len(x), np.nan); l = np.full(len(x), -1)
    k = np.floor(np.c_[x, z] / 128).astype(int); u, inv = np.unique(k, axis=0, return_inverse=True); inv = inv.ravel()
    for i, (a, b) in enumerate(u):
        q = np.nonzero(inv == i)[0]; m = surf((a * 128 - 1, b * 128 - 1, a * 128 + 129, b * 128 + 129), G_, up=.02)
        if m is None: continue
        rr, rl, _, _, _ = solve(x[q], z[q], s[q], ow.Drop(m), m, up=.45); r[q] = rr; l[q] = rl
    return r, l


def rect_edge(x0, z0, x1, z1, st=1.):
    a = np.arange(x0 + st / 2, x1, st); b = np.arange(z0 + st / 2, z1, st); o = np.ones
    return np.concatenate([np.c_[a, o(len(a)) * z0, 0 * a, -o(len(a))], np.c_[a, o(len(a)) * z1, 0 * a, o(len(a))], np.c_[o(len(b)) * x0, b, -o(len(b)), 0 * b], np.c_[o(len(b)) * x1, b, o(len(b)), 0 * b]])


def borders():
    B = {"city square +-960": rect_edge(-960, -960, 960, 960, 2.)}
    mc = owio.pack("machi.bin"); rx, rz, rw, rh = [int(v) for v in mc.head["rect"]]; node = mc.arr("node", np.uint8).reshape(rh + 1, rw + 1) != 0
    j, i = np.nonzero(node[:, 1:] != node[:, :-1]); sg = np.where(node[j, i], 1., -1.); e1 = np.c_[rx + i + .5, rz + j + 0., sg, 0 * sg]
    j, i = np.nonzero(node[1:] != node[:-1]); sg = np.where(node[j, i], 1., -1.); e2 = np.c_[rx + i + 0., rz + j + .5, 0 * sg, sg]; B["machi mask"] = np.concatenate([e1, e2])
    for k, (a, b, w, d) in ow.CE_SITES.items(): B["ce " + k] = rect_edge(a, b, a + w, b + d)
    for k, (cx, cz, h) in ow.CE_POCKETS.items():
        t = np.arange(0, 2 * np.pi, .02); rad = h / 2; B["pocket " + k] = np.c_[cx + np.cos(t) * rad, cz + np.sin(t) * rad, np.cos(t), np.sin(t)]
    X = np.arange(-160, 1870, 2.); src = np.stack([ow.ground_src(X, np.full(len(X), z)) for z in np.arange(1240, 1290, 1.)]); f = np.argmax(src == 2, 0); k = (src == 2).any(0)
    B["harbour DEM north edge"] = np.c_[X[k], 1240. + f[k] - .5, 0 * X[k], -np.ones(k.sum())]
    return B


if __name__ == "__main__":
    out = {}; print("pockets", ow.CE_POCKETS)
    for nm, b in borders().items():
        x, z, nx, nz = b.T; D = []
        for o in (-.6, -.3, .3, .6):
            a, c = x + nx * o, z + nz * o; g = walk0(a, c); r, l = drawn(a, c, g); D.append((g, r, l))
        k = (ow.bid_at(x - nx * .4, z - nz * .4) == 0) & (ow.bid_at(x + nx * .4, z + nz * .4) == 0) & (np.minimum(D[0][0], D[3][0]) > ow.SEA - .1)
        st = np.abs(D[2][1] - D[1][1]); wk = np.abs(D[2][0] - D[1][0]); mis = np.nanmax(np.abs(np.stack([q[1] - q[0] for q in D])), 0); cr = np.any(np.stack([np.isnan(q[1]) for q in D]), 0)
        sl = np.abs(D[3][0] - D[0][0])
        say("%-24s" % nm, "samples", int(k.sum()), "| step pct", np.nanpercentile(st[k], [50, 90, 99, 100]).round(2).tolist(), ">.15", int((st[k] > .15).sum()), "of which walk also steps", int(((st > .15) & (wk > .1))[k].sum()), "| drawn-walk pct", np.nanpercentile(mis[k], [50, 90, 99, 100]).round(2).tolist(), ">.15", int((mis[k] > .15).sum()), "| crack", int(cr[k].sum()))
        v = np.where(k, np.nan_to_num(np.fmax(mis, st)), -1); o = np.argsort(-v); pick = []
        for i in o:
            if v[i] < .15 or len(pick) >= 6: break
            if all(np.hypot(x[i] - x[q], z[i] - z[q]) > 25 for q in pick): pick.append(i)
        print("      worst", [(round(float(x[i]), 1), round(float(D[1][0][i]), 2), round(float(z[i]), 1), "in %.2f/%.2f out %.2f/%.2f" % (D[1][0][i], D[1][1][i], D[2][0][i], D[2][1][i])) for i in pick])
        ci = np.nonzero(cr & k)[0]; print("      cracks", [(round(float(x[i]), 1), round(float(z[i]), 1)) for i in ci[:: max(1, len(ci) // 6)]][:7])
        out[nm] = np.c_[x, z, nx, nz, *[q[0] for q in D], *[q[1] for q in D], k]
    np.savez_compressed(CD + "border.npz", **out)
