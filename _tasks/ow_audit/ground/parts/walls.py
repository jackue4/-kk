"""Drawn walls against collision at ground level, on a 0.5 m raster.
 invisible: blocked cell (solid > 1.2 m over the ground) next to a free cell, no drawn steep surface within 0.8 m at 0.35..1.5 m height
 hanging:   same cells, there is a drawn wall but its lowest point is > 0.12 m over the ground (gap under the wall)
 ghost:     drawn wall crossing 0.6 m and 1.2 m height, no blocking solid within 0.5 m
python walls.py <part> ...  -> cache/walls_<part>.npz (lists) and totals"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../../.."))      # 默认查自己所在的工程
from gnd import *
import cols
from stand import PART, walk0
C = .5
SKIP_G = ("city_props", "boulevard", "harbor_props", "coast_inst", "haru", "coast_det")


def raster(part):
    x0, z0, x1, z1, _ = PART[part]
    x0, z0, x1, z1 = x0 - 2, z0 - 2, x1 + 2, z1 + 2
    nx, nz = int((x1 - x0) / C), int((z1 - z0) / C)
    X, Z = np.meshgrid(x0 + (np.arange(nx) + .5) * C, z0 + (np.arange(nz) + .5) * C)
    g = walk0(X, Z).astype(np.float32)
    top = np.zeros(X.shape, np.float32)
    who = np.zeros(X.shape, "<U7")
    for a in range(0, nz, 256):
        y, w = ow.solid_top(X[a:a + 256].ravel(), Z[a:a + 256].ravel(), g[a:a + 256].ravel() + 1.6)
        top[a:a + 256] = y.reshape(X[a:a + 256].shape)
        who[a:a + 256] = w.reshape(X[a:a + 256].shape)
    return x0, z0, nx, nz, X, Z, g, top, who


def dil(m, r):
    import cv2
    k = np.hypot(*np.mgrid[-r:r + 1, -r:r + 1]) <= r + .3
    return cv2.dilate(m.astype(np.uint8), k.astype(np.uint8)) > 0


def run(part):
    x0, z0, nx, nz, X, Z, g, top, who = raster(part)
    blocked = top > g + 1.2
    water = g < ow.SEA - .15
    low = np.full(nx * nz, 1e9, np.float32)
    band = np.zeros(nx * nz, np.uint8)
    lay = np.full(nx * nz, -1, np.int16)
    idc = np.full(nx * nz, -1, np.int32)
    any_ = np.zeros(nx * nz, bool)
    for li, nm in enumerate(cols.LAY):
        c = cols.get(nm)
        i, j = np.floor((c["x"] - x0) / C).astype(int), np.floor((c["z"] - z0) / C).astype(int)
        k = (i >= 0) & (j >= 0) & (i < nx) & (j < nz)
        q = (j * nx + i)[k]
        lo, hi, ident = c["lo"][k], c["hi"][k], c["id"][k]
        gg = g.ravel()[q]
        k = (hi > gg + .02) & (lo < gg + 2.2)
        q, lo, hi, ident, gg = q[k], lo[k], hi[k], ident[k], gg[k]
        if nm not in SKIP_G:
            tall = hi > gg + .05
            np.minimum.at(low, q[tall], lo[tall])
        m = (lo < gg + 1.5) & (hi > gg + .35)
        any_[q[m]] = True
        a, b = (lo <= gg + .6) & (hi >= gg + .6), (lo <= gg + 1.2) & (hi >= gg + 1.2)
        np.bitwise_or.at(band, q[a], 1)
        np.bitwise_or.at(band, q[b], 2)
        w = b & (lay[q] < 0)
        lay[q[w]], idc[q[w]] = li, ident[w]
    low, band, lay, idc, any_ = [v.reshape(nz, nx) for v in (low, band, lay, idc, any_)]
    free = ~blocked & ~water
    # a cell blocks only when it is a wall for somebody standing on a free neighbour (that neighbour may be a ramp or a step)
    sn = np.where(free, np.maximum(g, np.where(top > -1e8, top, g)), -1e9)
    ns = np.full(sn.shape, -1e9, np.float32)
    ns[1:-1, 1:-1] = np.max([sn[:-2, 1:-1], sn[2:, 1:-1], sn[1:-1, :-2], sn[1:-1, 2:]], 0)
    edge = blocked & (ns > -1e8) & (top - ns > 1.2)
    near = dil(any_, 1.6)
    inv = edge & ~near
    # lowest drawn wall point within 0.75 m of the edge cell
    pad = np.pad(low, 1, constant_values=1e9)
    lo2 = np.min([pad[1 + a:nz + 1 + a, 1 + b:nx + 1 + b] for a in (-1, 0, 1) for b in (-1, 0, 1)], 0)
    hang = edge & near & (lo2 < 1e8) & (lo2 > np.maximum(g, ns) + .12)
    ghost = (band == 3) & ~dil(blocked, 1) & ~water
    out = {}
    for nm, m in (("invisible", inv), ("hanging", hang), ("ghost", ghost)):
        j, i = np.nonzero(m)
        out[nm] = np.stack([X[j, i], Z[j, i], g[j, i], top[j, i], lo2[j, i], lay[j, i], idc[j, i]], 1).astype(np.float64) if len(j) else np.zeros((0, 7))
        out[nm + "_who"] = who[j, i] if nm != "ghost" else np.zeros(0, "<U7")
    np.savez_compressed(CD + "walls_%s.npz" % part, **out)
    say(part, "edge cells", int(edge.sum()), {k: len(out[k]) for k in ("invisible", "hanging", "ghost")})
    q, c = np.unique(out["invisible_who"], return_counts=True)
    print("    invisible by solid source", dict(zip(q.tolist(), c.tolist())))
    q, c = np.unique(out["hanging_who"], return_counts=True)
    print("    hanging by solid source", dict(zip(q.tolist(), c.tolist())))
    q, c = np.unique(out["ghost"][:, 5].astype(int), return_counts=True)
    print("    ghost by layer", {cols.LAY[a]: int(b) for a, b in zip(q, c)})


if __name__ == "__main__":
    for p in sys.argv[1:]:
        run(p)
