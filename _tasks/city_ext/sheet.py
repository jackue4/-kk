"""把 _shots/preview/ce_<tag>_*.jpg 拼成总览：python _tasks/city_ext/sheet.py <tag> <前缀> [列数]"""
import glob, sys
from PIL import Image
tag, pre = sys.argv[1], sys.argv[2]
cols = int(sys.argv[3]) if len(sys.argv) > 3 else 2
fs = sorted(glob.glob(f"_shots/preview/ce_{tag}_{pre}*.jpg"))
ims = [Image.open(f).convert("RGB") for f in fs]
w = 1600 // cols
ims = [i.resize((w, round(i.height * w / i.width))) for i in ims]
h = max(i.height for i in ims)
out = Image.new("RGB", (w * cols, h * ((len(ims) + cols - 1) // cols)))
for k, i in enumerate(ims):
    out.paste(i, (w * (k % cols), h * (k // cols)))
p = f"_shots/preview/ce_sheet_{tag}_{pre}.jpg"
out.save(p, quality=88)
print(p, len(ims))
