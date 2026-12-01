# 卡片消融截图放大看细节：python -I _tasks/inherit/dissolve_zoom.py <档+tag> <x0,y0,x1,y1> <放大倍数> <帧号...>
# 写 _shots/preview/dslvz_<档+tag>_<n>.jpg
import sys
from PIL import Image
case, box, k = sys.argv[1], tuple(int(v) for v in sys.argv[2].split(",")), float(sys.argv[3])
for n in sys.argv[4:]:
    im = Image.open("_shots/preview/dissolve_%s_%s.jpg" % (case, n)).crop(box)
    im = im.resize((int(im.width * k), int(im.height * k)), Image.LANCZOS)
    im.save("_shots/preview/dslvz_%s_%s.jpg" % (case, n), quality=92)
    print("_shots/preview/dslvz_%s_%s.jpg" % (case, n))
