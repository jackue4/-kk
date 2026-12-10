"""涩谷关卡的「游戏布局」外圈（2026-12-09 晚用户：「只保留最核心的十字路口中心区域，周围的场景不要用高精度数据了，
街道布局太拥挤了，结合实际的游戏玩法，调整一下外围区域的场景布局」）。city_bake.py 调这里。

一圈一圈往外：
  r < R_KEEP        实测涩谷（PLATEAU / OSM，原样）：路口、109、QFRONT、车站前
  R_RING ± RING_W/2 环形大道：实测的路全接到环上，环外的路网也接到环上（环是两套路网的缝）
  紧挨环的一圈街区  公园绿带（草地 + 十字铺装路 + 树）：打架、落地的开阔地
  再往外            正交路网：PITCH 米一格，主干道（AVE_W）/ 支路（ST_W）交替；街区里按几种样式摆楼，
                    楼和楼之间留 9~12 米的巷子（飞得过去、打得开），高矮错开（屋顶上能跳），
                    几栋地标塔（认方向、飞行的目标）
坐标：世界米（x 东、z 南），像素 (i, j) = (x + H, z + H)。楼的矩形是整数米、左闭右开。

12-09 晚用户：「场景可以做成一个循环吗，从一头飞到另一头，不要空气墙阻挡的感觉」→ 世界按 PERIOD（16 格 × 120 = 1920 米）首尾相接：
  可玩范围 [-HP, HP)，接缝 ±960 正好落在主干道中线上（k = ±8 是偶数 → 大道），两边的路 / 路口 / 街区天然对得上；
  街区只在接缝以内摆；地形在离接缝 EDGE_BAND 米内抹成同一个高度（两头高度一样）；道具只留 [-HP, HP) 以内的（city_bake 过滤），
  接缝上的路两边各留一半、拼起来正好一套。游戏里坐标折回 + 邻格复制体见 scripts/city/city_world.gd 的 _build_mirrors。
"""
import math

import numpy as np

R_KEEP = 244.0      # 实测楼：重心在 R_KEEP - 6 以内的留下，超出 R_KEEP 的像素切掉（244：涩谷 Scramble Square 整栋在里面，155~240 米）
R_RING = 258.0      # 环形大道中心线半径
RING_W = 24.0
R_BELT = 300.0      # 街区离中心最近处在这个半径以内 → 公园绿带
PITCH = 120
AVE_W = 26
ST_W = 16
SETBACK = 6         # 楼退路沿（人行道 5 米 + 1）
PERIOD = 16 * PITCH  # 世界周期（米）：16 格路网，接缝落在 k = ±8 的主干道中线上
HP = PERIOD // 2
EDGE_BAND = 180.0    # 离接缝这么近的地形抹成同一个高度
# 地标塔 (半径, 方位角°（东 = 0、北 = 90）, 高)：近的三栋按真实天际线的方向摆（Hikarie / Stream / Cerulean Tower 那几个方向、高度相近），
# 不照真实位置和轮廓（外圈不要高精度数据）；再补一栋西北的、四栋远景
TOWERS_NEAR = [(330.0, 350.0, 182.0), (360.0, 313.0, 178.0), (360.0, 256.0, 184.0), (350.0, 125.0, 150.0)]
TOWERS_FAR = [(700.0, 80.0, 0.0), (720.0, 170.0, 0.0), (690.0, 260.0, 0.0), (710.0, 350.0, 0.0)]


def hw(k):
    return (AVE_W if k % 2 == 0 else ST_W) // 2


def grid_ks(H):
    return [k for k in range(-20, 21) if abs(k * PITCH) - hw(k) < H]


def radius_map(N, H):
    c = np.arange(N, dtype=np.float32) - H + 0.5
    return np.hypot(c[None, :], c[:, None]).astype(np.float32)   # [j, i]


def smooth_outer(t, RR):
    """外圈地形抹平（保留谷地大势，去掉实测的小起伏）：31 米箱式三遍，按半径 210 → 350 米渐变过去。"""
    s = t.astype(np.float64)
    R = 15
    for _ in range(3):
        p = np.pad(s, R, mode="edge")
        c = np.cumsum(np.cumsum(p, 0), 1)
        c = np.pad(c, ((1, 0), (1, 0)))
        k = 2 * R + 1
        s = (c[k:, k:] - c[:-k, k:] - c[k:, :-k] + c[:-k, :-k]) / float(k * k)
    w = np.clip((RR - 210.0) / 140.0, 0.0, 1.0)
    w = w * w * (3.0 - 2.0 * w)
    return (t * (1.0 - w) + s * w).astype(np.float32)


def periodic_edge(t, N, H):
    """循环世界：离接缝（|x| 或 |z| = HP）EDGE_BAND 米以内的地形渐变到同一个高度，两头接上没有台阶。"""
    c = np.arange(N, dtype=np.float32) - H + 0.5
    e = HP - np.maximum(np.abs(c)[None, :], np.abs(c)[:, None])      # 离接缝多远（切比雪夫）
    band = (e >= 0) & (e < EDGE_BAND)
    h0 = float(np.median(t[band]))
    w = np.clip((EDGE_BAND - e) / EDGE_BAND, 0.0, 1.0)
    w = w * w * (3.0 - 2.0 * w)
    print("循环世界：周期 %d 米，接缝一圈地形抹到 %.2f 米（原来 %.1f ~ %.1f）" % (PERIOD, h0, float(t[band].min()), float(t[band].max())), flush=True)
    return (t * (1.0 - w) + h0 * w).astype(np.float32)


def in_box(x, z):
    """循环世界的一格 [-HP, HP)：道具只留这里面的（接缝上的路两头各留一半）。"""
    return -HP <= x < HP and -HP <= z < HP


def clip_core(bid, n_info, RR, H, N):
    """实测楼只留核心：重心在 R_KEEP - 6 以内的楼留下，R_KEEP 以外的像素切掉。"""
    flat = bid.ravel()
    area = np.bincount(flat, minlength=n_info).astype(np.float64)
    c = np.arange(N, dtype=np.float64) - H + 0.5
    cx = np.bincount(flat, weights=np.tile(c, N), minlength=n_info) / np.maximum(area, 1)
    cz = np.bincount(flat, weights=np.repeat(c, N), minlength=n_info) / np.maximum(area, 1)
    keep = np.hypot(cx, cz) < R_KEEP - 6.0
    keep[0] = False
    out = np.where(keep[bid] & (RR <= R_KEEP), bid, 0)
    print("实测楼：留 %d 栋（核心 %.0f 米）" % (int(np.count_nonzero(keep[1:] & (area[1:] > 0))), R_KEEP), flush=True)
    return out


def road_cov(N, H, RR):
    """环外路网 + 环形大道的路面覆盖率（0~1）。"""
    cov = np.zeros((N, N), np.float32)
    out = RR > R_RING
    for k in grid_ks(H):
        L = k * PITCH
        h = hw(k)
        a, b = max(L - h + H, 0), min(L + h + H, N)
        cov[:, a:b] = np.where(out[:, a:b], 1.0, cov[:, a:b])
        cov[a:b, :] = np.where(out[a:b, :], 1.0, cov[a:b, :])
    r0, r1 = R_RING - RING_W / 2, R_RING + RING_W / 2
    lim = int(r1) + 2
    xs = np.arange(-lim, lim, dtype=np.float32)
    acc = np.zeros((2 * lim, 2 * lim), np.float32)
    for sz in (np.arange(4) + 0.5) / 4:
        for sx in (np.arange(4) + 0.5) / 4:
            r = np.hypot((xs + sx)[None, :], (xs + sz)[:, None])
            acc += ((r >= r0) & (r < r1)).astype(np.float32)
    acc /= 16.0
    sl = slice(H - lim, H + lim)
    cov[sl, sl] = np.maximum(cov[sl, sl], acc)
    return cov


def clip_roads(roads, H):
    """实测路的中心线只留环以内（道具 / 车道线沿它摆）。"""
    out = []
    for pts, w, k, t in roads:
        cur = []
        for (x0, z0), (x1, z1) in zip(pts, pts[1:]):
            a = (x0 - H, z0 - H)
            b = (x1 - H, z1 - H)
            ia, ib = math.hypot(*a) < R_RING, math.hypot(*b) < R_RING
            if ia and ib:
                if not cur:
                    cur = [(x0, z0)]
                cur.append((x1, z1))
            elif ia != ib:
                # 和圆的交点
                dx, dz = b[0] - a[0], b[1] - a[1]
                A = dx * dx + dz * dz
                B = 2 * (a[0] * dx + a[1] * dz)
                C = a[0] ** 2 + a[1] ** 2 - R_RING ** 2
                disc = max(B * B - 4 * A * C, 0.0)
                s = (-B + math.sqrt(disc)) / (2 * A) if ia else (-B - math.sqrt(disc)) / (2 * A)
                s = min(max(s, 0.0), 1.0)
                q = (a[0] + dx * s + H, a[1] + dz * s + H)
                if ia:
                    if not cur:
                        cur = [(x0, z0)]
                    cur.append(q)
                    if len(cur) > 1:
                        out.append((cur, w, k, t))
                    cur = []
                else:
                    cur = [q, (x1, z1)]
            else:
                if len(cur) > 1:
                    out.append((cur, w, k, t))
                cur = []
        if len(cur) > 1:
            out.append((cur, w, k, t))
    return out


def polylines(H):
    """环外路网 + 环的中心线（像素坐标，和 city_bake 的 roads 同格式：(点, 宽, 种类, 标签)）。
    路口的点两条线共用同一个坐标（红绿灯靠「两条以上大路共用的点」找路口）。"""
    ks = [k for k in grid_ks(H) if abs(k * PITCH) <= HP]
    Ls = [float(k * PITCH) for k in ks]
    out = []
    ring_pts = []
    for k in ks:
        L = float(k * PITCH)
        w = AVE_W if k % 2 == 0 else ST_W
        kind = "primary" if k % 2 == 0 else "tertiary"
        cut = []
        if abs(L) < R_RING:
            s = math.sqrt(R_RING ** 2 - L ** 2)
            cut = [s, -s]
            ring_pts += [(L, s), (L, -s), (s, L), (-s, L)]
        ts = sorted(set([float(-HP), float(HP)] + Ls + cut))
        for vertical in (True, False):
            seg = []
            for a, b in zip(ts, ts[1:]):
                if math.hypot(L, (a + b) / 2) > R_RING:
                    if not seg:
                        seg = [a]
                    seg.append(b)
                else:
                    if len(seg) > 1:
                        out.append(([(L + H, t + H) if vertical else (t + H, L + H) for t in seg], w, kind, {"syn": "1"}))
                    seg = []
            if len(seg) > 1:
                out.append(([(L + H, t + H) if vertical else (t + H, L + H) for t in seg], w, kind, {"syn": "1"}))
    for i in range(72):
        a = math.radians(i * 5.0 + 2.5)
        ring_pts.append((R_RING * math.cos(a), R_RING * math.sin(a)))
    ring_pts.sort(key=lambda p: math.atan2(p[1], p[0]))
    pts = [(x + H, z + H) for x, z in ring_pts]
    out.append((pts + [pts[0]], int(RING_W), "primary", {"syn": "1", "ring": "1"}))
    return out


def crossings(H):
    """环外路口（两条线都在环外）：[(x, z, 竖线半宽, 横线半宽)]，斑马线用。"""
    ks = [k for k in grid_ks(H) if abs(k * PITCH) <= HP]
    out = []
    for kx in ks:
        for kz in ks:
            x, z = kx * PITCH, kz * PITCH
            if math.hypot(x, z) > R_RING + RING_W / 2 + 30:
                out.append((float(x), float(z), hw(kx), hw(kz)))
    return out


def _split(a0, a1, n, gap):
    w = (a1 - a0 - gap * (n - 1)) / n
    return [(int(round(a0 + i * (w + gap))), int(round(a0 + i * (w + gap) + w))) for i in range(n)]


def lots(H, rng):
    """街区里摆楼。返回 (楼 [(x0, z0, x1, z1, 高, 标签)], 绿地 [(种类, x0, z0, x1, z1)])。只摆循环那一格 [-HP, HP] 以内的街区。"""
    ks = [k for k in grid_ks(H) if abs(k * PITCH) <= HP]
    blocks = []
    for a, b in zip(ks, ks[1:]):
        x0, x1 = a * PITCH + hw(a) + SETBACK, b * PITCH - hw(b) - SETBACK
        for c, d in zip(ks, ks[1:]):
            z0, z1 = c * PITCH + hw(c) + SETBACK, d * PITCH - hw(d) - SETBACK
            x0c, x1c, z0c, z1c = max(x0, -H + 4), min(x1, H - 4), max(z0, -H + 4), min(z1, H - 4)
            if x1c - x0c < 24 or z1c - z0c < 24:
                continue
            nx = 0.0 if x0c <= 0 <= x1c else min(abs(x0c), abs(x1c))
            nz = 0.0 if z0c <= 0 <= z1c else min(abs(z0c), abs(z1c))
            blocks.append((x0c, z0c, x1c, z1c, math.hypot(nx, nz)))
    # 地标塔：每个目标点挑离它最近、不在绿带里的街区
    tower_at = {}
    for R, ang, th in TOWERS_NEAR + TOWERS_FAR:
        tx, tz = R * math.cos(math.radians(ang)), -R * math.sin(math.radians(ang))
        best = min((bk for bk in blocks if bk[4] >= R_BELT),
                   key=lambda bk: math.hypot((bk[0] + bk[2]) / 2 - tx, (bk[1] + bk[3]) / 2 - tz))
        tower_at[best[:4]] = (R, th)
    blds, greens = [], []
    for x0, z0, x1, z1, rnear in blocks:
        if rnear < R_BELT:
            greens.append(("belt", x0, z0, x1, z1))
            continue
        cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
        r = math.hypot(cx, cz)
        near = r < 430
        if (x0, z0, x1, z1) in tower_at:
            far = tower_at[(x0, z0, x1, z1)][0] > 500
            th = tower_at[(x0, z0, x1, z1)][1]
            sx = int(rng.choice([40, 44, 48]))
            sz = int(rng.choice([40, 44, 48]))
            bx0, bz0 = int(cx - sx / 2), int(cz - sz / 2)
            h = th if th > 0 else float(rng.uniform(110, 165) if far else rng.uniform(150, 200))
            blds.append((bx0, bz0, bx0 + sx, bz0 + sz, round(h, 1), "tower"))
            greens.append(("plaza", x0, z0, x1, z1))
            continue
        pats = ["plaza", "2x2", "2x1", "3x2", "court", "big"]
        p = [0.10, 0.34, 0.20, 0.14, 0.12, 0.10] if near else [0.08, 0.30, 0.25, 0.20, 0.10, 0.07]
        pat = pats[int(rng.choice(len(pats), p=p))]

        def hgt(kind):
            u = rng.random()
            if kind == "low":
                return float(rng.uniform(8, 17))
            if kind == "slab":
                return float(rng.uniform(16, 40))
            if near:
                return float(rng.uniform(12, 22) if u < 0.25 else (rng.uniform(24, 48) if u < 0.72 else rng.uniform(52, 90)))
            return float(rng.uniform(9, 18) if u < 0.4 else (rng.uniform(20, 38) if u < 0.85 else rng.uniform(42, 70)))

        def add(a0, b0, a1, b1, h, tag, inset=3):
            i0, i1, j0, j1 = (int(rng.integers(0, inset + 1)) for _ in range(4))
            blds.append((a0 + i0, b0 + j0, a1 - i1, b1 - j1, round(h, 1), tag))

        if pat == "plaza":
            greens.append(("plaza", x0, z0, x1, z1))
        elif pat == "2x2":
            for a0, a1 in _split(x0, x1, 2, 10):
                for b0, b1 in _split(z0, z1, 2, 10):
                    if rng.random() < 0.12:
                        continue      # 空出来的地块：小停车场 / 口袋广场
                    add(a0, b0, a1, b1, hgt("mid"), "mid")
        elif pat == "2x1":
            if rng.random() < 0.5:
                for a0, a1 in _split(x0, x1, 2, 12):
                    add(a0, z0, a1, z1, hgt("slab"), "slab")
            else:
                for b0, b1 in _split(z0, z1, 2, 12):
                    add(x0, b0, x1, b1, hgt("slab"), "slab")
        elif pat == "3x2":
            xs_, zs_ = (_split(x0, x1, 3, 9), _split(z0, z1, 2, 10)) if rng.random() < 0.5 else (_split(x0, x1, 2, 10), _split(z0, z1, 3, 9))
            for a0, a1 in xs_:
                for b0, b1 in zs_:
                    if rng.random() < 0.1:
                        continue
                    add(a0, b0, a1, b1, hgt("low"), "low", 2)
        elif pat == "court":
            # 回字楼：四条边、一条边中间开口（进院子的口）
            t = 16
            h = float(rng.uniform(14, 28))
            gap_side = int(rng.integers(4))
            sides = [(x0, z0, x1, z0 + t), (x0, z1 - t, x1, z1), (x0, z0 + t, x0 + t, z1 - t), (x1 - t, z0 + t, x1, z1 - t)]
            for si, (a0, b0, a1, b1) in enumerate(sides):
                if si == gap_side:
                    if si < 2:
                        m = (a0 + a1) // 2
                        blds.append((a0, b0, m - 7, b1, round(h, 1), "court"))
                        blds.append((m + 7, b0, a1, b1, round(h, 1), "court"))
                    else:
                        m = (b0 + b1) // 2
                        blds.append((a0, b0, a1, m - 7, round(h, 1), "court"))
                        blds.append((a0, m + 7, a1, b1, round(h, 1), "court"))
                else:
                    blds.append((a0, b0, a1, b1, round(h + float(rng.uniform(-2, 2)), 1), "court"))
            greens.append(("yard", x0 + t, z0 + t, x1 - t, z1 - t))
        else:   # big：一整栋矮胖的商场 / 体育馆
            add(x0 + 4, z0 + 4, x1 - 4, z1 - 4, float(rng.uniform(14, 26)), "big", 4)
    print("外圈：街区 %d、楼 %d、绿地 %d、地标塔 %d" % (len(blocks), len(blds), len(greens), sum(1 for b in blds if b[5] == "tower")), flush=True)
    return blds, greens


def green_mask(N, H, RR, greens):
    g = np.zeros((N, N), bool)
    for kind, x0, z0, x1, z1 in greens:
        g[z0 + H:z1 + H, x0 + H:x1 + H] = True
        if kind in ("belt", "plaza"):
            # 十字铺装路（5 米宽）+ 中间一块铺装小广场
            cx, cz = (x0 + x1) // 2 + H, (z0 + z1) // 2 + H
            g[z0 + H:z1 + H, cx - 2:cx + 3] = False
            g[cz - 2:cz + 3, x0 + H:x1 + H] = False
            g[cz - 9:cz + 10, cx - 9:cx + 10] = False
    g &= RR > R_RING + RING_W / 2 + 5
    return g
