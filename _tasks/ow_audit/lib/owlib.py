"""Offline model of the assembled Shibuya CITY map (SCN-11 audit, key lib). Read only, no Godot.

  import sys; sys.path.insert(0, "_tasks/ow_audit/lib"); import owlib as ow

Metres, x east, z south, y up, origin = scramble crossing. See README.md for examples.
"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../.."))      # 默认查自己所在的工程
import functools, gzip, json, os, struct, sys
import numpy as np
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from owio import DATA, ROOT, SRC, pack, room
from owgeo import Mesh, Inst, Hash, Drop, Solids, join, xform, rows, yaw_rows, solid_mesh, solid_corners, solid_lo_hi

HERE = os.path.dirname(os.path.abspath(__file__)).replace("\\", "/") + "/"
CACHE = HERE + ("cache_fix/" if os.environ.get("OW_SRC") else "cache/")     # OW_SRC = another project folder
VER = 4
SEA = 2.0
UP = np.array([0., 1., 0.])


def memo(fn):
    return functools.lru_cache(None)(fn)


# =====================================================================================================
# npz cache
# =====================================================================================================

def _stamp(files):
    out = [VER]
    for f in files:
        s = os.stat(DATA + f)
        out += [f, s.st_size, int(s.st_mtime)]
    return json.dumps(out)


def _save(name, files, obj):
    os.makedirs(CACHE, exist_ok=True)
    d = {"stamp": np.array(_stamp(files))}
    ms = [obj] if isinstance(obj, Mesh) else obj.protos
    if isinstance(obj, Inst):
        d.update(pid=obj.pid, xf=obj.xf, tag=obj.tag)
        d["nv"] = np.array([len(m.pos) for m in ms], np.int64)
        d["nt"] = np.array([len(m.idx) for m in ms], np.int64)
    for k in Mesh.KEYS:
        d["m_" + k] = np.concatenate([getattr(m, k) for m in ms]) if ms else np.zeros((0, 3), np.float32)
    d["names"] = np.array(json.dumps([m.name for m in ms], ensure_ascii=False))
    d["blocks"] = np.array(json.dumps([list(m.blocks) for m in ms], ensure_ascii=False))
    tmp = CACHE + name + ".%d.tmp.npz" % os.getpid()
    np.savez(tmp, **d)
    os.replace(tmp, CACHE + name + ".npz")


def _load(name, files):
    p = CACHE + name + ".npz"
    if not os.path.exists(p):
        return None
    try:
        z = np.load(p, allow_pickle=False)
        if str(z["stamp"]) != _stamp(files):
            return None
        names, blocks = json.loads(str(z["names"])), json.loads(str(z["blocks"]))
        a = {k: z["m_" + k] for k in Mesh.KEYS}
        if "pid" not in z:
            return Mesh(a["pos"], a["idx"], a["nrm"], a["lay"], a["aux"], a["blk"], blocks[0], names[0])
        nv, nt = np.append(0, np.cumsum(z["nv"])), np.append(0, np.cumsum(z["nt"]))
        ps = [Mesh(a["pos"][nv[i]:nv[i + 1]], a["idx"][nt[i]:nt[i + 1]], a["nrm"][nv[i]:nv[i + 1]], a["lay"][nt[i]:nt[i + 1]],
                   a["aux"][nt[i]:nt[i + 1]], a["blk"][nt[i]:nt[i + 1]], blocks[i], names[i]) for i in range(len(names))]
        return Inst(ps, z["pid"], z["xf"], z["tag"], name)
    except Exception as e:      # a half written or old cache is rebuilt
        print("[owlib] cache %s ignored: %s" % (name, e), file=sys.stderr)
        return None


# =====================================================================================================
# 1. grid: heights, building ids, ground class
# =====================================================================================================

N = 2048
HALF = 1024
CORE = 960.0
STREET_CLASSES = {0: "paved plaza / sidewalk (tile look)", 1: "road", 2: "sidewalk brick", 3: "green", 4: "special (layer 3)", 6: "ordinary lot / asphalt"}      # names inferred from city_ground.gdshader:524-600


class Grid:
    """1 m cells, cell i covers x in [i-1024, i-1023); arrays indexed [z][x]"""


def _raw_layers():
    b = open(DATA + "grid_layers.bin", "rb").read()
    assert b[:4] == b"CSG2"
    sz = struct.unpack("<4I", b[4:20])
    at, out = 20, []
    for s in sz:
        out.append(gzip.decompress(b[at:at + s]))
        at += s
    return out


@memo
def grid_raw():
    """grid_layers.bin as shipped, before the ce / machi / hero patches"""
    t, b, g, c = _raw_layers()
    o = Grid()
    o.terr = np.frombuffer(t, "<u2").reshape(N, N)
    o.bid = np.frombuffer(b, "<u2").reshape(N, N)
    o.rgba = np.frombuffer(g, np.uint8).reshape(N, N, 4)
    o.cls = np.frombuffer(c, np.uint8).reshape(N, N)
    return o


@memo
def grid():
    """what the runtime has after EffectiveCity.apply (ce -> coast -> machi -> hero): room_city.bin pasted over the raw layers"""
    r, o = grid_raw(), Grid()
    rm = room("room_city.bin")
    for key, w, src in (("terr", 2, r.terr), ("bid", 2, r.bid), ("ground", 4, r.rgba)):
        a = src.copy()
        q, body, at = rm.head["rects"][key], rm.raw(key), 0
        for i in range(0, len(q), 4):
            x, z, ww, hh = [int(v) for v in q[i:i + 4]]
            n = ww * hh * w
            if w == 2:
                a[z:z + hh, x:x + ww] = np.frombuffer(body, "<u2", ww * hh, at).reshape(hh, ww)
            else:
                a[z:z + hh, x:x + ww] = np.frombuffer(body, np.uint8, n, at).reshape(hh, ww, 4)
            at += n
        assert at == len(body)
        setattr(o, "rgba" if key == "ground" else key, a)
    o.cls = r.cls
    return o


@memo
def _coast():
    p = pack("coast.bin")
    o = Grid()
    o.h = p.arr("height", "<u2").reshape(p.head["n"], p.head["n"]).astype(np.float64)
    o.tun = [(int(t[0]), int(t[1]), int(t[2]), int(t[3]), p.arr("tun%d" % i, "<u2").reshape(int(t[3]), int(t[2]), 2).astype(np.float64)) for i, t in enumerate(p.head["tunnels"])]
    return o


@memo
def _dem():
    p = pack("hb_city.bin")
    x, z, w, h, s = [float(v) for v in p.head["ext"]]
    nx, nz = round(w / s) + 1, round(h / s) + 1
    return x, z, w, h, s, p.arr("dem", "<u2").reshape(nz, nx).astype(np.float64)


def _xz(x, z):
    x, z = np.broadcast_arrays(np.asarray(x, np.float64), np.asarray(z, np.float64))
    return x, z


def core_height(x, z, raw=False):
    """city_data.gd:451 height() for the +-960 m core grid"""
    x, z = _xz(x, z)
    t = (grid_raw() if raw else grid()).terr
    fx, fz = x + HALF - .5, z + HALF - .5
    i = np.clip(np.floor(fx).astype(np.int64), 0, N - 2)
    j = np.clip(np.floor(fz).astype(np.int64), 0, N - 2)
    ax, az = np.clip(fx - i, 0, 1), np.clip(fz - j, 0, 1)
    a, b, c, d = [t[j + q, i + p].astype(np.float64) for q in (0, 1) for p in (0, 1)]
    return ((a + (b - a) * ax) * (1 - az) + (c + (d - c) * ax) * az - 5000.) * .01


def harbor_dem(x, z):
    """hb_data.gd:32 ground(); 0 = no harbor surface there; nan outside the DEM extent"""
    x, z = _xz(x, z)
    x0, z0, w, h, s, m = _dem()
    nz, nx = m.shape
    sx, sz = np.clip((x - x0) / s, 0, nx - 1), np.clip((z - z0) / s, 0, nz - 1)
    i, j = np.minimum(sx.astype(np.int64), nx - 2), np.minimum(sz.astype(np.int64), nz - 2)
    u, v = sx - i, sz - j
    a, b, c, d = m[j, i], m[j, i + 1], m[j + 1, i], m[j + 1, i + 1]
    y = (a + (b - a) * u + (c - a) * v + (a + d - b - c) * np.maximum(u + v - 1, 0)) * .01
    return np.where((x >= x0) & (x <= x0 + w) & (z >= z0) & (z <= z0 + h), y, np.nan)


def coast_grid_height(x, z):
    """coast.bin 2 m height field alone (sea bed included)"""
    x, z = _xz(x, z)
    h = _coast().h
    n = h.shape[0]
    fx, fz = np.clip((x + 2048.) / 2., 0, n - 1.001), np.clip((z + 2048.) / 2., 0, n - 1.001)
    i, j = fx.astype(np.int64), fz.astype(np.int64)
    ax, az = fx - i, fz - j
    return ((h[j, i] * (1 - ax) + h[j, i + 1] * ax) * (1 - az) + (h[j + 1, i] * (1 - ax) + h[j + 1, i + 1] * ax) * az - 2000.) * .01


def bed(x, z):
    """co_data.gd:110: harbor DEM where it exists, else the coast height field; no water clamp"""
    y = harbor_dem(x, z)
    return np.where(np.nan_to_num(y, nan=0.) > 0, y, coast_grid_height(x, z))


def outside(x, z):
    x, z = _xz(x, z)
    return (np.abs(x) > CORE) | (np.abs(z) > CORE)


def ground(x, z):
    """walkable terrain height as the runtime answers it (city_data.gd:451): patched core grid inside +-960 m, coast / harbor
    outside, clamped to SEA-0.22 over water. Vectorised, returns float64."""
    x, z = _xz(x, z)
    o = outside(x, z)
    return np.where(o, np.maximum(bed(x, z), SEA - .22), core_height(np.clip(x, -CORE, CORE), np.clip(z, -CORE, CORE)))


def ground_src(x, z):
    """0 core grid, 1 coast height field, 2 harbor DEM, 3 water (bed under SEA-0.1)"""
    x, z = _xz(x, z)
    o = outside(x, z)
    s = np.where(o, np.where(np.nan_to_num(harbor_dem(x, z), nan=0.) > 0, 2, 1), 0)
    return np.where(o & (bed(x, z) < SEA - .1), 3, s)


def _cell(x, z):
    x, z = _xz(x, z)
    return np.clip(np.floor(z).astype(np.int64) + HALF, 0, N - 1), np.clip(np.floor(x).astype(np.int64) + HALF, 0, N - 1), outside(x, z)


def ground_class(x, z, raw=False):
    """land class of the 1 m cell inside +-960 m: 1 road, 2 sidewalk, 3 green, 0 / 4 / 6 other paving (STREET_CLASSES); 255 outside the core grid"""
    j, i, o = _cell(x, z)
    return np.where(o, 255, (grid_raw() if raw else grid()).rgba[j, i, 0])


def road_cover(x, z):
    """road coverage 0..1 of the cell (ground texture G)"""
    j, i, o = _cell(x, z)
    return np.where(o, 0., grid().rgba[j, i, 1] / 255.)


def wall_dist(x, z):
    """baked distance to the nearest building in metres (ground texture B / 32, saturates near 8 m)"""
    j, i, o = _cell(x, z)
    return np.where(o, np.nan, grid().rgba[j, i, 2] / 32.)


def bid_at(x, z, raw=False):
    """building id of the 1 m cell, 0 = none"""
    j, i, o = _cell(x, z)
    return np.where(o, 0, (grid_raw() if raw else grid()).bid[j, i])


def lid(x, z):
    """hill above the tunnels (co_data.gd:136): (top, bottom), (-1e9, 1e9) where there is none"""
    x, z = _xz(x, z)
    x, z = np.atleast_1d(x), np.atleast_1d(z)
    top, bot = np.full(x.shape, -1e9), np.full(x.shape, 1e9)
    fx, fz = (x + 2048.) / 2., (z + 2048.) / 2.
    for i0, j0, w, h, b in _coast().tun:
        i, j = np.floor(fx).astype(int) - i0, np.floor(fz).astype(int) - j0
        ok = (i >= 0) & (j >= 0) & (i < w - 1) & (j < h - 1) & (top < -1e8) & outside(x, z)
        if not ok.any():
            continue
        ii, jj, ax, az = i[ok], j[ok], (fx - np.floor(fx))[ok], (fz - np.floor(fz))[ok]
        t = np.zeros(len(ii)); bb = np.zeros(len(ii)); wt = np.zeros(len(ii))
        for q in range(4):
            v = b[jj + (q >> 1), ii + (q & 1)]
            k = np.where(v[:, 0] > 0, (ax if q & 1 else 1 - ax) * (az if q >> 1 else 1 - az) + 1e-4, 0)
            t += v[:, 0] * k; bb += v[:, 1] * k; wt += k
        good = wt >= .45
        s = np.nonzero(ok)[0][good] if ok.ndim == 1 else None
        top[s], bot[s] = t[good] / wt[good] * .01 - 20., bb[good] / wt[good] * .01 - 20.
    return top, bot


# =====================================================================================================
# buildings
# =====================================================================================================

@memo
def buildings():
    """dict of arrays indexed by building id (row 0 unused): base top floor (y), style, col (n,3), core (1 = destructible centre),
    seed, box (n,4) world x0 z0 x1 z1 (cell bounds), area, state: 'std' mesh in city_bld, 'hero' replaced by hero layers,
    'ce' lot added by the ce patch (drawn by ce_room), 'cut' removed"""
    b = open(DATA + "bldg.bin", "rb").read()
    n = struct.unpack("<I", b[:4])[0]
    d = np.frombuffer(b, np.dtype([("f", "<f4", 3), ("c", "u1", 4), ("core", "u1"), ("seed", "u1"), ("box", "<u2", 4), ("pad", "u1", 2), ("area", "<u4")]), n, 4)
    r = room("room_city.bin").head["rows"]
    o = {"base": np.append(d["f"][:, 0], r["b_base"]).astype(np.float64), "top": np.append(d["f"][:, 1], r["b_top"]).astype(np.float64),
         "floor": np.append(d["f"][:, 2], r["b_floor"]).astype(np.float64), "style": np.append(d["c"][:, 0], r["b_style"]),
         "core": np.append(d["core"], r["b_core"]), "seed": np.append(d["seed"], r["b_seed"]),
         "area": np.append(d["area"], r["b_area"]).astype(np.int64)}
    bx = np.concatenate([d["box"].astype(np.int64), np.asarray(r["b_box"], np.int64).reshape(-1, 4)])
    o["box"] = np.stack([bx[:, 0] - HALF, bx[:, 1] - HALF, bx[:, 2] - HALF + 1, bx[:, 3] - HALF + 1], 1).astype(np.float64)
    c = r["b_col"]
    c = np.asarray(c, np.float64)
    o["col"] = np.concatenate([d["c"][:, 1:4] / 255., c.reshape(len(r["b_base"]), -1)[:, :3]])
    cells = np.bincount(grid().bid.ravel(), minlength=len(o["base"]))[:len(o["base"])]
    o["cells"] = cells
    st = np.array(["std"] * len(o["base"]), dtype="<U4")
    st[n:] = "ce"
    st[np.asarray(pack("hero.bin").head["kill_bids"], int)] = "hero"
    st[(cells == 0) & (st != "hero")] = "cut"
    st[0] = "cut"
    o["state"] = st
    return o


def footprint(bid):
    """(x, z) centres of the 1 m cells of one building (patched grid)"""
    j, i = np.nonzero(grid().bid == bid)
    return i - HALF + .5, j - HALF + .5


# =====================================================================================================
# 3. solids
# =====================================================================================================

# source -> (file, xz domain in which the runtime asks it) ; co_data.gd:177, city_world.gd:201
SOLID_SRC = {
    "coast": ("coast.bin", None), "harbor": ("hb_city.bin", (-9e9, 232., 9e9, 9e9)), "center": ("hb_center.bin", (40., -24., 96., 32.)),
    "plaza": ("hb_plaza.bin", (-956., -956., 956., 956.)), "fair": ("hb_fair.bin", (1340., -650., 9e9, 250.)),
    "machi": ("machi.bin", None), "cu": ("cu_sites.bin", None)}


@memo
def solid_boxes(src):
    """(N,9) f32: x z ux uz halfLen halfWid topAtMinusU topAtPlusU bottom. src in SOLID_SRC or 'elev'"""
    if src == "elev":
        e = elevated_solids()
        a, b = e[:, 0:2], e[:, 2:4]
        l = np.maximum(np.linalg.norm(b - a, axis=1), 1e-9)
        d = (b - a) / l[:, None]
        c = (a + b) * .5
        # the runtime test is a capsule (distance <= hw): the box below adds hw at both ends, so it is a superset at the 4 corners
        return np.stack([c[:, 0], c[:, 1], d[:, 0], d[:, 1], l * .5 + e[:, 4], e[:, 4], e[:, 5], e[:, 5], e[:, 6]], 1)
    return pack(SOLID_SRC[src][0]).f32("solids", 9)


@memo
def solids(*src):
    """Solids over the named sources (all when empty), clipped to the domain each source is asked in. .src indexes .names"""
    names = list(src) or list(SOLID_SRC) + ["elev"]
    S, I = [], []
    for k, n in enumerate(names):
        s = solid_boxes(n)
        S.append(s)
        I.append(np.full(len(s), k))
    o = Solids(np.concatenate(S), np.concatenate(I), names)
    o.row = np.concatenate([np.arange(len(solid_boxes(n))) for n in names])
    return o


def _domain(o, x, z, i, p):
    ok = np.ones(len(i), bool)
    for k, n in enumerate(o.names):
        d = SOLID_SRC.get(n, (None, None))[1]
        if d is not None:
            m = o.src[i] == k
            ok[m] = (x[p[m]] >= d[0]) & (x[p[m]] <= d[2]) & (z[p[m]] >= d[1]) & (z[p[m]] <= d[3])
    return ok


def solid_top(x, z, below=1e9, bld=True, o=None):
    """city_world.gd:201 solid_h without trains, rubble or damage: highest solid top whose bottom is under `below`.
    Returns (y, source): y=-1e9 and '' when nothing is there; source is a SOLID_SRC name, 'elev', 'bld' or 'lid'"""
    return _solid(x, z, below, bld, o, True)


def solid_ceil(x, z, above, bld=True, o=None):
    """first solid underside at or over `above` (city_world.gd:229); 1e9 when open"""
    return _solid(x, z, above, bld, o, False)


def _solid(x, z, lim, bld, o, up):
    x, z = _xz(x, z)
    x, z = np.atleast_1d(x).ravel().astype(np.float64), np.atleast_1d(z).ravel().astype(np.float64)
    lim = np.broadcast_to(np.asarray(lim, np.float64), x.shape)
    o = o or solids()
    names = np.array(o.names + ["bld", "lid", ""])
    y, s = np.full(len(x), -1e9 if up else 1e9), np.full(len(x), len(names) - 1)
    p, i, t, b = o._pairs(x, z)
    k = (b < lim[p] if up else b >= lim[p]) & _domain(o, x, z, i, p)
    p, i, v = p[k], i[k], (t if up else -b)[k]
    q = np.lexsort((v, p))
    y[p[q]], s[p[q]] = (v if up else -v)[q], o.src[i[q]]
    if bld:
        B, id_ = buildings(), bid_at(x, z)
        h, f = B["top"][id_], B["base"][id_]
        m = (id_ > 0) & ((f < lim) & (h > y) if up else (f >= lim) & (f < y))
        y[m], s[m] = (h if up else f)[m], len(names) - 3
    a, c = lid(x, z)
    m = (c < lim) & (a > y) if up else (c >= lim) & (c < y)
    y[m], s[m] = (a if up else c)[m], len(names) - 2
    return y, names[s]


def solid_inside(x, y, z, bld=True, o=None):
    """name of the source that contains the point, '' when free"""
    x, z = _xz(x, z)
    x, z = np.atleast_1d(x).ravel().astype(np.float64), np.atleast_1d(z).ravel().astype(np.float64)
    y = np.broadcast_to(np.asarray(y, np.float64), x.shape)
    o = o or solids()
    names = np.array(o.names + ["bld", "lid", ""])
    s = np.full(len(x), len(names) - 1)
    p, i, t, b = o._pairs(x, z)
    k = (y[p] >= b) & (y[p] <= t) & _domain(o, x, z, i, p)
    s[p[k]] = o.src[i[k]]
    a, c = lid(x, z)
    s[(y >= c) & (y <= a)] = len(names) - 2
    if bld:
        B, id_ = buildings(), bid_at(x, z)
        s[(id_ > 0) & (y >= B["base"][id_]) & (y <= B["top"][id_])] = len(names) - 3
    return names[s]


# =====================================================================================================
# elevated structures (city_world_scene.gd:1044)
# =====================================================================================================

KIND = {0: "JR rail viaduct", 1: "footbridge", 2: "highway viaduct", 3: "thin deck"}


@memo
def elevated():
    """the elevated prop rows kept at runtime (machi removes kind 1 rows inside its area): (M,7) ax az bx bz width top kind"""
    return np.asarray(props("elevated"), np.float64).reshape(-1, 7)


def _elev_walk():
    out, piers = [], []
    seg = elevated()
    for si, (ax, az, bx, bz, w, top, kind) in enumerate(seg):
        a, b, hw = np.array([ax, az]), np.array([bx, bz]), w * .5
        th = 1.6 if kind != 3 else .8
        ln = np.linalg.norm(b - a)
        if ln < .5:
            continue
        d = (b - a) / ln
        sd = np.array([-d[1], d[0]])
        t = 6.
        while t < ln:
            p = a + d * t
            gy = float(core_height(p[0], p[1]) if not outside(*p) else ground(p[0], p[1]))
            if top - th - gy > 2.:
                for s in ((-1., 1.) if hw > 5. else (0.,)):
                    q = p + sd * s * (hw - 1.4)
                    out.append([*(q - d * .8), *(q + d * .8), .8, top - th, gy - .5, si, 1])
            t += 22.
        out.append([*(a - d * .4), *(b + d * .4), hw, top, top - th, si, 0])
    return np.array(out)


@memo
def elevated_solids(full=False):
    """(E,7) ax az bx bz halfWidth top bottom in runtime order (piers before their deck). full=True appends segment row, is_pier.
    A point is on it when its distance to the segment a-b is <= halfWidth"""
    e = _elev_walk()
    return e if full else e[:, :7]


# =====================================================================================================
# props tables
# =====================================================================================================

PROP_COLS = {
    "lamps": "x y z yaw", "trees": "x y z scale", "poles": "x y z yaw", "signals": "x y z yaw", "stripes": "x y z yaw width length",
    "dashes": "x y z yaw length width", "hedges": "x y z yaw length", "boards": "bid x y z nx nz w h kind tex",
    "roof": "bid x y z sx sy sz kind", "elevated": "ax az bx bz width top kind"}


@memo
def meta():
    return json.load(open(DATA + "meta.json", encoding="utf-8"))


@memo
def props(kind, raw=False):
    """meta.json table after the ce / machi / hero patches, as float64 rows; column names in PROP_COLS[kind]"""
    a = np.array([[float(v) for v in r] for r in meta()["props"][kind]], np.float64)
    if raw:
        return a
    k = room("room_city.bin").head["props"]
    if kind in k:
        q = np.asarray(k[kind]).reshape(-1, 2)
        a = np.concatenate([a[s:e] for s, e in q]) if len(q) else a[:0]
    if kind == "boards":
        a = np.concatenate([a, np.array([[float(v) for v in r[:10]] for r in pack("hero.bin").head["boards"]])])
    return a


# =====================================================================================================
# Godot random numbers (PCG32), used by the props that are scattered at load time
# =====================================================================================================

class PCG:
    M = 6364136223846793005
    MASK = (1 << 64) - 1

    def __init__(self, seed, inc=1442695040888963407):
        self.inc = ((inc << 1) | 1) & self.MASK
        self.s = 0
        self.rand()
        self.s = (self.s + seed) & self.MASK
        self.rand()

    def rand(self):
        o = self.s
        self.s = (o * self.M + self.inc) & self.MASK
        x = (((o >> 18) ^ o) >> 27) & 0xFFFFFFFF
        r = o >> 59
        return ((x >> r) | (x << ((-r) & 31))) & 0xFFFFFFFF

    def randf(self):
        e = self.rand()
        if e == 0:
            return 0.
        return float(np.float32(np.float32(self.rand() | 0x80000001) * 2. ** (-32 - (32 - e.bit_length()))))


SHOW = ["c_gt", "r_super", "c_tune", "r_cat", "c_race", "r_jeep", "c_gt", "c_tune"]


@memo
def prop_rng():
    """city_props.gd consumes one generator (seed 909) in this order: boards, trees, roof units, cars"""
    g = PCG(909)
    for r in props("boards"):
        g.randf()
        if int(r[8]) == 2:
            g.randf()
    yaw = np.array([g.randf() * 2 * np.pi for _ in range(len(props("trees")))])
    for _ in range(len(props("roof"))):
        g.randf()
    d = props("dashes", raw=True)
    k = room("room_city.bin").head["props"].get("car_dashes")
    # the compact table drops rows the picker would skip anyway without drawing a number, so the full list gives the same draws
    picks = []
    for i, e in enumerate(d):
        if e[4] < 4. or not 70. <= np.float32(np.hypot(e[0], e[2])) <= 360.:
            continue
        if g.randf() > .13:
            continue
        picks.append(i)
    flip = []
    for _ in picks:
        flip.append(g.randf() < .5)
        g.rand()
    return {"tree_yaw": yaw, "car_dash": np.array(picks), "car_flip": np.array(flip), "car_keep": k}


@memo
def parked_cars():
    """dict kind [M], xf (M,12), tag (M,), dropped. cl_cars.gd:280: each pick slides sideways to the nearest kerb and is dropped when it
    would sit on a lane (lane.near bitmap)"""
    r, d = prop_rng(), props("dashes", raw=True)
    near = np.unpackbits(np.frombuffer(pack("life.bin").raw("lane.near"), np.uint8), bitorder="little").reshape(N, N)
    kind, xf, tag, drop = [], [], [], 0
    road = lambda x, z: int(ground_class(x, z)) == 1
    for i, (di, fl) in enumerate(zip(r["car_dash"], r["car_flip"])):
        e = d[di]
        yaw = e[3] + (np.pi if fl else 0.)
        c, s = np.cos(yaw), np.sin(yaw)
        X, Z = np.array([c, 0, -s]), np.array([s, 0, c])
        p = np.array([e[0], 0, e[2]]) + X * 1.9
        best, at, flip = np.inf, None, False
        for sg in (1., -1.):
            for m in range(2, 28):
                x, z = p[0] + X[0] * sg * m * .5, p[2] + X[2] * sg * m * .5
                if road(x, z):
                    continue
                ok = all(not road(x + Z[0] * q + X[0] * sg * .8, z + Z[2] * q + X[2] * sg * .8) and road(x + Z[0] * q - X[0] * sg * 1.6, z + Z[2] * q - X[2] * sg * 1.6) for q in (-3.4, 3.4))
                if ok and m * .5 < best and m > 5:
                    best = m * .5
                    at = np.array([x, 0, z]) - X * sg * 1.35
                    if sg * X @ np.cross(UP, Z) < 0:
                        flip = not flip
                break
        if at is not None and near[min(max(int(np.floor(at[2])) + 1024, 0), 2047), min(max(int(np.floor(at[0])) + 1024, 0), 2047)]:
            at, drop = None, drop + 1
        if at is None:
            continue
        y = float(ground(at[0], at[2])) + .02
        kind.append(SHOW[(i // 3) % len(SHOW)] if i % 3 == 1 else "c_sedan")
        xf.append(yaw_rows([at[0]], [y], [at[2]], yaw + (np.pi if flip else 0.))[0])
        tag.append(di)
    for i, h in enumerate(pack("hb_city.bin").head["parked"]):
        kind.append(str(h[12]))
        xf.append(np.array(h[:12], float))
        tag.append(100000 + i)
    return {"kind": kind, "xf": np.array(xf), "tag": np.array(tag), "dropped": drop, "picked": len(r["car_dash"])}


ROOF_KINDS = ["rf_ac", "rf_ac", "rf_tank", "rf_solar", "rf_garden", "rf_stair"]


def roof_spots(mobile=False):
    """co_build.gd:566 _roof_spots: (kind (M,), x, z, y, turn) of the items scattered on non-core roofs (seed 77)"""
    g = PCG(77)
    n = int(1900. / 15.)
    R = []
    for j in range(n):
        for i in range(n):
            x, z = -950. + (i + g.randf()) * 15., -950. + (j + g.randf()) * 15.
            k, t = g.rand() % 6, g.rand() % 2
            if mobile and g.randf() < .4:
                continue
            R.append((x, z, ROOF_KINDS.index(ROOF_KINDS[k]), t))
    R = np.array(R)
    x, z = R[:, 0], R[:, 1]
    B, b = buildings(), bid_at(x, z).astype(int)
    ok = (b > 0) & (B["core"][b] == 0)
    for a, c in ((3.6, 3.), (-3.6, 3.), (3.6, -3.), (-3.6, -3.)):
        ok &= bid_at(x + a, z + c) == b
    R, b = R[ok], b[ok]
    y = B["top"][b]
    h, _ = solid_top(R[:, 0], R[:, 1], y + 1., o=solids("coast", "harbor", "center", "plaza", "machi", "elev"))
    ok = np.abs(h - y) <= .6
    return R[ok, 2].astype(int), R[ok, 0], R[ok, 1], y[ok], R[ok, 3] * np.pi / 2


# =====================================================================================================
# 4. markings, roads, lanes, walking network
# =====================================================================================================

def markings(raw=True):
    """core city paint quads: (M,7) x y z yaw halfAcross halfAlong kind (0 stripe / zebra / stop line, 1 dash).
    local +z (length) points to (sin yaw, cos yaw); y = ground at the centre. The surface shader paints them onto ground_core, so they
    have no thickness and no z-fighting; ce sites and the machi area have their ground replaced and do not show them.
    raw=False drops the rows whose centre lies in a replaced area"""
    s, d = props("stripes", raw=True), props("dashes", raw=True)
    a = np.concatenate([np.c_[s[:, :4], s[:, 4] * .5, s[:, 5] * .5, np.zeros(len(s))], np.c_[d[:, :4], d[:, 5] * .5, d[:, 4] * .5, np.ones(len(d))]])
    a[:, 1] = ground(a[:, 0], a[:, 2])
    return a if raw else a[~replaced_ground(a[:, 0], a[:, 2])]


def road_paint_sheet():
    """road_paint.bin header and tables the shader reads: dict(cell, grid, span, sizes (4,2) half sizes, index (g,g,4) u8, data (h,w,4) f16)"""
    b = open(DATA + "road_paint.bin", "rb").read()
    assert b[:4] == b"CRP1"
    ns, nd, cell, grid_, span, w, h, n, mx, nt = struct.unpack_from("<IIfIfIIIII", b, 4)
    at = 44
    sz = np.frombuffer(b, "<f4", nt * 2, at).reshape(-1, 2)
    at += nt * 8
    a, c = struct.unpack_from("<II", b, at)
    at += 8
    return dict(stripes=ns, dashes=nd, cell=cell, grid=grid_, span=span, entries=n, max_count=mx, sizes=sz,
                index=np.frombuffer(gzip.decompress(b[at:at + a]), np.uint8).reshape(grid_, grid_, 4),
                data=np.frombuffer(gzip.decompress(b[at + a:at + a + c]), "<f2").reshape(h, w, 4))


# site rects of the ce districts: x z w d; ground_core triangles inside are cut away (ce_zones.gd)
CE_SITES = {"shrine": (-832, -832, 224, 224), "takeshita": (608, -704, 224, 208), "dogenzaka": (-832, 496, 224, 208)}
CE_POCKETS = {"pk_red": (720, 240, 64), "pk_blue": (-240, 720, 64), "pk_red2": (240, -720, 64)}


def replaced_ground(x, z):
    """True where the original city ground mesh is cut out: 1 ce sites or the machi node mask"""
    x, z = _xz(x, z)
    r = np.zeros(x.shape, bool)
    for a, b, w, d in CE_SITES.values():
        r |= (x >= a) & (x < a + w) & (z >= b) & (z < b + d)
    p = pack("machi.bin")
    rx, rz, rw, rh = [int(v) for v in p.head["rect"]]
    node = p.arr("node", np.uint8).reshape(rh + 1, rw + 1) != 0
    i, j = np.floor(x + .5).astype(int) - rx, np.floor(z + .5).astype(int) - rz
    ok = (i >= 0) & (j >= 0) & (i <= rw) & (j <= rh)
    return r | (ok & node[np.clip(j, 0, rh), np.clip(i, 0, rw)])


@memo
def _kerb_field():
    p, out = pack("hb_kerb.bin"), np.zeros((1924, 1924, 2), np.uint8)
    for j in range(4):
        x, z = (j & 1) * 960, (j >> 1) * 960
        out[z:z + 964, x:x + 964] = p.arr(str(j), np.uint8).reshape(964, 964, 2)
    return out


def kerb_dist(x, z):
    """signed distance in metres to the kerb line the ground shader draws in the core city (hb_kerb.bin, city_ground.gdshader:489):
    > 0 on the carriageway, < 0 on the pavement, clamped to about +-5. This, not ground_class, is the visible road edge.
    There is no kerb step in the core city: ground_core is one smooth surface and the kerb is painted. nan outside +-960 m"""
    x, z = _xz(x, z)
    f = _kerb_field()[:, :, 0].astype(np.float64)
    px, pz = np.clip(x + 960., 0, 1920) + 1.5, np.clip(z + 960., 0, 1920) + 1.5      # texel centres are half a metre in
    i, j = np.floor(px).astype(int), np.floor(pz).astype(int)
    i, j = np.clip(i, 0, 1922), np.clip(j, 0, 1922)
    a, b = px - i, pz - j
    v = (f[j, i] * (1 - a) + f[j, i + 1] * a) * (1 - b) + (f[j + 1, i] * (1 - a) + f[j + 1, i + 1] * a) * b
    return np.where(outside(x, z), np.nan, (v - 128.) * .04)


def barriers():
    """level crossing arms (32,8): pivot x y z, dir x z when closed, length, sky-route distance, group. The arm is a 0.11 x 0.09 m bar from the pivot
    along dir, raised 82 degrees when open (co_build.gd:775)"""
    c = np.array(pack("coast.bin").head["cross"], float)
    c[:, 1] += .92
    return np.c_[c, np.arange(len(c)) // 4]


@memo
def roads():
    """road centrelines: name -> dict(p (K,3), w full width, src). coast.* carry baked heights; harbor.* come from _tasks/harbor/plan.py roads()
    with y from ground(). The core city has no centreline table: use lanes(), markings() and ground_class()==1"""
    c = pack("coast.bin")
    out = {}
    for k, v in c.head["roads"].items():
        out["coast." + k] = dict(p=c.f32("road." + k, 3).astype(np.float64), w=float(v["w"]), src="coast.bin:road." + k, info=v)
    import math, re
    from collections import defaultdict
    from pathlib import Path
    src = open(SRC + "_tasks/harbor/plan.py", encoding="utf-8").read()
    cut = lambda f: re.search(r"^def %s\(.*?(?=^def |^class |\Z)" % f, src, re.S | re.M).group(0)
    LAT, LON = 35.65950, 139.70055
    ns = dict(np=np, json=json, math=math, defaultdict=defaultdict, RAW=Path(SRC + "_tasks/tokyo/shibuya/raw"), SCALE=1.5, ORIGIN=np.array([1060., 1544.]), LAT=LAT, LON=LON,
              MX=111320 * math.cos(math.radians(LAT)), MZ=110950)
    exec(cut("arc") + cut("curve") + cut("roads"), ns)      # pure functions, only read osm/ways.json
    for nm, w, p in ns["roads"]():
        out["harbor." + nm] = dict(p=np.c_[p[:, 0], ground(p[:, 0], p[:, 1]), p[:, 1]], w=float(w), src="_tasks/harbor/plan.py:59", info={})
    return out


@memo
def lanes():
    """traffic lanes: dict p (K,3) points, start, count, signal, vmax (m/s), next (L,4) -1 = none, src 0 city 1 harbor.
    Points of lane i = p[start[i]:start[i]+count[i]], driving direction = point order. A car body is about 1.9 m wide"""
    a, h = pack("life.bin"), pack("hb_city.bin")
    p = np.concatenate([a.f32("lane.p", 3), h.f32("extra.lane.p", 3)])
    t0, t1 = a.i32("lane.t", 8), h.i32("extra.lane.t", 8)
    t = np.concatenate([t0, t1])
    return dict(p=p, start=t[:, 0], count=t[:, 1], signal=t[:, 2], vmax=t[:, 3] * .1, next=t[:, 4:], src=np.r_[np.zeros(len(t0), int), np.ones(len(t1), int)])


@memo
def nav():
    """pedestrian network after trails.gd: dict xz (K,2), zone, start (K+1), to (E,), kind (E,) low 7 bits crossing kind, 128 = narrow; frm (E,) source node.
    walking height = solid_top/ground at that xz; edges are straight lines"""
    a, h, t = pack("life.bin"), pack("hb_city.bin"), pack("hb_trails.bin")
    g = lambda k, d: np.concatenate([a.arr("nav." + k, d), h.arr("extra.nav." + k, d)]).copy()
    xz, zone, st, to, kind = g("p", "<f4").reshape(-1, 2), g("zone", "u1"), g("start", "<i4"), g("to", "<i4"), g("kind", "u1")
    n0, e0 = len(xz), len(to)
    if t.head["nodes"] == n0 and t.head["edges"] == e0:
        s = t.f32("shift", 3)
        xz[s[:, 0].astype(int)] = s[:, 1:]
        kind[t.i32("tight")] |= 128
        u = t.i32("turn", 3)
        to[u[:, 0]], kind[u[:, 0]] = u[:, 1], u[:, 2]
        c = t.f32("corner", 7)
        xz = np.concatenate([xz, c[:, :2]])
        zone = np.concatenate([zone, c[:, 2].astype(np.uint8)])
        to = np.concatenate([to, c[:, 3:5].astype(np.int32).ravel()])
        kind = np.concatenate([kind, c[:, 5:7].astype(np.uint8).ravel()])
        st = np.concatenate([st, e0 + 2 * np.arange(1, len(c) + 1)])
    return dict(xz=xz, zone=zone, start=st, to=to, kind=kind, frm=np.repeat(np.arange(len(xz)), np.diff(st)), base_nodes=n0, base_edges=e0)


@memo
def spots():
    """activity spots (M,7) of life.bin + harbor, as stored: x y z yaw kind ? node (see cl_folk.gd)"""
    a, h = pack("life.bin"), pack("hb_city.bin")
    s = a.f32("spots", 7)
    return s


# =====================================================================================================
# 5. trains
# =====================================================================================================

def _lerp_path(p, s, q):
    i = np.clip(np.searchsorted(s, q, side="left") - 1, 0, len(s) - 2)
    f = (q - s[i]) / np.maximum(s[i + 1] - s[i], .001)
    return p[i] + (p[i + 1] - p[i]) * np.asarray(f)[..., None]


class CoastTrain:
    """co_train.gd. Three trains share a 900 s clock; each lap takes one of 3 routes. pose(route, s) needs no clock"""
    ROUTES = [["e2i", "i2w", "w2x", "w2n", "n", "n2c", "c", "c2e"], ["e2i", "isle", "w2x", "w2n", "n", "n2e"], ["e2i", "isle", "w2x", "w2n", "n", "n2c", "c", "c2e"]]
    STOPS = {"e2i": [((1290, 0), "海上駅"), ((52, 1088), "浜町駅")], "w2x": [((-1431, 560), "崖下駅")], "n": [((-1262, -1428), "星見峠駅")], "c": [((70.8, -140), "渋谷駅")]}
    CARS = 5
    PITCH, DWELL, ACC, PERIOD, TRAINS = 13.2, 18., 1.3, 900., 3
    # car box: half width across, half length, floor, roof over the car origin (track top); solids are 6.35 x 1.36
    HALF_W, HALF_L, DECK, ROOF = 1.36, 6.6, 1.02, 3.72

    def __init__(self):
        c = pack("coast.bin")
        self.edges = {k: c.f32("sky." + k, 3).astype(np.float64) for k in c.head["sky"]}
        self.routes = [self._make(r) for r in self.ROUTES]

    def _make(self, names):
        P, S, acc, stops = [], [], 0., []
        for e in names:
            q, base = self.edges[e], len(S)
            for v in q:
                if P:
                    d = float(np.linalg.norm(P[-1] - v))
                    if d < .05:
                        continue
                    acc += d
                P.append(v)
                S.append(acc)
            for xz, nm in self.STOPS.get(e, []):
                a = np.array(P)[base:]
                stops.append((S[base + int(np.argmin((a[:, 0] - xz[0]) ** 2 + (a[:, 2] - xz[1]) ** 2))], nm))
        lo, hi = 8., 60.
        for _ in range(40):
            v = (lo + hi) * .5
            if acc / v + len(stops) * (self.DWELL + v / self.ACC) > self.PERIOD:
                lo = v
            else:
                hi = v
        return dict(p=np.array(P), s=np.array(S), len=acc, stops=stops, v=hi, names=names)

    def point(self, route, s):
        r = self.routes[route]
        return _lerp_path(r["p"], r["s"], np.asarray(s, np.float64))

    def pose(self, route, s, car=2):
        """(M,12) rows of car (0 head .. 4 tail) when the middle car is s metres along the route: local x right, y up, z forward"""
        r = self.routes[route]
        s = np.atleast_1d(np.asarray(s, np.float64)) + (2. - car) * self.PITCH
        a, b = np.clip(s + 4., .1, r["len"] - .1), np.clip(s - 4., 0., r["len"] - .2)
        A, B = self.point(route, a), self.point(route, b)
        f = A - B
        f /= np.linalg.norm(f, axis=1, keepdims=True)
        x = np.cross(UP, f)
        x /= np.linalg.norm(x, axis=1, keepdims=True)
        return rows(x, np.cross(f, x), f, (A + B) * .5)


class HarborTrain:
    """hb_train.gd Shiosai line: two tracks (0, 1), 3 cars, shuttle between two end stations"""
    PITCH, BOGIE, DWELL = 12.36, 3.88, 7.5
    CARS = 3

    def __init__(self):
        p = pack("hb_city.bin")
        self.pitch = float(p.head["rail_pitch"])
        self.routes = []
        for i, run, dur in p.head["rail_runs"]:
            q = p.f32("path%d" % i, 3).astype(np.float64)
            s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]
            self.routes.append(dict(p=q, s=s, len=s[-1], run=p.f32("extra." + run).astype(np.float64), duration=dur))

    def point(self, route, s):
        r = self.routes[route]
        return _lerp_path(r["p"], r["s"], np.clip(np.asarray(s, np.float64), 0, r["len"]))

    def pose(self, route, s, car=1):
        """(M,12) rows; local x = length axis (outward cab direction), y up, z side. s = centre of the middle car, inside [run[0], run[-1]]"""
        d = np.atleast_1d(np.asarray(s, np.float64)) + (car - 1) * self.pitch
        a, b = self.point(route, d - self.BOGIE), self.point(route, d + self.BOGIE)
        x = (a - b) if car == 0 else (b - a)
        x /= np.linalg.norm(x, axis=1, keepdims=True)
        z = np.cross(x, UP)
        z /= np.linalg.norm(z, axis=1, keepdims=True)
        return rows(x, np.cross(z, x), z, (a + b) * .5)

    def reach(self, route):
        """(first, last) centre position of the middle car = where it stands at the two stations"""
        r = self.routes[route]["run"]
        return float(r.min()), float(r.max())

    def body(self, car=1):
        """body Mesh of a car in local space (0/2 cab, 1 middle)"""
        k = "ptrain_car" if car == 1 else "ptrain_cab"
        p = pack("hb_city.bin")
        return Mesh(p.f32(k + ".pos", 3), p.i32(k + ".idx", 3), p.f32(k + ".nrm", 3), name=k, blocks=["hb_city.bin:" + k])


@memo
def coast_train():
    return CoastTrain()


@memo
def harbor_train():
    return HarborTrain()


def sweep(train, route, step=1., grow=0., s0=None, s1=None, y0=.35, y1=None):
    """swept boxes of every car along a route as solids (M,9) (one 'solid' box per sample of the middle of a car): use with Solids or solid_mesh.
    Box follows the pitch; heights are over the car origin"""
    r = train.routes[route]
    coast = isinstance(train, CoastTrain)
    if coast:
        a, b = 0., r["len"]
        hl, hw, top = train.HALF_L, train.HALF_W, train.ROOF
    else:
        a, b = train.reach(route)
        a, b = a - train.pitch, b + train.pitch
        m = train.body(1).bounds()
        hl, hw, top = m[1, 0], max(-m[0, 2], m[1, 2]), m[1, 1]
        y0 = m[0, 1] if y0 == .35 else y0
    s = np.arange(a if s0 is None else s0, (b if s1 is None else s1) + 1e-6, step)
    x = train.pose(route, s, 2 if coast else 1).reshape(-1, 3, 4)
    f, o = x[:, :, 2 if coast else 0], x[:, :, 3]
    h = np.linalg.norm(f[:, [0, 2]], axis=1)
    u = f[:, [0, 2]] / h[:, None]
    dy = f[:, 1] / h * hl
    t = o[:, 1] + (top if y1 is None else y1)
    return np.c_[o[:, 0], o[:, 2], u, np.full(len(s), hl * 1. + grow), np.full(len(s), hw + grow), t - dy + grow, t + dy + grow, o[:, 1] - np.abs(dy) + y0 - grow]


@memo
def stations():
    """platform records: list of dict(name, line, x, y, z, s, route) for the coast train stops and the two Shiosai platforms"""
    out = []
    c = coast_train()
    for k, r in enumerate(c.routes):
        for s, nm in r["stops"]:
            p = c.point(k, s)
            out.append(dict(name=nm, line="coast", route=k, s=float(s), x=float(p[0]), y=float(p[1]), z=float(p[2])))
    for s in pack("hb_platform.bin").head["platforms"]:
        out.append(dict(name=s[0], line="shiosai", route=-1, s=0., x=s[1], y=s[2], z=s[3], along=(s[4], s[5])))
    return out


# =====================================================================================================
# rides and other moving parts
# =====================================================================================================

def _ry(a):
    c, s = np.cos(a), np.sin(a)
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])


@memo
def rides():
    """list of dict: name, type, src, box (6: x0 y0 z0 x1 y1 z1 of everything the ride can reach) and type specific keys
      spin  pivot axis mesh radius ylo yhi            tower top rotor
      wheel pivot axis r n rpm mesh pods              island Ferris wheel (cu_sites) ; coast wheel and turbines from co_build marks
      slide a b mesh period                           drop tower gondola, mesh local boxes move from a to b
      train p up s cars gap mesh                      coaster; ride_pose(ride, s) gives car rows"""
    p = pack("cu_sites.bin")
    out = []

    def mesh(nm):
        return Mesh(p.f32(nm + ".pos", 3), p.i32(nm + ".idx", 3), p.f32(nm + ".nrm", 3), p.f32(nm + ".lay")[p.i32(nm + ".idx", 3)[:, 0]] if p.has(nm + ".lay") else None, name=nm, blocks=["cu_sites.bin:" + nm]) if p.has(nm + ".pos") else None
    for i, a in enumerate(p.head["anim"]):
        o, R, ty = np.array(a["_xyz"], float), _ry(float(a["_yaw"])), a["type"]
        d = dict(name=a.get("_nm", ""), type=ty, src="cu_sites.bin:an.%d" % i, origin=o, yaw=float(a["_yaw"]), raw={k: v for k, v in a.items() if k not in ("path", "up")})
        place = lambda q: o + R @ np.asarray(q, float)
        if ty in ("spin", "wheel"):
            ax = np.array(a.get("axis", [0, 1, 0]), float)
            ax /= np.linalg.norm(ax)
            m = mesh("an.%d.%s" % (i, "g" if ty == "spin" else "rotor"))
            c = place(a.get("pivot", a.get("hub", [0, 0, 0])))
            v = m.pos.astype(np.float64)
            h = v @ ax
            rad = np.linalg.norm(v - h[:, None] * ax, axis=1).max()
            W = R @ ax
            d.update(pivot=c, axis=W, rpm=float(a.get("rpm", 1)), mesh=m, radius=float(rad), along=(float(h.min()), float(h.max())))
            lo, hi, r = h.min(), h.max(), rad
            if ty == "wheel":
                pods = [mesh("an.%d.pod%d" % (i, j)) for j in range(int(a.get("pods", 0)))] or [mesh("an.%d.pod" % i)]
                pods = [q for q in pods if q is not None]
                pb = np.array([q.bounds() for q in pods])
                d.update(r=float(a["r"]), n=int(a["n"]), pods=pods)
                e = np.abs(pb).max((0, 1))
                r = max(rad, float(a["r"]) + max(e))
                lo, hi = min(lo, -float(np.abs(pb @ ax).max())), max(hi, float(np.abs(pb @ ax).max()))
            ext, e0, e1 = np.sqrt(np.maximum(1 - W ** 2, 0)) * r, c + W * lo, c + W * hi
            d["box"] = np.r_[np.minimum(e0, e1) - ext, np.maximum(e0, e1) + ext]
        elif ty == "slide":
            A, B, m = place(a["a"]), place(a["b"]), mesh("an.%d.g" % i)
            q = m.pos.astype(np.float64) @ R.T
            d.update(a=A, b=B, period=float(a.get("period", 12)), mesh=m)
            d["box"] = np.r_[np.minimum(A, B) + q.min(0), np.maximum(A, B) + q.max(0)]
        elif ty == "train":
            P = o + np.array(a["path"], float) @ R.T
            U = np.array(a["up"], float) @ R.T if len(a.get("up", [])) == len(a["path"]) else np.tile(UP, (len(P), 1))
            U /= np.linalg.norm(U, axis=1, keepdims=True)
            m = mesh("an.%d.g" % i)
            s = np.r_[0, np.cumsum(np.linalg.norm(np.roll(P, -1, 0) - P, axis=1))]
            r = np.linalg.norm(m.pos, axis=1).max()
            d.update(p=P, up=U, s=s, len=float(s[-1]), cars=int(a.get("cars", 4)), gap=float(a.get("gap", 3.4)), mesh=m)
            d["box"] = np.r_[P.min(0) - r, P.max(0) + r]
        out.append(d)
    for k, m in enumerate(pack("coast.bin").head["marks"]):
        c = np.array(m[1:4], float)
        if m[0] == "wheel":      # co_build.gd:815
            out.append(dict(name="coast_wheel", type="wheel", src="co_build.gd:815", pivot=c, axis=np.array([0, 0, 1.]), r=27., n=12, rpm=.07 * 60 / (2 * np.pi), radius=27.,
                            box=np.r_[c - [30.5, 31.5, 4], c + [30.5, 30.5, 4]]))
        else:                    # co_build.gd:848
            q = c + [0, 0, 2.4]
            out.append(dict(name="turbine%d" % k, type="spin", src="co_build.gd:848", pivot=q, axis=np.array([0, 0, 1.]), radius=23.5, box=np.r_[q - [23.5, 23.5, 1.2], q + [23.5, 23.5, 1.2]]))
    return out


def ride_pose(ride, s):
    """rows (M,12) of one coaster car at arc length s (cu_sites.gd train branch): local x side, y up, z forward"""
    P, U, S = ride["p"], ride["up"], ride["s"]
    s = np.mod(np.atleast_1d(np.asarray(s, float)), ride["len"])
    j = np.clip(np.searchsorted(S, s, side="right") - 1, 0, len(P) - 1)
    k = (j + 1) % len(P)
    f = ((s - S[j]) / np.maximum(S[j + 1] - S[j], .001))[:, None]
    fw = P[k] - P[j]
    fw /= np.linalg.norm(fw, axis=1, keepdims=True)
    up = U[j] + (U[k] - U[j]) * f
    side = np.cross(up, fw)
    side /= np.linalg.norm(side, axis=1, keepdims=True)
    return rows(side, np.cross(fw, side), fw, P[j] + (P[k] - P[j]) * f)


@memo
def towers():
    """island towers drawn by cu_towers: dict base top floor style box (n,4) x0 z0 x1 z1 (hb_fair towers table)"""
    t = np.array(pack("hb_fair.bin").head["towers"], float)
    return dict(base=t[:, 0], top=t[:, 1], floor=t[:, 2], style=t[:, 3].astype(int), box=t[:, 8:12])


def tree_canopy():
    """(M,6) x y z crownRadius crownBottom crownTop of every row of layer('trees') (rough volume from the leaf anchors + 0.9 m card reach)"""
    t = layer("trees")
    out = []
    for k, p in enumerate(t.protos):
        s = t.pid == k
        x = t.xf[s].reshape(-1, 3, 4)
        sc = np.linalg.norm(x[:, :, 1], axis=1)
        leaf = p.pos[np.unique(p.idx[p.lay >= 200])] if (p.lay >= 200).any() else p.pos
        r, lo, hi = np.hypot(leaf[:, 0], leaf[:, 2]).max() + .9, leaf[:, 1].min() - .9, leaf[:, 1].max() + .9
        out.append(np.c_[x[:, :, 3], r * sc, x[:, 1, 3] + lo * sc, x[:, 1, 3] + hi * sc])
    return np.concatenate(out)


# =====================================================================================================
# 2. layers
# =====================================================================================================

import owlayers as _L
LAYERS = _L.LAYERS
ORDER = _L.ORDER


@memo
def layer(name):
    """Mesh or Inst of one named layer (LAYERS lists them). Built once, then read from cache/<name>.npz"""
    d = LAYERS[name]
    m = _load(name, d["files"])
    if m is None:
        m = d["build"]()
        m.name = name
        _save(name, d["files"], m)
    m.name = name
    return m


def names(tier=None):
    return [n for n in ORDER if tier is None or LAYERS[n]["tier"] in ([tier] if isinstance(tier, str) else tier)]


def mesh(name, box=None):
    """layer as one Mesh, instances expanded; box=(x0,z0,x1,z1) keeps what touches it. Instanced layers over the whole map can be large: pass a box"""
    m = layer(name)
    return m.expand(box) if isinstance(m, Inst) else m.clip(box)


def scene(box, tiers=("near",), skip=()):
    """every layer of the given tiers inside a box: dict name -> Mesh (empty layers left out). The near tier is what stands together in one frame
    next to the player, so coplanar pairs inside it are real; never mix it with tier 'far'"""
    out = {}
    for n in names(tiers):
        if n in skip:
            continue
        m = mesh(n, box)
        if len(m):
            out[n] = m
    return out


def seg_dist(px, pz, line, cell=32.):
    """distance from points to a polyline (K,2|3) and the arc length of the foot: (d, s). x,z are taken from columns 0 and -1"""
    L = np.asarray(line, float)[:, [0, -1]]
    a, b = L[:-1], L[1:]
    ab, l = b - a, np.linalg.norm(b - a, axis=1)
    s0 = np.r_[0, np.cumsum(l)][:-1]
    px, pz = np.atleast_1d(np.asarray(px, float)), np.atleast_1d(np.asarray(pz, float))
    D, S = np.full(len(px), np.inf), np.zeros(len(px))
    for q in range(0, len(px), 4096):
        p = np.stack([px[q:q + 4096], pz[q:q + 4096]], 1)[:, None]
        t = np.clip(((p - a) * ab).sum(2) / np.maximum(l * l, 1e-12), 0, 1)
        d = np.linalg.norm(a + ab * t[:, :, None] - p, axis=2)
        k = d.argmin(1)
        D[q:q + 4096], S[q:q + 4096] = d[np.arange(len(k)), k], s0[k] + t[np.arange(len(k)), k] * l[k]
    return D, S


def write_obj(path, meshes):
    """debug export; meshes = Mesh or dict name -> Mesh"""
    base = 1
    with open(path, "w", encoding="utf-8") as f:
        for n, m in (meshes.items() if isinstance(meshes, dict) else [("mesh", meshes)]):
            f.write("o %s\n" % n)
            np.savetxt(f, m.pos, "v %.4f %.4f %.4f")
            np.savetxt(f, m.idx + base, "f %d %d %d")
            base += len(m.pos)
