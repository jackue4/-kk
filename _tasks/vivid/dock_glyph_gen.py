"""主城右上角入口的白色剪影图标（十格；2026-12-29 起主界面只用 抽传承 / 备战 / 商店 / 手机 / 任务 / 计划 六格）：纯代码画（距离场 + numpy），不用生图、不用外部素材。
风格（2026-12-22 负责人给的参考图，后来几轮改成圆润版）：纯白扁平剪影、圆头粗线、大圆角、圆头星芒，形状相交处留一道镂空缝，
每颗轮廓要不同、不加两侧「小括弧」弧线，外面一圈柔和暗影（亮天空上也看得清）。
用法：python _tasks/vivid/dock_glyph_gen.py [预览图路径] [放大检查图路径]
输出：assets/ui/hub_glyph/dock_glyphs.png，一行十格，每格 CELL；顺序 = NAMES = scripts/vivid/dock_glyph.gd 的 ORDER。改完要 --import 一次。
坐标：图标中心为原点、y 朝下、半径约 1。形状都是距离场（负 = 里面），所以并集 = min、挖缝 = max(a, 缝 - b)。
"""
import os, sys
from multiprocessing import Pool
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

NAMES = ["fajue", "codex", "draw", "inherit", "prep", "shop", "rank", "phone", "quest", "season"]
LABELS = ["魔法", "图鉴", "抽传承", "技能", "备战", "商店", "等级", "手机", "任务", "计划"]      # 字签（圆体右斜），烘进贴图：一颗入口只画一次，手机省绘制次数
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
FONT = os.path.join(ROOT, "assets", "fonts", "RoundUI-Bold.subset.otf")      # 全游戏统一的圆体（docs/10），右斜 SLANT 度照参考图
SLANT = 11
LABEL_PX = 40              # 字号（贴图像素，屏幕上是一半）
CELL = (184, 204)          # = 按钮 92 × 102 的两倍
CENTER = (92, 78)          # 图标中心在格子里的位置
RADIUS = 60.0              # 坐标 1.0 = 多少像素
LABEL_Y = 177              # 字签中心
SS = 4                     # 超采样
GAP = 0.085                # 镂空缝
W = 0.085                  # 线的半宽

ys, xs = np.mgrid[0:CELL[1] * SS, 0:CELL[0] * SS].astype(np.float32)
X = ((xs + 0.5) / SS - CENTER[0]) / RADIUS
Y = ((ys + 0.5) / SS - CENTER[1]) / RADIUS


def poly(pts):
    """任意简单多边形的精确距离场"""
    d = np.full(X.shape, 1e9, np.float32)
    s = np.ones(X.shape, np.float32)
    n = len(pts)
    for i in range(n):
        ax, ay = pts[i]; bx, by = pts[i - 1]
        ex, ey = bx - ax, by - ay
        wx, wy = X - ax, Y - ay
        t = np.clip((wx * ex + wy * ey) / (ex * ex + ey * ey), 0, 1)
        d = np.minimum(d, (wx - ex * t) ** 2 + (wy - ey * t) ** 2)
        c1, c2, c3 = Y >= ay, Y < by, ex * wy > ey * wx
        s = np.where((c1 & c2 & c3) | (~c1 & ~c2 & ~c3), -s, s)
    return s * np.sqrt(d)


def grow(d, r): return d - r
def union(*a): return np.minimum.reduce(a)
def minus(a, *b): return np.maximum.reduce([a] + [-x for x in b])
def ring(r, w=W, c=(0, 0)): return np.abs(np.hypot(X - c[0], Y - c[1]) - r) - w


def rot(pts, deg, c=(0, 0)):
    a = np.radians(deg); k, s = np.cos(a), np.sin(a)
    return [(c[0] + x * k - y * s, c[1] + x * s + y * k) for x, y in pts]


def path(start, *segs):
    """贝塞尔轮廓 → 多边形点。段：(x, y) 直线；(cx, cy, x, y) 二次曲线；(c1x, c1y, c2x, c2y, x, y) 三次曲线"""
    pts = [start]
    for g in segs:
        x0, y0 = pts[-1]
        if len(g) == 2:
            pts.append(g)
            continue
        for i in range(1, 15):
            t = i / 14.0; u = 1 - t
            if len(g) == 4:
                pts.append((u * u * x0 + 2 * u * t * g[0] + t * t * g[2], u * u * y0 + 2 * u * t * g[1] + t * t * g[3]))
            else:
                pts.append(tuple(u ** 3 * q + 3 * u * u * t * g[k] + 3 * u * t * t * g[2 + k] + t ** 3 * g[4 + k] for k, q in enumerate((x0, y0))))
    out = [pts[0]]
    for q in pts[1:]:
        if abs(q[0] - out[-1][0]) + abs(q[1] - out[-1][1]) > 1e-6:
            out.append(q)
    return out[:-1] if abs(out[0][0] - out[-1][0]) + abs(out[0][1] - out[-1][1]) < 1e-6 else out


def mirror(pts): return [(-x, y) for x, y in pts]


def spark(c, ry, rx):
    """四角星芒：四条内凹曲线收成针尖（小颗用，腰粗一点才看得见）"""
    x, y = c
    return poly(path((x, y - ry), (x, y, x + rx, y), (x, y, x, y + ry),
                     (x, y, x - rx, y), (x, y, x, y - ry)))


def stroke(pts, w):
    """圆头圆角的粗线（折线 / 曲线点）"""
    d = np.full(X.shape, 1e9, np.float32)
    for (ax, ay), (bx, by) in zip(pts, pts[1:]):
        ex, ey = bx - ax, by - ay
        t = np.clip(((X - ax) * ex + (Y - ay) * ey) / (ex * ex + ey * ey), 0, 1)
        d = np.minimum(d, np.hypot(X - ax - ex * t, Y - ay - ey * t))
    return d - w


def brush(p0, p1, p2, r0, r1, n=48):
    """一笔弧线，粗细从 r0 渐变到 r1，两头都是圆的"""
    d = np.full(X.shape, 1e9, np.float32)
    for i in range(n + 1):
        t = i / n; u = 1 - t
        x, y = (u * u * p0[k] + 2 * u * t * p1[k] + t * t * p2[k] for k in (0, 1))
        d = np.minimum(d, np.hypot(X - x, Y - y) - (r0 + (r1 - r0) * t))
    return d


def soften(d, r=0.045):
    """整颗倒圆：糊一下再取半，凸角磨圆、凹角填圆，直边不动。离得远的地方留原距离场（暗影要用）"""
    px = r * RADIUS * SS
    m = Image.fromarray((np.clip(0.5 - d * RADIUS * SS, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(px))
    e = (0.5 - np.asarray(m, np.float32) / 255) * px * 2.5066 / (RADIUS * SS)
    return np.where(d * RADIUS > 2.3, d, e)


def soft_spark(c, ry, rx, r=0.045):
    """圆头星芒：瘦一圈再长胖，针尖变圆、腰更饱满"""
    return grow(spark(c, ry - r, rx - r), r)


def g_fajue():      # 魔法：圆头法杖（带一道箍）顶着一颗大星芒，旁边散两颗小星和一粒光点
    st = soft_spark((0.3, -0.26), 0.86, 0.76, 0.075)
    wand = stroke([(-0.92, 0.9), (0.1, -0.12)], 0.135)
    band = stroke(rot([(-0.4, 0.62), (0.4, 0.62)], 45), 0.04)
    small = union(soft_spark((-0.7, -0.62), 0.34, 0.29), soft_spark((0.68, 0.7), 0.32, 0.27), np.hypot(X + 0.24, Y + 0.98) - 0.085)
    return soften(union(st, minus(wand, grow(st, GAP), band), small), 0.03)


def g_codex():      # 图鉴：圆角书页弧线翻开，底下一笔圆头封皮，左页两行字、右页镂星，书上一颗圆头星芒
    r = 0.09
    page = path((-0.15, -0.09), (-0.38, -0.27, -0.86, -0.24), (-0.86, 0.36), (-0.4, 0.33, -0.15, 0.5))
    pages = union(grow(poly(page), r), grow(poly(mirror(page)), r))
    half = path((-1.1, -0.1), (-1.1, 0.5), (-1.1, 0.68, -0.92, 0.67), (-0.4, 0.62, -0.14, 0.82), (0, 0.92, 0.14, 0.82), (0.4, 0.62, 0.92, 0.67), (1.1, 0.68, 1.1, 0.5), (1.1, -0.1))
    cover = minus(stroke(half, 0.08), grow(pages, 0.07))
    rows = union(*[stroke(path((-0.74, y), (-0.5, y + 0.0, -0.3, y + 0.09)), 0.052) for y in (-0.03, 0.2)])
    return soften(union(minus(pages, rows, soft_spark((0.51, 0.13), 0.27, 0.22)), cover, soft_spark((0, -0.7), 0.44, 0.37, 0.055)), 0.028)


def g_draw():       # 抽卡：三张大圆角牌扇开，正面一颗圆头大星芒，背后两张各镂一道短杠
    def card(w, h, deg, r, far=1.05):
        c = rot([(0, -far)], deg)[0]                        # 绕牌底下的一点扇开
        return grow(poly(rot([(-w, -h), (w, -h), (w, h), (-w, h)], deg, (c[0], c[1] + 1.05))), r)
    front = card(0.3, 0.7, 0, 0.21)
    sides = []
    for d in (-30, 30):
        a, b = [(x, y + 1.05) for x, y in rot([(-0.2 if d < 0 else 0.2, -1.5), (-0.2 if d < 0 else 0.2, -1.18)], d)]
        sides.append(minus(card(0.25, 0.47, d, 0.2, 1.17), stroke([a, b], 0.05)))
    return soften(union(minus(union(*sides), grow(front, GAP)), minus(front, card(0.3, 0.7, 0, 0.055)), soft_spark((0, 0), 0.44, 0.26, 0.055)), 0.03)


def g_inherit():    # 技能：胖闪电劈开一圈圆头断环
    r = 0.11
    bolt = grow(poly([(0.2, -0.98), (-0.4, 0.06), (-0.02, 0.06), (-0.2, 0.98), (0.4, -0.08), (0.02, -0.08)]), r)
    return soften(union(minus(ring(0.88, 0.1), grow(bolt, 0.1)), bolt), 0.04)


def g_prep():       # 备战：两把圆头胖剑交叉，剑脊镂一道圆头槽，圆护手、圆剑首
    def sword(deg):
        at = lambda *q: rot(list(q), deg)
        blade = grow(poly(at((0, -1.18), (0.1, -0.97), (0.1, 0.4), (-0.1, 0.4), (-0.1, -0.97))), 0.085)
        guard = stroke(at((-0.25, 0.51), (0.25, 0.51)), 0.085)
        grip = stroke(at((0, 0.5), (0, 1.0)), 0.08)
        px, py = at((0, 1.08))[0]
        solid = union(blade, guard, grip, np.hypot(X - px, Y - py) - 0.135)
        return solid, minus(solid, stroke(at((0, -0.88), (0, -0.32)), 0.042))
    (sa, a), (_, b) = sword(45), sword(-45)
    return soften(union(minus(b, grow(sa, GAP)), a), 0.032)


def g_shop():       # 商店：圆角购物车，一笔圆头粗线从车把连到底杆，篮上一颗圆头星芒（12-22 负责人：不要两侧括弧、要圆润）
    basket = grow(poly(path((-0.4, -0.16), (0.81, -0.16), (0.63, 0.29), (-0.27, 0.29))), 0.14)
    slots = union(*[stroke([(x, -0.06), (x + dx, 0.18)], 0.055) for x, dx in ((-0.12, 0.04), (0.2, 0.0), (0.52, -0.05))])
    pole = stroke(path((-1.04, -0.62), (-0.86, -0.62), (-0.7, -0.62, -0.66, -0.46), (-0.47, 0.44), (-0.43, 0.6, -0.26, 0.6), (0.74, 0.6)), 0.085)
    wheels = union(*[np.abs(np.hypot(X - x, Y - 0.93) - 0.128) - 0.06 for x in (-0.2, 0.56)])
    return soften(union(minus(basket, slots, grow(pole, 0.075)), minus(pole, grow(wheels, 0.06)), wheels, soft_spark((0.22, -0.72), 0.36, 0.3)), 0.03)


def g_rank():       # 等级：圆润盾徽镂双箭头，两侧各三片饱满的羽（12-22 负责人：不要两侧括弧、要圆润）
    k = 0.92
    top = path((0, -0.86), (0.3, -0.7, 0.6, -0.66), (0.66, 0.42, 0, 0.88), (-0.66, 0.42, -0.6, -0.66), (-0.3, -0.7, 0, -0.86))
    shield = grow(poly([(x * k * 0.95, y * k * 1.04) for x, y in top]), 0.15)
    arrows = union(*[stroke([(-0.29, y + 0.26), (0, y), (0.29, y + 0.26)], 0.09) for y in (-0.42, 0.0)])
    wings = []
    for m in (1, -1):
        f1 = brush((m * 0.3, -0.06), (m * 0.84, -0.14), (m * 1.1, -0.6), 0.21, 0.1)
        f2 = brush((m * 0.3, 0.3), (m * 0.8, 0.24), (m * 1.02, -0.1), 0.18, 0.09)
        f3 = brush((m * 0.25, 0.62), (m * 0.66, 0.58), (m * 0.86, 0.34), 0.15, 0.08)
        wings += [f1, minus(f2, grow(f1, 0.075)), minus(f3, grow(f2, 0.075))]
    return union(soften(minus(shield, arrows), 0.03), soften(minus(union(*wings), grow(shield, GAP)), 0.03))


def ellipse(rx, ry, c, deg):
    """斜椭圆的近似距离场，和「在长轴哪一侧」（正 = 下 / 前）"""
    a = np.radians(deg)
    u, v = (X - c[0]) * np.cos(a) + (Y - c[1]) * np.sin(a), -(X - c[0]) * np.sin(a) + (Y - c[1]) * np.cos(a)
    k = np.hypot(u / rx, v / ry)
    return k * (k - 1) / np.maximum(np.hypot(u / rx ** 2, v / ry ** 2), 1e-4), v


def g_phone():      # 手机：大圆角机身亮着圆头星芒，一道圆润的光环绕过去（12-22 负责人：不要两侧括弧、要圆润）
    def box(w, h, r):
        return grow(poly(rot([(-w, -h), (w, -h), (w, h), (-w, h)], 12)), r)
    body = box(0.33, 0.78, 0.25)
    outer, side = ellipse(1.16, 0.4, (0, 0.06), -15)
    inner, _ = ellipse(1.0, 0.235, (0, -0.005), -15)
    band = np.maximum(outer, -inner)
    front, back = np.maximum(band, -side), np.maximum(band, side - 0.04)      # 两半叠一点，接缝处不留细线
    x, y = rot([(0, -0.42)], 12)[0]
    phone = union(minus(body, box(0.33, 0.78, 0.09)), soft_spark((x, y), 0.34, 0.27))
    return soften(union(minus(phone, grow(front, GAP)), front, minus(back, grow(body, GAP))))


def g_quest():      # 任务：圆角任务单夹着圆夹子，两行「勾 + 横杠」镂空，右下角一颗圆头星芒
    paper = grow(poly([(-0.5, -0.6), (0.5, -0.6), (0.5, 0.78), (-0.5, 0.78)]), 0.2)
    clip = grow(poly([(-0.2, -0.92), (0.2, -0.92), (0.2, -0.72), (-0.2, -0.72)]), 0.13)
    rows = []
    for y in (-0.2, 0.26):
        rows += [stroke([(-0.45, y), (-0.32, y + 0.13), (-0.12, y - 0.13)], 0.06), stroke([(0.12, y), (0.45, y)], 0.06)]
    st = soft_spark((0.62, 0.72), 0.46, 0.39, 0.055)
    return soften(union(minus(paper, grow(clip, GAP), grow(st, GAP), *rows), clip, st), 0.03)


def g_season():     # 都市计划：三栋圆角高楼镂着窗，脚下一道圆弧街面，楼顶右上一颗圆头星芒
    def tower(x0, x1, y0): return grow(poly([(x0, y0), (x1, y0), (x1, 0.62), (x0, 0.62)]), 0.1)
    mid, left, right = tower(-0.2, 0.2, -0.72), tower(-0.76, -0.5, -0.14), tower(0.5, 0.76, 0.08)
    slits = [stroke([(-0.12, y), (0.12, y)], 0.055) for y in (-0.46, -0.14, 0.18)]
    slits += [stroke([(-0.63, 0.1), (-0.63, 0.34)], 0.055), stroke([(0.63, 0.3), (0.63, 0.42)], 0.055)]
    road = brush((-0.92, 0.9), (0.0, 0.76), (0.92, 0.9), 0.075, 0.075)
    st = soft_spark((0.62, -0.52), 0.42, 0.35, 0.055)
    towers = minus(union(minus(left, grow(mid, GAP)), minus(right, grow(mid, GAP)), mid), grow(road, GAP), grow(st, GAP), *slits)
    return soften(union(towers, road, st), 0.03)


def soft_box(cx, cy, hw, hh, r):
    """字签后面那团暗底的形"""
    px, py = xs / SS, ys / SS
    qx, qy = np.abs(px - cx) - hw + r, np.abs(py - cy) - hh + r
    return np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - r


def label_mask(text, stroke):
    im = Image.new("L", (CELL[0] * SS, CELL[1] * SS))
    ImageDraw.Draw(im).text((CENTER[0] * SS, LABEL_Y * SS), text, 255, ImageFont.truetype(FONT, LABEL_PX * SS), "mm", stroke_width=stroke)
    k = np.tan(np.radians(SLANT))      # 以字的中线为轴往右斜
    im = im.transform(im.size, Image.AFFINE, (1, k, -k * LABEL_Y * SS, 0, 1, 0), Image.BICUBIC)
    return np.asarray(im, np.float32) / 255


def cover(d_px): return np.clip(0.5 - d_px * SS, 0, 1)
def down(a): return a.reshape(CELL[1], SS, CELL[0], SS).mean(axis=(1, 3))
def blur(a, r): return np.asarray(Image.fromarray((a * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(r)), np.float32) / 255


def cell(name):
    """一颗：返回（成品格子, 没缩小的白色剪影——放大检查用）"""
    d = globals()["g_" + name]() * RADIUS
    full = cover(d)
    text = LABELS[NAMES.index(name)]
    white = np.maximum(down(full), down(label_mask(text, 0)))
    # 暗影两层：贴边一圈窄的保轮廓（亮云上靠它），外面一层宽的托底
    near = blur(np.maximum(down(cover(d - 2.5)), down(label_mask(text, 13))), 1.6) * 0.62
    far = blur(down(cover(d - 5.0)), 6.5) * 0.38
    label = blur(down(cover(soft_box(CENTER[0], LABEL_Y, 45, 19, 19))), 5.5) * 0.6
    dark = 1 - (1 - near) * (1 - far) * (1 - label)
    a = white + dark * (1 - white)
    ink = np.array([16, 20, 34], np.float32)
    k = (white / np.maximum(a, 1e-4))[..., None]
    rgb = 255 * k + ink * (1 - k)
    return np.dstack([rgb, a * 255]).round().astype(np.uint8), (full * 255).astype(np.uint8)


def main():
    out = os.path.join(ROOT, "assets", "ui", "hub_glyph", "dock_glyphs.png")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    strip = Image.new("RGBA", (CELL[0] * len(NAMES), CELL[1]))
    with Pool(4) as pool:      # 每颗一个进程，互不相干
        cells = pool.map(cell, NAMES, 1)
    for i, c in enumerate(cells):
        strip.paste(Image.fromarray(c[0], "RGBA"), (CELL[0] * i, 0))
    strip.save(out, optimize=True)
    print(out, strip.size, os.path.getsize(out))
    if len(sys.argv) > 1:      # 预览：夜空 / 亮云 / 实际大小
        w, h = strip.size
        pv = Image.new("RGB", (w, h * 2 + h // 2), (18, 32, 58))
        pv.paste((222, 200, 240), (0, h, w, h * 2))
        pv.paste((90, 70, 170), (0, h * 2, w, h * 2 + h // 2))
        pv.paste(strip, (0, 0), strip)
        pv.paste(strip, (0, h), strip)
        sm = strip.resize((w // 2, h // 2), Image.LANCZOS)
        pv.paste(sm, (0, h * 2), sm)
        pv.save(sys.argv[1])
    if len(sys.argv) > 2:      # 放大检查：每颗按超采样原尺寸画，不缩小
        h = 150 * SS
        big = Image.new("RGB", (CELL[0] * SS * 4, h * 3), (18, 32, 58))
        for i, c in enumerate(cells):
            big.paste((255, 255, 255), (CELL[0] * SS * (i % 4), h * (i // 4)), Image.fromarray(c[1]).crop((0, 0, CELL[0] * SS, h)))
        big.resize((big.width * 5 // 9, big.height * 5 // 9), Image.LANCZOS).save(sys.argv[2])


if __name__ == "__main__":
    main()
