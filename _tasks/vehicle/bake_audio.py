"""VH-01 · 载具声音（全部程序合成，没有外部素材）：python -I _tasks/vehicle/bake_audio.py → assets/audio/vehicle/*.wav
循环音都用首尾相接的整圈算（频域卷积、整数个周期），接头听不出来。"""
import numpy as np, wave, os
R = 32000
OUT = os.path.dirname(os.path.abspath(__file__)).replace("\\", "/") + "/../../assets/audio/vehicle/"
rng = np.random.default_rng(7)


def save(nm, x, peak=0.82):
    x = x - x.mean(); x = x / (np.abs(x).max() + 1e-9) * peak
    with wave.open(OUT + nm + ".wav", "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(R); w.writeframes((x * 32767).astype("<i2").tobytes())
    print(nm, round(len(x) / R, 2), "秒  响度", round(20 * np.log10(np.sqrt((x ** 2).mean())), 1), "dB")


def band(x, f0, f1, soft=0.35):
    """整圈频域带通（软边）"""
    F = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / R) + 1e-6
    a = 1 / (1 + np.exp(-(np.log(f / f0)) / soft * 4)); b = 1 / (1 + np.exp((np.log(f / f1)) / soft * 4))
    return np.fft.irfft(F * a * b, len(x))


def cconv(x, h):
    n = len(x); k = np.zeros(n); m = min(len(h), n); k[:m] = h[:m]
    return np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(k), n)


def slow(n, hz):
    """首尾相接的慢速随机起伏（−1~1）"""
    k = max(int(hz * n / R), 2); F = np.zeros(n // 2 + 1, complex); F[1:k + 1] = rng.normal(size=k) + 1j * rng.normal(size=k)
    y = np.fft.irfft(F, n); return y / np.abs(y).max()


def exhaust(modes, noise=0.25, ln=0.16):
    """一下点火在排气管里的响：几个衰减共振 + 一小段气流沙声"""
    t = np.arange(int(R * ln)) / R; h = np.zeros(len(t))
    for f, d, a in modes: h += a * np.sin(2 * np.pi * f * t + rng.uniform(0, 1)) * np.exp(-t * d)
    n = rng.normal(size=len(t)); n = band(n, 250, 3800); n /= np.abs(n).max()
    return h + noise * n * np.exp(-t * 70)


def engine(rpm, sec, modes, drive, rough, noise, hiss, cyl=8):
    """整数个工作循环（2 圈）的引擎声。每个缸的劲不一样大 → 低半阶的「突突」就出来了"""
    cyc = max(int(round(sec * rpm / 120.0)), 4); n = int(round(cyc * 120.0 / rpm * R)); x = np.zeros(n)
    amp = 1 + rough * np.array([.9, -.5, .35, -.8, .6, -.25, .75, -.6, .2, -.4][:cyl]); off = np.array([0, .035, -.03, .02, -.04, .03, -.015, .03, .01, -.02][:cyl]) * rough
    for c in range(cyc):
        for k in range(cyl):
            p = (c + (k + off[k]) / cyl) / cyc * n + rng.normal() * 0.6; i = int(np.floor(p)); f = p - i; a = amp[k] * (1 + rng.normal() * .05)
            x[i % n] += a * (1 - f); x[(i + 1) % n] += a * f
    y = cconv(x, exhaust(modes, noise)); y /= np.abs(y).max()
    env = cconv(x, np.exp(-np.arange(int(R * .02)) / R * 160)); env /= env.max()
    y = np.tanh(y * drive) + hiss * band(rng.normal(size=n), 900, 6500) * (0.35 + 0.65 * env) * .35
    y = np.tanh(band(y, 48, 7800) * 1.1); return y, cyc * 120.0 / n * R


def loops():
    # 四台引擎：流星 = 十缸高转、顺滑尖亮；战狼 = 大排量八缸、突突地不齐；喵喵 = 小四缸、薄而吵；狂野 = 六缸柴油味、低沉带敲击
    E = {"meteor": (10, ((1800, 1.5, .22, 2.0, .20, .16, ((88, 24, .9), (176, 30, 1), (320, 40, .7), (700, 60, .35), (1500, 90, .16))), (4600, 1.2, .14, 2.7, .22, .22, ((130, 40, .6), (270, 46, 1), (520, 54, .9), (980, 70, .55), (1900, 100, .26))), (8400, 1.0, .09, 3.3, .20, .28, ((190, 60, .35), (430, 64, .8), (860, 72, 1), (1600, 90, .8), (2900, 120, .4), (4300, 160, .18))))),
         "wolf": (8, ((1100, 1.9, .95, 2.2, .26, .14, ((44, 13, 1.1), (82, 17, 1), (150, 24, .7), (310, 40, .35), (760, 70, .14))), (2900, 1.4, .70, 2.9, .28, .20, ((62, 20, 1), (124, 26, 1.05), (236, 36, .8), (470, 52, .45), (1000, 80, .2))), (5200, 1.2, .50, 3.4, .28, .26, ((92, 32, .9), (190, 40, 1), (380, 52, .85), (740, 70, .5), (1500, 100, .24))))),
         "cat": (4, ((1700, 1.5, .28, 1.5, .16, .22, ((160, 44, .9), (330, 52, 1), (640, 66, .5), (1300, 90, .2))), (4200, 1.2, .18, 2.0, .18, .28, ((240, 60, .7), (500, 66, 1), (980, 80, .7), (1900, 110, .32))), (7200, 1.0, .12, 2.4, .18, .34, ((330, 76, .5), (720, 80, 1), (1400, 96, .8), (2700, 130, .4))))),
         "wild": (6, ((900, 2.2, .60, 2.0, .55, .24, ((38, 14, 1), (74, 18, 1.1), (140, 26, .6), (900, 120, .30), (2200, 160, .16))), (2200, 1.6, .45, 2.6, .50, .28, ((54, 22, 1), (108, 28, 1), (210, 38, .7), (430, 56, .35), (1500, 130, .22))), (3900, 1.3, .32, 3.0, .42, .32, ((80, 32, .9), (165, 40, 1), (330, 52, .7), (660, 74, .4), (1900, 130, .24)))))}
    for nm, (cyl, rows) in E.items():
        for q, (rpm, sec, rough, drive, noise, hiss, modes) in zip(("low", "mid", "high"), rows): save(f"eng_{nm}_{q}", engine(rpm, sec, list(modes), drive, rough, noise, hiss, cyl)[0])
    # 胎叫：三条互相打架的尖音，频率一直在抖，压在橡胶的沙声里
    n = int(R * 1.9); t = np.arange(n) / R; y = np.zeros(n)
    for f, a in ((742, 1.0), (931, .7), (1178, .42)):
        f = round(f * n / R) * R / n; ph = np.cumsum(1 + .035 * slow(n, 9) + .012 * slow(n, 45)); ph *= round(ph[-1] * f / R) / (ph[-1] * f / R) * f / R
        s = np.sin(2 * np.pi * ph) + .42 * np.sin(4 * np.pi * ph) + .16 * np.sin(6 * np.pi * ph); y += a * s * (0.55 + .45 * slow(n, 14))
    rub = band(rng.normal(size=n), 500, 2600); rub /= np.abs(rub).max(); save("skid", np.tanh(y * .55) * .55 + rub * .75 * (0.75 + .25 * slow(n, 24)), .7)
    # 氮气：喷射的嘶 + 胸口的低吼
    n = int(R * 1.7); h = band(rng.normal(size=n), 1600, 9000); h /= h.std(); l = band(rng.normal(size=n), 55, 210, .25); l /= l.std(); m = band(rng.normal(size=n), 380, 1100); m /= m.std()
    save("nitro", np.tanh(l * .75) * .9 + h * .16 * (1 + .25 * slow(n, 30)) + m * .20 * (1 + .4 * slow(n, 12)))
    n = int(R * 3.2); w = band(rng.normal(size=n), 160, 780, .5); w /= w.std(); w2 = band(rng.normal(size=n), 1500, 5200, .5); w2 /= w2.std(); save("wind", w * (0.8 + .35 * slow(n, 2.5)) + w2 * .18 * (0.7 + .5 * slow(n, 4)), .7)
    n = int(R * 1.3); g = np.zeros(n); src = rng.normal(size=n) * (rng.random(n) < .03)
    for f, d, a in ((410, 60, .7), (980, 70, .9), (1730, 80, 1), (2650, 90, .7), (4100, 120, .4)): q = np.arange(int(R * .1)) / R; g += a * cconv(src, np.sin(2 * np.pi * f * q) * np.exp(-q * d))
    g /= g.std(); s = band(rng.normal(size=n), 300, 2200); s /= s.std(); save("scrape", np.tanh(g * .6) + s * .35 * (.8 + .3 * slow(n, 20)), .7)


def env(n, a, d):
    t = np.arange(n) / R; return np.clip(t / a, 0, 1) * np.exp(-np.clip(t - a, 0, None) * d)


def oneshots():
    def ns(n, f0, f1): x = band(rng.normal(size=n), f0, f1); return x / x.std()
    # 黄氮点火：抽一口气 → 砰 → 一道呼啸
    n = int(R * 1.25); t = np.arange(n) / R; k = np.clip(t - .05, 0, None)
    boom = np.sin(2 * np.pi * (42 * k + 70 * (1 - np.exp(-k * 14)) / 14)) * np.exp(-k * 6.5) * (t > .05); z = ns(n, 500, 7000); sw = np.zeros(n)
    for i in range(6): f = 500 * 1.7 ** i; sw += ns(n, f, f * 1.8) * np.exp(-((t - .10 - .085 * i) / .10) ** 2) * (.5 if i else .3)
    save("burst", np.tanh(boom * 2.2) * 1.0 + z * np.exp(-k * 26) * (t > .05) * .38 + sw * .30 + ns(n, 1500, 6000) * np.clip(t / .05, 0, 1) ** 3 * (t < .05) * .22)
    # 蓝氮开阀
    n = int(R * .55); t = np.arange(n) / R; save("nitro_on", ns(n, 1800, 9500) * env(n, .012, 9) * .5 + np.tanh(np.sin(2 * np.pi * (55 * t + 2.2 * (1 - np.exp(-t * 18)))) * 1.6) * np.exp(-t * 9) * .7)
    # 涡轮泄压：嘶 → 几下颤
    n = int(R * .42); t = np.arange(n) / R; fl = .5 + .5 * np.sin(2 * np.pi * (34 * t - 22 * t * t)); save("blowoff", ns(n, 1400, 7000) * env(n, .006, 9) * (0.35 + .65 * fl) + ns(n, 500, 1500) * env(n, .004, 16) * .3, .6)
    # 回火
    n = int(R * .26); t = np.arange(n) / R; save("pop", np.tanh(ns(n, 90, 1800) * np.exp(-t * 34) * 1.5) + np.sin(2 * np.pi * 85 * t) * np.exp(-t * 24) * .9 + .45 * np.roll(np.tanh(ns(n, 200, 2500) * np.exp(-t * 60)), int(R * .07)) * (t > .07))
    # 换挡：咔 + 一顿
    n = int(R * .16); t = np.arange(n) / R; save("shift", ns(n, 700, 4200) * np.exp(-t * 95) * .7 + np.sin(2 * np.pi * 130 * t) * np.exp(-t * 46) * .8, .6)
    # 撞：闷的一下 + 钣金 + 碎玻璃
    for nm, big in (("crash", 1.0), ("bump", 0.0)):
        n = int(R * (1.15 if big else .42)); t = np.arange(n) / R; y = np.tanh(np.sin(2 * np.pi * (48 + 20 * (1 - big)) * t + 3 * np.exp(-t * 30)) * np.exp(-t * (8 if big else 18)) * 2.4) * .9 + ns(n, 120, 2600) * np.exp(-t * (15 if big else 34)) * .55
        for f in (214, 337, 521, 788, 1130, 1675, 2410): y += np.sin(2 * np.pi * f * (1 + rng.normal() * .02) * t + rng.uniform(0, 6)) * np.exp(-t * rng.uniform(9, 22)) * rng.uniform(.08, .22) * (.6 + .6 * big)
        if big:
            for i in range(26): s = int(R * rng.uniform(.05, .7)); m = n - s; q = np.arange(m) / R; y[s:] += np.sin(2 * np.pi * rng.uniform(2600, 7200) * q) * np.exp(-q * rng.uniform(30, 70)) * rng.uniform(.04, .13)
        save(nm, y)
    # 打火 + 轰一脚：变转速的点火脉冲直接卷
    n = int(R * 1.5); t = np.arange(n) / R; rpm = np.where(t < .28, 260, 260 + 5200 * np.clip((t - .28) / .26, 0, 1) ** .7 * np.exp(-np.clip(t - .62, 0, None) * 1.9) + 700 * np.clip((t - .28) / .2, 0, 1)); ph = np.cumsum(rpm / 120 * 8 / R); x = np.zeros(n); j = np.flatnonzero(np.diff(np.floor(ph)) > 0); x[j] = 1 + .4 * np.sin(np.arange(len(j)) * 2.1) * (1 + 0 * j)
    e = np.convolve(x, exhaust([(80, 28, .9), (170, 34, 1), (300, 44, .7), (620, 60, .4), (1300, 90, .2)], .25))[:n]; e /= np.abs(e).max(); st = np.sin(2 * np.pi * 480 * t) * .10 * (t < .26) * (.6 + .4 * np.sin(2 * np.pi * 11 * t)); save("start", (np.tanh(e * 2.6) + st) * np.clip((1.5 - t) / .35, 0, 1))
    # 档位满了：叮
    n = int(R * .5); t = np.arange(n) / R; save("tier", sum(np.sin(2 * np.pi * f * t) * np.exp(-t * d) * a for f, d, a in ((1318, 9, .6), (1976, 11, .5), (2637, 15, .3), (3951, 24, .12))) * np.clip(t / .004, 0, 1), .5)
    # 喇叭
    n = int(R * .5); t = np.arange(n) / R; save("horn", np.tanh(sum(np.sin(2 * np.pi * f * k * t) * a / k for f in (415, 523) for k, a in ((1, 1), (2, .7), (3, .5), (5, .3))) * .7) * np.clip(t / .012, 0, 1) * np.clip((.5 - t) / .06, 0, 1), .55)


loops(); oneshots()
