"""「圆润胶囊」界面（docs/10_界面设计规范.md）的统一字体：Noto Sans SC Bold（SIL OFL 1.1）把笔画的凸角倒圆，
按脚本里用到的字裁一份随包带上（桌面 / 网页 / 手机都用这一份，样子一致）。

2026-12-22 用户：「我希望所有的游戏界面风格都要统一化，文字用圆润的富文本，带描边」。
本机装的方正粗圆、汉仪圆体是商用字，不能随包；这里自己从 OFL 字体做一份，字体改了名（OFL 允许改，改过的要换名字）。

做法：逐个轮廓找凸角（往墨的外侧拐、拐角大于 MIN_TURN），两边各让出 min(R, 半条边) 的长度，换成一段圆弧。
笔画头的两个角各让半个笔画宽，正好并成圆头；凹角（笔画交叉处）不动，字不会糊。

用法（改了界面文字、导出之前跑一遍，之后要 --import）：
    python -I _tasks/vivid/font_round_bake.py                 只核对，打印缺哪些字
    python -I _tasks/vivid/font_round_bake.py --write         重做 assets/fonts/RoundUI-Bold.subset.otf
    可选 --donor=<NotoSansSC-Bold 路径>、--r=<圆角半径，字体单位，默认 46>
"""
import math
import sys
from pathlib import Path

from fontTools.fontBuilder import FontBuilder
from fontTools.misc.bezierTools import splitCubicAtT
from fontTools.pens.recordingPen import DecomposingRecordingPen
from fontTools.pens.t2CharStringPen import T2CharStringPen
from fontTools.ttLib import TTFont

ROOT = Path(__file__).resolve().parent.parent.parent
FONTS = ROOT / "assets" / "fonts"
OUT = FONTS / "RoundUI-Bold.subset.otf"
DONOR = Path("C:/Windows/Fonts/Noto Sans SC Bold (TrueType).otf")
FAMILY = "Xx Round UI"
R = 46.0
MIN_TURN = math.radians(28.0)
EXTRA = "，。：；、！？（）「」『』《》〈〉【】—…％＋－×÷／～·←→↑↓★☆●○◆◇■□▲△▼▽♦♥※√✓✔✕✖°′″“”‘’"


def lit_chars(text):
    """脚本里字符串字面量用到的字（注释不算）"""
    out = set()
    for line in text.splitlines():
        q, i, n = None, 0, len(line)
        while i < n:
            ch = line[i]
            if q is not None:
                if ch == "\\":
                    i += 2
                    continue
                if ch == q:
                    q = None
                else:
                    out.add(ch)
            elif ch in "\"'":
                q = ch
            elif ch == "#":
                break
            i += 1
    return out


def sub(a, b):
    return (a[0] - b[0], a[1] - b[1])


def dist(a, b):
    return math.hypot(a[0] - b[0], a[1] - b[1])


def unit(v):
    n = math.hypot(*v)
    return (v[0] / n, v[1] / n) if n > 1e-6 else (0.0, 0.0)


def seg_len(s):
    if len(s) == 2:
        return dist(s[0], s[1])
    pts = [cubic(s, i / 8.0) for i in range(9)]
    return sum(dist(pts[i], pts[i + 1]) for i in range(8))


def cubic(s, t):
    u = 1.0 - t
    return tuple(u * u * u * s[0][k] + 3 * u * u * t * s[1][k] + 3 * u * t * t * s[2][k] + t * t * t * s[3][k] for k in (0, 1))


def tan_in(s):
    """走到终点时的方向"""
    for p in reversed(s[:-1]):
        if dist(p, s[-1]) > 0.01:
            return unit(sub(s[-1], p))
    return (0.0, 0.0)


def tan_out(s):
    for p in s[1:]:
        if dist(p, s[0]) > 0.01:
            return unit(sub(p, s[0]))
    return (0.0, 0.0)


def trim(s, a, b):
    """掐掉开头 a、结尾 b 那么长"""
    ln = seg_len(s)
    if ln < 1e-3 or (a <= 0.0 and b <= 0.0):
        return s
    t0, t1 = a / ln, 1.0 - b / ln
    if len(s) == 2:
        p = lambda t: (s[0][0] + (s[1][0] - s[0][0]) * t, s[0][1] + (s[1][1] - s[0][1]) * t)
        return [p(t0), p(t1)]
    if t1 - t0 < 1e-3:
        m = cubic(s, (t0 + t1) * 0.5)
        return [m, m]
    ts = [t for t in (t0, t1) if 1e-6 < t < 1.0 - 1e-6]
    parts = splitCubicAtT(*s, *ts) if ts else [tuple(s)]
    return list(parts[1 if t0 > 1e-6 else 0])


def contours(rec):
    out, cur, start, pen = [], [], None, None
    for op, a in rec:
        if op == "moveTo":
            start = pen = a[0]
            cur = []
        elif op == "lineTo":
            if dist(pen, a[0]) > 0.01:
                cur.append([pen, a[0]])
            pen = a[0]
        elif op == "curveTo":
            cur.append([pen, *a])
            pen = a[-1]
        elif op in ("closePath", "endPath"):
            if dist(pen, start) > 0.01:
                cur.append([pen, start])
            if cur:
                out.append(cur)
            cur = []
    return out


def round_contour(segs, r):
    n = len(segs)
    if n < 2:
        return segs
    lens = [seg_len(s) for s in segs]
    corner = []      # 第 i 个角在第 i 段的终点
    for i in range(n):
        a, b = tan_in(segs[i]), tan_out(segs[(i + 1) % n])
        cr = a[0] * b[1] - a[1] * b[0]
        turn = math.atan2(cr, a[0] * b[0] + a[1] * b[1])      # PostScript 轮廓墨在左手边：左转 = 凸角
        if turn < MIN_TURN:
            corner.append(None)
            continue
        d = min(r, lens[i] * 0.5, lens[(i + 1) % n] * 0.5)
        corner.append((d, turn, a, b) if d > 2.0 else None)
    out = []
    for i in range(n):
        c0, c1 = corner[i - 1], corner[i]
        s = trim(segs[i], c0[0] if c0 else 0.0, c1[0] if c1 else 0.0)
        out.append(s)
    res = []
    for i in range(n):
        if dist(out[i][0], out[i][-1]) > 0.3:
            res.append(out[i])
        c = corner[i]
        if c:
            d, turn, a, b = c
            h = (4.0 / 3.0) * math.tan(turn / 4.0) * d / max(math.tan(turn / 2.0), 1e-3)
            h = min(h, d)
            p0, p3 = out[i][-1], out[(i + 1) % n][0]
            res.append([p0, (p0[0] + a[0] * h, p0[1] + a[1] * h), (p3[0] - b[0] * h, p3[1] - b[1] * h), p3])
    return res


def draw(segs, pen):
    q = lambda p: (round(p[0]), round(p[1]))
    if not segs:
        return
    pen.moveTo(q(segs[0][0]))
    last = q(segs[0][0])
    for i, s in enumerate(segs):
        e = q(s[-1])
        if len(s) == 2:
            if e != last and not (i == len(segs) - 1 and e == q(segs[0][0])):
                pen.lineTo(e)
        else:
            pen.curveTo(q(s[1]), q(s[2]), e)
        last = e
    pen.closePath()


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    donor, r = DONOR, R
    for a in sys.argv[1:]:
        if a.startswith("--donor="):
            donor = Path(a[8:])
        elif a.startswith("--r="):
            r = float(a[4:])
    want = {chr(c) for c in range(0x20, 0x7F)} | set(EXTRA)
    for p in (ROOT / "scripts").rglob("*.gd"):
        want |= lit_chars(p.read_text(encoding="utf-8"))
    want |= {chr(c) for c in TTFont(FONTS / "NotoSansSC-Medium.subset.otf").getBestCmap()}      # 现在正文有的字都带上，换过去不会缺
    f = TTFont(donor, lazy=True)
    cmap = f.getBestCmap()
    have = sorted(c for c in want if ord(c) in cmap)
    miss = sorted(c for c in want if ord(c) not in cmap and ord(c) >= 0x2000)
    cur = set(TTFont(OUT).getBestCmap()) if OUT.exists() else set()
    lack = [c for c in have if ord(c) not in cur]
    print("用到 %d 字，字体源里有 %d 个，没有的 %d 个：%s" % (len(want), len(have), len(miss), "".join(miss[:60])))
    print("现有 %s 缺 %d 个：%s" % (OUT.name, len(lack), "".join(lack[:80])))
    if "--write" not in sys.argv:
        return
    gs = f.getGlyphSet()
    order, cm, cs, adv = [".notdef"], {}, {}, {}
    nd = T2CharStringPen(500, None)
    cs[".notdef"] = nd.getCharString()
    adv[".notdef"] = (500, 0)
    for c in have:
        g = cmap[ord(c)]
        nm = "u%04X" % ord(c)
        rec = DecomposingRecordingPen(gs)
        gs[g].draw(rec)
        w = round(gs[g].width)
        pen = T2CharStringPen(w, None)
        for ct in contours(rec.value):
            draw(round_contour(ct, r), pen)
        cs[nm] = pen.getCharString()
        order.append(nm)
        cm[ord(c)] = nm
        adv[nm] = (w, 0)
    ver = "1.0; corners rounded r=%d from Noto Sans SC Bold 2.002" % int(r)
    fb = FontBuilder(1000, isTTF=False)
    fb.setupGlyphOrder(order)
    fb.setupCharacterMap(cm)
    fb.setupCFF("XxRoundUI-Bold", {"FullName": FAMILY + " Bold", "FamilyName": FAMILY, "Weight": "Bold"}, cs, {})
    fb.setupHorizontalMetrics(adv)
    fb.setupHorizontalHeader(ascent=f["hhea"].ascent, descent=f["hhea"].descent)
    n0 = f["name"]
    fb.setupNameTable({"familyName": FAMILY, "styleName": "Bold", "fullName": FAMILY + " Bold", "psName": "XxRoundUI-Bold", "version": ver,
                       "copyright": (n0.getDebugName(0) or "") + " Modified: corners rounded and subset for this game.",
                       "licenseDescription": n0.getDebugName(13) or "", "licenseInfoURL": n0.getDebugName(14) or ""})
    fb.setupOS2(sTypoAscender=f["hhea"].ascent, sTypoDescender=f["hhea"].descent, usWinAscent=f["hhea"].ascent, usWinDescent=-f["hhea"].descent, usWeightClass=700)
    fb.setupPost()
    fb.save(OUT)
    print("写好 %s：%d 字、%d 字节" % (OUT.name, len(have), OUT.stat().st_size))


if __name__ == "__main__":
    main()
