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
        s.T = T; s.E = E; s.road = G(); s.st = G(); s.det = G(); s.far = G(); s.solids = []; s.protos = {}; s.inst = {}; s.H = T["H"]; s.vis = T["vis"]; s.marks = []; s.benches = []; s.cross_at = [(n, sc, 4.6) for n, sc, sr in xings()]

    def h(s, x, z): return float(sample(s.H, [(x, z)])[0])
    def green(s, x, z):
        """栽树用的高度：挡墙顶上的草台比山坡高，落在草台上的树按草台算（原来 58 棵埋在草台里，SCN-11）。贴着墙顶压条的返回 None"""
        y = s.h(x, z)
        for P, O, top in s.benches:
            d = np.hypot(P[:, 0] - x, P[:, 1] - z); j = int(np.argmin(d))
            if d[j] > 9: continue
            e = np.array([x, z]) - P[j]; k = float(e @ O[j])
            if abs(float(e[0] * -O[j][1] + e[1] * O[j][0])) > 7 or not -1.2 < k < 4.9: continue
            if k < .5 or k > 4.3: return None
            y = max(y, float(top[j]) + .5 * k / 4.6)
        return y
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


def adaptive(p3, s, tol=.035, maxstep=12.0, turn=2.6):
    """按弯度挑断面：直路稀、弯道密。turn = 每段最多转几度（只看弦高的话急弯里的边线看得出折角，最多 5 度一折）"""
    keep = [0]; i = 0; n = len(p3); t_ = np.diff(p3, axis=0); hd = np.unwrap(np.arctan2(t_[:, 2], t_[:, 0])); lim = np.radians(turn)
    while i < n - 1:
        j = i + 1
        while j + 1 < n and s[j + 1] - s[i] <= maxstep:
            q = p3[i:j + 2]; t = ((s[i:j + 2] - s[i]) / (s[j + 1] - s[i]))[:, None]
            if np.abs(q - (q[0] * (1 - t) + q[-1] * t)).max() > tol or np.ptp(hd[i:j + 1]) * (j + 1 - i) / (j - i) > lim: break
            j += 1
        keep.append(j); i = j
    return np.array(keep)


HW = lambda k: 13 if k % 2 == 0 else 8      # 外城方格路半宽（city_layout.hw）
RET = 4.6      # 环城大道人行道宽 = 路口倒圆半径
LANDINGS = ((-240.5, 9.5, 976.5), (-720.0, 11.3, 977.0), (720.0, 11.3, 977.0))      # CU-01 引桥 / 湾岸线落地口：(z, 路面半宽, 桥面从哪个 x 起)，和 _tasks/city_up/parts/{approach,bayshore}.py 一致


def ring_road(S):
    """环城大道的外半条：x / z = ±960 → ±973，外面一条 4.6 米人行道。四条边各画各的，SCN-11 重做：
       - 转角沿对角线拼，不再两条边各铺一遍；
       - 每条接出去的路按它真正穿过人行道的位置开口（两头都查；海滨大道、峠道、北线原来漏了，人行道横在路上），开口两侧倒圆；
       - 东边两个角往外接的是 10 米窄路：路沿在最后 40 米收窄过去，边线由着色器跟着半宽走。"""
    v0 = np.linspace(-960, 960, 138); up = V(0, 1, 0); W0, PV_, KT = GREY, C(.98, .96, .95), C(.90, .90, .92); H0 = EDGE_Y + .02
    rots = []; op = {k: [] for k in range(4)}; taper = {}
    for k in range(4):
        c, s_ = [(1, 0), (0, 1), (-1, 0), (0, -1)][k]; rots.append(lambda u, v, c=c, s_=s_: (u * c - v * s_, u * s_ + v * c))
        for n, r in L.ROADS.items():
            u, v = r["p"] @ np.array([c, s_], float), r["p"] @ np.array([-s_, c], float)
            for i in np.nonzero(((u[:-1] < 975) != (u[1:] < 975)) & (np.abs(v[1:]) < 980) & (np.abs(u[1:] - u[:-1]) < 30))[0]:
                t = (975 - u[i]) / (u[i + 1] - u[i]); vv = float(v[i] + t * (v[i + 1] - v[i])); a, b = vv - r["w"] / 2 - RET, vv + r["w"] / 2 + RET
                if abs(vv) > 940:      # 开在转角上：开口一直到角，另一条边收窄接过去
                    a, b = (a, 978.0) if vv > 0 else (-978.0, b); x, z = rots[k](975, vv); assert k in (1, 3) and x > 0, n; taper[1 if z > 0 else -1] = 13 - (abs(vv) + r["w"] / 2 - 960)
                op[k].append((a, b, n))
    op[0] += [(z - h - RET, z + h + RET, "cu") for z, h, _ in LANDINGS]      # CU-01 的引桥、湾岸线两个落地口也从东边接出去：原来人行道横在桥头，车要压过 16 厘米路沿（SCN-11）
    for z, h, x1 in LANDINGS:      # 路沿到桥面起点（976.5 / 977）之间那 4 米铺沥青，从大道面顺到桥面
        q = [V(973, H0, z - h - RET), V(973, H0, z + h + RET), V(x1, EDGE_Y, z + h + RET), V(x1, EDGE_Y, z - h - RET)]; S.road.raw([p[None] for p in q], [up[None]] * 4, [np.array([[0, 0, 0, .65]])] * 4, ASPHALT, [np.array([[960 - p[0], p[2] + 973]]) for p in q])
    for k in range(4):
        rot = rots[k]; O = sorted(op[k]); print("环城大道 边", k, "开口", [(n, round(a), round(b)) for a, b, n in O]); P = lambda u, v, h=0.0: np.stack([rot(np.asarray(u, float), np.asarray(v, float))[0] + 0 * np.asarray(v, float), np.full(np.shape(v), H0 + h), rot(np.asarray(u, float), np.asarray(v, float))[1] + 0 * np.asarray(v, float)], -1)
        width = lambda v: 13 - sum(d * smooth01((sg * np.asarray(v, float) - 930) / 42) for sg, d in taper.items()) if k == 0 else 13 + 0 * np.asarray(v, float)
        gap = lambda v: np.min([np.where((v > a) & (v < b), 0.0, 1.0) for a, b, _ in O] + [np.ones(len(v))], 0)
        v = np.unique(np.concatenate([v0] + [[x - .02, x + .02] for a, b, _ in O for x in (a, b) if abs(x) < 959] + ([np.arange(sg * 928, sg * 961, sg * 4.0) for sg in taper] if k == 0 else []))); v = v[np.abs(v) <= 960]
        w, g_ = width(v), gap(v); lay = np.stack([g_, 0 * v, 0 * v, w / 20], 1)
        def quad(ua, va, ub, vb, uc, vc, ud, vd, ca, cb, cc_, cd):      # 横向米 = 往外为负（路径顺 v 走，外侧在左手）
            f = lambda q: np.atleast_1d(np.asarray(q, float)); uv = lambda u, v_: np.stack([960 - f(u), f(v_) + 973], 1); n_ = np.broadcast_to(up, (len(f(va)), 3))
            S.road.raw([P(f(ua), f(va)), P(f(ub), f(vb)), P(f(uc), f(vc)), P(f(ud), f(vd))], [n_] * 4, [np.atleast_2d(q) for q in (ca, cb, cc_, cd)], ASPHALT, [uv(ua, va), uv(ub, vb), uv(uc, vc), uv(ud, vd)])
        quad(0 * v[:-1] + 960, v[:-1], 0 * v[1:] + 960, v[1:], 960 + w[1:], v[1:], 960 + w[:-1], v[:-1], lay[:-1], lay[1:], lay[1:], lay[:-1])
        # 外半条比城里那半高 2 厘米，黄线断开的地方（转角、路口）从城里斜看过去，台阶下面露一条草绿细线：往里往下接一条 12 厘米的裙边
        e0, e1 = np.array([960.0]), np.array([959.88]); uv_ = lambda u, x: np.stack([960 - u + 0 * x, x + 973], 1); n_ = np.broadcast_to(up, (len(v) - 1, 3))
        S.road.raw([P(e1, v[:-1], EDGE_Y - H0 - .02), P(e1, v[1:], EDGE_Y - H0 - .02), P(e0, v[1:]), P(e0, v[:-1])], [n_] * 4, [lay[:-1], lay[1:], lay[1:], lay[:-1]], ASPHALT, [uv_(e1, v[:-1]), uv_(e1, v[1:]), uv_(e0, v[1:]), uv_(e0, v[:-1])])
        for sg in (-1, 1):      # 转角：从 (960, ±960) 到 (973, ±973) 的对角线分给两条边
            we = float(width(np.array([sg * 973.0]))[0]); q = np.array([[gap(np.array([sg * 966.0]))[0], 0, 0, we / 20]]); wa = float(width(np.array([sg * 960.0]))[0]); x, z = rot(960, sg * 960); wv = 13 - (taper.get(1 if z > 0 else -1, 0) if x > 0 and k in (1, 3) else 0)
            quad(960, sg * 960, 960 + wa, sg * 960, 960 + we, sg * (960 + wv), 960 + we, sg * (960 + wv), q, q, q, q)
        # 中线盖住城里城外两半的接缝（双黄线），两边各一条白虚线分车道；路口断开
        gy = grid.ground(); ter = grid.terr(); vv2 = np.arange(-940, 941, 2.0); ok2 = np.ones(len(vv2), bool)
        for a, b, _ in O: ok2 &= (vv2 < a + RET - 2) | (vv2 > b - RET + 2)
        for uu in (941, 937, 933): q2 = np.array([rot(uu, x) for x in vv2]); ok2 &= gy[(q2[:, 1] + 1024).astype(int), (q2[:, 0] + 1024).astype(int), 1] < 128
        ok2 = ~(np.convolve(~ok2, np.ones(5), "same") > 0)
        # 斑马线的外半幅：城里那半（city_bake syn_cross）画到中线就停了，这里照同一套间距接到对面人行道；黄线、分道线在斑马线处断开
        cross = [(j * 120 + sg * (HW(j) + 4.0)) for j in range(-8, 9) for sg in (-1, 1) if abs(j * 120 + sg * (HW(j) + 4.0)) < 950]
        cross = [q for q in cross if not any(a + RET < q < b - RET for a, b, _ in O)]      # 正对着接出去的路：对面没有人行道
        for q in cross: ok2 &= np.abs(vv2 - q) > 4.4
        Y = C(1.0, .80, .27); AS = C(.47, .50, .57)
        def ground_(x, z): i, j = int(x + 1023.5), int(z + 1023.5); a, b = x + 1023.5 - i, z + 1023.5 - j; return float((ter[j, i] * (1 - a) + ter[j, i + 1] * a) * (1 - b) + (ter[j + 1, i] * (1 - a) + ter[j + 1, i + 1] * a) * b)
        def line(u0, u1, a, b, col, h, lv): S.st.over = lv; S.st.flat(P(u0, a, h), P(u0, b, h), P(u1, b, h), P(u1, a, h), up, FLAT, col); S.st.over = 0
        side = rot(1, 0); pos = [abs(q) for q in (-972.4 + .9 * np.arange(28) if side[0] + side[1] < 0 else 947.6 + .9 * np.arange(28)) if abs(q) > 959.9]
        for q in cross:
            for uu in pos:
                if uu < 960 + float(width(np.array([q]))[0]) - .3: line(max(uu - .225, 960), uu + .225, q - 3, q + 3, WHITE, .014, 1)
        print("环城大道 边", k, "斑马线外半幅", len(cross), "道")
        for a, b in runs(ok2):
            if b - a < 4: continue
            for x in range(a, b, 24):
                e_ = min(x + 24, b); line(959.55, 960.45, vv2[x], vv2[e_], AS, .012, 1); line(959.66, 959.84, vv2[x], vv2[e_], Y, .024, 2); line(960.16, 960.34, vv2[x], vv2[e_], Y, .024, 2)
            for x in range(a + 1, b - 2, 5):
                for uu in (953.4, 966.6):
                    if uu > 960 and float(width(np.array([vv2[x]]))[0]) < 12.5: continue
                    if uu > 960: line(uu - .08, uu + .08, vv2[x], vv2[x + 2], WHITE, .014, 1); continue
                    q = [np.array(P(u, w_, .014), float).reshape(3) for u, w_ in ((uu - .08, vv2[x]), (uu - .08, vv2[x + 2]), (uu + .08, vv2[x + 2]), (uu + .08, vv2[x]))]      # 城里那半贴着城里的地形：转角一带地面低十来厘米，照大道的高度画会悬空（SCN-12）
                    for e in q: e[1] = min(e[1], ground_(e[0], e[2]) + .034)
                    S.st.over = 1; S.st.flat(*q, up, FLAT, WHITE); S.st.over = 0
        # 人行道：开口之间一段一段；转角外面那一块由南北两条边顺出去补上
        edge = [-977.6 if k in (1, 3) else -973.0] + [x for a, b, _ in O for x in (a, b)] + [977.6 if k in (1, 3) else 973.0]
        if k == 0: edge[0], edge[-1] = (-977.6 if -1 in taper else -973.0), (977.6 if 1 in taper else 973.0)
        for a, b in zip(edge[::2], edge[1::2]):
            if b - a < 1: continue
            u_, v_ = L.XX * rots[k](1, 0)[0] + L.ZZ * rots[k](1, 0)[1], L.XX * rots[k](0, 1)[0] + L.ZZ * rots[k](0, 1)[1]      # 走路用的高程也抬到人行道面（原来脚陷进砖里 18 厘米）
            m = (u_ > 973.4) & (u_ < 977.7) & (v_ > a + 1) & (v_ < b - 1) & (np.abs(S.T["H"] - EDGE_Y) < .05); S.T["H"][m] = H0 + .16
            t = np.unique(np.concatenate([np.linspace(a, b, max(2, int((b - a) / 14) + 2))] + ([np.arange(sg * 928, sg * 978, sg * 4.0) for sg in taper] if k == 0 else []))); t = t[(t >= a) & (t <= b)]
            S.st.sweep(P(960 + width(t), t), [(-4.6, -.5), (-4.6, .16), (-.35, .16), (-.05, .16), (0, 0)], [FLAT, PAVER, FLAT, CURB], [W0, PV_, KT, W0])
            for x, sg in ((a, -1), (b, 1)):      # 开口边上的倒圆 / 尽头的侧面
                if abs(x) > 970:
                    if k == 0 and abs(x) > 977: u_ = 960 + float(width(np.array([x]))[0]); q = lambda u, h: P(u, np.array([x]), h)[0]; S.st.slab(q(u_, -.5), q(u_ + 4.6, -.5), q(u_ + 4.6, .16), q(u_, .16), FLAT, W0, n=P(0, np.array([sg]))[0] * V(1, 0, 1))
                    continue
                th = np.linspace(0, np.pi / 2, 7); ring = lambda rr, h: P(973 + RET - rr * np.cos(th), x + sg * rr * np.sin(th), h); A, B, D = ring(RET, .0), ring(RET - .05, .16), ring(RET - .35, .16); ce = P(973 + RET, np.array([x]), .16)[0]; nn = A - ce; nn[:, 1] = 0; nn /= np.linalg.norm(nn, axis=1)[:, None]; m = len(th) - 1; one = lambda q: [np.broadcast_to(q, (m, 4))] * 4; u3 = np.broadcast_to(up, (m, 3))
                S.st.raw([A[:-1], A[1:], B[1:], B[:-1]], [nn[:-1], nn[1:], nn[1:], nn[:-1]], one(W0), CURB); S.st.raw([B[:-1], B[1:], D[1:], D[:-1]], [u3] * 4, one(KT), FLAT)
                S.st.flat(D[:-1], D[1:], np.broadcast_to(ce, (m, 3)), np.broadcast_to(ce, (m, 3)), up, PAVER, PV_)


smooth01 = lambda t: (lambda q: q * q * (3 - 2 * q))(np.clip(t, 0, 1))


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
    ring_road(S)
    for n, r in R.items():
        # 从环城大道外沿（973）才开始画：里面那一段原来压在环城大道上，两张路面、两套边线叠着（SCN-11）。r["a"] / r["b"] 不动，车流和点位照旧
        q_ = np.nonzero(np.abs(r["p"]).max(1) >= 972.85)[0]; ends = [r["a"], r["b"]]
        for e_, i_ in ((0, q_[0]), (1, q_[-1])):
            k_ = i_ - 1 if e_ == 0 else i_ + 1
            if not 0 <= k_ < len(r["s"]): continue
            m0, m1 = np.abs(r["p"][k_]).max(), np.abs(r["p"][i_]).max(); se = r["s"][k_] + (r["s"][i_] - r["s"][k_]) * (972.85 - m0) / (m1 - m0); ends[e_] = max(ends[0], se) if e_ == 0 else min(ends[1], se)
        s = r["s"][(r["s"] > ends[0] + .05) & (r["s"] < ends[1] - .05)]; s = finer(r, np.concatenate([[ends[0]], s, [ends[1]]])); p3 = at_s(r, s)[0]; hw = r["w"] / 2; kp = adaptive(p3, s); flag = np.ones((len(s), 2))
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
            incity = np.maximum(np.abs(q[:, 0]), np.abs(q[:, 1])) < 977.5
            ok = fl & open_ & ~incity
            # 路肩：混凝土边沟一条
            for a, b in [q for ab in runs(ok) for q in shoulder_cut(n, r, side, hw, s[ab[0]], s[ab[1]])]:
                m = (s > a + .05) & (s < b - .05); ss = np.concatenate([[a], s[m], [b]]); pp = at_s(r, ss)[0]; k = adaptive(pp, ss); pr = [(hw, .03), (hw + .08, .12), (hw + 1.25, .12), (hw + 1.5, -.5)]; pr = pr if side > 0 else [(-x, y) for x, y in pr[::-1]]
                S.st.sweep(pp[k], pr, [CURB, PAVER if n == "coast" and a < 2000 else CONCRETE, FLAT] if side > 0 else [FLAT, PAVER if n == "coast" and a < 2000 else CONCRETE, CURB], [C(.86, .87, .9), C(.94, .94, .95), C(.8, .81, .84)], s0=a)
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
        signs_ = [sc - sg * (dd + 7) for m, sc, dd in S.cross_at for sg in (-1, 1) if m == n]      # 道口警告牌的里程
        if n in ("touge", "north"):      # 山路只在隧道口和急弯外侧点几盏，别的地方靠弯道牌和护栏认路
            for q in [t for a, b, *_ in r["tunnels"] for t in (a - 7, b + 7)]:
                if not r["a"] + 10 < q < r["b"] - 10 or any(a - 3 < q < b + 3 for a, b, *_ in r["bridges"]) or any(abs(q - j[0]) < 9 for j in J[n]): continue
                c, t, rr = frame(r, q); p = c - rr * (hw + 1.0); S.put("lamp", *p, yaw=np.arctan2(rr[0], rr[2]))
        if n not in ("touge", "north"):
            for q in np.arange(r["a"] + 14, r["b"] - 10, 34):
                if any(abs(q - w) < 2.5 for w in signs_): q += 4.0
                if any(a - 3 < q < b + 3 for a, b, *_ in r["tunnels"]) or any(abs(q - j[0]) < 9 for j in J[n]): continue
                c, t, rr = frame(r, q); sd = 1 if n == "coast" else -1; p = c + rr * sd * (hw + .75)
                if max(abs(p[0]), abs(p[2])) > 980: S.put("lamp", *p, yaw=np.arctan2(-rr[0] * sd, -rr[2] * sd))


def shoulder_cut(n, r, side, hw, a, b):
    """路肩在平交道口断开：断口藏在轨道边平整带底下（平整带高 4 厘米），路缘不再从道床和铺板上横过去"""
    t = L.RAILS["rail"]; out = [(a, b)]
    for m, sc, sr in xings():
        if m != n or not a < sc < b: continue
        skew = n == "coast"; p = at_s(t, sr)[0][0]; lims = [verge_out(p, 1), verge_out(p, -1)]; q = np.arange(sc - 30, sc + 30, .05); c, rt = at_s(r, q); d = lateral_fast(t, c[:, [0, 2]] + rt * side * (hw + .75)); w = lateral(t, (c[:, [0, 2]] + rt * side * (hw + .75))[::20])[0]; w = np.interp(q, q[::20], w)
        lim = np.where(w > 0, lims[0], lims[1]) - (1.0 if skew else .25); k = q[d < lim]; out = [(a, float(k[0])), (float(k[-1]), b)]
    return [(u, v) for u, v in out if v - u > .5]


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
    S.benches.append((F0[:, [0, 2]], o[:, [0, 2]], F0[:, 1]))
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
        arcp = [(x, y) for x, y in arch]; sc = float(r["s"][int(np.argmin(np.abs(r["s"] - t)))]); di = -max((s[0] - sc) if sg < 0 else (sc - s[-1]), 0.0) - .03      # 洞门内侧厚度正好接到衬砌起点（原来往里多伸 0.6 米，和衬砌重合着闪，SCN-11）
        def pf(q4): q4 = [np.array(v, float) for v in q4]; k_ = 1 / span(ly); S.st.quads(*[P(v[0], v[1], D) for v in q4], f, ly, *[(v[0] * k_, -v[1] * k_) for v in q4], dim(st, .86), st)
        pf([(-W, -1), (-w, -1), (-w, H), (-W, H)]); pf([(w, -1), (W, -1), (W, H), (w, H)])
        for (x0, y0), (x1, y1) in zip(arcp[1:-2], arcp[2:-1]): pf([(x1, y1), (x0, y0), (x0, H), (x1, H)])
        for (x0, y0), (x1, y1) in zip(arcp[:-1], arcp[1:]):      # 门洞内侧厚度 + 一圈浅色拱圈
            m = V(0, 0, 0) + rt * -(x0 + x1) + V(0, 1, 0) * (2 * h * .4 - y0 - y1); m /= np.linalg.norm(m); S.st.slab(P(x0, y0, di), P(x1, y1, di), P(x1, y1, D), P(x0, y0, D), CONCRETE, C(.8, .82, .88), n=m)
            e = 1.13; S.st.quads(P(x0, y0, D + .12), P(x1, y1, D + .12), P(x1 * e, y1 * e * (1 if y1 > 1 else 1), D + .12), P(x0 * e, y0 * e, D + .12), f, FLAT, (0, 0), (0, 0), (0, 0), (0, 0), C(.97, .96, .93))
        for x0, x1 in ((-W, W),): S.st.slab(P(x0 - .3, H, D + .25), P(x1 + .3, H, D + .25), P(x1 + .3, H + .5, D + .25), P(x0 - .3, H + .5, D + .25), FLAT, C(.95, .95, .94), n=f); S.st.slab(P(x0 - .3, H + .5, D + .25), P(x1 + .3, H + .5, D + .25), P(x1 + .3, H + .5, -5), P(x0 - .3, H + .5, -5), GRASS, C(.9, 1, .9), n=V(0, 1, 0))
        for x in (-W, W): S.st.slab(P(x, -1, D), P(x, -1, -5), P(x, H, -5), P(x, H, D), ly, st, n=rt * np.sign(x))
        q = P(0, H + .5, (D + .25 - 5) / 2); S.solid(q[0], q[2], (rt[0], rt[2]), W + .3, (D + 5.25) / 2, q[1], q[1], q[1] - 1.2)      # 洞门顶上的草台踩得住（原来画着草、脚下是空的，SCN-11）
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
        S.st.sweep(q, [(-2.25, -.2), (2.25, -.2)] if not sea else [(-1.75, -.2), (1.75, -.2)], TRACK, WHITE, s0=s[0], uvraw=True)
        rails_only(S, q, s[0])
        if sea:
            cc = C(.90, .93, .95); lo = C(.60, .72, .80); S.st.sweep(q, [(-2.7, -1.15), (-2.7, .02), (-2.25, .02), (-2.25, -.22), (-1.75, -.22)], FLAT, [lo, cc, cc, cc]); S.st.sweep(q, [(1.75, -.22), (2.25, -.22), (2.25, .02), (2.7, .02), (2.7, -1.15)], FLAT, [cc, cc, cc, lo]); S.st.sweep(q, [(2.7, -1.15), (-2.7, -1.15)], FLAT, dim(lo, .8))
            for t in np.arange(6, b - 4, 14):
                c, f, rt = frame(r, t); yaw = np.arctan2(-f[2], f[0])
                for sd in (-1.6, 1.6): p = c + rt * sd; S.st.prism((p[0], -2.5, p[2]), 8, .62, .55, c[1] + 1.4, FLAT, C(.42, .62, .70), C(.86, .90, .93), False)
                S.st.box((c[0], c[1] - 1.75, c[2]), (1.2, .62, 4.9), yaw, FLAT, C(.80, .86, .90), bottom=True)
            for j in range(len(k) - 1):
                A, B = q[j], q[j + 1]; d = B - A; l = np.hypot(d[0], d[2]); S.solid((A[0] + B[0]) / 2, (A[2] + B[2]) / 2, (d[0] / l, d[2] / l), l / 2 + .4, 2.7, A[1] - .1, B[1] - .1, A[1] - 1.15)
    rail_verge(S)
    c = S.E["c"]; p3 = np.stack([c["p"][:, 0], c["y"] + 0 * c["s"], c["p"][:, 1]], 1); rails_only(S, p3[::4], 0)
    # 接触网：海上门形架，岸上单边柱；电线每档一段、带垂度
    poles = []; branch = [(e["p"], e["y"] + 0 * e["s"]) for e in S.E.values() if "ground" not in e]
    def mast_ok(q, top):
        """这根立柱：不立在公路上，也不进支线列车的外廓（中线两侧 2.6 米、轨面以上 4.6 米）"""
        if sample(np.minimum(S.T["rdist"], 900), [(q[0], q[2])])[0] < 1.0: return False
        for p, yy in branch:
            d = np.hypot(p[:, 0] - q[0], p[:, 1] - q[2]); k = d < 2.6
            if k.any() and top > yy[k].min() - .4 and top - 7.2 < yy[k].max() + 4.6: return False
        return True
    for t in np.arange(10, tot, 40):
        c, f, rt = frame(r, t); sea = t < sea_end; sd = -1 if 1950 < t < 4300 else 1; base = c + rt * 2.45 * sd; y = c[1] - (.2 if sea else .6); st = C(.36, .50, .62)
        if any(abs(c[0] - x) < 7 for x in range(-720, 721, 240)) and abs(c[2] - 1088) < 4: c, f, rt = frame(r, t + 12); base = c + rt * 2.45 * sd
        if 1060 < c[0] < 1380 and abs(c[2] + 240.5) < 18:      # CU-01 悬索桥（轴线 z = -240.5）底下不立门架：往离桥远的一头挪，这一档电线压低从桥底下穿（见下面电线那段）
            tt = max((t - 22, t + 22), key=lambda u: abs(frame(r, u)[0][2] + 240.5)); c, f, rt = frame(r, tt); base = c + rt * 2.45 * sd; y = c[1] - (.2 if sea else .6)
        feet = lambda c, rt: [c + rt * 2.45 * k for k in ((sd, -sd) if sea else (sd,))]
        if not all(mast_ok(q, y + 7.0) for q in feet(c, rt)):      # 挪到前后 16 米里最近的合适位置；都不行就不立（电线直接跨过去，SCN-11）
            u = next((u for u in sorted(np.arange(-16, 16.1, 2), key=abs) if 0 < t + u < tot and all(mast_ok(q, frame(r, t + u)[0][1] - (.2 if sea else .6) + 7.0) for q in feet(frame(r, t + u)[0], frame(r, t + u)[2]))), None)
            if u is None: continue
            c, f, rt = frame(r, t + u); base = c + rt * 2.45 * sd; y = c[1] - (.2 if sea else .6)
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


def lateral(r, q):
    """点 q（n×2）到折线 r 的 (带符号横向距离，右为正；里程)"""
    q = np.atleast_2d(np.asarray(q, float)); p = r["p"]; D = np.full(len(q), 1e9); W = np.zeros(len(q)); M = np.zeros(len(q)); A = p[:-1]; v = p[1:] - A; l2 = (v * v).sum(1)
    for i, x in enumerate(q):
        near = np.nonzero(np.abs(A - x).max(1) < 60)[0]
        if not len(near): continue
        t = np.clip(((x - A[near]) * v[near]).sum(1) / l2[near], 0, 1); e = x - A[near] - v[near] * t[:, None]; d = np.hypot(e[:, 0], e[:, 1]); k = int(np.argmin(d)); j = near[k]
        D[i] = d[k]; W[i] = np.sign(v[j, 0] * e[k, 1] - v[j, 1] * e[k, 0]) or 1.0; M[i] = r["s"][j] + t[k] * np.sqrt(l2[j])
    return D * W, M


def finer(r, s, turn=2.0):
    """急弯（2 米里转过 turn 度以上）中间再插一个断面位置"""
    d = np.diff(at_s(r, s)[0], axis=0); h = np.unwrap(np.arctan2(d[:, 2], d[:, 0])); k = np.degrees(np.abs(np.diff(h))) > turn; m = np.r_[k, False] | np.r_[False, k]; m &= np.diff(s) > 1.2
    return np.sort(np.concatenate([s, (s[:-1] + s[1:])[m] / 2]))


def at_s(r, s):
    """里程 s（数组）处的 (点 x y z, 右向单位向量 x z)。平面位置按切线做三次插值：过每个 2 米采样点，两点之间是弧不是弦（急弯最多差 2 厘米）"""
    s = np.atleast_1d(np.asarray(s, float)); g = np.gradient(r["p"], r["s"], axis=0); i = np.clip(np.searchsorted(r["s"], s, "right") - 1, 0, len(r["s"]) - 2); h = (r["s"][i + 1] - r["s"][i])[:, None]; u = np.clip((s - r["s"][i])[:, None] / h, 0, 1); w = u * u * (3 - 2 * u)
    q = r["p"][i] * (1 - w) + r["p"][i + 1] * w + h * (g[i] * u * (1 - u) ** 2 - g[i + 1] * u * u * (1 - u)); p = np.stack([q[:, 0], np.interp(s, r["s"], r["y"]), q[:, 1]], 1)
    t = np.stack([np.interp(s, r["s"], g[:, 0]), np.interp(s, r["s"], g[:, 1])], 1); t /= np.linalg.norm(t, axis=1)[:, None]; return p, np.stack([-t[:, 1], t[:, 0]], 1)


def xings():
    """平交道口 [(公路名, 公路里程, 铁轨里程)]：七条南北支路 + 海滨大道东南角"""
    r = L.RAILS["rail"]; out = []
    for x in range(-720, 721, 240): v = L.ROADS["s%d" % x]; out.append(("s%d" % x, frac_near(v["p"], v["s"], (x, 1088)), frac_near(r["p"], r["s"], (x, 1088))))
    c = L.ROADS["coast"]; i, j = c["cross"][0]; out.append(("coast", float(c["s"][i]), float(r["s"][j]))); return out


def span_on(a, sa, o, b, half, reach=34.0):
    """折线 a 上、横向偏 o 的那条平行线，落在折线 b 两侧 half 米以内的里程区间（sa 附近，5 厘米精度）"""
    s = np.arange(sa - reach, sa + reach, .05); p, rt = at_s(a, s); m = np.abs(lateral_fast(b, p[:, [0, 2]] + rt * o)) < half; i = int(np.argmin(np.abs(s - sa)))
    k = np.nonzero(m)[0]; i = k[np.argmin(np.abs(k - i))]; u = v = i
    while u > 0 and m[u - 1]: u -= 1
    while v < len(s) - 1 and m[v + 1]: v += 1
    return float(s[u]), float(s[v])


def lateral_fast(r, q):
    """同 lateral 的距离，一次算一批（只看离得近的那一小段折线）"""
    c = q.mean(0); j = np.nonzero(np.abs(r["p"] - c).max(1) < 90)[0]; p = r["p"][max(j[0] - 1, 0):j[-1] + 2]; A = p[:-1]; v = p[1:] - A; w = q[:, None] - A[None]
    t = np.clip((w * v).sum(2) / (v * v).sum(1), 0, 1); e = w - v * t[..., None]; return np.hypot(e[..., 0], e[..., 1]).min(1)


VERGE, VERGE_TOWN = 4.4, 2.95      # 轨道边平整带的外沿（离轨道中线）；镇子一侧紧挨着轨边小路的护栏，窄一条


def verge_out(p, side):
    """这个里程、这一侧的平整带外沿：镇子北侧（右侧）窄"""
    return VERGE_TOWN if side > 0 and -716 < p[0] < 716 and abs(p[2] - 1088) < 2 else VERGE


def rail_verge(S):
    """SCN-11 轨道边：道床两侧各一道混凝土挡砟沿 + 一条碎石平整带，外沿直上直下。
    地表是 2 米一格的网格，原来直接和道床相交，三分之二的道床埋在草皮里、边缘全是锯齿；现在道床落在槽里，草只碰到平整带的外沿。
    平交道口处断开，断口沿公路边线走（斜穿的那处断口也是斜的）。"""
    r = L.RAILS["rail"]; a0, b0 = r["bridges"][0][1] + 1.0, r["s"][-1]; X = sorted(xings(), key=lambda q: q[2]); cc = C(.84, .85, .87); gr = C(.90, .88, .85); lo = C(.70, .72, .76)
    for side in (-1, 1):
        # 镇子那一侧宽窄不同，按宽窄切成几大段，再按道口切
        cuts = [a0, b0]
        if side > 0: k = np.nonzero([verge_out(p, 1) == VERGE_TOWN for p in np.stack([r["p"][:, 0], r["y"], r["p"][:, 1]], 1)])[0]; cuts = [a0, r["s"][k[0]], r["s"][k[-1]], b0]
        for u, v in zip(cuts[:-1], cuts[1:]):
            out = verge_out(at_s(r, (u + v) / 2)[0][0], side); prof = [(2.2, -.35), (2.2, .08), (2.48, .08), (out, .08), (out, -.75)]; off = [side * x for x, _ in prof]
            gaps = [[span_on(r, sr, o, L.ROADS[n], L.ROADS[n]["w"] / 2 + .02) for o in off] for n, _, sr in X if u < sr < v]; st = [np.full(5, u)] + [np.array([g[1] for g in q]) for q in gaps]; en = [np.array([g[0] for g in q]) for q in gaps] + [np.full(5, v)]
            for s0, s1 in zip(st, en):
                if s1.min() - s0.max() < 1.0: continue
                m = (r["s"] > s0.max() + .3) & (r["s"] < s1.min() - .3); ss = r["s"][m]; p3 = at_s(r, ss)[0]
                ss = ss[adaptive(p3, ss, .03, 12)] if len(ss) > 2 else ss; rows = np.vstack([s0, np.repeat(ss[:, None], 5, 1), s1])
                P = np.stack([(lambda p, rt: p + np.stack([rt[:, 0] * off[k], 0 * rt[:, 0] + prof[k][1], rt[:, 1] * off[k]], 1))(*at_s(r, rows[:, k])) for k in range(5)], 1); rt = at_s(r, rows[:, 2])[1]; n_ = len(rows)
                up = np.broadcast_to(V(0, 1, 0), (n_, 3)); sd = np.stack([rt[:, 0], 0 * rt[:, 0], rt[:, 1]], 1) * side
                for k, (nn, lay, co) in enumerate(((-sd, FLAT, lo), (up, CONCRETE, cc), (up, GRAVEL, gr), (sd, FLAT, lo))):
                    A, B = P[:, k], P[:, k + 1]; f = np.broadcast_to(co, (n_, 4)); uv = (lambda q: q[:, [0, 2]] / span(lay)) if lay != FLAT else (lambda q: np.stack([rows[:, 2], q[:, 1]], 1))
                    S.st.raw([A[:-1], A[1:], B[1:], B[:-1]], [nn[:-1], nn[1:], nn[1:], nn[:-1]], [f[:-1], f[1:], f[1:], f[:-1]], lay, [uv(A)[:-1], uv(A)[1:], uv(B)[1:], uv(B)[:-1]])


POST = 1.6      # 拦杆、警报机、黄黑护栏离路沿：放在 1.17 米宽的路肩人行带外侧，不占走路的地方（SCN-11）


def crossings(S):
    """道口：轨面铺板、停止线、黄黑护栏、警报机；拦杆另存（游戏里列车来了才落）。
    SCN-11：铺板沿铁轨铺、两头按公路边线裁（斜穿的那处两头是斜的），板面和轨顶齐平、压在放平的路面上 6 厘米；
    拦杆和警报机按公路自己的弯摆，离铁轨的距离按「整根杆子都在列车外廓 2.75 米以外」算，不再照直角道口的 4.6 米。"""
    r = L.RAILS["rail"]; out = []; RAMP = .32; red = C(.86, .50, .42); mid = C(.74, .72, .72); wh = C(.95, .95, .94)
    for n, sc, sr in xings():
        v = L.ROADS[n]; hw = v["w"] / 2; y = float(at_s(r, sr)[0][0, 1])
        def pt(o, s, h): p, rt = at_s(r, s); p = p[0] + V(rt[0, 0] * o, h, rt[0, 1] * o); return p
        for a, b, co in ((-2.12, -.84, red), (-.60, .60, mid), (.84, 2.12, red)):
            (a0, a1), (b0, b1) = (span_on(r, sr, o, v, hw + .3) for o in (a, b)); k = max(1, int(np.ceil((max(a1, b1) - min(a0, b0)) / 4))); T = np.linspace(0, 1, k + 1)
            A = [pt(a, a0 + (a1 - a0) * t, -.004) for t in T]; B = [pt(b, b0 + (b1 - b0) * t, -.004) for t in T]
            for i in range(k): S.st.flat(A[i], A[i + 1], B[i + 1], B[i], V(0, 1, 0), BRICK if co is red else CONCRETE, co)
            # 朝来车方向的板边削一条斜坡，两头和轨缝一侧封竖面
            for E, o, ot in ((A, a, -1), (B, b, 1)):
                outer = abs(o) > 2
                for i in range(k):
                    e0, e1 = E[i], E[i + 1]; rt = at_s(r, (a0 + a1) / 2)[1][0] * ot; w = V(rt[0], 0, rt[1]) * (RAMP if outer else 0) - V(0, .11, 0); S.st.slab(e0 + w, e1 + w, e1, e0, FLAT, dim(co, .80), dim(co, .92), n=V(rt[0], 1.5 if outer else 0, rt[1]))
            for p, q in ((A[0], B[0]), (A[-1], B[-1])): d = V(0, .11, 0); c_ = (A[0] + B[0] + A[-1] + B[-1]) / 4; S.st.slab(p - d, q - d, q, p, FLAT, dim(co, .8), n=(p + q) / 2 - c_)
        for sg in (-1, 1):           # 来车方向：里程往 sg 走，左侧通行 → 警报机在左边
            near = lambda d: np.abs(lateral(r, [at_s(v, sc - sg * d)[0][0, [0, 2]] + at_s(v, sc - sg * d)[1][0] * o for o in np.linspace(-hw - POST, hw + POST, 9)])[0]).min()
            dist = 4.6
            while near(dist) < 2.75: dist += .1
            def fr(d): p, rt = at_s(v, sc - sg * d); left = -V(rt[0, 0], 0, rt[0, 1]) * sg; return p[0], left, V(-rt[0, 1], 0, rt[0, 0]) * -sg      # 路中点、来车的左手、来车的前方
            c, left, fwd = fr(dist); yaw = np.arctan2(-fwd[0], -fwd[2]); post = c + left * (hw + POST); oth = c - left * (hw + POST); g = c[1] + .05
            S.put("signal", post[0], g, post[2], yaw); S.sbox((post[0], g, post[2]), (.5, 3.5, .5)); out.append((post[0], g, post[2], -left[0], -left[2], 2 * hw * .55 + .7, sr))
            out.append((oth[0], g, oth[2], left[0], left[2], 2 * hw * .55 + .7, sr)); S.put("barrier_box", oth[0], g, oth[2], yaw + np.pi)
            for side in (1, -1):
                K = [post if side > 0 else oth]
                for d in (2.2, 4.4): p, lf, fw = fr(dist + d); e = p + lf * side * (hw + POST); e[1] = S.h(e[0], e[2]); S.put("hazpost", *e, np.arctan2(-fw[0], -fw[2])); K.append(e)
                S.det.beam(V(K[0][0], g + .85, K[0][2]), K[2] + V(0, .85, 0), .10, .10, HAZARD, WHITE)
            # 停止线：来车那半幅，拦杆外 1.2 米；离地 4 厘米（网页深度 24 位，再低远看会闪）
            q = [fr(dist + d) for d in (1.2, 1.65)]; S.st.over = 1; S.st.flat(q[0][0] + q[0][1] * .32 + V(0, .07, 0), q[0][0] + q[0][1] * (hw - .55) + V(0, .07, 0), q[1][0] + q[1][1] * (hw - .55) + V(0, .07, 0), q[1][0] + q[1][1] * .32 + V(0, .07, 0), V(0, 1, 0), FLAT, wh); S.st.over = 0
            p, lf, fw = fr(dist + 7); e = p + lf * (hw + POST); S.put("warnsign", e[0], S.h(e[0], e[2]), e[2], np.arctan2(-fw[0], -fw[2]))
        print("道口 %-6s 拦杆离路中交点 %.1f 米" % (n, dist))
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
    S.sbox(P(0, (b0 + b1) / 2, top + h + .05), (cl, .35, b1 - b0), yaw)      # 雨棚顶也能落脚（SCN-11）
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
