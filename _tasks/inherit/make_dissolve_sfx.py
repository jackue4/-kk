"""卡片消融（scripts/inherit/dissolve_fx.gd）的四条音效：原声在 _tasks/inherit/raw/sfx/dissolve_*.mp3（有 .gdignore，不进包），
加工成 assets/audio/inherit/dissolve_*.ogg（单声道 44.1 kHz Vorbis，掐头去尾、按峰值定响度；照 make_assets.py 的做法，ffmpeg 用 imageio_ffmpeg 带的）。

生成服务：image-gen MCP generate_sound_effects（elevenlabs-sound，2026-11-27）。提示词（换哪条就拿提示词重出、放回 raw/ 同名文件，再跑一遍本脚本）：
  ignite（1 s）：Soft magical ignition: a gentle low "fwoomp" as a sheet of paper catches fire, warm airy whoosh with a soft breathy attack
                 and a short tail, no explosion, no music, clean, close-mic, game UI sound
  burn（2 s）  ：A playing card made of thick paper burning away quickly: soft continuous fire crackle and tiny paper sizzles, delicate snapping
                 embers, gentle airy flame rush, steady then fading out at the end, no whoosh at start, no music, clean, close-mic
  form（1 s）  ：Magical crystal shards condensing out of glowing embers: a short soft rising shimmer of tiny glass chimes coalescing into a
                 bright crystalline sparkle, gentle, elegant, no bass, no music, game UI sound
  tink（1 s）  ：Single tiny crystal tink: a small glass crystal shard landing in a collection counter, one bright clean high-pitched glassy
                 ping with a very short sparkly tail, soft, pleasant, game UI pickup sound, no music

  python -I _tasks/inherit/make_dissolve_sfx.py      然后 <godot> --headless --path . --import
"""
import math
import subprocess
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent.parent
RAW = ROOT / "_tasks" / "inherit" / "raw" / "sfx"
AUD = ROOT / "assets" / "audio" / "inherit"
SR = 44100


def _ffmpeg():
    try:
        import imageio_ffmpeg
        return imageio_ffmpeg.get_ffmpeg_exe()
    except Exception:
        return "ffmpeg"


def decode(path):
    p = subprocess.run([_ffmpeg(), "-v", "error", "-i", str(path), "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"], capture_output=True, check=True)
    return np.frombuffer(p.stdout, dtype=np.float32).copy()


def encode_ogg(x, path):
    path.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run([_ffmpeg(), "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "-",
                    "-c:a", "libvorbis", "-q:a", "5", str(path)], input=x.astype(np.float32).tobytes(), check=True)


def hipass(x, fc):
    """一阶高通（手机喇叭放不出的低频只占余量）"""
    rc = 1.0 / (2 * math.pi * fc)
    a = rc / (rc + 1.0 / SR)
    y = np.zeros_like(x)
    px = py = 0.0
    for i in range(len(x)):
        py = a * (py + x[i] - px)
        px = x[i]
        y[i] = py
    return y


def fades(x, fin, fout):
    x = x.copy()
    n = min(len(x), int(fin * SR))
    if n > 0:
        x[:n] *= np.linspace(0.0, 1.0, n, dtype=np.float32)
    n = min(len(x), int(fout * SR))
    if n > 0:
        x[-n:] *= np.linspace(1.0, 0.0, n, dtype=np.float32) ** 1.5
    return x


def norm(x, peak_db):
    return (x * (10 ** (peak_db / 20.0) / (np.abs(x).max() + 1e-9))).astype(np.float32)


def ignite():
    """软软的「呼」一声：原声 89% 能量在 200 Hz 以下（手机上听不见）→ 留一半低频、高通那一份提出来叠上去，掐到 0.6 秒"""
    x = decode(RAW / "dissolve_ignite.mp3")[: int(0.62 * SR)]
    hp = hipass(x, 300.0)
    y = 0.55 * x / (np.abs(x).max() + 1e-9) + 1.0 * hp / (np.abs(hp).max() + 1e-9)
    return norm(fades(y, 0.004, 0.25), -3.0)


def flatten(x, win=0.06, max_gain_db=14.0):
    """把电平拉平：按 win 秒的滑动 RMS 包络除掉（增益封顶，不把空白处的底噪拉起来），只留噼啪本身的起伏"""
    n = int(win * SR)
    e = np.sqrt(np.convolve(x * x, np.ones(n, dtype=np.float32) / n, mode="same") + 1e-12)
    ref = np.median(e)
    g = np.minimum(ref / e, 10 ** (max_gain_db / 20.0))
    return (x * g).astype(np.float32)


def burn():
    """噼啪的底噪：原声 0~0.9 秒是火（电平从 −48 dB 一路涨到 −29 dB，然后断掉），后面是很轻的余音。
    驱动要按「烧边多长」自己定响度（火最大时最响、快烧完跟着小），所以这里要一段电平平稳的：
    取 0.1~0.88 秒拉平，再接一段 0.3~0.88 秒（80 毫秒等功率交叉淡化）凑够 ~1.3 秒，头 30 毫秒淡入、尾 0.15 秒淡出"""
    x = decode(RAW / "dissolve_burn.mp3")
    x = hipass(x, 120.0)
    x = flatten(x[: int(0.9 * SR)])
    a = x[int(0.1 * SR): int(0.88 * SR)]
    b = x[int(0.3 * SR): int(0.88 * SR)]
    xf = int(0.08 * SR)
    t = np.linspace(0.0, 1.0, xf, dtype=np.float32)
    mid = a[-xf:] * np.cos(t * math.pi / 2) + b[:xf] * np.sin(t * math.pi / 2)
    y = np.concatenate([a[:-xf], mid, b[xf:]])
    return norm(fades(y, 0.03, 0.15), -4.0)


def form():
    """碎片凝出来：一串很轻的玻璃风铃往上走，取前 0.6 秒"""
    x = decode(RAW / "dissolve_form.mp3")[: int(0.6 * SR)]
    return norm(fades(x, 0.003, 0.2), -5.0)


def tink():
    """碎片到数量牌：原声是一声持续 0.6 秒的长音 → 套一个 0.07 秒的指数衰减成「叮」，掐到 0.32 秒（一次连着到十颗也不糊）"""
    x = decode(RAW / "dissolve_tink.mp3")
    i0 = int(np.argmax(np.abs(x) > np.abs(x).max() * 0.2))
    x = x[max(i0 - int(0.002 * SR), 0): max(i0 - int(0.002 * SR), 0) + int(0.32 * SR)]
    t = np.arange(len(x), dtype=np.float32) / SR
    env = np.exp(-t / 0.07) * 0.85 + 0.15 * np.exp(-t / 0.2)
    return norm(fades(x * env, 0.002, 0.05), -4.0)


def main():
    AUD.mkdir(parents=True, exist_ok=True)
    for name, fn in (("dissolve_ignite", ignite), ("dissolve_burn", burn), ("dissolve_form", form), ("dissolve_tink", tink)):
        y = fn()
        p = AUD / f"{name}.ogg"
        encode_ogg(y, p)
        print("wrote %-40s %.2fs peak %.1f dB  %.1f KB" % (p.relative_to(ROOT).as_posix(), len(y) / SR,
                                                             20 * math.log10(np.abs(y).max() + 1e-9), p.stat().st_size / 1024))


main()
