"""MC-01 樱丘街区 · 离线几何工具：沿用 city_coast/geo.py 的 G（box / beam / face / pane / sweep / prism / card…），换成街区自己的贴图层表，
   再加几样城里常用的（墙上开洞、倒角盒、斜屋顶、檐沟、AO）。单位米，原点在脚下，正面朝 +z；y 向上。
   顶点：颜色 RGB × 贴图；COLOR.a = 1 − 自发光（C 的第 4 个参数 e 就是自发光 0~1）。地面层（GROUND 集合）的 a = 1 − 花瓣密度。"""
import os, sys, json, gzip, struct
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.abspath(HERE + "/../..")
sys.path.insert(0, HERE + "/../city_coast")
import geo
from geo import G as _G, V, C, dim

# ---- 贴图层：名字 = 层号；SPAN = 一张图铺几米；贴图本身画到浅而近中性，颜色靠顶点色（带 * 的自带颜色，顶点色给白就行） ----
NAMES = ["ASPHALT", "REDLANE", "HERRING", "SLAB", "GUTTER", "CURB", "STONEWALL", "BLOCKWALL", "BRICK", "PLANK_H",
         "PLANK_V", "PLASTER", "TILE_V", "KAWARA", "METALROOF", "CONCRETE", "GRASS", "SOIL", "CHECKER", "WOOD",
         "LATTICE", "SIDING", "TILE_S", "SHUTTER", "DIAGBLOCK", "PAVE_S", "CORRUG", "ROOFTAR"]
SPAN = [4, 4, 1.44, 2.4, 1.2, 2, 3, 1.6, 1.2, 1.6, 1.6, 4, 1.2, 2, 2, 4, 3, 3, .8, 2, 1, 1.6, 1.2, 1, 2.4, 2.4, 1.2, 4]
"""ASPHALT 深灰沥青细颗粒 · REDLANE 红色自行车道漆* · HERRING 人字红砖* · SLAB 人行道大石板 · GUTTER 排水侧沟预制板（每 0.6 m 一缝，v 方向=沿路） · CURB 路沿石（每 1 m 一缝）
   STONEWALL 乱石挡墙 · BLOCKWALL 砌块围墙（0.4×0.2 顺砖错缝） · BRICK 红砖墙* · PLANK_H 横向鱼鳞木板 · PLANK_V 竖向木板 · PLASTER 抹灰墙（很淡） · TILE_V 竖长条瓷砖
   KAWARA 日式黑瓦 · METALROOF 竖向咬口铁皮屋面 · CONCRETE 清水混凝土 · GRASS 草地* · SOIL 泥土* · CHECKER 便利店蓝白棋盘地砖* · WOOD 木纹（家具 / 梁柱） · LATTICE 木格栅（深缝）
   SIDING 横向外墙板（浅缝） · TILE_S 小方瓷砖 · SHUTTER 卷帘门 · DIAGBLOCK 斜铺护坡块 · PAVE_S 小方石 / 方砖铺地 · CORRUG 波纹铁皮 · ROOFTAR 平屋顶防水层"""
for _i, _n in enumerate(NAMES): globals()[_n] = _i
NL = len(NAMES)
FLAT = -1; SIGN = 100; GOODS = 101; HAZARD = 31 + 100 + 50  # 181 黄黑斜纹（程序画）
WIRE = 190                                                   # 电线（不吃投影）
GROUND = {ASPHALT, REDLANE, HERRING, SLAB, GUTTER, CURB, GRASS, SOIL, PAVE_S}
span = lambda l: SPAN[int(l)] if 0 <= l < NL else 1.0
geo.span = span; geo.SPAN = SPAN

WHITE = C(.94, .94, .93); CREAM = C(.95, .91, .82); DARK = C(.16, .16, .19); BLACK = C(.09, .09, .11); GREY = C(.62, .64, .68); STEEL = C(.72, .75, .79)
WOODC = C(.72, .46, .29); WOODD = C(.34, .22, .17); GREENP = C(.19, .44, .31); REDP = C(.82, .20, .16); YELP = C(.97, .74, .10); ORANGE = C(.93, .42, .16); BLUEP = C(.12, .34, .70); TERRA = C(.78, .38, .25)
UP = V(0, 1, 0)
"""四个朝向：(右方向 u, 外法线 n)。S=+z 面（正面）N=−z 面 E=+x 面 W=−x 面"""
S_, N_, E_, W_ = (V(1, 0, 0), V(0, 0, 1)), (V(-1, 0, 0), V(0, 0, -1)), (V(0, 0, -1), V(1, 0, 0)), (V(0, 0, 1), V(-1, 0, 0))


def mix(a, b, k): return np.asarray(a, float) * (1 - k) + np.asarray(b, float) * k


class G(_G):
    """在 city_coast 的 G 上加几样。solids：要挡人 / 要能站上去的旋转盒，跟着 add() 一起变换；烘焙时收走。"""
    def __init__(s): super().__init__(); s.solids = []; s.lamps = []; s.marks = []

    # ---- 碰撞：局部坐标的盒子（中心 x, z，底 y0，尺寸 w, h, d，绕 y 转 yaw）；h2 = 另一头（+x 端）的顶高，做斜面用
    def solid(s, p, size, yaw=0.0, h2=None):
        s.solids.append([float(p[0]), float(p[1]), float(p[2]), float(size[0]), float(size[1]), float(size[2]), float(yaw), float(size[1] if h2 is None else h2)])

    def add(s, o, pos=(0, 0, 0), yaw=0.0, sc=1.0, tint=None):
        super().add(o, pos, yaw, sc, tint); c, d = np.cos(yaw), np.sin(yaw); pos = np.asarray(pos, float); R = lambda x, y, z: (c * x * sc + d * z * sc + pos[0], y * sc + pos[1], -d * x * sc + c * z * sc + pos[2])
        for x, y, z, w, h, dd, a, h2 in getattr(o, "solids", []): q = R(x, y, z); s.solids.append([q[0], q[1], q[2], w * sc, h * sc, dd * sc, a + yaw, h2 * sc])
        for l in getattr(o, "lamps", []): s.lamps.append(R(*l))
        for k, l in getattr(o, "marks", []): s.marks.append((k, R(*l)))

    # ---- 带上缘亮边、下缘暗边的盒子：日系「深缝 + 亮倒角」的省面做法（倒角 b 米，只做上面四条）
    def tub(s, p, size, yaw=0.0, layer=FLAT, lo=C(1, 1, 1), hi=None):
        """没有顶的方盒：上面还要盖一层的（倒角盒、花箱），藏着的那张顶不画，免得和盖子抢深度（SCN-11）"""
        p = np.asarray(p, float); w, h, d = size; cy, sy = np.cos(yaw), np.sin(yaw); X = V(cy, 0, -sy); Z = V(sy, 0, cy); hi = lo if hi is None else hi
        for u, n, a, e in ((X, Z, w, d), (-X, -Z, w, d), (-Z, X, d, w), (Z, -X, d, w)): s.face(p - u * a / 2 + n * e / 2, u, a, h, n, layer, lo, hi)
    def bevel(s, p, size, yaw=0.0, layer=FLAT, c=C(1, 1, 1), b=.03, k=1.12, top=None, topc=None, bed=None):
        """bed = (x0, x1, z0, z1, 颜色)：顶上齐平嵌一块别的颜色（花池的土），以盒中心为原点；顶面让出这块，不叠（SCN-11）"""
        p = np.asarray(p, float); w, h, d = size; s.tub(p, (w, h - b, d), yaw, layer, dim(c, .92), c); cy, sy = np.cos(yaw), np.sin(yaw); X = V(cy, 0, -sy); Z = V(sy, 0, cy)
        q = lambda a, y, e: p + X * a + Z * e + V(0, y, 0); w2, d2 = w / 2, d / 2; hc = np.clip(dim(c, k), 0, 1)
        O = [q(-w2, h - b, d2), q(w2, h - b, d2), q(w2, h - b, -d2), q(-w2, h - b, -d2)]; I = [q(-w2 + b, h, d2 - b), q(w2 - b, h, d2 - b), q(w2 - b, h, -d2 + b), q(-w2 + b, h, -d2 + b)]; N = [Z, X, -Z, -X]
        for i in range(4): j = (i + 1) % 4; s.slab(O[i], O[j], I[j], I[i], FLAT, hc, n=N[i] + UP)
        la, tc = layer if top is None else top, hc if topc is None else topc
        if bed is None: s.flat(I[0], I[1], I[2], I[3], UP, la, tc); return
        a0, a1, b0, b1, bc = bed; w2 -= b; d2 -= b; a0, a1, b0, b1 = max(a0, -w2), min(a1, w2), max(b0, -d2), min(b1, d2)
        for x0, x1, z0, z1, l, cc in ((-w2, a0, -d2, d2, la, tc), (a1, w2, -d2, d2, la, tc), (a0, a1, -d2, b0, la, tc), (a0, a1, b1, d2, la, tc), (a0, a1, b0, b1, FLAT, bc)):
            if x1 - x0 > .004 and z1 - z0 > .004: s.flat(q(x0, h, z1), q(x1, h, z1), q(x1, h, z0), q(x0, h, z0), UP, l, cc)

    # ---- 墙面开洞：o = 左下角（从外面看）、u 右方向、n 外法线，宽 w 高 h；holes = [(x0, y0, w, h)] 局部坐标。洞四周做进深 dp 的侧壁
    def wall(s, o, u, n, w, h, layer, c, holes=(), dp=.18, hi=None, rc=None, reveal=True):
        o, u, n = (np.asarray(v, float) for v in (o, u, n)); hi = c if hi is None else hi; xs = sorted({0.0, float(w), *[x for q in holes for x in (q[0], q[0] + q[2])]}); rc = dim(c, .72) if rc is None else rc
        for a, b in zip(xs[:-1], xs[1:]):
            m = (a + b) / 2; hs = sorted([(q[1], q[1] + q[3]) for q in holes if q[0] < m < q[0] + q[2]]); y = 0.0
            for y0, y1 in hs + [(h, h)]:
                if y0 - y > 1e-4: k0, k1 = y / h, y0 / h; s.face(o + u * a + UP * y, u, b - a, y0 - y, n, layer, mix(c, hi, k0), mix(c, hi, k1))
                y = max(y, y1)
        if reveal:
            for x, y, ww, hh in holes:
                a = o + u * x + UP * y; b = a + u * ww; i = -n * dp; t = UP * hh
                s.slab(a, a + i, a + i + t, a + t, FLAT, rc, n=u); s.slab(b, b + i, b + i + t, b + t, FLAT, rc, n=-u); s.slab(a + t, b + t, b + t + i, a + t + i, FLAT, dim(rc, .8), n=-UP)
                if y > .02: s.slab(a, b, b + i, a + i, FLAT, np.clip(dim(c, 1.06), 0, 1), n=UP)

    # ---- 竖着的薄条（框、柱）贴在墙上：o 左下角，凸出 t
    def strip(s, o, u, n, w, h, t, c, layer=FLAT):
        o, u, n = (np.asarray(v, float) for v in (o, u, n)); p = o + n * t; s.face(p, u, w, h, n, layer, dim(c, .95), c); s.slab(o, p, p + UP * h, o + UP * h, layer, dim(c, .8), n=-u); q = o + u * w; s.slab(q, q + n * t, q + n * t + UP * h, q + UP * h, layer, dim(c, .8), n=u)
        s.slab(o + UP * h, o + u * w + UP * h, p + u * w + UP * h, p + UP * h, layer, np.clip(dim(c, 1.1), 0, 1), n=UP); s.slab(o, o + u * w, p + u * w, p, layer, dim(c, .6), n=-UP)

    # ---- 圆管（消防栓、弯管护栏、落水管）：pts 折线，半径 r，k 边
    def tube(s, pts, r, c, k=6, c2=None):
        P = np.asarray(pts, float); n = len(P); T = np.gradient(P, axis=0); T /= np.linalg.norm(T, axis=1)[:, None]; a = np.arange(k + 1) * 2 * np.pi / k; ref = V(0, 1, 0) if abs(T[0] @ UP) < .9 else V(1, 0, 0); X = np.cross(T[0], ref); X /= np.linalg.norm(X); Q = []; N = []
        for i in range(n): X = X - T[i] * (X @ T[i]); X /= np.linalg.norm(X); Y = np.cross(T[i], X); d = np.cos(a)[:, None] * X + np.sin(a)[:, None] * Y; N.append(d); Q.append(P[i] + d * (r[i] if np.ndim(r) else r))
        Q = np.array(Q); N = np.array(N); i, j = np.meshgrid(np.arange(n - 1), np.arange(k), indexing="ij"); i = i.ravel(); j = j.ravel(); shade = lambda d: np.asarray(c, float)[None] * np.concatenate([np.repeat((.86 + .14 * d[:, 1:2]), 3, 1), np.ones((len(d), 1))], 1)
        s.raw([Q[i, j], Q[i + 1, j], Q[i + 1, j + 1], Q[i, j + 1]], [N[i, j], N[i + 1, j], N[i + 1, j + 1], N[i, j + 1]], [shade(N[i, j]), shade(N[i + 1, j]), shade(N[i + 1, j + 1]), shade(N[i, j + 1])])
        for e, sg in ((0, -1), (n - 1, 1)):
            for q in range(1, k - 1, 2): s.slab(Q[e, 0], Q[e, q], Q[e, min(q + 1, k)], Q[e, min(q + 2, k)] if q + 2 <= k else Q[e, min(q + 1, k)], FLAT, c, n=T[e] * sg)

    # ---- 图集里的一块贴到墙上：kind = SIGN / GOODS，rect = (u0, v0, u1, v1) 0~1
    def atlas(s, o, u, n, w, h, kind, rect, c=C(1, 1, 1, .06), up=UP):
        o, u, n = (np.asarray(v, float) for v in (o, u, n)); x0, y0, x1, y1 = rect; t = np.asarray(up, float) * h
        s.quads(o, o + u * w, o + u * w + t, o + t, n, kind, (x0, y1), (x1, y1), (x1, y0), (x0, y0), c)


# ---------------------------------------------------------------- 写 / 读数据块（CST1：和 coast.bin 同一种容器）
class Pack:
    def __init__(s): s.b = []; s.head = {}
    def put(s, name, a, t): raw = np.ascontiguousarray(np.asarray(a).astype(t)).tobytes(); s.b.append((name, gzip.compress(raw, 9, mtime=0), len(raw)))
    def mesh(s, name, A):
        """压缩写法：位置 f32；法线 i8×4；UV f32（1/512 米取整）；层号 + 颜色 = u8×4 + i16"""
        P, N, U, L, Cc, I = A; s.put(name + ".pos", np.round(P * 1000) / 1000, "<f4"); s.put(name + ".nrm", np.round(N * 64) / 64, "<f4"); s.put(name + ".uv", np.round(U * 1024) / 1024, "<f4"); s.put(name + ".lay", np.round(L * 100) / 100, "<f4")
        s.put(name + ".col", np.clip(np.round(Cc * 255), 0, 255), "u1"); s.put(name + ".idx", I, "<i4")
    def save(s, path):
        off = 0; idx = []
        for n, b, raw in s.b: idx.append([n, off, len(b), raw]); off += len(b)
        s.head["blocks"] = idx; j = json.dumps(s.head, ensure_ascii=False, default=lambda o: o.item() if hasattr(o, "item") else o.tolist()).encode()
        with open(path, "wb") as f: f.write(b"MCH1" + struct.pack("<I", len(j)) + j); [f.write(b) for _, b, _ in s.b]
        return os.path.getsize(path)


def split(A, size):
    """按三角形中心分格；返回 大表 + [格 x, z, 顶点起, 顶点数, 索引起, 索引数]"""
    P, Nn, U, La, Cc, I = A; t = I.reshape(-1, 3); c = P[t].mean(1); k = np.floor(c[:, [0, 2]] / size).astype(int); key = (k[:, 0] + 256) * 1024 + (k[:, 1] + 256); out = [[] for _ in range(6)]; T = []; v0 = i0 = 0
    for q in np.unique(key):
        tt = t[key == q]; u, inv = np.unique(tt, return_inverse=True); T.append([int(q // 1024 - 256), int(q % 1024 - 256), v0, len(u), i0, int(tt.size)])
        for i, x in enumerate((P, Nn, U, La, Cc)): out[i].append(x[u])
        out[5].append(inv.ravel()); v0 += len(u); i0 += int(tt.size)
    return [np.concatenate(o) for o in out], T


def layer_last(A, T, layer):
    """split() 之后把每格里某一层的顶点和三角挪到最后；返回新大表 + 每格 [别的层的顶点数, 索引数]，游戏里就能不拷顶点、单独拿出这一层"""
    A = [x.copy() for x in A]; cut = []
    for _, _, v0, nv, i0, ni in T:
        v, i = slice(v0, v0 + nv), slice(i0, i0 + ni); mine = np.round(A[3][v]) == layer; o = np.argsort(mine, kind="stable"); back = np.empty(nv, A[5].dtype); back[o] = np.arange(nv)
        t = A[5][i].reshape(-1, 3); far = mine[t]; assert (far.all(1) == far.any(1)).all()      # 一个三角不会跨两层
        A[5][i] = back[t[np.argsort(far[:, 0], kind="stable")]].ravel()
        for k in range(5): A[k][v] = A[k][v][o]
        cut.append([int((~mine).sum()), int((~far[:, 0]).sum()) * 3])
    return A, cut


def tris(g): return len(g.arrays()[5]) // 3
