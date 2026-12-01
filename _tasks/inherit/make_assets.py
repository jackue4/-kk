"""上古传承（scripts/inherit/）的美术 + 音效素材加工。原图 / 原声都在 _tasks/inherit/raw/（有 .gdignore，不进包）。

生成服务：image-gen MCP（2026-11-26）。图：gpt-image-2（edit_image 以 Q 弹灵丹图标 hualong.png 为画风参考；后面几张以第一张兽骨为参考）；
音效：generate_sound_effects（elevenlabs-sound）。提示词全在下面 PROMPTS / SFX_PROMPTS 里，换哪张就拿提示词重出、放回 raw/ 同名文件，再跑一遍本脚本。

  python -I _tasks/inherit/make_assets.py            全部（图 + 音效 + 小样）
  python -I _tasks/inherit/make_assets.py img        只加工图
  python -I _tasks/inherit/make_assets.py sfx        只加工音效
  python -I _tasks/inherit/make_assets.py sheet      只出小样 _shots/preview/inherit_assets.jpg
之后：<godot> --headless --path . --import

产出（路径 / 尺寸 / 用途）：
  assets/inherit/mats/shougu.png    192²  兽骨（材料，InheritDefs.MAT_ICON）
  assets/inherit/mats/lingjing.png  192²  灵晶
  assets/inherit/mats/guhun.png     192²  古魂（稀有）
  assets/inherit/mats/shard.png     192²  传承碎片：白 / 中性灰的晶片，引擎 modulate 成品阶色（InheritDefs.SHARD_ICON）
  assets/inherit/mats/shard_0..4.png 192² 同一晶片按 TIERS[t].col 预先染好、保住白色高光（想要更亮的碎片就用这五张，不用再 modulate）
  assets/inherit/card_back.png      512×768  卡背（深靛漆底 + 金线八卦 / 祥云，圆角透明）
  assets/inherit/card_back_mono.png 512×768  同一卡背的灰度版（底暗、纹亮），modulate 成任意品阶色
  assets/inherit/rays.png           512²  放射光（白 + 透明度；加色混合 / 普通混合都行，modulate 染色）
  assets/inherit/glow.png           256²  柔光圆斑（白 + 透明度）
  assets/inherit/sparkle.png        128²  四芒星闪点（金粉 / 闪光粒子，白 + 透明度）
  （fix2：原来还有 mat_shougu / mat_lingjing / mat_guhun / shard.png 四个和 mats/ 一模一样的副本，没人引用却会进网页包，
    已挪到 _tasks/inherit/raw/unused_dups/，这里也不再生成）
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
MATS = OUT / "mats"
FX = OUT                       # 光效直接放 assets/inherit/（素材单子上的名字：rays.png）
UI = ROOT / "assets" / "ui"
AUD = ROOT / "assets" / "audio" / "inherit"
PREVIEW = ROOT / "_shots" / "preview"

## 品阶色：照 scripts/inherit/inherit_defs.gd 的 TIERS[t].col
TIER_COL = [(0.86, 0.89, 0.94), (0.2, 1.0, 0.58), (0.22, 0.6, 1.0), (0.8, 0.34, 1.0), (1.0, 0.76, 0.18)]

# ---------------------------------------------------------------- 提示词（备查 / 重出用）

STYLE_REF = ("Use the reference picture ONLY as a style guide for rendering (same glossy soft 3D squishy-toy look, chibi cuteness, "
             "strong white specular highlights, shiny gold trim, vivid saturated colours). Do not draw a bone. ")
PROMPTS = {
    # edit_image(gpt-image-2)，参考图 = assets/inherit/icons/hualong.png 缩成 192 px 的白底 JPEG
    "mat_shougu": "Use the reference picture ONLY as a style guide (do not copy the dragon). Create a brand-new single mobile-game item icon in exactly the same rendering style: glossy soft 3D render like squishy jelly / clay toy, cute chibi proportions, thick rounded shapes, vivid saturated colours, soft studio lighting with strong white specular highlights, polished shiny gold trim. Subject: \"beast bone\" crafting material - one chunky cartoon beast bone with big rounded knobby ends, lying diagonally, crossed behind by one curved white fang; ivory-cream bone colour with warm tan shading and a few faint cracks; wrapped around its middle a shiny gold band with a small round gold medallion bearing a tiny paw print; a small cute content smiling face with closed happy eyes on the bone. Single object, centered, fully visible, fills about 80 percent of the square frame, pure plain white background, no ground shadow, no text, no letters, no border, no frame.",
    # 下面三张：edit_image(gpt-image-2)，image_url = 上面兽骨那张的 request_id（2b380dfa-…）
    "mat_lingjing": STYLE_REF + "Create a brand-new single mobile-game item icon: \"spirit crystal\" crafting material - a cute cluster of three glossy translucent faceted crystals growing from one rounded base: one big chubby crystal in the middle and two smaller ones leaning out to the sides, vivid aqua-cyan to turquoise with a soft inner glow and a hint of lavender at the tips, clean sharp facets with rounded edges like hard candy; on the big crystal a small cute smiling face with happy closed eyes and rosy cheeks; around the base a shiny gold ring band with a small diamond-shaped gold medallion holding a tiny cyan gem; two or three tiny sparkle stars around it. Single object, centered, fully visible, fills about 80 percent of the square frame, pure plain white background, no ground shadow, no text, no letters, no border.",
    "mat_guhun": STYLE_REF + "Create a brand-new single mobile-game item icon: \"ancient soul\" - a rare legendary crafting material: a round chubby ghost-flame spirit orb, translucent glowing jelly body in deep royal violet fading to electric cyan-white at its bright glowing core, the top curling up into a wispy spirit-flame tip with a swirling ghostly tail on one side; it wears a tiny ancient golden crown-like headdress with a jade bead; a cute mysterious face with two glowing cyan eyes and a small smile; a shiny gold belt around its middle with a small round gold medallion engraved with a swirl; a few tiny glowing cyan soul sparks floating around it. Strong luminous glow, magical, precious. Single object, centered, fully visible, fills about 80 percent of the square frame, pure plain white background, no ground shadow, no text, no letters, no border.",
    "shard": "Use the reference picture ONLY as a style guide for rendering (same glossy soft 3D render, strong white specular highlights, smooth rounded edges like hard candy). Do not draw a bone, no face, no gold, no colour. Create a brand-new single mobile-game item icon: a \"crystal shard fragment\" - one chunky broken crystal shard standing slightly tilted, a long faceted gem piece with a jagged broken bottom edge and a pointed top, plus two small separate crystal chips floating next to it; the crystal must be completely NEUTRAL: pure white to light silver-grey only, glossy translucent white crystal with clear facets defined by soft grey shading, bright white highlights and a soft inner glow, absolutely no hue (no blue, no purple, no yellow) so it can be tinted later. Single object group, centered, fully visible, fills about 75 percent of the square frame, pure plain white background is NOT allowed - use a flat solid mid-dark grey background (#3a3a3a), no ground shadow, no text, no border.",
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


def flood_bg(is_bg):
    """从四条边上所有背景像素漫水填充，返回「连到边上的背景」的布尔图（主体里的白 / 灰高光不会被抠掉）"""
    m = Image.fromarray((is_bg * 255).astype(np.uint8), "L").copy()
    w, h = m.size
    seeds = [(x, 0) for x in range(0, w, 8)] + [(x, h - 1) for x in range(0, w, 8)] + \
            [(0, y) for y in range(0, h, 8)] + [(w - 1, y) for y in range(0, h, 8)]
    for xy in seeds:
        if m.getpixel(xy) == 255:
            ImageDraw.floodfill(m, xy, 128)
    return np.asarray(m) == 128


def bleed_rgb(rgb, al):
    """半透明边缘的颜色换成往里一点的实色（去掉白底 / 灰底混进来的光晕）"""
    solid = (al > 0.97).astype(np.float32)
    acc = gblur(rgb * solid[..., None], 3.0)
    wsum = gblur(solid, 3.0)[..., None]
    fill = np.where(wsum > 1e-3, acc / np.maximum(wsum, 1e-3), rgb)
    t = np.clip((al - 0.5) / 0.47, 0.0, 1.0)[..., None]      # 越靠外越用往里取的颜色
    return rgb * t + fill * (1.0 - t)


def fit_square(rgba, size=192, margin=12):
    """裁到内容外框，等比缩进 size - 2·margin 的方框，居中"""
    al = rgba[..., 3] / 255.0
    x0, y0, x1, y1 = bbox(al, 0.03)
    piece = Image.fromarray(rgba.astype(np.uint8), "RGBA").crop((x0, y0, x1, y1))
    inner = size - margin * 2
    s = inner / max(piece.width, piece.height)
    pw, ph = max(1, round(piece.width * s)), max(1, round(piece.height * s))
    # 两步缩小（先 2 倍再 LANCZOS）：边缘更干净
    big = piece.resize((pw * 2, ph * 2), Image.LANCZOS).resize((pw, ph), Image.LANCZOS)
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    canvas.paste(big, ((size - pw) // 2, (size - ph) // 2))
    return canvas


def save_png(im, path):
    path.parent.mkdir(parents=True, exist_ok=True)
    im.save(path, optimize=True)
    print("wrote", path.relative_to(ROOT).as_posix(), im.size, "%.0f KB" % (path.stat().st_size / 1024))


def save_white(al, path):
    """白色 + 透明度（游戏里 modulate 染色）"""
    a = (np.clip(al, 0, 1) * 255 + 0.5).astype(np.uint8)
    rgba = np.dstack([np.full_like(a, 255)] * 3 + [a])
    save_png(Image.fromarray(rgba, "RGBA"), path)


# ---------------------------------------------------------------- 彩色图标（白底 → 透明）

def color_icon(raw_name, out_path, size=192, margin=12):
    rgb = np.asarray(Image.open(RAW / f"{raw_name}.png").convert("RGB")).astype(np.float32)
    bg = flood_bg(rgb.min(axis=2) > 236.0)
    al = gblur((~bg).astype(np.float32), 1.6)
    al = np.clip((al - 0.35) / 0.5, 0.0, 1.0)       # 往里收一点，去白边
    rgb = bleed_rgb(rgb, al)
    rgba = np.dstack([rgb, al * 255.0])
    im = fit_square(rgba, size, margin)
    save_png(im, out_path)
    return im


def shard_icon(size=192, margin=14):
    """灰底晶片 → 抠底、去色、拉亮（白 / 中性灰），再按五个品阶各染一张"""
    rgb = np.asarray(Image.open(RAW / "shard.png").convert("RGB")).astype(np.float32)
    corner = np.median(np.concatenate([rgb[:16, :16].reshape(-1, 3), rgb[-16:, -16:].reshape(-1, 3)]), axis=0)
    dist = np.abs(rgb - corner[None, None, :]).max(axis=2)
    bg = flood_bg(dist < 20.0)
    al = gblur((~bg).astype(np.float32), 1.6)
    al = np.clip((al - 0.35) / 0.5, 0.0, 1.0)
    lum = rgb @ np.array([0.299, 0.587, 0.114], dtype=np.float32)
    inside = al > 0.9
    lo, hi = np.percentile(lum[inside], 2), np.percentile(lum[inside], 99.5)
    l = np.clip((lum - lo) / max(hi - lo, 1.0), 0.0, 1.0)
    l = 0.42 + 0.58 * l ** 0.9                       # 最暗的棱面也留在 0.42，染色后不发黑
    # 边缘：灰底混进来的暗边 → 用往里取的亮度
    l3 = bleed_rgb(np.dstack([l, l, l]) * 255.0, al)[..., 0] / 255.0
    neutral = np.dstack([l3 * 255.0] * 3 + [al * 255.0])
    im = fit_square(neutral, size, margin)
    save_png(im, MATS / "shard.png")
    # 预染色版：亮度 × 品阶色，最亮的高光往白推（modulate 做不到这一步）
    a = np.asarray(im).astype(np.float32) / 255.0
    lum2 = a[..., 0]
    hl = np.clip((lum2 - 0.8) / 0.2, 0.0, 1.0) ** 1.5
    for t, col in enumerate(TIER_COL):
        c = np.array(col, dtype=np.float32)
        base = lum2[..., None] * c[None, None, :] * 1.08
        out = base * (1.0 - hl[..., None]) + hl[..., None]
        rgba = np.dstack([np.clip(out, 0, 1) * 255.0, a[..., 3] * 255.0]).astype(np.uint8)
        save_png(Image.fromarray(rgba, "RGBA"), MATS / f"shard_{t}.png")
    return im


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
    for k in ("shougu", "lingjing", "guhun"):
        im = color_icon("mat_" + k, MATS / f"{k}.png")
        # fix2：不再写 assets/inherit/mat_{k}.png 副本（和 mats/ 下的字节一样、没人引用、却会打进网页包；旧副本挪到 _tasks/inherit/raw/unused_dups/）
    sh = shard_icon()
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
    W, H = 1600, 1180
    sh = Image.new("RGB", (W, H), (22, 24, 32))
    d = ImageDraw.Draw(sh)
    f, fs = _font(22), _font(16)
    # 一排：三种材料 + 中性碎片，深底 / 浅底各一遍，旁边放化龙图标作画风对照
    d.text((24, 12), "材料 / 碎片（深底 · 浅纸底 · 右侧化龙 / 沧海明珠图标作画风对照）", fill=(230, 220, 190), font=f)
    items = [MATS / "shougu.png", MATS / "lingjing.png", MATS / "guhun.png", MATS / "shard.png",
             OUT / "icons" / "hualong.png", OUT / "icons" / "canghai_mingzhu.png"]
    labels = ["兽骨 shougu", "灵晶 lingjing", "古魂 guhun", "碎片 shard（中性）", "参照 hualong", "参照 canghai"]
    for i, p in enumerate(items):
        im = Image.open(p).convert("RGBA")
        x = 24 + i * 210
        sh.paste(im, (x, 48), im)
        d.text((x + 6, 244), labels[i], fill=(200, 200, 210), font=fs)
        d.rectangle((x, 270, x + 191, 270 + 191), fill=(236, 228, 210))
        sh.paste(im, (x, 270), im)
    # 碎片按品阶：modulate（引擎默认做法）上排，预染色 shard_t 下排
    y0 = 480
    d.text((24, y0), "碎片：上 = shard × 品阶色（modulate）；下 = 预染 shard_t", fill=(230, 220, 190), font=f)
    neutral = Image.open(MATS / "shard.png").convert("RGBA").resize((128, 128), Image.LANCZOS)
    for t, col in enumerate(TIER_COL):
        x = 24 + t * 150
        m = _tint(neutral, col)
        sh.paste(m, (x, y0 + 36), m)
        pre = Image.open(MATS / f"shard_{t}.png").convert("RGBA").resize((128, 128), Image.LANCZOS)
        sh.paste(pre, (x, y0 + 170), pre)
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
    y1 = 800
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
