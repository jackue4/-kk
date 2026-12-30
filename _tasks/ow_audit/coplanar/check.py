"""SCN-11 "coplanar": finds faces that fight for the same depth in the assembled Shibuya city, groups them into families and decides pass / fail.

  python check.py                      scan the pc tier, the phone tier and the prototypes, print totals per family, write instances*.json
  python check.py --tier pc            one tier only (pc | phone | proto)
  python check.py --reuse              classify the last scan again (pairs_*.npz of the same source) without scanning
  python check.py --far                also fail on overlays that only flicker beyond 100 m
  python check.py --list FAMILY [N]    places of one family
  python check.py --box x0,z0,x1,z1    only this rectangle (pc tier, prints, writes no json)
Exit code 0 = no defect left, 1 = defects remain, 2 = error. OW_SRC selects the project to test (owio.SRC); a copy gets its own output files.

Classes, by overlap area and gap between two front faces that are parallel within 1 degree and both exposed:
  E  gap <= 0.3 mm : flickers at every distance, on web, phone and desktop (below float vertex precision, so 32 bit reversed depth does not help)
  N  gap <= 3 mm   : 24 bit depth, near 0.2, seen square on: flickers from 30..100 m
  F  gap <= 26.8 mm: same, from 100..300 m. On floors this needs a flying camera: the step is beaten when z * height > gap * near * 2^24
     (2 cm: 67 109 m2, e.g. 224 m up at 300 m distance), never at eye height.
The game sets near = 0.2 (scripts/camera_rig.gd:299). The table also gives the areas for near = 0.1.
A pair only counts when it looks different (other material, tint or pattern offset); "weak" = same material and tint, texture offset only: reported, not failed."""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../.."))      # 默认查自己所在的工程
import sys; sys.dont_write_bytecode = True
import hashlib, json, os, re, subprocess, time
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__)).replace("\\", "/")
sys.path.insert(0, os.environ.get("OWLIB", os.path.join(os.path.dirname(HERE), "lib")))
import owio
import owlib as ow
from owio import pack, room
BASE = os.path.normcase(owio.SRC.rstrip("/")) == os.path.normcase((owio.ROOT + "游戏源码"))
TAG = "" if BASE else "_" + hashlib.md5(owio.SRC.encode()).hexdigest()[:6]      # output suffix of a project copy
NEAR = .2


# ------------------------------------------------------------------ geometry: all near coplanar pairs
TOL, AMIN, RAY, THREADS = .0536, .003, 9., 3
SKIP = {"trees", "hama_plants", "caps"}          # leaf cards the shader expands; caps positions are nominal
TWO = set()                                       # layers drawn without back face culling
PHONE_SWAP = {"hero": "hero_far"}                 # the phone draws these at every distance
PHONE_OFF = {"harbor_fine"}                       # and every "*trim" group of the hb_* town packs
REC = np.dtype([("a", "<u4"), ("b", "<u4"), ("c", "<f4", 3), ("n", "<f4", 3), ("area", "<f4", 6), ("gap", "<f4"), ("gmin", "<f4"), ("len", "<f4"), ("wid", "<f4"), ("vis", "<f4"), ("open", "<f4")])


def is_trim(q):
    """groups named *trim: PC only (scripts/city_harbor/harbor.gd:386)"""
    return "trim)" in q or "trim@" in q or q.endswith("trim")


def outward(p):
    """owlib box_mesh() (city_props) is wound inside out compared with Godot's BoxMesh: flip closed parts with a negative volume"""
    lab = np.arange(len(p.pos))
    for _ in range(64):
        m = lab[p.idx].min(1)
        new = lab.copy()
        np.minimum.at(new, p.idx.ravel(), np.repeat(m, 3))
        if (new == lab).all():
            break
        lab = new
    c = lab[p.idx[:, 0]]
    n, a = p.face()
    t = p.tri().astype(np.float64)
    vol = np.bincount(c, a * (n * (t.mean(1) - p.pos.mean(0))).sum(1), minlength=len(p.pos))
    ix = p.idx.copy()
    bad = vol[c] < 0
    ix[bad] = ix[bad][:, [0, 2, 1]]
    return ow.Mesh(p.pos, ix, p.nrm, p.lay, p.aux, p.blk, p.blocks, p.name)


def get(n):
    l = ow.layer(n)
    if n == "city_props" and not getattr(l, "fixed", False):
        l.protos = [outward(p) for p in l.protos]
        l.fixed = True
    return l


def layers(cfg):
    n = [q for q in ow.names("near") + ow.names("cond") if q not in SKIP]
    if cfg == "phone":
        n = [PHONE_SWAP.get(q, q) for q in n if q not in PHONE_OFF] + ow.names("mobile")
    return n


class Set:
    """triangles of one region with their meta columns"""
    def __init__(self, names=None):
        self.P, self.G, self.S, self.F, self.L, self.K, self.Y, self.X, self.Q, self.I = [[] for _ in range(10)]
        self.names, self.ngrp = {} if names is None else names, 0

    def key(self, s):
        return self.names.setdefault(s, len(self.names))

    def add(self, name, m, two=False, inst=False, space=0, flag=3):
        if not len(m):
            return
        n = len(m)
        self.P.append(m.tri().reshape(n, 9))
        if inst:
            u, inv = np.unique(m.aux, return_inverse=True)
            self.G.append(inv.astype(np.int32) + self.ngrp)
            self.ngrp += len(u)
        else:
            self.G.append(np.full(n, -1, np.int32))
        self.S.append(np.full(n, space, np.int32))
        self.F.append(np.full(n, flag | (4 if two else 0), np.uint8))
        ks = np.array([self.key(b if ":" in b else name + ":" + b) for b in m.blocks], np.int32)
        self.K.append(ks[m.blk])
        self.L.append(np.full(n, self.key(name), np.int32))
        self.Y.append(m.lay)
        self.X.append(m.aux)

    def run(self, own, tag):
        P = np.concatenate(self.P).astype("<f4")
        n = len(P)
        a, b = "%s/tmp_%s.in" % (HERE, tag), "%s/tmp_%s.out" % (HERE, tag)
        with open(a, "wb") as f:
            f.write(np.uint32(n).tobytes())
            f.write(P.tobytes())
            for v in (self.G, self.S, self.F):
                f.write(np.concatenate(v).tobytes())
            f.write(np.asarray(own, "<f4").tobytes())
        r = subprocess.run([HERE + "/zpairs.exe", a, b, str(TOL), str(AMIN), str(RAY), str(THREADS)], capture_output=True, text=True)
        if r.returncode:
            raise SystemExit(r.stderr)
        d = np.fromfile(b, REC)
        os.remove(a), os.remove(b)
        L, K, Y, X = [np.concatenate(v) for v in (self.L, self.K, self.Y, self.X)]
        out = {k: d[k] for k in REC.names if k not in "ab"}
        for s in "ab":
            i = d[s]
            out.update({"l" + s: L[i], "k" + s: K[i], "y" + s: Y[i], "x" + s: X[i], "t" + s: P[i].reshape(-1, 3, 3)})
        return out, r.stdout.strip()


def regions(cfg, side=512):
    occ = set()
    for n in layers(cfg):
        l = ow.layer(n)
        b = l.aabb()[:, [0, 2, 3, 5]] if hasattr(l, "pid") else l.box()[:, [0, 2, 3, 5]]
        i0, i1 = np.floor(b[:, :2] / side).astype(int), np.floor(b[:, 2:] / side).astype(int)
        for u in np.unique(np.concatenate([i0, i1]), axis=0):
            occ.add(tuple(u.tolist()))
    return sorted(occ)


def scan(cfg, box=None, side=512):
    parts, names = [], {}
    regs = [(box, None)] if box else [((i * side, j * side, (i + 1) * side, (j + 1) * side), (i, j)) for i, j in regions(cfg, side)]
    for own, k in regs:
        t = time.time()
        q = (own[0] - 10, own[1] - 10, own[2] + 10, own[3] + 10)
        s = Set(names)
        for n in layers(cfg):
            l = get(n)
            if cfg == "phone" and not hasattr(l, "pid") and any(is_trim(b) for b in l.blocks):
                l = l.pick(~np.array([is_trim(b) for b in l.blocks])[l.blk])
            s.add(n, l.expand(q) if hasattr(l, "pid") else l.clip(q), n in TWO, hasattr(l, "pid"))
        if not s.P:
            continue
        o, msg = s.run(own, cfg)
        print("%s %s  %.1f s" % (k, msg, time.time() - t), flush=True)
        parts.append(o)
    o = {k: np.concatenate([p[k] for p in parts]) for k in parts[0]}
    o["names"] = np.array(list(names))
    return o


def protos():
    """pairs inside one prototype of an instanced layer, in local space (scale 1)"""
    s = Set()
    i = 0
    for n in layers("pc"):
        l = get(n)
        if hasattr(l, "pid"):
            use = np.bincount(l.pid, minlength=len(l.protos))
            for k, p in enumerate(l.protos):
                if use[k]:
                    m = ow.Mesh(p.pos, p.idx, p.nrm, p.lay, p.aux, None, ["%s:%s x%d" % (n, p.name, use[k])])
                    s.add(n, m, n in TWO, False, i)
                    i += 1
    o, msg = s.run((-1e4, -1e4, 1e4, 1e4), "proto")
    print(msg)
    o["names"] = np.array(list(s.names))
    return o



# ------------------------------------------------------------------ look of a triangle
_raw = {}


def split(k):
    """'coast.bin:st[3,4]' -> (coast.bin, st, tile name) ; '' when the block is not a static one"""
    m = re.match(r"^([\w.]+\.bin):([^\[(]+)(.*)$", k)
    return (m.group(1), m.group(2), m.group(3)) if m else ("", "", "")


def unpack(c):
    c = np.asarray(c, np.float64)
    r = np.floor(c / 65536)
    g = np.floor((c - r * 65536) / 256)
    return np.stack([r, g, c - r * 65536 - g * 256, np.full(len(c), 255.)], 1) / 255


def raw(f, nm):
    """(pos, idx, uv, col rgba, lay) of one block, indices made absolute"""
    if (f, nm) in _raw:
        return _raw[f, nm]
    if f == "room_mesh.bin":
        r = room(f)
        s, b = r.head["mesh"][nm], r.raw(nm)
        nv, fmt, at = s["vertex_count"], s["format"], s["vertex_data"]
        pos = np.frombuffer(b, "<f4", nv * 3).reshape(-1, 3)
        w = s.get("attribute_data", 0) // nv
        a = np.frombuffer(b, np.uint8, nv * w, at).reshape(nv, w)
        o = 0
        col, uv, lay = np.ones((nv, 4)), np.zeros((nv, 2)), np.zeros(nv)
        if fmt & 8:
            col = a[:, o:o + 4] / 255.
            o += 4
        if fmt & 16:
            uv = a[:, o:o + 8].copy().view("<f4").astype(float)
            o += 8
        if fmt & 32:
            lay = a[:, o:o + 8].copy().view("<f4")[:, 0].astype(float)
        at += s.get("attribute_data", 0)
        idx = np.frombuffer(b, "<u2" if s["index_data"] == s["index_count"] * 2 else "<u4", s["index_count"], at).astype(np.int64).reshape(-1, 3) if "index_data" in s else np.arange(nv).reshape(-1, 3)
    else:
        p = pack(f)
        pos = p.f32(nm + ".pos", 3)
        idx = p.i32(nm + ".idx").astype(np.int64)
        rows = p.head["tiles"].get(nm) if isinstance(p.head.get("tiles"), dict) else (p.head.get(nm) if f == "machi.bin" and nm == "st" else None)
        if rows:
            idx = idx.copy()
            for r in rows:
                v0, nv, i0, ni = [int(v) for v in r[2:6]]
                idx[i0:i0 + ni] += v0
        idx = idx.reshape(-1, 3)
        n = len(pos)
        uv = p.f32(nm + ".uv", 2).astype(float) if p.has(nm + ".uv") else np.zeros((n, 2))
        lay, col = np.zeros(n), np.ones((n, 4))
        for k in ("mix", "uv2", "lay"):
            if p.has(nm + "." + k):
                a = p.f32(nm + "." + k).reshape(n, -1).astype(float)
                lay = a[:, 1] if k == "uv2" else a[:, 0]
                if k == "mix":
                    col = unpack(a[:, 1])
                break
        if p.has(nm + ".col"):
            col = p.f32(nm + ".col", 4).astype(float) if int(p.table[nm + ".col"][3]) == n * 16 else p.arr(nm + ".col", np.uint8, 4) / 255.
    key = np.round(pos[idx].astype(np.float64) * 1000).astype(np.int64).reshape(len(idx), 9)
    h = _hash(key)
    o = np.argsort(h, kind="stable")
    _raw[f, nm] = (pos, idx, uv, col, lay, h[o], o)
    return _raw[f, nm]


def _hash(k):
    m = np.array([1000003, 7919, 104729, 1299709, 15485863, 32452843, 49979687, 67867967, 86028121], np.int64)
    with np.errstate(over="ignore"):
        return ((k * m) ^ (k >> 3)).sum(1)


def at_point(ks, tris, P, names):
    """values at world points P (N,3) on triangles tris (N,3,3) of blocks ks (N,). Returns uv (N,2), col (N,4), lay (N,), found (N,)"""
    n = len(ks)
    uv, col, lay, ok = np.zeros((n, 2)), np.ones((n, 4)), np.zeros(n), np.zeros(n, bool)
    key = np.round(tris.astype(np.float64) * 1000).astype(np.int64).reshape(n, 9)
    h = _hash(key)
    for k in np.unique(ks):
        f, nm, _ = split(str(names[k]))
        s = np.flatnonzero(ks == k)
        if not f or f == "ground_mesh.bin":
            continue
        try:
            pos, idx, u, c, l, hs, order = raw(f, nm)
        except KeyError:
            continue
        j = np.minimum(np.searchsorted(hs, h[s]), len(hs) - 1)
        good = hs[j] == h[s]
        s, t = s[good], order[j[good]]
        if not len(s):
            continue
        v = pos[idx[t]].astype(np.float64)
        e1, e2, q = v[:, 1] - v[:, 0], v[:, 2] - v[:, 0], P[s] - v[:, 0]
        a, b, d = (e1 * e1).sum(1), (e1 * e2).sum(1), (e2 * e2).sum(1)
        x, y = (q * e1).sum(1), (q * e2).sum(1)
        w = np.maximum(a * d - b * b, 1e-18)
        w1, w2 = (d * x - b * y) / w, (a * y - b * x) / w
        W = np.stack([1 - w1 - w2, w1, w2], 1)
        uv[s] = (u[idx[t]] * W[:, :, None]).sum(1)
        col[s] = np.clip((c[idx[t]] * W[:, :, None]).sum(1), 0, 1)
        lay[s] = l[idx[t][:, 0]]
        ok[s] = True
    return uv, col, lay, ok



# ------------------------------------------------------------------ places
def union(n, groups):
    """connected components of n items: groups = arrays of labels (n,), items with an equal label join"""
    lab = np.arange(n)
    gs = [np.unique(g, axis=0, return_inverse=True)[1].ravel() for g in groups]
    while True:
        old = lab
        for g in gs:
            m = np.full(g.max() + 1 if n else 0, n)
            np.minimum.at(m, g, lab)
            lab = m[g]
        if (lab == old).all():
            return np.unique(lab, return_inverse=True)[1]


def clusters(d, m, cell=4.):
    """pairs that belong together: a shared triangle, or the same plane and 4 m cell. Returns row index arrays"""
    s = np.flatnonzero(m)
    if not len(s):
        return []
    P, n = d["c"][s].astype(float), d["n"][s].astype(float)
    off = np.round((P * n).sum(1) / .25)
    fam = np.stack([d["la"][s], d["lb"][s], d["ya"][s], d["yb"][s]], 1).astype(float)
    a, b = [np.concatenate([fam, np.round(d[k][s].reshape(len(s), 9) * 1000)], 1) for k in ("ta", "tb")]
    g = np.concatenate([fam, np.round(n * 20), np.floor(P / cell), off[:, None]], 1)
    lab = union(len(s), [a, b, g])
    o = np.argsort(lab, kind="stable")
    return [s[q] for q in np.split(o, np.flatnonzero(np.diff(lab[o])) + 1)]


def rgb(c):
    return "#%02x%02x%02x" % tuple(int(round(v * 255)) for v in np.clip(c[:3], 0, 1))


# ------------------------------------------------------------------ classes
PAINTED = {"coast_road", "girder"}               # one material, but its pattern (lane lines, rails, slabs) shows every texture offset
LIMIT = {"E": .05, "N": .1, "F": 2.}             # visible m2 of one place from which it counts as a defect


def buried(P, n):
    """point in front of the face lies under the ground or the sea: nobody can stand where he would see it (road tunnels exempt)"""
    out = np.ones(len(P), bool)
    for s in (.25, 1.5):
        x, z = P[:, 0] + n[:, 0] * s, P[:, 2] + n[:, 2] * s
        g = ow.ground(x, z)
        wet = (np.maximum(np.abs(x), np.abs(z)) > 958) & (g < ow.SEA)
        out &= P[:, 1] < np.where(wet, ow.SEA, g) - .05
    return out & ~(ow.lid(P[:, 0], P[:, 2])[0] > -1e8)


def above(P, d):
    """share of a low strip on a wall that stands out of the ground in front of it"""
    n, h = d["n"].astype(float), np.maximum(d["wid"].astype(float), .02)
    m = (np.abs(n[:, 1]) < .3) & (h < .5)
    out = np.ones(len(P))
    g = ow.ground(P[m, 0] + n[m, 0] * .25, P[m, 2] + n[m, 2] * .25)
    out[m] = np.where(ow.lid(P[m, 0], P[m, 2])[0] > -1e8, 1, np.clip((P[m, 1] + h[m] / 2 - g) / h[m], 0, 1))
    return out


def classify(d, local=False):
    """adds vis, look (0 same, 1 weak, 2 strong), ca cb, w (visible m2 at the 6 gap limits), exact class areas E N F"""
    P, N = d["c"].astype(float), d["names"].astype(str)
    if local:                                     # prototypes: colours from the pack that holds the part
        alt = np.array([("machi.bin:p." + q.split(":", 1)[1].rsplit(" x", 1)[0]) if q.startswith("machi_inst:") else q for q in N])
    else:
        alt = N
    ua, ca, _, oa = at_point(d["ka"], d["ta"], P, alt)
    ub, cb, _, ob = at_point(d["kb"], d["tb"], P, alt)
    known = oa & ob
    dcol = np.abs(ca - cb)[:, :3].max(1)
    duv = np.abs(ua - ub)
    rep = (d["ya"] < 35)[:, None]
    duv = np.where(rep, np.abs(duv - np.round(duv)), duv)
    L = N[d["la"]]
    samelay = (d["ya"] == d["yb"]) & (d["la"] == d["lb"])
    hero = np.isin(L, ["hero", "hero_far"])
    uv = np.where(hero & (d["ya"] == 14), duv[:, 1], duv.max(1))          # hero trim: v picks the strip, u only runs along it
    flat = np.where(hero, d["ya"] == 200, np.isin(L, ["coast_st", "coast_det", "cu_st", "cu_dt", "machi_st", "machi_inst", "ce_room"]) & (d["ya"] == -1))
    flat |= np.array([q.startswith(("harbor", "fair", "center", "plaza", "summit", "festival", "hama")) for q in L]) & np.isin(d["ya"], [0, 6, 8])
    uv = np.where(flat, 0, uv)
    glow = np.abs(ca[:, 3] - cb[:, 3]) * ~hero                             # alpha below 1 = own light, but ambient occlusion on hero
    road = L == "coast_road"
    dcol = np.where(road & samelay, 0, dcol)                               # its colour channel holds line flags
    look = np.where(~samelay | (known & ((dcol >= .04) | (glow >= .1))), 2, np.where(known & (dcol < .02) & (uv < .02), 0, 1))
    look = np.where(np.isin(L, list(PAINTED)) & samelay & (uv > .05), 2, look)
    look = np.where(~known & samelay & (d["xa"] == d["xb"]) & (d["ka"] == d["kb"]), 0 if not local else 1, look)
    look = np.where(~known & samelay & (d["xa"] != d["xb"]) & (L == "city_bld"), 2, look)
    vis = d["vis"] if local else np.where(buried(P, d["n"].astype(float)), 0, d["vis"]) * above(P, d)
    w = d["area"] * vis[:, None]
    far = np.array([(ow.LAYERS[q]["far"] or 1500.) if q in ow.LAYERS else 1500. for q in N])
    f = np.minimum(far[d["la"]], far[d["lb"]])
    trim = np.array([is_trim(q) for q in N])
    f = np.where(trim[d["ka"]] | trim[d["kb"]], np.minimum(f, 102.), f)
    start = np.sqrt(np.abs(d["gap"]) * NEAR * 2. ** 24)
    out = dict(vis=vis, look=look, known=known, dcol=dcol, duv=uv, ca=ca, cb=cb, w=w, far=f, start=start)
    k = look == 2
    out["E"] = np.where(k, w[:, 0], 0)
    out["N"] = np.where(k & (w[:, 0] < .5 * w[:, 2]) & (f > 30), w[:, 2], 0)
    out["F"] = np.where(k & (w[:, 2] < .5 * w[:, 4]) & (f > start), w[:, 4], 0)
    out["score"] = np.maximum(out["E"], np.maximum(out["N"], out["F"])) * np.maximum(np.minimum(f, 600) - np.where(out["E"] > 0, 0, start), 0)
    return out


# ------------------------------------------------------------------ families: (name, test, generator, fix). First match wins
def has(*q):
    return lambda a, b, *_: a in q or b in q


def both(q, *r):
    r = r or (q,)
    return lambda a, b, *_: (a == q and b in r) or (b == q and a in r)


def F(name, test, src, fix):
    return name, test, src, fix


HERO = ("hero", "hero_far")
FAMILIES = [
    F("hero_parapet", lambda a, b, ya, yb, o, g: a in HERO and b == a and o == "wall" and min(ya, yb) == 0 and g < .0003,
      "_tasks/city_hero/kit.py:733+1003", "parapet(): skip the outer face where facades() already ran the party wall up to top+ph (kv == k1)"),
    F("hero_canopy", lambda a, b, ya, yb, o, g: a in HERO and b == a and ya == yb == 14 and o != "wall", "_tasks/city_hero/kit.py:784", "sk_shop(): shorten the canopy at both ends (a1 - a0 + .3 -> a1 - a0 - .02 at corner bays) or step it 6 cm in height per facade"),
    F("hero_shopfront", lambda a, b, ya, yb, o, g: a in HERO and b == a and o == "wall" and 5 in (ya, yb), "_tasks/city_hero/kit.py:739+772", "facades(): end the plinth at the bay floor instead of gmin+.02 (min(g.gmin + .02, lowest gb - .05)), or set it back 2 cm"),
    F("hero_other", lambda a, b, *_: a in HERO and b in HERO, "_tasks/city_hero/kit.py", "clip or offset by 2 cm (walls) / 6 cm (floors)"),
    F("board_on_hero", lambda a, b, *_: (a in HERO) != (b in HERO) and "city_props" in (a, b), "scripts/city/city_props.gd _build_boards", "move the board 6 cm off the pier"),
    F("coast_road_joint", lambda a, b, ya, yb, o, g: a == b == "coast_road" and g > .0003, "_tasks/city_coast/scene.py:102 (+.03 over the ring road's +.02)", "end the side road at the kerb line of the ring road (u = 973), or lift its last 13 m to 6 cm over the ring road"),
    F("coast_road_corner", lambda a, b, *_: a == b == "coast_road", "_tasks/city_coast/scene.py:68-77", "ring road sides k = 1 and 3: v from -960 to 960 instead of -973 to 973, so each 13 x 13 m corner is laid once"),
    F("coast_road_land", both("coast_land", "coast_road"), "_tasks/city_coast/scene.py:69 EDGE_Y+.02 over _tasks/city_coast/terrain.py", "cut the land under the road ribbon or sink it 10 cm there"),
    F("coast_paving_land", lambda a, b, *_: "coast_land" in (a, b), "_tasks/city_coast/scene.py + places.py paving over terrain.py land0", "sink land0 10 cm below every paving strip"),
    F("coast_promenade", lambda a, b, ya, yb, *_: a == b == "coast_st" and {ya, yb} <= {0, 1}, "_tasks/city_coast/places.py:140,156", "lay the brick strip and the cross bands as cut-ins: interrupt the strip at each band, or lift the bands to 6.12 and the strip to 6.12 without overlap"),
    F("coast_road_paving", both("coast_road", "coast_st", "cu_st"), "_tasks/city_coast/scene.py", "clip the overlap or lift 6 cm"),
    F("coast_other", lambda a, b, *_: a.startswith("coast") and b.startswith("coast"), "_tasks/city_coast/*.py", "clip the overlap or lift 6 cm"),
    F("bridge_pier_cap", lambda a, b, ya, yb, o, g, *r: a == b == "cu_st" and o == "floor" and r and r[0][1] < 5, "_tasks/city_up/parts/bridge.py:254-256", "caps at one height: drop the top of the round ends to -3.06 or draw the slab top only between them"),
    F("isle_paths", lambda a, b, ya, yb, o, *_: a == b == "cu_st" and o == "floor", "_tasks/city_up/bake_up.py:105-117 park_geo", "clip paths at the disc edge and stack the rings 6 cm apart, or build the plaza as annuli"),
    F("bridge_panels", lambda a, b, ya, yb, o, g: a == b == "cu_st" and o == "wall" and ya == yb == -1 and .003 < g, "_tasks/city_up/parts/bridge.py:241", "th / 2 + .01 -> th / 2 + .06"),
    F("isle_other", lambda a, b, *_: a.startswith("cu_") and b.startswith("cu_"), "_tasks/city_up/parts/*.py", "offset 6 cm or drop the hidden face"),
    F("coast_isle", lambda a, b, *_: a.startswith(("cu_", "coast")) and b.startswith(("cu_", "coast")), "_tasks/city_up/parts/approach.py over _tasks/city_coast/places.py", "clip the lower paving"),
    F("fair_paving", lambda a, b, ya, yb, o, *_: "fair" in (a, b) and o == "floor", "_tasks/harbor/portico.py:160, fair.py", "raise the inlay to 6 cm"),
    F("fair_signs", has("fair"), "_tasks/harbor/portico.py, fair.py", "raise the panel to 6 cm"),
    F("hama_soffit", lambda a, b, ya, yb, o, *_: a == b == "hama" and o == "soffit", "_tasks/harbor/hamacho.py:297", "mitre the eave boards at the corners"),
    F("hama_other", lambda a, b, *_: a.startswith("hama") and b.startswith("hama"), "_tasks/harbor/hamacho.py", "offset or drop the hidden face"),
    F("harbor_tower_crown", lambda a, b, ya, yb, o, g: a == b == "harbor_base" and o == "wall" and g < .0003 and 18 in (ya, yb), "_tasks/harbor/landmarks.py:104,117", "crown block 47 x 35 -> 47.2 x 35.2 (10 cm outside the 17 x 35 shafts)"),
    F("harbor_tower_fins", lambda a, b, ya, yb, o, g: a == b == "harbor_base" and o == "wall" and g < .0003 and 8 in (ya, yb), "_tasks/harbor/landmarks.py:131-137", "fins at x = +-7.9 with width .9 end on the facade plane (16.7 / 2 = 8.35): move them to +-7.96"),
    F("harbor_paint", has("harbor_paint"), "_tasks/harbor/roads.py", "clip crossing decals"),
    F("harbor_signs", lambda a, b, ya, yb, *_: a.startswith("harbor") and b.startswith("harbor") and (40 <= ya < 56 or 40 <= yb < 56), "_tasks/harbor/blocks.py:140, crowns.py:295", "raise the picture to 6 cm"),
    F("harbor_other", lambda a, b, *_: a.startswith("harbor") and b.startswith("harbor"), "_tasks/harbor/*.py", "raise the panel to 6 cm"),
    F("girder_deck", lambda a, b, ya, yb, o, *_: a == b == "girder" and o != "wall", "_tasks/harbor/girder.py:86,209-211", "clip each deck at the neighbour's end line instead of extending every segment by .4 m at both ends"),
    F("girder_side", both("girder"), "_tasks/harbor/girder.py:141,222-240", "clip the walls the same way; lift the pier sheet to 3 cm"),
    F("machi_kerb", lambda a, b, ya, yb, *_: a == b == "machi_st" and {ya, yb} == {5, 15}, "_tasks/city_machi/bake_machi.py:213 edges()", "build the border skirt from the inset line q (3 cm behind) instead of p, the line the kerb face stands on"),
    F("machi_other", lambda a, b, *_: a.startswith("machi") and b.startswith("machi"), "_tasks/city_machi/*.py", "offset 2 cm"),
    F("center_signs", lambda a, b, *_: "center" in (a, b) or "center_deck" in (a, b), "_tasks/harbor/center.py, retrofit.py", "raise the panel to 6 cm"),
    F("plaza_inlay", has("plaza"), "_tasks/harbor/gardens.py", "raise the inlay to 6 cm"),
    F("summit", has("summit"), "_tasks/harbor/summit.py:78 pillars", "drop the hidden face"),
    F("festival", has("festival"), "_tasks/harbor/festival.py", "offset 6 cm"),
    F("shrine_dogenzaka", has("ce_room"), "scripts/city_ext/ce_*.gd", "offset 6 cm"),
    F("block_wall_contact", lambda a, b, *_: a == b == "city_bld", "_tasks/tokyo/tools/city_bake.py:924 ring_geo", "leave out the wall quad whose cell touches a core building of the same height"),
    F("roof_units", lambda a, b, *_: a in ("city_props", "roof_items") and b in ("city_props", "roof_items"), "_tasks/tokyo/tools/city_bake.py roof props", "drop units that overlap another one"),
    F("ground_under", has("ground_core"), "scripts/city/city_world_scene.gd ground", "clip or lift 6 cm"),
]


def assign(d, c):
    """family index per pair (-1 = no family of its own)"""
    N = d["names"].astype(str)
    ny = d["n"][:, 1]
    o = np.where(ny > .7, 0, np.where(ny < -.7, 1, 2))
    g = np.digitize(np.abs(d["gap"]), [.0003, .003])
    low = (d["c"][:, 1] < 5).astype(int)
    K = np.stack([d["la"], d["lb"], np.round(d["ya"] * 10), np.round(d["yb"] * 10), o, g, low], 1).astype(np.int64)
    u, inv = np.unique(K, axis=0, return_inverse=True)
    r = np.full(len(u), -1)
    for i, (la, lb, ya, yb, oo, gg, lo) in enumerate(u):
        q = (str(N[la]), str(N[lb]), ya / 10, yb / 10, ("floor", "soffit", "wall")[oo], (.0001, .001, .01)[gg])
        for j, f in enumerate(FAMILIES):
            try:
                ok = f[1](*q, (0, 0. if lo else 9.)) if f[0] == "bridge_pier_cap" else f[1](*q)
            except TypeError:
                ok = f[1](*q[:2])
            if ok:
                r[i] = j
                break
    return r[inv.ravel()]


def places(d, c, fam, tier):
    out = []
    N = d["names"].astype(str)
    m = (c["E"] >= .005) | (c["N"] >= .01) | (c["F"] >= .05)
    for q in clusters(d, m):
        for j in np.unique(fam[q]):
            r = q[fam[q] == j]
            E, Nn, Ff = (float(c[k][r].sum()) for k in "ENF")
            cls = "E" if E >= LIMIT["E"] else "N" if E + Nn >= LIMIT["N"] else "F" if E + Nn + Ff >= LIMIT["F"] else "-"
            i = r[np.argmax(c["score"][r])]
            la, lb = N[d["la"][i]], N[d["lb"][i]]
            name = FAMILIES[j][0] if j >= 0 else "other:" + "/".join(sorted((la, lb)))
            sz = [round(float(d["len"][r].max()), 2), round(float(d["wid"][r].max()), 2)]
            P = d["c"][i]
            out.append(dict(family=name, cls=cls, tier=tier, x=round(float(P[0]), 2), y=round(float(P[1]), 3), z=round(float(P[2]), 2), n=[round(float(v), 2) for v in d["n"][i]],
                            size=sz, E=round(E, 3), N=round(Nn, 3), F=round(Ff, 3), gap_mm=round(float(np.median(np.abs(d["gap"][r]))) * 1000, 2), far=float(c["far"][i]), score=float(c["score"][r].sum()),
                            layers="%s|%g / %s|%g" % (la, d["ya"][i], lb, d["yb"][i]), colours="%s / %s" % (rgb(c["ca"][i]), rgb(c["cb"][i])), blocks="%s / %s" % (N[d["ka"][i]], N[d["kb"][i]]), pairs=len(r)))
    return out


def proto_places(d, c):
    """pairs inside a prototype, moved to every instance: keeps the ones that are above ground"""
    N = d["names"].astype(str)
    out = []
    m = (c["E"] >= .004) | (c["N"] >= .01) | (c["F"] >= .05)
    for k in np.unique(d["ka"][m]):
        ln, pn = N[k].split(":", 1)
        pn = pn.rsplit(" x", 1)[0]
        l = get(ln)
        pid = [i for i, p in enumerate(l.protos) if p.name == pn][0]
        X = l.xf[l.pid == pid].astype(float)
        r = np.flatnonzero(m & (d["ka"] == k))
        org = l.origin()[l.pid == pid] if hasattr(l, "origin") else X[:, [3, 7, 11]]
        T = X.reshape(-1, 3, 4)
        tot = np.zeros((len(T), 3))
        for i in r:
            P = T[:, :, :3] @ d["c"][i].astype(float) + T[:, :, 3]
            n = T[:, :, :3] @ d["n"][i].astype(float)
            n /= np.linalg.norm(n, axis=1)[:, None] + 1e-9
            s2 = np.abs(np.linalg.det(T[:, :, :3])) ** (2 / 3)
            up = ~buried(P, n)
            for q, a in enumerate("ENF"):
                tot[:, q] += c[a][i] * up * s2
        E, Nn, Ff = tot.sum(0)
        each = tot.max(0)
        cls = "E" if each[0] >= LIMIT["E"] else "N" if each[0] + each[1] >= LIMIT["N"] else "F" if each.sum() >= LIMIT["F"] else "-"
        hit = np.flatnonzero(tot.sum(1) > .01)
        if not len(hit):
            continue
        i = r[np.argmax((c["E"] + c["N"] + c["F"])[r])]
        b = hit[np.argmax(tot[hit].sum(1))]
        P = T[b, :, :3] @ d["c"][i].astype(float) + T[b, :, 3]
        out.append(dict(family="part:" + ln, cls=cls, tier="proto", x=round(P[0], 2), y=round(P[1], 3), z=round(P[2], 2), n=[round(float(v), 2) for v in d["n"][i]], size=[round(float(d["len"][i]), 2), round(float(d["wid"][i]), 2)],
                        E=round(float(E), 3), N=round(float(Nn), 3), F=round(float(Ff), 3), gap_mm=round(float(abs(d["gap"][i])) * 1000, 2), far=float(c["far"][i]), score=float((E + Nn * .5) * 200), layers="%s|%g / %g" % (N[k], d["ya"][i], d["yb"][i]),
                        colours="%s / %s" % (rgb(c["ca"][i]), rgb(c["cb"][i])) if c["known"][i] else "", blocks=N[k], pairs=len(r), instances=int(len(hit)), each_m2=[round(float(v), 3) for v in each],
                        local=[np.round(d["c"][i], 2).tolist()]))
    return out


def table(rows, title):
    fam = {}
    for r in rows:
        fam.setdefault(r["family"], []).append(r)
    print("\n%s\n%-26s %7s %9s %9s %10s  %s" % (title, "family", "defects", "E m2", "N m2", "F m2", "worst place"))
    tot = dict(E=0, N=0, F=0)
    for k, v in sorted(fam.items(), key=lambda q: -sum(r["score"] for r in q[1])):
        n = {a: sum(r["cls"] == a for r in v) * 1 for a in "ENF"}
        for a in "ENF":
            tot[a] += n[a]
        if not sum(n.values()):
            continue
        b = max(v, key=lambda r: r["score"])
        print("%-26s E%-4d N%-4d F%-4d %8.1f %8.1f %9.1f  %.1f,%.2f,%.1f gap %.2f mm %s" % (k, n["E"], n["N"], n["F"], *(sum(r[a] for r in v) for a in "ENF"), b["x"], b["y"], b["z"], b["gap_mm"], b["layers"]))
    print("places: E %(E)d  N %(N)d  F %(F)d" % tot)
    return tot


def areas(d, c, tier):
    k = (c["look"] == 2)
    w = c["w"] * k[:, None]
    f = c["far"]
    print("%s: %d pairs, %d exposed, %d look different. Visible m2 in one depth step, seen square on, at 30 / 100 / 300 m: near 0.1: %.0f / %.0f / %.0f   near 0.2: %.0f / %.0f / %.0f   desktop (32 bit): %.0f at any distance" % (
        tier, len(f), (c["vis"] > 0).sum(), (k & (c["vis"] > 0)).sum(), w[:, 1].sum(), w[f >= 100, 3].sum(), w[f >= 300, 5].sum(), w[:, 0].sum(), w[f >= 100, 2].sum(), w[f >= 300, 4].sum(), w[:, 0].sum()))
    q = c["look"] == 1
    print("   weak (same material and tint, texture offset only, not failed): %.0f m2 within 0.3 mm" % (c["w"][q, 0].sum()))


def run(tier, reuse=False, box=None):
    f = "%s/pairs_%s%s.npz" % (HERE, tier, TAG)
    if reuse and os.path.exists(f):
        d = dict(np.load(f))
    else:
        d = protos() if tier == "proto" else scan(tier, box)
        if box is None:
            np.savez(f, **d)
    if tier == "phone":                           # co_far.gdshader squeezes the horizon mesh towards the camera: its baked position means nothing
        v = np.flatnonzero(d["names"] == "coast_vista")
        m = ~np.isin(d["la"], v) & ~np.isin(d["lb"], v)
        d = {k: (a if k == "names" else a[m]) for k, a in d.items()}
    c = classify(d, tier == "proto")
    areas(d, c, tier)
    return d, c, (proto_places(d, c) if tier == "proto" else places(d, c, assign(d, c), tier))


def main(a):
    opt = lambda k: a[a.index(k) + 1] if k in a else None
    box = tuple(float(v) for v in opt("--box").split(",")) if "--box" in a else None
    tiers = [opt("--tier")] if "--tier" in a and opt("--tier") != "all" else ["pc", "phone", "proto"]
    print("source", owio.SRC)
    rows = []
    for t in ["pc"] if box else tiers:
        rows += run(t, "--reuse" in a, box)[2]
        if t == "phone" and len(tiers) > 1:       # places that the pc tier already has are not listed twice
            seen = {(r["family"], round(r["x"]), round(r["y"]), round(r["z"])) for r in rows if r["tier"] == "pc"}
            rows = [r for r in rows if r["tier"] != "phone" or (r["family"], round(r["x"]), round(r["y"]), round(r["z"])) not in seen]
    rows.sort(key=lambda r: -r["score"])
    if "--list" in a:
        i = a.index("--list")
        k = int(a[i + 2]) if len(a) > i + 2 and a[i + 2].isdigit() else 40
        for r in [r for r in rows if r["family"] == a[i + 1] and r["cls"] != "-"][:k]:
            print(json.dumps({q: v for q, v in r.items() if q not in ("score", "far")}, ensure_ascii=False))
    tot = dict(E=0, N=0, F=0)
    for t in tiers:
        s = [r for r in rows if r["tier"] == t]
        if s:
            q = table(s, {"pc": "PC TIER", "phone": "PHONE TIER, only what the pc tier does not have", "proto": "INSIDE ONE PART, m2 summed over all instances above ground"}[t])
            tot = {k: tot[k] + q[k] for k in tot}
    if box is None and len(tiers) == 3:
        fix = {f[0]: (f[2], f[3]) for f in FAMILIES}
        fix.update({k: tuple(v) for k, v in FIX.items()})
        J = []
        for r in rows:
            if r["cls"] == "-":
                continue
            s = fix.get(r["family"] + "|" + r["blocks"].split(" x")[0].split(":", 1)[-1], fix.get(r["family"], ("not traced", "offset 6 cm or drop the hidden face")))
            J.append(dict(id="COP-%04d" % (len(J) + 1), category=r["family"], cls=r["cls"], tier=r["tier"], x=r["x"], y=r["y"], z=r["z"], normal=r["n"], size=r["size"],
                          measure=dict(gap_mm=r["gap_mm"], m2_exact=r["E"], m2_3mm=r["N"], m2_27mm=r["F"], instances=r.get("instances", 1)), source_block=r["blocks"], layers=r["layers"], colours=r["colours"], generator=s[0], suggested_fix=s[1]))
        json.dump(J, open("%s/instances%s.json" % (HERE, TAG), "w", encoding="utf-8"), ensure_ascii=False, indent=0)
        print("\nwrote instances%s.json, %d places" % (TAG, len(J)))
    bad = tot["E"] + tot["N"] + (tot["F"] if "--far" in a else 0)
    print("RESULT %s: E %d  N %d  F %d%s" % ("FAIL" if bad else "PASS", tot["E"], tot["N"], tot["F"], "" if "--far" in a else " (F reported only, --far to enforce)"))
    return 1 if bad else 0


FIX = {"part:machi_inst": ("_tasks/city_machi/homes.py:383 yard() box sides and :237 fence() faces, both on the lot line from y -1.6 up",
                           "inset the drawn yard box 3 cm on each side (the .16 m thick fence covers the gap), keep the solid"),
       "coast_road_joint": ("_tasks/city_coast/scene.py:94 side roads at +.03 over the ring road at +.02 (line 69)", "end the side road ribbon at the ring road edge"),
       }                                          # overrides, "family" or "family|block" -> (generator, fix)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
