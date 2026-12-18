"""把 _shots/preview 里的一串连拍拼成一张总览（雷神远程重构用，2026-12-14）。
用法（在工程根目录）：
  python -I _tasks/inherit/leishen_zeus/tools/rng_sheet.py <文件名里要带的字，逗号分多段> <输出名> [列数=3] [单格宽=640]
  例：python -I _tasks/inherit/leishen_zeus/tools/rng_sheet.py tsb_yujian_lz48_rng_ rng_all 4
      python -I _tasks/inherit/leishen_zeus/tools/rng_sheet.py _n1_,_n2_,_n3_ rng_combo 3
输出 _shots/preview/sheet_<输出名>.jpg，每格左上角写文件名里的序号 + 名字。
"""
import glob, os, sys
import cv2, numpy as np

keys = sys.argv[1].split(",")
name = sys.argv[2]
cols = int(sys.argv[3]) if len(sys.argv) > 3 else 3
cw = int(sys.argv[4]) if len(sys.argv) > 4 else 640
# 第五个参数：裁剪框 x0,y0,x1,y1（0~1，占画面的比例），只看主角到目标那一块；第六个参数：每隔几张取一张
crop = [float(v) for v in sys.argv[5].split(",")] if len(sys.argv) > 5 and sys.argv[5] != "-" else None
every = int(sys.argv[6]) if len(sys.argv) > 6 else 1
files = []
for f in sorted(glob.glob("_shots/preview/*.jpg")):
    b = os.path.basename(f)
    if b.startswith("sheet_"):
        continue
    if any(k in b for k in keys):
        files.append(f)
files = files[::every]
if not files:
    print("没有匹配的图：", keys)
    sys.exit(1)
ims = []
for f in files:
    im = cv2.imdecode(np.fromfile(f, dtype=np.uint8), cv2.IMREAD_COLOR)
    if im is None:
        continue
    if crop:
        H, W = im.shape[:2]
        im = im[int(crop[1] * H):int(crop[3] * H), int(crop[0] * W):int(crop[2] * W)]
    h = int(cw * im.shape[0] / im.shape[1])
    im = cv2.resize(im, (cw, h), interpolation=cv2.INTER_AREA)
    tag = os.path.splitext(os.path.basename(f))[0]
    for k in ("tsb_yujian_", "lz48_rng_", "lz48_"):
        tag = tag.replace(k, "")
    cv2.putText(im, tag, (8, 24), cv2.FONT_HERSHEY_SIMPLEX, 0.7, (0, 0, 0), 4)
    cv2.putText(im, tag, (8, 24), cv2.FONT_HERSHEY_SIMPLEX, 0.7, (255, 255, 255), 2)
    ims.append(im)
while len(ims) % cols:
    ims.append(np.zeros_like(ims[0]))
rows = [np.hstack(ims[r:r + cols]) for r in range(0, len(ims), cols)]
ok, buf = cv2.imencode(".jpg", np.vstack(rows), [cv2.IMWRITE_JPEG_QUALITY, 86])
out = "_shots/preview/sheet_%s.jpg" % name
buf.tofile(out)
print("%s  （%d 张，%d 列）" % (out, len(files), cols))
