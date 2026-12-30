"""SCN-11 平铺拼花：几种颜色的面拼在同一个高度上，互相切开、谁也不叠谁。
   以前是一层压一层、每层只高几毫米到两厘米：网页是 24 位深度缓冲，几十到两三百米外就分不出前后，两种颜色来回闪。
     tiles / floor     轴对齐的矩形（车行道 + 标线、铺地、站台面）：坐标压缩成格子，再合并成尽量少的矩形
     cut / minus / lay 任意凸多边形（园路、圆广场、花坛沿）：逐边切开，贴图坐标跟着插值，切口两边花纹连着
     clear             线段在一组凸多边形外面的那几段（路边石的立面、裙边用）
     unlid             撤掉 G 刚画的那张顶面（bevel / box 的顶要自己拼花时用）"""
import numpy as np
from kit import *


def _greedy(m):
    """布尔格 → 合并的矩形（行优先）"""
    m = m.copy(); H, W = m.shape; out = []
    for j in range(H):
        i = 0
        while i < W:
            if not m[j, i]: i += 1; continue
            i1 = i
            while i1 < W and m[j, i1]: i1 += 1
            j1 = j + 1
            while j1 < H and m[j1, i:i1].all(): j1 += 1
            m[j:j1, i:i1] = False; out.append((i, j, i1, j1)); i = i1
    return out


def tiles(rect, marks):
    """rect = (x0, z0, x1, z1)；marks = [(x0, z0, x1, z1, 记号)]，后写的盖先写的（记号 False = 挖空）。
       返回 [(x0, z0, x1, z1, 记号；底子是 None)]：正好拼满 rect，互不重叠"""
    a, c, b, d = rect; ms = [(max(q[0], a), max(q[1], c), min(q[2], b), min(q[3], d), q[4]) for q in marks]; ms = [q for q in ms if q[2] - q[0] > 1e-3 and q[3] - q[1] > 1e-3]
    if not ms: return [(a, c, b, d, None)]
    r = lambda v: np.unique(np.round(v, 3)); xs = r([a, b] + [v for q in ms for v in (q[0], q[2])]); zs = r([c, d] + [v for q in ms for v in (q[1], q[3])]); K = np.zeros((len(zs) - 1, len(xs) - 1), int); tag = [None]; key = {"None": 0}
    for q in ms:
        k = repr(q[4])
        if k not in key: key[k] = len(tag); tag.append(q[4])
        i0, i1 = np.searchsorted(xs, np.round([q[0], q[2]], 3)); j0, j1 = np.searchsorted(zs, np.round([q[1], q[3]], 3)); K[j0:j1, i0:i1] = key[k]
    best = None
    for T in (False, True):      # 横着合、竖着合，取块数少的
        o = [(q if not T else (q[1], q[0], q[3], q[2]), k) for k in range(len(tag)) for q in _greedy((K.T if T else K) == k)]
        if best is None or len(o) < len(best): best = o
    return [(float(xs[i0]), float(zs[j0]), float(xs[i1]), float(zs[j1]), tag[k]) for (i0, j0, i1, j1), k in best]


def floor(g, rect, y, layer, col, marks=(), n=UP):
    """一张水平面 + 嵌在里面的色块：marks = [(x0, z0, x1, z1, (层号, 颜色) 或 False)]"""
    for a, c, b, d, t in tiles(rect, [(*q[:4], q[4] if q[4] is False else (int(q[4][0]), tuple(np.round(np.asarray(q[4][1], float), 4).tolist()))) for q in marks]):
        if t is False: continue
        l, k = (layer, col) if t is None else (t[0], np.array(t[1])); g.flat(V(a, y, c), V(b, y, c), V(b, y, d), V(a, y, d), n, l, k)


def ccw(K):
    """凸多边形统一成 x→z 逆时针（z 朝下看是顺时针也无所谓，只要大家一致）"""
    K = np.asarray(K, float)[:, :2]; a = np.dot(K[:, 0], np.roll(K[:, 1], -1)) - np.dot(K[:, 1], np.roll(K[:, 0], -1)); return K if a > 0 else K[::-1]


def _area(p): return .5 * abs(np.dot(p[:, 0], np.roll(p[:, 1], -1)) - np.dot(p[:, 1], np.roll(p[:, 0], -1)))


def cut(p, K):
    """凸多边形 p（每行 x, z, 其它要插值的量…）被凸多边形 K（ccw）切：返回 K 外面的几块"""
    if p[:, 0].max() <= K[:, 0].min() + 1e-6 or p[:, 0].min() >= K[:, 0].max() - 1e-6 or p[:, 1].max() <= K[:, 1].min() + 1e-6 or p[:, 1].min() >= K[:, 1].max() - 1e-6: return [p]
    out = []; q = p
    for i in range(len(K)):
        a, b = K[i], K[(i + 1) % len(K)]; e = b - a; L = np.hypot(*e)
        if L < 1e-6: continue
        s = (e[0] * (q[:, 1] - a[1]) - e[1] * (q[:, 0] - a[0])) / L; s[np.abs(s) < 1e-5] = 0      # > 0 = K 里面
        if (s >= 0).all(): continue
        if (s <= 0).all(): return [p]                                                            # 整块在这条边外面：没碰上，原样还回去（别留下前面白切的刀口）
        I, O = [], []
        for k in range(len(q)):
            u, v, su, sv = q[k], q[(k + 1) % len(q)], s[k], s[(k + 1) % len(q)]
            if su >= 0: I.append(u)
            if su <= 0: O.append(u)
            if su * sv < 0: w = u + (v - u) * (su / (su - sv)); I.append(w); O.append(w)
        out.append(np.array(O)); q = np.array(I)
    return [o for o in out if len(o) >= 3 and _area(o) > 1e-5]


def minus(polys, Ks):
    """一批凸多边形减去一批凸多边形"""
    for K in Ks: polys = [o for p in polys for o in cut(p, K)]
    return polys


def lay(g, y, polys, layer, col, n=UP):
    """水平铺一批凸多边形：每行 (x, z) 或 (x, z, u, v)；没给贴图坐标就按世界坐标铺（同 G.flat）"""
    k = 1 / span(layer)
    for p in polys:
        p = np.asarray(p, float); p = p if p.shape[1] >= 4 else np.concatenate([p[:, :2], p[:, :2] * k], 1); P = np.stack([p[:, 0], np.full(len(p), float(y)), p[:, 1]], 1)
        for i in range(1, len(p) - 1, 2): j = min(i + 2, len(p) - 1); q = [0, i, i + 1, j]; g.quads(P[0], P[i], P[i + 1], P[j], n, layer, p[0, 2:4], p[i, 2:4], p[i + 1, 2:4], p[j, 2:4], col)


def clear(a, b, Ks):
    """线段 a → b 不在任何一个 K 里面的参数区间 [(t0, t1)]"""
    a, b = np.asarray(a, float), np.asarray(b, float); keep = [(0.0, 1.0)]
    for K in Ks:
        t0, t1 = 0.0, 1.0
        for i in range(len(K)):
            p, e = K[i], K[(i + 1) % len(K)] - K[i]; sa = e[0] * (a[1] - p[1]) - e[1] * (a[0] - p[0]); sb = e[0] * (b[1] - p[1]) - e[1] * (b[0] - p[0])
            if sa < 0 and sb < 0: t0, t1 = 1.0, 0.0; break
            if sa < 0: t0 = max(t0, sa / (sa - sb))
            elif sb < 0: t1 = min(t1, sa / (sa - sb))
        if t1 - t0 > 1e-6: keep = [(u, v) for q0, q1 in keep for u, v in ((q0, min(q1, t0)), (max(q0, t1), q1)) if v - u > 1e-4]
    return keep


def unlid(g, k=1):
    """撤掉 g 最后画的 k 张四边形（一次 flat / slab 一张）"""
    for _ in range(k):
        for q in (g.P, g.Nn, g.U, g.L, g.C, g.I): q.pop()
        g.n -= 4


def sound(A):
    """weld() 之后丢掉两个角重合的三角形（slab 画三角形、扇形收尾时带出来的空三角，不画东西但照样占数）"""
    I = A[5].reshape(-1, 3); ok = (I[:, 0] != I[:, 1]) & (I[:, 1] != I[:, 2]) & (I[:, 2] != I[:, 0]); return (*A[:5], I[ok].ravel()), int((~ok).sum())
