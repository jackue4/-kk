"""VA-01 · 飞行器声音（全部程序合成）：python -I _tasks/vehicle_air/bake_air_audio.py → assets/audio/vehicle/air_*.wav
每架一条首尾相接的动力循环（运行时按转速变调、按油门变响），外加一条风声循环和一声推进点火。
  air_rotor  竹蜻蜓：两片桨叶拍空气的「哒哒哒」+ 小电机的嗡
  air_sword  御剑：剑鸣 —— 几根不整齐的泛音慢慢起伏，带一点金属的闪
  air_jet    战机：涡扇尖啸（高频单音 + 叶片的拍）+ 喷口的低吼
  air_kite   飞鸢：两台螺旋桨的嗡（低频谐波，有一点拍频）+ 气流
  air_wind   高速风声（带通噪声，慢起伏）
  air_burst  推进点火（一声闷响 + 往上扫的嘶）"""
import numpy as np, wave, os
R = 32000
OUT = os.path.dirname(os.path.abspath(__file__)).replace("\\", "/") + "/../../assets/audio/vehicle/"
rng = np.random.default_rng(11)


def save(nm, x, peak=0.8):
    x = x - x.mean(); x = x / (np.abs(x).max() + 1e-9) * peak
    with wave.open(OUT + nm + ".wav", "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(R); w.writeframes((x * 32767).astype("<i2").tobytes())
    print(nm, round(len(x) / R, 2), "秒  响度", round(20 * np.log10(np.sqrt((x ** 2).mean())), 1), "dB")


def band(x, f0, f1, soft=0.35):
    F = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / R) + 1e-6
    a = 1 / (1 + np.exp(-(np.log(f / f0)) / soft * 4)); b = 1 / (1 + np.exp((np.log(f / f1)) / soft * 4))
    return np.fft.irfft(F * a * b, len(x))


def slow(n, hz):
    k = max(int(hz * n / R), 2); F = np.zeros(n // 2 + 1, complex); F[1:k + 1] = rng.normal(size=k) + 1j * rng.normal(size=k)
    y = np.fft.irfft(F, n); return y / np.abs(y).max()


def tone(n, f, ph=0.0):
    """整圈里正好整数个周期的正弦"""
    c = max(round(f * n / R), 1); return np.sin(2 * np.pi * c * np.arange(n) / n + ph)


def pulses(n, rate, width, sharp=1.0):
    """整圈里整数个脉冲（桨叶拍）"""
    c = max(round(rate * n / R), 1); ph = (np.arange(n) * c / n) % 1.0
    return np.exp(-((ph - 0.5) / width) ** 2 * sharp)


def rotor():
    n = R * 2
    slap = pulses(n, 26.0, 0.09)       # 两片桨 × 13 转/秒
    body = band(rng.normal(size=n), 120, 1400) * (0.35 + 0.9 * slap)
    whir = tone(n, 210) * 0.25 + tone(n, 420) * 0.12 + tone(n, 1260, 1.0) * 0.05
    y = body + whir + band(slap - slap.mean(), 30, 300) * 1.8
    return np.tanh(y * 1.2)


def sword():
    n = R * 3
    y = np.zeros(n)
    for f, a, w in ((330, 1.0, 0.25), (495.5, 0.55, 0.4), (661.5, 0.42, 0.5), (990, 0.22, 0.7), (1324, 0.16, 0.9), (1987, 0.07, 1.2)):
        y += a * tone(n, f, rng.uniform(0, 6)) * (0.65 + 0.35 * slow(n, w))
    shimmer = band(rng.normal(size=n), 3500, 9000) * (0.5 + 0.5 * slow(n, 3.0)) * 0.10
    air = band(rng.normal(size=n), 300, 2400) * 0.10
    return np.tanh((y * 0.55 + shimmer + air) * 1.1)


def jet():
    n = R * 2
    whine = tone(n, 2400) * (0.7 + 0.3 * slow(n, 2)) + tone(n, 2440) * 0.5 + tone(n, 4810) * 0.18
    blade = pulses(n, 180.0, 0.2) - 0.3
    roar = band(rng.normal(size=n), 40, 900) * (0.8 + 0.2 * slow(n, 6))
    hiss = band(rng.normal(size=n), 1500, 8000) * 0.35
    y = roar * 1.3 + whine * 0.16 + band(blade, 120, 2000) * 0.25 + hiss
    return np.tanh(y * 1.1)


def kite():
    n = R * 2
    y = np.zeros(n)
    for f0 in (72.0, 75.5):      # 两台桨，转速差一点 → 拍频
        p = pulses(n, f0, 0.16)
        y += band(p - p.mean(), 50, 1600)
    y = y / np.abs(y).max()
    air = band(rng.normal(size=n), 200, 2500) * 0.35 * (0.7 + 0.3 * slow(n, 4))
    hum = tone(n, 144) * 0.2 + tone(n, 288) * 0.1
    return np.tanh((y * 0.9 + air + hum) * 1.3)


def wind():
    n = R * 4
    y = band(rng.normal(size=n), 250, 2200, 0.5) * (0.6 + 0.4 * slow(n, 0.8))
    y += band(rng.normal(size=n), 1800, 6000) * 0.25 * (0.5 + 0.5 * slow(n, 1.5))
    return y


def burst():
    n = int(R * 1.1); t = np.arange(n) / R
    thump = np.sin(2 * np.pi * (60 + 40 * np.exp(-t * 12)) * t) * np.exp(-t * 8)
    sweep = np.zeros(n)
    nz = rng.normal(size=n)
    for i, (f0, f1) in enumerate(((400, 1600), (1600, 6000))):
        sweep += band(nz, f0, f1) * (1 - np.exp(-t * 30)) * np.exp(-t * (3.5 + i))
    return np.tanh((thump * 1.4 + sweep * 2.2) * 1.2)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    save("air_rotor", rotor(), 0.75)
    save("air_sword", sword(), 0.7)
    save("air_jet", jet(), 0.78)
    save("air_kite", kite(), 0.75)
    save("air_wind", wind(), 0.7)
    save("air_burst", burst(), 0.85)
