"""CO-01 · 一处处地方：南岸镇子、沙滩、东岸滨水步道、潮見島、峠顶、地标、植被。"""
import numpy as np, cv2
import layout as L
from layout import frac_near, SEA, EDGE_Y
from terrain import sample
from geo import *
from scene import *
import props


def lot(S, kind, x, z, yaw, y=None):
    w, d, h = props.SIZE[kind]; c, s = np.cos(yaw), np.sin(yaw)
    q = np.array([(x + c * a * w / 2 + s * b * d / 2, z - s * a * w / 2 + c * b * d / 2) for a in (-1, 1) for b in (-1, 1)])
    hs = sample(S.H, q); y = hs.max() - .05 if y is None else y
    if hs.max() - hs.min() > 3.2: return False
    S.put(kind, x, y, z, yaw); S.solid(x, z, (c, -s), w / 2 + .1, d / 2 + .1, y + h * .82, y + h * .82, y - 3.5); return True


def coast_at(x):
    """海滨大道南段在某个 x 处的 (路面高, 路中心 z)"""
    c = L.ROADS["coast"]; i = int(np.argmin(np.hypot(c["p"][:, 0] - x, c["p"][:, 1] - 1113))); return float(c["y"][i]), float(c["p"][i, 1])


# 镇子的横巷（D 级步行巷：铺装 8 米、楼到楼 11 米）+ 贴铁轨一条小路。房子各排正面对齐巷子，背靠背两排之间留 1 米。
LANES = ((1004.4, 8.0), (1032.4, 8.0), (1060.4, 8.0))
RLANE = (1077.5, 1085.0)                     # 铁轨边小路（北边界、南边界；南边贴铁轨护栏 1085.35，道床边 1085.7）
FRONT = 1.5                                  # 房前到巷子铺装的距离
# (正面线 z, 朝向：-1 = 朝北 / +1 = 朝南, 开店概率)
ROWS = ((981.9, -1, .3), (998.9, 1, 0), (1009.9, -1, 0), (1026.9, 1, 0), (1037.9, -1, 0), (1054.9, 1, .4), (1065.9, -1, .6))
STATION = (14.0, 90.0)                       # 浜町駅站前广场（x 范围，在 x=0 那一块）
RFIL = 4.0                                   # 巷口倒圆半径


def ground_quads(S, g, xs, z0, z1, cut, layer, col, edge=None, lift=.07):
    """贴地铺装：沿 x 的站点 xs，每站横向切成 cut（0..1 的比例）几条，各点按地形取高。z0 / z1 可以是逐站数组。edge = (宽, 颜色)：两边各一条边沟"""
    xs = np.asarray(xs, float); z0 = np.broadcast_to(np.asarray(z0, float), xs.shape); z1 = np.broadcast_to(np.asarray(z1, float), xs.shape)
    lines = [z0 + (z1 - z0) * f for f in cut]
    if edge is not None: lines = [z0, z0 + edge[0]] + [z0 + (z1 - z0) * f for f in cut[1:-1]] + [z1 - edge[0], z1]
    P = [np.stack([xs, sample(S.H, np.stack([xs, z], 1)) + lift, z], 1) for z in lines]; k = 1 / span(layer)
    for j in range(len(P) - 1):
        a, b, c, d = P[j][:-1], P[j][1:], P[j + 1][1:], P[j + 1][:-1]; n = np.cross(d - a, b - a); n /= np.linalg.norm(n, axis=1)[:, None]; n *= np.sign(n[:, 1:2])
        lay, co = (FLAT, edge[1]) if edge is not None and j in (0, len(P) - 2) else (layer, col); kk = 1 / span(lay); q = lambda v: v[:, [0, 2]] * kk
        g.quads(a, b, c, d, n, lay, q(a), q(b), q(c), q(d), co)


def fillet(S, g, xs, zs, sx, sz, R, layer, col, seg=6, lift=.07):
    """巷口倒圆：角点 (xs, zs)（人行道外沿 × 巷子边线），sx 朝块内、sz 离开巷子；四分之一圆弧凹向角点"""
    cx, cz = xs + sx * R, zs + sz * R; t = np.linspace(0, np.pi / 2, seg + 1); arc_ = np.stack([cx - sx * R * np.cos(t), cz - sz * R * np.sin(t)], 1)
    h = lambda x, z: float(sample(S.H, [(x, z)])[0]) + lift; o = V(xs, h(xs, zs), zs); k = 1 / span(layer)
    for A, B in zip(arc_[:-1], arc_[1:]):
        a, b = V(A[0], h(*A), A[1]), V(B[0], h(*B), B[1]); g.quads(o, a, b, b, V(0, 1, 0), layer, o[[0, 2]] * k, a[[0, 2]] * k, b[[0, 2]] * k, b[[0, 2]] * k, col)


def town(S):
    r = np.random.default_rng(12); homes = ["home%d" % i for i in range(6)]; shops = ["shop%d" % i for i in range(4)]; used = 0; g = S.st
    PV, GUT = C(.97, .95, .94), C(.80, .81, .84); sw = 4.5 + 1.25      # 南北支路人行道外沿（路中心起）
    for bx in range(-720, 720, 240):
        x0, x1 = bx + 11, bx + 229
        for z, face, shp in ROWS:
            x = x0 + r.uniform(0, 3)
            while x < x1 - 9:
                k = shops[r.integers(4)] if r.random() < shp else homes[r.integers(6)]
                w, d, _ = props.SIZE[k]; cx = x + w / 2 + .6
                if cx + w / 2 > x1: break
                if z > 1062 and bx == 0 and cx + w / 2 > STATION[0] - 2 and cx - w / 2 < STATION[1] + 2: x += w + 2; continue      # 站前广场让位
                cz = z - face * (d / 2 + r.uniform(0, max(0.0, min(.3, 8.0 - d))))      # 往后退的量不超过 8 米进深，背靠背至少 1 米
                if r.random() < .14: S.put("sakura%d" % r.integers(2), cx, S.h(cx, cz), cz, r.uniform(0, 6), r.uniform(.8, 1.05)); x += 9; continue
                yb = None
                if face > 0:      # 朝南的排正面在下坡一侧：地坪按门前地面定，背后埋进坡里（最多 0.8 米），门不再悬在 1 米高的石基上
                    fz = cz + d / 2 + .6; hf = sample(S.H, [(cx + o * w * .4, fz) for o in (-1, 0, 1)]).max()
                    hb = sample(S.H, [(cx + a * w / 2, cz + b * d / 2) for a in (-1, 1) for b in (-1, 1)]).max(); yb = max(hf, hb - .8) - .05
                used += lot(S, k, cx, cz, 0 if face > 0 else np.pi, yb); x += w + r.uniform(3.2, 5.8)
        # 三条横巷：8 米铺装 + 两边 0.35 米边沟；巷口四角倒圆
        xs = np.arange(bx + 5.0, bx + 235.1, 5.0)
        for zc, w in LANES:
            ground_quads(S, g, xs, zc - w / 2, zc + w / 2, (0, .5, 1), PAVER, PV, (.35, GUT)); S.T["pave2"].append((bx + 5, zc - w / 2, bx + 235, zc + w / 2))
            for sx, xe in ((1, bx + sw), (-1, bx + 240 - sw)):
                for sz in (-1, 1): fillet(S, g, xe, zc + sz * w / 2, sx, sz, RFIL, PAVER, PV); S.T["pave2"].append((min(xe, xe + sx * RFIL), min(zc + sz * w / 2, zc + sz * (w / 2 + RFIL)), max(xe, xe + sx * RFIL), max(zc + sz * w / 2, zc + sz * (w / 2 + RFIL))))
        # 铁轨边小路：浜町駅站台 / 楼梯那一段收窄到站台前沿
        za, zb = RLANE; zr = np.where((xs > 19) & (xs < 82), 1080.9, zb)
        ground_quads(S, g, xs, za, zr, (0, .5, 1), HERRING, PV); S.T["pave2"].append((bx + 5, za, bx + 235, zb))
        for sx, xe in ((1, bx + sw), (-1, bx + 240 - sw)): fillet(S, g, xe, za, sx, -1, RFIL, HERRING, PV); S.T["pave2"].append((min(xe, xe + sx * RFIL), za - RFIL, max(xe, xe + sx * RFIL), za))
        # 铁轨护栏（白管栏 + 碰撞），站台那一段不拦
        fx = np.arange(bx + 8.0, bx + 232.1, 8.0); fz = zb + .35
        for a, b in runs(~((fx > STATION[0] - 2) & (fx < STATION[1] + 2))):
            if b <= a: continue
            q = np.stack([fx[a:b + 1], sample(S.H, np.stack([fx[a:b + 1], 0 * fx[a:b + 1] + fz], 1)), 0 * fx[a:b + 1] + fz], 1); pipe_rail(S, q, 1.05, every=3.2)
            for A, B in zip(q[:-1], q[1:]): S.solid((A[0] + B[0]) / 2, fz, (1, 0), (B[0] - A[0]) / 2, .12, A[1] + 1.05, B[1] + 1.05, min(A[1], B[1]) - .3)
        # 电线杆 + 电线：每条巷一侧（交替南北）；路灯在另一侧、错开半档
        for i, (zc, w) in enumerate(LANES):
            sd = 1 if i % 2 == 0 else -1; zp = zc + sd * (w / 2 - .5); zl = zc - sd * (w / 2 - .45); ps = np.arange(bx + 20, bx + 225, 38.0)      # 杆子立在铺装边沟里，横担离房檐 1 米以上
            for x in ps: S.put("epole", x, S.h(x, zp) + .07, zp, np.pi / 2)
            for a, b in zip(ps[:-1], ps[1:]):
                for o, h in ((-.9, 7.35), (.45, 7.35), (.9, 7.35)): wire(S, V(a, S.h(a, zp) + h, zp + o), V(b, S.h(b, zp) + h, zp + o), .8, 4)
            for x in ps[:-1] + 19: S.put("lamp", x, S.h(x, zl) + .07, zl, 0 if sd > 0 else np.pi)
        if bx == 0:      # 站前广场：L3 到铁轨小路之间铺满，几棵樱花 + 长椅
            xs2 = np.arange(STATION[0], STATION[1] + .1, 4.0); z0 = LANES[2][0] + LANES[2][1] / 2
            ground_quads(S, g, xs2, z0, za, (0, .25, .5, .75, 1), PAVER, C(.98, .96, .93)); S.T["pave2"].append((STATION[0], z0, STATION[1], za))
            for x in (24.0, 44.0, 64.0, 84.0):
                g.box((x, S.h(x, 1070.5) - .1, 1070.5), (3.2, .55, 3.2), 0, STONE, C(.90, .90, .93), topc=C(.50, .72, .40), top=GRASS); S.sbox((x, S.h(x, 1070.5) - .1, 1070.5), (3.2, .55, 3.2)); S.put("sakura%d" % (int(x) % 2), x, S.h(x, 1070.5) + .45, 1070.5, x, .95)
                S.put("bench", x + 6, S.h(x + 6, 1070.5), 1070.5, np.pi / 2)
    print("镇子", used, "栋")
    # 南北支路两侧行道樱花：避开巷口（含倒圆）
    zt = [z for z in np.arange(985.0, 1076.0, 6.5) if all(abs(z - zc) > w / 2 + RFIL + 1.8 for zc, w in LANES) and z < RLANE[0] - RFIL - 1.8]
    for x in range(-720, 721, 240):
        for z in zt:
            for sd in (-1, 1): S.put("sakura%d" % ((int(z) // 2 + sd) % 2), x + sd * 7.6, S.h(x + sd * 7.6, z), z, z + sd, .92 + .1 * np.sin(z))
        S.put("sign40", x + 6.2, S.h(x + 6.2, 985), 985, 0)
    # 海滨大道海侧：防浪堤、白栏杆、椰子树、灯、下沙滩的台阶
    gapx = [-600, -360, -120, 120, 360, 600, 840]; t = np.arange(-850, 868, 8.0); cc = [coast_at(x) for x in t]
    pts = np.array([(x, y, z + 8.0) for x, (y, z) in zip(t, cc)]); ok = np.array([min(abs(x - g) for g in gapx) > 5.5 for x in t])
    for a, b in runs(ok):
        if b <= a: continue
        q = pts[a:b + 1]; S.st.sweep(q, [(-.35, 0), (-.35, .55), (.35, .55), (.6, -4.5)], [FLAT, FLAT, CONCRETE], [C(.93, .94, .95), C(.97, .97, .98), C(.80, .83, .88)])
        pipe_rail(S, q + V(0, .55, 0), .7, every=3.2)
        for A, B in zip(q[:-1], q[1:]): S.solid((A[0] + B[0]) / 2, (A[2] + B[2]) / 2, (1, 0), 4.0, .4, A[1] + .55, B[1] + .55, A[1] - 3)
    for g in gapx: y, zz = coast_at(g); stairs(S, (g, y + .02, zz + 7.4), (g, max(S.h(g, zz + 13), 2.4), zz + 12.8), 9.0, layer=CONCRETE)
    far = lambda x: min(abs(x - g) for g in gapx) > 6
    for x in np.arange(-836, 860, 24.0):
        if far(x): z = coast_at(x)[1] + 6.6; S.put("palm", x, S.h(x, z), z, x, .95 + .12 * np.sin(x))
    for x in np.arange(-824, 860, 48.0):
        if far(x): y, z = coast_at(x); S.put("bench", x, y + .12, z + 6.6, 0)
    # 沙滩：阳伞、海之家、小船、礁石
    for x in np.arange(-790, 850, 15.0):
        if r.random() < .55: z = 1140 + r.uniform(0, 22); S.put("parasol", x + r.uniform(-4, 4), S.h(x, z), z, r.uniform(-.3, .3))
    for i, x in enumerate((-470, -250, 180, 450, 700)): lot(S, "shop%d" % (i % 3), x, 1136, 0)
    for x in (-700, -420, 300, 560, 780): S.put("boat", x, S.h(x, 1166) + .3, 1166, r.uniform(0, 6))
    for x in np.arange(-900, 960, 60.0): z = 1180 + r.uniform(-6, 12); S.put("rocks", x, min(S.h(x, z), 2.2) - .2, z, r.uniform(0, 6), r.uniform(.6, 1.3))
    for x, i in ((560, 4), (-540, 4), (-780, 5), (800, 6)):
        y, z = coast_at(x); p = V(x, y, z - 6.2); S.st.prism(p, 6, .09, .09, 4.6, FLAT, C(.8, .83, .88))
        for s in (1, -1): S.st.sign(p + V(-1.4 * s, 3.0, .12 * s), V(s, 0, 0), 2.8, .7, V(0, 0, s), 3, i, C(1, 1, 1, .05))


def east(S):
    """东岸：环城大道 → 花坡 → 下层滨水步道；石板码头、小鸟居门、摩天轮"""
    r = np.random.default_rng(4); g = S.st
    z = np.arange(-1000, 1061, 20.0); P3 = np.stack([0 * z + 1030, 0 * z + 6.06, z], 1); g.sweep(P3, [(-30.6, 0), (30.6, 0)], PAVER, C(.98, .97, .97)); S.T["pave2"].append((999.5, -1000, 1060.6, 1060))
    g.sweep(P3 + V(5, .015, 0), [(-1.6, 0), (1.6, 0)], HERRING, C(1, .90, .84))
    g.sweep(np.stack([0 * z + 1061, 0 * z + 6.06, z], 1)[::-1], [(-.5, -11), (-.5, .34), (.3, .34), (.3, 0)], [CONCRETE, FLAT, FLAT], [C(.74, .80, .88), C(.97, .97, .98), C(.92, .93, .95)])
    for a, b in ((-1000, -5), (5, 405), (435, 1060)):
        q = np.array([(1060.9, 6.4, v) for v in np.linspace(a, b, max(2, int((b - a) / 12)))]); pipe_rail(S, q, .85, every=3.0); m = (a + b) / 2; S.solid(1060.9, m, (0, 1), (b - a) / 2, .5, 6.4, 6.4, -4)
    for zz in range(-840, 841, 240): stairs(S, (977.5, EDGE_Y + .1, zz), (999.0, 6.08, zz), 12)
    for zz in np.arange(-980, 1000, 20.0):
        d = (zz + 840) % 240
        if min(d, 240 - d) < 12: continue
        bs = abs(abs(zz) - 720) < 16          # CU-01 湾岸线高架两头的匝道 / 桥台（z = ±720，x 977~1012）：花坡和步道西侧不种
        ap = abs(zz + 240.5) < 18             # CU-01 悬索桥引桥（z = -240.5 ±14，x 976~1075 从步道头上过）：桥下不种樱花
        if not bs and not ap: S.put("sakura%d" % (int(zz / 20) % 2), 1004.5, 6.06, zz, zz, 1.05)
        S.put("lantern", 1058.6, 6.06, zz + 10, 0)
        if int(zz / 20) % 2: S.put("bench", 1057.5, 6.06, zz, np.pi / 2); S.put("planter", 1010, 6.06, zz + 8, np.pi / 2)
        for k in range(3):
            xx, z2 = 984 + k * 5 + r.uniform(-1, 1), zz + r.uniform(-8, 8)
            if abs(abs(z2) - 720) > 16: rot = r.uniform(0, 6); (S.put("flowers", xx, S.h(xx, z2), z2, rot, 1.2) if abs(z2 + 240.5) > 16 else None)      # 引桥桥台 / 第一跨底下的草坡不放花（随机数照旧取，别处的花不挪）
    # 步道中间：石沿花坛（棕榈 + 花草）、横向砖带、遮阳伞
    shops = [-304, -300, -330, -620, -560, 160, 220, 640, 700, 760, 420] + list(range(-840, 841, 240))
    for zz in np.arange(-985, 1050, 15.0):
        g.flat((1000.5, 6.075, zz - .6), (1060, 6.075, zz - .6), (1060, 6.075, zz + .6), (1000.5, 6.075, zz + .6), V(0, 1, 0), HERRING, C(.90, .93, 1.0))
        k = int((zz + 985) / 15)
        if k % 2 == 0 or min(abs(zz - q) for q in shops) < 20: continue
        if abs(zz + 240.5) < 18: continue      # 引桥底下：这排花坛让给引桥 P2 墩（x 1024，柱脚自带石沿花坛），东排遮阳伞也不放
        for bx, ln in ((1024.0, 9.0), (1046.0, 6.0)):
            if bx > 1040 and k % 4 == 1: S.put("parasol", bx, 6.06, zz, k, 1.15); continue
            g.box((bx, 6.06, zz), (3.0, .5, ln), 0, STONE, C(.90, .90, .93), topc=C(.98, .98, .98)); g.flat((bx - 1.2, 6.58, zz - ln / 2 + .3), (bx + 1.2, 6.58, zz - ln / 2 + .3), (bx + 1.2, 6.58, zz + ln / 2 - .3), (bx - 1.2, 6.58, zz + ln / 2 - .3), V(0, 1, 0), GRASS, C(.86, 1, .86)); S.sbox((bx, 6.06, zz), (3.0, .5, ln))
            S.put("palm", bx, 6.5, zz, k * 1.7, 1.0 if bx < 1040 else .85)
            for q in (-1, 1): S.put("flowers", bx, 6.5, zz + q * ln * .28, k + q, .9)
    # 码头：大块石板、灯、门、樱花
    zc, w = 420.0, 26.0; A, B = 1061.0, 1236.0
    g.flat((A, 6.1, zc - w / 2), (B, 6.1, zc - w / 2), (B, 6.1, zc + w / 2), (A, 6.1, zc + w / 2), V(0, 1, 0), PAVER, C(.98, .98, .99)); S.solid((A + B) / 2, zc, (1, 0), (B - A) / 2, w / 2, 6.1, 6.1, 4.2); rc = C(.26, .34, .46)
    for sd in (-1, 1):
        g.face((A if sd > 0 else B, 4.2, zc + sd * w / 2), (sd, 0, 0), B - A, 1.9, V(0, 0, sd), STONE, C(.70, .76, .86), C(.92, .93, .95)); pipe_rail(S, np.array([(v, 6.1, zc + sd * (w / 2 - .3)) for v in np.linspace(A + 1, B - .3, 14)]), 1.05, 3.2, rc)
        g.flat((A, 6.12, zc + sd * (w / 2 - 1.3)), (B, 6.12, zc + sd * (w / 2 - 1.3)), (B, 6.12, zc + sd * (w / 2)), (A, 6.12, zc + sd * (w / 2)), V(0, 1, 0), FLAT, C(.86, .88, .93))
    g.face((B, 4.2, zc + w / 2), (0, 0, -1), w, 1.9, V(1, 0, 0), STONE, C(.7, .76, .86), C(.92, .93, .95)); pipe_rail(S, [(B - .3, 6.1, zc - w / 2 + .3), (B - .3, 6.1, zc + w / 2 - .3)], 1.05, 3.2, rc)
    g.flat((A, 4.2, zc - w / 2), (B, 4.2, zc - w / 2), (B, 4.2, zc + w / 2), (A, 4.2, zc + w / 2), V(0, -1, 0), FLAT, C(.42, .56, .68))
    for x in np.arange(A + 8, B, 18.0): [g.prism((x, -4, zc + s), 8, 1.1, .95, 8.4, CONCRETE, C(.46, .64, .72), C(.86, .9, .93), False) for s in (-9, 0, 9)]
    for x in np.arange(A + 12, B - 4, 20.0): [S.put("lantern", x, 6.1, zc + s * (w / 2 - 1.9), 0) for s in (-1, 1)]
    for x in np.arange(A + 22, B - 30, 40.0):
        for s in (-1, 1): g.box((x, 6.1, zc + s * 7), (3.4, .6, 3.4), 0, STONE, C(.90, .90, .93), topc=C(.50, .72, .40), top=GRASS); S.put("sakura%d" % (int(x) % 2), x, 6.6, zc + s * 7, x, .95); S.sbox((x, 6.1, zc + s * 7), (3.4, .6, 3.4))
    gate(S, (B - 14, 6.1, zc), np.pi / 2, 9.5, 8.5, C(.90, .34, .26)); gate(S, (A + 8, 6.1, zc), np.pi / 2, 9.5, 8.5, C(.90, .34, .26))
    S.marks.append(("wheel", 1030, 36.0, -330.0))
    for a in (-1, 1): [g.beam((1030 + a * 13, 6, -330 + q * 4), (1030, 36, -330 + q * 2.4), 1.2, 1.2, FLAT, WHITE) for q in (-1, 1)]
    g.beam((1030, 36, -334), (1030, 36, -326), 2.2, 2.2, FLAT, C(.96, .46, .52)); g.box((1030, 6.0, -330), (30, .5, 14), 0, FLAT, C(.92, .93, .96), topc=C(.98, .86, .88)); S.sbox((1030, 6, -330), (30, .5, 14))
    lot(S, "shop1", 1046, -304, -np.pi / 2, 6.06); lot(S, "shop0", 1014, -300, np.pi / 2, 6.06)
    for zz in (-620, -560, 160, 220, 640, 700, 760): lot(S, "shop%d" % (abs(zz) // 20 % 4), 1018, zz, np.pi / 2, 6.06)
    for zz in (-480, -440, 520, 560, 600, 820): S.put("boat", 1072, 2.2, zz, r.uniform(-.3, .3), 1.5)


def gate(S, p, yaw, w, h, c):
    g = G(); dk = C(.24, .26, .34)
    for s in (-1, 1): g.prism((s * w / 2, 0, 0), 10, .42, .36, h, FLAT, dim(c, .9), c, False); g.prism((s * w / 2, 0, 0), 10, .58, .52, .8, FLAT, dk)
    g.box((0, h * .80, 0), (w + .6, .46, .40), 0, FLAT, c, bottom=True); g.box((0, h, 0), (w + 2.2, .46, .62), 0, FLAT, c, bottom=True); g.box((0, h * .80 + .46, 0), (.7, h * .2 - .46, .3), 0, FLAT, C(.98, .86, .46))
    for s in (1, -1): g.slab(V(-w / 2 - 1.6, h + .46, .5 * s), V(w / 2 + 1.6, h + .46, .5 * s), V(w / 2 + 1.7, h + .86, 0), V(-w / 2 - 1.7, h + .86, 0), FLAT, dk, n=V(0, 1, s))
    S.st.add(g, p, yaw)
    for s in (-1, 1): q = V(*p) + V(np.cos(yaw), 0, -np.sin(yaw)) * s * w / 2; S.sbox((q[0], q[1], q[2]), (.9, h, .9))


def island(S):
    r = np.random.default_rng(8); cx, cz = L.ISLE; g = S.st; gy = S.h(cx, cz - 108); e = L.ROADS["island"]["p"][-1]; red = C(.94, .38, .34)
    gate(S, (e[0], S.h(e[0], e[1] + 6), e[1] + 6), 0, 8.5, 8.0, C(.88, .28, .22)); [S.put("lantern", e[0] + s * 8, S.h(e[0] + s * 8, e[1] + 6), e[1] + 6) for s in (-1, 1)]
    tx, tz = cx + 8, cz + 45; ty = S.h(tx, tz)      # 山顶灯塔
    g.prism((tx, ty - 3, tz), 20, 12, 12, 3.4, STONE, C(.9, .9, .93)); S.solid(tx, tz, (1, 0), 10.5, 10.5, ty + .4, ty + .4, ty - 3); g.prism((tx, ty + .4, tz), 14, 3.6, 2.5, 34, FLAT, C(.86, .90, .95), WHITE, False)
    for y in (8, 18): g.prism((tx, ty + y, tz), 14, 3.67 - y / 34 * 1.1, 3.67 - (y + 4) / 34 * 1.1, 4, FLAT, red, red, False)
    g.prism((tx, ty + 34.4, tz), 14, 4.8, 5.4, .8, FLAT, C(.90, .92, .95)); g.prism((tx, ty + 35.2, tz), 14, 3.2, 3.2, 3.6, FLAT, C(.5, .72, .86, .4), C(.8, .95, 1, .5), False); g.prism((tx, ty + 38.8, tz), 14, 3.9, .3, 2.6, FLAT, red); g.beam((tx, ty + 41, tz), (tx, ty + 46, tz), .14, .14, FLAT, GREY); S.sbox((tx, ty - 3, tz), (6.4, 38, 6.4))
    px = (cx - 46, cz + 6); py = S.h(*px); g.box((px[0], py - 4, px[1]), (17, 4.6, 14), 0, STONE, C(.84, .84, .90), topc=C(.95, .95, .97), top=PAVER); S.sbox((px[0], py - 4, px[1]), (17, 4.6, 14)); k = G(); rr = C(.86, .28, .22)      # 小社
    k.box((0, 0, 0), (9, .7, 7), 0, WOOD, WOODC); [k.prism((x, .7, z), 8, .22, .22, 3.2, FLAT, rr, cap=False) for x in (-3.8, 3.8) for z in (-2.8, 2.8)]; k.box((0, .7, -.6), (6, 3.0, 4), 0, SHOJI, WHITE)
    h = 3.9; a, b, c, d, p, q = V(-6.2, h, 5), V(6.2, h, 5), V(6.2, h, -5), V(-6.2, h, -5), V(-3, h + 3, 0), V(3, h + 3, 0); rc = C(.40, .56, .62)
    k.slab(a, b, q, p, KAWARA, rc, n=V(0, 1, 1)); k.slab(c, d, p, q, KAWARA, rc, n=V(0, 1, -1)); k.slab(b, c, q, q, KAWARA, rc, n=V(1, 1, 0)); k.slab(d, a, p, p, KAWARA, rc, n=V(-1, 1, 0)); k.beam(p, q, .5, .5, FLAT, C(.98, .84, .42)); k.slab(a, b, c, d, WOOD, WOODC, n=V(0, -1, 0)); g.add(k, (px[0], py + .6, px[1]), 0)
    for i, (dx, dz, yw) in enumerate(((-40, -98, 0), (-26, -100, 0), (30, -100, 0), (44, -96, -.2), (-52, -82, .3), (58, -80, -.3), (-34, -78, 0), (24, -78, 0), (38, -76, 0), (70, -40, -.6))): lot(S, ("shop%d" % (i % 4)) if i < 4 else "home%d" % (i % 6), cx + dx, cz + dz, yw + np.pi)
    for i in range(260):
        a, d = r.uniform(0, 6.28), r.uniform(20, 135); x, z = cx + np.cos(a) * d * 1.1, cz + np.sin(a) * d * .9; y = S.h(x, z)
        if y < 8 or np.hypot(x - tx, z - tz) < 16 or np.hypot(x - px[0], z - px[1]) < 15 or z < cz - 66: continue
        S.put("clump%d" % (i % 3), x, y - .4, z, a, r.uniform(.6, 1.05)) if i % 5 else S.put("sakura%d" % (i % 2), x, y, z, a, 1.1)
    for i in range(46): a = i / 46 * 6.28; x, z = cx + np.cos(a) * 138 * 1.1, cz + np.sin(a) * 138 * .9; S.put("rocks", x, max(S.h(x, z), .6), z, a, r.uniform(1.2, 2.8))


def summit(S):
    g = S.st; x, y, z = -1232.0, 171.0, -1372.0; a = np.linspace(-.35, np.pi * .62, 16); pipe_rail(S, np.array([(x + np.cos(t) * 25, y, z + np.sin(t) * 25) for t in a]), 1.1, 2.4)
    for t in a[1::3]: S.put("bench", x + np.cos(t) * 22.5, y, z + np.sin(t) * 22.5, np.pi / 2 - t)
    p = V(x - 4, y, z + 6); [g.prism(p + V(s * 1.7, 0, 0), 8, .16, .16, 3.2, FLAT, C(.50, .36, .30), cap=False) for s in (-1, 1)]; g.box(p + V(0, 1.7, 0), (3.8, 1.3, .14), 0, WOOD, WOODC)
    for s in (1, -1): g.sign(p + V(-1.7 * s, 1.95, .1 * s), V(s, 0, 0), 3.4, .85, V(0, 0, s), 3, 7, C(1, 1, 1, .05))
    for i, (dx, dz) in enumerate(((-8, -12), (-3, -12.5), (2, -13))): S.put("car%d" % (i + 1), x + dx, y, z + dz, np.pi); S.sbox((x + dx, y, z + dz), (1.9, 1.35, 4.3))
    lot(S, "shop1", x - 12, z - 2, np.pi / 2, y); S.put("vending", x - 11, y, z + 6, np.pi / 2); S.put("phonebox", x - 11, y, z + 9, np.pi / 2)
    for dx, dz in ((-40, -4), (-52, -20), (-20, 18), (-64, -30)): S.put("sakura%d" % (dx // 4 % 2), x + dx, S.h(x + dx, z + dz), z + dz, dx, 1.2)


def landmarks(S):
    f = S.far; w = C(.95, .96, .98); X = 2360.0      # 远处的大吊桥（只看得到、走不到）
    for z in (-620, 620):
        for s in (-13, 13): f.box((X + s, -8, z), (7, 196, 9), 0, FLAT, C(.62, .76, .88), w)
        for y in (52, 104, 150, 180): f.box((X, y, z), (26, 5, 7), 0, FLAT, w, bottom=True)
    f.box((X, 46, 0), (24, 4.5, 3400), 0, FLAT, C(.70, .82, .92), w, bottom=True); yy = lambda z: 56 + 130 * (z / 620) ** 2 if abs(z) <= 620 else max(50, 186 - (abs(z) - 620) * .16); zs = np.arange(-1488, 1489, 62.0)
    for s in (-13, 13):
        for a, b in zip(zs[:-1], zs[1:]): f.beam((X + s, yy(a), a), (X + s, yy(b), b), 1.8, 1.8, FLAT, w)
        for z in zs: f.beam((X + s, 48, z), (X + s, yy(z) + .5, z), .7, .7, FLAT, w)
    for x, z, sc in ((170, -1470, 1), (-60, -1500, 1.1), (-300, -1490, 1)): y = S.h(x, z); S.st.prism((x, y - 2, z), 10, 1.5 * sc, .8 * sc, 46 * sc, FLAT, C(.90, .92, .95), WHITE, False); S.marks.append(("turbine", x, y - 2 + 46 * sc, z)); S.sbox((x, y - 2, z), (2.6, 46, 2.6))
    x, z = 930, -1560; y = S.h(x, z); bl = C(.30, .56, .86); S.st.prism((x, y - 1, z), 12, 2.6, 1.8, 15, FLAT, WHITE, WHITE, False); S.st.prism((x, y + 5, z), 12, 2.36, 2.1, 4, FLAT, bl, bl, False); S.st.prism((x, y + 14, z), 12, 2.5, 2.5, .5, FLAT, GREY); S.st.prism((x, y + 14.5, z), 10, 1.3, 1.3, 2.2, FLAT, C(1, .95, .7, .8), cap=False); S.st.prism((x, y + 16.7, z), 10, 1.7, .1, 1.5, FLAT, bl); S.sbox((x, y - 1, z), (5, 16, 5))


def portals(): return [tuple(r["p"][int(np.argmin(np.abs(r["s"] - t)))]) for r in L.ALL for a, b, *_ in r["tunnels"] for t in (a, b)]


def forest(S):
    """山上的树：离路 7.5 米以外才长；路边一带用大团子，远处的山用简化团子，路肩外点几棵樱花 / 花丛"""
    T = S.T; r = np.random.default_rng(21); rd = T["rdist"]; vis = T["vis"]; gy, gx = np.gradient(vis, 2.0); n = m = 0
    q = np.arange(-1700, 1101, 8.5); X, Z = np.meshgrid(q, q); X = (X + r.uniform(-3.6, 3.6, X.shape)).ravel(); Z = (Z + r.uniform(-3.6, 3.6, Z.shape)).ravel(); P = np.stack([X, Z], 1); f = lambda F: sample(F, P)
    noise = cv2.GaussianBlur(np.random.default_rng(2).normal(size=vis.shape).astype(np.float32), (0, 0), 14)
    mt, s, ds, y, slp, dc, nz = f(T["mount"]), f(T["sd"]), f(np.minimum(rd, 900)), f(vis), f(np.hypot(gx, gy)), f(T["dc"]), f(noise) / noise.std()
    pad = np.min([np.hypot(X - a, Z - b) - c for a, b, c, *_ in L.PADS], axis=0)
    ok = (mt > .5) & (s > 10) & (ds > 7.5) & (slp < 1.35) & (y > 8) & (dc > 5) & (pad > 6) & (nz > -.55 - np.clip((ds - 40) / 100, 0, .8))
    dx, dz = X + 1232, Z + 1372; dd = np.hypot(dx, dz); aa = np.arctan2(dz, dx); ok &= ~((dd < 260) & (aa > -.6) & (aa < 2.2) & (y + 5.5 > 171.8 - dd * .05))      # 山顶观景台：朝城市和海的那一面不长挡视线的
    for x, z in portals(): ok &= np.hypot(X - x, Z - z) > 15
    for i in np.nonzero(ok)[0]:
        near = ds[i] < 90
        if not near and r.random() < .30: continue
        k = (int(nz[i] * 2 + 9) + r.integers(2)) % 3; S.put(("clump%d" if near else "fclump%d") % k, X[i], y[i] - .7, Z[i], r.uniform(0, 6.28), r.uniform(.72, 1.25) * (1.0 if near else 1.25), r.uniform(.94, 1.04)); n += near; m += not near
    for rn in ("touge", "coast", "north"):
        ro = L.ROADS[rn]
        for t in np.arange(40, ro["b"] - 20, 17.0):
            if any(a - 14 < t < b + 14 for a, b, *_ in ro["tunnels"] + ro["bridges"]): continue
            c, fw, rt = frame(ro, t)
            for sg in (-1, 1):
                o = ro["w"] / 2 + r.uniform(4.2, 6.0); p = c + rt * sg * o; hh = S.h(p[0], p[2])
                if max(abs(p[0]), abs(p[2])) < 985 or abs(hh - c[1]) > 2.2 or sample(rd, [(p[0], p[2])])[0] < 3.2 or (rn == "coast" and t < 2000) or r.random() < .42: continue
                S.put(["sakura0", "sakura1", "flowers", "flowers", "pine"][r.integers(5)], p[0], hh, p[2], r.uniform(0, 6), r.uniform(.85, 1.2))
    for rn in ("touge", "coast"):        # 弯道牌
        ro = L.ROADS[rn]; k = 1 / L.radius(ro["p"]); t = 60
        while t < ro["b"] - 60:
            i = int(t / 2)
            if k[i:i + 18].max() > 1 / 34 and k[max(i - 12, 0):i].max() < 1 / 60: c, fw, rt = frame(ro, t); p = c - rt * (ro["w"] / 2 + .8); S.put("signcurve", p[0], p[1], p[2], np.arctan2(-fw[0], -fw[2])); t += 70
            t += 4
    for i in range(420):      # 岩岸礁石
        x, z = S.coast[r.integers(len(S.coast))] + r.normal(0, 5, 2)
        if (z < -1000 or x < -1150) and z < 1080: S.put("rocks", x, max(S.h(x, z), .4) - .3, z, r.uniform(0, 6), r.uniform(1.4, 4.2))
    print("树团 近", n, "远", m)
