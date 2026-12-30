r"""启动演出「涩谷大屏」的素材烘焙。实机截图和品牌原稿 → 游戏和网页共用的贴图、品牌图。

  python -I -X utf8 _tasks/boot_intro/bake.py        （在 游戏源码 下跑，之后跑 build.py，再在 Godot 里 --import）

原稿在 美术资源/05_界面与图标/超能学院_涩谷大屏：涩谷_早 / 午 / 晚 和主角动画是 city_shot.gd 在游戏里拍的（plates.gd、film.gd），校徽、字标、节目图标是生图。
产物：assets/ui/boot/{morning,noon,evening,guide,hero,mark,cards}.webp、网页用的小一号底图 _tasks/boot_intro/web_{morning,noon,evening}.webp、assets/ui/app/{logo,app_icon}.png、品牌母版 svg。
只重烘一部分：bake.py city film cards brand；重拍了底图先 bake.py plates
"""
import importlib.util
import json
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

GAME = Path(__file__).resolve().parents[2]
ART = GAME.parent / "美术资源/05_界面与图标/超能学院_涩谷大屏"
OUT = GAME / "assets/ui/boot"
APP = GAME / "assets/ui/app"
TMP = GAME.parent / "artifacts/boot-signal"
RANGE = 24.0        # 距离场半宽（图集像素）。signal.glsl 的 SDF = 2 * RANGE / 1024，改了要一起改
WHITE, AMBER, COBALT, INK = (255, 255, 255), (255, 176, 46), (47, 107, 255), (9, 16, 38)
SIDE = (10, 26, 84)  # 校徽和字标往左下拉出来的厚度


def read(name):
    return cv2.imdecode(np.fromfile(ART / "原图" / (name + ".png"), np.uint8), cv2.IMREAD_COLOR)


def webp(arr, name, at=None, **kw):
    im = Image.fromarray(arr)
    path = (at or OUT) / (name + ".webp")
    im.save(path, method=6, **kw)
    print(path.name, im.size, path.stat().st_size // 1024, "KB")


def ink(img, up=4):
    """生图的白字放大四倍、磨掉锯齿再取阈值，后面算距离场和描轮廓都用它。"""
    g = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY)
    g = cv2.resize(g, None, fx=up, fy=up, interpolation=cv2.INTER_CUBIC)
    return (cv2.GaussianBlur(g, (0, 0), up * .8) > 127).astype(np.uint8)


def bbox(m):
    ys, xs = np.where(m)
    return xs.min(), ys.min(), xs.max() + 1, ys.max() + 1


def parts(m, least=400):
    n, lab, st, cen = cv2.connectedComponentsWithStats(m)
    return [((lab == i).astype(np.uint8), st[i], cen[i]) for i in range(1, n) if st[i, 4] > least]


def field(m, box, cell, pad):
    """把 box 里的形状等比放进 cell=(宽,高)，四周留 pad，返回距离场字节图和放大倍数。"""
    x0, y0, x1, y1 = box
    w, h = cell
    k = min((w - 2 * pad) / (x1 - x0), (h - 2 * pad) / (y1 - y0))
    gw, gh = int(np.ceil(w / k)), int(np.ceil(h / k))
    ox, oy = int((gw - (x1 - x0)) / 2), int((gh - (y1 - y0)) / 2)
    big = np.zeros((gh, gw), np.uint8)
    big[oy:oy + y1 - y0, ox:ox + x1 - x0] = m[y0:y1, x0:x1]
    d = cv2.distanceTransform(big, cv2.DIST_L2, 5) - cv2.distanceTransform(1 - big, cv2.DIST_L2, 5)
    d = cv2.resize(d, (w, h), interpolation=cv2.INTER_AREA) * k
    return np.clip(127.5 + d / RANGE * 127.5, 0, 255).round().astype(np.uint8)


def path_of(m, dx, dy, k, eps):
    out = []
    for c in cv2.findContours(m, cv2.RETR_CCOMP, cv2.CHAIN_APPROX_NONE)[0]:
        p = cv2.approxPolyDP(c, eps, True)[:, 0]
        if len(p) > 2:
            out.append("M" + "L".join("%.1f %.1f" % ((x - dx) * k, (y - dy) * k) for x, y in p) + "Z")
    return "".join(out)


# ---------------------------------------------------------------- 品牌：校徽、字标、miniwan
def brand():
    e = ink(read("校徽"))
    comp = parts(e)
    box = bbox(e)
    big = sorted([c for c in comp if c[2][1] > e.shape[0] * .5], key=lambda c: -c[1][4])[:2]
    left, right = sorted((c[0] for c in big), key=lambda m: np.where(m)[1].mean())
    cap = np.clip(e - left - right, 0, 1).astype(np.uint8)
    # 两页书中间的负形就是闪电
    bolt = np.zeros_like(e)
    cut = e.shape[0] * .001
    mid = (box[0] + box[2]) // 2
    lip = np.where(cap[:, mid - 200:mid + 200].any(axis=1))[0].max() + 60       # 帽檐最低点往下留一条缝，别把帽子和书粘在一起
    for y in range(lip, e.shape[0]):
        a, b = np.where(left[y])[0], np.where(right[y])[0]
        if len(a) and len(b) and b.min() - a.max() > cut:
            bolt[y, a.max() + 1:b.min()] = 1
    bolt = max(parts(cv2.erode(bolt, np.ones((9, 9), np.uint8))), key=lambda c: c[1][4])[0]
    # 两页书往下没有合上，缝到底是敞开的：照原稿两条边的走势收成一个尖
    cv2.fillPoly(bolt, [np.array([(546, 1096), (579, 1096), (529, 1178)], np.int32) * 4], 1)
    hull = cv2.morphologyEx(e | bolt, cv2.MORPH_CLOSE, np.ones((121, 121), np.uint8))

    w = ink(read("字标"))
    wb = bbox(w)
    # 「能」右下那道闪电，尖角通到字外不是封闭的洞，按原稿量出来的六个点填
    wbolt = np.zeros_like(w)
    tip = np.array([(731.8, 574.2), (721, 609), (764.5, 607.5), (694, 679.2), (707, 633.2), (674.2, 633)]) * 4
    cv2.fillPoly(wbolt, [tip.round().astype(np.int32)], 1)

    n = ink(read("miniwan字标"))
    n[638 * 4:] = 0         # 原稿的字脚高低差了二十来像素，齐到同一条线
    cv2.fillPoly(n, [np.array([(896, 645), (918, 566), (940, 645)], np.int32) * 4], 0)      # 皇冠底下开一道口，先是 W 再是皇冠
    nb = bbox(n)
    letters, cube, spark = np.zeros_like(n), np.zeros_like(n), np.zeros_like(n)
    for m, st, cen in parts(n):
        if cen[1] < nb[1] + (nb[3] - nb[1]) * .36 and st[3] < (nb[3] - nb[1]) * .45:
            if cen[0] < (nb[0] + nb[2]) / 2 - (nb[2] - nb[0]) * .12:
                cube |= m
            else:
                spark |= m
        else:
            letters |= m

    mark = np.zeros((1024, 1024, 3), np.uint8)
    for i, m in enumerate((letters, cube, spark)):
        mark[0:288, :, i] = field(m, nb, (1024, 288), 28)
    for i, m in enumerate((w, wbolt)):
        mark[288:576, :, i] = field(m, wb, (1024, 288), 28)
    for i, m in enumerate((cap, left, right)):
        mark[576:1024, 0:448, i] = field(m, box, (448, 448), 34)
    for i, m in enumerate((bolt, hull)):
        mark[576:1024, 448:896, i] = field(m, box, (448, 448), 34)
    webp(mark, "mark", lossless=True, quality=100)

    # ---- 品牌母版 svg
    def svg(name, shapes, vb):
        body = "".join('<path fill="%s" fill-rule="evenodd" d="%s"/>' % s for s in shapes)
        (ART / (name + ".svg")).write_text('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d">%s</svg>\n' % (*vb, body), encoding="utf-8")
    k = .25
    dim = lambda b: (round((b[2] - b[0]) * k), round((b[3] - b[1]) * k))
    svg("校徽", [("#fff", path_of(e, box[0], box[1], k, 3)), ("#ffb02e", path_of(bolt, box[0], box[1], k, 3))], dim(box))
    svg("字标_超能学院", [("#fff", path_of(w, wb[0], wb[1], k, 1.6)), ("#ffb02e", path_of(wbolt, wb[0], wb[1], k, 2))], dim(wb))
    svg("字标_miniwan", [("#fff", path_of(n, nb[0], nb[1], k, 1.6))], dim(nb))

    # ---- 游戏里用的两张品牌图
    def sheet(img, m, b, x, y, h):
        """整张画布大小的形状：b 缩到高 h，放在 x, y。"""
        im = Image.new("L", img.size)
        im.paste(Image.fromarray(m[b[1]:b[3], b[0]:b[2]] * 255).resize((round((b[2] - b[0]) * h / (b[3] - b[1])), h), Image.LANCZOS), (x, y))
        return np.array(im)

    def grow(a, px):
        return (np.clip(px + .5 - cv2.distanceTransform((a < 128).astype(np.uint8), cv2.DIST_L2, 5), 0, 1) * 255).astype(np.uint8)

    def build(img, body, amber, x, y, h, b, line, depth):
        """和开场画面同一套做法：厚度 → 墨边 → 白 → 琥珀。depth 是厚度占字高的比例。"""
        fat = grow(np.maximum(a := sheet(img, body, b, x, y, h), g := sheet(img, amber, b, x, y, h)), line)
        side = fat.copy()
        n_ = max(1, round(h * depth))
        for i in range(1, n_ + 1):
            side = np.maximum(side, np.roll(fat, (round(i * 1.24), -i), (0, 1)))
        for shape, col in ((side, SIDE), (fat, INK), (a, WHITE), (g, AMBER)):
            lay = Image.new("RGBA", img.size, col + (0,))
            lay.putalpha(Image.fromarray(shape))
            img.alpha_composite(lay)

    S = 3
    logo = Image.new("RGBA", (800 * S, 350 * S))
    # 左边 124×186 的格子是载入页裁徽标用的（vivid/load_screen.gd 的 SHIELD），校徽连厚度要整个落在里面
    build(logo, e, bolt, 42 * S, 110 * S, 118 * S, box, 4 * S, .05)
    hh = round(596 * S * (wb[3] - wb[1]) / (wb[2] - wb[0]))
    build(logo, w, wbolt, 180 * S, 104 * S, hh, wb, 4 * S, .04)
    logo.resize((800, 350), Image.LANCZOS).save(APP / "logo.png", optimize=True)

    N = 1024
    icon = Image.new("RGBA", (N, N))
    ImageDraw.Draw(icon).rounded_rectangle((0, 0, N - 1, N - 1), 220, fill=COBALT + (255,))
    eh = 700
    ew = round(eh * (box[2] - box[0]) / (box[3] - box[1]))
    build(icon, e, bolt, (N - ew) // 2 + 14, (N - eh) // 2 - 16, eh, box, 12, .05)
    icon.resize((512, 512), Image.LANCZOS).quantize(128, Image.Quantize.FASTOCTREE).save(APP / "app_icon.png", optimize=True)
    for f in ("logo.png", "app_icon.png"):
        print(f, (APP / f).stat().st_size // 1024, "KB")


# ---------------------------------------------------------------- 涩谷：同一个机位的早、午、晚三张底，一张说明图
def shot(name):
    return cv2.imdecode(np.fromfile(ART / "原图" / (name + ".png"), np.uint8), cv2.IMREAD_COLOR)[..., ::-1]


def plates():
    """重拍以后才用：plates.gd 拍的四块拼成一整张，连远近图一起放进原稿目录（会盖掉旧原稿）。"""
    src = TMP / "city"
    for name, out in (("morning", "涩谷_早"), ("noon", "涩谷_午"), ("evening", "涩谷_晚")):
        tile = [Image.open(src / ("%s_%d.png" % (name, i))).convert("RGB") for i in range(4)]
        w, h = tile[0].size
        im = Image.new("RGB", (w * 2, h * 2))
        for i, t in enumerate(tile):
            im.paste(t, (i % 2 * w, i // 2 * h))
        im.save(ART / "原图" / (out + ".png"))
    Image.open(src / "noon_depth.png").convert("RGB").save(ART / "原图/涩谷_远近.png")


def grade(im, name, far):
    """定机位的小修。早上：天边泛一层淡桃色、远处蒙一点暖雾，和中午拉开；晚上：山脊上一条漏出来的黑边补掉。重拍以后要重新看一眼"""
    a = np.array(im).astype(np.float32)
    h, w = a.shape[:2]
    if name == "morning":
        depth, sky = (cv2.resize(far[..., i], (w, h), interpolation=cv2.INTER_LINEAR).astype(np.float32) for i in (0, 1))
        sky = (sky / 255)[..., None]
        y = np.linspace(0, 1, h, dtype=np.float32)[:, None, None]
        peach = np.array((255, 222, 190), np.float32)
        a = a * (1 - sky) * np.array((1.045, 1.0, .945), np.float32) + a * sky
        a += (peach - a) * sky * .46 * np.clip((y - .01) / .17, 0, 1)
        haze = (np.clip((96 - depth) / 40, 0, 1)[..., None] * (1 - sky)) * .20
        a += (np.array((250, 226, 206), np.float32) - a) * haze
    if name == "evening":
        x0, x1, y0, y1 = (int(v) for v in (.296 * w, .336 * w, .180 * h, .206 * h))
        box = a[y0:y1, x0:x1]
        bad = cv2.dilate((box.max(axis=2) < 96).astype(np.uint8), np.ones((5, 5), np.uint8)).astype(np.float32)
        tone = np.median(a[y1 + 12:y1 + 40, x0:x1], axis=0)[None]
        k = cv2.GaussianBlur(bad, (0, 0), 1.2)[..., None]
        a[y0:y1, x0:x1] = box * (1 - k) + tone * k
    return Image.fromarray(a.clip(0, 255).round().astype(np.uint8))


def city():
    full = {}
    depth = shot("涩谷_远近")
    for name, out in (("涩谷_早", "morning"), ("涩谷_午", "noon"), ("涩谷_晚", "evening")):
        im = full[out] = grade(Image.fromarray(shot(name)), out, depth)
        for wide, at, tag, q in ((2880, None, "", 86), (1920, Path(__file__).resolve().parent, "web_", 62)):
            small = im.resize((wide, round(wide * im.height / im.width)), Image.LANCZOS).filter(ImageFilter.UnsharpMask(.8, 45, 2))
            webp(np.array(small), tag + out, at=at, quality=q)
    # 说明图：红 = 远近（近 1 远 0，镜头晃的时候近处多走一点），绿 = 天（云在动），蓝 = 晚上亮着的窗和招牌
    size = (512, 212)
    far = np.array(Image.fromarray(depth).resize(size, Image.BOX)).astype(np.float32)
    day, eve = (np.array(full[n].resize(size, Image.BOX)).astype(np.float32).max(axis=2) for n in ("noon", "evening"))
    near = cv2.GaussianBlur(cv2.dilate(far[..., 0], np.ones((5, 5), np.uint8)), (0, 0), 3.0)
    sky = cv2.GaussianBlur(cv2.erode(far[..., 1], np.ones((5, 5), np.uint8)), (0, 0), 1.6)
    lit = np.clip((eve / np.maximum(day, 30) - .72) * 5, 0, 1) * np.clip((eve - 90) / 60, 0, 1) * (far[..., 1] < 40) * (cv2.blur(far[..., 0], (3, 3)) > HILL)
    # 窗是一小格一小格的，会一格格暗下去；连成一大片的是广告屏和招牌，只提亮、不许闪：压到一半以下，着色器按这个分
    n, lab, st, _ = cv2.connectedComponentsWithStats((lit > .5).astype(np.uint8))
    for i in range(1, n):
        if st[i, 4] > 40:
            lit = np.where(cv2.dilate((lab == i).astype(np.uint8), np.ones((3, 3), np.uint8)) > 0, np.minimum(lit, .45), lit)
    webp(np.dstack([near, sky, cv2.GaussianBlur(lit, (0, 0), .6) * 255]).clip(0, 255).round().astype(np.uint8), "guide", quality=88)
    # 大屏平面 → 底图的单应矩阵。大屏自己的坐标：屏心为原点，竖 ±1、横 ±1.8；底图的坐标：高 = 1，左上角为原点
    asp = full["noon"].width / full["noon"].height
    quads = screens(np.array(full["noon"])) / full["noon"].height
    p = cv2.getPerspectiveTransform(np.array([(-1.8, -1), (1.8, -1), (1.8, 1), (-1.8, 1)], np.float32), quads[0].astype(np.float32))
    print("PLATE=" + " ".join("%.6f" % v for v in (p / p[2, 2]).ravel()), " ASPECT=%.5f" % asp)
    inv = np.linalg.inv(p)
    for q in quads[1:]:
        u = np.array([inv @ (x, y, 1) for x, y in q])
        print("小屏", np.round(u[:, :2] / u[:, 2:], 3).tolist())


HILL = 77       # 远近图里比这更远的是山，不算亮灯


def screens(img):
    """拍的时候大屏上盖了全黑的板：直接在图里量四个角。四条边各拟一条直线再求交点，比找角点准。先大后小、先右后左"""
    m = (img.max(axis=2) < 6).astype(np.uint8)
    m = cv2.morphologyEx(m, cv2.MORPH_OPEN, np.ones((9, 9), np.uint8))
    out = []
    for c, st, cen in sorted(parts(m, 20000), key=lambda c: -c[1][4])[:3]:
        cnt = max(cv2.findContours(c, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)[0], key=len)[:, 0].astype(np.float32)
        rough = cv2.approxPolyDP(cv2.convexHull(cnt), 40, True)[:, 0].astype(np.float32)
        assert len(rough) == 4, len(rough)
        mid = rough.mean(axis=0)
        rough = np.array(sorted(rough, key=lambda v: np.arctan2(*(v - mid)[::-1])))      # 左上起顺时针
        lines = []
        for k in range(4):
            a, b = rough[k], rough[(k + 1) % 4]
            d = (b - a) / np.linalg.norm(b - a)
            t, off = (cnt - a) @ d, (cnt - a) @ np.array([-d[1], d[0]])
            near = cnt[(np.abs(off) < 12) & (t > 30) & (t < np.linalg.norm(b - a) - 30)]
            lines.append(cv2.fitLine(near, cv2.DIST_HUBER, 0, .01, .01).ravel())
        q = []
        for k in range(4):
            (ax, ay, x0, y0), (bx, by, x1, y1) = lines[k - 1], lines[k]
            t = np.linalg.solve([[ax, -bx], [ay, -by]], [x1 - x0, y1 - y0])[0]
            q.append((x0 + ax * t + .5, y0 + ay * t + .5))
        out.append(q)
    out = np.array(out)
    small = sorted(out[1:], key=lambda q: -q[:, 0].mean())
    return np.array([out[0], *small])


# ---------------------------------------------------------------- 主角动画：四段 × 16 格，透明底，剑光和拳风照剑尖、拳头真走过的路画
CELL = (224, 126)
STEPS = 6       # film.gd 每格走几小步


def film():
    src, up = ART / "主角动画", 4
    path = json.loads((src / "film.json").read_text(encoding="utf-8"))
    w, h = CELL[0] * up, CELL[1] * up
    z = w / 640         # 下面的线宽、圈的大小都是按 640 宽调的
    thick = round(11 * z) | 1
    sheet = np.zeros((CELL[1] * 8, CELL[0] * 8, 4), np.uint8)
    for r, clip in enumerate(("run", "fly", "sword", "fist")):
        way = np.array(path[clip], np.float32)
        way[:, 0::2] = (1 - way[:, 0::2]) * w           # 左右翻过来，朝右打
        way[:, 1::2] *= h
        hits = [int(t / 1.12 * 16) for t in (.125, .325, .525, .79)] if clip == "fist" else []
        for i in range(16):
            im = Image.open(src / ("film_%s_%02d.png" % (clip, i))).convert("RGBA").transpose(Image.FLIP_LEFT_RIGHT).resize((w, h), Image.LANCZOS)
            if clip == "fly":       # 身子放平往前冲，跟着气流上下浮
                im = im.rotate(-58, Image.BICUBIC, center=(w / 2, h * .52), translate=(0, round(np.sin(i / 16 * 2 * np.pi) * 10 * z)))
            a = np.array(im.getchannel("A"))
            back = Image.new("RGBA", (w, h))
            pen = ImageDraw.Draw(back)
            if clip == "sword":     # 一条从剑尖收到剑根的弯带子，最近走过的那段最宽
                now = i * STEPS
                tail = way[max(0, now - 9):now + 1]
                span = np.linalg.norm(np.diff(tail[:, :2], axis=0), axis=1).sum() if len(tail) > 1 else 0
                if span > h * .25:
                    ks = np.linspace(0, 1, len(tail))[:, None]
                    root = tail[:, :2] + (tail[:, 2:] - tail[:, :2]) * (.12 + .5 * ks)
                    for grow, col in ((1.0, (60, 140, 255, 235)), (.62, (170, 222, 255, 255)), (.3, (255, 255, 255, 255))):
                        edge = tail[:, :2] + (root - tail[:, :2]) * grow
                        pen.polygon([tuple(v) for v in np.vstack([smooth(tail[:, :2]), smooth(edge)[::-1]])], fill=col)
            for n, hit in enumerate(hits):
                k = i - hit
                if 0 <= k < 3:      # 拳头前面一圈冲击环，加几根细长的风
                    x, y = way[min(len(way) - 1, hit * STEPS + 4), 2:]
                    big = 1.7 if n == 3 else 1.0
                    rad = (16 + 24 * k) * z * big * 1.3
                    pen.ellipse((x - rad * .45, y - rad, x + rad * .45, y + rad), outline=(255, 255, 255, 255), width=round(max(2, 12 - 4 * k) * z))
                    for j in range(9):
                        ang = (j / 8 - .5) * 2.2
                        d0, d1 = rad * 1.1, rad * (1.5 + (j * 7 % 5) * .28) * 1.2
                        pen.line((x + np.cos(ang) * d0, y + np.sin(ang) * d0, x + np.cos(ang) * d1, y + np.sin(ang) * d1), fill=(255, 176, 46, 255), width=round((6 - k) * z))
            line = cv2.dilate(a, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (thick, thick)))       # 深色粗边：远远地看也分得清
            edge = Image.new("RGBA", (w, h), INK + (255,))
            edge.putalpha(Image.fromarray(line))
            back.alpha_composite(edge)
            back.alpha_composite(im)
            cell = np.array(back).astype(np.float32)
            al = cell[..., 3:] / 255
            small = cv2.resize(np.dstack([cell[..., :3] * al, al * 255]), CELL, interpolation=cv2.INTER_AREA)
            small[..., :3] /= np.maximum(small[..., 3:] / 255, 1e-3)
            small[0], small[-1], small[:, 0], small[:, -1] = 0, 0, 0, 0       # 格子之间不串色
            y, x = (r * 2 + i // 8) * CELL[1], i % 8 * CELL[0]
            sheet[y:y + CELL[1], x:x + CELL[0]] = small.clip(0, 255).round()
    webp(sheet, "hero", quality=78, alpha_quality=80)
    flat = Image.new("RGBA", sheet.shape[1::-1], (47, 107, 255, 255))
    flat.alpha_composite(Image.fromarray(sheet))
    flat.convert("RGB").save(TMP / "hero.jpg", quality=90)


def smooth(p):
    """折线插成顺的。"""
    p = np.asarray(p, np.float32)
    t = np.linspace(0, len(p) - 1, 60)
    fine = np.stack([np.interp(t, np.arange(len(p)), p[:, c]) for c in (0, 1)], 1)
    k = np.hanning(15)
    k /= k.sum()
    pad = np.pad(fine, ((7, 7), (0, 0)), "edge")
    return np.stack([np.convolve(pad[:, c], k, "valid") for c in (0, 1)], 1)


# ---------------------------------------------------------------- 图文节目：红 = 白图，绿 = 强调色，蓝 = 出现的先后
W, H = 640, 356


def cards():
    spec = importlib.util.spec_from_file_location("round_bake", GAME / "_tasks/vivid/font_round_bake.py")
    rb = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(rb)
    texts = "今日课表飞行课闪避课别迟到城市天气晴适合飞行失物招领会飞的铅笔请抬头认领12"
    font = round_font(rb, texts, TMP / "cards.otf")
    sheet = cv2.cvtColor(read("节目图标"), cv2.COLOR_BGR2GRAY)
    icons = []
    for i in range(6):
        cell = sheet[i // 3 * 512:i // 3 * 512 + 512, i % 3 * 512:i % 3 * 512 + 512]
        b = bbox(cell > 127)
        icons.append(Image.fromarray(cell[b[1]:b[3], b[0]:b[2]]))
    atlas = np.zeros((H * 3, W, 3), np.uint8)
    for n in range(3):
        lay = [Image.new("L", (W * 2, H * 2)) for _ in range(3)]
        draw = [ImageDraw.Draw(m) for m in lay]

        def order(box, t0, t1):
            x0, y0, x1, y1 = (int(v) for v in box)
            ramp = np.tile(np.linspace(t0, t1, max(1, x1 - x0)), (y1 - y0, 1)).round().astype(np.uint8)
            lay[2].paste(Image.fromarray(ramp), (x0, y0))

        def text(ch, x, y, s, size_, t0, t1, anchor="lm"):
            ft = ImageFont.truetype(str(font), size_)
            b = draw[ch].textbbox((x, y), s, font=ft, anchor=anchor)
            draw[ch].text((x, y), s, 255, font=ft, anchor=anchor)
            order((b[0] - 6, b[1] - 6, b[2] + 6, b[3] + 6), t0, t1)

        def icon(ch, i, cx, cy, hgt, t0, t1):
            im = icons[i]
            s = hgt / max(im.size)
            im = im.resize((round(im.width * s), round(im.height * s)), Image.LANCZOS)
            x, y = round(cx - im.width / 2), round(cy - im.height / 2)
            lay[ch].paste(im, (x, y), im)
            order((x - 4, y - 4, x + im.width + 4, y + im.height + 4), t0, t1)

        if n == 0:
            text(0, 84, 92, "今日课表", 96, 8, 40)
            draw[1].rounded_rectangle((84, 160, 1196, 173), 6, 255)
            order((78, 154, 1202, 179), 20, 60)
            for k, (i, s) in enumerate(((0, "飞行课"), (1, "闪避课"), (2, "别迟到"))):
                cx = 250 + k * 390
                icon(0, i, cx, 372, 230, 70 + k * 50, 84 + k * 50)
                text(1 if k == 2 else 0, cx, 596, s, 88, 86 + k * 50, 110 + k * 50, "mm")
        elif n == 1:
            icon(0, 3, 330, 356, 480, 10, 60)
            text(0, 672, 150, "城市天气", 92, 60, 96)
            text(1, 662, 344, "晴", 236, 100, 130)
            text(0, 672, 568, "适合飞行", 104, 140, 200)
        else:
            text(0, 84, 92, "失物招领", 96, 8, 40)
            draw[1].rounded_rectangle((84, 161, 1196, 174), 6, 255)
            order((78, 155, 1202, 180), 20, 60)
            icon(1, 5, 290, 430, 380, 70, 100)
            text(0, 560, 354, "会飞的铅笔", 116, 104, 150)
            text(0, 560, 520, "请抬头认领", 116, 156, 208)
        for c in range(3):
            atlas[n * H:n * H + H, :, c] = np.array(lay[c].resize((W, H), Image.LANCZOS if c < 2 else Image.NEAREST))
    webp(atlas, "cards", lossless=True, quality=100)
    Image.fromarray(atlas).save(TMP / "cards.png")


def round_font(rb, chars, path):
    """和界面同一套倒圆角算法，只裁要用的字，给烘图和网页内嵌用。"""
    keep, argv = rb.lit_chars, sys.argv
    fnt = rb.TTFont(rb.DONOR, lazy=True)
    cmap, gs = fnt.getBestCmap(), fnt.getGlyphSet()
    order, cm, cs, adv = [".notdef"], {}, {}, {".notdef": (500, 0)}
    cs[".notdef"] = rb.T2CharStringPen(500, None).getCharString()
    for ch in sorted(set(chars)):
        rec = rb.DecomposingRecordingPen(gs)
        g = cmap[ord(ch)]
        gs[g].draw(rec)
        pen = rb.T2CharStringPen(round(gs[g].width), None)
        for ct in rb.contours(rec.value):
            rb.draw(rb.round_contour(ct, rb.R), pen)
        nm = "u%04X" % ord(ch)
        cs[nm], adv[nm], cm[ord(ch)] = pen.getCharString(), (round(gs[g].width), 0), nm
        order.append(nm)
    fb = rb.FontBuilder(1000, isTTF=False)
    fb.font.recalcTimestamp = False    # 同样的字烘出同样的文件，--check 才能比
    fb.updateHead(created=0, modified=0)
    fb.setupGlyphOrder(order)
    fb.setupCharacterMap(cm)
    fb.setupCFF("XxRoundUI-Boot", {"FamilyName": "Xx Round UI"}, cs, {})
    fb.setupHorizontalMetrics(adv)
    fb.setupHorizontalHeader(ascent=fnt["hhea"].ascent, descent=fnt["hhea"].descent)
    fb.setupNameTable({"familyName": "Xx Round UI", "styleName": "Bold", "copyright": "Derived from Noto Sans SC Bold, SIL OFL 1.1. Modified."})
    fb.setupOS2(sTypoAscender=fnt["hhea"].ascent, sTypoDescender=fnt["hhea"].descent, usWinAscent=fnt["hhea"].ascent, usWinDescent=-fnt["hhea"].descent, usWeightClass=700)
    fb.setupPost()
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.suffix == ".woff":
        fb.font.flavor = "woff"
    fb.save(path)
    return path


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    TMP.mkdir(parents=True, exist_ok=True)
    want = [a for a in sys.argv[1:] if not a.startswith("-")] or ["brand", "city", "film", "cards"]
    for name in want:
        globals()[name]()
