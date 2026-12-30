"""SF-01 金门大桥关卡的烘焙：读 _tasks/worlds/ 的两份旧金山数据（sanfrancisco_goldengate + sanfrancisco_presidio），出 content/map_sfgate/data/。
用法：python -I -X utf8 _tasks/sfgate/bake.py         （在 游戏源码/ 下跑；要 numpy + Pillow）

两份数据都是 UTM 10N、1 米一格、北在上；普雷西迪奥窗口的左上角落在金门窗口像素 (1052, 2335)（按两份的中心经纬度算，见 PR_OFF），
两块在 Presidio 公园重叠。拼成一张「合并图」（金门窗口的像素坐标系，往南 / 往东扩到 4504 × 5784），重叠处用金门那份；两份都没有的角落按海。

坐标：关卡原点 = 1 公里核心区中心（不变）；x 向东、z 向南（= 像素 y）、y = 海拔米，1 单位 = 1 米。三层：
- 核心区 CORE 1024 米见方（2026-12-10 第一版「先还原 1 公里」）：1 米高度（查询）+ 2 米网格 + 1 米地类 + 楼 + 树（6 米一棵）。
  南塔、Fort Point、南岸拱桥 / 引桥 / 锚碇、Presidio 北岸、游客中心
- 城区精细层 MID（同日第二版「把普雷西迪奥的城区接进来」）：普雷西迪奥整窗（3448 米见方，对齐 8 米），2 米高度 + 4 米网格 + 2 米地类 +
  楼 + 树（9 米一棵）。Presidio 公园、Letterman、营房区、南边 Richmond / Presidio Heights 的方格街区、东边 Cow Hollow 一角
- 远景：整张合并图，4 米高度、8 米网格、4 米地类，只画露出水面的格子、让开前两层。北岸马林岬、北塔在这里
- 大桥：桥面中线（地物图的「桥」像素 + 两座塔的位置）、高度曲线、塔 / 锚碇的位置写进 meta.json，游戏里程序化搭
  （公开资料：主跨约 1280 米、边跨约 343 米、塔高出水约 227 米、桥面离水约 67 米、桥宽约 27 米 —— 不是数据算出来的）
"""
import gzip
import json
import math
import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
WORLDS = os.path.join(ROOT, "_tasks", "worlds")
SRC = os.path.join(WORLDS, "sanfrancisco_goldengate", "out")
SRC_PR = os.path.join(WORLDS, "sanfrancisco_presidio", "out")
OUT = os.path.join(ROOT, "content", "map_sfgate", "data")
N = 3456
CORE = 1024
CX0, CY0 = 1344, 2296             # 核心区左上角（合并图像素）；8 的倍数，和其它层的网格边界对齐
OX, OY = CX0 + CORE // 2, CY0 + CORE // 2   # 关卡原点（合并图像素）
WX, WY = 4504, 5784                # 合并图大小（8 的倍数，普雷西迪奥窗口东 / 南边各裁掉几米）
MX0, MY0, MID = 1056, 2336, 3448   # 城区精细层（普雷西迪奥窗口，对齐 8 米）
FAR_Q = 4                          # 远景高度 / 地物的格距（米）
SEA = 0.0                          # 海面高度（数据里海面压平成 -3 米，近岸 0 上下）
H_OFF = 10.0                       # u16 高度编码：厘米 + 10 米

# 两座塔（数据像素，meta.json 的 named_buildings_top：「San Francisco Tower」= 南塔、「Marin Tower」= 北塔）
TOWER_S = (1740.0, 2391.0)
TOWER_N = (1615.0, 1117.0)
SIDE_SPAN = 343.0
DECK_TOWER = 67.0                  # 桥面在塔处的高度（离水）
DECK_MID = 71.0                    # 主跨中点（桥面有拱度）
DECK_ANCHOR = 64.0                 # 边跨尽头（锚碇 / 引桥起点）


def load():
    meta = json.load(open(os.path.join(SRC, "meta.json"), encoding="utf8"))
    lo, hi = meta["terrain_range_m"]
    # 海拔 = -3 + 像素/65535 × 287（meta 里写死的编码：最小值 -3、范围 287）
    t = np.fromfile(os.path.join(SRC, "terrain_height.r16"), dtype="<u2").reshape(N, N).astype(np.float32) / 65535.0 * 287.0 - 3.0
    b = np.fromfile(os.path.join(SRC, "building_height.r16"), dtype="<u2").reshape(N, N).astype(np.float32) / 10.0
    lu = np.array(Image.open(os.path.join(SRC, "landuse.png")))
    return meta, t, b, lu


def box_mean(a, q):
    h, w = a.shape
    return a[: h // q * q, : w // q * q].reshape(h // q, q, w // q, q).mean(axis=(1, 3))


def box_mode(a, q, ncls=9):
    h, w = a.shape
    blk = a[: h // q * q, : w // q * q].reshape(h // q, q, w // q, q).transpose(0, 2, 1, 3).reshape(h // q, w // q, q * q)
    cnt = np.stack([(blk == k).sum(axis=2) for k in range(ncls)], axis=2)
    return cnt.argmax(axis=2).astype(np.uint8)


def dist_to(mask, cap):
    """mask 为 True 的格子到最近 False 格子的距离（格），chamfer 两遍，上限 cap"""
    INF = 1.0e6
    d = np.where(mask, INF, 0.0).astype(np.float32)
    h, w = d.shape
    a, b = 1.0, 1.41421
    # 正向
    for y in range(h):
        row = d[y]
        if y > 0:
            up = d[y - 1]
            row = np.minimum(row, up + a)
            row[1:] = np.minimum(row[1:], up[:-1] + b)
            row[:-1] = np.minimum(row[:-1], up[1:] + b)
        for x in range(1, w):
            if row[x - 1] + a < row[x]:
                row[x] = row[x - 1] + a
        d[y] = row
    for y in range(h - 1, -1, -1):
        row = d[y]
        if y < h - 1:
            dn = d[y + 1]
            row = np.minimum(row, dn + a)
            row[1:] = np.minimum(row[1:], dn[:-1] + b)
            row[:-1] = np.minimum(row[:-1], dn[1:] + b)
        for x in range(w - 2, -1, -1):
            if row[x + 1] + a < row[x]:
                row[x] = row[x + 1] + a
        d[y] = row
    return np.minimum(d, cap)


def normals(h, step):
    gz, gx = np.gradient(h, step)
    n = np.stack([-gx, np.ones_like(h), -gz], axis=-1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return n.astype(np.float32)

def terrain_tiles(h, step, x0, z0, tile_q, keep_min, skip_boxes=()):
    """h：高度格（行 = z）；step：格距米；(x0, z0)：h[0,0] 的关卡坐标；tile_q：每块多少格。
    出 [ {x0,z0,nv,ni, pos(bytes), nrm(bytes), idx(bytes)} ]，整块都在 keep_min 以下（水下）的格不出；
    skip_boxes = [(xa, za, xb, zb)]：格心落在这些范围里的四边形不出（让给更细的层；各层边界都对齐 8 米，没有缝）"""
    nrm = normals(h, step)
    rows, cols = h.shape
    out = []
    for tz in range(0, rows - 1, tile_q):
        for tx in range(0, cols - 1, tile_q):
            r1 = min(tz + tile_q, rows - 1)
            c1 = min(tx + tile_q, cols - 1)
            sub = h[tz:r1 + 1, tx:c1 + 1]
            if sub.max() < keep_min:
                continue
            nr, nc = sub.shape
            q = np.maximum(np.maximum(sub[:-1, :-1], sub[1:, :-1]), np.maximum(sub[:-1, 1:], sub[1:, 1:])) >= keep_min
            qx = x0 + (tx + np.arange(nc - 1) + 0.5) * step
            qz = z0 + (tz + np.arange(nr - 1) + 0.5) * step
            for (xa, za, xb, zb) in skip_boxes:
                inside = ((qz[:, None] > za) & (qz[:, None] < zb)) & ((qx[None, :] > xa) & (qx[None, :] < xb))
                q &= ~inside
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
            px = x0 + (tx + vj) * step
            pz = z0 + (tz + vi) * step
            py = sub[vi, vj]
            pos = np.stack([px, py, pz], axis=1).astype(np.float32)
            nn = nrm[tz + vi, tx + vj]
            a = remap[ii, jj]
            b = remap[ii, jj + 1]
            c = remap[ii + 1, jj]
            d = remap[ii + 1, jj + 1]
            # Godot 顺时针为正面（从上往下看 x 右 z 下）：a b c / b d c
            idx = np.stack([a, b, c, b, d, c], axis=1).reshape(-1).astype(np.uint32)
            out.append({"x0": float(x0 + tx * step), "z0": float(z0 + tz * step), "nv": int(len(pos)), "ni": int(len(idx)),
                        "pos": pos.tobytes(), "nrm": nn.astype(np.float32).tobytes(), "idx": idx.tobytes()})
    return out

def write_tiles(path, tiles):
    import struct
    buf = bytearray()
    buf += struct.pack("<I", len(tiles))
    for t in tiles:
        buf += struct.pack("<ffII", t["x0"], t["z0"], t["nv"], t["ni"])
        buf += t["pos"] + t["nrm"] + t["idx"]
    with gzip.open(path, "wb", compresslevel=6) as f:
        f.write(bytes(buf))
    return len(buf)


def lx(px):
    return float(px) - OX


def lz(py):
    return float(py) - OY

# ---------------- 合并两份数据 ----------------

def pr_offset():
    """普雷西迪奥窗口左上角在金门窗口里的像素位置（两份都按中心经纬度 ± 1728 米取的窗口，见 worlds/tools/sanfrancisco.py）"""
    sys.path.insert(0, os.path.join(WORLDS, "tools"))
    import common as c
    f = c.utm(10)
    e1, n1 = f(37.8200, -122.4780)
    e2, n2 = f(37.7989, -122.4662)
    return (int(e2) - 1728) - (int(e1) - 1728), (int(n1) + 1728) - (int(n2) + 1728)


def load_window(src):
    meta = json.load(open(os.path.join(src, "meta.json"), encoding="utf8"))
    enc = meta["terrain_height_16bit.png"]          # 「海拔米 = -3 + 像素值 / 65535 × 287 …」
    lo = float(enc.split("=")[1].split("+")[0])
    rng = float(enc.split("×")[1].split("（")[0])
    t = np.fromfile(os.path.join(src, "terrain_height.r16"), dtype="<u2").reshape(N, N).astype(np.float32) / 65535.0 * rng + lo
    b = np.fromfile(os.path.join(src, "building_height.r16"), dtype="<u2").reshape(N, N).astype(np.float32) / 10.0
    lu = np.array(Image.open(os.path.join(src, "landuse.png")))
    return meta, t, b, lu


def merged():
    gm, gt, gb, gl = load_window(SRC)
    pm, pt, pb, pl = load_window(SRC_PR)
    ox, oy = pr_offset()
    print(f"普雷西迪奥窗口左上角在合并图 ({ox}, {oy})")
    T = np.full((WY, WX), -3.0, np.float32)
    B = np.zeros((WY, WX), np.float32)
    L = np.ones((WY, WX), np.uint8)
    h = min(N, WY - oy)
    w = min(N, WX - ox)
    T[oy:oy + h, ox:ox + w] = pt[:h, :w]
    B[oy:oy + h, ox:ox + w] = pb[:h, :w]
    L[oy:oy + h, ox:ox + w] = pl[:h, :w]
    T[:N, :N] = gt
    B[:N, :N] = gb
    L[:N, :N] = gl
    # 西南角两份都没有数据（Sea Cliff 往西是太平洋，窗口边上是一刀直的陆地边）：贴着数据边 120 米把地形斜着压进海里，免得立一面直崖
    ys = slice(N, WY)
    for k in range(120):
        x = ox + k
        f = k / 120.0
        col = T[ys, x]
        T[ys, x] = np.where(col > -3.0, -3.0 + (col + 3.0) * f, col)
        L[ys, x] = np.where((f < 0.35) & (col > 0.0), 8, L[ys, x])
    return gm, pm, (ox, oy), T, B, L, gt, gl


# ---------------- 楼 ----------------

def label_equal(q):
    """楼高相同（同一个 OSM 轮廓）的四连通块：一次 BFS 过所有楼像素。返回 [(ys, xs)]"""
    h, w = q.shape
    lab = np.zeros((h, w), np.int32)
    ys0, xs0 = np.nonzero(q > 0)
    comps = []
    for sy, sx in zip(ys0.tolist(), xs0.tolist()):
        if lab[sy, sx]:
            continue
        k = len(comps) + 1
        v = q[sy, sx]
        stack = [(sy, sx)]
        lab[sy, sx] = k
        py, px = [], []
        while stack:
            y, x = stack.pop()
            py.append(y)
            px.append(x)
            if y > 0 and not lab[y - 1, x] and q[y - 1, x] == v:
                lab[y - 1, x] = k
                stack.append((y - 1, x))
            if y < h - 1 and not lab[y + 1, x] and q[y + 1, x] == v:
                lab[y + 1, x] = k
                stack.append((y + 1, x))
            if x > 0 and not lab[y, x - 1] and q[y, x - 1] == v:
                lab[y, x - 1] = k
                stack.append((y, x - 1))
            if x < w - 1 and not lab[y, x + 1] and q[y, x + 1] == v:
                lab[y, x + 1] = k
                stack.append((y, x + 1))
        comps.append((np.array(py), np.array(px)))
    return comps


def obb(xs, ys):
    """最小面积外接矩形（每 2° 试一次）：返回 中心, 长, 宽, 角度（弧度）"""
    pts = np.stack([xs + 0.5, ys + 0.5], axis=1).astype(np.float64)
    pts -= pts.mean(axis=0)
    best = None
    for deg in range(0, 90, 2):
        a = math.radians(deg)
        u = np.array([math.cos(a), math.sin(a)])
        v = np.array([-math.sin(a), math.cos(a)])
        pu, pv = pts @ u, pts @ v
        w, d = pu.max() - pu.min() + 1.0, pv.max() - pv.min() + 1.0
        if best is None or w * d < best[0]:
            c = u * (pu.max() + pu.min()) / 2 + v * (pv.max() + pv.min()) / 2
            best = (w * d, c, w, d, a)
    return best[1], best[2], best[3], best[4]


def rect_parts(xs, ys, x_off, y_off):
    """把一栋楼的像素拆成若干轴对齐矩形（按 4 米行条合并），返回关卡坐标 [x0, z0, x1, z1]"""
    parts = []
    y0, y1 = ys.min(), ys.max()
    for yb in range(y0, y1 + 1, 4):
        sel = (ys >= yb) & (ys < yb + 4)
        if not sel.any():
            continue
        xx = np.unique(xs[sel])
        seg = np.split(xx, np.nonzero(np.diff(xx) > 1)[0] + 1)
        for s in seg:
            if len(s) < 2:
                continue
            yy = ys[sel & (xs >= s[0]) & (xs <= s[-1])]
            parts.append([round(lx(s[0] + x_off), 1), round(lz(yy.min() + y_off), 1), round(lx(s[-1] + 1 + x_off), 1), round(lz(yy.max() + 1 + y_off), 1)])
    return parts


def buildings(T, B, names):
    """整张合并图的楼。urban：周围 80 米内楼占地 > 22%（街区里的联排房子：彩色平顶）；否则是公园里的营房（白墙红瓦四坡顶）"""
    q = np.round(B * 2.0) / 2.0
    q[q > 100.0] = 0.0                # 大桥的塔（OSM 当楼画的），游戏里另搭
    # 楼占地密度：4 米一格的占地率，再取 21 × 21 格（约 84 米）方框平均（积分图）
    h, w = q.shape
    m4 = box_mean((q > 0).astype(np.float32), 4).astype(np.float64)
    ii = np.pad(m4, ((1, 0), (1, 0))).cumsum(0).cumsum(1)
    r = 10
    hh4, ww4 = m4.shape
    ya = np.clip(np.arange(hh4) - r, 0, hh4)
    yb = np.clip(np.arange(hh4) + r + 1, 0, hh4)
    xa = np.clip(np.arange(ww4) - r, 0, ww4)
    xb = np.clip(np.arange(ww4) + r + 1, 0, ww4)
    dens = (ii[yb][:, xb] - ii[ya][:, xb] - ii[yb][:, xa] + ii[ya][:, xa]) / ((yb - ya)[:, None] * (xb - xa)[None, :])
    out = []
    comps = label_equal(q)
    print(f"楼连通块 {len(comps)}")
    for ys, xs in comps:
        if len(xs) < 12:
            continue
        hv = float(q[ys[0], xs[0]])
        c, wd, dp, ang = obb(xs, ys)
        cx, cz = c[0] + xs.mean() + 0.5, c[1] + ys.mean() + 0.5
        fill = len(xs) / (wd * dp)
        base = float(np.percentile(T[ys, xs], 10))
        nm = ""
        for n in names:
            if abs(n[1] - cx) < max(wd, dp) * 0.6 and abs(n[2] - cz) < max(wd, dp) * 0.6:
                nm = n[0]
        iy, ix = int(min(max(cz / 4, 0), hh4 - 1)), int(min(max(cx / 4, 0), ww4 - 1))
        item = {"x": round(lx(cx), 2), "z": round(lz(cz), 2), "w": round(wd, 2), "d": round(dp, 2), "a": round(ang, 4),
                "base": round(base, 2), "h": hv, "n": len(xs), "fill": round(fill, 2), "name": nm, "u": int(dens[iy, ix] > 0.22)}
        if fill < 0.72 and len(xs) > 200:
            # 不规则的（L 形 / 回字形，如 Fort Point 的炮台堡）：拆成行条，每段一个盒子（方块游戏，台阶边无所谓）
            item["parts"] = rect_parts(xs, ys, 0, 0)
        out.append(item)
    return out


# ---------------- 树 ----------------

def trees(T, L, x0, y0, x1, y1, cell, rng, skip=(), dense_cls=(7,), sparse_cls=(2,), sparse_p=0.06):
    out = []
    h, w = T.shape
    for gy in range(y0, y1, cell):
        for gx in range(x0, x1, cell):
            jx, jy = rng.uniform(0, cell, 2)
            px, py = int(gx + jx), int(gy + jy)
            if not (1 <= px < w - 1 and 1 <= py < h - 1):
                continue
            if any(a <= px < c and b <= py < d for (a, b, c, d) in skip):
                continue
            k = int(L[py, px])
            hh = float(T[py, px])
            if hh < 1.0:
                continue
            if k in dense_cls or (k in sparse_cls and rng.random() < sparse_p):
                g = math.hypot(T[py, px + 1] - T[py, px - 1], T[py + 1, px] - T[py - 1, px]) / 2.0
                if g > 0.7:
                    continue        # 坡太陡（> 35°）的崖面不长树
                s = rng.uniform(0.75, 1.3) * (1.15 if k == 7 else 0.9)
                out.append((lx(px + 0.5), hh, lz(py + 0.5), s, rng.uniform(0, math.tau)))
    return out


def cls_rgba(c):
    """地类 → RGBA（R 地类、G 到路边的距离、B 绿地 + 树林覆盖、A 沙滩覆盖；覆盖率 3×3 平滑，线性采样后按 0.5 切出圆滑的边）。
    SCN-12：G 先空着，main 末尾由 worlds/tools/road_edge.py 照路的中心线填"""
    h, w = c.shape

    def smooth(mask):
        p = np.pad(mask.astype(np.float32), 1, mode="edge")
        s = sum(p[1 + dy:1 + dy + h, 1 + dx:1 + dx + w] for dy in (-1, 0, 1) for dx in (-1, 0, 1)) / 9.0
        return (s * 255).astype(np.uint8)
    return np.stack([c, np.zeros_like(c), smooth((c == 2) | (c == 7)), smooth(c == 8)], axis=2).astype(np.uint8)


SKIRT = 150                          # 衬底宽度（8 米格）= 1.2 公里


def skirt(t8):
    """数据只到普雷西迪奥窗口的南 / 东边（城区在那儿一刀切断，外面按海画就成了一条假海岸线）：
    往南、往东各接 1.2 公里的「衬底」只给远处看 —— 边上一行高度沿边平滑（200 米）后往外拉，海还是海。
    游戏里不能去（data.lo / hi 不含衬底），不放楼不放树，地面着色器按「数据外」铺街区底色"""
    h, w = t8.shape
    k = 25

    def sm(v):
        p = np.pad(v, k, mode="edge")
        c = np.cumsum(np.insert(p, 0, 0.0))
        return ((c[2 * k + 1:] - c[:-2 * k - 1]) / (2 * k + 1))[:len(v)]
    out = np.empty((h + SKIRT, w + SKIRT), np.float32)
    out[:h, :w] = t8
    out[h:, :w] = sm(t8[-1, :].astype(np.float64))[None, :]
    out[:h, w:] = sm(t8[:, -1].astype(np.float64))[:, None]
    out[h:, w:] = float(np.mean(t8[-k:, -k:]))
    # 陆地往外渐渐压低一点（远处起伏的城），水下的格保持
    f = np.ones_like(out)
    for i in range(SKIRT):
        f[h + i, :] = np.minimum(f[h + i, :], 1.0 - 0.35 * i / SKIRT)
        f[:, w + i] = np.minimum(f[:, w + i], 1.0 - 0.35 * i / SKIRT)
    return np.where(out > 0.0, out * f, out).astype(np.float32)


def u16(h):
    return np.clip((h + H_OFF) * 100.0, 0, 65535).astype("<u2")


def gz(name, data):
    with gzip.open(os.path.join(OUT, name), "wb", compresslevel=6) as f:
        f.write(data)

# ---------------- 大桥 ----------------

def bridge(t, lu):
    """桥面中线：主跨 + 边跨按两塔连线（直的），两头的引桥按地物图「桥」像素逐行取中心再平滑。
    返回点列 [[x, z, deck_y, kind]]，kind：0 引桥（墩柱撑）1 边跨 2 主跨；从北往南"""
    sx, sy = TOWER_S
    nx, ny = TOWER_N
    span = math.hypot(sx - nx, sy - ny)
    ux, uy = (sx - nx) / span, (sy - ny) / span          # 北 → 南单位向量
    s_anchor = SIDE_SPAN
    pts = []

    def centre_row(y):
        row = lu[y]
        xs = np.nonzero(row == 5)[0]
        xs = xs[(xs > 1300) & (xs < 2100)]
        if len(xs) == 0:
            return None
        seg = np.split(xs, np.nonzero(np.diff(xs) > 1)[0] + 1)
        seg = max(seg, key=len)
        return (seg[0] + seg[-1] + 1) / 2.0

    # 北引桥：从北锚碇往北，沿像素中心走到桥面撞上地面
    north = []
    y = int(ny - uy * s_anchor)
    while y > 300:
        c = centre_row(y)
        north.append((c, y))
        y -= 10
    south = []
    y = int(sy + uy * s_anchor)
    while y < 3200:
        c = centre_row(y)
        south.append((c, y))
        y += 10

    def fill(lst, start):
        # 缺行（锚碇房子遮住了桥像素）：用前后插值；开头缺按直线延长
        xs = [p[0] for p in lst]
        last = start
        for i in range(len(xs)):
            if xs[i] is None:
                nxt = next((xs[j] for j in range(i + 1, len(xs)) if xs[j] is not None), None)
                xs[i] = last if nxt is None else (last + nxt) / 2.0
            last = xs[i]
        # 平滑（5 点）
        sm = np.convolve(np.pad(np.array(xs, float), 2, mode="edge"), np.ones(5) / 5.0, mode="valid")
        return [(float(sm[i]), float(lst[i][1])) for i in range(len(lst))]

    north = fill(north, nx - ux * s_anchor)
    south = fill(south, sx + ux * s_anchor)

    def deck_terrain_meet(chain, anchor_y):
        # 桥面从锚碇的 DECK_ANCHOR 往外线性降，碰上地面（地面 + 0.3 米 >= 桥面）就停
        out = []
        prev = None
        dist = 0.0
        for (x, y) in chain:
            if prev is not None:
                dist += math.hypot(x - prev[0], y - prev[1])
            prev = (x, y)
            g = float(t[int(y), int(x)])
            deck = DECK_ANCHOR - dist * 0.034
            out.append((x, y, deck, g))
            if g + 0.3 >= deck and dist > 40.0:
                break
        return out

    nch = deck_terrain_meet(north, ny - uy * s_anchor)
    sch = deck_terrain_meet(south, sy + uy * s_anchor)
    # 引桥的末端：桥面高度改成刚好接上地面
    def land(ch):
        # 最后 6 个点（约 60 米）从原桥面线性过渡到落地点的地面高度，免得最后一格突然抬 / 落几米
        k = min(6, len(ch) - 1)
        g_end = ch[-1][3]
        d0 = ch[-1 - k][2]
        for i in range(1, k + 1):
            x, y, d, g = ch[-1 - k + i]
            ch[-1 - k + i] = (x, y, d0 + (g_end - d0) * i / k, g)
        return ch
    nch = land(nch)
    sch = land(sch)
    for (x, y, d, g) in reversed(nch):
        pts.append([lx(x), lz(y), round(d, 2), 0])
    # 北边跨 → 主跨 → 南边跨：15 米一个点
    total = span + 2 * s_anchor
    n = int(total / 15.0)
    for i in range(n + 1):
        s = -s_anchor + total * i / n
        x, y = nx + ux * s, ny + uy * s
        if s < 0:
            d = DECK_TOWER + (DECK_ANCHOR - DECK_TOWER) * (-s / s_anchor)
            kind = 1
        elif s > span:
            d = DECK_TOWER + (DECK_ANCHOR - DECK_TOWER) * ((s - span) / s_anchor)
            kind = 1
        else:
            f = s / span
            d = DECK_TOWER + (DECK_MID - DECK_TOWER) * 4.0 * f * (1.0 - f)
            kind = 2
        pts.append([lx(x), lz(y), round(d, 2), kind])
    for (x, y, d, g) in sch[1:]:
        pts.append([lx(x), lz(y), round(d, 2), 0])
    return {
        "deck": [[round(p[0], 2), round(p[1], 2), p[2], p[3]] for p in pts],
        "tower_n": [lx(nx), lz(ny)],
        "tower_s": [lx(sx), lz(sy)],
        "anchor_n": [lx(nx - ux * s_anchor), lz(ny - uy * s_anchor)],
        "anchor_s": [lx(sx + ux * s_anchor), lz(sy + uy * s_anchor)],
        "axis": [ux, uy],
        "span": span,
        "side_span": s_anchor,
        "deck_tower": DECK_TOWER,
        "deck_mid": DECK_MID,
        "deck_anchor": DECK_ANCHOR,
        "tower_h": 227.0,
        "deck_w": 27.4,
        "truss_d": 7.6,
        "cable_gap": 27.4,
        "hanger_step": 15.24,
        "note": "塔高 / 桥面高 / 跨度 / 桥宽是公开资料，不是数据算的；桥面中线和两头落地点按 OSM 桥线和 3DEP 地形",
    }

def main():
    gm, pm, (pox, poy), T, B, L, gt, gl = merged()
    os.makedirs(OUT, exist_ok=True)
    for f_ in os.listdir(OUT):
        if f_.endswith(".bin.gz") or f_.endswith(".bin"):
            os.remove(os.path.join(OUT, f_))
    rng = np.random.default_rng(20261210)
    L2 = L.copy()
    L2[L2 == 5] = 0                    # 桥下的「桥」地物按空地画（桥面另搭）
    core_box = (lx(CX0), lz(CY0), lx(CX0 + CORE), lz(CY0 + CORE))
    mid_box = (lx(MX0), lz(MY0), lx(MX0 + MID), lz(MY0 + MID))

    # ---- 核心区：1 米高度（1025²，含右 / 下边一格）、2 米网格（128 米一块）、1 米地类 ----
    ch = T[CY0:CY0 + CORE + 1, CX0:CX0 + CORE + 1]
    gz("core_h.bin.gz", ch.astype("<f4").tobytes())
    core_tiles = terrain_tiles(ch[::2, ::2], 2.0, lx(CX0), lz(CY0), 64, -1.6)
    sz_core = write_tiles(os.path.join(OUT, "core_mesh.bin.gz"), core_tiles)
    gz("core_cls.bin.gz", cls_rgba(L2[CY0:CY0 + CORE, CX0:CX0 + CORE]).tobytes())

    # ---- 城区精细层：2 米高度（1725²）、4 米网格（1024 米一块，让开核心区；绘制调用预算）、2 米地类 ----
    mh = T[MY0:MY0 + MID + 1:2, MX0:MX0 + MID + 1:2]
    mid_n = min(mh.shape)                 # 南 / 东边贴着合并图的边，可能少一行：取方的
    mh = np.ascontiguousarray(mh[:mid_n, :mid_n])
    gz("mid_h.bin.gz", u16(mh).tobytes())
    mid_tiles = terrain_tiles(mh[::2, ::2], 4.0, lx(MX0), lz(MY0), 256, -1.6, skip_boxes=[core_box])
    sz_mid = write_tiles(os.path.join(OUT, "mid_mesh.bin.gz"), mid_tiles)
    gz("mid_cls.bin.gz", cls_rgba(L2[MY0:MY0 + MID:2, MX0:MX0 + MID:2]).tobytes())

    # ---- 远景：整张合并图，4 米高度（点采样，格点在 4 的倍数上）、8 米网格（让开前两层）、4 米地类 ----
    fh = T[::FAR_Q, ::FAR_Q]
    gz("far_h.bin.gz", u16(fh).tobytes())
    far_tiles = terrain_tiles(skirt(T[::8, ::8]), 8.0, lx(0), lz(0), 128, -1.6, skip_boxes=[core_box, mid_box])   # 1 公里一块
    sz_far = write_tiles(os.path.join(OUT, "far_mesh.bin.gz"), far_tiles)
    gz("far_cls.bin.gz", box_mode(L2, FAR_Q).tobytes())

    # ---- 水：离岸距离（4 米一格，整张）R = 离陆地米数 ×4（0~63 米），G = 陆地离水米数 ×4 ----
    tq = box_mean(T, FAR_Q)
    land = (tq > 0.15) | ((box_mode(L, FAR_Q) != 1) & (tq > -0.5))
    d_sea = dist_to(~land, 64.0) * FAR_Q
    d_land = dist_to(land, 64.0) * FAR_Q
    gz("water_dist.bin.gz", np.stack([np.clip(d_sea, 0, 63.75) * 4, np.clip(d_land, 0, 63.75) * 4], axis=2).astype(np.uint8).tobytes())

    # ---- 楼 ----
    names = [(n["name"], n["x"], n["y"]) for n in gm.get("named_buildings_top", [])]
    names += [(n["name"], n["x"] + pox, n["y"] + poy) for n in pm.get("named_buildings_top", [])]
    blds = buildings(T, B, names)
    br = bridge(gt, gl)
    # 塔 / 锚碇位置上 OSM 画的「楼」（南塔塔身下半截记成 75 米的楼、锚碇边的两间小屋）：游戏里塔和锚碇另搭，这些去掉
    keep = []
    for bd in blds:
        near = False
        for k, rad in (("tower_s", 32.0), ("tower_n", 32.0), ("anchor_s", 30.0), ("anchor_n", 30.0)):
            c = br[k]
            if math.hypot(bd["x"] - c[0], bd["z"] - c[1]) < rad:
                near = True
        if not near:
            keep.append(bd)
    print(f"去掉塔 / 锚碇上的楼 {len(blds) - len(keep)} 栋")
    blds = keep

    # ---- 树：核心 6 米、城区 9 米、远景 14 米一格 ----
    tr = trees(T, L, CX0, CY0, CX0 + CORE, CY0 + CORE, 6, rng)
    tr_mid = trees(T, L, MX0, MY0, MX0 + MID, MY0 + MID, 9, rng, skip=[(CX0, CY0, CX0 + CORE, CY0 + CORE)], sparse_p=0.04)
    tr_far = trees(T, L, 0, 0, WX, WY, 14, rng, skip=[(CX0, CY0, CX0 + CORE, CY0 + CORE), (MX0, MY0, MX0 + MID, MY0 + MID)], sparse_p=0.02)
    with open(os.path.join(OUT, "trees.bin"), "wb") as f:
        arr = np.array(tr + tr_mid + tr_far, np.float32).reshape(-1, 5)
        f.write(np.array([len(tr), len(tr_mid), len(tr_far)], np.uint32).tobytes() + arr.tobytes())

    lm = {}
    for k, v in gm.get("landmarks", {}).items():
        if "x" in v:
            lm[k] = [lx(v["x"]), lz(v["y"])]
    for k, v in pm.get("landmarks", {}).items():
        if "x" in v and k not in lm:
            lm[k] = [lx(v["x"] + pox), lz(v["y"] + poy)]
    out = {
        "src": "_tasks/worlds/sanfrancisco_goldengate + sanfrancisco_presidio（USGS 3DEP 1 米 + OSM）",
        "origin_px": [OX, OY],
        "pr_offset_px": [pox, poy],
        "core": {"x0": lx(CX0), "z0": lz(CY0), "size": CORE, "res": 1.0, "mesh_step": 2.0},
        "mid": {"x0": lx(MX0), "z0": lz(MY0), "size": MID, "res": 2.0, "n": mid_n, "mesh_step": 4.0, "cls_n": MID // 2},
        "far": {"x0": lx(0), "z0": lz(0), "w": WX, "h": WY, "res": FAR_Q, "nx": WX // FAR_Q, "nz": WY // FAR_Q, "mesh_step": 8.0},
        "h_off": H_OFF,
        "sea": SEA,
        "classes": "0 空地 1 水 2 绿地 3 道路 4 铁路 5 桥（烘焙时已改成空地）6 建筑 7 树林 8 沙滩",
        "buildings": blds,
        "trees": [len(tr), len(tr_mid), len(tr_far)],
        "bridge": br,
        "landmarks": lm,
        "attribution": gm.get("attribution", []),
    }
    with open(os.path.join(OUT, "meta.json"), "w", encoding="utf8") as f:
        json.dump(out, f, ensure_ascii=False, separators=(",", ":"))
    import road_edge                                 # SCN-12：路边线
    road_edge.sfgate(OUT)
    # 碰撞的坡面、洞口和引桥柱依赖最终高度层与楼表，在元数据落盘后再统一生成。
    import runpy
    from pathlib import Path
    shared = runpy.run_path(os.path.join(ROOT, "_tasks", "net_shared", "geometry.py"))
    (Path(OUT) / shared["SF_COLLISION"]).write_bytes(shared["sf_collision_bytes"](Path(OUT)))
    for nm_, tl, sz in (("核心", core_tiles, sz_core), ("城区", mid_tiles, sz_mid), ("远景", far_tiles, sz_far)):
        print(f"{nm_}网格 {len(tl)} 块 {sum(t_['nv'] for t_ in tl)} 顶点 {sum(t_['ni'] for t_ in tl) // 3} 三角 {sz/1e6:.1f} MB(未压)")
    print(f"楼 {len(blds)} 栋（街区 {sum(x['u'] for x in blds)}、拆段 {sum(1 for x in blds if 'parts' in x)}），树 核心 {len(tr)} / 城区 {len(tr_mid)} / 远景 {len(tr_far)}")
    print(f"桥面点 {len(br['deck'])}，北端 {br['deck'][0]}，南端 {br['deck'][-1]}")
    tot = 0
    for f_ in sorted(os.listdir(OUT)):
        sz = os.path.getsize(os.path.join(OUT, f_))
        tot += sz
        print("  ", f_, sz)
    print(f"合计 {tot/1e6:.1f} MB")


if __name__ == "__main__":
    main()
