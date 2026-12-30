"""SCN-12 · 街上的杆子、树、绿篱跟着路沿走（street_paint.py 画完漆之后调 settle(meta)）。

路沿按设计线重画以后，原来照旧路沿摆的东西有的离路沿忽近忽远，有的踩到盲道或斑马线口上。这里只改位置，不碰随机数、不改先后次序：
  1. 离路沿的距离按类统一（ROW）：差一点的挪到那个数上，一排看过去是齐的；站到路上、压着路沿的挪回来；
  2. 压着盲道的往近的那一侧让开，刚好不压为止；
  3. 不进楼、不站在斑马线上、不和别的杆子挤在一起；要是直着挪过去不行，就近找个行的地方；
  4. 绿篱顺着路沿转正，挡着斑马线口的那一截剪掉，剩不到 1.6 米的去掉。
环形大道以里和它切到的街区用设计线（kerb_design.seat），外城方格路用 hb_kerb.bin。跑两遍结果一样。"""
import math

import numpy as np

import kerb_design as KD
import street_lines as SL

ROW = {"trees": (1.8, 2.2), "lamps": (1.0,), "poles": (.5,), "signals": (.5,), "hedges": (1.0,)}      # 各类离路沿多远（外城方格路上本来就是这几个数）
SNAP = {"trees": .6, "lamps": .45, "poles": .35, "signals": .25, "hedges": .6}      # 差多少以内算「本来就在这一排」
SIZE = {"lamps": .17, "poles": .18, "signals": .19}
CLEAR = .17 + .06               # 盲道半宽 + 留的空
MOUTH = .3                      # 绿篱离斑马线口两边至少这么远
TIP = .45                       # 绿篱的四个角离路沿至少这么远


def seats(P):
    """k×2 个点 → (人行道里离路沿多远（路上为负）, 指向人行道里的方向 k×2, 那儿画不画盲道)"""
    x, z = np.asarray(P, float).reshape(-1, 2).T; m = KD.owns(x, z); d, _, n = KD.seat(x, z); h = .5
    g = np.stack([SL.kd(x - h, z) - SL.kd(x + h, z), SL.kd(x, z - h) - SL.kd(x, z + h)], -1); r = np.hypot(*g.T); g = np.where(r[:, None] > .5, g / np.maximum(r, .5)[:, None], 0)
    return -np.where(m, d, SL.kd(x, z)), np.where(m[:, None], n, g), ~KD.plain(x, z)


def seat(x, z): b, n, strip = seats([(x, z)]); return float(b[0]), n[0], bool(strip[0])


def settle(meta, zebras, bid, ground, height):
    """zebras = street_lines 的斑马线（dict 列表）；bid / ground = 1 米格的楼号、地面分类；height(x, z) = 地面高"""
    pr = meta["props"]; st = np.array(pr["stripes"], float); ca, sa = np.cos(st[:, 3]), np.sin(st[:, 3]); cell = lambda a, x, z: a[math.floor(z) + 1024, math.floor(x) + 1024]
    def paint(x, z):
        i = np.flatnonzero((np.abs(st[:, 0] - x) < 4) & (np.abs(st[:, 2] - z) < 4)); dx, dz = x - st[i, 0], z - st[i, 2]
        return float(np.hypot(np.maximum(np.abs(dx * ca[i] - dz * sa[i]) - st[i, 5] / 2, 0), np.maximum(np.abs(dx * sa[i] + dz * ca[i]) - st[i, 4] / 2, 0)).min(initial=9.0))
    here = lambda x, z: max(abs(x), abs(z)) < 955 and not (SL.MACHI[0] < x < SL.MACHI[2] and SL.MACHI[1] < z < SL.MACHI[3])
    ring = np.array([(.1 * k * math.cos(a), .1 * k * math.sin(a)) for k in range(1, 41) for a in np.arange(0, 2 * math.pi, math.pi / 18)])      # 由近到远
    posts = {k: np.array([(e[0], e[2]) for e in pr[k]]) for k in ("signals", "poles", "lamps")}
    for kind in ("signals", "poles", "lamps", "trees"):
        moved, stuck = [], []
        fit = lambda b, strip, r: (b > ROW[kind][0] - .15) & ~(strip & (np.abs(b - KD.STRIP) < r + CLEAR - .02))
        def ok(x, z, me):
            """不进楼、不站在斑马线上、离别的杆子 0.8 米以上；me = 自己是第几根"""
            if any(cell(bid, x + i, z + j) for i in (-.3, .3) for j in (-.3, .3)) or paint(x, z) < .4: return False
            for k, q in posts.items():
                m = np.abs(q - (x, z)).max(1) < .8
                if k == kind: m[me] = False
                if m.any(): return False
            return True
        for me, (e, b, strip) in enumerate(zip(pr[kind], *seats([(e[0], e[2]) for e in pr[kind]])[::2])):
            x, z = e[0], e[2]
            if not here(x, z) or b > 5: continue      # 不在路边
            r = SIZE.get(kind) or (min(max(.213 * e[3] * 4.2, .69), 1.106) if cell(ground, x, z) == 2 else .213 * e[3])
            to = min(ROW[kind], key=lambda v: abs(v - b)); to = to if abs(to - b) < SNAP[kind] else max(b, ROW[kind][0])
            if strip and abs(to - KD.STRIP) < r + CLEAR: to = min((KD.STRIP - r - CLEAR, KD.STRIP + r + CLEAR), key=lambda v: abs(v - b))
            if (abs(to - b) < .03 or not KD.owns(x, z)) and fit(b, strip, r) and ok(x, z, me): continue      # 外城本来就齐，没毛病的不动
            p = np.array([x, z], float)
            for _ in range(4): c, n, _ = seat(*p); p = p + n * (to - c)
            p = np.round(p, 2); c, _, v = seat(*p)
            if not (fit(c, v, r) and ok(*p, me)):
                if fit(b, strip, r) and ok(x, z, me): continue      # 挪过去反而挤，原地又没毛病：不动
                q = np.round(ring + p, 2); c, _, v = seats(q); p = next((q for q in q[fit(c, v, r)] if ok(*q, me)), None)
                if p is None: stuck.append((x, z)); continue
            moved.append(math.hypot(p[0] - x, p[1] - z)); e[0], e[1], e[2] = float(p[0]), round(height(*p), 2), float(p[1])
            if kind in posts: posts[kind][me] = p
        print("跟路沿 %s：挪 %d 个，中位 %.2f 米、最多 %.2f 米%s" % (kind, len(moved), np.median(moved) if moved else 0, max(moved, default=0), "；没地方挪 %s" % stuck if stuck else ""), flush=True)
    H = pr["hedges"]; box = np.array([(e[0], e[2], math.sin(e[3]), math.cos(e[3]), e[4]) for e in H]); post = np.vstack([posts["lamps"], posts["signals"], posts["poles"]]); turned = cut = 0
    for i, (e, b) in enumerate(zip(H, seats(box[:, :2])[0])):
        x, z, a, ln = e[0], e[2], e[3], e[4]
        if not here(x, z) or b > 4: continue
        to = 1.0 if abs(b - 1) < SNAP["hedges"] or b < 1 else b; p = np.array([x, z], float)
        for _ in range(4): c, n, _ = seat(*p); p = p + n * (to - c)
        u = box[i, 2:4]; t = np.array([-n[1], n[0]]); t = t if t @ u > 0 else -t
        if t @ u < .8: t, p = u, np.array([x, z], float)      # 本来就不是顺着路沿摆的：不转
        w = np.array([-t[1], t[0]]); s = np.arange(-40, 41) * .1; s = np.r_[s[s < 0] - ln / 2, np.linspace(-ln / 2, ln / 2, max(3, int(ln * 10))), s[s > 0] + ln / 2]; q = p + t * s[:, None]; m = np.ones(len(s), bool)      # 自己这么长，两头再各看 4 米
        for g in (-.5, .5): m &= seats(q + w * g)[0] > TIP - .03
        for k in zebras: v = q - k["c"]; m &= ~((np.abs(v @ k["d"]) < k["L"] / 2 + MOUTH) & (np.abs(v @ k["n"]) < k["half"] + 3.5))
        v = post - p; near = np.abs(v @ w) < 1.2
        for c in (v @ t)[near]: m &= np.abs(s - c) > .58
        for j in np.flatnonzero(np.hypot(*(box[:, :2] - p).T) < 14):
            v = box[j, :2] - p
            if j != i and box[j, 4] and abs(v @ w) < 1.5: m &= np.abs(s - v @ t) > box[j, 4] / 2 + .3
        r = np.flatnonzero(np.diff(np.r_[0, m, 0])); runs = [(s[f], s[g - 1]) for f, g in zip(r[::2], r[1::2])]
        fits = [min(max(0.0, f + ln / 2), g - ln / 2) for f, g in runs if g - f > ln - .02]; long = max(runs, key=lambda v: v[1] - v[0], default=(0, 0))      # 整段放得下的地方里挪得最少的；没有就剪短
        if fits: o = min(fits, key=abs); o = 0.0 if abs(o) < .03 else o
        elif long[1] - long[0] >= 1.6: o = (long[0] + long[1]) / 2; ln = round(float(long[1] - long[0]), 2) - .01; cut += 1
        else: ln = 0
        q = p + t * (o if ln else 0)
        if ln == e[4] and np.hypot(*(q - (x, z))) < .12 and t @ u > .9995: continue
        turned += 1; H[i] = [round(float(q[0]), 2), round(height(*q), 2), round(float(q[1]), 2), round(math.atan2(t[0], t[1]), 3), round(ln, 2)]; box[i] = (*q, *t, ln)
    pr["hedges"] = [e for e in H if e[4]]; meta["counts"]["hedges"] = len(pr["hedges"]); print("跟路沿 hedges：挪 / 转 %d 段（剪短 %d），去掉 %d 段" % (turned, cut, len(H) - len(pr["hedges"])), flush=True)
