# 两张图逐像素比（老五阶「一个像素都不该变」的对照）：python -I imgdiff.py <a> <b> [...成对]
# 打印：最大差、差 > 8 的像素占比、平均差。同一份渲染存两次 JPG 应当完全一样（0）。
import sys
import numpy as np
from PIL import Image
args = sys.argv[1:]
for i in range(0, len(args) - 1, 2):
    a = np.asarray(Image.open(args[i]).convert("RGB")).astype(np.int16)
    b = np.asarray(Image.open(args[i + 1]).convert("RGB")).astype(np.int16)
    if a.shape != b.shape:
        print("SIZE", a.shape, b.shape, args[i])
        continue
    d = np.abs(a - b).max(axis=2)
    print("max %3d  >8: %.4f%%  mean %.4f  %s" % (d.max(), 100.0 * (d > 8).mean(), d.mean(), args[i].replace("\\", "/").split("/")[-1]))
