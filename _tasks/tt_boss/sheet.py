"""把 _shots/preview 里的一组截图拼成一张联系表（给自己看图用）。
用法：python sheet.py <前缀，如 ttb_slam_> <张数> [列数=4] [宽=2000]  → _shots/preview/<前缀>sheet.jpg
"""
import sys, os
from PIL import Image

root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "_shots", "preview")
pre = sys.argv[1]
n = int(sys.argv[2])
cols = int(sys.argv[3]) if len(sys.argv) > 3 else 4
width = int(sys.argv[4]) if len(sys.argv) > 4 else 2000
ims = []
for i in range(n):
    p = os.path.join(root, "%s%d.jpg" % (pre, i))
    if os.path.exists(p):
        ims.append(Image.open(p))
if not ims:
    raise SystemExit("no images for " + pre)
w, h = ims[0].size
rows = (len(ims) + cols - 1) // cols
sheet = Image.new("RGB", (w * cols, h * rows))
for i, im in enumerate(ims):
    sheet.paste(im, ((i % cols) * w, (i // cols) * h))
sheet = sheet.resize((width, int(width * h * rows / (w * cols))))
out = os.path.join(root, pre + "sheet.jpg")
sheet.save(out, quality=88)
print(out, sheet.size, len(ims))
