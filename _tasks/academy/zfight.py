# -*- coding: utf-8 -*-
"""找重叠面（z-fighting）：python _tasks/academy/zfight.py [_shots/ac_tris.bin] [--gap 0.03] [--area 0.01]
输入是游戏里（第一个参数写 campus = 不开游戏、直接查 build.py 的输出） `-- --hub-shot --ac-zdump` 写出来的世界坐标三角形。两块三角形：法线同向（或材质双面时反向也算）、平面距离 < gap、
投影重叠面积 > area → 报出来（按位置聚成堆，附在哪个网格上）。"""
import struct
import sys
from collections import defaultdict

import numpy as np

args = sys.argv[1:]


def opt(k, d):
    return float(args[args.index(k) + 1]) if k in args else d


PATH = args[0] if args and not args[0].startswith('--') else '_shots/ac_tris.bin'
GAP, AREA = opt('--gap', 0.03), opt('--area', 0.01)
TWO = ('ac_portal',)      # 双面的材质（招牌是单面的；光斑是加色、不写深度，叠着不闪）

T, M, names, CK = [], [], [], []      # CK：每块的 (类型, 颜色)——同色同类型的重叠肉眼看不出来，不报
if PATH == 'campus':
    # 不开游戏：直接读建模结果（build.py 的输出），门按布局摆到世界坐标
    import gzip
    import json
    import math
    js = json.load(open('assets/academy/campus.json', encoding='utf-8'))
    blob = gzip.decompress(open('assets/academy/campus.bin.gz', 'rb').read())
    for nm, d in js['groups'].items():
        if nm[:4] in ('tree', 'clou', 'sky0', 'sky1', 'sky2', 'hull'):
            continue
        o = d['o']
        P = np.frombuffer(blob, '<f4', o[0][1] // 4, o[0][0]).reshape(-1, 3).astype(float)
        I = np.frombuffer(blob, '<i4', o[5][1] // 4, o[5][0]).reshape(-1, 3)
        t = P[I]
        if nm.startswith('gate') or nm.startswith('rotor'):
            gt = js['gates'][int(nm[-1])]
            if nm.startswith('rotor'):
                t = t + (0, 5.0 if False else js['gate']['c'], 0)
            c, s_ = math.cos(gt['yaw']), math.sin(gt['yaw'])
            t = t @ np.array([[c, 0, -s_], [0, 1, 0], [s_, 0, c]]) + (gt['x'], 0, gt['z'])
        K = np.frombuffer(blob, '<f4', o[3][1] // 4, o[3][0]).reshape(-1, 2)
        C = np.frombuffer(blob, '<f4', o[4][1] // 4, o[4][0]).reshape(-1, 4)
        CK.append(np.column_stack([K[I[:, 0]], C[I[:, 0], :3]]))
        T.append(t)
        M.append(np.full(len(t), len(names)))
        names.append('Academy/' + nm + '|ac_build')
    raw = b''
else:
    raw = open(PATH, 'rb').read()
off = 0
while off < len(raw):
    n, = struct.unpack_from('<I', raw, off)
    nm = raw[off + 4:off + 4 + n].decode('utf-8')
    off += 4 + n
    c, = struct.unpack_from('<I', raw, off)
    off += 4
    T.append(np.frombuffer(raw, '<f4', c * 9, off).reshape(-1, 3, 3).astype(float))
    off += c * 36
    M.append(np.full(c, len(names)))
    names.append(nm)
T = np.concatenate(T)
M = np.concatenate(M)
CK = np.concatenate(CK) if CK else None
e1, e2 = T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]
cr = np.cross(e2, e1)                         # Godot 的正面：顺时针
ar = np.linalg.norm(cr, axis=1) / 2
ok = ar > 5e-4
ok &= ~np.array([(not n.startswith('Academy/') or any(t in n for t in ('Far', 'hull', 'Trees', 'Clouds', '@MultiMesh', 'People', 'Sky', 'Sea'))) for n in names])[M]
cen = T.mean(axis=1)
ok &= (np.abs(cen[:, 0]) < 180) & (np.abs(cen[:, 2]) < 130) & (cen[:, 1] > -6)
T, M, cr, ar = T[ok], M[ok], cr[ok], ar[ok]
if CK is not None:
    CK = CK[ok]
N = cr / (2 * ar[:, None])
D = np.einsum('ij,ij->i', N, T[:, 0])
lo, hi = T.min(axis=1), T.max(axis=1)
print('三角形 %d，网格 %d' % (len(T), len(names)))
CELL = 4.0
SKIP = opt('--far', 0)
grid = defaultdict(list)
# 法线方向（0.05 一档）+ 平面位置（GAP 的两倍一档，跨档的两边都放）+ 空间格
two = np.array([any(t in n for t in TWO) for n in names])
tt = two[M]
Nq = N.copy()
fl = tt & ((Nq[:, 1] < -1e-3) | ((np.abs(Nq[:, 1]) <= 1e-3) & ((Nq[:, 0] < -1e-3) | ((np.abs(Nq[:, 0]) <= 1e-3) & (Nq[:, 2] < 0)))))
a = np.floor((lo - GAP) / CELL).astype(int)
b = np.floor((hi + GAP) / CELL).astype(int)
ax = np.argmax(np.abs(N), axis=1)
sg = np.sign(N[np.arange(len(N)), ax]).astype(int)
for i in range(len(T)):
    face = int(ax[i]) * 2 + (1 if sg[i] > 0 else 0)
    fs = (face, face ^ 1) if tt[i] else (face,)
    for x in range(a[i, 0], b[i, 0] + 1):
        for y in range(a[i, 1], b[i, 1] + 1):
            for z in range(a[i, 2], b[i, 2] + 1):
                for f_ in fs:
                    grid[(f_, x, y, z)].append(i)


def clip(P, Q):
    """凸多边形 P 被三角形 Q（逆时针）裁"""
    out = P
    for k in range(3):
        p, q = Q[k], Q[(k + 1) % 3]
        e = q - p
        if len(out) < 3:
            return out
        d = e[0] * (out[:, 1] - p[1]) - e[1] * (out[:, 0] - p[0])
        r = []
        n = len(out)
        for i in range(n):
            j = (i + 1) % n
            if d[i] >= 0:
                r.append(out[i])
            if (d[i] >= 0) != (d[j] >= 0):
                r.append(out[i] + (out[j] - out[i]) * (d[i] / (d[i] - d[j])))
        out = np.array(r) if r else np.zeros((0, 2))
    return out


def parea(p):
    if len(p) < 3:
        return 0.0
    x, y = p[:, 0], p[:, 1]
    return float(np.sum(x * np.roll(y, -1) - np.roll(x, -1) * y)) / 2


seen = set()
hits = []
for cell, idx in grid.items():
    if len(idx) < 2:
        continue
    idx = np.array(idx)
    n = N[idx]
    for k in range(len(idx) - 1):
        i = idx[k]
        js = idx[k + 1:]
        dt = n[k + 1:] @ n[k]
        tw = two[M[i]] | two[M[js]]
        m = (dt > 0.999) | (tw & (dt < -0.999))
        if not m.any():
            continue
        js = js[m]
        sj = np.sign(dt[m])
        m = np.abs(D[js] * sj - D[i]) < np.where(np.abs(dt[m]) > 0.999995, GAP, 0.6)      # 斜一点点的：先放宽，下面按重叠处的真距离卡
        js = js[m]
        if not len(js):
            continue
        m = np.all((lo[js] < hi[i] + GAP) & (hi[js] > lo[i] - GAP), axis=1)
        for j in js[m]:
            key = (int(i), int(j)) if i < j else (int(j), int(i))
            if key in seen:
                continue
            seen.add(key)
            nn = N[i]
            # 平面距离按重叠处算（法线差一点点也行）
            u = np.cross(nn, (0, 1, 0) if abs(nn[1]) < 0.9 else (1, 0, 0))
            u /= np.linalg.norm(u)
            v = np.cross(nn, u)
            B = np.column_stack([u, v])
            pi, pj = T[i] @ B, T[j] @ B
            if parea(pi) < 0:
                pi = pi[::-1]
            if parea(pj) < 0:
                pj = pj[::-1]
            c = clip(pi, pj)
            s = parea(c)
            if s > AREA:
                q = c.mean(axis=0)
                pos = B @ q + nn * D[i]
                g = abs(float(N[j] @ pos - D[j]))
                if g > GAP or (CK is not None and '--all' not in args and np.abs(CK[i] - CK[j]).max() < 0.004 and CK[i][0] != 5):
                    continue
                hits.append((s, g, pos, nn, names[M[i]], names[M[j]]))
print('重叠 %d 处，总面积 %.1f 平方米' % (len(hits), sum(h[0] for h in hits)))
acc = defaultdict(lambda: [0.0, 0, 9.0, None, None])
for s, g, pos, nn, x, y in hits:
    ax = int(np.argmax(np.abs(nn)))
    k = (x.split('|')[0][-34:], y.split('|')[0][-34:], '%s%s' % ('+' if nn[ax] > 0 else '-', 'xyz'[ax]), round(float(nn @ pos) / 0.02) if abs(nn[ax]) > 0.99 else 'slant', tuple(np.floor(pos / 12).astype(int)))
    r = acc[k]
    r[0] += s
    r[1] += 1
    r[2] = min(r[2], g)
    r[3] = pos if r[3] is None or s > r[4] else r[3]
    r[4] = max(s, r[4] or 0)
# 只搭着一层同色铺地的不算（m_ground 里特意错开 2 厘米以上）
for k, r in sorted(acc.items(), key=lambda t: -t[1][0])[:int(opt('--top', 90))]:
    print('%8.2f㎡ %4d块 隔%.3f 朝%s 在(%.1f,%.2f,%.1f)  %s × %s' % (r[0], r[1], r[2], k[2], r[3][0], r[3][1], r[3][2], k[0], k[1]))
