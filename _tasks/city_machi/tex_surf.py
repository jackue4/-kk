"""MC-01 · 表面贴图（程序画，不联网）：content/map_shibuya/textures/mc_surf.webp（7 列 × 4 行、每格 512²、层序 = kit.NAMES、四边无缝）和 mc_petal.png（地上花瓣）。
     python _tasks/city_machi/tex_surf.py            全画（约 1 分钟）
     python _tasks/city_machi/tex_surf.py BRICK SLAB 只重画这几格（其余沿用缓存 _shots/_mctex/）
     python _tasks/city_machi/tex_surf.py petal      只画花瓣
   画法：1024² 上画、缩到 512²。块（砖 / 板 / 石）先算「离边距离 d」，再统一上「深缝 + 朝光一侧亮倒角 + 背光一侧暗边 + 每块一点点色差」。
   光：墙面从上偏左来；地面从 +x +z 来（和关卡白天的太阳一致），所以地砖是右、下两边亮。
   自带颜色的层按「受光后 = 参考色」定：桌面档白天偏暖（屏幕上约 ×1.09 / 1.0 / 0.90），网页档近中性；取中间，贴图里往冷补 30%（见 SUN）。
   方向：墙和地的世界坐标贴图 图右 = u、图上 = 高处；WOOD / PLANK_V / TILE_V / CORRUG / METALROOF 的纹路竖着；GUTTER 横缝（图里水平线，v = 沿路）；CURB 竖缝（u = 沿路，每 1 米）。"""
import os, sys
import numpy as np, cv2
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.abspath(HERE + "/../.."); sys.path.insert(0, HERE)
from kit import NAMES, SPAN
OUT = ROOT + "/content/map_shibuya/textures/"; TMP = ROOT + "/_shots/_mctex/"; S = 1024; T = 512
Y, X = np.mgrid[0:S, 0:S].astype(np.float32)
WALL = np.array([-.45, -.89]); GND = np.array([.72, .69])
ss = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))
lum = lambda c: c @ np.array([.30, .59, .11], np.float32)
rgb = lambda h: np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)], np.float32)
px = lambda m, n: m / SPAN[NAMES.index(n)] * S                                # 米 → 画布像素
_fx = np.fft.fftfreq(S)[None, :] * S; _fy = np.fft.fftfreq(S)[:, None] * S


# ---------------------------------------------------------------- 周期噪声：fx, fy = 横 / 竖方向大约几个起伏一张图；均值 0、标准差 1
def noise(seed, fx, fy=None, lo=0.0):
    fy = fx if fy is None else fy; w = np.fft.fft2(np.random.default_rng(seed).standard_normal((S, S))); r = np.sqrt((_fx / fx) ** 2 + (_fy / fy) ** 2); f = np.exp(-r * r) * (1 - np.exp(-(r / max(lo, 1e-6)) ** 2) if lo else 1); f[0, 0] = 0; n = np.fft.ifft2(w * f).real; return ((n - n.mean()) / n.std()).astype(np.float32)
def cloud(seed, f=3): return np.tanh((noise(seed, f) + .6 * noise(seed + 1, f * 2.3) + .35 * noise(seed + 2, f * 6)) * .6)
def blur(a, s): p = int(s * 4) + 2; return cv2.GaussianBlur(cv2.copyMakeBorder(a, p, p, p, p, cv2.BORDER_WRAP), (0, 0), s)[p:-p, p:-p]
def look(a, x, y): return cv2.remap(a, np.mod(x, S).astype(np.float32), np.mod(y, S).astype(np.float32), cv2.INTER_LINEAR, borderMode=cv2.BORDER_WRAP)


# ---------------------------------------------------------------- 块：rects = [(x, y, w, h)]（像素，可越界，自动绕回；w 或 h = None 表示这个方向是通条、没有边）；gap 缝宽，r 圆角，wob 手绘的边线抖动
def blocks(rects, gap, r, wob=1.0, seed=1, rot=None):
    """返回 d（块内 = 正，离边几像素）、id、u、v（块内 0~1）"""
    d = np.full((S, S), -99., np.float32); ids = np.zeros((S, S), int); U = np.zeros((S, S), np.float32); Vv = np.zeros((S, S), np.float32); wx = noise(seed + 50, 14) * wob; wy = noise(seed + 51, 14) * wob
    for i, (x, y, w, h) in enumerate(rects):
        fx, fy = w is None, h is None; x, w = (-S, 3. * S) if fx else (x, w); y, h = (-S, 3. * S) if fy else (y, h); xs = np.arange(S) if fx else np.arange(int(np.floor(x)) - 4, int(np.ceil(x + w)) + 5); ys = np.arange(S) if fy else np.arange(int(np.floor(y)) - 4, int(np.ceil(y + h)) + 5); I = np.ix_(ys % S, xs % S); qx = xs[None, :] + wx[I] - x - w / 2; qy = ys[:, None] + wy[I] - y - h / 2
        ax = np.abs(qx) - (w - gap) / 2 + r; ay = np.abs(qy) - (h - gap) / 2 + r; sd = r - np.hypot(np.maximum(ax, 0), np.maximum(ay, 0)) - np.minimum(np.maximum(ax, ay), 0); m = sd > d[I]; a = d[I]; a[m] = sd[m]; d[I] = a
        for t, v in ((ids, np.full(sd.shape, i)), (U, qx / w + .5), (Vv, qy / h + .5)): a = t[I]; a[m] = v[m]; t[I] = a
    return d, ids, U, Vv


def emboss(d, b, L, soft=.8):
    """朝光的边 +、背光的边 −（约 −1~1）"""
    H = blur(ss(0, b, d).astype(np.float32), soft); gx = (np.roll(H, -1, 1) - np.roll(H, 1, 1)) / 2; gy = (np.roll(H, -1, 0) - np.roll(H, 1, 0)) / 2; return -(gx * L[0] + gy * L[1]) * b / 1.5


def paint(d, ids, U, Vv, base, joint, L=WALL, bev=5, hi=.16, lo=.22, var=.03, hue=.012, grad=.03, seed=3, cl=.02, fine=.008, soft=.8, tints=None):
    """统一上色。base 固有色、joint 缝的颜色；var / hue 每块明暗 / 冷暖差"""
    r = np.random.default_rng(seed); n = ids.max() + 1; k = 1 + r.uniform(-1, 1, n) * var; w = r.uniform(-1, 1, n) * hue; tint = np.stack([k * (1 + w), k, k * (1 - w)], 1).astype(np.float32); base = np.asarray(base, np.float32); tint = tint * base if tints is None else tint * np.asarray(tints, np.float32)[r.integers(0, len(tints), n)]
    c = tint[ids]; e = emboss(d, bev, L, soft); m = 1 + cl * cloud(seed + 9, 4) + fine * noise(seed + 12, 160) + grad * ((U - .5) * L[0] + (Vv - .5) * L[1]) * 2; m = m + hi * np.clip(e, 0, 1.2) - lo * np.clip(-e, 0, 1.2); c = c * m[..., None]; j = ss(.9, -.9, d)[..., None]; return c * (1 - j) + np.asarray(joint, np.float32) * j


def grain(seed, fa, fc, ids=None, lines=7, vertical=False, amp=.05):
    """木纹：顺纹拉长的噪声取等高线（山形纹）+ 细条；每块板错开取样"""
    a, b = (fc, fa) if vertical else (fa, fc); N = noise(seed, a, b); F = noise(seed + 1, a * 2 if not vertical else 150, b * 2 if vertical else 150)
    if ids is not None: r = np.random.default_rng(seed); n = ids.max() + 1; ox = r.integers(0, S, n)[ids]; oy = r.integers(0, S, n)[ids]; N = look(N, X + ox, Y + oy); F = look(F, X + ox, Y + oy)
    f = np.mod(N * lines * .5, 1); ln = np.exp(-((f - .5) / .10) ** 2) * ss(-1.2, .8, look(F, X // 1, Y)); soft = .5 + .5 * np.cos(2 * np.pi * f); return 1 + amp * (-.8 * ln - .55 * soft + .62 * F + .45)


def voro(seeds, sy=1.0, k=.35):
    """乱石：seeds 0~1 周期点；返回圆角的离边距离、编号、块内相对坐标"""
    q = 2; n = S // q; yy, xx = np.mgrid[0:n, 0:n].astype(np.float32) / n; P = np.concatenate([seeds + np.array([a, b]) for a in (-1, 0, 1) for b in (-1, 0, 1)]).astype(np.float32); idx = np.tile(np.arange(len(seeds)), 9); keep = ((P > -.35) & (P < 1.35)).all(1); P = P[keep]; idx = idx[keep]
    b = np.full((n, n), 9., np.float32); w = np.zeros((n, n), int)
    for i, (x, y) in enumerate(P): e = (xx - x) ** 2 + ((yy - y) * sy) ** 2; m = e < b; b[m] = e[m]; w[m] = i
    cx, cy = P[w, 0], P[w, 1]; acc = np.zeros((n, n), np.float32)
    for i, (x, y) in enumerate(P): dx, dy = x - cx, (y - cy) * sy; ln = np.sqrt(dx * dx + dy * dy); ok = (ln > 1e-5) & (ln < .5); t = ((x + cx) / 2 - xx) * dx / np.maximum(ln, 1e-5) + ((y + cy) / 2 - yy) * sy * dy / np.maximum(ln, 1e-5); acc += np.where(ok, np.exp(-np.minimum(t * n * k, 60)), 0)
    d = -np.log(np.maximum(acc, 1e-20)) / k * q; up = lambda a, m=cv2.INTER_LINEAR: cv2.resize(cv2.copyMakeBorder(a.astype(np.float32), 8, 8, 8, 8, cv2.BORDER_WRAP), None, fx=q, fy=q, interpolation=m)[8 * q:-8 * q, 8 * q:-8 * q]
    return up(d), up(idx[w], cv2.INTER_NEAREST).astype(int), up((xx - cx) * 6 + .5), up((yy - cy) * 6 + .5)


def seeds(nx, ny, jit, seed, it=2):
    r = np.random.default_rng(seed); a = np.array([((i + .5 * (j % 2) + .5 + r.uniform(-jit, jit)) / nx, (j + .5 + r.uniform(-jit, jit)) / ny) for j in range(ny) for i in range(nx)]) % 1; return a


def crack(seed, pts, width, step=14, wander=.22, turn=0.0):
    """一条细裂缝的遮罩（绕回），两头渐细"""
    r = np.random.default_rng(seed); m = np.zeros((S, S), np.float32); x, y, a = r.uniform(0, S), r.uniform(0, S), turn; 
    for i in range(pts):
        a += r.normal(0, wander); a = a * .92 + turn * .08; nx, ny = x + np.cos(a) * step, y + np.sin(a) * step; t = width * np.sin(np.pi * (i + .5) / pts) ** .5
        for ox in (-S, 0, S):
            for oy in (-S, 0, S): cv2.line(m, (int((x % S + ox) * 16), int((y % S + oy) * 16)), (int((x % S + ox + nx - x) * 16), int((y % S + oy + ny - y) * 16)), 1.0, max(1, int(round(t))), cv2.LINE_AA, 4)
        x, y = nx, ny
    return blur(m, .7)


def grit(seed, k=1.0):
    """沥青 / 油毡颗粒：细颗粒 + 少量亮石子、暗孔"""
    a = noise(seed, 230, lo=70); b = noise(seed + 1, 130, lo=40); return k * (.55 * a + .45 * b + .9 * np.clip(b - 1.5, 0, 1.5) - 1.0 * np.clip(-a - 1.6, 0, 1.2))


g1 = lambda a: a[..., None] if a.ndim == 2 else a
SUN = 1 + (1 / np.array([1.09, 1.005, .90], np.float32) - 1) * .30; lit = lambda h: rgb(h) * SUN      # 参考里的受光色 → 贴图色
flatc = lambda c, m: np.asarray(c, np.float32) * g1(m)
NEU = np.array([1.0, .995, .985], np.float32)                                 # 中性略暖


# ---------------------------------------------------------------- 各层
def ASPHALT(): m = 1 + .050 * grit(11) + .016 * cloud(12, 2.5) + .010 * noise(15, 40); m = m * (1 - .13 * crack(7, 34, 2, turn=.5)); return flatc([.80, .80, .805], m), .80


def REDLANE(): w = ss(1.0, 2.3, noise(21, 90) * .85 + noise(22, 14) * .45); m = 1 + .036 * grit(23) + .016 * cloud(24, 2.5); c = flatc(lit("CC6C62"), m); return c * (1 - .15 * g1(w)) + lit("DB9A90") * .15 * g1(w), None


def herring(n, k=1):
    c = S / n; o = []
    for j in range(n):
        for i in range(n):
            q = (i - j) % 4
            if q == 0: o.append((i * c, j * c, 2 * c, c))
            if q == 3: o.append((i * c, j * c, c, 2 * c))
    return o


VERT = [k for k, q in enumerate(herring(8)) if q[3] > q[2]]


def HERRING():
    d, i, u, v = blocks(herring(8), 6.5, 4, .7, 31); d = d + .45 * noise(32, 60); P = [lit(h) for h in ("E3B5A1", "DEAD99", "E6BDA9", "D9A592", "E2B3A3", "DDAB96", "E5B8A2")]
    hz = blur((np.minimum(v, 1 - v) * np.where(np.isin(i, VERT), 2, 1) < np.minimum(u, 1 - u) * np.where(np.isin(i, VERT), 1, 2)).astype(np.float32), 1.5)[..., None]      # 横缝浅、竖缝深：参考里只有背光那一向的缝是黑的
    c = paint(d, i, u, v, 1, rgb("64403C") * (1 - .55 * hz) + rgb("B07C6E") * .55 * hz, GND, 6, .17, .36, .022, .008, .022, 33, .022, .010, tints=P); s = noise(35, 50, 130, lo=.2); p = ss(1.7, 2.6, noise(36, 110)); return c * g1(1 + .010 * s - .10 * p * (d > 3)), None


def SLAB():
    w = S / 3; o = []; r = [(.0, .52), (.31, .48), (.70, .50)]
    for k, (a, f) in enumerate(r): o += [(k * w, a * S, w, f * S), (k * w, (a + f) * S, w, (1 - f) * S)]
    d, i, u, v = blocks(o, 4.2, 3, .5, 41); c = paint(d, i, u, v, NEU * .90, NEU * .42, GND, 5, .09, .12, .016, .005, .006, 43, .014, .006); sp = noise(44, 200, lo=60); return c * g1(1 + .010 * sp - .05 * np.clip(sp - 2.2, 0, 1)), .895


def GUTTER():
    h = S / 2; d, i, u, v = blocks([(0, k * h, None, h) for k in range(2)], 5, 0, .6, 51); c = paint(d, i, u, v, NEU * .88, NEU * .40, GND, 7, .10, .16, .012, .004, .010, 53, .020, .008)
    f, a, b, e = blocks([(x * S + .11 * S, (k + .5) * h - 8, .28 * S, 16) for k in range(2) for x in (0, .5)], 2, 9, .5, 54); rim = emboss(-f, 5, GND); m = ss(-1, 1, f); c = c * g1(1 + .10 * np.clip(rim, 0, 1) - .10 * np.clip(-rim, 0, 1)); c = c * (1 - g1(m)) + NEU * .20 * g1(m); return c, .875


def CURB(): d, i, u, v = blocks([(k * S / 2, 0, S / 2, None) for k in range(2)], 5, 0, .6, 61); c = paint(d, i, u, v, NEU * .92, NEU * .46, GND, 6, .07, .13, .012, .004, .006, 63, .016, .006); sp = noise(64, 190, lo=50); return c * g1(1 + .014 * sp), .91


def STONEWALL():
    d, i, u, v = voro(seeds(7, 10, .34, 71), 1.2, .75); d = d - 4.0 + 1.5 * noise(72, 34) + .7 * noise(73, 90); T_ = [NEU * .85, NEU * .79, NEU * .88, np.array([.855, .84, .81]), np.array([.80, .81, .825]), np.array([.82, .80, .765])]
    c = paint(d, i, u, v, 1, np.array([.36, .36, .38]), WALL, 11, .13, .24, .03, .008, .10, 74, .02, .012, 1.4, tints=T_)
    f = look(noise(75, 11) + .5 * noise(77, 26), X + i * 137 % S, Y + i * 211 % S); q = np.round(f * 1.1) / 1.1; q = blur(q.astype(np.float32), 1.6); e = (np.roll(q, -2, 0) - np.roll(q, 2, 0)) * ss(6, 16, d); return c * g1(1 + .030 * q * ss(4, 14, d) - .10 * np.clip(e, -1, 1) + .012 * noise(76, 130, lo=20)), .80      # 石面凿出来的几个平面


def rows(nx, ny, off=.5, jx=0.0, seed=0):
    r = np.random.default_rng(seed); w, h = S / nx, S / ny; return [((i + (j % 2) * off + r.uniform(-jx, jx)) * w, j * h, w, h) for j in range(ny) for i in range(nx)]


def BLOCKWALL():
    d, i, u, v = blocks(rows(4, 8), 6, 3, .45, 81); d = d + .4 * noise(82, 70); c = paint(d, i, u, v, NEU * .88, np.array([.43, .43, .46]), WALL, 7, .12, .22, .022, .006, .025, 83, .016, .010); sp = noise(84, 180, lo=50); return c * g1(1 + .012 * sp - .07 * np.clip(sp - 2.1, 0, 1)), .87


def BRICK():
    d, i, u, v = blocks(rows(4, 12), 7, 3, .8, 91); d = d + .6 * noise(92, 60); P = [rgb(h) for h in ("B07566", "A96E5F", "B57C6C", "A66A5C", "AF7263", "AF786A", "A1675A")]
    c = paint(d, i, u, v, 1, rgb("5E4340"), WALL, 6, .15, .26, .025, .008, .03, 93, .02, .014, tints=P); p = ss(1.5, 2.5, noise(94, 120)); return c * g1(1 - .12 * p * (d > 3) + .015 * noise(95, 60, 170)), None


def PLANK_H():
    n = 8; h = S / n; d, i, u, v = blocks([(0, k * h, None, h) for k in range(n)], 0, 0, .5, 101); g = grain(102, 1.1, 15, i, 3.4, False, .075); r = np.random.default_rng(103); k = 1 + r.uniform(-.06, .06, n); c = NEU * .84 * g1(k[i] * g); f = np.mod(Y + noise(151, 14) * 0, h) / h
    f = v; top = np.exp(-np.clip(f - .0, 0, 1) / .055); sh = .72 * ss(.085, .035, f) + .20 * np.exp(-f / .16); lit = ss(.90, .95, f) * ss(1.0, .985, f); c = c * g1(1 - np.clip(sh, 0, .86)) * g1(1 + .07 * (f - .5) + .17 * lit); w = [(r.uniform(0, 1) * S) for _ in range(n)]
    for q in range(n): e = np.abs(np.mod(X - w[q] + S / 2, S) - S / 2); c = c * g1(np.where(i == q, 1 - .62 * ss(2.4, .6, e) + .10 * ss(2, 1, np.abs(np.mod(X - w[q] - 4 + S / 2, S) - S / 2)), 1))
    return c, .80


def PLANK_V():
    r = np.random.default_rng(113); w = np.array([1.05, .95, 1.1, .9, 1.0, 1.08, .92, 1.0]); x = np.concatenate([[0], np.cumsum(w / w.sum())]) * S; d, i, u, v = blocks([(x[k], 0, x[k + 1] - x[k], None) for k in range(8)], 8, 1.5, .5, 111)
    c = paint(d, i, u, v, NEU * .86, NEU * .22, WALL * [2, .2], 6, .15, .24, .05, .012, .02, 112, .015, .004); return c * g1(grain(114, 1.1, 15, i, 3.4, True, .075)), .80


def SIDING():
    n = 8; h = S / n; d, i, u, v = blocks([(0, k * h, None, h) for k in range(n)], 4, 0, .4, 121); c = paint(d, i, u, v, NEU * .88, NEU * .44, WALL, 8, .12, .18, .018, .005, .03, 122, .014, .004); c = c * g1(grain(123, 1.4, 20, i, 3, False, .030)) * g1(1 - .16 * np.exp(-v / .07)); r = np.random.default_rng(124)
    for q in range(n): x = ((q * .382 + .1) % 1) * S; e = np.mod(X - x + S / 2, S) - S / 2; c = c * g1(np.where(i == q, 1 - .26 * ss(2.2, .6, np.abs(e)) + .05 * ss(2.2, .8, np.abs(e - 4)), 1))
    return c, .865


def PLASTER(): a = noise(131, 26, lo=8); b = noise(132, 7, 4); m = 1 + .010 * cloud(133, 2) + .006 * look(a, X + 30 * b, Y + 20 * b) + .005 * noise(134, 150, lo=50); return flatc(NEU * .925, m), .925


def TILE_V():
    d, i, u, v = blocks(rows(16, 4, 0), 7, 3, .3, 141); c = paint(d, i, u, v, NEU * .91, np.array([.42, .43, .47]), WALL, 6, .10, .20, .022, .006, .03, 142, .010, .003); return c, .86


def TILE_S():
    d, i, u, v = blocks(rows(12, 12, 0), 6, 4, .3, 151); c = paint(d, i, u, v, NEU * .91, np.array([.50, .51, .54]), WALL, 6, .09, .18, .022, .008, .03, 152, .010, .003); return c, .865


def KAWARA():
    n = 8; p = S / n; t = np.mod(X / p, 1); h = np.where(t < .34, np.sin(np.pi * t / .34), -.42 * np.sin(np.pi * (t - .34) / .66)).astype(np.float32); h = blur(h, 5)                                   # 一道圆棱 + 一片浅槽（桟瓦的 S 形）
    q = Y / p + .075 * h; f = np.mod(q, 1); row = np.floor(q).astype(int) % n; col = np.floor(X / p).astype(int) % n; r = np.random.default_rng(162); k = 1 + r.uniform(-.05, .05, (n, n))[row, col]; gx = (np.roll(h, -3, 1) - np.roll(h, 3, 1)) / 6 * p
    m = k * (1 + .060 * np.clip(gx, -3.2, 2.6) + .05 * h); rim = ss(.895, .93, f) * ss(1.0, .985, f); m = m * (1 - .66 * ss(.085, .02, f) - .24 * np.exp(-f / .13)) * (1 + .20 * rim) * (1 - .22 * ss(.895, .87, f) * ss(.84, .87, f)); gap = ss(.016, .005, np.abs(np.mod(t + .5 - .985, 1) - .5)); m = m * (1 - .45 * gap); m = m * (1 + .02 * cloud(163, 4) + .010 * noise(164, 150)); return flatc(np.array([.84, .845, .86]), m), .78


def METALROOF():
    n = 5; p = S / n; t = np.mod(X / p + .5, 1) - .5; q = t * p; m = 1 + .014 * cloud(171, 3) + .012 * noise(172, 60, 2) + .05 * t; r = np.random.default_rng(173); m = m * (1 + r.uniform(-.018, .018, n)[np.floor(X / p + .5).astype(int) % n])
    m = m * (1 + .15 * ss(-9, -7, q) * ss(1, -1, q)) * (1 - .34 * ss(1, 3, q) * ss(15, 5, q) - .10 * ss(4, 8, q) * ss(40, 10, q)) * (1 - .30 * ss(-12, -10, q) * ss(-7, -9, q)); return flatc(np.array([.88, .885, .89]), m), .865


def CORRUG():
    n = 8; p = S / n; t = np.mod(X / p, 1); h = ss(.08, .22, t) * ss(.72, .58, t); gx = blur((np.roll(h, -3, 1) - np.roll(h, 3, 1)).astype(np.float32), 1.5); m = 1 + .34 * np.clip(gx, 0, 1) - .62 * np.clip(-gx, 0, 1) + .035 * h - .05 * (1 - h); m = m * (1 + .012 * cloud(181, 3) + .008 * noise(182, 50, 2)); return flatc(np.array([.89, .89, .89]), m), .86


def SHUTTER():
    n = 12; p = S / n; f = np.mod(Y / p, 1); m = 1 + .10 * np.cos((f - .30) * 2 * np.pi) * ss(0, .2, f); m = m * (1 - .58 * ss(.11, .03, f) * ss(-.02, .02, f)) * (1 + .12 * ss(.12, .16, f) * ss(.26, .18, f)) * (1 - .22 * ss(.86, .99, f)); m = m * (1 + .010 * cloud(191, 3) + .006 * noise(192, 2, 90)); return flatc(np.array([.89, .89, .895]), m), .84


def CONCRETE():
    d, i, u, v = blocks([(a * S / 2 + (b % 2) * 0, b * S / 4, S / 2, S / 4) for a in range(2) for b in range(4)], 2.2, 0, .4, 201); c = paint(d, i, u, v, NEU * .89, NEU * .62, WALL, 4, .05, .08, .016, .004, .012, 202, .026, .007); p = blocks([((a + f) * S / 2 - 6, (b + g) * S / 4 - 6, 12, 12) for a in range(2) for b in range(4) for f in (.14, .86) for g in (.22, .78)], 1, 5.5, 0, 203)[0]; e = emboss(-p, 4, WALL)
    c = c * g1(1 - .34 * ss(-1, 1.5, p) + .10 * np.clip(e, 0, 1)); st = np.clip(noise(204, 30, 2.5) - .9, 0, 2); pin = ss(2.3, 3.0, noise(205, 130)); return c * g1(1 - .014 * st - .16 * pin), .88


def blades(seed, n, ln, wd, pal, bg, clump=90, spread=34):
    """草：一簇簇往外倒的草叶，先深后浅叠上去；每片在边上绕回画"""
    r = np.random.default_rng(seed); P = 80; im = np.zeros((S + 2 * P, S + 2 * P, 3), np.float32); im[:] = bg; cs = r.uniform(0, S, (clump, 2)); B = []
    for k in range(n):
        t = k / n; q = cs[r.integers(clump)] if r.random() < .5 else r.uniform(0, S, 2); a = r.uniform(0, 2 * np.pi); b = q + np.array([np.cos(a), np.sin(a)]) * r.uniform(2, spread); a += r.normal(0, .5); l = ln * r.uniform(.6, 1.25); w = wd * r.uniform(.7, 1.2); bend = r.normal(0, .5); c = pal[min(int((t ** 1.1 + r.normal(0, .10)) * len(pal)), len(pal) - 1) if t ** 1.1 > .1 else 0] * r.uniform(.95, 1.05); s = np.linspace(0, 1, 5); an = a + bend * s; ctr = b + np.cumsum(np.stack([np.cos(an), np.sin(an)], 1) * l / 5, 0); nn = np.stack([-np.sin(an), np.cos(an)], 1) * (w * (1 - s) ** .7)[:, None] * .5; pg = np.concatenate([ctr + nn, (ctr - nn)[::-1]]); pg = pg - np.floor(b / S) * S
        for ox in (0, -S, S):
            for oy in (0, -S, S):
                z = pg + [ox + P, oy + P]
                if z.max(0).min() < 0 or z.min(0).max() > S + 2 * P: continue
                cv2.fillPoly(im, [np.round(z * 16).astype(np.int32)], [float(x) for x in c], cv2.LINE_AA, 4)
    return im[P:-P, P:-P]


def GRASS(): pal = [rgb(h) for h in ("6A8F4A", "73974E", "7FA556", "88AC5A", "8FB25F", "98B966", "A3C170")]; c = blades(211, 21000, 40, 7.5, pal, rgb("5F8547"), 260, 40); return c * g1(1 + .030 * cloud(212, 3)), rgb("88AC5A")


def SOIL():
    h = .9 * np.abs(noise(221, 22)) ** .8 + .7 * np.abs(noise(222, 48)) ** .8 + .45 * np.abs(noise(223, 110)); e = emboss(h * 4.0, 10, GND, 1.2); m = 1 + .20 * np.clip(e, -1, 1) + .10 * (h - h.mean()) + .04 * cloud(224, 3); w = cloud(227, 5)[..., None] * .5 + .5; c = (rgb("624A3D") * (1 - w) + rgb("6A5143") * w) * g1(m); r = np.random.default_rng(223); n = 34; q = r.uniform(0, S, (n, 2)); z = r.uniform(8, 17, (n, 2)); st, a, b, e = blocks([(*q[k], *z[k]) for k in range(n)], 0, 5, 1.6, 225); s = paint(st, a, b, e, rgb("87786B"), rgb("42322B"), GND, 6, .12, .25, .10, .02, .05, 226); m = g1(ss(-1, 1, st)); return c * (1 - m) * g1(1 - .25 * ss(-6, 0, st)) + s * m, None


def CHECKER():
    h = S / 2; d, i, u, v = blocks([(a * h, b * h, h, h) for b in range(2) for a in range(2)], 1.6, 0, 0, 231); blue = ((np.floor(X / h) + np.floor(Y / h)) % 2)[..., None]; c = lit("ACC8DB") * blue + np.array([.945, .975, .99], np.float32) * (1 - blue); ve = noise(232, 7, lo=2); ve = np.exp(-(np.abs(ve) / .06) ** 2); e = emboss(d, 5, GND); m = 1 + .010 * cloud(233, 3) - .012 * ve + .03 * np.clip(e, 0, 1) - .05 * np.clip(-e, 0, 1); j = g1(ss(.8, -.8, d)); return c * g1(m) * (1 - .22 * j), None


def WOOD(): g = grain(241, 1.0, 9, None, 4.2, True, .080); return flatc(NEU * .86, g * (1 + .03 * noise(242, 10, 1.5))), .85


def LATTICE():
    n = 10; p = S / n; d, i, u, v = blocks([((k + .06) * p, 0, p * .60, None) for k in range(n)], 0, 2, .3, 251); f = np.mod(X / p - .06, 1); back = np.array([.16, .15, .17], np.float32) * np.ones((S, S, 1), np.float32); rd, a, b, e = blocks([(0, .30 * S, None, 46), (0, .80 * S, None, 46)], 0, 0, 0, 252); rail = NEU * .46 * g1(1 + .30 * ss(.0, .02, e) * ss(.16, .10, e) - .4 * ss(.85, 1, e)) * g1(grain(253, 2, 40, None, 5, False, .05)); rail = rail * g1(1 - .55 * ss(.84, .66, f) * ss(.59, .66, f)); m = g1(ss(-1, 1, rd)); back = back * (1 - m) + rail * m
    c = paint(d, i, u, v, NEU * .90, NEU * .15, WALL * [2, .2], 7, .12, .26, .04, .01, .02, 254, .012, .004) * g1(grain(255, 1.2, 24, i, 3, True, .05)); m = g1(ss(-1, 1, d)); return back * (1 - m) + c * m, None


def DIAGBLOCK():
    m_ = 4; c0 = S / np.sqrt(2) / m_; P_ = (X + Y) / np.sqrt(2) / c0 + noise(261, 12) * .004; Q_ = (X - Y) / np.sqrt(2) / c0 + noise(262, 12) * .004; a = np.floor(P_).astype(int); b = np.floor(Q_).astype(int); k = np.mod(a - b, 4); hz = k < 2; ax = np.where(k == 1, a - 1, a); by = np.where(k == 2, b - 1, b); w = np.where(hz, 2, 1); h = np.where(hz, 1, 2); u = (P_ - ax) / w; v = (Q_ - by) / h
    dx = np.minimum(u, 1 - u) * w * c0; dy = np.minimum(v, 1 - v) * h * c0; r = 8.0; d = r - np.hypot(np.maximum(r - dx, 0), np.maximum(r - dy, 0)) + np.minimum(np.maximum(0, np.minimum(dx, dy) - r), 99) - 2.0; d = d.astype(np.float32) + .8 * noise(263, 50); L = np.array([-.25, -.97])
    cx = np.mod(((ax + w / 2 + by + h / 2) / np.sqrt(2) * c0), S); cy = np.mod(((ax + w / 2 - by - h / 2) / np.sqrt(2) * c0), S); ids = (np.round(cx / 8).astype(int) % (S // 8)) * (S // 8) + np.round(cy / 8).astype(int) % (S // 8); _, ids = np.unique(ids, return_inverse=True); ids = ids.reshape(S, S)
    c = paint(d, ids, u.astype(np.float32), v.astype(np.float32), NEU * .88, np.array([.52, .51, .48]), L, 7, .10, .18, .022, .006, .0, 264, .026, .012); pn = emboss(d - 26 + 1.2 * noise(265, 40), 9, L, 1.2); c = c * g1((1 + .10 * np.clip(pn, 0, 1) - .13 * np.clip(-pn, 0, 1)) * (1 + .018 * ss(26, 34, d)) * (1 - .06 * np.clip(noise(266, 150, lo=40) - 2.0, 0, 1)))
    lo_ = (v * h * c0); on = ss(.28, .30, u) * ss(.72, .70, u); sl = ss(-1, 1.5, lo_) * ss(13, 10, lo_) * np.where(hz, on, 0); lo2 = v * h * c0; on2 = ss(.20, .24, u) * ss(.80, .76, u); sl = np.maximum(sl, ss(-1, 1.5, lo2) * ss(13, 10, lo2) * np.where(hz, 0, on2)); return c * g1(1 - .70 * sl.astype(np.float32)), .84


def PAVE_S():
    d, i, u, v = blocks(rows(12, 12, .5), 7, 7, 1.1, 271); d = d + .8 * noise(272, 60); T_ = [NEU * .87, NEU * .83, NEU * .90, np.array([.855, .86, .87]), np.array([.875, .86, .835])]; c = paint(d, i, u, v, 1, np.array([.48, .47, .47]), GND, 8, .10, .22, .016, .004, .03, 273, .018, .012, 1.2, tints=T_); return c, .83


def ROOFTAR(): n = 4; p = S / n; f = np.mod(X + .8 * noise(281, 8), p); m = 1 + .032 * grit(282) + .035 * cloud(283, 3); m = m * (1 - .24 * ss(0, 2, f) * ss(7, 3, f)) * (1 + .07 * ss(p - 6, p - 3, f)); r = np.random.default_rng(284); m = m * (1 + r.uniform(-.02, .02, n)[np.floor(X / p).astype(int) % n]); return flatc([.85, .855, .86], m), .84


# ---------------------------------------------------------------- 花瓣：R 明暗、G 编号、B 到边距离、A 形状。每片互不相压（中间留缝），所以着色器按编号挑片时不会串边
def petal(n=640, size=512):
    r = np.random.default_rng(5); q = r.uniform(0, size, (n, 2)); k = 2; yy, xx = np.mgrid[0:size * k, 0:size * k].astype(np.float32) / k
    for it in range(60):                                                     # 互相推开一点，保留疏密
        D = (q[None] - q[:, None] + size / 2) % size - size / 2; L = np.hypot(D[..., 0], D[..., 1]) + np.eye(n) * 99; w = np.maximum(0, 18.5 - L)[..., None] / L[..., None]; q = (q - (D * w).sum(1) * .28) % size
    a = r.uniform(0, 2 * np.pi, n); ln = 213 * r.uniform(.078, .098, n) / 2; wd = ln * r.uniform(.72, .94, n); bend = r.uniform(-.25, .25, n); ids = r.permutation(n) / (n - 1) * .96 + .02; tone = r.uniform(.62, 1.0, n)
    best = np.full(xx.shape, -99., np.float32); sec = best.copy(); R = np.zeros_like(best); Gg = np.zeros_like(best)
    for i in range(n):
        x0, y0 = q[i]; h = 22; xs = np.arange(int((x0 - h) * k), int((x0 + h) * k)); ys = np.arange(int((y0 - h) * k), int((y0 + h) * k)); I = np.ix_(ys % (size * k), xs % (size * k)); dx = xs[None] / k - x0; dy = ys[:, None] / k - y0; c, s = np.cos(a[i]), np.sin(a[i]); u = (dx * c + dy * s) / ln[i]; v = (-dx * s + dy * c) / wd[i] + bend[i] * (u * u - .3); wide = 1 - .28 * np.clip(-u, 0, 1) ** 1.4 + .04 * u; notch = .13 * np.exp(-(v / .20) ** 2) * ss(.3, 1, u); e = (1 - np.hypot(u + notch * 1.2, v / wide)) * wd[i]
        curl = ss(-.1, 1, v * np.sign(bend[i] + 1e-6)); sh = tone[i] * (1 - .28 * curl) + .20 * np.exp(-((v + .35 * np.sign(bend[i])) / .22) ** 2) * ss(-1, .2, u) - .16 * ss(-.45, -1, u); m = e > best[I]; b0 = best[I]; s0 = sec[I]; sec[I] = np.where(m, b0, np.maximum(s0, e)); best[I] = np.where(m, e, b0); R[I] = np.where(m, sh, R[I]); Gg[I] = np.where(m, ids[i], Gg[I])
    al = np.clip(np.minimum(best, (best - sec) * .5 - .35) / 1.1 + .5, 0, 1); dn = lambda z: z.reshape(size, k, size, k).mean((1, 3)); A = dn(al); ctr = lambda z: z[::k, ::k]; o = np.stack([np.clip(dn(R), 0, 1), ctr(Gg), np.clip(dn(best) / 8, 0, 1), A], 2); o = (o * 255 + .5).astype(np.uint8)
    f = OUT + "mc_petal.webp"; cv2.imencode(".webp", o[..., [2, 1, 0, 3]], [cv2.IMWRITE_WEBP_QUALITY, 88])[1].tofile(f + ".tmp"); os.replace(f + ".tmp", f); c = A > .5; print("花瓣 片数 %d 覆盖 %.0f%% 平均面积 %.0f 平方厘米" % (n, c.mean() * 100, c.sum() / n / 213.3 ** 2 * 1e4)); bg = np.array([.40, .40, .44]); pk = np.array([.93, .70, .82]) * (1 - o[..., :1] / 255) + np.array([1, .9, .95]) * (o[..., :1] / 255); v = np.hstack([bg * (1 - z) + pk * z for z in [(A * (o[..., 1] / 255 < e))[..., None] for e in (1.0, .5, .15)]]); cv2.imencode(".png", (np.vstack([v, v])[..., ::-1] * 255).astype(np.uint8))[1].tofile(TMP + "petal.png")


def cell(name):
    c, mean = globals()[name](); c = np.clip(c, 0, None).astype(np.float32); c = cv2.resize(c, (T, T), interpolation=cv2.INTER_AREA); p = 12; q = cv2.copyMakeBorder(c, p, p, p, p, cv2.BORDER_WRAP); c = (q * 1.45 - cv2.GaussianBlur(q, (0, 0), .9) * .45)[p:-p, p:-p]
    if mean is not None: t = np.asarray(mean, np.float32); c = c * (t / lum(c).mean() if t.ndim == 0 else t / c.mean((0, 1)))
    return (np.clip(c, 0, 1) * 255 + .5).astype(np.uint8)


def guard(sheet):
    """WebP 的颜色是两像素一格存的，红道会在沥青边上染一条粉线：先模拟压一遍（源图 + Godot 导入各一次），把边上两像素的色偏反着补回去"""
    z = lambda a, q: cv2.imdecode(cv2.imencode(".webp", a, [cv2.IMWRITE_WEBP_QUALITY, q])[1], 1); src = sheet.astype(np.float32)
    cur = src.copy(); add = np.zeros_like(src)
    for _ in range(4):
        a = z(np.clip(cur + .5, 0, 255).astype(np.uint8), 94); b = z(a, 90); er = (a.astype(np.float32) + b) / 2 - src; er -= lum(er)[..., None]
        for k in range(T, 7 * T, T): g = er[:, k - 2:k + 2].reshape(4, T, 4, 3).mean(1); add[:, k - 2:k + 2] -= .6 * np.repeat(g, T, 0)
        for k in range(T, 4 * T, T): g = er[k - 2:k + 2].reshape(4, 7, T, 3).mean(2); add[k - 2:k + 2] -= .6 * np.repeat(g, T, 1)
        cur = src + add
    return np.clip(cur + .5, 0, 255).astype(np.uint8)


def main(args):
    os.makedirs(TMP, exist_ok=True)
    if not args or "petal" in args: petal()
    todo = [a for a in args if a in NAMES] if args else NAMES
    if not todo: return
    for nm in todo: np.save(TMP + nm + ".npy", cell(nm))
    sheet = np.zeros((4 * T, 7 * T, 3), np.uint8)
    for i, nm in enumerate(NAMES): sheet[i // 7 * T:i // 7 * T + T, i % 7 * T:i % 7 * T + T] = np.load(TMP + nm + ".npy")
    f = OUT + "mc_surf.webp"; sheet = guard(sheet); cv2.imencode(".webp", sheet[..., ::-1], [cv2.IMWRITE_WEBP_QUALITY, 94])[1].tofile(f + ".tmp"); os.replace(f + ".tmp", f); print("mc_surf.webp %.0f KB" % (os.path.getsize(f) / 1024))
    back = cv2.imdecode(np.fromfile(f, np.uint8), 1)[..., ::-1].astype(np.float32)
    for i, nm in enumerate(NAMES):
        if nm in todo: c = back[i // 7 * T:i // 7 * T + T, i % 7 * T:i % 7 * T + T]; j = lambda a, b: np.abs(a - b).mean(); sx = j(c[:, 0], c[:, -1]) / max(.5, np.abs(np.diff(c, axis=1)).mean((0, 2))[[0, 1, 2, -1, -2, -3]].max()); sy = j(c[0], c[-1]) / max(.5, np.abs(np.diff(c, axis=0)).mean((1, 2))[[0, 1, 2, -1, -2, -3]].max()); print("%-10s 均值 %.3f 最亮 %3d  #%02X%02X%02X  接缝 %.2f %.2f" % (nm, lum(c / 255).mean(), c.max(), *np.round(c.mean((0, 1))).astype(int), sx, sy))


if __name__ == "__main__": main(sys.argv[1:])
