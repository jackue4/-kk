"""Boss 登场题名（scripts/vivid/boss_title.gd）的粗黑体：Noto Sans SC 可变字重版取 900（最粗）一档，只裁 Boss 名字用到的字。
授权 SIL OFL 1.1。原文件 17 MB、不进仓库：默认读负责人本机 H:/游戏资源/mygame/assets/fonts/NotoSansSC.ttf
（就是 Google Fonts 的 NotoSansSC[wght].ttf），别的机器用 --donor=路径 指过去。

用法（加了新 Boss / 改了名字之后跑一遍，之后要 --import；忘了跑也能用，缺的字会落到正文粗黑体上，只是细一点）：
    python -I _tasks/vivid/font_boss_title.py            只核对
    python -I _tasks/vivid/font_boss_title.py --write    重做 assets/fonts/NotoSansSC-Black.boss.ttf
"""
import re
import sys
from pathlib import Path

from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

ROOT = Path(__file__).resolve().parent.parent.parent
DONOR = Path("H:/游戏资源/mygame/assets/fonts/NotoSansSC.ttf")
OUT = ROOT / "assets" / "fonts" / "NotoSansSC-Black.boss.ttf"
DIRS = ["boss_kit", "city_boss", "puppet_god", "sf_boss", "sword_god", "tt_boss"]


def names():
    out = set()
    for d in DIRS:
        for p in (ROOT / "scripts" / d).glob("*.gd"):
            out |= set(re.findall(r'boss_name\s*=\s*"([^"]+)"', p.read_text(encoding="utf-8")))
    out |= set(re.findall(r'const NAME\s*:=\s*"([^"]+)"', (ROOT / "scripts/boss_demon.gd").read_text(encoding="utf-8")))
    for line in (ROOT / "scripts/ex/ex_mobs.gd").read_text(encoding="utf-8").splitlines():      # 大世界里的首领，以后想用也有字
        if '"boss": true' in line:
            out |= set(re.findall(r'"name": "([^"]+)"', line))
    return out


def main():
    donor = DONOR
    for a in sys.argv[1:]:
        if a.startswith("--donor="):
            donor = Path(a[8:])
    ns = names()
    want = {c for n in ns for c in n} | {chr(c) for c in range(0x20, 0x7F)} | {"·"}
    have = set(TTFont(OUT).getBestCmap()) if OUT.exists() else set()
    lack = sorted(c for c in want if ord(c) not in have)
    sys.stdout.reconfigure(encoding="utf-8")
    print("Boss 名 %d 个、用字 %d 个；现有字体缺 %d 个：%s" % (len(ns), len(want), len(lack), "".join(lack)))
    if "--write" not in sys.argv:
        return
    f = TTFont(donor)
    opt = subset.Options()
    opt.layout_features = []
    opt.name_IDs = [0, 1, 2, 3, 4, 5, 6, 13, 14]      # 留着版权和授权信息
    opt.notdef_outline = True
    sub = subset.Subsetter(opt)
    sub.populate(unicodes=[ord(c) for c in want])
    sub.subset(f)
    f = instancer.instantiateVariableFont(f, {"wght": 900})
    f.save(OUT)
    print("写好 %s：%d 字节" % (OUT.name, OUT.stat().st_size))


main()
