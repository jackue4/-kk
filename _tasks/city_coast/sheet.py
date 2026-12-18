"""拼总览：python _tasks/city_coast/sheet.py <tag> <列数> <每张几格> [机位前缀,逗号分开]  →  _shots/preview/_co_sheet_<tag>_<n>.jpg"""
import glob, sys, os
from PIL import Image, ImageDraw
tag, cols, per = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]); only = tuple(sys.argv[4].split(",")) if len(sys.argv) > 4 else ("",)
fs = [f for f in sorted(glob.glob(f"_shots/preview/co{tag}_*.jpg"), key=os.path.getmtime) if os.path.basename(f)[len(tag) + 3:].startswith(only)]
for n in range(0, len(fs), per):
    g = fs[n:n + per]; w = 1600 // cols; ims = []
    for f in g:
        i = Image.open(f).convert("RGB"); i = i.resize((w, round(i.height * w / i.width))); ImageDraw.Draw(i).text((6, 4), os.path.basename(f)[:-4], fill=(255, 0, 80)); ims.append(i)
    h = ims[0].height; o = Image.new("RGB", (w * cols, h * ((len(g) + cols - 1) // cols)))
    for k, i in enumerate(ims): o.paste(i, (w * (k % cols), h * (k // cols)))
    p = f"_shots/preview/_co_sheet_{tag}_{n // per}.jpg"; o.save(p, quality=88); print(p, [os.path.basename(f) for f in g])
