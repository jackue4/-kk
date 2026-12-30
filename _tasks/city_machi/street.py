"""MC-01 樱丘街区 · 街道小件（自贩机、灯杆、护栏、标志、车……）。CATALOG = {名: {"g": 近档 G, "far": 60 米外简模 G 或 None, "r": 可见半径米}}。
   正面一律朝 +z、原点在脚下。几个要注意的摆法：
     护栏 / 围挡 / 减速带：沿 x 铺，一片以原点居中（guard_green 每 3 米一片，立柱在 −x 端，最后补一个 guard_green_end）。
     epole：横担沿 x，电线沿 z 走（路的方向 = 局部 z）。streetlamp / roadlamp：灯臂伸向 +z（伸到路上）。
     sign_slow / signal_arm：杆在原点，臂和牌伸向 −x（从正面看在杆的左边）；名字带 _r 的是镜像（伸向 +x）。
     ac_unit / meterbox：背面在 z=0，可以直接贴墙。"""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from kit import *
import atlas

TAU = 2 * np.pi; X_, Y_, Z_ = V(1, 0, 0), V(0, 1, 0), V(0, 0, 1)
RED = C(.86, .19, .14); REDD = C(.62, .12, .11); ORG = C(.95, .42, .15); WHT = C(.93, .93, .92); GRN = C(.17, .47, .33); GRNL = C(.30, .60, .32)
IRON = C(.25, .20, .18); STL = C(.68, .71, .75); STLD = C(.45, .48, .53); RUB = C(.14, .14, .17); DK = C(.11, .11, .14); CONC = C(.72, .71, .69); YEL = C(.96, .74, .13); CRM = C(.91, .90, .86)
GLASS0, GLASS1 = C(.13, .17, .23), C(.27, .35, .44)


def has(n): return n in atlas.T
def lerp(a, b, k): return np.asarray(a, float) * (1 - k) + np.asarray(b, float) * k
def lift(c, k): return np.clip(dim(c, k), 0, 1)
def frame(t):
    t = np.asarray(t, float); t = t / np.linalg.norm(t); a = V(0, 0, 1) if abs(t[1]) > .9 else Y_; x = np.cross(a, t); x /= np.linalg.norm(x); return x, np.cross(t, x), t
def rr(w, h, r, seg=2):
    """圆角矩形（中心在原点，逆时针）"""
    r = min(r, w / 2, h / 2); return np.array([(sx * (w / 2 - r) + r * np.cos(a), sy * (h / 2 - r) + r * np.sin(a)) for q, (sx, sy) in enumerate(((1, 1), (-1, 1), (-1, -1), (1, -1))) for a in (q + np.arange(seg + 1) / seg) * np.pi / 2])
def rect4(w, h): return np.array([(-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2)])
def ngon(k, r, rot=0.0): a = np.arange(k) * TAU / k + rot; return np.stack([np.cos(a), np.sin(a)], 1) * r
def oval(c, u, v, ru, rv, k=10, pw=2.0, rot=0.0):
    a = np.arange(k) * TAU / k + rot; f = lambda q: np.sign(q) * np.abs(q) ** (2 / pw); return np.asarray(c, float) + f(np.cos(a))[:, None] * ru * np.asarray(u, float) + f(np.sin(a))[:, None] * rv * np.asarray(v, float)
def arc(c, r, a0, a1, n, u=X_, v=Y_, rv=None): a = np.radians(np.linspace(a0, a1, n)); return np.asarray(c, float) + np.cos(a)[:, None] * r * u + np.sin(a)[:, None] * (r if rv is None else rv) * v
def Yaw(a): c, d = np.cos(a), np.sin(a); return np.array([[c, 0, d], [0, 1, 0], [-d, 0, c]])


class K(G):
    """在 kit.G 上加「圆润小件」用的几样：带折角阈值的平滑网格、圆角盒、车削、弯管、放样、板、带边框的窗。只发真三角形，不出退化面。"""
    def mesh(s, P, F, c, crease=40, layer=FLAT, uv=None, ref=None, N=None, vc=False):
        """F = 多边形顶点号；c = 一个颜色 / 每面一个 / 每顶点一个（vc）；ref = None 信任绕向，点或函数 = 朝离开它的方向翻"""
        P = np.asarray(P, float); F = [list(f) for f in F]; fn = []
        for f in F: q = P[f]; fn.append(np.cross(q - q[0], np.roll(q, -1, 0) - q[0]).sum(0) / 2)
        fn = np.array(fn)
        if ref is not None:
            for i, f in enumerate(F):
                m = P[f].mean(0); r = ref(m) if callable(ref) else np.asarray(ref, float)
                if fn[i] @ (m - r) < 0: F[i] = f[::-1]; fn[i] = -fn[i]
        ln = np.linalg.norm(fn, axis=1); un = fn / np.maximum(ln, 1e-12)[:, None]; key = [tuple(k) for k in np.round(P * 5000).astype(int)]; at = {}
        for i, f in enumerate(F):
            for k in {key[a] for a in f}: at.setdefault(k, []).append(i)
        cc = np.cos(np.radians(crease)); PP = []; NN = []; CC = []; UU = []; II = []; n = s.n; c = np.array(c, float)
        for i, f in enumerate(F):
            if ln[i] < 1e-9: continue
            b = n + len(PP)
            for a in f:
                if N is not None: m = N[a]
                else: m = fn[[j for j in at[key[a]] if un[j] @ un[i] >= cc] or [i]].sum(0); m = m / max(np.linalg.norm(m), 1e-12)
                PP.append(P[a]); NN.append(m); CC.append(c if c.ndim == 1 else c[a] if vc else c[i]); UU.append((0, 0) if uv is None else uv[a])
            for k in range(1, len(f) - 1):
                if np.linalg.norm(np.cross(P[f[k]] - P[f[0]], P[f[k + 1]] - P[f[0]])) > 1e-9: II += [b, b + k + 1, b + k]
        if not PP: return
        s.P.append(np.array(PP)); s.Nn.append(np.array(NN)); s.C.append(np.array(CC)); s.U.append(np.array(UU, float)); s.L.append(np.full(len(PP), float(layer))); s.I.append(np.array(II, int)); s.n += len(PP)

    def rbox(s, p, size, r=.02, c=WHT, yaw=0.0, bottom=False, top=None, hi=1.12, R=None, layer=FLAT):
        """圆角盒：p = 底面中心。面法线保持平、倒角带插值，所以只用 30（无底）/ 44 三角就有圆边"""
        w, h, d = size; r = min(r, w * .49, h * .49, d * .49); c = np.asarray(c, float); B = Yaw(yaw) if R is None else np.asarray(R, float); P = []; N = []; ix = {}; A = (-1, 1)
        if r < .0115:                                                                                                  # 太小的圆角看不见：退成普通盒（10 / 12 三角），顶面亮一点代替倒角
            P = np.array([(x * w / 2, y, z * d / 2) for y in (0, h) for x, z in ((-1, -1), (1, -1), (1, 1), (-1, 1))]) @ B.T + np.asarray(p, float); F = [[i, (i + 1) % 4, 4 + (i + 1) % 4, 4 + i] for i in range(4)] + [[4, 5, 6, 7]] + ([[0, 1, 2, 3]] if bottom else [])
            s.mesh(P, F, [c] * 4 + [lift(c, 1.08) if top is None else top] + [c] * bottom, 5, ref=P.mean(0), layer=layer); return
        for sx in A:
            for sy in A:
                for sz in A:
                    yy = h if sy > 0 else 0; yr = yy - sy * r * (0 if sy < 0 and not bottom else 1)
                    for ax, q, m in (("x", (sx * w / 2, yr, sz * (d / 2 - r)), (sx, 0, 0)), ("y", (sx * (w / 2 - r), yy, sz * (d / 2 - r)), (0, sy, 0)), ("z", (sx * (w / 2 - r), yr, sz * d / 2), (0, 0, sz))): ix[ax, sx, sy, sz] = len(P); P.append(q); N.append(m)
        F = []; cs = []; hc = lift(c, hi); tc = c if top is None else top; quad = ((-1, -1), (1, -1), (1, 1), (-1, 1))
        for q in A: F += [[ix["x", q, a, b] for a, b in quad], [ix["z", a, b, q] for a, b in quad]]; cs += [c, c]
        for q in (A if bottom else (1,)): F.append([ix["y", a, q, b] for a, b in quad]); cs.append(tc if q > 0 else c)
        for a in A:
            for b in A: F.append([ix["x", a, -1, b], ix["x", a, 1, b], ix["z", a, 1, b], ix["z", a, -1, b]]); cs.append(hc)
            for b in (A if bottom else (1,)):
                F += [[ix["x", a, b, -1], ix["x", a, b, 1], ix["y", a, b, 1], ix["y", a, b, -1]], [ix["z", -1, b, a], ix["z", 1, b, a], ix["y", 1, b, a], ix["y", -1, b, a]]] + [[ix["x", a, b, e], ix["y", a, b, e], ix["z", a, b, e]] for e in A]; cs += [hc] * 4
        nb = 6 if bottom else 5; P = np.array(P); N = np.array(N, float); s.mesh(P @ B.T + np.asarray(p, float), F[:nb], cs[:nb], ref=np.asarray(p, float) + B @ V(0, h / 2, 0), N=N @ B.T, layer=layer)
        for f, cc in zip(F[nb:], cs[nb:]): m = N[f].sum(0); Q = N[f] * .55 + m / np.linalg.norm(m) * .45; Q /= np.linalg.norm(Q, axis=1)[:, None]; s.mesh(P[f] @ B.T + np.asarray(p, float), [list(range(len(f)))], cc, ref=np.asarray(p, float) + B @ V(0, h / 2, 0), N=Q @ B.T, layer=layer)

    def lathe(s, p, prof, k=10, c=WHT, ax=Y_, caps=(False, True), crease=42, rot=0.0, name=None, layer=FLAT):
        """车削：prof = [(半径, 沿轴高)]；c = 一个 / 每段一个 / 函数(段, 格)；name = 图集名（展开贴一圈）"""
        x, y, t = frame(ax); p = np.asarray(p, float); m = len(prof); cl = k + 1 if name or layer >= 0 else k; a = np.arange(cl) * TAU / k + rot; D = np.cos(a)[:, None] * x + np.sin(a)[:, None] * y; P = np.concatenate([p + D * r + t * h for r, h in prof]); F = []; cs = []; uv = None; col = lambda i, j: c(i, j) if callable(c) else c[i] if isinstance(c, list) else c
        for i in range(m - 1):
            for j in range(k):
                j2 = (j + 1) % cl; f = [i * cl + j, i * cl + j2, (i + 1) * cl + j2, (i + 1) * cl + j]
                if prof[i][0] < 1e-6: f = [f[0], f[2], f[3]]
                elif prof[i + 1][0] < 1e-6: f = [f[0], f[1], f[2]]
                F.append(f); cs.append(col(i, j))
        if name:
            x0, y0, x1, y1 = atlas.rect(name); L = np.cumsum([0] + [np.hypot(prof[i + 1][0] - prof[i][0], prof[i + 1][1] - prof[i][1]) for i in range(m - 1)]); uv = np.array([(x0 + (x1 - x0) * j / k, y1 - (y1 - y0) * L[i] / L[-1]) for i in range(m) for j in range(cl)])
        if layer >= 0: L = np.cumsum([0] + [np.hypot(prof[i + 1][0] - prof[i][0], prof[i + 1][1] - prof[i][1]) for i in range(m - 1)]); u = max(1, round(TAU * max(q[0] for q in prof) / span(layer))); uv = np.array([(u * j / k, -L[i] / span(layer)) for i in range(m) for j in range(cl)])
        s.mesh(P, F, cs, crease, layer=atlas.kind(name) if name else layer, uv=uv)
        if caps[0] and prof[0][0] > 1e-6: s.mesh(P[:k], [list(range(k))[::-1]], col(0, 0))
        if caps[1] and prof[-1][0] > 1e-6: s.mesh(P[(m - 1) * cl:(m - 1) * cl + k], [list(range(k))], lift(col(m - 2, 0), 1.06))

    def pipe(s, pts, r, c, k=6, caps=False, loop=False, rot=None):
        """弯管：c 可以按段给；k=4 时是方管"""
        P = np.asarray(pts, float); n = len(P); T = (np.roll(P, -1, 0) - np.roll(P, 1, 0)) if loop else np.gradient(P, axis=0); T /= np.linalg.norm(T, axis=1)[:, None]; a = np.arange(k) * TAU / k + ((np.pi / 4 if k == 4 else 0) if rot is None else rot); x, y, _ = frame(T[0]); Q = []; NN = []
        for i in range(n): x = x - T[i] * (x @ T[i]); x /= np.linalg.norm(x); y = np.cross(T[i], x); d = np.cos(a)[:, None] * x + np.sin(a)[:, None] * y; Q.append(P[i] + d * (r[i] if np.ndim(r) else r)); NN.append(d)
        Q = np.concatenate(Q); NN = np.concatenate(NN); F = []; cs = []
        for i in range(n if loop else n - 1):
            i2 = (i + 1) % n
            for j in range(k): j2 = (j + 1) % k; F.append([i * k + j, i * k + j2, i2 * k + j2, i2 * k + j]); cs.append(c[i] if isinstance(c, list) else c)
        s.mesh(Q, F, cs, 46, N=None if k == 4 else NN)
        if caps and not loop: s.mesh(Q[:k], [list(range(k))[::-1]], cs[0]); s.mesh(Q[-k:], [list(range(k))], cs[-1])

    def loft(s, rings, c, caps=(True, True), crease=50):
        """放样：每圈点数相同；c = 一个 / 每段一个 / 函数(段, 格)"""
        R = np.asarray(rings, float); m, k, _ = R.shape; cen = R.mean(1); F = []; cs = []
        for i in range(m - 1):
            for j in range(k): F.append([i * k + j, i * k + (j + 1) % k, (i + 1) * k + (j + 1) % k, (i + 1) * k + j]); cs.append(c(i, j) if callable(c) else c[i] if isinstance(c, list) else c)
        def ref(q): i, j = np.argsort(np.linalg.norm(cen - q, axis=1))[:2]; e = cen[j] - cen[i]; return cen[i] + e * np.clip((q - cen[i]) @ e / max(e @ e, 1e-9), 0, 1)
        s.mesh(R.reshape(-1, 3), F, cs, crease, ref=ref)
        if caps[0]: s.mesh(R[0], [list(range(k))], cs[0], ref=cen[1])
        if caps[1]: s.mesh(R[-1], [list(range(k))], cs[-1], ref=cen[-2])

    def plate(s, o, u, v, pts, t, c, cs=None, b=.008, back=True, name=None, box=None, e=.06):
        """厚 t 的板：o = 背面中心，pts 在 (u, v) 平面里逆时针；正面 = u×v 方向；name = 正面贴图集（box = 图铺的宽高）"""
        o, u, v = (np.asarray(q, float) for q in (o, u, v)); n = np.cross(u, v); pts = np.asarray(pts, float); k = len(pts); cs = dim(c, .86) if cs is None else cs; m = pts.mean(0); L = lambda q, z: o + q[:, :1] * u + q[:, 1:] * v + n * z
        d = pts - m; inn = m + d * (1 - b / np.maximum(np.linalg.norm(d, axis=1), 1e-6))[:, None]; R = [L(pts, 0), L(pts, t - b)] + ([L(inn, t)] if b > 0 else []); F = [[i * k + j, i * k + (j + 1) % k, (i + 1) * k + (j + 1) % k, (i + 1) * k + j] for i in range(len(R) - 1) for j in range(k)]
        s.mesh(np.concatenate(R), F, [cs] * k + [lift(cs, 1.18)] * (len(F) - k), 50)
        if back: s.mesh(R[0], [list(range(k))[::-1]], dim(cs, .9))
        if name: s.art(o + n * t, u, v, inn if b > 0 else pts, name, box, e)
        else: s.mesh(R[-1], [list(range(k))], c)

    def art(s, o, u, v, pts, name, box=None, e=.06, sub=None):
        """图集里的一块按多边形裁着贴：box = 整块图铺的宽高（中心对中心）；sub = 只用图里的 (x0, y0, x1, y1) 0~1"""
        pts = np.asarray(pts, float); x0, y0, x1, y1 = atlas.rect(name); w, h = box if box is not None else np.ptp(pts, axis=0)
        if sub: x0, x1, y0, y1 = x0 + (x1 - x0) * sub[0], x0 + (x1 - x0) * sub[2], y0 + (y1 - y0) * sub[1], y0 + (y1 - y0) * sub[3]
        q = np.clip(pts / (w, h) + .5, 0, 1); s.mesh(np.asarray(o, float) + pts[:, :1] * np.asarray(u, float) + pts[:, 1:] * np.asarray(v, float), [list(range(len(pts)))], C(1, 1, 1, e), layer=atlas.kind(name), uv=np.stack([x0 + (x1 - x0) * q[:, 0], y1 - (y1 - y0) * q[:, 1]], 1))

    def poly(s, o, u, v, pts, c): pts = np.asarray(pts, float); s.mesh(np.asarray(o, float) + pts[:, :1] * np.asarray(u, float) + pts[:, 1:] * np.asarray(v, float), [list(range(len(pts)))], c)

    def panel(s, q, m, c, g0=GLASS0, g1=GLASS1, rub=.014, dp=.018, lod=0):
        """面板开窗：q = 左下、右下、右上、左上（从外看），m = 左右下上边框宽。框 + 一圈胶条往里收 + 玻璃（下暗上亮）"""
        q = np.asarray(q, float); n = np.cross(q[1] - q[0], q[3] - q[0]); n /= np.linalg.norm(n); W = (np.linalg.norm(q[1] - q[0]) + np.linalg.norm(q[2] - q[3])) / 2; H = (np.linalg.norm(q[3] - q[0]) + np.linalg.norm(q[2] - q[1])) / 2
        at = lambda a, b: (q[0] * (1 - a) + q[1] * a) * (1 - b) + (q[3] * (1 - a) + q[2] * a) * b
        ring = lambda e: np.array([at((m[0] + e) / W, (m[2] + e) / H), at(1 - (m[1] + e) / W, (m[2] + e) / H), at(1 - (m[1] + e) / W, 1 - (m[3] + e) / H), at((m[0] + e) / W, 1 - (m[3] + e) / H)]); A = ring(0); br = [[i, (i + 1) % 4, 4 + (i + 1) % 4, 4 + i] for i in range(4)]; gc = np.array([g0, g0, g1, g1])
        s.mesh(np.concatenate([q, A]), br, c)
        if lod: s.mesh(A, [[0, 1, 2, 3]], gc, vc=True); return
        B = ring(rub) - n * dp; s.mesh(np.concatenate([A, B]), br, DK, crease=5); s.mesh(B, [[0, 1, 2, 3]], gc, vc=True)

    def lump(s, c, r, col, k=7, m=4, seed=0, bump=.10, lo=.72):
        """鼓包（垃圾袋）"""
        rng = np.random.default_rng(seed); c = np.asarray(c, float); P = [c - V(0, r[1], 0)]; cs = [dim(col, lo)]
        for i in range(1, m):
            th = np.pi * i / m
            for j in range(k): a = TAU * (j + .5 * (i % 2)) / k; P.append(c + V(np.sin(th) * np.cos(a) * r[0], -np.cos(th) * r[1], np.sin(th) * np.sin(a) * r[2]) * (1 + rng.uniform(-bump, bump))); cs.append(dim(col, lo + (1.08 - lo) * i / m))
        P.append(c + V(0, r[1], 0)); cs.append(dim(col, 1.1)); e = len(P) - 1; F = [[0, 1 + j, 1 + (j + 1) % k] for j in range(k)] + [[e, 1 + (m - 2) * k + j, 1 + (m - 2) * k + (j + 1) % k] for j in range(k)]
        for i in range(m - 2): F += [[1 + i * k + j, 1 + i * k + (j + 1) % k, 1 + (i + 1) * k + (j + 1) % k, 1 + (i + 1) * k + j] for j in range(k)]
        s.mesh(P, F, np.clip(np.array(cs), 0, 1), 180, ref=c, vc=True)


def fin(g, ao=.22, k=.70, side=.95):
    """收尾：把「脚下暗、底面暗、顶面亮、侧面略暗」乘进顶点色（背光里环境光是一整块纯色，全靠这个看出体积）"""
    P, N, U, L, Cc, I = g.arrays(); ny = N[:, 1]; m = np.where(ny < 0, 1 + .34 * ny, 1 + .05 * ny) * (1 - (1 - side) * np.abs(N[:, 0])); m = m * (k + (1 - k) * np.clip(P[:, 1] / ao, 0, 1) ** .6) if ao else m
    Cc[:, :3] = np.clip(Cc[:, :3] * np.where(Cc[:, 3] > .5, m, 1)[:, None], 0, .97); return g


# ================================================================ 立着的箱子：自贩机、邮筒、寄存柜、配电箱
def vending(kind="red", lod=0):
    g = K(); body = {"red": C(.80, .17, .14), "blue": C(.13, .33, .68), "white": C(.90, .91, .92)}[kind]; nm = "vend_" + kind; w, h, d = 1.04, 1.86, .74; g.solid((0, 0, 0), (w, h, d)); z = d / 2
    if lod: g.box((0, .06, 0), (w, h - .06, d), 0, FLAT, dim(body, .8), body); g.art((0, .96, z + .02), X_, Y_, rect4(.94, 1.74), nm, e=.12); return fin(g)
    g.rbox((0, .07, -.02), (w, h - .07, d - .04), .035, body)
    for x in (-.42, .42): g.lathe((x, 0, .22), [(.05, 0), (.035, .03), (.035, .08)], 6, DK, caps=(False, False)); g.lathe((x, 0, -.25), [(.05, 0), (.035, .08)], 6, DK, caps=(False, False))
    for x in (-.49, .49): g.rbox((x, .10, z - .04), (.06, 1.50, .07), .018, body)                                    # 外框凸出，门板缩进去
    g.rbox((0, 1.58, z - .07), (w, .26, .16), .03, WHT); g.rbox((0, .10, z - .05), (.94, .06, .06), .012, dim(body, .8))
    g.art((0, .87, z + .003), X_, Y_, rect4(.92, 1.42), nm, e=.16, sub=(0, .13, 1, 1)); g.art((0, 1.71, z + .092), X_, Y_, rect4(.90, .18), nm, e=.35, sub=(.02, 0, .98, .12))
    g.rbox((-.08, .20, z), (.66, .25, .05), .02, dim(body, .72), bottom=True); g.mesh([(-.37, .24, z + .052), (.21, .24, z + .052), (.21, .40, z + .052), (-.37, .40, z + .052)], [[0, 1, 2, 3]], np.array([C(.22, .23, .27)] * 2 + [DK] * 2), vc=True); g.rbox((-.08, .37, z + .045), (.50, .025, .02), .006, STLD)   # 取物口
    g.rbox((.36, .78, z), (.13, .30, .025), .01, STLD); g.rbox((.36, .95, z + .02), (.07, .012, .01), .003, DK); g.rbox((.36, .84, z + .02), (.08, .05, .008), .003, C(.35, .85, .55, .6)); g.rbox((.36, .30, z), (.12, .09, .03), .01, DK)
    return fin(g)


def postbox(lod=0):
    """现代方筒：红箱 + 圆顶檐 + 灰立柱"""
    g = K(); g.solid((0, 0, 0), (.6, 1.36, .5)); g.lathe((0, 0, 0), [(.24, 0), (.24, .03), (.17, .06), (.15, .42)], 10 if not lod else 6, STLD, caps=(False, False))
    P = np.concatenate([[(.29 * np.cos(a), 1.24 + .10 * np.sin(a), z) for a in np.linspace(0, np.pi, 7)] for z in (.25, -.23)]); g.mesh(P, [[i, i + 1, i + 8, i + 7] for i in range(6)] + [list(range(7)), list(range(7, 14))], lift(RED, 1.05), 40, ref=(0, 1.2, 0))
    if lod: g.box((0, .40, 0), (.50, .84, .40), 0, FLAT, RED, bottom=True); return fin(g)
    g.rbox((0, .40, 0), (.50, .84, .40), .045, RED, bottom=True); g.box((0, 1.215, 0), (.58, .03, .48), 0, FLAT, REDD, bottom=True); g.rbox((0, 1.06, .20), (.40, .12, .035), .015, RED, bottom=True); g.rbox((0, 1.095, .232), (.33, .045, .006), .002, DK); g.rbox((0, 1.15, .22), (.38, .02, .05), .006, REDD)
    if has("postbox"): g.art((0, .74, .206), X_, Y_, rr(.40, .56, .02, 1), "postbox", e=.05, sub=(.06, .30, .94, .96))
    else: g.rbox((0, .46, .20), (.36, .50, .012), .006, dim(RED, .9))
    g.rbox((.16, .62, .21), (.03, .06, .02), .006, STL); return fin(g)


def postbox_round():
    """老式圆柱邮筒：底座、筒身、腰箍、檐口、半球顶"""
    g = K(); g.solid((0, 0, 0), (.55, 1.38, .55)); g.lathe((0, 0, 0), [(.26, 0), (.26, .07), (.20, .11), (.20, 1.02), (.215, 1.03), (.215, 1.07), (.20, 1.08), (.20, 1.13), (.27, 1.17), (.27, 1.20), (.17, 1.30), (0, 1.35)], 12, [DK, DK, RED, RED, dim(RED, 1.1), RED, RED, REDD, dim(RED, 1.1), RED, RED], crease=38)
    g.rbox((0, .97, .185), (.26, .11, .05), .015, RED, bottom=True); g.rbox((0, 1.005, .232), (.20, .03, .006), .002, DK); g.rbox((0, .46, .195), (.19, .34, .02), .008, REDD); g.rbox((0, .64, .212), (.12, .10, .006), .002, CRM); g.rbox((.06, .54, .212), (.02, .05, .014), .005, STL); return fin(g)


def mailbox_post():
    """路侧柱式信箱：灰铸铁柱 + 尖顶 + 卷草托架 + 红拱箱（f_008）"""
    g = K(); c = C(.50, .53, .58); g.lathe((0, 0, 0), [(.11, 0), (.11, .03), (.06, .06), (.065, .20), (.04, .26), (.04, .92), (.055, .95), (.04, .98), (.04, 1.22), (.06, 1.25), (.02, 1.29), (.035, 1.34), (0, 1.40)], 8, c)
    g.pipe(arc((-.10, .865, 0), .055, -60, 240, 8), .010, dim(c, .8), 3); g.pipe([(-.04, .72, 0), (-.16, .78, 0), (-.30, .92, 0)], .013, dim(c, .8), 4); A = np.array([(.14, .94), *[(.14 * np.cos(a), 1.10 + .12 * np.sin(a)) for a in np.linspace(0, np.pi, 7)], (-.14, .94)]); m = lambda z: np.stack([A[:, 0] - .21, A[:, 1], 0 * A[:, 0] + z], 1)
    g.loft([m(.20), m(-.20)], RED, crease=40); g.plate((-.21, 0, .20), X_, Y_, A, .02, RED, b=.006, back=False); g.rbox((-.21, 1.11, .215), (.05, .02, .02), .006, STL); g.rbox((-.062, 1.04, .02), (.012, .12, .02), .003, YEL); return fin(g, .1)


PIX = {"S": ((0, 0, .06, .02), (.04, .02, .02, .05), (0, .06, .06, .02), (0, .08, .02, .04), (0, .12, .06, .02)), "E": ((0, 0, .02, .14), (.02, 0, .04, .02), (.02, .06, .035, .02), (.02, .12, .04, .02)), "L": ((0, 0, .02, .14), (.02, 0, .04, .02)), "F": ((0, 0, .02, .14), (.02, .06, .035, .02), (.02, .12, .04, .02))}


def locker(lod=0):
    g = K(); w, h, d = 3.2, 2.3, .66; F = C(.17, .17, .21); z = d / 2; g.solid((0, 0, 0), (w, h, d)); pw, ph = 2.96, 1.58; y0 = .22
    if lod: g.box((0, 0, 0), (w, h, d), 0, FLAT, dim(F, .8), F); g.art((0, y0 + ph / 2, z + .02), X_, Y_, rect4(pw, ph), "locker"); return fin(g)
    g.rbox((0, .06, -.05), (w, h - .30, d - .10), .03, F); g.box((0, 0, -.05), (w - .12, .07, d - .22), 0, FLAT, DK)
    for x in (-w / 2 + .055, w / 2 - .055): g.rbox((x, 0, 0), (.11, h - .22, d + .02), .025, F)
    g.rbox((0, .08, z - .06), (w - .2, .13, .09), .02, dim(F, 1.25)); g.art((0, y0 + ph / 2, z - .07), X_, Y_, rect4(pw, ph), "locker", e=.08)
    P = np.array([(-w / 2 - .02, y, q) for y, q in ((1.96, z + .02), (2.25, z + .16), (2.30, z + .13), (2.30, -z), (1.96, -z))]); g.mesh(np.concatenate([P, P * (-1, 1, 1)]), [[i, (i + 1) % 5, 5 + (i + 1) % 5, 5 + i] for i in range(5)] + [list(range(5)), list(range(5, 10))], [F, dim(F, 1.5), dim(F, 1.2), F, dim(F, .6), F, F], 20, ref=(0, 2.1, 0))      # 顶箱：斜面挑出
    v = V(0, .29, .14) / np.hypot(.29, .14); o = V(0, 2.105, z + .098); lit = C(.93, .93, .92, .25)
    for i in range(4): g.poly(o, X_, v, np.array([(0, -.07), (.045, -.07), (.085, .07), (.04, .07)]) + (-1.02 + i * .09, 0), lit); g.poly(o, X_, v, np.array([(0, -.07), (.045, -.07), (.085, .07), (.04, .07)]) + (1.08 + i * .09, 0), lit)
    for i, ch in enumerate("SELF"):
        for a, b, p, q in PIX[ch]: g.poly(o, X_, v, np.array([(a, b), (a + p, b), (a + p, b + q), (a, b + q)]) + (-1.46 + i * .09, -.07), lit)
    g.box((0, 1.925, z - .04), (w - .3, .03, .07), 0, FLAT, C(1, .95, .82, .8), bottom=True); return fin(g)


def _cab(g, w, h, d, c, y0, doors, roof=.07):
    """配电柜：水泥座 + 圆边柜身 + 挑檐顶 + 檐下影 + 凸出的门板"""
    z = d / 2; hh = h - y0 - roof; g.box((0, 0, 0), (w + .08, y0, d + .08), 0, CONCRETE, dim(CONC, .8), CONC); g.rbox((0, y0, 0), (w, hh, d), .025, c); g.rbox((0, h - roof, .01), (w + .10, roof, d + .12), .03, lift(c, 1.06), bottom=True); dw = (w - .08) / doors
    for i in range(doors): g.plate((-w / 2 + .04 + dw * (i + .5), y0 + .05 + (hh - .14) / 2, z), X_, Y_, rr(dw - .025, hh - .14, .02, 1), .022, c, dim(c, .55), b=.010, back=False)
    return z + .022


def ubox_grey(lod=0):
    g = K(); c = C(.70, .74, .72); w, h, d = .92, 1.4, .46; g.solid((0, 0, 0), (w, h, .5))
    if lod: g.box((0, 0, 0), (w, h, d), 0, FLAT, dim(c, .85), c); return fin(g)
    z = _cab(g, w, h, d, c, .12, 2); g.rbox((.045, .66, z), (.03, .20, .035), .01, STLD); g.rbox((-.05, .72, z), (.02, .05, .012), .004, STLD)
    for i in range(4): g.box((-.22, .30 + i * .05, z), (.26, .02, .012), 0, FLAT, dim(c, .6)); g.box((.23, .30 + i * .05, z), (.26, .02, .012), 0, FLAT, dim(c, .6))
    if has("sticker_meter"): g.art((-.22, 1.05, z + .006), X_, Y_, rr(.18, .18, .01, 1), "sticker_meter")
    g.rbox((.24, 1.06, z), (.18, .10, .004), .001, YEL); return fin(g)


def ubox_cab(lod=0):
    g = K(); c = C(.80, .82, .78); w, h, d = 1.5, 2.2, .74; g.solid((0, 0, 0), (w, h, d)); G1 = C(.16, .47, .33)
    if lod: g.box((0, 0, 0), (w, h - .07, d), 0, FLAT, dim(c, .85), c); g.box((0, h - .07, 0), (w + .1, .07, d + .1), 0, FLAT, c); return fin(g)
    z = _cab(g, w, h, d, c, .16, 2, .09)
    for x in (-.07, .07): g.rbox((x, .92, z), (.035, .30, .04), .012, STLD)
    for i in range(3): g.rbox((-.53 + i * .125, 1.66, z), (.11, .17, .005), .002, G1); g.poly((-.53 + i * .125, 1.745, z + .012), X_, Y_, [(.005, -.055), (.028, .01), (.004, .01), (.012, .055), (-.026, -.008), (-.002, -.008)], C(.95, .95, .9))
    g.rbox((.36, 1.64, z), (.30, .20, .012), .006, C(.70, .73, .70)); g.rbox((.36, 1.70, z + .010), (.22, .10, .006), .002, C(.28, .33, .33))
    for i in range(4): g.box((.37, .36 + i * .055, z), (.42, .024, .014), 0, FLAT, dim(c, .62)); g.box((-.37, .36 + i * .055, z), (.42, .024, .014), 0, FLAT, dim(c, .62))
    if has("notice_2"): g.art((-.36, 1.28, z + .008), X_, Y_, rr(.21, .28, .01, 1), "notice_2")
    return fin(g)


def meterbox():
    g = K(); c = C(.80, .81, .79); g.rbox((0, 0, .075), (.36, .56, .13), .02, c, bottom=True); g.rbox((0, .515, .085), (.40, .03, .17), .012, dim(c, 1.06), bottom=True); g.lathe((0, .35, .12), [(.135, 0), (.135, .05), (.11, .065)], 14, [STL, WHT], Z_, (False, False)); g.lathe((0, .35, .12), [(.112, .060), (0, .062)], 14, C(.86, .90, .92), Z_, (False, False))
    g.poly((0, .375, .187), X_, Y_, rect4(.14, .04), DK); [g.poly((-.045 + i * .03, .376, .190), X_, Y_, rect4(.018, .026), WHT if i < 3 else RED) for i in range(4)]; g.rbox((0, .07, .137), (.26, .13, .012), .006, dim(c, .92)); g.rbox((.09, .12, .147), (.02, .03, .012), .004, STLD)
    if has("sticker_meter"): g.art((-.06, .135, .152), X_, Y_, rr(.09, .09, .005, 1), "sticker_meter")
    g.pipe([(-.10, 0, .06), (-.10, -.5, .06)], .022, c, 6); g.pipe([(.08, .55, .06), (.08, 1.0, .06)], .022, c, 6); return fin(g, 0)


# ================================================================ 红消防栓、灯、电线杆
def hydrant():
    g = K(); R = C(.88, .22, .16); H = lift(R, 1.1); D = dim(R, .72)
    g.lathe((0, 0, 0), [(.17, 0), (.17, .045), (.12, .06), (.118, .56), (.165, .575), (.165, .615), (.145, .63), (.168, .67), (.15, .74), (.08, .81), (.045, .82), (.045, .885)], 10, [D, H, R, H, R, D, H, R, R, D, H], crease=45)
    g.lathe((0, .44, .10), [(.052, 0), (.052, .07), (.08, .075), (.08, .105), (.028, .125), (.028, .165)], 7, [R, D, H, D, H], Z_)
    for x in (-1, 1): g.lathe((x * .10, .44, 0), [(.042, 0), (.042, .05), (.065, .055), (.065, .085), (.02, .11)], 5, [R, D, H, D], X_ * x)
    return fin(g, .12)


def _bell(g, p, r, lod=0):
    """钟形灯罩：外壳 + 卷边 + 里面的亮泡"""
    c = IRON; P = [(r, -.42 * r), (r, -.34 * r), (r * .76, -.14 * r), (r * .40, .10 * r), (r * .34, .30 * r), (r * .18, .38 * r), (r * .15, .62 * r)]; cc = [dim(c, 1.7), c, dim(c, 1.12), dim(c, .8), dim(c, 1.25), dim(c, .9)]; k = 6 if lod else 10
    if lod: P = [P[0], P[2], P[4], P[6]]; cc = [c] * 3
    g.lathe(p, P, k, cc, caps=(False, True)); g.lathe(p, [(r * .50, -.12 * r), (r * .98, -.41 * r)], k, C(.92, .86, .70, .25), caps=(False, False)); g.lathe(p, [(0, -.56 * r), (r * .36, -.44 * r), (r * .46, -.14 * r)], 6, C(1, .93, .74, .85), caps=(False, False), crease=80); g.lamps.append((p[0], p[1] - .5 * r, p[2]))


def streetlamp(lod=0):
    g = K(); c = IRON; H = dim(c, 1.4)
    if lod: g.lathe((0, 0, 0), [(.15, 0), (.10, .5), (.055, .9), (.045, 3.5)], 5, c, caps=(False, False)); g.pipe(np.concatenate([[(0, 3.5, 0)], arc((0, 3.72, .40), .40, 180, 20, 4, Z_)]), .035, c, 4); _bell(g, (0, 3.50, .78), .30, 1); return fin(g)
    g.lathe((0, 0, 0), [(.19, 0), (.19, .06), (.14, .10), (.13, .62), (.15, .66), (.07, .84), (.055, 2.5), (.075, 2.53), (.045, 2.60), (.045, 3.55)], 7, [c, H, c, H, dim(c, .9), c, H, dim(c, 1.15), c], caps=(False, False), crease=38)
    g.pipe(np.concatenate([[(0, 3.5, 0)], arc((0, 3.74, .40), .40, 180, 0, 7, Z_)]), .034, c, 6); g.pipe(np.concatenate([[(0, 3.22, .045)], arc((0, 3.42, .20), .13, 200, 470, 4, Z_)]), .016, H, 3); _bell(g, (0, 3.52, .80), .34); return fin(g)


def roadlamp(lod=0):
    g = K(); c = C(.62, .65, .69)
    if lod: g.lathe((0, 0, 0), [(.11, 0), (.065, 7.3)], 5, c, caps=(False, False)); g.pipe([(0, 7.3, 0), (0, 7.9, .4), (0, 8.04, 1.6)], .05, c, 4); g.loft([oval((0, 8.04, 1.5), X_, Y_, .07, .05, 4), oval((0, 8.06, 2.3), X_, Y_, .13, .06, 4)], dim(c, 1.1))
    else:
        g.lathe((0, 0, 0), [(.20, 0), (.20, .03), (.12, .04), (.115, .9), (.105, .92), (.065, 7.3)], 10, [STLD, dim(c, 1.1), c, dim(c, .7), c], caps=(False, False)); g.pipe([(0, 7.3, 0), (0, 7.70, .08), (0, 7.93, .35), (0, 8.0, .8), (0, 8.04, 1.6)], [.065, .058, .052, .048, .045], c, 8)
        g.loft([oval((0, 8.04 + y, z), X_, Y_, w, h, 10, 3) for z, w, h, y in ((1.5, .06, .05, 0), (1.62, .12, .075, .01), (2.0, .15, .08, .03), (2.32, .10, .045, .04))], dim(c, 1.1), crease=60); g.rbox((0, .45, .105), (.11, .36, .03), .01, dim(c, .85)); g.rbox((0, 1.75, .09), (.16, .24, .02), .006, C(.15, .38, .72))
        for i in range(4): a = TAU * (i + .5) / 4; g.box((.16 * np.cos(a), .03, .16 * np.sin(a)), (.035, .03, .035), 0, FLAT, STL)
    g.mesh([(-.10, 7.962, 1.67), (.10, 7.962, 1.67), (.11, 7.985, 2.2), (-.11, 7.985, 2.2)], [[0, 1, 2, 3]], C(1, .97, .88, .5), ref=(0, 9, 2)); g.lamps.append((0, 7.9, 1.92)); return fin(g)


def epole(tr=True, lod=0):
    g = K(); c = C(.70, .68, .65); r = lambda y: .20 - .0062 * y; H = 10.5; D = STLD; g.solid((0, 0, 0), (.5, H, .5)); ys = (10.05, 9.25); hw = (1.05, .85)
    if lod:
        g.lathe((0, 0, 0), [(r(0), 0), (r(H), H)], 5, c, caps=(False, False)); g.lathe((0, .2, 0), [(r(0) + .02, 0), (r(0) + .015, 1.45)], 5, C(.60, .48, .14), caps=(False, False)); [g.box((0, y, .17), (w * 2, .09, .09), 0, FLAT, D) for y, w in zip(ys, hw)]
        if tr: g.lathe((-.46, 7.45, 0), [(.22, 0), (.22, .74)], 6, STL)
    else:
        g.lathe((0, 0, 0), [(r(0), 0), (r(H), H)], 10, lift(c, 1.18), crease=40, layer=CONCRETE); g.prism((0, .20, 0), 10, r(.2) + .014, r(1.65) + .014, 1.45, HAZARD, C(1, 1, 1), cap=False); g.U[-1] = g.U[-1] * (1.9, .8)
        for y in (1.64, 4.3): g.lathe((0, y, 0), [(r(y) + .016, 0), (r(y) + .016, .07)], 8, D, caps=(False, False))
        for i in range(2): y = 2.2 + i * .62; g.box(((r(y) + .06) * (1 if i % 2 else -1), y, 0), (.13, .022, .022), 0, FLAT, D)
        for y, w in zip(ys, hw):
            g.box((0, y, r(y) + .05), (w * 2, .09, .085), 0, FLAT, D, lift(D, 1.15), bottom=True); [g.beam((q * w * .62, y, r(y) + .05), (0, y - .46, r(y) + .03), .035, .02, FLAT, D) for q in (-1, 1)]
        if tr:
            x = -.47; T = C(.64, .67, .70); g.lathe((x, 7.42, 0), [(.20, 0), (.23, .03), (.23, .70), (.255, .71), (.255, .76), (.10, .85)], 10, lambda i, j: [D, T if j % 2 else dim(T, .80), STL, STL, T][i], crease=25); g.lathe((x, 8.26, 0), [(.06, 0), (.07, .06), (0, .17)], 4, C(.85, .85, .83))
            g.box((-.20, 7.55, 0), (.14, .07, .10), 0, FLAT, D); g.box((-.20, 8.0, 0), (.14, .07, .10), 0, FLAT, D); g.pipe([(x, 8.42, 0), (x + .10, 8.9, .12), (-.35, 9.3, .20)], .012, DK, 3)
        g.rbox((0, 5.0, r(5) + .10), (.30, .46, .18), .01, C(.66, .68, .68), bottom=True); g.pipe([(0, 5.0, r(5) + .08), (0, 1.7, r(2) + .035)], .024, D, 4)
    for y, xs in ((ys[0], (-.95, -.42, .42, .95)), (ys[1], (-.75, .75))):
        for x in xs:
            if not lod: g.lathe((x, y + .08, r(y) + .05), [(.025, 0), (.05, .07), (0, .17)], 4, C(.88, .88, .86), crease=80)
            g.marks.append(("wire", (x, y + .24, r(y) + .05)))
    return fin(g)


# ================================================================ 护栏、锥桶、围挡
def _gpost(g, x, lod=0):
    """双立柱：两根贴在一起的圆角方柱 + 底板"""
    if lod: g.box((x, 0, 0), (.16, 1.08, .09), 0, FLAT, dim(GRN, .8), GRN); return
    for q in (-1, 1): g.rbox((x + q * .052, .02, 0), (.098, 1.06, .10), .026, GRN, hi=1.2)
    g.rbox((x, 0, 0), (.27, .022, .16), .008, dim(GRN, .8))


def guard_green(lod=0):
    """绿护栏一片 3 米：上粗管、腰管拐下来、拱形 + U 形弯管花饰（f_056）"""
    g = K(); c = GRN; L = 1.5; H = lift(c, 1.12)
    if lod:
        _gpost(g, -L, 1); [g.box((0, y - t / 2, 0), (3, t, t * .7), 0, FLAT, c) for y, t in ((.95, .075), (.52, .035), (.17, .05))]; return fin(g)
    _gpost(g, -L); g.pipe([(-L, .955, 0), (L, .955, 0)], .043, H, 8); g.pipe([(-L, .17, 0), (L, .17, 0)], .026, c, 6); r = .017
    P = np.concatenate([[(-1.12, .515, 0)], arc((-.74, .62, 0), .36, 170, 92, 4, rv=.275), [(-.26, .895, 0)], arc((-.20, .84, 0), .06, 70, 10, 2), arc((-.065, .66, 0), .075, 180, 360, 5), [(.01, .86, 0)], arc((.04, .18, 0), 1.12, 86, 2, 8, rv=.715)]); g.pipe(P, r, c, 5)
    g.pipe(np.concatenate([[(-L, .515, 0), (-.52, .515, 0)], arc((-.50, .44, 0), .075, 60, 0, 3), [(-.425, .17, 0)]]), r, c, 5); g.pipe(np.concatenate([[(-.20, .17, 0)], arc((-.125, .40, 0), .075, 180, 100, 3), [(L, .475, 0)]]), r, c, 5); return fin(g, .14, .78)


def guard_green_end(lod=0): g = K(); _gpost(g, 0, lod); return fin(g, .14, .78)


def guard_wg(lod=0):
    """白绿圆角倒 U 护栏一片 2 米（f_027）"""
    g = K(); L = .97; A, W = GRNL, WHT
    if lod: [g.box((x, 0, 0), (.06, 1.0, .06), 0, FLAT, A, W) for x in (-L, L)]; g.box((0, .96, 0), (2, .07, .06), 0, FLAT, W); g.box((0, .5, 0), (2, .04, .03), 0, FLAT, W); return fin(g)
    h, R = 1.02, .13; P = np.concatenate([[(-L, 0, 0), (-L, .26, 0), (-L, .60, 0)], arc((-L + R, h - R, 0), R, 180, 90, 4), [(-.50, h, 0), (0, h, 0), (.50, h, 0)], arc((L - R, h - R, 0), R, 90, 0, 4), [(L, .60, 0), (L, .26, 0), (L, 0, 0)]])
    g.pipe(P, .036, [A, W, A, A, A, A, W, A, A, W, A, A, A, A, W, A][:len(P) - 1], 8); g.pipe([(-L, .56, 0), (L, .56, 0)], .02, W, 6); [g.lathe((x, 0, 0), [(.075, 0), (.06, .022), (.037, .026)], 8, dim(A, .8), caps=(False, False)) for x in (-L, L)]; return fin(g, .12, .80)


def guard_rw(lod=0):
    """红白低栏杆一片 2 米"""
    g = K(); R = C(.80, .20, .17); h = .78
    if lod: g.box((-.95, 0, 0), (.07, h, .07), 0, FLAT, R); [g.box((-.75 + i * .5, h - .07, 0), (.5, .07, .05), 0, FLAT, (WHT, R)[i % 2]) for i in range(4)]; g.box((0, .36, 0), (2, .035, .03), 0, FLAT, WHT); return fin(g)
    for x in (-.5, .5): g.lathe((x, 0, 0), [(.085, 0), (.085, .02), (.042, .03), (.042, .28), (.042, .50), (.042, h + .02), (.030, h + .05), (0, h + .055)], 8, [REDD, dim(R, 1.1), R, WHT, R, dim(R, 1.12), R], crease=50)
    g.pipe([(-1 + i * .4, h - .04, 0) for i in range(6)], .030, [WHT, R, WHT, R, WHT], 6, caps=True); g.pipe([(-1, .40, 0), (1, .40, 0)], .020, WHT, 6, caps=True); return fin(g, .12, .8)


def bollard():
    """橙白柔性柱"""
    g = K(); r = .046; g.lathe((0, 0, 0), [(.125, 0), (.125, .018), (.10, .032), (.058, .05), (.048, .10), (r, .30), (r, .38), (r, .47), (r, .55), (r, .64), (r, .72), (r, .79), (.034, .81)], 10, [REDD, ORG, ORG, ORG, ORG, WHT, ORG, WHT, ORG, WHT, ORG, ORG], crease=50); return fin(g, .06, .75)


def _cone(k=10):
    o = K(); o.plate((0, 0, 0), X_, -Z_, rr(.40, .40, .07, 1), .035, ORG, b=.012, back=False); o.lathe((0, .03, 0), [(.155, 0), (.135, .03), (.112, .17), (.085, .34), (.062, .47), (.032, .67), (.018, .672)], k, [dim(ORG, .85), ORG, WHT, ORG, WHT, REDD], caps=(False, False), crease=45)
    o.mesh(oval((0, .695, 0), X_, Z_, .020, .020, 6), [list(range(6))], DK, ref=(0, 0, 0)); return o
def cone(): return fin(_cone(), .06, .72)


def cone_bar():
    g = K(); n = 9
    for x in (-.92, .92): g.add(_cone(8), (x, 0, 0)); g.lathe((x, .565, 0), [(.062, 0), (.062, .035)], 6, DK)
    g.pipe([(-.98 + 1.96 * i / n, .585, 0) for i in range(n + 1)], .020, [(C(.95, .76, .14), DK)[i % 2] for i in range(n)], 4, caps=True); return fin(g, .06, .72)


def barrier_yellow(half=0, lod=0):
    """黄色围挡：竖压筋板 + 上下槽钢 + 铆钉 + 背后斜撑；half = 0 / 1 取涂鸦的左半 / 右半，连着摆成一幅"""
    g = K(); w, h = 2.5, 2.8; c = C(.90, .70, .12); g.solid((0, 0, 0), (w, h, .5)); x0, y0, x1, y1 = atlas.rect("tarp_yellow"); um = (x0 + x1) / 2; a0, a1 = (x0, um) if half == 0 else (um, x1); yb, yt = .10, 2.70; n = 5; xs = []
    if not lod:
        for i in range(n): q = -w / 2 + w * i / n; xs += [(q, .03), (q + .035, .03), (q + .05, 0), (q + w / n - .05, 0), (q + w / n - .035, .03)]
    xs = xs + [(w / 2, .03)] if xs else [(-w / 2, 0), (w / 2, 0)]; m = len(xs); P = [(x, y, z) for y in (yb, yt) for x, z in xs]; uv = [(a0 + (a1 - a0) * (x / w + .5), v) for v in (y1, y0) for x, z in xs]
    g.mesh(P, [[i, i + 1, m + i + 1, m + i] for i in range(m - 1)], np.array([C(.80, .78, .76, .03)] * m + [C(1, 1, 1, .03)] * m), 20, layer=SIGN, uv=uv, ref=(0, 1.4, -9), vc=True); g.mesh([(w / 2, yb, -.015), (-w / 2, yb, -.015), (-w / 2, yt, -.015), (w / 2, yt, -.015)], [[0, 1, 2, 3]], dim(c, .62), ref=(0, 1.4, 9))
    if lod: g.box((0, h - .1, 0), (w, .1, .08), 0, FLAT, STL); g.box((0, 0, 0), (w, .1, .08), 0, FLAT, STLD); return fin(g)
    g.rbox((0, h - .11, .01), (w, .11, .11), .02, STL, bottom=True); g.rbox((0, 0, .01), (w, .11, .11), .02, STLD); [g.rbox((x, 0, -.06), (.06, h, .07), .012, STLD) for x in (-w / 2 + .03, w / 2 - .03)]
    for i in range(n): [g.box((-w / 2 + w * (i + .5) / n, y, 0), (.03, .03, .014), 0, FLAT, dim(c, 1.15)) for y in (.20, 2.56)]
    for x in (-.9, .9): g.beam((x, 2.0, -.05), (x, .03, -.75), .05, .05, FLAT, STLD); g.box((x, 0, -.72), (.30, .10, .30), 0, FLAT, CONC)
    return fin(g, .3, .75)


# ================================================================ 两轮
def _thin(g, p, R, t, k=11, rim=STL):
    """自行车轮：黑胎三角截面、内面圈色 + 三根贯穿辐条 + 细花鼓"""
    p = np.asarray(p, float); a = np.arange(k) * TAU / k; D = np.stack([0 * a, np.cos(a), np.sin(a)], 1); Q = np.concatenate([p + D * r + X_ * x for r, x in ((R, 0), (R - t * 1.5, t * .9), (R - t * 1.5, -t * .9))])
    g.mesh(Q, [[i * k + j, i * k + (j + 1) % k, (i + 1) % 3 * k + (j + 1) % k, (i + 1) % 3 * k + j] for i in range(3) for j in range(k)], [(RUB, rim, RUB)[i] for i in range(3) for j in range(k)], 40, ref=lambda m: p + (m - p) * (0, 1, 1) / np.linalg.norm((m - p) * (0, 1, 1)) * (R - t))
    for i in range(3):
        b = np.pi * i / 3 + .2; d = V(0, np.cos(b), np.sin(b)); e = np.cross(d, X_); q = [p + d * (R - t) * s1 + e * .006 * s2 for s1, s2 in ((-1, -1), (1, -1), (1, 1), (-1, 1))]; [g.mesh(q, [[0, 1, 2, 3]], STL, ref=p - m) for m in (X_, -X_)]
    g.pipe([p - X_ * .055, p + X_ * .055], .032, STLD, 3, caps=True)


def _wheel(g, p, R, t, k=14, tyre=RUB, rim=STL, sp=4, hub=.045):
    """辐条轮：胎 + 圈合成一圈菱形截面 + 辐条（双面薄片）+ 花鼓；轮轴沿 x"""
    p = np.asarray(p, float); a = np.arange(k) * TAU / k; D = np.stack([0 * a, np.cos(a), np.sin(a)], 1); Q = np.concatenate([p + D * r + X_ * x for r, x in ((R, 0), (R - t * 1.15, t), (R - t * 2.2, 0), (R - t * 1.15, -t))]); F = [[i * k + j, i * k + (j + 1) % k, (i + 1) % 4 * k + (j + 1) % k, (i + 1) % 4 * k + j] for i in range(4) for j in range(k)]
    def ref(m): d = (m - p) * (0, 1, 1); return p + d / np.linalg.norm(d) * (R - t)
    g.mesh(Q, F, [(tyre, rim, rim, tyre)[i] for i in range(4) for j in range(k)], 50, ref=ref)
    for i in range(sp):
        b = np.pi * i / sp + .2; d = V(0, np.cos(b), np.sin(b)); e = np.cross(d, X_); q = [p + d * (R - 2 * t) * s1 + e * .006 * s2 for s1, s2 in ((-1, -1), (1, -1), (1, 1), (-1, 1))]; [g.mesh(q, [[0, 1, 2, 3]], STL, ref=p - m) for m in (X_, -X_)]
    g.pipe([p - X_ * .05, p + X_ * .05], hub, STLD, 5)
    [g.poly(p + X_ * .05 * q, -Z_ * q, Y_, ngon(5, hub), STL) for q in (1, -1)]


def scooter(c=RED):
    """小圆踏板：前护腿板、鼻梁、圆灯车头、平踏板、鼓肚子后身、黑坐垫（f_006 / f_027）"""
    g = K(); H = lift(c, 1.1); D = dim(c, .72); zf, zr, R = .60, -.56, .235; RM = C(.80, .82, .84)
    for z, w in ((zf, .11), (zr, .12)): g.lathe((0, R, z), [(0, -w * .42), (R * .62, -w * .5), (R, -w * .34), (R, w * .34), (R * .62, w * .5), (0, w * .42)], 10, lambda i, j: [RM if j % 2 else dim(RM, .66), dim(RUB, 1.3), RUB, dim(RUB, 1.3), RM if j % 2 else dim(RM, .66)][i], X_, (False, False), crease=35)
    Q = []                                                                                                              # 前挡泥：沿轮子扫一圈的扁壳
    for a in np.radians(np.linspace(-8, 172, 6)): d = V(0, np.sin(a), np.cos(a)); e = .95 if 0 < a < 2.6 else .75; Q.append([V(0, R, zf) + d * (R * 1.02 + q) + X_ * x * e for x, q in ((-.085, -.10), (-.085, 0), (-.045, .05), (.045, .05), (.085, 0), (.085, -.10))])
    g.mesh(np.array(Q).reshape(-1, 3), [[i * 6 + j, i * 6 + j + 1, i * 6 + 7 + j, i * 6 + 6 + j] for i in range(5) for j in range(5)], c, 60, ref=(0, R, zf))
    g.loft([oval((0, y, z), X_, V(0, .25, .97), w, t, 8, 3.2, np.pi / 8) for y, z, w, t in ((.27, .34, .16, .05), (.36, .40, .21, .045), (.62, .40, .225, .04), (.86, .32, .20, .045), (.95, .285, .12, .045))], [c, c, H, H], crease=60)
    g.loft([oval((0, y, z), X_, V(0, .2, .98), w, t, 6, 2.4, np.pi / 6) for y, z, w, t in ((.42, .47, .05, .03), (.55, .47, .065, .05), (.80, .385, .055, .05), (.98, .30, .045, .05))], H, crease=70)
    g.loft([oval((0, 1.02, z), X_, Y_, w, q, 8, 2.3) for z, w, q in ((.16, .06, .04), (.22, .12, .078), (.38, .09, .078))], c, crease=60); g.lathe((0, 1.02, .372), [(.080, 0), (.066, .030), (0, .048)], 10, [STL, C(.98, .95, .84, .25)], Z_, (False, False), crease=25)
    for q in (-1, 1):
        g.pipe([(q * .10, 1.04, .26), (q * .22, 1.06, .22), (q * .33, 1.05, .17)], [.022, .020, .024], [c, DK], 5, caps=True); g.pipe([(q * .19, 1.06, .24), (q * .25, 1.16, .25), (q * .27, 1.22, .22)], .007, STL, 3); g.lathe((q * .28, 1.245, .215), [(.058, 0), (.035, .03)], 8, H, Z_); g.poly((q * .28, 1.245, .213), -X_, Y_, ngon(8, .052), C(.62, .72, .80)); g.lathe((q * .165, .80, .375), [(.028, 0), (0, .03)], 6, C(1, .60, .18, .15), Z_, (False, False))
    g.rbox((0, .215, .10), (.34, .07, .56), .025, c, bottom=True, top=DK); [g.poly((x, .290, .10), X_, -Z_, rect4(.035, .44), C(.32, .32, .35)) for x in (-.10, 0, .10)]
    g.loft([oval((0, y, z), X_, Y_, w, q, 12, 2.7) for z, y, w, q in ((-.10, .50, .12, .21), (-.16, .50, .17, .24), (-.40, .48, .208, .25), (-.68, .525, .165, .185), (-.85, .59, .06, .07))], lambda i, j: H if 1 <= j <= 4 else c, crease=60)     # 后身：前立面陡、肚子鼓、尾巴收
    for q in (-1, 1): g.poly((q * .212, .47, -.42), -Z_ * q, Y_, rr(.20, .10, .045, 2), D); [g.poly((q * .216, .50 - i * .03, -.42), -Z_ * q, Y_, rect4(.13, .012), DK) for i in range(2)]
    g.loft([oval((0, y, z), X_, V(0, 1, -.1), w, q, 8, 2.8) for z, y, w, q in ((-.06, .74, .08, .035), (-.13, .755, .13, .05), (-.42, .755, .15, .055), (-.50, .78, .145, .06), (-.80, .785, .10, .04))], [dim(DK, 1.4), dim(DK, 1.7), dim(DK, 1.3), dim(DK, 1.7)], crease=60)
    g.lathe((0, .60, -.835), [(.06, 0), (.045, .03)], 8, C(.86, .12, .10, .2), -Z_); g.rbox((0, .40, -.80), (.20, .12, .015), .005, WHT); g.art((0, .46, -.8095), -X_, Y_, rect4(.18, .10), "plate_car_1") if has("plate_car_1") else None
    g.lathe((.17, .20, -.42), [(.03, 0), (.05, .04), (.05, .36)], 7, [STLD, STL], V(0, .12, -1)); g.pipe([(-.10, .22, -.12), (-.20, .03, -.17)], .012, DK, 4, caps=True); return fin(g, .16, .72)


def motorcycle(c=C(.16, .30, .52)):
    """复古街车：圆灯、水滴油箱、长坐垫、外露发动机、单侧排气"""
    g = K(); R = .31; zf, zr = .70, -.66; H = lift(c, 1.15); CH = C(.78, .80, .83)
    for z, w in ((zf, .10), (zr, .13)): _wheel(g, (0, R, z), R, w / 2, k=13, sp=4, hub=.07, rim=CH)
    for q in (-1, 1): g.pipe([(q * .085, R, zf), (q * .085, .62, zf - .10), (q * .085, .94, zf - .21)], [.026, .022, .020], [CH, DK], 4); g.pipe([(q * .085, .90, zf - .20), (q * .20, .99, .44), (q * .36, .98, .34)], [.013, .013, .019], [CH, DK], 4, caps=True); g.pipe([(q * .07, R, zr), (q * .12, .72, zr + .16)], [.032, .026], CH, 4); g.pipe([(q * .24, .99, .42), (q * .30, 1.12, .40)], .006, CH, 3); g.lathe((q * .31, 1.16, .385), [(.058, 0), (.045, .025)], 6, DK, Z_); g.poly((q * .31, 1.16, .384), -X_, Y_, ngon(6, .052), C(.60, .70, .78))
    g.lathe((0, .90, .50), [(.04, -.10), (.10, .04), (.085, .06), (0, .084)], 9, [DK, CH, C(.98, .95, .86, .25)], Z_, (True, False), crease=25); g.lathe((0, .965, .46), [(.052, 0), (.052, .05)], 6, DK, V(0, .8, -.6)); g.pipe([(0, .86, .46), (0, .60, .30), (0, .34, .20), (0, .30, -.10)], .028, DK, 3)
    g.loft([oval((0, y, z), X_, Y_, w, q, 8, 2.3) for z, y, w, q in ((.36, .84, .06, .06), (.26, .85, .13, .105), (.04, .83, .145, .115), (-.20, .78, .06, .055))], lambda i, j: H if j in (1, 2) else c, crease=60); g.lathe((0, .945, .12), [(.03, 0), (.03, .02)], 6, CH)
    g.loft([oval((0, y, z), X_, Y_, w, q, 7, 3) for z, y, w, q in ((-.14, .78, .07, .04), (-.22, .79, .12, .055), (-.52, .80, .13, .05), (-.93, .845, .08, .035))], C(.24, .20, .19), crease=60); Q = []
    for a in np.radians(np.linspace(38, 178, 6)): d = V(0, np.sin(a), -np.cos(a)); Q.append([d * (R + .03 + q) + X_ * x for x, q in ((-.08, -.02), (-.05, .025), (.05, .025), (.08, -.02))])
    Q = np.array(Q); F = [[i * 4 + j, i * 4 + j + 1, i * 4 + 5 + j, i * 4 + 4 + j] for i in range(5) for j in range(3)]; g.mesh(Q.reshape(-1, 3) + V(0, R, zr), F, c, 60, ref=(0, R, zr)); g.mesh(Q[1:5].reshape(-1, 3) + V(0, R, zf), F[:9], c, 60, ref=(0, R, zf))
    g.rbox((0, .24, .06), (.24, .20, .36), .01, C(.42, .44, .48)); [g.lathe((.11 * q, .34, -.02), [(.09, 0), (.08, .05)], 8, CH, X_ * q) for q in (1, -1)]
    for i in range(3): g.box((0, .45 + i * .072, .12 + i * .016), (.21, .04, .20), 0, FLAT, C(.46, .48, .52), C(.60, .62, .66))
    g.pipe([(.06, .58, .22), (.10, .50, .34), (.14, .26, .28), (.16, .19, .05), (.17, .22, -.35)], .024, CH, 4); g.lathe((.18, .22, -.32), [(.03, 0), (.05, .06), (.05, .52)], 6, [STLD, CH], V(0, .13, -1)); g.rbox((0, .50, -.24), (.23, .19, .24), .03, c)
    g.lathe((0, .80, -.89), [(.045, .0), (.04, .05)], 7, C(.86, .12, .10, .2), -Z_); g.rbox((0, .55, -.985), (.18, .10, .012), .004, WHT); g.beam((0, .80, -.90), (0, .60, -.975), .05, .02, FLAT, DK); g.pipe([(-.10, .26, -.05), (-.22, .02, -.10)], .013, DK, 3); g.pipe([(0, .30, -.10), (.07, .31, zr)], .03, DK, 4); return fin(g, .16, .74)


def bicycle_a(c=C(.62, .78, .80)):
    """妈妈车：弯梁、前篮、后架、挡泥板"""
    g = K(); R = .33; zf, zr = .56, -.54; D = STL; BR = C(.42, .28, .20); W = C(.70, .52, .34)
    for z in (zf, zr): _thin(g, (0, R, z), R, .024); g.pipe(arc((0, R, z), R + .025, *((35, 150) if z > 0 else (30, 185)), 3 if z > 0 else 4, Z_), .024, c, 3)
    g.pipe([(0, R, zf), (0, .62, .46), (0, .98, .34)], [.013, .018, .016], [D, c], 4); g.pipe([(0, .80, .40), (0, .52, .28), (0, .34, .08), (0, .30, -.08)], .024, c, 3); g.pipe([(0, .62, .45), (0, .42, .24)], .017, c, 3); g.pipe([(0, .28, -.07), (0, .60, -.17), (0, .84, -.24)], [.019, .019, .012], [c, D], 4)
    g.pipe([(0, .29, -.07), (0, R, zr), (0, .60, -.17)], .015, c, 3); g.pipe([(-.27, .98, .12), (-.22, 1.03, .22), (0, .99, .345), (.22, 1.03, .22), (.27, .98, .12)], .014, [BR, D, D, BR], 3, caps=True); g.loft([oval((0, .87 + y, z), X_, Y_, w, q, 5, 2.2) for z, y, w, q in ((-.08, 0, .025, .02), (-.24, .01, .075, .03), (-.40, .03, .075, .03))], BR)
    P = np.array([(x * w, y, .62 + z * d) for y, w, d in ((.60, .14, .10), (.88, .19, .14)) for x, z in ((-1, -1), (1, -1), (1, 1), (-1, 1))]); F = [[i, (i + 1) % 4, 4 + (i + 1) % 4, 4 + i] for i in range(4)]
    for i, f in enumerate(F): g.mesh(P[f], [[0, 1, 2, 3]], W, 10, LATTICE, [(.06, .28), (1.02, .28), (1.06, 0), (.02, 0)], ref=(0, .74, .62))
    g.mesh(P, F, dim(W, .6), 10, ref=lambda m: m * 2 - V(0, m[1], .62)); g.mesh(P[:4] + V(0, .01, 0), [[0, 1, 2, 3]], dim(W, .5), ref=(0, 0, .62)); g.mesh([(sx * a, .885, .62 + sz * b) for a, b in ((.205, .155), (.165, .115)) for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))], F, dim(W, 1.15), ref=(0, -9, .62))
    g.rbox((0, .70, -.60), (.15, .02, .34), .006, D, bottom=False); [g.pipe([(q * .05, .70, -.66), (q * .03, .35, zr)], .009, D, 3) for q in (1, -1)]; g.rbox((0, .52, -.885), (.05, .05, .03), .006, C(.86, .14, .12, .15)); g.poly((.035, .29, -.07), -Z_, Y_, ngon(6, .08), STLD); g.pipe([(.04, .16, .02), (.14, .16, .02)], .022, DK, 3, caps=True); g.pipe([(-.04, .40, -.16), (-.14, .40, -.16)], .022, DK, 3, caps=True); return fin(g, .12, .85)


def bicycle_b(c=C(.95, .75, .12)):
    """黄色运动车（f_031）"""
    g = K(); R = .34; zf, zr = .54, -.50
    for z in (zf, zr): _thin(g, (0, R, z), R, .030, 12, rim=c)
    g.pipe([(0, .88, .34), (0, .70, .40)], .024, c, 4); [g.pipe([(q * .045, .72, .40), (q * .045, R, zf)], .014, c, 4) for q in (-1, 1)]; g.pipe([(0, .76, .375), (0, .29, -.04)], .028, c, 4); g.pipe([(0, .85, .35), (0, .72, -.17)], .019, c, 4); g.pipe([(0, .29, -.04), (0, .78, -.20), (0, .93, -.24)], [.021, .021, .013], [c, STL], 4)
    [g.pipe([(q * .03, .29, -.04), (q * .05, R, zr), (q * .03, .70, -.18)], .012, c, 4) for q in (-1, 1)]; g.pipe([(0, .88, .33), (0, .96, .36)], .017, DK, 5); g.pipe([(-.29, .99, .30), (-.12, .97, .37), (.12, .97, .37), (.29, .99, .30)], .016, [DK, STLD, DK], 3, caps=True); g.loft([oval((0, .95, z), X_, Y_, w, q, 5, 2.2) for z, w, q in ((-.06, .02, .018), (-.24, .055, .028), (-.39, .065, .028))], DK)
    g.lathe((.035, .29, -.04), [(.09, 0), (.09, .012)], 8, STLD, X_); g.beam((.05, .375, -.04), (.04, .375, zr), .008, .014, FLAT, DK); g.beam((.05, .205, -.04), (.04, .295, zr), .008, .014, FLAT, DK); g.beam((.06, .29, -.04), (.07, .13, .02), .018, .012, FLAT, STL); g.box((.11, .12, .02), (.09, .022, .06), 0, FLAT, DK); g.box((-.11, .44, -.10), (.09, .022, .06), 0, FLAT, DK); return fin(g, .12, .85)


def bikerack():
    g = K()
    for x in np.linspace(-1.0, 1.0, 5): g.pipe(np.concatenate([[(x, 0, -.28)], arc((x, .42, -.14), .14, 180, 90, 3, Z_), arc((x, .42, .14), .14, 90, 0, 3, Z_), [(x, 0, .28)]]), .024, STL, 4)
    for z in (-.28, .28): g.rbox((0, 0, z), (2.2, .035, .07), .01, STLD)
    return fin(g, .12, .8)


# ================================================================ 杂物
def trash_bins():
    g = K()
    for i, (c, hole) in enumerate(((C(.22, .52, .36), "o"), (C(.16, .40, .70), "-"), (C(.86, .62, .16), "o"))):
        x = (i - 1) * .56; D = dim(c, .75); g.rbox((x, .05, 0), (.50, .76, .46), .04, c); g.box((x, 0, 0), (.44, .06, .40), 0, FLAT, DK); g.loft([[(x + sx * a, y, sz * b) for sx, sz in ((-1, 1), (1, 1), (1, -1), (-1, -1))] for y, a, b in ((.80, .265, .245), (.86, .265, .245), (.97, .20, .17))], [D, lift(c, 1.12)], (False, True), 30)
        n = V(0, .56, .83) / np.hypot(.56, .83); v = np.cross(n, X_); g.poly(V(x, .915, .2075) + n * .006, X_, v, ngon(10, .05) if hole == "o" else rr(.26, .05, .02, 2), DK); g.plate((x, .58, .23), X_, Y_, rr(.20, .20, .03, 2), .008, WHT, b=0, back=False)
        g.poly((x, .58, .240), X_, Y_, [ngon(10, .065), rect4(.14, .10), np.array([(-.07, -.06), (.07, -.06), (0, .075)])][i], c); g.rbox((x, .14, .23), (.36, .14, .01), .004, D)
    return fin(g, .16)


def trash_net():
    """垃圾集积所：几袋垃圾盖一张绿网（网线贴着袋子的轮廓走），网边有铅坠绳"""
    g = K(); W = C(.86, .88, .90); A = C(.16, .56, .42); t = .010; bags = ((-.42, .02, .31, .27, W), (.10, .12, .34, .30, C(.80, .84, .90)), (.56, -.04, .27, .24, W), (-.10, -.22, .29, .38, C(.88, .86, .82)))
    for i, (x, z, r, q, c) in enumerate(bags): g.lump((x, q * .96, z), (r, q, r * .9), c, 6, 4, i, .08, .60)
    def f(a, b):
        x, z = a * .98, b * .60; y = .03
        for bx, bz, r, q, _ in bags: k = 1 - ((x - bx) / (r * 1.10)) ** 2 - ((z - bz) / (r * 1.0)) ** 2; y = max(y, q * (.96 + 1.06 * np.sqrt(k)) + .02) if k > 0 else max(y, q * 1.1 * max(0, 1 + k * .9))
        return V(x, y, z)
    for ln, n, mk in ((np.linspace(-.86, .86, 8), 7, lambda q, w: f(q, w)), (np.linspace(-.8, .8, 5), 9, lambda q, w: f(w, q))):
        for q in ln: P = np.array([mk(q, w) for w in np.linspace(-1, 1, n + 1)]); T = np.gradient(P, axis=0); O = P - V(0, -.25, 0) - P * (.5, 0, 0); d = np.cross(T, O); d /= np.linalg.norm(d, axis=1)[:, None]; m = len(P); g.mesh(np.concatenate([P - d * t, P + d * t]), [[i, i + 1, m + i + 1, m + i] for i in range(m - 1)], A, 180, ref=(0, -.6, 0))
    g.pipe([(a * 1.0, .035, b * .62) for a, b in ((-1, -1), (0, -1.04), (1, -1), (1, 1), (0, 1.04), (-1, 1))], .022, dim(A, .7), 4, loop=True); return fin(g, .10, .75)


def ac_unit():
    """空调外机：圆边白壳、凹进去的风扇 + 同心网圈、侧格栅、脚架、包扎管；背面 z=0"""
    g = K(); c = C(.90, .90, .87); w, h, d = .88, .62, .32; z0 = .08; zc = z0 + d / 2; zf = z0 + d; g.rbox((0, .08, zc), (w, h, d), .035, c, bottom=True); o = V(-.10, .39, zf); n0 = lambda i: (np.cos(i), np.sin(i))
    g.lathe(o, [(.265, 0), (.262, .016), (.245, .016), (.240, .004)], 16, [dim(c, .85), lift(c, 1.06), dim(c, .6)], Z_, (False, False), crease=20); g.poly(o + Z_ * .004, X_, Y_, ngon(16, .243), C(.20, .22, .25))
    for i in range(4): a = TAU * i / 4 + .4; e = V(*n0(a), 0); f = V(-e[1], e[0], 0); g.mesh([o + Z_ * .007 + e * .05, o + Z_ * .007 + e * .20 - f * .02, o + Z_ * .007 + e * .21 + f * .10, o + Z_ * .007 + e * .06 + f * .05], [[0, 1, 2, 3]], C(.34, .37, .41), ref=o)
    for r in (.15,): g.lathe(o, [(r + .005, .012), (r - .005, .012)], 14, C(.70, .72, .72), Z_, (False, False))
    for i in range(4): a = np.pi * i / 4 + .2; e = V(*n0(a), 0) * .25; f = V(-np.sin(a), np.cos(a), 0) * .004; q = o + Z_ * .016; g.mesh([q - e - f, q + e - f, q + e + f, q - e + f], [[0, 1, 2, 3]], C(.74, .76, .75), ref=o)
    g.lathe(o, [(.045, .016), (.035, .024)], 8, c, Z_); [g.box((.335, .16 + i * .062, zf - .004), (.13, .022, .012), 0, FLAT, dim(c, .62)) for i in range(4)]
    if has("sticker_ac"): g.art((.335, .56, zf + .006), X_, Y_, rr(.12, .12, .01, 1), "sticker_ac")
    else: g.rbox((.335, .50, zf - .002), (.10, .12, .006), .002, YEL)
    [g.poly((-w / 2 - .006, .18 + i * .085, zc), Z_, Y_, rect4(d - .08, .045), dim(c, .50)) for i in range(6)]; [g.rbox((x, 0, zc), (.09, .085, d + .06), .012, STLD) for x in (-.30, .30)]
    g.pipe([(w / 2 - .02, .22, zc), (w / 2 + .07, .22, zc), (w / 2 + .10, .30, zc - .04), (w / 2 + .10, .62, .06), (w / 2 + .10, .86, .05), (w / 2 + .10, .92, -.04)], .032, C(.86, .84, .78), 5); return fin(g, .06, .8)


def busstop_sign():
    g = K(); c = C(.86, .87, .88); O = C(.12, .42, .66); g.lathe((0, 0, 0), [(.26, 0), (.26, .07), (.20, .11), (.04, .12)], 10, [CONC, dim(CONC, 1.08), CONC], caps=(False, False)); g.pipe([(0, .1, 0), (0, 2.75, 0)], .032, c, 8, caps=True)
    for q in (1, -1): g.lathe((0, 2.42, 0), [(.27, 0), (.27, .02), (.20, .0245)], 14, [c, O], Z_ * q, (False, False)); g.poly((0, 2.42, .0245 * q), X_ * q, Y_, ngon(14, .20), WHT); g.poly((0, 2.42, .034 * q), X_ * q, Y_, rect4(.41, .09), C(.86, .20, .16))
    g.plate((0, 1.45, .034), X_, Y_, rr(.50, .75, .03, 2), .035, c, STL, b=.01, name="busstop", box=(.50, .75)); g.rbox((0, .72, .034), (.46, .30, .03), .01, c, bottom=True); g.rbox((0, .75, .06), (.40, .24, .006), .002, C(.95, .94, .88)); [g.poly((0, .79 + i * .045, .070), X_, Y_, rect4(.34, .012), C(.45, .50, .58)) for i in range(4)]
    [g.box((0, y, 0), (.10, .03, .08), 0, FLAT, STLD) for y in (1.10, 1.78)]; return fin(g)


def bus_shelter(lod=0):
    """4 米候车棚：弧顶、细柱、背板（不透明的浅青玻璃）+ 灯箱、木条长椅"""
    g = K(); c = C(.36, .40, .45); L = 4.0; RC = C(.82, .85, .87); xs = (-1.85, 0, 1.85) if not lod else (-1.85, 1.85); [g.solid((x, 0, -.45), (.5, 2.5, .5)) for x in (-1.85, 1.85)]
    for x in xs: g.rbox((x, 0, -.55), (.09, 2.42, .09), .02, c) if not lod else g.box((x, 0, -.55), (.09, 2.4, .09), 0, FLAT, c)
    n = 5 if not lod else 3; z = np.linspace(-.80, .75, n + 1); y = 2.46 + .16 * (1 - (z / .78) ** 2); P = np.array([(q * L / 2, y[i], z[i]) for q in (-1, 1) for i in range(n + 1)]); F = [[i, i + 1, n + 2 + i, n + 1 + i] for i in range(n)]; up = V(0, .05, 0)
    g.mesh(P + up, F, RC, 60, ref=(0, -5, 0)); g.mesh(P, F, dim(RC, .62), 60, ref=(0, 9, 0)); [g.mesh(np.concatenate([P[k:k + n + 1], P[k:k + n + 1] + up]), F, c, 60, ref=(0, 2.5, 0)) for k in (0, n + 1)]; [g.box((0, y[i] - .035, z[i]), (L + .04, .10, .05), 0, FLAT, c, lift(c, 1.15), bottom=True) for i in (0, n)]
    if lod: g.box((0, .25, -.60), (3.7, 1.6, .04), 0, FLAT, C(.66, .74, .76)); g.box((-.2, .42, -.2), (2.4, .05, .4), 0, FLAT, WOODC); return fin(g)
    for x in xs: g.pipe([(x, 2.30, -.50), (x, 2.40, -.10), (x, 2.42, .62)], [.035, .03, .02], c, 3)
    for x0, x1 in ((-1.80, -.05), (.05, 1.80)):
        xm = (x0 + x1) / 2; w = x1 - x0; [g.box((xm, q, -.56), (w, .05, .05), 0, FLAT, c) for q in (.22, 1.95)]; q = np.array([(x0, .27, -.56), (x1, .27, -.56), (x1, 1.95, -.56), (x0, 1.95, -.56)]); gc = np.array([C(.56, .66, .68)] * 2 + [C(.76, .84, .86)] * 2); g.mesh(q, [[0, 1, 2, 3]], gc, vc=True); g.mesh(q - V(0, 0, .02), [[3, 2, 1, 0]], gc, vc=True); [g.poly((xm, 1.07, z_), X_ * q_, Y_, rect4(w, .10), C(.93, .94, .93)) for z_, q_ in ((-.552, 1), (-.588, -1))]
    g.rbox((1.30, .40, -.49), (.94, 1.40, .10), .025, c); g.art((1.30, 1.10, -.436), X_, Y_, rect4(.84, 1.12), "poster_6", e=.25); g.art((-1.30, 1.45, -.53), X_, Y_, rect4(.38, .57), "busstop")
    for i in range(3): g.rbox((-.30, .42, -.33 + i * .13), (2.1, .04, .11), .012, WOODC)
    [g.rbox((x, 0, -.2), (.06, .42, .34), .01, c) for x in (-1.2, .6)]; return fin(g)


def bench_wood():
    """木条长凳（f_005）：暖红木板 + 混凝土口字脚"""
    g = K(); W = C(.72, .36, .22); c = C(.60, .60, .60)
    for i in range(4): g.rbox((0, .43, -.165 + i * .11), (1.8, .05, .098), .012, lift(W, (1, .93, 1.04, .96)[i]), bottom=True)
    for x in (-.72, .72):
        o = V(x, .215, 0); A, B = rr(.44, .43, .05, 1), rr(.30, .29, .04, 1); k = len(A); L = lambda q, t: np.stack([0 * q[:, 0] + x + t, q[:, 1] + .215, q[:, 0]], 1); Q = np.concatenate([L(A, -.035), L(A, .035), L(B, -.035), L(B, .035)]); R = lambda a, b: [[a * k + i, a * k + (i + 1) % k, b * k + (i + 1) % k, b * k + i] for i in range(k)]
        g.mesh(Q, R(0, 1), c, 50, ref=o); g.mesh(Q, R(2, 3), dim(c, .7), 50, ref=lambda m: m * 2 - o); g.mesh(Q, R(0, 2), dim(c, 1.05), 20, ref=o + X_ * 9); g.mesh(Q, R(1, 3), dim(c, 1.05), 20, ref=o - X_ * 9)
    return fin(g, .12)


def stool_red():
    g = K(); R = RED; g.lathe((0, .74, 0), [(.15, 0), (.175, .015), (.175, .04), (.15, .055)], 14, [REDD, R, dim(R, 1.12)], caps=(True, True))
    for i in range(4): a = TAU * (i + .5) / 4; g.pipe([(.11 * np.cos(a), .75, .11 * np.sin(a)), (.21 * np.cos(a), 0, .21 * np.sin(a))], .016, R, 5)
    for y, r in ((.26, .18), (.52, .145)): g.pipe(oval((0, y, 0), X_, Z_, r, r, 10), .011, R, 4, loop=True)
    return fin(g, .1, .8)


def chair_blue():
    g = K(); B = C(.20, .52, .74); S = [(.22, .47, 0), (.20, .445, 0), (0, .435, 0), (-.16, .45, 0), (-.21, .52, 1), (-.24, .68, 1), (-.27, .84, 1)]; xs = (-.21, -.17, 0, .17, .21); up = (.03, 0, -.012, 0, .03); P = np.array([(x * (.92 if b else 1), y + (0 if b else u), z + (u if b else 0)) for z, y, b in S for x, u in zip(xs, up)]); F = [[i * 5 + j, i * 5 + j + 1, i * 5 + 6 + j, i * 5 + 5 + j] for i in range(6) for j in range(4)]
    g.mesh(P, F, B, 60, ref=lambda m: m + V(0, -1, -1)); g.mesh(P - V(0, .012, .012), F, dim(B, .7), 60, ref=lambda m: m + V(0, 1, 1))
    for q in (-1, 1): g.pipe([(q * .21, 0, .22), (q * .18, .43, .17), (q * .18, .43, -.16), (q * .21, 0, -.24)], .012, STL, 5); g.pipe([(q * .16, .42, -.16), (q * .16, .58, -.262), (q * .15, .78, -.295)], .011, STL, 4)
    [g.box((0, .41, z), (.36, .02, .02), 0, FLAT, STL) for z in (.17, -.16)]; return fin(g, .08, .82)


def aboard(i=0):
    """A 字小黑板"""
    g = K(); W = C(.58, .36, .22); a = np.radians(13); h = 1.0
    for q in (1, -1):
        v = V(0, np.cos(a), -q * np.sin(a)); n = V(0, np.sin(a), q * np.cos(a)); u = np.cross(v, n); o = V(0, h / 2 * np.cos(a) + .01, q * (.06 + h / 2 * np.sin(a))); B = np.stack([u, v, n], 1); [g.rbox(o + u * x - v * h / 2, (.05, h, .03), .008, W, R=B) for x in (-.28, .28)]; [g.rbox(o + v * (y - .025), (.52, .05, .03), .008, W, R=B, bottom=True) for y in (-.34, .46)]
        if q > 0: g.art(o + v * .06 + n * .012, u, v, rect4(.54, .78), "menu_%d" % i)
        else: g.poly(o + v * .06 + n * .012, u, v, rect4(.54, .78), C(.20, .24, .23))
    g.rbox((0, 1.0, 0), (.16, .02, .13), .006, STLD, bottom=True); return fin(g, .08, .8)


def flagpole_sakura():
    g = K(); c = C(.90, .90, .88); g.lathe((0, 0, 0), [(.20, 0), (.20, .10), (.16, .15), (.05, .16)], 10, [CONC, dim(CONC, 1.08), CONC], caps=(False, False)); g.pipe([(0, .1, 0), (0, 3.25, 0)], .022, c, 6, caps=True); g.lathe((0, 3.25, 0), [(.018, 0), (.038, .03), (.03, .06), (0, .075)], 8, YEL); [g.pipe([(0, y, 0), (.60, y, 0)], .011, c, 4, caps=True) for y in (3.06, .84)]
    w, h = .54, 2.16; y0 = .87; n = 6; P = np.array([(.04 + w * i, y0 + h * j / n, .045 * np.sin(j * 1.35) * (.3 + i) + .05 * i * (1 - j / n)) for j in range(n + 1) for i in (0, 1)]); a = atlas.rect("banner_sakura"); F = [[2 * j, 2 * j + 1, 2 * j + 3, 2 * j + 2] for j in range(n)]
    for q in (1, -1): g.mesh(P + V(0, 0, .006 * q), F, C(1, 1, 1, .05), 60, atlas.kind("banner_sakura"), [((a[0], a[2])[i if q > 0 else 1 - i], a[3] + (a[1] - a[3]) * j / n) for j in range(n + 1) for i in (0, 1)], ref=lambda m, q=q: m - V(0, 0, q))
    [g.box((.02, y0 + .12 + j * .39, 0), (.06, .02, .035), 0, FLAT, c) for j in range(6)]; return fin(g, .12)


def lantern_string():
    """8 米一串 6 盏粉白灯笼，两端 (±4, 4.2) 各拴在一根细木杆上（SCN-13：原来两头没有东西，整串悬空）；杆脚多埋 0.6 米，坡街上不露空"""
    g = K(); L = 4.0; y = lambda x: 4.2 - .42 * (1 - (x / L) ** 2); g.pipe([(x, y(x), 0) for x in np.linspace(-L, L, 9)], .012, DK, 3); [g.lathe((e, 0, 0), [(.055, -.6), (.05, 4.3), (0, 4.36)], 6, C(.46, .33, .25), crease=45) for e in (-L, L)]; cs = C(.97, .70, .80, .18), C(.96, .93, .92, .18); nm = "lantern_sakura" if has("lantern_sakura") else None; W = C(.22, .15, .15)
    for i, x in enumerate(np.linspace(-3.3, 3.3, 6)):
        c = C(1, 1, 1, .18) if nm else cs[i % 2]; o = V(x, y(x) - .04, 0); g.lathe(o, [(.07, -.47), (.17, -.37), (.17, -.14), (.07, -.04)], 8, c, caps=(False, False), crease=80, name=nm, rot=i * .8); g.mesh(oval(o + V(0, -.475, 0), X_, Z_, .075, .075, 6), [list(range(6))], W, ref=o); g.lathe(o, [(.08, -.055), (0, .0)], 5, W, caps=(False, False)); g.lamps.append((x, y(x) - .28, 0))
    return fin(g, 0)


def mirror():
    """橙杆反光镜：镜面是画出来的浅蓝灰渐变，不反射"""
    g = K(); O = C(.93, .47, .14); g.lathe((0, 0, 0), [(.10, 0), (.10, .03), (.042, .05), (.038, 2.75), (0, 2.78)], 8, O, crease=45); t = V(0, -.10, .995); t /= np.linalg.norm(t); o = V(0, 2.42, .10); k = 18; g.lathe(o - t * .03, [(.10, -.02), (.34, 0), (.40, .03), (.40, .065), (.36, .07)], k, [dim(O, .7), dim(O, .8), O, lift(O, 1.1)], t, (True, False))
    x, y, _ = frame(t); x, y = (x, y) if y[1] > 0 else (-x, -y); ys = np.array([-.365, -.26, -.10, .0, .012, .15, .28, .365]); co = [(.50, .53, .58), (.56, .59, .63), (.64, .68, .72), (.74, .78, .80), (.86, .93, .97), (.74, .86, .95), (.62, .78, .92), (.56, .73, .89)]; P = []; cs = []
    for q, c in zip(ys, co):
        w = np.sqrt(max(0, .366 ** 2 - q * q)); P += [o + x * u * w + y * q + t * (.035 + .045 * (1 - (u * u * w * w + q * q) / .134)) for u in (-1, -.5, .5, 1)]; cs += [C(*c, .45)] * 4
    g.mesh(P, [[i * 4 + j, i * 4 + j + 1, i * 4 + 5 + j, i * 4 + 4 + j] for i in range(len(ys) - 1) for j in range(3)], np.array(cs), 180, ref=o, vc=True); Q = np.concatenate([[o + t * q + (np.cos(a) * x + np.sin(a) * y) * .415 for a in np.radians(np.linspace(20, 160, 8))] for q in (0, .16)]); F = [[i, i + 1, 9 + i, 8 + i] for i in range(7)]; g.mesh(Q, F, O, 90, ref=o); g.mesh(Q - V(0, .006, 0), F, dim(O, .6), 90, ref=lambda m: m * 2 - o)
    g.box((0, 2.30, .03), (.07, .20, .07), 0, FLAT, STLD); g.prism((0, .30, 0), 8, .046, .045, .5, HAZARD, C(1, 1, 1), cap=False); g.U[-1] = g.U[-1] * (.5, .9); return fin(g)


def _sign(g, y, name, shape="o", s=.6, z=.036):
    """标志牌：shape o 圆 / v 倒三角 / d 菱形 / q 方。图里圆牌画在方格里，按形状裁"""
    if shape == "d": P = np.array([(a * s / 2, b * s / 2) for a, b in ((.94, -.06), (.94, .06), (.06, .94), (-.06, .94), (-.94, .06), (-.94, -.06), (-.06, -.94), (.06, -.94))])
    elif shape == "v": P = np.array([(a * s / 2, b * s / 2) for a, b in ((.97, .80), (.90, .88), (-.90, .88), (-.97, .80), (-.06, -.92), (.06, -.92))])
    else: P = ngon(20, s / 2) if shape == "o" else rr(s, s, .05, 2)
    g.plate((0, y, z), X_, Y_, P, .022, WHT, STL, b=.006, name=name, box=(s * 1.02, s * 1.02)); [g.box((0, y + q, z - .02), (.11, .03, .05), 0, FLAT, STLD) for q in (-.08, .06)]
def sign_pole(*items, h=2.9): g = K(); c = C(.78, .80, .82); g.lathe((0, 0, 0), [(.09, 0), (.09, .015), (.034, .03), (.034, h), (0, h + .015)], 8, [STLD, STL, c, c], crease=45); [_sign(g, *q) for q in items]; return fin(g)


def sign_slow(right=False, lod=0):
    """悬臂蓝牌：钢柱 6.2 米 + 两根横管 + 4:3 大牌（牌底 4.5 米）"""
    g = K(); c = C(.66, .69, .73); q = 1 if right else -1; g.solid((0, 0, 0), (.5, 6.2, .5)); X0 = q * 2.55
    g.lathe((0, 0, 0), [(.15, 0), (.12, 6.2)] if lod else [(.26, 0), (.26, .04), (.15, .05), (.155, 1.22), (.135, 1.24), (.12, 6.2)], 6 if lod else 10, c if lod else [STLD, STL, c, dim(c, .8), c])
    for y in (4.95, 5.65): g.pipe([(0, y, 0), (q * 3.35, y, 0)], .05, c, 4 if lod else 6, caps=not lod); g.rbox((0, y - .09, 0), (.36, .18, .36), .03, STLD, bottom=True) if not lod else None
    g.plate((X0, 5.3, .06), X_, Y_, rr(2.13, 1.6, .08, 1 if lod else 2), .04, C(.10, .28, .66), STL, b=.012, name="big_slow", box=(2.13, 1.6))
    if not lod: [g.box((X0 + x, 4.6, .03), (.06, 1.4, .05), 0, FLAT, STLD) for x in (-.7, .7)]; [g.box((.21 * np.cos(a), .04, .21 * np.sin(a)), (.035, .035, .035), 0, FLAT, STL) for a in np.arange(6) * TAU / 6]
    return fin(g)


def _arm3(g, o, q, on, lod):
    """横三灯：圆角灯箱 + 三个遮檐 + 灯面（on 亮的那个，0 绿 1 黄 2 红；红灯靠路心 = 远离杆）"""
    c = C(.24, .25, .28); g.rbox(o + V(0, -.20, 0), (1.22, .40, .16), .10 if not lod else .02, c, bottom=True); col = [(.10, .86, .62), (1, .74, .16), (1, .24, .14)]
    for i in range(3):
        p = o + V((i - 1) * .37 * q, 0, .081); g.lathe(p, [(.145, 0), (0, .012)], 10 if not lod else 6, C(*col[i], .95) if i == on else dim(C(*col[i]), .30), Z_, (False, False))
        if lod: continue
        a = np.radians(np.linspace(-15, 195, 7)); A = np.array([p + V(np.cos(b) * .155, np.sin(b) * .155, 0) for b in a] + [p + V(np.cos(b) * .152, np.sin(b) * .152, .20 * (.35 + .65 * max(0, np.sin(b)))) for b in a]); F = [[j, j + 1, 8 + j, 7 + j] for j in range(6)]; g.mesh(A, F, c, 90, ref=p); g.mesh(A, F, dim(c, .55), 90, ref=lambda m: m * 2 - p)


def signal_arm(on=0, right=False, lod=0):
    g = K(); c = C(.55, .57, .60); q = 1 if right else -1; H = 5.9; g.solid((0, 0, 0), (.5, H, .5)); x1 = q * 3.5; g.lathe((0, 0, 0), [(.12, 0), (.085, H)] if lod else [(.22, 0), (.22, .04), (.125, .05), (.12, 1.0), (.115, 1.01), (.085, H), (0, H + .05)], 6 if lod else 8, c if lod else [STLD, STL, c, dim(c, .75), c, c])
    for y, s in ((5.42, .30), (5.72, .12)): g.pipe([(0, y - s, 0), (q * .5, y - .02, 0), (x1, y, 0)], .038, c, 4 if lod else 5, caps=not lod)
    _arm3(g, V(x1 + q * .25, 5.57, .06), q, on, lod)
    if not lod: g.rbox((0, 2.2, .14), (.28, .44, .16), .025, C(.66, .68, .68), bottom=True); g.pipe([(0, 2.6, .10), (0, 5.2, .12)], .018, STLD, 3); [g.lathe((0, y, 0), [(.125, 0), (.125, .06)], 8, STLD, caps=(False, False)) for y in (2.25, 2.55)]; g.box((x1 - q * 1.3, 4.98, .05), (.72, .24, .03), 0, FLAT, STLD, bottom=True); g.art((x1 - q * 1.3, 5.10, .086), X_, Y_, rect4(.70, .22), "plate_addr_0"); g.box((x1 - q * 1.3, 5.2, .03), (.50, .20, .02), 0, FLAT, STLD)
    return fin(g)


def signal_ped(go=True):
    """行人灯：上红人站、下绿人走 + 黄按钮盒"""
    g = K(); c = C(.55, .57, .60); H = 3.1; b = C(.22, .24, .27); o = V(0, 2.42, .13); z = o[2] + .092; g.lathe((0, 0, 0), [(.12, 0), (.12, .03), (.055, .04), (.05, H), (0, H + .03)], 8, [STLD, STL, c, c]); g.rbox(o + V(0, -.02, 0), (.34, .66, .18), .04, b, bottom=True)
    man = [ngon(8, .032) + (0, .085), [(-.045, -.01), (.045, -.01), (.045, .048), (-.045, .048)], [(-.032, -.115), (-.004, -.115), (-.002, -.01), (-.032, -.01)], [(.004, -.115), (.032, -.115), (.032, -.01), (.002, -.01)]]
    walk = [ngon(8, .032) + (0, .085), [(-.035, -.02), (.028, -.02), (.035, .048), (-.02, .048)], [(-.075, -.105), (-.045, -.115), (.005, -.02), (-.032, -.02)], [(.045, -.115), (.075, -.105), (.030, -.02), (-.004, -.02)], [(.025, .015), (.06, -.018), (.075, -.005), (.03, .045)], [(-.06, -.015), (-.02, .015), (-.02, .045), (-.07, 0)]]
    for y, fig, col, lit in ((.46, man, (1, .30, .20), not go), (.15, walk, (.20, .95, .70), go)):
        p = V(0, o[1] + y, z); g.poly(p, X_, Y_, rr(.26, .26, .02, 1), C(.10, .10, .12)); [g.poly(p + V(0, 0, .006), X_, Y_, f, C(*col, .95) if lit else dim(C(*col), .35)) for f in fig]
        Q = np.array([p + V(*q) for q in ((-.15, -.04, 0), (-.15, .15, 0), (.15, .15, 0), (.15, -.04, 0), (-.15, 0, .10), (-.15, .155, .17), (.15, .155, .17), (.15, 0, .10))]); F = [[i, i + 1, 5 + i, 4 + i] for i in range(3)]; g.mesh(Q, F, b, 10, ref=p); g.mesh(Q, F, dim(b, .6), 10, ref=lambda m: m * 2 - p)
    [g.box((0, y, .05), (.07, .04, .12), 0, FLAT, STLD) for y in (2.48, 2.92)]; g.rbox((0, 1.0, .07), (.15, .26, .09), .025, YEL, bottom=True); g.lathe((0, 1.10, .115), [(.035, 0), (.03, .015)], 10, RED, Z_); g.rbox((0, 1.18, .112), (.11, .05, .006), .002, WHT); return fin(g)


def gantry(lod=0):
    """桁架门架：跨 16、净高 6.5。左单柱、右双肢格构柱，水泥墩；绿牌 + 蓝牌都朝 +z"""
    g = K(); c = C(.74, .76, .78); D = dim(c, .86); X = 8.0; y0, y1 = 6.5, 7.9; zt = .45; B = lambda a, b, w: g.beam(a, b, w, w, FLAT, D, c); posts = ((-X, 0, .21), (X, -.75, .16), (X, .75, .16)); n = 10 if not lod else 5; xs = np.linspace(-X, X, n + 1)
    for x, w, d in ((-X, .9, 1.3), (X, .9, 2.2)): g.solid((x, 0, 0), (w, 1.25, d)); g.solid((x, 0, 0), (.6, y1, .6 if x < 0 else 2.0)); g.rbox((x, 0, 0), (w, .9, d), .05, CONC) if not lod else g.box((x, 0, 0), (w, .9, d), 0, FLAT, CONC)
    for x, z, r in posts: g.lathe((x, .9, z), [(r, 0), (r, y1 - .9)] if lod else [(r + .10, 0), (r + .10, .04), (r, .05), (r * .92, y1 - .78)], 5 if lod else 12, c if lod else [STLD, STL, c])
    if not lod:
        for x, z, r in posts:
            for i in range(4): a = TAU * (i + .5) / 4; d = V(np.cos(a), 0, np.sin(a)); e = np.cross(Y_, d) * .012; q = np.array([V(x, .95, z) + d * r, V(x, .95, z) + d * (r + .12), V(x, 1.25, z) + d * r]); g.mesh(np.concatenate([q + e, q - e]), [[0, 1, 2], [5, 4, 3], [1, 4, 5, 2]], D, 10, ref=V(x, 1.0, z) + d * .05)
        ys = np.linspace(1.25, 6.3, 5)
        for i in range(4): s_ = 1 if i % 2 else -1; g.pipe([(X, ys[i], -.75 * s_), (X, ys[i + 1], .75 * s_)], .055, c, 6); g.pipe([(X, ys[i], -.75), (X, ys[i], .75)], .05, c, 6)
        for y in (y0, y1): B((-X, y, -zt), (-X, y, zt), .10)
        for i in range(n): B((xs[i], y1, zt if i % 2 else -zt), (xs[i + 1], y1, -zt if i % 2 else zt), .06); B((xs[i], y0, -zt if i % 2 else zt), (xs[i + 1], y0, zt if i % 2 else -zt), .06)
        for i in range(1, n): B((xs[i], y1, -zt), (xs[i], y1, zt), .06); B((xs[i], y0, -zt), (xs[i], y0, zt), .06)
    for z in (-zt, zt):
        for y in (y0, y1): B((-X, y, z), (X, y, z), .13)
        for i in range(n):
            B((xs[i], y0 if i % 2 else y1, z), (xs[i + 1], y1 if i % 2 else y0, z), .07)
            if not lod and i < n - 1: B((xs[i + 1], y0, z), (xs[i + 1], y1, z), .06)
    for x, nm, w, h, yc in ((-3.5, "gantry_1", 3.9, 1.95, 7.15), (3.1, "gantry_0", 4.8, 2.4, 7.35)):
        g.plate((x, yc, zt + .16), X_, Y_, rr(w, h, .10, 1 if lod else 2), .06, C(.10, .40, .27) if nm == "gantry_0" else C(.11, .28, .62), STL, b=.015, name=nm, box=(w, h))
        if not lod: [g.box((x + a * w * .32, yc - h / 2 + .1, zt + .115), (.08, h - .2, .09), 0, FLAT, STLD) for a in (-1, 0, 1)]
    return fin(g, .3, .78)


# ================================================================ 地上的
def manhole():
    g = K(); P = ngon(20, .34); g.art((0, .012, 0), X_, -Z_, P, "manhole", (.70, .70), e=0) if has("manhole") else g.poly((0, .012, 0), X_, -Z_, P, C(.46, .47, .50)); g.lathe((0, 0, 0), [(.40, .004), (.39, .013), (.345, .013), (.34, .010)], 20, [C(.50, .51, .55), C(.60, .61, .64), DK], caps=(False, False)); return g


def grate():
    """排水铁篦子 1.0 × 0.4：外框 + 横条，条间真的是深沟"""
    g = K(); c = C(.46, .48, .52); w, d, t = 1.0, .40, .022; g.poly((0, .004, 0), X_, -Z_, rect4(w, d), C(.07, .07, .09)); [g.rbox((0, 0, z), (w, t, .04), .006, c) for z in (-d / 2 + .02, d / 2 - .02)]; [g.box((x, 0, 0), (.04, t, d - .08), 0, FLAT, dim(c, .7), c) for x in (-w / 2 + .02, w / 2 - .02)]
    [g.box((-w / 2 + .075 + i * .0708, 0, 0), (.034, t, d - .08), 0, FLAT, dim(c, .6), c) for i in range(13)]; g.box((0, 0, 0), (w - .08, t + .003, .03), 0, FLAT, c); return g


def speedbump():
    g = K(); n = 10; w = .30; Y, D = C(.93, .76, .16), C(.22, .21, .22); prof = [(-.17, 0), (-.13, .035), (-.06, .052), (.06, .052), (.13, .035), (.17, 0)]; m = len(prof); F = [[j, j + 1, m + j + 1, m + j] for j in range(m - 1)]
    for i in range(n): x0 = -1.5 + i * w; g.mesh([(x, y, -z) for x in (x0, x0 + w - .006) for z, y in prof], F, (Y, D)[i % 2], 40, ref=(x0 + .15, -.3, 0))
    for q, c in ((-1, D), (1, Y)): g.mesh([(q * 1.5, y, z) for z, y in prof] + [(q * 1.59, 0, z * .6) for z, y in prof], F, c, 60, ref=(0, -.1, 0))
    [g.lathe((-1.5 + i * w + .15, .050, 0), [(.022, 0), (.018, .008)], 6, STL) for i in range(1, 10, 3)]; return fin(g, .04, .7)


def planks():
    """木托盘堆（4 层，错开一点）+ 斜靠的两块板"""
    g = K(); rng = np.random.default_rng(5); W = C(.74, .56, .38)
    for k in range(4):
        o = K(); [o.box((x, 0, 0), (.09, .10, .98), 0, WOOD, dim(W, .55), dim(W, .72)) for x in (-.44, 0, .44)]
        for i in range(6): o.box((0, .10, -.42 + i * .168), (1.08, .026, .115), 0, WOOD, dim(W, rng.uniform(.80, .95)), dim(W, rng.uniform(.95, 1.12)))
        g.add(o, (rng.uniform(-.03, .03), k * .128, rng.uniform(-.03, .03)), rng.uniform(-.06, .06))
    for i, x in enumerate((-.22, .18)): g.beam((x, .02, .80), (x + .05, 1.15, .42), .16, .03, WOOD, dim(W, (.9, 1.05)[i]))
    return fin(g, .10, .8)


def crates():
    """啤酒箱：黄 / 红塑料周转箱，上口露瓶盖"""
    g = K()
    def one(p, yaw, c, full):
        o = K(); w, h, d = .46, .32, .35; D = dim(c, .62); o.rbox((0, 0, 0), (w, h, d), .02, c, top=C(.10, .09, .09)); [o.rbox((0, y, 0), (w + .03, .045, d + .03), .01, lift(c, 1.08), top=C(.12, .10, .10) if y > 0 else None) for y in (0, h - .045)]
        for q in (1, -1): o.poly((0, .20, q * (d / 2 + .003)), X_ * q, Y_, rr(.20, .065, .03, 2), DK); o.poly((0, .095, q * (d / 2 + .003)), X_ * q, Y_, rect4(.34, .075), CRM if full else D)
        if full: [o.lathe((-.165 + i * .11, h - .03, -.105 + j * .105), [(.028, 0), (.015, .075)], 4, C(.36, .20, .11), caps=(False, False)) or o.poly((-.165 + i * .11, h + .046, -.105 + j * .105), X_, -Z_, rect4(.034, .034), YEL if (i + j) % 3 else RED) for i in range(4) for j in range(3)]
        g.add(o, p, yaw)
    one((-.24, 0, 0), .03, C(.93, .70, .14), False); one((.26, 0, .02), -.05, C(.80, .20, .15), False); one((-.21, .335, 0), -.04, C(.93, .70, .14), True); return fin(g, .12, .78)


def parcels():
    g = K()
    for (x, y, z), (w, h, d), a, k in (((-.22, 0, 0), (.52, .36, .40), .1, 1.0), ((.34, 0, .05), (.40, .46, .36), -.22, .93), ((-.20, .365, -.02), (.38, .26, .30), -.18, 1.06), ((.10, 0, .42), (.34, .20, .26), .5, 1.02), ((.36, .465, .05), (.26, .17, .22), .3, .97)):
        c = dim(C(.80, .61, .42), k); T = C(.88, .78, .58); o = K(); o.rbox((0, 0, 0), (w, h, d), .010, c, hi=1.15); o.poly((0, h + .004, 0), X_, -Z_, rect4(w, .055), T); [o.poly((q * (w / 2 + .004), h - .05, 0), -Z_ * q, Y_, rect4(.055, .10), T) for q in (1, -1)]
        o.poly((w * .18, h * .45, d / 2 + .003), X_, Y_, rect4(w * .36, h * .36), C(.95, .95, .92)); [o.poly((w * .18, h * (.38 + .08 * i), d / 2 + .006), X_, Y_, rect4(w * .24, .010), C(.35, .36, .42)) for i in range(3)]; g.add(o, (x, y, z), a)
    return fin(g, .12, .75)


def umbrella_stand():
    g = K(); c = STLD; e = V(1, 0, .3) / np.hypot(1, .3)
    for y in (.10, .50): g.pipe([(-.26, y, -.13), (.26, y, -.13), (.26, y, .13), (-.26, y, .13)], .011, c, 4, loop=True)
    [g.pipe([(x, 0, z), (x, .52, z)], .011, c, 4) for x in (-.26, .26) for z in (-.13, .13)]; g.box((0, .02, 0), (.52, .03, .26), 0, FLAT, dim(c, .7))
    for x, z, t, u in ((-.17, .02, (.10, .05), C(.20, .42, .72)), (-.04, -.04, (-.06, .06), C(.93, .94, .95)), (.09, .05, (.08, -.05), C(.84, .24, .22)), (.18, -.03, (.02, .08), C(.95, .78, .24))):
        a = V(x, .05, z); d = V(t[0], 1, t[1]); d /= np.linalg.norm(d); g.lathe(a, [(.028, .08), (.046, .56), (.020, .64), (.008, .66), (.008, .74)], 6, lambda i, j: dim(u, 1 if j % 2 else .78) if i < 2 else STL, d, (False, False), crease=20); h = a + d * .74; g.pipe([h, h + d * .06, h + d * .08 + e * .03, h + d * .035 + e * .058], .011, WOODD, 3)
    return fin(g, .1, .8)


# ================================================================ 四轮
def car(sp, c, lod=0):
    """按参数出一台车。车身 = 沿车长的截面网格（轮拱、门缝直接切在网格里），座舱 = 八边形底放样 + 内凹车窗。车头朝 +z"""
    g = K(); L, W, H = sp["L"], sp["W"], sp["H"]; hl, hw = L / 2, W / 2; R, Ra = sp["R"], sp["R"] + .055; zf, zr = sp["zf"], sp["zr"]; top = lambda z: np.interp(z, [q[0] for q in sp["top"]], [q[1] for q in sp["top"]]); sill = sp.get("sill", .24); rd = sp.get("round", 1.0); c = np.asarray(c, float); low = sp.get("low", dim(c, .90)); D = dim(c, .30); HI = np.clip(dim(c, 1.07), 0, .97); HI[3] = 1
    wf = lambda z: hw * np.interp(abs(z), [0, hl - .55 * rd, hl - .22 * rd, hl - .07 * rd, hl], [1, .995, .965, .90, .80]); na = 5 if not lod else 3
    st = [(z, 0) for z in ((hl, hl - .07 * rd, hl - .22 * rd, -hl + .22 * rd, -hl + .07 * rd, -hl) if not lod else (hl, hl - .12 * rd, -hl + .12 * rd, -hl))]
    for zc in (zf, zr): st += [(zc + Ra * np.cos(a), 0) for a in np.linspace(0, np.pi, na)]
    st += [(z, 0) for z, _ in sp["top"][1:-1] if min(abs(z - q[0]) for q in st) > .09]; st.sort(key=lambda q: -q[0]); Z = [q[0] for q in st]; n = len(Z)
    def ring(z):
        dz = min(abs(z - zf), abs(z - zr)); y0 = R + np.sqrt(max(0, Ra ** 2 - dz ** 2)) if dz < Ra - 1e-4 else sill + .10 * np.clip((abs(z) - hl + .25) / .25, 0, 1); t = top(z); y2 = t - .055; y1 = max(sill + (y2 - sill) * .52, y0 + .03); w = wf(z); return [(w * .955, y0), (w, y1), (w * .978, y2), (w * .935, t)]
    P = np.array([(q * x, y, z) for z in Z for q in (1, -1) for x, y in ring(z)]); I = lambda i, q, j: i * 8 + q * 4 + j; F = []; cs = []; g0, g1 = sp["green"]
    for i in range(n - 1):
        for q in (0, 1):
            for j in range(3): F.append([I(i, q, j), I(i, q, j + 1), I(i + 1, q, j + 1), I(i + 1, q, j)]); cs.append(D if st[i][1] else [low, c, HI][j])
        if not (g1 + .04 < (Z[i] + Z[i + 1]) / 2 < g0 - .04): F.append([I(i, 0, 3), I(i + 1, 0, 3), I(i + 1, 1, 3), I(i, 1, 3)]); cs.append(D if st[i][1] else HI)
    for i in (0, n - 1):
        for j in range(3): F.append([I(i, 0, j), I(i, 0, j + 1), I(i, 1, j + 1), I(i, 1, j)]); cs.append([low, c, HI][j])
    g.mesh(P, F, cs, 44, ref=lambda m: V(0, min(m[1], .55), np.clip(m[2], -hl + .3, hl - .3)))
    hc = sp.get("hub", C(.76, .78, .80))
    for q in (-1, 1):                                                                                                   # 轮拱里黑、车底黑、轮子
        g.mesh([(q * hw * .80, y, z) for y, z in ((.20, hl - .3), (.20, -hl + .3), (.72, -hl + .3), (.72, hl - .3))], [[0, 1, 2, 3]], C(.07, .07, .09), ref=(0, .4, 0))
        for zc in (zf, zr):
            if lod: g.lathe((q * (hw - .19), R, zc), [(R, 0), (R, .15), (0, .17)], 6, [RUB, dim(hc, .75)], X_ * q, (False, False), crease=35); continue
            g.lathe((q * (hw - .19), R, zc), [(R, 0), (R, .135), (R * .66, .165), (0, .150)], 10, lambda i, j: [RUB, dim(RUB, 1.3), hc if j % 2 else dim(hc, .50)][i], X_ * q, (True, False), crease=35)
    # 座舱：底、檐口、顶三圈八边形
    rc = np.asarray(sp.get("roof", c), float); pc = np.asarray(sp.get("pillar", rc), float); wb = hw * .93; wt = wb - sp.get("tumble", .13); t0, t1 = sp["rt"]; ro = lambda m: V(0, .9, np.clip(m[2], t1 + .2, t0 - .2))
    oc = lambda w, a, b, y, e: np.array([(w, y(a - e), a - e), (w - e, y(a), a), (-w + e, y(a), a), (-w, y(a - e), a - e), (-w, y(b + e), b + e), (-w + e, y(b), b), (w - e, y(b), b), (w, y(b + e), b + e)]); B0 = oc(wb, g0, g1, lambda z: top(z) - .012, .09); B1 = oc(wt, t0, t1, lambda z: H - .06, .075); B2 = oc(wt - .09, t0 - .10, t1 + .09, lambda z: H - .012, .08)
    g.mesh(np.concatenate([B0, B1, B2]), [[8 + i, 8 + (i + 1) % 8, 16 + (i + 1) % 8, 16 + i] for i in range(8)] + [list(range(16, 24))], [np.clip(dim(rc, 1.03), 0, 1)] * 9, 60, ref=ro)
    g.mesh(np.concatenate([B0, B1]), [[i, (i + 1) % 8, 8 + (i + 1) % 8, 8 + i] for i in (0, 2, 4, 6)], pc, 10, ref=ro)
    def seats(a, b, c_, d, k):                                                                                          # 玻璃后面的头枕和遮阳带：贴在玻璃上的两档深浅
        a, b, c_, d = (np.asarray(q, float) for q in (a, b, c_, d)); m = np.cross(b - a, d - a); m /= np.linalg.norm(m); u = b - a; W_ = np.linalg.norm(u); u /= W_; v = d - a; v = v - u * (v @ u); H_ = np.linalg.norm(v); v /= H_; o = (a + b + c_ + d) / 4 - m * .012
        for x in k: g.poly(o + u * x * W_ - v * H_ * .16, u, v, np.array([(-.15, -H_ * .18), (.15, -H_ * .18), (.15, H_ * .04), (.08, H_ * .26), (-.08, H_ * .26), (-.15, H_ * .04)]), C(.08, .10, .14))
    if not lod: seats(B0[2], B0[1], B1[1], B1[2], (-.21, .21)); seats(B0[6], B0[5], B1[5], B1[6], (-.22, .22))
    g.panel([B0[2], B0[1], B1[1], B1[2]], (.035, .035, .05, .05), pc, lod=lod); g.panel([B0[6], B0[5], B1[5], B1[6]], sp.get("rearm", (.06, .06, .10, .05)), pc, lod=lod); cut = sp["win"]
    for q in (1, -1):
        a0, a1, b0, b1 = (B0[7], B0[0], B1[0], B1[7]) if q > 0 else (B0[4], B0[3], B1[3], B1[4])                            # 后下、前下、前上、后上
        for i in range(len(cut) - 1):
            p0, p1 = lerp(a0, a1, cut[i]), lerp(b1, b0, cut[i]); r0, r1 = lerp(a0, a1, cut[i + 1]), lerp(b1, b0, cut[i + 1]); y_ = [r0, p0, p1, r1] if q > 0 else [p0, r0, r1, p1]
            if i in sp.get("blind", ()): g.mesh(y_, [[0, 1, 2, 3]], pc, ref=ro)
            else: g.panel(y_, (.030, .030, .030, .040), dim(DK, 1.3), lod=1)
    # 灯、格栅、保险杠、牌、镜、把手
    ty = sp["lampy"]; ya = sp.get("tail", ty); X0 = hw * .80; ZF = hl + .004; bump = np.asarray(sp.get("bumper", C(.17, .17, .20)), float); lampw = C(.96, .96, .92, .18); redl = C(.84, .14, .12, .12); amb = C(.96, .56, .14, .08); lw, lh = sp.get("ls", (.30, .17)); tw, th = sp.get("ts", (.30, .17)); yb = sp.get("by", .42); bh = sp.get("bh", .17)
    if lod:
        for q in (-1, 1): g.poly((q * hw * .58, ty, ZF + .02), X_, Y_, rect4(.28, .16), lampw); g.poly((q * (X0 - tw / 2), ya, -ZF - .02), -X_, Y_, rect4(tw, th), redl)
        g.box((0, yb - bh / 2, 0), (W * .84, bh, L + .10), 0, FLAT, bump); return fin(g, .3, .72)
    for q in (-1, 1):
        if sp.get("eye") == "o": g.lathe((q * hw * .60, ty, ZF - .05), [(.115, 0), (.115, .075), (.092, .085), (0, .112)], 9, [STL, STL, lampw], Z_, (False, False), crease=25)
        else: g.plate((q * hw * .58, ty, ZF - .02), X_, Y_, rr(lw, lh, .03, 1), .035, lampw, STLD, b=0, back=False); g.poly((q * hw * .855, ty, ZF - .012), V(.94, 0, -.34 * q), Y_, rect4(.09, lh), amb)
        wide = tw > th; g.plate((q * (X0 - tw / 2), ya, -ZF + .02), -X_, Y_, rect4(tw, th), .035, redl, STLD, b=0, back=False); g.poly((q * (X0 - (tw * .72 if wide else tw / 2)), ya - (0 if wide else th * .3), -ZF - .022), -X_, Y_, rect4(tw * .26, th * .7) if wide else rect4(tw * .7, th * .24), amb)
        mz = g0 - .12; my = top(mz) + .09; g.rbox((q * (hw + .06), my - .05, mz), (.17, .12, .10), .035, sp.get("mirror", DK)); g.poly((q * (hw + .06), my + .01, mz - .053), -X_, Y_, rect4(.12, .085), C(.60, .70, .78))
        for z in sp["handle"]: g.poly((q * (wf(z) * .99 + .010), top(z) - .13, z), -Z_ * q, Y_, rect4(.15, .030), sp.get("hc", DK))
        for z in sp["doors"]: y = [sill, sill + (top(z) - .055 - sill) * .52, top(z) - .05]; w = wf(z); x = [w * .955, w, w * .978]; g.mesh([(q * (a + .005), b, z + e) for e in (-.007, .007) for a, b in zip(x, y)], [[i, i + 1, 4 + i, 3 + i] for i in range(2)], D, 60, ref=(0, .6, z))
        if hl - g0 > .5:                                                                                                # 机盖两条缝
            zs = [g0 + .02] + [z for z, _ in reversed(sp["top"]) if g0 + .1 < z < hl - .1][::-1] + [hl - .10]; m = len(zs); g.mesh([(q * wf(z) * .80 + e, top(z) + .006, z) for e in (-.007, .007) for z in zs], [[i, i + 1, m + i + 1, m + i] for i in range(m - 1)], D, 60, ref=(0, 0, 1))
    gw, gh, gy = sp.get("grille", (.62, .14, ty)); g.plate((0, gy, ZF - .02), X_, Y_, rect4(gw, gh), .03, DK, STLD, b=0, back=False); [g.poly((0, gy - gh / 2 + gh * (i + 1) / 3, ZF + .016), X_, Y_, rect4(gw - .05, .014), STLD) for i in range(2)]
    for s_ in (1, -1):                                                                                                  # 保险杠：跟着车头弧线包过来
        e0 = min(hl - .10 * rd - .02, max(hl - .42, (zf if s_ > 0 else -zr) + Ra + .02)); zz = [e0, hl - .10 * rd, hl + .045, hl + .045, hl - .10 * rd, e0]; xx = [hw * 1.005, hw * .985, hw * .80, -hw * .80, -hw * .985, -hw * 1.005]; Pb = np.array([(x, yb + y, s_ * z) for y in (-bh / 2, bh / 2) for x, z in zip(xx, zz)] + [(x * .93, yb + bh / 2 + .02, s_ * (z - .06)) for x, z in zip(xx, zz)])
        g.mesh(Pb, [[j, j + 1, 7 + j, 6 + j] for j in range(5)] + [[6 + j, 7 + j, 13 + j, 12 + j] for j in range(5)], [bump] * 5 + [np.clip(dim(bump, 1.35 if bump[0] < .5 else 1.05), 0, 1)] * 5, 50, ref=lambda m, s_=s_: V(0, yb - .05, s_ * (hl - .4)))
        g.plate((0, yb + sp.get("py", 0.0), s_ * (hl + .04)), X_ * s_, Y_, rect4(.36, .18), .02, WHT, STLD, b=0, back=False, name=sp.get("plate", "plate_car_0") if has("plate_car_0") else None)
    g.poly((0, top(g0) + .012, g0 + .035), X_, V(0, .25, -.97), rect4(W * .72, .07), DK)
    g.poly((0, yb - bh * .30, hl + .050), X_, Y_, rect4(.80, bh * .26), dim(bump, .45))
    if sp.get("belt") is not None:                                                                                        # 腰线饰条 / 色带：贴着车身走
        y, h_, bc = sp["belt"]; za, zb = zf - Ra - .03, zr + Ra + .03
        for q in (1, -1): g.poly((q * (hw + .006), y, (za + zb) / 2), -Z_ * q, Y_, rect4(za - zb, h_), bc)
    return fin(g, .32, .72)


SP = {  # L 长 W 宽 H 高 R 轮半径 zf/zr 轴位；top 下车身上沿轮廓 [(z, y)]（z 从后到前）；green 座舱底前后；rt 车顶前后；win 侧窗分格 0~1（从后到前）；doors 门缝
    "sedan": dict(L=4.30, W=1.70, H=1.42, R=.30, zf=1.30, zr=-1.25, top=[(-2.15, .90), (-1.95, .95), (-1.35, .97), (.70, .92), (1.95, .84), (2.15, .79)], green=(.82, -1.45), rt=(.18, -.98), win=(0, .16, .56, 1), blind=(0,), doors=(.80, -.12, -.98), handle=(.02, -.84), lampy=.66, ls=(.32, .18), ts=(.36, .18), tail=.74, grille=(.66, .15, .66), tumble=.15, round=.55, by=.42, bh=.16, belt=(.60, .035, DK), hub=C(.66, .68, .72)),
    "taxi": dict(L=4.60, W=1.72, H=1.50, R=.31, zf=1.40, zr=-1.33, top=[(-2.30, .92), (-2.10, .99), (-1.55, 1.0), (.72, .95), (2.05, .86), (2.30, .78)], green=(.85, -1.60), rt=(.12, -1.10), win=(0, .14, .56, 1), blind=(0,), doors=(.80, -.15, -1.05), handle=(0, -.90), lampy=.68, ls=(.34, .17), ts=(.20, .26), tail=.76, grille=(.64, .16, .68), tumble=.15, round=.8, by=.43, bh=.19, belt=(.70, .12, C(.16, .42, .33)), hub=C(.80, .82, .84), plate="plate_car_2"),
    "kei": dict(L=3.36, W=1.50, H=1.62, R=.285, zf=1.16, zr=-1.14, top=[(-1.68, .92), (-1.50, .97), (.80, .95), (1.02, .93), (1.50, .84), (1.68, .74)], green=(1.00, -1.60), rt=(.52, -1.42), win=(0, .20, .60, 1), blind=(0,), doors=(.84, -.10, -.80), handle=(.04, -.68), lampy=.68, eye="o", ts=(.12, .26), tail=.80, grille=(.50, .09, .66), tumble=.10, round=1.15, by=.39, bh=.17, py=.03, sill=.22, hc=STL, rearm=(.07, .07, .07, .05), hub=WHT, plate="plate_car_1"),
    "van": dict(L=3.60, W=1.56, H=1.92, R=.29, zf=1.22, zr=-1.14, top=[(-1.80, 1.0), (-1.66, 1.02), (1.24, 1.02), (1.56, .98), (1.80, .78)], green=(1.56, -1.76), rt=(1.02, -1.70), win=(0, .34, .68, 1), blind=(0,), doors=(1.02, .16, -.92), handle=(.28, .02), lampy=.64, ls=(.28, .20), ts=(.11, .40), tail=.82, grille=(.56, .09, .56), tumble=.07, round=.7, by=.38, bh=.20, sill=.22, bumper=C(.40, .42, .46), rearm=(.09, .09, .12, .10), plate="plate_car_3")}


def delivery_van(lod=0): return car(SP["van"], C(.90, .91, .92), lod)
def kei(c, roof=None, lod=0): return car({**SP["kei"], "bumper": c, **({} if roof is None else {"roof": roof})}, c, lod)
def sedan_old(c=C(.90, .36, .15), lod=0): return car(SP["sedan"], c, lod)
def taxi(lod=0):
    g = car(SP["taxi"], C(.95, .74, .16), lod); o = K(); o.rbox((0, 0, 0), (.46, .13, .15), .04, C(.94, .95, .92, .45)); o.rbox((0, -.02, 0), (.52, .03, .20), .01, DK)
    if not lod: [o.poly((0, .065, q * .0765), X_ * q, Y_, rr(.34, .05, .02, 1), C(.16, .46, .36)) for q in (1, -1)]
    g.add(o, (0, 1.49, -.30)); return g


# ================================================================ 目录
def _build():
    LOD = lambda f, *a: (f(*a), f(*a, lod=1)); ONE = lambda g: (g, None); W = C(.93, .92, .90); t = {}
    for k in ("red", "blue", "white"): t["vending_" + k] = LOD(vending, k)
    t.update(hydrant=ONE(hydrant()), postbox=LOD(postbox), postbox_round=ONE(postbox_round()), mailbox_post=ONE(mailbox_post()), streetlamp=LOD(streetlamp), roadlamp=LOD(roadlamp), epole=LOD(epole), epole_b=LOD(epole, False),
        guard_green=LOD(guard_green), guard_green_end=LOD(guard_green_end), guard_wg=LOD(guard_wg), guard_rw=LOD(guard_rw), bollard=ONE(bollard()), cone=ONE(cone()), cone_bar=ONE(cone_bar()), barrier_yellow=LOD(barrier_yellow, 0), barrier_yellow_b=LOD(barrier_yellow, 1),
        scooter_red=ONE(scooter()), scooter_mint=ONE(scooter(C(.56, .78, .72))), motorcycle=ONE(motorcycle()), bicycle_a=ONE(bicycle_a()), bicycle_b=ONE(bicycle_b()), bikerack=ONE(bikerack()), trash_bins=ONE(trash_bins()), trash_net=ONE(trash_net()), ac_unit=ONE(ac_unit()), ubox_grey=LOD(ubox_grey), ubox_cab=LOD(ubox_cab), meterbox=ONE(meterbox()), locker=LOD(locker),
        busstop_sign=ONE(busstop_sign()), bus_shelter=LOD(bus_shelter), bench_wood=ONE(bench_wood()), stool_red=ONE(stool_red()), chair_blue=ONE(chair_blue()), aboard=ONE(aboard(0)), aboard_b=ONE(aboard(2)), flagpole_sakura=ONE(flagpole_sakura()), lantern_string=ONE(lantern_string()), mirror=ONE(mirror()),
        sign_pole_50=ONE(sign_pole((2.55, "rs_50", "o", .60), (1.95, "rs_nobike", "q", .52))), sign_pole_stop=ONE(sign_pole((2.45, "rs_stop", "v", .84))), sign_pole_curve=ONE(sign_pole((2.45, "rs_curve", "d", 1.02))), sign_pole_cross=ONE(sign_pole((2.45, "rs_cross", "q", .66))), sign_pole_parking=ONE(sign_pole((2.50, "rs_parking", "q", .60))), sign_pole_noentry=ONE(sign_pole((2.60, "rs_noentry", "o", .62), (1.95, "rs_cross", "q", .56))), sign_pole_30=ONE(sign_pole((2.50, "rs_30", "o", .60), (1.92, "rs_school", "q", .48))),
        sign_slow=LOD(sign_slow), sign_slow_r=LOD(sign_slow, True), gantry=LOD(gantry), signal_arm=LOD(signal_arm, 0), signal_arm_red=LOD(signal_arm, 2), signal_arm_r=LOD(signal_arm, 0, True), signal_ped=ONE(signal_ped()), signal_ped_red=ONE(signal_ped(False)),
        manhole=ONE(manhole()), grate=ONE(grate()), speedbump=ONE(speedbump()), planks=ONE(planks()), crates=ONE(crates()), parcels=ONE(parcels()), umbrella_stand=ONE(umbrella_stand()),
        delivery_van=LOD(delivery_van), kei_car_a=LOD(kei, C(.94, .85, .62), W), kei_car_b=LOD(kei, C(.58, .80, .73), W), kei_car_c=LOD(kei, C(.91, .92, .93)), sedan_old=LOD(sedan_old), sedan_blue=LOD(sedan_old, C(.52, .62, .74)), taxi=LOD(taxi))
    for k, (g, f) in t.items():
        q = SP.get({"sedan_old": "sedan", "sedan_blue": "sedan", "delivery_van": "van", "taxi": "taxi"}.get(k, "kei" if k.startswith("kei_") else ""))
        if q: g.solid((0, 0, 0), (q["W"], max(1.3, q["H"] - .05), q["L"]))
    return {k: {"g": g, "far": f, "r": float(round(np.linalg.norm(g.arrays()[0], axis=1).max(), 2))} for k, (g, f) in t.items()}


CATALOG = _build()

if __name__ == "__main__":
    for k, v in CATALOG.items(): print("%-18s %5d  far %4s  r %5.2f  solids %d  marks %d" % (k, tris(v["g"]), tris(v["far"]) if v["far"] else "-", v["r"], len(v["g"].solids), len(v["g"].marks)))
