"""MC-01 高架：首都高断头（环路南侧两条 9 米桥面）往西延，沿环路中间走，越过 x=-120 的街，在西边空地块落地接 x=-240 大道。桥面标高沿用断头（24 左右），桥下能走能飞。"""
import numpy as np, sys, os, cv2
from layout import *
from kit import *
import viaduct as VD
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)) + "/../city_life")
ROOT = os.path.dirname(os.path.abspath(__file__)) + "/../.."; W = 9.0; GAP = 4.56
# 整条的正中线（x, z），从东头到西头：中间照原来四段首都高，两头各接一段匝道落到空地块、接上大道
MID = [(347.5, 158.5), (325, 158), (300, 158.5), (270, 160), (240, 163.5), (210, 169), (185, 176.5), (163.6, 184.9), (121, 202.6), (80.5, 219.8), (40, 236.7), (16.9, 246.3), (0, 251.8), (-20, 255.6), (-45, 256.2), (-80, 255.4), (-112, 258), (-138, 264.5), (-165, 275.5), (-190, 287), (-210, 293.5), (-228.5, 295)]
EAST, WEST = 212.0, 165.0      # 两头下坡段多长


def base():
    m = smooth(MID, 2.0, 12); t = np.gradient(m, axis=0); t /= np.hypot(*t.T)[:, None]; r = np.stack([-t[:, 1], t[:, 0]], 1); r *= -np.sign(r[len(r) // 2, 1]); return m, arclen(m), r      # r 指北


def lines():
    m, L, r = base(); LE = L[-1]; gap = np.interp(L, [0, 25, 70, LE - 70, LE - 25, LE], [6.6, 6.6, GAP, GAP, 6.6, 6.6]); out = {}
    top = np.interp(m[:, 0], [-20, 15, 163.6], [24.0, 24.3, 21.7]); f = lambda a, b: np.clip((a - 16) / (b - 16), 0, 1); sm = lambda e: e * e * (3 - 2 * e) * .25 + e * .75
    for nm, s in (("a", 1), ("b", -1)):
        q = m + r * (gap * s)[:, None]; g = np.array([float(bil(nat(), *v)) for v in q]); e = np.minimum(sm(f(L, EAST)), sm(f(LE - L, WEST))); y = (g + .06) * (1 - e) + top * e; out[nm] = (np.stack([q[:, 0], y, q[:, 1]], 1), g, L)
    return out


def lanes():
    import roads; N = roads.build(); d = lambda p: (lambda L: np.stack([np.interp(np.arange(0, L[-1], 1.0), L, p[:, i]) for i in (0, 1)], 1))(arclen(p)); return np.vstack([d(np.asarray(p, float)[:, :2]) for p, *_ in N.L if len(p) > 1])      # 每米一个点，桥墩才算得准


def place(d):
    """往 dress 里放：b.via 每段一个模型（近处全细节、远处简化），桥墩、落地匝道、收费口"""
    LN = lines(); say_ = []; d.clear += []
    for nm, (P, g, ll) in LN.items():
        hi = np.flatnonzero(P[:, 1] - g >= 4.4); k0, k1 = int(hi[0]), int(hi[-1]); br = P[k0:k1 + 1]; s = VD.arcs(br); n = max(1, round(s[-1] / 46))
        for i in range(n):
            a, b = s[-1] * i / n, s[-1] * (i + 1) / n; w = np.r_[a, s[(s > a + .5) & (s < b - .5)], b]; q = VD.at(br, w); c = q.mean(0); a1 = VD.deck(q - c, W, rich=True, seed=i + (nm == "b"), screens=i % 3 != 2); a2 = VD.deck(q - c, W, step=14.0, rich=False, lamps=False); d.via.append(("via_%s%d" % (nm, i), a1, a2, c)); d.solids += [off(x, c) for x in a1.solids]
        for kk, sl in (("e", slice(0, k0 + 1)), ("w", slice(k1, None))):
            q, gg = P[sl], g[sl]; c = np.array([q[:, 0].mean(), 0, q[:, 2].mean()]); e = VD.ramp_wall(q - c, W, gg); d.via.append(("ramp_" + nm + kk, e, None, c)); d.solids += [off(x, c) for x in e.solids]
        d.clear += [[float(v[0]), float(v[2]), 8.5] for v in P[::3] if not -118 < v[0] < 118]; say_.append((nm, "桥", round(s[-1]), "东落地", round(ll[k0]), "西落地", round(ll[-1] - ll[k1]), "最大坡 %.1f%%" % (100 * np.abs(np.diff(P[:, 1]) / np.hypot(*np.diff(P[:, [0, 2]], axis=0).T)).max())))
    # 桥墩：两条桥合一个 T 形墩；站位离车道、房子、别的高架都要够远，约 30 米一跨
    import grid, json; bid = cv2.distanceTransform((grid.bid() == 0).astype(np.uint8), cv2.DIST_L2, 5); el = json.load(open(ROOT + "/content/map_shibuya/data/meta.json", encoding="utf-8"))["props"]["elevated"]; el = [e for e in el if e[6] != 1]
    m, L, _ = base(); la = lanes(); pi_ = []; cost = []; yb = LN["b"][0][:, 1]
    for x in np.arange(0, L[-1], 1.0):
        c = np.array([np.interp(x, L, m[:, i]) for i in (0, 1)]); dl = np.hypot(*(la - c).T).min(); own_ = abs(c[0]) < 112 and c[1] > 262; gy = d.h(*c) if own_ else float(bil(nat(), *c)); hh = float(np.interp(x, L, yb)) - gy; far = min([float(seg_dist(np.array([c[0]]), np.array([c[1]]), np.array([[e[0], e[1]], [e[2], e[3]]]))[0][0]) - e[4] / 2 for e in el if abs(e[0] - c[0]) < 160 and abs(e[1] - c[1]) < 160] or [9]); no = (own_ and not d.free(*c, 1.8, road=False)) or bid[int(c[1] + 1024), int(c[0] + 1024)] < 2.2 or far < 1.9; cost.append((x, (60 if no else 0) + max(0, 2.6 - dl) * 8, c, gy, hh))
    cost = [c for c in cost if c[4] >= 4.6]; N = len(cost); best = [c[1] + (0 if i < 16 else 1e9) for i, c in enumerate(cost)]; pre = [-1] * N
    for i in range(N):
        for j in range(max(0, i - 42), i - 19):
            v = best[j] + cost[i][1] + abs(i - j - 30) * .12
            if v < best[i]: best[i] = v; pre[i] = j
    i = min(range(N - 22, N), key=lambda q: best[q])
    while i >= 0: pi_.append(cost[i]); i = pre[i]
    for j, (x, c_, c, gy, hh) in enumerate(pi_[::-1]):
        i = int(np.argmin(np.hypot(*(m - c).T))); t = m[min(i + 1, len(m) - 1)] - m[max(i - 1, 0)]; e = VD.pier(hh, GAP * 2 + W, number=j + 31); p = np.array([c[0], gy, c[1]]); w = G(); w.add(e, (0, 0, 0), float(np.arctan2(t[0], t[1]))); d.via.append(("pier_%d" % j, w, None, p)); d.solids += [off(q, p) for q in w.solids]; say_.append(("墩", round(float(c[0])), round(float(c[1])), "高 %.1f" % hh, "罚 %.1f" % c_))
    # 收费口：上桥那条（左行：西头靠北、东头靠南）
    for nm, q, t in (("w", LN["a"][0][-9], LN["a"][0][-9] - LN["a"][0][-5]), ("e", LN["b"][0][8], LN["b"][0][8] - LN["b"][0][4])):
        e = G(); e.add(VD.end_gate(), (0, 0, 0), float(np.arctan2(-t[0], -t[2]))); p = np.array([q[0], float(bil(nat(), q[0], q[2])) + .02, q[2]]); d.via.append(("gate_" + nm, e, None, p)); d.solids += [off(x, p) for x in e.solids]
    print("高架", *say_, sep="\n  ")


def off(b, c):
    b = list(b); b[0] += c[0]; b[1] += c[1]; b[2] += c[2]; return b
