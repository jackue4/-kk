"""装备占位图标加工（2026-12-10）：gear_icons.gd 用 miniw_assets 模型拍的 512 透明底原图 → assets/ui/gear/ 的整套占位图。
用法：python -I make_gear_icons.py <原图目录> <输出目录 = <项目>/assets/ui/gear>
  · item_<套装>_<部位>.png：按套装主色做「墨 → 主色 → 白」三段映射（留一点原色），裁边 + 墨线描边 + 淡投影，256 见方；
  · item_plain_<部位>.png：散件（普通 / 精良）用灰白 + 天青；
  · slot_<部位>.png：空槽纯白剪影。
美术正式图（docs/装备系统方案/2026-12-10-装备美术需求清单.md）交来后直接覆盖同名文件即可，代码不用改。
"""
import os
import sys

import numpy as np
from PIL import Image, ImageFilter

src, dst = sys.argv[1], sys.argv[2]
os.makedirs(dst, exist_ok=True)
INK = (22, 26, 38)
S = 256
# 部位 → 原图名（gear_icons.gd 拍的 key）
SLOT_SRC = {"badge": "core2", "glove": "glove2", "watch": "w_radio", "core": "core", "goggle": "goggle"}
# 套装主色（同 scripts/gear/gear_defs.gd 的 SETS.col）；plain = 散件
SET_COL = {
    "plain": (188, 198, 214),      # 散件：灰白（和归途 / 壁垒的青色分开）
    "assault": (255, 122, 47), "homebound": (60, 200, 255), "scavenger": (156, 207, 31), "ironfist": (255, 176, 46),
    "bladedance": (47, 107, 255), "chant": (155, 92, 255), "symbiosis": (255, 61, 139), "bulwark": (39, 183, 216),
}


def prep(path):
    im = Image.open(path).convert("RGBA")
    a = im.split()[3]
    bb = a.point(lambda v: 255 if v > 10 else 0).getbbox()
    im = im.crop(bb)
    w, h = im.size
    side = int(max(w, h) * 1.12)
    sq = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    sq.paste(im, ((side - w) // 2, (side - h) // 2))
    inner = 226
    sq = sq.resize((inner, inner), Image.LANCZOS)
    body = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    body.paste(sq, ((S - inner) // 2, (S - inner) // 2))
    return body


def tint(body, col):
    arr = np.asarray(body).astype(np.float32) / 255.0
    rgb, al = arr[..., :3], arr[..., 3:]
    lum = (rgb[..., 0] * 0.3 + rgb[..., 1] * 0.59 + rgb[..., 2] * 0.11)[..., None]
    lum = np.clip((lum - 0.12) / 0.8, 0.0, 1.0)
    # 亮的模型（徽章 / 核心）别洗成一片白：每张按自己的亮度分布拉到 5% ~ 95%，再压一点高光
    m = al[..., 0] > 0.2
    if m.any():
        lo_q, hi_q = np.percentile(lum[m], 5), np.percentile(lum[m], 95)
        lum = np.clip((lum - lo_q) / max(hi_q - lo_q, 1e-3), 0.0, 1.0)
    lum = lum ** 1.25
    ink = np.array(INK, np.float32) / 255.0
    c = np.array(col, np.float32) / 255.0
    white = np.array((1.0, 1.0, 0.98), np.float32)
    lo = ink + (c - ink) * np.clip(lum / 0.62, 0, 1)
    hi = c + (white - c) * np.clip((lum - 0.62) / 0.38, 0, 1) * 0.8
    out = np.where(lum < 0.62, lo, hi)
    out = out * 0.85 + rgb * 0.15
    res = np.concatenate([np.clip(out, 0, 1), al], axis=-1)
    return Image.fromarray((res * 255).astype(np.uint8), "RGBA")


def finish(body):
    canvas = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    al = body.split()[3]
    sh = al.filter(ImageFilter.GaussianBlur(5)).point(lambda v: int(v * 0.28))
    shadow = Image.new("RGBA", (S, S), INK + (0,))
    shadow.putalpha(sh)
    canvas.alpha_composite(shadow, (0, 5))
    ring = al.point(lambda v: 255 if v > 40 else 0).filter(ImageFilter.MaxFilter(7)).filter(ImageFilter.GaussianBlur(0.7))
    edge = Image.new("RGBA", (S, S), INK + (0,))
    edge.putalpha(ring.point(lambda v: int(v * 0.95)))
    canvas.alpha_composite(edge)
    canvas.alpha_composite(body)
    return canvas


for slot, key in SLOT_SRC.items():
    body = prep(os.path.join(src, key + ".png"))
    for sid, col in SET_COL.items():
        finish(tint(body, col)).save(os.path.join(dst, "item_%s_%s.png" % (sid, slot)))
    # 空槽剪影：纯白
    al = body.split()[3].point(lambda v: 255 if v > 40 else 0)
    sil = Image.new("RGBA", (S, S), (255, 255, 255, 0))
    sil.putalpha(al)
    sil.save(os.path.join(dst, "slot_%s.png" % slot))
    print(slot, "←", key)
