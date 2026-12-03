# 逐帧总览拼图（批 A 三枚通用）：python -I _tasks/inherit/tianyu_jianjue/film_sheet.py <文件名前缀> [列数] [每格宽]
# 读 _shots/preview/<前缀>_<n>.jpg（n 排序），拼成 _shots/preview/sheet_<前缀>.jpg，格子左上角标帧号
import sys, glob, re, os
from PIL import Image, ImageDraw
pre = sys.argv[1]
cols = int(sys.argv[2]) if len(sys.argv) > 2 else 4
w = int(sys.argv[3]) if len(sys.argv) > 3 else 360
pat = re.compile(re.escape(pre) + r"_(\d+)\.jpg$")
fs = []
for f in glob.glob("_shots/preview/%s_*.jpg" % pre):
    m = pat.search(f.replace("\\", "/"))
    if m:
        fs.append((int(m.group(1)), f))
fs.sort()
if not fs:
    print("no frames", pre); sys.exit(1)
ims = [Image.open(f) for _, f in fs]
h = int(ims[0].height * w / ims[0].width)
rows = (len(ims) + cols - 1) // cols
sheet = Image.new("RGB", (cols * w, rows * h), (20, 20, 24))
d = ImageDraw.Draw(sheet)
for i, (im, (n, _)) in enumerate(zip(ims, fs)):
    x, y = (i % cols) * w, (i // cols) * h
    sheet.paste(im.resize((w, h)), (x, y))
    d.rectangle([x, y, x + 26, y + 16], fill=(0, 0, 0))
    d.text((x + 3, y + 2), str(n), fill=(255, 255, 0))
out = "_shots/preview/sheet_%s.jpg" % pre
sheet.save(out, quality=86)
print(out)
