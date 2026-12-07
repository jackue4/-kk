"""雷神宙斯特效库的烘焙贴图（2026-12-07）。跑法：python -I _tasks/inherit/leishen_zeus/lab/v2_vfx.bake.py
出两张图到 assets/inherit/leishen_zeus/：
  lzv_noise.png  256×256 RGBA，四个通道都能无缝平铺：
      R = 四层分形噪声（一张图 4 个周期，团状）      G = 四层分形噪声（8 个周期，细一档，另一颗种子）
      B = 细胞噪声（6 个周期，1 = 胞心，0 = 胞壁）     A = 条纹噪声（横向 48 个周期、纵向 3 个周期；极坐标里当放射状光芒 / 沿带子方向的拉丝）
  lzv_smoke.png  512×512 RGB，2×2 四个烟团：
      R = 受光（上亮下暗的假体积光，0.5 = 中性）      G = 浓度（当 alpha）      B = 烟团里更实的芯（消融时最后剩下的部分）
导入时要开 mipmap（.import 里 mipmaps/generate=true）。
"""
import os
import numpy as np
from PIL import Image

OUT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "..", "assets", "inherit", "leishen_zeus"))


def fade(t):
    return t * t * t * (t * (t * 6 - 15) + 10)


def perlin(n, px, py, seed):
    """n×n 的梯度噪声，px × py 个周期，可平铺。返回约 -1..1"""
    rng = np.random.RandomState(seed)
    ang = rng.rand(py, px) * np.pi * 2
    gx, gy = np.cos(ang), np.sin(ang)
    ys, xs = np.mgrid[0:n, 0:n]
    fx = xs / n * px
    fy = ys / n * py
    x0 = np.floor(fx).astype(int)
    y0 = np.floor(fy).astype(int)
    tx = fx - x0
    ty = fy - y0
    x1 = (x0 + 1) % px
    y1 = (y0 + 1) % py
    x0 %= px
    y0 %= py

    def dot(ix, iy, dx, dy):
        return gx[iy, ix] * dx + gy[iy, ix] * dy

    n00 = dot(x0, y0, tx, ty)
    n10 = dot(x1, y0, tx - 1, ty)
    n01 = dot(x0, y1, tx, ty - 1)
    n11 = dot(x1, y1, tx - 1, ty - 1)
    u, v = fade(tx), fade(ty)
    return (n00 * (1 - u) + n10 * u) * (1 - v) + (n01 * (1 - u) + n11 * u) * v


def fbm(n, px, py, seed, octs=4, gain=0.5):
    out = np.zeros((n, n))
    amp, tot = 1.0, 0.0
    for o in range(octs):
        out += perlin(n, px * (2 ** o), py * (2 ** o), seed + o * 17) * amp
        tot += amp
        amp *= gain
    return out / tot


def norm01(a, lo=None, hi=None):
    lo = a.min() if lo is None else lo
    hi = a.max() if hi is None else hi
    return np.clip((a - lo) / (hi - lo), 0, 1)


def worley(n, cells, seed):
    rng = np.random.RandomState(seed)
    pts = (rng.rand(cells, cells, 2) + np.mgrid[0:cells, 0:cells].transpose(1, 2, 0)[..., ::-1]) / cells
    ys, xs = np.mgrid[0:n, 0:n]
    p = np.stack([xs / n, ys / n], -1)
    best = np.full((n, n), 9.0)
    for cy in range(cells):
        for cx in range(cells):
            q = pts[cy, cx]
            for oy in (-1, 0, 1):
                for ox in (-1, 0, 1):
                    d = p - (q + np.array([ox, oy]))
                    # 只有边上的胞要绕回去
                    if (ox and 0 < cx < cells - 1) or (oy and 0 < cy < cells - 1):
                        continue
                    best = np.minimum(best, np.sqrt((d ** 2).sum(-1)))
    return 1.0 - norm01(best * cells, 0.0, 0.9)


def bake_noise():
    n = 256
    r = norm01(fbm(n, 4, 4, 11), -0.55, 0.55)
    g = norm01(fbm(n, 8, 8, 53), -0.5, 0.5)
    b = worley(n, 6, 7)
    a = norm01(fbm(n, 48, 3, 91, octs=3, gain=0.6), -0.5, 0.5)
    img = np.stack([r, g, b, a], -1)
    Image.fromarray((img * 255 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(OUT, "lzv_noise.png"))


def puff(n, seed):
    """一个烟团：径向衰减 × 被扭过的分形噪声 → 一坨一坨的；再按浓度的梯度打一个从上往下的光"""
    ys, xs = np.mgrid[0:n, 0:n]
    u = (xs + 0.5) / n * 2 - 1
    v = (ys + 0.5) / n * 2 - 1
    big = 4 * n
    # 扭曲场（取自一张大的可平铺噪声的一角，不要求烟团自己平铺）
    wx = fbm(n, 3, 3, seed + 1, octs=3)
    wy = fbm(n, 3, 3, seed + 2, octs=3)
    uu = u + wx * 0.55
    vv = v + wy * 0.55
    rr = np.sqrt(uu * uu + vv * vv)
    base = np.clip(1.0 - rr / 0.86, 0, 1)
    base = base * base * (3 - 2 * base)
    det = norm01(fbm(n, 5, 5, seed + 3, octs=4), -0.45, 0.45)
    lob = norm01(fbm(n, 2, 2, seed + 4, octs=2), -0.5, 0.5)
    dens = np.clip(base * (0.5 + 0.7 * det) * (0.6 + 0.6 * lob) * 1.05, 0, 1)
    # 圆形包络，保证边上一定是 0（不然面片的方边会露出来）
    r0 = np.sqrt(u * u + v * v)
    env = np.clip((1.0 - r0) / 0.22, 0, 1)
    env = env * env * (3 - 2 * env)
    dens *= env
    dens = dens ** 1.25
    import cv2
    dens = cv2.GaussianBlur(dens, (0, 0), 1.6)
    # 假体积光：把浓度当高度场，光从上方偏左来
    h = dens * 0.5 + base * 0.7
    h = cv2.GaussianBlur(h, (0, 0), 3.0)
    gy, gx = np.gradient(h)
    gx *= n * 0.11
    gy *= n * 0.11
    nz = 1.0 / np.sqrt(gx * gx + gy * gy + 1.0)
    nx, ny = -gx * nz, -gy * nz
    lx, ly, lz = -0.35, -0.75, 0.56
    lit = np.clip(nx * lx + ny * ly + nz * lz, -1, 1)
    lit = 0.5 + 0.5 * lit
    # 上亮下暗的大趋势
    lit = np.clip(0.5 + (lit - 0.5) * 1.5 - v * 0.16, 0, 1)
    core = np.clip((dens - 0.35) / 0.5, 0, 1)
    return np.stack([lit, dens, core], -1)


def bake_smoke():
    n = 256
    sheet = np.zeros((n * 2, n * 2, 3))
    for i, sd in enumerate((101, 233, 377, 541)):
        sheet[(i // 2) * n:(i // 2 + 1) * n, (i % 2) * n:(i % 2 + 1) * n] = puff(n, sd)
    Image.fromarray((sheet * 255 + 0.5).astype(np.uint8), "RGB").save(os.path.join(OUT, "lzv_smoke.png"))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    bake_noise()
    bake_smoke()
    print("baked ->", OUT)
