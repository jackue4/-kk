# 把 _shots/preview 里的一张图裁一块放大（看细节用）：python -I crop.py <src.jpg> <x0,y0,x1,y1> <out 名> [倍数]
import sys
from PIL import Image
src, box, out = sys.argv[1], [int(v) for v in sys.argv[2].split(",")], sys.argv[3]
k = float(sys.argv[4]) if len(sys.argv) > 4 else 2.0
im = Image.open(src).convert("RGB").crop(box)
im = im.resize((int(im.width * k), int(im.height * k)), Image.LANCZOS)
im.save("_shots/preview/" + out + ".jpg", quality=92)
print(im.size)
