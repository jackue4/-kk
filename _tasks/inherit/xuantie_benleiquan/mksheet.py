# 批 C 的逐帧总览拼图：python -I _tasks/inherit/xuantie_benleiquan/mksheet.py <输出名> <列数> <每格宽> <glob 或文件> [<glob 或文件> ...]
# 例：python -I _tasks/inherit/xuantie_benleiquan/mksheet.py xb3_e 4 400 "_shots/preview/tsb_yujian_xb3_e_*.jpg"
# 写 _shots/preview/sheet_<输出名>.jpg，每格左上角标文件名尾巴（帧号）。
import sys, glob, os, re
from PIL import Image, ImageDraw

out, cols, w = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
fs = []
for pat in sys.argv[4:]:
    got = glob.glob(pat)
    def key(p):
        m = re.search(r"_(\d+)\.jpg$", p)
        return (re.sub(r"_\d+\.jpg$", "", p), int(m.group(1)) if m else -1)
    fs += sorted(got, key=key)
if not fs:
    print("no frames")
    sys.exit(1)
ims = [Image.open(f) for f in fs]
h = int(ims[0].height * w / ims[0].width)
rows = (len(ims) + cols - 1) // cols
sheet = Image.new("RGB", (cols * w, rows * h), (20, 20, 24))
dr = ImageDraw.Draw(sheet)
for i, (im, f) in enumerate(zip(ims, fs)):
    x, y = (i % cols) * w, (i // cols) * h
    sheet.paste(im.resize((w, h)), (x, y))
    lab = os.path.basename(f).replace("tsb_yujian_", "").replace(".jpg", "")
    dr.rectangle([x, y, x + 8 * len(lab) + 6, y + 16], fill=(0, 0, 0))
    dr.text((x + 3, y + 2), lab, fill=(255, 255, 255))
dst = "_shots/preview/sheet_%s.jpg" % out
sheet.save(dst, quality=84)
print(dst, len(ims))
