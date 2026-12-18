# 「牵丝之神」自己的几条音：绷紧、崩断、抚弦、八音盒、低鸣。全部现合成（Karplus-Strong / 正弦），不含任何采样素材。
import numpy as np, wave
SR = 32000; rng = np.random.default_rng(9); OUT = '../../assets/puppet_god/'
def save(nm, x, peak=.85):
    x = np.asarray(x, np.float64); x = x / max(np.abs(x).max(), 1e-6) * peak
    n = min(400, len(x) // 8); x[-n:] *= np.linspace(1, 0, n)
    with wave.open(OUT + nm + '.wav', 'wb') as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((x * 32767).astype('<i2').tobytes())
    print(nm, round(len(x) / SR, 2))
def ks(f, dur, damp=.996, bright=.5):
    n = int(SR * dur); p = int(SR / f); b = rng.uniform(-1, 1, p); 
    for _ in range(int((1 - bright) * 6)): b = (b + np.roll(b, 1)) / 2
    y = np.zeros(n); 
    for i in range(n): 
        j = i % p; y[i] = b[j]; b[j] = damp * .5 * (b[j] + b[(j + 1) % p])
    return y
def env(n, a, d): t = np.arange(n) / SR; return np.clip(t / a, 0, 1) * np.exp(-t / d)
def mix(dur, parts):
    o = np.zeros(int(SR * dur)); 
    for at, g, x in parts: i = int(at * SR); m = min(len(x), len(o) - i); o[i:i + m] += g * x[:m]
    return o
def verb(x, k=.35, dur=1.0):
    n = int(SR * dur); ir = rng.normal(0, 1, n) * np.exp(-np.arange(n) / SR / (dur * .28)); L = len(x) + n
    return (np.pad(x, (0, n)) + k * np.fft.irfft(np.fft.rfft(x, L) * np.fft.rfft(ir, L), L) / np.sqrt(n) * 2.2)
# 绷紧：嘎吱一下往上拧 + 一声亮拨弦 + 高频嗡
n = int(SR * .85); t = np.arange(n) / SR; f = 190 * 2 ** (np.clip(t / .16, 0, 1) * 1.6); ph = 2 * np.pi * np.cumsum(f) / SR
creak = (np.sin(ph) + .5 * np.sin(ph * 2.01) + .35 * np.sin(ph * 3.03)) * np.exp(-((t - .10) / .07) ** 2)
hum = (np.sin(2 * np.pi * 880 * t) + .6 * np.sin(2 * np.pi * 1322 * t) + .3 * np.sin(2 * np.pi * 1765 * t)) * np.clip((t - .14) / .05, 0, 1) * np.exp(-(t - .14) / .28) * (1 + .5 * np.sin(2 * np.pi * 31 * t)) * (t > .14)
save('pg_tense', verb(mix(.85, [(0, .8, creak), (.15, 1.2, ks(440, .65, .995, .9)), (.15, .7, ks(880, .5, .993, 1)), (0, .30, hum)]), .25, .5))
# 崩断：脆裂 + 弦往下掉 + 一点金属碎
n = int(SR * 1.0); t = np.arange(n) / SR; f = 1250 * 2 ** (-t * 5.5) + 60; ph = 2 * np.pi * np.cumsum(f) / SR
tw = (np.sin(ph) + .6 * np.sin(ph * 2.7)) * np.exp(-t / .13); ck = rng.normal(0, 1, n) * np.exp(-t / .012); ping = sum(np.sin(2 * np.pi * q * t) * np.exp(-t / d) for q, d in ((2637, .18), (3951, .12), (5274, .09), (1975, .25)))
save('pg_snap', verb(ck * 1.3 + tw + .28 * ping, .4, .8), .95)
# 抚弦：一串往上的弦
sc = [220, 261.6, 329.6, 392, 440, 523.3, 659.3, 784, 880, 1046.5, 1318.5]
save('pg_harp', verb(mix(2.2, [(i * .045, .6, ks(q, 1.5, .997, .7)) for i, q in enumerate(sc)]), .45, 1.1))
save('pg_harp_dn', verb(mix(2.2, [(i * .05, .6, ks(q, 1.5, .997, .7)) for i, q in enumerate(sc[::-1])]), .45, 1.1))
# 八音盒（登场 / 终结）：自己写的小调，3/4 拍
def box(f, dur=1.5): n = int(SR * dur); t = np.arange(n) / SR; return (np.sin(2 * np.pi * f * t) * np.exp(-t / .55) + .45 * np.sin(2 * np.pi * f * 2.76 * t) * np.exp(-t / .16) + .2 * np.sin(2 * np.pi * f * 5.4 * t) * np.exp(-t / .05)) * np.clip(t / .002, 0, 1)
A = {'A4': 440, 'C5': 523.25, 'D5': 587.33, 'E5': 659.25, 'F5': 698.46, 'G#5': 830.6, 'A5': 880, 'B5': 987.8, 'C6': 1046.5, 'D6': 1174.7, 'E6': 1318.5, 'B4': 493.9, 'G#4': 415.3, 'E4': 329.6, 'F4': 349.2, 'D4': 293.7, 'A3': 220}
mel = [('E5', 1), ('A5', 1), ('C6', 1), ('B5', 2), ('A5', 1), ('G#5', 1), ('B5', 1), ('E5', 1), ('A5', 3), ('F5', 1), ('A5', 1), ('D6', 1), ('C6', 2), ('B5', 1), ('A5', 1), ('G#5', 1), ('B5', 1), ('A5', 4)]
bass = [('A3', 'E4', 'C5'), ('A3', 'E4', 'C5'), ('E4', 'G#4', 'D5'), ('A3', 'E4', 'C5'), ('D4', 'F4', 'A4'), ('A3', 'E4', 'C5'), ('E4', 'G#4', 'B4'), ('A3', 'E4', 'A4')]
B = .40; ps = []; at = 0
for nm, d in mel: ps.append((at * B + .02 * rng.random(), .9, box(A[nm]))); at += d
for k, ch in enumerate(bass):
    for j, nm in enumerate(ch): ps.append(((k * 3 + j) * B + .015 * rng.random(), .34, box(A[nm])))
save('pg_box', verb(mix(at * B + 1.6, ps), .5, 1.8), .8)
# 低鸣：神睁眼 / 拽神
n = int(SR * 3.2); t = np.arange(n) / SR
dr = sum(g * np.sin(2 * np.pi * f * t + 1.5 * np.sin(2 * np.pi * .7 * t)) for f, g in ((55, 1), (82.4, .7), (110.4, .5), (164.8, .3), (220.9, .22))) * np.clip(t / .25, 0, 1) * np.exp(-np.clip(t - 1.2, 0, 9) / .7)
save('pg_drone', verb(dr + .25 * rng.normal(0, 1, n) * np.exp(-t / .2), .4, 1.2))
# 绷线的嗡（循环）：四秒无缝
n = SR * 2; t = np.arange(n) / SR; h = sum(g * np.sin(2 * np.pi * f * t) for f, g in ((330, 1), (660, .5), (990, .35), (1320, .2))) * (1 + .6 * np.sin(2 * np.pi * 14 * t))
with wave.open(OUT + 'pg_hum.wav', 'wb') as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((h / np.abs(h).max() * .5 * 32767).astype('<i2').tobytes())
# 木偶关节：咔哒
n = int(SR * .22); t = np.arange(n) / SR; cl = sum(np.sin(2 * np.pi * f * t) * np.exp(-t / d) for f, d in ((430, .03), (910, .018), (1640, .01))) + .5 * rng.normal(0, 1, n) * np.exp(-t / .004)
save('pg_click', mix(.3, [(0, 1, cl), (.07, .7, cl[:int(SR * .15)])]))
