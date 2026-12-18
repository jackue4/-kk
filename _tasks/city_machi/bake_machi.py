"""MC-01 樱丘街区 · 总烘焙 → content/map_shibuya/data/machi.bin（MCH1，读法见 scripts/city_machi/mc_data.gd）。
   内容：地形 / 地类补丁、要清的楼号、地面与墙（按 48 米分格）、房子 / 小件 / 树的模型和摆放、实心盒。
   用法（游戏源码 目录）：python _tasks/city_machi/bake_machi.py [--box 用方盒代替还没做好的房子]"""
import sys, time
from layout import *
from kit import *
import kit, importlib
T0 = time.time(); say = lambda *a: print("[%5.1f]" % (time.time() - T0), *a, flush=True)
OUT = ROOT + "/content/map_shibuya/data/machi.bin"
ASPH = C(.60, .64, .71); PAINT = C(1.16, 1.16, 1.14); YEL = C(1.22, .92, .22); SLABC = C(.82, .805, .80); CURBC = C(.80, .80, .79); CONC = C(.74, .74, .74); STONE = C(.80, .78, .76)
_col = lambda c, e=0.0: np.array([c[0], c[1], c[2], 1 - e])


CROSSW = []
def catalog():
    cat = {}
    for m in ("homes", "shops"):
        try: M = importlib.import_module(m); cat.update({k: (M, v["w"], v["d"]) for k, v in M.CATALOG.items()})
        except Exception as e: say("没有", m, repr(e)[:120])
    try: M = importlib.import_module("konbini"); cat["konbini"] = (M, M.W, M.D)
    except Exception as e: say("没有 konbini", repr(e)[:120])
    return cat


# ---------------------------------------------------------------- 街道纵断面
def profiles():
    """每条街沿弧长的路面高：原地形抹平，交叉处跟先定的那条对齐"""
    H = {}; N = nat()
    for k, st in STREETS.items():
        p = st["p"]; s = arclen(p); h = bil(N, p[:, 0], p[:, 1]); w = max(2, int((14 if k == "main" else 9) / 2)); g = np.exp(-np.linspace(-2, 2, 2 * w + 1) ** 2 / 2); g /= g.sum(); h = np.convolve(np.pad(h, w, mode="edge"), g, "valid"); fix = []
        for j in H:
            q = STREETS[j]["p"]; d, sj, _ = seg_dist(p[:, 0], p[:, 1], q); i = int(d.argmin())
            if d[i] < STREETS[j]["hw"] + 1.0: fix.append((s[i], np.interp(sj[i], arclen(q), H[j]) - h[i]))
        if fix:
            fix.sort(); xs = [fix[0][0] - 35] + [f[0] for f in fix] + [fix[-1][0] + 35]; ys = [0] + [f[1] for f in fix] + [0]; h = h + np.interp(s, xs, ys)
        H[k] = h
    return H


class Ground:
    """一块地：街道 / 人行道的高度面 + 地块 / 公园 / 台阶的高度"""
    def __init__(s, zn, prof):
        s.z = zn; X, Z = zn.X, zn.Z; W = np.zeros_like(X); H = np.zeros_like(X); near = np.full_like(X, 99.0); inf = np.zeros_like(X)
        for k in zn.streets:
            st = STREETS[k]; d, a, q = zn.info[k]; e = d - st["hw"]; lim = max(max(st["side"]) + .3, 1.2); w = np.where(e < lim, 1 / (np.clip(e, 0, None) + .25) ** 4 * np.clip((lim - e) / 1.0, 0, 1) ** 2, 0); W += w; H += w * np.interp(a, arclen(st["p"]), prof[k]); near = np.minimum(near, e - lim); inf = np.maximum(inf, np.clip((lim - e) / 3.0, 0, 1))
        n = bil(nat(), X, Z); e = -zn.own; w = np.where(e < 5.2, 1 / (np.clip(e - 2.2, 0, None) + .25) ** 4 * 8 * np.clip((5.2 - e) / 1.5, 0, 1), 0); WS, HS = W.copy(), H.copy(); W += w; H += w * n; fx = (W > 1e-5) | (zn.own > 0); H = np.where(zn.own > 0, n, H / np.maximum(W, 1e-9))
        # 街口贴老路：离街远的人行道上街的权重很小，原来要到离老路缘 5.2 米处才一下从原地形跳到街面高（便利店西北角那种陡坎）；这里改成离老路缘 0.3~5.2 米内平滑过渡，并按离街远近（inf）淡出到原地形，路面上不变
        t = np.clip((e - .3) / 4.9, 0, 1); a = np.minimum(w / np.maximum(W, 1e-9), 1 - t * t * (3 - 2 * t) * inf); H = np.where((zn.own <= 0) & (WS > 1e-12) & (w > 0), HS / np.maximum(WS, 1e-12) * (1 - a) + n * a, H); st2 = 2; s.fine = H
        s.H = fill(H[::st2, ::st2], fx[::st2, ::st2])
    def jumps(s):
        gz, gx = np.gradient(s.H, S * 2); g = np.hypot(gx, gz); g[bil(s.z.own, s.z.X[::2, ::2], s.z.Z[::2, ::2], s.z.box[0], s.z.box[1], S) > -.3] = 0; j = np.argsort(-g.ravel())[:4000]; seen = []
        for k in j:
            a, b = np.unravel_index(k, g.shape); x, z = s.z.X[::2, ::2][a, b], s.z.Z[::2, ::2][a, b]
            if all(abs(x - u) + abs(z - v) > 6 for u, v, _ in seen): seen.append((float(x), float(z), round(float(g[a, b]), 2)))
        print('路面最陡处', seen[:10])
    def street(s, x, z): return bil(s.H, x, z, s.z.box[0], s.z.box[1], S * 2)
    def curb(s, x, z):
        """路缘高：靠大路 0.15，靠巷子 0.03，中间顺过去（巷口 = 落低的路缘）"""
        a = lambda A: bil(A, x, z, s.z.box[0], s.z.box[1], S); big = np.maximum(-a(s.z.own), 0); small = np.full(np.shape(x), 99.0)
        for k in s.z.streets:
            d = np.maximum(a(s.z.info[k][0]) - STREETS[k]["hw"], 0)
            if STREETS[k]["curb"] > .1: big = np.minimum(big, d)
            else: small = np.minimum(small, d)
        return .03 + .12 * np.clip((8 - big) / 3, 0, 1) * np.clip(small / 1.5, 0, 1)
    def walk(s, x, z): return s.street(x, z) + s.curb(x, z)


def stair_y(t, x, z):
    """台阶坡面：a 下端中心、b 上端中心 → 高度、是不是在里面"""
    a, b = np.asarray(t["a"], float), np.asarray(t["b"], float); L = np.hypot(*(b - a)); u = (b - a) / L; s_ = (np.asarray(x) - a[0]) * u[0] + (np.asarray(z) - a[1]) * u[1]; q = np.abs((np.asarray(x) - a[0]) * -u[1] + (np.asarray(z) - a[1]) * u[0]); return t["ya"] + (t["yb"] - t["ya"]) * np.clip(s_ / L, 0, 1), (s_ >= 0) & (s_ <= L) & (q <= t["w"] / 2)
def quad_of(a, b, w): a, b = np.asarray(a, float), np.asarray(b, float); u = (b - a) / np.hypot(*(b - a)); r = np.array([-u[1], u[0]]) * w / 2; return np.array([a - r, b - r, b + r, a + r])
def rect_field(X, Z, q):
    """旋转矩形的有符号距离（近似，外正内负）"""
    q = ccw(q); D = np.full_like(X, -1e9)
    for a, b in zip(q, np.roll(q, -1, 0)): e = (b - a) / np.hypot(*(b - a)); D = np.maximum(D, (X - a[0]) * e[1] - (Z - a[1]) * e[0])
    return D


# ---------------------------------------------------------------- 一块地全部做出来
def emit(g, pts, tri, y, layer, col, e=None, uv=None):
    """一片地面：pts Nx2，tri，高度，层"""
    if not len(tri): return
    P = np.stack([pts[:, 0], y, pts[:, 1]], 1); t = np.asarray(tri); a, b, c = P[t[:, 0]], P[t[:, 1]], P[t[:, 2]]; n = np.cross(b - a, c - a); f = n[:, 1] < 0; t = t.copy(); t[f] = t[f][:, ::-1]; n[f] *= -1; n /= np.linalg.norm(n, axis=1)[:, None] + 1e-12; cc = np.tile(np.asarray(col, float)[:4], (len(P), 1)); cc[:, 3] = 1.0 - (0 if e is None else e); U = pts / span(layer) if uv is None else uv
    g.soup.append((P, n, U, layer, cc, t))
class Soup:
    """三角形堆（地面用）：最后焊成索引网格"""
    def __init__(s): s.soup = []
    def arrays(s):
        P = []; N = []; U = []; L = []; Cc = []; I = []; o = 0
        for p, n, u, l, c, t in s.soup: t = np.asarray(t); w = (np.cross(p[t[:, 1]] - p[t[:, 0]], p[t[:, 2]] - p[t[:, 0]]) * n).sum(1) > 0; t = np.where(w[:, None], t[:, ::-1], t); k = len(t) * 3; i = t.ravel(); P.append(p[i]); N.append(np.repeat(n, 3, 0)); U.append(u[i]); L.append(np.full(k, float(l))); Cc.append(c[i]); I.append(np.arange(k) + o); o += k
        return tuple(np.concatenate(v) for v in (P, N, U, L, Cc, I))


def norms(A, cos=.8):
    """同一层里相近朝向的法线抹匀（地面接缝不出折痕）"""
    P, N, U, L, Cc, I = A; k = np.round(P * 200).astype(np.int64); key = (k[:, 0] * 73856093) ^ (k[:, 1] * 19349663) ^ (k[:, 2] * 83492791); _, inv = np.unique(key, return_inverse=True); S3 = np.zeros((inv.max() + 1, 3)); np.add.at(S3, inv, N); M = S3[inv]; M /= np.linalg.norm(M, axis=1)[:, None] + 1e-9; ok = (M * N).sum(1) > cos; return P, np.where(ok[:, None], M, N), U, L, Cc, I
def weld(A):
    P, N, U, L, Cc, I = A; K = np.concatenate([np.round(P * 1000), np.round(N * 64), np.round(U * 512), L[:, None] * 10, np.round(Cc * 255)], 1).astype(np.int64); _, u, inv = np.unique(K, axis=0, return_index=True, return_inverse=True); return P[u], N[u], U[u], L[u], Cc[u], inv.ravel()[I]
def cat_arrays(LA):
    o = 0; out = [[] for _ in range(6)]
    for A in LA:
        for i in range(5): out[i].append(A[i])
        out[5].append(A[5] + o); o += len(A[0])
    return tuple(np.concatenate(v) for v in out)


class Site:
    """把一块地做成网格 + 碰撞 + 栅格。"""
    def __init__(s, zn, gr, lots_, stairs, park=None, bands=(), plazas=(), walks=()):
        s.z, s.g, s.lots, s.stairs, s.park, s.bands, s.plazas, s.walks = zn, gr, lots_, stairs, park, bands, plazas, walks; s.soil = Soup(); s.wall = G(); s.solids = []; s.rects = [ccw(rect(l, .04)) for l in lots_]; s.sq = [ccw(quad_of(t["a"], t["b"], t["w"])) for t in stairs]
        X, Z = zn.X, zn.Z; s.parkf = None
        if park is not None:
            F = park
            for q in s.sq: F = np.maximum(F, -(rect_field(X, Z, q) - .01))
            s.parkf = F; s.park_rings = [simplify(r, .02) for r in contour(F, zn.box[0], zn.box[1], S) if abs(area(r)) > 2]
    def inside(s, q, x, z):
        m = np.ones(np.shape(x), bool)
        for a, b in zip(q, np.roll(q, -1, 0)): m &= ((np.asarray(x) - a[0]) * (b - a)[1] - (np.asarray(z) - a[1]) * (b - a)[0]) <= 1e-6
        return m
    def h(s, x, z):
        """任意点的地面高（碰撞和画面都按它）"""
        x, z = np.asarray(x, float), np.asarray(z, float); F = lambda A: bil(A, x, z, s.z.box[0], s.z.box[1], S); r = F(s.z.true); y = np.where(r < 0, s.g.street(x, z), s.g.walk(x, z))
        if s.parkf is not None: y = np.where(F(s.parkf) < 0, PARK_Y(x, z), y)
        for q, l in zip(s.rects, s.lots): y = np.where(s.inside(q, x, z), l["y"], y)
        for t in s.stairs: v, m = stair_y(t, x, z); y = np.where(m, v, y)
        return y
    def build(s):
        zn = s.z; X, Z = zn.X, zn.Z; con = lambda F, tol=.006: [simplify(r, tol) for r in contour(F, zn.box[0], zn.box[1], S) if abs(area(r)) > .05]; I = zn.info; R = []
        for i, q in enumerate(s.sq): R.append(("stair", i, [q]))
        for i, q in enumerate(s.rects): R.append(("pad", i, [q]))
        if s.parkf is not None:
            for k, b in enumerate(s.walks): R.append(("ppath", k, b))
            R.append(("park", 0, s.park_rings))
        for k, (nm, qs) in enumerate(s.bands): R.append((nm, k, qs))
        R.append(("road", 0, con(zn.true + .42))); R.append(("gut", 0, con(zn.true))); R.append(("curb", 0, con(zn.true - .17)))
        for k, (nm, q) in enumerate(s.plazas): R.append((nm, k, [q]))
        old = -zn.own; ow = 5.2 if "main" in zn.streets else 4.8; sw = old - ow; her = np.full_like(X, 9.0)
        if "main" in zn.streets: d, a, q = I["main"]; e = np.where(q > 0, d - MHW - MW - .1, d - MHW - ME - .1); sw = np.minimum(sw, e); her = np.maximum.reduce([e, -q, 112 - a, zn.X * 0 + (zn.Z - 461)])
        R.append(("edge", 0, con(np.maximum(zn.true - .62, np.minimum(sw, old - ow))))); R.append(("herr", 0, con(her))); R.append(("walk", 0, con(sw)))
        pd = np.full_like(X, 99.0)
        for l in s.lots:
            c, sn = np.cos(l["yaw"]), np.sin(l["yaw"]); dx, dz = X - l["x"], Z - l["z"]; u = dx * c - dz * sn; v = dx * sn + dz * c; pd = np.minimum(pd, np.hypot(np.maximum(np.abs(u) - l["w"] / 2, 0), np.maximum(np.maximum(v, -l["d"] - v), 0)))
        yard = np.minimum(pd - 1.3, np.minimum.reduce([I[k][0] - STREETS[k]["hw"] for k in zn.streets if k != "main"]) - 1.0); R.append(("yard", 0, con(yard, .03)))
        P = pieces(con(zn.own), R, zn.box); say("分片", len(P)); st, wk, g = s.g.street, s.g.walk, s.soil; pet = s.petal
        LAY = {"road": (ASPHALT, ASPH), "yel": (ASPHALT, YEL), "white": (ASPHALT, PAINT), "red": (REDLANE, C(1, 1, 1)), "edge": (SLAB, C(.90, .885, .87)), "herr": (HERRING, C(1, 1, 1)), "walk": (SLAB, SLABC), "yard": (CONCRETE, C(.70, .70, .70)), "rest": (GRASS, C(.96, 1, .92)), "park": (GRASS, C(1, 1, 1)), "ppath": (PAVE_S, C(.86, .80, .73)), "plaza": (PAVE_S, C(.82, .78, .74)), "soilr": (SOIL, C(1, 1, 1)), **__import__("yards").COL}
        for n, i, p, t in P:
            if n in ("stair", "gut", "curb"): continue
            x, z = p[:, 0], p[:, 1]
            if n == "pad": l = s.lots[i]; emit(g, p, t, np.full(len(p), l["y"]), CONCRETE, C(.66, .66, .67), pet(x, z) * .5); continue
            y = st(x, z) + .035 * np.clip(1 + bil(zn.own, x, z, zn.box[0], zn.box[1], S) / 3.5, 0, 1) if n in ("road", "yel", "white", "red") else (PARK_Y(x, z) if n in ("park", "ppath") else wk(x, z)); la, co = LAY[n]; emit(g, p, t, y, la, co, pet(x, z, n))
        s.curbs(); s.edges()
    # ---- 花瓣密度：按离樱花树的远近（树的位置由 dress 先给）
    trees = np.zeros((0, 3))
    def petal(s, x, z, n=""):
        if not len(s.trees): return np.zeros(np.shape(x))
        d = np.hypot(np.asarray(x)[:, None] - s.trees[None, :, 0], np.asarray(z)[:, None] - s.trees[None, :, 1]) / s.trees[None, :, 2]; k = np.clip(1.25 - d, 0, 1).max(1); return k * {"road": .16, "red": .22, "yel": .05, "white": .06, "walk": .30, "herr": .30, "edge": .34, "park": .55, "ppath": .34, "plaza": .45, "rest": .4, "yard": .22}.get(n, .2)
    def curbs(s):
        """沿路面轮廓扫：侧沟 + 路沿石立面 + 顶面"""
        zn = s.z; F = lambda A, p: bil(A, p[:, 0], p[:, 1], zn.box[0], zn.box[1], S); g = s.soil
        for r in zn.rings:
            p = densify(r, 2.4); q = np.roll(p, -1, 0); e = q - p; L = np.hypot(e[:, 0], e[:, 1]); e /= L[:, None] + 1e-9; n0 = np.stack([e[:, 1], -e[:, 0]], 1); m = n0 + np.roll(n0, 1, 0); m /= np.hypot(m[:, 0], m[:, 1])[:, None]; m /= np.maximum((m * n0).sum(1), .6)[:, None]; sgn = np.sign(F(zn.true, p + n0 * .4) - F(zn.true, p - n0 * .4)); sg = 1 if np.median(sgn) > 0 else -1; m = m * sg; a = np.r_[0, np.cumsum(L)]; N = len(p)
            own = F(zn.own, p); y0 = s.g.street(p[:, 0], p[:, 1]); ci = s.g.curb(p[:, 0] + m[:, 0] * .2, p[:, 1] + m[:, 1] * .2); keep = np.array([own[i] < .35 and own[(i + 1) % N] < .35 for i in range(N)]); inside = np.array([own[i] < -.3 and own[(i + 1) % N] < -.3 for i in range(N)])
            skip = np.zeros(N, bool)
            for t in s.rects + s.sq + (s.park_rings if s.parkf is not None and 0 else []): skip |= s.inside(ccw(t), p[:, 0], p[:, 1])
            prof = [(-.43, 0, 0), (-.0, -.012, 0), (.0, 1, 1), (.175, 1, 1)]
            qi = p - m * .43; yi = s.g.street(qi[:, 0], qi[:, 1]) + .035 * np.clip(1 + F(zn.own, qi) / 3.5, 0, 1); qo = p + m * .175; yo_ = np.maximum(s.g.walk(qo[:, 0], qo[:, 1]), y0 + ci - .02); HY = [yi, y0 - .012, y0 + ci, yo_]      # 四条边各按自己脚下的高，接缝才不裂
            def V(k, i): o = prof[k][0]; i = i % N; return np.array([p[i, 0] + m[i, 0] * o, HY[k][i], p[i, 1] + m[i, 1] * o])
            idx = np.nonzero(keep & ~skip)[0]
            for k, la, co, uvw in ((0, GUTTER, C(.80, .80, .82), .43), (1, CURB, CURBC, .15), (2, CURB, np.clip(dim(CURBC, 1.08), 0, 1), .17)):
                pts = []; tr = []; uv = []; nn = []
                for i in idx:
                    if k == 0 and not inside[i]: continue
                    A, B, B1, A1 = V(k, i), V(k, i + 1), V(k + 1, i + 1), V(k + 1, i)
                    if k == 1 and not inside[i]: A = A - [0, .2, 0]; B = B - [0, .2, 0]
                    o = len(pts); pts += [A, B, B1, A1]; sp = span(la); u0, u1 = a[i] / sp, (a[i] + L[i]) / sp; uv += [(0, u0), (0, u1), (uvw / sp, u1), (uvw / sp, u0)] if la == GUTTER else [(u0, .3 if k == 2 else .95), (u1, .3 if k == 2 else .95), (u1, 0), (u0, 0)]; tr += [(o, o + 1, o + 2), (o, o + 2, o + 3)]
                if not tr: continue
                P = np.array(pts); t = np.array(tr); nv = np.cross(P[t[:, 1]] - P[t[:, 0]], P[t[:, 2]] - P[t[:, 0]]); nv /= np.linalg.norm(nv, axis=1)[:, None] + 1e-9; want = np.repeat(np.array([[0, 1, 0]] * len(idx)) if k != 1 else -np.stack([m[idx, 0], 0 * idx, m[idx, 1]], 1), 2, 0)
                if k == 0: want = np.tile([[0, 1, 0]], (len(t), 1))
                f = (nv * want[:len(t)]).sum(1) < 0; t[f] = t[f][:, ::-1]; nv[f] *= -1; cc = np.tile(np.asarray(co, float)[:4], (len(P), 1)); cc[:, 3] = 1 - s.petal(P[:, 0], P[:, 2], "edge") * (1.3 if k == 0 else .4); U = np.array(uv, float); U = U[:, ::-1] if la == GUTTER and 0 else U; g.soup.append((P, nv, U, la, cc, t))
    def face(s, line, yi, yo, out, layer, c, cap=None, lip=0.0, batter=0.0):
        """一圈 / 一条挡墙：line 点列，yi 里面高、yo 外面高，out 朝外单位向量；只画露出来的那截"""
        g = s.wall
        for i in range(len(line) - 1):
            a, b = line[i], line[i + 1]; L = np.hypot(*(b - a))
            if L < .02: continue
            hi = np.array([yi[i], yi[i + 1]]); lo = np.array([yo[i], yo[i + 1]])
            if (hi - lo).max() < .03: 
                if (lo - hi).max() > .03:      # 外面高：朝里露一截
                    A = V(a[0], hi[0] - .1, a[1]); B = V(b[0], hi[1] - .1, b[1]); nn = V(-out[i][0], 0, -out[i][1]); s._quad(A, B, V(b[0], max(lo[1], hi[1] - .1), b[1]), V(a[0], max(lo[0], hi[0] - .1), a[1]), nn, layer, dim(c, .7), c)
                continue
            o0 = out[i] * batter * max(hi[0] - lo[0], 0); o1 = out[i] * batter * max(hi[1] - lo[1], 0); nn = V(out[i][0], 0, out[i][1]); A = V(a[0] + o0[0], lo[0] - .25, a[1] + o0[1]); B = V(b[0] + o1[0], lo[1] - .25, b[1] + o1[1]); s._quad(A, B, V(b[0], max(hi[1], lo[1] - .25) + lip, b[1]), V(a[0], max(hi[0], lo[0] - .25) + lip, a[1]), nn, layer, dim(c, .66), c)
    def _quad(s, A, B, C1, D, nn, layer, lo, hi):
        sp = span(layer); u = B - A; L = np.hypot(u[0], u[2]); o = A if abs(u[0]) > abs(u[2]) else A; h = (A[0] if abs(nn[2]) >= abs(nn[0]) else A[2]) ; uv = lambda p, k: ((h + k * L) / sp, -p[1] / sp); f = 1.0
        cr = np.cross(B - A, C1 - A); q = [A, B, C1, D]; U = [uv(A, 0), uv(B, f), uv(C1, f), uv(D, 0)]; cc = [lo, lo, hi, hi]
        P = np.array(q); t = np.array([(0, 1, 2), (0, 2, 3)]);
        if cr @ nn < 0: t = t[:, ::-1]
        s.soil.soup.append((P, np.tile(nn / np.linalg.norm(nn), (2, 1)), np.array(U), layer, np.array([np.asarray(v, float)[:4] for v in cc]), t))
    def edges(s):
        """地块四边、公园四周、台阶两侧的立面"""
        for l, q in zip(s.lots, s.rects):
            for a, b in zip(q, np.roll(q, -1, 0)):
                n = max(1, int(np.ceil(np.hypot(*(b - a)) / 2.0))); t = np.linspace(0, 1, n + 1)[:, None]; ln = a + (b - a) * t; e = (b - a) / np.hypot(*(b - a)); o = np.array([e[1], -e[0]]); yo = s.h(ln[:, 0] + o[0] * .12, ln[:, 1] + o[1] * .12); s.face(ln, np.full(n + 1, l["y"]), yo, [o] * n, CONCRETE, C(.70, .70, .70))
        if s.parkf is not None: s.park_wall()
        for t in s.stairs: s.steps(t)
        for r in contour(s.z.own, s.z.box[0], s.z.box[1], S):      # 地界边上的裙边：新旧地面高低对不齐时不漏天
            if abs(area(r)) < 4: continue
            p = densify(simplify(r, .02), 2.0); p = np.vstack([p, p[:1]]); e = np.diff(p, axis=0); L = np.hypot(*e.T); o = np.stack([e[:, 1], -e[:, 0]], 1) / (L[:, None] + 1e-9); mid = (p[:-1] + p[1:]) / 2 + o * .4; sg = 1 if np.median(bil(s.z.own, mid[:, 0], mid[:, 1], s.z.box[0], s.z.box[1], S)) > 0 else -1; q = p - np.vstack([o, o[-1:]]) * sg * .03; y = s.h(q[:, 0], q[:, 1]); yo = np.array([float(bil(nat(), *v)) for v in p])
            for i in range(len(L)):
                if L[i] < .02: continue
                A, B = V(p[i, 0], y[i], p[i, 1]), V(p[i + 1, 0], y[i + 1], p[i + 1, 1]); nn = V(o[i, 0] * sg, 0, o[i, 1] * sg); D = V(0, 1.5, 0); s._quad(A - D, B - D, B, A, nn, CONCRETE, C(.5, .5, .52), C(.66, .66, .67))
                if max(yo[i] - y[i], yo[i + 1] - y[i + 1]) > .02: s._quad(A - D, B - D, V(p[i + 1, 0], max(yo[i + 1], y[i + 1]) + .06, p[i + 1, 1]), V(p[i, 0], max(yo[i], y[i]) + .06, p[i, 1]), -nn, CONCRETE, C(.5, .5, .52), C(.66, .66, .67))
    def park_wall(s):
        for r in s.park_rings:
            p = densify(r, 2.0); p = np.concatenate([p, p[:1]]); e = np.diff(p, axis=0); L = np.hypot(e[:, 0], e[:, 1]); e /= L[:, None] + 1e-9; o = np.stack([e[:, 1], -e[:, 0]], 1); yi = PARK_Y(p[:, 0], p[:, 1]); oo = np.concatenate([o, o[-1:]]); yo = s.h(p[:, 0] + oo[:, 0] * .3, p[:, 1] + oo[:, 1] * .3); s.face(p, yi, yo, o, STONEWALL, STONE, lip=.02)
            for i in range(len(p) - 1):
                if L[i] < .05: continue
                a, b = p[i], p[i + 1]; m = (a + b) / 2; d = (yi[i] - yo[i] + yi[i + 1] - yo[i + 1]) / 2
                if d < .35: continue
                yaw = float(np.arctan2(-e[i][1], e[i][0])); c = m - o[i] * .16; cs = m + o[i] * .04; y = (yi[i] + yi[i + 1]) / 2; s.wall.beam(V(a[0] - o[i][0] * .16, yi[i] + .14, a[1] - o[i][1] * .16), V(b[0] - o[i][0] * .16, yi[i + 1] + .14, b[1] - o[i][1] * .16), .46, .26, CURB, C(.88, .87, .85))
                s.wall.solid((cs[0], min(yo[i], yo[i + 1]) - .5, cs[1]), (L[i] + .1, y + .27 - min(yo[i], yo[i + 1]) + .5, 1.0), yaw)      # 往路侧多厚半米：墙根那一米的地形栅格是斜的，别让人踩上去
    def steps(s, t):
        a, b = np.asarray(t["a"], float), np.asarray(t["b"], float); L = np.hypot(*(b - a)); u = (b - a) / L; H = t["yb"] - t["ya"]; n = max(2, int(round(abs(H) / .165))); w = t["w"]; yaw = float(np.arctan2(-u[1], u[0])); g = s.wall
        for k in range(n):
            x = (k + .5) / n; c = a + (b - a) * x; y = t["ya"] + H * (k + (1 if H > 0 else 0)) / n; dn = -u if H > 0 else u; r = V(-u[1], 0, u[0]); d = L / n
            p0, p1 = a + (b - a) * k / n, a + (b - a) * (k + 1) / n; q = lambda p, sd, yy: V(p[0], yy, p[1]) + r * sd * w / 2; y -= abs(H) / n * .5
            g.flat(q(p0, -1, y), q(p1, -1, y), q(p1, 1, y), q(p0, 1, y), UP, SLAB, C(.86, .85, .83)); f = p0 if H > 0 else p1; nn = V(dn[0], 0, dn[1]); g.slab(q(f, -1, y - abs(H) / n), q(f, 1, y - abs(H) / n), q(f, 1, y), q(f, -1, y), CONCRETE, C(.60, .60, .62), n=nn); nose = C(.95, .94, .92); e = V(dn[0], 0, dn[1]) * .004; g.slab(q(f, -1, y - .035) + e, q(f, 1, y - .035) + e, q(f, 1, y) + e, q(f, -1, y) + e, FLAT, nose, n=nn)
        for sd in ((-1, 1) if t.get("rail", 1) else ()):      # 扶手
            r = V(-u[1], 0, u[0]) * sd * (w / 2 - .12); A, B = V(a[0], t["ya"] + .92, a[1]) + r, V(b[0], t["yb"] + .92, b[1]) + r; g.beam(A, B, .07, .07, FLAT, C(.55, .57, .6)); m = max(1, int(L / 1.8))
            for k in range(m + 1): q = A + (B - A) * k / m; g.beam(q - V(0, .95, 0), q, .05, .05, FLAT, C(.50, .52, .56))
        if t.get("mid"):
            A, B = V(a[0], t["ya"] + .92, a[1]), V(b[0], t["yb"] + .92, b[1]); g.beam(A, B, .07, .07, FLAT, C(.55, .57, .6)); [g.beam(A + (B - A) * k / 12 - V(0, .95, 0), A + (B - A) * k / 12, .05, .05, FLAT, C(.50, .52, .56)) for k in range(13)]


def to_solid(b):
    """局部盒（中心 x, 底 y, z；w h d；yaw；h2）→ 9 个数：x z ux uz 半长 半宽 头顶高 尾顶高 底。长轴 = 盒子的 w 方向"""
    x, y, z, w, h, d, a, h2 = b; return [x, z, float(np.cos(a)), float(-np.sin(a)), w / 2, d / 2, y + h, y + h2, y]


def index_solids(S9, cell=8.0):
    S9 = np.asarray(S9, float).reshape(-1, 9); ex = np.abs(S9[:, 2]) * S9[:, 4] + np.abs(S9[:, 3]) * S9[:, 5]; ez = np.abs(S9[:, 3]) * S9[:, 4] + np.abs(S9[:, 2]) * S9[:, 5]; x0 = np.floor((S9[:, 0] - ex).min() / cell) * cell; z0 = np.floor((S9[:, 1] - ez).min() / cell) * cell; cw = int((S9[:, 0] + ex).max() // cell - x0 / cell) + 1; ch = int((S9[:, 1] + ez).max() // cell - z0 / cell) + 1; B = [[] for _ in range(cw * ch)]
    for i, q in enumerate(S9):
        for j in range(int((q[1] - ez[i] - z0) // cell), int((q[1] + ez[i] - z0) // cell) + 1):
            for k in range(int((q[0] - ex[i] - x0) // cell), int((q[0] + ex[i] - x0) // cell) + 1): B[j * cw + k].append(i)
    cs = np.r_[0, np.cumsum([len(b) for b in B])]; return [x0, z0, cw, ch], cs, np.concatenate([np.array(b, int) for b in B]) if cs[-1] else np.zeros(0, int)


# ---------------------------------------------------------------- 布置
def stairs_for(prof):
    """公园两处台阶（从人行道往高台里走）+ D 块南边的坡道台阶。ya / yb 在地面做好以后再补"""
    m = STREETS["main"]["p"]; a = arclen(m); at = lambda q: np.array([np.interp(q, a, m[:, 0]), np.interp(q, a, m[:, 1])]); s0 = 62.0; c = at(s0); t = at(s0 + 1) - at(s0 - 1); t /= np.hypot(*t); r = np.array([-t[1], t[0]]); e0 = c + r * (MHW + MPK - .2)
    n = np.array([np.sin(.07), np.cos(.07)]); q0 = n * (R0 + 5.2)
    return [dict(id="park_e", a=e0, u=r, w=3.2), dict(id="park_n", a=q0, u=np.array([0.0, 1.0]), w=4.0, mid=1)]


def cached_zones():
    import hashlib, pickle, tempfile, inspect, layout; k = hashlib.md5((inspect.getsource(layout.Zone) + repr([(a, v["p"].tolist(), v["hw"]) for a, v in STREETS.items()]) + repr((R0, XW, XE, ZS, CORE, AREA, AREA_D, DX0, DX1, DZ0, DZ1))).encode()).hexdigest()[:12]; f = tempfile.gettempdir() + "/mc_zone_%s.pkl" % k
    if os.path.exists(f): return pickle.load(open(f, "rb"))
    z = zone_a(), zone_d(); pickle.dump(z, open(f, "wb")); return z


def build_sites(size):
    prof = profiles(); A, D = cached_zones(); say("距离场"); L = lots(size); LA = [l for l in L if l["z"] < 480]; LD = [l for l in L if l["z"] > 480]
    pk = park_field(A); sites = []
    for zn, ls in ((A, LA), (D, LD)):
        g = Ground(zn, prof); g.jumps(); st = []
        for l in ls:      # 地块高 = 临街边线上人行道的最高处
            q = rect(l); e = q[0] + (q[1] - q[0]) * np.linspace(0, 1, 9)[:, None]; c, s_ = np.cos(l["yaw"]), np.sin(l["yaw"]); e = e + np.array([s_, c]) * .3; l["y"] = float(np.round(g.walk(e[:, 0], e[:, 1]).max() + .015, 3))
        if zn is A:
            for t in stairs_for(prof):
                a, u = t["a"], t["u"]; t["ya"] = float(g.walk(a[0], a[1])); ln = 4.0
                for _ in range(20): b = a + u * ln; ln = max((float(PARK_Y(b[0], b[1])) - t["ya"]) / .165 * .31, 1.5)
                t["b"] = b; t["yb"] = float(PARK_Y(b[0], b[1])); st.append(t)
        else:
            a, b = np.array([58.0, 585.5]), np.array([58.0, 561.0]); st.append(dict(id="d_s", a=a, b=b, w=4.9, ya=float(g.street(*a)), yb=float(g.street(*b)), mid=1))
        sites.append(Site(zn, g, ls, st, park=pk if zn is A else None)); say("地面高", "A" if zn is A else "D", len(ls), "块地")
    return prof, sites


def paint(sites, prof):
    """标线：主路双黄线、白边线、红色自行车道、斑马线、停止线；巷子白线"""
    m = STREETS["main"]["p"]; a = arclen(m); zs = np.interp(a, a, m[:, 1]); s1 = float(a[np.argmin(np.abs(m[:, 1] - 456.5))]); r = np.hypot(m[:, 0], m[:, 1]); s0 = float(a[np.argmin(np.abs(r - 276.5))]); B = []
    cw = MHW - .4; nc = int((2 * cw - .46) / .9) + 1; L1, L2 = MLANE, MLANE + .15      # 斑马线铺满车行道（留侧沟）；车道外沿白线 L1~L2，再往外是红色自行车道
    for (x, off, w) in ((s1 + 1.6, 3.6, 0), (s0 - 4.6, 3.6, 0)):      # 斑马线：一条条顺着行车方向的白块
        for k in np.arange(-cw - .1, cw, 1.0): q = band(m, x + 1.4, x + 2.2, k, k + .1, 2)[0].mean(0); CROSSW.append([float(q[0]), float(q[1])])
        B.append(("white", [q for k in range(nc) for q in band(m, x, x + 3.6, -cw + k * .9, -cw + k * .9 + .46, 4)]))
    B.append(("white", band(m, s1, s1 + .4, -L1 + .05, -.35, 1) + band(m, s0 - .4, s0, .35, L1 - .05, 1))); B.append(("yel", band(m, s0, s1, -.225, -.075) + band(m, s0, s1, .075, .225))); B.append(("white", band(m, s0, s1, L1, L2) + band(m, s0, s1, -L2, -L1))); B.append(("red", band(m, s0, s1, L2, L2 + MBIKE) + band(m, s0, s1, -L2 - MBIKE, -L2))); sites[0].bands = B; BD = []
    for k, st in STREETS.items():
        if k == "main": continue
        p, hw = st["p"], st["hw"]; L = arclen(p)[-1]; o = hw - .62; q = []; n = int(L / 2.0)
        for i in range(n):
            x0, x1 = L * i / n, L * (i + 1) / n; c = np.array([np.interp((x0 + x1) / 2, arclen(p), p[:, 0]), np.interp((x0 + x1) / 2, arclen(p), p[:, 1])]); ok = True
            for j, t in STREETS.items():      # 路口里不画
                if j != k and seg_dist(c[:1], c[1:], t["p"])[0][0] < t["hw"] + hw + 1.6: ok = False
            if ok: q += band(p, x0, x1, o, o + .13, 4) + band(p, x0, x1, -o - .13, -o, 4)
        (BD if k[0] == "d" else B).append(("white", q))
    sites[1].bands = BD


def raster(sites):
    """1 米栅格补丁：高度、地类 RGBA、要挖的老地面（格点）"""
    X0, Z0, X1, Z1 = -120, 244, 120, 600; w, h = X1 - X0, Z1 - Z0; N = grid.terr(); Gd = grid.ground().copy(); bx = slice(Z0 + 1024, Z1 + 1024), slice(X0 + 1024, X1 + 1024); T_ = N[bx].copy(); Q = Gd[bx].copy(); x, z = np.meshgrid(np.arange(X0, X1) + .5, np.arange(Z0, Z1) + .5); own = np.zeros((h, w), bool); life = np.zeros((h, w), np.uint8); node = np.zeros((h + 1, w + 1), np.uint8); nx, nz = np.meshgrid(np.arange(X0, X1 + 1.0), np.arange(Z0, Z1 + 1.0))
    for s in sites:
        b = s.z.box; m = (x > b[0] + .6) & (x < b[2] - .6) & (z > b[1] + .6) & (z < b[3] - .6); o = np.zeros_like(own); o[m] = bil(s.z.own, x[m], z[m], b[0], b[1], S) < 0; T_[o] = s.h(x[o], z[o]); own |= o; road = np.zeros_like(own); road[o] = bil(s.z.true, x[o], z[o], b[0], b[1], S) < 0
        park = np.zeros_like(own)
        if s.parkf is not None: park[o] = bil(s.parkf, x[o], z[o], b[0], b[1], S) < 0
        Q[..., 0] = np.where(o, np.where(road, 1, np.where(park, 0, 2)), Q[..., 0]); Q[..., 1] = np.where(o, np.where(road, 255, 0), Q[..., 1]); al = np.full((h, w), 99.0)
        for k in s.z.streets:
            if k != "main": al[o] = np.minimum(al[o], bil(s.z.info[k][0], x[o], z[o], b[0], b[1], S) - STREETS[k]["hw"])
        mn = bil(s.z.info["main"][0], x, z, b[0], b[1], S) - STREETS["main"]["hw"] if "main" in s.z.streets else np.full((h, w), 99.0); life[o] = np.where(road & ((al > 0) | (mn < 0)), 1, np.where(park, 0, 2))[o]
        # 离楼距离：地块矩形的距离；巷子里、路上写 0（不在窄巷和坡道上刷怪），公园里按离墙距离
        d = np.full((h, w), 99.0)
        for l in s.lots:
            c, sn = np.cos(l["yaw"]), np.sin(l["yaw"]); dx, dz = x - l["x"], z - l["z"]; u = dx * c - dz * sn; v = dx * sn + dz * c; d = np.minimum(d, np.hypot(np.maximum(np.abs(u) - l["w"] / 2, 0), np.maximum(np.maximum(v, -l["d"] - v), 0)))
        dd = np.zeros((h, w))
        if s.parkf is not None: dd[o] = np.clip(-bil(s.parkf, x[o], z[o], b[0], b[1], S) - 1.5, 0, 8)
        Q[..., 2] = np.where(o, np.clip(np.where(park, np.minimum(dd, d), 0) * 32, 0, 255).astype(np.uint8), Q[..., 2])
        m = (nx >= b[0]) & (nx <= b[2]) & (nz >= b[1]) & (nz <= b[3]); node[m] = np.maximum(node[m], (bil(s.z.own, nx[m], nz[m], b[0], b[1], S) < -.02).astype(np.uint8))
    Bd = grid.bid()[bx].copy(); tb = open(ROOT + '/content/map_shibuya/data/bldg.bin', 'rb').read(); kill = [b for b in np.unique(Bd[own]).tolist() if b and not tb[4 + 32 * b + 16]]; return (X0, Z0, w, h), T_, Q, own, node, kill, life


def main():
    cat = catalog(); box = "--box" in sys.argv
    def size(n):
        if n in cat: return cat[n][1], cat[n][2]
        return {"home": (9, 11), "apar": (12, 12), "shop": (8, 12), "biz_": (10, 13), "konb": (14, 12)}[n[:4]]
    prof, sites = build_sites(size); paint(sites, prof); import dress; D = dress.Dress(sites, prof, cat, size); sites[0].walks = D.park_walks(); sites[0].plazas, sites[1].plazas = D.plazas()
    for s in sites: s.trees = D.tree_spots(s)
    for s in sites: s.build(); say("网格", sum(len(q[5]) for q in s.soil.soup))
    D.run(); pk = Pack(); A = weld(norms(cat_arrays([x.arrays() for s in sites for x in (s.soil, s.wall)] + ([D.st.arrays()] if D.st.n else [])))); A, T = split(A, 48.0); pk.mesh("st", A); pk.head["st"] = T; say("静态：顶点 %d 三角 %d 块 %d" % (len(A[0]), len(A[5]) // 3, len(T)))
    D.pack(pk); S9 = [to_solid(b) for s in sites for b in s.wall.solids] + [to_solid(b) for b in D.solids]; g, cs, ci = index_solids(S9); pk.head["grid"] = g; pk.put("solids", S9, "<f4"); pk.put("cell_start", cs, "<i4"); pk.put("cell_idx", ci, "<i4"); say("实心盒", len(S9))
    r, Th, Q, own, node, kill, life = raster(sites); pk.put("life", life, "u1"); pk.head["cross"] = CROSSW; pk.head["rect"] = list(r); pk.head["kill"] = kill; pk.put("terr", np.round((Th + 50) * 100), "<u2"); pk.put("ground", Q, "u1"); pk.put("own", own, "u1"); pk.put("node", node, "u1"); say("清楼", kill)
    pk.head["lamps"] = D.lamps; pk.head["marks"] = D.marks; say("写盘 %.2f MB" % (pk.save(OUT) / 1e6)); D.report()


if __name__ == "__main__": main()
