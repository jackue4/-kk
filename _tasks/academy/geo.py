# -*- coding: utf-8 -*-
"""超能学院大厅的几何小工具：numpy 拼网格 → 一个二进制文件（scripts/academy/ac_campus.gd 读）。
坐标同 Godot：+x 东、+y 上、-z 北，单位米。法线由各个图元给，三角形的绕向最后统一按法线翻成 Godot 的正面（顺时针）。
每个顶点：位置、法线、UV（米或格）、UV2 =（花样编号 kind，参数）、颜色（rgb 屏幕色，a 备用）。
"""
import math
import numpy as np

# 花样编号：和 shaders/academy/ac_build.gdshader 一一对应
PLAIN, TILE, WIN, GLASS, NEON, GRASS, PANEL, SEAL, WATER, ROCK, FLOW, STRIPE, LEAF, ROOF, BRICK, SCREEN = range(16)


def hexc(h):
    h = h.lstrip('#')
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


def mul(c, k):
    return tuple(min(1.0, max(0.0, v * k)) for v in c[:3])


def mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


class Geo:
    def __init__(self):
        self.groups = {}
        self.cur = None
        self.T = [np.eye(4)]
        self.grp('main')

    # ---- 组和变换 ----
    def grp(self, name):
        if name not in self.groups:
            self.groups[name] = dict(P=[], N=[], UV=[], K=[], C=[], I=[], n=0)
        self.cur = self.groups[name]
        self.cur_name = name
        return self

    def push(self, x=0, y=0, z=0, yaw=0, pitch=0, roll=0, s=1.0):
        """yaw：和 Godot 的 Basis(UP, yaw) 同向"""
        cy, sy = math.cos(yaw), math.sin(yaw)
        Ry = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])
        cp, sp = math.cos(pitch), math.sin(pitch)
        Rx = np.array([[1, 0, 0], [0, cp, -sp], [0, sp, cp]])
        cr, sr = math.cos(roll), math.sin(roll)
        Rz = np.array([[cr, -sr, 0], [sr, cr, 0], [0, 0, 1]])
        M = np.eye(4)
        if np.isscalar(s):
            s = (s, s, s)
        M[:3, :3] = Ry @ Rx @ Rz @ np.diag(s)
        M[:3, 3] = (x, y, z)
        self.T.append(self.T[-1] @ M)
        return self

    def pop(self):
        self.T.pop()
        return self

    class _Ctx:
        def __init__(self, g):
            self.g = g

        def __enter__(self):
            return self.g

        def __exit__(self, *a):
            self.g.pop()

    def at(self, *a, **k):
        self.push(*a, **k)
        return Geo._Ctx(self)

    # ---- 底层 ----
    def add(self, P, N, UV, I, col, kind=PLAIN, prm=0.0):
        P = np.asarray(P, float).reshape(-1, 3)
        N = np.asarray(N, float).reshape(-1, 3)
        UV = np.asarray(UV, float).reshape(-1, 2)
        I = np.asarray(I, int).reshape(-1)
        M = self.T[-1]
        R = M[:3, :3]
        P = P @ R.T + M[:3, 3]
        N = N @ np.linalg.inv(R)
        ln = np.linalg.norm(N, axis=1, keepdims=True)
        N = N / np.maximum(ln, 1e-9)
        n = len(P)
        col = np.asarray(col, float)
        if col.ndim == 1:
            c = np.ones((n, 4))
            c[:, :len(col)] = col
        else:
            c = np.ones((n, 4))
            c[:, :col.shape[1]] = col
        g = self.cur
        g['P'].append(P)
        g['N'].append(N)
        g['UV'].append(UV)
        K = np.zeros((n, 2))
        K[:, 0] = kind
        K[:, 1] = prm
        g['K'].append(K)
        g['C'].append(c)
        g['I'].append(I + g['n'])
        g['n'] += n

    def quad(self, p0, p1, p2, p3, n, col, kind=PLAIN, prm=0.0, uv=None):
        if uv is None:
            a = np.subtract(p1, p0)
            b = np.subtract(p3, p0)
            w, h = np.linalg.norm(a), np.linalg.norm(b)
            uv = [(0, 0), (w, 0), (w, h), (0, h)]
        self.add([p0, p1, p2, p3], [n] * 4, uv, [0, 1, 2, 0, 2, 3], col, kind, prm)

    # ---- 盒子 ----
    def box(self, x, y, z, sx, sy, sz, col, kind=PLAIN, prm=0.0, top=None, tkind=None, bottom=False, cell=None, skip=''):
        """(x, y, z) = 底面中心；cell=(宽, 高)：侧面 UV 按格（窗户用）"""
        hx, hz = sx / 2, sz / 2
        y1 = y + sy
        cw, ch = cell if cell else (1.0, 1.0)

        def side(p0, p1, n, w):
            nu = max(1, round(w / cw)) if cell else w
            nv = max(1, round(sy / ch)) if cell else sy
            self.add([(p0[0], y, p0[1]), (p1[0], y, p1[1]), (p1[0], y1, p1[1]), (p0[0], y1, p0[1])], [n] * 4,
                     [(0, 0), (nu, 0), (nu, nv), (0, nv)], [0, 1, 2, 0, 2, 3], col, kind, prm)
        if 's' not in skip:
            side((x - hx, z + hz), (x + hx, z + hz), (0, 0, 1), sx)
        if 'n' not in skip:
            side((x + hx, z - hz), (x - hx, z - hz), (0, 0, -1), sx)
        if 'e' not in skip:
            side((x + hx, z + hz), (x + hx, z - hz), (1, 0, 0), sz)
        if 'w' not in skip:
            side((x - hx, z - hz), (x - hx, z + hz), (-1, 0, 0), sz)
        if 't' not in skip:
            tk = tkind if tkind is not None else (PLAIN if kind in (WIN, GLASS) else kind)
            self.add([(x - hx, y1, z + hz), (x + hx, y1, z + hz), (x + hx, y1, z - hz), (x - hx, y1, z - hz)], [(0, 1, 0)] * 4,
                     [(x - hx, z + hz), (x + hx, z + hz), (x + hx, z - hz), (x - hx, z - hz)], [0, 1, 2, 0, 2, 3],
                     top if top is not None else col, tk, prm)
        if bottom:
            self.add([(x - hx, y, z + hz), (x + hx, y, z + hz), (x + hx, y, z - hz), (x - hx, y, z - hz)], [(0, -1, 0)] * 4,
                     [(0, 0), (sx, 0), (sx, sz), (0, sz)], [0, 1, 2, 0, 2, 3], col, PLAIN, 0)

    def cbox(self, x, y, z, sx, sy, sz, col, b=0.12, kind=PLAIN, prm=0.0, top=None, bottom=False):
        """四条竖棱和顶棱都倒角的盒子"""
        b = min(b, sx * 0.45, sz * 0.45)
        hx, hz = sx / 2, sz / 2
        poly = [(x - hx + b, z + hz), (x + hx - b, z + hz), (x + hx, z + hz - b), (x + hx, z - hz + b),
                (x + hx - b, z - hz), (x - hx + b, z - hz), (x - hx, z - hz + b), (x - hx, z + hz - b)]
        bt = min(b, sy * 0.45)
        self.loft([(poly, y), (poly, y + sy - bt), (inset(poly, bt), y + sy)], col, kind, prm, cap=top if top is not None else col, bottom=bottom)

    # ---- 放样：一串同点数的多边形（xz）叠起来 ----
    def loft(self, rings, col, kind=PLAIN, prm=0.0, cap=None, cap_kind=None, bottom=False, smooth=False, cell=None):
        """rings = [(poly[(x, z)...], y), ...] 从下往上；col 可以是一种颜色或每一段一种"""
        nb = len(rings) - 1
        cols = col if isinstance(col, list) else [col] * nb
        kinds = kind if isinstance(kind, list) else [kind] * nb
        for k in range(nb):
            pa, ya = rings[k]
            pb, yb = rings[k + 1]
            pa = np.asarray(pa, float)
            pb = np.asarray(pb, float)
            m = len(pa)
            ca = pa.mean(axis=0)
            # 周长当 u
            seg = np.linalg.norm(np.roll(pa, -1, axis=0) - pa, axis=1)
            per = np.concatenate([[0], np.cumsum(seg)])
            h = math.hypot(yb - ya, np.linalg.norm(pb - pa, axis=1).mean())
            if h < 1e-6:
                continue
            P, N, UV, I = [], [], [], []
            vn = None
            if smooth:
                # 顶点法线：绕中心的径向 + 坡度
                d = pa - ca
                rr = np.linalg.norm(d, axis=1, keepdims=True)
                d = d / np.maximum(rr, 1e-6)
                dr = np.linalg.norm(pb - pb.mean(axis=0), axis=1).mean() - rr.mean()
                ny = -dr / max(1e-6, (yb - ya)) if abs(yb - ya) > 1e-6 else (1.0 if dr < 0 else -1.0) * 1e3
                vn = np.column_stack([d[:, 0], np.full(m, ny), d[:, 1]])
                vn /= np.linalg.norm(vn, axis=1, keepdims=True)
            for i in range(m):
                j = (i + 1) % m
                p0 = (pa[i][0], ya, pa[i][1])
                p1 = (pa[j][0], ya, pa[j][1])
                p2 = (pb[j][0], yb, pb[j][1])
                p3 = (pb[i][0], yb, pb[i][1])
                e1 = np.subtract(p1, p0)
                if np.linalg.norm(e1) < 1e-6:
                    e1 = np.subtract(p2, p3)
                e2 = np.subtract(p3, p0)
                if np.linalg.norm(e2) < 1e-6:
                    e2 = np.subtract(p2, p1)
                nn = np.cross(e1, e2)
                l = np.linalg.norm(nn)
                if l < 1e-9:
                    continue
                nn = nn / l
                # 朝外
                mid = (np.asarray(p0) + p1 + p2 + p3) / 4
                out = np.array([mid[0] - ca[0], 0, mid[2] - ca[1]])
                dd = nn @ out
                if abs(dd) < 1e-6:
                    if nn[1] < 0:
                        nn = -nn
                elif dd < 0:
                    nn = -nn
                b = len(P)
                P += [p0, p1, p2, p3]
                if vn is not None:
                    N += [vn[i], vn[j], vn[j], vn[i]]
                else:
                    N += [nn] * 4
                u0, u1 = per[i], per[i + 1]
                v0, v1 = 0.0, h
                if cell:
                    w = max(1, round((u1 - u0) / cell[0]))
                    u0, u1 = 0.0, float(w)
                    v1 = float(max(1, round(h / cell[1])))
                UV += [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
                I += [b, b + 1, b + 2, b, b + 2, b + 3]
            if P:
                self.add(P, N, UV, I, cols[k], kinds[k], prm)
        if cap is not None:
            self.cap(rings[-1][0], rings[-1][1], cap, cap_kind if cap_kind is not None else PLAIN, prm)
        if bottom:
            self.cap(rings[0][0], rings[0][1], cols[0], PLAIN, prm, up=False)

    def cap(self, poly, y, col, kind=PLAIN, prm=0.0, up=True, holes=None):
        poly = [tuple(p) for p in poly]
        if holes:
            poly = bridge(poly, holes)
        tri = earclip(poly)
        P = [(p[0], y, p[1]) for p in poly]
        self.add(P, [(0, 1 if up else -1, 0)] * len(P), [(p[0], p[1]) for p in poly], tri, col, kind, prm)

    def slab(self, poly, y0, y1, col, kind=PLAIN, prm=0.0, side=None, b=0.0, side_kind=PLAIN, holes=None):
        """一块板：顶面 col / kind，侧面 side"""
        side = side if side is not None else col
        if b > 0:
            self.loft([(poly, y0), (poly, y1 - b), (inset(poly, b), y1)], side, side_kind)
            self.cap(inset(poly, b), y1, col, kind, prm, holes=holes)
        else:
            self.loft([(poly, y0), (poly, y1)], side, side_kind)
            self.cap(poly, y1, col, kind, prm, holes=holes)

    # ---- 旋成体 ----
    def lathe(self, prof, col, seg=24, kind=PLAIN, prm=0.0, a0=0.0, a1=2 * math.pi, x=0, y=0, z=0, caps=False, cell=None, smooth=False):
        """prof = [(r, y), ...]，外侧朝外的顺序：从下往上；col 一种或每段一种；smooth = 段与段之间的法线也连续"""
        nb = len(prof) - 1
        cols = col if isinstance(col, list) else [col] * nb
        kinds = kind if isinstance(kind, list) else [kind] * nb
        ang = np.linspace(a0, a1, seg + 1)
        ca, sa = np.cos(ang), np.sin(ang)
        bn = []
        for k in range(nb):
            dr = prof[k + 1][0] - prof[k][0]
            dy = prof[k + 1][1] - prof[k][1]
            l = math.hypot(dr, dy)
            bn.append((dy / l, -dr / l) if l > 1e-9 else (0, 1))
        s = 0.0
        for k in range(nb):
            r0, y0 = prof[k]
            r1, y1 = prof[k + 1]
            l = math.hypot(r1 - r0, y1 - y0)
            if l < 1e-6:
                continue
            na = nb_ = bn[k]
            if smooth:
                if k > 0:
                    na = tuple(np.add(bn[k - 1], bn[k]) / max(1e-6, np.linalg.norm(np.add(bn[k - 1], bn[k]))))
                if k < nb - 1:
                    nb_ = tuple(np.add(bn[k + 1], bn[k]) / max(1e-6, np.linalg.norm(np.add(bn[k + 1], bn[k]))))
            m = seg + 1
            P = np.concatenate([np.column_stack([x + r0 * ca, np.full(m, y + y0), z + r0 * sa]),
                                np.column_stack([x + r1 * ca, np.full(m, y + y1), z + r1 * sa])])
            N = np.concatenate([np.column_stack([na[0] * ca, np.full(m, na[1]), na[0] * sa]),
                                np.column_stack([nb_[0] * ca, np.full(m, nb_[1]), nb_[0] * sa])])
            if cell:
                per = abs(a1 - a0) * max(r0, r1)
                u = np.linspace(0, max(1, round(per / cell[0])), m)
                v0, v1 = 0.0, float(max(1, round(l / cell[1])))
            else:
                u = ang * max(r0, r1)
                v0, v1 = s, s + l
            UV = np.concatenate([np.column_stack([u, np.full(m, v0)]), np.column_stack([u, np.full(m, v1)])])
            i = np.arange(seg)
            I = np.column_stack([i, i + 1, i + m + 1, i, i + m + 1, i + m]).reshape(-1)
            self.add(P, N, UV, I, cols[k], kinds[k], prm)
            s += l

    def cyl(self, x, y, z, r, h, col, seg=16, r1=None, top=None, kind=PLAIN, prm=0.0, cell=None, cap=True):
        r1 = r if r1 is None else r1
        self.lathe([(r, 0), (r1, h)], col, seg, kind, prm, x=x, y=y, z=z, cell=cell)
        if cap and r1 > 1e-4:
            self.disc(x, y + h, z, r1, top if top is not None else col, seg)

    def disc(self, x, y, z, r, col, seg=24, kind=PLAIN, prm=0.0, up=True, r0=0.0, a0=0.0, a1=2 * math.pi):
        ang = np.linspace(a0, a1, seg + 1)
        ca, sa = np.cos(ang), np.sin(ang)
        m = seg + 1
        P = np.concatenate([np.column_stack([x + r0 * ca, np.full(m, y), z + r0 * sa]), np.column_stack([x + r * ca, np.full(m, y), z + r * sa])])
        N = np.tile([0, 1 if up else -1, 0], (2 * m, 1))
        UV = P[:, [0, 2]]
        i = np.arange(seg)
        I = np.column_stack([i, i + 1, i + m + 1, i, i + m + 1, i + m]).reshape(-1)
        self.add(P, N, UV, I, col, kind, prm)

    def sphere(self, x, y, z, r, col, seg=20, rings=12, kind=PLAIN, prm=0.0, sy=1.0, th0=-math.pi / 2, th1=math.pi / 2):
        th = np.linspace(th0, th1, rings + 1)
        ph = np.linspace(0, 2 * math.pi, seg + 1)
        T, F = np.meshgrid(th, ph, indexing='ij')
        n = np.stack([np.cos(T) * np.cos(F), np.sin(T), np.cos(T) * np.sin(F)], -1).reshape(-1, 3)
        P = n * r * np.array([1, sy, 1]) + (x, y, z)
        N = n / np.array([1, sy, 1])
        UV = np.stack([F * r, T * r], -1).reshape(-1, 2)
        I = []
        m = seg + 1
        for a in range(rings):
            i = np.arange(seg) + a * m
            I.append(np.column_stack([i, i + 1, i + m + 1, i, i + m + 1, i + m]).reshape(-1))
        self.add(P, N, UV, np.concatenate(I), col, kind, prm)

    # ---- 竖着的圆环（在 xy 平面，朝 ±z）：截面 prof = [(r, z), ...] 闭合，逆时针 ----
    def ring(self, prof, col, seg=48, a0=0.0, a1=2 * math.pi, kind=PLAIN, prm=0.0, x=0, y=0, z=0, caps=False):
        n = len(prof)
        ang = np.linspace(a0, a1, seg + 1)
        ca, sa = np.cos(ang), np.sin(ang)
        m = seg + 1
        c = np.mean(np.asarray(prof, float), axis=0)
        cols = col if isinstance(col, list) else [col] * n
        kinds = kind if isinstance(kind, list) else [kind] * n
        for k in range(n):
            r0, z0 = prof[k]
            r1, z1 = prof[(k + 1) % n]
            nr, nz = (z1 - z0), -(r1 - r0)
            l = math.hypot(nr, nz)
            if l < 1e-9 or cols[k] is None:
                continue
            nr, nz = nr / l, nz / l
            mr, mz = (r0 + r1) / 2 - c[0], (z0 + z1) / 2 - c[1]
            if nr * mr + nz * mz < 0:
                nr, nz = -nr, -nz
            P = np.concatenate([np.column_stack([x + r0 * ca, y + r0 * sa, np.full(m, z + z0)]), np.column_stack([x + r1 * ca, y + r1 * sa, np.full(m, z + z1)])])
            N = np.tile(np.column_stack([nr * ca, nr * sa, np.full(m, nz)]), (2, 1))
            u = ang * max(r0, r1)
            UV = np.concatenate([np.column_stack([u, np.zeros(m)]), np.column_stack([u, np.full(m, l)])])
            i = np.arange(seg)
            I = np.column_stack([i, i + 1, i + m + 1, i, i + m + 1, i + m]).reshape(-1)
            self.add(P, N, UV, I, cols[k], kinds[k], prm)
        if caps:
            for a, sg in ((a0, -1), (a1, 1)):
                P = [(x + r * math.cos(a), y + r * math.sin(a), z + zz) for r, zz in prof]
                nn = (-math.sin(a) * sg, math.cos(a) * sg, 0)
                self.add(P, [nn] * n, [(r, zz) for r, zz in prof], earclip([(r, zz) for r, zz in prof]), cols[0], PLAIN, 0)

    # ---- 沿路径扫掠 ----
    def sweep(self, path, prof, col, kind=PLAIN, prm=0.0, closed=False, caps=True, up=(0, 1, 0)):
        """prof = [(横, 竖), ...] 闭合截面；横 = 路径右手方向"""
        path = np.asarray(path, float)
        n = len(path)
        m = len(prof)
        pr = np.asarray(prof, float)
        c = pr.mean(axis=0)
        cols = col if isinstance(col, list) else [col] * m
        kinds = kind if isinstance(kind, list) else [kind] * m
        fr = []
        for i in range(n):
            if closed:
                d = path[(i + 1) % n] - path[i - 1]
            else:
                d = path[min(i + 1, n - 1)] - path[max(i - 1, 0)]
            d = d / max(1e-9, np.linalg.norm(d))
            rt = np.cross(d, up)
            lr = np.linalg.norm(rt)
            rt = rt / lr if lr > 1e-6 else np.array([1.0, 0, 0])
            u2 = np.cross(rt, d)
            # 拐角处截面放宽（斜接）
            k = 1.0
            if 0 < i < n - 1 or closed:
                a = path[i] - path[i - 1]
                a = a / max(1e-9, np.linalg.norm(a))
                k = 1.0 / max(0.4, float(a @ d))
            fr.append((rt * k, u2))
        rings = np.array([[path[i] + fr[i][0] * p[0] + fr[i][1] * p[1] for p in pr] for i in range(n)])
        seg = n if closed else n - 1
        s = 0.0
        for i in range(seg):
            j = (i + 1) % n
            l = np.linalg.norm(path[j] - path[i])
            if l < 1e-6:
                continue
            for k in range(m):
                if cols[k] is None:
                    continue
                k2 = (k + 1) % m
                p0, p1, p2, p3 = rings[i][k], rings[j][k], rings[j][k2], rings[i][k2]
                nn = np.cross(p1 - p0, p3 - p0)
                ln = np.linalg.norm(nn)
                if ln < 1e-9:
                    continue
                nn /= ln
                mid = (p0 + p1 + p2 + p3) / 4
                ctr = (path[i] + path[j]) / 2 + (fr[i][0] * c[0] + fr[i][1] * c[1])
                if nn @ (mid - ctr) < 0:
                    nn = -nn
                w = np.linalg.norm(pr[k2] - pr[k])
                self.add([p0, p1, p2, p3], [nn] * 4, [(s, 0), (s + l, 0), (s + l, w), (s, w)], [0, 1, 2, 0, 2, 3], cols[k], kinds[k], prm)
            s += l
        if caps and not closed:
            for i, sg in ((0, -1), (n - 1, 1)):
                d = path[1] - path[0] if i == 0 else path[-1] - path[-2]
                d = d / max(1e-9, np.linalg.norm(d)) * sg
                self.add(rings[i], [d] * m, pr, earclip([tuple(p) for p in pr]), cols[0] if cols[0] is not None else (1, 1, 1), PLAIN, 0)

    def tube(self, p0, p1, r, col, seg=8, kind=PLAIN, prm=0.0, r1=None):
        p0 = np.asarray(p0, float)
        p1 = np.asarray(p1, float)
        d = p1 - p0
        l = np.linalg.norm(d)
        if l < 1e-6:
            return
        d /= l
        a = np.cross(d, (0, 1, 0) if abs(d[1]) < 0.9 else (1, 0, 0))
        a /= np.linalg.norm(a)
        b = np.cross(d, a)
        r1 = r if r1 is None else r1
        ang = np.linspace(0, 2 * math.pi, seg + 1)
        N = np.cos(ang)[:, None] * a + np.sin(ang)[:, None] * b
        P = np.concatenate([p0 + N * r, p1 + N * r1])
        m = seg + 1
        UV = np.concatenate([np.column_stack([ang * r, np.zeros(m)]), np.column_stack([ang * r, np.full(m, l)])])
        i = np.arange(seg)
        I = np.column_stack([i, i + 1, i + m + 1, i, i + m + 1, i + m]).reshape(-1)
        self.add(P, np.concatenate([N, N]), UV, I, col, kind, prm)

    def poly_panel(self, poly, z, col, kind=PLAIN, prm=0.0, uv=None, back=False):
        """xy 平面上的一块多边形（朝 +z）"""
        P = [(p[0], p[1], z) for p in poly]
        UV = [(p[0], p[1]) for p in poly] if uv is None else uv
        self.add(P, [(0, 0, -1 if back else 1)] * len(P), UV, earclip([tuple(p) for p in poly]), col, kind, prm)

    def frame(self, poly, w, z0, z1, col):
        """xy 平面上一圈边框：外轮廓 poly（往里 w 宽），从 z0 凸到 z1"""
        inn = inset(poly, w)
        n = len(poly)
        for i in range(n):
            j = (i + 1) % n
            a, b, c, d = poly[i], poly[j], inn[j], inn[i]
            self.add([(a[0], a[1], z1), (b[0], b[1], z1), (c[0], c[1], z1), (d[0], d[1], z1)], [(0, 0, 1)] * 4, [(0, 0), (1, 0), (1, 1), (0, 1)], [0, 1, 2, 0, 2, 3], col)
            ctr = np.mean(poly, axis=0)
            for (p, q, sg) in ((a, b, 1), (d, c, -1)):
                e = np.subtract(q, p)
                l = np.linalg.norm(e)
                if l < 1e-6:
                    continue
                nn = np.array([e[1], -e[0]]) / l
                if nn @ (np.add(p, q) / 2 - ctr) < 0:
                    nn = -nn
                nn = nn * sg
                self.add([(p[0], p[1], z0), (q[0], q[1], z0), (q[0], q[1], z1), (p[0], p[1], z1)], [(nn[0], nn[1], 0)] * 4, [(0, 0), (1, 0), (1, 1), (0, 1)], [0, 1, 2, 0, 2, 3], col)

    # ---- 输出 ----
    def finish(self, name):
        g = self.groups[name]
        if g['n'] == 0:
            return None
        P = np.concatenate(g['P'])
        N = np.concatenate(g['N'])
        UV = np.concatenate(g['UV'])
        K = np.concatenate(g['K'])
        C = np.concatenate(g['C'])
        I = np.concatenate(g['I']).reshape(-1, 3)
        # 去掉退化的三角形；绕向翻成 Godot 的正面（从正面看顺时针 = 右手叉积朝里）
        a, b, c = P[I[:, 0]], P[I[:, 1]], P[I[:, 2]]
        cr = np.cross(b - a, c - a)
        ok = np.linalg.norm(cr, axis=1) > 1e-9
        I = I[ok]
        cr = cr[ok]
        nn = N[I].sum(axis=1)
        flip = np.einsum('ij,ij->i', cr, nn) > 0
        I[flip] = I[flip][:, [0, 2, 1]]
        return P, N, UV, K, C, I


# ---------- 多边形 ----------

def area2(poly):
    p = np.asarray(poly, float)
    x, y = p[:, 0], p[:, 1]
    return float(np.sum(x * np.roll(y, -1) - np.roll(x, -1) * y))


def inset(poly, d):
    """往里收 d（凸多边形或圆滑的轮廓）"""
    p = np.asarray(poly, float)
    n = len(p)
    sg = 1.0 if area2(p) > 0 else -1.0
    out = []
    for i in range(n):
        a, b, c = p[i - 1], p[i], p[(i + 1) % n]
        e0 = b - a
        e1 = c - b
        l0, l1 = np.linalg.norm(e0), np.linalg.norm(e1)
        if l0 < 1e-9 or l1 < 1e-9:
            out.append(tuple(b))
            continue
        n0 = np.array([-e0[1], e0[0]]) / l0 * sg
        n1 = np.array([-e1[1], e1[0]]) / l1 * sg
        m = n0 + n1
        lm = np.linalg.norm(m)
        if lm < 1e-6:
            out.append(tuple(b + n0 * d))
            continue
        m /= lm
        k = d / max(0.3, float(m @ n0))
        out.append(tuple(b + m * k))
    return out


def earclip(poly):
    p = [tuple(map(float, q)) for q in poly]
    n = len(p)
    idx = list(range(n))
    if area2(p) < 0:
        idx.reverse()
    tri = []

    def cross(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])

    guard = 0
    while len(idx) > 3 and guard < 20000:
        guard += 1
        m = len(idx)
        done = False
        best, bq = -1, -1.0
        for k in range(m):
            i0, i1, i2 = idx[k - 1], idx[k], idx[(k + 1) % m]
            a, b, c = p[i0], p[i1], p[i2]
            cr = cross(a, b, c)
            if cr <= 1e-12:
                if abs(cr) <= 1e-12 and math.dist(a, b) < 1e-9:
                    best, bq = k, 9e9
                    break
                continue
            ok = True
            for t in idx:
                if t in (i0, i1, i2):
                    continue
                q = p[t]
                if q == a or q == b or q == c:
                    continue
                if cross(a, b, q) >= -1e-12 and cross(b, c, q) >= -1e-12 and cross(c, a, q) >= -1e-12:
                    ok = False
                    break
            if ok:
                # 挑最「胖」的耳朵，三角形别太尖
                l = max(math.dist(a, b), math.dist(b, c), math.dist(c, a))
                q_ = cr / (l * l + 1e-12)
                if q_ > bq:
                    bq, best = q_, k
                if q_ > 0.5:
                    break
        if best < 0:
            break
        i0, i1, i2 = idx[best - 1], idx[best], idx[(best + 1) % m]
        tri += [i0, i1, i2]
        idx.pop(best)
    if len(idx) == 3:
        tri += idx
    return tri


def bridge(outer, holes):
    o = [tuple(p) for p in outer]
    if area2(o) < 0:
        o.reverse()
    for h in holes:
        h = [tuple(p) for p in h]
        if area2(h) > 0:
            h.reverse()
        best = min(((math.dist(a, b), i, j) for i, a in enumerate(o) for j, b in enumerate(h)))
        _, i, j = best
        o = o[:i + 1] + h[j:] + h[:j + 1] + o[i:]
    return o


def circle(x, z, r, seg=48, a0=0.0):
    return [(x + r * math.cos(a0 + 2 * math.pi * k / seg), z + r * math.sin(a0 + 2 * math.pi * k / seg)) for k in range(seg)]


def ngon(x, z, r, n, a0=0.0):
    return circle(x, z, r, n, a0)


def rect(x0, z0, x1, z1):
    return [(x0, z0), (x1, z0), (x1, z1), (x0, z1)]


def rrect(x0, z0, x1, z1, r, seg=5):
    out = []
    for cx, cz, a in ((x1 - r, z1 - r, 0), (x0 + r, z1 - r, 90), (x0 + r, z0 + r, 180), (x1 - r, z0 + r, 270)):
        for k in range(seg + 1):
            t = math.radians(a + 90.0 * k / seg)
            out.append((cx + r * math.cos(t), cz + r * math.sin(t)))
    return out


def chaikin(poly, it=2):
    p = [np.asarray(q, float) for q in poly]
    for _ in range(it):
        o = []
        for i in range(len(p)):
            a, b = p[i], p[(i + 1) % len(p)]
            o += [a * 0.75 + b * 0.25, a * 0.25 + b * 0.75]
        p = o
    return [tuple(q) for q in p]


def resample(poly, step, closed=True):
    out = []
    n = len(poly)
    for i in range(n if closed else n - 1):
        a, b = np.asarray(poly[i], float), np.asarray(poly[(i + 1) % n], float)
        k = max(1, int(math.ceil(np.linalg.norm(b - a) / step)))
        for t in range(k):
            out.append(tuple(a + (b - a) * t / k))
    if not closed:
        out.append(tuple(poly[-1]))
    return out


def inside(poly, X, Z):
    """X, Z：任意形状的数组 → 布尔"""
    p = np.asarray(poly, float)
    r = np.zeros(np.shape(X), bool)
    n = len(p)
    for i in range(n):
        x0, z0 = p[i]
        x1, z1 = p[(i + 1) % n]
        c = ((z0 > Z) != (z1 > Z))
        if not np.any(c):
            continue
        xi = (x1 - x0) * (Z - z0) / (z1 - z0 + 1e-30) + x0
        r ^= c & (X < xi)
    return r


def arch(w, h, seg=12, x=0.0, y=0.0):
    """门洞 / 拱窗：宽 w、总高 h，上半截是半圆；逆时针"""
    r = w / 2
    pts = [(x - r, y), (x + r, y)]
    for k in range(seg + 1):
        a = math.pi * k / seg
        pts.append((x + r * math.cos(a), y + h - r + r * math.sin(a)))
    return pts
