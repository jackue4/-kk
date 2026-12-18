"""MC-01 招牌图集：ATLAS.md「mc_sign」全部格子 → content/map_shibuya/textures/mc_sign.webp（2048×2048 RGB）+ atlas_sign.json（名字: [x, y, w, h, 2048, 2048]）。
   用法：python _tasks/city_machi/tex_sign.py [--only=名字前缀,…] [--sheet]。每格按 SS 倍画再缩小，四周各 4 像素同色出血。店名全部自编。
   排版 = SIZES（成品像素）+ 固定的摆放算法：尺寸表不动，位置就不动。"""
import os, sys, json, math, zlib
import numpy as np, cv2
from PIL import Image, ImageDraw, ImageFont
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.abspath(HERE + "/../.."); OUT = ROOT + "/content/map_shibuya/textures/mc_sign.webp"; JS = HERE + "/atlas_sign.json"
W = 2048; BL = 4; SS = 4

# ---------------------------------------------------------------- 名单和尺寸
SIZES = {}
def _s(names, w, h):
    for n in names.split(): SIZES[n] = (w, h)
_s("fascia_ramen fascia_cafe fascia_bakery fascia_books fascia_florist fascia_izakaya fascia_tofu fascia_barber fascia_laundry fascia_curry fascia_drug fascia_bento fascia_cycle fascia_sweets fascia_record fascia_realty", 576, 96)
_s("fascia_konbini", 960, 96); _s("fascia_konbini_side", 384, 96)
_s("vert_ramen vert_cafe vert_barber vert_izakaya vert_clinic vert_juku vert_karaoke vert_hotel", 104, 416)
_s("noren_ramen noren_izakaya noren_sweets noren_soba", 304, 152)
_s(" ".join("poster_%d" % i for i in range(12)), 180, 240); _s("flag_sale flag_new", 92, 276); _s("menu_0 menu_1 menu_2 menu_3", 156, 208)
_s("rs_50 rs_30 rs_nobike rs_noentry rs_stop rs_curve rs_cross rs_parking rs_school", 120, 120); _s("rs_oneway", 240, 120)
_s("big_slow", 240, 180); _s("gantry_0 gantry_1 gantry_2", 304, 152); _s("busstop", 120, 180)
_s("plate_addr_0 plate_addr_1 plate_addr_2 plate_addr_3", 168, 56); _s(" ".join("nameplate_%d" % i for i in range(6)), 112, 56); _s("plate_car_0 plate_car_1 plate_car_2 plate_car_3", 112, 56)
_s("sticker_ac sticker_meter", 96, 96); _s("notice_0 notice_1 notice_2 notice_3", 132, 176); _s("tactile_warn tactile_line", 96, 96); _s("manhole", 208, 208); _s("road_stop", 240, 120); _s("road_bike", 144, 144)
_s("vend_red vend_blue vend_white", 184, 368); _s("locker", 368, 184); _s("postbox", 96, 192); _s("coin_park parking_board", 112, 224); _s("bike_share", 216, 144)
_s("tarp_yellow", 448, 224); _s("banner_sakura", 92, 368); _s("lantern_sakura", 152, 152)


def pack():
    """最短边贴合的 MaxRects；输入顺序固定，所以结果固定"""
    P = BL * 2; free = [(0, 0, W, W)]; out = {}
    for n, (w, h) in sorted(SIZES.items(), key=lambda q: (-max(q[1]), -min(q[1]), q[0])):
        w2, h2 = w + P, h + P; best = None
        for x, y, fw, fh in free:
            if w2 <= fw and h2 <= fh:
                k = (min(fw - w2, fh - h2), max(fw - w2, fh - h2), y, x)
                if best is None or k < best[0]: best = (k, x, y)
        if best is None: raise SystemExit("放不下 " + n)
        _, x, y = best; out[n] = [x + BL, y + BL, w, h, W, W]; nf = []
        for a, b, fw, fh in free:
            if x >= a + fw or x + w2 <= a or y >= b + fh or y + h2 <= b: nf.append((a, b, fw, fh)); continue
            if x > a: nf.append((a, b, x - a, fh))
            if x + w2 < a + fw: nf.append((x + w2, b, a + fw - x - w2, fh))
            if y > b: nf.append((a, b, fw, y - b))
            if y + h2 < b + fh: nf.append((a, y + h2, fw, b + fh - y - h2))
        nf = list(dict.fromkeys(nf)); free = [r for i, r in enumerate(nf) if not any(j != i and q[0] <= r[0] and q[1] <= r[1] and q[0] + q[2] >= r[0] + r[2] and q[1] + q[3] >= r[1] + r[3] for j, q in enumerate(nf))]
    return out


# ---------------------------------------------------------------- 字体：B/M/N 黑体三档，SB 宋体特粗，H 细黑，YY 圆润特粗，CU 粗圆。整句缺字就整句换字体（圆体缺字 → 黑体磨圆）
FD = "C:/Windows/Fonts/"
FF = {"N": "Noto Sans SC (TrueType).otf", "M": "Noto Sans SC Medium (TrueType).otf", "B": "Noto Sans SC Bold (TrueType).otf", "SB": "Source Han Serif SC Heavy (TrueType).ttf", "H": "SourceHanSansCN-Normal.ttf", "YY": "HYYouYuan-85J.ttf", "CU": "FZ Cu Yuan M03S.ttf"}
_cm, _fc, SWAP = {}, {}, {}
def cmap(k):
    if k not in _cm:
        from fontTools.ttLib import TTFont
        _cm[k] = set(TTFont(FD + FF[k], lazy=True).getBestCmap())
    return _cm[k]
def font(k, px):
    q = (k, int(px)); _fc[q] = _fc.get(q) or ImageFont.truetype(FD + FF[k], max(4, int(px))); return _fc[q]
def hx(c, a=None):
    if isinstance(c, str): c = c.lstrip("#"); c = tuple(int(c[i:i + 2], 16) for i in range(0, len(c), 2))
    c = tuple(int(v) for v in c); return c if a is None else c[:3] + (int(a * 255),)
def mx(a, b, k): a, b = hx(a), hx(b); return tuple(int(a[i] * (1 - k) + b[i] * k) for i in range(3))
def seed(n): return np.random.default_rng(zlib.crc32(n.encode()))
def el(r): r = max(1, int(round(r))); return cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * r + 1, 2 * r + 1))
def noise(h, w, cell, rng, octv=3):
    o = np.zeros((h, w), np.float32); a = 1.0; t = 0
    for i in range(octv):
        cy, cx = (cell if isinstance(cell, tuple) else (cell, cell)); cy = max(1, cy / 2 ** i); cx = max(1, cx / 2 ** i); g = rng.random((int(h / cy) + 3, int(w / cx) + 3)).astype(np.float32)
        o += a * cv2.resize(g, (w, h), interpolation=cv2.INTER_CUBIC); t += a; a *= .5
    return o / t


class A:
    """一格画布。坐标都是成品像素（浮点），内部放大 SS 倍"""
    def __init__(s, w, h, bg="#ffffff"):
        s.w, s.h = w, h; s.im = Image.new("RGB", (round(w * SS), round(h * SS)), hx(bg)[:3]); s.dr = ImageDraw.Draw(s.im); s.clip = None
    def _p(s, pts): return [(x * SS, y * SS) for x, y in pts]
    def comp(s, mask, col, off=(0, 0)):
        """mask：整幅或带偏移的 uint8 数组；col：颜色 / (上色, 下色) 渐变 / RGB 数组"""
        H_, W_ = s.im.size[1], s.im.size[0]; ox, oy = int(round(off[0])), int(round(off[1])); mh, mw = mask.shape; x0, y0, x1, y1 = max(ox, 0), max(oy, 0), min(ox + mw, W_), min(oy + mh, H_)
        if x1 <= x0 or y1 <= y0: return
        m = mask[y0 - oy:y1 - oy, x0 - ox:x1 - ox]
        if s.clip is not None: m = (m.astype(np.float32) * s.clip[y0:y1, x0:x1] / 255).astype(np.uint8)
        if isinstance(col, np.ndarray): src = Image.fromarray(col[y0 - oy:y1 - oy, x0 - ox:x1 - ox].astype(np.uint8))
        elif isinstance(col, list):
            t = np.linspace(0, 1, mh)[y0 - oy:y1 - oy, None, None]; n = len(col) - 1; k = np.clip((t * n).astype(int), 0, n - 1); cs = np.array([hx(c)[:3] for c in col], float); f = t * n - k; src = cs[k[..., 0]] * (1 - f) + cs[k[..., 0] + 1] * f; src = Image.fromarray(np.broadcast_to(src, (y1 - y0, x1 - x0, 3)).astype(np.uint8))
        else:
            c = hx(col); src = Image.new("RGB", (x1 - x0, y1 - y0), c[:3])
            if len(c) > 3: m = (m.astype(np.float32) * c[3] / 255).astype(np.uint8)
        s.im.paste(src, (x0, y0), Image.fromarray(m)); s.dr = ImageDraw.Draw(s.im)
    def mask(s, fn):
        m = Image.new("L", s.im.size, 0); fn(ImageDraw.Draw(m)); return np.asarray(m)
    def _do(s, fn, col):
        if isinstance(col, (list, np.ndarray)) or len(hx(col)) > 3 or s.clip is not None: s.comp(s.mask(lambda d: fn(d, 255)), col)
        else: fn(s.dr, hx(col))
    def gbox(s, x, y, w, h, col): s.comp(np.full((round(h * SS), round(w * SS)), 255, np.uint8), col, (x * SS, y * SS))
    def rect(s, x, y, w, h, col):
        if isinstance(col, list): return s.gbox(x, y, w, h, col)
        s._do(lambda d, c: d.rectangle([x * SS, y * SS, (x + w) * SS - 1, (y + h) * SS - 1], fill=c), col)
    def rr(s, x, y, w, h, r, col, b=0, bc=None):
        if isinstance(col, list):
            m = Image.new("L", (round(w * SS), round(h * SS)), 0); ImageDraw.Draw(m).rounded_rectangle([0, 0, w * SS - 1, h * SS - 1], r * SS, fill=255); s.comp(np.asarray(m), col, (x * SS, y * SS))
        elif col is not None: s._do(lambda d, c: d.rounded_rectangle([x * SS, y * SS, (x + w) * SS - 1, (y + h) * SS - 1], r * SS, fill=c), col)
        if b: s._do(lambda d, c: d.rounded_rectangle([x * SS, y * SS, (x + w) * SS - 1, (y + h) * SS - 1], r * SS, outline=c, width=max(1, round(b * SS))), bc)
    def frame(s, x, y, w, h, b, col): s._do(lambda d, c: d.rectangle([x * SS, y * SS, (x + w) * SS - 1, (y + h) * SS - 1], outline=c, width=max(1, round(b * SS))), col)
    def poly(s, pts, col): s._do(lambda d, c: d.polygon(s._p(pts), fill=c), col)
    def line(s, pts, w, col, cap=True):
        def f(d, c):
            q = s._p(pts); d.line(q, fill=c, width=max(1, round(w * SS)), joint="curve")
            if cap or (len(q) > 8 and w * SS > 6):      # 粗曲线的接缝用圆点补上
                r = w * SS / 2 - (0 if cap else .5)
                for x, y in (q if len(q) > 8 and w * SS > 6 else (q[0], q[-1]))[0 if cap else 1:None if cap else -1]: d.ellipse([x - r, y - r, x + r, y + r], fill=c)
        s._do(f, col)
    def ell(s, x, y, rx, ry=None, col="#000000"):
        ry = rx if ry is None else ry; s._do(lambda d, c: d.ellipse([(x - rx) * SS, (y - ry) * SS, (x + rx) * SS, (y + ry) * SS], fill=c), col)
    def ring(s, x, y, r, b, col): s._do(lambda d, c: d.ellipse([(x - r) * SS, (y - r) * SS, (x + r) * SS, (y + r) * SS], outline=c, width=max(1, round(b * SS))), col)
    def arc(s, x, y, r, a0, a1, b, col, ry=None):
        ry = r if ry is None else ry; t = np.radians(np.linspace(a0, a1, 48)); s.line([(x + r * math.cos(q), y + ry * math.sin(q)) for q in t], b, col)
    def pie(s, x, y, r, a0, a1, col, ry=None):
        ry = r if ry is None else ry; s._do(lambda d, c: d.pieslice([(x - r) * SS, (y - ry) * SS, (x + r) * SS, (y + ry) * SS], a0, a1, fill=c), col)
    def blob(s, pts, col, n=14):
        """闭合光滑曲线（Catmull-Rom）"""
        s.poly(smooth(pts, n), col)
    def curve(s, pts, w, col, n=14): s.line(smooth(pts, n, False), w, col)
    def soft(s, fn, col, blur):
        m = s.mask(fn) if callable(fn) else fn; s.comp(cv2.GaussianBlur(m, (0, 0), blur * SS), col)
    def mul(s, k):
        """整幅乘一张明暗图（0~2，成品分辨率任意）"""
        k = cv2.resize(np.asarray(k, np.float32), s.im.size, interpolation=cv2.INTER_LINEAR); k = k[..., None] if k.ndim == 2 else k; s.im = Image.fromarray(np.clip(np.asarray(s.im, np.float32) * k, 0, 255).astype(np.uint8)); s.dr = ImageDraw.Draw(s.im)
    def glow(s, x, y, r, col, k=1.0):
        yy, xx = np.mgrid[0:s.im.size[1], 0:s.im.size[0]].astype(np.float32); d = np.hypot(xx / SS - x, yy / SS - y) / r; s.comp((np.clip(1 - d, 0, 1) ** 2 * 255 * k).astype(np.uint8), col)
    def put(s, o, x, y, sc=1.0, rot=0.0):
        """贴另一块画布（不透明）"""
        im = o.im.resize((max(1, round(o.im.size[0] * sc)), max(1, round(o.im.size[1] * sc))), Image.LANCZOS); m = Image.new("L", im.size, 255)
        if rot: im = im.rotate(rot, Image.BICUBIC, expand=True); m = m.rotate(rot, Image.BICUBIC, expand=True)
        s.im.paste(im, (round(x * SS - im.size[0] / 2), round(y * SS - im.size[1] / 2)), m); s.dr = ImageDraw.Draw(s.im)

    # ---- 字
    def t(s, x, y, txt, size, f="B", col="#222222", a="mm", tr=0.0, w=None, v=False, st=(), sh=None, rd=0.0, sk=0.0, rough=0.0, bold=0.0, rot=0.0, sx=1.0, fit=False):
        """a = 锚点（l/m/r + t/m/b，按墨迹框）；tr 字距（em）；w 最大宽（竖排时是最大高），超了压扁（日本招牌的长体），fit=True 正好撑满；
           st = [(粗, 色)…] 从里到外的描边；sh = (dx, dy, 色) 实影；rd 磨圆；rough 毛笔边；bold 加粗；sk 斜切"""
        miss = [c for c in txt if c not in " 　\n" and ord(c) not in cmap(f)]
        if miss:
            SWAP[txt] = (f, "".join(miss))
            if f in ("YY", "CU"): rd = max(rd, size * .022); bold = max(bold, size * (.008 if f == "YY" else 0))
            f = "B"
            bad = [c for c in txt if c not in " 　\n" and ord(c) not in cmap("B")]
            if bad: raise SystemExit("所有字体都缺字：" + "".join(bad) + " in " + txt)
        px = size * SS; F = font(f, px); pad = int(px * .6 + (bold + sum(q[0] for q in st)) * SS + 8)
        if v:
            step = px * (1 + tr); m = np.zeros((int(step * len(txt) + 2 * pad), int(px + 2 * pad)), np.uint8)
            for i, ch in enumerate(txt):
                g = Image.new("L", (int(px * 1.5), int(px * 1.5)), 0); d = ImageDraw.Draw(g); c0 = px * .75; d.text((c0, c0 + px * .38), ch, font=F, fill=255, anchor="ms")
                if ch in "ー〜～（）()「」『』－—…=-": g = g.rotate(-90 if ch not in "ー" else 90, Image.BICUBIC); g = g.transpose(Image.FLIP_LEFT_RIGHT) if ch == "ー" else g
                ga = np.asarray(g); dx = px * .10 if ch in "ャュョッァィゥェォゃゅょっぁぃぅぇぉ" else px * .55 if ch in "、。" else 0; dy = -dx
                X = int(pad + px / 2 - c0 + dx); Y = int(pad + step * i + px / 2 - c0 + dy); hh, ww = ga.shape; y0, x0 = max(Y, 0), max(X, 0); y1, x1 = min(Y + hh, m.shape[0]), min(X + ww, m.shape[1]); m[y0:y1, x0:x1] = np.maximum(m[y0:y1, x0:x1], ga[y0 - Y:y1 - Y, x0 - X:x1 - X])
        else:
            adv = [F.getlength(c) + tr * px for c in txt]; g = Image.new("L", (int(sum(adv) + 2 * pad), int(px * 1.3 + 2 * pad)), 0); d = ImageDraw.Draw(g); X = pad
            for c, q in zip(txt, adv): d.text((X, pad + px), c, font=F, fill=255, anchor="ls"); X += q
            m = np.asarray(g).copy()
        ys, xs = np.where(m > 60); bx = [xs.min(), ys.min(), xs.max() + 1, ys.max() + 1]
        if w or sx != 1.0:
            cur = (bx[3] - bx[1]) if v else (bx[2] - bx[0]); k = sx if not w else (w * SS / cur if (fit or cur * sx > w * SS) else sx)
            m = cv2.resize(m, None, fx=1 if v else k, fy=k if v else 1, interpolation=cv2.INTER_AREA if k < 1 else cv2.INTER_CUBIC); i, j = (1, 3) if v else (0, 2); bx[i] *= k; bx[j] *= k
        if sk: M = np.float32([[1, -sk, sk * (bx[1] + bx[3]) / 2], [0, 1, 0]]); m = cv2.warpAffine(m, M, (m.shape[1], m.shape[0]), flags=cv2.INTER_LINEAR)
        if bold: m = cv2.dilate(m, el(bold * SS))
        if rd: q = cv2.GaussianBlur(m, (0, 0), rd * SS).astype(np.float32); m = np.clip((q - 118) * 12 / max(rd, .5) + 128, 0, 255).astype(np.uint8)
        if rough:      # 笔墨边：细碎的抖边；rough > .5 再加几道飞白
            rg = seed(txt); hh, ww = m.shape; n1 = noise(hh, ww, px * .09, rg) - .5; n2 = noise(hh, ww, px * .09, rg) - .5; yy, xx = np.mgrid[0:hh, 0:ww].astype(np.float32); m = cv2.remap(m, xx + n1 * rough * px * .13, yy + n2 * rough * px * .13, cv2.INTER_LINEAR)
            if rough > .5: dry = noise(hh, ww, (px * .02, px * .45), rg, 2); m = np.where(dry < .16 + .12 * rough, 0, m).astype(np.uint8)
            m = cv2.GaussianBlur(m, (0, 0), SS * .35)
        cx = {"l": bx[0], "m": (bx[0] + bx[2]) / 2, "r": bx[2]}[a[0]]; cy = {"t": bx[1], "m": (bx[1] + bx[3]) / 2, "b": bx[3]}[a[1]]
        if rot: M = cv2.getRotationMatrix2D((float(cx), float(cy)), rot, 1); P = int(max(m.shape) * .5); m = cv2.copyMakeBorder(m, P, P, P, P, cv2.BORDER_CONSTANT); cx += P; cy += P; M = cv2.getRotationMatrix2D((float(cx), float(cy)), rot, 1); m = cv2.warpAffine(m, M, (m.shape[1], m.shape[0]), flags=cv2.INTER_LINEAR)
        o = (x * SS - cx, y * SS - cy); L = []; acc = 0.0; mm = m
        for b, c in st: acc += b; L.append((cv2.dilate(m, el(acc * SS)), c))
        top = L[-1][0] if L else m
        if sh:
            n = max(1, int(max(abs(sh[0]), abs(sh[1])) * SS / 2)); sm = np.zeros_like(top); hh, ww = top.shape
            for i in range(1, n + 1): k = i / n; sm = np.maximum(sm, cv2.warpAffine(top, np.float32([[1, 0, sh[0] * SS * k], [0, 1, sh[1] * SS * k]]), (ww, hh)))
            s.comp(sm, sh[2], o)
        for q, c in reversed(L): s.comp(q, c, o)
        if isinstance(col, list):      # 渐变按墨迹高度
            yy = np.where(m.max(1) > 60)[0]; y0, y1 = int(yy[0]), int(yy[-1]) + 1; s.comp(m[max(0, y0 - 4):y1 + 4], col, (o[0], o[1] + max(0, y0 - 4)))
        else: s.comp(m, col, o)
        return (bx[2] - bx[0]) / SS, (bx[3] - bx[1]) / SS

    def done(s): return cv2.resize(np.asarray(s.im), (s.w, s.h), interpolation=cv2.INTER_AREA)


def smooth(pts, n=14, close=True):
    P = np.array(pts, float); k = len(P); out = []
    for i in range(k if close else k - 1):
        g = (lambda j: P[j % k]) if close else (lambda j: P[min(max(j, 0), k - 1)]); a, b, c, d = g(i - 1), g(i), g(i + 1), g(i + 2)
        for t in np.linspace(0, 1, n, endpoint=False): out.append(tuple(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - 3 * c + d - a) * t ** 3)))
    if not close: out.append(tuple(P[-1]))
    return out


ART = {}
def art(n, bg="#ffffff"):
    def f(fn): ART[n] = (fn, bg); return fn
    return f


# ================================================================ 花纹和小图标
TAU = math.tau
def wood(a, x, y, w, h, col, planks=1, vert=False, k=.16, sd=1, gap=True):
    H_, W_ = round(h * SS), round(w * SS); g = np.random.default_rng(sd); c = np.array(hx(col), np.float32); L, S_ = (H_, W_) if vert else (W_, H_)
    n = noise(S_, L, (S_ / planks * .10, L * .9), g, 3); m = noise(S_, L, (S_ / planks * .7, L * .8), g, 2); r = .5 + .5 * np.sin((m * 26 + np.linspace(0, planks * 9, S_)[:, None]).astype(np.float32)); t = 1 + (n - .5) * k * 2 + (r - .5) * k * .55; ps = S_ / planks
    for i in range(planks):
        p0, p1 = int(i * ps), int((i + 1) * ps); t[p0:p1] *= 1 + g.uniform(-.5, .5) * k
        if gap and planks > 1: t[p0:p0 + max(1, int(SS * .5))] *= 1.16; t[p1 - max(2, int(SS * .9)):p1] *= .48
    t = t.T if vert else t; a.comp(np.full((H_, W_), 255, np.uint8), np.clip(c * t[..., None], 0, 255), (x * SS, y * SS))
def blit(a, o, x, y): a.im.paste(o.im, (round(x * SS), round(y * SS))); a.dr = ImageDraw.Draw(a.im)
def diag(a, x, y, w, h, cols, step, lean=1.0):
    o = A(w, h, cols[0]); n = len(cols); i = 0; X = -h * abs(lean) - step
    while X < w + h * abs(lean) + step: o.poly([(X, h), (X + step, h), (X + step + h * lean, 0), (X + h * lean, 0)], cols[i % n]); X += step; i += 1
    blit(a, o, x, y)
def ichimatsu(a, x, y, w, h, n, c0, c1):
    s = h / n; o = A(w, h, c0)
    for j in range(n):
        for i in range(int(w / s) + 1):
            if (i + j) % 2: o.rect(i * s, j * s, s, s, c1)
    blit(a, o, x, y)
def seigaiha(a, x, y, w, h, r, c0, c1, lw=1.1):
    o = A(w, h, c0); j = 0; Y = -r * .2
    while Y < h + r * 1.2:
        for i in range(-1, int(w / (2 * r)) + 2):
            X = i * 2 * r + (r if j % 2 else 0)
            for q in (1, .72, .44, .18): o.ell(X, Y + r * .4, r * q, r * q, c1); o.ell(X, Y + r * .4, max(.2, r * q - lw), max(.2, r * q - lw), c0)
        Y += r * .5; j += 1
    blit(a, o, x, y)
def raimon(a, x, y, w, s, col, lw=None):
    """雷纹边：s = 高"""
    lw = lw or s / 7; n = max(1, round(w / (s * 1.22))); p = w / n; u = s / 6.0
    for i in range(n):
        X = x + i * p + (p - s) / 2; a.line([(X + .5 * u, y + 5.5 * u), (X + .5 * u, y + .5 * u), (X + 5.5 * u, y + .5 * u), (X + 5.5 * u, y + 4.4 * u), (X + 2.0 * u, y + 4.4 * u), (X + 2.0 * u, y + 2.3 * u), (X + 3.9 * u, y + 2.3 * u)], lw, col, False)
def halftone(a, x0, y0, x1, y1, step, r0, r1, col, horiz=False):
    j = 0; y = y0
    while y <= y1:
        x = x0 + (step / 2 if j % 2 else 0)
        while x <= x1:
            k = (x - x0) / max(1, x1 - x0) if horiz else (y - y0) / max(1, y1 - y0); r = r0 + (r1 - r0) * k
            if r > .12: a.ell(x, y, r, r, col)
            x += step
        y += step * .866; j += 1
def rays(a, x, y, r, n, col, off=0.0, r0=0.0):
    for i in range(n):
        t0 = (i + off) * TAU / n; t1 = t0 + TAU / n / 2; a.poly([(x + q * math.cos(t), y + q * math.sin(t)) for q, t in ((r0, t0), (r, t0), (r, t1), (r0, t1))], col)
def star(a, x, y, r, col, n=5, k=.45, rot=-90): a.poly([(x + r * (1 if i % 2 == 0 else k) * math.cos(math.radians(rot + i * 180 / n)), y + r * (1 if i % 2 == 0 else k) * math.sin(math.radians(rot + i * 180 / n))) for i in range(2 * n)], col)
def spark(a, x, y, r, col): star(a, x, y, r, col, 4, .24)
def petal(x, y, r, ang, wd=.62):
    """一片樱花瓣（尖端有缺口）"""
    P = [(0, 0), (.22, -.30 * wd), (.58, -.52 * wd), (.90, -.40 * wd), (1.0, -.16 * wd), (.80, 0), (1.0, .16 * wd), (.90, .40 * wd), (.58, .52 * wd), (.22, .30 * wd)]; P = smooth(P[:5], 4, False) + [P[5]] + smooth(P[6:] + P[:1], 4, False)[:-1]; c, d = math.cos(ang), math.sin(ang); return [(x + r * (c * u - d * v), y + r * (d * u + c * v)) for u, v in P]
def sakura(a, x, y, r, col, mid="#d8557f", rot=0.0, line=None, core=True):
    an = [-math.pi / 2 + rot + i * TAU / 5 for i in range(5)]
    if line: [a.poly(petal(x, y, r * 1.10, t, .98), line) for t in an]
    [a.poly(petal(x, y, r * .98, t, .82), col) for t in an]
    if core and r > 3:
        for t in an:
            t += TAU / 10
            if r > 7: a.line([(x, y), (x + r * .36 * math.cos(t), y + r * .36 * math.sin(t))], max(.5, r * .045), mid); a.ell(x + r * .38 * math.cos(t), y + r * .38 * math.sin(t), r * .055, r * .055, mid)
        a.ell(x, y, r * .13, r * .13, mid)
def daisy(a, x, y, r, col, mid, n=8, rot=0.0, w=.30):
    for i in range(n):
        t = rot + i * TAU / n; c, d = math.cos(t), math.sin(t); a.blob([(x + r * (c * u - d * v), y + r * (d * u + c * v)) for u, v in ((.1, 0), (.45, -w), (.9, -w * .8), (1.0, 0), (.9, w * .8), (.45, w))], col, 5)
    a.ell(x, y, r * .28, r * .28, mid)
def leaf(a, x, y, r, ang, col, vein=None, w=.28):
    c, d = math.cos(ang), math.sin(ang); f = lambda u, v: (x + r * (c * u - d * v), y + r * (d * u + c * v)); a.poly(smooth([f(0, 0), f(.35, -w), f(.75, -w * .7), f(1, 0), f(.75, w * .7), f(.35, w)], 6), col)
    if vein: a.line([f(0, 0), f(.85, 0)], max(.4, r * .04), vein)
def arrow(a, x, y, L_, w, hw, hl, ang, col):
    """箭头：(x, y) 是尾巴"""
    c, d = math.cos(ang), math.sin(ang); f = lambda u, v: (x + c * u - d * v, y + d * u + c * v); a.poly([f(0, -w / 2), f(L_ - hl, -w / 2), f(L_ - hl, -hw / 2), f(L_, 0), f(L_ - hl, hw / 2), f(L_ - hl, w / 2), f(0, w / 2)], col)

def ic_bowl(a, x, y, r, c="#fff4dc", c2="#c4231f", steam="#fff4dc"):
    a.pie(x, y, r, 0, 180, c, r * .86); a.rect(x - r * .42, y + r * .78, r * .84, r * .16, c); a.rr(x - r * 1.12, y - r * .13, r * 2.24, r * .2, r * .08, c)
    for i in range(5): a.poly([(x + r * (-.72 + i * .33 + u), y + r * v) for u, v in ((0, .18), (.14, .18), (.21, .40), (.07, .40))], c2)
    for i in (-1, 0, 1): a.curve([(x + r * (i * .42 + u), y - r * v) for u, v in ((0, .26), (.14, .46), (-.12, .68), (.04, .9))], r * .10, steam)
    a.line([(x + r * .25, y - r * .2), (x + r * 1.12, y - r * .86)], r * .08, c); a.line([(x + r * .5, y - r * .2), (x + r * 1.24, y - r * .70)], r * .08, c)
def ic_cup(a, x, y, r, c, bg, heart=None, steam=True):
    a.ring(x + r * .72, y + r * .02, r * .36, r * .13, c); a.poly(smooth([(x + u * r, y + v * r) for u, v in ((-.78, -.42), (.78, -.42), (.72, .25), (.34, .62), (-.34, .62), (-.72, .25))], 8), c); a.rr(x - r * .98, y + r * .72, r * 1.96, r * .13, r * .06, c)
    if heart: a.ell(x - r * .12, y - r * .02, r * .15, r * .15, heart); a.ell(x + r * .12, y - r * .02, r * .15, r * .15, heart); a.poly([(x - r * .26, y + r * .04), (x + r * .26, y + r * .04), (x, y + r * .34)], heart)
    if steam:
        for i in (-.36, 0, .36): a.curve([(x + r * (i + u), y - r * v) for u, v in ((0, .58), (.1, .74), (-.08, .9), (.05, 1.08))], r * .085, c)
def ic_loaf(a, x, y, r, c="#c9803c", hi="#f0c684", ln="#7d441d"):
    P = [(-.9, .62), (-.9, -.05), (-1.02, -.35), (-.72, -.66), (0, -.72), (.72, -.66), (1.02, -.35), (.9, -.05), (.9, .62)]; a.poly(smooth([(x + u * r, y + v * r) for u, v in P], 6), ln)
    P2 = [(-.76, .5), (-.76, -.08), (-.86, -.32), (-.6, -.54), (0, -.58), (.6, -.54), (.86, -.32), (.76, -.08), (.76, .5)]; a.poly(smooth([(x + u * r, y + v * r) for u, v in P2], 6), hi)
    for u, v, q in ((-.24, -.12, .10), (.26, .12, .08), (-.05, .28, .06), (.3, -.25, .05)): a.ell(x + u * r, y + v * r, q * r, q * r, c)
def ic_croissant(a, x, y, r, c="#d68a3c", d="#8f4f1f", hi="#f2bd70"):
    for k, t in enumerate((-64, -34, 64, 34, 0)):
        q = math.radians(t - 90); X = x + r * .72 * math.cos(q); Y = y + r * .5 + r * .78 * math.sin(q); z = (.28, .40, .28, .40, .50)[k] * r; a.ell(X, Y, z * 1.10, z * 1.10, d); a.ell(X, Y, z * .9, z * .9, c); a.ell(X - z * .1, Y - z * .38, z * .5, z * .28, hi)
def ic_wheat(a, x, y, h, c, lean=0.2):
    a.curve([(x, y), (x + lean * h * .4, y - h * .5), (x + lean * h, y - h)], h * .035, c)
    for i in range(5):
        k = .45 + i * .12; X = x + lean * h * k; Y = y - h * k; leaf(a, X, Y, h * .20, -math.pi / 2 + .62 + lean, c, None, .30); leaf(a, X, Y, h * .20, -math.pi / 2 - .62 + lean, c, None, .30)
    leaf(a, x + lean * h, y - h * .98, h * .2, -math.pi / 2 + lean, c, None, .30)
def ic_bird(a, x, y, r, c, fl=1):
    f = lambda P: [(x + fl * u * r, y + v * r) for u, v in P]
    a.poly(smooth(f([(-1.0, -.15), (-.55, -.42), (-.1, -.2), (.5, .08), (1.15, .12), (.5, .34), (-.2, .38), (-.68, .12)]), 8), c); a.poly(f([(-.95, -.24), (-1.3, -.08), (-.93, .02)]), c); a.poly(smooth(f([(-.35, -.1), (.05, -.7), (.72, -.95), (.5, -.35), (.25, .1)]), 8), c)
def ic_book(a, x, y, r, c, ln):
    for q in (-1, 1): a.poly(smooth([(x, y - r * .42), (x + q * r * .4, y - r * .62), (x + q * r * .98, y - r * .5)], 8, False) + smooth([(x + q * r * .98, y + r * .46), (x + q * r * .4, y + r * .34), (x, y + r * .56)], 8, False), c)
    a.line([(x, y - r * .42), (x, y + r * .56)], r * .07, ln)
    for q in (-1, 1):
        for j in range(3): a.line([(x + q * r * .2, y - r * .24 + j * r * .22), (x + q * r * .78, y - r * .30 + j * r * .22)], r * .06, ln)
def ic_washer(a, x, y, r, c, bg, water):
    a.rr(x - r * .8, y - r, r * 1.6, r * 2, r * .16, c); a.rect(x - r * .62, y - r * .56, r * 1.24, r * .07, bg); a.ell(x + r * .5, y - r * .76, r * .1, r * .1, bg); a.ell(x + r * .22, y - r * .76, r * .1, r * .1, bg); a.rect(x - r * .58, y - r * .82, r * .5, r * .12, bg)
    a.ell(x, y + r * .22, r * .6, r * .6, bg); a.ell(x, y + r * .22, r * .48, r * .48, c); a.pie(x, y + r * .22, r * .42, 8, 172, water); a.ell(x - r * .14, y + r * .1, r * .1, r * .1, water); a.ell(x + r * .16, y + r * .02, r * .06, r * .06, water)
def ic_cross(a, x, y, r, c): a.rect(x - r * .34, y - r, r * .68, r * 2, c); a.rect(x - r, y - r * .34, r * 2, r * .68, c)
def ic_onigiri(a, x, y, r, c="#fffaf0", nori="#22252b", ln=None):
    P = [(0, -.95), (.42, -.45), (.95, .52), (.7, .82), (-.7, .82), (-.95, .52), (-.42, -.45)]
    if ln: a.poly(smooth([(x + u * r * 1.12, y + v * r * 1.12) for u, v in P], 8), ln)
    a.poly(smooth([(x + u * r, y + v * r) for u, v in P], 8), c); a.rect(x - r * .34, y + r * .12, r * .68, r * .74, nori)
def ic_bike(a, x, y, r, c, w=None):
    w = w or r * .1; R = r * .48; x0, x1 = x - r * .72, x + r * .72; yb = y + r * .32; a.ring(x0, yb, R, w, c); a.ring(x1, yb, R, w, c); cr = (x - r * .08, yb + r * .03); st = (x - r * .30, y - r * .40); hd = (x + r * .44, y - r * .42)
    for p in ([(x0, yb), cr, hd, st, (x0, yb)], [cr, st], [hd, (x1, yb)]): a.line(p, w, c)
    a.line([st, (x - r * .36, y - r * .56)], w, c); a.line([(x - r * .56, y - r * .58), (x - r * .18, y - r * .58)], w * 1.5, c); a.line([hd, (x + r * .38, y - r * .70), (x + r * .64, y - r * .74)], w, c); a.ell(cr[0], cr[1], r * .11, r * .11, c)
def ic_vinyl(a, x, y, r, lab="#f0a52a", c="#101014", gr="#34343e"):
    a.ell(x, y, r, r, c); [a.ring(x, y, r * k, r * .018, gr) for k in np.arange(.46, .97, .085)]
    for t in (200, 20): a.pie(x, y, r * .95, t, t + 24, hx("#8a8a9a", .22))
    a.ell(x, y, r * .36, r * .36, lab); a.ring(x, y, r * .27, r * .025, mx(lab, "#000000", .35)); a.ell(x, y, r * .06, r * .06, "#f2efe6")
def ic_house(a, x, y, r, c, win):
    a.poly([(x + u * r, y + v * r) for u, v in ((-1.05, -.05), (0, -.95), (1.05, -.05), (.78, -.05), (.78, .85), (-.78, .85), (-.78, -.05))], c); a.rect(x + r * .42, y - r * .88, r * .22, r * .5, c)
    for i in range(4): a.rect(x - r * .30 + i % 2 * r * .32, y - r * .02 + i // 2 * r * .32, r * .27, r * .27, win)
def ic_cat(a, x, y, r, c, eye=None):
    """坐着的猫剪影，脚底在 y + r"""
    a.poly(smooth([(x + u * r, y + v * r) for u, v in ((-.62, 1), (-.60, .45), (-.34, -.02), (.34, -.02), (.60, .45), (.62, 1))], 8), c); a.ell(x, y - r * .40, r * .46, r * .40, c)
    for q in (-1, 1): a.poly([(x + q * r * .45, y - r * .45), (x + q * r * .42, y - r * .98), (x + q * r * .06, y - r * .74)], c)
    a.curve([(x + r * .5, y + r * .88), (x + r * .95, y + r * .86), (x + r * 1.05, y + r * .45), (x + r * .86, y + r * .22)], r * .17, c)
    if eye:
        for q in (-1, 1): a.ell(x + q * r * .18, y - r * .42, r * .075, r * .10, eye)
        a.poly([(x - r * .05, y - r * .27), (x + r * .05, y - r * .27), (x, y - r * .21)], eye)
def ic_beer(a, x, y, r, gl="#f7b52a", foam="#fff8e8", ln="#fff8e8"):
    a.rr(x + r * .42, y - r * .28, r * .52, r * .74, r * .18, None, r * .13, ln); a.rr(x - r * .58, y - r * .5, r * 1.12, r * 1.35, r * .12, ln); a.rr(x - r * .48, y - r * .34, r * .92, r * 1.09, r * .07, gl)
    for i in (-.28, 0, .24): a.rect(x + i * r - r * .03, y - r * .15, r * .09, r * .72, mx(gl, "#ffffff", .4))
    for i, q in ((-.42, .25), (-.1, .32), (.26, .27)): a.ell(x + i * r, y - r * .55, q * r, q * r * .85, foam)
def seal(a, x, y, s, txt, col="#c8281f", fg="#fbeee0", f="B", r=.12):
    a.rr(x - s / 2, y - s / 2, s, s, s * r, col); n = len(txt)
    if n == 1: a.t(x, y, txt, s * .72, f, fg)
    elif n == 2: a.t(x, y, txt, s * .42, f, fg, v=True, w=s * .82)
    else: a.t(x + s * .21, y, txt[:(n + 1) // 2], s * .38, f, fg, v=True, w=s * .82); a.t(x - s * .21, y, txt[(n + 1) // 2:], s * .38, f, fg, v=True, w=s * .82)
def edge(a, hi=1.10, lo=.72, b=1.6):
    """板子自己的倒角：上、左亮，下、右暗"""
    k = np.ones((a.h * 2, a.w * 2), np.float32); q = int(b * 2); k[:q] = hi; k[-q:] = lo; k[:, :q] *= hi ** .5; k[:, -q:] *= lo ** .6; a.mul(k)
def lightbox(a, c="#c9ccd2", b=3.0):
    """灯箱：里面中间亮两头略暗 + 铝框"""
    y = np.linspace(-1, 1, 64)[:, None]; x = np.linspace(-1, 1, 64)[None]; a.mul(1.03 - .09 * np.abs(y) ** 3 - .05 * np.abs(x) ** 6); a.frame(0, 0, a.w, a.h, b, c); a.frame(b - .2, b - .2, a.w - 2 * b + .4, a.h - 2 * b + .4, .8, hx("#1a1c24", .55)); a.rect(0, 0, a.w, .9, "#eceef2"); a.rect(0, a.h - 1.0, a.w, 1.0, "#7d818c")
def wear(a, sd, k=.05): a.mul(1 + (noise(48, max(48, int(48 * a.w / a.h)), 14, np.random.default_rng(sd), 3) - .5) * 2 * k)


# ================================================================ 店招横匾 576×96
@art("fascia_ramen")
def _(a):
    a.rect(0, 0, 576, 96, ["#cf2a22", "#b01a1a"]); a.rect(0, 0, 576, 15, "#7c0f12"); a.rect(0, 81, 576, 15, "#7c0f12"); raimon(a, 4, 2.2, 568, 10.6, "#f2bd3a", 1.5); raimon(a, 4, 83.2, 568, 10.6, "#f2bd3a", 1.5)
    a.ell(54, 48, 29, 29, "#f6c63c"); a.ell(54, 48, 26.5, 26.5, "#7c0f12"); ic_bowl(a, 52, 50, 16)
    a.t(232, 48.5, "ラーメン", 63, "YY", ["#ffe36a", "#ffc21f"], w=262, fit=True, st=[(2.4, "#5d0a0c")], sh=(2.6, 2.6, "#4a0709"))
    a.rect(382, 22, 1.4, 52, "#f2bd3a"); a.t(394, 40, "坂ノ上軒", 36, "B", "#fff6e4", "lm", tr=.06, w=164, fit=True); a.t(394, 67, "自家製麺・鶏ガラ醤油", 14, "M", "#ffd873", "lm", w=164, fit=True); edge(a)
@art("fascia_cafe")
def _(a):
    wood(a, 0, 0, 576, 96, "#52341f", 4, sd=3, k=.2); a.rr(7, 7, 562, 82, 9, None, 1.3, "#d9b98a"); a.rr(11, 11, 554, 74, 6, None, .7, "#d9b98a")
    ic_cup(a, 62, 50, 22, "#f3e3c4", "#52341f", "#8a4a2c"); a.t(104, 30, "喫　茶", 16, "M", "#e0b878", "lm"); a.t(104, 60, "こもれび坂", 38, "CU", "#f6e8cc", "lm", tr=.10, sh=(1, 1.4, "#24140c"))
    a.t(470, 38, "COFFEE", 25, "M", "#f3e3c4", tr=.16); a.rect(408, 52.5, 124, .9, "#d9b98a"); a.t(470, 65, "トースト・クリームソーダ", 11.5, "M", "#e8cfa2", w=124, fit=True); edge(a, 1.2, .55)
@art("fascia_bakery")
def _(a):
    a.rect(0, 0, 576, 96, ["#fdf4df", "#f3e2bf"]); s = 24
    for i in range(24): c = "#c9573a" if i % 2 == 0 else "#fff7e8"; a.rect(i * s, 72, s, 14, c); a.pie(i * s + s / 2, 85, s / 2, 0, 180, c, 9); a.arc(i * s + s / 2, 85, s / 2, 0, 180, .7, hx("#7a3a22", .5), 9)
    a.rect(0, 70.5, 576, 1.5, "#8f3d28"); ic_loaf(a, 56, 38, 27); ic_wheat(a, 100, 64, 50, "#c08a3a", .16); a.rr(128, 12, 76, 21, 10.5, "#8a4a24"); a.t(166, 22.6, "パン工房", 13.5, "B", "#fff3da")
    a.t(216, 38, "むぎのね", 50, "YY", "#7a401e", "lm", tr=.04, st=[(2.2, "#fffaf0")], sh=(1.5, 2, "#dcbf8c")); a.t(166, 50, "Boulangerie", 12.5, "M", "#a86b3c", sk=.2); ic_croissant(a, 466, 36, 27); ic_croissant(a, 528, 40, 20); edge(a, 1.03, .7)
@art("fascia_books")
def _(a):
    a.rect(0, 0, 576, 96, ["#26396a", "#1b294c"]); a.rect(0, 86, 576, 4, "#e9b43a"); a.rr(16, 11, 64, 64, 4, "#e9b43a"); ic_book(a, 48, 49, 23, "#fdf6e4", "#1f2f55"); ic_bird(a, 49, 24, 9, "#1f2f55")
    a.t(100, 44, "つぐみ書店", 48, "B", "#f7f3e8", "lm", tr=.14); a.rect(424, 18, 1, 50, "#8d9cc4"); a.t(438, 27, "古書・新刊・絵本", 15, "M", "#f7f3e8", "lm", w=120, fit=True); a.t(438, 47, "買取いたします", 13, "M", "#e9c46a", "lm", tr=.02); a.t(438, 64, "TSUGUMI BOOKS", 10, "M", "#9fb0da", "lm", tr=.06); edge(a, 1.3, .6)
@art("fascia_florist")
def _(a):
    a.rect(0, 0, 576, 96, ["#f3f7ea", "#dfecd8"]); g = seed("florist2")
    for sd in (0, 1):
        X = lambda u: u if sd == 0 else 576 - u
        for i in range(30): leaf(a, X(g.random() ** 1.2 * 128), g.uniform(2, 94), g.uniform(14, 26), g.uniform(0, TAU), ("#4f8f5a", "#6fae68", "#356f4c", "#9cc67a")[i % 4], hx("#e4f0d4", .5))
        for i in range(15):
            u = (i / 15) ** 1.1 * 112 + g.uniform(-5, 5); x = X(u); y = (i * 37 % 94) + g.uniform(-5, 5); r = g.uniform(10, 16) * (1 - u / 240); k = i % 4
            if k == 0: daisy(a, x, y, r, "#fffdf6", "#f0b428", 9, g.random())
            elif k == 1: [daisy(a, x, y, r * q, c, c, 6, q * 3, .42) for q, c in ((1, "#d94a6a"), (.74, "#e8718a"), (.48, "#f29fb0"), (.24, "#d94a6a"))]
            elif k == 2: daisy(a, x, y, r * .95, "#f4a32c", "#7a4a1c", 11, g.random(), .2)
            else: sakura(a, x, y, r, "#b79be0", "#6a4aa8", g.random())
    a.t(288, 40, "ハナウタ", 50, "CU", "#2a6a4a", tr=.12, st=[(3, "#f3f7ea")]); a.t(288, 77, "花とみどりのちいさなお店", 14.5, "CU", "#4a7a50", tr=.10, st=[(2, "#eaf2e2")]); edge(a, 1.02, .75)
@art("fascia_izakaya")
def _(a):
    wood(a, 0, 0, 576, 96, "#2e211c", 3, sd=8, k=.34); a.rect(0, 0, 576, 4, "#a8231c"); a.rect(0, 92, 576, 4, "#a8231c")
    for i, c in enumerate("大衆酒場"): x = 43 + i * 56; a.ell(x, 49.5, 26.5, 29, "#150c0a"); a.ell(x, 48, 25.5, 28, "#d8352a"); [a.arc(x, 48 + q, 25.3 * math.sqrt(1 - (q / 28) ** 2), 8, 172, .6, hx("#7c120f", .6), 2.5) for q in (-18, -9, 0, 9, 18)]; a.t(x, 48, c, 34, "B", "#fff3df", rough=.35, bold=.5)
    a.t(264, 49, "よいどき", 62, "CU", "#f6ead2", "lm", tr=-.09, w=204, bold=1.4, rough=.4, sk=.10); a.rr(482, 12, 80, 72, 4, "#f2b427"); a.rr(485, 15, 74, 66, 3, None, 1, "#2a1c16"); ic_beer(a, 507, 48, 22, "#e88f1c", "#fffaf0", "#2a1c16"); a.t(543, 48, "生ビール", 15, "YY", "#2a1c16", v=True, w=56); edge(a, 1.2, .6)
@art("fascia_tofu")
def _(a):
    a.rect(0, 0, 576, 96, ["#f7f4e9", "#eae5d3"]); seigaiha(a, 0, 76, 576, 20, 10, "#25457c", "#dfe6ea", 1.0); a.rect(0, 74.5, 576, 1.8, "#25457c"); a.t(32, 38, "手造り", 19, "B", "#25457c", v=True, w=58); a.rect(50, 10, 1, 56, "#25457c")
    a.t(66, 38.5, "白藤豆腐店", 56, "SB", "#1d3560", "lm", tr=.10, w=334, fit=True, rough=.15); a.t(424, 21, "国産大豆・天然にがり", 13.5, "M", "#3c5684", "lm", w=132, fit=True); a.t(424, 41, "厚あげ・がんも・おから", 12, "M", "#3c5684", "lm", w=132, fit=True); a.rect(424, 51, 100, .8, "#25457c"); a.t(424, 61, "創業大正十二年", 11, "M", "#1d3560", "lm", w=100, fit=True); seal(a, 544, 61, 19, "白藤"); wear(a, 5, .03); edge(a, 1.02, .75)
@art("fascia_barber")
def _(a):
    a.rect(0, 0, 576, 96, ["#f6f9fa", "#e2eaee"]); P = ["#c8262c", "#f5f7f8", "#1f4f9c", "#f5f7f8"]; diag(a, 0, 0, 84, 96, P, 15, .8); diag(a, 492, 0, 84, 96, P, 15, .8); a.rect(84, 0, 2.5, 96, "#1c2a44"); a.rect(489.5, 0, 2.5, 96, "#1c2a44")
    a.rr(102, 14, 62, 50, 6, "#c8262c"); a.t(133, 39, "理容", 25, "B", "#ffffff", w=50); a.t(325, 38, "サトヤマ", 52, "B", "#17315f", tr=.02, bold=.8, w=292, fit=True); a.rect(102, 71, 372, 1.2, "#c8262c"); a.t(288, 82, "CUT ・ SHAVE ・ SHAMPOO ・ HEAD SPA", 11.5, "M", "#3f567f", tr=.06, w=360, fit=True); edge(a, 1.02, .72)
@art("fascia_laundry")
def _(a):
    a.rect(0, 0, 576, 96, ["#4cbce8", "#1f8fcb"]); g = seed("bub3")
    for i in range(34): x, y, r = g.uniform(0, 576), g.uniform(0, 96), g.uniform(3, 13); a.ell(x, y, r, r, hx("#ffffff", .16)); a.ring(x, y, r, .8, hx("#ffffff", .55)); a.ell(x - r * .35, y - r * .38, r * .2, r * .16, hx("#ffffff", .9))
    a.poly(smooth([(0, 84), (72, 78), (144, 86), (216, 79), (288, 87), (360, 80), (432, 87), (504, 79), (576, 85)], 8, False) + [(576, 96), (0, 96)], "#f4fbff"); ic_washer(a, 50, 45, 31, "#fbfdff", "#1a5f9a", "#62c4ee")
    a.t(96, 29, "コインランドリー", 29, "YY", "#ffffff", "lm", w=244, fit=True, st=[(2.2, "#135a96")]); a.t(96, 61, "ふとんも まるごと洗えます", 15.5, "B", "#0f4474", "lm", w=244, fit=True); a.t(356, 43, "あわわ", 54, "YY", "#fff04e", "lm", st=[(2.4, "#135a96"), (1.8, "#ffffff")], w=130, fit=True)
    a.ell(530, 43, 34, 34, "#f25a3c"); a.ring(530, 43, 31.5, 1.2, "#ffffff"); a.t(530, 37, "24", 33, "B", "#ffffff", tr=-.03); a.t(530, 59, "時間営業", 11, "B", "#fff3c0"); lightbox(a)
@art("fascia_curry")
def _(a):
    a.rect(0, 0, 576, 96, ["#f7bd2e", "#e89e17"]); a.poly(smooth([(0, 0), (150, 0), (166, 24), (140, 50), (160, 74), (146, 96), (0, 96)], 10), "#7b2d14"); a.rect(0, 0, 60, 96, "#7b2d14")
    a.ell(74, 51, 50, 37, "#4d190a"); a.ell(74, 48, 50, 36, "#fbf4e4"); a.ell(74, 48, 43, 30, "#e4d6ba"); a.ell(74, 48, 41, 28, "#a8521a"); a.ell(92, 44, 16, 10, "#b9642a"); a.poly(smooth([(34, 46), (44, 26), (66, 20), (80, 30), (74, 46), (80, 60), (66, 72), (44, 68)], 8), "#fffdf5")
    for x, y in ((46, 40), (56, 30), (60, 48), (50, 56), (66, 62), (68, 36)): a.ell(x, y, 2.6, 1.3, "#e6dcc4")
    for x, y, c in ((90, 36, "#e8772a"), (101, 52, "#f0cf58"), (88, 62, "#e8772a"), (106, 41, "#7aa03c"), (95, 46, "#7aa03c")): a.rr(x - 4, y - 3, 8.5, 7, 2, mx(c, "#4d190a", .4)); a.rr(x - 4, y - 3.6, 8.5, 6, 2, c)
    a.t(178, 25, "スパイスカレー", 20, "YY", "#7b2d14", "lm", tr=.12); a.t(176, 62, "ココノツ", 50, "YY", "#4d190a", "lm", tr=.02, st=[(2, "#ffdf7a")])
    for x, y in ((408, 28), (430, 34)): a.poly(smooth([(x, y), (x + 8, y + 4), (x + 12, y + 22), (x + 2, y + 46), (x - 2, y + 24)], 8), "#c92a1c"); a.line([(x + 3, y + 1), (x + 5, y - 9)], 2.4, "#4f8a34"); a.line([(x + 4, y + 10), (x + 6, y + 20)], 1.4, "#f08a70")
    a.ell(508, 48, 42, 42, "#7b2d14"); a.ring(508, 48, 38.5, 1.2, "#f7bd2e"); a.t(508, 31, "九種の", 13.5, "B", "#f7d88a"); a.t(508, 51, "香辛料", 22, "B", "#fff2cc"); a.t(508, 70, "辛さ選べます", 9.5, "M", "#f7d88a"); edge(a, 1.06, .72)
@art("fascia_drug")
def _(a):
    a.rect(0, 0, 576, 96, "#fbfdfb"); a.rect(0, 0, 104, 96, ["#0fa060", "#0a8550"]); ic_cross(a, 52, 48, 27, "#ffffff"); a.rect(104, 72, 472, 24, ["#0fa060", "#0a8550"]); a.rect(104, 68.5, 472, 2, "#f08a1c")
    a.t(122, 37, "くすり", 47, "YY", "#e8541e", "lm", w=142, fit=True); a.t(282, 37, "桜丘薬局", 46, "B", "#0b6a42", "lm", tr=.04, w=210, fit=True)
    for i, c in enumerate(("#f07a98", "#56b878")): x = 530; y = 25 + i * 23; a.rr(x - 21, y - 8.5, 42, 17, 8.5, c); a.ell(x - 12.5, y, 6.8, 6.8, "#ffffff"); a.rect(x - 12.5, y - 6.8, 12, 13.6, "#ffffff")
    a.t(120, 83.6, "処方せん受付", 14.5, "B", "#ffffff", "lm"); a.t(340, 83.6, "漢方相談・介護用品・日用雑貨", 12.5, "M", "#e2f6ea", "mm"); a.t(560, 83.6, "お気軽にどうぞ", 12.5, "M", "#fff0a8", "rm"); lightbox(a)
@art("fascia_bento")
def _(a):
    a.rect(0, 0, 576, 96, ["#ee5a22", "#d63f17"]); ichimatsu(a, 0, 0, 72, 96, 4, "#fff4dc", "#2f7a46"); ichimatsu(a, 504, 0, 72, 96, 4, "#2f7a46", "#fff4dc"); a.rect(72, 0, 2.5, 96, "#fff4dc"); a.rect(501.5, 0, 2.5, 96, "#fff4dc")
    a.ell(118, 48, 34, 34, "#fff4dc"); ic_onigiri(a, 118, 48, 22, "#ffffff", "#23262c", "#d9c9a4"); a.t(166, 48, "お弁当", 56, "YY", "#ffffff", "lm", w=160, fit=True, st=[(2.6, "#7a1a08")], sh=(2, 2.4, "#7a1a08")); a.rr(344, 13, 146, 42, 6, "#ffd23a"); a.t(417, 34, "まんまる亭", 27, "YY", "#8a1f0a", w=132, fit=True); a.t(417, 72, "手づくり・あつあつ", 15, "B", "#fff0c8", w=142, fit=True); edge(a, 1.05, .7)
@art("fascia_cycle")
def _(a):
    a.rect(0, 0, 576, 96, ["#fbd428", "#efbc0c"]); a.poly([(0, 0), (150, 0), (122, 96), (0, 96)], "#1c1e26"); a.poly([(158, 0), (166, 0), (138, 96), (130, 96)], "#1c1e26"); ic_bike(a, 66, 48, 38, "#fbd428", 4.2)
    a.t(176, 23, "自転車のことなら", 15, "B", "#1c1e26", "lm", tr=.06); a.t(166, 59, "サイクルかざぐるま", 37, "B", "#1c1e26", "lm", w=290, fit=True, bold=.7, sk=.12); a.poly([(486, 0), (576, 0), (576, 96), (458, 96)], "#d8301e")
    for i, s in enumerate(("修　理", "販　売", "パンク")): a.t(528 - i * 4, 21 + i * 27, s, 19, "B", "#ffffff", w=60)
    edge(a, 1.05, .7)
@art("fascia_sweets")
def _(a):
    a.rect(0, 0, 576, 96, ["#64304f", "#49203b"]); a.mul(1 + (noise(96, 576, (3, 40), np.random.default_rng(6), 2) - .5) * .12); a.frame(6, 6, 564, 84, 1.4, "#d8b46a"); a.frame(9, 9, 558, 78, .6, "#d8b46a")
    for x, y, r, c in ((44, 50, 22, "#f3c3d0"), (84, 66, 12, "#e79ab2"), (88, 28, 9, "#f7dbe2")): sakura(a, x, y, r, c, "#a83a64", x * .1)
    a.t(130, 48, "御菓子司", 17, "M", "#e4c88c", v=True, tr=.04, w=68); a.t(288, 48, "春霞堂", 58, "SB", "#f8ecd6", tr=.30, rough=.12, sh=(1, 1.5, "#2a0f22")); a.t(438, 34, "桜もち・どら焼き", 14.5, "M", "#f1dcb4", "lm", w=112, fit=True); a.rect(438, 48, 112, .7, "#d8b46a"); a.t(438, 62, "季節の上生菓子", 14, "M", "#f1dcb4", "lm", w=112, fit=True); edge(a, 1.15, .6)
@art("fascia_record")
def _(a):
    a.rect(0, 0, 576, 96, "#191722")
    for i, c in enumerate(("#f2a51f", "#e8503a", "#d6327c", "#2fb8b4")): a.rect(0, 22 + i * 14, 576, 8.5, c)
    a.rect(150, 14, 322, 68, "#191722"); ic_vinyl(a, 78, 48, 43, "#e8503a", "#0e0d13"); a.t(316, 36, "ツキヨミ", 39, "YY", "#f7f0de", tr=.04, w=196, fit=True); a.t(311, 68, "RECORDS & CASSETTES", 14, "B", "#f2a51f", w=290, tr=.10)
    a.poly(smooth([(190, 18), (204, 27), (205, 42), (193, 55), (178, 57), (190, 46), (194, 32)], 8), "#f7d24a"); spark(a, 437, 27, 10, "#f7d24a"); spark(a, 450, 45, 6, "#f7d24a"); a.ell(526, 48, 36, 36, "#191722"); a.t(526, 37, "高価", 19, "B", "#f7f0de"); a.t(526, 59, "買取", 19, "B", "#2fd0ca"); edge(a, 1.4, .6)
@art("fascia_realty")
def _(a):
    a.rect(0, 0, 576, 96, "#fbfbfa"); a.rect(0, 66, 576, 30, ["#1660b8", "#0d4a98"]); a.rect(0, 63, 576, 3, "#e03a2a"); ic_house(a, 50, 33, 25, "#e03a2a", "#fbfbfa"); a.t(88, 33, "桜丘不動産", 47, "B", "#0d4a98", "lm", tr=.05, w=274, fit=True, bold=.4)
    a.rr(380, 11, 182, 44, 4, "#ffe14a"); a.t(471, 23, "お部屋さがし", 16.5, "B", "#c8261a", tr=.06); a.t(471, 43, "ご相談ください", 13, "M", "#1c2a44", tr=.06); a.t(24, 80.5, "賃貸・売買・管理", 17, "B", "#ffffff", "lm", tr=.04); a.t(552, 80.5, "TEL 03-0000-0417", 17, "B", "#ffe14a", "rm", tr=.02); lightbox(a)
def _konbini(a, w, big):
    a.rect(0, 0, w, 96, ["#2b48c4", "#1c32a0"]); a.rect(0, 0, w, 3, "#f3c8d4"); a.rect(0, 5, w, 1.6, "#f7f4f2"); a.rect(0, 78, w, 18, ["#ffcc30", "#eaa914"]); a.rect(0, 75, w, 3, "#f7f4f2"); a.rect(0, 72, w, 1.6, "#f3c8d4"); CL = ("#f7c6d4", "#fbf3f1") * 2
    if big:
        for i, c in enumerate(CL): y = 16 + i * 13; k = i * 10; a.poly([(0, y), (176 - k, y), (170 - k, y + 7.5), (0, y + 7.5)], c); a.poly([(w - 210 + 30 - k, y), (w, y), (w, y + 7.5), (w - 216 + 30 - k, y + 7.5)], c)
    X = w / 2 - 258 if big else 40; R = 27; a.ell(X, 39, R, R, "#fbf8f2"); a.ell(X, 39, R - 2.5, R - 2.5, "#ee7a1c")
    for j in range(3): a.curve([(X - 16 + q * 8, 30 + j * 9 + (2.4 if q % 2 else -2.4)) for q in range(5)], 3.4, "#fbf8f2")
    x0 = X + 40; a.t(x0, 39.5, "ミナモマート", 50, "YY", "#fdfcf8", "lm", w=(462 if big else w - x0 - 16), fit=True, st=[(1.2, "#1c32a0"), (2.6, "#f0801e")])
    if big: a.t(230, 87, "おにぎり・お弁当・淹れたてコーヒー", 10.5, "B", "#1c32a0"); a.t(w - 230, 87, "24時間 年中無休", 10.5, "B", "#1c32a0", tr=.08)
    else: a.t(w / 2, 87, "24時間 年中無休", 10.5, "B", "#1c32a0", tr=.2)
art("fascia_konbini")(lambda a: _konbini(a, 960, True)); art("fascia_konbini_side")(lambda a: _konbini(a, 384, False))


# ================================================================ 竖招牌 104×416
def ic_tooth(a, x, y, r, c, ln=None):
    P = [(-.62, -.72), (-.2, -.78), (0, -.62), (.2, -.78), (.62, -.72), (.78, -.25), (.6, .25), (.46, .9), (.2, .84), (.12, .3), (-.12, .3), (-.2, .84), (-.46, .9), (-.6, .25), (-.78, -.25)]
    if ln: a.poly(smooth([(x + u * r * 1.14, y + v * r * 1.12) for u, v in P], 8), ln)
    a.poly(smooth([(x + u * r, y + v * r) for u, v in P], 8), c)
def ic_mic(a, x, y, r, c, hd, ang=-35):
    t = math.radians(ang); f = lambda u, v: (x + r * (u * math.cos(t) - v * math.sin(t)), y + r * (u * math.sin(t) + v * math.cos(t)))
    a.poly([f(-.26, -.2), f(.26, -.2), f(.14, 1.1), f(-.14, 1.1)], c); q = f(0, -.5); a.ell(q[0], q[1], r * .44, r * .44, hd); a.line([f(-.4, -.42), f(.4, -.42)], r * .1, c)
    for u in (-.2, 0, .2): a.line([f(u, -.86 + abs(u) * .4), f(u, -.5)], r * .035, mx(hd, "#000000", .35))
@art("vert_ramen")
def _(a):
    a.rect(0, 0, 104, 416, ["#d8291f", "#b5191a"]); a.rect(0, 0, 104, 78, "#ffcb2e"); a.ell(52, 41, 31, 31, "#c2211d"); ic_bowl(a, 50, 46, 18)
    a.t(52, 222, "ラーメン", 76, "YY", "#ffffff", v=True, w=272, fit=True, st=[(2.5, "#5d0a0c"), (1.8, "#ffcb2e")]); a.rect(0, 372, 104, 44, "#1d1514"); a.rect(0, 370, 104, 2.5, "#ffcb2e"); a.t(52, 386, "坂ノ上軒", 17, "B", "#ffe9b0", w=84, fit=True); a.t(52, 404, "深夜二時まで", 11, "B", "#ffcb2e", w=84, fit=True); lightbox(a, "#b9bcc4", 2.6)
@art("vert_cafe")
def _(a):
    a.rect(0, 0, 104, 416, "#3d261a"); a.rr(8, 8, 88, 400, 44, "#f5e8cd"); a.rr(11.5, 11.5, 81, 393, 40, None, 1.2, "#a9744a"); ic_cup(a, 50, 70, 25, "#5b3420", "#f5e8cd", "#f5e8cd"); a.line([(30, 108), (74, 108)], 1, "#a9744a", False)
    a.t(52, 180, "珈琲", 58, "B", "#4a2a18", v=True, tr=.04, rd=1.2); a.ell(52, 254, 2.4, 2.4, "#c4692e"); a.t(52, 310, "こもれび坂", 19, "CU", "#8a5230", v=True, tr=.04); a.t(52, 381, "2F", 17, "B", "#c4692e"); edge(a, 1.3, .6)
@art("vert_barber")
def _(a):
    a.rect(0, 0, 104, 416, ["#f8fafb", "#e6ecef"]); diag(a, 8, 44, 30, 330, ["#c8262c", "#f7f8f8", "#1f4f9c", "#f7f8f8"], 13, .75)
    k = np.ones((416, 104), np.float32); u = np.linspace(-1, 1, 30); k[44:374, 8:38] = 1.08 - .42 * np.abs(u) ** 2.2; a.mul(k)
    for y in (30, 374): a.rr(4, y, 38, 14, 5, ["#e4e8ec", "#8d96a4"]); a.rect(4, y + 10, 38, 1, "#5f6878")
    a.rr(7, 19, 32, 12, 6, ["#f2f4f6", "#a3abb7"]); a.rr(7, 387, 32, 12, 6, ["#b9c0ca", "#7d8695"]); a.t(72, 84, "理容", 44, "B", "#c8262c", v=True, tr=.02); a.rect(50, 138, 44, 1.6, "#17315f"); a.t(72, 246, "サトヤマ", 46, "B", "#17315f", v=True, tr=.02, w=190, fit=True)
    a.rr(50, 354, 44, 44, 5, "#17315f"); a.t(72, 367, "調髪", 14, "B", "#ffffff"); a.t(72, 385, "顔そり", 12, "M", "#cfdcf4"); lightbox(a, "#c2c7cf", 2.6)
@art("vert_izakaya")
def _(a):
    wood(a, 0, 0, 104, 416, "#2a1f1c", 3, True, .3, 4); a.frame(4, 4, 96, 408, 2, "#8f2019"); a.ell(52, 53, 33, 33, "#c9281f"); a.t(52, 53, "酒", 44, "SB", "#fff3df"); a.t(52, 190, "居酒屋", 66, "SB", "#f8eedb", v=True, w=196, fit=True, rough=.15, sh=(1.5, 2, "#0e0908"))
    a.poly(smooth([(26, 308), (52, 303), (78, 308), (86, 345), (78, 384), (52, 389), (26, 384), (18, 345)], 8), "#d6342a"); a.rect(34, 299, 36, 7, "#15100f"); a.rect(34, 386, 36, 7, "#15100f")
    for y in range(312, 384, 9): q = 33 * math.sqrt(max(0, 1 - ((y - 345) / 62) ** 2)); a.arc(52, y, q, 6, 174, .8, hx("#7a1511", .65), 3)
    a.t(52, 345, "よいどき", 17.5, "CU", "#fff3df", v=True, tr=-.02, bold=.4); edge(a, 1.3, .6)
@art("vert_clinic")
def _(a):
    a.rect(0, 0, 104, 416, ["#fdfefe", "#eef6f6"]); a.poly(smooth([(0, 0), (104, 0), (104, 92), (70, 104), (36, 94), (0, 106)], 8), "#2fb3ac"); ic_tooth(a, 52, 49, 30, "#ffffff"); a.arc(52, 42, 13, 30, 150, 2.4, "#2fb3ac"); a.ell(44, 36, 2.2, 2.8, "#2fb3ac"); a.ell(60, 36, 2.2, 2.8, "#2fb3ac")
    a.t(52, 216, "さくら歯科", 42, "B", "#12807a", v=True, w=206, fit=True, rd=.9); a.rect(0, 330, 104, 86, "#12807a"); a.t(52, 345, "予約優先", 14, "B", "#d8f4ef", tr=.04); a.t(36, 378, "3F", 34, "B", "#ffffff"); arrow(a, 78, 394, 32, 7, 19, 13, -math.pi / 2, "#ffd84a"); lightbox(a)
    for x, y, r in ((14, 120, 6), (92, 128, 5), (12, 314, 5), (90, 312, 7)): sakura(a, x, y, r, "#f4a8c0", "#d8557f", x)
@art("vert_juku")
def _(a):
    a.rect(0, 0, 104, 416, "#ffd21f"); a.rect(0, 0, 104, 300, ["#1c56b4", "#123f8c"]); a.poly([(0, 300), (104, 284), (104, 304), (0, 320)], "#ffd21f"); a.t(52, 34, "めざせ合格", 15, "B", "#ffd21f", w=84, fit=True); a.rect(10, 48, 84, 1.4, "#ffd21f"); a.t(52, 172, "坂道学習塾", 46, "B", "#ffffff", v=True, w=224, fit=True, bold=.6)
    for i, (c, k) in enumerate((("小", "#e8452c"), ("中", "#1c56b4"), ("高", "#1a8a4c"))): x = 20 + i * 32; a.ell(x, 342, 14.5, 14.5, k); a.t(x, 342, c, 18, "B", "#ffffff")
    a.t(52, 371, "無料体験 受付中", 12, "B", "#14306a", w=88, fit=True); a.rr(8, 382, 88, 24, 4, "#14306a"); a.t(52, 394, "駅から3分", 14, "B", "#ffd21f", w=74, fit=True); lightbox(a)
@art("vert_karaoke")
def _(a):
    a.rect(0, 0, 104, 416, ["#5a1fa0", "#b0208c", "#f04a6a"]); rays(a, 52, 400, 460, 26, hx("#ffffff", .07)); g = seed("kara")
    for i in range(26): spark(a, g.uniform(4, 100), g.uniform(4, 410), g.uniform(1.5, 5), hx("#fff4b0", .8))
    ic_mic(a, 52, 44, 26, "#ffe14a", "#ffffff")
    for i, c in enumerate("カラオケ"): y = 112 + i * 66; o = A(62, 62, ("#ffe14a", "#43e0e8", "#ff7ab8", "#9df05a")[i]); o.rect(2, 2, 58, 58, "#2a0f52"); o.rect(4, 4, 54, 54, ("#ffe14a", "#43e0e8", "#ff7ab8", "#9df05a")[i]); o.t(31, 31, c, 47, "YY", "#2a0f52"); a.put(o, 52, y, 1, (5, -4, 6, -5)[i])
    a.rect(0, 356, 104, 60, "#2a0f52"); a.t(52, 372, "うたごえ広場", 14, "B", "#ffffff", w=88, fit=True); a.t(52, 396, "30分 120円", 18, "B", "#ffe14a", w=88, fit=True); lightbox(a, "#8a7ab0", 2.6)
@art("vert_hotel")
def _(a):
    a.rect(0, 0, 104, 416, ["#1a2650", "#0f1836"]); a.rr(6, 6, 92, 404, 4, None, 1, "#d7b469"); a.ell(52, 50, 25, 25, "#d7b469"); a.ell(61, 44, 21, 21, "#192450"); star(a, 66, 46, 6, "#f3e2b0"); a.t(52, 92, "HOTEL", 14, "M", "#d7b469", tr=.2, w=70)
    a.t(52, 222, "ホテル坂の上", 37, "M", "#f8f0dc", v=True, tr=.03, w=226, fit=True); a.rect(24, 348, 56, .8, "#d7b469"); a.rr(22, 358, 60, 24, 3, "#0a3a2a"); a.rr(22, 358, 60, 24, 3, None, 1, "#4fe0a0"); a.t(52, 370, "空室", 15, "B", "#6ff0b4", tr=.2); a.t(52, 395, "FRONT 5F", 10, "M", "#d7b469", tr=.04); edge(a, 1.4, .6)

# ================================================================ 暖帘 304×152：竹竿 + 布袢 + 四片布，缝口露暗，竖褶、下沿起伏
def cloth(a, n, seam="#160f12", amp=.2, sd=0, top=13, pole="#c9a05a"):
    w, h = a.w, a.h; X = np.linspace(0, w, w * 2); g = np.random.default_rng(sd); p = w / n; k = np.ones((h * 2, w * 2), np.float32); Y = np.linspace(0, 1, h * 2)[:, None]
    for i in range(n):
        s = (X >= i * p) & (X < (i + 1) * p); u = (X[s] - i * p) / p; ph = g.uniform(0, TAU); f = g.uniform(1.6, 2.3)
        q = np.sin(u * TAU * f + ph + Y * g.uniform(-.7, .7)) * .65 + np.sin(u * TAU * (f * 2.1) + ph * 2) * .35; q = np.sign(q) * np.abs(q) ** .8; e = np.minimum(u, 1 - u); k[:, s] = 1 + amp * q * (.35 + .65 * Y) - .20 * np.exp(-e / .03) * (Y > .3)
    k *= 1.05 - .16 * np.clip(1 - (Y * h - top) / 14, 0, 1); a.mul(k)
    for i in range(1, n):      # 开缝：上面缝死，往下慢慢张开
        x = i * p; b = g.uniform(1.6, 3.4); y0 = h * .34; a.poly([(x - .3, y0), (x + .3, y0), (x + b, h), (x - b, h)], seam); a.line([(x, top + 3), (x, y0)], .7, hx("#000000", .35), False); a.line([(x - 3, y0), (x + 3, y0)], 1.3, "#f0e6d0", False); a.line([(x + b + .5, h), (x + .8, y0 + 4)], .8, hx("#ffffff", .25), False)
    a.rect(0, 0, w, top, seam); a.rect(0, 3, w, 6.5, [mx(pole, "#ffffff", .35), pole, mx(pole, "#3a2010", .55)])
    for x in range(19, w, 53): a.rect(x, 3, 1.4, 6.5, mx(pole, "#3a2010", .6))
    return p
def loops(a, n, col, top=13):
    p = a.w / n
    for i in range(n):
        for u in (.12, .5, .88): x = (i + u) * p; a.rect(x - 5, 1, 10, top, [mx(col, "#ffffff", .18), col, mx(col, "#000000", .3)]); a.rect(x - 5, top - .6, 10, .9, hx("#000000", .35))
def hem(a, col, y=5): a.rect(0, a.h - y, a.w, .7, hx("#000000", .3)); [a.rect(x, a.h - y + 1.2, 2.4, .7, col) for x in range(1, a.w, 5)]
@art("noren_ramen")
def _(a):
    a.rect(0, 0, 304, 152, "#c9261e"); a.rect(0, 124, 304, 3, "#f5e6c8"); raimon(a, 2, 130, 300, 12, "#f5e6c8", 1.6); a.ell(38, 72, 26, 26, "#f5e6c8"); ic_bowl(a, 37, 76, 14, "#c9261e", "#f5e6c8", "#c9261e")
    a.t(184, 72, "らーめん", 58, "YY", "#fbf3df", w=216, fit=True, rough=.12); hem(a, "#8c1512"); cloth(a, 4, sd=3); loops(a, 4, "#c9261e")
@art("noren_izakaya")
def _(a):
    a.rect(0, 0, 304, 152, "#1f2c52"); a.ell(152, 78, 47, 47, "#f1ead8"); a.ell(152, 78, 42, 42, "#1f2c52"); a.t(152, 78, "酒", 64, "SB", "#f1ead8", rough=.12); a.t(40, 78, "よい", 32, "CU", "#f1ead8", v=True, bold=1, rough=.2); a.t(264, 78, "どき", 32, "CU", "#f1ead8", v=True, bold=1, rough=.2)
    for i, y in enumerate((136, 140)): a.rect(0, y, 304, 1.6, "#f1ead8")
    cloth(a, 4, sd=7, amp=.26); loops(a, 4, "#1f2c52")
@art("noren_sweets")
def _(a):
    a.rect(0, 0, 304, 152, ["#f3ecd9", "#f3ecd9", "#f2dcd8", "#eda9b8"]); g = seed("ns")
    for x, y, r, c in ((34, 128, 20, "#e2849c"), (72, 142, 13, "#f6dfe2"), (8, 104, 11, "#f0b4c2"), (268, 130, 22, "#f6dfe2"), (236, 146, 12, "#e2849c"), (296, 102, 12, "#e2849c"), (110, 146, 9, "#e2849c"), (200, 140, 8, "#f6dfe2")): sakura(a, x, y, r, c, "#b84a6c", x * .3)
    for i in range(12): x, y = g.uniform(0, 304), g.uniform(26, 110); a.poly(petal(x, y, g.uniform(5, 8), g.uniform(0, TAU), 1), "#f0b4c2")
    a.t(114, 70, "甘", 62, "SB", "#7a2c48"); a.t(190, 70, "味", 62, "SB", "#7a2c48"); a.t(38, 62, "お茶と", 15, "CU", "#9a4a64", v=True); a.t(266, 62, "おやつ", 15, "CU", "#9a4a64", v=True); cloth(a, 4, sd=12, amp=.15, pole="#8a5a34"); loops(a, 4, "#ece2cb")
@art("noren_soba")
def _(a):
    a.rect(0, 0, 304, 152, "#efe7d3"); a.rect(0, 100, 304, 52, "#2d4a6e"); seigaiha(a, 0, 104, 304, 48, 13, "#2d4a6e", "#c9d3dc", .9); a.rect(0, 100, 304, 2.4, "#1c2c44"); a.t(114, 58, "生", 66, "SB", "#1c2c44", rough=.3); a.t(206, 58, "そば", 54, "CU", "#1c2c44", bold=1.2, rough=.3, w=92); seal(a, 278, 76, 20, "手打"); a.t(38, 58, "二八", 23, "SB", "#7a5a3a", v=True)
    cloth(a, 4, sd=21, amp=.17); loops(a, 4, "#e4dac2")


# ================================================================ 海报 180×240
def paper(a, k=.03, sd=1): a.mul(1 + (noise(120, 90, 5, np.random.default_rng(sd), 3) - .5) * 2 * k)
def cloud(a, x, y, r, col, flat=True):
    for u, v, q in ((-1.1, 0, .45), (-.5, -.28, .62), (.2, -.42, .72), (.85, -.1, .52), (1.3, .06, .34)): a.ell(x + u * r, y + v * r, q * r, q * r, col)
    if flat: a.rr(x - 1.5 * r, y - .02 * r, 3.1 * r, .46 * r, .22 * r, col)
@art("poster_0")
def _(a):      # 音乐节：条纹夕阳 + 均衡器 + 樱花
    a.rect(0, 0, 180, 240, ["#2a1a5e", "#7a2a86", "#f0607a", "#ffb35a"]); a.ell(90, 132, 66, 66, ["#fff0a0", "#ff9a4a", "#f2406e"])
    g = [(0, 14, 1.5), (0, 26, 2.6), (0, 38, 4), (0, 50, 5.6)]
    for _, dy, t in g: a.rect(20, 132 + dy - 6, 140, t, "#e8607c")
    H = [10, 18, 30, 22, 40, 58, 34, 46, 70, 52, 80, 60, 44, 66, 38, 50, 28, 36, 20, 26, 12]; n = len(H)
    for i, h in enumerate(H): x = 8 + i * (164 / n); w = 164 / n - 2; a.rr(x, 204 - h, w, h + 10, w / 2, ["#ffffff", "#ffd0dc"]); a.rr(x, 204 - h, w, 5, w / 2, "#ffe25a")
    a.rect(0, 200, 180, 40, "#24144e")
    for i, h in enumerate(H): x = 8 + i * (164 / n); w = 164 / n - 2; a.rect(x, 201, w, h * .16, hx("#f0607a", .5))
    for x, y, r, t in ((18, 92, 13, .2), (162, 84, 16, .6), (150, 112, 8, .1), (30, 116, 7, .4), (12, 60, 7, 0), (170, 56, 6, .3)): sakura(a, x, y, r, "#ffd3e2", "#e0447a", t)
    a.t(90, 26, "桜丘音楽祭", 33, "B", "#ffffff", w=158, fit=True, bold=.5); a.t(90, 53, "SAKURA SOUND FES", 14, "B", "#ffe25a", w=112, fit=True); a.t(12, 216, "4.12", 23, "B", "#ffe25a", "lm"); a.t(62, 211, "SAT", 9, "B", "#ffffff", "lm"); a.t(62, 222, "12:00–20:00", 8, "M", "#ffffff", "lm"); a.t(168, 211, "坂の上公園", 10.5, "B", "#ffffff", "rm"); a.t(168, 224, "野外ステージ", 8, "M", "#ffd0dc", "rm")
@art("poster_1")
def _(a):      # 拉面：俯视大碗
    a.rect(0, 0, 180, 240, "#f6b81c"); rays(a, 90, 142, 220, 22, "#f9cb48"); cx, cy = 90, 148; a.ell(cx + 2, cy + 5, 74, 74, "#b06a0e"); a.ell(cx, cy, 74, 74, "#1d1a1c"); a.ell(cx, cy, 70, 70, "#c4231f"); a.ring(cx, cy, 70, 3, "#f5e6c8")
    for i in range(26): t = i * TAU / 26; a.ell(cx + 64 * math.cos(t), cy + 64 * math.sin(t), 1.7, 1.7, "#f5e6c8")
    a.ell(cx, cy, 59, 59, "#7a3410"); a.ell(cx, cy, 57, 57, "#d98a2a"); g = seed("ramen9")
    for i in range(15): x, y, r = g.uniform(-44, 44), g.uniform(-44, 44), g.uniform(2, 6); a.ell(cx + x, cy + y, r, r, hx("#f4c464", .55))
    for i in range(17):
        o = (i - 8) * 3.5; P = [(cx - 38 + u * 19, cy + 18 + o * .75 + 5 * math.sin(u * 1.5 + i * .16)) for u in range(5)]; a.curve(P, 3.3, "#a8661c"); a.curve(P, 2.5, "#f9dd8c")
    a.poly([(cx + 8, cy - 62), (cx + 48, cy - 48), (cx + 34, cy - 8), (cx - 4, cy - 20)], "#1f3326"); a.line([(cx + 11, cy - 58), (cx - 1, cy - 22)], 1, "#4a6a50")
    for x, y, r in ((-26, -22, 21), (-6, -38, 19)):
        a.ell(cx + x + 1, cy + y + 2, r, r, "#8a4a18"); a.ell(cx + x, cy + y, r, r, "#8a4224"); a.ell(cx + x, cy + y, r * .88, r * .88, "#e6a184"); a.curve([(cx + x + r * q * math.cos(q * 9), cy + y + r * q * math.sin(q * 9)) for q in np.linspace(.12, .76, 9)], 2, "#f8dccb")
    a.ell(cx + 28, cy + 8, 16, 19, "#8a4a18"); a.ell(cx + 27, cy + 6, 16, 19, "#fffaf0"); a.ell(cx + 27, cy + 7, 9.5, 10.5, "#f08a1c"); a.ell(cx + 25, cy + 4, 4, 4, "#fcc24a")
    star(a, cx - 34, cy + 20, 14, "#d8c9b0", 12, .82); star(a, cx - 35, cy + 18, 14, "#fffdf6", 12, .82); a.curve([(cx - 35 + 8 * q * math.cos(q * 8), cy + 18 + 8 * q * math.sin(q * 8)) for q in np.linspace(.1, 1, 8)], 1.9, "#ee6a94")
    for i in range(24): x, y = g.normal(6, 9), g.normal(27, 6); a.ring(cx + x, cy + y, 2.3, 1.1, ("#4f9a3c", "#8cc45a")[i % 2])
    a.line([(176, 92), (104, 206)], 3.4, "#7a1f14"); a.line([(180, 104), (114, 208)], 3.4, "#7a1f14")
    a.t(12, 33, "濃厚", 42, "B", "#c4231f", "lm", st=[(1.6, "#fffaf0")], bold=.8); a.t(104, 22, "味噌", 21, "B", "#2a1410", "lm"); a.t(104, 46, "らーめん", 16, "YY", "#2a1410", "lm", w=68, fit=True); star(a, 148, 214, 25, "#c4231f", 14, .84); a.t(148, 207, "冬限定", 8, "B", "#ffe9a0"); a.t(148, 219, "890円", 13, "B", "#ffffff", w=39); a.t(10, 229, "麺処 坂ノ上軒", 12, "B", "#2a1410", "lm")
@art("poster_2")
def _(a):      # 猫咖
    a.rect(0, 0, 180, 240, "#f3a66a"); a.ell(90, 136, 72, 72, "#fbe2b8"); g = seed("neko")
    for i in range(9): x, y = [(16, 78), (30, 60), (160, 74), (148, 56), (14, 150), (168, 160), (22, 190), (160, 196), (90, 56)][i]; a.ell(x, y + 2, 4, 3.4, "#e0854a"); [a.ell(x + u, y - v, 1.6, 2, "#e0854a") for u, v in ((-4, 1.5), (-1.5, 4), (1.8, 4), (4.2, 1.5))]
    a.rect(0, 190, 180, 50, "#7a4630"); a.rect(0, 190, 180, 2.5, "#9a6044"); ic_cat(a, 82, 136, 58, "#2a2430", "#ffd24a")
    for q in (-1, 1): a.poly([(82 + q * 23, 112), (82 + q * 22, 89), (82 + q * 8, 98)], "#c87a86"); [a.line([(82 + q * 13, 121 + j * 3), (82 + q * 40, 117 + j * 6)], .7, "#e8dccb") for j in range(3)]; a.ell(82 + q * 10.4, 111.6, 1.7, 4.6, "#1a1418")
    ic_cup(a, 22, 182, 12, "#fffaf0", "#f3a66a", "#e0603a"); a.line([(60, 138), (104, 138)], 4.5, "#d8352a", False); a.ell(82, 143, 5, 5, "#f5c53a"); a.line([(82, 143), (82, 147)], .9, "#7a4a14")
    a.t(90, 27, "猫喫茶 ひるね", 29, "B", "#5a2c1c", w=154, fit=True, rd=.8); a.t(90, 49, "ただいま、にゃんこ十二匹。", 10, "M", "#7a4630", w=140, fit=True); a.t(90, 207, "30分 600円　ドリンク付き", 11, "B", "#fff2d8", w=154, fit=True); a.t(90, 225, "桜丘町一丁目 坂の途中 2F", 9, "M", "#f5c9a0", w=130, fit=True)
@art("poster_3")
def _(a):      # 几何构成展
    a.rect(0, 0, 180, 240, "#efe9dc"); s = 36; X0, Y0 = 18, 18; C4 = ("#d9382a", "#1f4ea0", "#f0b41c", "#1e1e24"); L = [(0, 0, 0), (1, 1, 1), (2, 2, 2), (3, 0, 3), (4, 3, 1), (1, 2, 0), (0, 1, 2), (5, 0, 0), (2, 3, 3), (3, 1, 1), (4, 0, 2), (0, 3, 3), (5, 2, 2), (1, 0, 0), (2, 1, 2), (3, 3, 0)]
    for i, (k, c, r) in enumerate(L):
        o = A(s, s, "#efe9dc" if i % 3 else "#e2d9c4"); c = C4[c]
        if k == 0: o.pie(0, 0, s, 0, 90, c)
        elif k == 1: o.ell(s / 2, s / 2, s / 2 - 1, s / 2 - 1, c); o.ell(s / 2, s / 2, s / 4, s / 4, C4[(r + 2) % 4])
        elif k == 2: o.poly([(0, 0), (s, 0), (0, s)], c)
        elif k == 3: [o.rect(0, j * s / 4, s, s / 8, c) for j in range(4)]
        elif k == 4: o.pie(0, s / 2, s / 2, -90, 90, c); o.pie(s / 2, s / 2, s / 2, -90, 90, C4[(r + 1) % 4])
        else: o.rect(0, 0, s, s, c); o.pie(0, 0, s * .99, 0, 90, "#efe9dc"); o.pie(0, 0, s * .5, 0, 90, C4[(r + 1) % 4])
        a.put(o, X0 + s / 2 + i % 4 * s, Y0 + s / 2 + i // 4 * s, 1, r * 90)
    a.t(18, 186, "かたちと色", 27, "B", "#1e1e24", "lm", w=100, fit=True); a.t(126, 186, "展", 27, "B", "#d9382a", "lm"); a.rect(18, 202, 144, 1.2, "#1e1e24"); a.t(18, 212, "4.4 SAT — 6.28 SUN", 11, "B", "#1e1e24", "lm"); a.t(18, 226, "桜丘町立美術館", 10, "M", "#1e1e24", "lm"); a.t(162, 226, "月曜休館", 8, "M", "#1f4ea0", "rm"); paper(a, .025)
@art("poster_4")
def _(a):      # 奶油苏打
    a.rect(0, 0, 180, 240, ["#bff0e0", "#5cd0b4"]); halftone(a, 0, 120, 180, 240, 7, 0, 3.2, "#48bfa4"); a.poly([(0, 190), (180, 160), (180, 240), (0, 240)], "#f25a7c"); cx = 112
    G = [(cx - 36, 92), (cx + 36, 92), (cx + 27, 206), (cx - 27, 206)]; a.poly([(cx - 40, 88), (cx + 40, 88), (cx + 30, 211), (cx - 30, 211)], "#f4fffb"); a.poly(G, ["#b8f27a", "#4fc84a", "#1f9a4e"]); a.rr(cx - 34, 208, 68, 7, 3, "#f4fffb")
    for x, y, r in ((-18, 124, 12), (8, 116, -18), (14, 142, 24), (-10, 152, 6)): o = A(19, 17, "#a8ec86"); o.rect(1.6, 1.6, 15.8, 13.8, "#d4fab4"); o.poly([(3, 3), (9, 3), (3, 9)], "#f6fff0"); a.put(o, cx + x, y, 1, r)
    g = seed("soda")
    for i in range(34): y = g.uniform(112, 202); w = 34 - (y - 92) * .08; x = cx + g.uniform(-w + 4, w - 4); r = g.uniform(.9, 2.6); a.ring(x, y, r, .7, "#eaffd8")
    for x, y, r in ((-16, 86, 18), (14, 84, 20), (0, 70, 21)): a.ell(cx + x, y, r, r, "#e0cf9c")
    for x, y, r in ((-16, 84, 17), (14, 82, 19), (0, 68, 20)): a.ell(cx + x, y, r, r, "#fffaea")
    a.ell(cx - 7, 60, 8, 4, "#ffffff"); a.ell(cx + 4, 45, 9, 9, "#a8142a"); a.ell(cx + 3, 44, 8.4, 8.4, "#e8283e"); a.ell(cx, 41, 2.6, 2, "#ffb0b8"); a.curve([(cx + 4, 37), (cx + 10, 24), (cx + 20, 18)], 1.6, "#4a7a2a")
    a.line([(cx + 25, 92), (cx + 46, 20)], 5, "#f4fffb"); [a.line([(cx + 27 + i * 3.6, 86 - i * 12.5), (cx + 28.6 + i * 3.6, 80 - i * 12.5)], 5, "#f25a7c", False) for i in range(5)]; a.poly([(cx - 33, 100), (cx - 28, 100), (cx - 22, 196), (cx - 25, 196)], hx("#ffffff", .55))
    a.t(33, 78, "しゅわっ", 34, "YY", "#f25a7c", v=True, st=[(2.2, "#ffffff")], rot=0, w=132, fit=True); a.t(12, 206, "クリームソーダ", 15, "B", "#ffffff", "lm", w=64, fit=True); a.t(12, 224, "新発売 480円", 11, "B", "#fff0a0", "lm", w=64, fit=True); a.t(168, 229, "喫茶 こもれび坂", 9, "B", "#ffffff", "rm")
@art("poster_5")
def _(a):      # 夏祭：花火
    a.rect(0, 0, 180, 240, ["#0f1440", "#22246a", "#5a3a86"]); g = seed("hanabi2")
    for i in range(50): a.ell(g.uniform(0, 180), g.uniform(0, 150), .6, .6, "#c8d0ff")
    for x, y, r, C2 in ((58, 78, 56, ("#ffe27a", "#ff8a4a")), (142, 46, 34, ("#a0f0ff", "#4aa0ff")), (146, 124, 28, ("#ffb0d8", "#f0508c"))):
        for n, q, c in ((24, 1, C2[1]), (18, .72, C2[0]), (10, .42, "#ffffff")):
            for i in range(n):
                t = (i + q * 3) * TAU / n; a.line([(x + r * q * .55 * math.cos(t), y + r * q * .55 * math.sin(t)), (x + r * q * math.cos(t), y + r * q * math.sin(t) + r * .03)], r * .028, c); a.ell(x + r * q * 1.03 * math.cos(t), y + r * q * 1.03 * math.sin(t) + r * .03, r * .045, r * .045, "#fff6d8")
    a.curve([(0, 150), (60, 164), (120, 162), (180, 146)], .9, "#e8d0a0")
    for i, (x, y) in enumerate(((14, 158), (44, 165), (74, 169), (104, 169), (134, 164), (164, 156))): a.ell(x, y + 6, 9.5, 10.5, "#f2412e" if i % 2 == 0 else "#fff2d8"); a.rect(x - 5, y - 6, 10, 2.6, "#1a1420"); a.rect(x - 5, y + 15.4, 10, 2.6, "#1a1420"); a.t(x, y + 6, "祭", 10, "SB", "#fff2d8" if i % 2 == 0 else "#d8301e")
    a.poly([(0, 204), (20, 200), (20, 194), (34, 194), (34, 202), (60, 198), (64, 190), (72, 198), (98, 202), (98, 192), (116, 192), (116, 200), (140, 196), (152, 204), (180, 198), (180, 240), (0, 240)], "#0b0c24")
    a.t(58, 78, "夏", 62, "SB", "#ffffff", st=[(2.4, "#e0301e")]); a.t(123, 88, "まつり", 34, "CU", "#ffffff", st=[(2.2, "#e0301e")], v=True, w=100, bold=.8); a.t(12, 215, "八月八日・九日", 15, "B", "#ffe27a", "lm"); a.t(12, 230, "桜丘神社 境内　盆踊り 18時より", 8.5, "M", "#e8e4f4", "lm"); a.t(170, 215, "雨天順延", 9, "M", "#ffb0d8", "rm")
@art("poster_6")
def _(a):      # 车站广告：一节电车和花田
    a.rect(0, 0, 180, 240, ["#3fa0e0", "#8fd0f0", "#d8f0f4"]); cloud(a, 48, 92, 20, "#ffffff"); cloud(a, 146, 72, 15, "#ffffff"); a.poly(smooth([(0, 132), (34, 106), (62, 118), (98, 92), (136, 116), (180, 100)], 8, False) + [(180, 180), (0, 180)], "#6fa8c8"); a.poly(smooth([(0, 144), (40, 128), (90, 140), (140, 126), (180, 138)], 8, False) + [(180, 190), (0, 190)], "#4f9a5c")
    a.rect(0, 152, 180, 26, "#3f8050"); a.rect(0, 171, 180, 7, "#8a7a6a"); a.rect(0, 170, 180, 1.6, "#d8d0c4"); x0 = 24
    for k in range(2):
        x = x0 + k * 72; a.rr(x, 138, 70, 31, 4, "#f4ead4"); a.rect(x, 156, 70, 9, "#d8402e"); a.rect(x + 2, 136.5, 66, 2.6, "#8a8f98"); [a.rr(x + 5 + i * 16, 143, 12, 9.5, 1.4, "#33506e") for i in range(4)]; [a.poly([(x + 6 + i * 16, 151), (x + 11 + i * 16, 144), (x + 14 + i * 16, 144), (x + 9 + i * 16, 151)], "#7fb0d0") for i in range(4)]; [a.ell(x + q, 170, 3.6, 3.6, "#2a2c34") for q in (12, 22, 48, 58)]
    g = seed("nano")
    a.rect(0, 178, 180, 62, "#e8c21c")
    for i in range(520): y = 177 + 63 * g.random() ** .8; r = .8 + (y - 176) * .045; a.ell(g.uniform(0, 180), y, r, r * .8, ("#f9dc3c", "#fff07a", "#b8b024", "#7aa02c", "#f4cc24")[g.integers(5)])
    for sx in (0, 1):
        for i in range(34): u = g.random() ** 1.4 * 66; x = u if sx == 0 else 180 - u * .8; y = g.uniform(0, 50) * (1 - u / 90); sakura(a, x, y, g.uniform(4, 7.5), ("#fbd0de", "#f7b4ca", "#fde6ee")[i % 3], "#d8557f", g.random())
    a.t(90, 64, "春、もう一駅。", 27, "B", "#ffffff", w=146, fit=True, st=[(1.1, "#2f7ab8")], sh=(.8, 1.2, "#2f7ab8")); a.rr(10, 214, 160, 18, 3, "#fffdf4"); a.t(16, 223, "各駅停車で、花を見に。", 9.5, "B", "#2a5a3a", "lm", w=88, fit=True); a.t(164, 223, "桜丘観光協会", 8, "M", "#6a5a1a", "rm", w=48, fit=True)
@art("poster_7")
def _(a):      # 电影节
    a.rect(0, 0, 180, 240, "#16161c"); a.poly([(22, 208), (180, 58), (180, 168)], "#f4c83a"); a.poly([(22, 208), (180, 88), (180, 138)], "#fbe28a"); a.ell(150, 112, 34, 34, "#fff8e0")
    for x, y, r in ((140, 102, 5), (158, 122, 7), (146, 126, 3), (162, 100, 3.5)): a.ell(x, y, r, r, "#f0e2b0")
    a.rr(8, 196, 40, 26, 4, "#d8382a"); a.poly([(46, 202), (56, 197), (56, 221), (46, 216)], "#a8241a"); a.ell(16, 186, 12, 12, "#d8382a"); a.ell(39, 184, 14, 14, "#d8382a"); [a.ell(c[0] + 6.4 * math.cos(t) * c[2], c[1] + 6.4 * math.sin(t) * c[2], 2.5 * c[2], 2.5 * c[2], "#16161c") for c in ((16, 186, 1), (39, 184, 1.15)) for t in np.arange(5) * TAU / 5]; a.poly([(22, 222), (34, 222), (42, 240), (14, 240)], "#8a1c14")
    for x in (0, 168): a.rect(x, 0, 12, 240, "#2a2a34"); [a.rr(x + 3, 4 + i * 12, 6, 7, 1.4, "#f0ead8") for i in range(20) if not (x == 0 and 14 <= i)]
    a.t(90, 30, "坂の上映画祭", 29, "B", "#fbf6e6", w=142, fit=True, bold=.4); a.t(90, 54, "月夜の屋外上映会", 13, "M", "#f4c83a", w=142, fit=True); a.t(160, 186, "5.16 → 5.24", 15, "B", "#fbf6e6", "rm", st=[(2.5, "#16161c")]); a.t(160, 203, "毎晩 19:00 開映", 9.5, "M", "#e8e2d0", "rm"); a.t(160, 218, "全八本・前売 1200円", 9, "M", "#f4c83a", "rm"); a.t(160, 231, "坂の上公園 芝生広場", 8, "M", "#b8b4a8", "rm")
@art("poster_8")
def _(a):      # 古着市
    a.rect(0, 0, 180, 240, "#f29ab0")
    for i in range(7): a.t(90, 16 + i * 36, "VINTAGE", 44, "B", "#f5abbe" if i % 2 else "#ee8aa4", w=196, fit=True)
    f = lambda P: smooth([(90 + x, 122 + y) for x, y in P], 5); T = [(-22, -54), (-30, -50), (-62, -28), (-48, -2), (-34, -10), (-33, 52), (0, 55), (33, 52), (34, -10), (48, -2), (62, -28), (30, -50), (22, -54), (12, -46), (0, -44), (-12, -46)]; P = [(90 + x * 1.06 + 4, 126 + y * 1.06) for x, y in T]; a.poly(P, "#b84a68"); a.poly([(90 + x, 122 + y) for x, y in T], "#fdf6e6"); a.poly([(90 + x, 122 + y) for x, y in ((-22, -54), (-12, -46), (0, -44), (12, -46), (22, -54), (15, -42), (0, -37), (-15, -42))], "#2a5aa8")
    a.line([(-48 + 90, 120), (-62 + 91, 95)], 2.4, "#2a5aa8", False); a.line([(48 + 90, 120), (62 + 89, 95)], 2.4, "#2a5aa8", False); a.ell(90, 118, 22, 22, "#f4b22a"); a.rect(64, 121, 52, 2, "#fdf6e6"); a.rect(64, 126, 52, 2.6, "#fdf6e6"); a.rect(64, 131.5, 52, 3.4, "#fdf6e6"); a.t(90, 152, "SAKAMICHI '79", 8.5, "B", "#d8402e", w=52, fit=True); a.poly([(144, 150), (170, 156), (164, 182), (138, 176)], "#f4d23a"); a.ell(146, 156, 2, 2, "#f29ab0"); a.t(154, 167, "500円", 11, "B", "#2a2430", rot=-13, w=24); a.line([(146, 156), (128, 140)], .8, "#2a2430")
    a.rect(0, 190, 180, 50, "#2a2430"); a.t(12, 207, "古着市", 27, "B", "#f4d23a", "lm"); a.t(104, 202, "毎月第二日曜", 10.5, "B", "#ffffff", "lm", w=66, fit=True); a.t(104, 216, "10時〜16時", 9.5, "M", "#f29ab0", "lm", w=66, fit=True); a.t(12, 229, "坂の上商店街 広場", 8.5, "M", "#ffffff", "lm")
@art("poster_9")
def _(a):      # 天象馆
    a.rect(0, 0, 180, 240, ["#141034", "#2a1c5c", "#4a3a8c"]); g = seed("pl")
    for i in range(110): r = g.choice([.4, .6, .9, 1.3], p=[.5, .3, .15, .05]); a.ell(g.uniform(0, 180), g.uniform(0, 190), r, r, ("#ffffff", "#c8d4ff", "#ffe8b8")[i % 3])
    for k in range(5): a.arc(90, 232, 72 + k * 20, 180, 360, .5, hx("#8a90e0", .6))
    S = [(26, 74), (46, 60), (66, 70), (60, 92), (38, 98), (84, 56), (104, 64)]; a.line(S[:5] + [S[0]], .7, "#a8b4f4", False); a.line([S[2], S[5], S[6]], .7, "#a8b4f4", False); [spark(a, x, y, 4.2, "#ffffff") for x, y in S]
    X, Y = 118, 124
    def ringp(t0, t1):
        for r0, b, c in ((52, 3, "#f8e4bc"), (46, 5, "#d8b48a"), (40, 1.6, "#f8e4bc")): a.line([(X + r0 * .95 * math.cos(t) + r0 * .09 * math.sin(t), Y + r0 * .26 * math.sin(t) - r0 * .31 * math.cos(t)) for t in np.linspace(t0, t1, 40)], b, c if t0 == 0 else mx(c, "#2a1c5c", .35), False)
    ringp(math.pi - .03, TAU + .03); a.ell(X, Y, 29, 29, "#f0a24a"); m = a.mask(lambda d: d.ellipse([(X - 29) * SS, (Y - 29) * SS, (X + 29) * SS, (Y + 29) * SS], fill=255)); a.clip = m
    for dy, h, c in ((-20, 6, "#f6c27a"), (-9, 5, "#d87a3a"), (0, 8, "#f8d29a"), (12, 5, "#d87a3a"), (20, 10, "#c0602e")): a.rect(X - 30, Y + dy, 60, h, c)
    a.ell(X + 14, Y + 6, 30, 34, hx("#2a1c5c", .28)); a.clip = None
    ringp(0, math.pi)
    a.pie(90, 240, 62, 180, 360, "#e8e4f4", 40); a.pie(90, 240, 62, 180, 250, "#c4bee0", 40); a.rect(28, 232, 124, 8, "#c4bee0"); a.poly([(82, 200), (98, 200), (94, 218), (86, 218)], "#4a3a8c")
    a.t(90, 26, "星をみる夜", 31, "CU", "#ffffff", w=150, fit=True, bold=.4); a.t(90, 46, "プラネタリウム 春の特別投影", 9, "M", "#ffe8b8", w=150, fit=True); a.t(90, 180, "毎週金・土　20時", 12, "B", "#ffe27a", st=[(1.5, "#2a1c5c")])
@art("poster_10")
def _(a):      # 水母
    a.rect(0, 0, 180, 240, ["#0c2a5c", "#0f5a8c", "#1a9ab0"]); g = seed("kur")
    for i in range(6): x = 20 + i * 30; a.poly([(x, 0), (x + 12, 0), (x - 30, 240), (x - 66, 240)], hx("#8ae8f0", .07))
    def jelly(x, y, r, c, c2):
        for i in range(7): u = (i - 3) / 3; a.curve([(x + u * r * .75, y), (x + u * r * .8 + 4 * math.sin(i * 2), y + r * .8), (x + u * r * .55 - 5 * math.sin(i * 2 + 1), y + r * 1.6), (x + u * r * .7 + 4 * math.sin(i), y + r * (2.2 + .3 * (i % 3)))], max(.8, r * .035), hx(c, .8))
        for i in (-1, 0, 1): a.curve([(x + i * r * .25, y), (x + i * r * .35 + 5, y + r * .5), (x + i * r * .22 - 5, y + r * .95), (x + i * r * .3, y + r * 1.5)], r * .15, hx(c2, .75))
        a.pie(x, y, r, 180, 360, hx(c2, .95), r * .88); a.pie(x, y, r * .86, 180, 360, hx(c, .7), r * .74); [a.pie(x + (i - 2.5) * r * .333, y, r * .168, 0, 180, hx(c2, .95), r * .14) for i in range(6)]
        for i in range(4): a.ell(x + (i - 1.5) * r * .34, y - r * .34 - (.10 * r if i in (1, 2) else 0), r * .12, r * .14, hx("#ffffff", .75))
        a.arc(x, y, r * .8, 205, 245, r * .06, hx("#ffffff", .9), r * .7)
    jelly(112, 104, 45, "#ffc0e0", "#f07ab8"); jelly(40, 146, 23, "#d0f4ff", "#7ad0f0"); jelly(150, 190, 13, "#fff0c0", "#f4c06a")
    for i in range(36): r = g.uniform(.6, 2.6); a.ring(g.uniform(0, 180), g.uniform(40, 230), r, .5, hx("#d8ffff", .8))
    a.t(30, 66, "くらげ", 34, "CU", "#ffffff", v=True, w=102, fit=True, bold=.5); a.t(90, 218, "ゆらゆら展", 17, "B", "#ffffff", "mm", tr=.08); a.t(90, 232, "坂下水族館　6.1 – 9.30", 9, "M", "#c8f4f4")
@art("poster_11")
def _(a):      # 钱汤
    a.rect(0, 0, 180, 240, "#f4ecd8"); a.rr(10, 44, 160, 140, 3, "#2a5a8c"); m = a.mask(lambda d: d.rectangle([13 * SS, 47 * SS, 167 * SS, 181 * SS], fill=255)); a.clip = m
    a.rect(13, 47, 154, 92, ["#5ab0e0", "#c8ecf4"]); a.ell(138, 72, 13, 13, "#f0503a"); cloud(a, 38, 82, 12, "#ffffff"); cloud(a, 146, 98, 9, "#ffffff"); a.poly(smooth([(4, 142), (48, 108), (76, 72), (84, 70), (92, 71), (100, 70), (122, 106), (176, 142)], 8, False), "#2f6cae"); a.poly([(64, 89), (76, 72), (84, 70), (92, 71), (100, 70), (113, 91), (105, 88), (101, 97), (94, 88), (87, 100), (81, 89), (74, 97), (71, 88)], "#ffffff")
    for x, y, r in ((20, 138, 12), (34, 141, 9), (160, 137, 13), (146, 141, 9)): a.ell(x, y, r, r * .8, "#2f7a4a")
    a.rect(13, 139, 154, 42, "#3fa8c8")
    for j in range(5):
        P = [(x, 146 + j * 8 + 1.6 * math.sin(x * .22 + j * 1.7)) for x in range(10, 172, 4)]; a.line(P, 1.3, "#bfeaf0" if j % 2 else "#e8fbfb", False)
    a.clip = None; a.rr(12, 158, 46, 24, 4, "#f2c81e"); a.ell(35, 158, 23, 5.5, "#c89a10"); a.ell(35, 158, 20, 4, "#fff0a0"); a.t(35, 172, "ゆ", 14, "YY", "#d8301e")
    for i in range(3): a.curve([(24 + i * 11 + u, 154 - v) for u, v in ((0, 0), (3, 5), (-3, 11), (1, 17))], 2.2, "#ffffff")
    a.t(90, 24, "銭湯へ行こう", 29, "B", "#c8281f", w=156, fit=True, bold=.5); a.t(90, 200, "毎月二十六日は風呂の日", 12.5, "B", "#1f4470", w=156, fit=True); a.t(90, 219, "桜湯　15時〜23時　木曜定休", 10, "M", "#1f4470", w=156, fit=True); a.frame(4, 4, 172, 232, 1.2, "#c8281f"); paper(a, .03)

# ================================================================ 吊旗 92×276、黑板菜单 156×208
@art("flag_sale")
def _(a):
    a.rect(0, 0, 92, 276, ["#e8301e", "#c81c16"]); a.rect(0, 0, 92, 34, "#ffd62a"); a.poly([(0, 34)] + [(x, 34 + (7 if i % 2 else 0)) for i, x in enumerate(np.linspace(0, 92, 13))] + [(92, 34)], "#ffd62a"); a.t(46, 18, "坂の上商店街", 13, "B", "#c81c16", w=80, fit=True)
    a.t(46, 140, "大売出し", 62, "B", "#ffffff", v=True, w=180, fit=True, bold=1, st=[(2, "#7a0c0c")], sh=(1.5, 2, "#7a0c0c")); a.rect(0, 242, 92, 34, "#ffd62a"); a.poly([(0, 242)] + [(x, 242 - (7 if i % 2 else 0)) for i, x in enumerate(np.linspace(0, 92, 13))] + [(92, 242)], "#ffd62a"); a.t(46, 260, "全店 二割引", 14, "B", "#c81c16", w=80, fit=True)
    x = np.linspace(0, 1, 184)[None]; a.mul(1 + .07 * np.sin(x * 9 + 1) - .10 * np.exp(-x / .05))
@art("flag_new")
def _(a):
    a.rect(0, 0, 92, 276, ["#1f8fd8", "#1560b0"]); rays(a, 46, 60, 320, 20, "#2a9ce4"); star(a, 46, 48, 42, "#ffffff", 16, .82); star(a, 46, 48, 38, "#ff5a36", 16, .82); a.t(46, 48, "NEW", 25, "B", "#ffffff", w=52, fit=True, rot=8)
    a.t(46, 164, "新発売", 60, "B", "#fff04a", v=True, w=150, fit=True, bold=1, st=[(2, "#0c3468")], sh=(1.5, 2, "#0c3468")); a.rect(0, 250, 92, 26, "#ffffff"); a.t(46, 263, "ひんやり始めました", 10, "B", "#1560b0", w=82, fit=True)
    x = np.linspace(0, 1, 184)[None]; a.mul(1 + .07 * np.sin(x * 8 + 3) - .10 * np.exp(-x / .05))
CK = "#f2efe6"; CY = "#f6d66a"; CP = "#f5a6b4"; CB = "#9ed4ec"; CG = "#a8dca0"
def board(a, col, fr, sd):
    """黑板：木框 + 没擦干净的粉笔灰"""
    wood(a, 0, 0, a.w, a.h, fr, 1, sd=sd, k=.18, gap=False); a.rect(7, 7, a.w - 14, a.h - 14, "#14161a"); a.rect(8.4, 8.6, a.w - 16, a.h - 16.4, col); g = np.random.default_rng(sd); n = noise(a.h, a.w, (26, 60), g, 3); m = np.zeros((a.h, a.w), np.uint8); m[9:-8, 9:-8] = np.clip((n[9:-8, 9:-8] - .40) * 70, 0, 20); a.comp(cv2.resize(m, a.im.size), "#e8ece8")
    a.line([(7, 7), (0, 0)], .7, "#2a1a10"); a.line([(a.w - 7, 7), (a.w, 0)], .7, "#2a1a10"); a.line([(7, a.h - 7), (0, a.h)], .7, "#2a1a10"); a.line([(a.w - 7, a.h - 7), (a.w, a.h)], .7, "#2a1a10"); a.mul(1 + 0 * n)
def chalk(a, sd=3):
    """粉笔颗粒：亮的地方掉一点"""
    q = np.asarray(a.im, np.float32); h, w = q.shape[:2]; g = np.random.default_rng(sd); n = cv2.resize(g.random((int(h / 2.4), int(w / 2.4))).astype(np.float32), (w, h), interpolation=cv2.INTER_LINEAR); lum = q.mean(2); b = 8.4 * SS; m = (lum > 110); m[:int(b)] = m[-int(b):] = False; m[:, :int(b)] = m[:, -int(b):] = False; k = np.where(m, .80 + .24 * n, 1)[..., None]; a.im = Image.fromarray(np.clip(q * k, 0, 255).astype(np.uint8)); a.dr = ImageDraw.Draw(a.im)
def row(a, y, l, r, c=CK, s=12.5, x0=18, x1=138, dots=True):
    w = a.t(x0, y, l, s, "M", c, "lm", rough=.25)[0]; w2 = a.t(x1, y, r, s, "M", CY, "rm", rough=.25)[0]
    if dots: [a.ell(x, y + s * .28, .6, .6, "#b8b8b0") for x in np.arange(x0 + w + 5, x1 - w2 - 4, 4)]
@art("menu_0")
def _(a):
    board(a, "#22382f", "#a8713e", 2); a.t(78, 29, "本日のランチ", 20, "CU", CY, w=116, fit=True, rough=.2, bold=.4); a.curve([(22, 43), (50, 45), (78, 42), (106, 45), (134, 43)], 1.4, CK)
    for i, (l, r) in enumerate((("日替わり定食", "850"), ("焼き魚定食", "920"), ("しょうが焼き", "880"), ("オムライス", "780"))): row(a, 59 + i * 18, l, r)
    a.ell(46, 160, 25, 12, CK); a.ell(46, 160, 23, 10.4, "#22382f"); a.blob([(28, 160), (34, 148), (48, 144), (62, 150), (65, 160), (46, 165)], CY, 6); a.curve([(36, 153), (44, 157), (52, 152), (58, 156)], 2.4, "#e8604a"); a.line([(80, 148), (80, 172)], 1.5, CK); a.arc(80, 148, 3.4, 0, 360, 1.3, CK, 5); a.t(112, 152, "味噌汁", 12, "M", CP, rough=.2); a.t(112, 168, "ご飯大盛無料", 9.5, "M", CK, w=48, rough=.2); a.t(78, 189, "11:00 〜 14:30", 12, "M", CB, rough=.2); chalk(a)
@art("menu_1")
def _(a):
    board(a, "#26262a", "#6a4630", 5); ic_cup(a, 78, 42, 19, CK, "#26262a", "#26262a"); a.t(78, 72, "COFFEE TIME", 16, "M", CK, w=112, fit=True, rough=.2)
    for i, (l, r) in enumerate((("ブレンド", "450"), ("深煎り", "480"), ("カフェオレ", "520"), ("ウインナー", "560"))): row(a, 93 + i * 17, l, r, s=12)
    a.rr(16, 158, 124, 34, 5, None, 1.3, CP); a.t(78, 168, "ケーキセット", 12.5, "M", CP, rough=.2); a.t(78, 183, "＋300円", 13, "B", CY, rough=.2); chalk(a, 7)
@art("menu_2")
def _(a):
    board(a, "#1f3a30", "#c08a50", 8); a.t(78, 30, "おすすめ", 25, "CU", CP, rough=.2, bold=.5, w=106, fit=True); star(a, 20, 22, 5, CY); star(a, 137, 35, 5, CY)
    for i, (l, r) in enumerate((("かつおのたたき", "780"), ("若竹煮", "520"), ("そら豆焼き", "430"), ("桜えびかき揚げ", "680"), ("だし巻き玉子", "480"))): row(a, 56 + i * 17, l, r, s=11.5)
    a.poly(smooth([(22, 162), (40, 147), (70, 146), (94, 158), (108, 148), (110, 176), (94, 166), (68, 178), (38, 176)], 8), CB); a.poly(smooth([(26, 162), (41, 150), (69, 149), (92, 160), (68, 175), (39, 173)], 8), "#1f3a30"); a.ell(36, 160, 2, 2, CB); [a.curve([(52 + i * 11, 153), (56 + i * 11, 162), (52 + i * 11, 171)], 1.3, CB) for i in range(3)]; a.t(127, 163, "産直", 12, "B", CY, v=True, rough=.2); a.t(78, 190, "冷酒 きりっと 一合から", 10.5, "M", CK, w=118, fit=True, rough=.2); chalk(a, 9)
@art("menu_3")
def _(a):
    board(a, "#2c2a38", "#e6dcc8", 11); a.t(78, 27, "SWEETS", 22, "B", CP, tr=.08, rough=.2); a.t(78, 45, "季節のおやつ", 11.5, "M", CK, tr=.1, rough=.2)
    a.poly([(30, 98), (100, 78), (126, 92), (56, 114)], "#f8e8c8"); a.poly([(30, 98), (56, 114), (56, 136), (30, 120)], "#e8c890"); a.poly([(56, 114), (126, 92), (126, 114), (56, 136)], "#fbf3df"); a.line([(56, 125), (126, 103)], 3.4, "#e8607c", False); a.poly([(30, 98), (100, 78), (126, 92), (56, 114), (56, 118), (30, 102)], "#fffdf6")
    for x, y in ((50, 98), (74, 92), (98, 85)): a.blob([(x - 6, y - 7), (x + 6, y - 7), (x + 5, y), (x, y + 6), (x - 5, y)], "#e8384a", 5); leaf(a, x, y - 7, 6, -2.4, CG); leaf(a, x, y - 7, 6, -.7, CG)
    for i, (l, r) in enumerate((("いちごショート", "540"), ("プリン", "420"), ("抹茶パフェ", "780"))): row(a, 153 + i * 17, l, r, s=12)
    chalk(a, 13)


# ================================================================ 道路标志 120×120：外圈留白灰，牌面按日本样式（蓝 / 红 / 黄标准色）
SBLUE, SRED, SYEL, SGRN, SGREY = "#1450a4", "#d0202c", "#f7c016", "#0c6e4a", "#b9bcc4"
def rim(a): a.rect(0, 0, a.w, a.h, SGREY)
def limit(a, s):
    rim(a); a.ell(60, 60, 58, 58, "#f6f7f8"); a.ell(60, 60, 56.5, 56.5, SRED); a.ell(60, 60, 44.5, 44.5, "#f8f9fa"); a.t(60, 60, s, 60, "B", SBLUE, w=68, fit=True, bold=.8)
art("rs_50")(lambda a: limit(a, "50")); art("rs_30")(lambda a: limit(a, "30"))
def person(a, x, y, h, c, d=1, k=0, skirt=False):
    """走路的人形：头顶在 y，高 h，d = 朝向"""
    u = h / 100; f = lambda P: [(x + d * p * u, y + q * u) for p, q in P]; a.ell(x + d * 2 * u, y + 10 * u, 9.5 * u, 9.5 * u, c); a.line(f([(0, 26), (-2, 54)]), 17 * u, c)
    if skirt: a.poly(f([(-8, 40), (8, 40), (17, 68), (-18, 68)]), c)
    a.line(f([(0, 56), (14, 76), (20, 98)]), 10 * u, c); a.line(f([(-3, 56), (-8, 78), (-24, 95)]), 10 * u, c); a.line(f([(1, 27), (17, 42), (29, 48)]), 7 * u, c); a.line(f([(-1, 27), (-17, 40), (-21, 54)]), 7 * u, c)
@art("rs_nobike")
def _(a): rim(a); a.ell(60, 60, 58, 58, "#f6f7f8"); a.ell(60, 60, 56.5, 56.5, SRED); a.ell(60, 60, 46, 46, "#f8f9fa"); ic_bike(a, 60, 60, 35, SBLUE, 4.4); a.line([(27, 27), (93, 93)], 8.5, SRED, False)
@art("rs_noentry")
def _(a): rim(a); a.ell(60, 60, 58, 58, "#f6f7f8"); a.ell(60, 60, 56.5, 56.5, SRED); a.rect(18, 49.5, 84, 21, "#f8f9fa")
@art("rs_stop")
def _(a):
    rim(a); T = lambda k: [(60 + 60 * k * u, 46 + 60 * k * v) for u, v in ((-.93, -.66), (-.88, -.74), (.88, -.74), (.93, -.66), (.07, 1.05), (-.07, 1.05))]; a.poly(T(1.02), "#f6f7f8"); a.poly(T(.985), SRED); a.poly(T(.90), "#f8f9fa"); a.poly(T(.84), SRED); a.t(60, 33, "止まれ", 25, "B", "#ffffff", w=64, fit=True, bold=.4); a.t(60, 59, "STOP", 12.5, "B", "#ffffff", w=32, fit=True)
def diamond(a): rim(a); D = lambda r: [(60, 60 - r), (60 + r, 60), (60, 60 + r), (60 - r, 60)]; a.poly(D(60), "#1a1a1e"); a.poly(D(58.6), SYEL); a.poly(D(54.5), "#1a1a1e"); a.poly(D(51.5), SYEL)
@art("rs_curve")
def _(a): diamond(a); a.line([(50, 88), (50, 66)], 11, "#1a1a1e", False); a.curve([(50, 67), (50, 54), (56, 46), (68, 43)], 11, "#1a1a1e"); a.poly([(64, 28), (90, 43), (64, 58)], "#1a1a1e")
@art("rs_school")
def _(a): diamond(a); person(a, 45, 34, 50, "#1a1a1e", 1, skirt=True); person(a, 73, 43, 42, "#1a1a1e", 1); a.rr(60, 56, 6, 12, 2.4, "#1a1a1e")
@art("rs_cross")
def _(a):
    a.rect(0, 0, 120, 120, SBLUE); a.rr(3, 3, 114, 114, 8, None, 2, "#f8f9fa"); a.poly([(60, 13), (109, 103), (11, 103)], "#f8f9fa"); person(a, 60, 37, 55, SBLUE)
    for i in range(6): x = 19 + i * 14.6; a.poly([(x + 3.5, 94), (x + 10.5, 94), (x + 10.4, 100), (x + .6, 100)], SBLUE)
@art("rs_oneway")
def _(a): a.rect(0, 0, 240, 120, SBLUE); a.rr(3.5, 3.5, 233, 113, 8, None, 2.4, "#f8f9fa"); arrow(a, 22, 60, 196, 34, 82, 66, 0, "#f8f9fa"); a.t(92, 60.5, "一方通行", 18, "B", SBLUE, w=112, fit=True)
@art("rs_parking")
def _(a): a.rect(0, 0, 120, 120, SBLUE); a.rr(3.5, 3.5, 113, 113, 8, None, 2.2, "#f8f9fa"); a.t(60, 60, "P", 98, "B", "#f8f9fa", bold=1)

# ================================================================ 大路牌
def uparrow(a, x, y0, y1, w, col): a.rect(x - w / 2, y0 + w * 1.4, w, y1 - y0 - w * 1.4, col); a.poly([(x, y0), (x + w * 1.75, y0 + w * 2.0), (x + w * 1.75, y0 + w * 3.3), (x, y0 + w * 1.5), (x - w * 1.75, y0 + w * 3.3), (x - w * 1.75, y0 + w * 2.0)], col)
@art("big_slow")
def _(a):
    a.rect(0, 0, 240, 180, ["#1c5cb8", "#134896"]); a.rr(4.5, 4.5, 231, 171, 9, None, 2.4, "#f8f9fa"); a.line([(46, 22), (78, 77), (14, 77), (46, 22)], 5, SYEL); a.poly([(46, 22), (78, 77), (14, 77)], "#1a1a1e"); a.poly([(46, 30), (71, 73.5), (21, 73.5)], SYEL)
    a.rr(33, 58, 26, 9, 2, "#1a1a1e"); a.poly([(37, 58), (40, 51), (52, 51), (55, 58)], "#1a1a1e"); a.ell(38.5, 68, 3, 3, "#1a1a1e"); a.ell(53.5, 68, 3, 3, "#1a1a1e"); a.poly([(41, 57), (42, 53), (50, 53), (51.5, 57)], SYEL)
    a.ell(46, 127, 33, 33, "#f8f9fa"); a.ell(46, 127, 31.5, 31.5, SRED); a.ell(46, 127, 24, 24, "#f8f9fa"); a.t(46, 127, "15", 32, "B", SBLUE, bold=.4); a.t(92, 53, "事故多発", 36, "B", "#f8f9fa", "lm", w=130, fit=True); a.t(92, 127, "減速走行", 36, "B", "#f8f9fa", "lm", w=130, fit=True); a.rect(16, 89.4, 208, 1.2, hx("#f8f9fa", .55)); wear(a, 9, .025)
def gantry(a, c): a.rect(0, 0, 304, 152, [mx(c, "#ffffff", .08), c]); a.rr(4, 4, 296, 144, 9, None, 2.4, "#f8f9fa"); [a.rect(x, 5.5, .5, 141, hx("#000000", .16)) for x in (101, 202)]; wear(a, 4, .025)
@art("gantry_0")
def _(a): gantry(a, SGRN); uparrow(a, 45, 22, 130, 13, "#f8f9fa"); a.t(92, 39, "桜　丘", 34, "B", "#f8f9fa", "lm", w=128, fit=True); a.t(92, 66, "Sakuragaoka", 13, "M", "#f8f9fa", "lm", w=100, fit=True); a.t(92, 100, "代官山", 32, "B", "#f8f9fa", "lm", w=128, fit=True); a.t(92, 128, "Daikanyama", 13, "M", "#f8f9fa", "lm", w=100, fit=True); a.t(288, 40, "0.4km", 22, "B", "#f8f9fa", "rm", w=56, fit=True); a.t(288, 101, "1.2km", 22, "B", "#f8f9fa", "rm", w=56, fit=True)
@art("gantry_1")
def _(a):
    gantry(a, SBLUE); a.rect(150.8, 16, 1.8, 120, "#f8f9fa")
    a.line([(44, 128), (44, 110)], 11, "#f8f9fa", False); a.curve([(44, 111), (43, 100), (36, 92), (28, 88)], 11, "#f8f9fa"); a.poly([(14, 80), (38, 76), (28, 100)], "#f8f9fa"); a.t(76, 32, "渋谷駅", 30, "B", "#f8f9fa", w=112, fit=True); a.t(76, 60, "Shibuya Sta.", 12.5, "M", "#f8f9fa", w=80, fit=True); a.rr(80, 84, 54, 34, 4, "#f8f9fa"); a.t(107, 101, "246", 25, "B", SBLUE, w=42)
    uparrow(a, 190, 78, 132, 10, "#f8f9fa"); a.t(228, 32, "恵比寿", 30, "B", "#f8f9fa", w=112, fit=True); a.t(228, 60, "Ebisu", 12.5, "M", "#f8f9fa", tr=.04); a.t(252, 104, "直進", 24, "B", "#f8f9fa", w=52, fit=True)
@art("gantry_2")
def _(a):
    gantry(a, SGRN); a.rr(18, 18, 178, 54, 5, "#f8f9fa"); a.t(107, 45, "首都高速", 40, "B", SGRN, w=160, fit=True); a.t(18, 101, "入口", 44, "B", "#f8f9fa", "lm", w=88, fit=True); a.t(18, 133, "Expressway Entrance", 12, "M", "#f8f9fa", "lm", w=134, fit=True); a.t(118, 102, "渋谷線", 24, "B", "#f8f9fa", "lm", w=76, fit=True)
    a.line([(232, 132), (232, 96)], 14, "#f8f9fa", False); a.curve([(232, 98), (233, 76), (246, 60), (260, 50)], 14, "#f8f9fa"); a.poly([(248, 32), (284, 34), (270, 66)], "#f8f9fa")
@art("busstop")
def _(a):
    a.rect(0, 0, 120, 180, "#f4f5f4"); a.rect(0, 0, 120, 62, ["#f08a28", "#e06a14"]); a.rr(10, 9, 24, 26, 4, "#ffffff"); a.rect(13, 13, 18, 9.5, "#e06a14"); a.ell(15.5, 29, 2.2, 2.2, "#e06a14"); a.ell(28.5, 29, 2.2, 2.2, "#e06a14"); a.rect(13, 35, 4, 3, "#ffffff"); a.rect(27, 35, 4, 3, "#ffffff"); a.t(40, 16, "バスのりば", 13, "B", "#ffffff", "lm", w=70, fit=True); a.t(40, 31, "BUS STOP", 9, "M", "#ffffff", "lm"); a.t(60, 50, "桜丘一丁目", 18, "B", "#ffffff", w=104, fit=True)
    a.t(8, 72, "坂の上循環　渋谷駅ゆき", 8.5, "B", "#2a3040", "lm", w=104, fit=True)
    for i, c in enumerate(("平日", "土曜", "休日")): a.rect(26 + i * 29, 79, 28, 9, ("#2f7ac8", "#3a9a5c", "#d8483a")[i]); a.t(40 + i * 29, 83.5, c, 7, "B", "#ffffff")
    g = seed("bus")
    for j in range(7):
        y = 89 + j * 8.4; a.rect(8, y, 105, 7.6, "#e6e9ec" if j % 2 else "#fbfbfa"); a.rect(8, y, 17, 7.6, "#49546a"); a.t(16.5, y + 3.8, str(6 + j * 2), 6.5, "B", "#ffffff")
        for i in range(3):
            for q in range(3): a.t(32 + i * 29 + q * 8, y + 3.8, "%02d" % ((g.integers(0, 6) * 3 + q * 19) % 60), 5.6, "M", "#2a3040")
    a.line([(14, 160), (106, 160)], 2.4, "#e06a14"); [a.ell(14 + i * 18.4, 160, 3.4, 3.4, "#e06a14") for i in range(6)]; [a.ell(14 + i * 18.4, 160, 1.9, 1.9, "#ffffff") for i in range(6) if i != 2]; a.t(50.8, 151, "現在地", 6, "B", "#d8301e"); a.t(60, 171, "桜丘コミュニティバス", 8, "M", "#49546a"); edge(a, 1.1, .7, 1.4)

# ================================================================ 小牌
for _i, (_c, _n) in enumerate((("一丁目", "3"), ("二丁目", "8"), ("三丁目", "14"), ("坂上通り", ""))):
    def _f(a, c=_c, n=_n, i=_i):
        a.rect(0, 0, 168, 56, ["#1c56b0", "#123f8a"] if i < 3 else ["#157a58", "#0c5a40"]); a.rr(3, 3, 162, 50, 4, None, 1.6, "#f4f5f6")
        if i < 3: a.t(12, 29, "桜丘町", 24, "B", "#f8f9fa", "lm", w=68, fit=True); a.rect(87, 10, 1, 36, hx("#f4f5f6", .7)); a.t(95, 22, c, 17, "B", "#f8f9fa", "lm", w=46, fit=True); a.t(95, 42, "Sakuragaoka-cho", 6.6, "M", "#dfe8f6", "lm", w=46, fit=True); a.t(152, 29, n, 20, "B", "#ffe27a", w=17)
        else: a.t(84, 22, "さくら坂上通り", 22, "B", "#f8f9fa", w=140, fit=True); a.t(84, 43, "Sakurasaka-ue St.", 10, "M", "#dff0e6", w=110, fit=True)
        edge(a, 1.15, .65, 1)
    art("plate_addr_%d" % _i)(_f)
def grain(a, col, k, cell, sd): a.rect(0, 0, a.w, a.h, col); a.mul(1 + (noise(a.h * 2, a.w * 2, cell, np.random.default_rng(sd), 4) - .5) * 2 * k)
@art("nameplate_0")
def _(a): wood(a, 0, 0, 112, 56, "#b9854f", 1, sd=21, k=.26, gap=False); a.t(56, 28, "佐　倉", 33, "SB", "#23140c", w=84, fit=True, sh=(-.6, -.6, "#7a5028")); edge(a, 1.2, .6)
@art("nameplate_1")
def _(a): grain(a, "#26272d", .3, 3, 5); a.t(56, 23, "月　島", 26, "SB", "#e3c070", w=74, fit=True); a.t(56, 44, "TSUKISHIMA", 8.5, "M", "#e3c070", tr=.16); edge(a, 1.7, .5)
@art("nameplate_2")
def _(a): grain(a, "#f1efe9", .05, (8, 24), 6); a.frame(5, 5, 102, 46, .9, "#4a6a9a"); sakura(a, 22, 28, 10, "#8fb0dc", "#3a5a94"); a.t(68, 28, "青木", 27, "M", "#2b4476", w=58, fit=True); edge(a, 1.02, .72)
@art("nameplate_3")
def _(a):
    a.rect(0, 0, 112, 56, "#c4c8ce"); g = np.random.default_rng(3); a.mul(1 + (noise(112, 224, (1, 90), g, 2) - .5) * .22); a.t(14, 25, "白石", 25, "B", "#2a2e38", "lm"); a.rect(14, 41, 84, .8, "#5a606c"); a.t(14, 47.5, "SHIRAISHI", 7, "M", "#2a2e38", "lm", tr=.1); a.t(98, 27, "204", 15, "M", "#4a505c", "rm"); [a.ell(x, y, 1.3, 1.3, "#7c828e") for x in (5, 107) for y in (5, 51)]; edge(a, 1.12, .6)
@art("nameplate_4")
def _(a):
    grain(a, "#b5583c", .12, 6, 12); a.rr(6, 6, 100, 44, 7, "#f4ead6"); leaf(a, 12, 46, 17, -1.0, "#5a8a50"); leaf(a, 12, 46, 14, -.2, "#7aa860"); a.ell(24, 33, 2.2, 2.2, "#d8482e"); a.ell(28, 38, 2.2, 2.2, "#d8482e"); a.t(66, 24, "Komori", 20, "CU", "#5a3424", w=62, fit=True); a.t(66, 41, "小森", 10, "M", "#5a3424", tr=.3); edge(a, 1.15, .6)
@art("nameplate_5")
def _(a): a.rect(0, 0, 112, 56, "#2a4436"); grain(a, "#35513f", .16, 4, 9); a.t(56, 28, "藤　井", 31, "M", "#f2efe4", w=80, fit=True); a.rect(10, 50, 92, .8, "#a8bca8"); a.rect(10, 5, 92, .8, "#a8bca8"); edge(a, 1.4, .6)
for _i, (_r, _k, _n, _b, _c) in enumerate((("桜丘 330", "さ", "41-07", "#f5f6f5", "#14603e"), ("桜丘 501", "ら", "・2-58", "#f5f6f5", "#14603e"), ("桜丘 580", "ひ", "73-19", "#f6cc1e", "#1c1c20"), ("桜丘 100", "か", "・・86", "#14703f", "#f5f6f5"))):
    def _f(a, r=_r, k=_k, n=_n, b=_b, c=_c):
        a.rect(0, 0, 112, 56, b); a.rr(1.6, 1.6, 108.8, 52.8, 4, None, 1.2, mx(b, "#000000", .28)); a.t(56, 12, r, 12.5, "B", c, w=52, fit=True); a.t(11, 35, k, 13, "B", c); a.t(64, 34.5, n, 34, "B", c, w=82, fit=True); [(a.ell(x, 10, 2, 2, "#9aa0aa"), a.ell(x, 10, 1, 1, "#5a606c")) for x in (19, 93)]; edge(a, 1.04, .7, 1)
    art("plate_car_%d" % _i)(_f)
def warn(a, x, y, r): a.poly([(x, y - r), (x + r * 1.08, y + r * .85), (x - r * 1.08, y + r * .85)], "#1a1a1e"); a.poly([(x, y - r * .70), (x + r * .80, y + r * .70), (x - r * .80, y + r * .70)], "#f9c81a"); a.poly([(x + u * r, y + v * r) for u, v in ((.08, -.38), (-.22, .18), (-.02, .18), (-.10, .60), (.24, .02), (.04, .02), (.16, -.38))], "#1a1a1e")
def barcode(a, x, y, w, h, sd, c="#1a1a1e"):
    g = np.random.default_rng(sd); q = x
    while q < x + w - 1: b = g.choice([.6, .9, 1.4]); a.rect(q, y, b, h, c); q += b + g.choice([.6, .9, 1.3])
@art("sticker_ac")
def _(a):
    a.rect(0, 0, 96, 96, "#eef0f0"); a.rect(0, 0, 96, 20, "#2a66b0"); a.t(7, 10.5, "ソヨカゼ", 13, "B", "#ffffff", "lm"); a.t(90, 10.5, "室外機", 8.5, "M", "#d4e4f8", "rm")
    for i, (l, r) in enumerate((("形　名", "SK-28R"), ("電　源", "100V 50/60Hz"), ("冷　房", "2.8 kW"), ("質　量", "31 kg"))): y = 27 + i * 9.4; a.rect(5, y - 4.4, 86, .5, "#9aa2ae"); a.t(7, y + .4, l, 6.4, "M", "#3a4252", "lm"); a.t(90, y + .4, r, 6.6, "B", "#1f2632", "rm")
    a.rect(5, 60.2, 86, .5, "#9aa2ae"); warn(a, 17, 75, 10.5); a.t(32, 70, "感電注意", 11, "B", "#c8261e", "lm", w=56, fit=True); a.t(32, 81, "ふたを開けないこと", 6.4, "M", "#2a3040", "lm", w=56, fit=True); a.frame(0, 0, 96, 96, 1, "#b4bac4")
@art("sticker_meter")
def _(a):
    a.rect(0, 0, 96, 96, ["#d9dde0", "#b8bec5"]); a.rr(5, 5, 86, 86, 8, None, 1, "#8a929e"); a.ell(48, 41, 35, 35, "#7c8490"); a.ell(48, 40, 33.5, 33.5, "#f2f5f5"); a.rr(21, 24, 54, 15, 2, "#23262e")
    for i, c in enumerate("037152"): a.rr(23 + i * 8.6, 26, 7.4, 11, 1, "#101218" if i < 5 else "#b8281e"); a.t(26.7 + i * 8.6, 31.5, c, 8.6, "M", "#f4f5f2")
    a.t(48, 47, "kWh", 8, "B", "#2a3040"); a.rr(29, 53, 38, 4.4, 1.6, "#9aa2ac"); a.rect(44, 53, 6, 4.4, "#c8281e"); a.t(48, 63.5, "30A 単相3線", 5.6, "M", "#4a5262"); a.arc(48, 40, 29.5, 205, 250, 1.8, hx("#ffffff", .95)); a.rr(13, 78, 44, 10, 1.4, "#fbfbf8"); barcode(a, 16, 79.6, 37, 6.6, 4); a.rr(61, 78, 24, 10, 1.4, "#f4c21c"); a.t(73, 83, "検定済", 6.4, "B", "#1a1a1e")

# ================================================================ 町内会告示 132×176
def sheet(a, c="#f7f4ea", sd=1): a.rect(0, 0, a.w, a.h, c); paper(a, .025, sd); k = np.ones((88, 66), np.float32); k[43:44] = .93; k[44:45] = 1.02; a.mul(k)
def tape(a, x, y, rot, c="#e8dca8"): o = A(26, 8, c); o.rect(0, 0, 26, 1, mx(c, "#ffffff", .3)); a.put(o, x, y, 1, rot)
def pin(a, x, y, c): a.ell(x + .8, y + 1.4, 4, 4, hx("#000000", .25)); a.ell(x, y, 3.9, 3.9, mx(c, "#000000", .25)); a.ell(x - .3, y - .4, 3.2, 3.2, c); a.ell(x - 1.1, y - 1.4, 1, 1, "#ffffff")
@art("notice_0")
def _(a):      # 垃圾日历
    sheet(a, "#fbfaf2", 2); a.rect(0, 0, 132, 34, "#2f8a56"); a.t(66, 18, "ごみの出し方", 18, "B", "#ffffff", w=108, fit=True); R = (("月・木", "燃えるごみ", "#e8542e"), ("火", "古紙・布", "#c08a2c"), ("水", "プラスチック", "#2f7ac8"), ("金", "びん・かん", "#2fa08a"))
    for i, (d, n, c) in enumerate(R): y = 41 + i * 25; a.rr(7, y, 118, 22, 4, mx(c, "#ffffff", .82)); a.rr(7, y, 36, 22, 4, c); a.t(25, y + 11, d, 12, "B", "#ffffff", w=30); a.t(49, y + 11, n, 13, "B", "#2a3040", "lm", w=70)
    a.t(66, 149, "朝八時までにお願いします", 9, "B", "#d8301e", w=116, fit=True); a.t(66, 164, "桜丘町 町内会", 9.5, "M", "#2a3040"); pin(a, 8, 7, "#f2c21c"); pin(a, 124, 7, "#f2c21c")
@art("notice_1")
def _(a):      # 樱花祭筹备
    sheet(a, "#fde8ee", 3); a.poly(smooth([(0, 128), (34, 118), (70, 130), (104, 116), (132, 124)], 8, False) + [(132, 176), (0, 176)], "#f4a9bf"); [sakura(a, x, y, r, c, "#d04a78", x * .1) for x, y, r, c in ((14, 16, 13, "#f58fb0"), (118, 22, 16, "#f58fb0"), (112, 122, 14, "#ffffff"), (16, 124, 11, "#ffffff"), (36, 10, 7, "#ffffff"))]
    a.t(66, 33, "桜まつり", 25, "CU", "#b02a58", w=84, fit=True, bold=.6); a.t(66, 54, "お手伝い 大募集", 12.5, "B", "#5a2438", w=104, fit=True); a.rect(16, 64, 100, .8, "#d87a98")
    for i, s in enumerate(("四月四日（土）", "朝九時 坂下広場に集合", "ちょうちん飾り・屋台設営", "お昼ごはん付き")): a.t(16, 75 + i * 13, s, 9.4, "M", "#5a2438", "lm", w=102 if i in (1, 2) else None)
    a.t(66, 150, "坂の上商店街 振興会", 10, "B", "#ffffff", w=100, fit=True, st=[(1.2, "#c04a72")]); a.t(66, 164, "お申込みは 各店まで", 8, "M", "#7a2444"); tape(a, 66, 3, 3)
@art("notice_2")
def _(a):      # 防灾训练
    sheet(a, "#fdf6dc", 4); a.frame(4, 4, 124, 168, 2, "#d8481e"); diag(a, 5, 5, 122, 9, ["#f4c21c", "#1f1f24"], 7, 1); a.t(66, 33, "防災訓練", 29, "B", "#d8301e", w=106, fit=True); a.t(66, 54, "のお知らせ", 12, "B", "#2a2a30", tr=.1); a.rr(12, 64, 108, 44, 4, "#ffffff", 1, "#d8a03a")
    a.poly([(40, 72), (58, 86), (54, 86), (54, 102), (26, 102), (26, 86), (22, 86)], "#d8481e"); a.rect(36, 91, 8, 11, "#ffffff"); person(a, 72, 74, 28, "#2f7a4a"); person(a, 90, 76, 26, "#2f7a4a"); person(a, 106, 80, 21, "#2f7a4a")
    for i, s in enumerate(("とき　九月一日 十時より", "ところ　桜丘小学校 校庭", "持ち物　水筒・帽子")): a.t(12, 119 + i * 13, s, 9.2, "M", "#2a2a30", "lm", w=108 if i < 2 else None)
    a.t(66, 160, "桜丘町 自主防災会", 9, "B", "#2a2a30"); pin(a, 66, 8, "#2f7ac8")
@art("notice_3")
def _(a):      # 寻猫
    sheet(a, "#f9f7f0", 5); a.t(66, 20, "さがしています", 17, "B", "#c8261e", w=114, fit=True, bold=.4); a.rect(14, 34, 104, 78, "#9cc4b4"); a.rect(14, 92, 104, 20, "#c8a878"); m = a.mask(lambda d: d.rectangle([14 * SS, 34 * SS, 118 * SS, 112 * SS], fill=255)); a.clip = m; ic_cat(a, 64, 84, 34, "#f4ece0"); a.ell(76, 64, 10, 9, "#e89a4a"); a.poly([(79, 69), (78, 51), (66, 59)], "#e89a4a"); a.ell(52, 104, 13, 12, "#e89a4a"); a.ell(78, 110, 12, 16, "#5a4a44")
    for q in (-1, 1): a.ell(64 + q * 6.4, 70, 2.6, 3.2, "#3a6a4a"); a.ell(64 + q * 6.4, 70, 1, 2.6, "#1a1a1e"); [a.line([(64 + q * 8, 75 + j * 2), (64 + q * 22, 73 + j * 4)], .6, "#8a8078") for j in (0, 1)]
    a.poly([(62, 74.5), (66, 74.5), (64, 77)], "#e07a7a"); a.clip = None; a.t(14, 124, "みけ猫「こはぜ」三才", 10.5, "B", "#2a2a30", "lm", w=104, fit=True); a.t(14, 138, "赤いすず付き・人なつこい", 8.5, "M", "#2a2a30", "lm", w=104, fit=True)
    for i in range(8): a.rect(i * 16.5, 148, .6, 28, "#8a8a84"); a.t(i * 16.5 + 8.4, 162, "0417", 7.4, "M", "#2a2a30", rot=90) if i not in (2, 5) else a.rect(i * 16.5 + .6, 148, 16, 28, "#c9c2b0")
    tape(a, 14, 5, 38); tape(a, 118, 5, -38)

# ================================================================ 地面：点字块、井盖、路面字
def dome(a, x, y, r, c): a.ell(x + .9, y + 1.2, r * 1.06, r * 1.06, mx(c, "#4a2a08", .55)); a.ell(x, y, r, r, mx(c, "#6a4210", .16)); a.ell(x - .35, y - .45, r * .84, r * .84, mx(c, "#ffffff", .22)); a.ell(x - .5, y - .7, r * .5, r * .5, mx(c, "#ffffff", .42))
def tbase(a): a.rect(0, 0, 96, 96, "#e6b226"); a.mul(1 + (noise(96, 96, 5, np.random.default_rng(2), 3) - .5) * .12); a.frame(0, 0, 96, 96, 1.5, "#a87a14"); a.rect(1.5, 1.5, 93, 1, "#f6d263")
@art("tactile_warn")
def _(a): tbase(a); [dome(a, 9.6 + i * 19.2, 9.6 + j * 19.2, 6, "#ecb92c") for i in range(5) for j in range(5)]
@art("tactile_line")
def _(a):
    tbase(a)
    for i in range(4): x = 12 + i * 24; a.rr(x - 5.2, 6, 12.2, 86, 6, "#96690f"); a.rr(x - 6, 4.6, 12, 86, 6, "#d9a520"); a.rr(x - 5.2, 5, 9.6, 84, 4.8, "#f2c640"); a.rr(x - 4.4, 5.8, 4, 80, 2, "#fbdc78")
AS = "#8e919c"
def asphalt(a, sd, c=AS): a.rect(0, 0, a.w, a.h, c); g = np.random.default_rng(sd); a.mul(1 + (g.random((a.h * 2, a.w * 2)).astype(np.float32) - .5) * .16 + (noise(a.h * 2, a.w * 2, 60, g, 2) - .5) * .06)
@art("manhole")
def _(a):
    asphalt(a, 1); c = 104; a.ell(c, c + 1, 100, 100, "#5e606a"); a.ell(c, c, 98.5, 98.5, "#4a4d58"); a.ell(c, c, 95, 95, "#8b8f9a"); a.ell(c, c, 92, 92, "#50545f")
    for i in range(48): t = i * TAU / 48; a.line([(c + 86 * math.cos(t), c + 86 * math.sin(t)), (c + 90.5 * math.cos(t), c + 90.5 * math.sin(t))], 3.2, "#9a9eaa", False)
    a.ell(c, c, 83, 83, "#9a9eaa"); a.ell(c, c, 81, 81, "#3f7fb4"); m = a.mask(lambda d: d.ellipse([(c - 81) * SS, (c - 81) * SS, (c + 81) * SS, (c + 81) * SS], fill=255)); a.clip = m
    for j in range(7):
        P = [(x, 128 + j * 10 + 3 * math.sin(x * .11 + j * 1.3)) for x in range(18, 192, 4)]; a.line([(x, y + 1) for x, y in P], 2.4, "#2c5f8e", False); a.line(P, 1.8, "#9fd0e8", False)
    a.poly(smooth([(16, 122), (54, 96), (84, 108), (120, 88), (160, 104), (196, 92)], 8, False) + [(196, 128), (150, 124), (100, 132), (50, 126), (16, 132)], "#4f9468"); a.line(smooth([(16, 122), (54, 96), (84, 108), (120, 88), (160, 104), (196, 92)], 8, False), 1.6, "#a6d0a8", False)
    for x, y, r, q, t in ((104, 94, 47, "#f4b3c8", 0), (46, 62, 19, "#f9d2de", .3), (160, 56, 21, "#f9d2de", .7), (164, 140, 18, "#f4b3c8", .2), (48, 146, 20, "#f9d2de", .9)):
        sakura(a, x + 1, y + 1.6, r * 1.05, "#2d4a68", "#2d4a68", t, None, False); sakura(a, x, y, r, "#e3e5ea", "#c84a78", t, None, False); sakura(a, x, y, r * .93, q, "#c8406e", t)
    for x, y, t in ((86, 42, .4), (124, 36, 2), (30, 98, 1), (182, 96, 2.6), (104, 160, .8), (76, 172, 2.2), (134, 170, 1.2)): a.poly(petal(x, y, 9, t, 1), "#f9d2de")
    a.clip = None; a.rr(70, 164, 68, 17, 5, "#50545f"); a.rr(71, 165, 66, 15, 4, None, 1, "#c8ccd6"); a.t(104, 172.6, "さくらがおか", 10, "B", "#eef0f4", w=56, fit=True); [(a.ell(x, 104, 4.6, 4.6, "#2e323c"), a.ell(x, 104.8, 3, 3, "#6a6f7c")) for x in (17.5, 190.5)]
    L = cv2.GaussianBlur(cv2.cvtColor(np.asarray(a.im), cv2.COLOR_RGB2GRAY).astype(np.float32), (0, 0), SS * .6); q = np.roll(L, (-SS, -SS), (0, 1)) - np.roll(L, (SS, SS), (0, 1)); a.mul(np.clip(1 - q / 900, .9, 1.12)); wear(a, 8, .06)
def worn(a, o, k, sd):
    """路面漆：o 是盖了漆的画布，k 越大磨得越多"""
    g = np.random.default_rng(sd); h, w = a.im.size[1], a.im.size[0]; n = noise(h, w, SS * 3, g, 3) * .55 + noise(h, w, SS * 26, g, 2) * .45; m = np.clip((n - k) * 14, 0, 1)[..., None]; a.im = Image.fromarray((np.asarray(a.im) * (1 - m) + np.asarray(o.im) * m).astype(np.uint8)); a.dr = ImageDraw.Draw(a.im)
@art("road_stop")
def _(a): asphalt(a, 3); o = A(240, 120, AS); o.im = a.im.copy(); o.dr = ImageDraw.Draw(o.im); o.t(120, 60, "止まれ", 78, "B", "#eeeeea", w=212, fit=True, bold=1); worn(a, o, .255, 4)
@art("road_bike")
def _(a):
    asphalt(a, 5, "#cd5753"); o = A(144, 144, "#cd5753"); o.im = a.im.copy(); o.dr = ImageDraw.Draw(o.im); ic_bike(o, 72, 92, 50, "#f2f0ec", 6.5); o.poly([(72, 8), (102, 34), (102, 46), (72, 24), (42, 46), (42, 34)], "#f2f0ec"); worn(a, o, .25, 6)


# ================================================================ 自贩机 184×368：上灯箱牌、三层带按钮的饮料窗、币口面板、取物口
def cyl(a, x, y, w, h, c, lab=None, k2=.30):
    """圆柱明暗的竖条：c 可以是渐变"""
    n = 9
    for i in range(n): u = (i + .5) / n * 2 - 1; s = 1.10 - .16 * abs(u + .35) - k2 * max(0, u) ** 1.6 - .20 * max(0, -u - .6); q = [tuple(min(250, int(v * s)) for v in hx(z)[:3]) for z in (c if isinstance(c, list) else [c, c])]; a.rect(x - w / 2 + w * i / n, y, w / n + .3, h, q)
def drink(a, x, yb, w, kind, c, c2, sd):
    """一瓶饮料，底在 yb；kind 0 罐 1 细罐 2 PET 瓶 3 咖啡短罐 4 茶瓶"""
    m = sd % 4
    if kind in (0, 1, 3):
        h = w * (1.75, 2.25, 1.35)[(0, 1, 9, 2)[kind] if kind != 3 else 2]; a.ell(x, yb, w * .48, 1.6, "#9aa2ac"); cyl(a, x, yb - h, w, h, c); a.rect(x - w * .44, yb - h - 1.4, w * .88, 2, "#cfd5da"); a.rect(x - w / 2, yb - h, w, .7, "#eef1f3"); a.rect(x - w / 2, yb - 1.2, w, 1.2, "#8e96a2"); top = yb - h
        if m == 0: a.ell(x, top + h * .46, w * .33, w * .33, c2); a.ell(x, top + h * .46, w * .18, w * .18, c)
        elif m == 1: a.poly([(x - w / 2, top + h * .62), (x + w / 2, top + h * .30), (x + w / 2, top + h * .56), (x - w / 2, top + h * .86)], c2)
        elif m == 2: a.rect(x - w * .5, top + h * .26, w, h * .34, c2); a.rect(x - w * .32, top + h * .36, w * .64, h * .05, c); a.rect(x - w * .32, top + h * .47, w * .42, h * .05, c)
        else: spark(a, x, top + h * .42, w * .42, c2); a.rect(x - w * .36, top + h * .76, w * .72, h * .05, c2)
    else:
        h = w * 2.65; cap = c2 if kind == 2 else "#f2f2ee"; top = yb - h; a.rect(x - w * .2, top, w * .4, h * .09, cap); a.rect(x - w * .2, top + h * .075, w * .4, .7, mx(cap, "#000000", .35)); body = c if kind == 4 else mx(c, "#ffffff", .35)
        a.poly([(x - w * .18, top + h * .10), (x + w * .18, top + h * .10), (x + w * .5, top + h * .32), (x - w * .5, top + h * .32)], body); cyl(a, x, top + h * .30, w, h * .70, body, k2=.26); cyl(a, x, top + h * .40, w, h * .36, c2 if kind == 4 else c, k2=.26); w3 = "#ffffff"
        if m % 2 == 0: a.ell(x, top + h * .58, w * .28, w * .28, w3); a.ell(x, top + h * .58, w * .14, w * .14, c)
        else: a.rect(x - w * .34, top + h * .50, w * .68, h * .06, w3); a.rect(x - w * .34, top + h * .61, w * .44, h * .05, w3)
        a.rect(x - w * .5, yb - .9, w, .9, mx(body, "#000000", .3)); a.rect(x - w * .38, top + h * .34, w * .10, h * .58, hx("#ffffff", .45))
def vend(a, col, name, sub, fg, acc, sd, picks):
    d = mx(col, "#000000", .35); l = mx(col, "#ffffff", .22); a.rect(0, 0, 184, 368, d); a.rr(2, 2, 180, 358, 5, [l, col, col, mx(col, "#000000", .12)]); a.rect(0, 360, 184, 8, "#24262e")
    a.rr(8, 8, 168, 27, 3, ["#fdfdfb", "#eceff0"]); a.t(16, 22, name, 19, "YY" if "間" not in name else "CU", acc, "lm", w=92); a.t(168, 22, sub, 8, "B", "#49546a", "rm", w=54)
    a.rr(7, 40, 170, 180, 4, "#171a22"); a.rect(10, 43, 164, 174, ["#f2f7f8", "#dfe8ea"]); g = np.random.default_rng(sd)
    for r in range(3):
        y0 = 43 + r * 58; yb = y0 + 43; a.rect(10, y0, 164, 43, ["#ffffff", "#d3e0e4"]); a.rect(10, y0, 164, 3, hx("#5a6a78", .25)); n = 7 if r < 2 else 8; p = 164 / n; a.rect(10, yb - 1, 164, 2, "#aab4ba")
        for i in range(n): k, c, c2 = picks[(r * 3 + i // (1 if r == 1 else 2) + r) % len(picks)]; k = (k if r < 2 else (0, 3, 1)[k % 3]); drink(a, 10 + p * (i + .5), yb - .5, p * (.60 if k in (2, 4) else .66) if n == 7 else p * .68, k, c, c2, (i // 2 + r * 2 + sd) if r != 1 else i + sd)
        a.rect(10, yb + 1, 164, 14, ["#3a404c", "#262a34"])
        for i in range(n):
            x = 10 + p * (i + .5); hot = (r == 2 and i >= 5) or name == "ちゃのま"; a.rr(x - p * .40, yb + 2.2, p * .80, 5.6, 1, "#f04a34" if hot else "#2f86d8"); a.t(x, yb + 5, ("110", "130", "160", "140")[(i // 2 + r) % 4], 5.4, "B", "#ffffff"); sold = (r * 7 + i + sd) % 11 == 4; a.rr(x - p * .30, yb + 9.2, p * .60, 4, 2, "#e03a2a" if sold else "#9ff0c0"); a.rr(x - p * .30, yb + 9.2, p * .60, 1.4, 1, hx("#ffffff", .5))
    a.poly([(12, 44), (34, 44), (14, 120), (12, 120)], hx("#ffffff", .20)); a.rr(7, 40, 170, 180, 4, None, 2.4, "#c9ced4")
    # 下半：左广告，右操作
    a.rr(9, 226, 104, 58, 3, "#f7f8f6"); return g
def adbox(a): a.clip = a.mask(lambda d: d.rectangle([11 * SS, 228 * SS, 111 * SS - 1, 282 * SS - 1], fill=255))
def vend_low(a, col, acc):
    a.clip = None
    a.rr(120, 226, 56, 58, 3, ["#d8dce0", "#a9b0b8"]); a.rr(124, 230, 30, 11, 1.4, "#12261c"); a.t(139, 235.6, "160円", 8, "M", "#7af0a0", w=24); a.ell(166, 235.5, 5, 5, "#5a626e"); a.rect(165, 231.6, 2, 7.8, "#15181e"); a.rr(124, 246, 30, 7, 1.4, "#2a2f3a"); a.rect(127, 249, 24, 1.2, "#8fe0ff"); a.t(139, 259, "千円札", 5.6, "B", "#2a3040"); a.rr(160, 246, 12, 16, 2, "#e8c22a"); a.t(166, 254, "返却", 5, "B", "#2a2a30", w=10); a.rr(126, 266, 44, 14, 2, "#2a2f3a"); a.rr(128, 268, 40, 8, 2, "#0f1116");
    a.rr(16, 294, 152, 42, 5, mx(col, "#000000", .45)); a.rr(19, 297, 146, 37, 4, "#14161c"); a.rr(21, 298, 142, 25, 3, ["#5a6270", "#2f3540"]); a.rect(24, 300, 136, 1.3, "#9aa4b2"); a.t(92, 311, "取り出し口", 9, "B", "#e6eaee", tr=.2)
    for i in range(6): a.rect(24, 342 + i * 2.8, 136, 1.2, mx(col, "#000000", .45))
    a.rr(60, 348, 64, 9, 1.4, "#f2f2ee"); a.t(92, 352.6, "桜丘町一丁目 3番", 5.6, "M", "#2a3040", w=58, fit=True); k = np.ones((184, 92), np.float32); k[:, :2] = 1.14; k[:, -3:] = .70; k[:2] = 1.16; a.mul(k)
@art("vend_red")
def _(a):
    vend(a, "#d3251f", "ノドカ", "つめた〜い", "#ffffff", "#d3251f", 1, ((0, "#d8302a", "#ffffff"), (4, "#3f8a3a", "#e9f2c8"), (2, "#f0902a", "#e0501a"), (1, "#2a5ac0", "#f4d040"), (4, "#8a5a2a", "#f4e2b8"), (2, "#4ab0e0", "#1f6ac0"), (3, "#2a2224", "#d8a83a")))
    adbox(a); a.rect(11, 228, 100, 54, ["#ff7a3a", "#d3251f"]); rays(a, 88, 262, 90, 20, hx("#ffd04a", .28)); drink(a, 92, 280, 17, 2, "#f0902a", "#e0501a", 2); a.t(47, 243, "しゅわっと", 11, "YY", "#ffffff", w=58, fit=True); a.t(47, 262, "みかん", 21, "YY", "#fff04a", w=62, fit=True, st=[(1.4, "#8a1c08")]); a.t(47, 277, "炭酸 160円", 7, "B", "#ffffff"); vend_low(a, "#d3251f", "#d3251f")
@art("vend_blue")
def _(a):
    vend(a, "#1f6fc4", "みなも水", "ひんやり", "#ffffff", "#1f6fc4", 2, ((2, "#5ac0ea", "#2060c0"), (4, "#4a9a4a", "#f2f6d8"), (0, "#f2f4f6", "#1f6fc4"), (2, "#7ad0c0", "#f2f4f6"), (1, "#f4c42a", "#e0501a"), (3, "#5a3420", "#f0dcb0"), (4, "#c07a3a", "#fff2d8")))
    adbox(a); a.rect(11, 228, 100, 54, ["#8fd8f4", "#2a86d4"]); [a.ring(x, y, r, .8, "#e8faff") for x, y, r in ((20, 270, 5), (66, 236, 4), (72, 274, 3), (30, 236, 3), (106, 240, 4))]; drink(a, 92, 280, 17, 2, "#5ac0ea", "#2060c0", 1); a.t(48, 247, "天然水", 20, "B", "#ffffff", w=60, fit=True, st=[(1.4, "#1a4f9a")]); a.t(48, 266, "山のめぐみ", 10, "B", "#12407e", w=58, fit=True); a.t(48, 277, "130円", 7.5, "B", "#ffffff"); vend_low(a, "#1f6fc4", "#1f6fc4")
@art("vend_white")
def _(a):
    vend(a, "#e9ebea", "ちゃのま", "あったか〜い", "#ffffff", "#2f7a4a", 3, ((4, "#4a8a3a", "#f4f2d8"), (4, "#8a4a24", "#f6e0b8"), (3, "#3a2418", "#e8b84a"), (3, "#e8e2d4", "#7a4a2a"), (4, "#c8a03a", "#2f5a3a"), (1, "#c83a4a", "#ffffff"), (2, "#e8a8b8", "#f8f4f2")))
    adbox(a); a.rect(11, 228, 100, 54, ["#e4eecb", "#a9c97a"]); [leaf(a, x, y, r, t, c, "#e4eecb") for x, y, r, t, c in ((14, 282, 26, -.9, "#4a8a3a"), (20, 284, 22, -.3, "#6aa84a"), (76, 232, 16, .4, "#6aa84a"))]; drink(a, 93, 280, 17, 4, "#4a8a3a", "#f4f2d8", 1); a.t(44, 246, "新茶", 24, "SB", "#23502c", w=48, fit=True); a.t(50, 266, "ほっと一息", 9, "B", "#23502c", w=52, fit=True); a.t(54, 277, "140円", 7.5, "B", "#c8301e"); vend_low(a, "#e9ebea", "#2f7a4a")

# ================================================================ 寄存柜、邮筒、停车、共享单车
@art("locker")
def _(a):
    a.rect(0, 0, 368, 184, "#1d1f27"); a.rect(0, 0, 368, 2, "#4a4e5a"); a.rect(6, 5, 356, 19, ["#2f333f", "#23262f"]); a.rr(12, 8, 13, 13, 2, "#f4c21c"); a.rr(15.5, 12, 6, 6.5, 1, "#23262f"); a.ring(18.5, 11.6, 2.6, 1, "#23262f"); a.t(31, 14.6, "荷物ロッカー", 12.5, "B", "#f6f4ea", "lm", tr=.06); a.t(356, 14.6, "COIN LOCKER  24H", 9, "M", "#f4c21c", "rm", tr=.06); n = [0]
    def door(x, y, w, h, st):
        n[0] += 1; a.rect(x, y, w, h, "#0c0d12"); a.rect(x + 1, y + 1, w - 2, h - 2, ["#f2dfa6", "#e3c983"]); a.rect(x + 1, y + 1, w - 2, 1, "#fdf2cc"); a.rect(x + 1, y + h - 2.4, w - 2, 1.4, "#b89a58"); a.rect(x + w - 2.4, y + 1, 1.4, h - 2, "#c4a868"); a.t(x + 5, y + 8, "%02d" % n[0], 7.4, "B", "#4a3a1c", "lm"); a.rr(x + w - 13, y + h / 2 - 7, 8, 14, 1.6, "#3a3e4a"); a.ell(x + w - 9, y + h / 2 - 2.6, 1.8, 1.8, "#c9ced6"); a.ell(x + w - 9, y + h / 2 + 3.6, 1.5, 1.5, "#e8402c" if st else "#4ae08a")
        if h > 45: [a.rect(x + 7, y + h - 12 + j * 2.6, w - 26, .9, "#b89a58") for j in range(3)]
    for i in range(8):
        x = 7 + i * 35 + (74 if i >= 4 else 0); R = ((34, 34, 34, 48), (48, 50, 52), (34, 34, 34, 48), (74, 76))[i % 4]; y = 28
        for j, h in enumerate(R): door(x, y, 34, h - 1, (i * 3 + j * 5) % 7 in (1, 4)); y += h
    a.rr(148, 28, 72, 150, 3, "#2c303c"); a.rr(152, 33, 64, 62, 2, "#0b0d14"); a.rect(154, 35, 60, 58, ["#2f7be0", "#38c0d0"]); a.rect(154, 35, 60, 11, "#143a7a"); a.t(184, 40.6, "操作えらんでね", 6.4, "B", "#ffffff", w=52, fit=True)
    for i, (s, c) in enumerate((("預ける", "#f2813a"), ("取り出す", "#f4c21c"), ("延長", "#5fcf7a"), ("案内", "#e86aa0"))): x = 157 + i % 2 * 28; y = 49 + i // 2 * 21; a.rr(x, y, 26, 18, 3, c); a.t(x + 13, y + 9.4, s, 7.4, "B", "#ffffff" if i != 1 else "#3a2a0a", w=22)
    a.rr(156, 101, 30, 28, 2, "#151821"); [a.rr(159 + i % 3 * 8.6, 104 + i // 3 * 6, 7, 4.6, 1, "#d4d8de") for i in range(12)]; a.rr(191, 101, 24, 9, 2, "#3f82dc"); a.t(203, 105.6, "カード", 5.4, "B", "#ffffff"); a.rr(191, 114, 24, 15, 2, "#b4bac4"); a.rect(201.6, 116.5, 2.4, 10, "#15181e"); a.rr(156, 135, 59, 16, 2, "#f7f5ec"); a.t(185, 140, "小 300円  中 500円", 5.2, "B", "#2a3040", w=52); a.t(185, 147, "大 700円 / 1日", 5.2, "B", "#c8301e", w=46); a.rr(160, 157, 50, 14, 3, "#0f1117"); a.rr(162, 158, 46, 8, 2, "#4a5060"); a.rect(0, 179, 368, 5, "#0e0f14")
@art("postbox")
def _(a):
    a.rect(0, 0, 96, 192, "#7c1411"); a.rr(1, 1, 94, 190, 6, ["#e23a2c", "#d02a20", "#bf2019"]); a.rr(3, 3, 90, 12, 5, ["#f4705e", "#e23a2c"]); a.rect(1, 16, 94, 1.2, "#8f1712")
    for i, (s, t) in enumerate((("手紙・はがき", "LETTERS"), ("その他郵便", "OTHERS"))): x = 6 + i * 43; a.rr(x, 23, 41, 22, 2.4, "#8f1712"); a.rr(x + 1.4, 24, 38.2, 12, 2, "#15100f"); a.rr(x + 1.4, 24, 38.2, 7, 2, ["#f0574a", "#c0241c"]); a.t(x + 20.5, 40.6, s, 6, "B", "#ffffff", w=35)
    a.ell(48, 73, 21, 21, "#f8f6f0"); a.rect(35, 61.6, 26, 4.2, "#d02a20"); a.rect(35, 69.6, 26, 4.2, "#d02a20"); a.rect(45.8, 70, 4.4, 17, "#d02a20"); a.t(48, 103, "POST", 13, "B", "#f8f6f0", tr=.14)
    a.rr(8, 112, 80, 70, 3, "#a51a14"); a.rr(9.4, 113, 77, 67.4, 2.4, ["#da3327", "#c8251c"]); a.rr(15, 119, 45, 46, 2, "#f8f6ee"); a.rect(15, 119, 45, 8, "#2a3a5a"); a.t(37.5, 123.2, "取集時刻", 6, "B", "#ffffff")
    for j, s in enumerate(("9:40", "12:10", "15:30", "17:50")): a.t(18, 132.4 + j * 8.4, ("1号", "2号", "3号", "4号")[j], 5.4, "M", "#49546a", "lm"); a.t(57, 132.4 + j * 8.4, s, 6.6, "B", "#1f2430", "rm"); a.rect(17, 136.4 + j * 8.4, 41, .5, "#c8ccd0")
    a.ell(74, 142, 6, 6, "#8f1712"); a.ell(74, 141.4, 5, 5, "#d4d8dc"); a.rect(73.2, 138.4, 1.6, 6, "#3a3f4a"); a.t(48, 172.8, "坂の上 12", 6.4, "M", "#ffe2dc"); k = np.ones((96, 48), np.float32); k[:, :1] = 1.2; k[:, -2:] = .75; a.mul(k)
@art("coin_park")
def _(a):
    a.rect(0, 0, 112, 224, "#8a8f9a"); a.rr(1, 1, 110, 222, 6, ["#eceef0", "#d5d9de", "#c3c8cf"]); a.rr(5, 5, 102, 44, 4, "#f7c81a"); a.rr(10, 10, 34, 34, 4, SBLUE); a.t(27, 27, "P", 30, "B", "#ffffff"); a.t(50, 19, "精算機", 17, "B", "#1a1a1e", "lm", w=52, fit=True); a.t(50, 37, "PAY HERE", 9, "B", "#1a1a1e", "lm", w=52, fit=True)
    a.rr(8, 55, 96, 50, 4, "#23262f"); a.rect(12, 59, 88, 42, ["#1a4a8a", "#2a7ac0"]); a.t(17, 66, "車室番号", 7, "M", "#cfe4ff", "lm"); a.t(95, 66, "07", 10, "B", "#ffffff", "rm"); a.rect(16, 73, 80, .6, "#8ac0f0"); a.t(17, 87, "料金", 8, "B", "#ffe27a", "lm"); a.t(95, 87, "600円", 18, "B", "#ffffff", "rm", w=56)
    a.rr(8, 111, 54, 58, 3, "#3a3f4b")
    for i, s in enumerate("123456789"): x = 12 + i % 3 * 16; y = 114 + i // 3 * 13; a.rr(x, y, 14, 11, 2, ["#fbfbfa", "#cfd4da"]); a.t(x + 7, y + 5.6, s, 8, "B", "#23262f")
    a.rr(12, 153, 22, 12, 2, "#e03a2a"); a.t(23, 159, "取消", 7, "B", "#ffffff"); a.rr(36, 153, 22, 12, 2, "#2a9a5a"); a.t(47, 159, "確認", 7, "B", "#ffffff")
    a.rr(68, 111, 36, 22, 3, "#aab0ba"); a.rr(72, 116, 28, 4, 2, "#15181e"); a.t(86, 127.4, "お札", 7, "B", "#23262f"); a.rr(68, 137, 16, 24, 3, "#aab0ba"); a.rect(74.8, 141, 2.4, 11, "#15181e"); a.t(76, 157, "硬貨", 5.8, "B", "#23262f"); a.rr(88, 137, 16, 24, 3, SBLUE); a.arc(96, 150, 3, 200, 340, 1.2, "#ffffff"); a.arc(96, 150, 6, 200, 340, 1.2, "#ffffff"); a.arc(96, 150, 9, 205, 335, 1.2, "#ffffff"); a.t(96, 156, "IC", 6, "B", "#ffffff")
    a.rr(8, 175, 96, 22, 4, "#4a505c"); a.rr(11, 177.6, 43, 16, 3, "#12141a"); a.rr(58, 177.6, 43, 16, 3, "#12141a"); a.t(32.5, 189, "おつり", 6.4, "B", "#f4f4f0"); a.t(79.5, 189, "領収書", 6.4, "B", "#f4f4f0"); a.t(56, 206, "お困りの方は 0000-04-17", 6.4, "M", "#23262f", w=92, fit=True); a.rect(1, 215, 110, 8, "#3a3f4b"); k = np.ones((112, 56), np.float32); k[:, -2:] = .75; k[:, :1] = 1.1; a.mul(k)
@art("parking_board")
def _(a):
    a.rect(0, 0, 112, 224, ["#ffd62a", "#f4bd10"]); a.ell(56, 43, 36, 36, "#1a1a1e"); a.ell(56, 43, 33, 33, "#ffd62a"); a.t(56, 43, "P", 50, "B", "#1a1a1e", bold=1.4); a.t(56, 92, "坂下パーク", 19, "B", "#1a1a1e", w=96, fit=True)
    a.rr(8, 106, 96, 28, 4, "#1a1a1e"); a.t(30, 120, "空", 21, "B", "#4af08a"); a.t(73, 120, "12台", 18, "B", "#4af08a", w=44); a.rect(8, 140, 96, 48, "#fffdf4"); a.t(13, 151, "昼 60分", 10, "B", "#1a1a1e", "lm", w=38, fit=True); a.t(99, 151, "300円", 15, "B", "#d8301e", "rm", w=42, fit=True); a.rect(12, 161.6, 88, .7, "#c8b878"); a.t(13, 173, "夜 60分", 10, "B", "#1f4ea0", "lm", w=38, fit=True); a.t(99, 173, "100円", 15, "B", "#d8301e", "rm", w=42, fit=True)
    a.rect(0, 194, 112, 30, "#d8301e"); a.t(56, 203, "24時間 最大料金", 8.5, "B", "#ffe27a", w=90, fit=True); a.t(56, 215, "1200円", 11, "B", "#ffffff"); lightbox(a, "#3a3d46", 2)
def fakeqr(a, x, y, s, sd, c="#1a1a1e"):
    n = 17; u = s / n; g = np.random.default_rng(sd); a.rect(x - u, y - u, s + 2 * u, s + 2 * u, "#ffffff")
    for j in range(n):
        for i in range(n):
            if g.random() < .48 and not ((i < 6 or i > 10) and j < 6 or i < 6 and j > 10): a.rect(x + i * u, y + j * u, u + .08, u + .08, c)
    for i, j in ((0, 0), (12, 0), (0, 12)): a.rect(x + i * u, y + j * u, 5 * u, 5 * u, c); a.rect(x + (i + 1) * u, y + (j + 1) * u, 3 * u, 3 * u, "#ffffff"); a.rect(x + (i + 1.7) * u, y + (j + 1.7) * u, 1.6 * u, 1.6 * u, c)
@art("bike_share")
def _(a):
    a.rect(0, 0, 216, 144, "#f6f7f5"); a.poly(smooth([(0, 0), (216, 0), (216, 60), (160, 76), (90, 62), (0, 82)], 8), "#11a08c"); a.rect(0, 0, 216, 40, "#11a08c"); a.rect(0, 0, 60, 60, "#11a08c"); ic_bike(a, 42, 38, 30, "#ffffff", 3.6); a.t(82, 25, "まちのり坂", 25, "YY", "#ffffff", "lm", w=122, fit=True); a.t(82, 48, "シェアサイクル ポート", 10.5, "B", "#d8fff4", "lm", w=122, fit=True)
    fakeqr(a, 161, 86, 42, 5); a.t(12, 98, "15分", 14, "B", "#0c6a5c", "lm"); a.t(56, 98, "100円", 22, "B", "#f0602a", "lm", w=62, fit=True)
    for i, s in enumerate(("よみとる", "ひらく", "のる")): x = (12, 66, 108)[i]; a.ell(x + 5, 124, 5.6, 5.6, "#11a08c"); a.t(x + 5, 124.2, str(i + 1), 7.6, "B", "#ffffff"); a.t(x + 13, 124, s, 8, "B", "#2a3a40", "lm", w=(34, 23, 18)[i], fit=True)
    a.rect(0, 139, 216, 5, "#f0602a"); edge(a, 1.06, .75)

# ================================================================ 涂鸦围挡 448×224
@art("tarp_yellow")
def _(a):
    a.rect(0, 0, 448, 224, ["#f0c625", "#e3b516"]); g = seed("tarp"); K = "#1c1a24"
    for x, y, r, c in ((60, 60, 74, "#f58a2a"), (214, 170, 84, "#f7dc5a"), (392, 66, 88, "#f2742e"), (320, 190, 60, "#f7dc5a")): a.blob([(x + r * (1 + .22 * math.sin(t * 3 + x)) * math.cos(t), y + r * .8 * (1 + .18 * math.cos(t * 4 + y)) * math.sin(t)) for t in np.arange(12) * TAU / 12], c, 8)
    halftone(a, 250, 4, 444, 60, 8, 3.2, .4, "#d8541e"); halftone(a, 2, 168, 130, 222, 8, .4, 3.2, "#d89a0e")
    for x, y, c in ((24, 206, "#22b8c4"), (430, 190, "#e8366e")):
        for i in range(60): q = abs(g.normal(0, 16)); t = g.uniform(0, TAU); a.ell(x + q * math.cos(t), y + q * math.sin(t), *(2 * [g.uniform(.5, 2.4)]), c)
    L = (("S", 72, 108, 138, 9, ["#8af6ea", "#14a0c8"]), ("A", 153, 118, 136, -7, ["#ffbcdc", "#ea2f7c"]), ("K", 238, 106, 140, 6, ["#ffffff", "#b4c4f2"]), ("A", 322, 118, 136, -5, ["#d0f78a", "#3fae4a"]), ("!", 393, 106, 142, 10, ["#ffb070", "#e8301e"]))
    for c, x, y, s, r, col in L: a.t(x + 9, y + 11, c, s, "YY", K, rot=r, st=[(8, K)], bold=2)
    for c, x, y, s, r, col in L:
        a.t(x, y, c, s, "YY", K, rot=r, st=[(5, K), (3.4, "#fffaf0"), (2, K)], bold=2)
    for c, x, y, s, r, col in L: a.t(x, y, c, s, "YY", col, rot=r, bold=2)
    for x, y, t, l in ((42, 80, -.75, 12), (140, 92, -1.25, 20), (208, 72, -1.45, 16), (309, 92, -1.2, 20), (391, 64, -1.4, 14)): a.line([(x, y), (x + l * math.cos(t), y + l * math.sin(t))], 3.6, "#ffffff"); a.ell(x - 7 * math.cos(t), y - 7 * math.sin(t), 1.8, 1.8, "#ffffff")
    for x, y0, h, w, c in ((84, 166, 30, 3.4, "#14a0c8"), (124, 170, 22, 2.8, "#ea2f7c"), (212, 164, 32, 3, "#b4c4f2"), (354, 170, 24, 3, "#3fae4a"), (64, 168, 18, 2.4, "#14a0c8")): a.line([(x, y0), (x, y0 + h)], w + 2.4, K); a.line([(x, y0 - 4), (x, y0 + h)], w, c)
    for x, y, r, c in ((428, 168, 20, "#fffaf0"), (18, 20, 14, "#fffaf0"), (262, 24, 12, "#22b8c4"), (178, 208, 11, "#e8366e")): star(a, x + 2, y + 2.4, r * 1.28, K, 5, .5); star(a, x, y, r * 1.22, K, 5, .5); star(a, x, y, r, c, 5, .48)
    a.curve([(8, 214), (70, 200), (150, 214), (240, 202), (330, 216), (436, 204)], 5, "#22b8c4"); a.curve([(8, 220), (70, 207), (150, 221), (240, 209), (330, 222), (436, 211)], 2, "#fffaf0"); a.t(404, 214, "坂'26", 13, "CU", K, rot=6); wear(a, 14, .05)

# ================================================================ 樱花祭挂旗 92×368、灯笼皮 152×152
@art("banner_sakura")
def _(a):
    a.rect(0, 0, 92, 368, ["#f58fb2", "#f9bcd0", "#fde4ec", "#f9bcd0", "#ee7aa2"]); g = seed("ban")
    for i in range(12): y = i * 31 + g.uniform(-6, 6); s = i % 2; sakura(a, (4 if s else 88) + g.uniform(-5, 5), y, g.uniform(11, 20), ("#ffffff", "#fcd4e0", "#f27aa2")[i % 3], "#d0386e", g.random())
    for i in range(16): a.poly(petal(g.uniform(4, 88), g.uniform(70, 300), g.uniform(4, 7), g.uniform(0, TAU), 1), ("#ffffff", "#f492b2")[i % 2])
    a.t(46, 176, "桜まつり", 58, "B", "#ffffff", v=True, w=206, fit=True, rd=1.2, bold=.8, st=[(2.6, "#c8285e")], sh=(1.4, 2, "#9a1c48")); a.ell(46, 40, 25, 25, "#c8285e"); a.ell(46, 40, 22.8, 22.8, None or "#d83a70"); a.t(46, 33, "第十二回", 8.5, "B", "#ffe4ee"); a.t(46, 48, "春", 20, "SB", "#ffffff"); a.rr(8, 302, 76, 44, 5, "#c8285e"); a.t(46, 315, "四月四日・五日", 10, "B", "#ffffff", w=66, fit=True); a.t(46, 333, "さくら坂", 15, "CU", "#ffe27a", w=56, fit=True)
    a.rect(0, 0, 92, 6, "#a81f4c"); a.rect(0, 362, 92, 6, "#a81f4c"); x = np.linspace(0, 1, 184)[None]; a.mul(1 + .05 * np.sin(x * 8 + 1) - .08 * np.exp(-x / .05) - .10 * np.exp(-(1 - x) / .05))
@art("lantern_sakura")
def _(a):      # 圆柱展开：左右接得上；正面字在 1/4、3/4 处
    a.rect(0, 0, 152, 152, ["#f2709c", "#f9a9c2", "#fff2f4", "#fffaf8", "#fde0e8", "#f49ab8"])
    for x, y, r, t in ((0, 100, 15, .2), (76, 46, 15, .5), (76, 112, 11, 0), (0, 44, 10, .7)): [sakura(a, x + q, y, r, "#f27ca2", "#b82458", t) for q in ((0, 152) if x == 0 else (0,))]
    for x in (38, 114): a.t(x, 76, "さくら", 31, "CU", "#c02a5c", v=True, w=88, fit=True, bold=.8)
    k = np.ones((304, 8), np.float32); y = np.arange(304) / 2
    for i in range(13): c = 8 + i * 11.33; d = y - c; k[:, :] *= (1 - .20 * np.exp(-(d / 1.0) ** 2) + .07 * np.exp(-((d - 2.2) / 1.6) ** 2))[:, None]
    a.mul(k); a.rect(0, 0, 152, 7, "#1d181c"); a.rect(0, 145, 152, 7, "#1d181c"); a.rect(0, 2, 152, 1, "#5a4a50"); a.rect(0, 147, 152, 1, "#5a4a50")


# ---------------------------------------------------------------- 出图
def stub(a, n):
    g = seed(n); import colorsys
    c = tuple(int(v * 255) for v in colorsys.hsv_to_rgb(g.random(), .55, .72)); a.rect(0, 0, a.w, a.h, c); a.frame(2, 2, a.w - 4, a.h - 4, 2, "#f0ece2"); a.t(a.w / 2, a.h / 2, n.split("_", 1)[-1], min(a.h * .4, a.w * .25), "B", "#f4f0e6", w=a.w * .8)


def draw(n):
    w, h = SIZES[n]; fn, bg = ART.get(n, (None, "#888888")); a = A(w, h, bg)
    if fn is None: stub(a, n)
    else: fn(a)
    if n.startswith(("fascia", "vert", "rs_", "big", "gantry", "plate", "vend", "postbox", "locker", "coin", "parking")):      # 室外挂久了：很淡的竖向水痕
        g = seed("age" + n); a.mul(1 + (noise(h, w, (h * .8, 7), g, 2) - .5) * .09 + (noise(h, w, 26, g, 2) - .5) * .05)
    return tone(a.done())


def tone(im):
    """压住最艳的颜色：关卡里太阳光还会再提一档，饱和度超过 .55 的部分收一收，免得发荧光；最暗留到 .06"""
    q = im.astype(np.float32) / 255; hi = q.max(2, keepdims=True); lo = q.min(2, keepdims=True); s = (hi - lo) / np.maximum(hi, 1e-3); s2 = np.where(s > .55, .55 + (s - .55) * .62, s); y = (q * (.30, .59, .11)).sum(2, keepdims=True)
    o = hi - (hi - q) * s2 / np.maximum(s, 1e-3); y2 = (o * (.30, .59, .11)).sum(2, keepdims=True); o = o * (1 - .8 * (1 - y / np.maximum(y2, 1e-3))); return np.clip(o * 255 + .5, 15, 243).astype(np.uint8)


def main():
    P = pack(); only = next((q[7:].split(",") for q in sys.argv if q.startswith("--only=")), None); big = None
    if only and os.path.exists(OUT):
        big = np.asarray(Image.open(OUT).convert("RGB")).copy()
        if big.shape[0] != W or not os.path.exists(JS) or json.load(open(JS, encoding="utf-8")) != P: big = only = None
    if big is None: big = np.full((W, W, 3), 140, np.uint8); only = None
    for n, (x, y, w, h, _, _) in P.items():
        if only and not any(n.startswith(q) for q in only): continue
        im = draw(n); big[y - BL:y + h + BL, x - BL:x + w + BL] = cv2.copyMakeBorder(im, BL, BL, BL, BL, cv2.BORDER_REPLICATE)
    tmp = OUT + ".tmp%d" % os.getpid(); Image.fromarray(big).save(tmp, "WEBP", quality=94, method=6); os.replace(tmp, OUT)
    tj = JS + ".tmp%d" % os.getpid(); open(tj, "w", encoding="utf-8").write(json.dumps(P, ensure_ascii=False)); os.replace(tj, JS)
    print("ok", len(P), "未画:", [n for n in P if n not in ART], os.path.getsize(OUT) // 1024, "KB"); [print("换字体", k, *v) for k, v in SWAP.items()]


if __name__ == "__main__": main()
