"""MC-01 烘焙底层：距离场（街道并集 + 圆角）→ 轮廓环、地形扩散填充、地面分片（poly.gd）"""
import os, json, subprocess, tempfile, numpy as np
HERE = os.path.dirname(os.path.abspath(__file__))
GD = "D:/ugc-ai/tools/godot/Godot_v4.7.2-stable_win64_console.exe"


def rs(p, step):
    """折线按弧长重采样"""
    p = np.asarray(p, float); d = np.r_[0, np.cumsum(np.hypot(*np.diff(p[:, :2], axis=0).T))]; n = max(2, int(round(d[-1] / step)) + 1); t = np.linspace(0, d[-1], n); return np.stack([np.interp(t, d, p[:, k]) for k in range(p.shape[1])], 1)
def smooth(p, step=2.0, k=40):
    q = rs(p, 1.0)
    for _ in range(k): q[1:-1] = (q[:-2] + q[1:-1] * 2 + q[2:]) / 4
    return rs(q, step)
def arclen(p): return np.r_[0, np.cumsum(np.hypot(*np.diff(np.asarray(p)[:, :2], axis=0).T))]


def seg_dist(X, Z, p):
    """点到折线：返回 (距离, 弧长位置, 带符号横向：左 = 负 右 = 正；行进方向 d，右 = (−dz, dx))"""
    p = np.asarray(p, float); a, b = p[:-1], p[1:]; ab = b - a; L2 = (ab ** 2).sum(1); s0 = arclen(p); sh = np.shape(X); P = np.stack([np.ravel(X), np.ravel(Z)], 1); D = np.full(len(P), 1e9); S = np.zeros(len(P)); Q = np.zeros(len(P))
    for i in range(len(a)):
        r = P - a[i]; t = np.clip((r @ ab[i]) / L2[i], 0, 1); e = r - t[:, None] * ab[i]; d = np.hypot(e[:, 0], e[:, 1]); m = d < D; D[m] = d[m]; S[m] = s0[i] + t[m] * np.sqrt(L2[i]); Q[m] = np.sign(ab[i, 0] * e[m, 1] - ab[i, 1] * e[m, 0]) * d[m]
    return D.reshape(sh), S.reshape(sh), Q.reshape(sh)


def ring_dist(X, Z, rings):
    """到一组闭合环的无符号距离"""
    D = np.full(np.size(X), 1e9); x, z = np.ravel(X), np.ravel(Z)
    for r in rings:
        r = np.asarray(r, float); b = np.roll(r, -1, 0)
        for i in range(len(r)):
            a, e = r[i], b[i]; m = (x > min(a[0], e[0]) - 2) & (x < max(a[0], e[0]) + 2) & (z > min(a[1], e[1]) - 2) & (z < max(a[1], e[1]) + 2)
            if not m.any(): continue
            ab = e - a; l = ab @ ab
            if l < 1e-12: continue
            rx, rz = x[m] - a[0], z[m] - a[1]; t = np.clip((rx * ab[0] + rz * ab[1]) / l, 0, 1); D[m] = np.minimum(D[m], np.hypot(rx - t * ab[0], rz - t * ab[1]))
    return D.reshape(np.shape(X))


def smin(a, b, k): h = np.clip(k - np.abs(a - b), 0, None) / k; return np.minimum(a, b) - h * h * k * .25


def contour(F, x0, z0, s):
    """F<0 的区域的轮廓环（外环逆时针、洞顺时针，按 Godot Geometry2D 的叉积口径），线性插值到亚格精度"""
    F = np.pad(F, 1, constant_values=1e3); x0 -= s; z0 -= s; F = np.where(F == 0, 1e-9, F); I = F < 0; H, W = F.shape; nxt = {}
    js, is_ = np.nonzero((I[:-1, :-1] != I[:-1, 1:]) | (I[:-1, :-1] != I[1:, :-1]) | (I[1:, 1:] != I[:-1, 1:]) | (I[1:, 1:] != I[1:, :-1]))
    P = {}
    def pt(a, b):
        k = (a, b) if a < b else (b, a)
        if k not in P: (j0, i0), (j1, i1) = k; f0, f1 = F[j0, i0], F[j1, i1]; t = f0 / (f0 - f1); t = min(max(t, .001), .999); P[k] = (x0 + (i0 + (i1 - i0) * t) * s, z0 + (j0 + (j1 - j0) * t) * s)
        return k
    for j, i in zip(js.tolist(), is_.tolist()):
        c = [(j, i), (j, i + 1), (j + 1, i + 1), (j + 1, i)]; v = [bool(I[q]) for q in c]      # 绕一圈：x+、z+、x−、z−
        e = [(q, (q + 1) % 4) for q in range(4) if v[q] != v[(q + 1) % 4]]
        ent = [pt(c[a], c[b]) for a, b in e if not v[a] and v[b]]; ext = [pt(c[a], c[b]) for a, b in e if v[a] and not v[b]]
        if len(ent) == 1: nxt[ext[0]] = ent[0]
        else:      # 鞍点：里面连通与否按中心值
            ks = [(q, pt(c[a], c[b]), v[a]) for q, (a, b) in enumerate(e)]; con = F[j, i] + F[j, i + 1] + F[j + 1, i] + F[j + 1, i + 1] < 0
            for q, k, out in ks:
                if out: o = ks[(q + 1) % 4] if con else ks[(q - 1) % 4]; nxt[k] = o[1]
    out = []
    while nxt:
        k0 = k = next(iter(nxt)); r = []
        while k in nxt: r.append(P[k]); k = nxt.pop(k)
        if len(r) > 2: out.append(np.array(r))
    return out


def area(r): r = np.asarray(r); q = np.roll(r, -1, 0); return float((r[:, 0] * q[:, 1] - q[:, 0] * r[:, 1]).sum() / 2)


def simplify(r, tol=.006):
    """闭合环的道格拉斯-普克"""
    r = np.asarray(r, float); n = len(r); i0 = 0; i1 = int(np.argmax(((r - r[0]) ** 2).sum(1))); keep = {i0, i1}; st = [(i0, i1), (i1, n)]
    while st:
        a, b = st.pop()
        if b - a < 2: continue
        p, q = r[a], r[b % n]; d = q - p; l = np.hypot(*d); m = r[a + 1:b] - p; e = np.abs(d[0] * m[:, 1] - d[1] * m[:, 0]) / l if l > 1e-9 else np.hypot(m[:, 0], m[:, 1]); k = int(e.argmax())
        if e[k] > tol: k += a + 1; keep.add(k); st += [(a, k), (k, b)]
    return r[sorted(keep)]


def densify(r, mx=3.0):
    r = np.asarray(r, float); o = []
    for a, b in zip(r, np.roll(r, -1, 0)): n = max(1, int(np.ceil(np.hypot(*(b - a)) / mx))); o += [a + (b - a) * k / n for k in range(n)]
    return np.array(o)


def pieces(clip, regions, box, size=4.0):
    """regions = [(名, 编号, [环…])…]，按先后优先。返回 [(名, 编号, 点 Nx2, 三角 Mx3)…]"""
    x0, z0, x1, z1 = box; fl = lambda rr: [np.round(np.asarray(r, float), 4).ravel().tolist() for r in rr]; t = tempfile.mkdtemp(); a, b = t + "/in.json", t + "/out.json"; proj = t; open(t + "/project.godot", "w").write("[application]\nconfig/name=\"poly\"\n")
    json.dump({"size": size, "x0": x0, "z0": z0, "nx": int(np.ceil((x1 - x0) / size)), "nz": int(np.ceil((z1 - z0) / size)), "clip": fl(clip), "regions": [[n, i, fl(r)] for n, i, r in regions]}, open(a, "w")); r = subprocess.run([GD, "--headless", "--path", proj, "-s", HERE + "/poly.gd", "--", a, b], capture_output=True, text=True, encoding="utf-8", errors="replace"); w = [l for l in r.stdout.splitlines() + r.stderr.splitlines() if "[poly]" in l or "ERROR" in l]; print("\n".join(w[:12]))
    return [(n, int(i), np.array(p).reshape(-1, 2), np.array(q, int).reshape(-1, 3)) for n, i, p, q in json.load(open(b))]


def fill(H, fixed, it=1500):
    """没固定的格子用四邻平均扩散填平（先粗后细）"""
    import cv2; H = H.astype(np.float32); f = fixed
    def solve(H, f, lv):
        if lv and min(H.shape) > 24:
            w = f.astype(np.float32); sz = (H.shape[1] // 2, H.shape[0] // 2); ws = cv2.resize(w, sz, interpolation=cv2.INTER_AREA); hs = cv2.resize(H * w, sz, interpolation=cv2.INTER_AREA); g = ws > .25; c = np.where(g, hs / np.maximum(ws, 1e-6), 0); c = solve(c, g, lv - 1); H = np.where(f, H, cv2.resize(c, H.shape[::-1], interpolation=cv2.INTER_LINEAR))
        elif not f.all(): H = np.where(f, H, H[f].mean() if f.any() else 0)
        H = H.astype(np.float32)
        for _ in range(120): P = cv2.copyMakeBorder(H, 1, 1, 1, 1, cv2.BORDER_REPLICATE); H = np.where(f, H, (P[:-2, 1:-1] + P[2:, 1:-1] + P[1:-1, :-2] + P[1:-1, 2:]) / 4)
        return H
    return solve(H, f, 6)


def ccw(r): r = np.asarray(r, float); return r if area(r) > 0 else r[::-1]
def band(p, s0, s1, o0, o1, step=3.0):
    """中心线旁的一条带子（右正）→ 一串凸四边形"""
    s = arclen(p); n = max(1, int(np.ceil((s1 - s0) / step))); t = np.linspace(s0, s1, n + 1); q = np.stack([np.interp(t, s, p[:, 0]), np.interp(t, s, p[:, 1])], 1); f = np.stack([np.interp(t + .6, s, p[:, 0]) - np.interp(t - .6, s, p[:, 0]), np.interp(t + .6, s, p[:, 1]) - np.interp(t - .6, s, p[:, 1])], 1); f /= np.hypot(f[:, 0], f[:, 1])[:, None]; r = np.stack([-f[:, 1], f[:, 0]], 1); A, B = q + r * o0, q + r * o1
    return [ccw([A[i], A[i + 1], B[i + 1], B[i]]) for i in range(n)]


