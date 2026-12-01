"""把 dfx_<名字>_<n>[后缀].jpg 拼成一张总览：python -I _tasks/fruit/dfx_sheet.py <名字> [后缀] [列数]"""
import sys, os, glob, re
from PIL import Image
name = sys.argv[1]
suf = sys.argv[2] if len(sys.argv) > 2 else ""
cols = int(sys.argv[3]) if len(sys.argv) > 3 else 3
d = "_shots/preview"
pat = re.compile(r"^dfx_%s_(\d+)%s\.jpg$" % (re.escape(name), re.escape(suf)))
fs = sorted([f for f in os.listdir(d) if pat.match(f)], key=lambda f: int(pat.match(f).group(1)))
w, h = 480, 270
rows = (len(fs) + cols - 1) // cols
sheet = Image.new("RGB", (w * cols, h * rows), (0, 0, 0))
for i, f in enumerate(fs):
    im = Image.open(os.path.join(d, f)).resize((w, h))
    sheet.paste(im, ((i % cols) * w, (i // cols) * h))
out = os.path.join(d, "dfxsheet_%s%s.jpg" % (name, suf))
sheet.save(out, quality=85)
print(out, len(fs))
