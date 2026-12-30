"""上古传承（scripts/inherit/）的美术 + 音效素材加工。原图 / 原声都在 _tasks/inherit/raw/（有 .gdignore，不进包）。

生成服务：image-gen MCP（2026-11-26）。图：gpt-image-2；
音效：generate_sound_effects（elevenlabs-sound）。提示词全在下面 PROMPTS / SFX_PROMPTS 里，换哪张就拿提示词重出、放回 raw/ 同名文件，再跑一遍本脚本。

  python -I _tasks/inherit/make_assets.py            全部（图 + 音效 + 小样）
  python -I _tasks/inherit/make_assets.py img        只加工图
  python -I _tasks/inherit/make_assets.py sfx        只加工音效
  python -I _tasks/inherit/make_assets.py sheet      只出小样 _shots/preview/inherit_assets.jpg
之后：<godot> --headless --path . --import

产出（路径 / 尺寸 / 用途）：
  assets/inherit/card_back.png      512×768  卡背（深靛漆底 + 金线八卦 / 祥云，圆角透明）
  assets/inherit/card_back_mono.png 512×768  同一卡背的灰度版（底暗、纹亮），modulate 成任意品阶色
  assets/inherit/rays.png           512²  放射光（白 + 透明度；加色混合 / 普通混合都行，modulate 染色）
  assets/inherit/glow.png           256²  柔光圆斑（白 + 透明度）
  assets/inherit/sparkle.png        128²  四芒星闪点（金粉 / 闪光粒子，白 + 透明度）
  assets/ui/meta_icon_inherit.png   256²  主城「传承」圆钮的白色线稿（MetaKit.round_button 染金）
  assets/audio/inherit/*.ogg        单声道 44.1 kHz Vorbis，掐头去尾、按峰值定好响度（见 SFX 表的 peak）
"""
import math
import subprocess
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent.parent
RAW = ROOT / "_tasks" / "inherit" / "raw"
OUT = ROOT / "assets" / "inherit"
FX = OUT                       # 光效直接放 assets/inherit/（素材单子上的名字：rays.png）
UI = ROOT / "assets" / "ui"
AUD = ROOT / "assets" / "audio" / "inherit"
PREVIEW = ROOT / "_shots" / "preview"

## 品阶色：照 scripts/inherit/inherit_defs.gd 的 TIERS[t].col
TIER_COL = [(0.86, 0.89, 0.94), (0.2, 1.0, 0.58), (0.22, 0.6, 1.0), (0.8, 0.34, 1.0), (1.0, 0.76, 0.18)]

# ---------------------------------------------------------------- 提示词（备查 / 重出用）

PROMPTS = {
    # generate_image(gpt-image-2, 1536×1024)：两个候选并排，用左边那个
    "dock_glyph": "Two separate black ink brush emblem icons side by side on a pure white background, each centered in its own half with wide empty white margins around it, bold expressive Chinese ink-brush strokes with dry-brush texture, solid black ink, minimal emblem style, thick readable silhouettes that stay clear when shrunk very small, no text, no characters, no seal stamp, no border, no dividing lines. Left icon: a big round glowing dragon pearl orb with a few curling flame wisps rising around it, resting on top of an ancient half-unrolled horizontal scroll whose two rolled ends curl at the sides. Right icon: an ancient square bronze seal block seen at a slight angle with a small coiled dragon handle on top, and above it a round pill orb with three swirling flame tongues and a small halo ring.",
    # generate_image(gpt-image-2, 1024×1536)
    "card_back": "Back side of a fantasy trading card for a Chinese xianxia mobile game, full portrait card face filling the whole image edge to edge (no background around it, no perspective, flat front view, perfectly symmetric left-right). Deep midnight indigo lacquer base with very subtle cloud-pattern texture. Ornate polished gold filigree: a thin double gold border with ruyi cloud scroll corner ornaments; in the exact centre a large circular bagua medallion - eight trigram line marks around a taiji yin-yang disc, ringed by fine engraved circles and tick marks; above and below it auspicious xiangyun cloud swirls and small flame motifs in gold line work; faint gold star dots scattered on the indigo field. Elegant, premium, high contrast between gold lines and the dark base, crisp clean line work, glossy highlights on the gold. No text, no characters, no letters, no numbers, no seal.",
}

## 音效：名字 → (提示词, 生成时长秒)。原声在 raw/sfx/<名>.mp3
SFX_PROMPTS = {
    "reel_tick": ("A single very short crisp mechanical click tick, like a spinning prize wheel peg flicking a plastic flapper, bright and dry, extremely short transient, no reverb, no tail, isolated one click", 1),
    "reel_slow": ("One loud heavy ratchet clack: a thick wooden peg snapping past a metal pawl on a big slowing prize wheel, punchy low click with a short knock, loud and present, close microphone, dry, single hit", 1),
    "reveal_0": ("Game UI reveal of a common item: a soft simple card turn with a single gentle muted wooden chime note, modest and short, clean", 1),
    "reveal_1": ("Game UI reveal of an uncommon item: a bright pleasant jade bell chime, two quick rising bell notes with a light sparkle, short and clean, magical", 2),
    "reveal_2": ("Game UI reveal of a rare item: a shimmering magical reveal, quick rising crystal bell arpeggio over a soft airy whoosh, bright sparkle tail, clean and polished", 2),
    "reveal_3": ("Game UI reveal of an epic item: a deep swelling whoosh that bursts into a bright shimmering crystalline explosion, ethereal choir pad chord, glittering sparkles, magical and exciting, powerful", 3),
    "reveal_4": ("Legendary jackpot reveal in a fantasy game: a huge deep Chinese temple gong hit with sub bass impact, a heavenly choir swelling into a majestic chord, a cascade of bright golden shimmering chimes and sparkles, triumphant and overwhelming, epic", 4),
    # 第二版（raw/sfx/reveal_4_v2.mp3）：第一版几乎没有 3 kHz 以上的「金铃」，补出一条；成品 = 两版叠起来（见 _reveal_4）
    "reveal_4_v2": ("Legendary golden treasure reveal: an enormous deep gong strike with a sub bass boom, instantly followed by a dazzling cascade of bright high golden bells, glittering wind chimes and magical sparkles sweeping upward, a radiant heavenly choir chord swelling underneath, triumphant, brilliant, shimmering highs, epic jackpot", 4),
    "reveal_build": ("A tension build-up riser for a rare loot reveal: a rising shimmering magical hum that accelerates and climbs in pitch with a growing whoosh and a faint heartbeat thump, ending abruptly at the peak, suspenseful", 2),
    "awaken": ("A power-up awakening sound: a quick rising magical energy swell into a bright resonant bell chord with a sparkling burst, empowering, clean, game skill unlocked", 2),
    "fuse": ("Magical fusion: several crystals swirling together with a fast circling whoosh, a sharp inward implosion suck, a brief silence, then a deep powerful boom explosion with a bright sparkling shimmer tail", 3),
    "card_flip": ("A quick crisp playing card flip, a thick card snapping over fast with a short papery whoosh and snap, clean, close up, no reverb", 1),
    "button": ("A soft satisfying game UI button press: a short smooth jade stone tap with a tiny bright chime on top, clean, very short, no reverb", 1),
}

## 加工：名字 → (起点秒, 最长秒 或 None=到尾巴 -50 dB, 目标峰值 dBFS, 尾部淡出秒)
SFX = {
    "reel_tick": (0.008, 0.07, -4.0, 0.035),
    "reel_slow": (0.0, 0.11, -3.0, 0.06),       # 低沉的敲击 + 降调的 reel_tick 叠一层（见 _reel_slow）
    "reveal_0": (0.0, None, -4.0, 0.08),
    "reveal_1": (0.0, None, -3.0, 0.12),
    "reveal_2": (0.0, None, -2.0, 0.15),
    "reveal_3": (0.0, None, -1.0, 0.2),
    "reveal_4": (0.0, None, -0.3, 0.3),
    "reveal_build": (0.0, None, -2.0, 0.03),    # 结尾要戛然而止（接翻牌爆光）
    "awaken": (0.0, None, -1.5, 0.15),
    "fuse": (0.1, None, -0.8, 0.2),
    "card_flip": (0.03, 0.3, -3.0, 0.05),
    "button": (0.0, 0.3, -5.0, 0.08),
}

SR = 44100


# ---------------------------------------------------------------- 通用小工具

def gblur(a, sigma):
    """可分离高斯模糊（二维浮点）"""
    r = max(int(sigma * 3.0 + 0.5), 1)
    k = np.exp(-0.5 * (np.arange(-r, r + 1, dtype=np.float32) / sigma) ** 2)
    k /= k.sum()
    out = a.astype(np.float32)
    for axis in (0, 1):
        pad = [(0, 0)] * out.ndim
        pad[axis] = (r, r)
        p = np.pad(out, pad, mode="reflect")
        acc = np.zeros_like(out)
        n = out.shape[axis]
        for i in range(2 * r + 1):
            acc += k[i] * (p[i:i + n] if axis == 0 else p[:, i:i + n])
        out = acc
    return out


def bbox(al, thr=0.04):
    ys, xs = np.where(al > thr)
    return int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1


def save_png(im, path):
    path.parent.mkdir(parents=True, exist_ok=True)
    im.save(path, optimize=True)
    print("wrote", path.relative_to(ROOT).as_posix(), im.size, "%.0f KB" % (path.stat().st_size / 1024))


def save_white(al, path):
    """白色 + 透明度（游戏里 modulate 染色）"""
    a = (np.clip(al, 0, 1) * 255 + 0.5).astype(np.uint8)
    rgba = np.dstack([np.full_like(a, 255)] * 3 + [a])
    save_png(Image.fromarray(rgba, "RGBA"), path)


# ---------------------------------------------------------------- 主城圆钮线稿

def dock_glyph():
    """生图 1536×1024 两个候选，取左半边那个（龙珠 + 火焰灵气 + 半展的古卷）。白底黑墨 → 透明度，裁外框补方，256²"""
    rgb = np.asarray(Image.open(RAW / "dock_glyph.png").convert("RGB")).astype(np.float32) / 255.0
    lum = rgb @ np.array([0.299, 0.587, 0.114], dtype=np.float32)
    al = np.clip((0.95 - lum) / 0.8, 0.0, 1.0) ** 0.85
    al = al[:, : al.shape[1] // 2]
    x0, y0, x1, y1 = bbox(al, 0.1)
    part = al[y0:y1, x0:x1]
    ph, pw = part.shape
    side = max(ph, pw)
    m = int(round(side * 0.05))
    canvas = np.zeros((side + m * 2, side + m * 2), dtype=np.float32)
    oy, ox = m + (side - ph) // 2, m + (side - pw) // 2
    canvas[oy:oy + ph, ox:ox + pw] = part
    # 缩到 256 之前先把墨线略加粗一点（56 px 的圆钮里还能看清火焰）
    big = Image.fromarray((canvas * 255).astype(np.uint8), "L")
    from PIL import ImageFilter
    big = big.filter(ImageFilter.MaxFilter(5))
    small = big.resize((256, 256), Image.LANCZOS)
    save_white(np.asarray(small).astype(np.float32) / 255.0, UI / "meta_icon_inherit.png")


# ---------------------------------------------------------------- 卡背

def rounded_mask(w, h, r, ss=4):
    m = Image.new("L", (w * ss, h * ss), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, w * ss - 1, h * ss - 1), radius=r * ss, fill=255)
    return np.asarray(m.resize((w, h), Image.LANCZOS)).astype(np.float32) / 255.0


def card_back(w=512, h=768, radius=26):
    src = Image.open(RAW / "card_back.png").convert("RGB")
    im = src.resize((w * 2, h * 2), Image.LANCZOS).resize((w, h), Image.LANCZOS)
    rgb = np.asarray(im).astype(np.float32)
    mask = rounded_mask(w, h, radius)
    save_png(Image.fromarray(np.dstack([rgb, mask * 255.0]).astype(np.uint8), "RGBA"), OUT / "card_back.png")
    # 灰度版：金线 → 亮，靛底 → 暗；拉开对比，好 modulate 成品阶色
    lum = rgb @ np.array([0.299, 0.587, 0.114], dtype=np.float32) / 255.0
    lo, hi = np.percentile(lum, 1), np.percentile(lum, 99.7)
    l = np.clip((lum - lo) / (hi - lo), 0.0, 1.0)
    l = 0.1 + 0.9 * l ** 1.15
    g = (l * 255.0)
    save_png(Image.fromarray(np.dstack([g, g, g, mask * 255.0]).astype(np.uint8), "RGBA"), OUT / "card_back_mono.png")


# ---------------------------------------------------------------- 程序画的光效（白 + 透明度）

def rays(size=512, n=28, seed=7):
    rng = np.random.default_rng(seed)
    y, x = np.mgrid[0:size, 0:size].astype(np.float32)
    c = (size - 1) / 2.0
    dx, dy = (x - c) / c, (y - c) / c
    r = np.sqrt(dx * dx + dy * dy)
    th = np.arctan2(dy, dx)
    acc = np.zeros_like(r)
    for i in range(n):
        a0 = (i + rng.uniform(-0.3, 0.3)) * 2.0 * math.pi / n
        wdt = rng.uniform(0.018, 0.06)                # 光条半宽（弧度）
        amp = rng.uniform(0.45, 1.0)
        reach = rng.uniform(0.62, 1.0)                # 有长有短
        d = np.angle(np.exp(1j * (th - a0)))
        ang = np.exp(-(d / wdt) ** 2)
        rad = np.clip(1.0 - r / reach, 0.0, 1.0) ** 1.6
        acc = np.maximum(acc, ang * rad * amp)
    core = np.exp(-(r / 0.22) ** 2) * 0.9
    inner = np.clip(r / 0.08, 0.0, 1.0)              # 中心别把光条压成一个白点
    al = np.clip(acc * (0.55 + 0.45 * inner) + core, 0.0, 1.0)
    al *= np.clip((1.0 - r) / 0.06, 0.0, 1.0)         # 四周严格归零
    save_white(al, FX / "rays.png")


def glow(size=256):
    y, x = np.mgrid[0:size, 0:size].astype(np.float32)
    c = (size - 1) / 2.0
    r = np.sqrt(((x - c) / c) ** 2 + ((y - c) / c) ** 2)
    al = np.clip(1.0 - r, 0.0, 1.0) ** 2.2
    save_white(al, FX / "glow.png")


def sparkle(size=128):
    y, x = np.mgrid[0:size, 0:size].astype(np.float32)
    c = (size - 1) / 2.0
    dx, dy = np.abs(x - c) / c, np.abs(y - c) / c
    r = np.sqrt(dx * dx + dy * dy)
    star = np.maximum(np.exp(-(dx / 0.035) ** 2) * np.clip(1 - dy, 0, 1) ** 2.4,
                      np.exp(-(dy / 0.035) ** 2) * np.clip(1 - dx, 0, 1) ** 2.4)
    diag = (np.abs(dx - dy) < 1).astype(np.float32)
    dd = np.abs((x - c) - (y - c)) / c / 1.414
    de = np.abs((x - c) + (y - c)) / c / 1.414
    small = np.maximum(np.exp(-(dd / 0.025) ** 2), np.exp(-(de / 0.025) ** 2)) * np.clip(1 - r / 0.45, 0, 1) ** 2 * 0.55 * diag
    core = np.exp(-(r / 0.12) ** 2)
    al = np.clip(np.maximum(np.maximum(star, small), core), 0, 1)
    save_white(al, FX / "sparkle.png")


def images():
    dock_glyph()
    card_back()
    rays()
    glow()
    sparkle()


# ---------------------------------------------------------------- 音效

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
                    "-c:a", "libvorbis", "-q:a", "6", str(path)], input=x.astype(np.float32).tobytes(), check=True)


def _shape(x, start, max_len, fade):
    i0 = int(start * SR)
    x = x[i0:]
    pk = np.abs(x).max() + 1e-9
    if max_len is None:
        win = 441
        n = len(x) // win
        env = np.sqrt((x[:n * win].reshape(n, win) ** 2).mean(axis=1))
        act = np.where(20 * np.log10(env / pk + 1e-9) > -50)[0]
        end = min(len(x), (int(act.max()) + 1) * win + int(0.05 * SR)) if len(act) else len(x)
    else:
        end = min(len(x), int(max_len * SR))
    x = x[:end].copy()
    fi = min(len(x), int(0.002 * SR))                # 2 ms 淡入，防爆音
    x[:fi] *= np.linspace(0.0, 1.0, fi, dtype=np.float32)
    fo = min(len(x), int(fade * SR))
    if fo > 0:
        x[-fo:] *= np.linspace(1.0, 0.0, fo, dtype=np.float32) ** 1.5
    return x


def _norm(x, peak_db):
    return x * (10 ** (peak_db / 20.0) / (np.abs(x).max() + 1e-9))


def _reel_slow():
    """低沉的木头敲击（生成的那条只取开头一下）+ reel_tick 降到 0.72 倍调叠在上面，听着是「更重的一下咔」"""
    st, ml, pk, fd = SFX["reel_slow"]
    knock = _shape(decode(RAW / "sfx" / "reel_slow.mp3"), st, ml, fd)
    tick = _shape(decode(RAW / "sfx" / "reel_tick.mp3"), SFX["reel_tick"][0], 0.09, 0.04)
    rate = 0.72                                       # 降调 = 拉长重采样
    idx = np.arange(0, len(tick) - 1, rate, dtype=np.float32)
    lo = tick[idx.astype(int)] * (1 - (idx % 1)) + tick[np.minimum(idx.astype(int) + 1, len(tick) - 1)] * (idx % 1)
    out = np.zeros(max(len(knock), len(lo)), dtype=np.float32)
    out[:len(knock)] += _norm(_hipass(knock, 90.0), -2.0)
    out[:len(lo)] += _norm(lo, 0.0)
    t = np.arange(len(out), dtype=np.float32) / SR
    out += 0.3 * np.sin(2 * math.pi * 95 * t) * np.exp(-t / 0.025)     # 一点短促低频，让它「沉」
    out += 0.28 * np.sin(2 * math.pi * 620 * t) * np.exp(-t / 0.018)   # 木头「哒」的中频：手机喇叭放不出低频，靠这层和高频的咔听见
    return _norm(out, pk)


def _hipass(x, fc):
    """一阶高通（去掉手机喇叭放不出、只占余量的低频轰鸣）"""
    rc = 1.0 / (2 * math.pi * fc)
    a = rc / (rc + 1.0 / SR)
    y = np.zeros_like(x)
    prev_x = prev_y = 0.0
    for i in range(len(x)):
        prev_y = a * (prev_y + x[i] - prev_x)
        prev_x = x[i]
        y[i] = prev_y
    return y


def _button():
    """生成的「玉石轻敲」几乎全是 150 Hz 以下（手机上听不见）→ 高通 + 叠一声很短的玉磬叮（C7 + G7）"""
    st, ml, pk, fd = SFX["button"]
    tap = _norm(_hipass(_shape(decode(RAW / "sfx" / "button.mp3"), st, ml, fd), 160.0), 0.0)
    t = np.arange(len(tap), dtype=np.float32) / SR
    d = np.clip((t - 0.003) / 0.002, 0.0, 1.0)
    ping = (np.sin(2 * math.pi * 2093 * t) * np.exp(-t / 0.07) + 0.6 * np.sin(2 * math.pi * 3136 * t) * np.exp(-t / 0.045)) * d
    return _norm(tap + 0.45 * ping, pk)


def _reveal_4():
    """神阶：第二版（大锣低频轰 + 后段一串高频金铃闪光）为主，叠第一版（开头就有的合唱中频，手机上听得见）−6 dB"""
    st, ml, pk, fd = SFX["reveal_4"]
    a = _norm(_shape(decode(RAW / "sfx" / "reveal_4_v2.mp3"), st, ml, fd), 0.0)
    b = _norm(_shape(decode(RAW / "sfx" / "reveal_4.mp3"), st, ml, fd), -6.0)
    out = np.zeros(max(len(a), len(b)), dtype=np.float32)
    out[:len(a)] += a
    out[:len(b)] += b
    return _norm(out, pk)


def sfx():
    AUD.mkdir(parents=True, exist_ok=True)
    for name, (st, ml, pk, fd) in SFX.items():
        if name == "reel_slow":
            y = _reel_slow()
        elif name == "button":
            y = _button()
        elif name == "reveal_4":
            y = _reveal_4()
        else:
            y = _norm(_shape(decode(RAW / "sfx" / f"{name}.mp3"), st, ml, fd), pk)
        p = AUD / f"{name}.ogg"
        encode_ogg(y, p)
        print("wrote %-34s %.2fs peak %.1f dB  %.1f KB" % (p.relative_to(ROOT).as_posix(), len(y) / SR, 20 * math.log10(np.abs(y).max()), p.stat().st_size / 1024))


# ---------------------------------------------------------------- 小样

def _font(px):
    for f in [Path("C:/Windows/Fonts/msyh.ttc"), Path("C:/Windows/Fonts/simhei.ttf"), ROOT / "assets" / "fonts" / "SourceHanSansCN-Normal.patch.ttf"]:
        try:
            return ImageFont.truetype(str(f), px)
        except Exception:
            pass
    return ImageFont.load_default()


def _tint(im, col):
    a = np.asarray(im.convert("RGBA")).astype(np.float32)
    a[..., :3] *= np.array(col, dtype=np.float32)[None, None, :]
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGBA")


def _add(dst, src, xy, col=(1, 1, 1)):
    """加色贴（光效小样用）"""
    s = np.asarray(src.convert("RGBA")).astype(np.float32) / 255.0
    x, y = xy
    h, w = s.shape[:2]
    d = np.asarray(dst).astype(np.float32) / 255.0
    reg = d[y:y + h, x:x + w, :3]
    reg += s[..., :3] * np.array(col)[None, None, :] * s[..., 3:4]
    d[y:y + h, x:x + w, :3] = np.clip(reg, 0, 1)
    return Image.fromarray((d * 255).astype(np.uint8), dst.mode)


def contact_sheet():
    W, H = 1600, 740
    sh = Image.new("RGB", (W, H), (22, 24, 32))
    d = ImageDraw.Draw(sh)
    f = _font(22)
    y0 = 40
    # 主城圆钮：256 原图 + 圆钮里 56 / 44 px 的样子，和其它四个入口并排（都染金）
    gx = 790
    d.text((gx, y0), "主城圆钮（染金）：56 px / 下排 44 px，最右「传承」", fill=(230, 220, 190), font=f)
    gold = (0.97, 0.82, 0.42)
    dock = ["meta_icon_hero", "meta_icon_prep", "meta_icon_shop", "meta_icon_rank", "meta_icon_inherit"]
    for i, n in enumerate(dock):
        g = Image.open(UI / f"{n}.png").convert("RGBA")
        cx = gx + 20 + i * 120
        cy = y0 + 90
        d.ellipse((cx - 42, cy - 42, cx + 42, cy + 42), fill=(30, 36, 40), outline=(150, 120, 60), width=2)
        s = _tint(g.resize((56, 56), Image.LANCZOS), gold)
        sh.paste(s, (cx - 28, cy - 28), s)
        s2 = _tint(g.resize((44, 44), Image.LANCZOS), gold)
        sh.paste(s2, (cx - 22, cy + 60), s2)
    big = _tint(Image.open(UI / "meta_icon_inherit.png").convert("RGBA").resize((200, 200), Image.LANCZOS), gold)
    sh.paste(big, (gx + 610, y0 + 30), big)
    # 卡背：原色 + 灰度版按天阶 / 神阶染色 + 光效
    y1 = 360
    d.text((24, y1 - 30), "卡背（原色 · mono×天阶 · mono×神阶）与光效 rays / glow / sparkle（加色叠在深底上，染金 / 紫）", fill=(230, 220, 190), font=f)
    cb = Image.open(OUT / "card_back.png").convert("RGBA").resize((228, 342), Image.LANCZOS)
    mono = Image.open(OUT / "card_back_mono.png").convert("RGBA").resize((228, 342), Image.LANCZOS)
    # 卡背只留一半高（小样版面有限），看纹样够了
    for i, im in enumerate([cb, _tint(mono, TIER_COL[3]), _tint(mono, TIER_COL[4])]):
        crop = im.crop((0, 0, 228, 342))
        sh.paste(crop.crop((0, 0, 228, 360 - 18)), (24 + i * 244, y1), crop.crop((0, 0, 228, 360 - 18)))
    fxx = 780
    r = Image.open(FX / "rays.png").convert("RGBA").resize((320, 320), Image.LANCZOS)
    sh = _add(sh, r, (fxx, y1 - 4), TIER_COL[4])
    g = Image.open(FX / "glow.png").convert("RGBA").resize((180, 180), Image.LANCZOS)
    sh = _add(sh, g, (fxx + 330, y1 + 60), TIER_COL[3])
    sp = Image.open(FX / "sparkle.png").convert("RGBA")
    sh = _add(sh, sp, (fxx + 530, y1 + 30), (1.0, 0.9, 0.6))
    sh = _add(sh, sp.resize((64, 64), Image.LANCZOS), (fxx + 690, y1 + 60), (1, 1, 1))
    # 神阶翻牌合成示意：放射光 + 化龙图标 + 闪点
    comp_x, comp_y = fxx + 520, y1 + 150
    sh = _add(sh, r.resize((260, 260), Image.LANCZOS), (comp_x, comp_y - 70), TIER_COL[4])
    hl = Image.open(OUT / "icons" / "hualong.png").convert("RGBA").resize((150, 150), Image.LANCZOS)
    sh.paste(hl, (comp_x + 55, comp_y - 15), hl)
    sh = _add(sh, sp.resize((48, 48), Image.LANCZOS), (comp_x + 180, comp_y - 30), (1, 0.95, 0.7))
    PREVIEW.mkdir(parents=True, exist_ok=True)
    out = PREVIEW / "inherit_assets.jpg"
    sh.save(out, quality=88)
    print("wrote", out.relative_to(ROOT).as_posix())


if __name__ == "__main__":
    what = sys.argv[1] if len(sys.argv) > 1 else "all"
    if what in ("all", "img"):
        images()
    if what in ("all", "sfx"):
        sfx()
    if what in ("all", "img", "sheet"):
        contact_sheet()
