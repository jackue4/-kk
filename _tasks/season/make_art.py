"""SEASON-01：把 _tasks/season/raw 里的原图裁成游戏里用的图。改了原图就重跑，再 --import。
python -I -X utf8 _tasks/season/make_art.py（在 游戏源码 下跑）
常驻的小图进 assets/ui/season，只有打开都市计划才用的大图进 content/common_season/textures（按需下载）。"""
import os
import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

RAW = "_tasks/season/raw/"
MAIN = "assets/ui/season/"
PACK = "content/common_season/textures/"


def load(name):
    im = Image.open(RAW + name + ".webp")
    if im.mode != "RGBA":
        return im.convert("RGB")
    a = np.array(im)
    # 抠图边缘常有 250 上下的「几乎不透明」，叠在暗底上会透出一层灰
    a[..., 3] = np.where(a[..., 3] >= 246, 255, np.where(a[..., 3] <= 6, 0, a[..., 3]))
    a[a[..., 3] == 0] = 0
    return Image.fromarray(a, "RGBA")


def bounds(im):
    return im.getchannel("A").point(lambda v: 255 if v > 24 else 0).getbbox()


def islands(im, cols, rows):
    """按格子切，再收到各自的实际范围。相邻两件会越过格线，所以按连通块归到中心所在的格。"""
    from collections import deque
    small = im.resize((im.width // 4, im.height // 4), Image.BOX)
    solid = np.array(small.getchannel("A")) > 20
    seen = np.zeros(solid.shape, int)
    groups, n = {}, 0
    for y, x in zip(*np.nonzero(solid)):
        if seen[y, x]:
            continue
        n += 1
        q, pts = deque([(y, x)]), []
        seen[y, x] = n
        while q:
            cy, cx = q.popleft()
            pts.append((cy, cx))
            for ny, nx in ((cy + 1, cx), (cy - 1, cx), (cy, cx + 1), (cy, cx - 1)):
                if 0 <= ny < solid.shape[0] and 0 <= nx < solid.shape[1] and solid[ny, nx] and not seen[ny, nx]:
                    seen[ny, nx] = n
                    q.append((ny, nx))
        if len(pts) < 12:
            continue
        p = np.array(pts)
        c = ((p[:, 0].min() + p[:, 0].max()) / 2, (p[:, 1].min() + p[:, 1].max()) / 2)
        cell = min(int(c[0] * rows / solid.shape[0]), rows - 1) * cols + min(int(c[1] * cols / solid.shape[1]), cols - 1)
        groups.setdefault(cell, []).append(n)
    out = []
    for k in range(cols * rows):
        mask = np.isin(seen, groups.get(k, []))
        m = Image.fromarray((mask * 255).astype("uint8")).filter(ImageFilter.MaxFilter(3)).resize(im.size, Image.NEAREST)
        a = np.array(im)
        a[np.array(m) == 0] = 0
        one = Image.fromarray(a, "RGBA")
        out.append(one.crop(bounds(one)))
    return out


def groups(im):
    """连在一起的每一块：[多大, 范围, 放宽一圈的蒙版]"""
    a = np.array(im.getchannel("A")) > 60
    seen, out = np.zeros(a.shape, bool), []
    for y, x in zip(*np.nonzero(a)):
        if seen[y, x]:
            continue
        todo, one = [(y, x)], np.zeros(a.shape, bool)
        seen[y, x] = True
        while todo:
            cy, cx = todo.pop()
            one[cy, cx] = True
            for ny, nx in ((cy + 1, cx), (cy - 1, cx), (cy, cx + 1), (cy, cx - 1)):
                if 0 <= ny < a.shape[0] and 0 <= nx < a.shape[1] and a[ny, nx] and not seen[ny, nx]:
                    seen[ny, nx] = True
                    todo.append((ny, nx))
        m = Image.fromarray((one * 255).astype("uint8"))
        out.append([int(one.sum()), m.getbbox(), m.filter(ImageFilter.MaxFilter(7))])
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


os.makedirs(MAIN, exist_ok=True)
os.makedirs(PACK, exist_ok=True)

# 奖励小图拼一张，4 × 3 格，每格 192。顺序和 sp_art.gd 的 ICONS 一致
S = 192
crates, tokens = islands(load("crates"), 3, 2), islands(load("tokens"), 3, 2)
order = crates + tokens
sheet = Image.new("RGBA", (S * 4, S * 3))
for i, im in enumerate(order):
    sheet.paste(fit(im, S, S, 0.03), (S * (i % 4), S * (i // 4)))
save(sheet, MAIN + "icons.webp")
pig = islands(load("pigeons"), 2, 1)
# 普通档那只去色，进阶档那只留颜色
g = fit(pig[0], 384, 384)
save(Image.merge("RGBA", [g.convert("L").point(lambda v: min(int(v * 0.86 + 34), 255))] * 3 + [g.getchannel("A")]), MAIN + "pigeon_a.webp")
save(fit(pig[1], 448, 448), MAIN + "pigeon_b.webp")
# 一色的鸽子标：白底黑缝的图，亮度直接当透明度
mk = load("mark").convert("L")
mk = mk.crop(mk.point(lambda v: 255 if v > 24 else 0).getbbox())
white = Image.merge("RGBA", [Image.new("L", mk.size, 255)] * 3 + [mk.point(lambda v: 0 if v < 10 else (255 if v > 245 else v))])
mark = fit(white, 384, 384)
save(mark, MAIN + "mark.webp", 95)
# 拆成两半好让翅膀扇起来：左边一格是身子，右边一格是两只翅膀，位置都和整张里一样
parts = Image.new("RGBA", (768, 384))
wing = Image.new("L", mark.size)
for one in groups(mark):
    x0, _y0, x1, _y1 = one[1]
    if one[0] > 10000 and (x1 < 160 or x0 > 224):
        wing = ImageChops.lighter(wing, one[2])
body = mark.copy()
body.putalpha(ImageChops.subtract(mark.getchannel("A"), wing))
both = mark.copy()
both.putalpha(ImageChops.multiply(mark.getchannel("A"), wing))
parts.paste(body, (0, 0))
parts.paste(both, (384, 0))
save(parts.resize((640, 320), Image.LANCZOS), MAIN + "mark_parts.webp", 95)

save(load("poster").resize((640, 960), Image.LANCZOS), PACK + "poster_winter.webp")
save(load("shop"), PACK + "shop.webp", 90)
# 弹窗和空行上的两只：升级时吹哨的列车长、任务做完了趴在票上睡
con, nap = load("conductor"), load("nap")
save(fit(con.crop(bounds(con)), 448, 448), MAIN + "conductor.webp")
nap = nap.crop(bounds(nap))
save(nap.resize((480, round(480 * nap.height / nap.width)), Image.LANCZOS), MAIN + "nap.webp")


def hole(im):
    """挂孔有的图是抠空的，有的填了白，一律抠空"""
    a = np.array(im)
    h, w = a.shape[:2]
    y, x = int(h * 0.055), w // 2
    if a[y, x, 3] < 128:
        return im
    lum = a[..., :3].min(axis=2) > 200
    todo, seen = [(y, x)], np.zeros((h, w), bool)
    while todo:
        cy, cx = todo.pop()
        if 0 <= cy < h * 0.15 and 0 <= cx < w and lum[cy, cx] and not seen[cy, cx]:
            seen[cy, cx] = True
            todo += [(cy + 1, cx), (cy - 1, cx), (cy, cx + 1), (cy, cx - 1)]
    m = Image.fromarray((seen * 255).astype("uint8")).filter(ImageFilter.MaxFilter(3))
    a[np.array(m) > 0] = 0
    return Image.fromarray(a, "RGBA")


# 四季赠礼用到的十五张吊卡，一律压成同一个尺寸，字在游戏里写
CARDS = {
    "cards_a": ["jingang_fozhang", "rongyan_bengquan", "zidian_shuangzhan"],
    "cards_b": ["tianyu_jianjue", "canghai_mingzhu", "yinhun_ling"],
    "cards_c": ["baixiao_yufeng", "xuantie_benleiquan", "lihuo_hulu"],
    "cards_d": ["liuli_huti", "jinmang_poxie", "chiji_xuechi"],
    "cards_e": ["xukong_sheshi", "youzhang_shihun", "zhenyue_shanyin"],
}
for src, ids in CARDS.items():
    for k, im in zip(ids, islands(load(src), 3, 1)):
        print(k, im.size, round(im.width / im.height, 3))
        save(hole(im).resize((340, 720), Image.LANCZOS), PACK + "card_%s.webp" % k)


# ---------------------------------------------------------------- 底纹：只有透明度的单色印花，颜色在游戏里染
def lum(im):
    return np.array(im.convert("L")).astype(float)


def ink(a):
    """透明度图（0~1）变成白色贴图"""
    m = Image.fromarray((np.clip(a, 0, 1) * 255).astype("uint8"))
    return Image.merge("RGBA", [Image.new("L", m.size, 255)] * 3 + [m])


def step(v, lo, hi):
    t = np.clip((v - lo) / (hi - lo), 0, 1)
    return t * t * (3 - 2 * t)


# print.webp：5 × 4 格，每格 192。前 12 格是图案，接着四枚校章（圈 + 字）、空圈、网点。顺序和 sp_art.gd 的 PRINTS 一致
P = 192
cells = []
mo = load("motifs")
cw, ch = mo.width / 4, mo.height / 3
for i in range(12):
    x, y = i % 4, i // 4
    one = mo.crop((round(cw * x), round(ch * y), round(cw * (x + 1)), round(ch * (y + 1))))
    one = ink(step(lum(one), 120, 215))
    one = one.crop(bounds(one)).rotate(8, Image.BICUBIC, expand=True)
    cells.append(fit(one.crop(bounds(one)), P, P, 0.04))


def ring(tx=""):
    k = 4
    im = Image.new("L", (P * k, P * k), 0)
    d = ImageDraw.Draw(im)
    d.ellipse([6 * k, 6 * k, (P - 6) * k, (P - 6) * k], outline=255, width=11 * k)
    if tx:
        f = ImageFont.truetype("assets/fonts/RoundUI-Bold.subset.otf", 112 * k)
        b = d.textbbox((0, 0), tx, font=f)
        d.text(((P * k - b[0] - b[2]) / 2, (P * k - b[1] - b[3]) / 2), tx, fill=255, font=f)
        im = im.rotate(8, Image.BICUBIC)
    m = im.resize((P, P), Image.LANCZOS)
    return Image.merge("RGBA", [Image.new("L", m.size, 255)] * 3 + [m])


cells += [ring(t) for t in "超能学院"] + [ring()]
# 网点：往右下越来越大
k, gap = 4, 12
im = Image.new("L", (P * k, P * k), 0)
d = ImageDraw.Draw(im)
for j in range(P // gap * 2 + 2):
    for i in range(P // gap + 2):
        x, y = i * gap + (gap / 2 if j % 2 else 0), j * gap / 2
        r = 4.6 * max(0.0, min(1.0, (x * 0.7 + y * 0.5) / P - 0.12)) ** 0.8
        r *= min(1.0, x / 60) * min(1.0, y / 60)      # 上边和左边淡没，摆在大块里才没有直边
        if r > 0.5:
            d.ellipse([(x - r) * k, (y - r) * k, (x + r) * k, (y + r) * k], fill=255)
m = im.resize((P, P), Image.LANCZOS)
cells.append(Image.merge("RGBA", [Image.new("L", m.size, 255)] * 3 + [m]))
sheet = Image.new("RGBA", (P * 5, P * 4), (255, 255, 255, 0))
for i, c in enumerate(cells):
    sheet.paste(c, (P * (i % 5), P * (i // 5)))
save(sheet, MAIN + "print.webp", 90)


def solid(l):
    """剪影：亮的地方连成一片，里头的黑线和洞填上"""
    im = Image.fromarray(((l > 26) * 255).astype("uint8"))
    im = im.filter(ImageFilter.MaxFilter(15)).filter(ImageFilter.MinFilter(15))
    big = Image.new("L", (im.width + 2, im.height + 2), 0)
    big.paste(im, (1, 1))
    ImageDraw.floodfill(big, (0, 0), 128)
    m = Image.fromarray(((np.array(big.crop((1, 1, im.width + 1, im.height + 1))) != 128) * 255).astype("uint8"))
    return step(np.array(m.filter(ImageFilter.GaussianBlur(4))).astype(float), 118, 168)      # 边上的方台阶磨圆


# tone.webp：印在深色上的两张鸽子脸（亮处实）；印在浅色上的飞鸽和羽毛（线条最深、亮处最浅）；笔刷。位置和 sp_art.gd 的 TONES 一致
tone = Image.new("RGBA", (1024, 1280), (255, 255, 255, 0))
fa = load("tone_faces")
for i, (a, b) in enumerate([(0, 745), (790, 1536)]):
    one = ink(lum(fa.crop((a, 0, b, 1024))) / 216.0)
    one = one.crop(bounds(one))
    # 原图在脖子那儿切断了：靠切口的一边和下沿淡出去，印上去才没有直边
    al = np.array(one.getchannel("A")).astype(float)
    h, w = al.shape
    side, low = step(np.arange(w, dtype=float), 4, w * 0.2), step(np.arange(h, dtype=float), 4, h * 0.2)
    al *= (side[::-1] if i == 0 else side)[None, :] * low[::-1][:, None]
    tone.paste(fit(ink(al / 255.0), 504, 504), (4 + 512 * i, 4))
ba = load("tone_band")
for i, (a, b) in enumerate([(0, 770), (770, 1536)]):
    l = lum(ba.crop((a, 0, b, 1024)))
    m = solid(l)
    one = ink(m * (1.0 - 0.72 * np.clip(l / 205.0, 0, 1)))
    tone.paste(fit(one.crop(bounds(one)), 504, 504), (4 + 512 * i, 516))
sw = load("swash").crop((0, 560, 1536, 1024))
one = ink(step(lum(sw), 90, 200))
one = one.crop(bounds(one)).resize((1016, 248), Image.LANCZOS)
tone.paste(one, (4, 1028))
save(tone, PACK + "tone.webp", 88)

# mural.webp：赠礼页的整面底图。压在底色上下几级之内，字和卡片都不受影响
mu = lum(load("mural"))
mu = (mu - np.median(mu)) / max(np.percentile(mu, 98) - np.percentile(mu, 2), 1.0)
base = np.array([0x17, 0x20, 0x4A], float)
mu = np.array(Image.fromarray((np.clip(mu * 0.5 + 0.5, 0, 1) * 255).astype("uint8")).resize((1280, 853), Image.LANCZOS)).astype(float) / 255.0 - 0.5
rgb = base[None, None, :] * (1.0 + mu[..., None] * 0.62)
save(Image.fromarray(np.clip(rgb, 0, 255).astype("uint8"), "RGB"), PACK + "mural.webp", 90)
