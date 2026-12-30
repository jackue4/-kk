"""SCN-12 · 涩谷中心区和环形大道的路沿设计线（2026-12-27）。

为什么：画面上的路沿石、边沟、黄线、盲道、砖带全部读 hb_kerb.bin 那张路沿距离图。那张图以前从 1 米一格的路面覆盖率反推，
又把 OSM 折线的接头和路宽突变原样带进来，所以线都是弯弯扭扭的。
现在：路沿像真路一样「放线」—— kerb_plan.json 给每块人行道（街区、安全岛）一圈交点和转弯半径，相邻两边之间一段圆弧，处处相切；
贴着环形大道的边是正圆（半径 246 / 270 米）。distance() 给出到这条线的精确距离，kerbs.py 用它填图，
街灯、护栏、斑马线也按同一条线摆（seat()、street_lines.py、bake_life.py）。要改路沿就改 kerb_plan.json，然后从 city_life/widen.py 重跑
（meta.json 要从 _base 重来，不然 street_props 按旧路沿剪掉的绿篱回不来），依次：harbor/kerbs.py → city_hero/street_paint.py →
city_coast/bake_coast.py → city_up/bake_up.py → city_machi/bake_machi.py、city_hero/bake_hero.py → 再跑一次 harbor/kerbs.py（井盖）→
city_life/bake_life.py → 车流、樱丘、星灯街和 harbor/ 各烘焙 → 最后 perf/bs4s_room_bake.py。

kerb_plan.json：blocks = [{name, v: [[x, z, 半径], ...]}]，首尾相接，人行道在圈里；第四个数 = 从这个交点到下一个交点沿这个半径的环形大道走。
用法（自检：交点够不够长、半径、最窄处、压没压楼）：python _tasks/city_hero/kerb_design.py"""
import functools, json, math, os

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
CAP = 5.2                       # 只关心路沿两边这么远（hb_kerb.bin 存 ±5.1 米）
STRIP = 3.60                    # 盲道中线在路沿后多远（city_ground.gdshader 同值；砖带边再往后 .52）
BEND = 5.6                      # 盲道拐弯：拐角按这个半径放一圈内线，盲道中线的转弯半径就有 2 米（照着小半径的路沿往里推，会在角上缩成一个疙瘩）
EVEN = 2.2                      # 离路沿这么远以内（路沿石、栏杆、灯杆、树）照路沿本身算，再往里才照内线
SMALL = 6.3                     # 中间离路沿不到这么远的安全岛太窄，盲道只会挤成一小圈：整块铺砖、不画盲道
cross = lambda a, b: float(a[0] * b[1] - a[1] * b[0])
ang = lambda p: math.atan2(p[1], p[0])


@functools.lru_cache(None)
def plan():
    return json.load(open(HERE + "/kerb_plan.json", encoding="utf-8"))


def outline(V):
    """一圈交点 → 首尾相切的直线和圆弧 [("S", a, b)] / [("A", 圆心, 半径, 起角, 转角)]；边不够长就报错"""
    n = len(V); P = [np.array(v[:2], float) for v in V]; R = [v[2] for v in V]; ring = [v[3] if len(v) > 3 else 0 for v in V]; E = []
    for k in range(n):
        a, b = P[k], P[(k + 1) % n]
        if ring[k]: q = 1.0 if math.sin(ang(b) - ang(a)) > 0 else -1.0; E.append((ring[k], q, lambda p, q=q: q * np.array([-p[1], p[0]]) / np.hypot(*p)))
        else: u = (b - a) / np.hypot(*(b - a)); E.append((0, 0, lambda p, u=u: u))
    cut = []
    for k in range(n):
        i, o = E[k - 1], E[k]; p, r = P[k], R[k]; t0, t1 = i[2](p), o[2](p); s = 1.0 if cross(t0, t1) > 0 else -1.0
        left = lambda t: np.array([-t[1], t[0]])
        if not i[0] and not o[0]:
            h = math.tan(abs(math.atan2(cross(t0, t1), t0 @ t1)) / 2); c = p - t0 * r * h + left(t0) * s * r
        else:      # 直线和环形大道：圆心在两条边各偏 r 的交点
            e, t = (i, t1) if i[0] else (o, t0); m = p + left(t) * s * r; B = m @ t; q = B * B - m @ m + (e[0] - e[1] * s * r) ** 2; w = [-B - math.sqrt(q), -B + math.sqrt(q)]; c = m + t * min(w, key=abs)
        foot = lambda e, t: c / np.hypot(*c) * e[0] if e[0] else p + t * ((c - p) @ t)
        a, b = foot(i, t0), foot(o, t1); d = (ang(b - c) - ang(a - c)) * s % (2 * math.pi) * s; cut.append((a, b, c, r, d))
    out = []
    for k in range(n):
        a, b, c, r, d = cut[k]; out.append(("A", c, r, ang(a - c), d)); e = cut[(k + 1) % n][0]
        if ring[k]: q = E[k][1]; w = (ang(e) - ang(b)) * q; w = (w + math.pi) % (2 * math.pi) - math.pi; assert w > 0, ("环形大道这一边放不下两头的转弯", V[k]); out.append(("A", np.zeros(2), ring[k], ang(b), w * q))
        else: assert (e - b) @ E[k][2](b) > -.01, ("这一边放不下两头的转弯", V[k], round(float((e - b) @ E[k][2](b)), 2)); out.append(("S", b, e))
    return out


def wider(V, L):
    """盲道用的内线：同一圈交点，往外凸的拐角一个个放大到 BEND，边放不下就小一点；L = 路沿本身"""
    V = [list(v) for v in V]; q = dense(L); turn = 1 if (q[:, 0] * np.roll(q[:, 1], -1) - q[:, 1] * np.roll(q[:, 0], -1)).sum() > 0 else -1
    for k, s in enumerate(L[::2]):
        for r in np.arange(BEND, V[k][2], -.2) if s[4] * turn > 0 else ():
            was = V[k][2]; V[k][2] = float(r)
            try: L = outline(V); break
            except (AssertionError, ValueError): V[k][2] = was
    return L


def dense(L, step=.25):
    """密点（逐米画图、找最窄处用）"""
    q = []
    for s in L:
        if s[0] == "S": n = max(1, int(np.hypot(*(s[2] - s[1])) / 2)); q += [s[1] + (s[2] - s[1]) * i / n for i in range(n)]
        else: n = max(1, int(abs(s[4]) * s[2] / step)); a = s[3] + s[4] * np.arange(n) / n; q += list(s[1] + s[2] * np.stack([np.cos(a), np.sin(a)], 1))
    return np.array(q)


@functools.lru_cache(None)
def blocks():
    out = []
    for b in plan()["blocks"]:
        L = outline(b["v"]); q = dense(L); lo, hi = q.min(0), q.max(0); g = [np.arange(a, b + .5, .5) for a, b in zip(lo, hi)]; X, Z = np.meshgrid(*g) if (hi - lo).min() < 40 else (np.zeros(0),) * 2; m = inside(q, X, Z)
        tiny = len(X) > 0 and near(L, X[m], Z[m])[0].max() < SMALL; w = wider(b["v"], L); out.append((b["name"], L, q, lo, hi, tiny, None if tiny else (w, dense(w))))
    return out


def near(L, X, Z):
    """到一圈线的距离，和最近点那里的前进方向 → (距离, 最近点 x z, 方向 x z)"""
    D = np.full(X.shape, 1e9); O = np.zeros(X.shape + (4,))
    for s in L:
        if s[0] == "S":
            u = s[2] - s[1]; l = float(np.hypot(*u))
            if l < 1e-6: continue
            u = u / l; t = np.clip((X - s[1][0]) * u[0] + (Z - s[1][1]) * u[1], 0, l); fx, fz, tx, tz = s[1][0] + u[0] * t, s[1][1] + u[1] * t, u[0], u[1]
        else:
            c, r, a0, w = s[1:]; q = math.copysign(1, w); t = ((np.arctan2(Z - c[1], X - c[0]) - a0) * q + math.pi - abs(w) / 2) % (2 * math.pi) - math.pi + abs(w) / 2; a = a0 + q * np.clip(t, 0, abs(w)); fx, fz, tx, tz = c[0] + r * np.cos(a), c[1] + r * np.sin(a), -q * np.sin(a), q * np.cos(a)
        d = np.hypot(X - fx, Z - fz); m = d < D; D = np.where(m, d, D); O[m] = np.stack([np.broadcast_to(v, X.shape) for v in (fx, fz, tx, tz)], -1)[m]
    return D, O


def inside(q, X, Z):
    """点在不在这圈里（往 +x 方向数穿过几条边）"""
    a = q[q[:, 1] != np.roll(q, -1, 0)[:, 1]]; b = np.roll(q, -1, 0)[q[:, 1] != np.roll(q, -1, 0)[:, 1]]; k = (b[:, 0] - a[:, 0]) / (b[:, 1] - a[:, 1]); lo, hi = np.minimum(a[:, 1], b[:, 1]), np.maximum(a[:, 1], b[:, 1]); m = np.zeros(X.size, bool); x, z = X.ravel()[:, None], Z.ravel()[:, None]
    for i in range(0, X.size, 4096): u, v = x[i:i + 4096], z[i:i + 4096]; m[i:i + 4096] = ((v >= lo) & (v < hi) & (u < a[:, 0] + (v - a[:, 1]) * k)).sum(1) & 1
    return m.reshape(X.shape)


def seat(X, Z, small=CAP):
    """离设计线多远（米，路面上为正；人行道里 EVEN 以外照内线算）、最近点、最近点上指向人行道里的方向 → (d, 点 …×2, 方向 …×2)；CAP 以外只给 ±CAP。small = 小安全岛里最深算到多少米"""
    X, Z = np.broadcast_arrays(np.asarray(X, float), np.asarray(Z, float)); shape = X.shape; X, Z = X.ravel(), Z.ravel(); D = np.full(X.shape, CAP); S = np.ones(X.shape); F = np.zeros(X.shape + (4,))
    for _, L, q, lo, hi, tiny, wide in blocks():
        i = np.flatnonzero((X > lo[0] - CAP) & (X < hi[0] + CAP) & (Z > lo[1] - CAP) & (Z < hi[1] + CAP))
        if not len(i): continue
        d, o = near(L, X[i], Z[i]); m = inside(q, X[i], Z[i]); j = i[m]; S[j] = -1
        if wide: v = m & (d > EVEN); x, z = X[i[v]], Z[i[v]]; d[v] = np.maximum(EVEN, near(wide[0], x, z)[0] * np.where(inside(wide[1], x, z), 1, -1))
        k = d < D[i]; D[i[k]] = d[k]; F[i[k]] = o[k]
        if tiny: D[j] = np.minimum(D[j], small)
        turn = 1.0 if ((q[:, 0] * np.roll(q[:, 1], -1) - q[:, 1] * np.roll(q[:, 0], -1)).sum()) > 0 else -1.0; F[i[k], 2:] = turn * np.stack([-o[k, 3], o[k, 2]], 1)
    return (D * S).reshape(shape), F[:, :2].reshape(shape + (2,)), F[:, 2:].reshape(shape + (2,))


def distance(X, Z): return seat(X, Z, STRIP - .6)[0]


def plain(X, Z):
    """在不在不画盲道的小安全岛上"""
    m = np.zeros(X.shape, bool)
    for _, _, q, lo, hi, tiny, _ in blocks():
        i = np.flatnonzero((X > lo[0]) & (X < hi[0]) & (Z > lo[1]) & (Z < hi[1])) if tiny else ()
        if len(i): m[i] |= inside(q, X[i], Z[i])
    return m


def owns(X, Z):
    """这里的路沿归设计线管：环形大道中线以里，加上环外被它切掉一角的街区（边界都在路中间，两边的距离图在那儿都封顶，接不出缝）"""
    m = np.hypot(X, Z) < 258
    for x0, z0, x1, z1 in plan()["outside"]: m |= (X > x0) & (X < x1) & (Z > z0) & (Z < z1)
    return m


def check():
    """每块一行：周长、最小转弯半径、最深处离路沿多远；再数一遍压到路沿上的楼（1 米格）"""
    import sys; sys.path.insert(0, HERE + "/../city_coast"); import grid
    B = grid.bid(); bad = 0
    for name, L, q, lo, hi, tiny, _ in blocks():
        i, j = np.meshgrid(np.arange(int(lo[0]) + 1023, int(hi[0]) + 1026), np.arange(int(lo[1]) + 1023, int(hi[1]) + 1026)); X, Z = i - 1023.5, j - 1023.5; m = inside(q, X, Z); d = near(L, X, Z)[0]
        w = m & (d < .1) & (B[j, i] > 0); bad += int(w.sum()); per = sum(np.hypot(*(s[2] - s[1])) if s[0] == "S" else abs(s[4]) * s[2] for s in L); arcs = [s[2] for s in L if s[0] == "A" and abs(s[4]) > .1 and s[2] < 240]
        print("%-12s 一圈 %4.0f 米，最小半径 %.1f，最深处 %4.1f 米%s%s" % (name, per, min(arcs, default=0), d[m].max(), "，不画盲道" if tiny else "", "，压着楼 %d 格 %s" % (w.sum(), (X[w][0], Z[w][0])) if w.any() else ""))
    print("人行道", len(blocks()), "块，压着楼的格子", bad)


if __name__ == "__main__": check()
