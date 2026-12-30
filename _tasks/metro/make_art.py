"""UI-01：把 _tasks/metro/raw（和都市计划的 _tasks/season/raw）里的原图裁成游戏里用的图。改了原图就重跑，再 --import。
python -I -X utf8 _tasks/metro/make_art.py（在 游戏源码 下跑）
29 张传承吊卡进内容包 common_cards（赠礼页、备战页共用，按需取）；武器、店长、底纹进主包 assets/ui/metro。"""
import os
import numpy as np
from collections import deque
from PIL import Image, ImageFilter

RAW = ["_tasks/metro/raw/", "_tasks/season/raw/"]
MAIN = "assets/ui/metro/"
CARDS_TO = "content/common_cards/textures/"
CARD = (400, 848)


def load(name):
    p = next(r + name + ".webp" for r in RAW if os.path.exists(r + name + ".webp"))
    im = Image.open(p)
    if im.mode != "RGBA":
        return im.convert("RGB")
    a = np.array(im)
    # 抠图边缘常有「几乎不透明」的一圈，叠在暗底上会透出一层灰
    a[..., 3] = np.where(a[..., 3] >= 246, 255, np.where(a[..., 3] <= 6, 0, a[..., 3]))
    a[a[..., 3] == 0] = 0
    return Image.fromarray(a, "RGBA")


def bounds(im):
    return im.getchannel("A").point(lambda v: 255 if v > 24 else 0).getbbox()


def columns(im, n):
    """横着一排 n 件，按整列全空的缝切开"""
    solid = (np.array(im.getchannel("A")) > 24).any(axis=0)
    runs, start = [], None
    for x, on in enumerate(list(solid) + [False]):
        if on and start is None:
            start = x
        elif not on and start is not None:
            runs.append([start, x])
            start = None
    while len(runs) > n:      # 碎片并给离得近的那边
        gaps = [runs[i + 1][0] - runs[i][1] for i in range(len(runs) - 1)]
        i = gaps.index(min(gaps))
        runs[i:i + 2] = [[runs[i][0], runs[i + 1][1]]]
    assert len(runs) == n, runs
    out = []
    for a, b in runs:
        one = im.crop((a, 0, b, im.height))
        out.append(one.crop(bounds(one)))
    return out


def fit(im, w, h, pad=0.0):
    k = min(w * (1 - pad * 2) / im.width, h * (1 - pad * 2) / im.height)
    s = im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS)
    out = Image.new("RGBA", (w, h))
    out.paste(s, ((w - s.width) // 2, (h - s.height) // 2))
    return out


def save(im, path, q=92):
    im.save(path, "WEBP", quality=q, method=6, exact=False)
    print(path, im.size, os.path.getsize(path) // 1024, "KB")


def hole(im):
    """挂孔有的图是抠空的，有的填了白，一律抠空"""
    a = np.array(im)
    h, w = a.shape[:2]
    y, x = int(h * 0.055), w // 2
    if a[y, x, 3] < 128:
        return im
    lum = a[..., :3].min(axis=2) > 200
    todo, seen = deque([(y, x)]), np.zeros((h, w), bool)
    while todo:
        cy, cx = todo.pop()
        if 0 <= cy < h * 0.15 and 0 <= cx < w and lum[cy, cx] and not seen[cy, cx]:
            seen[cy, cx] = True
            todo += [(cy + 1, cx), (cy - 1, cx), (cy, cx + 1), (cy, cx - 1)]
    m = Image.fromarray((seen * 255).astype("uint8")).filter(ImageFilter.MaxFilter(3))
    a[np.array(m) > 0] = 0
    return Image.fromarray(a, "RGBA")


CARDS = {
    "cards_a": ["jingang_fozhang", "rongyan_bengquan", "zidian_shuangzhan"],
    "cards_b": ["tianyu_jianjue", "canghai_mingzhu", "yinhun_ling"],
    "cards_c": ["baixiao_yufeng", "xuantie_benleiquan", "lihuo_hulu"],
    "cards_d": ["liuli_huti", "jinmang_poxie", "chiji_xuechi"],
    "cards_e": ["xukong_sheshi", "youzhang_shihun", "zhenyue_shanyin"],
    "cards_f": ["liuxia_fuxianling", "luoying_huifeng", "baiyou_dunxing"],
    "cards_g": ["feipu_ningshuang", "kumu_huichunyin", "hongxian_tongxin"],
    "cards_h": ["tianluo_yinsi", "zhusha_pilidan", "feihua_dunying"],
    "cards_i": ["xuanfeng_pogang", "tayun_bu", "zhuying_feixing"],
    "cards_j": ["hualong", "leishen_zeus"],
}


def lum(im):
    return np.array(im.convert("L")).astype(float)


def ink(a):
    m = Image.fromarray((np.clip(a, 0, 1) * 255).astype("uint8"))
    return Image.merge("RGBA", [Image.new("L", m.size, 255)] * 3 + [m])


def step(v, lo, hi):
    t = np.clip((v - lo) / (hi - lo), 0, 1)
    return t * t * (3 - 2 * t)


os.makedirs(MAIN, exist_ok=True)
os.makedirs(CARDS_TO, exist_ok=True)
tint = {}
for src, ids in CARDS.items():
    for k, im in zip(ids, columns(load(src), len(ids))):
        im = hole(im)
        # 卡面的主色：卡头左上那一块的中间色，页面照它铺底
        a = np.array(im.convert("RGBA")).reshape(im.height, im.width, 4)
        s = a[int(im.height * 0.10):int(im.height * 0.36), int(im.width * 0.06):int(im.width * 0.94)].reshape(-1, 4)
        s = s[s[:, 3] > 200][:, :3].astype(float)
        s = s[s.max(axis=1) - s.min(axis=1) > (30 if k not in ("tianluo_yinsi", "baiyou_dunxing") else 8)]
        tint[k] = "%02x%02x%02x" % tuple(int(v) for v in np.median(s, axis=0))
        print(k, im.size, round(im.width / im.height, 3), tint[k])
        save(im.resize(CARD, Image.LANCZOS), CARDS_TO + "card_%s.webp" % k, 90)
print("TINT", tint)

for nm, im in zip(["fist", "sword", "magic"], columns(load("weapons"), 3)):
    save(fit(im, 448, 448, 0.01), MAIN + "weapon_%s.webp" % nm)
cl = load("clerk")
save(fit(cl.crop(bounds(cl)), 640, 640), MAIN + "clerk.webp")

# print.webp：6 × 6 格，每格 192。前 18 格照抄都市计划那张（顺序不变），后面 12 格是这次新加的。名字和 mt_art.gd 的 PRINTS 一致
P = 192
old = Image.open("_tasks/metro/raw/print_base.webp").convert("RGBA")
cells = [old.crop((P * (i % 5), P * (i // 5), P * (i % 5) + P, P * (i // 5) + P)) for i in range(18)]
mo = load("motifs")
cw, ch = mo.width / 4, mo.height / 3
for i in range(12):
    x, y = i % 4, i // 4
    one = ink(step(lum(mo.crop((round(cw * x), round(ch * y), round(cw * (x + 1)), round(ch * (y + 1))))), 120, 215))
    one = one.crop(bounds(one)).rotate(8, Image.BICUBIC, expand=True)
    cells.append(fit(one.crop(bounds(one)), P, P, 0.04))
sheet = Image.new("RGBA", (P * 6, P * 6), (255, 255, 255, 0))
for i, c in enumerate(cells):
    sheet.paste(c, (P * (i % 6), P * (i // 6)))
save(sheet, MAIN + "print.webp", 90)
