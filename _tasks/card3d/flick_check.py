# -*- coding: utf-8 -*-
"""立体卡闪不闪：读 lab.gd --flick 连拍的帧，逐像素算相邻三帧的二阶差 |f(t−1) − 2f(t) + f(t+1)|（亮度，0..255）。
平滑的运动二阶差接近 0；闪烁（抢深度、细纹走样、亮点乱跳）会很大。
跑法：python -I _tasks/card3d/flick_check.py <帧目录> [热力图存哪.jpg]
输出：全图平均、99.9 分位、超过 24 的像素占比（「看得出在闪」的大致门槛）；热力图 = 每个像素 48 帧里最大的二阶差。
"""
import glob
import sys

import numpy as np
from PIL import Image

d = sys.argv[1]
fs = sorted(glob.glob(d + "/f_*.png"))
fr = np.stack([np.asarray(Image.open(f).convert("L"), dtype=np.float32) for f in fs])
d2 = np.abs(fr[:-2] - 2.0 * fr[1:-1] + fr[2:])
mx = d2.max(axis=0)
print("frames %d  size %s" % (len(fs), fr.shape[1:]))
print("mean %.3f  p99 %.2f  p99.9 %.2f  max %.1f  over24 %.4f%%  over48 %.4f%%" % (
    d2.mean(), np.percentile(d2, 99), np.percentile(d2, 99.9), d2.max(), 100.0 * (mx > 24).mean(), 100.0 * (mx > 48).mean()))
if len(sys.argv) > 2:
    heat = np.clip(mx * 4.0, 0, 255).astype(np.uint8)
    base = fr[len(fs) // 2].astype(np.uint8)
    out = np.stack([np.maximum(base // 2, heat), base // 2, base // 2], axis=-1)
    Image.fromarray(np.concatenate([np.stack([base] * 3, axis=-1), out], axis=1)).save(sys.argv[2], quality=92)
