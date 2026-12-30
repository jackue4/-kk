"""SCN-11 markings: clean replacement for the scramble at the origin. Four side crossings (4 m) + two diagonals (4 m), every stripe an exact rectangle on the
ground shader's paint sheet, no overlaps. python design.py -> scramble_design.json, scramble_design.png"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../../.."))      # 默认查自己所在的工程
import mkcore as M, mkgrid as Q, numpy as np, json, cv2, math, owlib as ow
W, PITCH, KERB, GAP = .45, .90, .30, .55      # stripe width, pitch, clear distance to the kerb line, clear distance between groups
SIZES = [4.0, 3.0, 2.0]                        # stripe lengths; road_paint.bin holds 8 size types, 4 are in use today
unit = lambda v: np.asarray(v, float) / np.hypot(*v)
rect = lambda c, u, hl, hs: Q.quad(np.r_[c, u, hl, hs])
kd = lambda p: np.nan_to_num(ow.kerb_dist(p[..., 0], p[..., 1]), nan=9.)


def inside(poly, p, grow=0.):
    """points inside a convex polygon grown by `grow` metres (half planes, vectorised)"""
    q = np.asarray(poly, float); e = np.roll(q, -1, 0) - q; n = np.stack([e[:, 1], -e[:, 0]], 1) / np.hypot(*e.T)[:, None]; s = np.sign(((q.mean(0) - q) * n).sum(1)); return (((p[:, None] - q[None]) * n[None]).sum(2) * s > -grow).all(1)


def run(c, u, length, block):
    """longest piece of the stripe axis that is on the road and clear of the blocked polygons, both stripe edges tested"""
    t = np.arange(-length / 2, length / 2 + .001, .05); v = np.array([-u[1], u[0]]); ok = np.ones(len(t), bool)
    for s in (-W / 2, 0, W / 2):
        p = c + v * s + u * t[:, None]; ok &= kd(p) > KERB
        for b in block: ok &= ~inside(b, p, GAP)
    e = np.flatnonzero(np.diff(np.r_[0, ok.astype(int), 0]));
    if not len(e): return None
    k = np.argmax(e[1::2] - e[::2]); return t[e[2 * k]], t[e[2 * k + 1] - 1]


def ladder(name, a, b, width, block, square=True):
    """stripes along a -> b, perpendicular to the walking direction; keeps the full-width rhythm and shortens the end stripes to one of SIZES"""
    a, b = np.array(a, float), np.array(b, float); L = np.hypot(*(b - a)); w = (b - a) / L; u = np.array([-w[1], w[0]]); n = int(round((L - W) / PITCH)); s0 = (L - n * PITCH) / 2; out = []
    for k in range(n + 1):
        c = a + w * (s0 + k * PITCH); r = run(c, u, width, block)
        if r is None or r[1] - r[0] < SIZES[-1] - .05: continue
        ln = next(q for q in SIZES if q <= r[1] - r[0] + .06); m = 0. if ln >= width - .01 else float(np.clip(0, r[0] + ln / 2, r[1] - ln / 2)); out.append((c + u * m, u, ln))
    return dict(name=name, a=a, b=b, width=width, rows=out)


def main():
    sides = [("W", (-20.8, -14.), (-20.8, 9.), 4.), ("E", (11.0, -7.), (11.0, 12.), 4.), ("S-west", (-28., 16.4), (-12., 16.4), 4.), ("S-east", (-4., 16.4), (9., 16.4), 4.)]
    st = json.load(open(M.OUT + "/grid.json"))["zebra"]; N = min((q for q in st if 1 < q["x"] < 11 and -19 < q["z"] < -9), key=lambda q: abs(q["x"] - 6)); a = math.radians(N["heading"]); u = np.array([math.cos(a), math.sin(a)]); u = u if u[1] < 0 else -u; w = np.array([-u[1], u[0]]); c = np.array([N["x"], N["z"]]) + u * 1.; print("north leg axis", u.round(3), "band centre", c.round(2)); sides.append(("N", c - w * 7, c + w * 7, 4.))
    G = []
    for nm, a, b, wd in sides:      # trim to the kerbs, then centre the rhythm between them
        a, b = np.array(a, float), np.array(b, float); t = np.linspace(0, 1, 400)[:, None]; p = a + (b - a) * t; w = unit(b - a); u = np.array([-w[1], w[0]]); ok = np.min([kd(p + u * s) for s in (-1.9, 0, 1.9)], 0) > KERB; mid = len(t) // 2; e = np.flatnonzero(np.diff(np.r_[0, ok.astype(int), 0])); k = np.argmax(e[1::2] - e[::2]); a2, b2 = p[e[2 * k]], p[e[2 * k + 1] - 1]; G.append(ladder(nm, a2, b2, wd, []))
    hull = lambda g: cv2.convexHull(np.vstack([rect(c, u, l / 2, W / 2) for c, u, l in g["rows"]]).astype(np.float32)).reshape(-1, 2)
    blk = [hull(g) for g in G]
    D1 = ladder("D1 NW-SE", (-1.9, -7.2), (7.3, 12.6), 4., blk); G.append(D1); h1 = hull(D1)
    D2 = ladder("D2 NE-SW", (10.9, -5.6), (-18.4, 7.7), 4., blk + [h1]); G.append(D2)
    rows, polys = [], []
    for g in G:
        for c, u, l in g["rows"]: rows.append([round(float(c[0]), 2), round(float(c[1]), 2), round(math.atan2(-u[1], u[0]), 4), W, l]); polys.append(rect(c, u, l / 2, W / 2))
        g["poly"] = [[round(float(v), 2) for v in p] for p in hull(g)]; print(g["name"], len(g["rows"]), "stripes, lengths", dict(zip(*np.unique([r[2] for r in g["rows"]], return_counts=True))), "hull", g["poly"])
    ov = sum(Q.inter(polys[i], polys[j]) for i in range(len(polys)) for j in range(i + 1, len(polys)) if np.abs(polys[i].mean(0) - polys[j].mean(0)).max() < 6); mk = min(float(kd(np.array([p])).min()) for p in polys); print("stripes", len(rows), "overlap m2", round(ov, 4), "min distance of a stripe corner to the kerb line", round(mk, 3))
    # stop lines: 0.45 wide, 1.0 m clear of the band, from the centre line to 0.35 m off the kerb, traffic keeps left
    stops = []
    for nm, c, u in (("W", np.array([-24.1, -2.]), np.array([0., 1.])), ("E", np.array([14.3, 3.]), np.array([0., 1.])), ("N", None, None), ("S-west", np.array([-18., 19.9]), np.array([1., 0.]))):
        if nm == "N": g = [q for q in G if q["name"] == "N"][0]; up = sides[-1]; ax = -unit(np.array([-(up[2] - up[1])[1], (up[2] - up[1])[0]])); ax = ax if ax[1] < 0 else -ax; c = (np.array(up[1]) + np.array(up[2])) / 2 + ax * (2 + 1. + .225); u = np.array([-ax[1], ax[0]])
        t = np.arange(-20, 20, .05); p = c + u * t[:, None]; ok = kd(p) > .35; i0 = len(t) // 2; lo = i0 - np.argmax(~ok[i0::-1]) + 1; hi = i0 + np.argmax(~ok[i0:]) - 1; A, B = p[lo], p[hi]; m = (A + B) / 2
        half = dict(W=(m, A if A[1] < B[1] else B), E=(m, A if A[1] > B[1] else B), N=(m, A if A[0] > B[0] else B)).get(nm, (A, B)); q = [np.round(v, 2).tolist() for v in half]; stops.append(dict(leg=nm, a=q[0], b=q[1])); print("stop line", nm, q)
    json.dump(dict(stripe_rows_x_z_angle_width_length=rows, groups=[dict(name=g["name"], walk_from=g["a"].round(2).tolist(), walk_to=g["b"].round(2).tolist(), width=g["width"], hull=g["poly"], stripes=len(g["rows"])) for g in G], stop_lines=stops, sizes=SIZES), open(M.OUT + "/scramble_design.json", "w"), indent=1)
    x0, z0, ppm = -48, -30, 14; X, Z = np.meshgrid(np.arange(x0, 34, 1 / ppm) + .5 / ppm, np.arange(z0, 34, 1 / ppm) + .5 / ppm); k = np.nan_to_num(ow.kerb_dist(X, Z), nan=-9); im = np.zeros(X.shape + (3,), np.uint8); im[:] = M.COL["walk"]; im[k > 0] = M.COL["road"]; im[abs(k + .094) < .107] = M.COL["kerb"]; im[ow.bid_at(X, Z) > 0] = M.COL["bld"]
    P = lambda q: np.round((np.asarray(q) - [x0, z0]) * ppm).astype(np.int32)
    for q in polys: cv2.fillConvexPoly(im, P(q), (255, 255, 255), cv2.LINE_AA)
    for s in stops: cv2.line(im, tuple(int(v) for v in P(s["a"])), tuple(int(v) for v in P(s["b"])), (255, 230, 190), int(.45 * ppm))
    M.save(M.grid_lines(im, x0, z0, ppm), "scramble_design.png")


if __name__ == "__main__": main()
