"""大地图底图的公共部分：各关把水、绿地、路、楼画进同一套图层，这里统一转成距离场、切片、写说明文件。

一个像素四个通道（着色器 shaders/world_map.gdshader 照这个解）：
  R  到水边的距离：0.5 = 岸线，水里更大，半程 WATER 米
  G  地面：0 = 图外，GROUND_PAVED = 空地 / 人行道，GROUND_GREEN = 草地，1 = 树林
  B  楼里 = 楼高（0~1，TALL 米封顶，往外多铺几个像素，边上不会混色）；楼外 = 山体明暗（0.5 = 平）
  A  路和楼合用一条刻度（米）：v = A * SPAN - LOW；v > GAP 是路里，v < -GAP 是楼里，中间是空地
     两样东西不会叠在一起，合成一条就只占一个通道，压缩纹理对单独的 A 通道误差最小。

存距离不存颜色：小地图放大到 1 像素 1 米、大地图缩到 1 像素 6 米，边都是清楚的；换配色也不用重烘。
"""
import base64
import hashlib
import json
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

GAME = Path(__file__).resolve().parents[2]
CONTENT = GAME / "content"

VERSION = 1
CELL = 32.0          # 探索格的边长（米），和 scripts/worldmap/explore.gd 一致
WATER = 8.0
GAP = 3.0
ROAD_IN = 8.0
BLDG_IN = 4.0
LOW = GAP + BLDG_IN
SPAN = LOW + GAP + ROAD_IN
TALL = 160.0
GROUND_PAVED, GROUND_GREEN, GROUND_FOREST = 1.0 / 3.0, 2.0 / 3.0, 1.0
TILE = 1024          # 一片的净边长；四边各多带 GUTTER 像素，两级 mip 以内接缝看不出来
GUTTER = 4


def signed(mask, res):
    """到边的距离（米），里面为正。mask 是 0 / 1；先抹平半个像素，斜边不起台阶。"""
    m = mask.astype(np.uint8)
    if not m.any():
        return np.full(m.shape, -1e3, np.float32)
    if m.all():
        return np.full(m.shape, 1e3, np.float32)
    d = cv2.distanceTransform(m, cv2.DIST_L2, 5) - cv2.distanceTransform(1 - m, cv2.DIST_L2, 5)
    d = np.where(m > 0, d - 0.5, d + 0.5).astype(np.float32) * res
    return cv2.GaussianBlur(np.clip(d, -40, 40), (0, 0), 0.7)


# 地图数据出处：开着全屏地图时关卡自己那行字被盖住，得在图上再写一遍（ODbL / CC BY 要求看得见）。
# 文字和各关卡脚本里的一致，--check 会核对
CREDITS = {
    "city": "地图数据：国土地理院 · 国土交通省 Project PLATEAU · © OpenStreetMap contributors (ODbL)",
    "nyc": "地图数据：USGS 3DEP · NYC Open Data · © OpenStreetMap contributors (ODbL)",
    "sfgate": "地图数据：USGS 3DEP · © OpenStreetMap contributors (ODbL)",
    "tokyo_tower": "地图数据：国土地理院 · 国土交通省 PLATEAU（CC BY 4.0）· © OpenStreetMap contributors (ODbL)",
}


class Plate:
    """一张图的画布。res = 画的时候一像素几米（成图的一半，边更准）；坐标一律用游戏世界的 x / z。"""

    def __init__(self, name, pack, rect, mpp, title):
        self.name, self.pack, self.title = name, pack, title
        self.x0, self.z0, w, h = [float(v) for v in rect]
        self.mpp = float(mpp)
        self.res = self.mpp * 0.5
        self.w = int(round(w / self.mpp / 4)) * 4        # 压缩纹理按 4×4 一块
        self.h = int(round(h / self.mpp / 4)) * 4
        n = (self.h * 2, self.w * 2)
        self.void = np.zeros(n, bool)
        self.water = np.zeros(n, bool)
        self.green = np.zeros(n, np.uint8)               # 0 空地 1 草 2 林
        self.road = np.zeros(n, np.uint8)
        self.deck = np.zeros(n, np.uint8)                # 桥面 / 高架：压在水和楼上面也算路
        self.tall = np.zeros(n, np.float32)              # 楼高（米），0 = 没有楼
        self.seam = np.zeros(n, bool)                    # 两栋楼挨着的那条缝
        self.relief = np.zeros(n, np.float32)            # -1~1
        self.lines = []
        self.places = []
        self.fog = True

    # ---- 坐标 ----
    def uv(self, p):
        """世界坐标 → 画布像素（像素中心为整数）"""
        return (np.asarray(p, float) - [self.x0, self.z0]) / self.res - 0.5

    def axes(self):
        return (self.x0 + (np.arange(self.w * 2) + 0.5) * self.res, self.z0 + (np.arange(self.h * 2) + 0.5) * self.res)

    def lift(self, a, x0, z0, step, interp=cv2.INTER_NEAREST, fill=0):
        """把另一张网格（左上角 x0 / z0、一格 step 米、取格心）重采样到画布上"""
        x, z = self.axes()
        mx = np.broadcast_to(((x - x0) / step - 0.5).astype(np.float32), (len(z), len(x)))
        mz = np.broadcast_to(((z - z0) / step - 0.5).astype(np.float32)[:, None], (len(z), len(x)))
        return cv2.remap(a, mx.copy(), mz.copy(), interp, borderMode=cv2.BORDER_CONSTANT, borderValue=fill)

    # ---- 画 ----
    def poly(self, layer, pts, value=1):
        cv2.fillPoly(layer, [np.rint(self.uv(pts) * 16).astype(np.int32)], value, cv2.LINE_8, 4)

    def path(self, layer, pts, width, value=1):
        cv2.polylines(layer, [np.rint(self.uv(pts) * 16).astype(np.int32)], False, value, max(1, int(round(width / self.res))), cv2.LINE_8, 4)

    def disc(self, layer, c, r, value=1):
        cv2.circle(layer, tuple(np.rint(self.uv(c) * 16).astype(int)), int(round(r / self.res * 16)), value, -1, cv2.LINE_8, 4)

    def block(self, x, z, u, v, hw, hd, h):
        """一个转过的楼盒：中心、单位轴 (u, v)、两个半边长、离地高"""
        t, s = np.array([1, 1, -1, -1.0]) * hw, np.array([-1, 1, 1, -1.0]) * hd
        self.prism(np.stack([x + u * t - v * s, z + v * t + u * s], 1), h)

    def prism(self, q, h):
        """凸多边形底面的楼；只动它自己那一小块"""
        lo, hi = np.floor(self.uv(q).min(0)).astype(int) - 1, np.ceil(self.uv(q).max(0)).astype(int) + 2
        lo, hi = np.maximum(lo, 0), np.minimum(hi, [self.w * 2, self.h * 2])
        if (hi <= lo).any():
            return
        m = np.zeros((hi[1] - lo[1], hi[0] - lo[0]), np.uint8)
        cv2.fillConvexPoly(m, np.rint((self.uv(q) - lo) * 16).astype(np.int32), 1, cv2.LINE_8, 4)
        t = self.tall[lo[1]:hi[1], lo[0]:hi[0]]
        np.maximum(t, m * np.float32(max(h, 0.5)), out=t)

    def split(self, step):
        """楼高跳了 step 米以上的地方当作两栋的分界"""
        for ax in (0, 1):
            a, b = [slice(None)] * 2, [slice(None)] * 2
            a[ax], b[ax] = slice(1, None), slice(None, -1)
            a, b = tuple(a), tuple(b)
            self.seam[a] |= (self.tall[a] > 0) & (self.tall[b] > 0) & (np.abs(self.tall[a] - self.tall[b]) > step)

    def shade(self, h, x0, z0, step, gain=1.0):
        """高度网格（米）→ 光从西北来的明暗"""
        g = cv2.GaussianBlur(h.astype(np.float32), (0, 0), max(1.0, 6.0 / step))
        dz, dx = np.gradient(g, step)
        self.relief = self.lift(np.clip((dx * 0.7 + dz * 0.7) * -1.6 * gain, -1, 1).astype(np.float32), x0, z0, step, cv2.INTER_LINEAR)

    def place(self, name, x, z, rank=1):
        self.places.append({"n": name, "x": round(float(x), 1), "z": round(float(z), 1), "k": int(rank)})

    def line(self, kind, pts):
        p = np.asarray(pts, float)
        keep = cv2.approxPolyDP(p.astype(np.float32).reshape(-1, 1, 2), 0.8, False).reshape(-1, 2)
        self.lines.append({"k": kind, "p": [round(float(v), 1) for v in keep.ravel()]})

    # ---- 出图 ----
    def bake(self):
        half = lambda a: cv2.resize(a, (self.w, self.h), interpolation=cv2.INTER_AREA)
        bldg = (self.tall > 0) & ~self.void
        road = ((self.road > 0) & ~bldg | (self.deck > 0)) & ~self.void
        bldg &= self.deck == 0
        r = signed(road, self.res)
        b = signed(bldg & ~self.seam, self.res)
        v = np.clip(r + GAP, 0, GAP + ROAD_IN) - np.clip(b + GAP, 0, GAP + BLDG_IN)
        a = half((v + LOW) / SPAN)
        w = half(0.5 + np.clip(signed(self.water & ~self.void, self.res), -WATER, WATER) / WATER * 0.5)
        tone = np.array([GROUND_PAVED, GROUND_GREEN, GROUND_FOREST], np.float32)[self.green]
        tone[self.void] = 0
        g = half(cv2.GaussianBlur(tone, (0, 0), 0.8))
        # 楼高往外铺：边上双线性取样时取到的还是这栋楼的高度
        lift = np.clip(self.tall / TALL, 0, 1) ** 0.6
        spread = cv2.dilate(lift, np.ones((9, 9), np.uint8))
        near = np.where(bldg, lift, spread)
        tint = half(np.where(cv2.dilate(bldg.astype(np.uint8), np.ones((7, 7), np.uint8)) > 0, near, 0.5 + 0.5 * self.relief).astype(np.float32))
        return np.rint(np.clip(np.stack([w, g, tint, a], 2), 0, 1) * 255).astype(np.uint8)

    def land(self):
        """每个探索格算不算进完成度（图外、整格是海的不算），一格一位，低位在前"""
        nx, nz = int(np.ceil(self.w * self.mpp / CELL)), int(np.ceil(self.h * self.mpp / CELL))
        ok = (~self.void & (~self.water | (self.deck > 0))).astype(np.float32)
        k = int(round(CELL / self.res))
        pad = np.zeros((nz * k, nx * k), np.float32)
        pad[:min(ok.shape[0], nz * k), :min(ok.shape[1], nx * k)] = ok[:nz * k, :nx * k]
        share = pad.reshape(nz, k, nx, k).mean((1, 3)) if k * self.res == CELL else cv2.resize(ok, (nx, nz), interpolation=cv2.INTER_AREA)
        return nx, nz, share > 0.12

    def files(self):
        """[(包内相对路径, 字节)]；同样的输入逐字节相同"""
        import io
        img = self.bake()
        nx, nz, land = self.land()
        cols, rows = -(-self.w // TILE), -(-self.h // TILE)
        pad = np.pad(img, ((GUTTER, GUTTER + 4), (GUTTER, GUTTER + 4), (0, 0)), "edge")
        out, tiles = [], []
        for j in range(rows):
            for i in range(cols):
                w, h = min(TILE, self.w - i * TILE), min(TILE, self.h - j * TILE)
                part = pad[j * TILE:j * TILE + h + GUTTER * 2, i * TILE:i * TILE + w + GUTTER * 2]
                buf = io.BytesIO()
                Image.fromarray(part, "RGBA").save(buf, "WEBP", lossless=True, exact=True, quality=100, method=6)
                rel = "textures/wm_%s_%d%d.webp" % (self.name, i, j)
                out.append((rel, buf.getvalue()))
                tiles.append({"f": rel, "x": i * TILE, "y": j * TILE, "w": w, "h": h})
        meta = {
            "v": VERSION, "id": self.name, "title": self.title, "credit": CREDITS.get(self.name, ""), "x0": self.x0, "z0": self.z0, "mpp": self.mpp, "w": self.w, "h": self.h,
            "gutter": GUTTER, "tiles": tiles, "fog": self.fog, "cell": CELL, "cols": nx, "rows": nz,
            "land": base64.b64encode(np.packbits(land.ravel(), bitorder="little").tobytes()).decode(),
            "lines": self.lines, "places": self.places,
            "hash": hashlib.sha256(img.tobytes()).hexdigest()[:16],
        }
        out.append(("data/wm_%s.json" % self.name, (json.dumps(meta, ensure_ascii=False, separators=(",", ":")) + "\n").encode()))
        return out, img
