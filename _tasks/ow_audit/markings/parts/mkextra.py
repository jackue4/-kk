"""SCN-11 markings: crossings that stop at the centre of the outer ring boulevard, lane lines drawn through junctions, doubled lane lines (core city). -> extra.json"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../../.."))      # 默认查自己所在的工程
import mkcore as M, numpy as np, json, math, owlib as ow
R_RING = 258.


def visible():
    """thin lines the ground shader really draws: 5 samples each, minus break_lane, removed ground, hub patch and off-road"""
    r = M.rows(); d = r[(r[:, 6] == 1) & (r[:, 5] < .1) & M.live()]; f = np.linspace(-.98, .98, 5); P = d[:, None, :2] + d[:, None, 2:4] * (f[None, :, None] * d[:, 4][:, None, None]); x, z = P[..., 0], P[..., 1]
    cx, cz = np.floor(x / 120 + .5), np.floor(z / 120 + .5); wx, wz = M.street_w(cx, cz); brk = (np.maximum(abs(x - cx * 120) - wx, abs(z - cz * 120) - wz) < 8.31) & M.blvd_cell(cx, cz) & (x * x + z * z > 78000)
    hub, _ = M.hub(x, z); kd = np.nan_to_num(ow.kerb_dist(x, z), nan=-1.); return d, P, ~brk & ~hub & (kd > -.02) & (abs(x) <= 960) & (abs(z) <= 960), (cx, cz, wx, wz)


def junction_lines():
    """visible lines inside the junction square of the regular grid, per junction"""
    d, P, v, (cx, cz, wx, wz) = visible(); x, z = P[..., 0], P[..., 1]; ins = v & (abs(x - cx * 120) < wx - .9) & (abs(z - cz * 120) < wz - .9) & (np.hypot(x, z) > R_RING); out = {}
    for i, k in zip(*np.nonzero(ins)):
        c = (int(cx[i, k]), int(cz[i, k])); out.setdefault(c, set()).add(i)
    return [dict(x=c[0] * 120, z=c[1] * 120, lines=len(v), length=round(float(sum(2 * d[i, 4] for i in v)), 1)) for c, v in sorted(out.items())]


def ring_halves():
    """zebra groups on the outer boulevard (|axis| = 960): the city half ends at 960, the coast half (960..973) has none"""
    g = json.load(open(M.OUT + "/grid.json"))["zebra"]; out = []
    for q in g:
        a = max(abs(q["x"]), abs(q["z"]))
        horizontal = abs(q["heading"]) < 1 or abs(q["heading"] - 180) < 1      # stripes along x: people walk along z
        across_ring = (abs(q["x"]) > 945 and not horizontal) or (abs(q["z"]) > 945 and horizontal)
        if a > 945 and across_ring: out.append(dict(id=q["id"], x=q["x"], z=q["z"], length=q["cross_len"], stripes=q["n"]))
    return out


def doubled():
    """pairs of visible lines, nearly parallel, 5 cm..1.3 m apart and more than 1 m side by side"""
    d, P, v, _ = visible(); d = d[v.any(1)]; o = np.argsort(d[:, 0]); d = d[o]; out = []
    for i in range(len(d)):
        a, b = i + 1, np.searchsorted(d[:, 0], d[i, 0] + 4.6); q = d[a:b]; q = q[abs(q[:, 1] - d[i, 1]) < 4.6]
        if not len(q): continue
        e = q[:, :2] - d[i, :2]; u = d[i, 2:4]; al = e @ u; la = abs(e[:, 0] * u[1] - e[:, 1] * u[0]); par = abs(q[:, 2] * u[1] - q[:, 3] * u[0]) < math.sin(math.radians(8)); sh = np.minimum(d[i, 4], al + q[:, 4]) - np.maximum(-d[i, 4], al - q[:, 4]); m = par & (la > .05) & (la < 1.3) & (sh > 1.)
        for k in np.flatnonzero(m): out.append((float(d[i, 0]), float(d[i, 1]), float(la[k]), float(sh[k])))
    return np.array(out).reshape(-1, 4)


def crossed():
    """pairs of visible lines that cut through each other at more than 15 degrees"""
    d, P, v, _ = visible(); d = d[v.any(1)]; o = np.argsort(d[:, 0]); d = d[o]; out = []
    for i in range(len(d)):
        q = d[i + 1:np.searchsorted(d[:, 0], d[i, 0] + 4.6)]; q = q[abs(q[:, 1] - d[i, 1]) < 4.6]
        if not len(q): continue
        cr = d[i, 2] * q[:, 3] - d[i, 3] * q[:, 2]; ok = abs(cr) > math.sin(math.radians(15)); q, cr = q[ok], cr[ok]; e = q[:, :2] - d[i, :2]; t = (e[:, 0] * q[:, 3] - e[:, 1] * q[:, 2]) / cr; s = (e[:, 0] * d[i, 3] - e[:, 1] * d[i, 2]) / cr
        for k in np.flatnonzero((abs(t) < d[i, 4]) & (abs(s) < q[:, 4])): out.append(tuple((d[i, :2] + d[i, 2:4] * t[k]).tolist()))
    return np.array(out).reshape(-1, 2)


def cluster(p, r=20.):
    out = []
    for q in p:
        for c in out:
            if math.hypot(q[0] - c[0], q[1] - c[1]) < r: c[2] += 1; break
        else: out.append([float(q[0]), float(q[1]), 1])
    return out


def main():
    j = junction_lines(); h = ring_halves(); w = doubled(); c = crossed(); wc = cluster(w); cc = cluster(c)
    print("junctions of the outer grid with old lines through them", len(j), "lines", sum(q["lines"] for q in j), "metres", round(sum(q["length"] for q in j))); print("   ", [(q["x"], q["z"], q["lines"]) for q in j][:40])
    print("ring half crossings", len(h), h[:3]); print("doubled line pairs", len(w), "places", len(wc), "side by side metres", round(float(w[:, 3].sum()), 1) if len(w) else 0, "gap p50", round(float(np.median(w[:, 2])), 2) if len(w) else 0, [[round(v, 1) for v in q] for q in sorted(wc, key=lambda q: -q[2])[:14]])
    inn = np.hypot(c[:, 0], c[:, 1]) < R_RING if len(c) else np.zeros(0, bool); print("lines crossing each other", len(c), "inner", int(inn.sum()), "places", len(cc), [[round(v, 1) for v in q] for q in sorted(cc, key=lambda q: -q[2])[:14]])
    json.dump(dict(junction=j, half=h, doubled=[[round(v, 2) for v in q] for q in wc], crossed=[[round(v, 2) for v in q] for q in cc]), open(M.OUT + "/extra.json", "w")); return j, h, wc, cc


if __name__ == "__main__": main()
