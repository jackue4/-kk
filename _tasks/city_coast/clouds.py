"""积云带（天空贴图）：2048×512，横向一圈 360°（无缝），竖向 仰角 0 → 34°。R = 明暗（0 云底 → 1 受光顶），G = 覆盖。硬边、扇贝形，赛璐璐三档在着色器里切。"""
import numpy as np, cv2
def main(out, prev=None):
    W, H, K = 2048, 512, 2; w, h = W * K, H * K; r = np.random.default_rng(17); A = np.zeros((h, w), np.float32); S = np.zeros((h, w), np.float32)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    def puff(cx, cy, rad, sq=1.0, cut=99999):
        x0, x1 = int(cx - rad - 2), int(cx + rad + 3); y0, y1 = max(0, int(cy - rad * sq - 2)), min(h, cut, int(cy + rad * sq + 3)); X = np.arange(x0, x1); Y = np.arange(y0, y1)
        if len(Y) < 2: return
        gx, gy = np.meshgrid((X - cx) / rad, (Y - cy) / (rad * sq)); d = np.hypot(gx, gy); m = d < 1; z = np.sqrt(np.clip(1 - d * d, 0, 1)); lit = np.clip((-gx * .45 - gy * .80 + z * .42) * .62 + .42, 0, 1); ix = X % w
        for k in range(len(Y)): a = m[k]; A[Y[k], ix[a]] = 1; S[Y[k], ix[a]] = lit[k][a]
    def cloud(cx, base, wid, hei):
        n = int(26 + wid / 14); P = []; cut = int(base + hei * .05)
        for i in range(n):
            t = r.uniform(-1, 1); prof = (1 - abs(t) ** 1.7) * (.72 + .28 * np.sin(t * 5 + cx)); y = r.uniform(0, 1) ** .8 * prof; rad = (hei * .30) * (1.05 - .55 * y) * r.uniform(.65, 1.1) * (.55 + .45 * prof); P.append((cx + t * wid, base - y * hei * .86 - rad * .25, rad))
        P.sort(key=lambda q: q[1])      # 高处的在后，低处的压在前
        for q in P: puff(*q, .92, cut)
        for k in range(int(wid / 12)): puff(cx + r.uniform(-1, 1) * wid * 1.04, base + r.uniform(-4, 5) * K, r.uniform(.07, .13) * hei, .55, cut)
    # 远处一排矮云 → 几座高耸的积雨云 → 零散小朵
    for i in range(22): cloud(i / 22 * w + r.uniform(-60, 60), h * r.uniform(.93, .965), r.uniform(90, 190) * K / 1.4, r.uniform(34, 78) * K)
    for cx, wid, hei in ((.07, 300, 250), (.30, 360, 330), (.56, 260, 210), (.78, 400, 300)): cloud(cx * w, h * .93, wid * K / 1.5, hei * K / 1.25)
    for i in range(9): cloud(r.uniform(0, w), h * r.uniform(.28, .62), r.uniform(50, 120) * K, r.uniform(22, 46) * K)
    # 云底：每朵下缘压暗
    S = cv2.GaussianBlur(S, (0, 0), 1.4); a = cv2.resize(A, (W, H), interpolation=cv2.INTER_AREA); s = cv2.resize(S, (W, H), interpolation=cv2.INTER_AREA); dt = cv2.distanceTransform((1 - (np.roll(a, -10, 0) > .5) * 1).astype(np.uint8), cv2.DIST_L2, 3)
    img = np.stack([0 * a, a, s], 2); cv2.imencode(".webp", (img * 255).round().astype(np.uint8), [cv2.IMWRITE_WEBP_QUALITY, 92])[1].tofile(out)
    if prev: c = np.where(s[..., None] > .62, (255, 252, 250), np.where(s[..., None] > .40, (250, 226, 205), (236, 196, 172))); sky = np.linspace(0, 1, H)[:, None, None] * np.array((252, 226, 170)) + np.linspace(1, 0, H)[:, None, None] * np.array((232, 140, 44)); cv2.imencode(".jpg", c * a[..., None] + sky * (1 - a[..., None]))[1].tofile(prev)
if __name__ == "__main__":
    p = __file__.replace("\\", "/").rsplit("/", 1)[0] + "/../../"; main(p + "content/map_shibuya/textures/co_clouds.webp", p + "_shots/preview/_co_clouds.jpg")
