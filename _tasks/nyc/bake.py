"""NY-01 纽约曼哈顿中城关卡的烘焙：读 _tasks/worlds/newyork_midtown/（3DEP 1 米地形 + 市政楼高 + OSM 地类），出 content/map_nyc/data/。
用法：python -I -X utf8 _tasks/nyc/bake.py          （在 游戏源码/ 下跑；要 numpy + Pillow + opencv）

坐标（和金门那关不一样，**按曼哈顿街网转正了**）：
- 数据是 UTM 18N、1 米一格、北在上；曼哈顿的街网相对网格北转了约 28.1°（真北 29° 减子午线收敛角，烘焙时从楼的朝向量出来，写进 meta 的 grid_deg）。
- 关卡坐标把街网转正：x = 沿横街往东（east side）、z = 沿大道往下城（downtown），y = 海拔米，1 单位 = 1 米。
  所以 -z 是「上城 / 街网北」，不是真北。楼几乎全是轴对齐的盒子：渲染和碰撞用同一套矩形，严丝合缝。
- 原点 = 1 公里核心区中心（布莱恩特公园东南、第五大道和 39 街一带）。核心区 = [-512, 512]²：
  帝国大厦、布莱恩特公园 + 纽约公共图书馆、中央车站、One Vanderbilt、美国银行大厦、先驱广场都在里面；
  时代广场在西北角外 100 多米、克莱斯勒在东边界外 30 米（都在外圈，照样有专门的塔身，能飞过去）。
- 图像像素 p（= UTM 东距 - e0, n_top - 北距）↔ 关卡 (x, z)：p = O + x·S + z·D，S = (cosθ, sinθ)，D = (-sinθ, cosθ)。

楼：市政 BUILDING 的原始多边形（经纬度 → UTM → 关卡坐标）在 1 米网格里画（4× 超采样按面积过半算），边是直的、相邻楼不留缝；
OSM 补的那 5%（市政没有的）从楼高图最近邻取。每栋 = 一个楼号；楼号 → 屋顶号（地标的收分塔身一层一个屋顶号）。
渲染 = 屋顶矩形（同屋顶号的行程逐行合并）+ 只在高度不同的格子交界处立墙（没有藏在里面的面）；碰撞 = 同一批屋顶矩形当实心盒子。
地标（数据里是整块到顶的板楼，市政只给一个屋顶高）：帝国大厦 / 克莱斯勒 / One Vanderbilt / 美国银行大厦按公开资料的收分和尖顶改形（见 LANDMARKS）。
"""
import gzip
import json
import math
import os
import struct
import sys

import cv2
import numpy as np
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
WORLDS = os.path.join(ROOT, "_tasks", "worlds")
SRC = os.path.join(WORLDS, "newyork_midtown", "out")
RAW = os.path.join(WORLDS, "newyork_midtown", "raw", "city", "nyc_buildings.geojson")
OUT = os.path.join(ROOT, "content", "map_nyc", "data")
N = 3456
CORE = 1024
HALF = CORE // 2
FAR_Q = 4                      # 远景高度格距（米）
H_OFF = 20.0                   # u16 高度编码：(海拔 + 20) × 100
SEA = 0.0
FT = 0.3048
CENTER_LATLON = (40.7540, -73.9840)   # 和 worlds/tools/uscity.py 的窗口中心一致（e0 / n_top 由它定）
# 核心区中心：布莱恩特公园（OSM 轮廓中心）沿街网往东 192 米、往下城 160 米（这样帝国大厦和中央车站都框得进 1024 米）
CORE_FROM_BRYANT = (192.0, 160.0)
BLD_TILE = 768.0               # 楼网格切块（米）
DK_HALF = 768                  # 能拆的范围：楼占地外接框中心在 ±DK_HALF 米以内的楼（DK 通用破坏，scripts/destruct_kit/）
HASH = 16.0                    # 实心盒子哈希格（米）

# 地标收分（公开资料的大致比例，不是数据算的）：tiers = [(占地块宽比例 x, z, 离地高米, 样式)]，第一层是整块地；spire = (起点高, 顶高, 底半径)
LANDMARKS = {
    "Empire State Building": {
        "tiers": [(1.00, 1.00, 25.0, 10), (0.78, 0.80, 85.0, 10), (0.62, 0.72, 105.0, 10), (0.44, 0.66, 320.0, 10),
                  (0.30, 0.50, 330.0, 10), (0.12, 0.24, 373.0, 11)],
        "spire": (373.0, 443.0, 2.2), "note": "5 层裙楼、6 / 21 / 30 层收进、86 层主屋顶约 320 米、系泊塔到 373 米、天线到 443 米"},
    "Chrysler Building": {
        "tiers": [(1.00, 1.00, 62.0, 5), (0.80, 0.80, 75.0, 5), (0.66, 0.66, 95.0, 5), (0.50, 0.50, 240.0, 5),
                  (0.40, 0.40, 252.0, 11), (0.32, 0.32, 262.0, 11), (0.25, 0.25, 271.0, 11), (0.18, 0.18, 279.0, 11), (0.12, 0.12, 285.0, 11)],
        "spire": (285.0, 319.0, 2.6), "note": "白砖塔身、不锈钢冠顶五层收分、尖顶到 319 米"},
    "One Vanderbilt": {
        "tiers": [(1.00, 1.00, 100.0, 7), (0.86, 0.86, 220.0, 7), (0.72, 0.72, 320.0, 7), (0.56, 0.56, 397.0, 7)],
        "spire": (397.0, 427.0, 2.0), "note": "四段收分的玻璃塔、屋顶约 397 米、尖顶到 427 米"},
    "Bank of America Tower": {
        "tiers": [(1.00, 1.00, 70.0, 6), (0.84, 0.84, 200.0, 6), (0.66, 0.66, 255.0, 6)],
        "spire": (255.0, 366.0, 1.8), "note": "屋顶约 255 米、尖顶到 366 米"},
}
# 时代广场的广告屏：OSM「Times Square」点周围这么大范围里、朝街的墙
TSQ_R = 150.0

# 样式（着色器里的调色板下标，见 shaders/nyc/ny_bldg.gdshader 的 pal()）
ST_LIME, ST_SAND, ST_BRICK, ST_BROWN, ST_GRAY, ST_WHITE, ST_GLASS_B, ST_GLASS_T, ST_GLASS_S, ST_TERRA, ST_ESB, ST_STEEL, ST_MINT, ST_PEACH = range(14)
GLASS = (ST_GLASS_B, ST_GLASS_T, ST_GLASS_S)
# 面的种类（UV2.x = 种类 × 32 + 样式 + 256 × 能拆的楼号（0 = 不能拆））
K_WALL, K_ROOF, K_PLAIN, K_BOARD, K_TANK, K_METAL = 0, 1, 2, 4, 5, 6


# ---------------- 坐标 ----------------

def utm18():
    sys.path.insert(0, os.path.join(WORLDS, "tools"))
    import common as c
    return c.utm(18)


class Frame:
    """图像像素坐标 p ↔ 关卡坐标 (x, z)"""

    def __init__(self, theta_deg, origin):
        t = math.radians(theta_deg)
        self.deg = theta_deg
        self.S = np.array([math.cos(t), math.sin(t)])
        self.D = np.array([-math.sin(t), math.cos(t)])
        self.O = np.array(origin, float)

    def to_px(self, x, z):
        x = np.asarray(x, float)
        z = np.asarray(z, float)
        return self.O[0] + x * self.S[0] + z * self.D[0], self.O[1] + x * self.S[1] + z * self.D[1]

    def to_w(self, px, py):
        dx = np.asarray(px, float) - self.O[0]
        dy = np.asarray(py, float) - self.O[1]
        return dx * self.S[0] + dy * self.S[1], dx * self.D[0] + dy * self.D[1]


def sample(img, fr, xs, zs, interp):
    """在关卡坐标点 (xs, zs)（二维数组）取图像值：像素 i 的中心在连续坐标 i + 0.5"""
    px, py = fr.to_px(xs, zs)
    return cv2.remap(img, (px - 0.5).astype(np.float32), (py - 0.5).astype(np.float32), interp, borderMode=cv2.BORDER_REPLICATE)


def grid(x0, z0, nx, nz, step, centers=False):
    o = 0.5 * step if centers else 0.0
    xs = x0 + o + np.arange(nx) * step
    zs = z0 + o + np.arange(nz) * step
    return np.meshgrid(xs, zs)


def inside_px(fr, xs, zs, m=0.0):
    px, py = fr.to_px(xs, zs)
    return (px >= m) & (py >= m) & (px < N - m) & (py < N - m)


# ---------------- 读数据 ----------------

def load():
    meta = json.load(open(os.path.join(SRC, "meta.json"), encoding="utf8"))
    enc = meta["terrain_height_16bit.png"]          # 「海拔米 = -13 + 像素值 / 65535 × 42 …」
    lo = float(enc.split("=")[1].split("+")[0])
    rng = float(enc.split("×")[1].split("（")[0])
    t = np.fromfile(os.path.join(SRC, "terrain_height.r16"), dtype="<u2").reshape(N, N).astype(np.float32) / 65535.0 * rng + lo
    b = np.fromfile(os.path.join(SRC, "building_height.r16"), dtype="<u2").reshape(N, N).astype(np.float32) / 10.0
    lu = np.array(Image.open(os.path.join(SRC, "landuse.png")))
    return meta, t, b, lu


def grid_angle(b):
    """街网转角：大块方正楼（占外接矩形 > 90%）的最小外接矩形朝向，按面积加权平均（24°~33° 之间）"""
    q = np.round(b * 2) / 2
    h, w = q.shape
    g = np.zeros((2 * h - 1, 2 * w - 1), np.uint8)
    g[::2, ::2] = q > 0
    g[::2, 1::2] = (q[:, :-1] == q[:, 1:]) & (q[:, 1:] > 0)
    g[1::2, ::2] = (q[:-1, :] == q[1:, :]) & (q[1:, :] > 0)
    n, lab = cv2.connectedComponents(g, connectivity=4, ltype=cv2.CV_32S)
    lab = lab[::2, ::2]
    ys, xs = np.nonzero(lab)
    ids = lab[ys, xs]
    order = np.argsort(ids, kind="stable")
    starts = np.searchsorted(ids[order], np.arange(1, n + 1))
    angs, wts = [], []
    for k in range(1, n):
        a, e = starts[k - 1], starts[k]
        if e - a < 400:
            continue
        pts = np.stack([xs[order[a:e]], ys[order[a:e]]], 1).astype(np.float32)
        _, (rw, rh), ang = cv2.minAreaRect(pts)
        if (e - a) / max(rw * rh, 1.0) > 0.9 and 24.0 < ang % 90.0 < 33.0:
            angs.append(ang % 90.0)
            wts.append(e - a)
    return float(np.average(angs, weights=wts))


# ---------------- 楼 ----------------

def city_polys(fr, e0, n_top, fwd):
    feats = json.load(open(RAW, encoding="utf8"))["features"]
    out = []
    for ft in feats:
        p = ft["properties"]
        h = float(p.get("height_roof") or 0) * FT
        if h <= 1.0 or (p.get("last_status_type") or "").lower().startswith("demol"):
            continue
        g = ft.get("geometry") or {}
        polys = g["coordinates"] if g.get("type") == "MultiPolygon" else ([g["coordinates"]] if g.get("type") == "Polygon" else [])
        for poly in polys:
            rings = []
            for r in poly:
                pts = []
                for lon, lat in r:
                    e, nn = fwd(lat, lon)
                    pts.append((e - e0, n_top - nn))
                a = np.array(pts)
                x, z = fr.to_w(a[:, 0], a[:, 1])
                rings.append(np.stack([x, z], 1))
            if rings and len(rings[0]) > 2:
                out.append((h, rings, p.get("name") or ""))
    return out


def paint_polys(polys, X0, Z0, W, H):
    """市政多边形按高度从低到高画进 1 米格（后画的高楼盖住交界格）。4× 超采样，子格中心在多边形里的过半才算这一格。
    返回楼号图（int32，0 = 没楼）和每个楼号的离地高、名字"""
    cid = np.zeros((H, W), np.int32)
    hts = [0.0]
    names = [""]
    for h, rings, nm in sorted(polys, key=lambda t: t[0]):
        allp = np.concatenate(rings[:1])
        i0 = int(math.floor(allp[:, 0].min() - X0)) - 1
        j0 = int(math.floor(allp[:, 1].min() - Z0)) - 1
        i1 = int(math.ceil(allp[:, 0].max() - X0)) + 2
        j1 = int(math.ceil(allp[:, 1].max() - Z0)) + 2
        i0, j0 = max(i0, 0), max(j0, 0)
        i1, j1 = min(i1, W), min(j1, H)
        if i1 <= i0 or j1 <= j0:
            continue
        sub = np.zeros(((j1 - j0) * 4, (i1 - i0) * 4), np.uint8)
        for k, r in enumerate(rings):
            pts = np.round((((r - np.array([X0 + i0, Z0 + j0])) * 4.0) - 0.5) * 4.0).astype(np.int32)
            cv2.fillPoly(sub, [pts], 0 if k > 0 else 1, lineType=cv2.LINE_8, shift=2)
        cov = sub.reshape(j1 - j0, 4, i1 - i0, 4).sum(axis=(1, 3)) >= 8
        if not cov.any():
            continue
        k = len(hts)
        hts.append(h)
        names.append(nm)
        view = cid[j0:j1, i0:i1]
        view[cov] = k
    return cid, np.array(hts, np.float32), names


def label_equal(vals, mask):
    """值相同、四连通的块（2× 网格的老办法：格子放在偶数位置，相邻相等才连）"""
    h, w = vals.shape
    g = np.zeros((2 * h - 1, 2 * w - 1), np.uint8)
    g[::2, ::2] = mask
    g[::2, 1::2] = (vals[:, :-1] == vals[:, 1:]) & mask[:, :-1] & mask[:, 1:]
    g[1::2, ::2] = (vals[:-1, :] == vals[1:, :]) & mask[:-1, :] & mask[1:, :]
    n, lab = cv2.connectedComponents(g, connectivity=4, ltype=cv2.CV_32S)
    return n, lab[::2, ::2]


def per_label(lab, vals, n):
    """每个标号的格数、10 分位值（vals 为 float）"""
    flat = lab.ravel()
    sel = flat > 0
    ids = flat[sel]
    v = vals.ravel()[sel]
    order = np.lexsort((v, ids))
    ids_s = ids[order]
    v_s = v[order]
    cnt = np.bincount(ids, minlength=n)
    starts = np.concatenate([[0], np.cumsum(cnt)])
    p10 = np.zeros(n, np.float32)
    nz = np.nonzero(cnt)[0]
    p10[nz] = v_s[starts[nz] + (cnt[nz] * 0.1).astype(np.int64)]
    return cnt, p10


def rects_of(rid, j_lo=0, j_hi=None):
    """同号行程逐行合并成矩形：返回 [i0, j0, i1, j1, rid]（格坐标，右 / 下开）"""
    H, W = rid.shape
    j_hi = H if j_hi is None else j_hi
    out = []
    open_ = {}
    for j in range(j_lo, j_hi + 1):
        cur = {}
        if j < j_hi:
            row = rid[j]
            nz = row != 0
            if nz.any():
                brk = np.nonzero(np.diff(row) != 0)[0] + 1
                st = np.concatenate([[0], brk])
                en = np.concatenate([brk, [W]])
                v = row[st]
                keep = v != 0
                for a, e, r in zip(st[keep].tolist(), en[keep].tolist(), v[keep].tolist()):
                    cur[(a, e, r)] = True
        for key in list(open_.keys()):
            if key not in cur:
                a, e, r = key
                out.append((a, open_[key], e, j, r))
                del open_[key]
        for key in cur:
            if key not in open_:
                open_[key] = j
    return out


# ---------------- 网格（顶点数组） ----------------

class Mesh:
    """攒顶点：pos / nrm / uv / uv2 / idx（numpy 批量加）"""

    def __init__(self):
        self.p, self.n, self.u, self.u2, self.i = [], [], [], [], []
        self.nv = 0

    def quads(self, P, nrm, uv, code, hh):
        """P：(k, 4, 3) 四角绕一圈；nrm：(k, 3)；uv：(k, 4, 2)；code、hh：(k,)。按法线把绕序摆成顺时针正面"""
        k = len(P)
        if k == 0:
            return
        cr = np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0])
        pos_side = (cr * nrm).sum(axis=1) > 0
        b = self.nv + np.arange(k)[:, None] * 4
        ia = np.array([0, 2, 1, 0, 3, 2])
        ib = np.array([0, 1, 2, 0, 2, 3])
        idx = np.where(pos_side[:, None], b + ia[None, :], b + ib[None, :])
        self.p.append(P.reshape(-1, 3).astype(np.float32))
        self.n.append(np.repeat(nrm.astype(np.float32), 4, axis=0))
        self.u.append(uv.reshape(-1, 2).astype(np.float32))
        u2 = np.stack([np.asarray(code, np.float32), np.asarray(hh, np.float32)], 1)
        self.u2.append(np.repeat(u2, 4, axis=0))
        self.i.append(idx.reshape(-1).astype(np.uint32))
        self.nv += k * 4

    def tris(self, P, nrm, uv, code, hh):
        k = len(P)
        if k == 0:
            return
        cr = np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0])
        pos_side = (cr * nrm).sum(axis=1) > 0
        b = self.nv + np.arange(k)[:, None] * 3
        idx = np.where(pos_side[:, None], b + np.array([0, 2, 1])[None, :], b + np.array([0, 1, 2])[None, :])
        self.p.append(P.reshape(-1, 3).astype(np.float32))
        self.n.append(np.repeat(nrm.astype(np.float32), 3, axis=0))
        self.u.append(uv.reshape(-1, 2).astype(np.float32))
        u2 = np.stack([np.asarray(code, np.float32), np.asarray(hh, np.float32)], 1)
        self.u2.append(np.repeat(u2, 3, axis=0))
        self.i.append(idx.reshape(-1).astype(np.uint32))
        self.nv += k * 3

    def box(self, x0, z0, x1, z1, y0, y1, code, hh, base=None, bottom=False):
        """轴对齐盒子：四面墙 + 顶（+ 底）。墙 UV = (沿墙米数, y - base)"""
        base = y0 if base is None else base
        c = [(x0, z0), (x1, z0), (x1, z1), (x0, z1)]
        P, Nn, U = [], [], []
        for k in range(4):
            a = c[k]
            b = c[(k + 1) % 4]
            d = (b[0] - a[0], b[1] - a[1])
            ln = math.hypot(*d)
            nrm = (d[1] / ln, 0.0, -d[0] / ln)
            cx, cz = (x0 + x1) * 0.5, (z0 + z1) * 0.5
            mx, mz = (a[0] + b[0]) * 0.5, (a[1] + b[1]) * 0.5
            if nrm[0] * (mx - cx) + nrm[2] * (mz - cz) < 0:
                nrm = (-nrm[0], 0.0, -nrm[2])
            ua = a[0] * abs(nrm[2]) + a[1] * abs(nrm[0])
            ub = b[0] * abs(nrm[2]) + b[1] * abs(nrm[0])
            P.append([(a[0], y0, a[1]), (b[0], y0, b[1]), (b[0], y1, b[1]), (a[0], y1, a[1])])
            Nn.append(nrm)
            U.append([(ua, y0 - base), (ub, y0 - base), (ub, y1 - base), (ua, y1 - base)])
        P.append([(x0, y1, z0), (x1, y1, z0), (x1, y1, z1), (x0, y1, z1)])
        Nn.append((0.0, 1.0, 0.0))
        U.append([(x0, z0), (x1, z0), (x1, z1), (x0, z1)])
        codes = [code] * 4 + [code if (code % 256) // 32 != K_WALL else code - code % 256 + K_ROOF * 32 + code % 32]
        if bottom:
            P.append([(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)])
            Nn.append((0.0, -1.0, 0.0))
            U.append([(x0, z0), (x1, z0), (x1, z1), (x0, z1)])
            codes.append(code)
        self.quads(np.array(P, np.float32), np.array(Nn, np.float32), np.array(U, np.float32), np.array(codes, np.float32), np.full(len(P), hh, np.float32))

    def prism(self, cx, cz, r0, r1, y0, y1, sides, code, hh, cap=True):
        """正多棱台（水塔 / 尖顶）：底半径 r0、顶半径 r1"""
        P, Nn, U = [], [], []
        for k in range(sides):
            a0 = math.tau * k / sides
            a1 = math.tau * (k + 1) / sides
            am = (a0 + a1) * 0.5
            p0 = (cx + math.cos(a0) * r0, y0, cz + math.sin(a0) * r0)
            p1 = (cx + math.cos(a1) * r0, y0, cz + math.sin(a1) * r0)
            p2 = (cx + math.cos(a1) * r1, y1, cz + math.sin(a1) * r1)
            p3 = (cx + math.cos(a0) * r1, y1, cz + math.sin(a0) * r1)
            sl = (r0 - r1) / max(y1 - y0, 1e-3)
            nn = np.array([math.cos(am), sl, math.sin(am)])
            nn /= np.linalg.norm(nn)
            P.append([p0, p1, p2, p3])
            Nn.append(nn)
            L = math.tau * r0 / sides
            U.append([(k * L, 0.0), ((k + 1) * L, 0.0), ((k + 1) * L, y1 - y0), (k * L, y1 - y0)])
        self.quads(np.array(P, np.float32), np.array(Nn, np.float32), np.array(U, np.float32), np.full(sides, code, np.float32), np.full(sides, hh, np.float32))
        if cap and r1 > 0.01:
            T, Nn2, U2 = [], [], []
            for k in range(sides):
                a0 = math.tau * k / sides
                a1 = math.tau * (k + 1) / sides
                T.append([(cx, y1, cz), (cx + math.cos(a0) * r1, y1, cz + math.sin(a0) * r1), (cx + math.cos(a1) * r1, y1, cz + math.sin(a1) * r1)])
                Nn2.append((0.0, 1.0, 0.0))
                U2.append([(cx, cz), (cx, cz), (cx, cz)])
            self.tris(np.array(T, np.float32), np.array(Nn2, np.float32), np.array(U2, np.float32), np.full(sides, code, np.float32), np.full(sides, hh, np.float32))

    def arrays(self):
        if self.nv == 0:
            return None
        return (np.concatenate(self.p), np.concatenate(self.n), np.concatenate(self.u), np.concatenate(self.u2), np.concatenate(self.i))


class Tiles:
    """按 BLD_TILE 切块攒网格：每块一个 Mesh（按要加的东西的中心归块）"""

    def __init__(self):
        self.t = {}

    def at(self, x, z):
        key = (int(math.floor(x / BLD_TILE)), int(math.floor(z / BLD_TILE)))
        if key not in self.t:
            self.t[key] = Mesh()
        return self.t[key]

    def write(self, path):
        buf = bytearray()
        keys = [k for k in sorted(self.t) if self.t[k].nv > 0]
        buf += struct.pack("<I", len(keys))
        nv_all = ni_all = 0
        for k in keys:
            p, n, u, u2, i = self.t[k].arrays()
            buf += struct.pack("<iiII", k[0], k[1], len(p), len(i))
            buf += p.tobytes() + n.tobytes() + u.tobytes() + u2.tobytes() + i.tobytes()
            nv_all += len(p)
            ni_all += len(i)
        with gzip.open(path, "wb", compresslevel=6) as f:
            f.write(bytes(buf))
        return len(keys), nv_all, ni_all // 3, len(buf)


# ---------------- 地形网格（同金门） ----------------

def normals(h, step):
    gz, gx = np.gradient(h, step)
    n = np.stack([-gx, np.ones_like(h), -gz], axis=-1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return n.astype(np.float32)


def terrain_tiles(h, step, x0, z0, tile_q, keep_min, skip=None):
    """h：高度格（行 = z）；skip：(rows-1, cols-1) 的布尔格，True 的四边形不出（楼底下 / 让给更细的层）"""
    nrm = normals(h, step)
    rows, cols = h.shape
    out = []
    for tz in range(0, rows - 1, tile_q):
        for tx in range(0, cols - 1, tile_q):
            r1 = min(tz + tile_q, rows - 1)
            c1 = min(tx + tile_q, cols - 1)
            sub = h[tz:r1 + 1, tx:c1 + 1]
            nr, nc = sub.shape
            q = np.maximum(np.maximum(sub[:-1, :-1], sub[1:, :-1]), np.maximum(sub[:-1, 1:], sub[1:, 1:])) >= keep_min
            if skip is not None:
                q &= ~skip[tz:r1, tx:c1]
            if not q.any():
                continue
            ii, jj = np.nonzero(q)
            used = np.zeros((nr, nc), bool)
            for di in (0, 1):
                for dj in (0, 1):
                    used[ii + di, jj + dj] = True
            remap = -np.ones((nr, nc), np.int64)
            vi, vj = np.nonzero(used)
            remap[vi, vj] = np.arange(len(vi))
            pos = np.stack([x0 + (tx + vj) * step, sub[vi, vj], z0 + (tz + vi) * step], axis=1).astype(np.float32)
            nn = nrm[tz + vi, tx + vj]
            a = remap[ii, jj]
            b = remap[ii, jj + 1]
            c = remap[ii + 1, jj]
            d = remap[ii + 1, jj + 1]
            idx = np.stack([a, b, c, b, d, c], axis=1).reshape(-1).astype(np.uint32)
            out.append({"x0": float(x0 + tx * step), "z0": float(z0 + tz * step), "nv": int(len(pos)), "ni": int(len(idx)),
                        "pos": pos.tobytes(), "nrm": nn.astype(np.float32).tobytes(), "idx": idx.tobytes()})
    return out


def write_tiles(path, tiles):
    buf = bytearray()
    buf += struct.pack("<I", len(tiles))
    for t in tiles:
        buf += struct.pack("<ffII", t["x0"], t["z0"], t["nv"], t["ni"])
        buf += t["pos"] + t["nrm"] + t["idx"]
    with gzip.open(path, "wb", compresslevel=6) as f:
        f.write(bytes(buf))
    return len(buf)


def box_all(a, q):
    """q×q 块全为 True"""
    h, w = a.shape
    return a[: h // q * q, : w // q * q].reshape(h // q, q, w // q, q).all(axis=(1, 3))


def box_mode(a, q, ncls=9):
    h, w = a.shape
    blk = a[: h // q * q, : w // q * q].reshape(h // q, q, w // q, q).transpose(0, 2, 1, 3).reshape(h // q, w // q, q * q)
    cnt = np.stack([(blk == k).sum(axis=2) for k in range(ncls)], axis=2)
    return cnt.argmax(axis=2).astype(np.uint8)


def u16(h):
    return np.clip((h + H_OFF) * 100.0, 0, 65535).astype("<u2")


def gz(name, data):
    with gzip.open(os.path.join(OUT, name), "wb", compresslevel=6) as f:
        f.write(data)


def run_len(m, axis):
    """布尔图每格所在连续 True 段的长度（沿 axis）"""
    a = m if axis == 1 else m.T
    out = np.zeros(a.shape, np.int32)
    for r in range(a.shape[0]):
        row = a[r]
        if not row.any():
            continue
        d = np.diff(np.concatenate([[0], row.astype(np.int8), [0]]))
        st = np.nonzero(d == 1)[0]
        en = np.nonzero(d == -1)[0]
        for s, e in zip(st, en):
            out[r, s:e] = e - s
    return out if axis == 1 else out.T


# ---------------- 主流程 ----------------

def main():
    rng = np.random.default_rng(20261210)
    meta, T, B, LU = load()
    os.makedirs(OUT, exist_ok=True)
    for f_ in os.listdir(OUT):
        if f_.endswith(".bin.gz") or f_.endswith(".bin"):
            os.remove(os.path.join(OUT, f_))
    theta = grid_angle(B)
    bry = meta["landmarks"]["Bryant Park"]
    fr0 = Frame(theta, (bry["x"] + 0.5, bry["y"] + 0.5))
    ox, oy = fr0.to_px(CORE_FROM_BRYANT[0], CORE_FROM_BRYANT[1])
    fr = Frame(theta, (float(ox), float(oy)))
    print(f"街网转角 {theta:.3f}°，原点（图像像素）({ox:.1f}, {oy:.1f})")

    # 数据范围（图像方块转进关卡坐标是个斜的方块）的外接框，对齐 8 米
    cx_, cz_ = fr.to_w(np.array([0, N, N, 0], float), np.array([0, 0, N, N], float))
    X0 = int(math.floor(cx_.min() / 8.0)) * 8
    Z0 = int(math.floor(cz_.min() / 8.0)) * 8
    X1 = int(math.ceil(cx_.max() / 8.0)) * 8
    Z1 = int(math.ceil(cz_.max() / 8.0)) * 8
    W, H = X1 - X0, Z1 - Z0
    print(f"外接框 x {X0}..{X1} z {Z0}..{Z1}（{W} × {H} 米）")

    # ---- 1 米格（格中心）的地形 / 地类 / 是否在数据里 ----
    gx, gzz = grid(X0, Z0, W, H, 1.0, centers=True)
    inside = inside_px(fr, gx, gzz)
    Tw = sample(T, fr, gx, gzz, cv2.INTER_LINEAR)
    Lw = sample(LU, fr, gx, gzz, cv2.INTER_NEAREST)
    Bw = sample(B, fr, gx, gzz, cv2.INTER_NEAREST)
    Lw[~inside] = 255

    # ---- 楼：市政多边形 ----
    fwd = utm18()
    e, n = fwd(*CENTER_LATLON)
    e0, n_top = int(e) - 1728, int(n) + 1728
    polys = city_polys(fr, e0, n_top, fwd)
    cid, hts, names = paint_polys(polys, X0, Z0, W, H)
    n_city = len(hts)
    print(f"市政楼 {len(polys)} 个多边形 → 楼号 {n_city - 1}")
    # OSM 补的：市政没画到、楼高图有楼的格；先开运算去掉市政楼边上 1~2 格的毛边，再按高度分块，太小的不要
    osm = (cid == 0) & (Bw > 0) & inside
    osm = cv2.morphologyEx(osm.astype(np.uint8), cv2.MORPH_OPEN, np.ones((3, 3), np.uint8)).astype(bool)
    qo = np.round(Bw * 2) / 2
    n_o, lab_o = label_equal(qo, osm)
    cnt_o = np.bincount(lab_o.ravel(), minlength=n_o)
    big = cnt_o >= 16
    big[0] = False
    remap_o = np.zeros(n_o, np.int32)
    remap_o[big] = n_city + np.arange(big.sum())
    add = remap_o[lab_o]
    cid = np.where(add > 0, add, cid)
    h_osm = np.zeros(big.sum(), np.float32)
    ys_, xs_ = np.nonzero(add > 0)
    h_osm[add[ys_, xs_] - n_city] = qo[ys_, xs_]
    hts = np.concatenate([hts, h_osm])
    names += [""] * int(big.sum())
    cid[~inside] = 0
    # 市政楼里太小的碎片（< 6 格）也去掉
    n_all = len(hts)
    cnt_all = np.bincount(cid.ravel(), minlength=n_all)
    small = cnt_all < 6
    small[0] = False
    cid[small[cid]] = 0
    cnt_all, base = per_label(cid, Tw, n_all)
    print(f"OSM 补楼 {int(big.sum())} 栋；有格的楼 {int((cnt_all[1:] > 0).sum())} 栋")
    bmask = cid > 0

    # ---- 地标 ----
    lm_w = {}
    for k, v in meta["landmarks"].items():
        if "x" in v:
            x, z = fr.to_w(v["x"] + 0.5, v["y"] + 0.5)
            lm_w[k] = (float(x), float(z))
    rid = cid.copy()
    n_r = n_all
    r_top = list((base + hts).astype(np.float32))       # 屋顶号 → 屋顶海拔
    r_base = list(base.astype(np.float32))
    r_style = [0] * n_all
    r_bld = list(range(n_all))                           # 屋顶号 → 楼号
    landmark_out = {}
    spires = []
    for nm, spec in LANDMARKS.items():
        if nm not in lm_w:
            print("  没找到地标", nm)
            continue
        x, z = lm_w[nm]
        i, j = int(x - X0), int(z - Z0)
        win = cid[j - 50:j + 51, i - 50:i + 51]
        cand = np.unique(win[win > 0])
        if len(cand) == 0:
            continue
        k = int(cand[np.argmax(hts[cand])])          # 附近最高的那栋
        jj, ii = np.nonzero(cid == k)
        bi0, bi1, bj0, bj1 = ii.min(), ii.max() + 1, jj.min(), jj.max() + 1
        cxk, czk = (bi0 + bi1) / 2.0, (bj0 + bj1) / 2.0
        wx, wz = bi1 - bi0, bj1 - bj0
        b0 = float(base[k])
        r_style[k] = spec["tiers"][0][3]
        r_top[k] = b0 + spec["tiers"][0][2]
        for (fx, fz, th, st) in spec["tiers"][1:]:
            hx, hz = max(wx * fx / 2.0, 2.0), max(wz * fz / 2.0, 2.0)
            a0, a1 = int(round(cxk - hx)), int(round(cxk + hx))
            c0, c1 = int(round(czk - hz)), int(round(czk + hz))
            sub = rid[c0:c1, a0:a1]
            own = cid[c0:c1, a0:a1] == k
            r_top.append(b0 + th)
            r_base.append(b0)
            r_style.append(st)
            r_bld.append(k)
            sub[own] = n_r
            n_r += 1
        sp = spec.get("spire")
        if sp:
            spires.append((X0 + cxk, Z0 + czk, b0 + sp[0], b0 + sp[1], sp[2], r_style[-1], k))
        landmark_out[nm] = {"x": round(X0 + cxk, 1), "z": round(Z0 + czk, 1), "base": round(b0, 2), "data_h": float(hts[k]),
                            "w": int(wx), "d": int(wz), "top": round(b0 + (sp[1] if sp else spec["tiers"][-1][2]), 1), "note": spec["note"]}
        print(f"  地标 {nm}：楼号 {k} 数据高 {hts[k]:.1f}、占地 {wx}×{wz}、底 {b0:.1f}")
    r_top = np.array(r_top, np.float32)
    r_base = np.array(r_base, np.float32)
    r_bld = np.array(r_bld, np.int32)

    # ---- 样式（按楼号）：高的多是玻璃幕墙，中等石材 / 玻璃混着，矮的砖 / 石 / 粉彩 ----
    hsh = (np.arange(n_all, dtype=np.int64) * 2654435761) & 0x7fffffff
    sty = np.zeros(n_all, np.int32)
    for k in range(1, n_all):
        h = hts[k]
        r = hsh[k] % 100
        if h > 150:
            sty[k] = GLASS[hsh[k] % 3] if r < 80 else (ST_GRAY, ST_LIME)[hsh[k] % 2]
        elif h > 60:
            sty[k] = GLASS[hsh[k] % 3] if r < 35 else (ST_LIME, ST_SAND, ST_GRAY, ST_WHITE, ST_TERRA)[hsh[k] % 5]
        else:
            sty[k] = (ST_BRICK, ST_BROWN, ST_LIME, ST_SAND, ST_BRICK, ST_TERRA, ST_MINT, ST_PEACH, ST_GRAY, ST_WHITE)[hsh[k] % 10]
    rs = np.zeros(n_r, np.int32)
    rs[:n_all] = sty
    for k in range(n_all):
        if r_style[k]:
            rs[k] = r_style[k]
    rs[n_all:] = np.array(r_style[n_all:], np.int32)

    # ---- DK 能拆的范围：楼外接框中心在 ±DK_HALF 以内的楼；楼号 / 屋顶号重新连续编号（1 起），着色器和存盘都用这套 ----
    dk_b, dk_p, dk_info = dk_zone(rid, r_bld, n_all, n_r, X0, Z0)
    # ---- 屋顶矩形（= 实心盒子）----
    rects = rects_of(rid)
    print(f"屋顶矩形 {len(rects)}")
    core_m = (np.abs(gx) < HALF) & (np.abs(gzz) < HALF)
    tiles = Tiles()
    boxes = []        # x0 z0 x1 z1 y0 y1
    hh_r = r_top - r_base
    Rr = np.array(rects, np.int64)
    rr = Rr[:, 4]
    rx0 = (X0 + Rr[:, 0]).astype(np.float32)
    rz0 = (Z0 + Rr[:, 1]).astype(np.float32)
    rx1 = (X0 + Rr[:, 2]).astype(np.float32)
    rz1 = (Z0 + Rr[:, 3]).astype(np.float32)
    ry = r_top[rr]
    box_part = []     # 每个盒子：>0 能拆的屋顶号（楼体本身，DK 接管）/ <0 -能拆的楼号（楼顶上的东西，楼塌了跟着没）/ 0 独立
    for a in range(len(Rr)):
        boxes.append((rx0[a], rz0[a], rx1[a], rz1[a], float(r_base[rr[a]] - 2.0), float(ry[a])))
        box_part.append(int(dk_p[rr[a]]))
    # 屋顶面：按矩形中心归块
    P = np.stack([np.stack([rx0, ry, rz0], 1), np.stack([rx1, ry, rz0], 1), np.stack([rx1, ry, rz1], 1), np.stack([rx0, ry, rz1], 1)], 1)
    UV = np.stack([np.stack([rx0, rz0], 1), np.stack([rx1, rz0], 1), np.stack([rx1, rz1], 1), np.stack([rx0, rz1], 1)], 1)
    code = (K_ROOF * 32 + rs[rr] + 256 * dk_b[r_bld[rr]]).astype(np.float32)
    _emit_by_tile(tiles, P, np.tile([0.0, 1.0, 0.0], (len(Rr), 1)), UV, code, hh_r[rr], (rx0 + rx1) * 0.5, (rz0 + rz1) * 0.5)

    # ---- 墙：相邻两格屋顶高不同就立一面（朝低的那边），沿边合并 ----
    top_cell = np.where(rid > 0, r_top[rid], -1.0e4)
    walls = []   # (方向, 边位置格, 起, 止, 高侧屋顶号, 低侧屋顶号)
    for axis in (1, 0):
        A = rid[:, :-1] if axis == 1 else rid[:-1, :]
        Bn = rid[:, 1:] if axis == 1 else rid[1:, :]
        tA = top_cell[:, :-1] if axis == 1 else top_cell[:-1, :]
        tB = top_cell[:, 1:] if axis == 1 else top_cell[1:, :]
        diff = np.abs(tA - tB) > 0.05
        hi_is_a = tA > tB
        owner = np.where(hi_is_a, A, Bn)
        other = np.where(hi_is_a, Bn, A)
        dirn = np.where(hi_is_a, 1, -1)          # +1：墙朝 +轴（高的在负侧）
        key = np.where(diff, owner.astype(np.int64) * 4000000 + other.astype(np.int64) * 2 + (dirn > 0), -1)
        nb = key.shape[1] if axis == 1 else key.shape[0]
        for b in range(nb):
            col = key[:, b] if axis == 1 else key[b, :]
            if (col < 0).all():
                continue
            brk = np.nonzero(np.diff(col) != 0)[0] + 1
            st = np.concatenate([[0], brk])
            en = np.concatenate([brk, [len(col)]])
            kv = col[st]
            m = kv >= 0
            for s0, e0_, kk in zip(st[m].tolist(), en[m].tolist(), kv[m].tolist()):
                walls.append((axis, b + 1, s0, e0_, kk // 4000000, (kk % 4000000) // 2, 1 if kk % 2 else -1))
    print(f"墙段 {len(walls)}")
    Wl = np.array(walls, np.int64)
    ax_ = Wl[:, 0]
    pos_ = Wl[:, 1]
    s_ = Wl[:, 2]
    e_ = Wl[:, 3]
    own = Wl[:, 4]
    oth = Wl[:, 5]
    dr = Wl[:, 6]
    y1 = r_top[own]
    y0 = np.where(oth > 0, r_top[oth], r_base[own] - 2.0)
    # axis 1：竖边（x = X0 + pos），沿 z 从 s 到 e；axis 0：横边（z = Z0 + pos），沿 x
    xa = np.where(ax_ == 1, X0 + pos_, X0 + s_).astype(np.float32)
    xb = np.where(ax_ == 1, X0 + pos_, X0 + e_).astype(np.float32)
    za = np.where(ax_ == 1, Z0 + s_, Z0 + pos_).astype(np.float32)
    zb = np.where(ax_ == 1, Z0 + e_, Z0 + pos_).astype(np.float32)
    nx_ = np.where(ax_ == 1, dr, 0).astype(np.float32)
    nz_ = np.where(ax_ == 0, dr, 0).astype(np.float32)
    P = np.stack([np.stack([xa, y0, za], 1), np.stack([xb, y0, zb], 1), np.stack([xb, y1, zb], 1), np.stack([xa, y1, za], 1)], 1)
    ua = np.where(ax_ == 1, za, xa)
    ub = np.where(ax_ == 1, zb, xb)
    bo = r_base[own]
    UV = np.stack([np.stack([ua, y0 - bo], 1), np.stack([ub, y0 - bo], 1), np.stack([ub, y1 - bo], 1), np.stack([ua, y1 - bo], 1)], 1)
    bid_w = 256 * dk_b[r_bld[own]]
    code = (K_WALL * 32 + rs[own] + bid_w).astype(np.float32)
    # 地标的顶几层（冠顶 / 系泊塔）不开窗：钢冠用金属面
    metal = rs[own] == ST_STEEL
    code = np.where(metal, K_METAL * 32 + ST_STEEL + bid_w, code).astype(np.float32)
    _emit_by_tile(tiles, P, np.stack([nx_, np.zeros_like(nx_), nz_], 1), UV, code, hh_r[own], (xa + xb) * 0.5, (za + zb) * 0.5)

    # ---- 核心区的细节：檐口、楼顶设备间、水塔；所有高楼楼顶设备间 ----
    cx_w = (xa + xb) * 0.5
    cz_w = (za + zb) * 0.5
    in_core_w = (np.abs(cx_w) < HALF) & (np.abs(cz_w) < HALF)
    hb = hh_r[own]
    masonry = ~np.isin(rs[own], list(GLASS) + [ST_STEEL, ST_ESB])
    corn = in_core_w & masonry & (hb < 120.0) & (y1 - y0 >= 4.0) & (r_bld[own] < n_all) & (own < n_all)
    n_corn = 0
    for a in np.nonzero(corn)[0].tolist():
        L = abs(float(xb[a] - xa[a])) + abs(float(zb[a] - za[a]))
        if L < 2.0:
            continue
        t = float(y1[a])
        o = 0.45
        if ax_[a] == 1:
            x = float(xa[a])
            bx0, bx1 = (x, x + o) if dr[a] > 0 else (x - o, x)
            bz0, bz1 = float(za[a]), float(zb[a])
        else:
            z = float(za[a])
            bz0, bz1 = (z, z + o) if dr[a] > 0 else (z - o, z)
            bx0, bx1 = float(xa[a]), float(xb[a])
        tiles.at(cx_w[a], cz_w[a]).box(bx0, bz0, bx1, bz1, t - 0.8, t + 0.25, K_PLAIN * 32 + int(rs[own[a]]) + 256 * int(bid_w[a] // 256), float(hb[a]), bottom=True)
        n_corn += 1
    print(f"檐口 {n_corn}")

    # 每栋楼最大的那块屋顶矩形（最高一层）
    best = {}
    for a in range(len(Rr)):
        k = int(r_bld[rr[a]])
        if k == 0 or k >= n_all:
            continue
        ar = (Rr[a, 2] - Rr[a, 0]) * (Rr[a, 3] - Rr[a, 1])
        if rr[a] != k:
            continue
        if k not in best or ar > best[k][0]:
            best[k] = (ar, a)
    lm_ids = {int(r_bld[i]) for i in range(n_all, n_r)}
    n_bh = n_wt = 0
    tank_ids = []
    for k, (ar, a) in best.items():
        if k in lm_ids:
            continue
        h = float(hts[k])
        bid = 256 * int(dk_b[k])
        x0, z0, x1, z1 = float(rx0[a]), float(rz0[a]), float(rx1[a]), float(rz1[a])
        w, d = x1 - x0, z1 - z0
        t = float(r_top[k])
        cxm, czm = (x0 + x1) * 0.5, (z0 + z1) * 0.5
        core = abs(cxm) < HALF and abs(czm) < HALF
        rnd = (int(hsh[k]) >> 7) % 1000 / 1000.0
        # 设备间：高于 25 米、屋顶 ≥ 300 平米；靠一边放（不居中，楼顶不呆板）
        if h > 25.0 and w * d >= 300.0 and min(w, d) >= 10.0:
            bw = float(np.clip(w * (0.28 + 0.15 * rnd), 4.0, 22.0))
            bd = float(np.clip(d * (0.30 + 0.12 * (1 - rnd)), 4.0, 22.0))
            bh = 3.5 + 3.0 * rnd + (2.0 if h > 120 else 0.0)
            sx = x0 + 1.5 + (w - bw - 3.0) * (0.25 + 0.5 * rnd)
            sz = z0 + 1.5 + (d - bd - 3.0) * (0.7 - 0.4 * rnd)
            tiles.at(cxm, czm).box(sx, sz, sx + bw, sz + bd, t, t + bh, K_PLAIN * 32 + (ST_GRAY if rs[k] in GLASS else int(rs[k])) + bid, bh, base=t)
            boxes.append((sx, sz, sx + bw, sz + bd, t - 0.5, t + bh))
            box_part.append(-int(dk_b[k]))
            n_bh += 1
            occ = (sx - 1.0, sz - 1.0, sx + bw + 1.0, sz + bd + 1.0)
        else:
            occ = None
        # 水塔：核心区 12~120 米的楼，一半多；放在设备间外面（曼哈顿的老楼顶上到处是）
        if core and 12.0 < h < 120.0 and w * d >= 90.0 and min(w, d) >= 7.0 and (int(hsh[k]) >> 3) % 100 < 58:
            r = 2.4 + 0.8 * rnd
            for tries in range(6):
                fx = 0.2 + 0.6 * (((int(hsh[k]) >> (5 + tries)) % 97) / 96.0)
                fz = 0.2 + 0.6 * (((int(hsh[k]) >> (11 + tries)) % 89) / 88.0)
                tx, tz = x0 + r + 1.0 + (w - 2 * r - 2.0) * fx, z0 + r + 1.0 + (d - 2 * r - 2.0) * fz
                if occ is None or not (occ[0] - r < tx < occ[2] + r and occ[1] - r < tz < occ[3] + r):
                    break
            else:
                continue
            m = tiles.at(cxm, czm)
            leg = 3.0
            for (lx_, lz_) in ((-0.62, -0.62), (0.62, -0.62), (0.62, 0.62), (-0.62, 0.62)):
                m.box(tx + lx_ * r - 0.18, tz + lz_ * r - 0.18, tx + lx_ * r + 0.18, tz + lz_ * r + 0.18, t, t + leg + 0.3, K_PLAIN * 32 + ST_BROWN + bid, 4.0)
            m.box(tx - r * 0.8, tz - r * 0.8, tx + r * 0.8, tz + r * 0.8, t + leg - 0.15, t + leg + 0.05, K_PLAIN * 32 + ST_BROWN + bid, 1.0, bottom=True)
            th = 4.2 + 0.8 * rnd
            m.prism(tx, tz, r, r, t + leg, t + leg + th, 10, K_TANK * 32 + ST_BROWN + bid, th, cap=False)
            m.prism(tx, tz, r + 0.25, 0.15, t + leg + th, t + leg + th + 1.7, 10, K_ROOF * 32 + ST_BROWN + bid, 1.7, cap=False)
            boxes.append((tx - r * 0.75, tz - r * 0.75, tx + r * 0.75, tz + r * 0.75, t + leg, t + leg + th + 1.0))
            box_part.append(-int(dk_b[k]))
            tank_ids.append(k)
            n_wt += 1
    print(f"设备间 {n_bh}、水塔 {n_wt}")

    # ---- 尖顶 ----
    for (sx, sz, ya, yb, r0, st, sk) in spires:
        m = tiles.at(sx, sz)
        sb = 256 * int(dk_b[sk])
        m.prism(sx, sz, r0 * 2.2, r0 * 1.4, ya, ya + (yb - ya) * 0.12, 8, K_METAL * 32 + ST_STEEL + sb, yb - ya)
        m.prism(sx, sz, r0 * 1.1, 0.12, ya + (yb - ya) * 0.12, yb, 8, K_METAL * 32 + ST_STEEL + sb, yb - ya, cap=False)
        boxes.append((sx - r0 * 0.6, sz - r0 * 0.6, sx + r0 * 0.6, sz + r0 * 0.6, ya - 1.0, yb - (yb - ya) * 0.3))
        box_part.append(-int(dk_b[sk]))

    # ---- 时代广场的广告屏：朝街、离地 6~40 米的墙上贴一片片发光的屏 ----
    tsq = lm_w.get("Times Square")
    n_bd = 0
    if tsq is not None:
        street = (oth == 0)
        near = np.hypot(cx_w - tsq[0], cz_w - tsq[1]) < TSQ_R
        Lw_ = np.abs(xb - xa) + np.abs(zb - za)
        cand = np.nonzero(street & near & (Lw_ >= 6.0) & (hb > 14.0))[0]
        for a in cand.tolist():
            L = float(Lw_[a])
            bo_ = float(r_base[own[a]])
            hmax = min(float(y1[a]) - 2.0, bo_ + 46.0)
            y = bo_ + 5.0
            col = 0
            while y + 5.0 < hmax:
                bh = 5.0 + ((a * 7 + col * 13) % 5) * 2.0
                bh = min(bh, hmax - y)
                frac = 0.55 + 0.4 * (((a * 31 + col * 17) % 10) / 10.0)
                bw = min(L * frac, 34.0)
                off = (L - bw) * (((a * 11 + col * 5) % 10) / 10.0)
                if ax_[a] == 1:
                    x = float(xa[a]) + 0.2 * dr[a]
                    za_, zb_ = float(min(za[a], zb[a])) + off, float(min(za[a], zb[a])) + off + bw
                    Pq = np.array([[(x, y, za_), (x, y, zb_), (x, y + bh, zb_), (x, y + bh, za_)]], np.float32)
                    nn = np.array([(float(dr[a]), 0.0, 0.0)], np.float32)
                    u0, u1 = za_, zb_
                else:
                    z = float(za[a]) + 0.2 * dr[a]
                    xa_, xb_ = float(min(xa[a], xb[a])) + off, float(min(xa[a], xb[a])) + off + bw
                    Pq = np.array([[(xa_, y, z), (xb_, y, z), (xb_, y + bh, z), (xa_, y + bh, z)]], np.float32)
                    nn = np.array([(0.0, 0.0, float(dr[a]))], np.float32)
                    u0, u1 = xa_, xb_
                pal = (a * 7 + col * 3) % 8
                Uq = np.array([[(0.0, 0.0), (u1 - u0, 0.0), (u1 - u0, bh), (0.0, bh)]], np.float32)
                tiles.at(cx_w[a], cz_w[a]).quads(Pq, nn, Uq, np.array([K_BOARD * 32 + pal + int(bid_w[a])], np.float32), np.array([bw], np.float32))
                n_bd += 1
                y += bh + 1.5 + ((a + col) % 3)
                col += 1
    print(f"广告屏 {n_bd}")
    nt, nv_b, ntri_b, sz_b = tiles.write(os.path.join(OUT, "bldg_mesh.bin.gz"))
    print(f"楼网格 {nt} 块 {nv_b} 顶点 {ntri_b} 三角 {sz_b / 1e6:.1f} MB(未压)")

    # ---- 地类（核心 1 米 RGBA / 外圈 4 米 L8）----
    ci0, cj0 = -HALF - X0, -HALF - Z0
    Lc = Lw[cj0:cj0 + CORE, ci0:ci0 + CORE].copy()
    Lc[Lc == 5] = 3                                  # 桥（公园大道高架）按路画
    bc = bmask[cj0:cj0 + CORE, ci0:ci0 + CORE]
    Lc[bc] = 6
    Lc[(Lc == 6) & ~bc] = 0                           # 楼高图里有、我们没立楼的（毛边 / 去掉的碎片）：按人行道
    road = Lc == 3
    hr = run_len(road, 1)
    vr = run_len(road, 0)
    inter = road & (hr >= 45) & (vr >= 45)
    k_v = np.ones((11, 1), np.uint8)
    k_h = np.ones((1, 11), np.uint8)
    near_iv = cv2.dilate(inter.astype(np.uint8), k_v).astype(bool) & ~cv2.dilate(inter.astype(np.uint8), np.ones((3, 1), np.uint8)).astype(bool)
    near_ih = cv2.dilate(inter.astype(np.uint8), k_h).astype(bool) & ~cv2.dilate(inter.astype(np.uint8), np.ones((1, 3), np.uint8)).astype(bool)
    cw = np.zeros(road.shape, np.uint8)
    cw[road & ~inter & near_iv & (vr >= 30)] = 128          # 大道上的斑马线：条纹沿 x 交替
    cw[road & ~inter & near_ih & (hr >= 30)] = 255          # 横街上的：沿 z 交替

    def smooth(mask):
        p = np.pad(mask.astype(np.float32), 1, mode="edge")
        h_, w_ = mask.shape
        s = sum(p[1 + dy:1 + dy + h_, 1 + dx:1 + dx + w_] for dy in (-1, 0, 1) for dx in (-1, 0, 1)) / 9.0
        return (s * 255).astype(np.uint8)
    gz("core_cls.bin.gz", np.stack([Lc, smooth(road), smooth((Lc == 2) | (Lc == 7)), cw], axis=2).astype(np.uint8).tobytes())
    FW, FH = W // FAR_Q, H // FAR_Q
    Lf = box_mode(np.where(Lw == 255, 0, Lw), FAR_Q)
    Lf[Lf == 5] = 3
    out_f = box_all(Lw == 255, FAR_Q)
    Lf[out_f] = 255
    Lf[box_mode(bmask.astype(np.uint8), FAR_Q, 2) == 1] = 6
    gz("far_cls.bin.gz", Lf.astype(np.uint8).tobytes())

    # ---- 地形 ----
    # 核心：格点 -512..512（1025²）1 米
    cgx, cgz = grid(-HALF, -HALF, CORE + 1, CORE + 1, 1.0)
    ch = sample(T, fr, cgx, cgz, cv2.INTER_LINEAR).astype(np.float32)
    gz("core_h.bin.gz", u16(ch).tobytes())
    # 楼底下的地形网格不出：2 米格连外扩 1 米全是楼
    bm_e = cv2.erode(bmask.astype(np.uint8), np.ones((3, 3), np.uint8)).astype(bool)
    sk_c = box_all(bm_e[cj0:cj0 + CORE, ci0:ci0 + CORE], 2)
    core_tiles = terrain_tiles(ch[::2, ::2], 2.0, -HALF, -HALF, 128, -1.6, skip=sk_c)          # 256 米一块（16 块）：省绘制调用
    sz_core = write_tiles(os.path.join(OUT, "core_mesh.bin.gz"), core_tiles)
    # 远景：外接框 4 米格点（数据外面按边上的复制 + 模糊当衬底）
    fgx, fgz = grid(X0, Z0, FW + 1, FH + 1, float(FAR_Q))
    fh = sample(T, fr, fgx, fgz, cv2.INTER_LINEAR).astype(np.float32)
    fin = inside_px(fr, fgx, fgz, 2.0)
    blur = cv2.GaussianBlur(fh, (0, 0), 12.0)
    fh = np.where(fin, fh, np.where(blur < 0.0, -3.0, np.maximum(blur, 0.5)))
    gz("far_h.bin.gz", u16(fh).tobytes())
    # 远景网格 8 米：让开核心区、楼底下（8 米格全是楼）
    f8 = fh[::2, ::2]
    sk_f = box_all(bm_e, 8)
    q8 = sk_f.shape
    # 核心区 [-512, 512]：8 米格心落在里面的让开
    xs8 = X0 + (np.arange(q8[1]) + 0.5) * 8.0
    zs8 = Z0 + (np.arange(q8[0]) + 0.5) * 8.0
    sk_f |= (np.abs(zs8)[:, None] < HALF) & (np.abs(xs8)[None, :] < HALF)
    sk_f = sk_f[: f8.shape[0] - 1, : f8.shape[1] - 1]
    # 数据外的衬底（只给远看）改用 16 米格另出一份：8 米这份让开「整块 16 米格都在数据外 24 米以外」的格；
    # 16 米那份只出这些格再往外扩一圈（压在 8 米的边下面、整体低 0.3 米），两份重叠一圈不留缝
    f16 = fh[::4, ::4]
    q16 = (f16.shape[0] - 1, f16.shape[1] - 1)
    xs16 = X0 + (np.arange(q16[1]) + 0.5) * 16.0
    zs16 = Z0 + (np.arange(q16[0]) + 0.5) * 16.0
    gx16, gz16 = np.meshgrid(xs16, zs16)
    out16 = np.ones(q16, bool)
    for ox in (-8.0, 8.0):
        for oz in (-8.0, 8.0):
            out16 &= ~inside_px(fr, gx16 + ox, gz16 + oz, -24.0)
    rep = np.repeat(np.repeat(out16, 2, axis=0), 2, axis=1)
    m8 = np.zeros(sk_f.shape, bool)
    m8[: min(rep.shape[0], m8.shape[0]), : min(rep.shape[1], m8.shape[1])] = rep[: m8.shape[0], : m8.shape[1]]
    sk_f |= m8
    far_tiles = terrain_tiles(f8, 8.0, X0, Z0, 128, -1.6, skip=sk_f)
    sz_far = write_tiles(os.path.join(OUT, "far_mesh.bin.gz"), far_tiles)
    sk16 = ~cv2.dilate(out16.astype(np.uint8), np.ones((3, 3), np.uint8)).astype(bool)
    skirt_tiles = terrain_tiles(f16 - 0.3, 16.0, X0, Z0, 64, -1.9, skip=sk16)
    sz_skirt = write_tiles(os.path.join(OUT, "skirt_mesh.bin.gz"), skirt_tiles)
    print(f"衬底地形（16 米）{len(skirt_tiles)} 块 {sum(t['ni'] for t in skirt_tiles) // 3} 三角")

    # ---- 数据外的衬底上补一圈「远处的城」：按曼哈顿街区（东西 250 米 × 南北 80 米）摆的低精度方块楼 ----
    # 只给远看（玩家被夹在数据里走不过去）：不进碰撞、不投影；街区四角都在数据外 40 米、都在陆地上才摆
    fill = Tiles()
    n_fill = 0
    PX, PZ = 250.0, 80.0
    MAS = [ST_LIME, ST_SAND, ST_BRICK, ST_BROWN, ST_GRAY, ST_WHITE, ST_TERRA, ST_MINT, ST_PEACH]

    def fh_at(x, z):
        i = int(min(max((x - X0) / FAR_Q, 0), FW))
        j = int(min(max((z - Z0) / FAR_Q, 0), FH))
        return float(fh[j, i])
    for bj in range(int(math.floor(Z0 / PZ)), int(math.ceil((Z0 + H) / PZ))):
        for bi in range(int(math.floor(X0 / PX)), int(math.ceil((X0 + W) / PX))):
            lx0, lx1 = bi * PX + 15.0, (bi + 1) * PX - 15.0
            lz0, lz1 = bj * PZ + 9.0, (bj + 1) * PZ - 9.0
            if lx0 < X0 + 8 or lz0 < Z0 + 8 or lx1 > X0 + W - 8 or lz1 > Z0 + H - 8:
                continue
            cxs = np.array([lx0, lx1, lx1, lx0, (lx0 + lx1) / 2])
            czs = np.array([lz0, lz0, lz1, lz1, (lz0 + lz1) / 2])
            if inside_px(fr, cxs, czs, -40.0).any():
                continue
            hs = [fh_at(a, b) for a, b in zip(cxs, czs)]
            if min(hs) < 0.4:
                continue
            y0 = min(hs) - 1.0
            rows = [(lz0, lz1)] if rng.random() < 0.3 else [(lz0, (lz0 + lz1) / 2 - 0.5), ((lz0 + lz1) / 2 + 0.5, lz1)]
            for (za_, zb_) in rows:
                x = lx0
                while x < lx1 - 8.0:
                    bw = float(rng.uniform(16.0, 48.0))
                    xe = min(x + bw, lx1)
                    if lx1 - xe < 10.0:
                        xe = lx1
                    r = rng.random()
                    if r < 0.58:
                        h = float(rng.uniform(12.0, 28.0))
                    elif r < 0.9:
                        h = float(rng.uniform(28.0, 62.0))
                    else:
                        h = float(rng.uniform(62.0, 140.0))
                    st = int(GLASS[int(rng.integers(0, 3))]) if (h > 60 and rng.random() < 0.7) else int(MAS[int(rng.integers(0, len(MAS)))])
                    ins = 0.0 if rng.random() < 0.7 else 2.0
                    fill.at((x + xe) / 2, (za_ + zb_) / 2).box(x, za_ + ins, xe - 0.6, zb_ - ins, y0, y0 + 1.0 + h, K_WALL * 32 + st, h + 1.0, base=y0)
                    n_fill += 1
                    x = xe
    nt_f, nv_f, ntri_f, sz_f = fill.write(os.path.join(OUT, "filler_mesh.bin.gz"))
    print(f"远处补楼 {n_fill} 栋：{nt_f} 块 {ntri_f} 三角")

    # ---- 水：离岸距离（远景 4 米格）R = 离陆地米数 ×4，G = 陆地离水米数 ×4 ----
    tq = fh[:FH, :FW]
    land = (tq > 0.15) | ((Lf[:FH, :FW] != 1) & (tq > -0.5))
    d_sea = cv2.distanceTransform((~land).astype(np.uint8), cv2.DIST_L2, 5) * FAR_Q
    d_land = cv2.distanceTransform(land.astype(np.uint8), cv2.DIST_L2, 5) * FAR_Q
    gz("water_dist.bin.gz", np.stack([np.clip(d_sea, 0, 63.75) * 4, np.clip(d_land, 0, 63.75) * 4], axis=2).astype(np.uint8).tobytes())

    # ---- 出生点：第五大道（帝国大厦东边那条大道）上、图书馆门口，面朝下城（+z）看帝国大厦 ----
    esb = landmark_out.get("Empire State Building", {"x": 0.0, "z": 400.0})
    sz_ = -120.0
    jj = int(sz_ + HALF)
    row = road[jj]
    best_x, best_d = None, 1e9
    i = 0
    while i < CORE:
        if row[i] and vr[jj, i] > 200:
            a = i
            while i < CORE and row[i]:
                i += 1
            c = -HALF + (a + i) / 2.0
            if c > esb["x"] and c - esb["x"] < best_d:
                best_x, best_d = c, c - esb["x"]
        i += 1
    spawn = [best_x if best_x is not None else 100.0, sz_]
    spawn_y = float(ch[jj, int(spawn[0] + HALF)])
    print(f"出生点 ({spawn[0]:.1f}, {spawn_y:.1f}, {spawn[1]:.1f})")

    # ---- 车：核心区大道 / 横街的车道上（黄色出租车四成多）----
    cars = []
    rc = road & ~inter & (cw == 0)
    dist_edge = cv2.distanceTransform(rc.astype(np.uint8), cv2.DIST_L2, 3)
    for j in range(0, CORE, 2):
        for i in range(0, CORE, 2):
            if not rc[j, i] or dist_edge[j, i] < 2.0:
                continue
            avenue = vr[j, i] > hr[j, i]
            if avenue and hr[j, i] < 12:
                continue
            if (not avenue) and vr[j, i] < 9:
                continue
            p_ = 1.0 / (32.0 if avenue else 55.0)
            if rng.random() > p_:
                continue
            x = -HALF + i + 0.5
            z = -HALF + j + 0.5
            # 对齐车道：横向坐标按 3.3 米一道取整到车道中心
            if avenue:
                row = road[j]
                a = i
                while a > 0 and row[a - 1]:
                    a -= 1
                lane = int((i - a) / 3.3)
                x = -HALF + a + 1.65 + lane * 3.3
                yaw = 0.0 if rng.random() < 0.5 else math.pi
            else:
                colm = road[:, i]
                a = j
                while a > 0 and colm[a - 1]:
                    a -= 1
                lane = int((j - a) / 3.3)
                z = -HALF + a + 1.65 + lane * 3.3
                yaw = math.pi * 0.5 if rng.random() < 0.5 else -math.pi * 0.5
            ii, jj = int(x + HALF), int(z + HALF)
            if not (0 <= ii < CORE and 0 <= jj < CORE) or not rc[jj, ii]:
                continue
            if math.hypot(x - spawn[0], z - spawn[1]) < 22.0:          # 出生点旁边别停车
                continue
            if any(abs(c[0] - x) < 2.6 and abs(c[2] - z) < 6.5 for c in cars[-40:]):
                continue
            kind = 0 if rng.random() < 0.45 else int(rng.integers(1, 6))
            cars.append((x, float(ch[jj, ii]), z, yaw, float(kind)))
    for c in cars:
        hx, hz = (1.0, 2.3) if abs(math.sin(c[3])) < 0.5 else (2.3, 1.0)
        boxes.append((c[0] - hx, c[2] - hz, c[0] + hx, c[2] + hz, c[1] - 0.5, c[1] + 1.5))
        box_part.append(0)
    with open(os.path.join(OUT, "cars.bin"), "wb") as f:
        f.write(struct.pack("<I", len(cars)) + np.array(cars, np.float32).reshape(-1, 5).tobytes())
    print(f"车 {len(cars)}")

    # ---- 实心盒子 + 哈希（16 米格：偏移表 + 编号表，游戏里直接用）----
    bx = np.array(boxes, np.float32)
    HX, HZ = int(math.ceil(W / HASH)), int(math.ceil(H / HASH))
    pairs = []
    gi0 = np.floor((bx[:, 0] - X0) / HASH).astype(np.int64)
    gj0 = np.floor((bx[:, 1] - Z0) / HASH).astype(np.int64)
    gi1 = np.floor((bx[:, 2] - 1e-3 - X0) / HASH).astype(np.int64)
    gj1 = np.floor((bx[:, 3] - 1e-3 - Z0) / HASH).astype(np.int64)
    for b in range(len(bx)):
        for gj in range(max(gj0[b], 0), min(gj1[b], HZ - 1) + 1):
            for gi in range(max(gi0[b], 0), min(gi1[b], HX - 1) + 1):
                pairs.append((gj * HX + gi, b))
    pr = np.array(pairs, np.int64)
    pr = pr[np.lexsort((pr[:, 1], pr[:, 0]))]
    off = np.zeros(HX * HZ + 1, np.int32)
    np.add.at(off, pr[:, 0] + 1, 1)
    off = np.cumsum(off).astype(np.int32)
    with gzip.open(os.path.join(OUT, "boxes.bin.gz"), "wb", compresslevel=6) as f:
        f.write(struct.pack("<IIIff f", len(bx), HX, HZ, float(X0), float(Z0), HASH))
        f.write(bx.tobytes())
        f.write(off.tobytes())
        f.write(pr[:, 1].astype(np.int32).tobytes())
    print(f"实心盒子 {len(bx)}，哈希 {HX}×{HZ}，登记 {len(pr)}")
    assert len(box_part) == len(bx), (len(box_part), len(bx))
    gz("box_part.bin.gz", np.array(box_part, np.int32).tobytes())
    dk_write(dk_info, rid, r_base, r_top, rs, r_bld, dk_b, dk_p, X0, Z0)

    # 树：2026-12-10 起不种（DK-01 用户：场景里的树全部干掉）


    lm_meta = {k: [round(v[0], 1), round(v[1], 1)] for k, v in lm_w.items()}
    out = {
        "src": "_tasks/worlds/newyork_midtown（USGS 3DEP 1 米 + NYC Open Data BUILDING + OSM）",
        "grid_deg": theta,
        "origin_px": [float(ox), float(oy)],
        "axes": "x = 沿横街往东、z = 沿大道往下城（街网转正，-z 是上城不是真北）",
        "core": {"x0": -HALF, "z0": -HALF, "size": CORE, "res": 1.0, "mesh_step": 2.0},
        "far": {"x0": X0, "z0": Z0, "w": W, "h": H, "res": FAR_Q, "nx": FW + 1, "nz": FH + 1, "cls_nx": FW, "cls_nz": FH, "mesh_step": 8.0},
        "h_off": H_OFF,
        "sea": SEA,
        "classes": "0 空地（人行道 / 广场）1 水 2 绿地 3 道路（含桥）4 铁路 6 建筑 7 树林 8 沙滩 255 数据外",
        "frame": {"S": [float(fr.S[0]), float(fr.S[1])], "D": [float(fr.D[0]), float(fr.D[1])], "O": [float(fr.O[0]), float(fr.O[1])], "N": N},
        "buildings": int((cnt_all[1:] > 0).sum()),
        "roof_rects": len(rects),
        "boxes": len(bx),
        "water_towers": n_wt,
        "billboards": n_bd,
        "dk": dk_info,
        "cars": len(cars),
        "landmarks": lm_meta,
        "landmark_models": landmark_out,
        "spawn": [spawn[0], spawn_y, spawn[1]],
        "attribution": meta.get("attribution", []),
    }
    with open(os.path.join(OUT, "meta.json"), "w", encoding="utf8") as f:
        json.dump(out, f, ensure_ascii=False, indent=1)
    for nm_, tl, sz in (("核心", core_tiles, sz_core), ("远景", far_tiles, sz_far)):
        print(f"{nm_}地形 {len(tl)} 块 {sum(t_['nv'] for t_ in tl)} 顶点 {sum(t_['ni'] for t_ in tl) // 3} 三角 {sz/1e6:.1f} MB(未压)")
    tot = 0
    for f_ in sorted(os.listdir(OUT)):
        sz = os.path.getsize(os.path.join(OUT, f_))
        tot += sz
        print("  ", f_, sz)
    print(f"合计 {tot/1e6:.1f} MB")


def dk_zone(rid, r_bld, n_all, n_r, X0, Z0):
    """能拆的楼：占地外接框中心在 ±DK_HALF 以内。返回 (楼号 → DK 楼号, 屋顶号 → DK 屋顶号, 信息)"""
    jj, ii = np.nonzero(rid > 0)
    pk = rid[jj, ii]
    bk = np.asarray(r_bld)[pk]
    big = 1 << 30
    bx0 = np.full(n_all, big, np.int64); bz0 = np.full(n_all, big, np.int64)
    bx1 = np.full(n_all, -big, np.int64); bz1 = np.full(n_all, -big, np.int64)
    np.minimum.at(bx0, bk, ii); np.minimum.at(bz0, bk, jj)
    np.maximum.at(bx1, bk, ii); np.maximum.at(bz1, bk, jj)
    have = bx1 >= 0
    cxw = X0 + (bx0 + bx1 + 1) * 0.5
    czw = Z0 + (bz0 + bz1 + 1) * 0.5
    sel = have & (np.abs(cxw) < DK_HALF) & (np.abs(czw) < DK_HALF)
    sel[0] = False
    dk_b = np.zeros(n_all, np.int64)
    ids = np.nonzero(sel)[0]
    dk_b[ids] = np.arange(1, len(ids) + 1)
    psel = sel[np.asarray(r_bld)]
    psel[0] = False
    dk_p = np.zeros(n_r, np.int64)
    pids = np.nonzero(psel)[0]
    dk_p[pids] = np.arange(1, len(pids) + 1)
    # 栅格范围：选中楼的外接框并起来，对齐 8 米
    x0 = int(math.floor((X0 + bx0[ids].min()) / 8.0)) * 8
    z0 = int(math.floor((Z0 + bz0[ids].min()) / 8.0)) * 8
    x1 = int(math.ceil((X0 + bx1[ids].max() + 1) / 8.0)) * 8
    z1 = int(math.ceil((Z0 + bz1[ids].max() + 1) / 8.0)) * 8
    assert len(pids) < 65535 and len(ids) < 65535
    info = {"x0": x0, "z0": z0, "w": x1 - x0, "h": z1 - z0, "parts": int(len(pids)), "blds": int(len(ids))}
    print(f"DK 能拆：楼 {len(ids)} 栋、屋顶块 {len(pids)}，栅格 x {x0}..{x1} z {z0}..{z1}")
    return dk_b, dk_p, info


def dk_write(info, rid, r_base, r_top, rs, r_bld, dk_b, dk_p, X0, Z0):
    """dk.bin.gz：u32 头 [x0 z0 w h 部件数 楼数]（有符号）+ 部件栅格 u16（1 米格，0 = 不能拆）
    + 部件表（下标 0 空着）base f32 / top f32 / 层高 f32 / 样式 i32 / 楼 i32 + 楼表 rect i32×4（世界米，含）/ top f32"""
    x0, z0, w, h = info["x0"], info["z0"], info["w"], info["h"]
    P, M = info["parts"], info["blds"]
    sub = rid[z0 - Z0:z0 - Z0 + h, x0 - X0:x0 - X0 + w]
    ras = dk_p[sub].astype(np.uint16)
    inv_p = np.nonzero(dk_p)[0]            # DK 屋顶号 1..P → 原屋顶号
    inv_b = np.nonzero(dk_b)[0]
    p_base = np.zeros(P + 1, np.float32); p_top = np.zeros(P + 1, np.float32); p_fl = np.zeros(P + 1, np.float32)
    p_sty = np.zeros(P + 1, np.int32); p_bld = np.zeros(P + 1, np.int32)
    p_base[1:] = np.asarray(r_base)[inv_p] - 2.0     # 和实心盒子 / 墙一样埋进地下 2 米（坡地上不露缝）
    p_top[1:] = np.asarray(r_top)[inv_p]
    st = np.asarray(rs)[inv_p]
    p_sty[1:] = st
    p_fl[1:] = np.where(np.isin(st, list(GLASS)), 4.0, np.where(np.isin(st, [ST_BRICK, ST_BROWN, ST_MINT, ST_PEACH]), 3.3, 3.7))
    p_bld[1:] = dk_b[np.asarray(r_bld)[inv_p]]
    jj, ii = np.nonzero(ras > 0)
    bk = p_bld[ras[jj, ii]]
    big = 1 << 30
    rx0 = np.full(M + 1, big, np.int64); rz0 = np.full(M + 1, big, np.int64)
    rx1 = np.full(M + 1, -big, np.int64); rz1 = np.full(M + 1, -big, np.int64)
    np.minimum.at(rx0, bk, ii); np.minimum.at(rz0, bk, jj)
    np.maximum.at(rx1, bk, ii); np.maximum.at(rz1, bk, jj)
    rect = np.stack([rx0 + x0, rz0 + z0, rx1 + x0, rz1 + z0], 1).astype(np.int32)
    rect[0] = 0
    b_top = np.zeros(M + 1, np.float32)
    np.maximum.at(b_top, p_bld[1:], p_top[1:])
    buf = np.array([x0, z0, w, h, P, M], np.int32).tobytes() + ras.tobytes()
    buf += p_base.tobytes() + p_top.tobytes() + p_fl.tobytes() + p_sty.tobytes() + p_bld.tobytes()
    buf += rect.tobytes() + b_top.tobytes()
    gz("dk.bin.gz", buf)
    print(f"DK 数据 {len(buf) / 1e6:.1f} MB(未压)")


def _emit_by_tile(tiles, P, nrm, UV, code, hh, cx, cz):
    keys = np.stack([np.floor(cx / BLD_TILE), np.floor(cz / BLD_TILE)], 1).astype(np.int64)
    uk, inv = np.unique(keys, axis=0, return_inverse=True)
    inv = inv.reshape(-1)
    for t in range(len(uk)):
        sel = inv == t
        m = tiles.at(float(uk[t][0]) * BLD_TILE + 1.0, float(uk[t][1]) * BLD_TILE + 1.0)
        m.quads(P[sel], nrm[sel], UV[sel], code[sel], hh[sel])


if __name__ == "__main__":
    main()
