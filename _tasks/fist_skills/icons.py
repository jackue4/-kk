"""拳「日曜」触屏技能键图标。旧图挪位：E 冲拳 → Z 超速连打，Z 双掌带电 → R 雷霆拍掌；新画三张：热视线 / 极寒吐息 / 日冕射线。
旧图从 _tasks/backup_20261215_fist/icons 取，可重复跑。用法：python -I _tasks/fist_skills/icons.py ，之后 --import"""
import math, shutil
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter
R = Path(__file__).resolve().parents[2]
OLD, OUT = R / "_tasks/backup_20261215_fist/icons", R / "assets/ui/touch"
S = 4
INK = (18, 16, 34, 255)


class C:
    def __init__(s):
        s.im = Image.new("RGBA", (256 * S, 256 * S), (0, 0, 0, 0)); s.d = ImageDraw.Draw(s.im)
    def p(s, pts, col):
        s.d.polygon([(x * S, y * S) for x, y in pts], fill=col)
    def save(s, name):
        a = s.im.split()[3].filter(ImageFilter.MaxFilter(4 * S + 1 - (4 * S) % 2))      # 外面一圈深色描边
        o = Image.new("RGBA", s.im.size, INK); o.putalpha(a); o.alpha_composite(s.im)
        o = o.crop(o.getbbox()); k = 200.0 / max(o.size)      # 留边和旧图一样：最长边 200，居中
        o = o.resize((round(o.width * k), round(o.height * k)), Image.LANCZOS)
        f = Image.new("RGBA", (256, 256), (0, 0, 0, 0)); f.alpha_composite(o, ((256 - o.width) // 2, (256 - o.height) // 2)); f.save(OUT / name)


def beam(c, a, b, w0, w1, cols):
    """一道硬边光束：a 细 b 粗，末端劈成尖；cols 由外到里"""
    dx, dy = b[0] - a[0], b[1] - a[1]; L = math.hypot(dx, dy); dx /= L; dy /= L; nx, ny = -dy, dx
    for i, col in enumerate(cols):
        k = 1 - i / len(cols); u, v = w0 * k, w1 * k
        e = (b[0] - dx * i * 7, b[1] - dy * i * 7)
        c.p([(a[0] + nx * u, a[1] + ny * u), (e[0] + nx * v - dx * 16, e[1] + ny * v - dy * 16), (e[0] + nx * v * .45 - dx * 10, e[1] + ny * v * .45 - dy * 10),
             (e[0] + dx * 10, e[1] + dy * 10), (e[0] - nx * v * .5 - dx * 14, e[1] - ny * v * .5 - dy * 14), (e[0] - nx * v, e[1] - ny * v), (a[0] - nx * u, a[1] - ny * u)], col)


def shard(c, o, ang, r0, r1, w, cols):
    """一片菱形尖：从 o 沿 ang 方向 r0 → r1"""
    dx, dy = math.cos(ang), math.sin(ang); nx, ny = -dy, dx; m = r0 + (r1 - r0) * .38
    A, T = (o[0] + dx * r0, o[1] + dy * r0), (o[0] + dx * r1, o[1] + dy * r1)
    P, Q, M = (o[0] + dx * m + nx * w, o[1] + dy * m + ny * w), (o[0] + dx * m - nx * w, o[1] + dy * m - ny * w), (o[0] + dx * m, o[1] + dy * m)
    c.p([A, P, T, Q], cols[0]); c.p([A, M, T, Q], cols[1]); c.p([M, (M[0] - nx * w * .35, M[1] - ny * w * .35), T], cols[2])


RED, HOT, ORG, YEL, WHT = (214, 22, 44, 255), (255, 62, 48, 255), (255, 132, 30, 255), (255, 214, 70, 255), (255, 250, 232, 255)
# E 热视线：一双怒目，各射一束
c = C()
beam(c, (74, 78), (164, 222), 8, 21, [RED, HOT, YEL, WHT]); beam(c, (150, 62), (232, 180), 8, 19, [RED, HOT, YEL, WHT])
for x, y, k in [(70, 74, 1.0), (148, 58, .94)]:
    f = lambda pts: [(x + a * k, y + b * k) for a, b in pts]
    c.p(f([(-46, -14), (-8, -24), (34, -4), (22, 18), (-12, 22), (-34, 10)]), (236, 150, 20, 255))
    c.p(f([(-36, -8), (-6, -15), (25, 0), (16, 12), (-11, 15), (-27, 6)]), WHT)
    c.p(f([(-14, -13), (12, -8), (14, 9), (-4, 14), (-17, 4)]), HOT); c.p(f([(-6, -7), (6, -4), (7, 5), (-3, 7)]), YEL)
for q in [((186, 226), .6, 22), ((240, 200), -.3, 14), ((128, 226), 2.2, 18)]:
    shard(c, q[0], q[1], 0, q[2], 5, [ORG, YEL, WHT])
c.save("fist_e.png")
# Q 极寒吐息：一口气吹成一扇冰棱，前面一片六角雪花
c = C(); B = [(22, 112, 224, 255), (60, 208, 255, 255), (232, 252, 255, 255)]
for a, r1, w in [(-.74, 150, 12), (.62, 150, 12), (-.42, 190, 15), (.3, 188, 15), (-.06, 214, 19)]:
    shard(c, (24, 138), a, 12, r1, w, B)
for a, r0, r1 in [(-.95, 84, 112), (.86, 90, 120), (-.24, 178, 206), (.14, 196, 218)]:
    shard(c, (24, 138), a, r0, r1, 6, [B[1], B[2], B[2]])
o = (166, 130)
for i in range(6):
    t = math.pi / 3 * i + .26; dx, dy = math.cos(t), math.sin(t); nx, ny = -dy, dx
    for w, g, col in [(8, 54, B[0]), (4.5, 50, (255, 255, 255, 255))]:
        c.p([(o[0] + nx * w, o[1] + ny * w), (o[0] + dx * g + nx * w * .6, o[1] + dy * g + ny * w * .6), (o[0] + dx * (g + 6), o[1] + dy * (g + 6)), (o[0] + dx * g - nx * w * .6, o[1] + dy * g - ny * w * .6), (o[0] - nx * w, o[1] - ny * w)], col)
        for s in (-1, 1):
            q = (o[0] + dx * 28, o[1] + dy * 28); ex, ey = dx * .5 + nx * s * .87, dy * .5 + ny * s * .87; h = w * .6; l = 20 if w > 5 else 17
            c.p([(q[0] - ey * h, q[1] + ex * h), (q[0] + ex * l, q[1] + ey * l), (q[0] + ey * h, q[1] - ex * h)], col)
c.save("fist_q.png")
# 觉醒 E 日冕射线：一轮带日珥的太阳轰出一道粗光
c = C(); o = (88, 92)
for i in range(12):
    t = math.tau * i / 12 + .1
    if not .35 < (t % math.tau) < 1.25:
        shard(c, o, t, 36, 84 if i % 2 else 66, 11, [(236, 60, 30, 255), ORG, YEL])
beam(c, (96, 100), (226, 222), 25, 33, [RED, HOT, ORG, YEL, WHT])
for r, col in [(47, HOT), (40, ORG), (31, YEL), (20, WHT)]:
    c.p([(o[0] + math.cos(math.tau * i / 10 + .2) * r, o[1] + math.sin(math.tau * i / 10 + .2) * r) for i in range(10)], col)
for q in [((214, 150), -.6, 26), ((150, 222), 2.0, 24), ((188, 124), -.8, 16)]:
    shard(c, q[0], q[1], 0, q[2], 6, [ORG, YEL, WHT])
c.save("fist_e_aw.png")
shutil.copyfile(OLD / "fist_e.png", OUT / "fist_z.png")
shutil.copyfile(OLD / "fist_z.png", OUT / "fist_r.png")
P = Image.new("RGB", (8 * 200, 270), (30, 30, 44))
for i, k in enumerate(["e", "z", "q", "r", "e_aw", "z_aw", "q_aw", "r_aw"]):
    im = Image.open(OUT / ("fist_%s.png" % k)).convert("RGBA")
    a = im.resize((190, 190)); P.paste(a, (i * 200, 0), a); a = im.resize((56, 56)); P.paste(a, (i * 200 + 65, 200), a)
P.save(R / "_shots/preview/icons_new.jpg", quality=92)
