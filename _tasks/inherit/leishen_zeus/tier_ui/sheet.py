# 把 _shots/preview 里一串连拍（<前缀>_<n>.jpg）抽 N 张拼成一张总览：python -I sheet.py <前缀> <out 名> [张数=12] [列=4] [从第几张=1] [到第几张=末]
import glob, re, sys
from PIL import Image
pre, out = sys.argv[1], sys.argv[2]
n = int(sys.argv[3]) if len(sys.argv) > 3 else 12
cols = int(sys.argv[4]) if len(sys.argv) > 4 else 4
fs = sorted(glob.glob("_shots/preview/%s_*.jpg" % pre), key=lambda p: int(re.findall(r"_(\d+)\.jpg$", p)[0]))
a = int(sys.argv[5]) - 1 if len(sys.argv) > 5 else 0
b = int(sys.argv[6]) if len(sys.argv) > 6 else len(fs)
fs = fs[a:b]
pick = [fs[round(i * (len(fs) - 1) / max(n - 1, 1))] for i in range(min(n, len(fs)))]
ims = [Image.open(p).convert("RGB") for p in pick]
w = 560
h = int(ims[0].height * w / ims[0].width)
rows = (len(ims) + cols - 1) // cols
sh = Image.new("RGB", (w * cols, h * rows), (0, 0, 0))
for i, im in enumerate(ims):
    sh.paste(im.resize((w, h), Image.LANCZOS), ((i % cols) * w, (i // cols) * h))
sh.save("_shots/preview/%s.jpg" % out, quality=88)
print(len(fs), [re.findall(r"_(\d+)\.jpg$", p)[0] for p in pick])
