"""NovaFx 特效底层用的噪声贴图（全部四方连续、程序生成，不用外部素材）。
用法（在 游戏源码/ 下）：python -I -X utf8 _tasks/nova_fx/bake_tex.py
输出 assets/nova_fx/nv_noise_a.png、nv_noise_b.png（512 × 512 RGBA），以及给人看的分通道预览 _shots/preview/nv_tex_*.jpg。

nv_noise_a（「形」）：
  R 软云       —— 4 层柏林噪声，大块明暗，拿来做体积 / 整体起伏
  G 细胞       —— Worley F1 反相（胞心亮、胞缘暗），拿来做火团的鼓包、熔岩胞
  B 丝絮       —— 域扭曲过的脊状噪声（细亮丝 + 大片暗），能量丝 / 火舌的筋 / 吸积丝
  A 细颗粒     —— 高频柏林，溶解边缘的碎碴
nv_noise_b（「流」）：
  R 长条纹     —— 沿 U 方向拉很长的脊状条纹，光炮 / 拖尾 / 速度线
  G 火舌       —— 沿 V 方向拉长、带分叉的火舌纹，火墙 / 火柱 / 喷流
  B 裂纹       —— Worley F2 − F1（细亮缝），地裂 / 熔岩缝 / 能量脉络
  A 星点       —— 稀疏的小亮点（大小不一），闪粉 / 火星 / 星尘
"""
import os
import sys
import numpy as np
from PIL import Image

N = 512
rng = np.random.default_rng(20261214)


def perlin(fx, fy, seed, n=N):
    """周期柏林噪声：横向 fx 个周期、纵向 fy 个周期，返回 -1~1 左右。"""
    r = np.random.default_rng(seed)
    ang = r.uniform(0, 2 * np.pi, (fy, fx))
    gx, gy = np.cos(ang), np.sin(ang)
    ys, xs = np.mgrid[0:n, 0:n].astype(np.float64)
    x = xs / n * fx
    y = ys / n * fy
    return _perlin_at(x, y, gx, gy, fx, fy)


def _perlin_at(x, y, gx, gy, fx, fy):
    x0 = np.floor(x).astype(int)
    y0 = np.floor(y).astype(int)
    tx = x - x0
    ty = y - y0
    x0 %= fx
    y0 %= fy
    x1 = (x0 + 1) % fx
    y1 = (y0 + 1) % fy

    def dot(ix, iy, dx, dy):
        return gx[iy, ix] * dx + gy[iy, ix] * dy

    n00 = dot(x0, y0, tx, ty)
    n10 = dot(x1, y0, tx - 1, ty)
    n01 = dot(x0, y1, tx, ty - 1)
    n11 = dot(x1, y1, tx - 1, ty - 1)
    u = tx * tx * tx * (tx * (tx * 6 - 15) + 10)
    v = ty * ty * ty * (ty * (ty * 6 - 15) + 10)
    return (n00 * (1 - u) + n10 * u) * (1 - v) + (n01 * (1 - u) + n11 * u) * v


def perlin_warp(fx, fy, seed, wx, wy, n=N):
    """采样坐标先按 (wx, wy)（单位：一张图 = 1）挪一下再查柏林噪声 —— 域扭曲，还是四方连续（扭曲场本身连续）。"""
    r = np.random.default_rng(seed)
    ang = r.uniform(0, 2 * np.pi, (fy, fx))
    gx, gy = np.cos(ang), np.sin(ang)
    ys, xs = np.mgrid[0:n, 0:n].astype(np.float64)
    x = (xs / n + wx) * fx
    y = (ys / n + wy) * fy
    return _perlin_at(x, y, gx, gy, fx, fy)


def fbm(fx, fy, seed, octs=4, gain=0.5, warp=None):
    out = np.zeros((N, N))
    amp = 1.0
    tot = 0.0
    for o in range(octs):
        m = 2 ** o
        if warp is None:
            out += perlin(fx * m, fy * m, seed + o * 17) * amp
        else:
            out += perlin_warp(fx * m, fy * m, seed + o * 17, warp[0], warp[1]) * amp
        tot += amp
        amp *= gain
    return out / tot


def ridged(fx, fy, seed, octs=4, gain=0.5, warp=None, sharp=2.0):
    out = np.zeros((N, N))
    amp = 1.0
    tot = 0.0
    for o in range(octs):
        m = 2 ** o
        if warp is None:
            p = perlin(fx * m, fy * m, seed + o * 31)
        else:
            p = perlin_warp(fx * m, fy * m, seed + o * 31, warp[0], warp[1])
        r = 1.0 - np.abs(p) * 1.9
        r = np.clip(r, 0, 1) ** sharp
        out += r * amp
        tot += amp
        amp *= gain
    return out / tot


def worley(cells, seed, warp=None, n=N):
    """周期 Worley：返回 (F1, F2)，单位 = 一个格子。"""
    r = np.random.default_rng(seed)
    pts = r.uniform(0, 1, (cells, cells, 2))
    ys, xs = np.mgrid[0:n, 0:n].astype(np.float64)
    x = xs / n
    y = ys / n
    if warp is not None:
        x = x + warp[0]
        y = y + warp[1]
    x = x * cells
    y = y * cells
    cx = np.floor(x).astype(int)
    cy = np.floor(y).astype(int)
    f1 = np.full((n, n), 9.0)
    f2 = np.full((n, n), 9.0)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            ix = (cx + dx) % cells
            iy = (cy + dy) % cells
            px = (cx + dx) + pts[iy, ix, 0]
            py = (cy + dy) + pts[iy, ix, 1]
            d = np.sqrt((x - px) ** 2 + (y - py) ** 2)
            nf1 = np.minimum(f1, d)
            f2 = np.minimum(np.maximum(f1, d), f2)
            f1 = nf1
    return f1, f2


def norm01(a, lo=None, hi=None):
    lo = np.percentile(a, 0.5) if lo is None else lo
    hi = np.percentile(a, 99.5) if hi is None else hi
    return np.clip((a - lo) / max(hi - lo, 1e-6), 0, 1)


def sparkle(count, seed, rmin=0.6, rmax=2.6):
    """稀疏亮点：周期地撒 count 个高斯点（半径像素 rmin~rmax），少数几个带十字星芒。"""
    r = np.random.default_rng(seed)
    out = np.zeros((N, N))
    ys, xs = np.mgrid[0:N, 0:N].astype(np.float64)
    for _ in range(count):
        px, py = r.uniform(0, N, 2)
        rad = rmin + (rmax - rmin) * r.uniform() ** 2.2
        amp = 0.45 + 0.55 * r.uniform()
        dx = np.abs(xs - px)
        dx = np.minimum(dx, N - dx)
        dy = np.abs(ys - py)
        dy = np.minimum(dy, N - dy)
        m = (dx < rad * 7) & (dy < rad * 7)
        d2 = dx[m] ** 2 + dy[m] ** 2
        g = np.exp(-d2 / (rad * rad)) * amp
        if rad > 1.9:
            # 十字星芒
            g = g + (np.exp(-dy[m] ** 2 / 0.5) * np.exp(-dx[m] / (rad * 2.2)) + np.exp(-dx[m] ** 2 / 0.5) * np.exp(-dy[m] / (rad * 2.2))) * amp * 0.7
        out[m] = np.maximum(out[m], g)
    return np.clip(out, 0, 1)


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    proj = os.path.normpath(os.path.join(here, "..", ".."))
    out_dir = os.path.join(proj, "assets", "nova_fx")
    prev_dir = os.path.join(proj, "_shots", "preview")
    os.makedirs(out_dir, exist_ok=True)
    os.makedirs(prev_dir, exist_ok=True)

    # 公用的扭曲场（低频，连续）
    w1x = fbm(3, 3, 101, 3) * 0.10
    w1y = fbm(3, 3, 202, 3) * 0.10
    w2x = fbm(5, 5, 303, 3) * 0.05
    w2y = fbm(5, 5, 404, 3) * 0.05

    # ---------- A：形 ----------
    a_r = norm01(fbm(4, 4, 11, 5, 0.52, warp=(w2x, w2y)))
    f1, f2 = worley(7, 21, warp=(w2x * 0.8, w2y * 0.8))
    a_g = norm01(1.0 - f1, 0.05, 1.0) ** 1.25
    a_b = ridged(5, 5, 31, 4, 0.55, warp=(w1x, w1y), sharp=3.2)
    a_b = norm01(a_b, np.percentile(a_b, 8), np.percentile(a_b, 99.7)) ** 1.35
    a_a = norm01(fbm(14, 14, 41, 4, 0.6))

    # ---------- B：流 ----------
    # 长条纹：横向 2 个周期、纵向 20 个 → 一道道沿 U 的条；再乘一层低频让条有长有短、有断
    st = ridged(2, 20, 51, 3, 0.6, warp=(w2x * 0.4, w2y * 0.25), sharp=2.6)
    brk = norm01(fbm(3, 9, 52, 3))
    b_r = norm01(st * (0.35 + 0.9 * brk), None, None) ** 1.1
    # 火舌：纵向拉长（横 9 纵 2），强扭曲出分叉；越往上（v 小）不管，方向由着色器的滚动决定
    fl = ridged(9, 2, 61, 4, 0.55, warp=(w1x * 0.9, w1y * 0.5), sharp=1.7)
    fl2 = fbm(6, 2, 62, 4, 0.55, warp=(w1x * 0.6, w1y * 0.3))
    b_g = norm01(fl * 0.75 + norm01(fl2) * 0.45)
    # 裂纹：F2 − F1 小的地方 = 胞缘 = 缝
    f1c, f2c = worley(6, 71, warp=(w2x * 1.2, w2y * 1.2))
    edge = f2c - f1c
    b_b = np.clip(1.0 - edge / 0.16, 0, 1) ** 2.2
    f1d, f2d = worley(15, 72, warp=(w2x, w2y))
    b_b = np.clip(b_b + np.clip(1.0 - (f2d - f1d) / 0.12, 0, 1) ** 3.0 * 0.38, 0, 1)
    b_a = sparkle(520, 81)

    def save(name, chans):
        arr = np.stack([np.round(c * 255).astype(np.uint8) for c in chans], axis=-1)
        Image.fromarray(arr, "RGBA").save(os.path.join(out_dir, name), optimize=True)
        # 预览：四个通道横着排开（各自平铺 1 × 1，缩到 384）
        tiles = [Image.fromarray(np.round(c * 255).astype(np.uint8), "L").resize((384, 384)) for c in chans]
        sheet = Image.new("L", (384 * 4 + 12, 384), 40)
        for i, t in enumerate(tiles):
            sheet.paste(t, (i * 388, 0))
        sheet.save(os.path.join(prev_dir, name.replace(".png", ".jpg").replace("nv_noise", "nv_tex")), quality=88)

    save("nv_noise_a.png", [a_r, a_g, a_b, a_a])
    save("nv_noise_b.png", [b_r, b_g, b_b, b_a])
    print("ok", out_dir)


if __name__ == "__main__":
    sys.exit(main())
