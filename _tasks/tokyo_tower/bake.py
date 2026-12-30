"""TT-01 东京铁塔夜景关卡的烘焙：读 _tasks/worlds/tokyo_tower/（国土地理院 5 米 DEM 重采样 1 米 + PLATEAU 楼 + OSM），出 content/map_tokyo_tower/data/。
用法：python -I -X utf8 _tasks/tokyo_tower/bake.py        （在 游戏源码/ 下跑；要 numpy + Pillow + opencv）

坐标：数据是 UTM 54N、1 米一格、北在上。关卡 x = 往东、z = 往南（-z 是北），y = 海拔米，1 单位 = 1 米；
原点 = 1 公里数据窗口的中心（铁塔东南约 100 米），核心区 = [-512, 512]²。图像像素 p ↔ 关卡：x = px - 512、z = py - 512。

- 地形：核心 1 米高度（u16）+ 2 米网格；外圈 6.4 公里 16 米网格（核心边上外推、东边往东京湾降到海面下）
- 楼：PLATEAU 港区的真实轮廓直接拉伸（墙是直的），屋顶耳切三角化（带洞的先搭桥）；OSM 补 PLATEAU 没有的；
  麻布台之丘森 JP 塔顶部收圆；铁塔脚下的 Foot Town 用 OSM 那块 21 米
- 东京铁塔：按公开尺寸程序化的格构塔（tower_mesh），橙白色带在着色器里按高度分
- 首都高高架（都心环状线、2 号目黑线、芝公园出入口）：桥面 + 防撞墙 + 钠灯 + 桥墩
- 碰撞：1 米格「实心柱顶」（楼、桥墩、铁塔塔脚）+ 1 米格「板」（底 / 顶：高架桥面、铁塔塔身和展望台，底下能走）
- 夜景地面光：路灯光斑、店面溢光、铁塔脚下的橙光，烘成 1 米 RGB 贴图
- 外圈「远处的城」：程序化楼块，六本木 / 虎之门 / 汐留 / 滨松町的超高层按真实方位摆
"""
import gzip
import json
import math
import os
import random
import re
import struct
import sys

import cv2
import numpy as np
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
WORLDS = os.path.join(ROOT, "_tasks", "worlds")
SRC = os.path.join(WORLDS, "tokyo_tower", "out")
RAW = os.path.join(WORLDS, "tokyo_tower", "raw")
# 为避免重烘焙把数据写回主包，和客户端共用外置目录。
OUT = os.path.join(ROOT, "content", "map_tokyo_tower", "data")
PREV = os.path.join(ROOT, "_tasks", "tokyo_tower")
sys.path.insert(0, os.path.join(WORLDS, "tools"))
sys.path.insert(0, PREV)
import common as C  # noqa: E402
import detail as DE  # noqa: E402
import relayout as RL  # noqa: E402
import road_edge  # noqa: E402

C.N = 1024
N = 1024
HALF = 512
H_OFF = 20.0                # u16 高度编码：(海拔 + 20) × 100
CENTER = (35.65858, 139.74455)
TILE = 256.0                # 楼网格切块（米）
FAR_R = 3200.0              # 外圈半宽
FAR_S = 16.0                # 外圈格距
SEA_Y = 0.3                 # 东京湾水面

# 楼的样式（着色器 tt_style 的下标）
ST_GLASS_B, ST_GLASS_V, ST_GLASS_S, ST_OFF_W, ST_OFF_B, ST_OFF_G, ST_RES_W, ST_RES_T, ST_RES_P, ST_FOOT, ST_MORI, ST_TEMPLE = range(12)
# 面的种类（UV2.x = 种类 × 32 + 样式 + 256 × 楼号；种类 0~7）
K_WALL, K_ROOF, K_PLAIN, K_DECK, K_HWY, K_LAMP, K_REDLIGHT = 0, 1, 2, 3, 4, 6, 7
# 高架（同一张楼材质里画，楼号 0）：桥面的「样式」= 车道数；K_HWY 的样式 0 桥面板侧面 / 底、1 桥墩、2 防撞墙和灯杆
C_FASCIA, C_PIER, C_PARAPET, C_LAMP = K_HWY * 32 + 0, K_HWY * 32 + 1, K_HWY * 32 + 2, K_LAMP * 32
# 铁塔的种类（tt_tower 着色器）
T_MEMBER, T_DECK_WALL, T_DECK_GLASS, T_DECK_ROOF, T_RED, T_ANTENNA = 0, 1, 2, 3, 4, 5

# 外圈的超高层（关卡坐标：x 东 z 南；按经纬度相对窗口中心量的，±50 米）
FAR_TOWERS = [
    ("六本木之丘森大厦", -1388, -213, 238, 64, 52), ("东京中城", -1226, -754, 248, 56, 48),
    ("虎之门之丘森大厦", 466, -934, 255, 52, 52), ("虎之门之丘站前塔", 385, -1079, 266, 56, 46),
    ("虎之门之丘商务塔", 560, -1010, 185, 48, 44), ("方舟之丘森大厦", -367, -988, 153, 54, 46),
    ("汐留电通大厦", 1600, -560, 213, 70, 40), ("汐留城市中心", 1500, -660, 216, 52, 48),
    ("世界贸易中心大厦", 1112, 341, 235, 56, 50), ("滨松町东芝大厦", 1290, 520, 166, 50, 44),
]
CLUSTERS = [(-1300, -420, 320, 10, 95, 180), (430, -1000, 260, 9, 110, 200), (1500, -560, 300, 12, 110, 200),
            (1180, 380, 220, 6, 90, 150), (-700, -1500, 400, 6, 80, 140), (300, 1700, 400, 6, 80, 130),
            (-1800, 900, 500, 5, 70, 120)]


# ================================================================ 小工具

def lerp(a, b, t):
    return a + (b - a) * t


def sstep(e0, e1, x):
    t = min(max((x - e0) / (e1 - e0), 0.0), 1.0)
    return t * t * (3 - 2 * t)


def v_sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def v_add(a, b):
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def v_mul(a, k):
    return (a[0] * k, a[1] * k, a[2] * k)


def v_cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def v_dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def v_norm(a):
    ln = math.sqrt(v_dot(a, a))
    return (a[0] / ln, a[1] / ln, a[2] / ln) if ln > 1e-9 else (0.0, 1.0, 0.0)


class Mesh:
    """一块网格：pos / nrm / uv / uv2 / idx。Godot 正面 = 从法线那边看顺时针，即 (b-a)×(c-a) 和法线反向"""

    def __init__(self):
        self.p, self.n, self.u, self.u2, self.i = [], [], [], [], []

    def nv(self):
        return len(self.p)

    def _v(self, p, n, uv, u2):
        self.p.append(p)
        self.n.append(n)
        self.u.append(uv)
        self.u2.append(u2)
        return len(self.p) - 1

    def tri(self, a, b, c, n, uva=(0, 0), uvb=(0, 0), uvc=(0, 0), u2=(0, 0), na=None, nb=None, nc=None):
        cr = v_cross(v_sub(b, a), v_sub(c, a))
        if v_dot(cr, n) > 0:
            b, c = c, b
            uvb, uvc = uvc, uvb
            nb, nc = nc, nb
        ia = self._v(a, na or n, uva, u2)
        ib = self._v(b, nb or n, uvb, u2)
        ic = self._v(c, nc or n, uvc, u2)
        self.i += [ia, ib, ic]

    def quad(self, a, b, c, d, n, uvs=((0, 0), (0, 0), (0, 0), (0, 0)), u2=(0, 0)):
        cr = v_cross(v_sub(b, a), v_sub(c, a))
        if v_dot(cr, n) > 0:
            a, b, c, d = a, d, c, b
            uvs = (uvs[0], uvs[3], uvs[2], uvs[1])
        k = [self._v(q, n, uv, u2) for q, uv in zip((a, b, c, d), uvs)]
        self.i += [k[0], k[1], k[2], k[0], k[2], k[3]]

    def box(self, c, h, u2, axes=None):
        """中心 c、半尺寸 h 的盒子；axes = (ex, ey, ez) 三个单位轴（默认世界轴）"""
        ex, ey, ez = axes or ((1, 0, 0), (0, 1, 0), (0, 0, 1))
        for n_, u_, v_, hn, hu, hv in ((ex, ez, ey, h[0], h[2], h[1]), (ey, ex, ez, h[1], h[0], h[2]), (ez, ex, ey, h[2], h[0], h[1])):
            for s in (1, -1):
                nn = v_mul(n_, s)
                o = v_add(c, v_mul(nn, hn))
                uu = v_mul(u_, hu)
                vv = v_mul(v_, hv)
                a = v_sub(v_sub(o, uu), vv)
                b = v_sub(v_add(o, uu), vv)
                cc = v_add(v_add(o, uu), vv)
                d = v_add(v_sub(o, uu), vv)
                self.quad(a, b, cc, d, nn, ((0, 0), (2 * hu, 0), (2 * hu, 2 * hv), (0, 2 * hv)), u2)

    def bar(self, p, q, t, u2, up=(0.0, 1.0, 0.0)):
        """p → q 的方截面杆（宽 t），四个侧面，不封头"""
        d = v_sub(q, p)
        ln = math.sqrt(v_dot(d, d))
        if ln < 1e-4:
            return
        dn = v_mul(d, 1.0 / ln)
        s1 = v_cross(dn, up)
        if v_dot(s1, s1) < 1e-6:
            s1 = v_cross(dn, (1.0, 0.0, 0.0))
        s1 = v_norm(s1)
        s2 = v_norm(v_cross(s1, dn))
        h = t * 0.5
        for nn, side in ((s1, s2), (s2, v_mul(s1, -1)), (v_mul(s1, -1), v_mul(s2, -1)), (v_mul(s2, -1), s1)):
            o = v_mul(nn, h)
            w = v_mul(side, h)
            a = v_add(v_sub(p, w), o)
            b = v_add(v_add(p, w), o)
            c = v_add(v_add(q, w), o)
            dd = v_add(v_sub(q, w), o)
            self.quad(a, b, c, dd, nn, ((0, p[1]), (t, p[1]), (t, q[1]), (0, q[1])), u2)

    def arrays(self):
        return (np.array(self.p, np.float32).reshape(-1, 3), np.array(self.n, np.float32).reshape(-1, 3),
                np.array(self.u, np.float32).reshape(-1, 2), np.array(self.u2, np.float32).reshape(-1, 2),
                np.array(self.i, np.uint32))


def write_meshes(name, tiles):
    """[(kx, kz, Mesh)] → n, 每块：kx kz nv ni + pos nrm uv uv2 idx（同 ny_level._build_bldg_file）"""
    tiles = [t for t in tiles if t[2].nv() > 0]
    nv = ntri = 0
    with gzip.open(os.path.join(OUT, name), "wb", compresslevel=6) as f:
        f.write(struct.pack("<I", len(tiles)))
        for kx, kz, m in tiles:
            P, Nn, U, U2, I = m.arrays()
            f.write(struct.pack("<iiII", kx, kz, len(P), len(I)))
            for a in (P, Nn, U, U2, I):
                f.write(a.tobytes())
            nv += len(P)
            ntri += len(I) // 3
    return len(tiles), nv, ntri


def gz(name, data):
    with gzip.open(os.path.join(OUT, name), "wb", compresslevel=6) as f:
        f.write(data)


def sdf8(mask, rng=8.0):
    """布尔图 → 有符号距离场 u8（128 = 边、里面更大、±rng 米），边先抹圆（1 米格的锯齿就没了）"""
    f = cv2.GaussianBlur(mask.astype(np.float32), (0, 0), 1.1)
    up = (cv2.resize(f, (N * 4, N * 4), interpolation=cv2.INTER_CUBIC) > 0.5).astype(np.uint8)
    sd = (cv2.distanceTransform(up, cv2.DIST_L2, 5) - cv2.distanceTransform(1 - up, cv2.DIST_L2, 5)) / 4.0
    sd = sd.reshape(N, 4, N, 4).mean(axis=(1, 3))
    return np.clip(np.round(128 + sd / rng * 127), 1, 255).astype(np.uint8)


def u16(h):
    return np.clip(np.round((np.asarray(h, np.float64) + H_OFF) * 100.0), 1, 65535).astype("<u2")


# ================================================================ 读数据

def area():
    fwd = C.utm(54)
    e, n = fwd(*CENTER)
    return C.Area("tokyo_tower", "日本 东京 东京铁塔一带", fwd, int(e) - HALF, int(n) + HALF, CENTER, "UTM 54N")


def load():
    meta = json.load(open(os.path.join(SRC, "meta.json"), encoding="utf-8"))
    enc = meta["terrain_height_16bit.png"]
    m = re.search(r"=\s*(-?[\d.]+)\s*\+\s*像素值\s*/\s*65535\s*×\s*([\d.]+)", enc)
    lo, rng = float(m.group(1)), float(m.group(2))
    t = np.fromfile(os.path.join(SRC, "terrain_height.r16"), dtype="<u2").reshape(N, N).astype(np.float32) / 65535.0 * rng + lo
    b = np.fromfile(os.path.join(SRC, "building_height.r16"), dtype="<u2").reshape(N, N).astype(np.float32) / 10.0
    lu = np.array(Image.open(os.path.join(SRC, "landuse.png")))
    return meta, t, b, lu


class Terrain:
    """核心：1025² 顶点（x = -512..512 整米）；外圈：16 米格"""

    def __init__(self, t_px):
        k = np.arange(N + 1, dtype=np.float32) - 0.5
        mx, my = np.meshgrid(k, k)
        self.core = cv2.remap(cv2.GaussianBlur(t_px, (0, 0), 0.7), mx, my, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)
        fn = int(2 * FAR_R / FAR_S) + 1
        xs = -FAR_R + np.arange(fn) * FAR_S
        X, Z = np.meshgrid(xs, xs)
        F = np.full((fn, fn), np.nan, np.float64)
        ins = (np.abs(X) <= HALF) & (np.abs(Z) <= HALF)
        F[ins] = self.core[(Z[ins] + HALF).astype(int), (X[ins] + HALF).astype(int)]
        filled = C.fill_holes(F)
        # 核心外：先外推，越远越往「东京低地 + 西边台地」的缓起伏靠（台地在西 / 北西，低地在东）
        d_out = np.maximum(np.abs(X), np.abs(Z)) - HALF
        rng = np.random.default_rng(7)
        noise = cv2.GaussianBlur(rng.standard_normal((fn, fn)).astype(np.float32), (0, 0), 14) * 70.0
        base = 14.0 - X / 260.0 + noise
        base = np.clip(base, 2.5, 32.0)
        w = np.clip(d_out / 900.0, 0.0, 1.0)
        w = w * w * (3 - 2 * w)
        H = np.where(ins, F, filled * (1 - w) + base * w)
        H = np.where(ins, H, cv2.GaussianBlur(H.astype(np.float32), (0, 0), 1.6))
        # 东京湾：岸线 x = shore(z)，往东 80 米降到海面下 4 米
        sh = shore(Z)
        sea = np.clip((X - sh) / 80.0, 0.0, 1.0)
        H = np.where(ins, H, H * (1 - sea) + (-4.0) * sea)
        H[ins] = F[ins]
        self.far = H.astype(np.float32)
        self.fn = fn
        self.fx0 = -FAR_R

    def at(self, x, z):
        if -HALF <= x <= HALF and -HALF <= z <= HALF:
            u, v = x + HALF, z + HALF
            i, j = min(int(u), N - 1), min(int(v), N - 1)
            fu, fv = u - i, v - j
            c = self.core
            return float((c[j, i] * (1 - fu) + c[j, i + 1] * fu) * (1 - fv) + (c[j + 1, i] * (1 - fu) + c[j + 1, i + 1] * fu) * fv)
        u = min(max((x - self.fx0) / FAR_S, 0.0), self.fn - 1.001)
        v = min(max((z - self.fx0) / FAR_S, 0.0), self.fn - 1.001)
        i, j = int(u), int(v)
        fu, fv = u - i, v - j
        c = self.far
        return float((c[j, i] * (1 - fu) + c[j, i + 1] * fu) * (1 - fv) + (c[j + 1, i] * (1 - fu) + c[j + 1, i + 1] * fu) * fv)


def shore(z):
    """东京湾岸线（竹芝 / 日之出 / 芝浦一带，粗略）：x 随 z 往北变大"""
    return 1760.0 - 0.42 * np.asarray(z, np.float64) + 40.0 * np.sin(np.asarray(z, np.float64) / 230.0)


# ================================================================ 地形网格

def normals(h, step):
    gx = np.zeros_like(h)
    gz_ = np.zeros_like(h)
    gx[:, 1:-1] = (h[:, 2:] - h[:, :-2]) / (2 * step)
    gz_[1:-1, :] = (h[2:, :] - h[:-2, :]) / (2 * step)
    n = np.stack([-gx, np.ones_like(h), -gz_], axis=-1)
    return n / np.linalg.norm(n, axis=-1, keepdims=True)


def grid_tiles(H, step, x0, z0, tile_cells, cell_keep=None, lower=0.0):
    """顶点高度 H[(nz+1), (nx+1)] → [(pos, nrm, idx)] 每 tile_cells 格一块；cell_keep[j, i] = False 的格不出"""
    nz, nx = H.shape[0] - 1, H.shape[1] - 1
    nrm = normals(H, step)
    out = []
    for tj in range(0, nz, tile_cells):
        for ti in range(0, nx, tile_cells):
            j1, i1 = min(tj + tile_cells, nz), min(ti + tile_cells, nx)
            keep = np.ones((j1 - tj, i1 - ti), bool) if cell_keep is None else cell_keep[tj:j1, ti:i1]
            if not keep.any():
                continue
            w = i1 - ti + 1
            xs = x0 + np.arange(ti, i1 + 1) * step
            zs = z0 + np.arange(tj, j1 + 1) * step
            X, Z = np.meshgrid(xs, zs)
            P = np.stack([X, H[tj:j1 + 1, ti:i1 + 1] - lower, Z], axis=-1).reshape(-1, 3).astype(np.float32)
            Nn = nrm[tj:j1 + 1, ti:i1 + 1].reshape(-1, 3).astype(np.float32)
            jj, ii = np.nonzero(keep)
            a = jj * w + ii
            b, c = a + 1, a + w
            d = c + 1
            idx = np.stack([a, b, c, b, d, c], axis=1).reshape(-1).astype(np.uint32)
            # 只留用到的顶点
            used = np.unique(idx)
            remap = np.full(len(P), -1, np.int64)
            remap[used] = np.arange(len(used))
            out.append((P[used], Nn[used], remap[idx].astype(np.uint32)))
    return out


def write_tiles(name, tiles):
    with gzip.open(os.path.join(OUT, name), "wb", compresslevel=6) as f:
        f.write(struct.pack("<I", len(tiles)))
        for P, Nn, I in tiles:
            f.write(struct.pack("<iiII", 0, 0, len(P), len(I)))
            f.write(P.tobytes())
            f.write(Nn.tobytes())
            f.write(I.tobytes())
    return sum(len(t[2]) // 3 for t in tiles)


# ================================================================ 多边形

def area2(r):
    s = 0.0
    for i in range(len(r)):
        x0, z0 = r[i]
        x1, z1 = r[(i + 1) % len(r)]
        s += x0 * z1 - x1 * z0
    return 0.5 * s


def clean_ring(pts):
    out = []
    for p in pts:
        if not out or math.dist(p, out[-1]) > 0.08:
            out.append(p)
    if len(out) > 1 and math.dist(out[0], out[-1]) < 0.08:
        out.pop()
    changed = True
    while changed and len(out) > 3:
        changed = False
        for i in range(len(out)):
            a, b, c = out[i - 1], out[i], out[(i + 1) % len(out)]
            ab = (b[0] - a[0], b[1] - a[1])
            bc = (c[0] - b[0], c[1] - b[1])
            la, lb = math.hypot(*ab), math.hypot(*bc)
            if la < 0.08 or lb < 0.08 or abs(ab[0] * bc[1] - ab[1] * bc[0]) < 0.012 * la * lb and ab[0] * bc[0] + ab[1] * bc[1] > 0:
                out.pop(i)
                changed = True
                break
    return out if len(out) >= 3 and abs(area2(out)) > 2.0 else None


def _seg_x(p1, p2, q1, q2):
    """两条线段严格相交（不算端点相碰）"""
    def orient(a, b, c):
        return (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
    d1, d2 = orient(q1, q2, p1), orient(q1, q2, p2)
    d3, d4 = orient(p1, p2, q1), orient(p1, p2, q2)
    return d1 * d2 < -1e-9 and d3 * d4 < -1e-9


def _bridge(poly, hole):
    mi = max(range(len(hole)), key=lambda k: hole[k][0])
    M = hole[mi]
    best, bd = None, 1e18
    edges = [(poly[k], poly[(k + 1) % len(poly)]) for k in range(len(poly))] + [(hole[k], hole[(k + 1) % len(hole)]) for k in range(len(hole))]
    for pi, P in enumerate(poly):
        d = (P[0] - M[0]) ** 2 + (P[1] - M[1]) ** 2
        if d >= bd:
            continue
        if any(_seg_x(M, P, a, b) for a, b in edges if a != P and b != P and a != M and b != M):
            continue
        best, bd = pi, d
    if best is None:
        return poly
    return poly[:best + 1] + hole[mi:] + hole[:mi] + [hole[mi], poly[best]] + poly[best + 1:]


def _in_tri(p, a, b, c):
    def s(p1, p2, p3):
        return (p1[0] - p3[0]) * (p2[1] - p3[1]) - (p2[0] - p3[0]) * (p1[1] - p3[1])
    d1, d2, d3 = s(p, a, b), s(p, b, c), s(p, c, a)
    neg = d1 < -1e-9 or d2 < -1e-9 or d3 < -1e-9
    pos = d1 > 1e-9 or d2 > 1e-9 or d3 > 1e-9
    return not (neg and pos)


def triangulate(outer, holes):
    """耳切（带洞先搭桥）→ 三角形顶点列表 [(a, b, c)]，顶点是 (x, z)"""
    poly = list(outer) if area2(outer) > 0 else list(outer[::-1])
    hs = [list(h) if area2(h) < 0 else list(h[::-1]) for h in holes]
    hs.sort(key=lambda h: -max(p[0] for p in h))
    for h in hs:
        poly = _bridge(poly, h)
    tris = []
    idx = list(range(len(poly)))
    guard = 0
    while len(idx) > 3 and guard < 20000:
        guard += 1
        found = False
        n = len(idx)
        for k in range(n):
            ia, ib, ic = idx[k - 1], idx[k], idx[(k + 1) % n]
            a, b, c = poly[ia], poly[ib], poly[ic]
            cr = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
            if cr <= 1e-9:
                continue
            ok = True
            for j in idx:
                if j in (ia, ib, ic):
                    continue
                q = poly[j]
                if q == a or q == b or q == c:
                    continue
                if _in_tri(q, a, b, c):
                    ok = False
                    break
            if ok:
                tris.append((a, b, c))
                idx.pop(k)
                found = True
                break
        if not found:
            # 退化（自相交）：剩下的扇形兜底
            for k in range(1, len(idx) - 1):
                tris.append((poly[idx[0]], poly[idx[k]], poly[idx[k + 1]]))
            idx = []
            break
    if len(idx) == 3:
        tris.append(tuple(poly[j] for j in idx))
    return tris


# ================================================================ 楼

def load_buildings(A, T, t_px, b_px):
    """→ [dict(outer, holes, h, src, name)]（关卡坐标），铁塔中心 / 朝向"""
    import glob
    plat = []
    tower = None
    for path in sorted(glob.glob(os.path.join(RAW, "plateau", "*.json.gz"))):
        with gzip.open(path, "rt", encoding="utf-8") as f:
            doc = json.load(f)
        for b in doc["buildings"]:
            h = b["h"] or b["lod1"]
            if not h or not b["outer"]:
                continue
            outer = [[(x - HALF, y - HALF) for x, y in (A.to_px(la, lo) for la, lo in r)] for r in b["outer"]]
            inner = [[(x - HALF, y - HALF) for x, y in (A.to_px(la, lo) for la, lo in r)] for r in b["inner"]]
            if b["h"] and b["h"] > 300 and abs(np.mean([p[0] for p in outer[0]]) - 77) < 25 and abs(np.mean([p[1] for p in outer[0]]) + 9) < 25:
                tower = outer[0]
                continue
            if b["h"] and b["lod1"] and b["h"] - b["lod1"] > 15 and b["h"] > 1.5 * b["lod1"]:
                h = b["lod1"]
            plat.append({"outer": outer[0], "holes": inner, "h": float(h), "src": "plateau", "name": ""})
    # PLATEAU 的覆盖（4× 超采样）：OSM 的楼大半落在这里面就不要
    cov = np.zeros((N * 4, N * 4), np.uint8)
    for b in plat:
        pts = np.round((np.array(b["outer"]) + HALF) * 4 * 16).astype(np.int32)
        cv2.fillPoly(cov, [pts], 1, shift=4)
    cov = cov.reshape(N, 4, N, 4).sum(axis=(1, 3)) / 16.0
    els = C.load_osm(A)
    rs = C.Rasterizer(A)
    osm = []
    foot = None
    names = {}
    for el in els:
        t = el.get("tags", {})
        if "building" not in t or t.get("building") in ("roof", "canopy", "no", "construction") or t.get("location") == "underground":
            continue
        try:
            if int(t.get("layer", "0")) < 0:
                continue
        except ValueError:
            pass
        poly = rs.polygon_of(el)
        if not poly or not poly[0]:
            continue
        outer = [(x - HALF, y - HALF) for x, y in poly[0][0]]
        holes = [[(x - HALF, y - HALF) for x, y in r] for r in poly[1]]
        xs = np.array([p[0] for p in outer]) + HALF
        ys = np.array([p[1] for p in outer]) + HALF
        if xs.max() < 0 or ys.max() < 0 or xs.min() > N or ys.min() > N:
            continue
        name = t.get("name", "")
        if name == "東京タワー":
            foot = {"outer": outer, "holes": [], "h": 21.0, "src": "osm", "name": "Foot Town"}
            continue
        # OSM 把铁塔拆成一节节 3D 部件（展望台、塔身段，带 min_height）、Foot Town 也有第二份：塔脚 55 米以内的都不要（塔是程序化的）
        if C.number(t.get("min_height", "0") or "0") or (np.mean(xs) - HALF - 81.0) ** 2 + (np.mean(ys) - HALF + 1.4) ** 2 < 55.0 ** 2:
            continue
        m = np.zeros((N, N), np.uint8)
        cv2.fillPoly(m, [np.round(np.stack([xs, ys], 1) * 16).astype(np.int32)], 1, shift=4)
        sel = m > 0
        if sel.sum() < 12:
            continue
        if cov[sel].mean() > 0.3:
            if name:
                names[name] = (float(np.mean(xs) - HALF), float(np.mean(ys) - HALF))
            continue
        h = C.number(t.get("height", "")) if t.get("height") else None
        if not h and t.get("building:levels"):
            lv = C.number(t["building:levels"])
            h = lv * 3.3 + 1.0 if lv else None
        if not h:
            vals = b_px[sel & (cov < 0.3)]
            vals = vals[vals > 0]
            h = float(np.median(vals)) if len(vals) else 10.0
        osm.append({"outer": outer, "holes": holes, "h": float(h), "src": "osm", "name": name})
    blds = plat + osm + ([foot] if foot else [])
    return blds, tower, names


def style_of(b, rnd):
    h = b["h"]
    if b["name"] == "Foot Town":
        return ST_FOOT
    if b.get("mori"):
        return ST_MORI
    if b.get("temple"):
        return ST_TEMPLE
    if "style" in b:
        return b["style"]
    if h >= 90:
        return rnd.choice((ST_GLASS_B, ST_GLASS_B, ST_GLASS_V, ST_GLASS_S))
    if h >= 28:
        return rnd.choice((ST_OFF_W, ST_OFF_B, ST_OFF_G, ST_GLASS_S))
    return rnd.choice((ST_RES_W, ST_RES_W, ST_RES_T, ST_RES_P, ST_OFF_W))


def build_buildings(blds, T, tiles, solid, rnd):
    """每栋：墙（按段拉伸，环可收分）+ 屋顶（耳切）+ 高楼顶红灯；碰撞画进 solid（1 米格，4× 超采样过半）"""
    stats = {"楼": 0, "三角形": 0, "带洞": 0, "退化": 0}
    for bid, b in enumerate(blds):
        outer = clean_ring(b["outer"])
        if outer is None:
            continue
        holes = [r for r in (clean_ring(h) for h in b["holes"]) if r is not None]
        if area2(outer) < 0:
            outer = outer[::-1]
        # 地面：轮廓里 1 米格的地形（中位数当楼的地坪、最低点往下 0.6 米当墙脚）
        xs = np.array([p[0] for p in outer])
        zs = np.array([p[1] for p in outer])
        i0, i1 = max(int(xs.min() + HALF), 0), min(int(xs.max() + HALF) + 1, N)
        j0, j1 = max(int(zs.min() + HALF), 0), min(int(zs.max() + HALF) + 1, N)
        if i1 <= i0 or j1 <= j0:
            continue
        sub = np.zeros((j1 - j0, i1 - i0), np.uint8)
        pts = np.round((np.stack([xs + HALF - i0, zs + HALF - j0], 1)) * 16).astype(np.int32)
        cv2.fillPoly(sub, [pts], 1, shift=4)
        for hr in holes:
            hp = np.round((np.array(hr) + HALF - np.array([i0, j0])) * 16).astype(np.int32)
            cv2.fillPoly(sub, [hp], 0, shift=4)
        tv = T.core[j0:j1, i0:i1]
        g_vals = tv[sub > 0] if (sub > 0).any() else np.array([T.at(float(xs.mean()), float(zs.mean()))])
        g_ref = float(np.median(g_vals))
        g_min = min(float(g_vals.min()), min(T.at(x, z) for x, z in outer))
        base_y = g_min - 0.6
        h = b["h"]
        roof_y = g_ref + h
        style = style_of(b, rnd)
        cx, cz = float(xs.mean()), float(zs.mean())
        kx, kz = int(math.floor((cx + HALF) / TILE)), int(math.floor((cz + HALF) / TILE))
        m = tiles.setdefault((kx, kz), Mesh())
        code = lambda k: (float(k * 32 + style + 256 * (bid % 4096)), float(h))
        temple = style == ST_TEMPLE
        eave_y = g_ref + max(h * 0.48, 4.5) if temple else roof_y
        # 收分：环 = [(y, 缩放)]
        rings = b.get("rings") or [(base_y, 1.0), (eave_y, 1.0)]
        rings = [(base_y if k == 0 else (g_ref + y if y is not None else roof_y), s) for k, (y, s) in enumerate(rings)] if b.get("rings") else rings
        for ring in [outer] + holes:
            hole = ring is not outer
            per = 0.0
            for k in range(len(ring)):
                p, q = ring[k], ring[(k + 1) % len(ring)]
                el = math.dist(p, q)
                dx, dz = (q[0] - p[0]) / el, (q[1] - p[1]) / el
                n_out = (dz, 0.0, -dx)          # 外环逆时针（x-z 面积为正）：外法线在右手边
                if hole:
                    # 内院的墙朝洞里：洞环逆时针时洞在左手边
                    n_out = (-dz, 0.0, dx) if area2(ring) > 0 else (dz, 0.0, -dx)
                for (y0, s0), (y1, s1) in zip(rings[:-1], rings[1:]):
                    def at(pt, s, y):
                        return (cx + (pt[0] - cx) * s, y, cz + (pt[1] - cz) * s)
                    a, bb = at(p, s0, y0), at(q, s0, y0)
                    c, d = at(q, s1, y1), at(p, s1, y1)
                    if s0 != s1:
                        nn = v_norm(v_cross(v_sub(bb, a), v_sub(d, a)))
                        if v_dot(nn, n_out) < 0:
                            nn = v_mul(nn, -1)
                    else:
                        nn = n_out
                    m.quad(a, bb, c, d, nn, ((per, y0 - g_ref), (per + el, y0 - g_ref), (per + el, y1 - g_ref), (per, y1 - g_ref)), code(K_WALL))
                per += el
        # 屋顶（顶环的缩放）
        s_top = rings[-1][1]
        try:
            tris = triangulate(outer, holes)
        except Exception:
            tris = []
            stats["退化"] += 1
        if holes:
            stats["带洞"] += 1
        flat_y = eave_y if temple else roof_y
        for a, bb, c in tris:
            pa = (cx + (a[0] - cx) * s_top, flat_y, cz + (a[1] - cz) * s_top)
            pb = (cx + (bb[0] - cx) * s_top, flat_y, cz + (bb[1] - cz) * s_top)
            pc = (cx + (c[0] - cx) * s_top, flat_y, cz + (c[1] - cz) * s_top)
            m.tri(pa, pb, pc, (0.0, 1.0, 0.0), (pa[0], pa[2]), (pb[0], pb[2]), (pc[0], pc[2]), code(K_ROOF))
        hip = temple_roof(m, outer, eave_y, roof_y, code(K_ROOF)) if temple else None
        # 高楼：屋顶四个极点放红色航空障碍灯；150 米以上再加一圈顶冠亮带
        if h > 55:
            top = [(cx + (p[0] - cx) * s_top, cz + (p[1] - cz) * s_top) for p in outer]
            ext = {min(top, key=lambda p: p[0]), max(top, key=lambda p: p[0]), min(top, key=lambda p: p[1]), max(top, key=lambda p: p[1])}
            for px_, pz_ in ext:
                ix, iz = cx - px_, cz - pz_
                il = math.hypot(ix, iz) or 1.0
                c = (px_ + ix / il * 0.9, roof_y + 0.45, pz_ + iz / il * 0.9)
                m.box(c, (0.45, 0.45, 0.45), code(K_REDLIGHT))
        # 碰撞：1 米格过半
        big = np.zeros(((j1 - j0) * 4, (i1 - i0) * 4), np.uint8)
        pts4 = np.round((np.stack([xs + HALF - i0, zs + HALF - j0], 1)) * 4 * 16).astype(np.int32)
        cv2.fillPoly(big, [pts4], 1, shift=4)
        for hr in holes:
            hp = np.round((np.array(hr) + HALF - np.array([i0, j0])) * 4 * 16).astype(np.int32)
            cv2.fillPoly(big, [hp], 0, shift=4)
        c4 = big.reshape(j1 - j0, 4, i1 - i0, 4).sum(axis=(1, 3)) >= 8
        reg = solid[j0:j1, i0:i1]
        if hip is not None:
            gx_, gz_ = np.meshgrid(np.arange(i0, i1) + 0.5 - HALF, np.arange(j0, j1) + 0.5 - HALF)
            reg[c4] = np.fmax(reg[c4], hip(gx_, gz_)[c4])
        else:
            reg[c4] = np.fmax(reg[c4], roof_y)
        b["rt"] = {"outer": outer, "holes": holes, "g": g_ref, "roof": roof_y, "style": style, "bid": bid}
        stats["楼"] += 1
    return stats


TEMPLE_NAMES = ["大殿", "安国殿", "光摂殿", "三解脱門", "経蔵", "黒門", "圓光大師堂", "大納骨堂", "慈雲閣",
                "旧台徳院霊廟惣門", "貞恭庵", "西向聖観世音菩薩", "真浄寺", "光明寺", "専光寺", "一乗寺", "大養寺", "熊野神社", "八幡神社"]


def temple_roof(m, outer, eave_y, ridge_y, u2, ov=1.8):
    """寺庙：轮廓的最小外接矩形 + 出檐 ov 米，四坡顶（屋脊顺长边）+ 檐下底板 + 檐口封边。返回 f(x, z) → 屋面高（碰撞用）
    轮廓不够方（回廊那种 U 形 / L 形，填不满外接矩形的 80%）：不盖四坡顶（会把院子也盖上），平顶 + 每条边一圈出檐的斜檐"""
    (rcx, rcz), (rw, rl), ang = cv2.minAreaRect(np.array(outer, np.float32))
    if abs(area2(outer)) < 0.8 * rw * rl:
        return eave_skirt(m, outer, eave_y, u2, ov)
    a = math.radians(ang)
    ux, uz = math.cos(a), math.sin(a)
    if rw < rl:
        rw, rl = rl, rw
        ux, uz = -uz, ux
    vx, vz = -uz, ux
    A, B = rw * 0.5 + ov, rl * 0.5 + ov
    R = max(A - B, 0.0)
    rise = ridge_y - eave_y

    def P(u, v, y):
        return (rcx + ux * u + vx * v, y, rcz + uz * u + vz * v)
    e = [P(A, B, eave_y), P(-A, B, eave_y), P(-A, -B, eave_y), P(A, -B, eave_y)]
    r0, r1 = P(R, 0.0, ridge_y), P(-R, 0.0, ridge_y)

    def up_n(p0, p1, p2):
        n = v_norm(v_cross(v_sub(p1, p0), v_sub(p2, p0)))
        return n if n[1] >= 0 else v_mul(n, -1)
    sl = math.hypot(B, rise)
    # 长边两坡（梯形）：UV.x = 沿檐口的米数（画瓦垄），UV.y = 离檐口的坡长
    for ea, eb, ra, rb in ((e[0], e[1], r0, r1), (e[2], e[3], r1, r0)):
        n = up_n(ea, eb, rb)
        m.quad(ea, eb, rb, ra, n, ((0, 0), (2 * A, 0), (2 * A - (A - R), sl), (A - R, sl)), u2)
    # 短边两坡（三角）
    for ea, eb, rr in ((e[1], e[2], r1), (e[3], e[0], r0)):
        n = up_n(ea, eb, rr)
        m.tri(ea, eb, rr, n, (0, 0), (2 * B, 0), (B, math.hypot(A - R, rise)), u2)
    # 檐下底板（朝下）+ 檐口封边（0.7 米高，朝外）
    lo = eave_y - 0.7
    m.quad(e[0], e[1], e[2], e[3], (0.0, -1.0, 0.0), ((0, -1), (1, -1), (1, -1), (0, -1)), u2)
    for k in range(4):
        p0, p1 = e[k], e[(k + 1) % 4]
        mx, mz = (p0[0] + p1[0]) * 0.5 - rcx, (p0[2] + p1[2]) * 0.5 - rcz
        ml = math.hypot(mx, mz) or 1.0
        m.quad((p0[0], lo, p0[2]), (p1[0], lo, p1[2]), p1, p0, (mx / ml, 0.0, mz / ml), ((0, -1), (1, -1), (1, -1), (0, -1)), u2)

    def hgt(x, z):
        du, dv = x - rcx, z - rcz
        u = np.abs(du * ux + dv * uz)
        v = np.abs(du * vx + dv * vz)
        return eave_y + rise * np.clip(np.minimum(B - v, A - u) / B, 0.0, 1.0)
    return hgt


def eave_skirt(m, outer, eave_y, u2, ov=1.6, lift=1.3):
    """每条外墙边一条斜檐：外沿 ov 米、比檐口低 0.3，里沿贴墙、比檐口高 lift；底下一块朝下的檐底。碰撞 = 檐口高"""
    ring = outer if area2(outer) > 0 else outer[::-1]
    for k in range(len(ring)):
        p, q = ring[k], ring[(k + 1) % len(ring)]
        el = math.dist(p, q)
        if el < 0.5:
            continue
        dx, dz = (q[0] - p[0]) / el, (q[1] - p[1]) / el
        nx, nz = dz, -dx
        a = (p[0] + nx * ov - dx * ov * 0.5, eave_y - 0.3, p[1] + nz * ov - dz * ov * 0.5)
        b = (q[0] + nx * ov + dx * ov * 0.5, eave_y - 0.3, q[1] + nz * ov + dz * ov * 0.5)
        c = (q[0] - nx * 0.6, eave_y + lift, q[1] - nz * 0.6)
        d = (p[0] - nx * 0.6, eave_y + lift, p[1] - nz * 0.6)
        n = v_norm(v_cross(v_sub(b, a), v_sub(d, a)))
        if n[1] < 0:
            n = v_mul(n, -1)
        m.quad(a, b, c, d, n, ((0, 0), (el, 0), (el, ov), (0, ov)), u2)
        a2, b2 = (a[0], eave_y - 0.32, a[2]), (b[0], eave_y - 0.32, b[2])
        m.quad(a2, b2, (q[0], eave_y - 0.32, q[1]), (p[0], eave_y - 0.32, p[1]), (0.0, -1.0, 0.0),
               ((0, -1), (1, -1), (1, -1), (0, -1)), u2)
    return lambda x, z: np.full(np.shape(x), eave_y + 0.4, np.float32)


# ================================================================ 东京铁塔

# 塔身四角主柱中心线的半宽（米）：塔脚间距 88 米 → 44；越往上越收
PROF_Y = [0, 12, 25, 40, 55, 80, 110, 145, 160, 200, 225, 250, 262, 280, 292]
PROF_W = [44, 39.5, 34.8, 30.2, 26.6, 22.6, 18.8, 15.2, 13.8, 10.2, 8.0, 5.6, 4.6, 2.9, 1.9]
ARCH_TOP = 55.0            # 塔脚间大拱的顶 = 塔身起点
MAIN_DECK = (143.0, 160.0)
TOP_DECK = (246.0, 255.0)
TOWER_H = 332.9
LATTICE_TOP = 292.0


def tw(y):
    return float(np.interp(y, PROF_Y, PROF_W))


def tleg(y):
    """角柱自己的截面宽（格构柱）"""
    return 0.25 * tw(y) + 0.9


def tower_frame(T, tower_poly):
    pts = np.array(tower_poly, np.float32)
    (cx, cz), (w, h), ang = cv2.minAreaRect(pts)
    th = math.radians(ang)
    return {"x": float(cx), "z": float(cz), "ang": th, "y0": T.at(float(cx), float(cz))}


def build_tower(fr):
    """格构塔（局部坐标 u, v 横、y 竖，最后转到世界）。返回 Mesh（UV2.x = 种类）"""
    m = Mesh()
    ca, sa = math.cos(fr["ang"]), math.sin(fr["ang"])
    ox, oy, oz = fr["x"], fr["y0"] - 0.3, fr["z"]

    def W(u, y, v):
        return (ox + u * ca - v * sa, oy + y, oz + u * sa + v * ca)

    def bar(p, q, t, kind=T_MEMBER):
        m.bar(W(*p), W(*q), t, (float(kind), 0.0))

    corners = [(1, 1), (-1, 1), (-1, -1), (1, -1)]
    # ---- 层高：大拱顶往上按面宽收，往下（塔脚）6 段
    levels = [0.0, 9.0, 18.0, 27.0, 36.0, 45.5, ARCH_TOP]
    y = ARCH_TOP
    while y < LATTICE_TOP - 0.5:
        step = min(max(0.55 * 2 * tw(y), 4.5), 15.0)
        for a, b in (MAIN_DECK, TOP_DECK):     # 展望台上下边对齐层
            if y < a < y + step:
                step = a - y
            if y < b < y + step:
                step = b - y
        y = min(y + step, LATTICE_TOP)
        levels.append(y)

    def leg_c(y, cu, cv):
        w = tw(y)
        return (cu * w, cv * w)

    # ---- 四根角柱：每根 4 根弦杆 + 横缀 + 每面之字斜缀
    for cu, cv in corners:
        for k in range(len(levels) - 1):
            y0, y1 = levels[k], levels[k + 1]
            sub = 2 if y1 - y0 > 7 else 1
            for s in range(sub):
                ya = y0 + (y1 - y0) * s / sub
                yb = y0 + (y1 - y0) * (s + 1) / sub
                la, lb = tleg(ya) * 0.5, tleg(yb) * 0.5
                ca_, cb_ = leg_c(ya, cu, cv), leg_c(yb, cu, cv)
                ch_t = max(0.22 + 0.016 * tw(ya), 0.3)
                quad_a = [(ca_[0] + du * la, ca_[1] + dv * la) for du, dv in corners]
                quad_b = [(cb_[0] + du * lb, cb_[1] + dv * lb) for du, dv in corners]
                for q in range(4):
                    bar((quad_a[q][0], ya, quad_a[q][1]), (quad_b[q][0], yb, quad_b[q][1]), ch_t)
                    # 这一面的之字斜缀
                    r = (q + 1) % 4
                    if (k + s) % 2 == 0:
                        bar((quad_a[q][0], ya, quad_a[q][1]), (quad_b[r][0], yb, quad_b[r][1]), ch_t * 0.45)
                    else:
                        bar((quad_a[r][0], ya, quad_a[r][1]), (quad_b[q][0], yb, quad_b[q][1]), ch_t * 0.45)
                    bar((quad_b[q][0], yb, quad_b[q][1]), (quad_b[r][0], yb, quad_b[r][1]), ch_t * 0.5)
    # ---- 塔身四个面：每层一道横梁 + 交叉斜撑（再加一道中间的竖杆、两半各一组小交叉）
    faces = [((1, 1), (-1, 1)), ((-1, 1), (-1, -1)), ((-1, -1), (1, -1)), ((1, -1), (1, 1))]
    for k in range(len(levels) - 1):
        y0, y1 = levels[k], levels[k + 1]
        if y1 <= ARCH_TOP + 0.01:
            continue
        for (au, av), (bu, bv) in faces:
            a0, b0 = leg_c(y0, au, av), leg_c(y0, bu, bv)
            a1, b1 = leg_c(y1, au, av), leg_c(y1, bu, bv)
            t = max(0.25 + 0.02 * tw(y0), 0.3)
            P = lambda c, y: (c[0], y, c[1])
            bar(P(a1, y1), P(b1, y1), t * 1.2)
            bar(P(a0, y0), P(b1, y1), t * 0.8)
            bar(P(b0, y0), P(a1, y1), t * 0.8)
            if tw(y0) > 7.0:
                m0 = ((a0[0] + b0[0]) / 2, (a0[1] + b0[1]) / 2)
                m1 = ((a1[0] + b1[0]) / 2, (a1[1] + b1[1]) / 2)
                mid = ((y0 + y1) / 2)
                mm = ((m0[0] + m1[0]) / 2, (m0[1] + m1[1]) / 2)
                bar(P(m0, y0), P(m1, y1), t * 0.55)
                # 中腰横杆
                aa = ((a0[0] + a1[0]) / 2, (a0[1] + a1[1]) / 2)
                bb = ((b0[0] + b1[0]) / 2, (b0[1] + b1[1]) / 2)
                bar(P(aa, mid), P(bb, mid), t * 0.45)
                for c0, c1 in ((a0, m1), (m0, a1), (m0, b1), (b0, m1)):
                    bar(P(c0, y0), P(c1, y1), t * 0.32)
                _ = mm
    # ---- 塔脚之间的大拱：外弧 + 内弧，两弧之间之字缀条；拱顶上到 ARCH_TOP 是三角形的拱肩
    for (au, av), (bu, bv) in faces:
        n_seg = 16
        pts_o, pts_i = [], []
        for s in range(n_seg + 1):
            f = s / n_seg
            # 拱脚起在角柱内侧 8 米高，拱顶 ARCH_TOP - 1
            yb = 8.0
            ang = math.pi * f
            yo = yb + (ARCH_TOP - 1.0 - yb) * math.sin(ang)
            yi = yo - (2.6 + 1.4 * (1 - math.sin(ang)))
            ca_, cb_ = leg_c(yo, au, av), leg_c(yo, bu, bv)
            inset = tleg(yo) * 0.5
            dirx, dirz = cb_[0] - ca_[0], cb_[1] - ca_[1]
            ln = math.hypot(dirx, dirz)
            pa = (ca_[0] + dirx / ln * inset, ca_[1] + dirz / ln * inset)
            pb = (cb_[0] - dirx / ln * inset, cb_[1] - dirz / ln * inset)
            px = pa[0] + (pb[0] - pa[0]) * f
            pz = pa[1] + (pb[1] - pa[1]) * f
            pts_o.append((px, yo, pz))
            ca2, cb2 = leg_c(yi, au, av), leg_c(yi, bu, bv)
            pa2 = (ca2[0] + dirx / ln * inset, ca2[1] + dirz / ln * inset)
            pb2 = (cb2[0] - dirx / ln * inset, cb2[1] - dirz / ln * inset)
            pts_i.append((pa2[0] + (pb2[0] - pa2[0]) * f, yi, pa2[1] + (pb2[1] - pa2[1]) * f))
        for s in range(n_seg):
            bar(pts_o[s], pts_o[s + 1], 0.75)
            bar(pts_i[s], pts_i[s + 1], 0.6)
            bar(pts_o[s], pts_i[s + 1] if s % 2 == 0 else pts_i[s], 0.35)
            bar(pts_i[s], pts_o[s + 1] if s % 2 == 0 else pts_i[s + 1], 0.35)
            # 拱肩：拱上到塔身底梁的竖杆
            if 0 < s < n_seg and s % 2 == 0:
                top = (pts_o[s][0], ARCH_TOP, pts_o[s][2])
                if ARCH_TOP - pts_o[s][1] > 1.5:
                    bar(pts_o[s], top, 0.4)
        # 拱顶上那道底梁
        a1, b1 = leg_c(ARCH_TOP, au, av), leg_c(ARCH_TOP, bu, bv)
        bar((a1[0], ARCH_TOP, a1[1]), (b1[0], ARCH_TOP, b1[1]), 1.0)
    # ---- 大展望台（两层，切角方块）+ 顶层展望台
    for (ya, yb), half, chamfer, glass in ((MAIN_DECK, tw(152) + 5.5, 5.0, ((145.0, 149.2), (151.2, 156.0))),
                                         (TOP_DECK, tw(250) + 2.6, 2.4, ((247.6, 252.4),))):
        ring = [(half - chamfer, half), (-half + chamfer, half), (-half, half - chamfer), (-half, -half + chamfer),
                (-half + chamfer, -half), (half - chamfer, -half), (half, -half + chamfer), (half, half - chamfer)]
        # 竖向分段：玻璃带 / 墙
        cuts = sorted({ya, yb} | {g for gg in glass for g in gg})
        per = 0.0
        for k in range(len(ring)):
            p, q = ring[k], ring[(k + 1) % len(ring)]
            el = math.dist(p, q)
            n_out = v_norm(((p[0] + q[0]) / 2, 0.0, (p[1] + q[1]) / 2))
            nw = (n_out[0] * ca - n_out[2] * sa, 0.0, n_out[0] * sa + n_out[2] * ca)
            for y0, y1 in zip(cuts[:-1], cuts[1:]):
                kind = T_DECK_GLASS if any(g0 <= y0 and y1 <= g1 for g0, g1 in glass) else T_DECK_WALL
                a, b, c, d = W(p[0], y0, p[1]), W(q[0], y0, q[1]), W(q[0], y1, q[1]), W(p[0], y1, p[1])
                m.quad(a, b, c, d, nw, ((per, y0), (per + el, y0), (per + el, y1), (per, y1)), (float(kind), 0.0))
            per += el
        cen = W(0, yb, 0)
        cen0 = W(0, ya, 0)
        for k in range(len(ring)):
            p, q = ring[k], ring[(k + 1) % len(ring)]
            m.tri(cen, W(p[0], yb, p[1]), W(q[0], yb, q[1]), (0.0, 1.0, 0.0), u2=(float(T_DECK_ROOF), 0.0))
            m.tri(cen0, W(p[0], ya, p[1]), W(q[0], ya, q[1]), (0.0, -1.0, 0.0), u2=(float(T_DECK_ROOF), 0.0))
        # 展望台檐口一圈红灯
        for k in range(len(ring)):
            p = ring[k]
            m.box(W(p[0] * 1.01, yb + 0.4, p[1] * 1.01), (0.45, 0.45, 0.45), (float(T_RED), 0.0))
    # ---- 天线：格构到 LATTICE_TOP，上面是一根收细的杆，带红白段（着色器按高度分）
    m.bar(W(0, LATTICE_TOP - 4.0, 0), W(0, 312.0, 0), 1.5, (float(T_ANTENNA), 0.0))
    m.bar(W(0, 312.0, 0), W(0, TOWER_H - 1.0, 0), 0.8, (float(T_ANTENNA), 0.0))
    m.bar(W(0, TOWER_H - 1.0, 0), W(0, TOWER_H, 0), 0.35, (float(T_ANTENNA), 0.0))
    for yl in (LATTICE_TOP, 312.0, TOWER_H - 0.6):
        m.box(W(0, yl, 0), (1.0, 0.5, 1.0), (float(T_RED), 0.0))
    return m


def tower_solids(fr, solid, slab_b, slab_t):
    """铁塔的碰撞：每个 1 米格沿 y 取样「在不在实体里」，从地面连着的那段当实心柱、上面的当板（底 → 顶）"""
    ca, sa = math.cos(fr["ang"]), math.sin(fr["ang"])
    y0 = fr["y0"]
    R = int(tw(0) + tleg(0)) + 3
    ys = np.arange(0.0, TOWER_H + 0.5, 1.0)
    W_ = np.array([tw(y) for y in ys])
    L_ = np.array([tleg(y) * 0.5 for y in ys])
    deck_m = tw(152) + 5.5
    deck_t = tw(250) + 2.6
    for j in range(int(fr["z"]) - R, int(fr["z"]) + R + 1):
        for i in range(int(fr["x"]) - R, int(fr["x"]) + R + 1):
            if not (-HALF <= i < HALF and -HALF <= j < HALF):
                continue
            dx, dz = i + 0.5 - fr["x"], j + 0.5 - fr["z"]
            u = dx * ca + dz * sa
            v = -dx * sa + dz * ca
            d = max(abs(u), abs(v))
            shaft = (ys >= ARCH_TOP) & (d <= W_ + L_) & (ys <= LATTICE_TOP)
            legs = (ys < ARCH_TOP) & (np.abs(np.abs(u) - W_) <= L_) & (np.abs(np.abs(v) - W_) <= L_)
            # 拱：面上（离某个面的平面 1.5 米以内）、拱弧以上
            face = (np.abs(d - W_) <= 1.6) & (ys < ARCH_TOP) & (ys >= ARCH_TOP - 6.0)
            deck = ((ys >= MAIN_DECK[0]) & (ys <= MAIN_DECK[1]) & (d <= deck_m)) | ((ys >= TOP_DECK[0]) & (ys <= TOP_DECK[1]) & (d <= deck_t))
            ant = (ys >= LATTICE_TOP) & (d <= 1.2)
            occ = shaft | legs | face | deck | ant
            if not occ.any():
                continue
            k = np.nonzero(occ)[0]
            jj, ii = j + HALF, i + HALF
            if k[0] == 0:
                run = 0
                while run + 1 < len(ys) and occ[run + 1]:
                    run += 1
                solid[jj, ii] = np.fmax(solid[jj, ii], y0 + ys[run])
                rest = k[k > run + 1]
            else:
                rest = k
            if len(rest):
                bot, top = y0 + ys[rest[0]] - 0.5, y0 + ys[rest[-1]]
                if np.isnan(slab_t[jj, ii]) or top > slab_t[jj, ii]:
                    slab_b[jj, ii], slab_t[jj, ii] = bot, top


# ================================================================ 首都高

def smooth1d(a, sigma):
    k = max(int(sigma * 3), 1)
    ker = np.exp(-0.5 * (np.arange(-k, k + 1) / sigma) ** 2)
    ker /= ker.sum()
    return np.convolve(np.pad(np.asarray(a, np.float64), k, mode="edge"), ker, mode="valid")


def build_highway(A, T, tiles, solid, slab_b, slab_t):
    els = C.load_osm(A)
    rs = C.Rasterizer(A)
    ways = []
    for el in els:
        t = el.get("tags", {})
        if el["type"] != "way" or t.get("highway") not in ("motorway", "motorway_link") or t.get("bridge") != "yes":
            continue
        pts = [(x - HALF, y - HALF) for x, y in rs.points(el.get("geometry", []))]
        if len(pts) < 2:
            continue
        try:
            layer = int(t.get("layer", "1"))
        except ValueError:
            layer = 1
        lanes = C.number(t.get("lanes", "")) or (2 if t["highway"] == "motorway" else 1)
        ways.append({"pts": pts, "layer": layer, "lanes": lanes, "link": t["highway"] == "motorway_link", "name": t.get("name", "")})
    clear = {1: 8.0, 2: 12.0, 3: 17.0}
    key = lambda p: (round(p[0] * 2), round(p[1] * 2))
    nodes = {}
    for w in ways:
        for end in (w["pts"][0], w["pts"][-1]):
            nodes.setdefault(key(end), []).append(clear.get(w["layer"], 12.0))
    stats = {"段": 0, "桥墩": 0, "灯": 0}
    rnd = random.Random(5)
    for w in ways:
        # 重采样 3 米
        src = w["pts"]
        cum = [0.0]
        for a, b in zip(src[:-1], src[1:]):
            cum.append(cum[-1] + math.dist(a, b))
        L = cum[-1]
        if L < 6:
            continue
        ns = max(int(L / 3.0), 2)
        ss = np.linspace(0, L, ns + 1)
        P = np.array([np.interp(ss, cum, [p[0] for p in src]), np.interp(ss, cum, [p[1] for p in src])]).T
        # 只要核心附近的
        if np.all((np.abs(P[:, 0]) > 620) | (np.abs(P[:, 1]) > 620)):
            continue
        tg = np.gradient(P, axis=0)
        tg = np.stack([smooth1d(tg[:, 0], 2.0), smooth1d(tg[:, 1], 2.0)], 1)
        tg /= np.linalg.norm(tg, axis=1, keepdims=True) + 1e-9
        terr = np.array([T.at(float(x), float(z)) for x, z in P])
        k = max(int(30 / 3), 1)
        ker = np.exp(-0.5 * (np.arange(-3 * k, 3 * k + 1) / k) ** 2)
        ker /= ker.sum()
        pad = np.pad(terr, 3 * k, mode="edge")
        terr_s = np.convolve(pad, ker, mode="valid")
        cm = clear.get(w["layer"], 12.0)
        c0 = nodes[key(src[0])]
        c1 = nodes[key(src[-1])]
        n0 = sum(c0) / len(c0) if (len(c0) > 1 or not w["link"]) else 0.4
        n1 = sum(c1) / len(c1) if (len(c1) > 1 or not w["link"]) else 0.4
        R = min(90.0, L / 2)
        cl = np.array([lerp(n0, cm, sstep(0, R, s)) if s < L / 2 else lerp(n1, cm, sstep(0, R, L - s)) for s in ss])
        Y = terr_s + cl
        width = w["lanes"] * 3.5 + 2.6
        hw = width / 2
        th = 1.9
        kx, kz = int(math.floor((float(P[:, 0].mean()) + HALF) / TILE)), int(math.floor((float(P[:, 1].mean()) + HALF) / TILE))
        m = tiles.setdefault((kx, kz), Mesh())
        for i in range(len(P) - 1):
            a, b = P[i], P[i + 1]
            ta, tb = tg[i], tg[i + 1]
            la, lb = (-ta[1], ta[0]), (-tb[1], tb[0])      # 左手边（x-z 面里转 90°）
            ya, yb = float(Y[i]), float(Y[i + 1])
            sa_, sb_ = float(ss[i]), float(ss[i + 1])
            def pt(c, l, off, y):
                return (float(c[0] + l[0] * off), y, float(c[1] + l[1] * off))
            # 桥面
            m.quad(pt(a, la, -hw, ya), pt(b, lb, -hw, yb), pt(b, lb, hw, yb), pt(a, la, hw, ya), (0.0, 1.0, 0.0),
                   ((sa_, -hw), (sb_, -hw), (sb_, hw), (sa_, hw)), (float(K_DECK * 32 + int(w["lanes"])), width))
            # 底
            m.quad(pt(a, la, -hw, ya - th), pt(b, lb, -hw, yb - th), pt(b, lb, hw, yb - th), pt(a, la, hw, ya - th), (0.0, -1.0, 0.0),
                   ((sa_, 0), (sb_, 0), (sb_, 1), (sa_, 1)), (float(C_FASCIA), 0.0))
            for side in (-1, 1):
                nl = (la[0] * side, 0.0, la[1] * side)
                o = hw * side
                # 侧面（桥面板）
                m.quad(pt(a, la, o, ya - th), pt(b, lb, o, yb - th), pt(b, lb, o, yb + 1.1), pt(a, la, o, ya + 1.1), nl,
                       ((sa_, -th), (sb_, -th), (sb_, 1.1), (sa_, 1.1)), (float(C_FASCIA), 0.0))
                # 防撞墙内侧 + 顶
                oi = o - 0.4 * side
                m.quad(pt(a, la, oi, ya), pt(b, lb, oi, yb), pt(b, lb, oi, yb + 1.1), pt(a, la, oi, ya + 1.1), (-nl[0], 0.0, -nl[2]),
                       ((sa_, 0), (sb_, 0), (sb_, 1.1), (sa_, 1.1)), (float(C_PARAPET), 0.0))
                m.quad(pt(a, la, oi, ya + 1.1), pt(b, lb, oi, yb + 1.1), pt(b, lb, o, yb + 1.1), pt(a, la, o, ya + 1.1), (0.0, 1.0, 0.0),
                       ((sa_, 0), (sb_, 0), (sb_, 0.4), (sa_, 0.4)), (float(C_PARAPET), 0.0))
            stats["段"] += 1
        # 灯杆：36 米一根，左右交替；灯头钠灯橙
        s = 9.0
        side = 1
        while s < L - 4:
            c = np.array([np.interp(s, ss, P[:, 0]), np.interp(s, ss, P[:, 1])])
            t_ = np.array([np.interp(s, ss, tg[:, 0]), np.interp(s, ss, tg[:, 1])])
            l_ = np.array([-t_[1], t_[0]]) * side
            y = float(np.interp(s, ss, Y))
            base = c + l_ * (hw - 0.2)
            m.bar((float(base[0]), y + 1.1, float(base[1])), (float(base[0]), y + 9.5, float(base[1])), 0.22, (float(C_PARAPET), 0.0))
            arm = base - l_ * 2.2
            m.bar((float(base[0]), y + 9.5, float(base[1])), (float(arm[0]), y + 9.6, float(arm[1])), 0.18, (float(C_PARAPET), 0.0))
            m.box((float(arm[0]), y + 9.45, float(arm[1])), (0.42, 0.14, 0.42), (float(C_LAMP), 0.0))
            stats["灯"] += 1
            s += 36.0
            side = -side
        # 桥墩：30 米一个，净空够才立
        s = 15.0
        while s < L - 6:
            c = np.array([np.interp(s, ss, P[:, 0]), np.interp(s, ss, P[:, 1])])
            y = float(np.interp(s, ss, Y))
            g = T.at(float(c[0]), float(c[1]))
            if y - th - g > 3.0:
                t_ = np.array([np.interp(s, ss, tg[:, 0]), np.interp(s, ss, tg[:, 1])])
                ang = (float(t_[0]), 0.0, float(t_[1]))
                axes = (ang, (0.0, 1.0, 0.0), (-ang[2], 0.0, ang[0]))
                hy = (y - th - (g - 1.0)) / 2
                m.box((float(c[0]), g - 1.0 + hy, float(c[1])), (1.3, hy, min(hw * 0.55, 3.2)), (float(C_PIER), 0.0), axes)
                # 碰撞：桥墩当实心柱
                for dj in range(-2, 3):
                    for di in range(-2, 3):
                        ii, jj = int(c[0] + HALF) + di, int(c[1] + HALF) + dj
                        if 0 <= ii < N and 0 <= jj < N:
                            solid[jj, ii] = np.fmax(solid[jj, ii], y - th)
                stats["桥墩"] += 1
            s += 30.0
        # 碰撞：桥面板（1 米格）
        mask = np.zeros((N, N), np.uint8)
        ytop = np.full((N, N), np.nan, np.float32)
        for i in range(len(P) - 1):
            a, b = P[i], P[i + 1]
            ta, tb = tg[i], tg[i + 1]
            la, lb = np.array([-ta[1], ta[0]]), np.array([-tb[1], tb[0]])
            q = np.array([a - la * hw, b - lb * hw, b + lb * hw, a + la * hw]) + HALF
            mask[:] = 0
            cv2.fillPoly(mask, [np.round(q * 16).astype(np.int32)], 1, shift=4)
            sel = mask > 0
            ytop[sel] = np.fmax(ytop[sel], max(float(Y[i]), float(Y[i + 1])))
        sel = ~np.isnan(ytop)
        cur = slab_t[sel]
        better = np.isnan(cur) | (ytop[sel] > cur)
        idx = np.nonzero(sel)
        bj, bi = idx[0][better], idx[1][better]
        slab_t[bj, bi] = ytop[bj, bi]
        slab_b[bj, bi] = ytop[bj, bi] - th
        _ = rnd
    return stats


# ================================================================ 夜景地面光、路灯、树

def stamp(acc, x, y, r, col, k):
    """acc[H, W, 3] 上以像素 (x, y) 为中心叠一个高斯光斑（半径 r 像素）"""
    R = int(r * 2.2) + 1
    x0, x1 = max(int(x) - R, 0), min(int(x) + R + 1, acc.shape[1])
    y0, y1 = max(int(y) - R, 0), min(int(y) + R + 1, acc.shape[0])
    if x1 <= x0 or y1 <= y0:
        return
    yy, xx = np.mgrid[y0:y1, x0:x1]
    g = np.exp(-(((xx + 0.5 - x) ** 2 + (yy + 0.5 - y) ** 2) / (r * r))) * k
    acc[y0:y1, x0:x1] += g[..., None] * np.array(col, np.float32)


def poisson_pick(cands, r, rng, limit=None):
    order = rng.permutation(len(cands))
    cell = r / math.sqrt(2)
    grid = {}
    out = []
    for o in order:
        x, y = cands[o]
        gx, gy = int(x / cell), int(y / cell)
        ok = True
        for dy in (-2, -1, 0, 1, 2):
            for dx in (-2, -1, 0, 1, 2):
                q = grid.get((gx + dx, gy + dy))
                if q and (q[0] - x) ** 2 + (q[1] - y) ** 2 < r * r:
                    ok = False
                    break
            if not ok:
                break
        if ok:
            grid[(gx, gy)] = (x, y)
            out.append((x, y))
            if limit and len(out) >= limit:
                break
    return out


def night_light(lu, bmask, blds_mask_h, fr, rng, plaza, zone, spill, boss):
    road = (lu == 3) | (lu == 5)
    bld = bmask
    acc = np.zeros((N, N, 3), np.float32)
    # 路灯：路边一格的人行道 / 空地上，20 米一盏
    near = cv2.dilate(road.astype(np.uint8), np.ones((5, 5), np.uint8)) > 0
    side = near & ~road & ~bld & (lu != 1) & (lu != 7)
    ys, xs = np.nonzero(side)
    cands = list(zip(xs + 0.5, ys + 0.5))
    lamps = poisson_pick(cands, 26.0, rng)
    # 广场：沿边一圈路灯（离边 2~4 米、36 米一盏），当中留空好打架
    din = cv2.distanceTransform(np.pad(plaza.astype(np.uint8), 1)[1:-1, 1:-1], cv2.DIST_L2, 5)
    ys, xs = np.nonzero((din > 2) & (din < 4) & ~bld & ~road)
    taken = np.array(lamps) if lamps else np.zeros((0, 2))
    for x, y in poisson_pick(list(zip(xs + 0.5, ys + 0.5)), 36.0, rng):
        if len(taken) == 0 or np.min(np.hypot(taken[:, 0] - x, taken[:, 1] - y)) > 24.0:
            lamps.append((x, y))
    # 铁塔 Boss 场：里头不立灯杆，场边一圈（15 度一盏，灯头朝里），两个街口不放
    bx, bz, br = boss["x"] + HALF, boss["z"] + HALF, boss["r"]
    lamps = [(x, y) for x, y in lamps if math.hypot(x - bx, y - bz) > br + 6.0]
    ring = []
    for k in range(24):
        a = math.tau * k / 24
        if all(RL.ang_diff(a, g) > 0.16 for g in boss["gates"]):
            ring.append((bx + math.cos(a) * (br - 1.0), bz + math.sin(a) * (br - 1.0)))
    dist_road = cv2.distanceTransform((~road).astype(np.uint8), cv2.DIST_L2, 5)
    out_l = []
    for x, y in lamps + ring:
        warm = rng.random() < 0.7
        col = (1.0, 0.74, 0.42) if warm else (0.72, 0.84, 1.0)
        stamp(acc, x, y, 7.5, col, 0.85)
        stamp(acc, x, y, 2.5, col, 0.6)
        # 灯头朝路
        ix, iy = int(x), int(y)
        gx = float(dist_road[iy, min(ix + 1, N - 1)] - dist_road[iy, max(ix - 1, 0)])
        gy = float(dist_road[min(iy + 1, N - 1), ix] - dist_road[max(iy - 1, 0), ix])
        ang = math.atan2(-gy, -gx)
        if math.hypot(x - bx, y - bz) < br:
            ang = math.atan2(bz - y, bx - x)
        out_l.append((x - HALF, y - HALF, ang, 0 if warm else 1))
    # 店面溢光：低楼贴路的那面，按楼随机一个颜色
    shop = np.zeros((N, N, 3), np.float32)
    lab_n, lab = cv2.connectedComponents((bld & (blds_mask_h < 45)).astype(np.uint8), connectivity=4)
    pal = np.array([(1.0, 0.70, 0.40), (1.0, 0.45, 0.72), (0.40, 0.86, 1.0), (0.95, 0.92, 1.0), (1.0, 0.86, 0.5)], np.float32)
    pick = rng.integers(0, len(pal), lab_n)
    on = rng.random(lab_n) < 0.62
    on[0] = False
    cmap = np.where(on[lab][..., None], pal[pick][lab], 0.0).astype(np.float32)
    for c in range(3):
        shop[..., c] = cv2.dilate(cmap[..., c], np.ones((7, 7), np.uint8))
    shop[bld] = 0
    shop *= (near | road | zone)[..., None]
    shop = cv2.GaussianBlur(shop, (0, 0), 2.2) * 0.75
    acc += shop
    # 铁塔脚下：橙色泛光（塔底是 Boss 场，正中压暗，别跟招式的预警圈抢；亮的是四条塔脚根上）
    stamp(acc, fr["x"] + HALF, fr["z"] + HALF, 66.0, (1.0, 0.42, 0.22), 0.30)
    for su, sv in ((1, 1), (-1, 1), (-1, -1), (1, -1)):
        ca, sa = math.cos(fr["ang"]), math.sin(fr["ang"])
        stamp(acc, fr["x"] + HALF + (su * ca - sv * sa) * 44.0, fr["z"] + HALF + (su * sa + sv * ca) * 44.0, 19.0, (1.0, 0.45, 0.20), 0.65)
    for x, z, r, col, k in spill:
        stamp(acc, x + HALF, z + HALF, r, col, k)
    acc = np.clip(acc / 1.25, 0, 1)
    return (acc * 255).astype(np.uint8), out_l


def pick_trees(lu, solid, slab_t, T, rng):
    bld = ~np.isnan(solid) | ~np.isnan(slab_t)
    out = []
    for cls, r, sc in ((7, 5.2, (1.0, 1.55)), (2, 15.0, (0.8, 1.25))):
        m = (lu == cls) & ~bld
        m = cv2.erode(m.astype(np.uint8), np.ones((3, 3), np.uint8)) > 0
        ys, xs = np.nonzero(m)
        cands = list(zip(xs + rng.random(len(xs)), ys + rng.random(len(ys))))
        for x, y in poisson_pick(cands, r, rng):
            wx, wz = x - HALF, y - HALF
            out.append((wx, T.at(wx, wz), wz, float(rng.uniform(*sc)), float(rng.uniform(0, math.tau))))
    return out


# ================================================================ 远处的城

def build_filler(T, rnd):
    tiles = {}
    n_b = 0
    occupied = []

    def add_box(cx, cz, w, d, h, ang, style, crown=False):
        nonlocal n_b
        ca, sa = math.cos(ang), math.sin(ang)
        cs = [(cx + u * ca - v * sa, cz + u * sa + v * ca) for u, v in ((w / 2, d / 2), (-w / 2, d / 2), (-w / 2, -d / 2), (w / 2, -d / 2))]
        g = min(T.at(x, z) for x, z in cs)
        g_ref = T.at(cx, cz)
        if g_ref < SEA_Y + 0.5:
            return
        base, roof = g - 1.0, g_ref + h
        kx, kz = int(math.floor(cx / 512.0)), int(math.floor(cz / 512.0))
        m = tiles.setdefault((kx, kz), Mesh())
        bid = rnd.randrange(4096)
        code = lambda k: (float(k * 32 + style + 256 * bid), float(h))
        if area2(cs) < 0:
            cs = cs[::-1]
        per = 0.0
        for k in range(4):
            p, q = cs[k], cs[(k + 1) % 4]
            el = math.dist(p, q)
            dx, dz = (q[0] - p[0]) / el, (q[1] - p[1]) / el
            m.quad((p[0], base, p[1]), (q[0], base, q[1]), (q[0], roof, q[1]), (p[0], roof, p[1]), (dz, 0.0, -dx),
                   ((per, base - g_ref), (per + el, base - g_ref), (per + el, h), (per, h)), code(K_WALL))
            per += el
        r0, r1, r2, r3 = [(x, roof, z) for x, z in cs]
        m.quad(r0, r1, r2, r3, (0.0, 1.0, 0.0), tuple((x, z) for x, z in cs), code(K_ROOF))
        if h > 75:
            for x, z in cs[::2] if h < 140 else cs:
                ix, iz = cx - x, cz - z
                il = math.hypot(ix, iz)
                m.box((x + ix / il * 1.0, roof + 0.6, z + iz / il * 1.0), (0.7, 0.6, 0.7), code(K_REDLIGHT))
        if crown:
            m.box((cx, roof + 2.5, cz), (w * 0.32, 2.5, d * 0.32), code(K_PLAIN))
        occupied.append((cx, cz, max(w, d)))
        n_b += 1

    # 超高层地标
    for name, x, z, h, w, d in FAR_TOWERS:
        add_box(x, z, w, d, h, math.radians(rnd.uniform(-20, 20)), rnd.choice((ST_GLASS_B, ST_GLASS_V, ST_GLASS_S)), crown=True)
    # 高楼簇
    for cx, cz, r, n, h0, h1 in CLUSTERS:
        for _ in range(n):
            a = rnd.uniform(0, math.tau)
            rr = r * math.sqrt(rnd.random())
            x, z = cx + math.cos(a) * rr, cz + math.sin(a) * rr
            if max(abs(x), abs(z)) < 600 or any(math.hypot(x - ox, z - oz) < (os_ + 40) * 0.7 for ox, oz, os_ in occupied):
                continue
            add_box(x, z, rnd.uniform(30, 52), rnd.uniform(28, 46), rnd.uniform(h0, h1), math.radians(rnd.uniform(-30, 30)),
                    rnd.choice((ST_GLASS_B, ST_GLASS_V, ST_GLASS_S, ST_OFF_B)))
    # 一般的街区：64 米一格（1.8 公里外 96 米），格里放 1~3 栋
    for cell, r0, r1 in ((64.0, 540.0, 1800.0), (96.0, 1800.0, FAR_R - 100)):
        k0 = int(-r1 / cell)
        for gj in range(k0, -k0 + 1):
            for gi in range(k0, -k0 + 1):
                cx, cz = (gi + 0.5) * cell, (gj + 0.5) * cell
                dch = max(abs(cx), abs(cz))
                if dch < r0 + cell * 0.5 or dch > r1:
                    continue
                if cx > float(shore(cz)) - 40:
                    continue
                if rnd.random() < 0.12:
                    continue
                dist_ang = math.radians(((int(cx // 450) * 37 + int(cz // 450) * 61) % 5 - 2) * 11.0)
                nb = rnd.choice((1, 2, 2, 3))
                for _ in range(nb):
                    w = rnd.uniform(14, cell * 0.62)
                    d = rnd.uniform(14, cell * 0.62)
                    x = cx + rnd.uniform(-1, 1) * (cell - w) * 0.35
                    z = cz + rnd.uniform(-1, 1) * (cell - d) * 0.35
                    if any(math.hypot(x - ox, z - oz) < (os_ + max(w, d)) * 0.5 for ox, oz, os_ in occupied[-6:]):
                        continue
                    if any(math.hypot(x - ox, z - oz) < os_ * 0.75 for ox, oz, os_ in occupied[:60]):
                        continue
                    h = min(8.0 + math.exp(rnd.gauss(2.75, 0.55)), 95.0)
                    if rnd.random() < 0.03:
                        h = rnd.uniform(70, 130)
                    st = (rnd.choice((ST_RES_W, ST_RES_T, ST_RES_P, ST_OFF_W)) if h < 28 else
                          rnd.choice((ST_OFF_W, ST_OFF_B, ST_OFF_G, ST_GLASS_S)) if h < 90 else rnd.choice((ST_GLASS_B, ST_GLASS_V)))
                    add_box(x, z, w, d, h, dist_ang + math.radians(rnd.uniform(-4, 4)), st)
    return [(kx, kz, m) for (kx, kz), m in tiles.items()], n_b


# ================================================================ 主流程

def boss_meta(bo, solid, bmask, seen):
    """铁塔 Boss 场的数据（关卡 / 自检 / 以后接破坏用）：ring = 场边的楼（楼号、整米的占地、地坪和屋顶海拔）"""
    k = np.arange(N) + 0.5 - HALF
    X, Z = np.meshgrid(k, k)
    d = np.hypot(X - bo["x"], Z - bo["z"])
    inn = d < bo["r"]
    near = float(d[bmask].min())
    print("Boss 场：半径 %.0f 米，里头被占的格子 %.1f%%（塔脚 / 掩体）、走得到 %.1f%%；最近的楼离塔心 %.1f 米；场边新楼 %d 栋（里圈 %d、外圈 %d）" % (
        bo["r"], (inn & ~np.isnan(solid)).sum() / inn.sum() * 100, (inn & seen).sum() / inn.sum() * 100, near,
        len(bo["ring"]), sum(r["row"] == 0 for r in bo["ring"]), sum(r["row"] == 1 for r in bo["ring"])), flush=True)
    out = {q: bo[q] for q in ("x", "z", "y", "r", "clear", "flat", "ang", "gates")}
    out["nearest_bldg"] = near
    out["ring"] = [dict({q: r[q] for q in ("row", "x0", "z0", "x1", "z1")}, base=r["b"]["rt"]["g"], top=r["b"]["rt"]["roof"], bid=r["b"]["rt"]["bid"]) for r in bo["ring"]]
    return out


def main():
    os.makedirs(OUT, exist_ok=True)
    for f_ in os.listdir(OUT):
        if f_.endswith((".gz", ".bin", ".json")):
            os.remove(os.path.join(OUT, f_))
    A = area()
    meta_src, t_px, b_px, lu = load()
    print("读数据：地形 %.1f ~ %.1f 米" % (t_px.min(), t_px.max()), flush=True)
    T = Terrain(t_px)
    rnd = random.Random(20261211)
    rng = np.random.default_rng(20261211)

    # ---- 楼
    blds, tower_poly, osm_names = load_buildings(A, T, t_px, b_px)
    # 麻布台之丘森 JP 塔：顶上收圆
    for b in blds:
        cx = np.mean([p[0] for p in b["outer"]])
        cz = np.mean([p[1] for p in b["outer"]])
        if b["h"] > 290 and abs(cx - (163 - HALF)) < 40 and abs(cz - (254 - HALF)) < 40:
            h = b["h"]
            b["mori"] = True
            b["rings"] = [(None, 1.0), (0.70 * h, 1.0), (0.82 * h, 0.985), (0.90 * h, 0.95), (0.955 * h, 0.885), (h, 0.78)]
            b["name"] = "麻布台ヒルズ森JPタワー"
    n_tp = 0
    for nm in TEMPLE_NAMES:
        if nm not in osm_names:
            continue
        px_, pz_ = osm_names[nm]
        for b in blds:
            if b["h"] < 45 and not b.get("mori") and b["name"] != "Foot Town" and \
                    cv2.pointPolygonTest(np.array(b["outer"], np.float32), (float(px_), float(pz_)), False) >= 0:
                b["temple"] = True
                n_tp += 1
                break
    print("楼：PLATEAU + OSM 共 %d 栋（OSM 补 %d、寺社 %d）" % (len(blds), sum(1 for b in blds if b["src"] == "osm"), n_tp), flush=True)
    # ---- 战斗改造：草地清空、街道拓宽、居民房重排（relayout.py）
    fr0 = tower_frame(T, tower_poly)
    RLO = RL.relayout(C, A, T, blds, lu, (fr0["x"], fr0["z"], fr0["ang"]), (ST_RES_W, ST_RES_W, ST_RES_T, ST_RES_P, ST_OFF_W), random.Random(77))
    blds, lu = RLO["blds"], RLO["lu"]
    print("战斗改造：", RLO["stats"], flush=True)
    solid = np.full((N, N), np.nan, np.float32)
    slab_b = np.full((N, N), np.nan, np.float32)
    slab_t = np.full((N, N), np.nan, np.float32)
    btiles = {}
    bst = build_buildings(blds, T, btiles, solid, rnd)
    print("楼网格：", bst, flush=True)
    bh_rel = np.where(np.isnan(solid), 0.0, solid - T.core[:N, :N])
    bmask = ~np.isnan(solid)
    RL.build_props(RLO["props"], T, btiles, solid, Mesh, TILE, {"stair": DE.du2(DE.D_STAIR), "cover": DE.du2(DE.D_COVER)})

    # ---- 铁塔
    fr = tower_frame(T, tower_poly)
    print("铁塔：中心 (%.1f, %.1f) 地面 %.1f 朝向 %.1f°" % (fr["x"], fr["z"], fr["y0"], math.degrees(fr["ang"])), flush=True)
    tm = build_tower(fr)
    nt_t, nv_t, ntri_t = write_meshes("tower_mesh.bin.gz", [(0, 0, tm)])
    tower_solids(fr, solid, slab_b, slab_t)

    # ---- 首都高
    hst = build_highway(A, T, btiles, solid, slab_b, slab_t)
    print("首都高：", hst, flush=True)
    # ---- 精细化：楼的细节、街上的东西、红晶、霓虹（detail.py）
    cx_ = DE.Ctx(T, Mesh, btiles, TILE, solid, bmask, (lu == 3) | (lu == 5), random.Random(9))
    blds = [b for b in blds if "rt" in b]
    for b in blds:
        DE.building(cx_, b)
    DE.street_props(cx_, RLO, RLO["lines"], RL.STREETS_U, RL.STREETS_V)
    ar0 = RLO["arena"]
    DE.crystals(cx_, RLO["plaza"], [(405.0, 128.0, 42.0), (ar0["x"], ar0["z"], 80.0), (fr["x"], fr["z"], RL.BOSS_R + 3.0)], poisson_pick, np.random.default_rng(5))
    inner = RLO["zone"] & ~cv2.dilate(RLO["street_mask"].astype(np.uint8), np.ones((7, 7), np.uint8)).astype(bool) & (lu == 0)
    DE.crystals(cx_, inner, [(ar0["x"], ar0["z"], 50.0)], poisson_pick, np.random.default_rng(6), 34.0, 4, 6, 0.75)
    # 增上寺参道：出生点两边到大殿前的石灯笼
    DE.lanterns(cx_, (424.0, 127.5), (372.0, 122.8), 8.5, 7.4)
    DE.neon(cx_, blds, RLO, (405.0, 128.0), (fr["x"], fr["z"]))
    DE.atlases(OUT)
    nd = write_meshes("detail_mesh.bin.gz", [(kx, kz, m) for (kx, kz), m in sorted(cx_.det.items())])
    nn_ = write_meshes("neon_mesh.bin.gz", [(kx, kz, m) for (kx, kz), m in sorted(cx_.neo.items())])
    print("精细化：", cx_.n, "细节网格 %d 块 %d 三角形、霓虹 %d 块 %d 三角形" % (nd[0], nd[2], nn_[0], nn_[2]), flush=True)
    nt_b, nv_b, ntri_b = write_meshes("bldg_mesh.bin.gz", [(kx, kz, m) for (kx, kz), m in sorted(btiles.items())])

    # ---- 地形
    core_tiles = grid_tiles(T.core[::2, ::2], 2.0, -HALF, -HALF, 64)
    ntri_core = write_tiles("core_mesh.bin.gz", core_tiles)
    gz("core_h.bin.gz", u16(T.core).tobytes())
    fn = T.fn
    xs = -FAR_R + np.arange(fn) * FAR_S
    cxc = (xs[:-1] + xs[1:]) / 2
    CX, CZ = np.meshgrid(cxc, cxc)
    keep = ~((np.abs(CX) < HALF) & (np.abs(CZ) < HALF))
    keep2 = keep.reshape((fn - 1) // 2, 2, (fn - 1) // 2, 2).all(axis=(1, 3))
    far_tiles = grid_tiles(T.far[::2, ::2], FAR_S * 2, -FAR_R, -FAR_R, 25, keep2)
    ntri_far = write_tiles("far_mesh.bin.gz", far_tiles)
    gz("far_h.bin.gz", u16(T.far).tobytes())

    # ---- 地类（核心 1 米 RGBA：R 地类、G 到路边的距离（128 = 路边、±4 米）、B 石板广场的距离场（±8 米）、A 车行路范围）
    # SCN-12：G 先空着，和车道虚线（paint.bin.gz）一起在 meta.json 写好以后由 worlds/tools/road_edge.py 照路的中心线填
    road = (lu == 3) | (lu == 5)
    # 车行路（≥ 6 米宽）和园路分开：开运算留下来的 = 车行路，往外扩 4 米（路缘、盲道也认它）
    k7 = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7))
    car = cv2.morphologyEx(road.astype(np.uint8), cv2.MORPH_OPEN, k7)
    car = cv2.dilate(car, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (9, 9)))
    cls = np.stack([lu.astype(np.uint8), np.zeros((N, N), np.uint8), sdf8(RLO["plaza"]), (cv2.GaussianBlur(car.astype(np.float32), (0, 0), 1.0) * 255).astype(np.uint8)], -1)
    gz("core_cls.bin.gz", np.ascontiguousarray(cls).tobytes())
    # 外圈 16 米格的地类：0 城、1 水
    far_cls = np.zeros((fn - 1, fn - 1), np.uint8)
    far_cls[CX > shore(CZ) + 20] = 1
    gz("far_cls.bin.gz", far_cls.tobytes())

    # ---- 夜景地面光 + 路灯 + 树
    glow, lamps = night_light(lu, bmask, bh_rel, fr, rng, RLO["plaza"], RLO["zone"], cx_.spill, RLO["boss"])
    gz("glow.bin.gz", np.ascontiguousarray(glow).tobytes())
    with open(os.path.join(OUT, "lamps.bin"), "wb") as f:
        arr = []
        for x, z, ang, kind in lamps:
            arr += [x, T.at(x, z), z, ang, float(kind)]
        f.write(struct.pack("<I", len(lamps)) + np.array(arr, np.float32).tobytes())
    trees = pick_trees(lu, solid, slab_t, T, rng)
    with open(os.path.join(OUT, "trees.bin"), "wb") as f:
        f.write(struct.pack("<I", len(trees)) + np.array(trees, np.float32).reshape(-1).tobytes())

    # ---- 远处的城
    ftiles, n_fill = build_filler(T, rnd)
    nt_f, nv_f, ntri_f = write_meshes("filler_mesh.bin.gz", ftiles)

    # ---- 碰撞
    def enc(a):
        return np.where(np.isnan(a), 0, u16(np.nan_to_num(a))).astype("<u2")
    gz("coll.bin.gz", enc(solid).tobytes() + enc(slab_b).tobytes() + enc(slab_t).tobytes())

    # ---- 出生点：增上寺三解脱门和大殿之间的广场，面朝铁塔
    lamp_xz = np.array([(x, z) for x, z, _a, _k in lamps]) if lamps else np.zeros((0, 2))
    tree_xz = np.array([(t[0], t[2]) for t in trees]) if trees else np.zeros((0, 2))

    def far_from(arr, x, z, r):
        return len(arr) == 0 or float(np.min(np.hypot(arr[:, 0] - x, arr[:, 1] - z))) > r

    def open_at(x, z):
        i, j = int(x + HALF), int(z + HALF)
        return 0 <= i < N and 0 <= j < N and np.isnan(solid[max(j - 3, 0):j + 4, max(i - 3, 0):i + 4]).all() and np.isnan(slab_t[j, i])

    def spawn_ok(x, z):
        # 人站的地方和身后 9 米的镜头：都空着，离路灯杆 8 米、树 7 米以外（别一开场镜头就被灯杆 / 树冠挡住）
        f0 = np.array([fr["x"] - x, fr["z"] - z])
        f0 /= max(np.linalg.norm(f0), 1e-6)
        cx_, cz_ = x - f0[0] * 9.0, z - f0[1] * 9.0
        return all(open_at(px, pz) and far_from(lamp_xz, px, pz, 8.0) and far_from(tree_xz, px, pz, 7.0)
                   for px, pz in ((x, z), (cx_, cz_), ((x + cx_) * 0.5, (z + cz_) * 0.5)))
    sx, sz = 405.0, 128.0
    best = None
    for r in range(0, 60, 2):
        for k in range(max(1, r * 3)):
            a = math.tau * k / max(1, r * 3)
            x, z = sx + math.cos(a) * r, sz + math.sin(a) * r
            if spawn_ok(x, z) and lu[int(z + HALF), int(x + HALF)] not in (1, 3, 7):
                best = (x, z)
                break
        if best:
            break
    best = best or (sx, sz)
    f_ = (fr["x"] - best[0], fr["z"] - best[1])
    spawn_yaw = math.atan2(-f_[0], -f_[1])

    landmarks = {}
    for name, (x, y) in {k: (v["x"], v["y"]) for k, v in meta_src["landmarks"].items()}.items():
        landmarks[name] = [float(x + 0.5 - HALF), float(y + 0.5 - HALF)]
    landmarks["増上寺大殿"] = [339.0, 120.0]
    seen = RL.reachable(T, solid, best)
    walk = np.isnan(solid)
    walk[:20] = walk[-20:] = False
    walk[:, :20] = walk[:, -20:] = False
    ar = RLO["arena"]
    sm = RLO["street_mask"] & walk
    print("能走到：全图空地 %.1f%%、战斗街区的街 %.1f%%；街上还压着楼的格子 %.2f%%" % (
        (seen & walk).sum() / walk.sum() * 100, (seen & sm).sum() / sm.sum() * 100,
        (RLO["street_mask"] & bmask).sum() / RLO["street_mask"].sum() * 100), flush=True)
    rel_ = np.where(np.isnan(solid), 0, solid - T.core[:N, :N])
    n_lab, lab_ = cv2.connectedComponents(((rel_ > 4) & seen & RLO["zone"]).astype(np.uint8))
    for st_ in RLO["stairs"]:
        j_, i_ = int(st_["tz"] + st_["rz"] * 3.5 + HALF), int(st_["tx"] + st_["rx"] * 3.5 + HALF)
        st_["ok"] = bool(seen[j_, i_] and abs(float(solid[j_, i_]) - st_["roof"]) < 0.6)
    print("外楼梯 %d 座，算下来走得上屋顶的 %d 座" % (len(RLO["stairs"]), sum(s_["ok"] for s_ in RLO["stairs"])), flush=True)
    print("战斗街区里走楼梯能上去的屋顶：%d 片、%d 平米" % (n_lab - 1, int((lab_ > 0).sum())), flush=True)
    d_open = cv2.distanceTransform((~bmask).astype(np.uint8), cv2.DIST_L2, 5)
    for r_ in (4, 8, 12):
        print("离楼 ≥ %d 米的空地占全图 %.1f%%" % (r_, (d_open >= r_).mean() * 100), flush=True)
    meta = {
        "arena": {"x": ar["x"], "z": ar["z"], "r": ar["r"], "yaw": math.atan2(-(fr["x"] - ar["x"]), -(fr["z"] - ar["z"]))},
        "boss": boss_meta(RLO["boss"], solid, bmask, seen), "streets": RLO["streets"], "stairs": RLO["stairs"], "relayout": RLO["stats"],
        "area": "日本 东京 东京铁塔一带（1 公里）", "h_off": H_OFF, "sea": SEA_Y,
        "core": {"x0": -HALF, "z0": -HALF, "size": N},
        "far": {"x0": -FAR_R, "z0": -FAR_R, "res": FAR_S, "n": fn, "cls_n": fn - 1},
        "tower": {"x": fr["x"], "z": fr["z"], "y0": fr["y0"], "ang": fr["ang"], "height": TOWER_H, "main_deck": list(MAIN_DECK),
                  "top_deck": list(TOP_DECK), "arch_top": ARCH_TOP, "base_half": PROF_W[0],
                  "main_deck_half": tw(152) + 5.5, "top_deck_half": tw(250) + 2.6},
        "spawn": [best[0], T.at(*best), best[1]], "spawn_yaw": spawn_yaw,
        "landmarks": landmarks, "osm_names": osm_names,
        "buildings": bst["楼"], "filler": n_fill, "trees": len(trees), "lamps": len(lamps), "highway": hst,
        "shore": {"a": 1760.0, "b": -0.42, "c": 40.0, "d": 230.0},
        "far_towers": [{"name": n, "x": x, "z": z, "h": h} for n, x, z, h, _, _ in FAR_TOWERS],
        "attribution": meta_src["attribution"],
    }
    # 各平台统一输出行尾，避免相同元数据在打包时出现不同的文件摘要。
    with open(os.path.join(OUT, "meta.json"), "w", encoding="utf-8", newline="\r\n") as f:
        json.dump(meta, f, ensure_ascii=False, indent=1)
    road_edge.tokyo_tower(OUT)
    print("核心地形 %d 三角形、外圈 %d；楼 %d 块 %d 顶点 %d 三角形；铁塔 %d 三角形；远城 %d 栋 %d 三角形；树 %d、路灯 %d" % (
        ntri_core, ntri_far, nt_b, nv_b, ntri_b, ntri_t, n_fill, ntri_f, len(trees), len(lamps)), flush=True)
    print("出生点 (%.1f, %.1f)" % best)
    for f_ in sorted(os.listdir(OUT)):
        print("  %-22s %8.1f KB" % (f_, os.path.getsize(os.path.join(OUT, f_)) / 1024))
    # 预览：碰撞顶 + 板 + 地面光
    top = np.where(np.isnan(solid), T.core[:N, :N], solid)
    top = np.where(np.isnan(slab_t), top, np.fmax(top, slab_t))
    gy, gx = np.gradient(top)
    shade = np.clip(0.55 + (-gx + gy) * 0.08, 0.15, 1.0)
    hcol = np.clip(top / 120.0, 0, 1)
    img = np.stack([shade * (90 + 120 * hcol), shade * (80 + 60 * hcol), shade * (110 + 100 * (1 - hcol))], -1)
    img = img * 0.7 + glow.astype(np.float32) * 0.6
    img[~np.isnan(slab_t)] = img[~np.isnan(slab_t)] * 0.5 + np.array([255, 140, 40]) * 0.5
    Image.fromarray(np.clip(img, 0, 255).astype(np.uint8)).save(os.path.join(PREV, "preview_bake.jpg"), quality=88)


if __name__ == "__main__":
    main()
