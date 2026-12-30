"""CU-01 海湾新城游乐园 · 过山车（coaster）。
   占地 220×120（x 长），原点 = 占地中心、地面 y = 0，入口（站房正面）朝 +z。
   线路：站台（前排，往 +x）→ 出站段 → 45 m 链条提升坡 → 顶上 90° 转向 → 56 m 长大俯冲（往 −z）→ 贴地 90° 高速弯 → 垂直回环（正圆 R14，侧移 5 m）
         → 骆驼峰（落到 4.8 m，下面能走人）→ 低空大 S + 爬升弯 → 左端 540° 下旋螺旋（半径 18→24 外扩，上下两圈不叠）→ 回正直段 → 刹车段 → 站台。
   轨道 = 双轨（六边管）+ 方中梁 + 梯形枕木；支架 = 彩色钢管（提升 / 顶弯黄、俯冲 / 回环红、其余青），高的做双腿 + X 撑；
   中梁两侧是夜里亮的灯带。站房 = 拱顶候车站（双侧站台 + 彩色拱肋 + 屋顶霓虹灯箱字「疾風コースター」）+ 前广场（排队栏、入口灯箱、身高尺、须知立牌）；
   场内几丛树和灌木（避开轨道、支架和岛上园路）。
   anim：一节车厢（4 座、朝 +z、原点 = 轨道面中心），type = train；另附可选的 "up"（每点轨道法向，回环里朝圆心）和 "v"（每点参考速度），都用 tuple（bake_up 存头时会丢 list）。"""
import os, sys
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.abspath(HERE + "/../../city_machi")]
from kit import *
import flush as FL
import atlas

GV = 9.81
Y = V(0, 1, 0)
# 段落标记（决定支架颜色、速度、灯带色）
ST, BRK, LIFT, TOP, DROP, BOT, LOOP, HILL, HELIX = range(9)
YEL = C(.98, .76, .10); RED = C(.90, .20, .22); CYAN = C(.10, .70, .82)
SUPC = {LIFT: YEL, TOP: YEL, DROP: RED, BOT: RED, LOOP: RED, HILL: CYAN, HELIX: CYAN, ST: CYAN, BRK: CYAN}
RAILC = C(.86, .87, .90); SPINEC = C(.22, .26, .44); TIEC = C(.34, .36, .42)
GLOWC = {LIFT: C(1, .80, .25, 1), TOP: C(1, .80, .25, 1), DROP: C(1, .30, .45, 1), BOT: C(1, .30, .45, 1), LOOP: C(1, .30, .45, 1)}
GLOW0 = C(.25, .95, 1, 1)
Z_FRONT = 30.0          # 站台 / 提升坡所在的线（z）
STA = (-68.0, -38.0)    # 站台轨道 x 范围
RAIL_Y = 0.8            # 站内轨道面高
PLAT_Y = 0.96           # 站台面（6 级台阶 × 0.16）


# ======================================================================== 线路
def _prof(t, k):
    """高度剖面：坡度 = 两头 sin² 缓起缓收（各占 k）、中间匀坡的梯形；返回 0→1"""
    u = np.linspace(0, 1, 2001); f = np.ones_like(u)
    if k > 1e-3:
        a = u < k; f[a] = np.sin(np.pi / 2 * u[a] / k) ** 2; b = u > 1 - k; f[b] = np.sin(np.pi / 2 * (1 - u[b]) / k) ** 2
    F = np.concatenate([[0], np.cumsum((f[1:] + f[:-1]) / 2)]); F /= F[-1]; return np.interp(t, u, F)


def _jog_angle(d, R, m):
    """两段反向圆弧（半径 R、中间夹 m 米直段）合起来侧移 d 要转的角度"""
    lo, hi = 1e-4, np.pi / 2
    for _ in range(60):
        a = (lo + hi) / 2; lo, hi = (a, hi) if 2 * R * (1 - np.cos(a)) + m * np.sin(a) < d else (lo, a)
    return (lo + hi) / 2


class _Turtle:
    def __init__(s, p, a):
        s.p = np.asarray(p, float); s.a = a; s.P = [s.p.copy()]; s.T = [ST]; s.U = [None]

    def h(s): return V(np.cos(s.a), 0, np.sin(s.a))
    def side(s): return V(-np.sin(s.a), 0, np.cos(s.a))      # a 增大的那一侧

    def _put(s, q, tag, up=None): s.P.append(np.asarray(q, float)); s.T.append(tag); s.U.append(up)

    def straight(s, L, y=None, k=.5, tag=HILL):
        assert L > 0, L
        y0 = s.p[1]; y1 = y0 if y is None else y; n = max(2, int(L / .25)); t = np.linspace(0, 1, n + 1)[1:]; H = _prof(t, k); h = s.h()
        for ti, Hi in zip(t, H): s._put(s.p + h * L * ti + Y * (y1 - y0) * Hi, tag)
        s.p = s.p + h * L + Y * (y1 - y0)

    def arc(s, R, ang, y=None, k=.5, R1=None, tag=HILL):
        """水平转弯 ang 弧度（正 = 往 side() 那边转）；R1 给了就是半径渐变（螺旋外扩）"""
        sg = np.sign(ang); R1 = R if R1 is None else R1; c = s.p + s.side() * sg * R; r0 = (s.p - c) / R; r0[1] = 0
        y0 = s.p[1]; y1 = y0 if y is None else y; L = abs(ang) * (R + R1) / 2; n = max(4, int(L / .25)); t = np.linspace(0, 1, n + 1)[1:]; H = _prof(t, k)
        sm = t * t * (3 - 2 * t); Rt = R + (R1 - R) * sm
        for ti, Hi, rr in zip(t, H, Rt):
            f = ang * ti; cf, sf = np.cos(f), np.sin(f); d = V(r0[0] * cf - r0[2] * sf, 0, r0[0] * sf + r0[2] * cf); q = c + d * rr; q[1] = y0 + (y1 - y0) * Hi; s._put(q, tag)
        s.a += ang; f = ang; cf, sf = np.cos(f), np.sin(f); d = V(r0[0] * cf - r0[2] * sf, 0, r0[0] * sf + r0[2] * cf); s.p = c + d * R1; s.p[1] = y1

    def loop(s, R, shift, tag=LOOP):
        """竖直回环（正圆），出口往 side() 侧移 shift"""
        p0 = s.p.copy(); h = s.h(); sd = s.side(); n = int(2 * np.pi * R / .25)
        for th in np.linspace(0, 2 * np.pi, n + 1)[1:]:
            u = th / (2 * np.pi); sm = u * u * (3 - 2 * u); s._put(p0 + h * R * np.sin(th) + Y * R * (1 - np.cos(th)) + sd * shift * sm, tag, -h * np.sin(th) + Y * np.cos(th))
        s.p = p0 + sd * shift

    def jog(s, d, R, y=None, tag=HILL):
        """S 形侧移 d（正 = 往 side()）：两段反向圆弧"""
        al = np.arccos(1 - abs(d) / (2 * R)); y0 = s.p[1]; y1 = y0 if y is None else y; ym = (y0 + y1) / 2
        s.arc(R, np.sign(d) * al, ym, .5, tag=tag); s.arc(R, -np.sign(d) * al, y1, .5, tag=tag)


def _route():
    """按段落拼出整圈中心线（密采样 0.25 m），返回 点、标记、强制法向"""
    xs0, xs1 = STA; t = _Turtle((xs0, RAIL_Y, Z_FRONT), 0.0)
    t.straight(xs1 - xs0, tag=ST)
    t.straight(14, tag=BRK)                                    # 出站段（转运轮）
    t.straight(92, 45.0, .17, tag=LIFT)                       # 提升坡：约 31°
    t.arc(16, -np.pi / 2, 44.2, .5, tag=TOP)                  # 顶上往 −z 转 90°
    t.straight(3, 43.6, .5, tag=TOP)
    t.straight(56, 2.4, .5, tag=DROP)                         # 大俯冲：最陡约 56°，谷底竖弯半径 > 20 m
    t.straight(4, tag=BOT)
    t.arc(20, -np.pi / 2, 2.6, .5, tag=BOT)                   # 贴地高速弯，转向 −x
    t.straight(16, tag=BOT)                                   # 进环前留 16 m 直段：侧倾回正
    t.loop(14.0, -5.0, tag=LOOP)                              # 回环（正圆，出口往 +z 侧移）
    t.straight(8, tag=HILL)
    t.straight(30, 12.0, .5, tag=HILL); t.straight(30, 4.8, .5, tag=HILL)       # 骆驼峰（峰顶竖弯半径约 20 m）；落到 4.8 m，下面能走人（岛上园路从这里穿过）
    t.straight(4, tag=HILL)
    # 低空大 S：先在 4.8 m 往 +z 甩一个高速弯，再反向爬升弯到 21 m 进螺旋（两段同半径，侧移量 = 螺旋入口要的 z）
    R0, R1 = 18.0, 24.0; xc = xs0 - 30.0; ze = Z_FRONT - R0 - R1; d = ze - t.p[2]; Rj = 34.0; al = _jog_angle(abs(d), Rj, 6.0)
    t.arc(Rj, -np.sign(d) * al, 4.8, .5, tag=HILL); t.straight(6, tag=HILL); t.arc(Rj, np.sign(d) * al, 21.0, .5, tag=HILL)     # side() 朝 −z（往 −x 走时），所以取负
    assert t.p[0] - xc > 2, t.p[0] - xc
    t.straight(t.p[0] - xc, 21.0, tag=HILL)
    t.arc(R0, -3 * np.pi, RAIL_Y, .22, R1=R1, tag=HELIX)
    t.straight(14, tag=HILL)
    t.straight(xs0 - t.p[0], tag=BRK)
    P = np.array(t.P); err = np.linalg.norm(P[-1] - P[0]); assert err < .05, err
    return P[:-1], np.array(t.T[:-1]), t.U[:-1]


def _resample(P, tags, ups, step=2.0):
    Q = np.vstack([P, P[:1]]); d = np.linalg.norm(np.diff(Q, axis=0), axis=1); S = np.concatenate([[0], np.cumsum(d)]); L = S[-1]; n = int(np.ceil(L / step)); s = np.arange(n) * L / n
    X = np.stack([np.interp(s, S, Q[:, i]) for i in range(3)], 1); j = np.clip(np.searchsorted(S, s), 0, len(P) - 1)
    up = np.array([u if u is not None else (np.nan, np.nan, np.nan) for u in ups] + [(np.nan,) * 3]); Uf = np.stack([np.interp(s, S, up[:, i]) for i in range(3)], 1)
    return X, tags[j], Uf, L


def _frames(X, tags, Uf, L):
    n = len(X); ds = L / n; T = np.roll(X, -1, 0) - np.roll(X, 1, 0); T /= np.linalg.norm(T, axis=1)[:, None]
    # 参考速度：站 / 刹车 / 提升 慢；之后按能量（顶 45 m 起 3 m/s，摩擦损失）
    v = np.zeros(n); itop = np.argmax(np.where(tags == LIFT, X[:, 1], -1)); s_since = 0.0
    for k in range(n):
        i = (itop + k) % n; tg = tags[i]
        if tg in (ST, BRK, LIFT): v[i] = 3.5 if tg != BRK else 5.0; s_since = 0
        else: s_since += ds; v[i] = np.sqrt(max(16.0, 9 + 2 * GV * (45.2 - X[i, 1]) - .9 * s_since))
    a = np.unwrap(np.arctan2(T[:, 2], T[:, 0])); hz = np.hypot(T[:, 0], T[:, 2]); da = (np.roll(a, -1) - np.roll(a, 1)); da = (da + np.pi) % (2 * np.pi) - np.pi; kap = da / (2 * ds)
    lp = ~np.isnan(Uf[:, 0]); kap[lp | (hz < .3)] = 0
    phi = np.arctan2(v * v * kap, GV); phi = np.clip(phi, -np.radians(78), np.radians(78)); phi[lp] = 0
    w = np.exp(-.5 * (np.arange(-12, 13) / 4.0) ** 2); w /= w.sum(); phi = sum(w[j] * np.roll(phi, 12 - j) for j in range(25))
    zm = lp | np.isin(tags, (ST, BRK))
    if zm.any():                                                        # 回环、站台、刹车段前后 12 m 把侧倾收成 0，进环不扭
        li = np.nonzero(zm)[0]; dd = np.min(np.minimum(abs(np.arange(n)[:, None] - li[None]), n - abs(np.arange(n)[:, None] - li[None])), 1); q = np.clip(dd / 6.0, 0, 1); phi *= q * q * (3 - 2 * q)
    Rs = np.stack([-T[:, 2], 0 * hz, T[:, 0]], 1); Rs /= np.maximum(np.linalg.norm(Rs, axis=1), 1e-6)[:, None]
    Yp = Y[None] - T * T[:, 1:2]; Yp /= np.linalg.norm(Yp, axis=1)[:, None]
    U = Yp * np.cos(phi)[:, None] + Rs * np.sin(phi)[:, None]
    U[lp] = Uf[lp]; U -= T * (U * T).sum(1)[:, None]; U /= np.linalg.norm(U, axis=1)[:, None]
    Lt = np.cross(U, T); return T, U, Lt, v, np.degrees(phi)


def route():
    P, tg, up = _route(); X, tags, Uf, L = _resample(P, tg, up); T, U, Lt, v, bank = _frames(X, tags, Uf, L)
    return dict(X=X, tags=tags, T=T, U=U, L=Lt, v=v, bank=bank, len=L)


def clearance(R, gap=12.0):
    """不相邻两段轨道中心线的最近距离（排除弧长 gap 以内）"""
    X = R["X"]; n = len(X); ds = R["len"] / n; k = int(gap / ds); best = (1e9, 0, 0)
    D = np.linalg.norm(X[:, None] - X[None], axis=2); i, j = np.indices(D.shape); cyc = np.minimum(abs(i - j), n - abs(i - j)); D[cyc <= k] = 1e9
    a = np.unravel_index(np.argmin(D), D.shape); return D[a], a


# ======================================================================== 几何小工具
def _shade(c, n):
    """顶点色乘一点朝向明暗（朝下的面暗、略偏冷）——没有实时 AO，靠这个出体积"""
    c = np.asarray(c, float); k = .80 + .20 * np.clip(n[1], -1, 1) * .5 + .10; out = c.copy(); out[:3] = np.clip(c[:3] * k * (1, 1, 1.02 if n[1] < -.3 else 1), 0, 1); return out


def _sweep(g, P, U, L, prof, col, closed=False, smooth=False, layer=FLAT, cols=None):
    """沿轨道框架扫掠截面：prof = [(横, 上)]（从轨道看过去逆时针 = 法线朝外）；cols 可按环给颜色"""
    P, U, L = (np.asarray(a, float) for a in (P, U, L)); prof = np.asarray(prof, float); m, k = len(P), len(prof)
    Q = P[:, None] + L[:, None] * prof[None, :, 0:1] + U[:, None] * prof[None, :, 1:2]; cen = prof.mean(0)
    for j in range(k if closed else k - 1):
        j2 = (j + 1) % k; e = prof[j2] - prof[j]; nl, nu = e[1], -e[0]; mid = (prof[j] + prof[j2]) / 2
        if (mid - cen) @ (nl, nu) < 0 and closed: nl, nu = -nl, -nu
        ln = np.hypot(nl, nu); nl, nu = nl / ln, nu / ln
        if smooth:
            def vn(q): d = prof[q] - cen; d = d / np.linalg.norm(d); return L * d[0] + U * d[1]
            n0, n1 = vn(j), vn(j2)
        else: n0 = n1 = L * nl + U * nu
        cc = np.broadcast_to(np.asarray(col if cols is None else cols, float), (m, 4)); sh = lambda n: cc * np.concatenate([np.repeat(.84 + .16 * n[:, 1:2], 3, 1), np.ones((m, 1))], 1)
        c0, c1 = sh(n0), sh(n1)
        uv = None
        if layer >= 0:
            S = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]) / span(layer); w = np.hypot(*e) / span(layer)
            ua = np.stack([S, 0 * S], 1); ub = np.stack([S, 0 * S + w], 1); uv = [ua[:-1], ua[1:], ub[1:], ub[:-1]]
        g.raw([Q[:-1, j], Q[1:, j], Q[1:, j2], Q[:-1, j2]], [n0[:-1], n0[1:], n1[1:], n1[:-1]], [c0[:-1], c0[1:], c1[1:], c1[:-1]], layer, uv)


def _keep(R, ang=4.0, far=10.0):
    """轨道几何用的环：直段稀、弯处密（动画路径仍是 2 m 一点）"""
    T, U, X, tags = R["T"], R["U"], R["X"], R["tags"]; keep = [0]; ca = np.cos(np.radians(ang))
    for i in range(1, len(X)):
        j = keep[-1]
        if T[i] @ T[j] < ca or U[i] @ U[j] < ca or np.linalg.norm(X[i] - X[j]) > far or tags[i] != tags[i - 1] or tags[i] != tags[min(i + 1, len(X) - 1)]: keep.append(i)
    return np.array(keep + [0])


def _col(g, a, b, r, c, k=8):
    g.tube([a, b], r, c, k)


_FC = {}


def _text_rects(txt, px, font="Noto Sans SC Bold (TrueType).otf"):
    """用系统字体把一行字栅格化，再把亮像素合并成矩形（行内连续段 + 往下延伸），返回 [(x0, y0, x1, y1)]（像素，y 向下）和宽高"""
    from PIL import Image, ImageDraw, ImageFont
    k = (font, px)
    if k not in _FC: _FC[k] = ImageFont.truetype("C:/Windows/Fonts/" + font, px)
    f = _FC[k]; bb = f.getbbox(txt); W, H = bb[2] - bb[0] + 2, bb[3] - bb[1] + 2
    im = Image.new("L", (W, H)); ImageDraw.Draw(im).text((1 - bb[0], 1 - bb[1]), txt, font=f, fill=255); m = np.array(im) > 110; used = np.zeros_like(m); out = []
    for j in range(H):
        i = 0
        while i < W:
            if not m[j, i] or used[j, i]: i += 1; continue
            i1 = i
            while i1 < W and m[j, i1] and not used[j, i1]: i1 += 1
            j1 = j + 1
            while j1 < H and m[j1, i:i1].all() and not used[j1, i:i1].any(): j1 += 1
            used[j:j1, i:i1] = True; out.append((i, j, i1, j1)); i = i1
    return out, W, H


def _text(g, o, u, n, txt, h, c, px=30, font="Noto Sans SC Bold (TrueType).otf", dz=.04):
    """一行字做成发光矩形片（霓虹 / 灯箱字）：o = 字行左下角，u 右方向，n 朝外（字面竖直），h = 字高（米）；返回宽度"""
    o, u, n = (np.asarray(v, float) for v in (o, u, n)); rs, W, H = _text_rects(txt, px, font); s = h / H
    for x0, y0, x1, y1 in rs:
        g.face(o + u * x0 * s + Y * (H - y1) * s + n * dz, u, (x1 - x0) * s, (y1 - y0) * s, n, FLAT, c, c)
    return W * s


# ======================================================================== 车厢（一节 4 座，朝 +z，原点 = 轨道面中心）
def car(seed=0):
    g = G(); body = C(.93, .24, .32); white = C(.95, .95, .96); navy = C(.16, .18, .28); yel = C(.98, .78, .12); dark = C(.20, .21, .25)
    for sx in (-1, 1):                                              # 轮组：包住轨道（上轮 / 侧轮 / 下轮）
        for z in (-.95, .95):
            g.bevel((sx * .60, -.36, z), (.26, .58, .46), 0, FLAT, dark, b=.03)
            g.box((sx * .78, -.24, z), (.10, .34, .30), 0, FLAT, C(.12, .12, .14))
        g.box((sx * .38, -.06, 0), (.12, .26, 2.1), 0, FLAT, dark)
    g.beam((-.60, -.18, -.95), (.60, -.18, -.95), .14, .14, FLAT, dark); g.beam((-.60, -.18, .95), (.60, -.18, .95), .14, .14, FLAT, dark)
    g.bevel((0, .16, 0), (1.9, .22, 2.9), 0, FLAT, navy, b=.04)                       # 底盘
    prof = [(-1.45, .36), (1.22, .36), (1.50, .44), (1.66, .60), (1.62, .76), (1.42, .92), (1.12, 1.02), (-1.30, 1.02), (-1.50, .80)]  # 侧面轮廓（z, y）：车头圆鼻
    w = .98; n = len(prof)
    for i in range(n):                                              # 外壳：沿 x 挤出
        z0, y0 = prof[i]; z1, y1 = prof[(i + 1) % n]; nn = V(0, z1 - z0, -(y1 - y0)); nn = -nn / np.linalg.norm(nn)
        if i == 6: continue                                         # 顶面（座舱口）不封
        a = V(-w, y0, z0); b = V(w, y0, z0); c2 = V(w, y1, z1); d = V(-w, y1, z1); g.slab(a, b, c2, d, FLAT, _shade(body if nn[1] > -.5 else dim(body, .7), nn), n=nn)
    for sx in (-1, 1):                                              # 两侧封板（扇形拆成四边形）
        c0 = V(sx * w, .66, 0); nn = V(sx, 0, 0)
        for i in range(n):
            z0, y0 = prof[i]; z1, y1 = prof[(i + 1) % n]; g.slab(c0, V(sx * w, y0, z0), V(sx * w, y1, z1), V(sx * w, y1, z1), FLAT, body, n=nn)
        o = V(sx * (w + .03), .60, -1.40); uu = V(0, 0, 1); g.slab(o, o + uu * 2.75, o + uu * 2.75 + Y * .10, o + Y * .10, FLAT, white, n=nn)          # 白腰线
        o2 = V(sx * (w + .03), .42, -1.30); g.slab(o2, o2 + uu * 2.55, o2 + uu * 2.55 + Y * .05, o2 + Y * .05, FLAT, C(.3, .95, 1, .9), n=nn)        # 侧面灯条
    g.bevel((0, .66, -.05), (1.94, .06, 2.5), 0, FLAT, C(.22, .22, .26), b=.01)       # 座舱地板
    for z in (.42, -.78):                                           # 两排、每排两座
        for x in (-.44, .44):
            g.bevel((x, .72, z), (.72, .16, .56), 0, FLAT, navy, b=.04)
            g.bevel((x, .72, z - .32), (.70, .92, .14), 0, FLAT, navy, b=.05)
            g.bevel((x, 1.64, z - .32), (.38, .22, .14), 0, FLAT, dim(navy, 1.3), b=.05)
            g.tube([(x, 1.62, z - .22), (x, 1.66, z + .02), (x, 1.36, z + .26), (x, 1.02, z + .30)], .07, yel, 6)    # 压肩护栏
            g.box((x, .98, z + .30), (.42, .08, .10), 0, FLAT, yel)
    for x in (-.55, .55): g.box((x, .60, 1.655), (.24, .10, .05), 0, FLAT, C(1, .95, .8, 1))  # 车头灯
    g.slab(V(-w, .80, 1.565), V(w, .80, 1.565), V(w, .86, 1.50), V(-w, .86, 1.50), FLAT, yel, n=V(0, .6, .8))      # 车鼻黄色饰条
    g.box((0, .30, -1.62), (.30, .14, .30), 0, FLAT, dark)                                     # 连接器
    return g


# ======================================================================== 支架
def _dense(R):
    X, U = R["X"], R["U"]; X2 = (X + np.roll(X, -1, 0)) / 2; U2 = U + np.roll(U, -1, 0); U2 /= np.linalg.norm(U2, axis=1)[:, None]
    P = np.empty((2 * len(X), 3)); P[0::2] = X; P[1::2] = X2; Uu = np.empty_like(P); Uu[0::2] = U; Uu[1::2] = U2; return P, Uu


def _clear(R, D, i, segs, win=5, station=None):
    """支架杆件和别的轨道（车厢包络）够不够远"""
    P, Uu = D; n = len(R["X"]); idx = np.arange(len(P)) // 2; cyc = np.minimum(abs(idx - i), n - abs(idx - i)); far = cyc > win
    env = (P + Uu * .55)[far]; spn = (P - Uu * .75)[far]
    for a, b, r in segs:
        a, b = np.asarray(a, float), np.asarray(b, float); m = max(2, int(np.linalg.norm(b - a) / .7)); q = a + (b - a) * np.linspace(0, 1, m)[:, None]
        if station is not None and np.any((q[:, 0] > station[0]) & (q[:, 0] < station[1]) & (q[:, 2] > station[2]) & (q[:, 2] < station[3]) & (q[:, 1] < station[4])): return False
        if len(env) and (np.min(np.linalg.norm(q[:, None] - env[None], axis=2)) < 2.0 + r or np.min(np.linalg.norm(q[:, None] - spn[None], axis=2)) < .8 + r): return False
    return True


def supports(R, st_box):
    """沿线每 8~10 m 一个支架，先试竖柱 / 双腿，挡到别的轨道就换斜撑 / 偏置柱；回环只撑两侧和底"""
    X, U, T, tags = R["X"], R["U"], R["T"], R["tags"]; n = len(X); ds = R["len"] / n; D = _dense(R); out = []; last = -99.0; s = 0.0
    lp = np.nonzero(tags == LOOP)[0]; loop_sides = set()
    if len(lp):
        h = len(lp) // 2; a, b = lp[:h], lp[h:]; loop_sides = {int(a[np.argmin(abs(U[a, 1]))]), int(b[np.argmin(abs(U[b, 1]))])}
    for i in range(n):
        s = i * ds; tg = tags[i]
        if tg in (ST, BRK): continue
        if tg == LOOP and i not in loop_sides: continue
        if i not in loop_sides and U[i, 1] < .25: continue
        A = X[i] - U[i] * 1.2; gap = 7.0 if A[1] < 6 else (8.5 if A[1] < 25 else 9.5)
        if s - last < gap and i not in loop_sides: continue
        if A[1] < .6: continue
        Th = V(T[i, 0], 0, T[i, 2]); Th = Th / max(np.linalg.norm(Th), 1e-6) if np.linalg.norm(Th) > .1 else V(1, 0, 0); Lh = np.cross(Y, Th); g0 = V(A[0], 0, A[2])
        r = float(np.clip(.22 + .005 * A[1], .22, .42)); cands = []
        if A[1] < 2.2: cands.append(("ped", [(g0, A, .4)]))
        else:
            if i in loop_sides: cands.append(("twin", [(g0 + Lh * 7, A + Lh * .9, r), (g0 - Lh * 7, A - Lh * .9, r)]))
            if A[1] > 15: w = 1.0 + .05 * A[1]; cands.append(("twin", [(g0 + Lh * w, A + Lh * .9, r), (g0 - Lh * w, A - Lh * .9, r)]))
            cands.append(("col", [(g0, A, r)]))
            if A[1] > 15: w = .45 * A[1]; cands.append(("aft", [(g0 + Th * w, A, r), (g0 - Th * w, A, r)]))
            for off in (4.5, 6.5, 8.5):
                for sg in (1, -1):
                    q = A + Lh * sg * off; cands.append(("off", [(V(q[0], 0, q[2]), q + Y * .3, r), (q, A, .22)]))
        for kind, segs in cands:
            if _clear(R, D, i, segs, station=st_box): out.append((i, kind, segs, tg, A, Lh, Th)); last = s; break
    return out


def _draw_support(st, sd, R):
    i, kind, segs, tg, A, Lh, Th = sd; c = SUPC.get(tg, CYAN); pad = C(.70, .70, .70)
    X, U = R["X"], R["U"]; cap = X[i] - U[i] * 1.02
    if kind == "ped":
        a, b, r = segs[0]; h = b[1] + .25; st.bevel((a[0], 0, a[2]), (.6, h, 1.1), float(np.arctan2(-Th[2], Th[0])), FLAT, C(.62, .63, .66), b=.05); st.solid((a[0], 0, a[2]), (.6, h, 1.1), float(np.arctan2(-Th[2], Th[0]))); return
    for a, b, r in segs:
        _col(st, a, b, r, c, 8 if r > .3 else 6)
        if a[1] < .1:
            st.bevel((a[0], 0, a[2]), (r * 2 + .7, .35, r * 2 + .7), float(np.arctan2(-Th[2], Th[0])), FLAT, pad, b=.05)
            hh = min(b[1], 6.0); mid = a + (b - a) * (hh / max(b[1], 1e-3)) / 2; ww = max(.55, 2 * r + .2); st.solid((mid[0], 0, mid[2]), (ww, hh, ww), 0.0)
    _col(st, A, cap, .24, c, 6)                                        # 柱头接到中梁底
    if kind == "twin":                                                 # 双腿：横梁 + X 撑
        (a0, b0, r0), (a1, b1, _) = segs; _col(st, b0, b1, .2, c, 6); lv = np.arange(9.0, A[1] - 4, 9.0); ys = [0.0, *lv, A[1]]
        P0 = lambda y: a0 + (b0 - a0) * (y / b0[1]); P1 = lambda y: a1 + (b1 - a1) * (y / b1[1])
        for y in lv: _col(st, P0(y), P1(y), .14, c, 6)
        for ya, yb in zip(ys[1:-1], ys[2:-1] + [A[1] - .6]):
            if yb - ya > 3: _col(st, P0(ya), P1(yb), .1, dim(c, .85), 6); _col(st, P1(ya), P0(yb), .1, dim(c, .85), 6)
    if kind == "aft": (a0, b0, r0), (a1, b1, _) = segs; y = A[1] * .45; _col(st, a0 + (b0 - a0) * .45, a1 + (b1 - a1) * .45, .14, c, 6)


# ======================================================================== 轨道
def track(R, st, dt):
    X, U, L, T, tags = R["X"], R["U"], R["L"], R["T"], R["tags"]; k = _keep(R); P, Uk, Lk = X[k], U[k], L[k]
    hexa = [(np.cos(a) * .11, np.sin(a) * .11) for a in np.arange(6) * np.pi / 3 + np.pi / 6]
    for sx in (-.6, .6): _sweep(st, P, Uk, Lk, [(sx + x, y - .11) for x, y in hexa], RAILC, closed=True, smooth=True)
    _sweep(st, P, Uk, Lk, [(-.28, -1.05), (.28, -1.05), (.28, -.45), (-.28, -.45)], SPINEC, closed=True)   # 中梁
    gc = np.array([GLOWC.get(int(t), GLOW0) for t in tags[k]]); gc[:, 3] = 1 - .9
    for sx in (-1, 1): _sweep(st, P, Uk, Lk, [(sx * .30, -.80), (sx * .30, -.68)][::sx], GLOW0, cols=gc)   # 中梁两侧灯带（夜里亮）
    # 枕木：梯形板，2 m 一块
    for i in range(len(X)):
        if tags[i] == ST and i % 2: continue
        p, u, l, t = X[i], U[i], L[i], T[i]; q = [(-.64, -.13), (.64, -.13), (.26, -.47), (-.26, -.47)]; Q = [p + l * a + u * b for a, b in q]
        for sg in (1, -1): dt.slab(*[v + t * .06 * sg for v in Q], FLAT, _shade(TIEC, t * sg), n=t * sg)
        dt.slab(Q[0] - t * .06, Q[1] - t * .06, Q[1] + t * .06, Q[0] + t * .06, FLAT, dim(TIEC, 1.15), n=u)
    # 提升坡：链条 + 检修走道（单侧）+ 扶手
    li = np.nonzero(tags == LIFT)[0]; li = li[(X[li, 1] > 1.5) & (X[li, 1] < 43.5)]
    if len(li):
        kk = li[::3] if len(li) > 6 else li; kk = np.unique(np.concatenate([kk, [li[-1]]]))
        _sweep(dt, X[kk], U[kk], L[kk], [(.07, -.16), (-.07, -.16)], C(.18, .18, .2))
        _sweep(dt, X[kk], U[kk], L[kk], [(-.95, -.55), (-1.75, -.55)], C(.55, .56, .6), layer=CORRUG)
        Y2 = U[kk] * 0 + Y; _sweep(dt, X[kk] - L[kk] * 1.72 + Y2 * .5, Y2, L[kk], [(-.04, -.04), (-.04, .04), (.04, .04), (.04, -.04)], YEL, closed=True)
        for i in li[::2]: dt.beam(X[i] - L[i] * 1.72 - U[i] * .55, X[i] - L[i] * 1.72 + Y * .55, .06, .06, FLAT, YEL); dt.beam(X[i] - L[i] * .62 - U[i] * .5, X[i] - L[i] * 1.75 - U[i] * .55, .08, .08, FLAT, TIEC)
    # 刹车段：铜色刹车片
    for i in np.nonzero(tags == BRK)[0]:
        for d in (-.6, .6): dt.beam(X[i] + T[i] * d + U[i] * -.1, X[i] + T[i] * (d + .5) + U[i] * -.1, .05, .22, FLAT, C(.80, .52, .28))
    # 贴地段的碰撞：轨道面低于 3.4 m 的地方挡人
    run = []
    for i in list(range(len(X))) + [0]:
        if (tags[i] not in (ST, BRK) or not STA[0] - 3 < X[i, 0] < STA[1] + 3) and X[i, 1] < 3.4 and U[i, 1] > .2: run.append(i)     # 站房外的刹车 / 出站段也挡
        else:
            if len(run) > 1:
                for a in range(0, len(run) - 1, 3):
                    j = run[min(a + 3, len(run) - 1)]; p, q = X[run[a]], X[j]; d = q - p; ln = np.hypot(d[0], d[2])
                    if ln > .5: m = (p + q) / 2; st.solid((m[0], 0, m[2]), (ln + .4, p[1], 1.6), float(np.arctan2(-d[2], d[0])), h2=q[1])
            run = []


# ======================================================================== 站房（拱顶候车站）+ 前广场
def _arc_y(z, half=6.6, eave=5.8, apex=8.2):
    r = (half ** 2 + (apex - eave) ** 2) / (2 * (apex - eave)); cy = apex - r; return cy + np.sqrt(np.maximum(r * r - z * z, 0))


def _fit(txt, h, w, px=22):
    _, W, H = _text_rects(txt, px); return min(h, w * H / W)


def _board(dt, x, z, hc, title, lines):
    """立牌正面：彩色抬头 + 白底三行字（贴在立牌板 +z 面上）"""
    o = V(x - .55, 0, z); dt.face(o + V(0, 1.58, .02), V(1, 0, 0), 1.1, .40, V(0, 0, 1), FLAT, hc, hc)
    dt.face(o + V(0, .40, .02), V(1, 0, 0), 1.1, 1.16, V(0, 0, 1), FLAT, C(.97, .96, .93, .15), C(.97, .96, .93, .15)); dt.face(o + V(0, .32, .02), V(1, 0, 0), 1.1, .08, V(0, 0, 1), FLAT, YEL, YEL)
    h = _fit(title, .22, 1.0); w = _text_rects(title, 22)[1] / _text_rects(title, 22)[2] * h; _text(dt, o + V(.55 - w / 2, 1.67, 0), V(1, 0, 0), V(0, 0, 1), title, h, C(1, 1, 1, .6), 22, dz=.05)
    for j, ln in enumerate(lines):
        h = _fit(ln, .12, .96, 14); _text(dt, o + V(.07, 1.32 - j * .3, 0), V(1, 0, 0), V(0, 0, 1), ln, h, C(.14, .16, .30), 14, dz=.05)


def station(st, dt, seed=0):
    x0, x1 = STA[0] - 3, STA[1] + 3; Z = Z_FRONT; pc = C(.86, .85, .82); edge = C(.95, .78, .16); gl = C(.32, .44, .56)
    # 站台（前 = 上车，后 = 下车）
    for z0, z1 in ((Z + 1.25, Z + 5.6), (Z - 5.6, Z - 1.25)):
        st.bevel(((x0 + x1) / 2, 0, (z0 + z1) / 2), (x1 - x0, PLAT_Y, z1 - z0), 0, FLAT, C(.74, .74, .76), b=.04, top=TILE_S, topc=pc); FL.unlid(st)
        ze = z0 + .32 if z0 > Z else z1 - .32; FL.floor(st, (x0 + .04, z0 + .04, x1 - .04, z1 - .04), PLAT_Y, TILE_S, pc, [(x0 + .3, ze - .18, x1 - .3, ze + .18, (FLAT, edge))])      # 站台面 + 黄色警示线（嵌在面里，SCN-11）
        st.solid(((x0 + x1) / 2, 0, (z0 + z1) / 2), (x1 - x0, PLAT_Y, z1 - z0))
        zf = z0 if z0 > Z else z1; nf = V(0, 0, -1 if z0 > Z else 1); zq = zf + nf[2] * .03          # 站台边（朝轨道那面）黄黑斜纹
        st.slab(V(x0, .12, zq), V(x1, .12, zq), V(x1, PLAT_Y - .06, zq), V(x0, PLAT_Y - .06, zq), HAZARD, C(1, 1, 1), n=nf)
    st.flat(V(x0, .07, Z - 1.25), V(x1, .07, Z - 1.25), V(x1, .07, Z + 1.25), V(x0, .07, Z + 1.25), UP, CONCRETE, C(.30, .31, .34))   # 轨道槽底
    # 台阶：前面上车（6 级）、后面出站
    for zs, sg, xc, w in ((Z + 5.6, 1, -53.0, 7.0), (Z - 5.6, -1, -44.0, 4.0)):
        for k in range(6):
            h = PLAT_Y - .16 * k; st.bevel((xc, 0, zs + sg * (.15 + .3 * k)), (w, h, .3), 0, FLAT, C(.70, .70, .72), b=.02, top=PAVE_S, topc=C(.82, .81, .79))
        st.solid((xc, 0, zs + sg * .9), (1.8, .16, w), np.pi / 2 * sg, h2=PLAT_Y)
    # 拱肋 + 柱：红 / 黄 / 青轮换
    zz = np.linspace(-6.6, 6.6, 11); ribs = np.arange(x0 + 1, x1, 6.0); rc = [RED, YEL, CYAN]
    for k, x in enumerate(ribs):
        pts = [V(x, 0, Z + 6.6)] + [V(x, _arc_y(z), Z + z) for z in zz[::-1]] + [V(x, 0, Z - 6.6)]
        st.tube(pts, .2, rc[k % 3], 8)
        for sg in (1, -1): st.bevel((x, 0, Z + sg * 6.6), (.8, .3, .8), 0, FLAT, C(.7, .7, .72), b=.04); st.solid((x, 0, Z + sg * 6.6), (.6, 5.6, .6))
    for z in (-4.0, 0.0, 4.0): st.tube([V(x0 + .5, _arc_y(z) - .05, Z + z), V(x1 - .5, _arc_y(z) - .05, Z + z)], .12, C(.85, .86, .88), 6)
    # 屋面：上面白铁皮、下面浅灰吊顶，檐口一圈青色饰带
    zr = np.linspace(-7.6, 7.6, 15); ya = _arc_y(zr) + .25; rx0, rx1 = x0 - 2, x1 + 2
    for i in range(len(zr) - 1):
        a, b = V(0, ya[i], Z + zr[i]), V(0, ya[i + 1], Z + zr[i + 1]); n = np.cross(b - a, V(1, 0, 0)); n = n / np.linalg.norm(n); n = n if n[1] > 0 else -n
        st.slab(a + V(rx0, 0, 0), a + V(rx1, 0, 0), b + V(rx1, 0, 0), b + V(rx0, 0, 0), METALROOF, _shade(C(.93, .93, .92), n), n=n)
        st.slab(a + V(rx0, -.22, 0), a + V(rx1, -.22, 0), b + V(rx1, -.22, 0), b + V(rx0, -.22, 0), FLAT, C(.70, .73, .78), n=-n)
        for xe, sg in ((rx0, -1), (rx1, 1)): st.slab(a + V(xe, -.22, 0), b + V(xe, -.22, 0), b + V(xe, .05, 0), a + V(xe, .05, 0), FLAT, CYAN, n=V(sg, 0, 0))
    for sg in (1, -1):
        e = V(0, ya[0 if sg < 0 else -1], Z + sg * 7.6); st.slab(e + V(rx0, -.55, 0), e + V(rx1, -.55, 0), e + V(rx1, .05, 0), e + V(rx0, .05, 0), FLAT, CYAN, n=V(0, 0, sg))
        dt.slab(e + V(rx0, -.42, sg * .03), e + V(rx1, -.42, sg * .03), e + V(rx1, -.32, sg * .03), e + V(rx0, -.32, sg * .03), FLAT, C(1, .9, .6, 1), n=V(0, 0, sg))   # 檐口灯线
        st.solid(((rx0 + rx1) / 2, ya.min() - .2, Z), (rx1 - rx0, .5, 15.2))
    st.solid(((rx0 + rx1) / 2, _arc_y(0) - .1, Z), (rx1 - rx0, .6, 8.0))
    for z in (-3.0, 0.0, 3.0): dt.flat(V(x0 + 1, _arc_y(z) - .2, Z + z - .12), V(x1 - 1, _arc_y(z) - .2, Z + z - .12), V(x1 - 1, _arc_y(z) - .2, Z + z + .12), V(x0 + 1, _arc_y(z) - .2, Z + z + .12), -UP, FLAT, C(1, .96, .88, 1))
    # 屋顶招牌：霓虹点阵字「コースター」
    sx, sw, sh = -53.0, 17.0, 3.3; zb = Z + 7.0; yb = _arc_y(7.0) + .05
    st.bevel((sx, yb, zb), (sw, sh, .35), 0, FLAT, C(.13, .15, .26), b=.05)
    for sg in (-1, 1): st.box((sx + sg * (sw / 2 - .3), yb - 1.2, zb), (.25, 1.3, .25), 0, FLAT, C(.3, .3, .34))
    st.face(V(sx - sw / 2 + .15, yb + .15, zb + .21), V(1, 0, 0), sw - .3, .12, V(0, 0, 1), FLAT, C(1, .35, .55, .9)); st.face(V(sx - sw / 2 + .15, yb + sh - .27, zb + .21), V(1, 0, 0), sw - .3, .12, V(0, 0, 1), FLAT, C(.3, .95, 1, .9))
    th = 2.0; tw = _text_rects("疾風コースター", 30)[1] / _text_rects("疾風コースター", 30)[2] * th          # 正面粉字、背面（朝轨道）青字
    _text(st, V(sx - tw / 2, yb + (sh - th) / 2 + .02, zb + .17), V(1, 0, 0), V(0, 0, 1), "疾風コースター", th, C(1, .58, .80, .95))
    _text(st, V(sx + tw / 2, yb + (sh - th) / 2 + .02, zb - .17), V(-1, 0, 0), V(0, 0, -1), "疾風コースター", th, C(.40, .95, 1, .95))
    # 站内：上车闸门（每节车厢一道）、操作亭、栏杆
    for k in range(5):
        x = STA[0] + 6 + k * 3.25; dt.bevel((x - .55, PLAT_Y, Z + 1.75), (.18, 1.0, .5), 0, FLAT, C(.82, .83, .86), b=.02); dt.bevel((x + .55, PLAT_Y, Z + 1.75), (.18, 1.0, .5), 0, FLAT, C(.82, .83, .86), b=.02)
        dt.box((x, PLAT_Y + .72, Z + 1.75), (.92, .06, .06), 0, FLAT, YEL); dt.box((x - .55, PLAT_Y + 1.0, Z + 1.75), (.14, .04, .14), 0, FLAT, C(.3, 1, .5, .9))
    bx, bz = STA[1] + 1.2, Z + 3.9; dt.bevel((bx, PLAT_Y, bz), (2.6, .9, 2.4), 0, FLAT, C(.90, .90, .92), b=.04)
    dt.box((bx, PLAT_Y + .9, bz), (2.5, 1.2, 2.3), 0, FLAT, gl, C(.45, .62, .74)); dt.bevel((bx, PLAT_Y + 2.1, bz), (2.8, .25, 2.6), 0, FLAT, CYAN, b=.04); dt.box((bx - .3, PLAT_Y + .92, bz - .2), (1.2, .1, .5), 0, FLAT, C(.3, .9, 1, .8))
    st.solid((bx, PLAT_Y, bz), (2.6, 2.35, 2.4))
    for zr_, gap in ((Z + 5.5, (-56.6, -49.4)), (Z - 5.5, (-46.1, -41.9))):
        for xa, xb in ((x0 + .3, gap[0]), (gap[1], x1 - .3)):
            dt.tube([V(xa, PLAT_Y + 1.1, zr_), V(xb, PLAT_Y + 1.1, zr_)], .05, C(.92, .93, .95), 6)
            dt.face(V(xa, PLAT_Y + .1, zr_ + .02), V(1, 0, 0), xb - xa, .9, V(0, 0, 1), FLAT, C(.55, .72, .80))
            dt.face(V(xb, PLAT_Y + .1, zr_ - .02), V(-1, 0, 0), xb - xa, .9, V(0, 0, -1), FLAT, C(.55, .72, .80))
            for x in np.arange(xa, xb + .01, 2.0): dt.box((x, PLAT_Y, zr_), (.08, 1.1, .08), 0, FLAT, C(.8, .8, .84))
    # 前广场：铺地、排队栏杆、自动售货机、长椅、路灯
    pz0, pz1 = Z + 7.4, Z + 17.0; px0, px1 = x0 - 2, x1 + 2
    pave = [(px0, pz0, px1, pz1, (PAVE_S, C(.80, .76, .72))), (px0 + 2, pz0 + 1.6, px1 - 2, pz1 - 1.2, (PAVE_S, C(.70, .62, .60)))]      # 两圈铺地：交给 bake_up 拼进岛面（原来叠在岛面上 6 / 8 厘米，SCN-11）
    for k, z in enumerate((pz0 + 1.6, pz0 + 3.2, pz0 + 4.8, pz0 + 6.4)):
        xa, xb = (-66.0, -50.5) if k % 2 == 0 else (-64.0, -48.0)
        dt.tube([V(xa, 1.0, z), V(xb, 1.0, z)], .05, C(.95, .78, .16) if k % 2 else C(.93, .30, .40), 6)
        for x in np.arange(xa, xb + .01, 3.1): dt.prism(V(x, 0, z), 6, .06, .06, 1.0, FLAT, C(.75, .76, .8))
    for k, (nm, x) in enumerate((("vend_blue", -72.5), ("vend_red", -71.4), ("vend_white", -70.3))):
        dt.bevel((x, 0, pz0 + 1.0), (1.0, 1.85, .8), 0, FLAT, C(.9, .9, .92), b=.04); atlas.put(dt, nm, V(x - .46, .05, pz0 + 1.43), V(1, 0, 0), V(0, 0, 1), w=.92, h=1.75, e=.25)
    for x in (-40.0, -36.5): dt.bevel((x, 0, pz0 + 1.2), (2.0, .45, .55), 0, FLAT, WOODC, b=.03); dt.box((x, .45, pz0 + .98), (2.0, .5, .08), 0, FLAT, WOODC)
    lamps = []
    for x, z in ((-74.0, pz1 - .8), (-32.0, pz1 - .8), (-60.0, pz1 - .8), (-46.0, pz1 - .8)):
        dt.prism(V(x, 0, z), 8, .12, .08, 4.6, FLAT, C(.25, .27, .32)); dt.bevel((x, 4.5, z), (.7, .16, .7), 0, FLAT, C(.25, .27, .32), b=.03); dt.box((x, 4.42, z), (.5, .08, .5), 0, FLAT, C(1, .9, .7, 1)); lamps.append((x, 4.4, z))
    bulbs = [C(1, .45, .6, 1), C(1, .85, .35, 1), C(.4, .95, 1, 1), C(.75, 1, .5, 1)]               # 彩灯串：檐口 → 路灯
    for k, (x, z) in enumerate(((-74.0, pz1 - .8), (-60.0, pz1 - .8), (-46.0, pz1 - .8), (-32.0, pz1 - .8))):
        xa = float(np.clip(x + (6 if x < -53 else -6), x0, x1)); a = V(xa, _arc_y(7.6) - .3, Z + 7.6); b = V(x, 4.3, z); m = 14
        q = [a + (b - a) * t - Y * .7 * 4 * t * (1 - t) for t in np.linspace(0, 1, m + 1)]; dt.tube(q, .018, C(.15, .15, .18), 4)
        for j, p in enumerate(q[1:-1]): dt.box(p - Y * .14, (.11, .13, .11), 0, FLAT, bulbs[(j + k) % 4])
    for k, x in enumerate((-69.0, -37.0)):                                                     # 海报立牌（两面）
        dt.bevel((x, 0, pz1 - 2.2), (1.3, .18, .5), 0, FLAT, C(.3, .3, .34), b=.02); dt.box((x, .12, pz1 - 2.2), (1.2, 1.9, .08), 0, FLAT, C(.95, .95, .96))
        atlas.put(dt, "poster_%d" % (2 * k + 1), V(x + .55, .32, pz1 - 2.27), V(-1, 0, 0), V(0, 0, -1), w=1.1, e=.2)
        _board(dt, x, pz1 - 2.15, *((C(.93, .30, .50), "疾風コースター", ("全長 800m", "高さ 45m", "最高速度 100km/h")) if k == 0 else
                                    (C(.10, .62, .78), "ご乗車の注意", ("身長120cm以上", "手荷物はロッカーへ", "安全バーを確認"))))
    for x in (-65.0, -53.0, -41.0): lamps.append((x, 6.0, Z + 3.4))
    atlas.put(dt, "notice_0", V(-67.6, .9, pz0 + 1.65), V(1, 0, 0), V(0, 0, 1), h=1.0, e=.15); dt.box((-67.1, 0, pz0 + 1.55), (.08, .9, .08), 0, FLAT, C(.4, .4, .45))
    # 排队入口：竖灯箱（入口 / 疾風）+ 身高尺立牌（120 cm 以上）
    ex, ez = -40.5, pz1 - 2.6; navy = C(.14, .16, .30)
    st.bevel((ex, 0, ez), (1.1, .3, .9), 0, FLAT, C(.62, .63, .66), b=.04); st.bevel((ex, .3, ez), (.9, 4.6, .6), 0, FLAT, navy, b=.06); st.solid((ex, 0, ez), (1.1, 4.9, .9))
    for sg, col in ((1, C(1, .42, .62, .9)), (-1, C(.35, .92, 1, .9))): st.box((ex + sg * .47, .5, ez), (.06, 4.2, .62), 0, FLAT, col)   # 两侧灯条
    st.bevel((ex, 4.9, ez), (1.3, .35, .8), 0, FLAT, YEL, b=.05)
    for nz, sg in ((V(0, 0, 1), 1), (V(0, 0, -1), -1)):
        zf = ez + sg * .305
        for k, ch in enumerate("入口"): w_ = _text_rects(ch, 28)[1] / _text_rects(ch, 28)[2] * .62; _text(dt, V(ex - sg * w_ / 2, 3.55 - k * .78, zf), V(sg, 0, 0), nz, ch, .62, C(1, .97, .88, .95), 28, dz=.02)
        for k, ch in enumerate("疾風"): w_ = _text_rects(ch, 24)[1] / _text_rects(ch, 24)[2] * .5; _text(dt, V(ex - sg * w_ / 2, 1.85 - k * .64, zf), V(sg, 0, 0), nz, ch, .5, C(1, .62, .82, .95), 24, dz=.02)
    hx_, hz_ = -43.0, pz1 - 2.9                                                                 # 身高尺：白底板 + 红黄刻度 + 120 cm 横杠
    dt.bevel((hx_, 0, hz_), (.8, .1, .4), 0, FLAT, C(.3, .3, .34), b=.02); dt.box((hx_, .1, hz_), (.62, 1.9, .06), 0, FLAT, C(.96, .96, .97))
    for k in range(9): dt.box((hx_ - .22, .1 + k * .2, hz_ + .04), (.1, .1, .02), 0, FLAT, RED if k % 2 else YEL)
    dt.box((hx_, 1.17, hz_ + .045), (.62, .06, .03), 0, FLAT, RED); _text(dt, V(hx_ - .08, 1.27, hz_ + .03), V(1, 0, 0), V(0, 0, 1), "120cm", .12, C(.85, .15, .2), 20, dz=.02)
    _text(dt, V(hx_ - .26, 1.68, hz_ + .03), V(1, 0, 0), V(0, 0, 1), "身長制限", .14, C(.15, .18, .35), 20, dz=.02)
    lamps.append((ex, 4.6, ez + .8))
    return lamps, pave


# ======================================================================== 场内绿化：几丛树 + 灌木（避开轨道、支架、站房，和岛上那条游乐园环路）
SIZE = (220.0, 120.0)
# 岛上游乐园椭圆环路（bake_up.py 的 PARK_RING）按 PLACE 摆放后落在本件里的位置（本件局部坐标）：树别种在路上
_RING = (1564.0 - 1640.0, -448.0 + 520.0, 150.0, 125.0, 4.5)


def _greenery(R, sup, off, seed=0):
    import plants
    rng = np.random.default_rng(seed + 17); X = R["X"] + off; gs, gd = G(), G(); W, D = SIZE
    obs = []                                                                                  # 支架杆件采样点（局部坐标）
    for i, kind, segs, tg, A, Lh, Th in sup:
        for a, b, r in segs:
            a, b = np.asarray(a, float) + off, np.asarray(b, float) + off; m = max(2, int(np.linalg.norm(b - a))); obs += list(a + (b - a) * np.linspace(0, 1, m)[:, None])
    obs = np.array(obs); sx0, sx1 = STA[0] - 9 + off[0], STA[1] + 9 + off[0]; sz0, sz1 = Z_FRONT - 10 + off[2], Z_FRONT + 19 + off[2]
    cx, cz, ax, az, hw = _RING; trees = []

    def ok(x, z, r, h):
        if abs(x) > W / 2 - r - 1 or abs(z) > D / 2 - r - 1 or (sx0 < x < sx1 and sz0 < z < sz1): return False
        if abs(np.hypot((x - cx) / ax, (z - cz) / az) - 1) * min(ax, az) < hw + r + 1.5: return False
        t = X[X[:, 1] < h + 3.5]; o = obs[obs[:, 1] < h + 1]
        if len(t) and np.min(np.hypot(t[:, 0] - x, t[:, 2] - z)) < r + 2.6: return False
        if len(o) and np.min(np.hypot(o[:, 0] - x, o[:, 2] - z)) < r + 1.2: return False
        return all(np.hypot(x - q[0], z - q[1]) > (r + q[2]) * .85 for q in trees)
    kinds = ["green_a", "green_b", "green_a", "sakura_a", "maple_red", "green_b"]; NT = (13, 4)        # 轮廓件里 13 棵（远处也看得见），细节件里再补 4 棵
    for _ in range(400):
        if len(trees) >= NT[0] + NT[1]: break
        x, z = rng.uniform(-W / 2, W / 2), rng.uniform(-D / 2, D / 2); n = int(rng.integers(2, 5))
        for _ in range(n * 3):
            if n <= 0 or len(trees) >= NT[0] + NT[1]: break
            k = kinds[int(rng.integers(len(kinds)))]; sc = float(rng.uniform(.9, 1.2)); cat = plants.CATALOG[k]; r, h = cat["r"] * sc, cat["h"] * sc
            q, w = x + rng.normal(0, 5), z + rng.normal(0, 5)
            if ok(q, w, r, h): (gs if len(trees) < NT[0] else gd).add(cat["lods"][1], (q, 0, w), float(rng.uniform(0, 6.28)), sc); trees.append((q, w, r)); n -= 1
    for q, w, r in trees:                                                                     # 树下两三丛灌木 / 杜鹃
        for _ in range(2):
            k = ("bush_a", "azalea", "bush_b")[int(rng.integers(3))]; cat = plants.CATALOG[k]; a = rng.uniform(0, 6.28); d = r * rng.uniform(.6, 1.1); x, z = q + np.cos(a) * d, w + np.sin(a) * d
            t = X[X[:, 1] < 4]
            if not len(t) or np.min(np.hypot(t[:, 0] - x, t[:, 2] - z)) > 3: gd.add(cat["lods"][1], (x, 0, z), float(a), float(rng.uniform(.9, 1.3)))
    return gs, gd, trees


# ======================================================================== 交付接口
def build(seed=0):
    R = route(); st, dt = G(), G(); st_box = (STA[0] - 6, STA[1] + 6, Z_FRONT - 9, Z_FRONT + 9, 10.0)
    track(R, st, dt); sup = supports(R, st_box)
    for sd in sup: _draw_support(st, sd, R)
    lamps, pave = station(st, dt, seed)
    P = st.arrays()[0]; lo, hi = P.min(0), P.max(0); lo[2] = min(lo[2], Z_FRONT - 8); hi[2] = max(hi[2], Z_FRONT + 17.0)
    off = V(-(lo[0] + hi[0]) / 2, 0, -(lo[2] + hi[2]) / 2); S, D = G(), G(); S.add(st, pos=off); D.add(dt, pos=off)
    gs, gd, _ = _greenery(R, sup, off, seed); S.add(gs); D.add(gd)
    for g_ in (S, D): P = g_.arrays()[0]; assert np.all(np.abs(P[:, [0, 2]]) <= np.array(SIZE) / 2 + .01), (P.min(0), P.max(0))     # 全在占地里
    X = R["X"] + off; path = [tuple(map(float, q)) for q in X]
    # up / v 用 tuple：bake_up.py 存 anim 头时会丢掉 list 类型的值
    anim = [{"type": "train", "g": car(seed), "path": path, "speed": 14.0, "cars": 5, "gap": 3.25,
             "up": tuple(tuple(map(float, u)) for u in R["U"]), "v": tuple(float(v) for v in R["v"])}]
    return {"size": SIZE, "static": S, "detail": D, "anim": anim, "inlay": [(a + off[0], b + off[2], c + off[0], d + off[2], t) for a, b, c, d, t in pave],
            "lamps": [tuple(map(float, np.asarray(l) + off)) for l in lamps], "_route": R, "_off": off, "_sup": sup}


def place_train(R, off, cg, s0, n=5, gap=3.25):
    """样板间用：把 n 节车厢按轨道框架摆到弧长 s0 处（向后排）"""
    X, T, U = R["X"], R["T"], R["U"]; m = len(X); ds = R["len"] / m; g = G(); P, Nn, Uv, L, Cc, I = cg.arrays()
    for k in range(n):
        s = (s0 - k * gap) % R["len"]; f = s / ds; i = int(f) % m; j = (i + 1) % m; a = f - int(f); p = X[i] * (1 - a) + X[j] * a + off
        t = T[i] * (1 - a) + T[j] * a; t /= np.linalg.norm(t); u = U[i] * (1 - a) + U[j] * a; u -= t * (u @ t); u /= np.linalg.norm(u); x = np.cross(u, t); M = np.stack([x, u, t], 1)
        g.P.append(P @ M.T + p); g.Nn.append(Nn @ M.T); g.U.append(Uv); g.L.append(L); g.C.append(Cc); g.I.append(I + g.n); g.n += len(P)
    return g
