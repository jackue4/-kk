"""法诀走查的逐帧总览：把 _shots/preview/fj_<标签>_NN.jpg 拼成一张。
用法：python -I _tasks/fajue/sheet.py <标签> [列数=5] [每格宽=380] [每隔几帧取一张=1] [从第几帧=0] [裁切 x0,y0,x1,y1]
输出 _shots/preview/fjsheet_<标签>.jpg"""
import sys, glob, os
from PIL import Image

tag = sys.argv[1]
cols = int(sys.argv[2]) if len(sys.argv) > 2 else 5
w = int(sys.argv[3]) if len(sys.argv) > 3 else 380
stride = int(sys.argv[4]) if len(sys.argv) > 4 else 1
start = int(sys.argv[5]) if len(sys.argv) > 5 else 0
crop = [float(v) for v in sys.argv[6].split(",")] if len(sys.argv) > 6 else None   # 只看画面中间一块：x0,y0,x1,y1（0 ~ 1）
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "_shots", "preview")
files = sorted(glob.glob(os.path.join(root, "fj_%s_[0-9][0-9].jpg" % tag)))[start::stride]
if not files:
    print("no frames for", tag); sys.exit(1)
ims = [Image.open(f) for f in files]
if crop:
    ims = [im.crop((int(im.width * crop[0]), int(im.height * crop[1]), int(im.width * crop[2]), int(im.height * crop[3]))) for im in ims]
h = int(w * ims[0].height / ims[0].width)
rows = (len(ims) + cols - 1) // cols
sheet = Image.new("RGB", (cols * w, rows * h), (12, 12, 16))
for i, im in enumerate(ims):
    sheet.paste(im.resize((w, h), Image.BILINEAR), ((i % cols) * w, (i // cols) * h))
out = os.path.join(root, "fjsheet_%s.jpg" % tag)
sheet.save(out, quality=86)
print(out, len(ims), "frames", sheet.size)
