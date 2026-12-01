"""法诀斗法的音效（程序合成，numpy；生成服务连不上时的做法）。
用法：python -I _tasks/fajue/audio/make_sfx.py   → assets/audio/sfx/fajue/*.wav（22050 Hz 单声道 16 位）
每条都是「起音瞬态 + 共鸣体 + 尾巴」三层：
  fj_clash       两剑相撞：一声尖锐的铮（非谐泛音、略带拍频），短促
  fj_clash_big   重的撞上：低一点的铮 + 一记闷的冲击 + 长一点的余韵
  fj_ice_clash   冰撞上：玻璃般的脆裂（几十个小咔嚓）+ 高处的叮
  fj_parry       弹反：一声清亮的「叮——」往上滑，带一口倒吸的风
  fj_block       挡下：护体上一记闷响 + 短的金属声
  fj_cut         驻阵斩下一道弹幕：快速的「嚓」
  fj_warn        天降预警：低沉往上提的嗡 + 远处的风，0.7 秒
"""
import os, wave
import numpy as np

SR = 22050
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "assets", "audio", "sfx", "fajue")
rng = np.random.default_rng(7)


def t_of(dur):
    return np.arange(int(dur * SR)) / SR


def lowpass(x, fc):
    a = np.exp(-2 * np.pi * fc / SR)
    y = np.empty_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc = (1 - a) * v + a * acc
        y[i] = acc
    return y


def highpass(x, fc):
    return x - lowpass(x, fc)


def partials(t, f0, ratios, decays, amps, detune=0.0):
    s = np.zeros_like(t)
    for r, d, a in zip(ratios, decays, amps):
        f = f0 * r
        ph = rng.uniform(0, 2 * np.pi)
        s += a * np.sin(2 * np.pi * f * t + ph) * np.exp(-t * d)
        if detune:
            s += a * 0.5 * np.sin(2 * np.pi * f * (1 + detune) * t + ph * 1.7) * np.exp(-t * d * 1.1)
    return s


def env_attack(t, a=0.002):
    return np.clip(t / a, 0, 1)


def norm(x, peak=0.89):
    m = np.max(np.abs(x)) or 1.0
    return x / m * peak


def save(name, x):
    os.makedirs(OUT, exist_ok=True)
    x = norm(x)
    fade = int(0.01 * SR)
    x[-fade:] *= np.linspace(1, 0, fade)
    pcm = (np.clip(x, -1, 1) * 32000).astype(np.int16)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    print(name, "%.2fs" % (len(x) / SR))


# ---- 两剑相撞
t = t_of(0.55)
ring = partials(t, 1480, [1.0, 2.31, 3.17, 4.62, 6.05], [9, 11, 15, 20, 26], [1.0, 0.7, 0.5, 0.35, 0.22], detune=0.004)
click = highpass(rng.standard_normal(len(t)), 2500) * np.exp(-t * 180) * 1.6
scrape = highpass(rng.standard_normal(len(t)), 4000) * np.exp(-t * 30) * 0.25
save("fj_clash", (ring + click + scrape) * env_attack(t))

# ---- 重撞
t = t_of(1.0)
ring = partials(t, 720, [1.0, 2.13, 2.94, 4.07, 5.33], [5, 6.5, 8, 11, 15], [1.0, 0.75, 0.55, 0.4, 0.25], detune=0.006)
boom = np.sin(2 * np.pi * (90 * t - 20 * t * t)) * np.exp(-t * 9) * 1.4
click = lowpass(rng.standard_normal(len(t)), 3000) * np.exp(-t * 60) * 1.2
save("fj_clash_big", (ring * 0.8 + boom + click) * env_attack(t, 0.003))

# ---- 冰撞上：一串小咔嚓 + 高处的叮
t = t_of(0.7)
crk = np.zeros_like(t)
for k in range(46):
    at = rng.uniform(0, 0.28) ** 1.6
    i0 = int(at * SR)
    n = int(rng.uniform(0.002, 0.008) * SR)
    seg = rng.standard_normal(n) * np.exp(-np.arange(n) / (n * 0.3)) * rng.uniform(0.3, 1.0)
    crk[i0:i0 + n] += seg[: len(crk) - i0]
crk = highpass(crk, 2200)
tink = partials(t, 3200, [1.0, 1.41, 2.03, 2.77], [14, 18, 24, 30], [0.5, 0.35, 0.25, 0.18])
thud = np.sin(2 * np.pi * 240 * t) * np.exp(-t * 35) * 0.4
save("fj_ice_clash", crk * 1.3 + tink + thud)

# ---- 弹反：清亮的叮往上滑 + 倒吸的风
t = t_of(0.8)
f = 1900 + 700 * (1 - np.exp(-t * 18))
ph = 2 * np.pi * np.cumsum(f) / SR
ding = (np.sin(ph) + 0.45 * np.sin(2.01 * ph) + 0.2 * np.sin(3.02 * ph)) * np.exp(-t * 6)
air = lowpass(rng.standard_normal(len(t)), 1800) * (np.clip(t / 0.12, 0, 1) * np.exp(-np.maximum(t - 0.12, 0) * 14)) * 0.5
click = highpass(rng.standard_normal(len(t)), 3000) * np.exp(-t * 220) * 1.2
save("fj_parry", (ding + air + click) * env_attack(t))

# ---- 挡下：护体闷响 + 短金属
t = t_of(0.4)
body = np.sin(2 * np.pi * (180 * t - 60 * t * t)) * np.exp(-t * 18)
metal = partials(t, 980, [1.0, 1.73, 2.6], [22, 28, 36], [0.5, 0.35, 0.2])
noise = lowpass(rng.standard_normal(len(t)), 2500) * np.exp(-t * 70) * 0.9
save("fj_block", (body + metal + noise) * env_attack(t, 0.0015))

# ---- 驻阵斩下一道弹幕
t = t_of(0.26)
sw = highpass(rng.standard_normal(len(t)), 3500) * np.exp(-((t - 0.035) / 0.03) ** 2) * 1.3
ring = partials(t, 2600, [1.0, 1.52, 2.24], [26, 32, 40], [0.6, 0.4, 0.25])
save("fj_cut", sw + ring)

# ---- 天降预警：往上提的低嗡 + 远处的风
t = t_of(0.75)
f = 70 + 110 * (t / t[-1]) ** 1.5
ph = 2 * np.pi * np.cumsum(f) / SR
hum = (np.sin(ph) + 0.5 * np.sin(2 * ph) + 0.25 * np.sin(3.01 * ph)) * np.clip(t / 0.2, 0, 1) * np.exp(-np.maximum(t - 0.55, 0) * 12)
wind = lowpass(rng.standard_normal(len(t)), 900) * np.clip(t / 0.4, 0, 1) * 0.6
shimmer = partials(t, 1250, [1.0, 1.5], [3, 4], [0.12, 0.08]) * np.clip((t - 0.3) / 0.3, 0, 1)
save("fj_warn", hum + wind + shimmer)
