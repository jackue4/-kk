"""触屏按键的通用图标（白色剪影，两层：主形纯白、衬形半透白）：纯代码画（距离场 + numpy），不用生图、不用外部素材。
风格（2026-12-22 负责人给的参考图：半透灰圆片 + 白色徽记 + 蓝 / 红发光圈）：主形圆头收尖、相交处留镂空缝，后面垫一层半透的月牙 / 齿 / 弧。
只画图标本体；圆片、外圈、冷却扫圈、发光由触屏层程序画（样张里照着画了一遍给人看）。
用法（项目根或任意目录）：python _tasks/vivid/touch_glyph_gen.py <样张输出目录> [只画哪几颗,逗号隔开]
输出：美术资源/05_界面与图标/触屏按键_圆润剪影/<名字>.png（256×256，白底透明）；2026-12-22 负责人已确认，改了以后把 PNG 覆盖到 assets/ui/touch/ 再 --import。
坐标：图标中心为原点、y 朝下、半径约 1。形状都是距离场（负 = 里面），并集 = min、挖缝 = max(a, 缝 - b)。
"""
import os, sys
from multiprocessing import Pool
import numpy as np
from PIL import Image, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(os.path.dirname(SRC), "美术资源", "05_界面与图标", "触屏按键_圆润剪影")
NAMES = ["attack", "dash", "skill1", "skill2", "skill3", "skill4", "swap", "w_fist", "w_sword", "w_magic", "w_fruit", "awaken", "car"]
N = 256
UNIT = 108.0        # 坐标 1.0 = 多少像素
SS = int(os.environ.get("TG_SS", "2"))      # 超采样（边缘本来就按距离算抗锯齿，2 够用；放大查毛口时设 4）
GAP = 0.075         # 镂空缝
SUB_A = 0.46        # 衬形的不透明度

ys, xs = np.mgrid[0:N * SS, 0:N * SS].astype(np.float32)
X = ((xs + 0.5) / SS - N / 2) / UNIT
Y = ((ys + 0.5) / SS - N / 2) / UNIT


# ---------------- 距离场小工具 ----------------
def poly(pts):
    d = np.full(X.shape, 1e9, np.float32)
    s = np.ones(X.shape, np.float32)
    for i in range(len(pts)):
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
def inter(*a): return np.maximum.reduce(a)
def minus(a, *b): return np.maximum.reduce([a] + [-x for x in b])
def disc(r, c=(0, 0)): return np.hypot(X - c[0], Y - c[1]) - r
def ring(r, w, c=(0, 0)): return np.abs(np.hypot(X - c[0], Y - c[1]) - r) - w
def polar(r, deg, c=(0, 0)): return (c[0] + r * np.cos(np.radians(deg)), c[1] + r * np.sin(np.radians(deg)))


def rot(pts, deg, c=(0, 0)):
    a = np.radians(deg); k, s = np.cos(a), np.sin(a)
    return [(c[0] + x * k - y * s, c[1] + x * s + y * k) for x, y in pts]


def path(start, *segs):
    """贝塞尔轮廓 → 点。段：(x, y) 直线；(cx, cy, x, y) 二次；(c1x, c1y, c2x, c2y, x, y) 三次"""
    pts = [start]
    for g in segs:
        x0, y0 = pts[-1]
        if len(g) == 2:
            pts.append(g)
            continue
        for i in range(1, 19):
            t = i / 18.0; u = 1 - t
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


def stroke(pts, w):
    d = np.full(X.shape, 1e9, np.float32)
    for (ax, ay), (bx, by) in zip(pts, pts[1:]):
        ex, ey = bx - ax, by - ay
        t = np.clip(((X - ax) * ex + (Y - ay) * ey) / (ex * ex + ey * ey), 0, 1)
        d = np.minimum(d, np.hypot(X - ax - ex * t, Y - ay - ey * t))
    return d - w


def blade(p0, p1, p2, w, a=1.0, b=1.0, tip=0.018, n=90):
    """一笔刀光：二次曲线，两头收尖、中段最厚（a / b 调最厚处偏前偏后）"""
    pk = (a / (a + b)) ** a * (b / (a + b)) ** b
    d = np.full(X.shape, 1e9, np.float32)
    for i in range(n + 1):
        t = i / n; u = 1 - t
        x, y = (u * u * p0[k] + 2 * u * t * p1[k] + t * t * p2[k] for k in (0, 1))
        d = np.minimum(d, np.hypot(X - x, Y - y) - (tip + (w - tip) * (t ** a) * (u ** b) / pk))
    return d


def arc(r, a0, a1, w, c=(0, 0), n=60):
    """圆头弧线（角度：0 = 右、90 = 下）"""
    return stroke([polar(r, a0 + (a1 - a0) * i / n, c) for i in range(n + 1)], w)


def limb(pts, r0, r1, n=26):
    """一截肢体：沿折线从粗到细"""
    seg = [np.hypot(b[0] - a[0], b[1] - a[1]) for a, b in zip(pts, pts[1:])]
    tot, run = sum(seg), 0.0
    d = np.full(X.shape, 1e9, np.float32)
    for (a, b), l in zip(zip(pts, pts[1:]), seg):
        for i in range(n + 1):
            t = i / n
            d = np.minimum(d, np.hypot(X - a[0] - (b[0] - a[0]) * t, Y - a[1] - (b[1] - a[1]) * t) - (r0 + (r1 - r0) * (run + l * t) / tot))
        run += l
    return d


def arc_blade(r, a0, a1, w, c=(0, 0), a=1.0, b=1.0, tip=0.02, n=110):
    """沿圆弧的月牙：两头收尖"""
    pk = (a / (a + b)) ** a * (b / (a + b)) ** b
    d = np.full(X.shape, 1e9, np.float32)
    for i in range(n + 1):
        t = i / n
        x, y = polar(r, a0 + (a1 - a0) * t, c)
        d = np.minimum(d, np.hypot(X - x, Y - y) - (tip + (w - tip) * (t ** a) * ((1 - t) ** b) / pk))
    return d


def star(c, long, waist, n=4, deg=0.0, bend=0.35, r=0.03):
    """内凹星：n 个尖、腰在 waist，边往里弯，尖倒圆 r"""
    pts = []
    for i in range(n):
        a = deg - 90 + 360.0 / n * i
        tip0, mid, tip1 = polar(long - r, a, c), polar(waist, a + 180.0 / n, c), polar(long - r, a + 360.0 / n, c)
        k = 1 - bend
        q0 = (c[0] + (tip0[0] + mid[0] - 2 * c[0]) * 0.5 * k, c[1] + (tip0[1] + mid[1] - 2 * c[1]) * 0.5 * k)
        q1 = (c[0] + (tip1[0] + mid[0] - 2 * c[0]) * 0.5 * k, c[1] + (tip1[1] + mid[1] - 2 * c[1]) * 0.5 * k)
        seg = path(tip0, (q0[0], q0[1], mid[0], mid[1]), (q1[0], q1[1], tip1[0], tip1[1]))
        pts += seg[:-1]
    return grow(poly(pts), r)


def soften(d, r=0.03):
    """整颗倒圆：糊一下再取半，凸角磨圆、凹角填圆"""
    px = r * UNIT * SS
    m = Image.fromarray((np.clip(0.5 - d * UNIT * SS, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(px))
    e = (0.5 - np.asarray(m, np.float32) / 255) * px * 2.5066 / (UNIT * SS)
    return np.where(np.abs(d) * UNIT > 4.0, d, e)


# ---------------- 图标：每颗返回（主形, 衬形） ----------------
def g_attack():     # 攻击：两道交叉的刀光，命中处崩开一颗小星；衬一弯月牙
    s1 = blade((-0.86, 0.84), (-0.3, -0.36), (0.96, -0.86), 0.21, 1.1, 0.9)
    s2 = blade((-0.8, -0.74), (0.24, -0.3), (0.74, 0.86), 0.15, 1.0, 1.0)
    main = union(s1, minus(s2, grow(s1, GAP)))
    sub = minus(arc_blade(0.86, 60, 235, 0.13, (0.06, 0.04)), grow(main, GAP))
    return soften(main, 0.02), sub


def g_dash():       # 闪避：压低身子前冲的人影（四肢由粗收细），身后拖三道风
    head = disc(0.175, (0.56, -0.6))
    torso = limb([(0.3, -0.34), (-0.1, 0.06)], 0.19, 0.15)
    arm_f = limb(path((0.34, -0.34), (0.56, 0.02), (0.98, -0.1)), 0.11, 0.05)
    arm_b = limb(path((0.24, -0.4), (-0.18, -0.56), (-0.5, -0.3)), 0.11, 0.05)
    leg_f = limb(path((-0.06, 0.08), (0.42, 0.22), (0.26, 0.86)), 0.15, 0.06)
    leg_b = limb(path((-0.1, 0.1), (-0.42, 0.42), (-1.0, 0.62)), 0.15, 0.05)
    main = union(head, torso, arm_f, arm_b, leg_f, leg_b)
    wind = union(blade((-0.84, -0.76), (-0.4, -0.79), (0.14, -0.82), 0.06, 1, 0.5), blade((-1.08, -0.1), (-0.8, -0.1), (-0.42, -0.08), 0.055, 1, 0.5),
                 blade((-0.96, 0.22), (-0.8, 0.22), (-0.5, 0.2), 0.05, 1, 0.5))
    return soften(main, 0.035), minus(wind, grow(main, GAP))


def digit(*lines):
    """数字：圆头粗线，往右斜 9 度（和主城入口的斜体字签一个方向）"""
    k = np.tan(np.radians(9))
    return soften(union(*[stroke([(x - k * y, y) for x, y in pts], 0.15) for pts in lines]), 0.03), np.full(X.shape, 9.0, np.float32)


# 技能 1～4：图标就是数字，换武器 / 果实变身都不变（2026-12-22 负责人定）
def g_skill1(): return digit([(-0.26, -0.46), (0.1, -0.74), (0.1, 0.74)])
def g_skill2(): return digit([polar(0.42, -172 + 212 * i / 40, (0.0, -0.32)) for i in range(41)] + [(-0.42, 0.74), (0.46, 0.74)])
def g_skill3(): return digit([polar(0.36, -160 + 250 * i / 40, (0.0, -0.38)) for i in range(41)] + [(-0.12, -0.02)], [(-0.12, -0.02)] + [polar(0.38, -90 + 250 * i / 40, (0.0, 0.36)) for i in range(41)])
def g_skill4(): return digit([(0.2, 0.74), (0.2, -0.74), (-0.5, 0.34), (0.5, 0.34)])


def g_swap():       # 武器切换：两支弯箭头首尾相追，中间一把短剑
    arrows = []
    for a0 in (22, 202):
        p = polar(0.86, a0)
        head = grow(poly(rot([(0, 0.23), (-0.16, -0.04), (0.16, -0.04)], a0, p)), 0.07)
        arrows.append(union(arc(0.86, a0 - 116, a0 - 6, 0.095), head))
    at = lambda *q: rot(list(q), 45)
    bl = grow(poly(at((0, -0.58), (0.1, -0.4), (0.1, 0.12), (-0.1, 0.12), (-0.1, -0.4))), 0.05)
    guard = stroke(at((-0.24, 0.21), (0.24, 0.21)), 0.072)
    grip = stroke(at((0, 0.2), (0, 0.54)), 0.075)
    return soften(union(*arrows, bl, guard, grip), 0.022), np.full(X.shape, 9.0, np.float32)


def g_w_fist():     # 轮盘·拳：正面一只拳头，拳锋上崩开三道劲
    fingers = []
    for i, x in enumerate((-0.57, -0.19, 0.19, 0.57)):
        h = (0.0, 0.07, 0.05, -0.05)[i]
        fingers.append(grow(poly([(x - 0.05, -0.34 - h), (x + 0.05, -0.34 - h), (x + 0.05, 0.1), (x - 0.05, 0.1)]), 0.108))
    fingers = union(*fingers)
    thumb = stroke(path((-0.6, 0.36), (-0.36, 0.44, -0.1, 0.38), (0.22, 0.34)), 0.135)
    palm = grow(poly(path((-0.58, 0.3), (0.58, 0.3), (0.58, 0.48), (0.54, 0.76, 0.3, 0.8), (-0.3, 0.8), (-0.54, 0.76, -0.58, 0.48))), 0.1)
    main = union(minus(fingers, grow(thumb, 0.065)), thumb, minus(palm, grow(thumb, 0.065), grow(fingers, 0.065)))
    c = (0, 0.1)
    sub = union(*[blade(polar(0.78, a, c), polar(0.95, a, c), polar(1.14, a, c), 0.06) for a in (-124, -90, -56)])
    return soften(main, 0.025), sub


def g_w_sword():    # 轮盘·剑
    at = lambda *q: rot(list(q), 45)
    bl = grow(poly(at((0, -1.1), (0.11, -0.86), (0.11, 0.36), (-0.11, 0.36), (-0.11, -0.86))), 0.06)
    guard = stroke(path(*[at((-0.34, 0.4))[0], (*at((0, 0.56))[0], *at((0.34, 0.4))[0])]), 0.075)
    grip = stroke(at((0, 0.5), (0, 0.98)), 0.075)
    main = union(minus(bl, stroke(at((0, -0.78), (0, 0.16)), 0.03)), guard, grip, disc(0.12, at((0, 1.04))[0]))
    sub = minus(arc_blade(0.84, 146, 298, 0.12, (0.02, 0.0), 1.3, 0.8), grow(main, GAP))
    return soften(main, 0.02), sub


def g_w_magic():    # 轮盘·魔法：法阵 —— 斜方框里一颗星，四角四粒光点，外面一圈
    dia = np.abs(grow(poly([polar(0.72, 90 * k) for k in range(4)]), 0.05)) - 0.06
    dots = union(*[disc(0.075, polar(0.785, 45 + 90 * k)) for k in range(4)])
    main = union(dia, dots, star((0, 0), 0.42, 0.13, 4, 0, 0.3, 0.035))
    return soften(main, 0.018), minus(ring(0.98, 0.045), grow(main, 0.05))


def g_w_fruit():    # 轮盘·果实：和主城右上角「技能」入口同一颗（dock_glyph_gen.py 的 g_inherit，形状照抄）：胖闪电劈开一圈圆头断环
    bolt = grow(poly([(0.2, -0.98), (-0.4, 0.06), (-0.02, 0.06), (-0.2, 0.98), (0.4, -0.08), (0.02, -0.08)]), 0.11)
    return soften(union(minus(ring(0.88, 0.1), grow(bolt, 0.1)), bolt), 0.04), np.full(X.shape, 9.0, np.float32)


def g_awaken():     # 觉醒：一朵腾起的焰，焰心一颗星，旁边飘着两粒火星，衬一弯托月
    f = grow(poly(path((0.06, -0.98), (0.14, -0.56, 0.46, -0.4, 0.56, 0.0), (0.7, 0.46, 0.4, 0.8, 0, 0.8), (-0.42, 0.8, -0.7, 0.46, -0.54, 0.04),
                       (-0.46, -0.16, -0.36, -0.26, -0.3, -0.5), (-0.16, -0.38, -0.1, -0.26, -0.08, -0.12), (0.06, -0.36, 0.1, -0.66, 0.06, -0.98))), 0.035)
    main = union(minus(f, star((0, 0.32), 0.4, 0.13, 4, 0, 0.3, 0.035)), star((0.62, -0.56), 0.2, 0.07, 4, 0, 0.3, 0.025), star((-0.7, -0.4), 0.15, 0.055, 4, 0, 0.3, 0.025))
    return soften(main, 0.02), minus(arc_blade(0.92, 14, 166, 0.1, (0, 0.06)), grow(main, GAP))


def g_car():        # 载具：侧面小车，车尾两道风
    body = grow(poly(path((-0.78, 0.3), (-0.82, 0.02, -0.6, -0.06), (-0.44, -0.1), (-0.24, -0.46, 0.06, -0.46), (0.32, -0.46, 0.52, -0.1), (0.86, -0.04, 0.9, 0.2), (0.88, 0.3))), 0.09)
    win = grow(poly(path((-0.22, -0.08), (-0.1, -0.32, 0.06, -0.32), (0.22, -0.32, 0.34, -0.08))), 0.03)
    pillar = stroke([(0.06, -0.4), (0.06, -0.02)], 0.04)
    wheels = [(-0.42, 0.4), (0.5, 0.4)]
    main = union(minus(body, minus(win, pillar), *[disc(0.3, c) for c in wheels]), *[minus(disc(0.22, c), disc(0.08, c)) for c in wheels])
    sub = union(blade((-1.02, -0.42), (-0.76, -0.42), (-0.4, -0.42), 0.055, 1, 0.5), blade((-1.08, -0.2), (-0.9, -0.2), (-0.66, -0.2), 0.045, 1, 0.5))
    return soften(main, 0.022), minus(sub, grow(main, GAP))


def cover(d): return np.clip(0.5 - d * UNIT * SS, 0, 1)
def down(a): return a.reshape(N, SS, N, SS).mean(axis=(1, 3))


def icon(name):
    m, s = globals()["g_" + name]()
    m, s = cover(m), cover(s) * SUB_A
    return name, (np.maximum(down(m), down(s)) * 255).round().astype(np.uint8), (np.maximum(m, s) * 255).astype(np.uint8)


def main():
    out = sys.argv[1]
    only = sys.argv[2].split(",") if len(sys.argv) > 2 else NAMES
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(out, exist_ok=True)
    with Pool(6) as pool:
        res = pool.map(icon, only, 1)
    big = []
    for name, a, hi in res:
        white = np.full((N, N, 4), 255, np.uint8)
        white[..., 3] = a
        Image.fromarray(white, "RGBA").save(os.path.join(OUT, name + ".png"), optimize=True)
        big.append(hi)
    cols = min(4, len(big))
    rows = (len(big) + cols - 1) // cols
    w = big[0].shape[0]
    sh = Image.new("L", (w * cols, w * rows), 40)
    for i, h in enumerate(big):
        sh.paste(255, (w * (i % cols), w * (i // cols)), Image.fromarray(h))
    sh.save(os.path.join(out, "big.png"))
    print("ok", len(res), sh.size)


if __name__ == "__main__":
    main()
