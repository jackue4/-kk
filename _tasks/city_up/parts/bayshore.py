"""CU-01 大件 bayshore：东岸「湾岸线」双向高架（首都高湾岸线的样子）。坐标直接是世界坐标：主控按 (0, 0, 0)、yaw 0、y 0 摆，size = (0, 0)。
   线形（中线，从北往南；x 东、z 南）：
     北落地 (977, -720) 朝东：外圈大道（车行道 x 948~973）和 z = -720 东西大路（26 米）的丁字路口，匝道成了路口的第四条腿
     → 8 米直线 → R135 右转 90°（跨下沉花坡、滨海步道）→ 上海面 x = 1120 往南
     → 悬索桥西桥头前 R180 反向 S 弯往岸边靠到 x = 1035（步道两排棕榈正中），70 米直线从桥头广场（z = -240.5）正上方跨过：东边约 34 米是 28 米高的桥头方尖塔，
       再往外是 86 米的红色主塔（往北开时在左手边）；再 S 弯回到 x = 1120
     → 海上直线往南（从 z ≈ 0、z ≈ 418 两座栈桥上方过）→ R135 右转 90° → 8 米直线 → 南落地 (977, 720) 朝西（z = 720 大路路口）
   曲率在每段弯两头做 30 米滑动平均（近似回旋线缓和段），最小半径 = 135。
   桥面标高：落地 15.42（城边地面）→ 150 米缓坡升到 20.0（海面 1.8 以上 18.2，步道 6.0 以上 14），南头对称落下；跨引桥的那段抬到 21.0（CREST）。
   断面（街道规范 E 级 22~24 米）：两幅各 11.2 米（每幅三车道约 3.1 米 + 路肩；靠左行：西幅北行、东幅南行），幅中线间距 11.4，外缘总宽 22.6，
         中间 0.2 米缝加盖板 + 两道护墙 = 中央分隔带。
   static = 远看的整条（1100~1600 米内画）：桥面（带车道虚线）/ 护墙 / 钢箱梁放样（直线 14 米一段、弯道每 2.5° 一段）、外侧 LED 灯带、中央盖板、
            桥墩简模（柱 + 盖梁 + 海里的承台）、两头挡墙实心匝道，和**全部碰撞**
   detail = 近处细节（200~300 米内画，不和 static 重叠）：护墙竖缝 / 反光片、箱梁竖肋 / 挑梁 / 底灯、伸缩缝、
            中央分隔带双臂路灯（每 30 米一根两盏）、门架标志、墩的支座 / 排水管 / 黄黑带 / 编号牌 / 模板缝
   直接跑：python _tasks/city_up/parts/bayshore.py → 打印三角形、碰撞、灯、中线控制点、桥墩表。样板间截图：_tasks/city_up/bayshore_try.py"""
import os, sys
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__)); UP_DIR = os.path.abspath(HERE + "/..")
sys.path.insert(0, os.path.abspath(os.path.join(HERE, "..", "..", "city_machi")))
from kit import *
import viaduct as VD
import atlas

# ---------------------------------------------------------------- 线形参数
X_LAND = 977.0          # 落地点 x（外圈大道东侧路缘外）
Z_N, Z_S = -720.0, 720.0  # 两头接的东西大路中线
LEAD = 8.0              # 落地后直线
R_END = 135.0           # 两头 90° 弯半径
X_SEA = X_LAND + LEAD + R_END   # 海上直线 x = 1120
X_IN = 1035.0           # 桥头处靠岸到的 x（步道两排棕榈 x 1024 / 1046 正中间，墩柱不碰树和小店）
R_B = 180.0             # 桥头 S 弯半径
MID = 70.0              # 桥头上方直线
Z_BR = -240.5           # 悬索桥轴线
EASE = 30.0             # 曲率滑动平均窗（缓和段）
Y_LAND = 15.42          # 城边地面
Y_TOP = 20.0            # 海上桥面
CREST, CR0, CR1 = 1.0, 20.0, 160.0      # 从悬索桥引桥上方跨过的那段再抬 1 米（离桥轴 20 米内全抬，到 160 米处顺回去，最陡 1.1%）：箱梁底离引桥车道原来只有 5.09 米，现在 6 米以上（街道规范 §4；SCN-11）
RISE = 150.0            # 起坡长度（先陡后缓：落地处 6% 很快抬高，过步道棕榈树顶）
W = 11.2; OFF = 5.7     # 单幅宽、单幅中线到总中线（街道规范 E 级：高架双向 22~24 米）
HALF = OFF + W / 2      # 总中线到外侧桥面边 11.3 → 外缘总宽 22.6
LANE_E = W / 2 - .30 - .62                                  # 车道外缘（边线内沿）到幅中线
LANES = (-LANE_E / 3, LANE_E / 3)                           # 每幅三车道（各约 3.1 米）：两道分界虚线
LED = C(.70, .90, 1.0, .95)
LAMP_STEP = 30.0
JETTY = [(1056.0, 1292.0, -12.0, 8.0), (1056.0, 1228.0, 400.0, 436.0)]      # 两座栈桥（hmap 读的，外扩几米）：墩不落在上面


# ---------------------------------------------------------------- 地面高（hmap：4 米一格；没有就按岸线断面估）
_GD = None
def ground(x, z):
    global _GD
    if _GD is None:
        f = UP_DIR + "/out/hmap.bin"
        _GD = np.frombuffer(open(f, "rb").read()[16:16 + 4 * 1024 * 1024], "<f4").reshape(1024, 1024) if os.path.exists(f) else False
    x = np.asarray(x, float); z = np.asarray(z, float)
    if _GD is False: return np.where(x < 976.5, Y_LAND, np.where(x < 1000, Y_LAND + (6.0 - Y_LAND) * (x - 976.5) / 23.5, np.where(x < 1060, 6.0, 1.8)))
    u = (x + 2048) / 4 - .5; v = (z + 2048) / 4 - .5; i = np.clip(np.floor(u).astype(int), 0, 1022); j = np.clip(np.floor(v).astype(int), 0, 1022); fu = np.clip(u - i, 0, 1); fv = np.clip(v - j, 0, 1)
    return (_GD[j, i] * (1 - fu) + _GD[j, i + 1] * fu) * (1 - fv) + (_GD[j + 1, i] * (1 - fu) + _GD[j + 1, i + 1] * fu) * fv
_PROPS = None
def props():
    """城东滨海步道上现有的东西（coast.bin 的实例）：[(种类, x, y, z, 顶高, 半径)]。墩要躲开、桥底要压不到"""
    global _PROPS
    if _PROPS is not None: return _PROPS
    import json, struct, gzip
    f = os.path.abspath(UP_DIR + "/../../content/map_shibuya/data/coast.bin"); _PROPS = []
    if not os.path.exists(f): return _PROPS
    b = open(f, "rb").read(); n = struct.unpack("<I", b[4:8])[0]; h = json.loads(b[8:8 + n]); base = 8 + n; blk = {q[0]: q for q in h["blocks"]}
    for k in h["inst"]:
        if "i." + k not in blk or k.startswith(("car", "tram", "boat")): continue
        _, off, ln, raw, t = blk["i." + k]; B = np.frombuffer(gzip.decompress(b[base + off:base + off + ln]), t).reshape(-1, 16); ht = float(h["protos"].get(k, [0, 0, 3])[2])
        r = 7.0 if k.startswith(("home", "shop")) else (2.5 if k in ("palm", "pine", "parasol") or k.startswith(("sakura", "tree", "ctree")) else 1.2)
        for x, y, z, sc in zip(B[:, 3], B[:, 7], B[:, 11], B[:, 5]):
            if 960 < x < 1075 and abs(z) < 1000: _PROPS.append((k, float(x), float(y), float(z), float(y + ht * sc), r))
    return _PROPS


def ground_lo(x, z, r=3.0):
    """附近最低的地面（挡墙、墩脚往下埋，不悬空）"""
    return np.min([ground(x + a, z + b) for a in (-r, 0, r) for b in (-r, 0, r)], axis=0)


# ---------------------------------------------------------------- 中线
def plan(ds=0.5):
    """按「长度 + 曲率」积分出平面中线（每 ds 一点）；曲率做滑动平均当缓和段，最后把首尾误差线性摊掉。返回 xz (N×2)、弧长 s、方位角 psi"""
    th = float(np.arccos(1 - (X_SEA - X_IN) / (2 * R_B))); lb = R_B * th; sb = 2 * R_B * np.sin(th); a90 = np.pi / 2 * R_END
    zb0, zb1 = Z_BR - MID / 2 - sb, Z_BR + MID / 2 + sb
    segs = [(LEAD, 0), (a90, -1 / R_END), (zb0 - (Z_N + R_END), 0), (lb, -1 / R_B), (lb, 1 / R_B), (MID, 0), (lb, 1 / R_B), (lb, -1 / R_B), ((Z_S - R_END) - zb1, 0), (a90, -1 / R_END), (LEAD, 0)]
    k = np.concatenate([np.full(int(round(L / ds)), kk) for L, kk in segs]); n = int(round(EASE / ds)) | 1
    k = np.convolve(np.pad(k, n // 2, mode="edge"), np.ones(n) / n, "valid")
    psi = np.pi / 2 + np.concatenate([[0], np.cumsum(k * ds)]); d = np.stack([np.sin(psi), np.cos(psi)], 1)
    p = np.array([X_LAND, Z_N]) + np.concatenate([[[0, 0]], np.cumsum((d[:-1] + d[1:]) / 2 * ds, 0)]); s = np.arange(len(p)) * ds
    err = np.array([X_LAND, Z_S]) - p[-1]; p = p + err[None] * (s / s[-1])[:, None]
    return p, s, psi, err


def profile(s, L):
    """纵断面：坡度从 0 在 20 米里缓起到最大（约 6%，车不颠），再线性减到 RISE 处切平（先陡后缓：很快抬过步道棕榈树顶），南头对称"""
    q = np.linspace(0, RISE, 601); sm = lambda e: e * e * (3 - 2 * e); gr = sm(np.clip(q / 20.0, 0, 1)) * (1 - q / RISE)
    F = np.concatenate([[0], np.cumsum((gr[1:] + gr[:-1]) / 2 * np.diff(q))]); F /= F[-1]; f = lambda x: np.interp(x, q, F)
    return Y_LAND + (Y_TOP - Y_LAND) * np.minimum(f(s), f(L - s))


def pick(p, psi, a, b, step=14.0, turn=np.radians(2.5)):
    """在 [a, b]（下标）里挑放样点：直线 step 米一点，弯道转过 turn 一点"""
    out = [a]; acc = 0.0; last = a
    for i in range(a + 1, b):
        acc += abs(psi[i] - psi[i - 1])
        if acc >= turn or np.hypot(*(p[i] - p[last])) >= step: out.append(i); last = i; acc = 0.0
    if b - out[-1] < 3: out[-1] = b
    else: out.append(b)
    return np.array(out)


def lines():
    """中线 + 两幅：返回 dict（c / A / B：N×3；R：右向；s；ground；ramp 两头的下标）"""
    p, s, psi, err = plan(); L = s[-1]; e = np.clip((CR1 - np.abs(p[:, 1] - Z_BR)) / (CR1 - CR0), 0, 1); y = profile(s, L) + CREST * e * e * (3 - 2 * e)
    t = np.stack([np.sin(psi), np.cos(psi)], 1); R = np.stack([-t[:, 1], 0 * t[:, 0], t[:, 0]], 1)
    c = np.stack([p[:, 0], y, p[:, 1]], 1); A = c + R * OFF; B = c - R * OFF
    g = np.maximum(ground(A[:, 0], A[:, 2]), ground(B[:, 0], B[:, 2])); h = y - g
    i0 = int(np.argmax(h >= 4.3)); i1 = len(h) - 1 - int(np.argmax(h[::-1] >= 4.3))
    return {"p": p, "s": s, "psi": psi, "y": y, "R": R, "c": c, "A": A, "B": B, "g": g, "i0": i0, "i1": i1, "L": L, "err": err}


# ---------------------------------------------------------------- 桥面放样（static）
def road_s(g, P, s, w):
    """一幅路面：边白线、三车道分界虚线（6 米实 6 米空）都是路面自己的一条，和沥青一样高（原来虚线压在路面上 1.5 厘米，两百米外就闪，SCN-11）"""
    b = w / 2 - .30; e = b - .62; h = .075; R, _ = VD.frames(P); s = s - s[0]; L = s[-1]; k_ = 1 / span(ASPHALT)
    VD.loft(g, P, [(-b, 0), (-e - .15, 0), (-e, 0), (e, 0), (e + .15, 0), (b, 0)], [ASPHALT, ASPHALT, None, ASPHALT, ASPHALT], [VD.ASPH2, VD.ASPH, VD.PAINT, VD.PAINT, VD.ASPH, VD.ASPH, VD.PAINT, VD.PAINT, VD.ASPH, VD.ASPH2], s)
    def strip(a, c, x0, x1, l, col):      # 中间加的断点都落在相邻两个放样点的连线上，拼缝不张口
        q = np.unique(np.r_[a, s[(s > a + 1e-3) & (s < c - 1e-3)], c]); p, r = at(P, s, q), at(R, s, q); A, B = p + r * x0, p + r * x1; n = np.tile(UP, (len(q) - 1, 1)); cc = np.tile(np.asarray(col, float), (len(q) - 1, 1)); ua, ub = np.stack([q * k_, 0 * q + (x0 + b) * k_], 1), np.stack([q * k_, 0 * q + (x1 + b) * k_], 1)
        g.raw([A[:-1], A[1:], B[1:], B[:-1]], [n] * 4, [cc] * 4, l, [ua[:-1], ua[1:], ub[1:], ub[:-1]])
    cut = [0.0] + [v for a in np.arange(3.0, L - 6, 12.0) for v in (float(a), float(a) + 6)] + [float(L)]
    for i, (a, c) in enumerate(zip(cut[:-1], cut[1:])):
        x = [-e] + ([v for o in LANES for v in (o - h, o + h)] if i % 2 else []) + [e]
        for m, (x0, x1) in enumerate(zip(x[:-1], x[1:])): strip(a, c, x0, x1, FLAT if m % 2 else ASPHALT, VD.PAINT if m % 2 else VD.ASPH)


BPTS = lambda h, skirt: [(h - .30, 0), (h - .30, .16), (h - .235, VD.BARH - .06), (h - .205, VD.BARH), (h - .03, VD.BARH), (h, VD.BARH - .05), (h, -skirt), (h - .12, -skirt - .06)]
CON = VD.CON
BCOL = [dim(CON, .62), dim(CON, .78), dim(CON, .78), CON, np.clip(dim(CON, 1.08), 0, 1), np.clip(dim(CON, 1.12), 0, 1), np.clip(dim(CON, 1.12), 0, 1), np.clip(dim(CON, 1.12), 0, 1), np.clip(dim(CON, 1.12), 0, 1), CON, CON, dim(CON, .80), dim(CON, .50), dim(CON, .44)]
BLAY = [CONCRETE] * 2 + [FLAT] * 3 + [CONCRETE, FLAT]
# 朝外那面：蓝灰色带和 LED 线并在断面里（原来贴在墙外 2 厘米，SCN-11）。[(高, 层, 上端色, 下端色)]，从上往下
BOUT = [(VD.BARH - .05, CONCRETE, CON, dim(CON, .97)), (.84, FLAT, VD.STL, dim(VD.STL, .9)), (.62, CONCRETE, dim(CON, .94), dim(CON, .81)), (-.36, FLAT, LED, LED)]


def barrier_s(g, P, s, w, sg, outer):
    """护墙放样：外侧整圈（内斜面、压顶、外立面带蓝灰色带和底下一条 LED、裙边底）；内侧（中央分隔带）只做朝路的面和顶"""
    h = w / 2; pts = BPTS(h, .42); fl = sg < 0
    if outer:
        pts = pts[:5] + [(h, q[0]) for q in BOUT] + pts[6:]; VD.loft(g, P, [(x * sg, y) for x, y in pts], BLAY[:5] + [q[1] for q in BOUT] + BLAY[6:], BCOL[:10] + [c for q in BOUT for c in q[2:]] + BCOL[12:], s, flip=fl)
    else:
        VD.loft(g, P, [(x * sg, y) for x, y in pts[:6]], BLAY[:5], BCOL[:10], s, flip=fl)


def deck_s(g, P, w, sg_out):
    """一幅桥面：sg_out = 外侧在哪边（±1，局部右向）"""
    s = VD.arcs(P); road_s(g, P, s, w)
    for sg in (-1, 1): barrier_s(g, P, s, w, sg, sg == sg_out)
    VD.girder(g, P, s, w, rich=False)


def ramp(P, gy):
    """挡墙实心匝道（VD.ramp_wall）；路面换成本件的三车道画法（ramp_wall 自带的是双车道中线），和桥面对得上"""
    old = VD.road; VD.road = lambda g, P_, s_, w, joints=(): road_s(g, P_, s_, w)
    try: return VD.ramp_wall(P, W, gy)
    finally: VD.road = old


def solids(g, C3, R):
    """碰撞：沿总中线每段一块整幅路面（两幅连着，2 × HALF = 22.6 米）+ 两侧护墙 + 中央分隔带；弯道上把外侧的楔形缝补上"""
    for i in range(len(C3) - 1):
        a, b = C3[i], C3[i + 1]; d = b - a; L = np.hypot(d[0], d[2]); yaw = float(np.arctan2(-d[2], d[0])); m = (a + b) / 2
        dpsi = np.arccos(np.clip(R[i] @ R[i + 1], -1, 1)); ext = HALF * np.tan(dpsi / 2) * 2 + .12
        y0 = min(a[1], b[1]) - 1.6; g.solid((m[0], y0, m[2]), (L + ext, a[1] - y0, 2 * HALF), yaw, b[1] - y0)
        y1 = min(a[1], b[1]) - .4; rm = (R[i] + R[i + 1]) / 2
        for off, wd in ((HALF - .25, .5), (-(HALF - .25), .5), (0.0, .8)):
            q = m + rm * off; g.solid((q[0], y1, q[2]), (L + ext, a[1] + 1.3 - y1, wd), yaw, b[1] + 1.3 - y1)


# ---------------------------------------------------------------- 桥墩（T 形：一根圆角柱撑两幅；海里的带承台、墩脚入水）
def pier(h, sea, number):
    """局部：原点 = 墩脚中心，横桥向 = x，顺桥向 = z；h = 桥面 − 墩脚。返回 (static, detail)"""
    s = G(); d = G(); top = h - VD.DEPTH; yb = top - .30; ch = 1.85; yc = yb - ch; a, b = 1.30, .95; ring = VD.rrect(a, b, .42, k=2); W2 = HALF - .75; D2 = 1.10
    if sea:
        wl = 2.8                                                                                          # 水面（墩脚在水下 2.8 米）
        s.bevel((0, 0, 0), (5.0, wl + .8, 4.0), 0, CONCRETE, dim(CON, .80), .12); y0 = wl + .8
        VD.shaft(s, ring, y0, y0 + 1.4, CONCRETE, dim(CON, .50), dim(CON, .70)); VD.shaft(s, ring, y0 + 1.4, yc + .05, CONCRETE, dim(CON, .72), dim(CON, .62))
        s.solid((0, 0, 0), (5.0, wl + .8, 4.0))
    else:
        s.bevel((0, -.45, 0), (3.5, .66, 2.8), 0, CONCRETE, dim(CON, .78), .08); y0 = .15
        VD.shaft(s, ring, -.3, 3.2, CONCRETE, dim(CON, .50), dim(CON, .80)); VD.shaft(s, ring, 3.2, yc + .05, CONCRETE, dim(CON, .82), dim(CON, .62))
    be = .10
    for sz in (1, -1):                                                                                    # 盖梁：正背面（上直下斜）、顶面倒角
        z = D2 * sz; n = V(0, 0, sz); ym = yb - .62; hi = dim(CON, .92); lo = dim(CON, .58); md = dim(CON, .72)
        s.slab(V(-W2, ym, z), V(W2, ym, z), V(W2, yb - be, z), V(-W2, yb - be, z), CONCRETE, md, hi, n=n); s.slab(V(-a - .25, yc, z), V(a + .25, yc, z), V(W2, ym, z), V(-W2, ym, z), CONCRETE, lo, md, n=n)
        s.slab(V(-W2, yb - be, z), V(W2, yb - be, z), V(W2 - be, yb, z - be * sz), V(-W2 + be, yb, z - be * sz), FLAT, np.clip(dim(CON, 1.1), 0, 1), n=n + UP)
    for sx in (1, -1):
        x = W2 * sx; s.slab(V(x, yb - .62, D2), V(x, yb - .62, -D2), V(x, yb - be, -D2), V(x, yb - be, D2), CONCRETE, dim(CON, .70), dim(CON, .9), n=V(sx, 0, 0))
        i = (a + .25) * sx; s.slab(V(i, yc, D2), V(i, yc, -D2), V(x, yb - .62, -D2), V(x, yb - .62, D2), CONCRETE, dim(CON, .44), dim(CON, .66), n=V(sx * .2, -1, 0))
    s.slab(V(-a - .25, yc, D2), V(a + .25, yc, D2), V(a + .25, yc, -D2), V(-a - .25, yc, -D2), CONCRETE, dim(CON, .40), n=-UP); s.flat((-W2 + be, yb, -D2 + be), (W2 - be, yb, -D2 + be), (W2 - be, yb, D2 - be), (-W2 + be, yb, D2 - be), UP, CONCRETE, dim(CON, .70))
    s.solid((0, y0 - .3, 0), (2 * a, yc + .3 - y0, 2 * b)); s.solid((0, yc, 0), (2 * W2, ch, 2 * D2))
    # ---- 细节：支座（每幅两个，在箱梁腹板下）、盖梁上的缝、排水管、模板缝、黄黑带（陆上）、编号牌
    for x in (-OFF - 1.45, -OFF + 1.45, OFF - 1.45, OFF + 1.45):
        d.box((x, yb, 0), (.95, .10, .95), 0, FLAT, C(.60, .60, .62)); d.box((x, yb + .10, 0), (.80, .20, .80), 0, FLAT, C(.13, .13, .16), VD.STLD)
    for sz in (1, -1): d.slab(V(-W2, yb - be - .10, sz * (D2 + .012)), V(W2, yb - be - .10, sz * (D2 + .012)), V(W2, yb - be - .06, sz * (D2 + .012)), V(-W2, yb - be - .06, sz * (D2 + .012)), FLAT, VD.JOINT, n=V(0, 0, sz))
    x = a + .14; foot = (y0 + 1.6) if sea else .75
    d.tube([(W2 - .9, yb + .5, -D2 - .14), (W2 - .9, yb - .55, -D2 - .14), (W2 - 1.3, yc + .30, -D2 - .14), (x, yc - .25, -.62), (x, yc - .8, -.5), (x, foot, -.5), (x + .12, foot - .4, -.5)], .085, VD.PIPE, 6)
    for y in np.arange(y0 + 2.6, yc - .6, 3.6): VD.shaft(d, ring, y, y + .05, FLAT, VD.JOINT, VD.JOINT, .012)
    if sea:
        VD.shaft(d, ring, y0 + .02, y0 + .5, FLAT, dim(CON, .36), dim(CON, .46), .015)                    # 承台上的潮湿暗带
    else:
        VD.shaft(d, ring, .55, 1.75, FLAT, C(1, 1, 1), C(1, 1, 1), .03, hazard=True); VD.shaft(d, ring, 1.75, 1.83, FLAT, C(.93, .93, .95), C(.93, .93, .95), .03)
    o = V(-.36, (y0 + 2.0) if sea else 2.15, b + .03); d.face(o - V(.04, .04, .012), V(1, 0, 0), .80, .60, V(0, 0, 1), FLAT, C(.90, .91, .93)); VD.plate(d, o, V(1, 0, 0), V(0, 0, 1), .72, .52, number)
    if not sea and h > 9: atlas.put(d, "notice_%d" % (1 + number % 3), V(.22, 2.95, -(b + .02)), V(-1, 0, 0), V(0, 0, -1), w=.44)
    return s, d


def pier_sites(Ln):
    """桥墩站位（总中线弧长）：约 40 米一跨（30~52），躲开桥头广场 / 悬索桥、两座栈桥、护岸、下沉花坡；DP 选最匀的一组"""
    p, s, i0, i1 = Ln["p"], Ln["s"], Ln["i0"], Ln["i1"]; ds = s[1] - s[0]; a, b = s[i0] + 14, s[i1] - 14
    cand = []
    for x in np.arange(a, b, 1.0):
        k = int(round(x / ds)); X, Z = p[k]
        if abs(Z - Z_BR) < 22 and X < 1112: continue                                   # 悬索桥桥面 + 锚碇 + 桥头塔
        if any(x0 - 5 < X < x1 + 5 and z0 - 5 < Z < z1 + 5 for x0, x1, z0, z1 in JETTY): continue
        if 1053 < X < 1068 or 973 < X < 1003: continue                                 # 护岸边、下沉花坡
        if any(np.hypot(X - px, Z - pz) < r + 2.2 for _, px, _, pz, _, r in props()): continue      # 步道上的店、树、长椅、灯笼
        cand.append(x)
    cand = np.array(cand); N = len(cand); INF = 1e18; best = np.full(N, INF); pre = np.full(N, -1)
    for i in range(N):
        if cand[i] - a <= 40: best[i] = (cand[i] - a - 26) ** 2 * .02 if cand[i] - a > 26 else 0.0
        lo = np.searchsorted(cand, cand[i] - 52); hi = np.searchsorted(cand, cand[i] - 30, side="right")
        if hi > lo:
            j = lo + int(np.argmin(best[lo:hi] + (cand[i] - cand[lo:hi] - 40) ** 2 * .05)); v = best[j] + (cand[i] - cand[j] - 40) ** 2 * .05
            if v < best[i]: best[i] = v; pre[i] = j
    ends = [i for i in range(N) if b - cand[i] <= 40]; i = min(ends, key=lambda q: best[q]); out = []
    while i >= 0: out.append(float(cand[i])); i = int(pre[i])
    return out[::-1]


# ---------------------------------------------------------------- 细节（detail）
def at(P, s, q):
    return np.stack([np.interp(q, s, P[:, i]) for i in range(3)], -1)


def deck_d(g, P, w, sg_out, joints):
    """一幅的细节：护墙竖缝（5 米）、反光片（20 米）、箱梁竖肋 + 挑梁（5 米）、底灯（24 米）、伸缩缝（墩上）"""
    s = VD.arcs(P); L = s[-1]; R0, T0 = VD.frames(P); h = w / 2; RR = lambda q: (lambda r: r / np.linalg.norm(r))(at(R0, s, q)); TT = lambda q: (lambda t: t / np.linalg.norm(t))(at(T0, s, q))
    for a in np.arange(2.5, L - 1, 5.0):
        p = at(P, s, a); r = RR(a); f = TT(a); f = f / np.linalg.norm(f)
        for sg in (-1, 1):
            rs = r * sg; o = p + rs * (h - .30 + .012) + UP * .03                             # 内侧斜面竖缝（朝车道）
            g.slab(o, o + f * .05, o + f * .05 + rs * .06 + UP * (VD.BARH - .14), o + rs * .06 + UP * (VD.BARH - .14), FLAT, VD.JOINT, n=-rs)
            if sg == sg_out:
                o = p + rs * (h + .03) - f * .02; g.slab(o - UP * .40, o + f * .04 - UP * .40, o + f * .04 + UP * (VD.BARH - .06), o + UP * (VD.BARH - .06), FLAT, VD.JOINT, dim(VD.JOINT, 1.2), n=rs)
                if int(a / 5) % 4 == 0: q = p + rs * (h - .12) + UP * (VD.BARH + .005); g.slab(q - f * .05 - rs * .04, q - f * .05 + rs * .04, q - f * .05 + rs * .04 + UP * .14, q - f * .05 - rs * .04 + UP * .14, FLAT, C(.95, .55, .12, .3), n=-f)
    # 箱梁：竖肋（两侧腹板、朝外一面 + 一个侧面）、挑梁（外侧每 5 米、内侧每 10 米）、底灯
    bx, by, tx, ty = 1.75, -VD.DEPTH, 2.05, -.66
    for i, a in enumerate(np.arange(2.5, L - 1, 5.0)):
        q = at(P, s, a); rr = RR(a); ff = TT(a)
        for sg in (-1, 1):
            a0, a1 = q + rr * tx * sg + UP * (ty - .09), q + rr * bx * sg + UP * (by + .10); o = rr * sg * .15; e = ff * .025
            g.slab(a1 + o - e, a1 + o + e, a0 + o + e, a0 + o - e, FLAT, VD.STL, dim(VD.STLD, .8), n=rr * sg); g.slab(a1 - ff * .025, a1 + o - e, a0 + o - e, a0 - ff * .025, FLAT, dim(VD.STL, .86), dim(VD.STLX, .9), n=-ff)
            if sg == sg_out or i % 2 == 0:
                aa, bb = q + rr * (tx + .05) * sg, q + rr * (h - .35) * sg; g.slab(aa + UP * -1.18, bb + UP * -.66, bb + UP * -.50, aa + UP * (ty - .02), FLAT, dim(VD.STLD, .80), n=ff if i % 2 else -ff)
                g.slab(aa + UP * -1.18 - ff * .07, aa + UP * -1.18 + ff * .07, bb + UP * -.66 + ff * .07, bb + UP * -.66 - ff * .07, FLAT, VD.STLD, VD.STL, n=-UP)
        if i % 5 == 2:
            o = q + UP * (by - .12); yaw = float(np.arctan2(ff[0], ff[2])); g.box(o, (.34, .12, 1.3), yaw, FLAT, C(.50, .54, .58)); u = rr * .11; v = ff * .58; o = o - UP * .012; g.slab(o - u - v, o + u - v, o + u + v, o - u + v, FLAT, C(1, .98, .92, .8), n=-UP)
    b = h - .30
    for j in joints:                                                                     # 伸缩缝：钢梳齿条
        if not 0 < j < L: continue
        p = at(P, s, j); f = TT(j); yaw = float(np.arctan2(f[0], f[2])); g.box(p, (2 * b, .065, .34), yaw, FLAT, C(.36, .37, .42), C(.50, .52, .57))


def lamp_pole(g, c, r, f, out):
    """中央分隔带双臂路灯：底座跨在两道护墙顶上，杆高 9.6，两臂各伸 3.5 米到两幅内侧车道上方"""
    yaw = float(np.arctan2(f[0], f[2])); g.box(c + UP * (VD.BARH - .06), (.46, .34, .46), yaw, FLAT, VD.STLD, VD.STL); k = C(.70, .74, .78)
    top = c + UP * 9.6; g.tube([c + UP * VD.BARH, c + UP * 6.0, top], [.12, .10, .08], k, 6)
    for sg in (-1, 1):
        rs = r * sg; pts = [top - UP * .25, top + UP * .25 + rs * 1.0, top + UP * .45 + rs * 2.4, top + UP * .45 + rs * 3.5]; g.tube(pts, [.07, .06, .055, .05], k, 4)
        e = pts[-1] + rs * .25 - UP * .02; g.box(e - UP * .05, (.30, .12, .30), yaw, FLAT, C(.50, .54, .60), C(.78, .80, .84))
        q = e - UP * .062; u = rs * .40; v = f * .12; g.slab(q - u - v, q + u - v, q + u + v, q - u + v, FLAT, C(1, .97, .88, .85), n=-UP); out.append(tuple(map(float, q - UP * .1)))


def gantry(g, c, r, f, deck_side, sign, face):
    """跨两幅的门架：两根立柱在外侧桥面边的牛腿上，桁架梁，标志牌只挂在 deck_side（±1 = 沿 r 的哪一幅）那幅上方，面朝 face（行车迎面）"""
    H = 6.4; xe = HALF + .55; k = C(.74, .76, .80)
    for sg in (-1, 1):
        b = c + r * xe * sg; g.box(b - UP * 1.1, (.9, .9, .9), float(np.arctan2(f[0], f[2])), FLAT, VD.STLD, VD.STL); g.beam(b - UP * .2, b + UP * (H + 1.0), .34, .34, FLAT, C(.62, .65, .70), C(.78, .80, .84))
    for y in (H, H + .95):
        for z in (-.35, .35): g.beam(c - r * (xe + .2) + UP * y + f * z, c + r * (xe + .2) + UP * y + f * z, .12, .12, FLAT, k)
    n = 8; xs = np.linspace(-xe, xe, n + 1)
    for i in range(n):
        y0, y1 = (H, H + .95) if i % 2 else (H + .95, H)
        for z in (-.35, .35): g.beam(c + r * xs[i] + UP * y0 + f * z, c + r * xs[i + 1] + UP * y1 + f * z, .07, .07, FLAT, dim(k, .88))
    w, hh = 4.8, 2.4; m = c + r * (OFF * deck_side) + f * (.48 * face); u = r * face * -1; u = u / np.linalg.norm(u); nn = f * face
    o = m - u * w / 2 + UP * (H - .55); g.slab(o - u * .07 - UP * .07 - nn * .04, o + u * (w + .07) - UP * .07 - nn * .04, o + u * (w + .07) + UP * (hh + .07) - nn * .04, o - u * .07 + UP * (hh + .07) - nn * .04, FLAT, C(.90, .91, .92), n=nn)
    atlas.put(g, sign, o, u, nn, w=w, h=hh); g.slab(o + u * (w + .07) - UP * .07 - nn * .06, o - u * .07 - UP * .07 - nn * .06, o - u * .07 + UP * (hh + .07) - nn * .06, o + u * (w + .07) + UP * (hh + .07) - nn * .06, FLAT, C(.50, .53, .58), n=-nn)


# ---------------------------------------------------------------- 组装
def build(seed=0):
    Ln = lines(); st = G(); dt = G(); lamps = []
    p, s, c, R, A, B, i0, i1 = Ln["p"], Ln["s"], Ln["c"], Ln["R"], Ln["A"], Ln["B"], Ln["i0"], Ln["i1"]
    # 桥面（高的那段）：放样点两幅共用同一组下标
    k = pick(p, Ln["psi"], i0, i1); RA = R[k]
    for P, sg in ((A[k], 1), (B[k], -1)): deck_s(st, P, W, sg)
    VD.loft(st, c[k] + UP * 0, [(-.14, VD.BARH - .04), (.14, VD.BARH - .04)], FLAT, [dim(CON, .92), dim(CON, .92)], VD.arcs(c[k]))
    solids(st, c[k], RA)
    # 两头挡墙实心匝道
    for a_, b_ in ((0, i0), (i1, len(s) - 1)):
        kk = np.unique(np.r_[np.arange(a_, b_ + 1, 6), b_])
        for P in (A[kk], B[kk]):
            gy = ground_lo(P[:, 0], P[:, 2], 2.0); gy = np.minimum(gy, P[:, 1] - .05); st.add(ramp(P, gy))
    # 桥墩
    sites = pier_sites(Ln); ds = s[1] - s[0]; table = []
    for n_, x in enumerate(sites):
        q = int(round(x / ds)); X, Z = p[q]; t = np.array([np.sin(Ln["psi"][q]), np.cos(Ln["psi"][q])]); gl = float(ground_lo(X, Z, 3.0)); sea = gl < 2.6
        foot = -1.0 if sea else gl - .05; h = float(Ln["y"][q]) - foot; ps, pd = pier(h, sea, n_ + 1); yaw = float(np.arctan2(t[0], t[1]))
        st.add(ps, (X, foot, Z), yaw); dt.add(pd, (X, foot, Z), yaw); table.append((n_ + 1, round(float(x), 1), round(float(X), 1), round(float(Z), 1), "海" if sea else "地 %.1f" % gl, round(h, 1)))
    # 细节：两幅
    for P, sg in ((A[k], 1), (B[k], -1)):
        sP = VD.arcs(P); jt = [float(np.interp(x, s[k], sP)) - 0.0 for x in sites]; deck_d(dt, P, W, sg, jt)
    # 路灯：中央分隔带，每 30 米一根
    sc = VD.arcs(c[k])
    for a in np.arange(15.0, sc[-1] - 10, LAMP_STEP):
        q = at(c[k], sc, a); r = at(R[k], sc, a); r /= np.linalg.norm(r); f = np.array([r[2], 0, -r[0]]); lamp_pole(dt, q, r, f, lamps)
    # 门架：两头各一座（迎着要下桥的车）+ 桥头 S 弯前各一座
    sA = VD.arcs(c[k]); gsite = [(160.0, 1, "gantry_0", 1), (sc[-1] - 160.0, -1, "gantry_1", -1)]
    zb0 = Z_BR - MID / 2 - 2 * R_B * np.sin(np.arccos(1 - (X_SEA - X_IN) / (2 * R_B))); jb = int(np.argmin(np.abs(c[k][:, 2] - (zb0 - 25)))); gsite.append((float(sA[jb]), -1, "gantry_2", -1))
    jb = int(np.argmin(np.abs(c[k][:, 2] - (Z_BR + (Z_BR - zb0) + 25)))); gsite.append((float(sA[jb]), 1, "gantry_2", 1))
    for a, side, sign, face in gsite:
        q = at(c[k], sc, a); r = at(R[k], sc, a); r /= np.linalg.norm(r); f = np.array([r[2], 0, -r[0]]); gantry(dt, q, r, f, side, sign, face)
    return {"size": (0.0, 0.0), "static": st, "detail": dt, "anim": [], "lamps": lamps, "far": far(Ln, sites), "_info": {"lines": Ln, "k": k, "piers": table, "gantries": gsite}}


def far(Ln, sites):
    """远景简模（给主控放进 cu_sites 的 lo 层：手机档 450 米外 / 桌面 1600 米外 static 不画了，靠它留住轮廓）：
       整幅一个闭合断面（路面 + 护墙 + 翼缘 + 箱梁底）40 米 / 6° 一段，外侧 LED 灯带，墩 = 柱 + 盖梁两个盒；不带碰撞"""
    g = G(); p, c, i0, i1 = Ln["p"], Ln["c"], Ln["i0"], Ln["i1"]; k = pick(p, Ln["psi"], 0, len(p) - 1, step=40.0, turn=np.radians(6)); P = c[k]; s = VD.arcs(P)
    h = HALF; e = h - .30; gx = OFF + 2.05; B = VD.BARH
    prof = [(-e, 0), (e, 0), (e, B), (h, B), (h, -.36), (h, -.42), (gx, -1.95), (-gx, -1.95), (-h, -.42), (-h, -.36), (-h, B), (-e, B), (-e, 0)]      # -.36~-.42 = 外侧 LED 灯带（和 static 同一个高度）
    cols = [VD.ASPH, VD.ASPH, dim(CON, .80), CON, np.clip(dim(CON, 1.1), 0, 1), np.clip(dim(CON, 1.1), 0, 1), CON, dim(CON, .80), LED, LED, dim(CON, .55), dim(CON, .45), dim(VD.STLD, .9), dim(VD.STLD, .9), dim(CON, .45), dim(CON, .55), LED, LED, dim(CON, .80), CON, np.clip(dim(CON, 1.1), 0, 1), np.clip(dim(CON, 1.1), 0, 1), CON, dim(CON, .80)]
    VD.loft(g, P, prof, FLAT, cols, s)
    ds = Ln["s"][1] - Ln["s"][0]
    for x in sites:
        q = int(round(x / ds)); X, Z = p[q]; t = Ln["psi"][q]; yaw = float(t); gl = float(ground_lo(X, Z, 3.0)); foot = -1.0 if gl < 2.6 else gl - .05; top = float(Ln["y"][q]) - VD.DEPTH - .30
        g.box((X, foot, Z), (2.6, top - 1.85 - foot, 1.9), yaw, FLAT, dim(CON, .70), CON); g.box((X, top - 1.85, Z), (2 * (HALF - .75), 1.85, 2.2), yaw, FLAT, dim(CON, .60), dim(CON, .95))
    return g


def report(r=None):
    r = r or build(); Ln = r["_info"]["lines"]; s, p, y, i0, i1 = Ln["s"], Ln["p"], Ln["y"], Ln["i0"], Ln["i1"]
    st, dt = r["static"], r["detail"]
    print("static 三角 %d  detail 三角 %d  far 三角 %d  碰撞 %d（static %d / detail %d）  灯 %d  外缘总宽 %.1f m" % (tris(st), tris(dt), tris(r["far"]), len(st.solids) + len(dt.solids), len(st.solids), len(dt.solids), len(r["lamps"]), 2 * HALF))
    print("中线全长 %.1f m（首尾误差摊掉 %.2f / %.2f m）；北匝道 %.1f m、南匝道 %.1f m；放样点 %d" % (s[-1], *Ln["err"], s[i0], s[-1] - s[i1], len(r["_info"]["k"])))
    tt = Ln["psi"]; kap = np.abs(np.gradient(tt, s)); print("最小半径 %.1f m；最大纵坡 %.2f%%" % (1 / kap.max(), 100 * np.abs(np.gradient(y, s)).max()))
    for a in list(np.arange(0, s[-1], 100.0)) + [s[-1]]:
        q = int(round(a / (s[1] - s[0]))); q = min(q, len(s) - 1); print("   s %6.0f  (%7.1f, %7.1f)  桥面 %5.2f  地面 %5.2f" % (s[q], p[q, 0], p[q, 1], y[q], Ln["g"][q]))
    print("桥墩", len(r["_info"]["piers"]))
    for t in r["_info"]["piers"]: print("  ", *t)
    sp = np.diff([t[1] for t in r["_info"]["piers"]]); print("跨度 最小 %.1f 最大 %.1f 平均 %.1f" % (sp.min(), sp.max(), sp.mean()))
    print("桥下 / 匝道里要清掉或挪开的现有东西（coast.bin 实例；桥底净空 < 1 米或压在匝道里）：")
    for k, x, y0, z, top, rr in conflicts(Ln): print("   %-9s (%7.1f, %7.1f)  顶 %5.1f  %s" % (k, x, z, top, rr))


def conflicts(Ln):
    out = []; p, s, y, R = Ln["p"], Ln["s"], Ln["y"], Ln["R"]
    for k, x, y0, z, top, r in props():
        i = int(np.argmin(np.hypot(p[:, 0] - x, p[:, 1] - z))); d = abs((x - p[i, 0]) * R[i, 0] + (z - p[i, 1]) * R[i, 2])
        if d > HALF + r * .5: continue
        if i <= Ln["i0"] or i >= Ln["i1"]: out.append((k, x, y0, z, top, "压在匝道里")); continue
        cl = y[i] - VD.DEPTH - top
        if cl < 1.0: out.append((k, x, y0, z, top, "桥底净空 %.1f" % cl))
    return out


if __name__ == "__main__":
    report()
