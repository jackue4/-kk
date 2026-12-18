"""把走查连拍拼成一张：python -I sheet.py <标签> <列数> [起-止]（在 _shots/preview 里跑）"""
import glob, sys
from PIL import Image, ImageDraw
g, c = sys.argv[1], int(sys.argv[2])
fs = sorted(glob.glob(f'tsb_yujian_{g}_*.jpg'))
if len(sys.argv) > 3:
    a, b = map(int, sys.argv[3].split('-')); fs = fs[a - 1:b]
w, h = 640, 360
s = Image.new('RGB', (w * c, h * -(-len(fs) // c)))
for i, f in enumerate(fs):
    s.paste(Image.open(f).convert('RGB').resize((w, h)), (i % c * w, i // c * h))
    ImageDraw.Draw(s).text((i % c * w + 300, i // c * h + 8), f[-6:-4], fill='red', font_size=22)
s.save(f'sheet_{g}.jpg', quality=85)
