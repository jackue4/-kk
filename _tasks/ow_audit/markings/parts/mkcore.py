"""SCN-11 markings audit: shared helpers (read only on the project). Core/outer grid paint rows and a numpy port of the paint parts of
shaders/city/city_ground.gdshader, so that what is measured is what the shader draws."""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../../.."))      # 默认查自己所在的工程
import sys, os, json, math
sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__)).replace("\\", "/")
LIB = os.path.normpath(HERE + "/../../lib").replace("\\", "/")
TOP = os.path.normpath(HERE + "/..").replace("\\", "/")
OUT = TOP + ("/out_copy" if os.environ.get("OW_SRC") else "/out"); os.makedirs(OUT, exist_ok=True)
sys.path.insert(0, LIB)
import numpy as np, cv2, functools
import owlib as ow, owio

memo = functools.lru_cache(None)
CELL_EXC = {(-6, -6), (6, -5), (-6, 5), (6, 2), (-2, 6), (2, -6)}


@memo
def rows():
    """stripes and dashes as x z ux uz halfLong halfShort kind row (u = long axis), read from meta.json, in table order"""
    p = ow.meta()["props"]; s = np.array(p["stripes"], float); d = np.array(p["dashes"], float)
    a = np.c_[s[:, 0], s[:, 2], np.cos(s[:, 3]), -np.sin(s[:, 3]), s[:, 5] / 2, s[:, 4] / 2, np.zeros(len(s)), np.arange(len(s))]
    b = np.c_[d[:, 0], d[:, 2], np.sin(d[:, 3]), np.cos(d[:, 3]), d[:, 4] / 2, d[:, 5] / 2, np.ones(len(d)), np.arange(len(d))]
    return np.vstack([a, b])


@memo
def live():
    r = rows(); return (~ow.replaced_ground(r[:, 0], r[:, 1])) & (np.abs(r[:, 0]) <= 960) & (np.abs(r[:, 1]) <= 960)


def street_w(cx, cz): return 13. - 5. * np.mod(np.abs(cx), 2), 13. - 5. * np.mod(np.abs(cz), 2)


def blvd_cell(cx, cz):
    cx, cz = np.asarray(cx), np.asarray(cz); ax, az = abs(cx), abs(cz)
    ok = (cx * cx + cz * cz >= 10) & (np.maximum(ax, az) <= 7) & ~((ax < .5) & (cz == 3))
    for a, b in CELL_EXC: ok &= ~((cx == a) & (cz == b))
    return ok


def sheet(x, z):
    """road_paint(): (stripe mask, dash mask) at points, from meta rows, including the runtime break_lane rule"""
    x, z = np.atleast_1d(np.asarray(x, float)), np.atleast_1d(np.asarray(z, float)); S = np.zeros(x.shape, bool); D = S.copy()
    r = rows(); m = live() | True; b = 6.
    x0, x1, z0, z1 = x.min() - b, x.max() + b, z.min() - b, z.max() + b; q = r[(r[:, 0] > x0) & (r[:, 0] < x1) & (r[:, 1] > z0) & (r[:, 1] < z1)]
    cx, cz = np.floor(x / 120 + .5), np.floor(z / 120 + .5); wx, wz = street_w(cx, cz); brk = (np.maximum(abs(x - cx * 120) - wx, abs(z - cz * 120) - wz) < 8.31) & blvd_cell(cx, cz) & (x * x + z * z > 78000)
    if x.ndim == 2 and x.shape[0] > 1:      # regular image grid: only touch the window of each mark
        dx, dz = x[0, 1] - x[0, 0], z[1, 0] - z[0, 0]
        for px, pz, ux, uz, hl, hs, k, _ in q:
            ex, ez = abs(ux) * hl + abs(uz) * hs, abs(uz) * hl + abs(ux) * hs
            i0, i1 = max(int((px - ex - x[0, 0]) / dx), 0), min(int((px + ex - x[0, 0]) / dx) + 2, x.shape[1]); j0, j1 = max(int((pz - ez - z[0, 0]) / dz), 0), min(int((pz + ez - z[0, 0]) / dz) + 2, x.shape[0])
            if i0 >= i1 or j0 >= j1: continue
            w = np.s_[j0:j1, i0:i1]; a, c = x[w] - px, z[w] - pz; h = (abs(a * ux + c * uz) <= hl) & (abs(c * ux - a * uz) <= hs)
            if k: D[w] |= h & ~brk[w] if hs < .1 else h
            else: S[w] |= h
        return S, D
    for px, pz, ux, uz, hl, hs, k, _ in q:
        a, c = x - px, z - pz; h = (abs(a * ux + c * uz) <= hl) & (abs(c * ux - a * uz) <= hs)
        if k: D |= h & ~brk if hs < .1 else h
        else: S |= h
    return S, D


def boulevard(x, z):
    """boulevard_paint(): (white, amber, blanked old centre line) masks, sharp edges, no distance fade"""
    x, z = np.asarray(x, float), np.asarray(z, float); cx, cz = np.floor(x / 120 + .5), np.floor(z / 120 + .5); lx, lz = x - cx * 120, z - cz * 120; wx, wz = street_w(cx, cz)
    on = blvd_cell(cx, cz) & (x * x + z * z > 78000); ins = np.minimum(wx - 2.72 - abs(lx), wz - 2.72 - abs(lz))
    box = (ins > -.21) & (np.maximum(wx, wz) > 12) & (np.mod(abs(cx) + abs(cz) * 2, 3) > .5); fr = lambda v: v - np.floor(v)
    hat = np.minimum(abs(fr((lx + lz) / 3.62 + .5) - .5), abs(fr((lx - lz) / 3.62 + .5) - .5)) * 2.56
    amber = box & (np.minimum(abs(ins), hat) < .073) & (ins > -.065)
    ns = abs(lx) < abs(lz); qx, qy = np.where(ns, lx, -lz), np.where(ns, lz, lx); side, other = np.where(ns, wx, wz), np.where(ns, wz, wx)
    s = abs(qy) - other; al = abs(qx); r = (s > 7.5) & (al < side); g = side - al; w = r & (abs(g - .75) < .074); inc = r & (qx * qy < 0) & (al > .61) & (g > .97)
    w |= inc & (abs(s - 8.21) < .173); out = (side > 12) & (al > 5); of = al - np.where(out, 6.8, 3.2); X = abs(of); tip = s - 12.91
    ar = np.minimum(np.maximum(X - .132, abs(tip - 2.58) - 1.73), np.maximum(X - .524 * tip, np.maximum(-tip, tip - 1.57)))
    lat = of * np.where(out, 1., -1.); bent = tip - 2.71 + .76 * np.minimum(.52, lat); arm = np.maximum(abs(bent) - .149, abs(lat - .61) - .61); turn = np.maximum(abs(bent) - .623 * (1.64 - lat), np.maximum(.811 - lat, lat - 1.64))
    ar = np.where(side > 12, np.minimum(ar, np.minimum(arm, turn)), ar); w |= inc & (ar < 0); w |= inc & (abs(X * .99 + abs(s - 30) * .43 - .76) < .069)
    amber |= r & (side > 12) & (abs(al - .21) < .071); blank = r & (side > 12) & (al < .305)
    return w & on, amber & on, blank & on


def hub(x, z):
    """GND_NO_HUB block: (region that is repainted, yellow lines) around (.12, -1.05)"""
    x, z = np.asarray(x, float), np.asarray(z, float); hx, hz = x - .121, z + 1.052; qx, qy = hx * .9191 - hz * .394, hx * .394 + hz * .9191
    b = np.maximum(abs(qx * .96482 - .26291 * qy), abs(qy)); fr = lambda v: v - np.floor(v); k = (b < 3.16) & (x * x + z * z < 54)
    h = np.minimum(abs(fr((qx + qy * .77) * .5 + .5) - .5), abs(fr((qx - qy * 1.23) * .5 + .5) - .5)) * 2
    return k, k & ((h < .073) | (abs(b - 2.998) < .089))


COL = dict(road=(84, 80, 78), walk=(176, 182, 188), plaza=(196, 196, 196), green=(104, 150, 104), bld=(120, 80, 60), kerb=(225, 225, 225), yel=(40, 185, 250), white=(255, 255, 255), dash=(255, 230, 190), blvd=(210, 255, 210), hub=(0, 150, 255))


def top_view(x0, z0, x1, z1, ppm=10, tint=True):
    """BGR image of the core ground as the shader draws it (no wear). tint: sheet dashes light blue, boulevard shader white light green"""
    X, Z = np.meshgrid(np.arange(x0, x1, 1 / ppm) + .5 / ppm, np.arange(z0, z1, 1 / ppm) + .5 / ppm); k = np.nan_to_num(ow.kerb_dist(X, Z), nan=-9); g = ow.ground_class(X, Z); b = ow.bid_at(X, Z)
    im = np.zeros(X.shape + (3,), np.uint8); im[:] = COL["walk"]; im[(g == 0) | (g == 4) | (g == 6)] = COL["plaza"]; im[g == 3] = COL["green"]; road = k > 0; im[road] = COL["road"]
    im[abs(k + .094) < .107] = COL["kerb"]; im[abs(k - .468) < .063] = COL["yel"]; S, D = sheet(X, Z); w, a, bl = boulevard(X, Z); base = im.copy()
    im[D] = COL["dash" if tint else "white"]; im[S] = COL["white"]; h, y = hub(X, Z); im[h] = base[h]; im[y] = COL["hub"]; deep = k > .65
    im[bl & deep] = base[bl & deep]; im[w & deep] = COL["blvd" if tint else "white"]; im[a & deep] = COL["yel"]; im[b > 0] = COL["bld"]
    return im


def grid_lines(im, x0, z0, ppm, step=10):
    x1, z1 = x0 + im.shape[1] / ppm, z0 + im.shape[0] / ppm
    for v in range(int(math.ceil(x0 / step)) * step, int(x1) + 1, step): i = int((v - x0) * ppm); cv2.line(im, (i, 0), (i, 12), (0, 0, 255), 1); cv2.putText(im, str(v), (i + 2, 11), 0, .4, (0, 0, 255), 1)
    for v in range(int(math.ceil(z0 / step)) * step, int(z1) + 1, step): i = int((v - z0) * ppm); cv2.line(im, (0, i), (12, i), (0, 0, 255), 1); cv2.putText(im, str(v), (2, i - 2), 0, .4, (0, 0, 255), 1)
    return im


def save(im, name): cv2.imencode(".png", im)[1].tofile(OUT + "/" + name)


if __name__ == "__main__":
    a = [float(v) for v in sys.argv[1:5]]; ppm = float(sys.argv[5]) if len(sys.argv) > 5 else 10; name = sys.argv[6] if len(sys.argv) > 6 else "view.png"
    save(grid_lines(top_view(*a, ppm), a[0], a[1], ppm), name)
