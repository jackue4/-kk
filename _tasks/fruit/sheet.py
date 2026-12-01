# 拼走查截图总览：python -I _tasks/fruit/sheet.py <hid> <tag> [列数] [每格宽] [挑选的序号,逗号分隔]
import sys, glob, os
from PIL import Image
hid, tag = sys.argv[1], sys.argv[2]
cols = int(sys.argv[3]) if len(sys.argv) > 3 else 4
w = int(sys.argv[4]) if len(sys.argv) > 4 else 480
fs = sorted(glob.glob(f"_shots/preview/tsb_{hid}_{tag}_*.jpg"), key=lambda p: int(p.rsplit('_', 1)[1].split('.')[0]))
if len(sys.argv) > 5:
    pick = [int(x) for x in sys.argv[5].split(',')]
    fs = [f for f in fs if int(f.rsplit('_', 1)[1].split('.')[0]) in pick]
ims = [Image.open(f) for f in fs]
h = int(ims[0].height * w / ims[0].width)
rows = (len(ims) + cols - 1) // cols
sheet = Image.new("RGB", (cols * w, rows * h))
for i, im in enumerate(ims):
    sheet.paste(im.resize((w, h)), ((i % cols) * w, (i // cols) * h))
out = f"_shots/preview/sheet_{hid}_{tag}.jpg"
sheet.save(out, quality=85)
print(out, len(ims))
