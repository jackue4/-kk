"""把 tod_boot.gd 拍的图拼成一张表（行 = 机位，列 = 钟点）：python _tasks/city_tod/sheet.py <tag> [每格宽] [输出路径]"""
import glob, os, re, sys
from PIL import Image, ImageDraw
tag = sys.argv[1]; w = int(sys.argv[2]) if len(sys.argv) > 2 else 400
cells = {}
for f in glob.glob(f'_shots/preview/tod{tag}_*_*.jpg'):
    g = re.match(rf'tod{re.escape(tag)}_([a-z]+)_(\d+)\.jpg$', os.path.basename(f))
    if g: cells[(g[1], int(g[2]))] = f
rows = [r for r in 'core street air shrine take dogen sea beach pocket'.split() if any(k[0] == r for k in cells)]
cols = sorted({k[1] for k in cells}, key=lambda h: (h - 45) % 240)
h = w * 9 // 16
im = Image.new('RGB', (w * len(cols), h * len(rows))); d = ImageDraw.Draw(im)
for i, r in enumerate(rows):
    for j, c in enumerate(cols):
        if (r, c) in cells:
            im.paste(Image.open(cells[(r, c)]).convert('RGB').resize((w, h)), (j * w, i * h))
            d.text((j * w + 5, i * h + 4), f'{r} {c / 10:.1f}h', fill=(255, 255, 255), stroke_width=2, stroke_fill=(0, 0, 0))
out = sys.argv[3] if len(sys.argv) > 3 else f'_shots/preview/tod{tag}_sheet.jpg'
im.save(out, quality=88); print(out, im.size)
