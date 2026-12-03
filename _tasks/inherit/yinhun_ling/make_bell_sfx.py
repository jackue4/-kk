"""引魂铃的三个铃声（2026-12-02）：加法合成（钟的非谐波泛音 + 敲击瞬态），写到 assets/inherit/yinhun_ling/。
项目原有音效里没有铃 / 钟声（Sfx.GEN 是生成服务出的拳脚 / 剑 / 冰），这三个是程序合成的，22050 Hz 单声道 16 位，三个合计约 300 KB。
  yl_ring.wav  手铃一摇（E 震魂铃 / 吃下去）：高音手铃，两下连敲，0.9 秒
  yl_toll.wav  钟响（Q 镇魂钟落地 / 每一响、R 摄魂）：寺钟，2.4 秒
  yl_gong.wav  巨钟（终结万魂归铃砸下）：低沉大钟，3.6 秒
重跑：python -I _tasks/inherit/yinhun_ling/make_bell_sfx.py（之后 Godot --import 一次）。
"""
import math
import os
import random
import struct
import wave

RATE = 22050
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "..", "..", "..", "assets", "inherit", "yinhun_ling"))

# 钟的泛音（相对基音的频率比、相对响度、衰减时间倍数）：hum / prime / tierce / quint / nominal / 上方几条
CHURCH = [(0.5, 0.55, 1.6), (1.0, 0.8, 1.0), (1.183, 0.5, 0.8), (1.506, 0.35, 0.6), (2.0, 0.6, 0.55),
          (2.514, 0.25, 0.4), (2.662, 0.2, 0.35), (3.011, 0.18, 0.3), (4.166, 0.12, 0.2), (5.433, 0.07, 0.14)]
HANDBELL = [(1.0, 1.0, 1.0), (2.0, 0.35, 0.6), (2.76, 0.45, 0.5), (5.4, 0.22, 0.25), (8.93, 0.12, 0.15)]


def strike(buf, t0, f0, partials, decay, amp, seed, noise=0.25, beat=0.6):
    rnd = random.Random(seed)
    n0 = int(t0 * RATE)
    for ratio, a, dk in partials:
        f = f0 * ratio
        if f > RATE * 0.45:
            continue
        tau = decay * dk
        ph = rnd.random() * math.tau
        # 每条泛音分裂成两条差一点点的频率：钟的「嗡——嗡——」拍音
        df = beat * (0.3 + rnd.random())
        n = min(len(buf) - n0, int(tau * 6.0 * RATE))
        for i in range(n):
            t = i / RATE
            env = math.exp(-t / tau) * min(1.0, t / 0.002)
            s = math.sin(math.tau * f * t + ph) + 0.6 * math.sin(math.tau * (f + df) * t + ph * 1.7)
            buf[n0 + i] += amp * a * env * s * 0.62
    # 敲击的瞬态：一小段带通的噪声
    lp = 0.0
    n = int(0.05 * RATE)
    for i in range(min(n, len(buf) - n0)):
        t = i / RATE
        w = rnd.uniform(-1.0, 1.0)
        lp += (w - lp) * 0.35
        buf[n0 + i] += amp * noise * lp * math.exp(-t / 0.012)


def write(name, buf, peak=0.86):
    m = max(1e-6, max(abs(x) for x in buf))
    k = peak / m
    # 尾巴 40 毫秒淡出，免得截断处咔一声
    fade = int(0.04 * RATE)
    for i in range(fade):
        buf[len(buf) - 1 - i] *= i / fade
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1.0, min(1.0, x * k)) * 32767)) for x in buf))
    print("wrote", path, "%.1f KB" % (os.path.getsize(path) / 1024.0))


def main():
    # 手铃：两下连敲（第二下轻一点、高一点点），亮
    b = [0.0] * int(0.95 * RATE)
    strike(b, 0.0, 1180.0, HANDBELL, 0.32, 1.0, 1, noise=0.35, beat=3.0)
    strike(b, 0.11, 1196.0, HANDBELL, 0.28, 0.7, 2, noise=0.3, beat=3.0)
    write("yl_ring.wav", b)
    # 寺钟：一响
    b = [0.0] * int(2.4 * RATE)
    strike(b, 0.0, 247.0, CHURCH, 0.75, 1.0, 3, noise=0.4, beat=0.9)
    write("yl_toll.wav", b)
    # 巨钟：更低、更长，带一点次低音
    b = [0.0] * int(3.6 * RATE)
    strike(b, 0.0, 110.0, CHURCH, 1.15, 1.0, 4, noise=0.55, beat=0.5)
    strike(b, 0.0, 55.0, [(1.0, 0.6, 1.0)], 1.4, 0.8, 5, noise=0.0, beat=0.3)
    write("yl_gong.wav", b)


if __name__ == "__main__":
    main()
