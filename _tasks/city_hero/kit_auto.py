"""HR 第二期 · 自动精品楼的补充构件（只给 auto.py 用；kit.py 归地标那边改，这里不动它）。
   - AutoPool：自动楼的招牌池，包一层 kit.SignPool：先发没用过的格（第 1 页、第 2 页 sign_atlas2.json），都发完再挑「离所有用过这格的楼 ≥ 150 米」的格重用。
   - lean_l()：远景 / 手机档（l）的省面立面：每条边首层一块店面玻璃 + 门头、上面同一种皮肤的连续楼层并成一块（格子层 v 线性往上减，
     floor(v) 仍然一层一个号）、女儿墙内外两面、屋面。招牌照旧全画（网页档近处也只有 l，招牌是密度的来源）。
   - 街宽（临街判断）：边中点沿外法线往外量，碰到别的楼为止。"""
import os, json, math
import numpy as np
from kit import *

REUSE_M = 120.0            # 格子重复使用：离所有用过它的楼至少这么远（第三轮 150 → 120，三页都发完以后才重用）


class AutoPool:
    """自动楼招牌池：包一层 kit.SignPool（同一个格号空间，第 1 页 + 第 2 页都在里面，第一期点过名的格已经预留）。
       先拿没人用过的格（kit 先发第 1 页再发第 2 页）；都发完了，再挑「离所有用过这格的楼 ≥ 150 米」的格重用（离得越远越好），
       楼名招牌（第一期楼名、案内）不重用。接口同 kit.SignPool（take / pos / report / table / log / miss）"""
    def __init__(s, main, ban_names=()):
        s.main = main; s.pos = main.pos; s.log = []; s.miss = []; s.reused = {}
        s.ban = set()
        for k, nm in main.names.items():
            for i, n in enumerate(nm):
                if n and any(b.lower() in n.lower() for b in ban_names if b): s.ban.add((k, i))

    def take(s, kind, who=0, want=None, reuse=False):
        s.log.append((kind, want)); m = s.main
        c = m.take(kind, who, None if (want is not None and m.generic(want) and m.find(kind, want) is None) else want, False)
        if c is not None: return c
        if m.miss and m.miss[-1][0] == who: m.miss.pop()
        p = s.pos.get(who)
        if p is None or kind not in m.cells: s.miss.append((who, kind, want)); return None
        best = None
        for i in m.order[kind]:
            if (kind, i) in s.ban: continue
            users = [m.used[kind].get(i)] + m.extra[kind].get(i, [])
            users = [u for u in users if u is not None]
            if who in users: continue
            d = min([float(np.hypot(*(np.asarray(s.pos[u]) - p))) if u in s.pos else 0.0 for u in users] or [1e9])
            if d >= REUSE_M and m.pref_ok(m.names.get(kind, [""] * (i + 1))[i] if i < len(m.names.get(kind, [])) else "", want): d += 1000.0   # 用途对口优先
            if d >= REUSE_M and (best is None or d > best[0]): best = (d, i)
        if best is None: s.miss.append((who, kind, want)); return None
        m.extra[kind].setdefault(best[1], []).append(who); s.reused[kind] = s.reused.get(kind, 0) + 1
        return m.cells[kind][best[1]]

    def report(s): return {k: "%s 重用 %d" % (v, s.reused.get(k, 0)) for k, v in s.main.report().items()}
    def table(s): return s.main.table()


def page2_fix(M):
    """（兼容）kit.sign_face 已经按格子的第 5 个数换第 2 页层号，这里什么都不做"""
    return 0


# ---------------------------------------------------------------- 临街
def street_width(city, B, g, far=60.0):
    """这条边外面的空地有多宽（米）：边上 3 点沿外法线往外走，碰到别的楼为止，取中位数"""
    out = []
    for w in (.25, .5, .75):
        p = g.a + (g.b - g.a) * w; d = far
        for o in np.arange(1.0, far, 1.0):
            q = p + g.n2 * o; bb = int(city.bid_at(q[0], q[1]))
            if bb != 0 and bb != B.b: d = o; break
        out.append(d)
    return float(np.median(out))


# ---------------------------------------------------------------- 远景 / 手机档的省面立面
SKIN_L = {"cw": CW, "rib": RIB, "punch": PUNCH, "res": RES, "shopup": SHOP}


def _cell_quad(B, M, g, y0, y1, layer, kbot, nfl, col):
    """一整片格子层（几层楼并一块）：u = 第几跨，v 从顶 = kbot 线性到底 = kbot + nfl（图片方向：层顶 fract = 0）"""
    bw = g.run.bw; u0, u1 = g.rs / bw, (g.rs + g.L) / bw; vt, vb = float(kbot), float(kbot + nfl)
    M.face([g.pt(0, y0, 0), g.pt(g.L, y0, 0), g.pt(g.L, y1, 0), g.pt(0, y1, 0)], [[u0, vb], [u1, vb], [u1, vt], [u0, vt]], layer, col, 1.0, n=g.N)


def lean_l(B, M):
    S = B.S; top = B.top; ph = B.ph; wl, wc = B.wall
    for g in B.segs:
        hid = (not g.open) and g.nb_top >= top + ph - .2
        if not g.open:
            if hid: continue
            lay, col = S.get("party", (CONC, (.80, .80, .79)))
            yb = max(B.base, g.nb_top)
            B.tq(M, g, 0, g.L, yb, top + ph, 0, lay, col)
            continue
        # 转角短边（自己一段、< 2.5 米：倒角 / 小凹凸）：l 档整条画成一根实墙柱（含女儿墙），省掉店面 + 门头 + 各层 + 女儿墙那几块
        # （第三轮 WEB：网页 z_core 图元；弧面上的短边不算，免得玻璃弧面被切成一条条墙）
        if g.L < 2.5 and len(g.run.segs) == 1 and B.nf > 1:
            pl, pc = S.get("parapet_mat", B.wall)
            lay, col = (wl, wc) if wl in SPAN else (pl, pc) if pl in SPAN else (CONC, (.84, .84, .83))
            B.tq(M, g, 0, g.L, g.gmin - .05, top + ph, 0, lay, col)
            continue
        # 首层
        if B.nf == 1:
            k_up = 1; y1 = top
        else:
            k_up = 1; y1 = B.lv[1]
        sk0 = B.skin(g, 0).split(":")[0]
        if sk0 == "shop":
            sh = S.get("shop", {}); fasc = sh.get("fascia", 1.1); yg = y1 - fasc
            fl, fc = sh.get("fascia_mat", (FLAT, sh.get("fascia_col", (.16, .17, .2))))
            B.tq(M, g, 0, g.L, yg, y1, 0, fl, fc)
            nb = max(1, int(round(g.L / sh.get("bay", 4.6))))
            M.face([g.pt(0, g.gmin - .05, 0), g.pt(g.L, g.gmin - .05, 0), g.pt(g.L, yg, 0), g.pt(0, yg, 0)], [[0, 1], [nb, 1], [nb, 0], [0, 0]], SHOP, sh.get("glass_col", WHITE), (.85, .85, .9, .9), n=g.N)
            for j in range(nb):     # 门头招牌（D 档发过的格，照抄）
                c = B.memo.get(("shop", g.i, j))
                if c is None: continue
                bw = g.L / nb; xc = (j + .5) * bw; it = B.shop_plan().get((g.i, j)); kind = it[0] if it else "neon"
                r = 4.0 if c[2] / max(c[3], 1) < 6 else 8.0
                if r == 4.0: h = min(fasc - .14, (bw - .5) / 4); w = h * 4
                else: w = min(bw - .7, 5.2); h = w / 8
                sign_face(M, g.pt(xc - w / 2, yg + (fasc - h) / 2 + .04, .12), g.N, w, h, c, SIGN)
        else:
            _skin_block(B, M, g, 0, 1, B.lv[0] if B.nf > 1 else B.base, y1, sk0)
        # 上面：同皮肤的连续楼层并成一块
        k = 1
        while k < B.nf:
            sk = B.skin(g, k).split(":")[0]; k2 = k + 1
            while k2 < B.nf and B.skin(g, k2).split(":")[0] == sk: k2 += 1
            _skin_block(B, M, g, k, k2, B.lv[k], B.lv[k2], sk)
            k = k2
        # 女儿墙外面
        pl, pc = S.get("parapet_mat", B.wall); B.mq(M, g, top, top + ph, 0, pl, pc)
    # 女儿墙里面那面省掉（街上看不见；屋面画到外墙线，从天上看女儿墙是一圈薄边）
    B.roof(M, False, P=B.poly)


def _skin_block(B, M, g, k0, k1, y0, y1, sk):
    S = B.S; wl, wc = B.wall
    if sk in ("blank", "none"):
        if sk == "blank": B.tq(M, g, 0, g.L, y0, y1, 0, wl, wc)
        return
    if sk in SKIN_L:
        lay = SKIN_L[sk]; col = S.get("glass_col", WHITE) if lay in (CW, RIB, SHOP) else WHITE
        if sk == "punch" and S.get("punch_wall") and S["punch_wall"][0] in (CONC, TILE, METAL, ALU, PANEL, STONE) and S.get("l_punch_tile"):
            B.tq(M, g, 0, g.L, y0, y1, 0, *S["punch_wall"]); return
        _cell_quad(B, M, g, y0, y1, lay, k0, k1 - k0, col); return
    if sk == "slit":
        _cell_quad(B, M, g, y0, y1, PUNCH, k0, k1 - k0, S.get("glass_col", WHITE)); return
    if sk == "louver": B.tq(M, g, 0, g.L, y0, y1, 0, LOUVER, S.get("louver_col", (.75, .76, .78))); return
    B.tq(M, g, 0, g.L, y0, y1, 0, wl, wc)


# ---------------------------------------------------------------- l 档省面版招牌（D 档发过的格照抄，几何同 blds.py 那几个，只少了支架 / 盒子）
def blade_l(B, M, g, x, y0, h=4.0, key=None):
    c = B.take(("blade", g.i, round(x, 1), round(y0, 1)) if key is None else key, "blade")
    if c is None: return
    w = h / 4; th = .24; o0 = .38
    sign_face(M, g.pt(x + th / 2 + .03, y0, o0 + w), g.T, w, h, c, SIGN)
    sign_face(M, g.pt(x - th / 2 - .03, y0, o0), -g.T, w, h, c, SIGN)


def billboard_l(B, M, g, x, w, kind="big", lift=1.0, key=None, o=-2.5):
    c = B.take(("bb", g.i, round(x, 1)) if key is None else key, kind)
    if c is None: return
    r = {"big": 2.0, "wide": 4.0}[kind]; h = w / r; y0 = B.top + B.ph + lift; st = (.36, .37, .40)
    sign_face(M, g.pt(x - w / 2, y0, o + .02), g.N, w, h, c, SIGN)
    quad_v(M, g.pt(x + w / 2 + .15, y0 - .1, o - .25), -g.N, w + .3, h + .25, FLAT, [[0, 0]] * 4, (.22, .23, .26))
    for a in (-w / 2 + .5, w / 2 - .5): bar(M, g.pt(x + a, B.top, o - .3), g.pt(x + a, y0, o - .3), g.T, .3, .3, FLAT, st, ends=False)


def name_box_l(B, M, g, x, h=2.0, o=-.6, key=None):
    c = B.take(("name", g.i) if key is None else key, "wide")
    if c is None: return
    w = h * 4; y0 = B.top + B.ph + .5
    sign_face(M, g.pt(x - w / 2, y0, o + .16), g.N, w, h, c, SIGN)
    quad_v(M, g.pt(x + w / 2 + .08, B.top + B.ph - .1, o - .16), -g.N, w + .16, h + .7, FLAT, [[0, 0]] * 4, (.12, .12, .14))
    quad_v(M, g.pt(x - w / 2, B.top + B.ph - .1, o + .14), g.N, w, .62, FLAT, [[0, 0]] * 4, (.16, .16, .18))


# ---------------------------------------------------------------- l 档合面（第三轮 WEB：网页 z_core 图元超上限）
# kit.Mesh.face() 四边形一律出两个三角：(P0, P2, P1)、(P0, P3, P2)。这里把相邻两个三角认回四边形，竖直矩形（底边水平、两侧竖直、
# u 只随水平走、v 只随高度走）再按「左右同一平面接边、uv 连续」和「上下接边、v 斜率一样」反复并大：
#   - 平铺层（0~5、11、12）和纯色层：v 本来就随高度连续，上下直接并；
#   - 格子层（6~10、15）：一层一格、v 斜率 = −1 / 层高；上下两块 v 只差整数（floor(v) 只拿来做夜里亮窗的哈希）就能并，
#     并好的那块 v 从最下那块的底起线性往上减（同 lean_l._cell_quad：fract(v) 和原来一样，层号变成倒着数）；
#   - 招牌（100~103）、设备图集（13）、收边条（14）不并（v 不随高度线性）；AO 不一样的不并（贴地压暗那条留着）。
# 只动 l（远景 / 手机），d 不动。合完 T 形接缝只在同一平面上，远景看不出。
_NOMERGE = {13, 14, 100, 101, 102, 103}
_CELLS = {6, 7, 8, 9, 10, 15} | set(range(16, 24))      # 16~23 = 店面按店种换的室内贴图（同第 10 层）


def _q_key(p): return (int(round(p[0] * 1000)), int(round(p[1] * 1000)), int(round(p[2] * 1000)))


def lo_merge(M):
    """原地合并 Mesh M（l 档）里共面的竖直矩形；返回 (原三角数, 合后三角数)"""
    n0 = M.tris(); P, U, A, N, L, C = M.P, M.U, M.A, M.N, M.L, M.C
    quads = []; rest = []; t = 0; T = n0
    while t < T:
        i = 3 * t
        if t + 1 < T:
            j = i + 3; q = _as_quad(M, i, j)
            if q is not None: quads.append(q); t += 2; continue
        rest.append(i); t += 1
    # q = dict(p=[4 点], uv=[4], a=[4], n, L, c)：p0 左下 p1 右下 p2 右上 p3 左上（从正面看）
    for _ in range(12):
        ch = _merge_h(quads) + _merge_v(quads)
        quads = [q for q in quads if q is not None]
        if not ch: break
    Q = Mesh(M.bid)
    for i in rest:
        for k in range(3):
            Q.P.append(P[i + k]); Q.U.append(U[i + k]); Q.A.append(A[i + k]); Q.N.append(N[i + k]); Q.L.append(L[i + k]); Q.C.append(C[i + k])
    for q in quads:
        p, uv, a = q["p"], q["uv"], q["a"]
        for tri in ((0, 2, 1), (0, 3, 2)):
            for k in tri: Q.P.append(p[k]); Q.U.append(uv[k]); Q.A.append(a[k]); Q.N.append(q["n"]); Q.L.append(q["L"]); Q.C.append(q["c"])
    M.P, M.U, M.A, M.N, M.L, M.C = Q.P, Q.U, Q.A, Q.N, Q.L, Q.C
    return n0, M.tris()


def _as_quad(M, i, j):
    P, U, A, N, L, C = M.P, M.U, M.A, M.N, M.L, M.C
    if L[i] != L[j] or L[i] in _NOMERGE or tuple(C[i]) != tuple(C[j]): return None
    if not (np.allclose(N[i], N[j]) and np.allclose(P[i], P[j]) and np.allclose(P[j + 2], P[i + 1])): return None
    if not (np.allclose(U[i], U[j]) and np.allclose(U[j + 2], U[i + 1]) and A[i] == A[j] and A[j + 2] == A[i + 1]): return None
    p = [np.asarray(P[i], float), np.asarray(P[i + 2], float), np.asarray(P[i + 1], float), np.asarray(P[j + 1], float)]
    uv = [np.asarray(U[i], float), np.asarray(U[i + 2], float), np.asarray(U[i + 1], float), np.asarray(U[j + 1], float)]
    a = [float(A[i]), float(A[i + 2]), float(A[i + 1]), float(A[j + 1])]
    n = np.asarray(N[i], float)
    if abs(n[1]) > 1e-3: return None
    e = 2e-4
    # 竖直矩形：底边水平、顶边水平、两侧竖直
    if abs(p[0][1] - p[1][1]) > e or abs(p[2][1] - p[3][1]) > e or p[3][1] - p[0][1] < 1e-3: return None
    if np.hypot(*(p[3] - p[0])[[0, 2]]) > e or np.hypot(*(p[2] - p[1])[[0, 2]]) > e: return None
    # uv：u 只随水平、v 只随高度
    if abs(uv[0][0] - uv[3][0]) > 1e-4 or abs(uv[1][0] - uv[2][0]) > 1e-4 or abs(uv[0][1] - uv[1][1]) > 1e-4 or abs(uv[2][1] - uv[3][1]) > 1e-4: return None
    return dict(p=p, uv=uv, a=a, n=n, L=int(L[i]), c=tuple(C[i]))


def _same(q, r):
    return q["L"] == r["L"] and q["c"] == r["c"] and np.allclose(q["n"], r["n"], atol=1e-4)


def _merge_h(quads):
    """左右并：q 的右边 = r 的左边，同一平面，u 每米一样、接缝处 u 连续，v 一样，AO 上下各一样"""
    by = {}
    for k, q in enumerate(quads):
        if q is not None: by.setdefault((_q_key(q["p"][0]), _q_key(q["p"][3])), []).append(k)
    ch = 0
    for k in range(len(quads)):
        q = quads[k]
        while q is not None:
            cand = by.get((_q_key(q["p"][1]), _q_key(q["p"][2])), [])
            hit = None
            for m in cand:
                r = quads[m]
                if r is None or m == k or not _same(q, r): continue
                if abs(q["uv"][1][0] - r["uv"][0][0]) > 1e-4 or abs(q["uv"][0][1] - r["uv"][0][1]) > 1e-4 or abs(q["uv"][3][1] - r["uv"][3][1]) > 1e-4: continue
                if not (q["a"][0] == q["a"][1] == r["a"][0] == r["a"][1] and q["a"][2] == q["a"][3] == r["a"][2] == r["a"][3]): continue
                lq = np.linalg.norm(q["p"][1] - q["p"][0]); lr = np.linalg.norm(r["p"][1] - r["p"][0])
                dq = (q["p"][1] - q["p"][0]) / lq; dr = (r["p"][1] - r["p"][0]) / lr
                if dq @ dr < 1 - 1e-6: continue
                sq = (q["uv"][1][0] - q["uv"][0][0]) / lq; sr = (r["uv"][1][0] - r["uv"][0][0]) / lr
                if abs(sq - sr) > 1e-4 * max(1.0, abs(sq)): continue
                hit = m; break
            if hit is None: break
            r = quads[hit]; quads[hit] = None
            by[(_q_key(r["p"][0]), _q_key(r["p"][3]))].remove(hit)
            q["p"][1], q["p"][2] = r["p"][1], r["p"][2]; q["uv"][1], q["uv"][2] = r["uv"][1], r["uv"][2]; ch += 1
    return ch


def _merge_v(quads):
    """上下并：q 的顶边 = r 的底边，u 一样，AO 四角全一样，v 斜率一样；平铺 / 纯色层 v 要接得上，格子层只差整数就行"""
    by = {}
    for k, q in enumerate(quads):
        if q is not None: by.setdefault((_q_key(q["p"][0]), _q_key(q["p"][1])), []).append(k)
    ch = 0
    for k in range(len(quads)):
        q = quads[k]
        while q is not None:
            if len(set(q["a"])) != 1: break
            cand = by.get((_q_key(q["p"][3]), _q_key(q["p"][2])), [])
            hit = None
            for m in cand:
                r = quads[m]
                if r is None or m == k or not _same(q, r) or len(set(r["a"])) != 1 or r["a"][0] != q["a"][0]: continue
                if abs(q["uv"][0][0] - r["uv"][0][0]) > 1e-4 or abs(q["uv"][1][0] - r["uv"][1][0]) > 1e-4: continue
                hq = q["p"][3][1] - q["p"][0][1]; hr = r["p"][3][1] - r["p"][0][1]
                sq = (q["uv"][3][1] - q["uv"][0][1]) / hq; sr = (r["uv"][3][1] - r["uv"][0][1]) / hr
                if abs(sq - sr) > 2e-4 * max(1.0, abs(sq)): continue
                gap = r["uv"][0][1] - q["uv"][3][1]
                if q["L"] in _CELLS:
                    if abs(gap - round(gap)) > 2e-3: continue
                elif abs(gap) > 1e-4: continue
                hit = m; break
            if hit is None: break
            r = quads[hit]; quads[hit] = None
            by[(_q_key(r["p"][0]), _q_key(r["p"][1]))].remove(hit)
            s = (q["uv"][3][1] - q["uv"][0][1]) / (q["p"][3][1] - q["p"][0][1]); vt = q["uv"][0][1] + s * (r["p"][3][1] - q["p"][0][1])
            q["p"][2], q["p"][3] = r["p"][2], r["p"][3]
            q["uv"][2] = np.array([q["uv"][1][0], vt]); q["uv"][3] = np.array([q["uv"][0][0], vt]); ch += 1
    return ch
