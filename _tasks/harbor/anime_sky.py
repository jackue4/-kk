"""SCN-12 晴空云图：手绘感的白云，边缘干净，云底是浅蓝，不再是整圈压顶的灰底厚云。
  python -X utf8 anime_sky.py [--preview 目录]
输出 美术资源/03_场景与植物/涩谷晴湾/hb_air.png（2048²，4080×1016 的全景折成上下两条），由 web_small.py 出手机小图。
R = 软密度（着色器里再收成干净的边），G = 受光（1 = 白，0 = 云底浅蓝），B = 朝天的亮边。
投影和 shaders/city_harbor/cloud_chart.gdshaderinc 一致；全部是程序噪声，没有外部素材。
"""
import sys, math
from pathlib import Path
import numpy as np, cv2
from PIL import Image

GAME = Path(__file__).resolve().parents[2]
ART = GAME.parent / '美术资源/03_场景与植物/涩谷晴湾'
W, H = (2040, 508) if '--half' in __import__('sys').argv else (4080, 1016)      # --half：只用来快速看样
Q = W / 4080
ss = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))


def rays(w=W, h=H):
    """每个纹素朝哪（按着色器的投影反解），返回 x, y, z。"""
    v, u = np.indices((h, w), 'f'); u = (u + .5) / w * 2.; v = (v + .5) / h
    az = (u - .46) * math.pi; y = np.clip((1 - v) / 1.14, 0, .99); x = z = 0
    for _ in range(5):
        c = np.sqrt(np.maximum(1 - y * y, 1e-4)); x = np.sin(az) * c; z = np.cos(az) * c
        az = (u - .46 - .035 * x) * math.pi; y = np.clip((1 - v + .025 * z) / 1.14, 0, .99)
    return x, y, z


class Noise:
    def __init__(s, seed): s.r = np.random.default_rng(seed)
    def layer(s, n=256):
        t = s.r.standard_normal((n, n)).astype('f'); return np.pad(t, 4, mode='wrap')
    def __call__(s, x, y, octaves=5, gain=.5, lac=2.03):
        out = 0; a = 1; tot = 0
        for _ in range(octaves):
            t = s.layer(); ox, oy = s.r.uniform(0, 256, 2)
            out = out + a * cv2.remap(t, (np.mod(x + ox, 256) + 4).astype('f'), (np.mod(y + oy, 256) + 4).astype('f'), cv2.INTER_CUBIC); tot += a * a
            a *= gain; x = x * lac; y = y * lac
        return out / math.sqrt(tot)


def wrap_blur(a, s, sy=None):
    k = int(s * 4) + 2; b = np.pad(a, ((0, 0), (k, k)), mode='wrap'); return cv2.GaussianBlur(b, (0, 0), s, sigmaY=sy or s)[:, k:-k]


def high(x, y, z, seed):
    """高处的云：按云层平面投影，顺风拉长、边缘撕开，远处自然压扁。返回厚度（0 = 边缘）。"""
    n = Noise(seed); k = 1. / (y + .16); px, pz = x * k, z * k; a = .62
    s, t = (px * math.cos(a) + pz * math.sin(a)) * 1.5, (-px * math.sin(a) + pz * math.cos(a)) * 2.2
    wx = n(s * .9, t * .9, 4) * .50; wy = n(s * .9 + 9, t * .9, 4) * .34
    wx2 = n(s * 5. + wx, t * 5. + wy, 4, .6) * .10; wy2 = n(s * 5. + wx, t * 5. + wy, 4, .6) * .10
    body = n((s + wx + wx2) * 1.0, (t + wy + wy2) * 1.0, 8, .58)
    patch = n(s * .33 + 3, t * .33, 2)
    d = body * .50 + patch * .60 - .72
    return d * ss(.10, .26, y)


def low(x, y, z, seed):
    """天边的积云：平底、鼓包，稀疏几组，中间留出大片蓝天。"""
    r = np.random.default_rng(seed); n = Noise(seed + 1); az = np.arctan2(x, z); f = 22.
    dx = n(az * f, y * f, 5, .56) * .012; dy = n(az * f + 40, y * f, 5, .56) * .012
    d = np.full(x.shape, -1., 'f')
    groups = [(-2.72, .060, .30, .13), (-2.05, .035, .22, .07), (-1.35, .075, .36, .17), (-.72, .030, .20, .06), (-.22, .055, .26, .12), (.38, .085, .34, .16),
              (.98, .030, .22, .07), (1.46, .062, .30, .14), (2.02, .040, .24, .08), (2.58, .080, .33, .15)]
    for ga, base, rx, ry in groups:
        for j in range(26):
            a = r.uniform(-1, 1) if j else 0.; e = math.sqrt(1 - a * a); rad = ry * r.uniform(.26, .56) * (.40 + .60 * e)
            cx, cy = ga + a * rx, base + ry * e * r.uniform(.05, .72)
            for k in range(4):
                q = r.uniform(-.3, math.pi + .3); rr = rad * (1 if k == 0 else r.uniform(.3, .6)); ox = cx + (0 if k == 0 else math.cos(q) * rad * .85); oy = cy + (0 if k == 0 else math.sin(q) * rad * .85)
                j0, j1 = [int(np.clip((1 - v * 1.14) * H, 0, H)) for v in (oy + rr + .08, oy - rr - .08)]; iu = ((ox / math.pi + .46) % 2) / 2 * W; hw = int((rr * 1.25 + .24) / (2 * math.pi) * W)
                if j1 <= j0: continue
                ii = np.arange(int(iu) - hw, int(iu) + hw) % W; w = np.ix_(range(j0, j1), ii); yy = y[w]
                da = (az[w] - ox + math.pi) % (2 * math.pi) - math.pi
                s = (1 - ((da + dx[w]) / (rr * 1.25)) ** 2 - ((yy + dy[w] - oy) / rr) ** 2) * rr * 7.
                s = np.minimum(s, (yy + dy[w] * .6 - base) * 16.)
                d[w] = np.maximum(d[w], s)
    return np.maximum(d, -1)


def light(d, px, relief=1., deep_k=.5):
    """由厚度算受光：鼓包朝上的一面亮，厚处的下沿收成浅蓝。"""
    t = np.clip(d, 0, None); out = 0
    for size, w in ((.3, .35), (1., .5), (2.4, .4), (6., .3)):      # 三种大小的鼓包
        f = wrap_blur(np.tanh(t * 1.8), px * size); q = px * size
        out = out + w * (np.gradient(f, axis=0) * 1. + np.gradient(f, axis=1) * .35) * q * 3.2
    above = wrap_blur(np.clip(t, 0, 1.2), px * 1.8); above = np.roll(above, int(px * 1.5), 0); above[:int(px * 1.5)] = 0
    return np.clip(.84 + relief * out - deep_k * ss(.25, .95, above), 0, 1)


def bake():
    x, y, z = rays(); hi = high(x, y, z, 41); lo = low(x, y, z, 77)
    e = .11      # 软边半宽，着色器按 .5 收边
    a1 = np.clip(.5 + hi / (2 * e) * .5, 0, 1); a2 = np.clip(.5 + lo / (2 * .20) * .5, 0, 1)
    l1 = light(hi * 1.5, 13. * Q, 1.5, .20); l2 = light(lo * 1.1, 15. * Q, 1.25, .46)
    # 薄纱：贴着高云的一层半透明细丝
    n = Noise(5); k = 1 / (y + .16); s, t = (x * .81 + z * .58) * k, (-x * .58 + z * .81) * k
    veil = np.clip(n(s * .35, t * 2.1, 5, .55) * .30 + hi * .55 + .12, 0, 1) * .34 * ss(.12, .3, y)
    a = np.maximum(np.maximum(a1, a2), veil); front = ss(.35, .65, a2)
    l = l1 * (1 - front) + l2 * front
    l = l * .6 + .4 * (np.round(l * 4.) / 4.); l = wrap_blur(l.astype('f'), 1.6 * Q)
    d = np.maximum(hi, lo); rim = (1 - ss(.0, .22, d)) * ss(.45, .6, a) * np.clip(l * 1.2 - .1, 0, 1)
    a *= ss(0, .02, y + .012)
    return np.stack([a, l, rim], -1).astype('f'), (x, y, z)


def fold(m):
    """4080×1016 → 2048²：左右各 1020 纹素折成两条，四周各补 4 纹素。"""
    out = []
    for i in (0, 2040):
        pad = m[:, np.arange(i - 4, i + 2044) % 4080]; out.append(np.pad(pad, ((4, 4), (0, 0), (0, 0)), mode='edge'))
    return np.vstack(out)


def view(m, yaw, pitch, fov=70, w=960, h=540, sun=(.52, .66, .54)):
    """按游戏镜头看一眼：和 city_sky 晴空段同一组颜色。"""
    f = h / 2 / math.tan(math.radians(fov / 2)); j, i = np.indices((h, w), 'f'); v = np.stack([(i - w / 2) / f, (h / 2 - j) / f, np.ones_like(i)], -1); v /= np.linalg.norm(v, axis=-1, keepdims=True)
    cp, sp = math.cos(math.radians(pitch)), math.sin(math.radians(pitch)); y, z = v[..., 1] * cp + v[..., 2] * sp, v[..., 2] * cp - v[..., 1] * sp; c, s = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
    d = np.stack([v[..., 0] * c + z * s, y, z * c - v[..., 0] * s], -1); hh = d[..., 1]
    u = np.mod(np.arctan2(d[..., 0], d[..., 2]) / math.pi + .46 + .035 * d[..., 0], 2) / 2 * W; vv = np.clip(1 - np.maximum(0, hh) * 1.14 + .025 * d[..., 2], .001, .999) * H
    q = cv2.remap(np.pad(m, ((0, 0), (4, 4), (0, 0)), mode='wrap'), (u + 3.5).astype('f'), (vv - .5).astype('f'), cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)
    mix = lambda p, q, t: np.array(p) * (1 - t[..., None]) + np.array(q) * t[..., None]
    air = mix((.735, .90, .99), (.30, .635, .975), ss(-.02, .22, hh)); air = air * (1 - ss(.12, .52, hh)[..., None]) + np.array((.125, .455, .925)) * ss(.12, .52, hh)[..., None]
    air = air * (1 - ss(.45, 1., hh)[..., None]) + np.array((.07, .335, .83)) * ss(.45, 1., hh)[..., None]
    op = ss(.36, .64, q[..., 0]) * .97 + q[..., 0] * .55 * (1 - ss(.36, .64, q[..., 0])); op = op * ss(.0, .05, hh) * (1 - ss(.74, .88, hh))
    puff = mix((.655, .775, .95), (1., .998, .99), ss(.30, .86, q[..., 1])) + q[..., 2][..., None] * .04
    c = air * (1 - op[..., None]) + puff * op[..., None]; c[hh < 0] = (.5, .52, .55)
    return Image.fromarray(np.uint8(np.clip(c, 0, 1) * 255))


if __name__ == '__main__':
    m, _ = bake()
    if '--preview' in sys.argv:
        out = Path(sys.argv[sys.argv.index('--preview') + 1]); S = Image.new('RGB', (1920, 1620))
        for i, (yaw, p) in enumerate(((0, 14), (75, 14), (150, 14), (215, 14), (290, 14), (20, 38))): S.paste(view(m, yaw, p), (i % 2 * 960, i // 2 * 540))
        S.save(out / 'view.jpg', quality=90); Image.fromarray(np.uint8(np.clip(m, 0, 1) * 255)).resize((2040, 508)).save(out / 'chart.jpg', quality=90)
    if '--dry' not in sys.argv and Q == 1:
        ART.mkdir(parents=True, exist_ok=True); Image.fromarray(np.uint8(np.rint(np.clip(fold(m), 0, 1) * 255))).save(ART / 'hb_air.png'); print('hb_air.png', ART)
