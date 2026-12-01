"""法诀走查：一张图看好几条用例 —— 每条用例一行，取它连拍里均匀的 N 帧（只裁画面中间一块）。
用法：python -I _tasks/fajue/sheet_rows.py <输出名> <标签> <标签> … [--n=6] [--w=330] [--crop=x0,y0,x1,y1]
输出 _shots/preview/fjrows_<输出名>.jpg"""
import sys, glob, os
from PIL import Image, ImageDraw

args = [a for a in sys.argv[1:] if not a.startswith("--")]
opt = dict(a[2:].split("=", 1) for a in sys.argv[1:] if a.startswith("--") and "=" in a)
out_name, tags = args[0], args[1:]
n = int(opt.get("n", 6)); w = int(opt.get("w", 330))
crop = [float(v) for v in opt.get("crop", "0.18,0.04,0.82,0.74").split(",")]
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "_shots", "preview")
rows = []
for tag in tags:
    files = sorted(glob.glob(os.path.join(root, "fj_%s_[0-9][0-9].jpg" % tag)))
    if not files:
        print("no frames for", tag); continue
    # 头一帧多半是出手前，从第 1 帧起均匀取
    idx = [min(len(files) - 1, 1 + round(i * (len(files) - 2) / max(n - 1, 1))) for i in range(n)]
    ims = []
    for i in idx:
        im = Image.open(files[i])
        im = im.crop((int(im.width * crop[0]), int(im.height * crop[1]), int(im.width * crop[2]), int(im.height * crop[3])))
        ims.append(im)
    rows.append((tag, ims))
if not rows:
    sys.exit(1)
h = int(w * rows[0][1][0].height / rows[0][1][0].width)
sheet = Image.new("RGB", (n * w, len(rows) * h), (12, 12, 16))
dr = ImageDraw.Draw(sheet)
for r, (tag, ims) in enumerate(rows):
    for c, im in enumerate(ims):
        sheet.paste(im.resize((w, h), Image.BILINEAR), (c * w, r * h))
    dr.rectangle([0, r * h, 8 + 7 * len(tag), r * h + 14], fill=(0, 0, 0))
    dr.text((3, r * h + 1), tag, fill=(255, 230, 120))
out = os.path.join(root, "fjrows_%s.jpg" % out_name)
sheet.save(out, quality=85)
print(out_name, [t for t, _ in rows], sheet.size)
