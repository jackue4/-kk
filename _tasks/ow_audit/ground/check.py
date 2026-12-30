"""SCN-11 ground audit check: how buildings, floors, collision, routes and land edges meet in the Shibuya map.

  python check.py [--only fam,fam] [--reuse] [--out FILE] [--list N]
  OW_SRC=<project copy> python check.py          -> reads that copy, writes instances_fixed.json, own cache (cache_fix/)

Without OW_SRC it reads the source project, may reuse cache/, and writes instances.json.
--only refreshes just these families in the list. Prints one line per family: checked / defects / size / baseline of 2026-12-27. Exit 1 while defects remain, 2 on an error, 0 when clean.
Families whose geometry comes from GDScript or shaders at run time are marked rt: after a fix they follow only when room_city.bin / room_mesh.bin are rebaked
(or, for sill_std and sag_machi and nav_deck, when the contract below is met).

Contract for sill_std: put two blocks into hb_retail.bin: "sill.ix" i4 (4 * building count + 1, first bay of building * 4 + side) and "sill.y" f4 (floor level of
the shop band per bay). side 0 +x, 1 -x, 2 +z, 3 -z, bay order and bay count as in hb_trade() of shaders/city/city_front.gdshaderinc. Without them the band starts at base + 1.
Run it through the gate: python ../../tools/gate.py --timeout 900 -- python check.py"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../.."))      # 默认查自己所在的工程
import sys, os
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "parts"))
from gnd import *
import cols, stand, standf, traceback, re
A_ = sys.argv[1:]


def opt(k, d=None):
    return A_[A_.index(k) + 1] if k in A_ else d


REUSE = "--reuse" in A_ or not FIX
FAM = {}
BASE = json.load(open(HERE + "parts/baseline.json")) if os.path.exists(HERE + "parts/baseline.json") else {}


def family(name, sev, fix, rt=False):
    def deco(f):
        FAM[name] = (f, sev, fix, rt)
        return f
    return deco


OUT = []


def put(fam, x, y, z, size, measure, block, value, sev=None, fix=None):
    OUT.append(dict(id="", category=fam, severity=sev or FAM[fam][1], district=district(x, z), x=round(float(x), 2), y=round(float(y), 2), z=round(float(z), 2), size=round(float(size), 2),
                    measure=measure, value=round(float(value), 3), block=block, fix=fix or FAM[fam][2]))


def src(rel):
    return open(SRC + rel, encoding="utf-8").read()


# ------------------------------------------------------------------------------------------------ ordinary buildings
@family("shell", "major", "city_bake.py ring_geo: 1 m cells for both outer rings, so that the drawn wall is the collision wall")
def f_shell():
    import facade, shell
    x, z, ids, d, ln, op = facade.run()
    M, D = shell.shell()
    area = np.bincount(D[M], minlength=int(D.max()) + 1)
    k = op & (np.nan_to_num(d, nan=0) > .6)
    m = np.bincount(ids[k], weights=ln[k], minlength=len(area) + 1)
    for b in np.unique(ids[k]):
        if m[b] < 4 and area[b] < 8:
            continue
        i = np.nonzero(k & (ids == b))[0]
        w = i[np.argmax(d[i])]
        put("shell", x[w], ow.ground(x[w], z[w]), z[w], m[b], "%.0f m of wall drawn 0.6 .. %.1f m outside the collision, %d m2 can be walked into" % (m[b], d[i].max(), area[b]), "mesh.bin.gz building %d" % b, d[i].max(), sev="major" if area[b] >= 8 else "minor")
    return "%d m of open wall" % ln[op].sum()


def sill_table():
    """(first bay index per building*4+side, level per bay) or None"""
    p = owio.pack("hb_retail.bin")
    return (p.i32("sill.ix"), p.f32("sill.y")) if p.has("sill.ix") else None


@family("sill_std", "major", "bake a floor level per shop bay (pavement in front), draw the shop band and its door from it, wall or plinth below; awnings use the same level", True)
def f_sill():
    g = ow.grid(); B = ow.buildings(); std = B["state"] == "std"
    bid = g.bid; bd = owio.pack("hb_retail.bin").f32("bounds", 4)
    T = sill_table(); rows = []
    for s, (dx, dz) in enumerate(((1, 0), (-1, 0), (0, 1), (0, -1))):
        nb = np.roll(np.roll(bid, -dz, 0), -dx, 1)
        j, i = np.nonzero(std[bid] & (nb == 0))
        ok = (abs(i - 1024) < 958) & (abs(j - 1024) < 958); j, i = j[ok], i[ok]
        b = bid[j, i].astype(int); x, z = i - 1023.5 + dx * .9, j - 1023.5 + dz * .9
        ew = s < 2; q = bd[b].astype(float)
        wid = (q[:, 3] - q[:, 1]) if ew else (q[:, 2] - q[:, 0]); a = (j - 1023.5 - q[:, 1]) if ew else (i - 1023.5 - q[:, 0])
        if ew == (s % 2 == 1):
            a = wid - a
        n = np.maximum(1, np.floor(wid / 7.8 + .5)); bay = np.clip(a * n / np.maximum(wid, .1), 0, n - .001).astype(int)
        rows.append(np.c_[b, np.full(len(b), s), bay, x, z, ow.ground(x, z)])
    R = np.concatenate(rows); b, s, bay = R[:, 0].astype(int), R[:, 1].astype(int), R[:, 2].astype(int)
    lvl = B["base"][b] + 1.
    if T is not None:
        o = T[0][b * 4 + s] + bay; ok = o < T[0][b * 4 + s + 1]; lvl = np.where(ok, T[1][np.minimum(o, len(T[1]) - 1)], lvl)
    key = b.astype(np.int64) * 4096 + s * 1024 + bay; u, inv = np.unique(key, return_inverse=True)
    hi = np.full(len(u), -1e9); np.maximum.at(hi, inv, R[:, 5]); lo = np.full(len(u), 1e9); np.minimum.at(lo, inv, R[:, 5]); L = np.zeros(len(u)); L[inv] = lvl; n = np.bincount(inv)
    mid = np.c_[np.bincount(inv, R[:, 3]) / n, np.bincount(inv, R[:, 4]) / n]
    bur, rai = hi - L, L - lo
    bad = (n >= 2) & ((bur > .35) | (rai > .6))
    np.savez_compressed(CD + "sill.npz", key=u, bur=bur, rai=rai, n=n, mid=mid)
    say("   bays", int((n >= 2).sum()), "bottom of the shop band under the pavement: >0.35", int((bad & (bur > .35)).sum()), ">1.0", int((bur > 1).sum()), ">2.1 (sign under eye level)", int((bur > 2.1).sum()), "m of front >1.0:", int(n[bur > 1].sum()), "of", int(n.sum()))
    ks = u // 1024
    for q in np.unique(ks[bad]):
        i = np.nonzero(bad & (ks == q))[0]; w = i[np.argmax(np.maximum(bur[i], rai[i]))]
        put("sill_std", mid[w, 0], hi[w], mid[w, 1], n[i].sum(), "%d bays, shop floor %.2f m under the pavement (band from %.2f, pavement %.2f .. %.2f)" % (len(i), bur[w], L[w], lo[w], hi[w]), "building %d side %s" % (q // 4, "+x -x +z -z".split()[int(q % 4)]), bur[w], sev="major" if bur[w] > 1 else "minor")
    a = owio.pack("hb_retail.bin").f32("i.awn", 20); ax, az, ay = a[:, 3], a[:, 11], a[:, 7]; bb = np.zeros(len(a), int)
    for r in (.6, 1.2, 1.8, 2.6):
        for t in np.arange(8) * np.pi / 4:
            v = ow.bid_at(ax + np.cos(t) * r, az + np.sin(t) * r).astype(int); bb = np.where(bb == 0, v, bb)
    k = std[bb] & (bb > 0); off = (ay - (B["base"][bb] + 1 + np.maximum(B["floor"][bb], 3) * .763))[k]
    say("   awnings on ordinary buildings", int(k.sum()), "drawn above the shop band they belong to by >0.5 m:", int((off > .5).sum()), ">1.5 m:", int((off > 1.5).sum()))
    return "%d bays" % (n >= 2).sum()


# ------------------------------------------------------------------------------------------------ modelled storefronts
@family("sill_hero", "major", "kit.py sk_shop / sk_glaz: take the floor from the highest pavement of the bay, split bays on slopes, add a step where the sill is over 0.3 m")
def f_hero():
    import ent
    m = ow.layer("hero"); A, B, lo, hi, f, aux, lay = ent.quads(m, np.isin(m.lay, range(16, 24)))
    G = np.stack([stand.walk0(*((A + (B - A) * q) + f[:, [0, 2]] * 1.3).T) for q in (.1, .3, .5, .7, .9)], 1); c = (A + B) / 2; ln = np.linalg.norm(B - A, axis=1)
    k = (lo - G.min(1) < 1.6) & (hi > G.min(1) + .3) & (hi - lo > .6) & (ow.bid_at(c[:, 0] + f[:, 0] * 1.3, c[:, 1] + f[:, 2] * 1.3) == 0)
    bur, gap = G.max(1) - lo, lo - G.min(1)
    for i in np.nonzero(k & ((bur > .15) | (gap > .45)))[0]:
        v = bur[i] if bur[i] > .15 else gap[i]
        put("sill_hero", c[i, 0], G[i].max(), c[i, 1], ln[i], ("glass %.2f m under the pavement" if bur[i] > .15 else "sill %.2f m over the pavement, no step") % v, "hero.bin building %d lay %d" % (aux[i], lay[i]), v, sev="major" if v > .5 else "minor")
    return "%d panels" % k.sum()


@family("sill_harbor", "minor", "blocks.py frontage / return_wall: bay floor from the upper end of the bay (not its middle), bays under 4.5 m or a step where the street rises over 0.3 m")
def f_harbor():
    import ent
    m = ow.layer("harbor_mid"); tot = 0
    for L in ([74], [71, 72, 73, 75, 76, 77, 78], range(32, 40), [17, 19, 21]):
        A, B, lo, hi, f, aux, lay = ent.quads(m, np.isin(m.lay, list(L))); F = ent.test(A, B, lo, f); ln = np.linalg.norm(B - A, axis=1); c = (A + B) / 2
        k = (lo - F.min(1) < 1.6) & (hi > F.min(1) + .3) & (hi - lo > .6); tot += int(k.sum()); bur, gap = F.max(1) - lo, lo - F.min(1)
        for i in np.nonzero(k & ((bur > .35) | (gap > .6)))[0]:
            v = max(bur[i], gap[i] if gap[i] > .6 else 0)
            put("sill_harbor", c[i, 0], F[i].max(), c[i, 1], ln[i], "shopfront %.2f m under the pavement at one end (level glass on a sloped street)" % v, "hb_city.bin mid lay %d" % lay[i], v)
    return "%d panels" % tot


@family("sill_ce", "major", "ce_kit.gd houses(): pass h_fn on the phone path too, rebake room_mesh.bin", True)
def f_ce():
    import ent
    m = ow.layer("ce_room"); tot = 0
    for kw in ("TakeHouse", "DogenHouse"):
        bl = [i for i, b in enumerate(m.blocks) if kw in b]
        A, B, lo, hi, f, aux, lay = ent.quads(m, np.isin(m.blk, bl) & np.isin(m.lay, CE_SHOP)); ln = np.linalg.norm(B - A, axis=1); c = (A + B) / 2
        G = np.stack([stand.walk0(*((A + (B - A) * q) + f[:, [0, 2]] * .9).T) for q in (.1, .3, .5, .7, .9)], 1); k = lo - G.max(1) < 2.2; tot += int(k.sum()); gap, bur = lo - G.min(1), G.max(1) - lo
        for i in np.nonzero(k & ((gap > .45) | (bur > .35)))[0]:
            v = max(gap[i], bur[i]); put("sill_ce", c[i, 0], G[i].min(), c[i, 1], ln[i], "shopfront bottom %.2f m %s the street, no step (phone / web surfaces)" % (v, "over" if gap[i] > bur[i] else "under"), "room_mesh.bin %s lay %d" % (kw, lay[i]), v, sev="major" if v > 1 else "minor")
    return "%d panels" % tot


CE_SHOP = [int(v) for v in opt("--ce-shop", "14,15,17").split(",")]


@family("lots_hama", "minor", "hamacho.py homes(): as many steps as the drop needs, or a lower lot; move the shop that lies under the sea")
def f_lots():
    import hama
    N, c, u, v, w, d, y, S = hama.lots(); shop = np.array([n.startswith("shop") for n in N])
    e = c + v * (d * .5)[:, None] - u * (.26 * w)[:, None] + v * 1.03; dh = y + .343 - stand.walk0(e[:, 0], e[:, 1])
    t = np.linspace(-.46, .46, 9); P = c[:, None] + v[:, None] * (d[:, None, None] * .5 + .6) + u[:, None] * (t[None, :, None] * w[:, None, None])
    g = stand.walk0(P[..., 0].ravel(), P[..., 1].ravel()).reshape(P.shape[:2])
    for i in range(len(N)):
        if not shop[i] and dh[i] > .343 + .25 * 4:
            put("lots_hama", c[i, 0], y[i], c[i, 1], w[i], "door %.2f m over the ground, at most 4 steps drawn" % dh[i], "coast.bin i.%s" % N[i], dh[i])
        if not shop[i] and dh[i] < 0:
            put("lots_hama", c[i, 0], y[i], c[i, 1], w[i], "door %.2f m under the ground" % -dh[i], "coast.bin i.%s" % N[i], -dh[i])
        if y[i] < ow.SEA:
            put("lots_hama", c[i, 0], y[i], c[i, 1], w[i], "floor %.2f m under the sea surface" % (ow.SEA - y[i]), "coast.bin i.%s" % N[i], ow.SEA - y[i])
        elif shop[i] and (g[i].max() - y[i] - .07 > .15 or y[i] + .07 - g[i].min() > .35):
            q = max(g[i].max() - y[i] - .07, y[i] + .07 - g[i].min()); put("lots_hama", c[i, 0], y[i], c[i, 1], w[i], "shop floor %.2f m off the ground in front (stairs not checked)" % q, "coast.bin i.%s" % N[i], q)
    return "%d lots" % len(N)


# ------------------------------------------------------------------------------------------------ standing height against the drawn floor
STEP = {"core": 1. if not FIX else 2., "hama": 1. if not FIX else 2., "harbor": 1. if not FIX else 3., "island": 1. if not FIX else 2.}


def points(part, lim):
    p = CD + "stand_%s.npz" % part
    if part in STEP:
        stand.PART[part] = stand.PART[part][:4] + (STEP[part],)
    if not (REUSE and os.path.exists(p)):
        stand.run(part)
    d = np.load(p); v = d["s"] - d["r"]; fl = np.where(np.isnan(v), d["r2"], d["r"]); v = d["s"] - fl
    if part == "island":        # the player stands on the solids, not on the walkers' plane
        s = np.maximum(ow.ground(d["x"], d["z"]), ow.solid_top(d["x"], d["z"], np.full(len(v), 7.75))[0]); v = s - fl
    else:
        s = d["s"]
    k = np.isnan(v) | (np.abs(v) > lim)
    D = dict(x=d["x"][k], z=d["z"][k], s=s[k], f=fl[k], v=v[k], l=d["l2"][k] if False else np.where(np.isnan(d["r"][k]), d["l2"][k], d["rl"][k]), who=d["who"][k])
    ok = standf.fits(D["x"], D["z"], np.fmin(D["s"], np.where(np.isnan(D["f"]), D["s"], D["f"]))) if k.any() else np.zeros(0, bool)
    st = stand.PART[part][4]
    return {q: D[q][ok] for q in D}, len(v), st


def steep(x, z):
    """walk height rises over 1 m per metre: cliffs of the coast and harbour hills, drawn there with faces the up-facing filter drops (outline test: 5528 samples, 0 off)"""
    g = [ow.ground(x + a, z + b) for a, b in ((.6, 0), (-.6, 0), (0, .6), (0, -.6))]
    return np.maximum(np.abs(g[0] - g[1]), np.abs(g[2] - g[3])) > 1.


def areas(fam, part, lim, amin, where=None, note="", hole=False, terrain=False):
    D, n, st = points(part, lim)
    k = np.isnan(D["v"]) if hole else ~np.isnan(D["v"])
    if part in ("hama", "harbor") or hole:
        k &= ~steep(D["x"], D["z"])
    if terrain:         # standing on a low rail or fence whose top is a solid is no floor error
        k &= (D["who"] == "") | (D["v"] < 0)
    if hole:
        D["v"] = np.where(np.isnan(D["v"]), 9., D["v"])
    if where is not None:
        k &= where(D["x"], D["z"])
    D = {q: D[q][k] for q in D}
    if len(D["x"]):
        L = cluster(np.c_[D["x"], D["z"], np.sign(D["v"]) * 50], st * 1.6); c = np.bincount(L)
        for q in np.nonzero(c * st * st >= amin)[0]:
            i = np.nonzero(L == q)[0]; w = i[np.argmax(np.abs(D["v"][i]))]; v = D["v"][w]; md = np.median(D["v"][i])
            if hole:
                put(fam, D["x"][w], D["s"][w], D["z"][w], len(i) * st * st, "nothing drawn at or under the feet, %.1f m2 in box %.1f %.1f %.1f %.1f" % (len(i) * st * st, D["x"][i].min(), D["z"][i].min(), D["x"][i].max(), D["z"][i].max()), part, len(i) * st * st); continue
            put(fam, D["x"][w], D["s"][w], D["z"][w], len(i) * st * st, "stands %.2f m %s the drawn floor (median %.2f) in box %.0f %.0f %.0f %.0f%s" % (abs(v), "over" if v > 0 else "under", abs(md), D["x"][i].min(), D["z"][i].min(), D["x"][i].max(), D["z"][i].max(), note),
                stand.UPL[int(D["l"][w])] if D["l"][w] >= 0 else "none", v, sev="major" if abs(v) > .6 and len(i) * st * st > 4 else "minor")
    return n


SAG = lambda x, z: (z > 575.4) & (((x > 74) & (x < 121)) | ((x > 8) & (x < 14)))


@family("sag_machi", "major", "mc_build.gd _cut_ground: lower the 8 m tile by 1.2 only where a 2 m tile covers the same place, else by .085", True)
def f_sag():
    if "pos[i].y -= 1.2 if coarse else .085" not in src("scripts/city_machi/mc_build.gd"):
        say("   mc_build.gd changed: owlib still models the old rule, judge this strip on a screenshot"); return "source changed"
    return "%d points" % areas("sag_machi", "machi", .2, .75, SAG)


@family("edge_machi", "major", "bake_machi.py edges(): thin solids at the upper level over the 1 m terrain ramp, as park_wall() already does")
def f_edge():
    return "%d points" % areas("edge_machi", "machi", .3, .75, lambda x, z: ~SAG(x, z), terrain=True)


@family("floor_shrine", "major", "ce_shrine.gd _ground: split the 2 m ground grid at the retaining walls (x -802 -638, z -828 -767); ce_patch.gd: wall solids there and solids for the hall steps", True)
def f_shrine():
    pond = lambda x, z: np.hypot((x + 800) / 21, (z + 722) / 27) > 1.05
    return "%d points" % areas("floor_shrine", "shrine", .2, .75, pond)


@family("floor_dogen", "major", "ce_dogen.gd _ground: pass inset 1.0 to ground() so that the grid does not start under the parapet; podium solid of the drum", True)
def f_dogen():
    return "%d points" % areas("floor_dogen", "dogen", .2, .75, lambda x, z: (x > -831.2) & (z > 496.9) & (z < 703.1))


@family("floor_take", "minor", "widen the solids of the two landmarks to their podium", True)
def f_take():
    return "%d points" % areas("floor_take", "take", .2, .75)


@family("floor_pocket", "minor", "ce_pocket.gd: lift .12 -> .06 (cracks .16 -> .12)", True)
def f_pocket():
    m = ow.layer("ce_room"); n = 0
    for k, (cx, cz, h) in ow.CE_POCKETS.items():
        X, Z = np.meshgrid(np.arange(cx - 60, cx + 61, 3.), np.arange(cz - 60, cz + 61, 3.)); x, z = X.ravel(), Z.ravel(); q = np.hypot(x - cx, z - cz) < h / 2 - 2; x, z = x[q], z[q]
        g = ow.ground(x, z); y, t = ow.Drop(m.clip((cx - 70, cz - 70, cx + 70, cz + 70))).top(x, z, g + .5); v = (y - g)[(ow.bid_at(x, z) == 0) & (y > g - .1)]; n += len(v)
        if len(v) and np.median(v) > .09:
            put("floor_pocket", cx, g.mean(), cz, len(v) * 9, "paving drawn %.2f m over the walk height (median, %d samples)" % (np.median(v), len(v)), "room_mesh.bin Pocket " + k, np.median(v))
    return "%d samples" % n


@family("ring_walk", "minor", "city_coast terrain.py: raise the walk height by .16 between 13.05 and 17.6 m outside +-960 (or thin solids), or lower the pavement of scene.py ring sweep to it")
def f_ring():
    m = ow.layer("coast_st"); f, a = m.face(); m = m.pick(f[:, 1] > .5); n = 0
    for nm, ax, s in (("east", 0, 1), ("west", 0, -1), ("south", 1, 1), ("north", 1, -1)):
        t = np.arange(-970, 971, 3.); x, z = (np.full(len(t), s * 975.3), t) if ax == 0 else (t, np.full(len(t), s * 975.3))
        g = ow.ground(x, z); y = np.full(len(t), np.nan)
        for i in range(0, len(t), 40):
            q = slice(i, i + 40); c = m.clip((x[q].min() - 2, z[q].min() - 2, x[q].max() + 2, z[q].max() + 2)); y[q] = ow.Drop(c).top(x[q], z[q], g[q] + .6)[0] if len(c) else np.nan
        v = y - np.maximum(g, ow.solid_top(x, z, g + 1.2)[0]); k = ~np.isnan(v) & (y > g - .3); n += int(k.sum())
        if (v[k] > .1).sum() > 10:
            put("ring_walk", x[len(t) // 2], g[len(t) // 2], z[len(t) // 2], (v[k] > .1).sum() * 3., "outer pavement of the ring road drawn %.2f m over the walk height along %d m" % (np.median(v[k][v[k] > .1]), (v[k] > .1).sum() * 3), "coast.bin st (scene.py ring) " + nm, np.median(v[k][v[k] > .1]))
    return "%d samples" % n


@family("land_mesh", "minor", "bake_coast.py land_mesh: weight 3 .. 4 within 6 m of paths, plazas and the ring road, so that the triangle error stays under .1 there")
def f_land():
    a = areas("land_mesh", "hama", .22, 12., lambda x, z: (z < 1085) | (z > 1124)); return "%d points" % a


@family("floor_island", "minor", "bake_up.py: disc plazas and raised strips get a solid at the drawn height (or draw them at 6.15 + .02)")
def f_isle():
    return "%d points" % areas("floor_island", "island", .12, 8.)


@family("floor_core", "minor", "give the plinth rim of the entrance pavilions a solid of the drawn width")
def f_core():
    k = lambda x, z: ~((x > -124) & (x < 124) & (z > 240))
    return "%d points" % areas("floor_core", "core", .2, 2., k)


@family("floor_harbor", "minor", "platform edge: solid as wide as the drawn slab")
def f_hfloor():
    return "%d points" % areas("floor_harbor", "harbor", .2, 2., lambda x, z: (z > 1274) & (z < 1928))


@family("hole", "minor", "draw the floor there: extend the paving of the source block under the edge")
def f_hole():
    n = 0
    for p, a in (("core", 1.), ("machi", 1.), ("shrine", 1.), ("take", 1.), ("dogen", 1.), ("hama", 3.), ("harbor", 3.), ("island", 3.)):
        n += areas("hole", p, .2, a, hole=True)
    return "%d points" % n


# ------------------------------------------------------------------------------------------------ walls
@family("ghost_shrine", "major", "ce_patch.gd _shrine: solids for the five retaining walls, the two stair cheeks and the hall steps", True)
def f_ghost():
    import walls
    p = CD + "walls_shrine.npz"
    if not (REUSE and os.path.exists(p)):
        walls.run("shrine")
    g = np.load(p)["ghost"]; nm = cols.get("ce_room")["names"]; ll = np.array(cols.LAY)[g[:, 5].astype(int)]; blk = np.array([nm[int(i)] if l == "ce_room" else "" for l, i in zip(ll, g[:, 6])])
    for b in ("ShrineTerrace", "ShrineHall"):
        q = g[np.char.find(blk.astype(str), b) >= 0]
        if len(q):
            L = cluster(q[:, :2], 1.1)
            for c in np.unique(L):
                i = L == c; e = max(np.ptp(q[i, 0]), np.ptp(q[i, 1])) + .5
                if e >= 3:
                    w = np.nonzero(i)[0][i.sum() // 2]; put("ghost_shrine", q[w, 0], q[w, 2], q[w, 1], e, "drawn wall without collision, %.0f m long, box %.0f %.0f %.0f %.0f" % (e, q[i, 0].min(), q[i, 1].min(), q[i, 0].max(), q[i, 1].max()), "room_mesh.bin " + b, e)
    return "%d cells" % len(g)


@family("gap_shrine", "major", "ce_patch.gd: keep the terrace and the torii out of the 16 m blend band of _grade (blend only outside them), or carry walls and pillars down to the blended ground", True)
def f_gap():
    c = cols.get("ce_room"); n = np.array(["Shrine" in q for q in c["names"]])[c["id"]]; x, z, lo, hi, i = [c[q][n] for q in ("x", "z", "lo", "hi", "id")]
    nb = np.array([dict(ShrineTerrace=9.57, ShrineDress=9.97, ShrineHall=12.37).get(q.split(":")[-1], 99.) for q in c["names"]])[i]       # level at which each block starts
    k = (np.abs(lo - nb) < .03) & (hi - lo > .8); x, z, lo, i = x[k], z[k], lo[k], i[k]
    g = ow.ground(x, z); v = lo - g; b = v > .25
    P = np.c_[x, z][b]; L = cluster(P, 2.)
    for q in np.unique(L):
        j = np.nonzero(b)[0][L == q]; e = max(np.ptp(x[j]), np.ptp(z[j])); w = j[np.argmax(v[j])]
        if e >= 1:
            put("gap_shrine", x[w], g[w], z[w], e, "bottom of the drawn wall %.2f m over the ground (median %.2f), box %.0f %.0f %.0f %.0f" % (v[w], np.median(v[j]), x[j].min(), z[j].min(), x[j].max(), z[j].max()), "room_mesh.bin " + c["names"][int(i[w])].split(":")[-1], v[w])
    return "%d wall columns" % len(x)


@family("tunnel_wall", "minor", "scene.py tunnel(): S.solid strips .3 m thick along both linings (or terrain.py trench half width w/2 + 1.5 instead of + 2.4)")
def f_tunnel():
    n = 0
    for nm, r in ow.roads().items():
        for a, b, *_ in (r["info"].get("tunnels") or []) if nm.startswith("coast.") else []:
            p = np.asarray(r["p"], float); s = np.r_[0, np.cumsum(np.hypot(*np.diff(p[:, [0, 2]], axis=0).T))]; q = np.arange(a + 3, b - 3, 4.); P = np.c_[[np.interp(q, s, p[:, i]) for i in range(3)]].T
            t = np.c_[np.interp(q + 1, s, p[:, 0]) - np.interp(q - 1, s, p[:, 0]), np.interp(q + 1, s, p[:, 2]) - np.interp(q - 1, s, p[:, 2])]; t /= np.linalg.norm(t, axis=1)[:, None]; hw = r["w"] / 2 + 1.5
            for sg in (-1, 1):
                N = np.c_[-t[:, 1], t[:, 0]] * sg; dep = np.zeros(len(q)); free = np.ones(len(q), bool)
                for o in np.arange(0, 4, .1):
                    x, z = P[:, 0] + N[:, 0] * (hw + o + .42), P[:, 2] + N[:, 1] * (hw + o + .42); g = ow.ground(x, z); y, w = ow.solid_top(x, z, P[:, 1] + 1.6); free &= (g < P[:, 1] + 1.2) & (y < P[:, 1] + 1.2); dep = np.where(free, o, dep)
                n += len(q); m = np.median(dep)
                if (dep > .3).mean() > .3:
                    k = len(q) // 2; put("tunnel_wall", P[k, 0] + N[k, 0] * hw, P[k, 1], P[k, 2] + N[k, 1] * hw, b - a, "body centre can pass %.1f m (median, max %.1f) behind the drawn lining" % (m, dep.max()), "%s tunnel %.0f..%.0f side %+d" % (nm, a, b, sg), dep.max())
    return "%d samples" % n


@family("invisible_hero", "minor", "city_hero: fill the footprint cells from the drawn ground-floor outline (cell centre inside), not every touched cell")
def f_inv():
    import walls, w5
    p = CD + "walls_core.npz"
    if not (REUSE and os.path.exists(p)):
        walls.run("core")
    d = np.load(p); g = d["invisible"][d["invisible_who"] == "bld"]
    if len(g):
        r, who = w5.near(g[:, 0], g[:, 1], g[:, 2]); k = r > 1.25; g, r = g[k], r[k]; b = ow.bid_at(g[:, 0], g[:, 1])
        for q in np.unique(b):
            i = np.nonzero(b == q)[0]; w = i[np.argmax(r[i])]
            if len(i) >= 3:
                put("invisible_hero", g[w, 0], g[w, 2], g[w, 1], len(i) * .5, "collision starts %.1f m in front of the drawn wall, %.1f m of frontage" % (r[w] + .25, len(i) * .5), "grid bid %d (hero)" % q, r[w])
    return "%d edge cells without a drawn wall within .8 m" % len(d["invisible"])


# ------------------------------------------------------------------------------------------------ routes and activity spots
def nav_data():
    import nav
    e, t, xz, d, L, kind, a, b, p = nav.samples(); x, z = xz.T; g = stand.walk0(x, z); y, who = ow.solid_top(x, z, g + 1.6)
    return e, x, z, g, y, np.asarray(who).astype(str), len(L)


_nv = {}


def nv():
    if not _nv:
        _nv["d"] = nav_data()
    return _nv["d"]


def runs_of(fam, k, txt, blk, val, sev=None):
    e, x, z, g, y, who, n = nv()
    if k.any():
        i = np.nonzero(k)[0]; L = cluster(np.c_[x[i], z[i]], 3.)
        for q in np.unique(L):
            j = i[L == q]; w = j[np.argmax(val[j])]; put(fam, x[w], g[w], z[w], len(j) * .5, txt % val[w] + ", %d samples of .5 m on %d route edges" % (len(j), len(np.unique(e[j]))), blk + " " + who[w], val[w], sev)


@family("nav_deck", "major", "cl_folk.gd _y: use max(terrain, solid top within 1.2 m) on route edges flagged at bake time, or bake the deck height into the route nodes", True)
def f_navdeck():
    e, x, z, g, y, who, n = nv(); bl = y > g + 1.2
    runs_of("nav_deck", (y > g + .15) & ~bl & (who != "bld"), "walkers go %.2f m under the deck they should stand on", "life.bin nav", y - g)
    runs_of("nav_deck", bl, "route passes into a solid %.1f m high", "life.bin nav", np.where(bl, y - g, 0), "major")
    return "%d edges, %d samples" % (n, len(x))


@family("nav_shell", "major", "same as shell; no route change needed once the drawn walls sit on the collision")
def f_navshell():
    import shell
    M, D = shell.shell(); e, x, z, g, y, who, n = nv(); s = spots_(); 
    P = np.r_[np.c_[x, z, np.zeros(len(x))], np.c_[s[:, 0], s[:, 2], np.ones(len(s))]]; k = shell.at(M, P[:, 0], P[:, 1]) > 0; P = P[k]
    b = D[np.floor(P[:, 1] + 1024).astype(int), np.floor(P[:, 0] + 1024).astype(int)]
    say("   route samples inside drawn walls", int((P[:, 2] == 0).sum()), "of", len(x), "edges", len(np.unique(e[k[:len(x)]])), "| activity spots", int((P[:, 2] == 1).sum()), "of", len(s))
    for q in np.unique(b):
        i = np.nonzero(b == q)[0]; r = (P[i, 2] == 0).sum(); w = i[0]; put("nav_shell", P[w, 0], ow.ground(P[w, 0], P[w, 1]), P[w, 1], r * .5, "%.1f m of route and %d activity spots inside the drawn wall of building %d" % (r * .5, len(i) - r, q), "life.bin nav / spots", len(i), sev="major" if len(i) >= 8 else "minor")
    return "%d route samples, %d spots" % (len(x), len(s))


def spots_():
    import spots
    return spots.spots()


@family("spot_deck", "minor", "footpath / rest patch: give the spot the deck height (same rule as nav_deck)", True)
def f_spot():
    s = spots_(); x, z = s[:, 0], s[:, 2]; g = stand.walk0(x, z); y, who = ow.solid_top(x, z, g + 1.6); k = (y > g + .15)
    for i in np.nonzero(k)[0]:
        put("spot_deck", x[i], g[i], z[i], 1, ("activity spot inside a solid, top %.2f m over its feet" if y[i] > g[i] + 1.2 else "activity spot %.2f m under the deck") % (y[i] - g[i]), "life.bin spots #%d kind %d %s" % (i, s[i, 4], who[i]), y[i] - g[i])
    P = json.load(open(DATA + "points.json", encoding="utf-8")); n = 0
    for key in ("camps", "sites", "lairs", "spawns", "gates"):
        p = np.array([q["pos"] if isinstance(q, dict) else q[:3] for q in P[key]], float); n += len(p); fl = np.maximum(ow.ground(p[:, 0], p[:, 2]), ow.solid_top(p[:, 0], p[:, 2], p[:, 1] + 1.)[0])
        ins = np.array(ow.solid_inside(p[:, 0], p[:, 1] + .9, p[:, 2])).astype(str) != ""; bad = ins | (np.abs(p[:, 1] - fl) > .3)
        for i in np.nonzero(bad)[0]:
            put("spot_deck", *p[i], 1, "%s point %.2f m off the floor%s" % (key, p[i, 1] - fl[i], ", inside a solid" if ins[i] else ""), "points.json %s #%d" % (key, i), abs(p[i, 1] - fl[i]), sev="major")
    return "%d spots, %d points.json entries" % (len(s), n)


# ------------------------------------------------------------------------------------------------ road, rail and land
@family("ballast", "major", "bake_coast.py land_mesh: under the railway lower the land by .75 to 2.0 m from the axis (separate rdist for rails), and widen the ballast skirt to meet it")
def f_ballast():
    import trans
    r = ow.coast_train().routes[0]; s, P, N = trans.resample(np.asarray(r["p"], float), 2.); k = np.maximum(np.abs(P[:, 0]), np.abs(P[:, 2])) > 962; s, P, N = s[k], P[k], N[k]
    us = np.arange(-2.4, 2.41, .2); x, z, y = trans.section(P, N, us); sh = x.shape; a = np.abs(us)
    land = trans.top("coast_land", x.ravel(), z.ravel(), y.ravel(), 6, 6).reshape(sh); st = trans.top("coast_st", x.ravel(), z.ravel(), y.ravel(), .3, 1.6).reshape(sh)
    with np.errstate(all="ignore"):
        import warnings; warnings.simplefilter("ignore")
        lc = np.nanmedian(np.where(a < 1.5, land - y, np.nan), 1); G = (np.abs(np.nan_to_num(lc, nan=-9)) < 1.4) & (~np.isnan(st[:, a < 1.5])).any(1); bed = np.nanmin(np.where(a < 1.6, st - y, np.nan), 1)
        cov = np.nanmax(np.where(a < 1.65, land - y - bed[:, None], np.nan), 1); wid = np.nanmean(np.where(a < 1.65, (land - y - bed[:, None]) > .005, 0), 1)
    bad = G & (cov > .005); say("   sections of 2 m on land", int(G.sum()), "land over the ballast top", int(bad.sum()), "by >0.05 m", int((G & (cov > .05)).sum()), "max %.2f" % (np.nanmax(cov[bad]) if bad.any() else 0), "changes covered / open", int((bad[1:] != bad[:-1]).sum()))
    i = np.nonzero(bad)[0]
    for q in np.split(i, np.nonzero(np.diff(i) > 1)[0] + 1) if len(i) else []:
        w = q[np.argmax(cov[q])]; put("ballast", P[w, 0], P[w, 1], P[w, 2], len(q) * 2, "land %.2f m over the ballast top along %d m (%.0f%% of its width)" % (cov[w], len(q) * 2, 100 * wid[q].mean()), "coast.bin land0 / st rails", cov[w], sev="major" if len(q) >= 10 else "minor")
    return "%d sections" % G.sum()


@family("road_poke", "major", "terrain.py: carve the road before the railway where both meet (cored is shared), or lower the land by .22 under the whole shoulder (rdist < 1.6)")
def f_poke():
    import trans, warnings; warnings.simplefilter("ignore"); n = 0
    for nm, r in ow.roads().items():
        if nm not in (("coast.coast",) if "--fast" in A_ else [q for q in ow.roads() if q.startswith("coast.")]):
            continue
        hw = r["w"] / 2; s, P, N = trans.resample(np.asarray(r["p"], float), 1. if nm == "coast.coast" else 2.); us = np.arange(-(hw + 1.6), hw + 1.61, .2); x, z, y = trans.section(P, N, us); sh = x.shape; a = np.abs(us)
        land, road, st = [trans.top(l, x.ravel(), z.ravel(), y.ravel(), u, d).reshape(sh) for l, u, d in (("coast_land", 6, 6), ("coast_road", .6, .6), ("coast_st", .5, .7))]
        tun = np.array([any(q - 6 < t < b + 6 for q, b, *_ in (r["info"].get("tunnels") or [])) for t in s]); G = (np.nanmax(np.abs(np.where(a < .3, land - y, np.nan)), 1) < .6) & ~tun & (np.maximum(np.abs(P[:, 0]), np.abs(P[:, 2])) >= 979)
        n += int(G.sum()); ref = np.where(a < hw - .15, np.where(np.isnan(road), y + .03, road), np.where((a > hw + .1) & (a < hw + 1.2), st, np.nan)); v = np.where(G[:, None], land - ref, np.nan); i, j = np.nonzero(v > .02)
        if len(i):
            L = cluster(np.c_[x[i, j], z[i, j]], 1.5)
            for q in np.unique(L):
                k = np.nonzero(L == q)[0]; w = k[np.argmax(v[i[k], j[k]])]
                if len(k) >= 2:
                    put("road_poke", x[i[w], j[w]], land[i[w], j[w]], z[i[w], j[w]], len(k) * .2, "land sticks %.2f m through the %s" % (v[i[w], j[w]], "carriageway" if a[j[w]] < hw else "shoulder"), "coast.bin land0, " + nm, v[i[w], j[w]])
    return "%d sections" % n


@family("crossing", "major", "scene.py crossings(): cut the board ends along the road edge and give each corner the road height (+.02 .. .04) instead of one flat plane at rail height")
def f_cross():
    m = ow.layer("coast_st"); f, a = m.face(); T = m.tri()[(m.lay == 4) & (f[:, 1] > .9)]; c = T.mean(1); L = cluster(c[:, [0, 2]], 6.); n = 0
    R = {k: r for k, r in ow.roads().items() if k.startswith("coast.")}; rp = np.asarray(ow.coast_train().routes[0]["p"], float)
    for q in np.unique(L):
        V = T[L == q].reshape(-1, 3); cc = V.mean(0)
        if ow.seg_dist(np.array([cc[0]]), np.array([cc[2]]), rp[:, [0, 2]])[0][0] > 6:
            continue
        nm = min(R, key=lambda k: ow.seg_dist(np.array([cc[0]]), np.array([cc[2]]), np.asarray(R[k]["p"])[:, [0, 2]])[0][0]); p = np.asarray(R[nm]["p"], float); hw = R[nm]["w"] / 2; n += 1
        i = int(np.clip(np.argmin(np.hypot(p[:, 0] - cc[0], p[:, 2] - cc[2])), 1, len(p) - 2)); t = p[i + 1] - p[i - 1]; t = t[[0, 2]] / np.linalg.norm(t[[0, 2]])
        # signed offset from the road axis: nearest point of the (curved) centreline
        k = np.argmin(np.hypot(V[:, 0, None] - p[None, :, 0], V[:, 2, None] - p[None, :, 2]), 1); U = (V[:, [0, 2]] - p[k][:, [0, 2]]) @ np.array([-t[1], t[0]])
        # samples over the boards inside the carriageway against the asphalt
        S = []
        for tr in T[L == q]:
            w = np.array([(1 / 3, 1 / 3), (.6, .2), (.2, .6), (.2, .2), (.45, .45), (.45, .1), (.1, .45), (.9, .05), (.05, .9), (.05, .05)]); S.append(tr[0] + (tr[1] - tr[0]) * w[:, :1] + (tr[2] - tr[0]) * w[:, 1:])
        S = np.concatenate(S); rd = ow.layer("coast_road").clip((cc[0] - 14, cc[2] - 14, cc[0] + 14, cc[2] + 14)); y, _ = ow.Drop(rd).top(S[:, 0], S[:, 2]); dy = (S[:, 1] - y)[~np.isnan(y)]
        o0, o1 = -hw - U.min(), U.max() - hw; ends = np.r_[U[U < 0] + hw, U[U > 0] - hw]; skew = max(np.ptp(U[U < -hw * .6]) if (U < -hw * .6).any() else 0, np.ptp(U[U > hw * .6]) if (U > hw * .6).any() else 0)
        bad = []
        if len(dy) and (dy.min() < .005 or dy.max() > .1): bad.append("boards %.2f .. %.2f m off the asphalt, %.0f%% under it" % (dy.min(), dy.max(), 100 * (dy < .005).mean()))
        if skew > .3: bad.append("board ends skewed %.2f m to the road edge" % skew)
        if max(o0, o1) > .8: bad.append("boards end %.2f / %.2f m outside the carriageway" % (o0, o1))
        if bad:
            put("crossing", cc[0], cc[1], cc[2], 2 * hw, "; ".join(bad), "coast.bin st crossings, " + nm, max(abs(dy).max() if len(dy) else 0, skew), sev="major" if len(bad) > 1 else "minor")
    return "%d crossings" % n


@family("border", "minor", "")
def f_border():
    if "--border" not in A_:
        return "skipped, add --border (4 min)"
    import subprocess
    return subprocess.run([sys.executable, HERE + "parts/border.py"], capture_output=True, text=True, encoding="utf-8").stdout


def store(nm, L):
    """write the family into the instance list at once, so that a run cut short keeps what it has; other families stay as they are"""
    for i, q in enumerate(L):
        q["id"] = "%s-%04d" % (nm, i + 1)
    p = opt("--out", HERE + ("instances_fixed.json" if FIX else "instances.json")); J = json.load(open(p, encoding="utf-8")) if os.path.exists(p) else []
    J = [q for q in J if q["category"] != nm and q["category"] in FAM] + L; o = list(FAM); J.sort(key=lambda q: (o.index(q["category"]), q["id"]))
    json.dump(J, open(p + ".tmp", "w", encoding="utf-8"), ensure_ascii=False, indent=0); os.replace(p + ".tmp", p)


if __name__ == "__main__":
    only = [q for q in (opt("--only") or "").split(",") if q]; res = {}; err = 0
    for nm, (f, sev, fix, rt) in FAM.items():
        if only and nm not in only:
            continue
        n0 = len(OUT)
        try:
            chk = f()
        except Exception:
            traceback.print_exc(); chk = "ERROR"; err += 1
        L = OUT[n0:]; res[nm] = dict(checked=str(chk), defects=len(L), major=sum(q["severity"] == "major" for q in L), size=round(sum(q["size"] for q in L), 1), worst=max([abs(q["value"]) for q in L], default=0), rt=rt)
        b = BASE.get(nm, {}); say("%-15s %-6s checked %-34s defects %5d (major %4d) size %9.1f worst %6.2f%s" % (nm, "ERROR" if chk == "ERROR" else "ok" if not L else "DEFECT", str(chk)[:200], len(L), res[nm]["major"], res[nm]["size"], res[nm]["worst"], " | baseline %s size %s" % (b.get("defects"), b.get("size")) if b else ""))
        for q in sorted(L, key=lambda q: -abs(q["value"]))[:int(opt("--list", 0))]:
            print("        %.1f %.1f %.1f  %s  [%s]" % (q["x"], q["y"], q["z"], q["measure"], q["block"]))
        store(nm, L)
    if "--save-baseline" in A_:
        json.dump(dict(BASE, **res), open(HERE + "parts/baseline.json", "w"), indent=1)
    say("TOTAL defects", len(OUT), "major", sum(q["severity"] == "major" for q in OUT), "families with defects", sum(v["defects"] > 0 for v in res.values()), "of", len(res), "errors", err, "source", SRC)
    sys.exit(2 if err else 1 if OUT else 0)
