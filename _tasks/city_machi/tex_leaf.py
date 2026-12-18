"""MC-01 · 叶簇图集 content/map_shibuya/textures/mc_leaf.webp（2048×1024 RGBA，4×2 格，每格 512，原创程序绘制）。
   0 阔叶密 · 1 阔叶疏带枝 · 2 樱花密 · 3 樱花疏（带细枝，边缘一颗颗掉出来）· 4 松柏针叶 · 5 草丛（根在底边）· 6 野花草丛 · 7 爬墙藤五角叶（也给红枫用）
   R = 明暗（0 里层 → 1 受光外层）· G > 0.5 = 野花花瓣 · B > 0.5 = 细枝（着色器涂成树皮色）· A = 形状。0~4、7 格的「上」= 枝梢朝外的方向（着色器会把它转到离开树冠的方向）。
   用法：python _tasks/city_machi/tex_leaf.py"""
import numpy as np, cv2, os, sys
S = 512; K = 3; N = S * K; TAU = 2 * np.pi
ROOT = os.path.abspath(os.path.dirname(os.path.abspath(__file__)) + "/../..")


class Cv:
    """一格画布：四个通道分开画（先画的在下面）"""
    def __init__(s): s.R = np.zeros((N, N), np.float32); s.G = s.R.copy(); s.B = s.R.copy(); s.A = s.R.copy()
    def poly(s, P, tone, g=0.0, b=0.0):
        P = [np.round(np.asarray(P) * 16).astype(np.int32)]
        for im, v in ((s.R, tone), (s.G, g), (s.B, b), (s.A, 1.0)): cv2.fillPoly(im, P, float(v), cv2.LINE_8, 4)
    def shade(s, P, tone):      # 只改明暗，不改形状
        cv2.fillPoly(s.R, [np.round(np.asarray(P) * 16).astype(np.int32)], float(np.clip(tone, 0, 1)), cv2.LINE_8, 4)
    def out(s):
        a = s.A; e = int(7 * K); a[:e] = 0; a[:, :e] = 0; a[:, -e:] = 0; a[-e:] = 0; f = lambda x: cv2.resize(x, (S, S), interpolation=cv2.INTER_AREA); A = f(a); o = []
        for im in (s.R, s.G, s.B):
            c = f(im * a) / np.maximum(A, 1e-3); c[A < .03] = 0; w = (A >= .03).astype(np.float32); v = c.copy()
            m0 = float((c * A).sum() / max(A.sum(), 1e-3)); k = np.full_like(c, m0)
            for q in (24, 8, 3, 1.2): bw = cv2.GaussianBlur(w, (0, 0), q); bv = cv2.GaussianBlur(c * w, (0, 0), q) / np.maximum(bw, 1e-4); f_ = np.clip(bw * 12, 0, 1); k = k * (1 - f_) + bv * f_
            v = np.where(w > .5, c, k)      # 形状外面也铺上邻近的颜色：缩小采样时边上不会混进黑或白
            o.append(v)
        return np.dstack([np.clip(x, 0, 1) for x in (*o, A)])


rot = lambda a: np.array([np.cos(a), np.sin(a)])


def path(p, a, ln, bend, n=8):
    """从 p 出发、朝 a、边走边弯"""
    P = [np.asarray(p, float)]
    for i in range(n): P.append(P[-1] + rot(a + bend * (i + .5) / n) * ln / n)
    return np.array(P)


def twig(c, P, w0, w1, tone):
    if len(P) < 2: return
    t = np.gradient(P, axis=0); t /= np.linalg.norm(t, axis=1)[:, None]; r = np.stack([-t[:, 1], t[:, 0]], 1); w = np.linspace(w0, w1, len(P))[:, None] * N / 2; c.poly(np.vstack([P + r * w, (P - r * w)[::-1]]), tone, 0, 1)


def petals(c, p, s, r, tone, g=0.0, n=5, q=None, notch=True):
    """五瓣小花：花瓣有缺口、外浅内深；q = 压扁（朝侧面的花）"""
    b = r.uniform(0, TAU); q = r.uniform(.55, 1) if q is None else q; ax = r.uniform(0, TAU); M = np.array([[np.cos(ax), -np.sin(ax)], [np.sin(ax), np.cos(ax)]]) @ np.diag([1, q])
    sh = np.array([[.06, 0], [.30, .25], [.62, .37], [.88, .27], [1.0, .10], [.88 if notch else 1.02, 0], [1.0, -.10], [.88, -.27], [.62, -.37], [.30, -.25]])
    for j in range(n):
        e = b + j * TAU / n; R_ = np.array([[np.cos(e), -np.sin(e)], [np.sin(e), np.cos(e)]]); P = (sh * s) @ R_.T @ M.T + p; k = tone + r.uniform(-.07, .07); c.poly(P, np.clip(k, 0, 1), g); P2 = (sh * [.55, .62] * s) @ R_.T @ M.T + p; c.shade(P2, k - .13)
    if n > 4: P = np.array([rot(i * TAU / 7) * s * .16 for i in range(7)]) @ M.T + p; c.shade(P, tone - .38)


def leafp(c, p, a, ln, w, tone, r, rib=True):
    """一片椭圆尖叶：半边亮半边暗，中脉一条"""
    d = rot(a); n = np.array([-d[1], d[0]]); t = np.linspace(0, 1, 9); pr = (np.sin(np.pi * t ** .82) ** .9) * w; bend = np.sin(t * np.pi) * r.uniform(-.10, .10) * ln; ce = p + np.outer(t * ln, d) + np.outer(bend, n); L = ce + n * pr[:, None]; R_ = ce - n * pr[:, None]; k = .09 if n[1] < 0 else -.09
    c.poly(np.vstack([L, R_[::-1]]), np.clip(tone, 0, 1)); c.shade(np.vstack([L, ce[::-1]]), tone + k); c.shade(np.vstack([ce, R_[::-1]]), tone - k)
    if rib: c.shade(np.vstack([ce + n * w * .07, (ce - n * w * .07)[::-1]]), tone + .18)


def ivyp(c, p, a, s, tone, r):
    """五角叶：五个尖，叶柄在凹口"""
    an = np.array([0, .36, .78, 1.12, 1.60, 2.05, 2.55]); ra = np.array([1.0, .55, .90, .50, .74, .46, .36]); A = np.concatenate([an, -an[::-1][:-1]]); R_ = np.concatenate([ra, ra[::-1][:-1]]); R_ = R_ * (1 + r.uniform(-.08, .08, len(R_))); P = np.stack([np.cos(a + A), np.sin(a + A)], 1) * (R_ * s)[:, None] + p; c.poly(P, np.clip(tone, 0, 1)); h = len(an)
    c.shade(np.vstack([P[:h], p]), tone + (.08 if np.sin(a + 1) < 0 else -.08)); c.shade(np.vstack([P[0], P[h:], p]), tone - (.08 if np.sin(a + 1) < 0 else -.08))
    for q, l in ((0, .86), (.78, .74), (-.78, .74), (1.6, .56), (-1.6, .56)): d = rot(a + q); n = np.array([-d[1], d[0]]); c.shade(np.array([p + n * s * .035, p + d * s * l, p - n * s * .035]), tone + .20)


def fit(sp, r, rad=.40, cy=.50, lo=.86, m=9):
    """把小枝收进格子里的一个不规则圆（出界的那截剪掉），边上不会被切成直线"""
    b = r.uniform(lo, 1.0, m); b = np.append(b, b[0]); lim = lambda p: np.interp((np.arctan2(p[1] - N * cy, p[0] - N * .5) + np.pi) / TAU * m, np.arange(m + 1), b) * rad * N; o = []
    for P, w in sp:
        k = 0
        while k < len(P) and np.linalg.norm((P[k] - [N * .5, N * cy]) * [1, 1.0 if P[k][1] < N * cy else .98]) < lim(P[k]): k += 1
        if k > 2: o.append((P[:k], w))
    return o


def sprays(r, root, k, spread, ln, bend=.5, sub=3):
    """一把从根往外散的小枝：返回主枝和侧枝的折线"""
    out = []
    for i in range(k):
        a = -np.pi / 2 + (i - (k - 1) / 2) / max(1, (k - 1) / 2) * spread + r.uniform(-.14, .14); L = ln * r.uniform(.80, 1.08) * (1 - .22 * abs(a + np.pi / 2) / max(spread, .1)); P = path(root, a, L * N, r.uniform(-bend, bend), 9); out.append((P, 1.0))
        for j in range(sub): m = r.integers(3, 8); sg = 1 if j % 2 else -1; Q = path(P[m], a + sg * r.uniform(.5, .95), L * N * r.uniform(.28, .48), -sg * r.uniform(.1, .5), 5); out.append((Q, .6))
    return out


def sakura(seed, dense):
    c = Cv(); r = np.random.default_rng(seed); root = np.array([N * .5, N * (.80 if dense else .86)]); sp = sprays(r, root, 11 if dense else 8, 1.75 if dense else 1.30, .60 if dense else .72, .5, 4 if dense else 3); sp = fit(sp, r, .415) if dense else fit(sp, r, .43, .50, .62, 15); B = []
    if dense:                                    # 先垫一层暗的，把中间填实
        for i in range(330): a = r.uniform(0, TAU); d = np.sqrt(r.uniform(0, 1)) * N * .31; p = np.array([N * .5, N * .55]) + rot(a) * d * [1.08, .92]; petals(c, p, N * r.uniform(.026, .038), r, r.uniform(.04, .26))
    for P, w in sp: twig(c, P[(4 if dense else 2) if w == 1 else 0:], .0060 * w, .0020, .30)
    for P, w in sp:
        n = len(P)
        for j in range(1 if dense else 2, n):
            for q in range(3 if w == 1 else 2): p = P[j] + r.normal(0, N * (.024 if dense else .019), 2); B.append((p, (r.uniform(.80, 1.1) if j < n - 1 else .72)))
        B.append((P[-1], .62))
    if not dense:                                # 边缘散开几颗
        for i in range(34): a = -np.pi / 2 + r.uniform(-1.5, 1.5); d = N * r.uniform(.26, .40); B.append((np.array([N * .5, N * .52]) + rot(a) * d, r.uniform(.5, .8)))
    cy = N * .50; order = r.permutation(len(B))
    for i, o in enumerate(order):
        p, s = B[o]; f = i / len(B); up = (cy - p[1]) / (N * .40); rim = np.linalg.norm(p - [N * .5, N * .52]) / (N * .42); t = .22 + .46 * f + .20 * up + .12 * rim + r.uniform(-.17, .17); petals(c, p, N * r.uniform(.029, .041) * s, r, np.clip(t, .06, 1))
        if r.uniform() < .10: a = r.uniform(0, TAU); petals(c, p + rot(a) * N * .035, N * .016, r, np.clip(t - .15, .05, 1), n=3)      # 花苞
    return c.out()


def broad(seed, dense):
    c = Cv(); r = np.random.default_rng(seed); root = np.array([N * .5, N * (.80 if dense else .84)]); sp = sprays(r, root, 11 if dense else 9, 1.75 if dense else 1.35, .56 if dense else .68, .5, 4); sp = fit(sp, r, .375 if dense else .42, .50, .80 if dense else .64, 13); B = []
    if dense:
        for i in range(210): a = r.uniform(0, TAU); p = np.array([N * .5, N * .55]) + rot(a) * np.sqrt(r.uniform(0, 1)) * N * .27; leafp(c, p, r.uniform(0, TAU), N * r.uniform(.075, .11), N * r.uniform(.020, .029), r.uniform(.03, .24), r, False)
    for P, w in sp: twig(c, P[(4 if dense else 1) if w == 1 else 0:], .0065 * w, .0022, .25)
    for P, w in sp:
        n = len(P)
        for j in range(1 if dense else 2, n):
            d = P[j] - P[j - 1]; a = np.arctan2(d[1], d[0])
            for sg in (1, -1): B.append((P[j] + r.normal(0, N * .006, 2), a + sg * r.uniform(.55, 1.15)))
            if j == n - 1: B.append((P[j], a + r.uniform(-.2, .2)))
    for i, o in enumerate(r.permutation(len(B))):
        p, a = B[o]; f = i / len(B); up = (N * .5 - p[1]) / (N * .4); t = .12 + .52 * f + .22 * up + r.uniform(-.17, .17); leafp(c, p, a, N * r.uniform(.070, .105), N * r.uniform(.019, .027), np.clip(t, .05, .95), r)
    return c.out()


def needle(seed):
    """一丛丛短针：每簇一把扇子，簇梢朝上"""
    c = Cv(); r = np.random.default_rng(seed); T = []
    for i in range(170): a = r.uniform(0, TAU); d = np.sqrt(r.uniform(0, 1)); p = np.array([N * .5, N * .56]) + rot(a) * d * N * np.array([.34, .29]); T.append((p, -np.pi / 2 + (p[0] - N * .5) / (N * .34) * .95 + r.uniform(-.3, .3)))
    T.sort(key=lambda q: q[0][1] * .55 + r.uniform(0, N * .45))
    for i, (p, a) in enumerate(T):
        f = i / len(T); up = (N * .56 - p[1]) / (N * .3)
        for j in range(17):
            e = a + (j - 8) / 8 * r.uniform(.75, 1.05); L = N * r.uniform(.085, .125) * (1 - .25 * abs(j - 8) / 8); d = rot(e); n = np.array([-d[1], d[0]]) * N * .0042; t = np.clip(.04 + .44 * f + .24 * up + .26 * (1 - abs(j - 8) / 8) + r.uniform(-.08, .08), .03, 1); c.poly(np.array([p + n, p + d * L * .6 + n * .9, p + d * L, p + d * L * .6 - n * .9, p - n]), t)
    return c.out()


def blades(c, r, n, hmin, hmax, w, t0=.10, t1=.85, sig=.15):
    tips = []
    for i in range(n):
        f = i / n; x = N * (.5 + np.clip(r.normal(0, sig), -.36, .36)); h = N * r.uniform(hmin, hmax) * (1 - abs(x / N - .5) * 1.1) * (1 - .25 * f); lean = np.clip((x / N - .5) * 1.1 + r.normal(0, .16), -.42, .42); t = np.linspace(0, 1, 12); X = x + lean * h * t ** 1.9; Y = N - h * (t - .10 * t ** 3 * abs(lean) * 3); ww = N * w * (1 - t) ** .65 * (.7 + .6 * np.sin(np.pi * np.minimum(t * 1.2, 1))) + .6
        X = np.clip(X, N * .03, N * .97); k = np.clip(t0 + (t1 - t0) * f + r.uniform(-.10, .10), 0, 1)
        e = lambda g, j: np.stack([X + ww * g, Y], 1)[j:]; c.poly(np.vstack([e(-1, 0), e(1, 0)[::-1]]), k * .45)
        for j in range(1, 8): c.shade(np.vstack([e(-1, j), e(1, j)[::-1]]), k * (.45 + .55 * j / 7))
        c.shade(np.vstack([e(-1, 4), e(-.2, 4)[::-1]]), k + .10); tips.append((X, Y))
    return tips


def grass(seed): c = Cv(); blades(c, np.random.default_rng(seed), 74, .40, .93, .0088); return c.out()


def flower(seed):
    c = Cv(); r = np.random.default_rng(seed); blades(c, r, 48, .30, .66, .0085)
    for i in range(30):                            # 圆叶地被打底
        p = np.array([N * (.5 + np.clip(r.normal(0, .17), -.36, .36)), N * r.uniform(.72, .95)]); leafp(c, p, -np.pi / 2 + r.uniform(-1.2, 1.2), N * r.uniform(.06, .10), N * r.uniform(.018, .028), r.uniform(.3, .75), r)
    H = []
    for i in range(17):
        x = N * (.5 + (i - 8) / 8 * .27 + r.uniform(-.03, .03)); h = N * r.uniform(.46, .86) * (1 - .9 * abs(x / N - .5)); lean = (x / N - .5) * .9 + r.uniform(-.12, .12); t = np.linspace(0, 1, 9); P = np.stack([np.clip(x + lean * h * t ** 1.7, N * .07, N * .93), N - h * t], 1); n = np.array([N * .0032, 0]); c.poly(np.vstack([P - n, (P + n)[::-1]]), .45); H.append(P[-1])
    for p in sorted(H, key=lambda q: q[1]):
        s = N * r.uniform(.034, .048); petals(c, p, s, r, .92, 1.0, 9 if r.uniform() < .6 else 5, r.uniform(.55, .95), False); P = np.array([rot(j * TAU / 9) * s * .27 for j in range(9)]) + p; c.poly(P, .30, 1.0)      # 花心：G = 1、R 低
    return c.out()


def ivy(seed):
    c = Cv(); r = np.random.default_rng(seed); sp = sprays(r, np.array([N * .5, N * .88]), 9, 1.6, .70, .7, 4); sp = fit(sp, r, .40); B = []
    for i in range(74): a = r.uniform(0, TAU); p = np.array([N * .5, N * .55]) + rot(a) * np.sqrt(r.uniform(0, 1)) * N * .29; ivyp(c, p, r.uniform(0, TAU), N * r.uniform(.040, .056), r.uniform(.03, .20), r)
    for P, w in sp: twig(c, P[4 if w == 1 else 0:], .005 * w, .0022, .3); [B.append((P[j] + r.normal(0, N * .014, 2), np.arctan2(*(P[j] - P[j - 1])[::-1]) + r.uniform(-.8, .8))) for j in range(2, len(P)) for _ in range(2 if w == 1 else 1)]
    for i, o in enumerate(r.permutation(len(B))): p, a = B[o]; f = i / len(B); up = (N * .5 - p[1]) / (N * .4); ivyp(c, p, a, N * r.uniform(.044, .064), np.clip(.14 + .52 * f + .20 * up + r.uniform(-.15, .15), .06, .95), r)
    return c.out()


CELLS = [lambda: broad(11, True), lambda: broad(12, False), lambda: sakura(13, True), lambda: sakura(14, False), lambda: needle(15), lambda: grass(16), lambda: flower(17), lambda: ivy(18)]


def main(out, prev=None):
    C_ = [f() for f in CELLS]; o = np.vstack([np.hstack(C_[:4]), np.hstack(C_[4:])]); q = np.round(o * 255); q[..., :3] = np.round(q[..., :3] / 8) * 8; q[..., 3] = np.maximum(q[..., 3], 1); q = np.clip(q, 0, 255).astype(np.uint8)
    cv2.imencode(".webp", cv2.cvtColor(q, cv2.COLOR_RGBA2BGRA), [cv2.IMWRITE_WEBP_QUALITY, 101])[1].tofile(out); print("覆盖率", [round(float((c[..., 3] > .42).mean()), 2) for c in C_], "明暗均值", [round(float(c[..., 0][c[..., 3] > .42].mean()), 2) for c in C_], "KB", os.path.getsize(out) // 1024)
    if prev:
        t = o[..., :1]; g = np.array([60, 96, 40.]) * (1 - t) + np.array([170, 214, 96.]) * t; p = np.array([120, 78, 128.]) * (1 - t) + np.array([255, 236, 248.]) * t; c = g.copy(); c[:S, 2 * S:] = p[:S, 2 * S:]; c = np.where(o[..., 1:2] > .5, np.where(t > .55, 248, np.array([245, 200, 60.])), c); c = np.where(o[..., 2:3] > .5, np.array([70, 48, 52.]), c); a = o[..., 3:]; sky = np.array([80, 150, 215.]); cv2.imencode(".jpg", (c * a + sky * (1 - a))[..., ::-1].astype(np.uint8))[1].tofile(prev)


if __name__ == "__main__": main(ROOT + "/content/map_shibuya/textures/mc_leaf.webp", ROOT + "/_shots/preview/mclab_plant_tex.jpg")
