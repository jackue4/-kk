"""CO-01 · 叶簇图集 content/map_shibuya/textures/co_leaf.webp（1024×512，4×2 格，原创程序绘制）：R = 明暗（0 里层 → 1 外层受光），A = 形状。
   0、1 阔叶簇 · 2、3 樱花簇 · 4 针叶 · 5 草丛 · 6 野花草丛 · 7 芦苇"""
import numpy as np, cv2
K = 4; N = 256 * K
def leaf(im, c, a, ln, w, tone):
    d = np.array([np.cos(a), np.sin(a)]); r = np.array([-d[1], d[0]]); t = np.linspace(0, 1, 9); prof = np.sin(t ** .8 * np.pi) * w; P = np.vstack([c + d * ln * t[:, None] + r * prof[:, None], (c + d * ln * t[:, None] - r * prof[:, None])[::-1]]); cv2.fillPoly(im, [np.round(P * 16).astype(np.int32)], (0, 0, float(tone), 1.0), cv2.LINE_8, 4)
def cell(kind, seed):
    r = np.random.default_rng(seed); im = np.zeros((N, N, 4), np.float32); c0 = np.array([N / 2, N / 2])
    if kind in ("leaf", "sakura"):
        n = 210 if kind == "leaf" else 190; R = N * .36
        for i in range(n):
            k = i / n; a = r.uniform(0, 2 * np.pi); d = R * np.sqrt(r.uniform(0, 1)) * (1.0 - .10 * k); p = c0 + np.array([np.cos(a), np.sin(a)]) * d + np.array([0, -k * N * .03]); up = -(p[1] - c0[1]) / R; tone = np.clip(.22 + .42 * k + .26 * up + r.uniform(-.12, .12), 0, 1)
            if kind == "leaf": leaf(im, p - np.array([np.cos(a), np.sin(a)]) * N * .05, a + r.uniform(-.9, .9) * (1 if d > R * .5 else 3.5), N * r.uniform(.10, .155), N * r.uniform(.024, .036), tone)
            else:
                s = N * r.uniform(.030, .046); b = r.uniform(0, 6.28); q = r.uniform(.6, 1)
                for j in range(5): e = b + j * 1.2566; v = np.array([np.cos(e), np.sin(e) * q]); leaf(im, p, np.arctan2(v[1], v[0]), s * 1.25 * np.linalg.norm(v), s * .50, tone)
                cv2.circle(im, tuple(np.round(p).astype(int).tolist()), max(1, int(s * .20)), (0, 0, max(0, tone - .3), 1), -1)
    elif kind == "needle":
        for i in range(190):
            k = i / 190; a = r.uniform(-.2, np.pi + .2); d = N * .30 * np.sqrt(r.uniform(0, 1)); p = np.array([N / 2 + r.uniform(-1, 1) * N * .34, N * (.20 + .42 * r.uniform(0, 1))]); ang = np.arctan2(1.0, (p[0] - N / 2) / (N * .30)) + r.uniform(-.35, .35); leaf(im, p, ang, N * r.uniform(.13, .22), N * .0105, np.clip(.75 - (p[1] / N - .2) * 1.1 + .2 * k + r.uniform(-.1, .1), 0, 1))
    else:
        n = 46 if kind != "reed" else 30
        for i in range(n):
            k = i / n; x = N / 2 + r.normal(0, .14) * N; h = N * r.uniform(.40, .82) * (1 - abs(x - N / 2) / N * .9); lean = (x - N / 2) / N * r.uniform(.5, 1.6) + r.uniform(-.2, .2); t = np.linspace(0, 1, 10); X = x + lean * h * t ** 1.8; Y = N - h * t; w = N * .011 * (1 - t) ** .7 + 1; P = np.vstack([np.stack([X - w, Y], 1), np.stack([X + w, Y], 1)[::-1]]); T = np.clip(.25 + .5 * k + r.uniform(-.1, .15), 0, 1); cv2.fillPoly(im, [np.round(P).astype(np.int32)], (0, 0, float(T), 1))
            if kind == "flower" and k > .55: q = np.array([X[-1], Y[-1]]); [leaf(im, q, j * 1.2566 + k, N * .045, N * .018, 1.0) for j in range(5)]; cv2.circle(im, (int(q[0]), int(q[1])), int(N * .012), (0, 1.0, .9, 1), -1)
    return cv2.resize(im, (256, 256), interpolation=cv2.INTER_AREA)
def main(out, prev=None):
    C = [cell("leaf", 1), cell("leaf", 2), cell("sakura", 3), cell("sakura", 4), cell("needle", 5), cell("grass", 6), cell("flower", 7), cell("reed", 8)]; im = np.vstack([np.hstack(C[:4]), np.hstack(C[4:])]); a = im[..., 3:]; rgb = im[..., :3] / np.maximum(a, .02)
    bl = cv2.GaussianBlur(im, (0, 0), 6); rgb = np.where(a > .05, rgb, bl[..., :3] / np.maximum(bl[..., 3:], .01)); o = np.concatenate([np.clip(rgb, 0, 1), a], 2); cv2.imencode(".webp", (o * 255).round().astype(np.uint8), [cv2.IMWRITE_WEBP_QUALITY, 101])[1].tofile(out)
    if prev: lo, hi = np.array([40, 110, 40.]), np.array([90, 210, 150.]); t = o[..., 2:3]; cv2.imencode(".jpg", (lo * (1 - t) + hi * t) * a + 235 * (1 - a))[1].tofile(prev)
if __name__ == "__main__":
    import os; main("content/map_shibuya/textures/co_leaf.webp", "_shots/preview/_co_leaf.jpg"); print(os.path.getsize("content/map_shibuya/textures/co_leaf.webp"))
