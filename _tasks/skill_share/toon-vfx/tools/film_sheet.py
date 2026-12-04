"""把逐帧截图拼成一张总览图（验收用：一招一行，从起手到消散一眼看完）。

用法：
    python film_sheet.py <截图目录> [输出.jpg] [--cols N] [--width 每格宽] [--glob "demo*_*.jpg"]

文件名里最后一个 "_" 之前当「行」（一招），之后的数字当「帧序」。例：demo2_0.jpg … demo2_4.jpg → 第 demo2 行。
需要 Pillow（pip install pillow）。
"""
import argparse
import glob
import os
import re
from collections import OrderedDict

from PIL import Image, ImageDraw


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("out", nargs="?", default=None)
    ap.add_argument("--glob", default="*.jpg")
    ap.add_argument("--cols", type=int, default=0, help="每行几格（默认 = 每招的帧数）")
    ap.add_argument("--width", type=int, default=320)
    a = ap.parse_args()

    files = glob.glob(os.path.join(a.folder, a.glob)) + glob.glob(os.path.join(a.folder, a.glob.replace(".jpg", ".png")))
    rows: "OrderedDict[str, list]" = OrderedDict()
    for f in files:
        m = re.match(r"(.+)_(\d+)\.(jpg|png)$", os.path.basename(f))
        if not m or m.group(1).startswith("sheet"):
            continue
        rows.setdefault(m.group(1), []).append((int(m.group(2)), f))
    if not rows:
        raise SystemExit("没有找到 <名字>_<序号>.jpg 这样的截图")
    for k in rows:
        rows[k].sort()
    rows = OrderedDict(sorted(rows.items()))
    cols = a.cols or max(len(v) for v in rows.values())
    first = Image.open(next(iter(rows.values()))[0][1])
    w = a.width
    h = int(first.height * w / first.width)
    lab = 18
    nrow = sum((len(v) + cols - 1) // cols for v in rows.values())
    sheet = Image.new("RGB", (cols * w, nrow * (h + lab)), (24, 24, 28))
    d = ImageDraw.Draw(sheet)
    y = 0
    for name, items in rows.items():
        for i, (_, f) in enumerate(items):
            if i and i % cols == 0:
                y += h + lab
            x = (i % cols) * w
            sheet.paste(Image.open(f).convert("RGB").resize((w, h)), (x, y + lab))
            d.text((x + 4, y + 3), f"{name} #{i}", fill=(230, 230, 230))
        y += h + lab
    out = a.out or os.path.join(a.folder, "sheet.jpg")
    sheet.save(out, quality=88)
    print(out)


if __name__ == "__main__":
    main()
