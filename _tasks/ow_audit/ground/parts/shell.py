"""Outer-ring buildings are drawn from a 2 m / 4 m cell height field (city_bake.py ring_geo cs=2 / cs=4) while collision uses the 1 m footprint.
shell() = 1 m mask of cells that are inside a drawn building but have no collision (walk-through strip).
python shell.py -> totals: area, sidewalk/road cells, nav, activity spots, lanes, props, cars inside the drawn walls"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../../.."))      # 默认查自己所在的工程
from gnd import *
N, H = 2048, 1024
_c = {}


def shell():
    """(mask, drawn id) indexed [z+1024][x+1024]; built from the drawn roof triangles so that it follows whatever the bake produced"""
    if _c:
        return _c["m"], _c["i"]
    m = ow.layer("city_bld")
    f, a = m.face(); T = m.tri(); k = f[:, 1] > .9
    T, ids = T[k], m.aux[k].astype(int)
    G = ow.grid(); bid = (G["bid"] if isinstance(G, dict) else G.bid).astype(int)
    did = np.zeros((N, N), np.int32)
    import cv2
    P = np.round((T[:, :, [0, 2]] + H) * 256).astype(np.int32)
    S = 4                                      # 0.25 m raster, a cell counts when its centre is covered
    big = np.zeros((N * S, N * S), np.uint16)
    Q = np.round((T[:, :, [0, 2]] + H) * S * 256 - 128).astype(np.int32)
    for t, i in zip(Q, ids):
        cv2.fillConvexPoly(big, t, int(i) + 1, shift=8)
    did = big[S // 2::S, S // 2::S].astype(int)
    _c["i"] = did - 1
    _c["m"] = (did > 0) & (bid == 0)
    return _c["m"], _c["i"]


def at(mask, x, z):
    i, j = np.floor(np.asarray(x) + H).astype(int), np.floor(np.asarray(z) + H).astype(int)
    ok = (i >= 0) & (j >= 0) & (i < N) & (j < N)
    return np.where(ok, mask[np.clip(j, 0, N - 1), np.clip(i, 0, N - 1)], False)


if __name__ == "__main__":
    M, D = shell()
    G = ow.grid(); cls = G["cls"] if isinstance(G, dict) else G.cls
    say("cells in the drawn building without collision", int(M.sum()), "m2, buildings", len(np.unique(D[M])), {int(q): int(c) for q, c in zip(*np.unique(cls[M], return_counts=True))}, "(ground class: 1 road 2 sidewalk 3 green)")
    ii = np.abs(np.arange(N) - H + .5); ins = (ii[None] < 704) & (ii[:, None] < 704)
    print("   inside 704:", int((M & ins).sum()), " outside:", int((M & ~ins).sum()))
    d = np.load(CD + "nav.npz"); k = at(M, d["x"], d["z"])
    print("nav samples (0.5 m)", int(k.sum()), "of", len(k), "edges", len(np.unique(d["e"][k])))
    s = np.asarray(ow.spots()); kk = at(M, s[:, 0], s[:, 2]); print("activity spots", len(s), "inside drawn walls", int(kk.sum()))
    l = ow.lanes(); kk = at(M, l["p"][:, 0], l["p"][:, 2]); print("lane points", len(kk), "inside", int(kk.sum()))
    for nm in ("life_props", "city_props", "boulevard", "trees", "cars_parked", "center"):
        L = ow.layer(nm)
        if isinstance(L, ow.Inst):
            o = L.origin(); kk = at(M, o[:, 0], o[:, 2]); nn = np.array(L.names())
            pn = nn[L.pid[kk]] if len(nn) != len(L.pid) else nn[kk]
            print(nm, len(o), "inside", int(kk.sum()), dict(sorted(zip(*[q.tolist() for q in np.unique(pn, return_counts=True)]), key=lambda v: -v[1])[:14]))
        else:
            print(nm, "mesh")
    for kd in ("lamps", "trees", "poles", "signals", "hedges", "boards"):
        try:
            p = np.asarray(ow.props(kd)); kk = at(M, p[:, 0], p[:, 2] if kd != "x" else p[:, 1]); print("props", kd, len(p), int(kk.sum()))
        except Exception as ex:
            print(kd, ex)
