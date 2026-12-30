"""离线拼装器：和 scripts/city_ext/ce_mesh.gd 同一套贴图层（ce_surf / ce_signs），输出游戏直接能塞进 ArrayMesh 的数组。
   顶点：位置、法线、UV、层号（UV2.x）、颜色 RGBA8（CUSTOM0，a < 1 = 自发光份额）。"""
import numpy as np
PAVER, HERRING, ASPHALT, TILE_W, BRICK, CONCRETE, WOOD, KAWARA, GRAVEL, GRASS, STONE, STUCCO, WIN_HOME, WIN_OFFICE, SHOP, SHUTTER, METAL, CAFE, MOSAIC, SHOJI = range(20)
FLAT, SIGN, SIGN2, HAZARD, TACTILE, TRACK, STRIPE = -1, 100, 101, 31, 32, 33, 34
SPAN = [4, 2, 4, 3, 2, 4, 2, 2, 4, 4, 3, 4, 1, 1, 1, 1, 2, 1, 2, 1]
span = lambda l: SPAN[int(l)] if 0 <= l < 20 else 1.0
V = lambda *a: np.array(a, float)


def C(r, g, b, e=0.0): return np.array([r, g, b, 1 - e], float)
def dim(c, k): c = np.array(c, float); c[..., :3] *= k; return c


class G:
    """over = 1 / 2：这之后画的面是贴在别的面上的薄面（车道线、停止线、砖带），着色器按距离把它往镜头拉一点（co_surf / co_road 的 UV2.y），
       远处深度分不开也不闪；层号里先记成 +1000 × 级别，烘焙写盘时拆成 UV2.y = -级别（SCN-11）"""
    def __init__(s): s.P = []; s.Nn = []; s.U = []; s.L = []; s.C = []; s.I = []; s.n = 0; s.over = 0

    def quads(s, a, b, c, d, n, layer, ua, ub, uc, ud, lo, hi=None):
        a = np.atleast_2d(np.asarray(a, float)); k = len(a); f = lambda v, w: np.broadcast_to(np.asarray(v, float), (k, w))
        b, c, d, n = f(b, 3), f(c, 3), f(d, 3), f(n, 3); hi = lo if hi is None else hi
        P = np.stack([a, b, c, d], 1).reshape(-1, 3); s.P.append(P); s.Nn.append(np.repeat(n, 4, 0))
        s.U.append(np.stack([f(ua, 2), f(ub, 2), f(uc, 2), f(ud, 2)], 1).reshape(-1, 2)); s.L.append(np.repeat(np.broadcast_to(np.asarray(layer, float), (k,)), 4) + 1000.0 * s.over)
        s.C.append(np.stack([f(lo, 4), f(lo, 4), f(hi, 4), f(hi, 4)], 1).reshape(-1, 4))
        w = (np.cross(c - a, d - b) * n).sum(1) > 0; o = np.where(w[:, None], [[0, 2, 1, 0, 3, 2]], [[0, 1, 2, 0, 2, 3]]); s.I.append((o + (s.n + 4 * np.arange(k))[:, None]).ravel()); s.n += 4 * k

    def face(s, o, u, w, h, n, layer, lo, hi=None):
        o, u = np.asarray(o, float), np.asarray(u, float); k = 1 / span(layer); u0 = o @ u * k; v0 = -o[1] * k; up = V(0, h, 0)
        s.quads(o, o + u * w, o + u * w + up, o + up, n, layer, (u0, v0), (u0 + w * k, v0), (u0 + w * k, v0 - h * k), (u0, v0 - h * k), lo, hi)

    def pane(s, o, u, w, h, n, layer, c, rep=1.0):
        o, u = np.asarray(o, float), np.asarray(u, float); up = V(0, h, 0); s.quads(o, o + u * w, o + u * w + up, o + up, n, layer, (0, 1), (rep, 1), (rep, 0), (0, 0), c)

    def sign(s, o, u, w, h, n, kind, i, c=C(1, 1, 1, .1)):
        if kind == 0: r = (i % 16 / 16, (i // 16 % 2) * .25, 1 / 16, .25)
        elif kind == 1: r = (i % 4 * .25, .5 + (i // 4 % 4) / 16, .25, 1 / 16)
        elif kind == 2: r = (i % 8 / 8, .75 + (i // 8 % 2) / 8, .125, .125)
        elif kind == 3: r = (i % 4 * .25, i // 4 * .125, .25, .125)            # SIGN2 横牌 2:1…（1024×512 → 256×64）
        else: r = (i % 8 * .125, .5 + i // 8 * .25, .125, .25)                  # SIGN2 方牌
        x, y, w2, h2 = r; e = .0015; o, u = np.asarray(o, float), np.asarray(u, float); up = V(0, h, 0)
        s.quads(o, o + u * w, o + u * w + up, o + up, n, SIGN if kind < 3 else SIGN2, (x + e, y + h2 - e), (x + w2 - e, y + h2 - e), (x + w2 - e, y + e), (x + e, y + e), c)

    def flat(s, a, b, c, d, n, layer, co):
        k = 1 / span(layer); q = lambda p: np.atleast_2d(p)[:, [0, 2]] * k; a, b, c, d = (np.atleast_2d(np.asarray(v, float)) for v in (a, b, c, d)); s.quads(a, b, c, d, n, layer, q(a), q(b), q(c), q(d), co)

    def slab(s, a, b, c, d, layer, lo, hi=None, n=None, flip=False):
        a, b, c, d = (np.asarray(v, float) for v in (a, b, c, d)); m = np.cross(b - a, d - a) if np.linalg.norm(d - a) > 1e-6 else np.cross(b - a, c - a); m = m / max(np.linalg.norm(m), 1e-9)
        if n is not None and m @ np.asarray(n, float) < 0: m = -m
        k = 1 / span(layer); u = b - a; u = u / max(np.linalg.norm(u), 1e-9); v = np.cross(m, u); q = lambda p: ((p - a) @ u * k, (p - a) @ v * k)
        s.quads(a, b, c, d, m, layer, q(a), q(b), q(c), q(d), lo, hi)

    def box(s, p, size, yaw=0.0, layer=FLAT, lo=C(1, 1, 1), hi=None, top=None, topc=None, bottom=False, sides=15):
        p = np.asarray(p, float); w, h, d = size; cy, sy = np.cos(yaw), np.sin(yaw); X = V(cy, 0, -sy); Z = V(sy, 0, cy); ex = X * w / 2; ez = Z * d / 2; hi = lo if hi is None else hi
        if sides & 1: s.face(p - ex + ez, X, w, h, Z, layer, lo, hi)
        if sides & 2: s.face(p + ex - ez, -X, w, h, -Z, layer, lo, hi)
        if sides & 4: s.face(p + ex + ez, -Z, d, h, X, layer, lo, hi)
        if sides & 8: s.face(p - ex - ez, Z, d, h, -X, layer, lo, hi)
        t = layer if top is None else top; tc = hi if topc is None else topc; up = V(0, h, 0)
        s.flat(p - ex - ez + up, p + ex - ez + up, p + ex + ez + up, p - ex + ez + up, V(0, 1, 0), t, tc)
        if bottom: s.flat(p - ex - ez, p + ex - ez, p + ex + ez, p - ex + ez, V(0, -1, 0), layer, lo)

    def beam(s, a, b, w, t, layer=FLAT, c=C(1, 1, 1), c2=None):
        a, b = np.asarray(a, float), np.asarray(b, float); d = b - a; ln = np.linalg.norm(d)
        if ln < 1e-3: return
        f = d / ln; r = np.cross(f, V(0, 1, 0)); r = np.cross(f, V(1, 0, 0)) if np.linalg.norm(r) < .01 else r; r /= np.linalg.norm(r); u = np.cross(r, f); R = [a - r * w / 2 - u * t / 2, a + r * w / 2 - u * t / 2, a + r * w / 2 + u * t / 2, a - r * w / 2 + u * t / 2]; ns = [-u, r, u, -r]
        for i in range(4): s.slab(R[i], R[(i + 1) % 4], R[(i + 1) % 4] + d, R[i] + d, layer, c, c2, ns[i])

    def prism(s, p, k, r0, r1, h, layer=FLAT, lo=C(1, 1, 1), hi=None, cap=True, smooth=True, rot=0.0):
        p = np.asarray(p, float); hi = lo if hi is None else hi; a = np.arange(k + 1) * 2 * np.pi / k + rot; q = np.stack([np.cos(a), 0 * a, np.sin(a)], 1); A = p + q * r0; B = p + q * r1 + V(0, h, 0)
        ny = (r0 - r1) / max(h, 1e-3); nv = q + V(0, ny, 0); nv /= np.linalg.norm(nv, axis=1)[:, None]; m = q[:-1] + q[1:]; m = m + V(0, 1, 0) * ny * np.linalg.norm(m, axis=1)[:, None]; m /= np.linalg.norm(m, axis=1)[:, None]
        L = 2 * np.pi * max(r0, r1) / span(layer); u = np.arange(k + 1) / k * max(1, round(L)) if layer >= 0 else np.arange(k + 1) / k; hh = h / span(layer); z = np.zeros(k); i0 = len(s.Nn)
        s.quads(A[:-1], A[1:], B[1:], B[:-1], m, layer, np.stack([u[:-1], z], 1), np.stack([u[1:], z], 1), np.stack([u[1:], z - hh], 1), np.stack([u[:-1], z - hh], 1), lo, hi)
        if smooth: s.Nn[i0] = np.stack([nv[:-1], nv[1:], nv[1:], nv[:-1]], 1).reshape(-1, 3)
        if cap and r1 > .01:
            c = p + V(0, h, 0)
            for i in range(0, k, 2): s.flat(c, B[i], B[i + 1], B[(i + 2) % k], V(0, 1, 0), layer if layer >= 0 else FLAT, hi)

    def card(s, c, size, cell, n, lo, hi):
        """叶簇卡片：四个角都在中心点，着色器里按 UV 朝镜头摊开 size 米（层号 = 200 + size）；cell = co_leaf 图集第几格"""
        c = np.asarray(c, float); n = np.asarray(n, float); n = n / np.linalg.norm(n); e = .006; x0, x1 = cell % 4 * .25 + e, cell % 4 * .25 + .25 - e; y0, y1 = cell // 4 * .5 + e * 2, cell // 4 * .5 + .5 - e * 2
        s.raw([c[None]] * 4, [n[None]] * 4, [np.asarray(v, float)[None] for v in (lo, lo, hi, hi)], 200 + size, [np.array([[u, v]]) for u, v in ((x0, y1), (x1, y1), (x1, y0), (x0, y0))])

    def crown(s, c, r, k, size, cells, lo, hi, rng, y0=-1.0, inner=.45):
        """树冠：k 张叶簇铺在椭球壳上（y0 = 最低到哪），法线按球面；下面 / 里面深，上面浅"""
        c = np.asarray(c, float); r = np.asarray(r, float) * np.ones(3)
        for i in range(k):
            y = 1 - (1 - y0) * (i + .5) / k; a = i * 2.39996 + rng.uniform(-.3, .3); h = np.sqrt(max(0, 1 - y * y)); d = V(h * np.cos(a), y, h * np.sin(a)); q = rng.uniform(inner, 1.0) ** .5; t = np.clip(.5 + .5 * y * q + rng.uniform(-.10, .10), 0, 1); a0 = np.asarray(lo) * (1 - t) + np.asarray(hi) * t
            s.card(c + d * r * q, size * rng.uniform(.85, 1.15), cells[rng.integers(len(cells))], d / r * r.mean() + V(0, .25, 0), dim(a0, .90), dim(a0, 1.06))

    def blob(s, c, r, lo, hi, seg=8, rings=5, bump=0.0, seed=0, flat=.0):
        """圆团（树冠 / 灌木）：上亮下暗，法线往上偏（日系树冠的大块明暗）"""
        rng = np.random.default_rng(seed); c = np.asarray(c, float); r = np.asarray(r, float) * np.ones(3); th = np.linspace(0, np.pi, rings + 1); ph = np.arange(seg + 1) * 2 * np.pi / seg; b = 1 + rng.uniform(-bump, bump, (rings + 1, seg + 1)); b[:, -1] = b[:, 0]; b[0] = b[0, 0]; b[-1] = b[-1, 0]
        D = np.stack([np.sin(th)[:, None] * np.cos(ph), np.cos(th)[:, None] * np.ones_like(ph), np.sin(th)[:, None] * np.sin(ph)], 2); Q = c + D * b[..., None] * r; t = np.clip(D[..., 1] * .5 + .5, 0, 1)[..., None]; K = np.asarray(lo) * (1 - t) + np.asarray(hi) * t; Nn = D / r; Nn /= np.linalg.norm(Nn, axis=2)[..., None]
        i, j = np.meshgrid(np.arange(rings), np.arange(seg), indexing="ij"); i = i.ravel(); j = j.ravel(); s.raw([Q[i + 1, j], Q[i + 1, j + 1], Q[i, j + 1], Q[i, j]], [Nn[i + 1, j], Nn[i + 1, j + 1], Nn[i, j + 1], Nn[i, j]], [K[i + 1, j], K[i + 1, j + 1], K[i, j + 1], K[i, j]])

    def raw(s, q, nn, cc, layer=FLAT, uv=None):
        k = len(q[0]); P = np.stack(q, 1); Nn = np.stack(nn, 1); s.P.append(P.reshape(-1, 3)); s.Nn.append(Nn.reshape(-1, 3)); s.C.append(np.stack(cc, 1).reshape(-1, 4)); s.U.append(np.zeros((4 * k, 2)) if uv is None else np.stack(uv, 1).reshape(-1, 2)); s.L.append(np.full(4 * k, float(layer) + 1000.0 * s.over))
        w = (np.cross(P[:, 2] - P[:, 0], P[:, 3] - P[:, 1]) * Nn.mean(1)).sum(1) > 0; o = np.where(w[:, None], [[0, 2, 1, 0, 3, 2]], [[0, 1, 2, 0, 2, 3]]); s.I.append((o + (s.n + 4 * np.arange(k))[:, None]).ravel()); s.n += 4 * k

    def sweep(s, P3, prof, layer, col, s0=0.0, uvraw=False, cols=None, smooth=True):
        """沿线扫掠：prof = [(右, 上)] 折线，从左往右走 = 法线朝上"""
        P3 = np.asarray(P3, float); t = np.gradient(P3, axis=0); h = np.hypot(t[:, 0], t[:, 2])[:, None]; R = np.concatenate([-t[:, 2:3] / h, 0 * h, t[:, 0:1] / h], 1); S = s0 + np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(P3, axis=0), axis=1))]); acc = 0.0
        for j in range(len(prof) - 1):
            (x0, y0), (x1, y1) = prof[j], prof[j + 1]; A = P3 + R * x0 + V(0, y0, 0); B = P3 + R * x1 + V(0, y1, 0); ln = np.hypot(x1 - x0, y1 - y0)
            if ln < 1e-6: continue
            n = (R * -(y1 - y0) + V(0, 1, 0) * (x1 - x0)) / ln
            if abs(y1 - y0) < 1e-6: n = np.cross(t, R); n = n / np.linalg.norm(n, axis=1)[:, None]; n = n * np.sign(n[:, 1:2]) * np.sign(x1 - x0)
            lay = layer[j] if isinstance(layer, (list, tuple)) else layer; kk = 1 / span(lay); c = col[j] if isinstance(col, (list, tuple)) else col
            ua = np.stack([S * kk, np.full_like(S, acc * kk)], 1); ub = np.stack([S * kk, np.full_like(S, (acc + ln) * kk)], 1)
            if uvraw: ua = np.stack([np.full_like(S, x0), S], 1); ub = np.stack([np.full_like(S, x1), S], 1)
            cc = np.broadcast_to(np.asarray(c if cols is None else cols, float), (len(P3), 4))
            s.raw([A[:-1], A[1:], B[1:], B[:-1]], [n[:-1], n[1:], n[1:], n[:-1]], [cc[:-1], cc[1:], cc[1:], cc[:-1]], lay, [ua[:-1], ua[1:], ub[1:], ub[:-1]]); acc += ln

    def add(s, o, pos=(0, 0, 0), yaw=0.0, sc=1.0, tint=None):
        """把另一份拼装并进来"""
        P, N, U, L, Cc, I = o.arrays(); c, d = np.cos(yaw), np.sin(yaw); M = np.array([[c, 0, d], [0, 1, 0], [-d, 0, c]]); s.P.append(P * sc @ M.T + np.asarray(pos, float)); s.Nn.append(N @ M.T); s.U.append(U); s.L.append(L); s.C.append(Cc if tint is None else Cc * np.asarray(tint)); s.I.append(I + s.n); s.n += len(P)

    def arrays(s):
        if not s.P: return tuple(np.zeros((0, k)) for k in (3, 3, 2)) + (np.zeros(0), np.zeros((0, 4)), np.zeros(0, int))
        s.P = [np.vstack(s.P)]; s.Nn = [np.vstack(s.Nn)]; s.U = [np.vstack(s.U)]; s.L = [np.concatenate(s.L)]; s.C = [np.vstack(s.C)]; s.I = [np.concatenate(s.I)]
        return s.P[0], s.Nn[0], s.U[0], s.L[0], s.C[0], s.I[0]

    def weld(s):
        """合掉重复顶点"""
        P, N, U, L, Cc, I = s.arrays(); k = np.hstack([np.round(P * 500), np.round(N * 50), np.round(U * 256), L[:, None], np.round(Cc * 255)]).astype(np.int64); r = np.random.default_rng(1).integers(1, 2**61, k.shape[1]); h = (k * r).sum(1); _, a, inv = np.unique(h, return_index=True, return_inverse=True)
        o = np.argsort(a); rk = np.empty_like(o); rk[o] = np.arange(len(o)); a = a[o]; return P[a], N[a], U[a], L[a], Cc[a], rk[inv][I]
