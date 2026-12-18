# 积云立牌 2×2 图集：R = 亮度档（高 = 受光），A = 形
import numpy as np
from PIL import Image
W, H = 1024, 512; rng = np.random.default_rng(3); out = np.zeros((H * 2, W * 2, 4), np.float32)
Y, X = np.mgrid[0:H, 0:W].astype(np.float32)
for k in range(4):
    lum = np.zeros((H, W), np.float32); al = np.zeros((H, W), np.float32)
    n = 3 + k % 2; tops = [(W * (.18 + .64 * (i + rng.uniform(.2, .8)) / n), rng.uniform(.45, .85)) for i in range(n)]
    balls = []
    for cx, hh in tops:
        for j in range(26):
            v = rng.uniform(0, 1); r = (70 - 38 * v) * rng.uniform(.7, 1.15); balls.append((cx + rng.normal(0, 1) * 130 * (1 - v * .72), H * .86 - v * H * hh * .80, r))
    for _ in range(40):
        r = rng.uniform(26, 60); balls.append((rng.uniform(.06, .94) * W, H * rng.uniform(.80, .92), r))
    balls.sort(key=lambda b: b[1])
    for cx, cy, r in balls:
        m = (X - cx) ** 2 + (Y - cy) ** 2 < r * r
        lit = (-(X - cx) * .5 - (Y - cy) * .85) / r * .5 + .5 - (cy / H - .55) * .55
        lum[m] = np.where(al[m] > 0, lum[m] * .25 + lit[m] * .75, lit[m]); al[m] = 1
    out[(k // 2) * H:(k // 2 + 1) * H, (k % 2) * W:(k % 2 + 1) * W] = np.stack([np.clip(lum, 0, 1)] * 3 + [al], -1)
Image.fromarray((out * 255).astype(np.uint8)).resize((1024, 512), Image.LANCZOS).save('../../assets/puppet_god/pg_cloud.png')
