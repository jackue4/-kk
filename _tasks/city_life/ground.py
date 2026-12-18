"""CL-01 · 地面贴图 cl_ground.webp（3 × 2 格，每格 768²）：0 沥青 4 米、1 人行道砖 2.4 米、2 广场石板 4.8 米、3 草地 5 米、4 沙地 5 米、5 海边步道砖 3.2 米。
   花纹是画的（倒角砖、石板、草叶、沙纹），细颗粒取自 Poly Haven 的 CC0 照片（clean_asphalt / concrete_wall_008 / aerial_beach_01）的明暗。
   python -I _tasks/city_life/ground.py <下载缓存目录>"""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)) + "/../city_coast")
import numpy as np, cv2
from tex_cc0 import load
OUT = os.path.dirname(os.path.abspath(__file__)) + "/../../"; N = 1536; S = 768
rng = np.random.default_rng(12)


def blur(a, s): p = int(s * 4) + 2; return cv2.GaussianBlur(np.pad(a, ((p, p), (p, p)) + ((0, 0),) * (a.ndim - 2), mode="wrap") if p <= N else a, (0, 0), s)[p:-p, p:-p]
def noise(s): a = blur(rng.normal(size=(N, N)).astype(np.float32), s); return a / a.std()
def grain(name, k, s0=24):
    """照片里的细颗粒：去掉大块明暗，只留起伏（均值 1）"""
    a = cv2.resize(cv2.cvtColor(load(name, CACHE), cv2.COLOR_BGR2GRAY), (N, N), interpolation=cv2.INTER_CUBIC).astype(np.float32); d = a / np.maximum(blur(a, s0), 1) - 1; return 1 + np.clip(d / max(d.std(), 1e-6), -2.5, 2.5) * k
def flat(c): return np.ones((N, N, 3), np.float32) * np.array(c, np.float32)


def tiles(rects, cols, gap, joint, bevel=5, hl=.06):
    """一块块带倒角的砖：rects = [(x, y, w, h)] 像素（可越界，自动绕回）；上左边亮一线、下右边暗一线，砖面从上到下微微变暗"""
    o = flat(joint)
    for (x, y, w, h), c in zip(rects, cols):
        x0, y0, x1, y1 = int(round(x + gap / 2)), int(round(y + gap / 2)), int(round(x + w - gap / 2)), int(round(y + h - gap / 2)); W, H = x1 - x0, y1 - y0; t = np.ones((H, W, 3), np.float32) * np.array(c, np.float32); t *= (1.018 - .036 * np.arange(H) / H)[:, None, None]
        t[:bevel] *= 1 + hl; t[:, :bevel] *= 1 + hl * .6; t[-bevel:] *= 1 - hl * 1.1; t[:, -bevel:] *= 1 - hl * .7; m = np.zeros((H, W), np.uint8); r = bevel * 2; cv2.rectangle(m, (r, 0), (W - r - 1, H - 1), 1, -1); cv2.rectangle(m, (0, r), (W - 1, H - r - 1), 1, -1); [cv2.circle(m, q, r, 1, -1) for q in ((r, r), (W - r - 1, r), (r, H - r - 1), (W - r - 1, H - r - 1))]
        yy = np.arange(y0, y1) % N; xx = np.arange(x0, x1) % N; s = o[np.ix_(yy, xx)]; o[np.ix_(yy, xx)] = np.where(m[..., None] > 0, t, s)
    return o


def asphalt():
    g = grain("clean_asphalt", .030, 12); n = noise(70); o = flat((.50, .53, .585)) * (1 + .020 * np.tanh(n * 2))[..., None] * g[..., None]; m = rng.random((N, N)) > .9993; o[blur(m.astype(np.float32), 1.1) > .05] *= 1.16; m = rng.random((N, N)) > .9994; o[blur(m.astype(np.float32), 1.3) > .045] *= .84; return o


def walk():
    """人行道：横竖相间的长方小砖（一组 2 横 + 2 竖），奶茶色为主，夹几块浅橘、浅灰"""
    u = N / 12; R, K = [], []; pal = [(.875, .790, .715), (.905, .825, .750), (.850, .755, .680), (.930, .862, .800), (.862, .735, .660), (.800, .790, .800)]; pr = [.34, .26, .18, .12, .06, .04]
    for j in range(6):
        for i in range(6):
            for k in range(2): R.append((i * 2 * u + (0 if (i + j) % 2 else k * u), j * 2 * u + (k * u if (i + j) % 2 else 0), 2 * u if (i + j) % 2 else u, u if (i + j) % 2 else 2 * u)); K.append(np.array(pal[rng.choice(6, p=pr)]) * rng.uniform(.985, 1.015))
    return tiles(R, K, 9, (.70, .62, .57), 6, .05) * grain("concrete_wall_008", .016, 8)[..., None]


def plaza():
    """广场：大石板错缝 + 每隔一段一条深色细砖带"""
    R, K = [], []; u = N / 8; pal = [(.865, .870, .885), (.840, .848, .868), (.890, .888, .890), (.815, .826, .852)]
    for j in range(7):
        for i in range(4): R.append((i * 2 * u + (u if j % 2 else 0), j * u, 2 * u, u)); K.append(np.array(pal[rng.choice(4, p=[.4, .3, .2, .1])]) * rng.uniform(.99, 1.01))
    for j in range(2):
        for i in range(16): R.append((i * u / 2 + (u / 4 if j else 0), 7 * u + j * u / 2, u / 2, u / 2)); K.append(np.array([(.62, .67, .76), (.67, .71, .79), (.58, .63, .73)][rng.integers(3)]))
    return tiles(R, K, 8, (.69, .70, .74), 6, .04) * grain("concrete_wall_008", .018, 10)[..., None]


def prom():
    """海边步道：浅奶油方砖，拼一圈圈蓝白小方块"""
    R, K = [], []; u = N / 8
    for j in range(8):
        for i in range(8):
            if (i + j) % 4 == 0 and (i - j) % 4 == 0: [(R.append((i * u + a * u / 2, j * u + b * u / 2, u / 2, u / 2)), K.append([(.52, .72, .84), (.93, .95, .96)][(a + b) % 2])) for a in range(2) for b in range(2)]
            else: R.append((i * u, j * u, u, u)); K.append(np.array([(.945, .910, .855), (.925, .880, .815), (.955, .930, .890)][rng.choice(3, p=[.5, .3, .2])]) * rng.uniform(.99, 1.01))
    return tiles(R, K, 8, (.78, .74, .69), 6, .045) * grain("concrete_wall_008", .014, 8)[..., None]


def grass():
    """草地：两档绿的大色块打底，上面一簇簇手绘草叶，零星小花"""
    n = noise(90) + .5 * noise(34); t = 1 / (1 + np.exp(-n * 5)); o = flat((.46, .71, .37)) * (1 - t[..., None]) + flat((.55, .78, .41)) * t[..., None]; big = np.zeros((N * 3, N * 3, 3), np.float32); big[:] = np.tile(o, (3, 3, 1)); pal = [(.39, .64, .34), (.63, .84, .45), (.43, .69, .36), (.70, .88, .50)]
    for _ in range(1700):
        x, y = rng.uniform(0, N, 2); c = pal[rng.choice(4, p=[.34, .28, .24, .14])]; k = rng.integers(3, 6); L = rng.uniform(26, 50); a0 = rng.uniform(-.5, .5)
        for q in range(k):
            a = a0 + (q - (k - 1) / 2) * .34 + rng.uniform(-.08, .08); bx = np.array([x + (q - k / 2) * 5, y]); tip = bx + np.array([np.sin(a), -np.cos(a)]) * L * rng.uniform(.7, 1); w = np.array([np.cos(a), np.sin(a)]) * 4.2; mid = (bx + tip) / 2 + w * .3 * np.sign(a); P = np.array([bx - w, mid - w * .8, tip, mid + w * .8, bx + w])
            for ox in (0, N, 2 * N):
                for oy in (0, N, 2 * N):
                    if -90 < x + ox - N < N + 90 and -90 < y + oy - N < N + 90: cv2.fillPoly(big, [np.round((P + (ox, oy)) * 16).astype(np.int32)], c, cv2.LINE_AA, 4)
    for _ in range(34):
        x, y = rng.uniform(40, N - 40, 2); c = [(1, 1, .97), (1, .93, .55), (1, .84, .90)][rng.choice(3, p=[.6, .25, .15])]; r = rng.uniform(5, 8); [cv2.circle(big, (int((x + N + np.cos(b) * r) * 16), int((y + N + np.sin(b) * r) * 16)), int(r * .72 * 16), c, -1, cv2.LINE_AA, 4) for b in np.arange(5) * 1.2566]; cv2.circle(big, (int((x + N) * 16), int((y + N) * 16)), int(r * .6 * 16), (1, .80, .30), -1, cv2.LINE_AA, 4)
    return big[N:2 * N, N:2 * N]


def sand():
    Y, X = np.mgrid[0:N, 0:N].astype(np.float32) / N * 2 * np.pi; n = noise(60); w = np.sin(Y * 14 + 1.3 * np.sin(X * 2 + 1) + .7 * np.sin(X * 5 + Y) + n * .5); r = np.clip(w * .5 + .5, 0, 1) ** 2 * np.clip(.5 + noise(150) * .5, 0, 1); o = flat((.965, .905, .785)) * (1 + .030 * r)[..., None] * (1 - .022 * (w < -.82) * np.clip(.5 + n, 0, 1))[..., None] * grain("aerial_beach_01", .016, 14)[..., None]
    for _ in range(30): x, y = rng.integers(20, N - 20, 2); c = [(1, .98, .94), (.96, .76, .70), (.80, .74, .70), (.90, .84, .95)][rng.choice(4)]; a = rng.uniform(0, 360); cv2.ellipse(o, (int(x), int(y + 2)), (9, 6), a, 0, 360, (.84, .76, .66), -1, cv2.LINE_AA); cv2.ellipse(o, (int(x), int(y)), (8, 5), a, 0, 360, c, -1, cv2.LINE_AA)
    return o


if __name__ == "__main__":
    CACHE = sys.argv[1]; sh = np.zeros((S * 2, S * 3, 3), np.float32)
    for i, f in enumerate((asphalt, walk, plaza, grass, sand, prom)): sh[i // 3 * S:i // 3 * S + S, i % 3 * S:i % 3 * S + S] = cv2.resize(f(), (S, S), interpolation=cv2.INTER_AREA); print(f.__name__, flush=True)
    b = (np.clip(sh, 0, 1) * 255).round().astype(np.uint8)[..., ::-1]; q = cv2.imencode(".webp", b, [cv2.IMWRITE_WEBP_QUALITY, 90])[1]; q.tofile(OUT + "content/map_shibuya/textures/cl_ground.webp"); print(len(q) // 1024, "KB"); cv2.imencode(".jpg", cv2.resize(b, None, fx=.6, fy=.6, interpolation=cv2.INTER_AREA))[1].tofile(OUT + "_shots/preview/_cl_ground.jpg")
