"""rulai_check 的截图拼一张（看演出全程）：python -I -X utf8 _tasks/inherit/fozhang/sheet.py <tag>"""
import glob, sys
from PIL import Image
tag = sys.argv[1]
fs = sorted(f for f in glob.glob("_shots/preview/rulai_%s_*.jpg" % tag) if "sheet" not in f)
W = 480
ims = [Image.open(f) for f in fs]
h = int(ims[0].height * W / ims[0].width)
rows = (len(ims) + 1) // 2
sh = Image.new("RGB", (W * 2, h * rows))
for i, im in enumerate(ims):
    sh.paste(im.resize((W, h)), ((i % 2) * W, (i // 2) * h))
sh.save("_shots/preview/rulai_%s_sheet.jpg" % tag, quality=88)
print(fs)
