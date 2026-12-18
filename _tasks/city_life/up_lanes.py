"""CU-01 · 新场地的车道（roads.build() 里调）：
   1. 东岸湾岸线高架：城里格子路 (7, -6) 往东 → 高架全程 → (7, 6)，双向各三道；
   2. 城里 z = -240 大道 (7, -2) 往东 → 引桥 → 悬索桥 → 海湾新城主干道西环路口；
   3. 岛上路网：主干道（东头回车环掉头）、南北次干道、东西次干道、环岛路（北半圈 + 高架底下的南半圈）、C 字高架（两头匝道接环路）。
   高架 / 桥上的车道带高度（roads.Net 第 5 项），城里和岛上平地也直接给高度（岛面 y = 6 是实心盒铺的，地形查不到）。
   几何都从 _tasks/city_up/out/island.npz 读（bake_up.py 写的：岛布置、高架纵断面、湾岸线中线、引桥纵断面），没有就整段跳过。"""
import os
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
NPZ = HERE + "/../city_up/out/island.npz"
HMAP = HERE + "/../city_up/out/hmap.bin"
_H = None


def ground(x, z):
    """城里地面高（4 米一格的高度图，双线性）"""
    global _H
    if _H is None: _H = np.frombuffer(open(HMAP, "rb").read()[16:16 + 4 * 1024 * 1024], "<f4").reshape(1024, 1024)
    x = np.asarray(x, float); z = np.asarray(z, float); u = (x + 2048) / 4 - .5; v = (z + 2048) / 4 - .5; i = np.clip(np.floor(u).astype(int), 0, 1022); j = np.clip(np.floor(v).astype(int), 0, 1022); fu = np.clip(u - i, 0, 1); fv = np.clip(v - j, 0, 1)
    return (_H[j, i] * (1 - fu) + _H[j, i + 1] * fu) * (1 - fv) + (_H[j + 1, i] * (1 - fu) + _H[j + 1, i + 1] * fu) * fv


def line(*pts, step=4.0):
    """折线 → 每 step 米一点"""
    p = np.asarray(pts, float); out = [p[0]]
    for a, b in zip(p[:-1], p[1:]):
        n = max(1, int(np.ceil(np.hypot(*(b - a)) / step))); out += [a + (b - a) * k / n for k in range(1, n + 1)]
    return np.array(out)


def extend(N, road, into, outof):
    if not os.path.exists(NPZ): print("[up_lanes] 没有 island.npz，跳过"); return {}
    D = np.load(NPZ); X0, Z0, X1, Z1, CELL, Y, YC = [float(v) for v in D["rect"]]; BZ = -240.5; U = lambda k: ("U", k); info = {"uturn": [], "n": len(N.L)}
    flat = lambda p: np.full(len(p), Y)
    # ---- 1. 湾岸线：两头接城里格子路 z = ±720（格子路口 (7, ±6) 在 x 840）
    if "bs_c" in D.files and (7, -6) in into and (7, 6) in into:
        c = D["bs_c"]; OFF, W, LE = [float(v) for v in D["bs_off"]]; a = line((840.0, -720.0), (c[0, 0] - 4.0, c[0, 2])); b = line((c[-1, 0] - 4.0, c[-1, 2]), (840.0, 720.0))
        p = np.vstack([a, c[:, [0, 2]], b]); y = np.r_[np.full(len(a), np.nan), c[:, 1], np.full(len(b), np.nan)]      # 城里那段 NaN = 烘焙时按城里地形补（和现有路面一致）
        lanes = [(OFF - LE * 2 / 3, 0), (OFF, 1), (OFF + LE * 2 / 3, 2)]
        road((7, -6), (7, 6), p, 13.0, 2, 2, (13.0, 13.0), 16.0, lanes=lanes, y=y); print("[up_lanes] 湾岸线 %.0f 米，每向 %d 道" % (np.hypot(*np.diff(p, axis=0).T).sum(), len(lanes)))
    # ---- 2. 城里 z = -240 → 引桥 → 悬索桥 → 岛（西环路口 Aw）
    Aw = (X0 + 20.0, BZ)
    if "rp_x" in D.files and (7, -2) in into:
        rx, ry = D["rp_x"], D["rp_y"]; a = line((840.0, -240.0), (float(rx[0]), BZ)); m = rx > float(rx[0]) + .5
        p = np.vstack([a, np.stack([rx[m], np.full(m.sum(), BZ)], 1), [[Aw[0], BZ]]]); y = np.r_[np.full(len(a), np.nan), ry[m], Y]
        road((7, -2), U("Aw"), p, 13.0, 2, 0, (13.0, 11.0), 11.0, y=y); print("[up_lanes] 引桥 + 悬索桥：x %.0f~%.0f，最高 %.1f 米" % (rx[0], rx[-1], ry.max()))
    else: print("[up_lanes] 还没有引桥纵断面（approach.road_profile），城里到岛这段不铺")
    # ---- 3. 岛上地面路（y = 6）
    A16, Ae = (1600.0, BZ), (1748.0, BZ)
    NW, NE, SW, SE = (X0 + 20, Z0 + 20), (X1 - 20, Z0 + 20), (X0 + 20, Z1 - 20), (X1 - 20, Z1 - 20)
    Bx, Bs, Wj, Ej = (1600.0, 50.0), (1600.0, Z1 - 20), (X0 + 20, 50.0), (X1 - 20, 50.0)
    em, ey = D["el_m"], D["el_y"]; Ew, Ee = tuple(em[0]), tuple(em[-1])
    def isl(a, b, pa, pb, w, trim, v=9.0, via=()):
        p = line(pa, *via, pb); road(U(a), U(b), p, w, 0, 0, trim, v, lanes=[(3.4, 0)] if w < 7.5 else None, y=flat(p))      # 环岛路 12 米宽：一车道离中线 3.4 米（中间立着 C 字高架的墩，墩半宽 1.3）
    isl("Aw", "A16", Aw, A16, 13.0, (11.0, 13.0)); isl("A16", "Ae", A16, Ae, 13.0, (13.0, 30.0))
    isl("A16", "Bx", A16, Bx, 8.0, (18.0, 13.0)); isl("Bx", "Bs", Bx, Bs, 8.0, (13.0, 11.0))
    isl("Wj", "Bx", Wj, Bx, 8.0, (11.0, 13.0)); isl("Bx", "Ej", Bx, Ej, 8.0, (13.0, 11.0))
    # 北半圈环岛路：Aw → 西北角 → 东北角 → 高架东头落地（Ee）；西环路口到高架西头一小段（Aw → Ew）
    isl("Aw", "NW", Aw, NW, 6.0, (18.0, 12.0)); isl("NW", "NE", NW, NE, 6.0, (12.0, 12.0)); isl("NE", "Ee", NE, Ee, 6.0, (12.0, 3.0))      # 转角各退 12 米：拐弯半径够大
    isl("Aw", "Ew", Aw, Ew, 6.0, (18.0, 3.0))
    # C 字高架：每幅两道（桥面中心离总中线 EGAP）
    gap, ew = [float(v) for v in D["el_gap"]]; road(U("Ew"), U("Ee"), em, 13.0, 0, 0, (3.0, 3.0), 13.0, lanes=[(gap - 1.8, 0), (gap + 1.8, 1)], y=ey)
    # 高架底下的南半圈环岛路：桥面离地够高（≥ 7 米）的地方才走车，两头掉头
    L = np.r_[0, np.cumsum(np.hypot(*np.diff(em, axis=0).T))]; hi = np.flatnonzero(ey - Y >= 7.5); s0, s1 = L[hi[0]], L[hi[-1]]
    Wd = (X0 + 20, float(np.interp(s0, L, em[:, 1]))); Ed = (X1 - 20, float(np.interp(s1, L, em[:, 1])))
    isl("Wd", "Wj", Wd, Wj, 6.0, (2.0, 11.0)); isl("Wj", "SW", Wj, SW, 6.0, (11.0, 12.0)); isl("SW", "Bs", SW, Bs, 6.0, (12.0, 13.0)); isl("Bs", "SE", Bs, SE, 6.0, (13.0, 12.0)); isl("SE", "Ej", SE, Ej, 6.0, (12.0, 11.0)); isl("Ej", "Ed", Ej, Ed, 6.0, (11.0, 2.0))
    info["uturn"] = [U("Wd"), U("Ed")]; info["ring"] = (Ae, 15.0); info["Ae"] = U("Ae"); info["Y"] = Y
    print("[up_lanes] 岛：主干道 / 次干道 / 环岛路 / C 字高架（%.0f 米，最高 %.1f 米），高架下环路 z %.0f~%.0f" % (L[-1], ey.max(), Wd[1], Ed[1]))
    return info


def finish(N, into, outof, info):
    """路网连完以后：主干道东头回车环、高架底下环路两头掉头；新场地路口里还没有后继的车道接到同向最近的出口"""
    if not info: return
    Y = info["Y"]; nU = 0
    # 回车环：绕 r = 15 的圆（中间花坛 r = 9）顺时针转回西行车道（靠左行驶）；从西北 230° 斜着进、西南 130° 斜着出，不在正西掉头打钩
    if info.get("Ae") in into:
        (cx, cz), r = info["ring"]; ph = np.radians(np.linspace(230, 490, 52)); arc = np.stack([cx + r * np.cos(ph), cz + r * np.sin(ph)], 1); q = N.add(arc, 0, 6.0, np.full(len(arc), Y))
        for a, *_ in into[info["Ae"]]: N.link(a, q, 6.0)
        for b, *_ in outof.get(info["Ae"], []): N.link(q, b, 6.0)
        nU += 1
    # 死头掉头：进来的车道尾 → 半圆 → 出去的车道头
    for n in info["uturn"]:
        for a, *_ in into.get(n, []):
            if N.L[a][3]: continue
            A = N.L[a][0]; da = A[-1] - A[-2]; da /= np.hypot(*da)
            for b, *_ in outof.get(n, []):
                B = N.L[b][0]; c = B[0] - A[-1]; r = np.hypot(*c) / 2
                if r < .5 or r > 8: continue
                m = (A[-1] + B[0]) / 2; t = np.linspace(0, np.pi, 16)[:, None]; arc = m + (A[-1] - m) * np.cos(t) + da * (r + 1.5) * np.sin(t)      # 往前鼓出去的半个椭圆
                q = N.add(arc, 0, 4.0, np.full(len(arc), Y)); N.L[a][3].append(q); N.L[q][3].append(b); nU += 1; break
    # 新场地路口：出去没有来车的车道（例如 C 字高架靠外那条道），从同向最近的进路口车道接一条
    pre = {b for L in N.L for b in L[3]}; fed = 0
    for n in outof:
        if not (isinstance(n, tuple) and n and n[0] == "U"): continue
        for b, *_ in outof[n]:
            if b in pre: continue
            B = N.L[b][0]; db = B[1] - B[0]; db /= np.hypot(*db); best = None
            for a, *_ in into.get(n, []):
                A = N.L[a][0]; da = A[-1] - A[-2]; da /= np.hypot(*da)
                if da @ db > -.75:
                    d = np.hypot(*(B[0] - A[-1]))
                    if best is None or d < best[0]: best = (d, a)
            if best: N.link(best[1], b, 5.0); fed += 1
    # 新场地路口：进来没有后继的车道，接同向（夹角 < 140°）最近的出口
    left = 0
    for n in into:
        if n[0] != "U" and not (isinstance(n, tuple) and n in ((7, -6), (7, 6), (7, -2))): continue
        for a, *_ in into[n]:
            if N.L[a][3]: continue
            A = N.L[a][0]; da = A[-1] - A[-2]; da /= np.hypot(*da); best = None
            for b, *_ in outof.get(n, []):
                B = N.L[b][0]; db = B[1] - B[0]; db /= np.hypot(*db)
                if da @ db > -.75:
                    d = np.hypot(*(B[0] - A[-1]))
                    if best is None or d < best[0]: best = (d, b)
            if best: N.link(a, best[1], 5.0)
            else: left += 1
    print("[up_lanes] 补来车 %d 条；" % fed, end=""); print("掉头 %d 处，本段之后新加车道（含全城路口弯道）%d 条，新场地还没后继的 %d 条" % (nU, len(N.L) - info["n"], left))
