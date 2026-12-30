"""新手任务界面用到的字，两套字体里有没有（几秒；全工程的查法是 _tasks/ui_kit/font_check.py，要几分钟）。"""
import glob, os, re, sys
from fontTools.ttLib import TTFont
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
chars = set()
for f in glob.glob(os.path.join(ROOT, "scripts", "quest", "*.gd")):
    for ln in open(f, encoding="utf-8"):
        for m in re.findall(r'"([^"]*)"', ln.split("##")[0]):
            chars |= {c for c in m if ord(c) > 126}
for f in sys.argv[1:]:
    cm = TTFont(os.path.join(ROOT, f), lazy=True).getBestCmap()
    miss = "".join(sorted(c for c in chars if ord(c) not in cm))
    print(f, "用字", len(chars), "缺", len(miss), miss)
