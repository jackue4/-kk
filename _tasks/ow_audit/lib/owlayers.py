"""Layer builders for owlib (imported by owlib.py, use ow.layer / ow.LAYERS)."""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../.."))      # 默认查自己所在的工程
import gzip, re, struct
import numpy as np
from owio import DATA, SRC, pack, room
from owgeo import Mesh, Inst, join, xform, rows, yaw_rows

LAYERS = {}
ORDER = []


def layer(name, tier, files, src, note="", near=0., far=0., lod_of=""):
    """register a builder. tier: near = drawn close to the player on PC; far = LOD duplicate of lod_of, only beyond `near` m;
    mobile = phone/web tier only; cond = drawn only under the condition in note; off = in the data but hidden, removed or replaced"""
    def deco(fn):
        LAYERS[name] = dict(name=name, tier=tier, files=files, src=src, note=note, near=near, far=far, lod_of=lod_of, build=fn)
        ORDER.append(name)
        return fn
    return deco


def _part(f, nm, key=None, idx=None, xf=None, bid="", name=""):
    """one container block group -> Mesh. key = suffix of the material pair (mix / uv2 / lay)"""
    p = pack(f)
    pos = p.f32(nm + ".pos", 3)
    nrm = p.f32(nm + ".nrm", 3) if p.has(nm + ".nrm") else None
    ix = (p.i32(nm + ".idx") if idx is None else np.asarray(idx)).reshape(-1, 3)
    lay = aux = None
    for k in ([key] if key else ["mix", "uv2", "lay"]):
        if p.has(nm + "." + k):
            a = p.f32(nm + "." + k)
            a = a.reshape(len(pos), -1)
            lay = a[ix[:, 0], 0]
            aux = a[ix[:, 0], 1] if a.shape[1] > 1 else None
            break
    if xf is not None:
        pos = xform(xf, pos)
        nrm = xform(np.r_[xf[:3], 0, xf[4:7], 0, xf[8:11], 0], nrm) if nrm is not None else None
    return Mesh(pos, ix, nrm, lay, aux, None, [name or (f + ":" + nm)], name or nm)


def _tiled(f, nm, trows, local=True, name="", edit=None):
    """merged block split by rows [tx, tz, v0, nv, i0, ni] whose indices are local to the row"""
    p = pack(f)
    pos = p.f32(nm + ".pos", 3).copy()
    nrm = p.f32(nm + ".nrm", 3) if p.has(nm + ".nrm") else None
    ix = p.i32(nm + ".idx").copy()
    blk = np.zeros(len(ix) // 3, np.int32)
    names = []
    for k, r in enumerate(trows):
        v0, nv, i0, ni = [int(v) for v in r[2:6]]
        if local:
            ix[i0:i0 + ni] += v0
        blk[i0 // 3:(i0 + ni) // 3] = k
        names.append("%s:%s[%d,%d]" % (f, nm, int(r[0]), int(r[1])))
    if edit:
        edit(pos)
    ix = ix.reshape(-1, 3)
    lay = p.f32(nm + ".lay").reshape(len(pos), -1)[ix[:, 0]] if p.has(nm + ".lay") else np.zeros((len(ix), 1), np.float32)
    return Mesh(pos, ix, nrm, lay[:, 0], lay[:, 1] if lay.shape[1] > 1 else None, blk, names, name or nm)


# =====================================================================================================
# core city buildings
# =====================================================================================================

def _tiles_raw():
    b = gzip.decompress(open(DATA + "mesh.bin.gz", "rb").read())
    assert b[:4] == b"CTY1"
    n, at, out = struct.unpack_from("<I", b, 4)[0], 8, []
    for _ in range(n):
        tx, tz, size, core, np_, nv = struct.unpack_from("<iiIIII", b, at)
        at += 24
        pieces = np.frombuffer(b, "<i4", np_ * 4, at).reshape(-1, 4)
        at += np_ * 16
        pos = np.frombuffer(b, "<f4", nv * 3, at).reshape(-1, 3)
        at += nv * 12
        nrm = np.frombuffer(b, "<f4", nv * 3, at).reshape(-1, 3)
        at += nv * 12
        uv2 = np.frombuffer(b, "<f4", nv * 2, at).reshape(-1, 2)
        at += nv * 8
        out.append((tx, tz, size, core, pieces, pos, nrm, uv2))
    assert at == len(b), (at, len(b))
    return out


def _bld(kept):
    import owlib as ow
    cuts = {int(c[0]): np.asarray(c[1]).reshape(-1, 2) for c in room("room_city.bin").head["tiles"]}
    kill = np.zeros(4096, bool)
    kill[np.asarray(pack("hero.bin").head["kill_bids"], int)] = True
    kill[np.asarray(pack("machi.bin").head["kill"], int)] = True
    out = []
    for i, (tx, tz, size, core, pieces, pos, nrm, uv2) in enumerate(_tiles_raw()):
        m = np.ones(len(pos), bool)
        if i in cuts:
            m[:] = False
            for a, b in cuts[i]:
                m[a:b] = True
        t = m.reshape(-1, 3).all(1)
        if not kept:
            t = ~t
        if not t.any():
            continue
        ix = np.arange(len(pos)).reshape(-1, 3)[t]
        out.append(Mesh(pos, ix, nrm, uv2[ix[:, 0], 1], uv2[ix[:, 0], 0], None, ["mesh.bin.gz:tile%d[%d,%d]%s" % (i, tx, tz, " core" if core else "")]).pick(slice(None)))
    return join(out, "city_bld" if kept else "city_bld_cut")


@layer("city_bld", "near", ["mesh.bin.gz", "room_city.bin", "hero.bin", "machi.bin"], "city_world_scene.gd tiles after ce/machi/hero cuts",
       "building walls and roofs. aux = building id. Non-hero towers; core tiles are the DK destructible ones (same surfaces while intact)")
def _():
    return _bld(True)


@layer("city_bld_cut", "off", ["mesh.bin.gz", "room_city.bin", "hero.bin", "machi.bin"], "same tiles", "triangles removed at runtime (hero blocks, ce districts, machi kills)")
def _():
    return _bld(False)


# =====================================================================================================
# core ground
# =====================================================================================================

_G = {}


def _ground_tiles():
    if _G:
        return _G
    b = open(DATA + "ground_mesh.bin", "rb").read()
    assert b[:4] == b"CTG1"
    n, at = struct.unpack_from("<I", b, 4)[0], 8

    def blk(at):
        s = struct.unpack_from("<I", b, at)[0]
        return gzip.decompress(b[at + 4:at + 4 + s]), at + 4 + s
    ids = {}
    for side in (64, 16):
        raw, at = blk(at)
        ids[side] = np.frombuffer(raw, "<i4")
    count = 0
    for x in range(-960, 960, 128):
        for z in range(-960, 960, 128):
            near = abs(x + 64) < 640 and abs(z + 64) < 640
            for step in ((2, 8) if near else (8,)):
                raw, at = blk(at)
                side = 128 // step
                nv = (side + 1) ** 2 + 8 * side
                a = np.frombuffer(raw, "<f4").reshape(2, nv, 3)
                pos = a[0].astype(np.float32) + np.array([x + 64, 0, z + 64], np.float32)
                _G["G%d_%d_%d" % (x, z, step)] = (x, z, step, near, pos, a[1], ids[side], (side + 1) ** 2)
                count += 1
    assert count == n and at == len(b), (count, n, at, len(b))
    return _G


def _ground(fine):
    import owlib as ow
    mc = pack("machi.bin")
    rx, rz, rw, rh = [int(v) for v in mc.head["rect"]]
    node = mc.arr("node", np.uint8).reshape(rh + 1, rw + 1)
    gr = pack("hb_grade.bin")
    sites = ow.CE_SITES
    out = []
    for key, (x, z, step, near, pos, nrm, ids, nv0) in _ground_tiles().items():
        if fine != (step == 2 or not near):
            continue
        ix = ids
        if gr.has(key):
            r = gr.i32(key)
            if len(r) and len(r) % 3 == 0:
                ix = r
        ix = ix.reshape(-1, 3)
        pos = pos.copy()
        for sx, sz, sw, sh in sites.values():
            m = (pos[:, 0] >= sx - .1) & (pos[:, 0] < sx + sw + .1) & (pos[:, 2] >= sz - .1) & (pos[:, 2] < sz + sh + .1)
            if m.any():
                ix = ix[~m[ix].all(1)]
        i, j = np.floor(pos[:, 0] + .5).astype(int) - rx, np.floor(pos[:, 2] + .5).astype(int) - rz
        ok = (i >= 0) & (j >= 0) & (i <= rw) & (j <= rh)
        ins = np.zeros(len(pos), bool)
        ins[ok] = node[j[ok], i[ok]] != 0
        if ins.any():
            ix = ix[~ins[ix].all(1)]
            pos[ins, 1] -= 1.2 if step == 8 else .085
        if not len(ix):
            continue
        skirt = (ix >= nv0).any(1).astype(np.float32)
        out.append(Mesh(pos, ix, nrm, skirt, None, None, ["ground_mesh.bin:" + key]))
    return join(out, "ground_core" if fine else "ground_core_far")


@layer("ground_core", "near", ["ground_mesh.bin", "hb_grade.bin", "machi.bin"], "city_world_scene.gd:803 tiles, hb_grade indices, ce_build/mc_build _cut_ground",
       "2 m grid tiles (|x|,|z| < 704 m) and the 8 m tiles that have no fine version. lay = 1 for the 1.5 m skirt triangles hanging under tile edges")
def _():
    return _ground(True)


@layer("ground_core_far", "far", ["ground_mesh.bin", "hb_grade.bin", "machi.bin"], "same", "8 m version of the 2 m tiles", near=230, lod_of="ground_core")
def _():
    return _ground(False)


# =====================================================================================================
# elevated rail / road deck
# =====================================================================================================

@layer("girder", "near", ["hb_girder.bin"], "trestle.gd attach(); replaces the plain Elevated mesh of city_world_scene.gd:1044",
       "steel/glass viaducts and footbridges over the kept PLATEAU elevated segments. solids are still solid_boxes('elev')")
def _():
    return join([_part("hb_girder.bin", k) for k in ("cross", "east", "park", "west", "gates") if pack("hb_girder.bin").has(k + ".pos")], "girder")


# =====================================================================================================
# hero buildings
# =====================================================================================================

def _hero(lod):
    h = pack("hero.bin")
    walk = {c["k"]: c for c in pack("walk.bin").head["cells"]}
    cov = pack("hb_kerb.bin").head["covers"]
    out = []
    for c in h.head["cells"]:
        nm, f = str(c[lod]), "hero_d.bin" if lod == "d" else "hero.bin"
        m = _part(f, nm)
        m.lay, m.aux = m.aux, m.lay
        k = cov.get(c["k"] + ("d" if lod == "d" else "l"))
        if k and int(k[0]) == len(m.pos):
            m.pos = m.pos.copy()
            for first, n, fx, fz, dx, dy, dz in k[1]:
                first, n = int(first), int(n)
                a, b = m.pos[first], m.pos[first + n - 1]
                if max(np.hypot(a[0] - fx, a[2] - fz), np.hypot(b[0] - fx, b[2] - fz)) <= .39:
                    m.pos[first:first + n] += np.array([dx, dy, dz], np.float32)
        out.append(m)
        if c["k"] in walk:
            w = _part("walk.bin", str(walk[c["k"]][lod]))
            w.lay, w.aux = w.aux, w.lay
            out.append(w)
    return join(out, "hero" if lod == "d" else "hero_far")


@layer("hero", "near", ["hero.bin", "hero_d.bin", "walk.bin", "hb_kerb.bin"], "hr_build.gd:97 cells, 'd' meshes + walk.bin market cells + kerb covers",
       "158 hand made blocks round the crossing. aux = building id, lay = material layer", far=420)
def _():
    return _hero("d")


@layer("hero_far", "far", ["hero.bin", "walk.bin", "hb_kerb.bin"], "hr_build.gd 'lo' meshes", "phone/web tier draws these at every distance", near=420, lod_of="hero")
def _():
    return _hero("lo")


# =====================================================================================================
# machi (Sakuragaoka)
# =====================================================================================================

@layer("machi_st", "near", ["machi.bin"], "mc_build.gd:_statics block st", "streets, paving, walls, kerbs of the hill quarter")
def _():
    return _tiled("machi.bin", "st", pack("machi.bin").head["st"], name="machi_st")


PARKING = {"delivery_van": ("c_van", 1.56, 3.60), "sedan_old": ("c_sedan@", 1.70, 4.30), "sedan_blue": ("c_sedan@", 1.70, 4.30), "kei_car_a": ("c_kei", 1.50, 3.36),
           "kei_car_b": ("c_kei", 1.50, 3.36), "kei_car_c": ("c_kei", 1.50, 3.36), "taxi": ("c_taxi", 1.72, 4.60)}


def _machi_groups(want):
    p = pack("machi.bin")
    buf = p.f32("inst", 16).copy()
    ret = pack("hb_retail.bin")
    for r in ret.f32("mc.pads", 15):
        b = int(r[0])
        if 0 <= b < len(buf) and abs(buf[b, 3] - r[1]) <= .001 and abs(buf[b, 11] - r[2]) <= .001:
            buf[b, :12] = r[3:]
    protos, slot, pid, xf, tag = [], {}, [], [], []

    def add(key, make, x, t):
        if key not in slot:
            slot[key] = len(protos)
            m = make()
            m.name = key
            protos.append(m)
        pid.append(np.full(len(x), slot[key]))
        xf.append(x)
        tag.append(t)
    for g in p.head["groups"]:
        nm, s, n, v0, v1, shadow, cls, cell = g[0], int(g[1]), int(g[2]), float(g[3]), float(g[4]), g[5], str(g[6]), g[7]
        model = nm[:-4] if nm.endswith(".far") else nm
        x, t = buf[s:s + n, :12], np.arange(s, s + n)
        if model in PARKING:
            if not want(0., cls) or (not nm.endswith(".far") and model + ".far" in p.head["protos"]):
                continue
            car, w, l = PARKING[model]
            c = car_proto(car)
            size = np.ptp(c.bounds(), axis=0)
            sc = np.array([w / (size[0] - .31), 1, l / size[2], 1])
            add("park:" + model, lambda: Mesh(c.pos, c.idx, c.nrm, c.lay, c.aux, None, ["urban_drive.bin:p." + car]), (x.reshape(-1, 3, 4) * sc).reshape(-1, 12), t)
            continue
        if not want(v0, cls):
            continue
        if cls == "prop" and model in ("motorcycle", "scooter_red", "bicycle_a", "bicycle_b"):
            add("hb_retail:p.mc_" + model, lambda: _part("hb_retail.bin", "p.mc_" + model), x, t)
            continue
        for sfx in p.head["protos"][nm]:
            k = nm + str(sfx[0])
            add(k, lambda: _part("machi.bin", "p." + k), x, t)
    if not pid:
        return Inst([], [], np.zeros((0, 12)))
    return Inst(protos, np.concatenate(pid), np.concatenate(xf), np.concatenate(tag))


@layer("machi_inst", "near", ["machi.bin", "hb_retail.bin", "urban_drive.bin"], "mc_build.gd:_groups, groups whose near bound is 0",
       "shop houses (b.*.main walls, .det small parts), via (rail/road viaduct), trees, props, parked cars. prototype name = model + '~' for leaf parts. tag = row of block inst")
def _():
    return _machi_groups(lambda v0, cls: v0 <= 0)


@layer("machi_inst_far", "far", ["machi.bin", "hb_retail.bin", "urban_drive.bin"], "mc_build.gd:_groups, groups that start further out",
       "mainfar, viafar, tree1..3 and *.far props", near=60, lod_of="machi_inst")
def _():
    return _machi_groups(lambda v0, cls: v0 > 0)


@layer("haru", "near", ["haru_dress.bin"], "haru/spring.gd:81 parts hi0..2", "blossom street dressing", far=126)
def _():
    return join([_part("haru_dress.bin", "hi%d" % i) for i in range(3)], "haru")


# =====================================================================================================
# ce districts (shrine, Takeshita, Dogenzaka, 3 pockets)
# =====================================================================================================

def room_surface(nm):
    """decode one Godot surface of room_mesh.bin (format 34359742527: pos, oct normal+tangent, colour, uv, uv2, index)"""
    r = room("room_mesh.bin")
    s, b = r.head["mesh"][nm], r.raw(nm)
    nv = s["vertex_count"]
    fmt = s["format"]
    pos = np.frombuffer(b, "<f4", nv * 3).reshape(-1, 3)
    o = np.frombuffer(b, "<u2", nv * (s["vertex_data"] // nv - 12) // 2, nv * 12).reshape(nv, -1)[:, :2] / 65535. * 2 - 1
    n = np.stack([o[:, 0], o[:, 1], 1 - np.abs(o).sum(1)], 1)
    t = np.clip(-n[:, 2], 0, 1)[:, None]
    n[:, :2] += np.where(n[:, :2] >= 0, -t, t)
    n /= np.linalg.norm(n, axis=1, keepdims=True)
    at = s["vertex_data"]
    lay = aux = None
    if fmt & 32:      # uv2
        w = s["attribute_data"] // nv
        a = np.frombuffer(b, np.uint8, nv * w, at).reshape(nv, w)[:, -8:].copy().view("<f4")
        lay, aux = a[:, 0], a[:, 1]
    at += s.get("attribute_data", 0)
    if "index_data" in s:
        ix = np.frombuffer(b, "<u2" if s["index_data"] == s["index_count"] * 2 else "<u4", s["index_count"], at).astype(np.int32)
    else:
        ix = np.arange(nv, dtype=np.int32)
    ix = ix.reshape(-1, 3)[:, ::-1] if False else ix.reshape(-1, 3)
    return Mesh(pos, ix, n, None if lay is None else lay[ix[:, 0]], None if aux is None else aux[ix[:, 0]], None, ["room_mesh.bin:" + nm], nm)


@layer("ce_room", "near", ["room_mesh.bin"], "ce_shrine/ce_take/ce_dogen/ce_pocket.gd, baked phone-tier surfaces (city_baked.gd:mesh)",
       "Shrine, Takeshita, Dogenzaka and pockets. The PC tier builds the same lots from the same seeds with more small parts (bay=true): positions of walls, ground, roofs match, PC-only trims are missing. TokyoTower/SkyBeacon left out")
def _():
    return join([room_surface(k) for k in room("room_mesh.bin").head["mesh"] if k not in ("TokyoTower", "SkyBeacon")], "ce_room")


# =====================================================================================================
# coast
# =====================================================================================================

COAST = "coast.bin"
HB_FILE = "hb_city.bin"


def _sign(pos):
    m = (np.abs(pos[:, 2] - 1081.68) < .112) & (np.abs(pos[:, 0] - 33.14) < 1.427) & (pos[:, 1] > 7.9) & (pos[:, 1] < 10.437)
    assert m.sum() == 48, m.sum()
    pos[m, 0] -= 1.6


def _coast_tiles(nm, out, edit=None):
    return _tiled(COAST, nm, pack(COAST).head["tiles"][nm], name=out, edit=edit)


@layer("coast_land", "near", [COAST], "co_build.gd:255 land0", "terrain mesh outside +-960 m, sea bed included", far=560)
def _():
    return _coast_tiles("land0", "coast_land")


@layer("coast_land_far", "far", [COAST], "co_build.gd:255 land1", "coarse terrain", near=560, lod_of="coast_land")
def _():
    return _coast_tiles("land1", "coast_land_far")


@layer("coast_road", "near", [COAST], "co_build.gd:404 road", "ribbon road surface of the coast and hill roads (lines are drawn in the shader)")
def _():
    return _coast_tiles("road", "coast_road")


@layer("coast_st", "near", [COAST], "co_build.gd:404 st", "bridges, walls, kerbs, track bed, stations. Hamacho sign moved -1.6 m in x as at runtime")
def _():
    return _coast_tiles("st", "coast_st", _sign)


@layer("coast_det", "near", [COAST], "co_build.gd:404 det", "small static details", far=480)
def _():
    return _coast_tiles("det", "coast_det")


@layer("coast_far", "off", [COAST], "co_build.gd:397 use_east_causeway hides it", "old white bridge, replaced by hb_caps Pearl")
def _():
    return _coast_tiles("far", "coast_far")


@layer("coast_vista", "mobile", [COAST], "co_build.gd:324", "phone-tier horizon meshes")
def _():
    return _part(COAST, "vista")


def _coast_inst(which):
    p, t = pack(COAST), pack("hb_tide.bin")
    ham = pack("hb_hama.bin").head["models"]
    protos, pid, xf, tag = [], [], [], []
    for nm in p.head["inst"]:
        if (nm in ham) != (which == "off"):
            continue
        b = p.f32("i." + nm, 16)[:, :12].copy()
        if which == "near" and nm in t.head["shore"]:
            e = t.head["shore"][nm]
            m = _part("hb_tide.bin", "shore." + nm, idx=t.i32("shore." + nm + ".idx")[int(e[0]) + int(e[1]):])
            if nm == "parasol":
                g = t.f32("shore.grade", 7)
                assert len(g) == len(b) and np.abs(g[:, 0] - b[:, 3]).max() < .01
                b[:, 7] += g[:, 2]
        elif which == "near" and nm in t.head["blossom"]:
            e = t.head["blossom"][nm]
            m = _part("hb_tide.bin", nm, idx=t.i32(nm + ".idx")[int(e[0]) + int(e[1]):])
        elif which == "near" and nm in ("car1", "car2", "car3"):      # cl_life.gd:289
            m = car_proto({"car1": "c_gt", "car2": "c_sedan@", "car3": "r_cat"}[nm])
        else:
            m = _part(COAST, "p." + nm)
        m.name = nm
        pid.append(np.full(len(b), len(protos)))
        protos.append(m)
        xf.append(b)
        tag.append(np.arange(len(b)))
    return Inst(protos, np.concatenate(pid), np.concatenate(xf), np.concatenate(tag))


@layer("coast_inst", "near", [COAST, "hb_tide.bin", "hb_hama.bin", "urban_drive.bin"], "co_build.gd:447 _instances",
       "guard posts, lamps, signals, signs, benches, palms, cherry, tree clumps, poles... leaf cards collapse to a point here (shader expands them). tag = row of block i.<name>")
def _():
    return _coast_inst("near")


@layer("coast_inst_off", "off", [COAST, "hb_hama.bin"], "co_build.gd:457", "home0..5, shop0..3 prototypes, not drawn; hb_hama draws these houses. Their solids stay")
def _():
    return _coast_inst("off")


@layer("roof_items", "near", [COAST, "room_city.bin", "machi.bin", "hb_plaza.bin", "hb_center.bin", HB_FILE], "co_build.gd:553 _roofs, :566 _roof_spots",
       "AC units, tanks, solar panels, roof gardens, stair heads scattered on non-core roofs (PC list; the phone list is a subset). tag = building id", far=1000)
def _():
    import owlib as ow
    k, x, z, y, t = ow.roof_spots()
    c, s, o = np.cos(t), np.sin(t), np.zeros(len(t))
    use = sorted(set(k.tolist()))
    protos = []
    for u in use:
        m = _part(COAST, "p." + ow.ROOF_KINDS[u])
        m.name = ow.ROOF_KINDS[u]
        protos.append(m)
    xf = np.stack([c, o, s, x, o, o + 1, o, y, -s, o, c, z], 1)
    return Inst(protos, [use.index(v) for v in k], xf, ow.bid_at(x, z))


@layer("coast_rail_sky", "near", ["hb_tide.bin"], "co_train.gd:501 tide.upper", "overhead sky rail beam of the coast train")
def _():
    t = pack("hb_tide.bin")
    return Mesh(t.f32("sky.span", 3), t.i32("sky.pc", 3), name="coast_rail_sky", blocks=["hb_tide.bin:sky.span"])


@layer("tide_clock", "near", ["hb_tide.bin"], "tide_line.gd HamachoClock", "Hamacho clock tower promenade")
def _():
    return _part("hb_tide.bin", "promenade")


@layer("hama", "near", ["hb_hama.bin"], "hamacho.gd:setup pieces a0..a56", "487 houses and 138 shops of Hamacho")
def _():
    return join([_part("hb_hama.bin", r[0]) for r in pack("hb_hama.bin").head["pieces"]], "hama")


def _sep(f, nm, e):
    return _part(f, nm, idx=pack(f).i32(nm + ".idx")[int(e[0]) + int(e[1]):])


@layer("hama_strand", "near", ["hb_hama.bin"], "hamacho.gd:_strand", "shelters, shrine isle (shio*), flower slopes, kites and picnic")
def _():
    h = pack("hb_hama.bin").head
    d = dict(h["strand"]["sail"])
    d.update(h["shiomi"]["groups"])
    d.update({"ruri": h["meadow"]["ruri"]["display"], "ayame": h["meadow"]["ayame"]["display"], "sky_wind": h["headland"]["wind"], "sky_picnic": h["headland"]["picnic"]})
    return join([_sep("hb_hama.bin", k, v) for k, v in d.items()], "hama_strand")


@layer("hama_plants", "near", ["hb_hama.bin"], "hamacho.gd:_strand", "pine and flower instances", far=900)
def _():
    p, h = pack("hb_hama.bin"), pack("hb_hama.bin").head
    sets = [("pine", h["strand"]["pine"][0], h["strand"]["pine"][1] + h["headland"]["pine"]),
            ("flower", h["strand"]["flower"][0], h["strand"]["flower"][1] + h["headland"]["flower"] + h["shiomi"]["flower"]),
            ("nemophila", *h["meadow"]["ruri"]["flowers"][:2]), ("iris", *h["meadow"]["ayame"]["flowers"][:2])]
    protos, pid, xf = [], [], []
    for k, (nm, e, keys) in enumerate(sets):
        m = _sep("hb_hama.bin", nm, e)
        m.name = nm
        protos.append(m)
        b = np.concatenate([p.f32(q, 16) for q in keys])[:, :12]
        xf.append(b)
        pid.append(np.full(len(b), k))
    return Inst(protos, np.concatenate(pid), np.concatenate(xf))


# =====================================================================================================
# cu_sites (east island, bridge, new sites) + fair
# =====================================================================================================

CU, FAIR = "cu_sites.bin", "hb_fair.bin"


def _cu(tables, name, fair=True):
    p, f = pack(CU), pack(FAIR)
    flt = f.head["filters"] if fair else {}
    out = []
    for tb in tables:
        for i, r in enumerate(p.head[tb]):
            k = "%s@%d" % (tb, i)
            ix = None
            if k in flt:
                if int(flt[k][2]) == 0:
                    continue
                ix = f.i32("keep." + k)
            m = _part(CU, k, idx=ix)
            m.blocks = ["%s:%s[%d,%d]" % (CU, k, int(r[0]), int(r[1]))]
            out.append(m)
    return join(out, name)


@layer("cu_st", "near", [CU, FAIR], "cu_sites.gd tables st, lf", "statics and leaves of the new sites, with the hb_fair replacement indices", far=1600)
def _():
    return _cu(["st", "lf"], "cu_st")


@layer("cu_dt", "near", [CU, FAIR], "cu_sites.gd tables dt, lfd", "details", far=300)
def _():
    return _cu(["dt", "lfd"], "cu_dt")


@layer("cu_lo", "far", [CU], "cu_sites.gd table lo", "far version of cu_st", near=1600, lod_of="cu_st")
def _():
    return _cu(["lo"], "cu_lo", False)


@layer("cu_fr", "far", [CU], "cu_sites.gd table fr", "far version of the viaduct details, 280-1600 m", near=280, lod_of="cu_dt")
def _():
    return _cu(["fr"], "cu_fr", False)


@layer("cu_towers", "near", [CU, FAIR], "cu_sites.gd:180 _towers", "island towers. aux = row of ow.towers() (hb_fair towers table)")
def _():
    p = pack(CU)
    pos, ix = p.f32("tw.pos", 3), p.i32("tw.idx", 3)
    return Mesh(pos, ix, p.f32("tw.nrm", 3), None, ix[:, 0] // 20, None, [CU + ":tw"], "cu_towers")


@layer("fair", "near", [FAIR], "cu_sites.gd:103 attach_fair layers", "stalls, arcade, garlands, roof tops and trims added on the island. ft/trim show <175/95 m", far=664)
def _():
    h = pack(FAIR).head["layers"]
    out = []
    for k in h:
        for r in h[k]:
            m = _part(FAIR, r[2])
            m.blocks = ["%s:%s" % (FAIR, r[2])]
            out.append(m)
    return join(out, "fair")


# =====================================================================================================
# harbor (Seiwan)
# =====================================================================================================

HB = "hb_city.bin"


def _hb(tiers, name):
    return join([_part(HB, str(g[0]), name="%s:%s(%s)" % (HB, g[0], g[1])) for g in pack(HB).head["groups"] if g[1] in tiers], name)


for _t, _far, _n in (("land", 0, "terrain and road base"), ("paint", 215, "road paint sheets lifted over land"), ("base", 0, "building shells, kerbs, bridges"),
                     ("mid", 310, "facade and street parts"), ("fine", 128, "PC only close parts")):
    layer("harbor_" + _t, "near", [HB], "harbor.gd:setup groups tier " + _t, _n, far=_far)(lambda t=_t: _hb([t], "harbor_" + t))


@layer("harbor_far", "far", [HB], "harbor.gd / skyline.gd tier far", "whole district silhouette, only shown when the player is > 1060 m (665 m phone) away", near=1060, lod_of="harbor_base")
def _():
    return _hb(["far"], "harbor_far")


def tree_proto(k="crown"):
    m = _part("hb_boulevard.bin", k)
    m.name = "tree:" + k
    return m


@layer("harbor_props", "near", [HB], "harbor.gd:_add_kind", "lamps, rails, benches, cabinets... tag = row of <block>.xf", far=430)
def _():
    p = pack(HB)
    protos, pid, xf, tag = [], [], [], []
    for r in p.head["props"]:
        if r[1] == "tree":
            continue
        m = _part(HB, r[0])
        m.name = str(r[1])
        b = p.f32(r[0] + ".xf", 12)
        pid.append(np.full(len(b), len(protos)))
        protos.append(m)
        xf.append(b)
        tag.append(np.arange(len(b)))
    return Inst(protos, np.concatenate(pid), np.concatenate(xf), np.concatenate(tag))


@layer("platform", "near", ["hb_platform.bin"], "harbor.gd:_platforms", "harbor line platform fittings and excursion kiosks", far=283)
def _():
    h = pack("hb_platform.bin").head
    out = []
    for s in h["platforms"] + h["excursions"]:
        a = np.array([s[4], 0, s[5]], float)
        a /= np.linalg.norm(a)
        w = np.cross(a, [0, 1, 0])
        out.append(_part("hb_platform.bin", s[0], xf=rows(a[None], np.array([[0, 1., 0]]), w[None], np.array([[s[1], s[2], s[3]]], float))[0]))
    return join(out, "platform")


@layer("caps", "near", ["hb_caps.bin"], "harbor.gd:_headlands", "outer headlands, east causeway (Pearl), ferry. Drawn through a vertex shader that pulls far geometry in: world positions are nominal")
def _():
    return join([_part("hb_caps.bin", k) for k in pack("hb_caps.bin").head["headlands"]], "caps")


# ---------- old town fittings ----------

def _town(f, tiers, name):
    out = []
    for g in pack(f).head["groups"]:
        if g[1] in tiers:
            m = _part(f, str(g[0]), name="%s:%s(%s)" % (f, g[0], g[1]))
            b = np.floor(np.abs(m.lay) / 128.)
            m.aux, m.lay = b.astype(np.float32), np.sign(m.lay) * (np.abs(m.lay) - b * 128)
            out.append(m)
    return join(out, name)


def _tiers(f):
    return sorted({g[1] for g in pack(f).head["groups"]})


@layer("center", "near", ["hb_center.bin"], "harbor.gd:_town hb_center (terminal, frontages)", "station building over the rails and shop fronts/roof signs fitted to city buildings. aux = building id (0 = none)", far=310)
def _():
    return _town("hb_center.bin", [t for t in _tiers("hb_center.bin") if t not in ("crown", "deck")], "center")


@layer("center_deck", "cond", ["hb_center.bin"], "harbor.gd:_town tier deck", "roof plant of the city buildings, visible only while the camera is above y = 39. aux = building id")
def _():
    return _town("hb_center.bin", ["deck"], "center_deck")


@layer("center_crown", "mobile", ["hb_center.bin"], "harbor.gd:_town tier crown", "phone version of the roof plant", lod_of="center_deck")
def _():
    return _town("hb_center.bin", ["crown"], "center_crown")


@layer("plaza", "near", ["hb_plaza.bin"], "harbor.gd:_town hb_plaza", "pocket parks (p#), Sky deck walkway (sky_*), its planting (_buds)", far=358)
def _():
    return _town("hb_plaza.bin", _tiers("hb_plaza.bin"), "plaza")


@layer("festival", "near", ["hb_festival.bin"], "harbor.gd:_town hb_festival", "shrine fair and court dressing", far=310)
def _():
    return _town("hb_festival.bin", _tiers("hb_festival.bin"), "festival")


@layer("summit", "near", ["hb_summit.bin"], "harbor.gd:_town hb_summit", "Takeshita / live street roofs", far=486)
def _():
    return _town("hb_summit.bin", _tiers("hb_summit.bin"), "summit")


# =====================================================================================================
# trees placed from tables
# =====================================================================================================

def _trees(far):
    import owlib as ow
    src, X = [], []

    def add(nm, r, yaw, s):
        r = np.asarray(r, float)
        X.append(yaw_rows(r[:, 0], r[:, 1], r[:, 2], yaw, s, s, s))
        src.append(nm)
    t = ow.props("trees")
    add("city", np.c_[t[:, 0], ow.ground(t[:, 0], t[:, 2]), t[:, 2]], ow.prop_rng()["tree_yaw"], t[:, 3])
    for nm, f, key in (("fair_wood", FAIR, "wood"), ("fair_garden", FAIR, "garden"), ("center_garden", "hb_center.bin", "garden"), ("plaza_garden", "hb_plaza.bin", "garden"), ("plaza_park", "hb_plaza.bin", "park_trees")):
        a = np.array([r[:5] for r in pack(f).head[key]], float)
        add(nm, a, a[:, 4], a[:, 3])
    b = pack(HB).f32("ptree.xf", 12).astype(np.float64)
    X.append(b)
    src.append("harbor")
    m = tree_proto("distant" if far else "crown")
    protos = [Mesh(m.pos, m.idx, m.nrm, m.lay, m.aux, None, ["hb_boulevard.bin:%s for %s" % (m.name, s)], s) for s in src]
    return Inst(protos, np.concatenate([np.full(len(x), k) for k, x in enumerate(X)]), np.concatenate(X), np.concatenate([np.arange(len(x)) for x in X]))


@layer("trees", "near", ["hb_boulevard.bin", "meta.json", "room_city.bin", FAIR, "hb_center.bin", "hb_plaza.bin", HB], "boulevard.gd:_trees, harbor.gd _quay_trees/_station_trees/_add_kind",
       "all broadleaf street trees with the crown mesh; prototype name = placement source. Leaf cards collapse to points (shader expands to 1.0-2.5 m), so use tree_canopy() for the volume")
def _():
    return _trees(False)


# =====================================================================================================
# city props from meta.json
# =====================================================================================================

_BOX = np.array([[0, 1, 2], [0, 2, 3], [4, 6, 5], [4, 7, 6], [0, 5, 1], [0, 4, 5], [1, 5, 6], [1, 6, 2], [2, 6, 7], [2, 7, 3], [3, 7, 4], [3, 4, 0]])


def box_mesh(size, at, basis=None, lay=0.):
    s = np.asarray(size, float) * .5
    c = np.array([[-1, -1, -1], [1, -1, -1], [1, -1, 1], [-1, -1, 1], [-1, 1, -1], [1, 1, -1], [1, 1, 1], [-1, 1, 1]], float) * s
    if basis is not None:
        c = c @ np.asarray(basis).T
    return Mesh(c + np.asarray(at, float), _BOX, lay=np.full(12, lay))


def cyl_mesh(r, h, at, n=8, basis=None, lay=0.):
    a = np.arange(n) * 2 * np.pi / n
    c = np.stack([np.sin(a) * r, np.zeros(n), np.cos(a) * r], 1)
    p = np.concatenate([c - [0, h / 2, 0], c + [0, h / 2, 0], [[0, -h / 2, 0], [0, h / 2, 0]]])
    if basis is not None:
        p = p @ np.asarray(basis).T
    i, j = np.arange(n), (np.arange(n) + 1) % n
    ix = np.concatenate([np.stack([i, i + n, j + n], 1), np.stack([i, j + n, j], 1), np.stack([np.full(n, 2 * n), i, j], 1), np.stack([np.full(n, 2 * n + 1), j + n, i + n], 1)])
    return Mesh(p + np.asarray(at, float), ix, lay=np.full(len(ix), lay))


def _ry(a):
    c, s = np.cos(a), np.sin(a)
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])


def _prop_protos():
    """city_props.gd:1807-1917 (_lamp_mesh, _signal_mesh, _pole_mesh, _hedge_mesh); lay = part number"""
    P = {}
    P["lamp"] = [cyl_mesh(.11, 8, (0, 4, 0)), box_mesh((.12, .12, 2), (0, 7.9, .95)), box_mesh((.45, .16, .8), (0, 7.8, 1.9)), box_mesh((.36, .04, .66), (0, 7.7, 1.9))]
    t = _ry(-np.pi / 4)
    f, w = np.array([0, 5.9, 3.33]), np.array([0, 3.1, .272])
    P["signal"] = [cyl_mesh(.111, 6.55, (0, 3.275, 0), 7), cyl_mesh(.162, .205, (0, .1025, 0), 7), box_mesh((.114, .121, 3.428), (0, 6.44, 1.685)), box_mesh((.125, .396, .125), (0, 6.262, 3.33)),
                   box_mesh((1.322, .467, .263), f, t), box_mesh((1.368, .05, .407), f + t @ [0, .236, .067], t), box_mesh((.45, .871, .267), w, t), box_mesh((.473, .061, .376), w + t @ [0, .438, .058], t),
                   box_mesh((1.13, .34, .061), f + t @ [0, 0, -.156], t)] + [box_mesh((.352, .024, .168), f + t @ [x, .182, .207], t) for x in (-.4, 0, .4)] + [box_mesh((.42, .022, .1), w + t @ [0, 0, .17], t)]
    P["pole"] = [cyl_mesh(.18, 11, (0, 5.5, 0)), box_mesh((1.8, .12, .12), (0, 9.6, 0)), box_mesh((1.2, .1, .1), (0, 8.1, 0)), cyl_mesh(.32, .9, (.45, 7.2, 0), 10), box_mesh((.36, .5, .1), (0, 2.6, .2))]
    P["hedge"] = [box_mesh((1.25, .42, 1), (0, .21, 0)), box_mesh((1.05, .55, .98), (0, .66, 0)), box_mesh((.95, .16, .96), (0, .98, 0))]
    out = {}
    for k, v in P.items():
        for i, m in enumerate(v):
            m.lay[:] = i
        out[k] = join(v, k)
        out[k].blocks, out[k].blk = ["city_props.gd:" + k], np.zeros(len(out[k]), np.int32)
    return out


@layer("city_props", "near", ["meta.json", "room_city.bin", "hero.bin"], "city_props.gd:1500 _build_kind, _build_boards, _build_roof, _build_wires",
       "street lamps, signals, poles, hedges, wires, billboard faces (board), their backing boxes (board_frame), old roof units (roof_unit). tag = row of ow.props(kind)", far=500)
def _():
    import owlib as ow
    P = _prop_protos()
    protos, pid, xf, tag = [], [], [], []

    def add(m, x, t=None):
        pid.append(np.full(len(x), len(protos)))
        protos.append(m)
        xf.append(x)
        tag.append(np.arange(len(x)) if t is None else t)
    for k, tb in (("lamp", "lamps"), ("signal", "signals"), ("pole", "poles"), ("hedge", "hedges")):
        a = ow.props(tb)
        add(P[k], yaw_rows(a[:, 0], ow.ground(a[:, 0], a[:, 2]), a[:, 2], a[:, 3], 1., 1., a[:, 4] if k == "hedge" else 1.))
    # wires
    a = ow.props("poles")
    g = ow.ground(a[:, 0], a[:, 2])
    W = []
    for i in range(1, len(a)):
        pa, pb = np.array([a[i - 1, 0], g[i - 1], a[i - 1, 2]]), np.array([a[i, 0], g[i], a[i, 2]])
        d = np.hypot(pa[0] - pb[0], pa[2] - pb[2])
        if d > 32 or d < 4:
            continue
        for h in (9.6, 9.25, 8.1):
            q0 = pa + [0, h, 0]
            for k in range(5):
                t = (k + 1) / 5.
                q1 = pa + (pb - pa) * t + [0, h - .9 * np.sin(np.pi * t) * d / 30., 0]
                v = q1 - q0
                l = np.linalg.norm(v)
                z = v / l
                x = np.cross([0, 1, 0], z)
                x /= np.linalg.norm(x)
                y = np.cross(z, x)
                W.append(rows((x * .035)[None], (y * .035)[None], (z * l)[None], ((q0 + q1) * .5)[None])[0])
                q0 = q1
    unit = box_mesh((1, 1, 1), (0, 0, 0))
    if W:
        add(Mesh(unit.pos, unit.idx, name="wire", blocks=["city_props.gd:wire"]), np.array(W))
    # boards
    b = ow.props("boards")
    n = np.stack([b[:, 4], np.zeros(len(b)), b[:, 5]], 1)
    n /= np.linalg.norm(n, axis=1, keepdims=True)
    up = np.array([0, 1., 0])
    face, ft, fr, frt = [], [], [], []
    # offsets of the picture and of the frame centre, read from this project (0.2 / 0.62 before SCN-11, 0.27 / 0.6 after)
    gd = open(SRC + "scripts/city/city_props.gd", encoding="utf-8").read()
    out, back = (float(re.search(q, gd)[1]) for q in (r"Vector3\(w, h, 1\.0\)\), p \+ nrm \* ([\d.]+)", r"h \+ fw, 1\.4\)\), p - nrm \* ([\d.]+)"))
    blade = float(re.search(r"var c := p \+ nrm \* \(w \* 0\.5 ([+-] [\d.]+)\)", gd)[1].replace(" ", ""))      # blade signs: +0.35 before SCN-13
    for i, r in enumerate(b):
        p, nn, w, h = r[1:4], n[i], r[6], r[7]
        if int(r[8]) == 2:
            al = np.cross(up, nn)
            al /= np.linalg.norm(al)
            c = p + nn * (w * .5 + blade)
            for s in (1., -1.):
                z = al * s
                face.append(rows((np.cross(up, z) * w)[None], (up * h)[None], z[None], (c + z * .11)[None])[0])
                ft.append(i)
            fr.append(rows((np.cross(up, al) * (w + .15))[None], (up * (h + .15))[None], (al * .12)[None], c[None])[0])
        else:
            x = np.cross(up, nn)
            face.append(rows((x * w)[None], (up * h)[None], nn[None], (p + nn * out)[None])[0])
            ft.append(i)
            e = .25 if int(r[8]) != 0 else .6
            fr.append(rows((x * (w + e))[None], (up * (h + e))[None], (nn * 1.4)[None], (p - nn * back)[None])[0])
        frt.append(i)
    q = Mesh([[-.5, -.5, 0], [.5, -.5, 0], [.5, .5, 0], [-.5, .5, 0]], [[0, 2, 1], [0, 3, 2]], name="board", blocks=["city_props.gd:board"])
    add(q, np.array(face), np.array(ft))
    add(Mesh(unit.pos, unit.idx, name="board_frame", blocks=["city_props.gd:board_frame"]), np.array(fr), np.array(frt))
    r = ow.props("roof")
    o, z = np.ones(len(r)), np.zeros(len(r))
    add(Mesh(unit.pos, unit.idx, name="roof_unit", blocks=["city_props.gd:roof_unit"]),
        rows(np.stack([r[:, 4], z, z], 1), np.stack([z, r[:, 5], z], 1), np.stack([z, z, r[:, 6]], 1), np.stack([r[:, 1], r[:, 2] + r[:, 5] * .5, r[:, 3]], 1)))
    return Inst(protos, np.concatenate(pid), np.concatenate(xf), np.concatenate(tag))


# =====================================================================================================
# street life props, boulevard, parked cars
# =====================================================================================================

LIFE = "life.bin"


def car_proto(nm):
    f = "urban_drive.bin" if pack("urban_drive.bin").has("p." + nm + ".pos") else LIFE
    m = _part(f, "p." + nm)
    m.name = nm
    return m


@layer("life_props", "near", [LIFE, "hb_retail.bin"], "cl_props.gd:setup, retail.gd:piece",
       "railings, bollards, bikes, vending, awnings, AC units, signs, manholes, cones... full detail prototypes. Not included as at runtime: arr0/arrl/arrr (road arrows are painted by the ground shader), siglamp. tag = row of i.<name>", far=130)
def _():
    p, r = pack(LIFE), pack("hb_retail.bin")
    protos, pid, xf, tag = [], [], [], []
    for nm in list(p.head["inst"]) + [k for k in r.head["inst"] if k not in p.head["inst"]]:
        if nm in ("arr0", "arrl", "arrr", "siglamp"):
            continue
        s = r if r.has("i." + nm) else p
        b = s.f32("i." + nm, 20)[:, :12]
        f = "hb_retail.bin" if r.has("p." + nm + ".pos") else LIFE
        if not pack(f).has("p." + nm + ".pos"):
            continue
        m = _part(f, "p." + nm)
        m.name = nm
        pid.append(np.full(len(b), len(protos)))
        protos.append(m)
        xf.append(b)
        tag.append(np.arange(len(b)))
    return Inst(protos, np.concatenate(pid), np.concatenate(xf), np.concatenate(tag))


@layer("boulevard", "near", ["hb_boulevard.bin"], "boulevard.gd", "bus shelters (station), overhead sign gantries, guide posts, planters, plaza tree, dog statue. rows are 20-float life rows", far=215)
def _():
    p = pack("hb_boulevard.bin")
    protos, pid, xf, tag = [], [], [], []
    for key in ("plaza", "station", "gantry", "lens", "guide", "planter", "akita"):
        b = p.f32(("gantry" if key == "lens" else key) + ".buf", 20)[:, :12]
        m = _part("hb_boulevard.bin", key)
        m.name = key
        pid.append(np.full(len(b), len(protos)))
        protos.append(m)
        xf.append(b)
        tag.append(np.arange(len(b)))
    return Inst(protos, np.concatenate(pid), np.concatenate(xf), np.concatenate(tag))


@layer("cars_parked", "near", ["meta.json", "room_city.bin", LIFE, "urban_drive.bin", HB], "city_props.gd:1666 _build_cars, cl_cars.gd:280 _parked, :262 _harbor_parking",
       "parked cars of the city (random picks reproduced with Godot's PCG32, seed 909) and the 81 harbor ones. tag = row of the dash that spawned it, or 100000 + harbor row")
def _():
    import owlib as ow
    c = ow.parked_cars()
    names = sorted(set(c["kind"]))
    return Inst([car_proto(n) for n in names], [names.index(k) for k in c["kind"]], c["xf"], c["tag"])
