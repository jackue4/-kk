"""HR · 涩谷全向十字路口的地面漆 + 清杂物（街面代理，见 _tasks/city_hero/DESIGN.md §1「路口地面」）。

做的事（这个文件只管路口 (-5, -2) 附近；中心区别处的漆由 street_lines.py 画，main 里先调它）：
  1. 斑马线：四条腿各一条连续的斑马线（从路沿到路沿，条宽 0.45 米、间隔 0.45 米、条长 4 米，条子顺着车行方向），
     再加两条完整的对角线（西北—东南、东北—西南）拼成大 X；四条腿进路口那半边车道画白色停止线。
     SCN-11（12-27）：任何两组条子都不相压。每条对角线的条子平行于另一条对角线，所以第二条在第一条的带边上断开时切口是齐的；
     靠近四条腿和路沿的条子按边界裁短（同宽的几段漆首尾相叠拼成任意长），不再整条整条地丢；
     路口里面和斑马线上的车道线（dashes）全删。旧的路口斑马线（碎成几截、只有一条短对角线）删掉重画。
  2. 电线杆：路口 75 米内的 props.poles 全删（真路口没有电线杆）；电线按「表里相邻两根、4~32 米」现拉，
     删完核对不会有新的相邻对拉出跨路口的线。红绿灯同一个角 1.5 米内重复的只留一根。
  3. 重烘 road_paint.bin（city_bake.py --bake-paint，条数 = meta.json 的 stripes / dashes 条数）
     和 meta_props_compact.json（city_bake.py --bake-props，带 meta.json 的 sha256）。
  4. 路边的杆子、树、绿篱按路沿收齐（street_props.py，SCN-12）。
  5. 出俯视图 _shots/preview/hr_paint_top.jpg 核对。

可重复跑：删的范围把自己加的行全包住，再跑一遍结果一样。
停止线放在车道图（_tasks/city_life/roads.py）进路口那头的车道终点（离路口中心沿中线 19 米）—— 车在那儿停，
斑马线在停止线里侧 1 米。南腿（八公口那边）没有车道图，按路面量。
用法（游戏源码 目录）：python _tasks/city_hero/street_paint.py [--dry]"""
import json, math, os, subprocess, sys

import numpy as np
import cv2

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(HERE + "/../..")
DATA = ROOT + "/content/map_shibuya/data/"
sys.path[:0] = [HERE + "/../city_life", HERE + "/../city_coast"]
import grid  # noqa: E402（栅格：高度 / 楼号 / 地面分类）
import roads  # noqa: E402（车道图：中心线、裁掉路口 19 米）
import kerb_design as KD  # noqa: E402（路沿设计线）
import street_lines as SL  # noqa: E402（中心区其余的漆；离路沿多远也问它）
import street_props  # noqa: E402（杆子、树、绿篱跟着路沿走）

CX, CZ = -5.0, -2.0            # 全向路口中心（roads.CN["sc"]）
EDIT_R = 45.0                  # 只改这个半径里的漆
POLE_R = 75.0                  # 这个半径里的电线杆全删
SIG_DUP = 1.5                  # 红绿灯 1.5 米内算重复
W_STRIPE, PITCH, L_STRIPE = 0.45, 0.9, 4.0      # 斑马线条宽 / 条距 / 四条腿的条长（SCN-11：6 → 4 米，外沿不动、里沿退 2 米，给对角线让出路口中间）
L_DIAG, GAP_BAND = 4.0, 0.45   # 对角线的条长（平行于另一条对角线量）；不同方向的两组条子之间留的空
L_MIN = 1.0                    # 对角线的条子裁剩不到这么长就不画
LEG_MIN = 0.8                  # 四条腿的条子至少要有这么大一截在路面上才画（路口角的弧上不留零碎的短条）
DIAG_MIN = 0.6                # 对角线的条子短过这么多就收住
SIZES = (4.0, 3.0, 1.0)   # 拼条子用的几种长度（road_paint.bin 全城最多 8 种尺寸，见 city_bake.PAINT_TYPES）
W_STOP, L_STOP = 0.45, 3.0     # 停止线：宽 0.45 米，用 3 米一段叠起来拼到任意长（着色器取覆盖率最大值，叠了看不出接缝）
GAP_STOP = 1.0                 # 停止线到斑马线外沿
EDGE_CLEAR = 0.8               # 离路沿这么远就在白边线（0.55 米）外面了
ROAD_OK = 0.92                 # 一条漆的采样点在路面上的比例够这个才画（路沿 / 人行道上不画）
COV = 0.8                      # 路面覆盖率大于这个才画：离路沿 0.3 米以上，不压路沿石和边沟

G4 = grid.ground()
TERR = grid.terr()


def cov(x, z):
    """路面覆盖率：照画面上那条路沿（hb_kerb.bin）算，0.5 = 正压在路沿上（SCN-12；以前读 1 米格的地面层，和路沿差半米）"""
    return np.clip(.5 + SL.kd(x, z), 0, 1)


def ch(x, z):
    """地面高（同 city_data.height / bake_life.ch）"""
    fx, fz = float(x) + 1023.5, float(z) + 1023.5; i, j = int(math.floor(fx)), int(math.floor(fz)); a, b = fx - i, fz - j
    return float((TERR[j, i] * (1 - a) + TERR[j, i + 1] * a) * (1 - b) + (TERR[j + 1, i] * (1 - a) + TERR[j + 1, i + 1] * a) * b)


def on_road(c, u, length, width):
    """以 c 为中心、长轴 u 的矩形：采样点落在路面上的比例"""
    v = np.array([-u[1], u[0]]); s = np.linspace(-.5, .5, 13) * length; w = np.array([-.5, 0, .5]) * width
    p = c[None, None] + u[None, None] * s[:, None, None] + v[None, None] * w[None, :, None]
    return float((cov(p[..., 0], p[..., 1]) > COV).mean())


def stripe_row(c, u, length=L_STRIPE):
    """stripes 行 [x, y, z, 角, 宽, 长]：长轴 = 局部 x = (cos a, −sin a)（同 city_bake.paint_marks）"""
    a = math.atan2(-u[1], u[0]); return [round(float(c[0]), 3), round(ch(*c), 3), round(float(c[1]), 3), round(a, 5), W_STRIPE, length]


def cut(c, v, half, ok, step=.05):
    """过 c、沿 v 的一条漆，两头最多到 ±half：返回里面最长的一段「整个条宽都 ok」的 (t0, t1)，没有就 None"""
    t = np.arange(-half, half + step / 2, step); n = np.array([-v[1], v[0]])
    p = c[None, None] + v[None, None] * t[:, None, None] + n[None, None] * (np.array([-.5, 0, .5]) * W_STRIPE)[None, :, None]
    m = ok(p).all(1); best = None; i = 0
    while i < len(t):
        if not m[i]: i += 1; continue
        j = i
        while j + 1 < len(t) and m[j + 1]: j += 1
        if best is None or t[j] - t[i] > best[1] - best[0]: best = (float(t[i]), float(t[j]))
        i = j + 1
    return best if best and best[1] - best[0] >= L_MIN - 1e-6 else None


def stripe_rows(c, v, t0, t1):
    """c + v·[t0, t1] 这么长的一条：用最少几段定长的漆拼出来，两头对齐（同色取覆盖率最大值，叠的地方看不出）"""
    L_ = t1 - t0; size = next((q for q in SIZES if q <= L_ + .03), SIZES[-1]); n = max(1, math.ceil((L_ - .03) / size))
    cs = [(t0 + t1) / 2] if n == 1 else [t0 + size / 2 + (L_ - size) * k / (n - 1) for k in range(n)]
    return [stripe_row(c + v * t, v, size) for t in cs]


def bar_rows(p0, p1):
    """停止线（dashes 行 [x, y, z, 角, 长, 宽]，长轴 = 局部 z = (sin a, cos a)）：p0 → p1 用 3 米段铺满，两头对齐"""
    p0, p1 = np.asarray(p0, float), np.asarray(p1, float); L_ = float(np.hypot(*(p1 - p0)))
    if L_ < 1.0: return []
    u = (p1 - p0) / L_; a = math.atan2(u[0], u[1]); n = max(1, math.ceil(L_ / (L_STOP - .3)))
    cs = [p0 + u * (L_STOP / 2 + (L_ - L_STOP) * k / max(n - 1, 1)) for k in range(n)] if L_ > L_STOP else [(p0 + p1) / 2]
    return [[round(float(c[0]), 2), round(ch(*c), 3), round(float(c[1]), 2), round(a, 4), L_STOP, W_STOP] for c in cs]


def lane_end(via):
    """车道图那条腿：中心线（同 roads.build：smooth(snap(...))）在离路口 19 米处的点和朝外方向"""
    a, b, pts, w = via
    p = [roads.CN[a]] + pts + ([roads.CN[b]] if b != "R" else []); q = roads.smooth(roads.snap(p, w))
    s = np.r_[0, np.cumsum(np.hypot(*np.diff(q, axis=0).T))]
    at = lambda t: np.array([np.interp(t, s, q[:, 0]), np.interp(t, s, q[:, 1])])
    d = at(24.0) - at(14.0); return at(19.0), d / np.hypot(*d)


def kerb_span(c, d, lo, hi, step=.1):
    """过 c、垂直于 d 的一条线上，从 0 往两边走到不是路面为止：返回 (t0, t1)，t 沿 n = (−dz, dx)"""
    n = np.array([-d[1], d[0]]); t1 = 0.0
    while t1 < hi and cov(*(c + n * (t1 + step))) > COV: t1 += step
    t0 = 0.0
    while t0 > lo and cov(*(c + n * (t0 - step))) > COV: t0 -= step
    return t0, t1


def road_dir(c, d):
    """c 那儿这条路的朝向（和 d 同向）：两侧路沿方向的平均"""
    n = np.array([-d[1], d[0]]); t = kerb_span(c, d, -30, 30); s = KD.seat(*(c + n * np.array(t)[:, None]).T)[2]; m = s[1] - s[0]; m /= np.hypot(*m); return np.array([m[1], -m[0]])


# ---------- 路口几何 ----------
# 四条腿：车道图那三条用车道终点（车在那里停；西腿 lo = -9 到西南角尖为止，再往南是去八公口那条路，归南腿）；南腿没有车道图，停止线在 z = 19.9，往西那半（八公口进来的车道，岛以西）。
# 斑马线条子在 t ∈ [lo, hi] 里按 0.9 米排（t 沿 n = (−dz, dx)），够得上「路面比例」的才画：中间的安全岛、路口角的斜路沿自动让开。
LEGS = []
# 东西两条腿照两侧路沿的平均方向（西 9 度、东 6 度），在路口外 8 米、圆角以外量；北腿顺着车道中线的方向。
# 停止线在车道终点往外 0.3 米：车停下时车头离终点 0.4 米左右（cl_cars._drive），正好压在线后。
for name, via, lo, hi, axis in (("W", roads.CR[1], -9.0, 16.0, (-1.0, 0.0)), ("N", roads.CR[3], -9.0, 9.0, None), ("E", roads.CR[6], -12.0, 12.0, (1.0, 0.0))):
    p19, d = lane_end(via)
    if axis: d = road_dir(p19 + np.array(axis) * 8, np.array(axis))
    LEGS.append(dict(name=name, stop=p19 + d * .3, d=d, band=p19 - d * (GAP_STOP - .3 + .5 + L_STRIPE / 2), lo=lo, hi=hi))
LEGS.append(dict(name="S", stop=np.array([-16.0, 19.9]), d=np.array([0.0, 1.0]), band=np.array([-8.0, 18.9 - L_STRIPE / 2]), lo=-17.0, hi=18.0, full=True))

# 对角线：两头是路口四个角的路沿交点（kerb_plan.json），条子到路沿或四条腿的斑马线自己裁断
# 西北角（QFRONT 前广场）→ 东南角、西南角 → 东北角。先画的那条连续，后画的在它两边断开
DIAG = [((-1.7, -6.4), (6.4, 10.2)), ((-15.5, 7.5), (10.2, -5.1))]


def cross2(a, b): return float(a[0] * b[1] - a[1] * b[0])


def build():
    stripes, bars, keep_poly, rep = [], [], [], []
    road = lambda p: cov(p[..., 0], p[..., 1]) > COV
    E = [(np.array(A), (np.array(B) - np.array(A)) / np.hypot(*(np.array(B) - np.array(A))), float(np.hypot(*(np.array(B) - np.array(A))))) for A, B in DIAG]
    (A0, u0, L0), (A1, u1, L1) = E; sn = abs(cross2(u0, u1)); ln = L_DIAG; band = ln * sn      # 条子平行于另一条对角线：带宽 = 条长 × sin(夹角)
    # 东腿的北头正好落在东北角的弧上，第二条对角线也到那个角：角上让给对角线，一路画到路沿，不在两组条子中间剩一小截（SCN-12）
    yields = lambda p: road(p) & (np.abs((p - A1) @ np.array([-u1[1], u1[0]])) > band / 2 + GAP_BAND)
    def leg_clear(p, give=False):
        """离四条腿的斑马线都有 GAP_BAND 以上"""
        m = np.ones(p.shape[:-1], bool)
        for L in LEGS:
            if L["name"] == "E" and give: continue
            far = 9.0 if L["name"] == "E" else 0.0      # 第一条对角线让开东腿以后，一直到东南角都收在同一条直线里，不在东腿南头再凸出去
            q = p - L["band"]; al = np.abs(q @ L["d"]); ac = q @ np.array([-L["d"][1], L["d"][0]]); m &= ~((al < L_STRIPE / 2 + GAP_BAND) & (ac > L["span"][0] - GAP_BAND) & (ac < L["span"][1] + GAP_BAND + far))
        return m
    for L in LEGS:
        d = L["d"]; n = np.array([-d[1], d[0]]); c = L["band"]; k = 0; used = []
        for t in np.arange(L["lo"], L["hi"] + 1e-6, PITCH):
            p = c + n * t; r = cut(p, d, L_STRIPE / 2, yields if L["name"] == "E" else road)
            if r is None or r[1] - r[0] < L_STRIPE * LEG_MIN: continue
            stripes += stripe_rows(p, d, *r); used.append(t); k += 1; keep_poly += [p + d * L_STRIPE / 2, p - d * L_STRIPE / 2]
        L["span"] = (min(used) - W_STRIPE / 2, max(used) + W_STRIPE / 2)
        # 停止线：进路口的车 v = −d，靠左行驶，车道在 v 的左边 = (−dz, dx) = n 那一侧（从中线到路沿）
        s = L["stop"]; t0, t1 = (f(v) for f, v in zip((max, min), zip(*(kerb_span(s + d * o, d, -30, 30) for o in (-W_STOP / 2, W_STOP / 2)))))      # 线的两条边都不压边沟
        if L.get("full"):                                # 南腿：岛以西整幅都是进路口的车道；岛的边斜着过来，线收在岛的白边线外面，不和它叠成一条（SCN-12）
            q = np.arange(t0, t1, .05); e = np.stack([SL.kd(*(s + d * o + n * q[:, None]).T) for o in (-W_STOP / 2, W_STOP / 2)]).min(0); a, b = float(q[(e > EDGE_CLEAR).argmax()]), t1 - .15
        else: a, b = (t0 + t1) / 2 + .15, t1 - .15
        bar = bar_rows(s + n * a, s + n * b); bars += bar; keep_poly += [s + n * t0, s + n * t1]
        L["n_stripes"] = k; L["stop_len"] = round(b - a, 2); L["kerb"] = (round(t0, 1), round(t1, 1))
    step = PITCH / sn                                                            # 垂直于条子量的条距还是 0.9 米
    X = cross2(A1 - A0, u1) / cross2(u0, u1)                                     # 两条中线的交点在第一条上的里程；条子从交点往两边排，X 是对称的
    x0 = A0 + u0 * X
    for i, (A, u, L_) in enumerate(E):
        v = E[1 - i][1]; k = 0; first = (band / 2 + GAP_BAND + W_STRIPE / 2 + .01) / sn
        ok = (lambda p: road(p) & leg_clear(p)) if i == 0 else (lambda p: road(p) & leg_clear(p, True) & (np.abs((p - A0) @ np.array([-u0[1], u0[0]])) > band / 2 + GAP_BAND))
        # 第一条：条子中心落在交点；第二条：第一条占掉 ±(带宽 / 2 + 空) 之后，从带边起头排，两边一样
        for sg in (1, -1):
            for j in range(40):
                o = (first + j * step) if i else (j + (sg < 0)) * step; p = x0 + u * sg * o; r = cut(p, v, ln / 2, ok) if road(p) else None      # 中心在人行道上的不画：不绕过路口角
                if r is None or r[1] - r[0] < ln * DIAG_MIN: break      # 路口角上剩的短条子不画，这一头到此为止
                stripes += stripe_rows(p, v, *r); k += 1; keep_poly += [p + v * r[0], p + v * r[1]]
        rep.append(k); print("对角线 (%.1f, %.1f) 起长 %.1f 米，%d 条，条长 %.2f" % (*A, L_, k, ln))
    hull = cv2.convexHull(np.array(keep_poly, np.float32)).reshape(-1, 2)
    return stripes, bars, hull


def poly_dist(hull, x, z):
    """点到凸包的有符号距离（里面为负）"""
    return -cv2.pointPolygonTest(hull.reshape(-1, 1, 2).astype(np.float32), (float(x), float(z)), True)


def apply(meta):
    pr = meta["props"]; stripes, bars, hull = build(); near = lambda e, r: math.hypot(e[0] - CX, e[2] - CZ) < r
    # 旧斑马线：路口区（凸包往外 8 米，含原来离得远的西 / 东两条）全删；车道线：有一头伸进凸包（往外 0.5 米）就删
    def dash_in(e):
        a = float(e[3]); u = np.array([math.sin(a), math.cos(a)]) * float(e[4]) / 2; c = np.array([e[0], e[2]])
        return min(poly_dist(hull, *(c + u)), poly_dist(hull, *(c - u)), poly_dist(hull, *c)) < .5
    old_s = [e for e in pr["stripes"] if near(e, EDIT_R) and poly_dist(hull, e[0], e[2]) < 8.0]
    # 南边八公口那片宽路面（停止线外到 z = 34）：OSM 中线在这里拐来拐去，留下横着 / 斜着的几段（和别的线交成 X），偏离南北向 25° 以上的删
    apron = lambda e: -30 < e[0] < 12 and 19 < e[2] < 34 and abs(math.cos(float(e[3]))) < math.cos(math.radians(25)) and float(e[4]) > 1.0
    old_d = [e for e in pr["dashes"] if near(e, EDIT_R) and (dash_in(e) or apron(e))]
    ids = set(map(id, old_s)); pr["stripes"] = [e for e in pr["stripes"] if id(e) not in ids] + stripes
    ids = set(map(id, old_d)); pr["dashes"] = [e for e in pr["dashes"] if id(e) not in ids] + bars
    # 电线杆：删前后核对相邻对（电线 = 表里相邻、4~32 米），不许冒出新线
    P = pr["poles"]; keep = [e for e in P if not near(e, POLE_R)]
    pair = lambda L_: {(tuple(L_[i - 1]), tuple(L_[i])) for i in range(1, len(L_)) if 4 <= math.hypot(L_[i][0] - L_[i - 1][0], L_[i][2] - L_[i - 1][2]) <= 32}
    new_w = pair(keep) - pair(P)
    if new_w: raise SystemExit("删电线杆后多出 %d 段新电线：%s" % (len(new_w), new_w))
    n_pole = len(P) - len(keep); pr["poles"] = keep
    # 红绿灯：路口 POLE_R 内 1.5 米里重复的只留表里靠前那根
    S = pr["signals"]; drop = set()
    for i, a in enumerate(S):
        if i in drop or not near(a, POLE_R): continue
        for j in range(i + 1, len(S)):
            if j not in drop and math.hypot(S[j][0] - a[0], S[j][2] - a[2]) < SIG_DUP: drop.add(j)
    pr["signals"] = [e for i, e in enumerate(S) if i not in drop]
    meta["counts"].update({k: len(pr[k]) for k in ("stripes", "dashes", "poles", "signals")})
    rep = dict(old_stripes=len(old_s), new_stripes=len(stripes), old_dashes=len(old_d), new_bars=len(bars), poles=n_pole, signals=len(drop),
               legs={L["name"]: dict(stripes=L["n_stripes"], stop_len=L["stop_len"], kerb=L["kerb"], band=[round(float(v), 2) for v in L["band"]], stop=[round(float(v), 2) for v in L["stop"]]) for L in LEGS})
    return rep, hull


def preview(meta, hull, path, R=48, PX=10):
    """俯视图：路面黑、人行道浅、楼棕、漆白；红点 = 红绿灯，黄点 = 路灯，蓝点 = 电线杆，青框 = 改动范围（凸包）"""
    bid = grid.bid(); g = G4[..., 0]; x0, z0 = CX - R, CZ - R; n = 2 * R * PX
    xs = x0 + (np.arange(n) + .5) / PX; X, Z = np.meshgrid(xs, z0 + (np.arange(n) + .5) / PX); I, J = np.floor(X).astype(int) + 1024, np.floor(Z).astype(int) + 1024
    lut = np.array([(150, 150, 150), (52, 52, 56), (176, 190, 200), (70, 120, 70), (90, 90, 140), (150, 110, 60), (90, 80, 80)], np.uint8)
    im = lut[g[J, I]].copy(); im[cov(X, Z) > COV] = (52, 52, 56); im[bid[J, I] > 0] = (40, 70, 120)
    P = lambda x, z: (int((x - x0) * PX), int((z - z0) * PX))
    def rect(c, u, lx, lz):
        v = (-u[1], u[0]); pts = [P(c[0] + sx * u[0] * lx / 2 + sy * v[0] * lz / 2, c[1] + sx * u[1] * lx / 2 + sy * v[1] * lz / 2) for sx, sy in ((1, 1), (1, -1), (-1, -1), (-1, 1))]
        cv2.fillPoly(im, [np.array(pts, np.int32)], (245, 245, 245), cv2.LINE_AA)
    pr = meta["props"]; inr = lambda e: abs(e[0] - CX) < R + 5 and abs(e[2] - CZ) < R + 5
    for e in pr["stripes"]:
        if inr(e): a = e[3]; rect((e[0], e[2]), (math.cos(a), -math.sin(a)), e[5], e[4])
    for e in pr["dashes"]:
        if inr(e): a = e[3]; rect((e[0], e[2]), (math.sin(a), math.cos(a)), e[4], e[5])
    for k, c in (("poles", (255, 80, 0)), ("signals", (0, 0, 255)), ("lamps", (0, 220, 255))):
        for e in pr[k]:
            if inr(e): cv2.circle(im, P(e[0], e[2]), 4, c, -1, cv2.LINE_AA)
    cv2.polylines(im, [np.array([P(*q) for q in hull], np.int32)], True, (255, 255, 0), 1, cv2.LINE_AA)
    for v in range(-40, 41, 10):
        cv2.putText(im, "%d" % (CX + v), (P(CX + v, z0)[0] + 2, 12), 0, .4, (0, 255, 255), 1); cv2.line(im, P(CX + v, z0), P(CX + v, z0 + 1.5), (0, 255, 255), 1)
        cv2.putText(im, "%d" % (CZ + v), (2, P(x0, CZ + v)[1] - 2), 0, .4, (0, 255, 255), 1); cv2.line(im, P(x0, CZ + v), P(x0 + 1.5, CZ + v), (0, 255, 255), 1)
    os.makedirs(os.path.dirname(path), exist_ok=True); cv2.imencode(".jpg", im, [cv2.IMWRITE_JPEG_QUALITY, 90])[1].tofile(path)


def main():
    dry = "--dry" in sys.argv
    raw = open(DATA + "meta.json", "rb").read(); meta = json.loads(raw)
    if json.dumps(meta, ensure_ascii=False, separators=(",", ":")).encode("utf-8") != raw:
        raise SystemExit("meta.json 不能按烘焙格式逐字节复现，不改")
    before = {k: len(meta["props"][k]) for k in ("stripes", "dashes", "poles", "signals")}
    zebras, _ = SL.apply(meta, stripe_rows)      # 中心区其余的斑马线、车道线、环形大道和宽路（SCN-11）：先重画那边，路口自己的再盖上来
    rep, hull = apply(meta)
    street_props.settle(meta, zebras, grid.bid(), G4[..., 0], ch)
    print(json.dumps(rep, ensure_ascii=False)); print("条数", before, "→", {k: len(meta["props"][k]) for k in before})
    preview(meta, hull, ROOT + "/_shots/preview/hr_paint_top.jpg")
    if dry: print("--dry：只出预览，不写文件"); return
    with open(DATA + "meta.json", "w", encoding="utf-8", newline="\r\n") as f: json.dump(meta, f, ensure_ascii=False, separators=(",", ":"))      # 同 city_bake.dump_meta
    env = dict(os.environ, PYTHONIOENCODING="utf-8"); bake = ROOT + "/_tasks/tokyo/tools/city_bake.py"
    for arg in ("--bake-paint", "--bake-props"): subprocess.run([sys.executable, bake, arg, DATA, "--output", DATA], check=True, env=env)


if __name__ == "__main__": main()
