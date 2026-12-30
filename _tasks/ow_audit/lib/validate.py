"""checks of the offline model against recorded numbers and against independent data. Prints one line per check."""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../.."))      # 默认查自己所在的工程
import hashlib, sys, time
import numpy as np
import owlib as ow
from owio import pack, room, DATA, SRC
T0 = time.time()


def say(ok, name, text):
    print("%-4s %-28s %s" % ("ok" if ok else ("DIFF" if ok is False else "info"), name, text), flush=True)


# --- 0 room bake is current
def stamp(k):
    path = SRC + "scripts/%s.gd" % k.split("#")[0]
    t = open(path, encoding="utf-8").read().replace("\r\n", "\n")
    if "#" in k:
        a = t.find("\nfunc %s(" % k.split("#")[1])
        b = t.find("\nfunc ", a + 1)
        t = t[a:b] if b >= 0 else t[a:]
    return hashlib.md5(t.encode("utf-8")).hexdigest()


for f in ("room_city.bin", "room_mesh.bin"):
    c = room(f).head["code"]
    bad = [k for k in c if stamp(k) != c[k]]
    say(not bad, "room bake " + f, "%d script stamps, stale: %s" % (len(c), bad))

# --- 1 grid
raw, g = ow.grid_raw(), ow.grid()
lo, hi = (int(raw.terr.min()) - 5000) * .01, (int(raw.terr.max()) - 5000) * .01
say(abs(lo + 3.11) < .006 and abs(hi - 21.94) < .006, "terrain range", "%.2f..%.2f, meta.json %s" % (lo, hi, ow.meta()["terrain_range"]))
mc = pack("machi.bin")
r = [int(v) for v in mc.head["rect"]]
own = mc.arr("own", np.uint8).reshape(r[3], r[2]) != 0
s = np.s_[r[1] + 1024:r[1] + 1024 + r[3], r[0] + 1024:r[0] + 1024 + r[2]]
say((g.terr[s][own] == mc.arr("terr", "<u2").reshape(r[3], r[2])[own]).all() and (g.rgba[s][own] == mc.arr("ground", np.uint8).reshape(r[3], r[2], 4)[own]).all(), "machi overlay", "%d own cells: height and ground colour equal machi.bin" % own.sum())
px = pack("hero.bin").i32("trim.px", 2)
say((g.bid.ravel()[px[:, 0]] == 0).all() and len(px) == 3012, "hero trim", "%d footprint cells cleared (bake says 3012)" % len(px))
B = ow.buildings()
say(len(B["base"]) == 951 + 461 and int(B["core"].sum()) == 293, "building table", "950 + 461 ce lots, core %d; states %s" % (B["core"].sum(), dict(zip(*[v.tolist() for v in np.unique(B["state"][1:], return_counts=True)]))))

# --- 2 meshes
a, b = ow.layer("city_bld"), ow.layer("city_bld_cut")
say(len(a) + len(b) == 13390 * 2, "city_bld triangles", "%d kept + %d cut = %d; meta quads 13390 x 2" % (len(a), len(b), len(a) + len(b)))
bid = a.aux.astype(int)
top = np.full(len(B["base"]), -1e9); np.maximum.at(top, bid, a.pos[a.idx][:, :, 1].max(1))
seen = np.unique(bid)
d = np.abs(top[seen] - B["top"][seen])
say(d.max() < .02, "roof height = b_top", "%d buildings drawn, max |mesh top - table top| %.3f m, over 2 cm: %s" % (len(seen), d.max(), seen[d > .02][:10].tolist()))
std = np.nonzero(B["state"] == "std")[0]
say(set(std) == set(seen), "std = drawn", "std without mesh %s ; mesh without std %s" % (sorted(set(std) - set(seen))[:12], sorted(set(seen) - set(std))[:12]))
kb = set(int(v) for v in pack("hero.bin").head["kill_bids"])
hb = set(np.unique(ow.layer("hero").aux).astype(int).tolist()) - {0}
say(hb <= kb, "hero ids", "%d ids drawn, %d killed, missing %s extra %s" % (len(hb), len(kb), sorted(kb - hb)[:10], sorted(hb - kb)[:10]))
gc = ow.layer("ground_core")
nr = ow.replaced_ground(gc.pos[:, 0], gc.pos[:, 2])
v = np.unique(gc.idx[gc.lay == 0])
v = v[~nr[v]]
e = np.abs(gc.pos[v, 1] - ow.core_height(gc.pos[v, 0], gc.pos[v, 2], raw=True))
say(e.max() < .02, "ground_core verts", "%d surface vertices outside replaced areas vs raw height: max %.4f m, p99 %.4f" % (len(v), e.max(), np.quantile(e, .99)))
e2 = np.abs(gc.pos[v, 1] - ow.core_height(gc.pos[v, 0], gc.pos[v, 2]))
say(e2.max() < .2, "ground_core vs patched", "same vertices vs patched walk height: max %.3f m, over 5 cm %d" % (e2.max(), (e2 > .05).sum()))
h = ow.layer("harbor_land")
v = np.unique(h.idx)
y = ow.harbor_dem(h.pos[v, 0], h.pos[v, 2])
k = np.isfinite(y) & (y > 0) & (h.pos[v, 2] >= 1280)
e = np.abs(h.pos[v[k], 1] - y[k])
say((e < .0062).mean() > .98, "harbor_land verts", "%d vertices vs DEM: median %.4f m, p98 %.4f, max %.3f" % (k.sum(), np.median(e), np.quantile(e, .98), e.max()))
c = ow.layer("coast_land")
v = np.unique(c.idx)
e = np.abs(c.pos[v, 1] - ow.coast_grid_height(c.pos[v, 0], c.pos[v, 2]))
say(np.quantile(e, .5) < .1, "coast_land verts", "%d vertices vs coast height field: median %.3f, p90 %.3f, max %.2f (mesh is decimated / skirted)" % (len(v), np.median(e), np.quantile(e, .9), e.max()))
f = pack("hb_fair.bin").head["tris"]
say(len(ow.layer("fair")) == sum(f.values()), "fair triangles", "%d, head sum %d" % (len(ow.layer("fair")), sum(f.values())))
f = sum(int(q[4]) for q in pack("hb_city.bin").head["groups"])
n = sum(len(ow.layer("harbor_" + t)) for t in ("land", "paint", "base", "mid", "fine", "far"))
say(n == f, "harbor triangles", "%d, head sum %d" % (n, f))
for f, l in (("hb_center.bin", ("center", "center_deck", "center_crown")), ("hb_plaza.bin", ("plaza",)), ("hb_festival.bin", ("festival",)), ("hb_summit.bin", ("summit",))):
    q = sum(int(x[2]) for x in pack(f).head["groups"])
    n = sum(len(ow.layer(x)) for x in l)
    say(n == q, f, "%d triangles, head sum %d" % (n, q))
say(len(ow.layer("coast_rail_sky")) == 5692, "sky rail", "%d triangles (SCN-05 card: PC 5692)" % len(ow.layer("coast_rail_sky")))
g1 = pack("hb_girder.bin").head["parts"]
say(sum(int(p[1][-1]) for p in g1) // 3 + len(pack("hb_girder.bin").i32("gates.idx", 3)) <= len(ow.layer("girder")), "girder", "%d triangles; last LOD prefixes %s" % (len(ow.layer("girder")), [p[1][-1] // 3 for p in g1]))

# --- 3 solids
E = ow.elevated_solids()
A = pack("hb_girder.bin").f32("anchors", 7)
say(E.shape == A.shape and np.abs(E - A).max() < 1e-4, "elevated solids", "%d rows (%d segments kept of 145) equal hb_girder anchors, max diff %.1e" % (len(E), len(ow.elevated()), np.abs(E - A).max()))
want = dict(harbor=pack("hb_city.bin").head["solid_count"], center=77, plaza=752, fair=1604, coast=2047, machi=2979, cu=5912)
got = {k: len(ow.solid_boxes(k)) for k in want}
say(got == want, "solid counts", str(got))
# brute force comparison of the hashed query
rng = np.random.default_rng(3)
S = ow.solids()
xs, zs = rng.uniform(-1000, 1900, 400), rng.uniform(-1500, 1900, 400)
bo = S.s[rng.integers(0, len(S.s), 400)]
xs, zs = np.r_[xs, bo[:, 0]], np.r_[zs, bo[:, 1]]
y, w = S.top(xs, zs)
bf = np.full(len(xs), -1e9)
for i in range(len(xs)):
    dx, dz = xs[i] - S.s[:, 0], zs[i] - S.s[:, 1]
    u = dx * S.s[:, 2] + dz * S.s[:, 3]
    m = (np.abs(u) <= S.s[:, 4]) & (np.abs(dz * S.s[:, 2] - dx * S.s[:, 3]) <= S.s[:, 5])
    if m.any():
        bf[i] = (S.s[m, 6] + (S.s[m, 7] - S.s[m, 6]) * (u[m] / S.s[m, 4] * .5 + .5)).max()
say(np.abs(y - bf).max() < 1e-9, "solid query", "800 points equal a brute force scan, %d hits" % (bf > -1e8).sum())

# --- 4 tables
P = ow.road_paint_sheet()
say((P["stripes"], P["dashes"]) == (len(ow.props("stripes", raw=True)), len(ow.props("dashes", raw=True))), "paint counts", "%d stripes %d dashes, sheet entries %d" % (P["stripes"], P["dashes"], P["entries"]))
M = ow.markings()
dash = M[:, 6] == 1
cl = ow.ground_class(M[:, 0], M[:, 2], raw=True)
say((cl[dash] == 1).mean() > .95, "dashes on road", "%.1f%% of dash centres and %.1f%% of stripe centres lie on class road (raw grid)" % ((cl[dash] == 1).mean() * 100, (cl[~dash] == 1).mean() * 100))
nv, ln = ow.nav(), ow.lanes()
th = pack("hb_trails.bin").head
say(nv["base_nodes"] == th["nodes"] and nv["base_edges"] == th["edges"] and nv["start"][-1] == len(nv["to"]) and nv["to"].max() < len(nv["xz"]), "nav", "%d nodes / %d edges as in hb_trails, %d after corners, edge length median %.2f max %.1f" % (th["nodes"], th["edges"], len(nv["xz"]), *np.quantile(np.linalg.norm(nv["xz"][nv["frm"]] - nv["xz"][nv["to"]], axis=1), [.5, 1])))
ends = ln["p"][ln["start"] + ln["count"] - 1]
nx = ln["next"]
k = nx[:, 0] >= 0
gap = np.linalg.norm(ends[k] - ln["p"][ln["start"][nx[k, 0]]], axis=1)
say(np.quantile(gap, .99) < 1., "lanes", "%d lanes (%d harbor); end to next start gap median %.3f p99 %.3f max %.2f m" % (len(ln["start"]), ln["src"].sum(), np.median(gap), np.quantile(gap, .99), gap.max()))
R = ow.roads()
e = np.abs(R["coast.coast"]["p"][:, 1] - ow.solid_top(R["coast.coast"]["p"][:, 0], R["coast.coast"]["p"][:, 2])[0])
gy = np.abs(R["coast.coast"]["p"][:, 1] - ow.ground(R["coast.coast"]["p"][:, 0], R["coast.coast"]["p"][:, 2]))
say(np.median(np.minimum(e, gy)) < .15, "coast road line", "%d roads; coast road centre vs ground or deck: median %.3f p95 %.2f m; length %.0f (head %.0f)" % (len(R), np.median(np.minimum(e, gy)), np.quantile(np.minimum(e, gy), .95), np.linalg.norm(np.diff(R["coast.coast"]["p"], axis=0), axis=1).sum(), R["coast.coast"]["info"]["len"]))

k = ow.kerb_dist(M[dash][:, 0], M[dash][:, 2])
q = ~ow.replaced_ground(M[dash][:, 0], M[dash][:, 2]) & (np.abs(M[dash][:, 0]) < 955) & (np.abs(M[dash][:, 2]) < 955)
say((k[q] > 0).mean() > .97, "kerb field", "%.1f%% of %d dash centres on the road side, median %.2f m from the kerb" % ((k[q] > 0).mean() * 100, q.sum(), np.median(k[q])))
rr = room("room_mesh.bin")
rb = np.frombuffer(rr.raw("co.roofs"), "<f4").reshape(-1, 16)
rk, rx_, rz_, ry_, rt_ = ow.roof_spots(True)
at, worst = 0, 0.
for kk, cnt in rr.head["roofs"]:
    a = rb[at:at + cnt // 16]
    at += cnt // 16
    m = rk == kk[2]
    worst = max(worst, np.abs(np.c_[rx_[m], ry_[m], rz_[m]] - a[:, [3, 7, 11]]).max() if m.sum() == len(a) else 9e9)
say(worst < 1e-3, "random numbers", "phone roof items regenerated with PCG32: %d of %d equal room_mesh co.roofs, max offset %.1e m" % (len(rk), len(rb), worst))
lp = ow.layer("life_props")
gd = lp.origin()
su = lp.pid == lp.names().index("rail")
e = gd[su, 1] - np.maximum(ow.ground(gd[su, 0], gd[su, 2]), ow.solid_top(gd[su, 0], gd[su, 2], gd[su, 1] + .6, bld=False)[0])
say(np.abs(e - .02).max() < .01, "street props", "%d railings stand 0.02 m over the modelled floor, spread %.4f..%.4f" % (su.sum(), e.min(), e.max()))

# --- 5 trains and rides
ct = ow.coast_train()
for i, r in enumerate(ct.routes):
    t = r["len"] / r["v"] + len(r["stops"]) * (ct.DWELL + r["v"] / ct.ACC)
    say(abs(t - 900) < .1, "coast route %d" % i, "%s: %.0f m, %.2f m/s, lap %.2f s, stops %s" % ("+".join(r["names"]), r["len"], r["v"], t, ["%s@%.0f" % (n, s) for s, n in r["stops"]]))
w = 0
for i, r in enumerate(ct.routes):
    s = np.arange(30, r["len"] - 30, .5)
    m = ct.pose(i, s, 2).reshape(-1, 3, 4)
    for c in (0, 4):
        q = ct.pose(i, s, c).reshape(-1, 3, 4)
        ctr = q[:, :, 3] - m[:, :, 3]
        for zz in (-6.6, 6.6):
            for xx in (-1.36, 1.36):
                w = max(w, np.abs(np.einsum("ni,ni->n", ctr + q[:, :, 0] * xx + q[:, :, 2] * zz, m[:, :, 0])).max())
say(abs(w - 12.44) < .4, "coast train bend", "largest sideways reach of an end car against the middle car %.2f m (SCN-05 card: 12.44)" % w)
ht = ow.harbor_train()
for i in (0, 1):
    a_, b_ = ht.reach(i)
    say(True, "shiosai track %d" % i, "length %.1f m, middle car runs s %.1f..%.1f in %.2f s, ends at %s and %s" % (ht.routes[i]["len"], a_, b_, ht.routes[i]["duration"], np.round(ht.point(i, a_), 1).tolist(), np.round(ht.point(i, b_), 1).tolist()))
for r in ow.rides():
    print("     ride %-12s %-6s box %s" % (r["name"], r["type"], np.round(r["box"], 1).tolist()))
pk = ow.parked_cars()
say(None, "parked cars", "%d picks, %d kept in the city, %d dropped for lanes, %d harbor" % (pk["picked"], (pk["tag"] < 100000).sum(), pk["dropped"], (pk["tag"] >= 100000).sum()))
say(abs(float(ow.ground(22, 26))) < 2, "spawn", "ground(22,26) = %.3f, class %d, solid %s" % (ow.ground(22, 26), ow.ground_class(22, 26), ow.solid_top(22, 26)))
# --- 6 ce room meshes against the height grid and the collision lots
c = ow.layer("ce_room")
for nm in ("ShrineGround", "TakeGround", "DogenGround"):
    s = c.pick(c.blk == c.blocks.index("room_mesh.bin:" + nm))
    D = ow.Drop(s)
    q = {"S": "shrine", "T": "takeshita", "D": "dogenzaka"}[nm[0]]
    x0, z0, w_, d_ = ow.CE_SITES[q]
    x, z = rng.uniform(x0 + 1, x0 + w_ - 1, 4000), rng.uniform(z0 + 1, z0 + d_ - 1, 4000)
    k = ow.bid_at(x, z) == 0
    t, _ = D.top(x[k], z[k])
    e = np.abs(t - ow.ground(x[k], z[k]))
    say(np.nanmedian(e) < .1, nm, "mesh vs walk height at %d open points: median %.3f p90 %.3f m, no mesh %.1f%%" % (k.sum(), np.nanmedian(e), np.nanquantile(e, .9), np.isnan(t).mean() * 100))
D = ow.Drop(c)
ce = np.nonzero(B["state"] == "ce")[0]
bx = B["box"][ce]
t, _ = D.top(bx[:, [0, 2]].mean(1), bx[:, [1, 3]].mean(1))
e = t - B["top"][ce]
say(np.nanmedian(np.abs(e)) < 1.5, "ce lots", "%d lots: drawn height at centre minus table top median %.2f, p5 %.2f, p95 %.2f, no mesh %d" % (len(ce), np.nanmedian(e), np.nanquantile(e, .05), np.nanquantile(e, .95), np.isnan(t).sum()))
print("total %.1f s" % (time.time() - T0))
