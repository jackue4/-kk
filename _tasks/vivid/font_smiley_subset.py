"""「晴空漫画」界面（scripts/vivid/）的标题 / 数字 / 按钮字体：开源的得意黑 Smiley Sans Oblique（SIL OFL 1.1，
https://github.com/atelier-anchor/smiley-sans，v2.0.1 原文件在 _tasks/ui_fonts/donor_smileysans/，那个目录有 .gdignore、不进包），
按游戏脚本字符串里用到的字裁一份随包带上（桌面 / 网页 / 手机都用这一份，样子一致）。

2026-12-08 用户要把整体界面换成「二游、漫画风，轻松明亮，简约，高饱和，有设计感」的风格（参考图是斜体粗黑的标题和大号斜体数字）。

用法（改了界面文字、导出之前跑一遍，之后要 --import）：
    python -I _tasks/vivid/font_smiley_subset.py            只核对，打印要裁多少字、缺哪些
    python -I _tasks/vivid/font_smiley_subset.py --write    重做 assets/fonts/SmileySans-Oblique.subset.ttf
"""
import sys
from pathlib import Path

from fontTools import subset
from fontTools.ttLib import TTFont

ROOT = Path(__file__).resolve().parent.parent.parent
DONOR = ROOT / "_tasks" / "ui_fonts" / "donor_smileysans" / "SmileySans-Oblique.ttf"
OUT = ROOT / "assets" / "fonts" / "SmileySans-Oblique.subset.ttf"
ASCII = [chr(c) for c in range(0x20, 0x7F)]
EXTRA = "，。：；、！？（）「」『』《》〈〉【】—…％＋－×÷／～·←→↑↓★☆●○◆◇■□▲△▼▽♦♥※√✓✔✕✖°′″"


def lit_chars(text):
    """脚本里字符串字面量用到的字（注释不算）"""
    out = set()
    for line in text.splitlines():
        q = None
        i = 0
        n = len(line)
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
            elif ch == '"' or ch == "'":
                q = ch
            elif ch == "#":
                break
            i += 1
    return out


def main():
    donor = set(TTFont(DONOR).getBestCmap().keys())
    used = set(ASCII) | set(EXTRA)
    for p in sorted((ROOT / "scripts").rglob("*.gd")):
        used |= lit_chars(p.read_text(encoding="utf-8"))
    have = sorted(c for c in used if ord(c) in donor)
    miss = sorted(c for c in used if ord(c) not in donor and ord(c) >= 0x2E80)
    print("用到 %d 字，得意黑里有 %d 个，没有的汉字 / 全角 %d 个：%s" % (len(used), len(have), len(miss), "".join(miss[:80])))
    if "--write" not in sys.argv:
        return
    opt = subset.Options()
    opt.layout_features = ["*"]
    opt.name_IDs = ["*"]
    opt.name_legacy = True
    opt.name_languages = ["*"]
    opt.notdef_outline = True
    opt.glyph_names = False
    opt.hinting = False
    f = TTFont(DONOR)
    sub = subset.Subsetter(options=opt)
    sub.populate(unicodes=[ord(c) for c in have])
    sub.subset(f)
    OUT.parent.mkdir(parents=True, exist_ok=True)
    f.save(OUT)
    print("写好", OUT, OUT.stat().st_size, "字节")


if __name__ == "__main__":
    main()
