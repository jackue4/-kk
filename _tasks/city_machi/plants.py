"""MC-01 · 植物：CATALOG = {名: {"lods": [G, …], "r": 冠半径, "h": 高}}。叶 = 叶簇卡片（层号 200 + 边长，走 mc_leaf），干 / 盆 = 实体（走 mc_surf）。
   做法：先长枝（主干 → 主枝 → 每个花团一根细枝），再在枝头挂花团；花团位置、颜色四档共用，远档只是卡少一点大一点，所以切换看不出跳。
   颜色是固有色（屏幕色），影子和图集明暗由着色器再乘。固定种子，可重复调用。"""
import numpy as np
from kit import *
import kit

TAU = 2 * np.pi
hexc = lambda h: C(*(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)))
nz = lambda v: np.asarray(v, float) / max(np.linalg.norm(v), 1e-9)
BARK = C(.52, .38, .31); BARKD = C(.34, .25, .24)
# 三段色：里 / 底 → 中 → 顶
SAKURA = [C(.68, .54, .66), C(.91, .825, .925), C(1.0, .965, 1.0)]
CAMPHOR = [C(.13, .26, .16), C(.26, .43, .22), C(.45, .61, .30)]
ZELKOVA = [C(.22, .36, .17), C(.43, .58, .25), C(.64, .77, .38)]
MAPLE = [C(.42, .11, .14), C(.66, .21, .19), C(.84, .38, .29)]
PINE = [C(.07, .19, .14), C(.16, .36, .20), C(.36, .56, .27)]
CYPR = [C(.11, .23, .16), C(.21, .37, .21), C(.40, .55, .29)]
BUSHA = [C(.24, .40, .13), C(.46, .63, .21), C(.68, .82, .36)]
BUSHB = [C(.10, .25, .13), C(.24, .46, .20), C(.44, .66, .28)]
IVY = [C(.10, .23, .13), C(.24, .44, .20), C(.48, .68, .30)]
GRASSC = [C(.22, .38, .14), C(.45, .65, .22), C(.70, .84, .36)]


def ramp(pal, t):
    t = float(np.clip(t, 0, 1)); a, b, c = (np.asarray(x, float) for x in pal); return a + (b - a) * (t / .5) if t < .5 else b + (c - b) * ((t - .5) / .5)


# ---------------------------------------------------------------- 枝干
def limb(g, P, R, k, c0, c1=None, jit=0.0, seed=0, layer=FLAT):
    """一根弯枝：P 折线，R 各点半径，k 边。c0 根部色 → c1 梢部色；朝下的面暗一点。层 = WOOD 时有木纹"""
    P = np.asarray(P, float); n = len(P); R = np.broadcast_to(R, (n,)); c1 = c0 if c1 is None else c1; T = np.gradient(P, axis=0); T /= np.linalg.norm(T, axis=1)[:, None]; r = np.random.default_rng(seed); a = np.arange(k + 1) * TAU / k; X = np.cross(T[0], V(1, 0, 0) if abs(T[0][0]) < .8 else V(0, 0, 1)); Q, N, Cc, U = [], [], [], []; ln = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]); j = 1 + r.uniform(-jit, jit, k); j = np.append(j, j[0]); sh = 1 + r.uniform(-.10, .10, k) * (jit > 0); sh = np.append(sh, sh[0])
    for i in range(n):
        X = X - T[i] * (X @ T[i]); X /= np.linalg.norm(X); Y = np.cross(T[i], X); d = np.cos(a)[:, None] * X + np.sin(a)[:, None] * Y; Q.append(P[i] + d * (R[i] * (j if i < n - 1 else 1))[..., None] if jit else P[i] + d * R[i]); N.append(d); f = i / (n - 1); c = np.tile(np.asarray(c0) * (1 - f) + np.asarray(c1) * f, (k + 1, 1)); c[:, :3] *= ((.84 + .16 * d[:, 1]) * sh)[:, None]; Cc.append(c); U.append(np.stack([np.arange(k + 1) / k * max(1, round(TAU * R[0] / span(layer) * 1.0)) if layer >= 0 else a * 0, -np.full(k + 1, ln[i] / span(layer))], 1))
    i, q = (v.ravel() for v in np.meshgrid(np.arange(n - 1), np.arange(k), indexing="ij")); f = lambda A: (lambda A: [A[i, q], A[i + 1, q], A[i + 1, q + 1], A[i, q + 1]])(np.array(A)); g.raw(f(Q), f(N), f(Cc), layer, f(U))


def curve(a, b, sag=0.0, n=3, side=0.0, d0=None):
    """从 a 到 b 的弯线：sag 往上拱（负 = 往下垂），d0 = 出发方向（分叉处顺着母枝走）"""
    a, b = np.asarray(a, float), np.asarray(b, float); t = np.linspace(0, 1, n + 1)[:, None]; L = np.linalg.norm(b - a); h = np.cross(b - a, UP); h = h / max(np.linalg.norm(h), 1e-6); m = (a + b) / 2 + UP * sag * L + h * side * L if d0 is None else a + nz(d0) * L * .5 + h * side * L; return a * (1 - t) ** 2 + 2 * m * t * (1 - t) + b * t * t


# ---------------------------------------------------------------- 叶
def puffball(g, c, r, k, size, cells, pal, rng, tone, cc, cr, y0=-.75, inner=.5, up=.25, lean=.45):
    """一团花 / 叶：k 张卡铺在椭球壳上。tone(点, 团内法线 y) → 0~1 的色阶；cc / cr = 整个树冠的中心和半径，法线往树冠外偏 lean 成"""
    c = np.asarray(c, float); r = np.asarray(r, float) * np.ones(3)
    for i in range(k):
        y = 1 - (1 - y0) * (i + .5) / k; a = i * 2.39996 + rng.uniform(-.3, .3); h = np.sqrt(max(0, 1 - y * y)); d = V(h * np.cos(a), y, h * np.sin(a)); q = rng.uniform(inner, 1.0) ** .5; spk = i % 4 == 3 and y > -.4; q = rng.uniform(1.0, 1.16) if spk else q; p = c + d * r * q; n = nz(d / r) * (1 - lean) + nz((p - cc) / cr) * lean + UP * up; t = tone(p, d[1] * q) + rng.uniform(-.07, .07)
        g.card(p, size * (rng.uniform(.72, .95) if spk else rng.uniform(.86, 1.18)), cells[-1] if spk else cells[rng.integers(len(cells))], n, dim(ramp(pal, t - .06), 1), dim(ramp(pal, t + .06), 1))


def solid_leaf(g, p, d, ln, w, bend, c0, c1, seg=3, fold=.22, prof=None, up=UP):
    """实体弯叶（两半带折，双面）：p 叶根，d 出发方向，bend = 往下弯多少（弧度），走叶材质的纯色固定面"""
    d = nz(d); s = np.cross(d, up); s = nz(s) if np.linalg.norm(s) > 1e-3 else V(1, 0, 0); ax = s; prof = [.40, .92, 1.0, .03] if prof is None else prof; P = [np.asarray(p, float)]; D = [d]
    for i in range(seg): a = -bend / seg * (1 if i else .5); d = d * np.cos(a) + np.cross(ax, d) * np.sin(a); P.append(P[-1] + d * ln / seg); D.append(d)
    w_ = np.interp(np.linspace(0, 1, seg + 1), np.linspace(0, 1, len(prof)), prof) * w / 2; uv = np.array([[-1., -1.]])
    for i in range(seg):
        n0, n1 = np.cross(s, D[i]), np.cross(s, D[i + 1]); n0 = n0 * np.sign(n0 @ UP + 1e-6); n1 = n1 * np.sign(n1 @ UP + 1e-6); k0, k1 = (np.asarray(c0) * (1 - f) + np.asarray(c1) * f for f in (i / seg, (i + 1) / seg))
        for sg in (1, -1):
            e0, e1 = P[i] + s * sg * w_[i] + n0 * w_[i] * fold, P[i + 1] + s * sg * w_[i + 1] + n1 * w_[i + 1] * fold; m0, m1 = nz(n0 - s * sg * .35), nz(n1 - s * sg * .35); kk = 1.08 if sg > 0 else .90
            g.raw([P[i][None], P[i + 1][None], e1[None], e0[None]], [m0[None], m1[None], m1[None], m0[None]], [dim(k0, kk * .94)[None], dim(k1, kk * .94)[None], dim(k1, kk * 1.06)[None], dim(k0, kk * 1.06)[None]], 200.0, [uv] * 4)


def leaf_quad(g, p, u, v, n, w, h, cell, lo, hi):
    """固定的叶簇面（不朝镜头转）：p 中心，u 右、v 上"""
    e = .006; x0, x1 = cell % 4 * .25 + e, cell % 4 * .25 + .25 - e; y0, y1 = cell // 4 * .5 + e * 2, cell // 4 * .5 + .5 - e * 2; p, u, v, n = (np.asarray(q, float) for q in (p, u, v, n)); a, b = u * w / 2, v * h / 2
    g.raw([(p - a - b)[None], (p + a - b)[None], (p + a + b)[None], (p - a + b)[None]], [nz(n)[None]] * 4, [np.asarray(q, float)[None] for q in (lo, lo, hi, hi)], 200.0, [np.array([q]) for q in ((x0, y1), (x1, y1), (x1, y0), (x0, y0))])


def stand(g, p, size, cell, lo, hi, n=UP):
    """站直不转的草卡：p = 根"""
    lo, hi = np.array(lo, float), np.array(hi, float); lo[3] = hi[3] = 0; g.card(np.asarray(p, float) + UP * size * .49, size, cell, n, lo, hi)


# ---------------------------------------------------------------- 樱花树
def sakura_plan(seed, rings, trunk, lean, fork, limbs, sq=.62, base=4.2, reach=1.0):
    """骨架：rings = [(个数, 高, 离轴, 团半径, 起始角)]；返回 主干折线、主枝、花团 [(中心, 半径)]、挂枝"""
    r = np.random.default_rng(seed); ax = V(lean[0], 0, lean[1]); cl = []
    for n, y, d, rr, a0 in rings:
        for i in range(n): a = a0 + i * TAU / n + r.uniform(-.22, .22); q = rr * r.uniform(.90, 1.12); c = ax * (y / 6) + V(np.cos(a) * d * r.uniform(.90, 1.10), y + r.uniform(-.28, .28) * reach, np.sin(a) * d * r.uniform(.90, 1.10)); c[1] = max(c[1], base + q * sq + .42 * reach); cl.append((c, V(q * 1.06, q * sq, q * 1.06), a))
    f = V(lean[0] * .45, fork, lean[1] * .45); tr = np.array([V(0, -.35, 0), V(0, .10, 0), V(.05 * reach, .55 * reach, .02), f * [.55, .42, .55] + V(.10, 0, -.07) * reach, f * [.9, .74, .9] + V(-.06, 0, .05) * reach, f, f + V(.02, .34, 0) * reach]); L = []
    C0 = np.array([c for c, _, _ in cl]); cen = C0.mean(0)
    for i in range(limbs):
        a = i * TAU / limbs + r.uniform(-.25, .25) + rings[0][4]; hi = i % 2; tip = ax * .9 + V(np.cos(a) * (1.9 if hi else 2.7), (3.5 if hi else 2.1), np.sin(a) * (1.9 if hi else 2.7)) * reach + UP * fork; L.append(curve(f - UP * (.10 + .10 * (i % 3)) * reach, tip, 0, 4, r.uniform(-.10, .10), V(np.cos(a) * .75, .85, np.sin(a) * .75)))
    L.append(curve(f, ax * 1.15 + V(r.uniform(-.4, .4), rings[-1][1] - .5 * reach, r.uniform(-.4, .4)), 0, 4, .10, V(.2, 1, -.15))); H = []
    for c, q, a in cl:
        best = min(((np.linalg.norm(p - c) + max(0, p[1] - c[1]) * 1.5 + (.8 if j == 0 else 0), i, j) for i, l in enumerate(L) for j, p in enumerate(l[:-1])), key=lambda t: t[0]); H.append((best[1], best[2]))
    return dict(trunk=tr, limbs=L, cl=cl, hang=H, cen=cen, base=base, rr=V(*(np.abs(C0 - cen).max(0) + np.array([1, .8, 1]) * reach)), k=reach, seed=seed, r0=trunk)


def tree_build(pl, lod, ncard, size, pal=SAKURA, cells=(2, 3, 3), bark=BARK, barkd=BARKD, far=1.0):
    g = G(); r = np.random.default_rng(pl["seed"] * 7 + 1); cen, rr, r0 = pl["cen"], pl["rr"], pl["r0"]; ys = [c[1] for c, _, _ in pl["cl"]]; k_ = pl['k']; y0, y1 = min(ys) - .7 * k_, max(ys) + .9 * k_; tr = pl["trunk"]; rad = np.array([1.85, 1.28, 1.0, .86, .80, .84, .22]) * r0
    tw = C(.25, .17, .19)
    if lod == 0: limb(g, tr, rad, 7, barkd, bark, .10, 3, WOOD)
    elif lod == 1: limb(g, tr[[0, 2, 4, 5]], rad[[0, 2, 4, 5]], 5, barkd, bark, 0, 3, WOOD)
    elif lod == 2: limb(g, tr[[0, 5]], [r0 * 1.15, r0 * .8], 4, dim(bark, .8), bark)
    else: limb(g, [tr[0], cen - UP * rr[1] * .35], [r0 * 1.3, r0 * .6], 3, dim(bark, .8), bark)
    for i, l in enumerate(pl["limbs"]):
        rd = np.linspace(.62, .07, len(l)) * r0
        if lod == 0: limb(g, l, rd, 4, bark, tw)
        elif lod == 1: limb(g, l[[0, 2, 4]], rd[[0, 2, 4]], 3, bark, tw)
        elif lod == 2 and i < 3: limb(g, l[[0, 3]], [rd[0], rd[3]], 3, bark, tw)
    if lod < 2:
        for (c, q, a), (i, j) in zip(pl["cl"], pl["hang"]):
            l = pl["limbs"][i]; e = c + V(np.cos(a) * q[0] * .35, q[1] * .05, np.sin(a) * q[2] * .35); s = l[j]; P = curve(s, e, 0, 2, r.uniform(-.06, .06), (l[j + 1] - l[j]) / np.linalg.norm(l[j + 1] - l[j]) + nz(e - s) * .9); w = r0 * (.30 - .03 * j)
            if lod == 0: limb(g, P, [w, w * .62, .012], 3, bark, tw)
    def tone(p, dy):      # 上亮下暗、外亮里暗、团顶亮团底暗
        h = np.clip((p[1] - y0) / (y1 - y0), 0, 1); o = np.clip(np.linalg.norm((p - cen) / rr), 0, 1.1); return .06 + .40 * h + .22 * o + .30 * dy
    K = len(pl["cl"]); w = np.array([q[0] ** 2 for _, q, _ in pl["cl"]]); w = w / w.sum() * ncard
    if lod < 2:
        cnt = np.maximum(3, np.floor(w + .5).astype(int))
        for (c, q, a), n in zip(pl["cl"], cnt): puffball(g, c, q * [1, 1, 1], n, size, cells, pal, r, tone, cen, rr, -.80, .45)
    elif lod == 3:           # 最远档：按近档冠形摆——下面一圈、腰上两张、顶上一张
        top = max(ys) + .95 * k_; b0 = pl["base"]; H = top - b0; R = max(rr[0], rr[2]) + .55
        for n, z, f, h, a0 in ((ncard - 3, max(H * .72, R * .80), .94, 0, .4), (2, max(H * .86, R * .84), .60, H * .52, 1.2), (1, H * .66, 0, H, 0)):
            for i in range(n): a = a0 + i * TAU / n; d = max(0, R - z * .40) * f; y = b0 + (z * .40 if h == 0 else h - z * .40 if h == H else h); c = V(cen[0] + np.cos(a) * d, y, cen[2] + np.sin(a) * d); t = tone(c, .30); g.card(c, z, cells[0], nz(c - cen) * .35 + UP * .75, ramp(pal, t - .28), ramp(pal, t + .16))
    else:                    # 远档：把花团并成 m 组，每组一张大卡（位置、大小按组算），再垫几张压暗的在肚子里
        Q = np.array([c for c, _, _ in pl["cl"]]); qr = np.array([q[0] for _, q, _ in pl["cl"]]); m = ncard - (5 if ncard > 12 else 2)
        if m < K:
            I = [int(np.argmax(Q[:, 1]))]
            while len(I) < m: I.append(int(np.argmax(np.min([np.linalg.norm(Q - Q[j], axis=1) for j in I], 0))))
            Z = Q[I].copy()
            for _ in range(6): w_ = np.argmin(np.linalg.norm(Q[:, None] - Z[None], axis=2), 1); Z = np.array([Q[w_ == j].mean(0) if (w_ == j).any() else Z[j] for j in range(m)])
            E = [(Z[j], max([np.linalg.norm((x - Z[j]) * [1, .8, 1]) + y * .80 for x, y in zip(Q[w_ == j], qr[w_ == j])] or [1.2 * k_])) for j in range(m)]
        else: E = list(zip(Q, qr * 1.12)); E = E[:m]
        fitc = lambda c, z: V(c[0], np.clip(c[1], pl['base'] + z * .40, max(ys) + .95 * k_ - z * .40) if z * .8 < max(ys) + .95 * k_ - pl['base'] else (pl['base'] + max(ys) + .95 * k_) / 2, c[2])      # 远档的大卡不越过近档的冠底和冠顶
        for c, e in E: c = fitc(c, e * 2.35 * far); t = tone(c, .30); g.card(c, e * 2.35 * far, cells[0], nz((c - cen) / rr) * [.55, .30][lod - 2] + UP * [.5, .75][lod - 2], ramp(pal, t - .30), ramp(pal, t + .16))
        for i in range(ncard - len(E)): a = i * TAU / max(1, ncard - len(E)) + .5; c = cen + V(np.cos(a) * rr[0] * .48, -rr[1] * .38, np.sin(a) * rr[2] * .48); c = fitc(c, rr[0] * .8 * far); t = tone(c, -.35); g.card(c, rr[0] * .80 * far, cells[0], nz(c - cen) * .7, ramp(pal, t - .10), ramp(pal, t + .12))
    return g


S_A = sakura_plan(3, [(7, 5.15, 3.75, 1.18, .2), (5, 6.60, 2.75, 1.22, .7), (3, 7.85, 1.45, 1.18, .1), (1, 8.55, .15, 1.15, 0)], .30, (.35, -.10), 3.0, 4)
S_B = sakura_plan(8, [(6, 5.05, 3.45, 1.15, .5), (4, 6.45, 2.65, 1.20, .1), (3, 7.75, 1.90, 1.08, .9), (2, 8.95, .80, 1.05, .4)], .28, (-.25, .20), 2.9, 4, .66)
S_C = sakura_plan(21, [(8, 5.10, 3.80, 1.12, .0), (5, 6.20, 2.55, 1.28, .4), (2, 7.35, 1.05, 1.28, .9)], .31, (.75, .25), 2.7, 5, .58)
S_G = sakura_plan(33, [(9, 5.45, 4.20, 1.25, .1), (7, 6.95, 3.45, 1.30, .5), (5, 8.45, 2.45, 1.30, .2), (3, 9.65, 1.10, 1.25, .8)], .42, (.40, .15), 3.2, 5, .64, 4.3)


def sakura_set(pl, n0, n1, n2, n3, s0=1.30): return [tree_build(pl, 0, n0, s0), tree_build(pl, 1, n1, 2.05), tree_build(pl, 2, n2, 3.5), tree_build(pl, 3, n3, 4.9)]


# ---------------------------------------------------------------- 别的树
def tree_set(pl, n, sz, pal, cells, **k): return [tree_build(pl, 0, n[0], sz[0], pal, cells, **k), tree_build(pl, 1, n[1], sz[1], pal, cells, **k), tree_build(pl, 2, n[2], sz[2], pal, cells, **k)]


G_A = sakura_plan(41, [(7, 3.75, 2.75, 1.22, .3), (6, 5.05, 2.35, 1.20, .0), (4, 6.25, 1.60, 1.15, .5), (2, 7.25, .55, 1.10, .2)], .26, (.15, .05), 2.1, 4, .46, 2.6, .85)        # 樟：一层层平铺的深绿叶盘
G_B = sakura_plan(52, [(6, 3.85, 2.35, 1.25, .1), (5, 5.35, 2.15, 1.25, .6), (4, 6.75, 1.35, 1.20, .2), (1, 7.75, .10, 1.10, 0)], .22, (-.10, .10), 2.0, 4, .80, 2.5, .85)      # 榉：圆团、黄绿、往上长
M_R = sakura_plan(63, [(7, 2.45, 1.45, .72, .2), (5, 3.20, 1.05, .70, .6), (3, 3.90, .50, .62, .1)], .085, (.22, .12), .85, 5, .34, 1.7, .52)                                  # 小红枫：细杆、一层层平的叶片


def cypress(lod):
    """尖塔柏：里面一根深色锥芯挡光，外面一圈圈朝上的鳞叶"""
    g = G(); r = np.random.default_rng(5); g.prism((0, -.2, 0), 5, .09, .07, .75, FLAT, BARKD, BARK, False); H = 5.0; R = lambda y: .78 * (1 - max(0, y - .9) / (H - .85)) ** .72 * min(1, .62 + (y - .35) * .9)
    if lod < 2: g.prism((0, .75, 0), 6, [.34, .26][lod], .05, 3.3, FLAT, dim(CYPR[0], .8), CYPR[0], False)
    n, sz = [(105, .82), (34, 1.30), (9, 2.05)][lod]
    for i in range(n):
        f = (i + .5) / n; y = .50 + (H - 1.0) * f ** 1.12; a = i * 2.39996; d = V(np.cos(a), 0, np.sin(a)); rr = R(y) * [.62, .55, .25][lod]; t = .18 + .52 * f + r.uniform(-.14, .14); rr *= r.uniform(.86, 1.12); g.card(d * rr + UP * y, sz * (1.10 - .58 * f) * r.uniform(.9, 1.12), 4, d * .75 + UP * .85, ramp(CYPR, t - .12), ramp(CYPR, t + .14))
    g.card((0, H - .40, 0), sz * .46, 4, UP, ramp(CYPR, .7), ramp(CYPR, 1)); return g


def pine_niwaki(lod):
    """庭院造型松：S 形斜干 + 七八片修平的针叶盘"""
    g = G(); r = np.random.default_rng(9); T = np.array([(0, -.25, 0), (.02, .30, 0), (.30, .85, .06), (.34, 1.35, .02), (.02, 1.95, -.08), (-.12, 2.50, 0), (.06, 3.05, .04)], float); W = np.array([.20, .15, .125, .11, .085, .06, .03])
    if lod == 0: limb(g, T, W, 6, BARKD, C(.50, .34, .27), .08, 2, WOOD)
    else: limb(g, T[[0, 2, 4, 6]], W[[0, 2, 4, 6]], 4 if lod == 1 else 3, BARKD, BARK)
    P = [((1.15, 1.30, .25), .62, 2), ((-.95, 1.55, .35), .60, 3), ((.85, 2.05, -.55), .55, 3), ((-.85, 2.35, -.40), .52, 4), ((.62, 2.62, .42), .48, 4), ((-.35, 2.85, .35), .44, 5), ((.08, 3.25, 0), .55, 6), ((.10, 1.55, -1.0), .52, 3)]
    for i, (c, rr, j) in enumerate(P):
        c = V(*c)
        if lod < 2: limb(g, curve(T[j], c - UP * .08, 0, 2 if lod == 0 else 1, .12), np.linspace(.05, .02, 3 if lod == 0 else 2), 3, BARK, BARKD)
        n, sz = [(14, .58), (5, .92), (2, 1.02)][lod]
        for q in range(n): a = q * (2.4 if n > 2 else np.pi) + i; d = np.sqrt((q + .4) / n) if n > 2 else .55; p = c + V(np.cos(a) * d * rr, .16 * (1 - d * d) + (0 if n > 1 else .06), np.sin(a) * d * rr); t = .30 + .30 * (1 - d) + .08 * i / 2 + r.uniform(-.1, .1); g.card(p, sz * r.uniform(.9, 1.1), 4, V(np.cos(a) * d * .5, 1, np.sin(a) * d * .5), ramp(PINE, t - .28), ramp(PINE, t + .22))
    return g


# ---------------------------------------------------------------- 灌木、绿篱
def bush(seed, pal, lod, balls, size, cells=(0, 1, 1), n0=54, up=.3):
    g = G(); r = np.random.default_rng(seed); H = max(c[1] + q[1] for c, q in balls); w = np.array([q[0] * q[1] for _, q in balls]); n, k = [(n0, 1.0), (n0 // 3, 1.65), (5, 2.5)][lod]; w = np.maximum(1, np.round(w / w.sum() * n)).astype(int); cen = V(0, H * .35, 0); rr = V(.9, H * .7, .9)
    for (c, q), m in zip(balls, w): puffball(g, c, np.asarray(q) * (1 if lod < 2 else .6), m, size * k, cells, pal, r, lambda p, dy: .04 + .62 * np.clip(p[1] / H, 0, 1) + .26 * dy, cen, rr, -.35, .5, up, .4)
    return g


BA = [((0, .52, 0), (.62, .50, .58)), ((.55, .36, .22), (.46, .38, .44)), ((-.55, .40, .12), (.46, .40, .44)), ((.10, .85, -.12), (.36, .42, .36)), ((-.22, .34, .48), (.40, .32, .36))]
BB = [((0, .50, 0), (.62, .52, .62)), ((.42, .38, -.22), (.46, .40, .46)), ((-.40, .42, .18), (.46, .42, .46))]
AZ = [((0, .30, 0), (.52, .34, .50)), ((.48, .24, .12), (.36, .26, .36)), ((-.48, .25, -.06), (.38, .27, .38))]
AZALEA = [C(.62, .16, .40), C(.90, .34, .58), C(1.0, .62, .78)]


def azalea(lod):
    g = bush(71, BUSHB, lod, AZ, .52, (0, 1), 34); r = np.random.default_rng(72); n, sz = [(46, .34), (18, .58), (6, .85)][lod]
    for i in range(n):
        c, q = AZ[[0, 0, 1, 2][i % 4]]; y = 1 - 1.0 * (i + .5) / n; a = i * 2.4; h = np.sqrt(1 - y * y); d = V(h * np.cos(a), y, h * np.sin(a)); p = np.array(c) + d * np.array(q) * [1.14, 1.28, 1.35][lod]; t = .25 + .55 * y + r.uniform(-.12, .12); g.card(p, sz * r.uniform(.85, 1.15), 2 if i % 3 else 3, d + UP * .3, ramp(AZALEA, t - .1), ramp(AZALEA, t + .12))
    return g


def hedge(lod):
    """一米一段的修剪绿篱（沿 x，可以一段接一段）：暗芯 + 一层碎叶，棱角毛一点但整体是方的"""
    g = G(); r = np.random.default_rng(81); g.box((0, 0, 0), (1.0, .80, .26), 0, FLAT, dim(BUSHB[0], .8), dim(BUSHB[1], .8), sides=5 if lod else 15)
    if lod == 2:
        for x in (-.26, .26): [g.card((x, .40, sg * .20), .92, 0, V(0, .25, sg), ramp(BUSHB, .10), ramp(BUSHB, .62)) for sg in (1, -1)]; g.card((x, .62, 0), .80, 0, UP, ramp(BUSHB, .55), ramp(BUSHB, .95))
        return g
    nx, ny, sz = (5, 3, .50) if lod == 0 else (2, 2, .80); f = lambda t: (ramp(BUSHB, t - .12), ramp(BUSHB, t + .12))
    for sg in (1, -1):
        for i in range(nx):
            for j in range(ny): x = (i + .5) / nx - .5 + r.uniform(-.04, .04) + (.06 if j % 2 else -.06); y = (j + .5) / ny * .78 + r.uniform(-.03, .03); g.card((x, y, sg * .17), sz * r.uniform(.92, 1.1), 0, V(0, .25, sg), *f(.16 + .62 * y))
    for i in range(nx + 1):
        for z in (-.15, .15): g.card(((i + .5) / (nx + 1) - .5 + r.uniform(-.04, .04), .76 + r.uniform(-.02, .04), z), sz * .95, i % 2, V(0, 1, z * 3), *f(.82 + r.uniform(-.08, .08)))
    return g


# ---------------------------------------------------------------- 草、花、藤
def grass_tuft(lod=0):
    g = G(); r = np.random.default_rng(91)
    for i in range([6, 2][lod]): a = i * 2.4; stand(g, V(np.cos(a), 0, np.sin(a)) * (.20 if i else 0) * (1 - lod), [.52, .66][lod] * r.uniform(.75, 1.1), 5, ramp(GRASSC, .10), ramp(GRASSC, .62 + .06 * (i % 4)))
    return g


def flower_tuft(lod=0):
    g = G(); r = np.random.default_rng(92)
    for i in range([4, 1][lod]): a = i * 2.1; stand(g, V(np.cos(a), 0, np.sin(a)) * (.18 if i else 0), .58 * r.uniform(.85, 1.1), 6, ramp(GRASSC, .12), ramp(GRASSC, .70))
    for i in range([3, 1][lod]): a = i * 2.1 + 1; stand(g, V(np.cos(a), 0, np.sin(a)) * .16, .42, 5, ramp(GRASSC, .05), ramp(GRASSC, .55))
    return g


def ivy_cards(g, pts, seed, size, n=V(0, 0, 1)):
    """pts = [(x, y, 离墙, 明暗 0~1)]：固定贴墙的叶片面，叶梢朝下或斜着"""
    r = np.random.default_rng(seed)
    for x, y, z, t in pts: a = r.uniform(-.9, .9) + np.pi; tl = V(r.uniform(-.35, .35), r.uniform(-.1, .45), 1); tl = nz(tl); u = nz(np.cross(UP, tl)); v = np.cross(tl, u); s = size * r.uniform(.82, 1.18); leaf_quad(g, (x, y, z), u * np.cos(a) + v * np.sin(a), v * np.cos(a) - u * np.sin(a), tl + UP * .35, s, s, 7, ramp(IVY, t + .10), ramp(IVY, t - .06))


def ivy_patch(lod=0):
    """1.5 × 1.5 米一片，原点在墙脚中点、墙面 z = 0、朝 +z；上密下疏、边缘散"""
    r = np.random.default_rng(101); P = []
    if lod: P = [((i % 3 - 1) * .46 + r.uniform(-.05, .05), .30 + (i // 3) * .45, .06 + .03 * (i % 2), .40 + .12 * (i // 3)) for i in range(9)]
    else:
        for i in range(14): P.append((r.uniform(-.52, .52), .30 + r.uniform(0, 1) ** .8 * 1.0, .04, .10))
        for i in range(25): x = ((i * .618) % 1 - .5) * 1.25; y = .18 + 1.18 * ((i + .5) / 25) ** .75 - .12 * abs(x); P.append((x, y, .07 + .05 * r.uniform(0, 1), .35 + .35 * y / 1.4 + r.uniform(-.15, .2)))
    g = G(); ivy_cards(g, P, 102, .46 if lod == 0 else .74); return g


def ivy_hang(lod=0):
    """原点 = 墙头外沿（y = 0 是墙顶），往下垂 1.5 米、往 +z 凸；宽 1.4 米，长短不一的几股"""
    r = np.random.default_rng(111); P = []; n = 7 if lod == 0 else 4
    for i in range(n):
        x = ((i + .5) / n - .5) * 1.2; L = r.uniform(.75, 1.38) if i % 2 else r.uniform(.45, .95); m = int(np.ceil(L / (.30 if lod == 0 else .5)))
        for j in range(m): f = (j + .5) / m; P.append((x + r.uniform(-.06, .06), .06 - L * f, .10 + .05 * np.sin(f * 3) + r.uniform(0, .04), .75 - .45 * f + r.uniform(-.12, .12)))
        if lod == 0: P.append((x + .08, -.12, .06, .12))
    g = G(); ivy_cards(g, P, 112, .40 if lod == 0 else .66)
    for i in range(4 if lod == 0 else 2): g.card(((i - 1.5) * .34 if lod == 0 else (i - .5) * .6, .06, -.04), .46, 7, (0, 1, .4), ramp(IVY, .45), ramp(IVY, .95))      # 搭在墙头上的
    return g


def rape_patch(lod=0):
    """油菜花 2 × 2 米，高约 1 米：下面绿秆，上面一层黄花"""
    g = G(); r = np.random.default_rng(121); Y = [C(.60, .60, .14), C(.84, .83, .27), C(.95, .94, .46)]; a, b, sa, sb = [(14, 34, .95, .46), (5, 12, 1.15, .85), (2, 4, 1.5, 1.5)][lod]
    for i in range(a): stand(g, (((i * .618) % 1 - .5) * 1.7, 0, ((i + .5) / a - .5) * 1.7), sa * r.uniform(.85, 1.05), 5, ramp(GRASSC, 0), ramp(GRASSC, .55))
    for i in range(b): x, z = ((i * .618) % 1 - .5) * 1.8, ((i + .5) / b - .5) * 1.8; t = r.uniform(.3, .9); g.card((x, .80 + r.uniform(-.12, .14), z), sb * r.uniform(.85, 1.2), 3 if lod == 0 and i % 2 else 2, (x * .2, 1, z * .2), ramp(Y, t - .3), ramp(Y, t + .1))
    return g


def sakura_branch(lod=0):
    """越过路面的垂花枝：原点 = 墙头（y = 0），往 +z 伸 4.6 米；主枝上挂六七根往下垂的细条，梢头到 y ≈ −1.1"""
    g = G(); r = np.random.default_rng(131); tw = C(.25, .17, .19); M = np.array([(0, -.15, -.5), (.05, .40, .2), (-.05, .78, 1.2), (.12, .86, 2.3), (.02, .62, 3.4), (.10, .20, 4.4)], float); limb(g, M if lod == 0 else M[[0, 2, 3, 5]], np.linspace(.10, .012, 6 if lod == 0 else 4), 4 if lod == 0 else 3, BARK, tw); S = []
    for i, (j, dx, dz, dy) in enumerate([(1, .95, .55, -.45), (2, -1.0, .55, -.95), (2, .80, .85, -1.05), (3, -.80, .55, -1.35), (3, .75, .55, -1.50), (4, -.45, .55, -1.45)]):
        P = curve(M[j], M[j] + V(dx, dy, dz), .30, 3); S.append(P)
        if lod == 0: limb(g, P[[0, 1, 2]], [.022, .013, .004], 3, BARK, tw)
    S += [np.vstack([M[4:], M[5] + V(.05, -.75, .22)]), M[1:4], M[2:5]]; n, sz = [(54, .84), (24, 1.15)][lod]
    for i in range(n):
        m = len(S); P = S[i % m]; t = ((i // m + r.uniform(.2, .8)) / np.ceil(n / m)) ** (.8 if i % m < 7 else 1) * (len(P) - 1); k = min(int(t), len(P) - 2); p = P[k] + (P[k + 1] - P[k]) * (t - k) + r.normal(0, .07, 3); f = t / (len(P) - 1); f = f if i % m < 7 else 0; c = .78 - .42 * f + r.uniform(-.12, .12); g.card(p, sz * (1.10 - .34 * f) * r.uniform(.88, 1.12), 3 if i % 3 else 2, (p[0] * .4, .8 - 1.7 * f, .3), ramp(SAKURA, c - .05), ramp(SAKURA, c + .08))
    return g


# ---------------------------------------------------------------- 盆栽（盆 = 实体）
TERRA2 = C(.74, .35, .24); SOILC = C(.22, .15, .13)
def pot(g, p, k, r0, r1, h, c, rot=0.0, rim=.12, soil=SOILC):
    """一只盆：收口的盆身 + 外翻的盆沿 + 土面。k = 4 是方盆；r0 底、r1 口（方盆 = 半边长）"""
    p = np.asarray(p, float); q = np.sqrt(2) if k == 4 else 1; rot = rot + (np.pi / 4 if k == 4 else 0); r0, r1 = r0 * q, r1 * q; sm = k > 4; hr = h * rim * 1.4; R = r1 * 1.10; i = R * .84; a = np.arange(k + 1) * TAU / k + rot; e = np.stack([np.cos(a), 0 * a, np.sin(a)], 1)
    g.prism(p, k, r0, r1, h - hr, FLAT, dim(c, .66), dim(c, .96), False, sm, rot); g.prism(p + UP * (h - hr), k, R * .97, R, hr, FLAT, c, np.clip(dim(c, 1.06), 0, 1), False, sm, rot); t = p + UP * h; g.flat(t + e[:-1] * R, t + e[1:] * R, t + e[1:] * i, t + e[:-1] * i, UP, FLAT, np.clip(dim(c, 1.14), 0, 1)); s = t - UP * .012
    for j in range(0, k, 2): g.flat(s, s + e[j] * i * 1.02, s + e[j + 1] * i * 1.02, s + e[(j + 2) % k] * i * 1.02, UP, FLAT, soil)


def tuft(g, c, r, n, size, pal, rng, cells=(0,), y0=-.2): c = np.asarray(c, float); r = np.asarray(r, float) * np.ones(3); puffball(g, c, r, n, size, cells, pal, rng, lambda p, dy: .42 + .42 * dy, c, r, y0, .5, .3, 0)


def pot_big():
    g = G(); r = np.random.default_rng(201); pot(g, (0, 0, 0), 10, .175, .265, .40, C(.74, .70, .70), 0, .13); LO, HI = C(.16, .36, .15), C(.46, .68, .28)
    for i in range(14): a = i * 2.39996; f = i / 13; el = 1.38 - .85 * f; d = V(np.cos(a) * np.cos(el), np.sin(el), np.sin(a) * np.cos(el)); solid_leaf(g, V(np.cos(a) * .05, .39, np.sin(a) * .05), d, r.uniform(.66, .88), r.uniform(.15, .19), (.45 + .85 * f), dim(LO, r.uniform(.9, 1.15)), dim(HI, r.uniform(.88, 1.06)))
    return g


def pot_round():
    g = G(); r = np.random.default_rng(202); pot(g, (0, 0, 0), 10, .15, .22, .30, C(.36, .33, .36)); limb(g, [(0, .26, 0), (.03, .62, .01)], [.018, .012], 3, BARK); tuft(g, (0, .68, 0), (.27, .36, .27), 30, .56, BUSHB, r, (1, 1, 0), -.55); return g


def pot_terracotta(kind=0):
    """方陶盆小花：kind 0 白雏菊 / 1 粉 / 2 黄"""
    g = G(); r = np.random.default_rng(210 + kind); pot(g, (0, 0, 0), 4, .13, .17, .30, TERRA2); tuft(g, (0, .40, 0), (.17, .13, .17), 13, .38, BUSHA, r, (0, 1)); F = [None, AZALEA, [C(.85, .60, .08), C(.98, .80, .14), C(1, .92, .42)]][kind]
    if F is None: [stand(g, (x, .27, z), .42, 6, ramp(GRASSC, .2), ramp(GRASSC, .7)) for x, z in ((-.08, .06), (.09, .02), (0, -.08))]
    else: tuft(g, (0, .47, 0), (.18, .12, .18), 14, .21, F, r, (2, 3), .1)
    return g


def planter_flower():
    """长条陶花槽 0.95 × 0.30 × 0.28：绿叶打底，白、粉小花"""
    g = G(); r = np.random.default_rng(220); w, d, h = .95, .30, .28; q = lambda k, y: [V(-w / 2 * k[0], y, d / 2 * k[1]), V(w / 2 * k[0], y, d / 2 * k[1]), V(w / 2 * k[0], y, -d / 2 * k[1]), V(-w / 2 * k[0], y, -d / 2 * k[1])]; A, B = q((.93, .78), 0), q((.98, .92), h - .05); N = [V(0, .2, 1), V(1, .2, 0), V(0, .2, -1), V(-1, .2, 0)]
    for i in range(4): j = (i + 1) % 4; g.slab(A[i], A[j], B[j], B[i], FLAT, dim(TERRA2, .66), dim(TERRA2, .95), n=N[i])
    g.box((0, h - .05, 0), (w, .05, d), 0, FLAT, TERRA2, np.clip(dim(TERRA2, 1.08), 0, 1), top=FLAT, topc=np.clip(dim(TERRA2, 1.14), 0, 1)); g.flat(V(-w * .46, h + .004, -d * .38), V(w * .46, h + .004, -d * .38), V(w * .46, h + .004, d * .38), V(-w * .46, h + .004, d * .38), UP, FLAT, SOILC)
    for i in range(5): x = (i - 2) * .19; tuft(g, (x, h + .08, 0), (.12, .11, .12), 6, .38, BUSHA if i % 2 else BUSHB, r, (0, 1))
    for i in range(4): stand(g, ((i - 1.5) * .23, h - .03, .03 * (-1) ** i), .40, 6, ramp(GRASSC, .2), ramp(GRASSC, .7))
    for i in range(9): x = (i - 4) * .105; g.card((x, h + .17 + r.uniform(-.03, .05), .07 * (-1) ** i), .20, 2, (0, 1, .3), ramp(AZALEA, .35), ramp(AZALEA, .95))
    return g


def pot_shelf():
    """A 字木花架：三层，前低后高，一共六只小盆"""
    g = G(); r = np.random.default_rng(230); wd = C(.72, .46, .28)
    for x in (-.42, .42): g.beam((x, 0, .34), (x, 1.02, -.10), .045, .045, FLAT, dim(wd, .85), wd); g.beam((x, 0, -.30), (x, 1.02, -.14), .045, .045, FLAT, dim(wd, .7), dim(wd, .85))
    Y = [(.22, .26), (.56, .10), (.90, -.06)]
    for y, z in Y: g.box((0, y, z), (.90, .035, .24), 0, FLAT, dim(wd, .85), dim(wd, .85), topc=np.clip(dim(wd, 1.1), 0, 1))
    i = 0
    for (y, z), xs in zip(Y, ((-.22, .20), (-.24, .22), (-.10, .26))):
        for x in xs:
            c = [TERRA2, C(.86, .84, .80), TERRA2, C(.42, .52, .60), TERRA2, C(.88, .78, .52)][i]; p = V(x, y + .035, z); R = .085; a = np.arange(5) * TAU / 4 + np.pi / 4; g.prism(p, 4, R * 1.1, R * 1.45, .15, FLAT, dim(c, .72), c, True, False, np.pi / 4)
            n = [BUSHA, BUSHB, GRASSC][i % 3]; tuft(g, p + UP * .20, (.08, .08, .08), 5, .30, n, r, (0, 1)); F = [AZALEA, None, [C(.85, .60, .08), C(.98, .80, .14), C(1, .92, .42)], None, SAKURA, None][i]
            if F: tuft(g, p + UP * .25, (.09, .07, .09), 5, .16, F, r, (2,), .2)
            i += 1
    return g


def pot_olive():
    """1.6 米小树盆：白灰高盆 + 细干 + 两团灰绿叶"""
    g = G(); r = np.random.default_rng(240); pot(g, (0, 0, 0), 8, .15, .20, .42, C(.84, .82, .78)); limb(g, [(0, .40, 0), (.04, .72, .02), (-.02, 1.05, 0), (.02, 1.35, 0)], [.028, .024, .018, .008], 4, BARK, BARKD); P = [C(.22, .34, .22), C(.46, .58, .38), C(.72, .80, .58)]
    tuft(g, (.02, 1.26, 0), (.28, .32, .28), 36, .52, P, r, (1,), -.7); tuft(g, (.12, .95, .08), (.15, .14, .15), 9, .42, P, r, (1,), -.4); return g


CATALOG = {}
def reg(n, lods, r, h): CATALOG[n] = dict(lods=lods, r=r, h=h)
reg("sakura_a", sakura_set(S_A, 228, 95, 22, 9), 4.9, 9.6)
reg("sakura_b", sakura_set(S_B, 231, 95, 22, 9), 4.6, 10.0)
reg("sakura_c", sakura_set(S_C, 222, 92, 22, 9), 5.2, 8.7)
reg("sakura_giant", sakura_set(S_G, 412, 130, 25, 9, 1.4), 6.0, 10.9)
reg("sakura_branch", [sakura_branch(0), sakura_branch(1)], 2.6, 1.4)
reg("green_a", tree_set(G_A, (240, 80, 22), (1.15, 1.95, 2.9), CAMPHOR, (0, 0, 1), bark=C(.44, .34, .28)), 3.9, 8.0)
reg("green_b", tree_set(G_B, (240, 80, 20), (1.15, 1.95, 3.0), ZELKOVA, (0, 1, 1), bark=C(.50, .42, .36)), 3.8, 8.6)
reg("maple_red", tree_set(M_R, (118, 42, 16), (.92, 1.46, 1.85), MAPLE, (7,)), 2.3, 4.5)
reg("cypress", [cypress(i) for i in range(3)], .8, 5.0)
reg("pine_niwaki", [pine_niwaki(i) for i in range(3)], 1.8, 3.5)
reg("bush_a", [bush(61, BUSHA, i, BA, .78) for i in range(3)], 1.0, 1.35)
reg("bush_b", [bush(62, BUSHB, i, BB, .74, (0, 1, 1), 44) for i in range(3)], .95, 1.1)
reg("azalea", [azalea(i) for i in range(3)], .85, .72)
reg("hedge", [hedge(i) for i in range(3)], .5, .95)
reg("grass_tuft", [grass_tuft(0), grass_tuft(1)], .4, .5)
reg("flower_tuft", [flower_tuft(0), flower_tuft(1)], .4, .55)
reg("ivy_patch", [ivy_patch(0), ivy_patch(1)], .75, 1.5)
reg("ivy_hang", [ivy_hang(0), ivy_hang(1)], .7, 1.5)
reg("rape_patch", [rape_patch(i) for i in range(3)], 1.2, 1.1)
reg("pot_big", [pot_big()], .7, 1.1)
reg("pot_round", [pot_round()], .35, 1.1)
reg("pot_terracotta", [pot_terracotta(0)], .25, .7)
reg("pot_terracotta_pink", [pot_terracotta(1)], .25, .6)
reg("pot_terracotta_yellow", [pot_terracotta(2)], .25, .6)
reg("planter_flower", [planter_flower()], .5, .6)
reg("pot_shelf", [pot_shelf()], .5, 1.3)
reg("pot_olive", [pot_olive()], .35, 1.65)

if __name__ == "__main__":
    for k, v in CATALOG.items(): print("%-22s" % k, [tris(g) for g in v["lods"]], "r %.2f h %.2f" % (v["r"], v["h"]))
