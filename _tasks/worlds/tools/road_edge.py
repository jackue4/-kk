"""SCN-12 画出来的路边线：照路的中心线重算，直段是直的、弯是圆弧。纽约 / 金门 / 东京塔三张图共用。
用法：python -I -X utf8 _tasks/worlds/tools/road_edge.py nyc sfgate tokyo_tower     （在 游戏源码/ 下跑；三个 bake.py 末尾也会调）

原来的路边 = 1 米格的「道路」地类抹平后按 0.5 切：中心线每个接头都带一个折、人行道的 2 米线也算路，所以一路是波浪和碎块。
这里只读 worlds/<区>/raw/osm/ways.json 的中心线和 bake 用的同一张宽度表，改写 *_cls.bin.gz 里只给画面用的字节：
  G = 到路边的距离：128 = 路边、路里更大，127 级 = RANGE 米（着色器：d = (g * 255 - 128) / 127 * RANGE）
  A（只有纽约）= 斑马线，见 crosswalks()；B（只有纽约）= 草坪，见 lawns()；纽约外圈 4 米一格的 G 见 nyc_far()
地类（R）和别的字节一个不动。东京塔另外重画车道虚线（paint.bin.gz）、去掉细节网格里不成样子的斑马线。

做法：同一条街的几段接成一条链 → 拟合成「直线 + 相切的圆弧」→ 按宽度算到路边的准确距离 → 街角倒圆 → 每格存格心的距离。
距离在直边附近是线性的，着色器双线性插值出来就是一条准直线；覆盖率（抹平的 0 / 1）做不到。
"""
import gzip
import json
import math
import os
import sys

import cv2
import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
WORLDS = os.path.join(ROOT, "_tasks", "worlds")
RANGE = 4.0                 # G 通道的量程（米），一级约 3 厘米
CAP = RANGE + 0.3
HALF = 512                  # 核心区半边（三张图一样）

# 拟合：残差的尺度（直线 / 圆弧，米）、每多一段的代价、最短的直线 / 圆弧；半径大于 R_FLAT 的弧至少 FLAT_LEN 长，不然就是抖
SIG_L, SIG_A, LAM_L, LAM_A = 0.33, 0.30, 22.0, 25.0
L_MIN, A_MIN, R_MIN, R_FLAT, FLAT_LEN, CORNER = 6.0, 2.0, 1.8, 45.0, 24.0, 11.0


# ================================================================ 折线小工具

def arc(p):
    return np.r_[0, np.cumsum(np.hypot(*np.diff(p, axis=0).T))]


def resample(p, step):
    s = arc(p)
    t = np.linspace(0, s[-1], max(2, int(round(s[-1] / step)) + 1))
    return np.stack([np.interp(t, s, p[:, 0]), np.interp(t, s, p[:, 1])], 1)


def turn(u, v):
    """u 转到 v 的角（弧度，带符号）"""
    return math.atan2(u[0] * v[1] - u[1] * v[0], u[0] * v[0] + u[1] * v[1])


def unit(v):
    return v / max(float(np.hypot(*v)), 1e-9)


def heading(p, end, reach=8.0):
    """链在某一头往外的方向（看 reach 米，不只看最后一小段）"""
    q = p if end else p[::-1]
    s = arc(q)
    k = np.searchsorted(s, max(s[-1] - reach, 0.0), side="right") - 1
    return unit(q[-1] - q[min(k, len(q) - 2)])


# ================================================================ 接链

def link(ways):
    """ways = [{"p": n×2, "w": 宽, "name": 名字}]，共用端点的接成链。同名的先接，再按转角小的接；一个端点只接一次。
    返回 [{"p", "w": 每段的 [起点里程, 终点里程, 宽], "ends": (头 / 尾齐头切), "closed"}]"""
    key = lambda q: (round(float(q[0]), 2), round(float(q[1]), 2))
    at, used = {}, {}
    for i, w in enumerate(ways):
        for e in (0, 1):
            at.setdefault(key(w["p"][-e]), []).append((i, e))
        for q in w["p"]:
            used[key(q)] = used.get(key(q), 0) + 1
    mate, through = {}, set()
    for node, ends in at.items():
        cand = []
        for a in range(len(ends)):
            for b in range(a + 1, len(ends)):
                (i, e), (j, f) = ends[a], ends[b]
                if i == j:
                    continue
                t = abs(turn(heading(ways[i]["p"], e), -heading(ways[j]["p"], f)))
                same = ways[i]["name"] == ways[j]["name"] != ""
                if t < math.radians(100 if len(ends) == 2 else 40 if same else 22):
                    cand.append((not same, abs(ways[i]["w"] - ways[j]["w"]) > 4, t, (i, e), (j, f)))
        for *_, a, b in sorted(cand):
            if a not in mate and b not in mate:
                mate[a], mate[b] = b, a
                through.add(node)
    out, seen = [], set()

    def walk(i, e):
        """从 i 的 e 头进去，一直走到没有下家"""
        run = []
        while i not in seen:
            seen.add(i)
            run.append((i, e))
            nxt = mate.get((i, 1 - e))
            if nxt is None:
                break
            i, e = nxt
        return run
    order = [(i, e) for i in range(len(ways)) for e in (0, 1) if (i, e) not in mate] + [(i, 0) for i in range(len(ways))]
    for i, e in order:
        if i in seen:
            continue
        run = walk(i, e)
        pts, ws, s = [], [], 0.0
        for i, e in run:
            q = ways[i]["p"][::-1] if e else ways[i]["p"]
            ln = arc(q)[-1]
            ws.append([s, s + ln, ways[i]["w"]])
            s += ln
            pts.append(q if not pts else q[1:])
        p = np.vstack(pts)
        closed = len(p) > 3 and key(p[0]) == key(p[-1])
        # 断头，或者接在一条直着过去的路上的：齐头切（切口在人家路中间）；几条路的头凑在一起的：圆头
        out.append({"p": p, "w": ws, "closed": closed, "ends": tuple(used[k] < 2 or k in through or used[k] > len(at[k]) for k in (key(p[0]), key(p[-1])))})
    return out


# ================================================================ 拟合：直线 + 相切圆弧

def _tables(p, W, step):
    """第 i..i+k 个点拟合成一条直线 / 一段圆弧的代价（前缀和一次算完）"""
    n = len(p)
    c0 = p.mean(0)
    x, z = (p - c0).T
    s = x * x + z * z
    M = [np.r_[0, np.cumsum(v)] for v in (np.ones(n), x, z, x * x, x * z, z * z, s * x, s * z, s, s * s)]
    i = np.arange(n)[:, None]
    j = i + np.arange(1, W + 1)[None] + 1
    ok = j <= n
    jj = np.minimum(j, n)
    C, X, Z, XX, XZ, ZZ, SX, SZ, S, SS = [m[jj] - m[i] for m in M]
    C = np.maximum(C, 1)
    a, b, c = XX - X * X / C, XZ - X * Z / C, ZZ - Z * Z / C
    line = np.maximum((a + c) / 2 - np.sqrt(np.maximum(((a - c) / 2) ** 2 + b * b, 0)), 0)
    d, e, g = SX - S * X / C, SZ - S * Z / C, SS - S * S / C
    det = a * c - b * b
    good = det > 1e-6 * np.maximum(a + c, 1e-9) ** 2
    dt = np.where(good, det, 1)
    u, v = (d * c - e * b) / dt, (e * a - d * b) / dt
    cx, cz = u / 2, v / 2
    R2 = np.maximum((S - u * X - v * Z) / C + cx * cx + cz * cz, 1e-6)
    R = np.sqrt(R2)
    res = np.maximum(g - u * d - v * e, 0) / (4 * R2)
    L = (j - 1 - i) * step
    cl = np.where(ok & (L >= L_MIN), line * step / SIG_L ** 2 + LAM_L, 1e18)
    flat = (R > R_FLAT) & (L < FLAT_LEN)
    ca = np.where(ok & good & (L >= A_MIN) & (R > R_MIN) & (R < 900) & ~flat & (L / R < 3.6), res * step / SIG_A ** 2 + LAM_A, 1e18)
    return cl, ca, cx + c0[0], cz + c0[1], R


def _segment(p, step, wmax=300.0):
    """动态规划：整条链切成若干直线 / 圆弧，总代价最小"""
    n = len(p)
    W = min(n - 1, int(wmax / step))
    cl, ca, cx, cz, R = _tables(p, W, step)
    best = np.full(n, 1e18)
    best[0] = 0
    fr, kind = np.zeros(n, int), np.zeros(n, int)
    for j in range(1, n):
        i = np.arange(max(0, j - W), j)
        k = j - i - 1
        a, b = best[i] + cl[i, k], best[i] + ca[i, k]
        qa, qb = int(a.argmin()), int(b.argmin())
        q = int(b[qb] < a[qa])
        best[j], fr[j], kind[j] = (a[qa], b[qb])[q], i[(qa, qb)[q]], q
        stub = best[max(0, j - 2)] + 60.0            # 两米零头，什么都拟合不上
        if best[j] > stub:
            best[j], fr[j], kind[j] = stub, max(0, j - 2), 2
    out, j = [], n - 1
    while j > 0:
        i = int(fr[j])
        out.append((int(kind[j]), i, j, (cx[i, j - i - 1], cz[i, j - i - 1], R[i, j - i - 1])))
        j = i
    return out[::-1]


def _fit_line(q):
    w = np.ones(len(q))
    for _ in range(5):
        c = (q * w[:, None]).sum(0) / w.sum()
        u = np.linalg.svd((q - c) * np.sqrt(w)[:, None], full_matrices=False)[2][0]
        u = u if u @ (q[-1] - q[0]) > 0 else -u
        w = 1 / np.maximum(1, np.abs((q - c) @ np.array([-u[1], u[0]])) / 0.25)
    return c, u


def _tangents(q, closed, step):
    """链 → 切线列 [点, 方向, 代表的直段长]：直段一条，圆弧两头（大弯中间再加）各一条"""
    P = []
    S = [s for s in _segment(q, step) if s[0] < 2]
    for kd, i, j, (cx, cz, r) in S:
        if kd == 0:
            c, u = _fit_line(q[i:j + 1])
            P.append({"line": True, "mid": [[c, u, float((q[j] - q[i]) @ u)]], "a": (c, u), "b": (c, u)})
            continue
        c = np.array([cx, cz])
        a, b, m = q[i] - c, q[j] - c, q[(i + j) // 2] - c
        tot = turn(a, m) + turn(m, b)
        a0 = math.atan2(a[1], a[0])

        def tg(th, c=c, r=r, sg=np.sign(tot)):
            return [c + r * np.array([math.cos(th), math.sin(th)]), sg * np.array([-math.sin(th), math.cos(th)]), 0.0]
        k = max(1, int(math.ceil(abs(tot) / math.radians(85))))
        P.append({"line": False, "mid": [tg(a0 + tot * e / k) for e in range(1, k)], "a": tg(a0), "b": tg(a0 + tot)})
    T = []
    for k, x in enumerate(P):
        y = P[k - 1] if (k or closed) and len(P) > 1 else None
        if y is None:
            if not x["line"] and not closed:
                T.append(x["a"])
        elif abs(turn(y["b"][1], x["a"][1])) > math.radians(CORNER):
            T += ([] if y["line"] else [y["b"]]) + ([] if x["line"] else [x["a"]])
        elif not y["line"] and not x["line"]:
            T.append([(y["b"][0] + x["a"][0]) / 2, unit(y["b"][1] + x["a"][1]), 0.0])
        T += x["mid"]
    if P and not closed and not P[-1]["line"]:
        T.append(P[-1]["b"])
    if closed and len(T) > 3:                        # 闭合的从直段中间剪开：头尾是同一条直段
        T = T[1:] + T[:1]
    k = 0
    while k < len(T) - 1:                            # 本来是一条直街、被切成两段的并回去
        a, b = T[k], T[k + 1]
        d = b[0] - a[0]
        off = max(abs(d[0] * u[1] - d[1] * u[0]) for u in (a[1], b[1]))
        if a[2] > 0 and b[2] > 0 and abs(turn(a[1], b[1])) < math.radians(2.2) and off < 0.5:
            w = a[2] + b[2]
            T[k:k + 2] = [[(a[0] * a[2] + b[0] * b[2]) / w, unit(a[1] * a[2] + b[1] * b[2]), w]]
        else:
            k += 1
    return T


def _assemble(q, T, closed, r_min, tol=0.35, step=0.25):
    """相邻两条切线的交点上放一段圆弧（半径尽量贴着原来的弯，两段弧挤不下就按比例缩）→ 没有折角的折线"""
    m = len(T)
    n = m if closed else m - 1

    def cross(a, b):
        cr = a[1][0] * b[1][1] - a[1][1] * b[1][0]
        ang = math.atan2(cr, a[1] @ b[1])
        if abs(cr) < 2e-3:
            return None, ang
        w = b[0] - a[0]
        return a[0] + a[1] * ((w[0] * b[1][1] - w[1] * b[1][0]) / cr), ang
    V = [cross(T[k], T[(k + 1) % m]) for k in range(n)]
    R, L = [], []
    for p, ang in V:
        h = min(abs(ang) / 2, 1.5)
        if p is None or h < 1e-3:
            R.append(0.0)
            L.append(0.0)
            continue
        e = 1 / math.cos(h) - 1
        near = float(np.sqrt(((q - p) ** 2).sum(1).min()))
        R.append(min(tol / e, 700.0) if abs(ang) < math.radians(12) else float(np.clip(near / e, r_min, 900.0)))
        L.append(R[-1] * math.tan(h))
    for _ in range(12):
        for k in range(m):
            if not closed and k in (0, m - 1):
                continue
            a, b = (k - 1) % n, k % n
            if V[a][0] is None or V[b][0] is None:
                continue
            room = max(float((V[b][0] - V[a][0]) @ T[k][1]), 0.02)
            if L[a] + L[b] > room:
                lo = min(L[a], L[b], room / 2)
                na, nb = (lo, room - lo) if L[a] <= L[b] else (room - lo, lo)
                R[a] *= na / max(L[a], 1e-9)
                R[b] *= nb / max(L[b], 1e-9)
                L[a], L[b] = na, nb
    pts = []
    if not closed:
        pts.append(T[0][0] + T[0][1] * ((q[0] - T[0][0]) @ T[0][1]))
    for k, (p, ang) in enumerate(V):
        if p is None:
            continue
        if R[k] < 0.05:
            pts.append(p)
            continue
        a = p - T[k][1] * L[k]
        c = a + np.array([-T[k][1][1], T[k][1][0]]) * (R[k] if ang > 0 else -R[k])
        th = math.atan2(*(a - c)[::-1]) + np.linspace(0, ang, max(2, int(abs(ang) * R[k] / step) + 1))
        pts += list(c + R[k] * np.stack([np.cos(th), np.sin(th)], 1))
    if closed:
        pts.append(pts[0])
    else:
        pts.append(T[-1][0] + T[-1][1] * ((q[-1] - T[-1][0]) @ T[-1][1]))
    return np.array(pts, float)


def _gap(q, p):
    """q 每个点到折线 p 的距离"""
    a, u = p[:-1], np.diff(p, axis=0)
    l2 = np.maximum((u * u).sum(1), 1e-12)
    out = []
    for b in np.array_split(q, len(q) // 200 + 1):
        t = np.clip(((b[:, None] - a) * u).sum(2) / l2, 0, 1)
        out.append(np.sqrt(((b[:, None] - a - u * t[..., None]) ** 2).sum(2).min(1)))
    return np.concatenate(out)


def design(c, straight=0.5, step=1.0):
    """一条链的设计中心线：c["line"] = 折线（直段两点、弧段加密），c["miss"] = 离原数据最远几米。
    整条链离一条直线都不到 straight 米的，就是一条直街"""
    q = resample(c["p"], step)
    if not c["closed"]:
        o, u = _fit_line(q)
        off = np.abs((q - o) @ np.array([-u[1], u[0]])).max()
        if off < straight:
            c["line"], c["miss"] = np.array([o + u * ((e - o) @ u) for e in (q[0], q[-1])]), float(off)
            return c
    if c["closed"]:                                  # 闭合的从最直的地方剪开
        n = len(q) - 1
        t = np.roll(q[:-1], -4, 0) - np.roll(q[:-1], 4, 0)
        h = np.abs(np.angle(np.exp(1j * (np.roll(np.arctan2(t[:, 1], t[:, 0]), -4) - np.roll(np.arctan2(t[:, 1], t[:, 0]), 4)))))
        k = int(np.convolve(np.r_[h, h, h], np.ones(9) / 9, "same")[n:2 * n].argmin())
        q = np.vstack([np.roll(q[:-1], -k, 0), q[k:k + 1]])
    knee = thin(q, 0.35)                             # 拟合不上的（回头弯、小环）：抽掉小折的折线，拐点倒圆
    legs = [[(a + b) / 2, unit(b - a), 0.0] for a, b in zip(knee[:-1], knee[1:])]
    c["line"], c["miss"] = c["p"], 0.0
    for T in (_tangents(q, c["closed"], step) if len(q) > 7 else [], legs):
        if len(T) >= (3 if c["closed"] else 1):
            p = _assemble(q, T, c["closed"], r_min=3.0)
            miss = max(_gap(q, p).max(), _gap(resample(p, step), q).max())
            if miss < 1.6:
                c["line"], c["miss"] = thin(p, 0.01), float(miss)
                break
    return c


# ================================================================ 距离场

class Field:
    """格子 (x0 + i·st, z0 + j·st) 上的「到路边几米，路里为正」；没算到的地方是 -far"""

    def __init__(self, x0, z0, nx, nz, st, far=12.0):
        self.x0, self.z0, self.st, self.far = x0, z0, st, far
        self.d = np.full((nz, nx), -far, np.float32)

    def window(self, lo, hi):
        a = np.maximum(np.ceil((np.array([lo[0] - self.x0, lo[1] - self.z0])) / self.st), 0).astype(int)
        b = np.minimum(np.floor((np.array([hi[0] - self.x0, hi[1] - self.z0])) / self.st) + 1, self.d.shape[::-1]).astype(int)
        if (b <= a).any():
            return None, None, None
        X = (self.x0 + np.arange(a[0], b[0]) * self.st).astype(np.float32)
        Z = (self.z0 + np.arange(a[1], b[1]) * self.st).astype(np.float32)[:, None]
        return np.s_[a[1]:b[1], a[0]:b[0]], X, Z

    def band(self, line, w, flat=(True, True), cut=24.0):
        """沿折线铺一条路。w = 宽，或者每个点一个宽；flat = 头 / 尾齐头切，不然是圆头"""
        hw = np.broadcast_to(np.asarray(w, float) / 2, (len(line),))
        for k in range(len(line) - 1):
            a, b, ha, hb = line[k], line[k + 1], hw[k], hw[k + 1]
            ln = float(np.hypot(*(b - a)))
            if ln < 1e-6:
                continue
            u = (b - a) / ln
            n = max(1, int(ln / cut))
            for i in range(n):                       # 长段切开，窗口小
                t0, t1 = ln * i / n, ln * (i + 1) / n
                p0, p1 = a + u * t0, a + u * t1
                r = max(ha, hb) + self.far
                s, X, Z = self.window(np.minimum(p0, p1) - r, np.maximum(p0, p1) + r)
                if s is None:
                    continue
                t = (X - a[0]) * u[0] + (Z - a[1]) * u[1]
                v = np.abs((Z - a[1]) * u[0] - (X - a[0]) * u[1])
                tc = np.clip(t, t0, t1)
                e = ha + (hb - ha) * tc / ln
                d = e - np.hypot(v, t - tc)
                for on, over in ((flat[0] and k == 0 and i == 0, -t), (flat[1] and k == len(line) - 2 and i == n - 1, t - ln)):
                    if on:
                        side = v - e
                        box = np.where((side < 0) & (over < 0), np.minimum(-side, -over), -np.hypot(np.maximum(side, 0), np.maximum(over, 0)))
                        d = np.where(over > -e, box, d)
                np.maximum(self.d[s], d, out=self.d[s])

    def sample(self, x, z):
        fx, fz = (x - self.x0) / self.st, (z - self.z0) / self.st
        return cv2.remap(self.d, fx.astype(np.float32), fz.astype(np.float32), cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)


def contour(A, lev):
    """等值线的小段：[(x0, z0, x1, z1)]（格坐标），A > lev 的一侧在左手边"""
    A = A - lev
    s = A > 0
    code = s[:-1, :-1] * 1 + s[:-1, 1:] * 2 + s[1:, 1:] * 4 + s[1:, :-1] * 8
    J, I = np.nonzero((code > 0) & (code < 15))
    c = code[J, I]
    a, b, d, e = A[J, I], A[J, I + 1], A[J + 1, I + 1], A[J + 1, I]
    with np.errstate(divide="ignore", invalid="ignore"):
        edge = (np.stack([I + a / (a - b), J], 1), np.stack([I + 1, J + b / (b - d)], 1), np.stack([I + e / (e - d), J + 1], 1), np.stack([I, J + a / (a - e)], 1))
    out = []
    for k, prs in {1: ((3, 0),), 2: ((0, 1),), 3: ((3, 1),), 4: ((1, 2),), 6: ((0, 2),), 7: ((3, 2),), 8: ((2, 3),), 9: ((2, 0),), 11: ((2, 1),),
                   12: ((1, 3),), 13: ((1, 0),), 14: ((0, 3),), 5: ((3, 0), (1, 2)), 10: ((0, 1), (2, 3))}.items():
        m = c == k
        for p, q in prs:
            out.append(np.concatenate([edge[p][m], edge[q][m]], 1))
    return np.vstack(out)


def chain_up(seg):
    """小段接成长折线，共线的点抽掉（误差 2 毫米），返回 [折线]"""
    key = np.round(seg * 4096).astype(np.int64)
    nxt = {(a, b): k for k, (a, b) in enumerate(key[:, :2].tolist())}
    prev = {(a, b) for a, b in key[:, 2:].tolist()}
    order = [k for k, (a, b) in enumerate(key[:, :2].tolist()) if (a, b) not in prev] + list(range(len(seg)))
    seen, out = np.zeros(len(seg), bool), []
    ends = key[:, 2:].tolist()
    for k in order:
        if seen[k]:
            continue
        p = [seg[k, :2]]
        while k is not None and not seen[k]:
            seen[k] = True
            p.append(seg[k, 2:])
            k = nxt.get(tuple(ends[k]))
        out.append(np.array(p))
    return out


def thin(p, tol):
    """道格拉斯-普克抽点"""
    keep = np.zeros(len(p), bool)
    keep[[0, -1]] = True
    todo = [(0, len(p) - 1)]
    while todo:
        a, b = todo.pop()
        if b - a < 2:
            continue
        u = p[b] - p[a]
        q = p[a + 1:b] - p[a]
        L = float(np.hypot(*u))
        d = np.abs(q[:, 0] * u[1] - q[:, 1] * u[0]) / L if L > 1e-9 else np.hypot(*q.T)
        k = int(d.argmax())
        if d[k] > tol:
            k += a + 1
            keep[k] = True
            todo += [(a, k), (k, b)]
    return p[keep]


def distance_to(f, lev, mask, out, cap):
    """out 的每个格点到「f 的 lev 等值线」有几米（不带符号，封顶 cap）；mask = 只认这些 f 格里的线"""
    A = f.d if mask is None else np.where(mask, f.d, -99.0)
    seg = contour(-A, -lev) if mask is None else contour(np.where(mask, -A, -99.0), -lev)
    D = np.full(out.d.shape, cap * cap, np.float32)
    for p in chain_up(seg):
        p = thin(p, 0.008) * f.st + np.array([f.x0, f.z0])
        for a, b in zip(p[:-1], p[1:]):
            ln = float(np.hypot(*(b - a)))
            if ln < 1e-6:
                continue
            u = (b - a) / ln
            n = max(1, int(ln / 12.0))
            for i in range(n):
                t0, t1 = ln * i / n, ln * (i + 1) / n
                p0, p1 = a + u * t0, a + u * t1
                s, X, Z = out.window(np.minimum(p0, p1) - cap, np.maximum(p0, p1) + cap)
                if s is None:
                    continue
                t = (X - a[0]) * u[0] + (Z - a[1]) * u[1]
                v = (Z - a[1]) * u[0] - (X - a[0]) * u[1]
                e = t - np.clip(t, t0, t1)
                np.minimum(D[s], v * v + e * e, out=D[s])
    return np.sqrt(D)


def rounded(f, out, r, r_thin, keep=4.0, least=12.0, cap=CAP):
    """街角倒圆：人行道一侧按半径 r 开运算（往里缩 r 再放出来 r）。
    开运算会吃掉的窄条（分车带、两条路中间的绿带）按 r_thin 倒，街角碎片（伸出去不到 keep 米）和
    不到 least 平米的小岛不留。结果写进 out"""
    st, deep = f.st, f.d < -r
    big = cv2.distanceTransform((~deep).astype(np.uint8), cv2.DIST_L2, 5) * st      # 只用来分窄条，粗一点没关系
    core = f.d < -r_thin
    slim = (cv2.distanceTransform((~core).astype(np.uint8), cv2.DIST_L2, 5) * st <= r_thin) & (big > r + 0.3)
    n, lab = cv2.connectedComponents(slim.astype(np.uint8), connectivity=8, ltype=cv2.CV_32S)
    far = np.zeros(n)
    np.maximum.at(far, lab.ravel(), big.ravel())
    far[0] = 0
    stay = ((far > r + keep) & (np.bincount(lab.ravel(), minlength=n) * st * st > least))[lab]
    X, Z = np.meshgrid(out.x0 + np.arange(out.d.shape[1]) * out.st, out.z0 + np.arange(out.d.shape[0]) * out.st)
    here = f.sample(X, Z)
    d = distance_to(f, -r, None, out, r + cap)
    d = np.where(here < -r, -d, d) - r
    if stay.any():
        near = cv2.distanceTransform((~stay).astype(np.uint8), cv2.DIST_L2, 5) * st < 2.5
        g = Field(f.x0, f.z0, f.d.shape[1], f.d.shape[0], st)
        g.d = np.where(near, f.d, 9.0).astype(np.float32)
        e = distance_to(f, -r_thin, near, out, r_thin + cap)
        inside = (here < -r_thin) & (g.sample(X, Z) < -r_thin + 0.5)
        d = np.minimum(d, np.where(inside, -e, e) - r_thin)
    out.d = np.clip(d, -cap, cap).astype(np.float32)
    return out


def pack(d):
    return np.clip(np.round(128 + d / RANGE * 127), 1, 255).astype(np.uint8)


# ================================================================ 读写

def osm_ways(area, to_xz):
    """[(关卡坐标折线, tags, id)]：带 highway 的线"""
    out = []
    for el in json.load(open(os.path.join(WORLDS, area, "raw", "osm", "ways.json"), "rb"))["elements"]:
        t = el.get("tags", {})
        if el["type"] == "way" and "highway" in t and t.get("area") != "yes":      # 步行广场画的是一圈边界，不是路
            p = np.array([to_xz(g["lat"], g["lon"]) for g in el["geometry"] if g], float)
            if len(p) > 1:
                out.append((p, t, el["id"]))
    return out


def read_cls(path):
    b = np.frombuffer(gzip.open(path).read(), np.uint8)
    n = int(math.sqrt(len(b) / 4))
    return b.reshape(n, n, 4).copy()


def write_gz(path, data):
    with gzip.GzipFile(path, "wb", compresslevel=6, mtime=0) as f:      # 不写时间：重烘字节一样
        f.write(data)


def lay(f, chains):
    """把拟合好的链铺进场里；同一条链上宽度变的地方，宽的那段多延 6 米再用 12 米收窄（双向路分成两条单行道的岔口才不会缩出一个凹）"""
    for c in chains:
        line = c["line"]
        s = arc(line)
        full = c["w"][-1][1]
        at, wd = [], []
        for (a, b, w), (_, e, v) in zip(c["w"][:-1], c["w"][1:]):
            m = min(1.0, (b - a if w < v else e - b) / 36.0)
            at += [b + 6 * m, b + 18 * m] if w > v else [b - 18 * m, b - 6 * m]
            wd += [w, v]
        at, wd = np.r_[0, np.maximum.accumulate(at)], np.r_[c["w"][0][2], wd]
        t = np.unique(np.r_[s, np.clip(at / full * s[-1], 0, s[-1])])
        line, s = np.stack([np.interp(t, s, line[:, 0]), np.interp(t, s, line[:, 1])], 1), t
        f.band(line, np.interp(s / max(s[-1], 1e-9) * full, at, wd), c["ends"])


# ================================================================ 纽约

# 百老汇：两段直街，拐点上一个大弯（半径 500 米，落在两个路口之间）；OSM 在广场路段左右挪了几米，照搬就是一条蛇
BROADWAY = np.array([(-521.0, -237.1), (-422.3, 128.6), (-347.3, 318.1)])
# 公园大道 42 街以南：两条 16 米车道，中间 2 米分车带（OSM 的两条线一段段左右挪，分车带时有时无）
PARK_X, PARK_Z, PARK_GAP = (322.4, 0.0), (-228.0, 569.0), 2.0
STREET = ("trunk", "primary", "secondary", "tertiary", "unclassified", "residential", "living_street")
ZEBRA_W, ZEBRA_STEP, ZEBRA_T, NY_CORNER = 3.2, 1.2, 1.5, 3.6


def bend(v, r):
    """拐点倒圆：三点折线 → 直、圆弧、直"""
    u0, u1 = unit(v[1] - v[0]), unit(v[2] - v[1])
    ang = turn(u0, u1)
    a = v[1] - u0 * r * math.tan(abs(ang) / 2)
    c = a + np.array([-u0[1], u0[0]]) * (r if ang > 0 else -r)
    th = math.atan2(*(a - c)[::-1]) + np.linspace(0, ang, 60)
    return np.vstack([v[:1], c + r * np.stack([np.cos(th), np.sin(th)], 1), v[2:]])


def ny_frame(out_dir):
    """meta.json 和 经纬度 → 关卡坐标"""
    import common as C
    meta = json.load(open(os.path.join(out_dir, "meta.json"), encoding="utf8"))
    S, D, O = (np.array(meta["frame"][k]) for k in "SDO")
    fwd = C.utm(18)
    e, n = fwd(40.7540, -73.9840)                     # 同 nyc/bake.py CENTER_LATLON
    e0, n_top = int(e) - 1728, int(n) + 1728

    def to(lat, lon):
        a, b = fwd(lat, lon)
        q = np.array([a - e0, n_top - b]) - O
        return q @ S, q @ D
    return meta, to


def nyc(out_dir):
    import common as C
    meta, to = ny_frame(out_dir)
    path = os.path.join(out_dir, "core_cls.bin.gz")
    g = read_cls(path)
    house = g[..., 0] == 6
    ways, over = [], []
    for p, t, i in osm_ways("newyork_midtown", to):
        k, nm = t["highway"], t.get("name", "")
        if k not in STREET or t.get("tunnel") in ("yes", "building_passage") or (np.abs(p).min(0) > 640).any() or nm == "Broadway":
            continue                                  # 车库口（路沿上一个个豁口）、步行广场、人行道的线不画成路
        w = {"p": p, "w": C.ROAD_WIDTH[k], "name": nm}
        if t.get("bridge") not in (None, "no"):
            over.append(w)                            # 中央车站两侧的高架：只画露在楼外面的
        elif not (nm.startswith("Park Avenue") and p[:, 1].min() > -250):
            ways.append(w)
    chains = [design(c, 2.6) for c in link(ways)]
    for c in chains:                                  # 一条街一个宽度（最长的那种）：OSM 的等级一段一变，路沿会跟着一鼓一缩
        c["w"] = [[0, 1, max({w for *_, w in c["w"]}, key=lambda k, c=c: sum(b - a for a, b, w in c["w"] if w == k))]]
    for c in link(over):
        q = resample(design(c, 2.6)["line"], 1.0)
        ij = np.floor(q + HALF).astype(int)
        ok = (np.abs(q) < HALF).all(1)
        ok[ok] = ~house[ij[ok, 1], ij[ok, 0]] & (q[ok, 1] > -472) & (q[ok, 1] < -262)
        for run in runs(ok, 13):
            chains.append({"line": q[max(run[0] - 3, 0):run[-1] + 4], "w": [[0, 1, C.ROAD_WIDTH["primary"]]], "ends": (True, True)})
    chains.append({"line": bend(BROADWAY, 500.0), "w": [[0, 1, C.ROAD_WIDTH["residential"]]], "ends": (True, True)})
    slope = np.mean([(lambda u: u[0] / u[1])(np.diff(c["line"][[0, -1]], axis=0)[0]) for c in chains if len(c["line"]) == 2 and np.ptp(c["line"][:, 1]) > 900])
    for sg in (-1, 1):                                # 和别的大道一样斜
        x = PARK_X[0] + sg * (C.ROAD_WIDTH["primary"] + PARK_GAP) / 2
        chains.append({"line": np.array([(x + slope * z, z) for z in PARK_Z]), "w": [[0, 1, C.ROAD_WIDTH["primary"]]], "ends": (False, True)})
    f = Field(-HALF - 8, -HALF - 8, 4161, 4161, 0.25)
    lay(f, chains)
    j, i = np.nonzero(house[284:362, 825:845])        # 42 街南边、路中间的高架坡道（一栋细长的楼）：四周留 1 米台沿，不直接戳在沥青上
    x0, x1, z0, z1 = i.min() + 312.0, i.max() + 315.0, j.min() - 229.0, j.max() - 226.0
    X, Z = np.meshgrid(*(f.x0 + np.arange(4161, dtype=np.float32) * f.st,) * 2)
    e = np.maximum(np.abs(X - (x0 + x1) / 2) - (x1 - x0) / 2, np.abs(Z - (z0 + z1) / 2) - (z1 - z0) / 2)
    np.minimum(f.d, e, out=f.d)
    g[..., 2] = lawns(to, house, f)
    d = rounded(f, Field(-HALF + 0.5, -HALF + 0.5, 1024, 1024, 1.0), NY_CORNER, 0.6)
    g[..., 1] = pack(d.d)
    g[..., 3] = crosswalks(chains)
    write_gz(path, g.tobytes())
    nyc_far(out_dir, meta, to, chains, slope)
    return chains, d


def unnotch(p, wide=6.5, deep=2.0):
    """花坛边上给长椅让的小缺口填平：两个角之间不到 wide 米、中间的点都往里凹且不深过 deep 米，就直接连过去"""
    p = p if cv2.contourArea(p.astype(np.float32), True) > 0 else p[::-1]
    k = 0
    while k < len(p) and len(p) > 4:
        q = np.roll(p, -k, 0)
        for n in range(min(6, len(p) - 3), 0, -1):
            u = q[n + 1] - q[0]
            ln = float(np.hypot(*u))
            side = ((q[1:n + 1] - q[0]) @ np.array([-u[1], u[0]])) / max(ln, 1e-6)
            if ln < wide and side.min() > -0.1 and side.max() < deep:
                p, k = np.vstack([q[:1], q[n + 1:]]), -1
                break
        k += 1
    return p


LAWN_RAMP, LAWN_THIN, LAWN_LEAST = 3.0, 1.25, 40.0     # 草边的坡宽（米）；不到 2.5 米宽、不到 40 平米的不要


def lawns(to, house, road):
    """绿地（B 通道，只给画面用）：照 OSM 的草坪 / 花坛多边形算，外沿是直线加圆角。
    0.5 = 草边，往里 LAWN_RAMP / 2 米涨到 1、往外一样长降到 0，线性插值出来是准直线。road = 倒圆以前的路场，离路沿 1.2 米以内不长草"""
    beds, parks = [], []
    for el in json.load(open(os.path.join(WORLDS, "newyork_midtown", "raw", "osm", "areas.json"), "rb"))["elements"]:
        t = el.get("tags", {})
        if el["type"] != "way" or len(el.get("geometry", [])) < 4:                 # 多边形关系只有哈德逊河公园，不在核心区
            continue
        p = np.array([to(g["lat"], g["lon"]) for g in el["geometry"] if g], float)
        if (p.min(0) > HALF).any() or (p.max(0) < -HALF).any():
            continue
        if t.get("leisure") == "garden" or t.get("landuse") in ("grass", "meadow", "village_green", "recreation_ground", "cemetery"):
            beds.append(p[:-1])
        elif t.get("leisure") == "park" and t.get("surface") != "paving_stones":
            parks.append(p[:-1])
    at = np.array([b.mean(0) for b in beds])
    for p in parks:                                   # 里面另外画了草坪花坛的公园（布莱恩特公园、先驱广场、潘兴广场），其余是铺地
        if (off_poly(at[:, 0], at[:, 1], p) > 0).all():
            beds.append(p)
    f = Field(road.x0, road.z0, road.d.shape[1], road.d.shape[0], road.st)
    f.d[:] = 9.0
    for p in beds:
        p = unnotch(p)
        s, X, Z = f.window(p.min(0) - 9.0, p.max(0) + 9.0)
        if s is not None:
            X, Z = np.broadcast_arrays(X, Z)
            np.minimum(f.d[s], off_poly(X, Z, p), out=f.d[s])
    np.maximum(f.d, road.d + 1.2, out=f.d)
    # 路沿和楼之间的窄条、碎块整块去掉（楼底下的部分不算面积）
    k = np.clip(np.floor(f.x0 + np.arange(f.d.shape[1]) * f.st + HALF).astype(int), 0, 2 * HALF - 1)
    free = (f.d < 0) & ~house[np.ix_(k, k)]
    n, lab = cv2.connectedComponents((f.d < 0).astype(np.uint8), connectivity=8, ltype=cv2.CV_32S)
    deep = np.zeros(n)
    np.maximum.at(deep, lab.ravel(), (cv2.distanceTransform(free.astype(np.uint8), cv2.DIST_L2, 5) * f.st).ravel())
    area = np.bincount(lab[free], minlength=n) * f.st * f.st
    drop = (deep < LAWN_THIN) | (area < LAWN_LEAST)
    drop[0] = False
    f.d[drop[lab]] = 0.3
    d = rounded(f, Field(-HALF + 0.5, -HALF + 0.5, 1024, 1024, 1.0), LAWN_THIN, LAWN_THIN).d
    print("绿地 %d 块，去掉 %d 块" % (n - 1 - drop.sum(), drop.sum()))
    return np.clip(np.round(255 * (0.5 - d / LAWN_RAMP)), 0, 255).astype(np.uint8)


def crosswalks(chains):
    """斑马线：每个路口的每条腿一条，和这条街垂直，离横街路沿 = 街角半径 + 0.3 米（两头正好落在直的路沿上）。
    A 通道 128 = 没有；(A * 255 - 128) / 127 * RANGE = ±（到斑马线外框的距离 + ZEBRA_T）：绝对值 > ZEBRA_T 就在框里，
    正 = 白条沿 x 一条条排（横穿大道），负 = 沿 z 排（横穿横街）。两侧的框落在白条的空当正中，条子都是整条"""
    f = Field(-HALF + 0.5, -HALF + 0.5, 1024, 1024, 1.0)
    best = np.zeros((1024, 1024), np.float32)
    road = []
    for c in chains:
        for a, b in zip(c["line"][:-1], c["line"][1:]):
            road.append((a, b, float(c["w"][0][2]) / 2, id(c)))
    seg = [r for r in road if np.hypot(*(r[1] - r[0])) > 30.0]
    n = 0
    for a, b, hw, me in seg:
        u, ln = unit(b - a), float(np.hypot(*(b - a)))
        v = np.array([-u[1], u[0]])
        hit = []                                      # 沿这条街，被横街占掉的里程
        for p, q, h2, other in seg:
            w = unit(q - p)
            cr = u[0] * w[1] - u[1] * w[0]
            if other == me or abs(cr) < 0.5:
                continue
            s = ((p - a)[0] * w[1] - (p - a)[1] * w[0]) / cr
            t = ((p - a)[0] * u[1] - (p - a)[1] * u[0]) / cr
            if -5.0 < s < ln + 5.0 and -h2 - 12.0 < t < np.hypot(*(q - p)) + h2 + 12.0:
                half = (h2 + hw * abs(u @ w)) / abs(cr) + NY_CORNER + 0.3
                hit.append((s - half, s + half))
        for s0, s1 in hit:
            for lo, hi in ((s0 - ZEBRA_W, s0), (s1, s1 + ZEBRA_W)):
                if lo < 0 or hi > ln or any(lo < e1 + 3.0 and hi > e0 - 3.0 for e0, e1 in hit if (e0, e1) != (s0, s1)):
                    continue
                c = a + u * (lo + hi) / 2
                if np.abs(c).max() > HALF + 10:
                    continue
                along_x = abs(v[0]) > 0.7
                broad = abs(u[0]) > 0.15 and along_x  # 百老汇斜着：条子按离中线的距离排
                k = 0.0 if broad else c[0 if along_x else 1]
                g0 = math.ceil((k - hw + 0.2) / ZEBRA_STEP) * ZEBRA_STEP - k
                g1 = math.floor((k + hw - 0.2) / ZEBRA_STEP) * ZEBRA_STEP - k
                s, X, Z = f.window(c - hw - 8.0, c + hw + 8.0)
                if s is None:
                    continue
                e = np.abs((X - c[0]) * u[0] + (Z - c[1]) * u[1]) - ZEBRA_W / 2
                if along_x and not broad:
                    m = X - c[0]
                elif not along_x:
                    m = Z - c[1]
                else:
                    m = (X - c[0]) * v[0] + (Z - c[1]) * v[1]
                e = np.maximum(e, np.maximum(g0 - m, m - g1))
                e = np.clip(ZEBRA_T - e, 0.0, RANGE)
                best[s] = np.where(e > np.abs(best[s]), e if along_x else -e, best[s])
                n += 1
    print("斑马线 %d 条" % n)
    return pack(best)


# ---------------------------------------------------------------- 外圈（4 米一格）

FAR_RANGE = 6.0             # 外圈 G 的量程（米）：斜着的路边，插值要用到 5.7 米外的格子
FAR_CAP = FAR_RANGE + 0.5
FAR_THIN = 2.2              # 不到 4.4 米宽的分车带 4 米格画不出来：并进路里
FAR_FIT = 2.6               # 一条街离直线不到这么多米就是直的（同核心区）
# 百老汇出了核心区：[拐点（都在路口里，照 OSM 的点）, [(到哪个 z, 等级)]]。46、47 街之间不画：那是达菲广场，售票亭就立在路中间
BROADWAY_FAR = (
    ([(-471.65, -54.3), (-521.0, -237.1), (-593.3, -562.0)], [(-562.0, "residential")]),
    ([(-618.7, -641.7), (-646.0, -805.0), (-660.6, -1086.0), (-671.4, -1197.7), (-711.3, -1354.4), (-803.0, -1590.0)],
     [(-800.0, "residential"), (-1441.0, "tertiary"), (-1590.0, "primary")]),      # 到哥伦布圆环
    ([(-250.6, 566.1), (-12.1, 1195.3)], [(1195.3, "residential")]),               # 32 街 → 24 街，并进第五大道
    ([(7.0, 1154.0), (159.8, 1644.8)], [(1644.8, "residential")]),                 # 第五大道 → 联合广场
)
PARK_FAR, PARK_GAP_FAR = (-4563.0, 1594.0), 5.0
PARK_SOUTH, PARK_SOUTH_W = 569.0, 20.0                # 32 街往南叫公园大道南：楼间距只有 28 米，一条 20 米的路，没有分车带
DRIVES = ("Center Drive", "West Drive", "East Drive")     # 中央公园的环路：OSM 记成步行街 / 小路


def corners(q, reach=30, least=25.0):
    """折线 q（1 米一点）上的街角：两边各 reach 米都是直的、方向差 least 度以上"""
    i = np.arange(reach, len(q) - reach)
    if not len(i):
        return []
    a, b = q[i - 6] - q[i - reach], q[i + reach] - q[i + 6]
    ok = np.degrees(np.abs(np.arctan2(a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0], (a * b).sum(1)))) > least
    for k in np.nonzero(ok)[0]:
        for s in (q[i[k] - reach:i[k] - 5], q[i[k] + 6:i[k] + reach + 1]):
            u = unit(s[-1] - s[0])
            ok[k] &= np.abs((s - s[0]) @ np.array([-u[1], u[0]])).max() < 0.8
    return [int(i[r[len(r) // 2]]) for r in runs(ok, 1)]


def legs(c):
    """接好的链在街角剪开：转过去就是另一条街，宽度、直线各算各的"""
    if c["closed"]:
        return [c]
    q = resample(c["p"], 1.0)
    s = arc(q)
    at = [0] + corners(q) + [len(q) - 1]
    out = []
    for k, (i, j) in enumerate(zip(at[:-1], at[1:])):
        w = [[max(a, s[i]) - s[i], min(b, s[j]) - s[i], v] for a, b, v in c["w"] if min(b, s[j]) - max(a, s[i]) > 0.5]
        out.append({"p": q[i:j + 1], "w": w, "closed": False, "ends": (c["ends"][0] and i == 0, c["ends"][1] and j == len(q) - 1)})
    return out


def unfold(p):
    """两段几乎平行的切线会交出一小截回头路：去掉"""
    k = 1
    while k < len(p) - 1:
        if abs(turn(p[k] - p[k - 1], p[k + 1] - p[k])) > 2.0:
            p = np.delete(p, [k, k + 1] if k < len(p) - 2 else [k], 0)
            k = max(k - 1, 1)
        else:
            k += 1
    return p


def straighten(p, tol, least=120.0):
    """拟合好的线 p 里离弦不到 tol 米的长段（least 米以上）换成一条直线（OSM 换车道的左右挪动就没了）。
    两头和弦的方向差 2 度以上的是真弯，原样留着"""
    p = resample(unfold(p), 2.0)
    knee = thin(p, tol)
    at = np.nonzero((p[:, None] == knee[None]).all(2).any(1))[0]
    out = [p[:1]]
    for i, j in zip(at[:-1], at[1:]):
        u = p[j] - p[i]
        bend = max(abs(turn(u, p[min(k + 8, len(p) - 1)] - p[max(k - 8, 0)])) for k in (i, j))
        out.append(p[j:j + 1] if np.hypot(*u) >= least and bend < math.radians(2.0) else p[i + 1:j + 1])
    return np.vstack(out)


def aside(p, o, u):
    return (p - o) @ np.array([-u[1], u[0]])


def steer(c, guides):
    """外圈一条街的中心线。guides = 核心区里伸到边界外的直街 [点, 方向, 宽]：同一条街接着用它的线和宽，过边界不错位、不折。
    c["how"] = 怎么定的（检查用）"""
    q = resample(c["p"], 1.0)
    wide = {}
    for a, b, w in c["w"]:
        wide[w] = wide.get(w, 0.0) + b - a
    c["w"] = [[0, 1, max(wide, key=wide.get)]]
    if c["closed"] or len(q) < 60:
        c["how"] = "弯"
        return design(c, FAR_FIT)
    o, u = _fit_line(q)
    guide = None
    seam = (np.abs(q) < HALF + 20).all(1)
    for g, v, w in guides if seam.any() else ():
        if abs(u @ v) > math.cos(math.radians(2.5)) and np.abs(aside(q[seam], g, v)).max() < 5.0:
            guide, c["w"] = (g, v), [[0, 1, w]]
            break
    if guide and np.abs(aside(q, *guide)).max() < 4.0:
        o, u = guide
        c["how"] = "接"
    elif np.abs(aside(q, o, u)).max() < FAR_FIT:
        c["how"] = "直"
    else:
        c["how"] = "弯"
        c["line"] = straighten(design(c, FAR_FIT, 1.0 if len(q) < 1000 else 3.0)["line"], FAR_FIT + 1.0)
    if c["how"] != "弯":
        c["line"] = np.array([o + u * ((e - o) @ u) for e in (q[0], q[-1])])
    if guide and c["how"] != "接":                    # 边界外 20 米以内照核心区的线，再用 150 米匀到自己的线上
        p = resample(c["line"], 5.0)
        out = np.maximum(np.abs(p).max(1) - HALF - 20.0, 0.0)
        away = aside(p, *guide)
        a, b = np.nonzero(out == 0)[0][[0, -1]]
        away = away[np.clip(np.arange(len(p)), a, b)]
        p = p - np.array([-guide[1][1], guide[1][0]]) * (away * np.clip(1 - out / 150.0, 0, 1))[:, None]
        c["line"], c["how"] = thin(p, 0.02), c["how"] + "接"
    c["miss"] = float(_gap(q, c["line"]).max())
    return c


def far_streets(to, core, slope):
    """外圈所有的街：[链]（同 link() 的格式，line = 中心线）"""
    import common as C
    ways = []
    for p, t, i in osm_ways("newyork_midtown", to):
        k, nm = t["highway"].replace("_link", ""), t.get("name", "")
        # 隧道、车库口、步行道不画；百老汇和公园大道下面另画
        if (k in STREET + ("motorway",) or nm in DRIVES) and t.get("tunnel") != "yes" and nm != "Broadway" and not nm.startswith("Park Avenue") \
                and (nm or k != "living_street"):
            ways.append({"p": p, "w": C.ROAD_WIDTH["residential" if nm in DRIVES else k], "name": nm})
    guides = []
    for c in core:
        for a, b in zip(c["line"][:-1], c["line"][1:]):
            q = resample(np.array([a, b]), 4.0)
            if len(q) > 25 and (np.abs(q) < HALF).all(1).any() and np.abs(q[[0, -1]]).max() > HALF:
                guides.append((a, unit(b - a), c["w"][0][2]))
    out = [steer(c, guides) for k in link(ways) for c in legs(k)]
    for v, kinds in BROADWAY_FAR:
        v = np.array(v)
        if len(v) > 2:
            v = _assemble(resample(v, 1.0), [[(a + b) / 2, unit(b - a), 0.0] for a, b in zip(v[:-1], v[1:])], False, 60.0, tol=2.0)
        at = [0.0] + [float(np.interp(abs(z), np.abs(v[:, 1]), arc(v))) for z, _ in kinds]
        out.append({"line": v, "w": [[a, b, C.ROAD_WIDTH[k]] for a, b, (_, k) in zip(at[:-1], at[1:], kinds)], "ends": (True, True)})
    return out


def far_field(meta, streets, core, slope):
    """1 米一格的准确距离（格心），整个外圈；没有街道数据的地方是 -FAR_CAP"""
    import common as C
    far, fm = meta["far"], meta["frame"]
    x0, z0, W, H = far["x0"], far["z0"], int(far["w"]), int(far["h"])
    S, D, O, N = np.array(fm["S"]), np.array(fm["D"]), np.array(fm["O"]), fm["N"]
    out = np.full((H, W), -FAR_CAP, np.float32)
    size, pad, st = 936, 24, 0.25
    lane = C.ROAD_WIDTH["primary"]
    for j0 in range(0, H, size):
        for i0 in range(0, W, size):
            a, b = np.array([x0 + i0, z0 + j0], float), np.array([x0 + min(i0 + size, W), z0 + min(j0 + size, H)], float)
            nx, nz = ((b - a + 2 * pad) / st).astype(int) + 1
            f = Field(a[0] - pad, a[1] - pad, nx, nz, st)
            X = f.x0 + np.arange(nx, dtype=np.float32) * st
            Z = (f.z0 + np.arange(nz, dtype=np.float32) * st)[:, None]
            p, q = O[0] + X * S[0] + Z * D[0], O[1] + X * S[1] + Z * D[1]
            edge = np.minimum(np.minimum(p, N - p), np.minimum(q, N - q)) - 1.0
            if edge.max() < 0:
                continue
            lay(f, streets)
            # 公园大道：两条车道当一条宽路，中间挖一条 5 米分车带（核心区是 2 米，4 米格画不出那么窄的，过边界 10 米内放宽）
            u = X - PARK_X[0] - slope * Z
            half = 0.5 * (PARK_GAP + (PARK_GAP_FAR - PARK_GAP) * np.clip((np.abs(Z) - HALF) / 10.0, 0, 1))
            band = np.where(Z < PARK_SOUTH, np.minimum(lane + PARK_GAP / 2 - np.abs(u), np.abs(u) - half), PARK_SOUTH_W / 2 - np.abs(u))
            band = np.minimum(band, np.minimum(Z - PARK_FAR[0], PARK_FAR[1] - Z))
            np.maximum(f.d, np.where((Z < -540) | (Z > HALF - 40), band, -f.far), out=f.d)
            if max(a[0], a[1]) - pad < HALF and min(b[0], b[1]) + pad > -HALF:      # 核心区里面照核心区的街：边界两边是同一条线
                g = Field(f.x0, f.z0, nx, nz, st)
                lay(g, core)
                f.d = np.where((np.abs(X) < HALF) & (np.abs(Z) < HALF), g.d, f.d)
            np.minimum(f.d, edge, out=f.d)
            t = rounded(f, Field(a[0] + 0.5, a[1] + 0.5, int(b[0] - a[0]), int(b[1] - a[1]), 1.0), NY_CORNER, FAR_THIN, cap=FAR_CAP)
            out[j0:j0 + t.d.shape[0], i0:i0 + t.d.shape[1]] = t.d
    return out


def spline_up(v, q, back=False):
    """q 米一格的值 → 1 米一格（格心）的三次 B 样条取样（和 ny_ground 的 smooth_tap 同一个公式）；back = 它的转置"""
    for _ in range(2):                                # 先竖着做一遍，转过来再做一遍
        n = v.shape[0] // (q if back else 1)
        out = np.zeros((n + 4, v.shape[1]) if back else (n * q, v.shape[1]), np.float32)
        a = None if back else np.pad(v, ((2, 2), (0, 0)), mode="edge")
        for k in range(q):
            t = (k + 0.5) / q - 0.5
            i, e = (0, t) if t >= 0 else (-1, t + 1)
            for m, w in enumerate(((1 - e) ** 3 / 6, (3 * e ** 3 - 6 * e * e + 4) / 6, (3 * (e + e * e - e ** 3) + 1) / 6, e ** 3 / 6)):
                r = slice(i + m + 1, i + m + 1 + n)
                if back:
                    out[r] += np.float32(w) * v[k::q]
                else:
                    out[k::q] += np.float32(w) * a[r]
        if back:                                      # 边上重复的那几格收回来
            out[2] += out[0] + out[1]
            out[-3] += out[-1] + out[-2]
            out = out[2:-2]
        v = np.ascontiguousarray(out.T)
    return v


def solve_texels(d, q, cap):
    """1 米的距离图 d → q 米一格的值，使着色器的三次 B 样条取样（smooth_tap）以后，路边线和路沿那一窄条落在原处。
    直接存格心的距离不行：窄街和斜街的格心在路中线另一边，距离折回去了，路边会一波一波的。
    这里解加权最小二乘（共轭梯度）：只管路边两侧 1.5 米左右，远处只要求正负号对"""
    H, W = d.shape[0] // q, d.shape[1] // q
    d = np.clip(d, -cap, cap)
    c = d.reshape(H, q, W, q)[:, q // 2 - 1:q // 2 + 1, :, q // 2 - 1:q // 2 + 1].mean((1, 3))
    v, near, flat = c.copy(), np.exp(-(d / 1.3) ** 2), np.abs(d) >= 1.6
    goal = np.where(flat, np.sign(d) * 1.6, d).astype(np.float32)
    for _ in range(3):
        w = np.maximum(near, np.where(flat & (spline_up(v, q) * np.sign(d) < 1.6), 0.3, 0.0)).astype(np.float32)
        A = lambda x: spline_up(w * spline_up(x, q), q, True) + 0.02 * x
        r = spline_up(w * goal, q, True) + 0.02 * c - A(v)
        p, rr = r.copy(), float((r * r).sum())
        for _ in range(20):
            Ap = A(p)
            a = rr / max(float((p * Ap).sum()), 1e-12)
            v += a * p
            r -= a * Ap
            rn = float((r * r).sum())
            p, rr = r + (rn / max(rr, 1e-12)) * p, rn
    return np.clip(v, -cap, cap)


def nyc_far(out_dir, meta, to, core, slope):
    """far_cls.bin.gz：4 米一格 RG8，R = 地类（一个字节不动）、G = 到路边的距离：128 = 路边、路里更大，127 级 = FAR_RANGE 米。
    G 是给三次 B 样条取样解出来的（solve_texels），不是格心的准确距离；数据外的衬底是 1（离路很远）"""
    path = os.path.join(out_dir, "far_cls.bin.gz")
    nx, nz = int(meta["far"]["cls_nx"]), int(meta["far"]["cls_nz"])
    g = np.frombuffer(gzip.open(path).read(), np.uint8).reshape(nz, nx, -1)
    streets = far_streets(to, core, slope)
    d = far_field(meta, streets, core, slope)
    v = solve_texels(d, int(meta["far"]["res"]), FAR_RANGE)
    b = np.clip(np.round(128 + v / FAR_RANGE * 127), 1, 255).astype(np.uint8)
    b[g[..., 0] == 255] = 1
    write_gz(path, np.stack([g[..., 0], b], 2).tobytes())
    return streets, d


# ================================================================ 金门

SHOULDER, TOP = 0.9, -0.25  # 着色器里路肩的宽（米）；步道借它画：场值从边上的 -SHOULDER 匀着涨到中线的 TOP，只露出路肩色
TRAIL = ("footway", "path", "track", "cycleway", "steps")
SF_CORNER = 4.5


def runs(ok, least):
    """布尔列里连着是真的一段段下标，不到 least 个的不要"""
    return [r for r in np.split(np.arange(len(ok)), np.nonzero(np.diff(ok.astype(int)))[0] + 1) if ok[r[0]] and len(r) >= least]


def soft(q):
    """步道 q（1 米一点）的拐点抹圆：直的地方不动，两头不动，首尾相接的按一圈算"""
    k = np.exp(-0.5 * (np.arange(-8, 9) / 2.5) ** 2)
    a, b = (q[-9:-1], q[1:9]) if np.allclose(q[0], q[-1]) else (2 * q[0] - q[8:0:-1], 2 * q[-1] - q[-2:-10:-1])
    return np.stack([np.convolve(v, k / k.sum(), "valid") for v in np.vstack([a, q, b]).T], 1)


def spare(q, ends, near, bar=None):
    """步道 q（1 米一点）里贴着车道、或者和已经画过的步道并排的长段（near）不画；只是穿过去、接上去的（不到 12 米）留着。bar = 一点都不许画的地方"""
    if len(q) < 20:
        return
    q = soft(q)
    keep = np.ones(len(q), bool) if bar is None else ~bar(q[:, 0], q[:, 1]).ravel()
    for r in runs(near(q[:, 0], q[:, 1]).ravel(), 12):
        keep[r] = False
    for r in runs(keep, 20):
        yield q[r], (ends[0] and r[0] == 0, ends[1] and r[-1] == len(q) - 1)


def sfgate(out_dir):
    import common as C
    fwd = C.utm(10)
    e, n = fwd(37.8200, -122.4780)                    # 同 sfgate/bake.py：金门窗口的中心、关卡原点的像素
    ox, oz = int(e) - 1728 + 1856 - 0.5, int(n) + 1728 - 2808 + 0.5     # 地类和楼是 PIL 画的，整张偏半格，跟着偏

    def to(lat, lon):
        a, b = fwd(lat, lon)
        return a - ox, oz - b
    ways, trails, seen = [], [], set()
    for area in ("sanfrancisco_goldengate", "sanfrancisco_presidio"):
        for p, t, i in osm_ways(area, to):
            k = t["highway"].replace("_link", "")
            if i in seen or t.get("tunnel") in ("yes", "building_passage") or k == "corridor":
                continue
            seen.add(i)
            foot = k in TRAIL
            bridge = t.get("bridge") not in (None, "no")
            if bridge and (foot or t.get("name") == "Golden Gate Bridge") or foot and "footway" in t:
                continue                              # 大桥另搭；人行道、过街的线不是步道
            if (p.max(0) < -820).any() or (p.min(0) > (2680, 3000)).any():
                continue
            (trails if foot else ways).append({"p": p, "w": C.ROAD_WIDTH.get(k, 4), "name": t.get("name", "")})
    chains = [design(c) for c in link(ways)]
    paths = sorted((design(c) for c in link(trails) if arc(c["p"])[-1] > 60.0), key=lambda c: -arc(c["p"])[-1])
    # 最后一个数 = 步道宽：远一层 2 米一格，再窄就断成一截截
    for name, x0, z0, size, st, fine, wide in (("core_cls.bin.gz", -HALF, -HALF, 1024, 1.0, 0.25, 2.5), ("mid_cls.bin.gz", -800, -472, 3448, 2.0, 0.5, 3.8)):
        g = read_cls(os.path.join(out_dir, name))
        m = int((size + 32) / fine) + 1
        f = Field(x0 - 16, z0 - 16, m, m, fine)
        lay(f, chains)
        n = int(size / st)
        d = rounded(f, Field(x0 + st / 2, z0 + st / 2, n, n, st), SF_CORNER, 1.3)
        # 不到 4 米的分车带整条铺成路肩，不然中间剩一串草点：连两边的路一起按比例压小（只改一侧、或者封顶，插值出来的路边会挪）
        k = 2 * int(4 / st) + 1                       # 看 4 米远才分得清窄条和普通的弯
        slim = (cv2.erode(d.d, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (k, k))) > -2.0) & (d.d < 0)
        slim = cv2.GaussianBlur(cv2.dilate(slim.astype(np.float32), np.ones((5, 5))), (0, 0), 1.0)
        d.d *= 1 - slim * (1 - (SHOULDER - 0.05) / 2.0)
        tr = Field(x0 + st / 2, z0 + st / 2, n, n, st, 6.0)
        for c in paths:
            for line, ends in spare(resample(c["line"], 1.0), c["ends"], lambda x, z: (d.sample(x, z) > -3.2) | (tr.sample(x, z) > -1.6)):
                tr.band(thin(line, 0.01), wide, ends)
        g[..., 1] = pack(np.maximum(d.d, np.minimum(tr.d * (SHOULDER + TOP) / (wide / 2) - SHOULDER, TOP)))
        write_gz(os.path.join(out_dir, name), g.tobytes())
    return chains, paths


# ================================================================ 东京塔

DASH_W, TT_CORNER = 0.4, 3.0                          # 漆线宽（标线图半米一格，见 dash()）；街角半径：战斗街区的斑马线（detail.py）离横街路沿 3.1 米起
PATHS, PATH_W = ("footway", "path", "steps", "cycleway", "track"), 2.6


def tokyo_tower(out_dir):
    """G 之外还写 paint.bin.gz（到漆线边的距离：±1 米、128 = 线边、0.5 米一格）和 detail_mesh.bin.gz（只动斑马线条）"""
    import common as C
    sys.path.insert(0, os.path.join(ROOT, "_tasks", "tokyo_tower"))
    import relayout as RL
    meta = json.load(open(os.path.join(out_dir, "meta.json"), encoding="utf8"))
    fwd = C.utm(54)
    e, n = fwd(35.65858, 139.74455)                   # 同 tokyo_tower/bake.py CENTER

    def to(lat, lon):
        a, b = fwd(lat, lon)
        return a - int(e), int(n) - b
    path = os.path.join(out_dir, "core_cls.bin.gz")
    g = read_cls(path)
    zone = RL.fill([RL.ZONE])
    zone_x = RL.dil(zone, 13)

    def inside(mask, p):
        i, j = np.clip(np.floor(p + HALF).astype(int), 0, 2 * HALF - 1).T
        return mask[j, i]
    big, small, lanes, walks = [], [], [], []
    for p, t, i in osm_ways("tokyo_tower", to):
        k, over = t["highway"].replace("_link", ""), t.get("bridge") not in (None, "no")
        if t.get("tunnel") not in (None, "no") or (np.abs(p).min(0) > 640).any():
            continue
        w = {"p": p, "name": t.get("name", "")}
        if k in RL.ROAD_HALF:                         # 路宽同 relayout.py：退让线里收 4 米人行道；整条在重排区里的不要
            if k in ("residential", "unclassified", "tertiary") and inside(zone, p).mean() > 0.6:
                continue
            (big if k == "trunk" else small).append({**w, "w": 2.0 * (RL.ROAD_HALF[k][t.get("oneway") == "yes"] - 4.0)})
        elif k == "motorway" and over:
            lanes.append({**w, "w": C.ROAD_WIDTH[k]})  # 首都高底下的地
        elif k in ("service", "living_street", "pedestrian") and not over:
            lanes.append({**w, "w": C.ROAD_WIDTH[k]})
        elif k in PATHS and t.get("footway") not in ("sidewalk", "crossing", "traffic_island") and not over:
            walks.append({**w, "w": PATH_W})
    big, small, lanes = ([design(c) for c in link(k)] for k in (big, small, lanes))
    streets = []
    for x0, z0, x1, z1, w in meta["streets"]:         # 战斗街区的直街：只画重排区里的一段，两头齐切
        q = resample(np.array([(x0, z0), (x1, z1)]), 0.5)
        streets += [{"line": q[k[[0, -1]]], "w": [[0, 1, w - 2 * RL.SIDEWALK]], "ends": (True, True),
                     "side": w / 2 - 8.5 if w == RL.BOULEVARD_W else 0.0} for k in runs(inside(zone_x, q), 30)]
    f = Field(-HALF - 8, -HALF - 8, 4161, 4161, 0.25)
    X, Z = np.meshgrid(*(f.x0 + np.arange(4161, dtype=np.float32) * f.st,) * 2)
    lay(f, small + lanes)
    # 重排区里原来的街都拆了：齐着区的边切（西边一直切到图外）；东边的樱田通两旁本来就退让好了，不切
    np.minimum(f.d, off_poly(X, Z, [(x if x > -508 else -560, z) for x, z in RL.ZONE]), out=f.d)
    lay(f, big + streets)
    # 路到场边为止：Boss 场、擂台、增上寺前院
    yards = [(meta[k]["x"], meta[k]["z"], meta[k]["r"]) for k in ("boss", "arena")] + [(398.0, 126.0, 44.0)]
    for x, z, r in yards:
        np.minimum(f.d, np.hypot(X - x, Z - z) - r, out=f.d)
    # 先把路自己开运算一遍：切出来的路面碎条（不到 2 米宽）、碎块去掉，路口的尖角也收圆
    _, lab, st, _ = cv2.connectedComponentsWithStats((f.d > 1.0).astype(np.uint8), connectivity=8)
    f.d[(st[:, 4] * f.st * f.st < 25.0)[lab]] = 0.0
    back = Field(f.x0, f.z0, 4161, 4161, f.st)
    back.d = -f.d
    f.d = -rounded(back, Field(f.x0, f.z0, 4161, 4161, f.st), 1.0, 1.0).d
    d = rounded(f, Field(-HALF + 0.5, -HALF + 0.5, 1024, 1024, 1.0), TT_CORNER, 0.6)
    tr = Field(-HALF + 0.5, -HALF + 0.5, 1024, 1024, 1.0, 6.0)

    def bar(x, z):
        """步道到车行路外 4 米（A 通道）、重排区、场子边上为止"""
        q = np.stack([x, z], 1)
        return inside(g[..., 3] > 90, q) | inside(zone, q) | np.any([np.hypot(x - a, z - b) < r + 1.0 for a, b, r in yards], axis=0)
    for c in sorted((design(c) for c in link(walks) if arc(c["p"])[-1] > 25.0), key=lambda c: -arc(c["p"])[-1]):
        for line, ends in spare(resample(c["line"], 1.0), c["ends"], lambda x, z: (d.sample(x, z) > -2.5) | (tr.sample(x, z) > -1.6), bar):
            tr.band(thin(line, 0.01), PATH_W, ends)
    g[..., 1] = pack(np.maximum(d.d, tr.d))
    write_gz(path, g.tobytes())
    write_gz(os.path.join(out_dir, "paint.bin.gz"), dashes(d, big + small + streets).tobytes())
    zebras(os.path.join(out_dir, "detail_mesh.bin.gz"), d, meta, drawn_ground(os.path.join(out_dir, "core_mesh.bin.gz")))
    return big + small, streets


def off_poly(X, Z, ring):
    """离多边形的边几米，外面为正"""
    out = np.full(X.shape, 1e9, np.float32)
    odd = np.zeros(X.shape, bool)
    for a, b in zip(np.array(ring, float), np.roll(np.array(ring, float), -1, 0)):
        u = b - a
        t = np.clip(((X - a[0]) * u[0] + (Z - a[1]) * u[1]) / (u @ u), 0, 1)
        np.minimum(out, np.hypot(X - a[0] - u[0] * t, Z - a[1] - u[1] * t), out=out)
        if a[1] != b[1]:
            odd ^= ((Z >= a[1]) != (Z >= b[1])) & (X < a[0] + (Z - a[1]) * u[0] / u[1])
    return np.where(odd, -out, out)


def drawn_ground(path):
    """东京塔核心区画出来的地面高：core_mesh 是 2 米格、每格两个三角形，和 1 米的高度表差得到几厘米 → f(x, z)"""
    raw, o = gzip.open(path).read(), 4
    h = np.zeros((513, 513))
    for _ in range(int.from_bytes(raw[:4], "little")):
        nv, ni = np.frombuffer(raw, "<i4", 2, o + 8)
        P = np.frombuffer(raw, "<f4", nv * 3, o + 16).reshape(-1, 3)
        h[tuple(np.round((P[:, k] + 512) / 2).astype(int) for k in (2, 0))] = P[:, 1]
        o += 16 + int(nv) * 24 + int(ni) * 4

    def at(x, z):
        u, v = np.clip((x + 512) / 2, 0, 511.999), np.clip((z + 512) / 2, 0, 511.999)
        i, j = u.astype(int), v.astype(int)
        f, g = u - i, v - j
        a, b, c, e = h[j, i], h[j, i + 1], h[j + 1, i], h[j + 1, i + 1]
        return np.where(f + g <= 1, a + (b - a) * f + (c - a) * g, e + (c - e) * (1 - f) + (b - e) * (1 - g))
    return at


def zebras(path, d, meta, ground):
    """战斗街区的斑马线是细节网格里的一条条方片（detail.py street_props）：两头够不到路沿的整条去掉（街汇进大路的地方，条子飘在车道中间），
    两头差 4 米以上的也去掉（爬在土坎上）；路面拱起来、中间被埋掉一截的，切成 0.3 米一段贴着画出来的地面铺"""
    import detail as DE
    import relayout as RL
    raw = gzip.open(path).read()
    U = np.array([math.cos(math.radians(RL.GRID_DEG)), math.sin(math.radians(RL.GRID_DEG))])
    V, O = np.array([-U[1], U[0]]), np.array([meta["arena"]["x"], meta["arena"]["z"]])
    drop = []                                         # 不要的条子落在哪些方框里：[中心, 街的方向, 横着的方向, 半宽]
    for u, wu in RL.STREETS_U:
        for v, wv in RL.STREETS_V:
            for al, ac, w, off in ((U, V, wv, wu / 2), (-U, V, wv, wu / 2), (V, U, wu, wv / 2), (-V, U, wu, wv / 2)):
                c = O + U * u + V * v + al * (off + 1.6)
                ends = c + ac * (w / 2 - RL.SIDEWALK) * np.array([[-1.0], [1.0]])
                if d.sample(ends[:, 0], ends[:, 1]).max() > 1.5 or np.ptp(ground(ends[:, 0], ends[:, 1])) > 4:
                    drop.append((c, al, ac, w / 2))
    out, o, n, low = [raw[:4]], 4, 0, 0
    for _ in range(int.from_bytes(raw[:4], "little")):
        kx, kz, nv, ni = np.frombuffer(raw, "<i4", 4, o)
        o += 16
        P, N, A, B = (np.frombuffer(raw, "<f4", nv * k, o + int(nv) * 4 * q).reshape(-1, k) for k, q in ((3, 0), (3, 3), (2, 6), (2, 8)))
        o += int(nv) * 40
        idx = np.frombuffer(raw, "<u4", ni, o)
        o += int(ni) * 4
        bar = np.floor(B[:, 0] % 256) == DE.du2(DE.D_ZEBRA)[0]
        c = P[:, [0, 2]]
        c = np.where(bar[:, None], c, 1e6)
        gone = np.zeros(nv, bool)
        for m, al, ac, h in drop:
            gone |= (np.abs((c - m) @ al) < 1.6) & (np.abs((c - m) @ ac) < h)
        n += int(gone.sum()) // 4
        q = np.flatnonzero(bar & ~gone).reshape(-1, 4)         # 一条四个点，转成 0→1、3→2 顺着条子
        turn = np.hypot(*(c[q[:, 1]] - c[q[:, 0]]).T) < np.hypot(*(c[q[:, 2]] - c[q[:, 1]]).T)
        q[turn] = np.roll(q[turn], -1, 1)
        s, t = np.linspace(0, 1, 13)[:, None, None, None], np.array([0, 0.5, 1])[None, :, None, None]
        p = (P[q[:, 0]] * (1 - s) + P[q[:, 1]] * s) * (1 - t) + (P[q[:, 3]] * (1 - s) + P[q[:, 2]] * s) * t
        q = q[(p[..., 1] < ground(p[..., 0], p[..., 2])).any((0, 1))]
        gone[q] = True
        low += len(q)
        keep = ~gone[idx.reshape(-1, 3)].any(1)
        new = np.cumsum(~gone) - 1
        idx, a = new[idx.reshape(-1, 3)[keep]], [v[~gone] for v in (P, N, A, B)]
        if len(q):
            s = np.arange(11)[:, None, None] / 10
            cut = [np.stack([l[:-1], l[1:], r[1:], r[:-1]], 2).reshape(-1, v.shape[1]) for v in (P, N, A, B) for l, r in [(v[q[:, 0]] * (1 - s) + v[q[:, 1]] * s, v[q[:, 3]] * (1 - s) + v[q[:, 2]] * s)]]
            cut[0][:, 1] = ground(cut[0][:, 0], cut[0][:, 2]) + 0.05
            idx = np.vstack([idx, (len(a[0]) + np.arange(len(cut[0])).reshape(-1, 4))[:, [0, 1, 2, 0, 2, 3]].reshape(-1, 3)])
            a = [np.vstack(v).astype("<f4") for v in zip(a, cut)]
        out += [np.array([kx, kz, len(a[0]), idx.size], "<i4").tobytes()] + [v.tobytes() for v in a] + [idx.astype("<u4").tobytes()]
    write_gz(path, b"".join(out))
    print("斑马线去掉 %d 条片，埋进地里的 %d 条切细了贴地" % (n, low))


def dash(f, a, b):
    """一条 a → b 的漆线。线比格子还细，格心直接存距离的话插值出来边是一波一波的：着色器改用三次 B 样条取样（tt_ground 的 smooth_tap），
    这里解一次最小二乘（共轭梯度）求每格的值，让取样以后的零线落在线边上（边上起伏 2 厘米左右）"""
    u, ln = unit(b - a), float(np.hypot(*(b - a)))
    k = 6                                             # 每格细分几份来量
    s, X, Z = f.window(np.minimum(a, b) - 2.3, np.maximum(a, b) + 2.3)

    def goal(x, z):
        t, v = (x - a[0]) * u[0] + (z - a[1]) * u[1], np.abs((z - a[1]) * u[0] - (x - a[0]) * u[1]) - DASH_W / 2
        e = np.abs(t - ln / 2) - ln / 2
        return np.where((v < 0) & (e < 0), np.maximum(v, e), np.hypot(np.maximum(v, 0), np.maximum(e, 0))) * -1.0

    def spline(n):
        at = np.arange((n - 1) * k + 1) / k
        i = np.minimum(at.astype(int), n - 2)
        e = at - i
        m = np.zeros((len(at), n))
        for j, w in enumerate(((1 - e) ** 3, 3 * e ** 3 - 6 * e * e + 4, 3 * (e + e * e - e ** 3) + 1, e ** 3)):
            np.add.at(m, (np.arange(len(at)), np.clip(i + j - 1, 0, n - 1)), w / 6)
        return m
    X, Z = X.astype(float), Z.astype(float)
    mx, mz = spline(X.size), spline(Z.size)
    want = goal(mx @ X, mz @ Z)
    w = np.exp(-(want / 0.1) ** 2) + 0.01 * np.exp(-(want / 0.5) ** 2)       # 只要紧贴线边的那一圈准
    d = goal(X, Z)
    apply = lambda v: mz.T @ (w * (mz @ v @ mx.T)) @ mx + 0.02 * v
    r = mz.T @ (w * want) @ mx + 0.02 * d - apply(d)
    p, rr = r.copy(), (r * r).sum()
    for _ in range(80):
        q = apply(p)
        g = rr / (p * q).sum()
        d, r = d + g * p, r - g * q
        rr, old = (r * r).sum(), rr
        p = r + rr / old * p
    np.maximum(f.d[s], d, out=f.d[s])


def dashes(d, roads):
    """车道虚线：5 米实 6 米空，正对铁塔的大街（"side"）两边再各一道 2.5 / 3.5；只画整条的，路口里、斑马线上、出了路的不画"""
    f = Field(-HALF + 0.25, -HALF + 0.25, 2048, 2048, 0.5, 1.3)
    todo = [(c, c["line"], 5.0, 6.0) for c in roads]
    for c in roads:
        if c.get("side"):
            u = unit(c["line"][1] - c["line"][0]) * c["side"]
            todo += [(c, c["line"] + np.array([-u[1], u[0]]) * k, 2.5, 3.5) for k in (-1, 1)]
    for me, line, on, off in todo:
        s = arc(line)
        n = int((s[-1] + off) / (on + off))
        if n < 1:
            continue
        t = (s[-1] - n * (on + off) + off) / 2 + np.arange(n)[:, None] * (on + off) + np.linspace(0, on, 6)
        q = np.stack([np.interp(t, s, line[:, 0]), np.interp(t, s, line[:, 1])], 2)          # 每条虚线 6 个点
        ok = (d.sample(q[..., 0], q[..., 1]) > 1.5).all(1) & (np.abs(q) < HALF).all((1, 2))
        done = True
        for c in roads:
            if c is me:
                done = False                          # 排在前面的已经画了
                continue
            if not ok.any():
                break
            e = _gap(q.reshape(-1, 2), c["line"]).reshape(n, 6)
            clear = max(w for *_, w in c["w"]) / 2 + (7.0 if "side" in c and "side" in me else 2.0)
            ok &= ~((e.min(1) < clear) & (np.ptp(e, 1) > 0.25 * on))         # 斜着穿过来的才算路口；并排的两条单行道不算
            ok &= ~(done & (e.min(1) < 4.5))          # 两条路叠在一起的只画一条线
        for p in q[ok]:
            dash(f, p[0], p[-1])
    return np.clip(np.round(128 + f.d * 127), 0, 255).astype(np.uint8)


if __name__ == "__main__":
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))      # -I 模式下不带脚本目录
    PACK = {"nyc": "map_nyc", "sfgate": "map_sfgate", "tokyo_tower": "map_tokyo_tower"}
    for name in sys.argv[1:]:
        globals()[name](os.path.join(ROOT, "content", PACK[name], "data"))
