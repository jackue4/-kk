"""烘各关的大地图底图（小地图和全屏大地图共用一份）。

用法（在 游戏源码/ 下）：
  python -X utf8 _tasks/worldmap/bake_sheets.py                 全部重烘
  python -X utf8 _tasks/worldmap/bake_sheets.py city nyc        只烘这几张
  python -X utf8 _tasks/worldmap/bake_sheets.py --check         只核对磁盘上的和现在的数据是否一致（不写）
  加 --look <目录> 另存一张上好色的预览图

只读游戏运行时用的那份数据（各图 content/<包>/data 里的地类、高度、碰撞盒；涩谷另读海岸各包和楼块缓存），
所以地图上的楼就是会挡人的楼、路就是地面着色器画的路。地图数据改了必须重烘，--check 会报出来。
"""
import gzip
import json
import struct
import sys
import time
from pathlib import Path

import cv2
import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from plate import CONTENT, CREDITS, GAME, Plate  # noqa: E402


def gz(pack, name, dtype, shape):
    return np.frombuffer(gzip.open(CONTENT / pack / "data" / name).read(), dtype).reshape(shape)


def meta(pack):
    return json.loads((CONTENT / pack / "data/meta.json").read_text(encoding="utf-8"))


def ground(p, cls, x0, z0, step, where=None):
    """通用地类：1 水 2 绿地 3 路 7 树林 255 图外（4 铁路、8 沙滩按空地画）"""
    c = p.lift(cls, x0, z0, step, fill=255)
    ok = np.ones(c.shape, bool) if where is None else where
    p.water[ok] = c[ok] == 1
    p.green[ok] = np.where(c == 7, 2, np.where(c == 2, 1, 0))[ok]
    p.void[ok] = c[ok] == 255
    return c, ok


def edges(p, dist, x0, z0, step, ok, span):
    """路边距离通道（128 = 路边，127 级 = span 米）放大后再切，斜街的边是直的"""
    d = p.lift((dist.astype(np.float32) - 128) / 127 * span, x0, z0, step, cv2.INTER_LINEAR, -span)
    p.road[ok] = (d > 0)[ok]


# ------------------------------------------------------------------ 纽约

def nyc():
    k, m = "map_nyc", meta("map_nyc")
    f = m["far"]
    p = Plate("nyc", k, (f["x0"], f["z0"], f["w"], f["h"]), 2.5, "纽约")
    far = gz(k, "far_cls.bin.gz", np.uint8, (f["cls_nz"], f["cls_nx"], 2))
    core = gz(k, "core_cls.bin.gz", np.uint8, (1024, 1024, 4))
    _, everywhere = ground(p, far[..., 0], f["x0"], f["z0"], f["res"])
    edges(p, far[..., 1], f["x0"], f["z0"], f["res"], everywhere, 6.0)
    # 桥在地类里算路，但路边距离只管地面街道：没有距离的桥面照地类补
    deck = (p.lift(far[..., 0], f["x0"], f["z0"], f["res"], fill=255) == 3) & (cv2.dilate(p.water.astype(np.uint8), np.ones((9, 9), np.uint8)) > 0)
    p.road |= deck.astype(np.uint8)
    x, z = p.axes()
    inside = (np.abs(z)[:, None] < 511) & (np.abs(x)[None, :] < 511)
    ground(p, core[..., 0], -512, -512, 1.0, inside)
    edges(p, core[..., 1], -512, -512, 1.0, inside, 4.0)
    raw = gzip.open(CONTENT / k / "data/boxes.bin.gz").read()
    n = struct.unpack_from("<I", raw)[0]
    box = np.frombuffer(raw, np.float32, n * 6, 24).reshape(n, 6)
    # 一米一条的盒子，直接铺成 1 米的楼高图再放到画布上
    tall = np.zeros((f["h"], f["w"]), np.float32)
    for x0, z0, x1, z1, lo, hi in box:
        if hi - lo < 3.5:
            continue                                      # 停着的车、报亭、护栏：人会撞上，但不是楼
        i, j = int(x0 - f["x0"]), int(z0 - f["z0"])
        part = tall[max(j, 0):int(z1 - f["z0"]), max(i, 0):int(x1 - f["x0"])]
        np.maximum(part, hi - lo, out=part)
    p.tall = p.lift(tall, f["x0"], f["z0"], 1.0)
    p.split(4.0)
    h = gz(k, "far_h.bin.gz", "<u2", (f["nz"], f["nx"])).astype(np.float32) * 0.01
    p.shade(h, f["x0"], f["z0"], f["res"])
    zh = {"Bryant Park": ("布莱恩特公园", 1), "Madison Square Garden": ("麦迪逊广场花园", 2), "Times Square": ("时报广场", 1), "Hudson Yards": ("哈德逊广场", 2),
          "Empire State Building": ("帝国大厦", 1), "Chrysler Building": ("克莱斯勒大厦", 2), "United Nations Headquarters": ("联合国总部", 2),
          "432 Park Avenue": ("公园大道 432 号", 3), "Central Park Tower": ("中央公园塔", 3), "Flatiron Building": ("熨斗大厦", 2),
          "Grand Central Terminal": ("中央车站", 2), "Jacob K. Javits Convention Center": ("贾维茨会展中心", 3), "30 Rockefeller Plaza": ("洛克菲勒中心", 2),
          "Queensboro Bridge": ("皇后区大桥", 2)}
    for name, (label, rank) in zh.items():
        p.place(label, *m["landmarks"][name], rank)
    return p


# ------------------------------------------------------------------ 旧金山

def sfgate():
    k, m = "map_sfgate", meta("map_sfgate")
    f, mid = m["far"], m["mid"]
    p = Plate("sfgate", k, (f["x0"], f["z0"], f["w"], f["h"]), 2.5, "旧金山")
    far = gz(k, "far_cls.bin.gz", np.uint8, (f["nz"], f["nx"]))
    c, _ = ground(p, far, f["x0"], f["z0"], f["res"])
    p.road = (cv2.GaussianBlur((c == 3).astype(np.float32), (0, 0), 2.4) > 0.3).astype(np.uint8)       # 4 米一格的山路会断成点，抹开再切
    x, z = p.axes()
    for name, x0, z0, step, n in (("mid_cls.bin.gz", mid["x0"], mid["z0"], mid["res"], mid["cls_n"]), ("core_cls.bin.gz", -512.0, -512.0, 1.0, 1024)):
        g = gz(k, name, np.uint8, (n, n, 4))
        size = n * step
        ok = ((z > z0 + step) & (z < z0 + size - step))[:, None] & ((x > x0 + step) & (x < x0 + size - step))[None, :]
        ground(p, g[..., 0], x0, z0, step, ok)
        edges(p, g[..., 1], x0, z0, step, ok, 4.0)
    # 楼照碰撞盒（SFC1）画：会挡人的就是图上的
    raw = gzip.open(CONTENT / k / "data/collision.bin.gz").read()
    n = struct.unpack_from("<I", raw, 4)[0]
    rec = np.frombuffer(raw, np.dtype([("kind", "<u4"), ("id", "<u4"), ("c", "<f4", 2), ("h", "<f4", 2), ("a", "<f4", 2), ("y", "<f4", 3)]), n, 32)
    for r in rec:
        p.block(*r["c"], *r["a"], *r["h"], r["y"][1] - r["y"][0])
    p.split(4.0)
    deck = np.array(m["bridge"]["deck"], float)[:, :2]
    p.path(p.deck, deck, m["bridge"]["deck_w"])
    h = gz(k, "far_h.bin.gz", "<u2", (-1,)).astype(np.float32) * 0.01
    nx = f["nx"] if h.size == f["nx"] * f["nz"] else f["nx"] + 1
    p.shade(h.reshape(-1, nx), f["x0"], f["z0"], f["res"], 0.8)
    zh = {"Crissy Field": ("克里西场", 1), "Warming Hut": ("暖屋", 3), "Presidio": ("普雷西迪奥", 1), "Fort Baker": ("贝克堡", 2), "Fort Point": ("要塞角", 2),
          "Battery Spencer": ("斯宾塞炮台", 2), "Vista Point": ("观景台", 3), "Marina Green": ("码头绿地", 2), "Palace of Fine Arts": ("艺术宫", 2)}
    for name, (label, rank) in zh.items():
        p.place(label, *m["landmarks"][name], rank)
    p.place("金门大桥", *deck[len(deck) // 2], 1)
    p.place("马林岬", -900.0, -2350.0, 1)
    return p


# ------------------------------------------------------------------ 东京塔

def tokyo_tower():
    k, m = "map_tokyo_tower", meta("map_tokyo_tower")
    p = Plate("tokyo_tower", k, (-512, -512, 1024, 1024), 1.0, "东京")
    g = gz(k, "core_cls.bin.gz", np.uint8, (1024, 1024, 4))
    c, ok = ground(p, g[..., 0], -512, -512, 1.0)
    edges(p, g[..., 1], -512, -512, 1.0, ok, 4.0)
    h = gz(k, "core_h.bin.gz", "<u2", (1025, 1025)).astype(np.float32) * 0.01 - m["h_off"]
    top, lo, hi = gz(k, "coll.bin.gz", "<u2", (3, 1024, 1024))
    rise = np.where(top > 0, top * 0.01 - m["h_off"] - h[:1024, :1024], 0).astype(np.float32)
    rise[rise < 2.0] = 0
    p.tall = p.lift(rise, -512, -512, 1.0)
    p.split(3.0)
    # 铁塔：四条腿（底座半边 base_half 米，转过 ang）；塔身镂空，碰撞盒里只有几个角
    t = m["tower"]
    u, v = np.cos(t["ang"]), np.sin(t["ang"])
    for a, b in ((1, 1), (1, -1), (-1, 1), (-1, -1)):
        q = (t["base_half"] - 9.0) * np.array([a, b])
        p.block(t["x"] + u * q[0] - v * q[1], t["z"] + v * q[0] + u * q[1], u, v, 9.0, 9.0, 140.0)
    p.block(t["x"], t["z"], u, v, 13.0, 13.0, 140.0)
    # 首都高：悬空板里离地 40 米以内的（再高的是铁塔的展望台）
    slab = (lo > 0) & (lo * 0.01 - m["h_off"] - h[:1024, :1024] < 40.0)
    zz, xx = np.mgrid[-511.5:512, -511.5:512]
    slab &= np.hypot(xx - t["x"], zz - t["z"]) > 70.0
    p.deck = p.lift(cv2.morphologyEx(slab.astype(np.uint8), cv2.MORPH_CLOSE, np.ones((5, 5), np.uint8)), -512, -512, 1.0)
    p.shade(h, -512.5, -512.5, 1.0, 0.7)
    for name, x, z, rank in (("东京铁塔", t["x"], t["z"], 1), ("增上寺", 300, 115, 1), ("东麻布擂台", -215, 235, 2), ("麻布台之丘", -300, -310, 1),
                             ("王子饭店", 320, -40, 3), ("芝公园", 225, 440, 1), ("御成门", 450, -120, 2), ("神谷町", 0, -440, 2), ("赤羽桥", 40, 440, 2)):
        p.place(name, x, z, rank)
    return p


# ------------------------------------------------------------------ 涩谷（城 + 海岸 + 度假岛 + 南岸）

def city():
    sys.path.insert(0, str(GAME / "_tasks/harbor"))
    import bridges
    import lots
    import re
    from center import Atlas
    from elevation import ART
    from fairspace import Package, U
    from mesh import City
    from outskirts import Archive
    from shore import PAD, START

    p = Plate("city", "map_shibuya", (-2048, -2048, 4096, 4096), 2.0, "涩谷")
    coast = Package("coast")
    h = coast.read("height", 2049, "<u2").astype(np.float32) * 0.01 - 20.0
    cell = (h[:-1, :-1] + h[:-1, 1:] + h[1:, :-1] + h[1:, 1:]) * 0.25
    sea = float(coast.head["sea"])
    level = p.lift(cell, -2048, -2048, 2.0, cv2.INTER_LINEAR)
    p.water = level <= sea
    p.green = np.where(level > 36.0, 2, np.where(level > 5.6, 1, 0)).astype(np.uint8)       # 沙滩和镇子的平地按空地画，山按树林
    p.shade(h, -2049, -2049, 2.0, 1.1)

    # 城区（1920 见方，1 米一格的楼号和地类）
    src = Atlas()
    cut = slice(64, -64)
    bid, soil = src.bid[cut, cut], src.ground[cut, cut]
    x, z = p.axes()
    inside = (np.abs(z)[:, None] < 959) & (np.abs(x)[None, :] < 959)
    put = lambda layer, a: layer.__setitem__(inside, p.lift(a, -960, -960, 1.0)[inside])
    put(p.water, np.zeros_like(bid, np.uint8))
    put(p.green, np.where((soil[..., 0] == 3) | (soil[..., 0] == 4), 1, 0).astype(np.uint8))
    put(p.road, (soil[..., 1] >= 128).astype(np.uint8))
    put(p.tall, np.maximum(src.top - src.base, 0.0).astype(np.float32)[bid] * (bid > 0))
    put(p.relief, np.zeros(bid.shape, np.float32))
    edge = np.zeros(bid.shape, np.uint8)
    edge[1:] |= (bid[1:] != bid[:-1]) & (bid[1:] > 0) & (bid[:-1] > 0)
    edge[:, 1:] |= (bid[:, 1:] != bid[:, :-1]) & (bid[:, 1:] > 0) & (bid[:, :-1] > 0)
    p.seam = p.lift(edge, -960, -960, 1.0) > 0
    p.disc(p.water, (-800, -722), 11)

    def boxes(pack, keep):
        q = Package(pack)
        for bx, bz, u, v, hw, hd, top, kind, lo in q.read("solids", 9):
            if keep(bx, bz, hw, hd, top - lo):
                p.block(bx, bz, u, v, hw, hd, top - lo)
        q.file.close()

    for pack in ("machi", "cu_sites"):
        boxes(pack, lambda a, b, w, d, t: max(abs(a), abs(b)) < 958 and min(w, d) >= 1.6 and t >= 3.4)

    # 城外的镇子：民居、商店、公路
    solids = coast.read("solids", 9)
    homes = 0
    for kind in coast.head["inst"]:
        if kind.startswith(("home", "shop")):
            for row in coast.read("i." + kind, 16):
                s = solids[np.argmin(np.linalg.norm(solids[:, :2] - row[[3, 11]], axis=1))]
                p.block(*s[:6], s[6] - s[8])
                homes += 1
    assert homes == 625, homes
    for name, d in coast.head["roads"].items():
        p.path(p.road, coast.read("road." + name, 3)[:, ::2], d["w"])

    # 度假岛
    surf = U.layout()[0]
    here = p.lift(surf, 1340, -650, 2.0, fill=255)
    isle = here != 255
    p.water[isle] = here[isle] == U.SEA
    p.green[isle] = (here[isle] == U.GRASSZ) | (here[isle] == U.MEDIAN)
    p.road[isle] = here[isle] == U.ROAD
    p.relief[isle] = 0
    for arc, hw in U.park_lines():
        p.path(p.road, arc[:, ::2], hw * 1.4)
    p.path(p.deck, [(957.0, U.BLVD_Z), (1372.0, U.BLVD_Z)], 22.0)
    p.path(p.deck, U.elev_line(), 14.0)
    boxes("cu_sites", lambda a, b, w, d, t: 1340 < a < 1920 and -650 < b < 250 and min(w, d) > 2.1 and t > 3.2 and max(w, d) < 86)
    boxes("hb_fair", lambda a, b, w, d, t: min(w, d) > 1.32 and t >= 1.77)

    # 南岸
    streets = lots.roads()
    dist, _, park, _ = lots.fields(streets)
    parcels, _, _ = lots.town(streets, dist, park)
    south = Archive(ART / "hb_city.bin")
    _, _, w, _, step = south.head["ext"]
    dem = south.array("dem", int(w / step) + 1, "<u2").astype(np.float32) * 0.01
    local = dem[PAD[0][0]:-PAD[0][1], PAD[1][0]:-PAD[1][1]]
    # 高度是 8 米一个格点（START 是第一个点的位置），取格点的值要往回半格
    lift = p.lift(dem, START[0] - step * 0.5, START[1] - step * 0.5, step, cv2.INTER_LINEAR, -50.0)
    dry = lift > 2.0
    p.water[dry] = False
    p.green[dry] = (lift > 6.9)[dry]
    p.relief[dry] = 0
    town = p.lift(np.ones((640, 1920), np.uint8), -64, 1280, 1.0) > 0
    p.water[town] = False
    p.green[town] = (p.lift(park[:640, :1920], -64, 1280, 1.0) > 64)[town]
    p.road[town] = (p.lift(np.float32(dist[:640, :1920]), -64, 1280, 1.0, cv2.INTER_LINEAR, 9.0) < 0.45)[town]
    for plot in parcels:
        p.prism(plot.corners(), plot.height)
    for k, bridge in enumerate(bridges.connect(City(), local)):
        p.path(p.deck, bridge[:, ::2], 18.0 if k == 0 else 15.0)
    for row in south.array("solids", 9):
        if row[1] > 1920 and max(row[4], row[5]) > 1.2:
            p.block(*row[:6], row[6] - row[8])

    # 城里的过街天桥、高架步道
    for ax, az, bx, bz, wide, _, kind in json.loads((CONTENT / "map_shibuya/data/meta.json").read_text(encoding="utf-8"))["props"]["elevated"]:
        if kind == 0:
            p.line("rail", [(ax, az), (bx, bz)])
        elif kind != 1 and wide >= 3.0:
            p.path(p.deck, [(ax, az), (bx, bz)], wide * 0.86)
    from greenway import Terrace
    t = np.arange(16.0, 218.0, 2.0)
    p.path(p.green, np.stack((Terrace.trail_x(t), -t), 1), 14.0)
    for key in coast.head["sky"]:
        p.line("rail", coast.read("sky." + key, 3)[:, ::2])
    for k, (_, typ, _) in enumerate(south.head["paths"]):
        if typ == "train":
            p.line("rail", south.array("path%d" % k, 3)[:, ::2])
    coast.file.close()

    # 地名：玩法代码里有坐标的直接读，免得挪了地方图上没跟
    wild = (GAME / "scripts/city_raid/city_wild.gd").read_text(encoding="utf-8")
    spots = re.search(r"const PLACES := \[(.*?)\]\]", wild, re.S)[1]
    for name, a, b in re.findall(r'\["([^"]+)", ([-\d.]+), ([-\d.]+)', spots):
        p.place(name, float(a), float(b), 2)
    zones = (GAME / "scripts/city_ext/ce_zones.gd").read_text(encoding="utf-8")
    for name, a, b, c, d in re.findall(r'"name": "([^"]+)", "kind": "\w+", "rect": Rect2\(([-\d.]+), ([-\d.]+), ([-\d.]+), ([-\d.]+)\)', zones):
        p.place(name.split("·")[0], float(a) + float(c) / 2, float(b) + float(d) / 2, 1)
    train = (GAME / "scripts/city_coast/co_train.gd").read_text(encoding="utf-8")
    zh = {"海上駅": "海上站", "浜町駅": "浜町站", "崖下駅": "崖下站", "星見峠駅": "星见峠站", "渋谷駅": "涩谷站"}
    found = re.findall(r'Vector2\(([-0-9.]+),\s*([-0-9.]+)\),\s*"([^"]+駅)"', train)
    assert len(found) == 5, found
    for a, b, name in found:
        p.place(zh[name], float(a), float(b), 2)
    for name, a, b, rank in (("全向十字路口", 0, 0, 1), ("灯塔岛", -530, 1575, 1), ("风车岭", -65, -1490, 1), ("峠顶", -1232, -1290, 1), ("浜町沙滩", 40, 1181, 2),
                             ("海湾新城", 1630, 60, 1), ("游乐园", 1600, -455, 1), ("汐见湾岸", 896, 1690, 1), ("北山峠道", -100, -1190, 2)):
        p.place(name, a, b, rank)
    return p


# ------------------------------------------------------------------ 斗法场（一块圆场，没有路和楼）

def brawl():
    p = Plate("brawl", "level_brawl", (-384, -384, 768, 768), 1.5, "斗法场")
    p.void[:] = True
    land = np.zeros(p.road.shape, np.uint8)
    p.disc(land, (0, 0), 330.0)
    p.void = land == 0
    # 地面着色器里的几圈光纹：离场心 58 / 128 / 207 米，四条斜线
    for r in (58.0, 128.0, 207.0, 326.0):
        a = np.linspace(0, 2 * np.pi, 181)
        p.path(p.road, np.stack([np.cos(a) * r, np.sin(a) * r], 1), 3.0)
    for a in np.pi * (0.25 + 0.5 * np.arange(4)):
        d = np.array([np.cos(a), np.sin(a)])
        p.path(p.road, [d * 65.0, d * 200.0], 3.0)
    p.fog = False
    return p


SHEETS = {"city": city, "nyc": nyc, "sfgate": sfgate, "tokyo_tower": tokyo_tower, "brawl": brawl}


def look(img, path):
    """按着色器的配色出一张预览，只给人看"""
    v = img.astype(np.float32) / 255
    w, g, b, a = [v[..., i:i + 1] for i in range(4)]
    s = a * 18 - 7
    c = lambda x: np.array([int(x[i:i + 2], 16) for i in (0, 2, 4)], np.float32)
    mix = lambda p, q, t: p + (q - p) * np.clip(t, 0, 1)
    col = mix(c("0a0f17"), c("1c2431"), g * 3)
    col = mix(col, c("1b3a37"), g * 3 - 1)
    col = mix(col, c("17332f"), g * 3 - 2)
    col = col * (1 + (b - 0.5) * 0.9 * (s > -0.5))
    col = mix(col, c("10294a"), (w - 0.5) * 16 + 0.5)
    col = mix(col, c("4c5b76"), s - 3 + 0.5)
    col = mix(col, mix(c("2c3850"), c("7486a8"), b), -s - 3 + 0.5)
    cv2.imwrite(str(path), np.clip(col, 0, 255).astype(np.uint8)[..., ::-1], [cv2.IMWRITE_JPEG_QUALITY, 90])


# 四个通道互不相干：不许修透明边、不许预乘；要 mip（大地图会缩小看）；Basis UASTC 单独给 A 通道留精度
IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://%s"

[params]

compress/mode=4
compress/high_quality=false
compress/lossy_quality=0.7
compress/uastc_level=2
compress/rdo_quality_loss=0.0
compress/hdr_compression=1
compress/normal_map=0
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
roughness/mode=0
roughness/src_normal=""
process/fix_alpha_border=false
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=0
"""


def main():
    args = sys.argv[1:]
    check = "--check" in args
    out = Path(args[args.index("--look") + 1]) if "--look" in args else None
    odd = [a for i, a in enumerate(args) if a not in SHEETS and a not in ("--check", "--look") and (i == 0 or args[i - 1] != "--look")]
    if odd:      # 打错一个字不该把全部底图重写一遍
        print("不认识的参数：%s\n用法：bake_sheets.py [%s] [--check] [--look 目录]" % (" ".join(odd), " | ".join(SHEETS)))
        return 2
    names = [a for a in args if a in SHEETS] or list(SHEETS)
    bad = 0
    for name in names:
        t = time.time()
        p = SHEETS[name]()
        files, img = p.files()
        for rel, data in files:
            path = CONTENT / p.pack / rel
            if check:
                if not path.is_file() or path.read_bytes().replace(b"\r\n", b"\n") != data.replace(b"\r\n", b"\n"):
                    bad += 1
                    print("  过期", p.pack, rel)
            else:
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(data)
                side = path.with_name(path.name + ".import")
                if path.suffix == ".webp" and not side.exists():
                    side.write_text(IMPORT % path.relative_to(GAME).as_posix(), encoding="utf-8", newline="\n")
        if out:
            look(img, out / ("wm_%s.jpg" % name))
        print("%-12s %d×%d 像素，%.1f 米/像素，%d 片，%.2f MB，%d 条线，%d 个地名，%.1f 秒" % (
            name, p.w, p.h, p.mpp, len(files) - 1, sum(len(d) for _, d in files) / 1e6, len(p.lines), len(p.places), time.time() - t))
    # 出处那行字和关卡脚本里显示的得是同一句
    scripts = "".join(p.read_text(encoding="utf-8") for d in ("city", "nyc", "sfgate", "tokyo_tower") for p in (GAME / "scripts" / d).glob("*.gd"))
    for name in names:
        if CREDITS.get(name, "") not in scripts:
            bad += 1
            print("  出处和关卡脚本里的不一致", name)
    print("核对：%s" % ("%d 处不对，要重烘" % bad if bad else "一致") if check else "写完")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
