"""把成片（或草稿）按时间抽帧拼成总览图，逐段检查画面、字幕、衔接。
用法：python review.py <成片文件> [起秒=0] [止秒=全片] [每隔几秒=1.0] [列=8] [格宽=240]
图存 work/review_<起>_<止>.jpg；格子左上角 = 成片时刻（秒）。同时把 work/timeline.txt 里落在这段的条目打出来。"""
import cv2, numpy as np, os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
src = sys.argv[1]
a = float(sys.argv[2]) if len(sys.argv) > 2 else 0.0
b = float(sys.argv[3]) if len(sys.argv) > 3 else 1e9
step = float(sys.argv[4]) if len(sys.argv) > 4 else 1.0
cols = int(sys.argv[5]) if len(sys.argv) > 5 else 8
cw = int(sys.argv[6]) if len(sys.argv) > 6 else 240
cap = cv2.VideoCapture(src)
total = int(cap.get(cv2.CAP_PROP_FRAME_COUNT)) / 60.0
b = min(b, total)
tiles = []
t = a
while t < b:
    cap.set(cv2.CAP_PROP_POS_FRAMES, int(t * 60))
    ok, img = cap.read()
    if not ok:
        break
    h = int(img.shape[0] * cw / img.shape[1])
    img = cv2.resize(img, (cw, h), interpolation=cv2.INTER_AREA)
    cv2.putText(img, "%.1f" % t, (4, 14), cv2.FONT_HERSHEY_SIMPLEX, 0.42, (0, 0, 0), 3)
    cv2.putText(img, "%.1f" % t, (4, 14), cv2.FONT_HERSHEY_SIMPLEX, 0.42, (255, 255, 255), 1)
    tiles.append(img)
    t += step
while len(tiles) % cols:
    tiles.append(np.zeros_like(tiles[0]))
rows = [np.hstack(tiles[i:i + cols]) for i in range(0, len(tiles), cols)]
out = os.path.join(HERE, "work", "review_%d_%d.jpg" % (int(a), int(b)))
cv2.imencode(".jpg", np.vstack(rows), [cv2.IMWRITE_JPEG_QUALITY, 80])[1].tofile(out)
print(out, "total %.1fs" % total)
tl = os.path.join(HERE, "work", "timeline.txt")
if os.path.exists(tl):
    for line in open(tl, encoding="utf-8"):
        p = line.split()
        try:
            t0 = float(p[0]); d = float(p[1])
        except Exception:
            continue
        if t0 + d > a and t0 < b:
            print(line.rstrip())
