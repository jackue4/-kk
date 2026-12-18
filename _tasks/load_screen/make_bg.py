r"""载入页背景：把 bg_shots.gd 拍的原图（_shots/lsbg/*.png，1600×900）转成游戏用的 1280×720 JPG。

用法（在 游戏源码/ 下）：
  python -I _tasks/load_screen/make_bg.py <输出前缀> <原图名1> <原图名2> ...
  例：python -I _tasks/load_screen/make_bg.py city b_cross_up_night b_shrine_dusk ...
出 assets/ui/loading/<前缀>_1.jpg、_2.jpg……，同时拷一份到 ../美术资源/05_界面与图标/loading/；
多出来的旧编号（<前缀>_N.jpg 比这次多的）连同 .import 一起删掉。改完记得 --import，并把 load_screen_data.gd 的 bg 列表对上。
"""
import glob
import os
import shutil
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
GAME = os.path.dirname(os.path.dirname(HERE))
SRC = os.path.join(GAME, "_shots", "lsbg")
DST = os.path.join(GAME, "assets", "ui", "loading")
ART = os.path.join(os.path.dirname(GAME), "美术资源", "05_界面与图标", "loading")


def main() -> None:
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    prefix, names = sys.argv[1], sys.argv[2:]
    os.makedirs(DST, exist_ok=True)
    os.makedirs(ART, exist_ok=True)
    for i, nm in enumerate(names, 1):
        im = Image.open(os.path.join(SRC, nm + ".png")).convert("RGB")
        im = im.resize((1280, 720), Image.LANCZOS)
        out = os.path.join(DST, "%s_%d.jpg" % (prefix, i))
        im.save(out, quality=88, optimize=True)
        shutil.copyfile(out, os.path.join(ART, os.path.basename(out)))
        print(out, "<-", nm)
    for f in glob.glob(os.path.join(DST, prefix + "_*.jpg")):
        try:
            n = int(os.path.basename(f)[len(prefix) + 1:-4])
        except ValueError:
            continue
        if n > len(names):
            for g in (f, f + ".import", os.path.join(ART, os.path.basename(f))):
                if os.path.exists(g):
                    os.remove(g)
            print("删掉多余的", f)


if __name__ == "__main__":
    main()
