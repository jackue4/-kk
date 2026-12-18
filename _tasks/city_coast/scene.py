"""CO-01 涩谷海岸 · 场景（离线）：路面、铁轨、隧道、桥、车站、镇子、岛、滨水步道、地标。
   输出：static（拼好的大网格，按 256 米格分块）、protos + inst（同样的东西摆很多份：房子 / 树 / 灯杆）、solids（站得上去 / 挡得住的盒子）。"""
import numpy as np, cv2
import layout as L, grid
from layout import arc, smooth1, frac_near, resample, catmull, SEA, EDGE_Y
from terrain import sample
from geo import *

CURB = 36      # 平涂、不吃投影（路沿这种十几厘米高的窄面，阴影图分辨不出，会出锯齿）
WHITE = C(.97, .97, .96); NAVY = C(.16, .22, .36); TEAL = C(.16, .50, .52); GREEN = C(.10, .46, .33); CREAM = C(.97, .90, .74); RED = C(.82, .20, .20); DARK = C(.20, .22, .27); GREY = C(.80, .81, .84); STEEL = C(.62, .67, .74); YEL = C(.98, .78, .16); WOODC = C(.80, .60, .44); SAND = C(.95, .90, .78)


class Scene:
    def __init__(s, T, E):
        s.T = T; s.E = E; s.road = G(); s.st = G(); s.det = G(); s.far = G(); s.solids = []; s.protos = {}; s.inst = {}; s.H = T["H"]; s.vis = T["vis"]; s.marks = []

    def h(s, x, z): return float(sample(s.H, [(x, z)])[0])
    # ---- 实心盒：中心 (x, z)、朝向 (ux, uz) 单位向量 = 长边、半长、半宽、长边两头的顶高、底高
    def solid(s, x, z, u, hl, hw, y0, y1, bot): s.solids.append((x, z, u[0], u[1], hl, hw, y0, y1, bot))
    def sbox(s, p, size, yaw=0.0): s.solid(p[0], p[2], (np.cos(yaw), -np.sin(yaw)), size[0] / 2, size[2] / 2, p[1] + size[1], p[1] + size[1], p[1])
    def put(s, kind, x, y, z, yaw=0.0, sc=1.0, tint=1.0): s.inst.setdefault(kind, []).append((x, y, z, yaw, sc, tint))


def seg(r, a, b, step=1, lift=0.0):
    m = (r["s"] >= a - 1e-6) & (r["s"] <= b + 1e-6); i = np.nonzero(m)[0]
    if step > 1: i = np.unique(np.concatenate([i[::step], i[-1:]]))
    p = r["p"][i]; return np.stack([p[:, 0], r["y"][i] + lift, p[:, 1]], 1), r["s"][i]


def frame(r, s):
    i = int(np.argmin(np.abs(r["s"] - s))); a, b = r["p"][max(i - 2, 0)], r["p"][min(i + 2, len(r["p"]) - 1)]; t = (b - a) / np.linalg.norm(b - a); return V(r["p"][i][0], r["y"][i], r["p"][i][1]), V(t[0], 0, t[1]), V(-t[1], 0, t[0])


def adaptive(p3, s, tol=.035, maxstep=12.0):
    """按弯度挑断面：直路稀、弯道密"""
    keep = [0]; i = 0; n = len(p3)
    while i < n - 1:
        j = i + 1
        while j + 1 < n and s[j + 1] - s[i] <= maxstep:
            q = p3[i:j + 2]; t = ((s[i:j + 2] - s[i]) / (s[j + 1] - s[i]))[:, None]
            if np.abs(q - (q[0] * (1 - t) + q[-1] * t)).max() > tol: break
            j += 1
        keep.append(j); i = j
    return np.array(keep)


# ------------------------------------------------------------------ 公路
def roads(S):
    R = L.ROADS; host = {}; J = {k: [] for k in R}
    for n, r in R.items():
        r["a"], r["b"] = 0.0, r["s"][-1]
    def join(n, end, hn):
        r, h = R[n], R[hn]; q = r["p"][0 if end == 0 else -1]; hs = frac_near(h["p"], h["s"], q); hp, ht, hr = frame(h, hs)
        d = np.abs((r["p"] - np.array([hp[0], hp[2]])) @ np.array([hr[0], hr[2]])); lim = h["w"] / 2 - .1; i = np.nonzero(d > lim)[0]
        if end == 0: r["a"] = r["s"][i[0]]
        else: r["b"] = r["s"][i[-1]]
        a = r["p"][i[0] if end == 0 else i[-1]]; side = np.sign((a - np.array([hp[0], hp[2]])) @ np.array([hr[0], hr[2]])); J[hn].append((frac_near(h["p"], h["s"], a), side, r["w"] / 2 + 3.0))
    for n in R:
        if n[0] == "s" and n != "south": join(n, 1, "coast")
    join("island", 0, "coast"); join("west_link", 1, "coast"); join("north_link", 1, "touge"); join("north", 0, "touge")
    R["touge"]["b"] -= 4; R["coast"]["b"] -= 4
    S.J = J
    # 环城大道的外半条：x/z = ±960 → ±973，外面一条人行道
    for k in range(4):
        c, s_ = [(1, 0), (0, 1), (-1, 0), (0, -1)][k]; rot = lambda u, v: (u * c - v * s_, u * s_ + v * c)
        # 这条边：外法线方向 u，沿边 v
        pts = np.array([rot(960, v) for v in np.linspace(-973, 973, 140)]); P3 = np.stack([pts[:, 0], np.full(len(pts), EDGE_Y + .02), pts[:, 1]], 1); t = P3[1] - P3[0]; right = np.array([-t[2], t[0]]); sgn = 1 if right @ np.array(rot(1, 0)) > 0 else -1
        v = np.linspace(-973, 973, 140); gap = np.ones(len(v))
        for n, r in R.items():
            e = r["p"][0]; 
            if max(abs(e[0]), abs(e[1])) < 980 and abs(e @ np.array(rot(1, 0)) - 960) < 40 and n not in ("coast", "touge"): vv = e @ np.array(rot(0, 1)); gap[np.abs(v - vv) < r["w"] / 2 + 6] = 0
        cc = np.stack([np.zeros_like(v), gap, np.zeros_like(v), np.full_like(v, 13 / 20)], 1) if sgn > 0 else np.stack([gap, np.zeros_like(v), np.zeros_like(v), np.full_like(v, 13 / 20)], 1)
        S.road.sweep(P3, [(0, 0), (13, 0)] if sgn > 0 else [(-13, 0), (0, 0)], ASPHALT, WHITE, uvraw=True, cols=cc)
        # 中线盖住城里城外两半的接缝（双黄线），两边各一条白虚线分车道；路口断开
        gy = grid.ground(); vv2 = np.arange(-940, 941, 2.0); ok2 = np.interp(vv2, v, gap) > .99
        for uu in (941, 937, 933): q2 = np.array([rot(uu, x) for x in vv2]); ok2 &= gy[(q2[:, 1] + 1024).astype(int), (q2[:, 0] + 1024).astype(int), 1] < 128
        ok2 = ~(np.convolve(~ok2, np.ones(5), "same") > 0); N_ = V(0, 1, 0); Y = C(1.0, .80, .27); AS = C(.47, .50, .57)
        def line(u0, u1, v0, v1, col, h=.035): a_, b_, c_, d_ = [V(*[rot(u_, v_)[0], EDGE_Y + h, rot(u_, v_)[1]]) for u_, v_ in ((u0, v0), (u0, v1), (u1, v1), (u1, v0))]; S.st.slab(a_, b_, c_, d_, FLAT, col, n=N_)
        for a, b in runs(ok2):
            if b - a < 4: continue
            for x in range(a, b, 24):
                e_ = min(x + 24, b); line(959.55, 960.45, vv2[x], vv2[e_], AS, .03); line(959.66, 959.84, vv2[x], vv2[e_], Y, .042); line(960.16, 960.34, vv2[x], vv2[e_], Y, .042)
            for x in range(a + 1, b - 2, 5):
                for uu in (953.4, 966.6): line(uu - .08, uu + .08, vv2[x], vv2[x + 2], WHITE, .034)
        for a, b in runs(gap > .5):
            if b - a < 2: continue
            q = P3[a:b + 1]; o = (lambda x: x) if sgn > 0 else (lambda x: -x); pr = [(13.0, 0), (13.05, .16), (13.35, .16), (17.6, .16), (17.6, -.5)]; pr = pr if sgn > 0 else [(-x, y) for x, y in pr[::-1]]
            S.st.sweep(q, pr, [CURB, FLAT, PAVER, FLAT] if sgn > 0 else [FLAT, PAVER, FLAT, CURB], [GREY, C(.90, .90, .92), C(.98, .96, .95), GREY] if sgn > 0 else [GREY, C(.98, .96, .95), C(.90, .90, .92), GREY])
    for n, r in R.items():
        p3, s = seg(r, r["a"], r["b"]); hw = r["w"] / 2; kp = adaptive(p3, s); flag = np.ones((len(s), 2))
        for js, side, half in J[n]: flag[np.abs(s - js) < half, 1 if side > 0 else 0] = 0
        kp = np.unique(np.concatenate([kp, np.nonzero(np.abs(np.diff(flag, axis=0)).sum(1))[0], np.nonzero(np.abs(np.diff(flag, axis=0)).sum(1))[0] + 1])).astype(int)
        mid = {"coast": .66, "touge": .66, "north": .66, "island": .33}.get(n, .33); cc = np.concatenate([flag, np.full((len(s), 1), mid), np.full((len(s), 1), hw / 20)], 1)
        S.road.sweep(p3[kp] + V(0, .03, 0), [(-hw, 0), (0, 0), (hw, 0)], ASPHALT, WHITE, s0=s[0], uvraw=True, cols=cc[kp])
        open_ = np.ones(len(s), bool)
        for a, b, *_ in r["tunnels"] + r["bridges"]: open_ &= ~((s > a) & (s < b))
        for side in (-1, 1):
            fl = flag[:, 1 if side > 0 else 0] > 0
            o = side * (hw + 4.2); tn = np.gradient(p3, axis=0); rt = np.stack([-tn[:, 2], tn[:, 0]], 1); rt /= np.linalg.norm(rt, axis=1)[:, None]; q = p3[:, [0, 2]]
            outh = sample(S.vis, q + rt * side * (hw + 6.3 if n != 'x' else 0)); out2 = sample(S.vis, q + rt * side * (hw + 8)); rise = outh - p3[:, 1]; drop = p3[:, 1] - np.minimum(sample(S.vis, q + rt * o), out2)
            incity = np.maximum(np.abs(q[:, 0]), np.abs(q[:, 1])) < 979
            ok = fl & open_ & ~incity
            # 路肩：混凝土边沟一条
            for a, b in runs(ok):
                k = a + adaptive(p3[a:b + 1], s[a:b + 1]); pr = [(hw, .03), (hw + .08, .12), (hw + 1.25, .12), (hw + 1.5, -.5)]; pr = pr if side > 0 else [(-x, y) for x, y in pr[::-1]]
                S.st.sweep(p3[k], pr, [CURB, PAVER if n == "coast" and s[a] < 2000 else CONCRETE, FLAT] if side > 0 else [FLAT, PAVER if n == "coast" and s[a] < 2000 else CONCRETE, CURB], [C(.86, .87, .9), C(.94, .94, .95), C(.8, .81, .84)], s0=s[a])
            # 挡墙：山一侧切得高的地方
            for a, b in runs(smooth_flag(ok & (rise > 1.4), 3)):
                if s[b] - s[a] < 8: continue
                k = a + adaptive(p3[a:b + 1], s[a:b + 1], maxstep=8); top = np.clip(sm(np.clip(rise[a:b + 1] + .7, .8, 5.7), 4)[k - a], .6, 5.8); tp = np.minimum(1, np.minimum(s[k] - s[a], s[b] - s[k]) / 5 + .1); top = top * tp
                wall(S, p3[k], rt[k] * side, hw + 1.35, top, s[k], STONE if (int(s[a]) // 100 + len(n)) % 3 else CONCRETE)
                S.marks.append(("wall", s[b] - s[a]))
            # 护栏：临崖一侧
            g = smooth_flag(ok & (drop > 1.6), 4)
            for a, b in runs(g):
                if s[b] - s[a] < 10: continue
                rail_guard(S, p3[a:b + 1], rt[a:b + 1] * side, hw + .95, s[a:b + 1])
        for a, b, *_ in r["tunnels"]: tunnel(S, r, a, b, n)
        for a, b, *_ in r["bridges"]: bridge(S, r, a, b, n)
        # 灯杆
        if n not in ("touge", "north"):
            for q in np.arange(r["a"] + 14, r["b"] - 10, 34):
                if any(a - 3 < q < b + 3 for a, b, *_ in r["tunnels"]) or any(abs(q - j[0]) < 9 for j in J[n]): continue
                c, t, rr = frame(r, q); sd = 1 if n == "coast" else -1; p = c + rr * sd * (hw + .75)
                if max(abs(p[0]), abs(p[2])) > 980: S.put("lamp", *p, yaw=np.arctan2(-rr[0] * sd, -rr[2] * sd))


def sm(a, s):
    """短数组也能用的平滑（两头按端值延长）"""
    r = int(s * 3.5) + 2; return smooth1(np.pad(np.asarray(a, float), r, mode="edge"), s)[r:-r]


def runs(m):
    m = np.asarray(m, bool); d = np.diff(np.concatenate([[0], m.astype(int), [0]])); return [(a, b - 1) for a, b in zip(np.nonzero(d == 1)[0], np.nonzero(d == -1)[0])]
def smooth_flag(m, k): m = np.convolve(m, np.ones(2 * k + 1), "same") > 0; return np.convolve(m, np.ones(2 * k + 1), "same") >= 2 * k + 1


def wall(S, p3, out, off, top, s, layer):
    """贴着切坡的挡墙：正面朝路，顶上一条压顶"""
    A = p3 + np.stack([out[:, 0] * off, 0 * off * out[:, 0] - .1, out[:, 1] * off], 1); B = A + np.stack([out[:, 0] * .25, top + .1, out[:, 1] * .25], 1); n = -np.stack([out[:, 0], 0 * out[:, 0], out[:, 1]], 1); k = 1 / span(layer); lo = C(.80, .82, .88); hi = C(.98, .98, 1.0); m = len(A) - 1
    uv = lambda q, y: np.stack([s * k, -y * k], 1); ua, ub = uv(A, p3[:, 1]), uv(B, p3[:, 1] + top); f = lambda c: np.broadcast_to(c, (m, 4))
    S.st.raw([A[:-1], A[1:], B[1:], B[:-1]], [n[:-1], n[1:], n[1:], n[:-1]], [f(lo), f(lo), f(hi), f(hi)], layer, [ua[:-1], ua[1:], ub[1:], ub[:-1]])
    o = np.stack([out[:, 0], 0 * out[:, 0], out[:, 1]], 1); B0 = B - o * .12; C0 = B0 + V(0, .28, 0); D0 = C0 + o * .7; w = C(.93, .94, .95); F0 = D0 - V(0, .04, 0); F1 = F0 + o * 4.6 + V(0, .5, 0); gr = C(.86, 1.0, .88)
    S.st.raw([B0[:-1], B0[1:], C0[1:], C0[:-1]], [n[:-1], n[1:], n[1:], n[:-1]], [f(w)] * 4, CURB); up = np.broadcast_to(V(0, 1, 0), (m, 3)); S.st.raw([C0[:-1], C0[1:], D0[1:], D0[:-1]], [up] * 4, [f(w)] * 4, FLAT)
    g = lambda q: q[:, [0, 2]] / span(GRASS); S.st.raw([F0[:-1], F0[1:], F1[1:], F1[:-1]], [up] * 4, [f(gr)] * 4, GRASS, [g(F0)[:-1], g(F0)[1:], g(F1)[1:], g(F1)[:-1]])      # 墙顶一条草台，接到后面的山坡
    for j in range(m):      # 墙体实心（含草台）
        a, b = C0[j], C0[j + 1]; d = b - a; l = np.hypot(d[0], d[2])
        if l < .05: continue
        mid = (a + b) / 2 + (o[j] + o[j + 1]) / 2 * 2.3; S.solid(mid[0], mid[2], (d[0] / l, d[2] / l), l / 2 + .15, 2.35, a[1], b[1], min(a[1], b[1]) - max(top[j], top[j + 1]) - 1.2)


def rail_guard(S, p3, out, off, s, white=WHITE):
    """白色波形护栏：两道梁 + 立柱"""
    k = adaptive(p3, s, .05, 8); q = p3[k] + np.stack([out[k, 0] * off, 0 * k + .0, out[k, 1] * off], 1); d = np.gradient(q, axis=0); side = 1 if (d[0, 0] * out[k[0], 1] - d[0, 2] * out[k[0], 0]) > 0 else -1
    pr = [(-.05, .52), (-.05, .86), (.05, .86), (.05, .52)]; S.det.sweep(q, pr, FLAT, [white, white, dim(white, .93)], s0=s[0])
    n = max(2, int((s[-1] - s[0]) / 4)); t = np.linspace(s[0], s[-1], n + 1)
    P = np.stack([np.interp(t, s, p3[:, i]) for i in range(3)], 1); O = np.stack([np.interp(t, s, out[:, i]) for i in range(2)], 1)
    for a, o in zip(P, O): S.put("gpost", a[0] + o[0] * (off + .1), a[1], a[2] + o[1] * (off + .1), np.arctan2(o[0], o[1]))


ARCH = lambda w, h, n=9: [(w, 0), (w, h * .52)] + [(w * np.cos(a), h * .52 + (h * .48) * np.sin(a)) for a in np.linspace(0, np.pi, n)[1:-1]] + [(-w, h * .52), (-w, 0)]


def tunnel(S, r, a, b, name):
    hw = r["w"] / 2; w = hw + 1.5; h = 6.1; p3, s = seg(r, a - .5, b + .5); k = adaptive(p3, s, .03, 6); q = p3[k]; arch = ARCH(w, h)
    lay = [TILE_W] + [CONCRETE] * (len(arch) - 3) + [TILE_W]; tl = C(.80, .90, 1.0, .72); cc = C(.50, .66, .88, .80); S.st.sweep(q, arch, lay, [tl] + [cc] * (len(arch) - 3) + [tl], s0=s[0])
    # 墙脚一条深色、腰线一条橙
    for sd in (-1, 1):
        for y0, y1, c, d in ((.0, .9, C(.30, .36, .50), .04), (2.0, 2.25, C(.98, .70, .22, .25), .05)):
            x = sd * (w - d); pr = [(x, y0), (x, y1)] if sd > 0 else [(x, y1), (x, y0)]; S.st.sweep(q, pr, FLAT, c, s0=s[0])
        pr = [(hw, .03), (hw, .2), (w, .2)] if sd > 0 else [(-w, .2), (-hw, .2), (-hw, .03)]; S.st.sweep(q, pr, FLAT, C(.82, .84, .9), s0=s[0])
        # 连续灯带
        pr = [(sd * (w * .62) + .22, 5.18), (sd * (w * .62) - .22, 5.18)]; S.st.sweep(q, pr, FLAT, C(1.0, .95, .82, .96), s0=s[0])
    # 拱肋
    A = np.array(arch); In = A * [(w - .34) / w, (h - .34) / h]
    for t in np.arange(a + 4, b - 2, 7.0):
        c, f, rt = frame(r, t); P = lambda q, d: c + rt * q[:, :1] + V(0, 1, 0) * q[:, 1:] + f * d; m = len(A) - 1; col = np.broadcast_to(C(.62, .78, .96, .75), (m, 4))
        for d, sg in ((-.35, -1), (.35, 1)): o, i = P(A, d), P(In, d); nn = np.broadcast_to(f * sg, (m, 3)); S.st.raw([o[:-1], o[1:], i[1:], i[:-1]], [nn] * 4, [col] * 4, FLAT)
        i0, i1 = P(In, -.35), P(In, .35); cen = c + V(0, h * .45, 0); nn = cen - (i0[:-1] + i0[1:]) / 2; nn /= np.linalg.norm(nn, axis=1)[:, None]; S.st.raw([i0[:-1], i0[1:], i1[1:], i1[:-1]], [nn] * 4, [col] * 4, FLAT)
    # 洞门
    for t, sg in ((a - .5, -1), (b + .5, 1)):
        c, f, rt = frame(r, t); f = f * sg; W = w + 8; H = h + 4.6; st = C(.90, .89, .88); P = lambda x, y, d=0.0: c + rt * x + V(0, y, 0) + f * d; D = 1.6; ly = STONE
        arcp = [(x, y) for x, y in arch]
        def pf(q4): q4 = [np.array(v, float) for v in q4]; k_ = 1 / span(ly); S.st.quads(*[P(v[0], v[1], D) for v in q4], f, ly, *[(v[0] * k_, -v[1] * k_) for v in q4], dim(st, .86), st)
        pf([(-W, -1), (-w, -1), (-w, H), (-W, H)]); pf([(w, -1), (W, -1), (W, H), (w, H)])
        for (x0, y0), (x1, y1) in zip(arcp[1:-2], arcp[2:-1]): pf([(x1, y1), (x0, y0), (x0, H), (x1, H)])
        for (x0, y0), (x1, y1) in zip(arcp[:-1], arcp[1:]):      # 门洞内侧厚度 + 一圈浅色拱圈
            m = V(0, 0, 0) + rt * -(x0 + x1) + V(0, 1, 0) * (2 * h * .4 - y0 - y1); m /= np.linalg.norm(m); S.st.slab(P(x0, y0, -.6), P(x1, y1, -.6), P(x1, y1, D), P(x0, y0, D), CONCRETE, C(.8, .82, .88), n=m)
            e = 1.13; S.st.quads(P(x0, y0, D + .12), P(x1, y1, D + .12), P(x1 * e, y1 * e * (1 if y1 > 1 else 1), D + .12), P(x0 * e, y0 * e, D + .12), f, FLAT, (0, 0), (0, 0), (0, 0), (0, 0), C(.97, .96, .93))
        for x0, x1 in ((-W, W),): S.st.slab(P(x0 - .3, H, D + .25), P(x1 + .3, H, D + .25), P(x1 + .3, H + .5, D + .25), P(x0 - .3, H + .5, D + .25), FLAT, C(.95, .95, .94), n=f); S.st.slab(P(x0 - .3, H + .5, D + .25), P(x1 + .3, H + .5, D + .25), P(x1 + .3, H + .5, -5), P(x0 - .3, H + .5, -5), GRASS, C(.9, 1, .9), n=V(0, 1, 0))
        for x in (-W, W): S.st.slab(P(x, -1, D), P(x, -1, -5), P(x, H, -5), P(x, H, D), ly, st, n=rt * np.sign(x))
        rr = rt if np.dot(np.cross(V(0, 1, 0), f), rt) > 0 else -rt; S.st.sign(P(0, h + 1.35, D + .16) - rr * 3.0, rr, 6.0, 1.5, f, 3, {"coast": 8, "north": 9}.get(name, 10))


def bridge(S, r, a, b, name):
    hw = r["w"] / 2; p3, s = seg(r, max(a - 5, 0), b + 5); k = adaptive(p3, s, .04, 10); q = p3[k]; e = hw + 1.3; cc = C(.93, .94, .95); lo = C(.74, .78, .86)
    S.st.sweep(q, [(-e, -1.3), (-e, .12), (-e, .95), (-e + .3, .95), (-e + .3, .03)], [CONCRETE, FLAT, FLAT, FLAT], [lo, cc, WHITE, cc], s0=s[0]); S.st.sweep(q, [(e - .3, .03), (e - .3, .95), (e, .95), (e, -1.3)], [FLAT, FLAT, CONCRETE], [cc, WHITE, lo], s0=s[0])
    S.st.sweep(q, [(-e + .3, .03), (-hw, .03)], CONCRETE, cc); S.st.sweep(q, [(hw, .03), (e - .3, .03)], CONCRETE, cc); S.st.sweep(q, [(e, -1.3), (-e, -1.3)], CONCRETE, dim(lo, .9))
    for j in range(len(k) - 1):
        A, B = q[j], q[j + 1]; d = B - A; l = np.hypot(d[0], d[2]); S.solid((A[0] + B[0]) / 2, (A[2] + B[2]) / 2, (d[0] / l, d[2] / l), l / 2 + .4, e, A[1], B[1], min(A[1], B[1]) - 1.3)
    if b - a < 90: return
    if name == "touge":      # 大拱
        c0, c1 = frame(r, a)[0], frame(r, b)[0]; m = 22; t = np.linspace(0, 1, m + 1); ax = c0 + (c1 - c0) * t[:, None]; ay = ax[:, 1] - 2.0 - 34 * (1 - 4 * t * (1 - t)); f = (c1 - c0) / np.linalg.norm(c1 - c0); rt = np.cross(f, V(0, 1, 0))
        for sd in (-3.2, 3.2):
            for i in range(m): S.st.beam(V(ax[i, 0], ay[i], ax[i, 2]) + rt * sd, V(ax[i + 1, 0], ay[i + 1], ax[i + 1, 2]) + rt * sd, 1.3, 1.7, FLAT, C(.90, .36, .30))
            for i in range(1, m, 2):
                u = frame(r, a + (b - a) * t[i])[0]; S.st.beam(V(ax[i, 0], ay[i], ax[i, 2]) + rt * sd, V(u[0], u[1] - 1.2, u[2]) + rt * sd, .6, .6, FLAT, C(.94, .46, .38))
        return
    for t in np.arange(a + 14, b - 8, 28):
        c, f, rt = frame(r, t); g = max(S.h(c[0], c[2]), -6) - 1.5; H = c[1] - 1.3 - g
        if H < 1.5: continue
        yaw = np.arctan2(-f[2], f[0]); S.st.box((c[0], g, c[2]), (1.8, H - 1, r["w"] * .62), yaw, CONCRETE, dim(lo, .95), cc); S.st.box((c[0], c[1] - 2.3, c[2]), (2.2, 1.0, r["w"] * .95), yaw, FLAT, cc, bottom=True)


# ------------------------------------------------------------------ 铁轨
def rails(S):
    r = L.RAILS["rail"]; sea_end = r["bridges"][0][1]; tot = r["s"][-1]
    for a, b, sea in ((0, sea_end, 1), (sea_end, tot, 0)):
        p3, s = seg(r, a, b); k = adaptive(p3, s, .03, 10); q = p3[k]
        S.st.sweep(q, [(-2.3, -.75), (-1.7, -.2), (1.7, -.2), (2.3, -.75)] if not sea else [(-1.75, -.2), (1.75, -.2)], TRACK, WHITE, s0=s[0], uvraw=True)
        rails_only(S, q, s[0])
        if sea:
            cc = C(.90, .93, .95); lo = C(.60, .72, .80); S.st.sweep(q, [(-2.7, -1.15), (-2.7, .02), (-2.25, .02), (-2.25, -.22), (-1.75, -.22)], FLAT, [lo, cc, cc, cc]); S.st.sweep(q, [(1.75, -.22), (2.25, -.22), (2.25, .02), (2.7, .02), (2.7, -1.15)], FLAT, [cc, cc, cc, lo]); S.st.sweep(q, [(2.7, -1.15), (-2.7, -1.15)], FLAT, dim(lo, .8))
            for t in np.arange(6, b - 4, 14):
                c, f, rt = frame(r, t); yaw = np.arctan2(-f[2], f[0])
                for sd in (-1.6, 1.6): p = c + rt * sd; S.st.prism((p[0], -2.5, p[2]), 8, .62, .55, c[1] + 1.4, FLAT, C(.42, .62, .70), C(.86, .90, .93), False)
                S.st.box((c[0], c[1] - 1.75, c[2]), (1.2, .62, 4.9), yaw, FLAT, C(.80, .86, .90), bottom=True)
            for j in range(len(k) - 1):
                A, B = q[j], q[j + 1]; d = B - A; l = np.hypot(d[0], d[2]); S.solid((A[0] + B[0]) / 2, (A[2] + B[2]) / 2, (d[0] / l, d[2] / l), l / 2 + .4, 2.7, A[1] - .1, B[1] - .1, A[1] - 1.15)
    c = S.E["c"]; p3 = np.stack([c["p"][:, 0], c["y"] + 0 * c["s"], c["p"][:, 1]], 1); rails_only(S, p3[::4], 0)
    # 接触网：海上门形架，岸上单边柱；电线每档一段、带垂度
    poles = []
    for t in np.arange(10, tot, 40):
        c, f, rt = frame(r, t); sea = t < sea_end; sd = -1 if 1950 < t < 4300 else 1; base = c + rt * 2.45 * sd; y = c[1] - (.2 if sea else .6); st = C(.36, .50, .62)
        if any(abs(c[0] - x) < 7 for x in range(-720, 721, 240)) and abs(c[2] - 1088) < 4: c, f, rt = frame(r, t + 12); base = c + rt * 2.45 * sd
        if 1060 < c[0] < 1380 and abs(c[2] + 240.5) < 18:      # CU-01 悬索桥（轴线 z = -240.5）底下不立门架：往离桥远的一头挪，这一档电线压低从桥底下穿（见下面电线那段）
            tt = max((t - 22, t + 22), key=lambda u: abs(frame(r, u)[0][2] + 240.5)); c, f, rt = frame(r, tt); base = c + rt * 2.45 * sd; y = c[1] - (.2 if sea else .6)
        S.det.prism((base[0], y, base[2]), 6, .14, .11, 7.0, FLAT, st, st, False); S.det.beam(base + V(0, 5.9, 0), c + V(0, 5.9, 0) - rt * .5 * sd, .10, .10, FLAT, st); S.det.beam(base + V(0, 6.6, 0), c + V(0, 5.95, 0), .06, .06, FLAT, st)
        if sea: o = c - rt * 2.45 * sd; S.det.prism((o[0], y, o[2]), 6, .14, .11, 7.0, FLAT, st, st, False); S.det.beam(o + V(0, 6.3, 0), base + V(0, 6.3, 0), .16, .16, FLAT, st)
        poles.append(c)
    for a, b in zip(poles[:-1], poles[1:]):
        lo_ = min(a[0], b[0]) < 1380 and max(a[0], b[0]) > 1060 and min(a[2], b[2]) < -225.5 and max(a[2], b[2]) > -255.5      # 从悬索桥底下穿的这一档：压低、拉直（桥底约 10.1，车顶约 9.1）
        for h, sag in (((4.2, 0), (4.45, 0)) if lo_ else ((5.6, 0), (6.45, .55))): wire(S, a + V(0, h, 0), b + V(0, h, 0), sag)


def rails_only(S, q, s0):
    for x in (-.72, .72): S.st.sweep(q, [(x - .05, -.2), (x - .05, 0), (x + .05, 0), (x + .05, -.2)], FLAT, [C(.42, .38, .38), C(.86, .90, .95), C(.42, .38, .38)], s0=s0)


def wire(S, a, b, sag, n=5, w=.035, c=C(.22, .25, .32)):
    t = np.linspace(0, 1, n + 1 if sag else 2)[:, None]; p = a + (b - a) * t - V(0, 1, 0) * (sag * 4 * t * (1 - t))
    d = b - a; rt = np.array([-d[2], 0, d[0]]) / max(np.hypot(d[0], d[2]), 1e-6); f = np.broadcast_to(c, (len(p) - 1, 4))
    for u in (rt * w, V(0, w, 0)): nn = np.broadcast_to(V(0, 1, 0), (len(p) - 1, 3)); S.det.raw([p[:-1] - u, p[1:] - u, p[1:] + u, p[:-1] + u], [nn] * 4, [f] * 4, 35)


def crossings(S):
    """道口：轨面铺板、黄黑护栏、警报机；拦杆另存（游戏里列车来了才落）"""
    r = L.RAILS["rail"]; out = []
    items = [(V(x, 0, 1088), V(0, 0, 1), L.ROADS["s%d" % x]["w"] / 2) for x in range(-720, 721, 240)]
    i, j = L.ROADS["coast"]["cross"][0]; cs = L.ROADS["coast"]; c, t, _ = frame(cs, cs["s"][i]); items.append((c, t, cs["w"] / 2))
    for c, t, hw in items:
        s0 = frac_near(r["p"], r["s"], (c[0], c[2])); rc, rf, rr = frame(r, s0); y = rc[1]; right = V(-t[2], 0, t[0]); sk = abs(t @ rr); half = (hw + 1) / max(sk, .4)
        for a, b in ((-2.6, -.82), (-.62, .62), (.82, 2.6)):      # 铺板
            S.st.flat(rc + rf * -half + rr * a, rc + rf * half + rr * a, rc + rf * half + rr * b, rc + rf * -half + rr * b, V(0, 1, 0), BRICK, C(.86, .50, .42)) if a * b > 0 else S.st.flat(rc + rf * -half + rr * a, rc + rf * half + rr * a, rc + rf * half + rr * b, rc + rf * -half + rr * b, V(0, 1, 0), FLAT, C(.46, .44, .48))
            q = len(S.st.P); S.st.P[-1] = S.st.P[-1] + V(0, .045, 0)
        for sg in (-1, 1):           # 来车方向：从 -t*sg 来，左侧通行 → 警报机在左边
            left = -right * sg if False else right * -sg; st = rc - t * sg * (4.6 / max(sk, .4) ** .5); post = st + left * (hw + .9); yaw = np.arctan2(-t[0] * sg, -t[2] * sg); p = V(post[0], y, post[2]); S.put("signal", *p, yaw); S.sbox((p[0], y, p[2]), (.5, 3.5, .5))
            out.append((p[0], y, p[2], -left[0], -left[2], 2 * hw * .56, s0))
            oth = st - left * (hw + .9); out.append((oth[0], y, oth[2], left[0], left[2], 2 * hw * .56, s0)); S.put("barrier_box", oth[0], y, oth[2], yaw + np.pi)
            for k in (post, oth):
                for d in (2.2, 4.4): e = k - t * sg * d; yy = S.h(e[0], e[2]); S.put("hazpost", e[0], yy, e[2], yaw)
                S.det.beam(V(k[0], y + .85, k[2]), V(k[0], S.h(*(k - t * sg * 4.4)[[0, 2]]) + .85, k[2]) - t * sg * 4.4, .10, .10, HAZARD, WHITE)
            sg_p = post - t * sg * 7; yy = S.h(sg_p[0], sg_p[2]); S.put("warnsign", sg_p[0], yy, sg_p[2], yaw)
    S.cross = out


# ------------------------------------------------------------------ 车站
def platform(S, c, u, ln, w, y, side, name_i, canopy=.62, deckbase=None, red=False, seed=0):
    """c = 轨道中心处站台中点 (x, z)，u = 轨道方向，side = 站台在轨道右(+1) / 左(-1)；y = 轨面高"""
    u = V(u[0], 0, u[1]); rt = V(-u[2], 0, u[0]) * side; top = y + 1.02; o = V(c[0], 0, c[1]) + rt * (1.62 + w / 2); yaw = np.arctan2(-u[2], u[0]); P = lambda a, b, h: o + u * a + rt * b + V(0, h, 0); g = S.st; base = y - 1.6 if deckbase is None else deckbase
    g.box(P(0, 0, base), (ln, top - base - .02, w), yaw, CONCRETE, C(.72, .76, .84), C(.90, .91, .94), PAVER, C(.95, .95, .97), bottom=True); S.sbox(P(0, 0, base), (ln, top - base, w), yaw)
    f = lambda a0, a1, b0, b1, h, lay, co: g.flat(P(a0, b0, h), P(a1, b0, h), P(a1, b1, h), P(a0, b1, h), V(0, 1, 0), lay, co)
    f(-ln / 2, ln / 2, -w / 2, -w / 2 + .35, top + .01, FLAT, C(.96, .97, .98)); g.slab(P(-ln / 2, -w / 2 + .75, top + .012), P(ln / 2, -w / 2 + .75, top + .012), P(ln / 2, -w / 2 + 1.35, top + .012), P(-ln / 2, -w / 2 + 1.35, top + .012), TACTILE, WHITE, n=V(0, 1, 0))
    cl = ln * canopy; n = max(2, int(cl // 7)); h = 3.5; ro = C(.30, .46, .52); ri = C(.70, .80, .84)
    b0, b1 = -w / 2 + .5, w / 2 - .1; a0, a1 = -cl / 2, cl / 2
    g.slab(P(a0, b0, top + h + .15), P(a1, b0, top + h + .15), P(a1, .4, top + h + .55), P(a0, .4, top + h + .55), METAL, ro, n=V(0, 1, 0)); g.slab(P(a0, .4, top + h + .55), P(a1, .4, top + h + .55), P(a1, b1, top + h + .3), P(a0, b1, top + h + .3), METAL, ro, n=V(0, 1, 0))
    g.slab(P(a0, b0, top + h), P(a1, b0, top + h), P(a1, .4, top + h + .4), P(a0, .4, top + h + .4), WOOD, ri, n=V(0, -1, 0)); g.slab(P(a0, .4, top + h + .4), P(a1, .4, top + h + .4), P(a1, b1, top + h + .15), P(a0, b1, top + h + .15), WOOD, ri, n=V(0, -1, 0))
    for b in (b0, b1): hh = h if b == b0 else h + .15; g.box(P(0, b, top + hh - .12), (cl, .34, .08), yaw, FLAT, WHITE, bottom=True)
    for i in range(n + 1):
        a = a0 + 1.0 + (cl - 2) * i / n; p = P(a, .35, top); g.prism(p, 10, .30, .30, .9, FLAT, C(.10, .36, .46), C(.10, .36, .46), False); g.prism(p + V(0, .9, 0), 10, .19, .19, 1.5, FLAT, C(.86, .89, .93), C(.92, .94, .96), False); g.prism(p + V(0, 2.4, 0), 10, .20, .20, 1.45, STRIPE, WHITE, WHITE, False); g.box(p, (.8, .16, .8), yaw, FLAT, C(.96, .74, .20))
        S.det.beam(p + V(0, h - .1, 0), P(a, b0 + .3, top + h), .10, .12, FLAT, C(.30, .46, .52)); S.det.beam(p + V(0, h - .1, 0), P(a, b1 - .3, top + h + .1), .10, .12, FLAT, C(.30, .46, .52))
        if i < n: g.box(P(a + (cl - 2) / n * .5, -.4, top + h - .12), (1.6, .08, .16), yaw, FLAT, C(1, .97, .86, .9), bottom=True)
        if i % 2 == 0 and i < n:
            q = P(a + 2.4, .75, top); S.put("bench", q[0], q[1], q[2], np.arctan2(-rt[0], -rt[2]))
    for a in (-ln * .36, ln * .12):      # 站牌
        q = P(a, w / 2 - .5, top); g.box(q, (.1, 2.5, .1), yaw, FLAT, DARK); q2 = q + u * 2.6; g.box(q2, (.1, 2.5, .1), yaw, FLAT, DARK); nn = -rt; uu = np.cross(V(0, 1, 0), nn); cen = (q + q2) / 2 + V(0, 1.45, 0); g.sign(cen - uu * 1.4 + nn * .07, uu, 2.8, .95, nn, 3, name_i, C(1, 1, 1, .15)); g.sign(cen + uu * 1.4 - nn * .07, -uu, 2.8, .95, -nn, 3, name_i, C(1, 1, 1, .15))
    p3 = np.array([P(-ln / 2, w / 2 - .1, top), P(ln / 2, w / 2 - .1, top)])
    return P, top, yaw


def stairs(S, a, b, w, n=None, layer=PAVER, solid=True):
    """从 a（高）到 b（低），宽 w"""
    a, b = np.asarray(a, float), np.asarray(b, float); d = b - a; hl = np.hypot(d[0], d[2]); u = V(d[0], 0, d[2]) / hl; n = n or max(2, int(round((a[1] - b[1]) / .18))); yaw = np.arctan2(-u[2], u[0]); rt = V(-u[2], 0, u[0])
    for i in range(n): y = a[1] - (a[1] - b[1]) * (i + 1) / n; c = a + u * hl * (i + .5) / n; S.st.box((c[0], y - .5, c[2]), (hl / n + .02, .5 + (a[1] - b[1]) / n * .0, w), yaw, FLAT, C(.82, .82, .86), C(.90, .90, .92), layer, C(.99, .97, .95), sides=4 | 1 | 2)
    for sd in (-1, 1): S.st.beam(a + rt * sd * (w / 2 + .15) + V(0, .12, 0), b + rt * sd * (w / 2 + .15) + V(0, .12, 0), .34, .7, FLAT, C(.93, .93, .94)); pipe_rail(S, np.array([a + rt * sd * (w / 2 + .15) + V(0, .4, 0), b + rt * sd * (w / 2 + .15) + V(0, .4, 0)]), .75)
    if solid: m = (a + b) / 2; S.solid(m[0], m[2], (u[0], u[2]), hl / 2, w / 2, a[1], b[1], min(a[1], b[1]) - 1.2)


def pipe_rail(S, P3, h=1.05, every=2.2, c=WHITE, bars=2):
    P3 = np.asarray(P3, float)
    for A, B in zip(P3[:-1], P3[1:]):
        for i in range(bars): y = h * (1 - .42 * i); S.det.beam(A + V(0, y, 0), B + V(0, y, 0), .07, .07, FLAT, c)
        n = max(1, int(np.linalg.norm(B - A) / every))
        for i in range(n + 1): q = A + (B - A) * i / n; S.det.box(q, (.07, h, .07), 0, FLAT, c, sides=15)


def stations(S):
    g = S.st; r = L.RAILS["rail"]
    # 海上駅：站台在轨道西侧，木栈桥接回岸边
    P, top, yaw = platform(S, (1290, 0), (0, 1), 76, 6.4, 5.4, 1, 0, deckbase=4.2)
    xw = 1290 - 1.62 - 6.4
    for z in np.arange(-34, 35, 8.5):
        for x in (xw + 1, xw + 5.4): g.prism((x, -3, z), 8, .5, .45, 7.4, FLAT, C(.42, .62, .70), C(.86, .90, .93), False)
    pipe_rail(S, [(xw + .12, top, -38), (xw + .12, top, -3.2)], every=2.6); pipe_rail(S, [(xw + .12, top, 3.2), (xw + .12, top, 38)], every=2.6)
    for z in (-38, 38): pipe_rail(S, [(xw + .12, top, z), (xw + 5.2, top, z)])
    boardwalk(S, [(1061, 6.05, 0), (1070, 6.1, 0), (1180, top - .02, 0), (xw + .05, top - .02, 0)], 6.0)
    S.put("phonebox", xw + 1.3, top, -26, np.pi / 2); S.put("vending", xw + 1.0, top, -21, np.pi / 2); S.put("vending2", xw + 1.0, top, -19.6, np.pi / 2)
    for z in (-30, -14, 14, 30): S.put("planter", xw + 1.0, top, z, np.pi / 2)
    # 浜町駅：南岸道口东边
    P, top, yaw = platform(S, (52, 1088), (1, 0), 56, 5.2, 6.9, -1, 1, deckbase=6.0); z1 = 1088 - 1.62 - 5.2
    for x in (28, 74): S.put("planter", x, top, z1 + .7, 0)
    S.put("vending", 34, top, z1 + .7, 0); S.put("phonebox", 70, top, z1 + .9, 0); pipe_rail(S, [(26, top, z1 + .1), (79, top, z1 + .1)])
    stairs(S, (24.2, top, 1088 - 1.62 - 2.6), (20.6, 6.95, 1088 - 1.62 - 2.6), 4.4)
    # 崖下駅
    t = frac_near(r["p"], r["s"], (-1431, 560)); c, f, rt = frame(r, t); P, top, yaw = platform(S, (c[0] + rt[0] * .55, c[2] + rt[2] * .55), (f[0], f[2]), 48, 4.6, c[1], 1, 2, .5, deckbase=c[1] - 1.5)
    q = P(0, 1.6, top); S.put("vending", q[0], top, q[2], np.arctan2(-rt[0], -rt[2])); a = P(-24, 0, top); b = P(-27.5, 0, c[1]); stairs(S, a, b, 3.8)
    # 星見峠駅（山顶，天空轨道）：站台南侧接观景台
    P, top, yaw = platform(S, (-1262, -1428), (1, 0), 64, 7.0, 172.0, 1, 3, .6, deckbase=169.5); stairs(S, (-1262, top, -1428 + 1.62 + 7), (-1262, 171.0, -1428 + 1.62 + 7 + 4.6), 10)
    for x in (-1286, -1240): S.put("vending2", x, top, -1428 + 1.62 + 6.3, np.pi)
    # 渋谷駅：JR 路基上的短站台
    P, top, yaw = platform(S, (70.8, -140), (-.02, 1), 70, 4.2, 4.95, 1, 15, .7, deckbase=3.9)
    stairs(S, (64.8, top, -104.8), (64.7, 4.95, -101), 3.6)


def boardwalk(S, pts, w, posts=True, layer=WOOD, c=WOODC, rail=True, name=None):
    pts = [np.array(p, float) for p in pts]
    for A, B in zip(pts[:-1], pts[1:]):
        d = B - A; l = np.hypot(d[0], d[2]); u = V(d[0], 0, d[2]) / l; rt = V(-u[2], 0, u[0]) * w / 2; S.st.slab(A - rt, B - rt, B + rt, A + rt, layer, c, n=V(0, 1, 0)); S.st.slab(A - rt - V(0, .45, 0), B - rt - V(0, .45, 0), B + rt - V(0, .45, 0), A + rt - V(0, .45, 0), FLAT, dim(c, .6), n=V(0, -1, 0))
        for sd in (-1, 1): S.st.slab(A + rt * sd - V(0, .45, 0), B + rt * sd - V(0, .45, 0), B + rt * sd, A + rt * sd, FLAT, dim(c, .8), n=rt * sd); (pipe_rail(S, [A + rt * sd * .97, B + rt * sd * .97], every=2.8, c=C(.95, .94, .90)) if rail else None)
        S.solid((A[0] + B[0]) / 2, (A[2] + B[2]) / 2, (u[0], u[2]), l / 2 + .1, w / 2, A[1], B[1], min(A[1], B[1]) - .45)
        if posts:
            for t in np.arange(4, l, 9.0):
                for sd in (-.8, .8): q = A + d * t / l + rt * sd; S.st.prism((q[0], -3, q[2]), 6, .26, .24, q[1] + 2.6, FLAT, C(.36, .34, .40), C(.62, .50, .42), False)
