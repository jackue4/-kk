"""SCN-11 markings: painted faces that are real geometry (harbor decals, island, hill, slope street, Takeshita, coast ring boulevard): height above the surface under them,
burial, and paint on paint. python mkpaint.py -> paint.json"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../../.."))      # 默认查自己所在的工程
import mkcore as M, numpy as np, json, owlib as ow
NEAR = .2; RES = lambda z: z * z / (NEAR * 2 ** 24)      # metres of depth one 24-bit step covers at z


def pts(T):
    """4 interior points per triangle"""
    w = np.array([[1/3, 1/3, 1/3], [.7, .15, .15], [.15, .7, .15], [.15, .15, .7]]); return np.einsum("kj,tjc->tkc", w, T)


def over(paint, under, name, lim=.2):
    """gap of every paint face to the next surface below, and whatever covers it"""
    T = paint.tri(); P = pts(T); n = len(P); x, y, z = P[..., 0].ravel(), P[..., 1].ravel(), P[..., 2].ravel(); D = ow.Drop(under); yb, tb = D.top(x, z, y - 1e-3); yt, tt = D.top(x, z, y + .5); g = (y - yb).reshape(n, 4); cv = (yt - y).reshape(n, 4); return P, g, cv, tb.reshape(n, 4), D


def summ(name, P, g, cv, area, sel=None):
    ok = np.isfinite(g) & (g < .3); gm = np.where(ok, g, np.nan); r = dict(name=name, faces=len(P), area=round(float(area.sum()), 1), gap_p5=round(float(np.nanpercentile(gm, 5)), 4), gap_p50=round(float(np.nanmedian(gm)), 4), gap_p95=round(float(np.nanpercentile(gm, 95)), 4), no_surface=round(float((~ok).mean()), 3), under_6cm=round(float((gm[ok] < .0595).mean()), 3), buried=round(float((cv > .004).mean()), 4))
    b = np.flatnonzero((cv > .004).any(1)); r["buried_at"] = [[round(float(v), 2) for v in P[i, 0]] + [round(float(np.nanmax(cv[i])), 3)] for i in b[np.argsort(-np.nanmax(cv[b], 1))][:12]] if len(b) else []; r["fight_from_m"] = round(float((max(r["gap_p5"], 1e-5) * NEAR * 2 ** 24) ** .5)); print(json.dumps(r)); return r


def upf(m, lays, blk=None):
    f, a = m.face(); s = (f[:, 1] > .9) & np.isin(np.round(m.lay).astype(int), lays)
    if blk: s &= np.array([any(b in n for b in blk) for n in m.blocks])[m.blk]
    q = m.pick(s); return q, a[s]


def main():
    out = []
    # harbor decals on the land mesh
    p = ow.layer("harbor_paint"); land = ow.layer("harbor_land"); base = ow.layer("harbor_base")
    for nm, l in (("harbor zebra", 10), ("harbor stop bar / flat paint", 4), ("harbor yellow box", 15), ("harbor arrow", 60), ("harbor 93", 93), ("harbor 130", 130), ("harbor 134", 134)):
        q, a = upf(p, [l]); P, g, cv, t, D = over(q, land, nm); out.append(summ(nm, P, g, cv, a))
    lay = np.round(p.lay).astype(int); f, a = p.face(); up = f[:, 1] > .9
    for A, B in ((10, 4), (10, 15), (10, 60), (4, 60), (4, 15), (60, 15), (10, 130), (10, 93)):
        q = p.pick(up & (lay == A)); r = p.pick(up & (lay == B)); P = pts(q.tri()); D = ow.Drop(r); y, t = D.top(P[..., 0].ravel(), P[..., 2].ravel()); y = y.reshape(len(P), 4); h = np.isfinite(y) & (abs(y - P[..., 1]) < .3); i = np.flatnonzero(h.any(1)); aa = a[up & (lay == A)]
        rec = dict(name="harbor overlap %d on %d" % (A, B), faces=int(len(i)), area=round(float((aa * h.mean(1)).sum()), 1), dy=round(float(np.nanmedian(abs(y - P[..., 1])[h])), 4) if len(i) else 0, at=[[round(float(v), 1) for v in P[k, 0]] for k in i[:: max(1, len(i) // 12)][:12]]); out.append(rec); print(json.dumps(rec))
    # island + viaduct paint
    dt, st = ow.layer("cu_dt"), ow.layer("cu_st"); q, a = upf(dt, [-1]); P, g, cv, t, D = over(q, st, "cu"); y0 = P[:, 0, 1]; ov = np.nanmin(np.where(np.isfinite(g), g, 9), 1) < .13
    for nm, m in (("island ground paint (cu_dt FLAT, gap < 13 cm)", ov & (a > .05)),): out.append(summ(nm, P[m], g[m], cv[m], a[m])); print("  y levels", np.unique(np.round(y0[m], 2), return_counts=True))
    # hill
    st = ow.layer("machi_st"); q, a = upf(st, [-1, 0, 1, 4, 5, 16, 25]); P, g, cv, t, D = over(q, st, "machi"); L = np.round(q.lay).astype(int); ov = np.nanmin(np.where(np.isfinite(g), g, 9), 1) < .12
    for l in np.unique(L[ov]):
        m = ov & (L == l)
        if a[m].sum() > 3: out.append(summ("hill lay %d over another face" % l, P[m], g[m], cv[m], a[m]))
    # ce
    ce = ow.layer("ce_room")
    for b in ("DogenGround", "TakeGround", "ShrineGround"):
        q, a = upf(ce, [-1], [b]); u = ce.pick(np.array([b in n for n in ce.blocks])[ce.blk])
        if not len(q.idx): continue
        P, g, cv, t, D = over(q, u, b); out.append(summ(b + " flat paint", P, g, cv, a))
        gc = ow.mesh("ground_core", (P[..., 0].min() - 2, P[..., 2].min() - 2, P[..., 0].max() + 2, P[..., 2].max() + 2)); D2 = ow.Drop(gc); y2, _ = D2.top(P[:, 0, 0], P[:, 0, 2]); d = y2 - P[:, 0, 1]; print("   ground_core minus paint", np.nanpercentile(d, [0, 5, 50, 95, 100]).round(3) if np.isfinite(d).any() else "none")
    # coast ring boulevard slabs
    cs = ow.layer("coast_st"); cr = ow.layer("coast_road"); q, a = upf(cs, [-1]); c = q.tri().mean(1); m = (np.maximum(abs(c[:, 0]), abs(c[:, 2])) > 930) & (np.maximum(abs(c[:, 0]), abs(c[:, 2])) < 974) & (np.minimum(abs(c[:, 0]), abs(c[:, 2])) < 945); q = q.pick(m); a = a[m]; P, g, cv, t, D = over(q, cr, "ring"); out.append(summ("ring boulevard slabs over coast road", P, g, cv, a))
    gc = ow.layer("ground_core"); gc = gc.pick(gc.lay != 1); t = gc.tri().mean(1); gc = gc.pick(np.maximum(abs(t[:, 0]), abs(t[:, 2])) > 920); P, g, cv, t, D = over(q, gc, "ring core"); out.append(summ("ring boulevard slabs over ground_core", P, g, cv, a))
    cc = np.concatenate([P[:, 0], a[:, None]], 1); np.save(M.OUT + "/ring_slabs.npy", cc)
    json.dump(out, open(M.OUT + "/paint.json", "w"), indent=1)


if __name__ == "__main__": main()
