"""把录好的片段抽帧拼成总览图，快速看画面。
用法：python sheet.py <镜头名> [片段名|all] [每隔几帧=30] [列数=4] [每格宽=480] [起帧 止帧]
读 clips/<镜头名>__<片段>.mp4；all = 每个片段各出一张。图存 logs/peek/<镜头名>__<片段>.jpg（格子左上角 = 片段内帧号 / 秒）。
单看某一帧的大图：python sheet.py <镜头名> <片段名> 1 1 1280 <帧号> <帧号+1>"""
import cv2, glob, numpy as np, os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
shot = sys.argv[1]
which = sys.argv[2] if len(sys.argv) > 2 else "all"
step = int(sys.argv[3]) if len(sys.argv) > 3 else 30
cols = int(sys.argv[4]) if len(sys.argv) > 4 else 4
cw = int(sys.argv[5]) if len(sys.argv) > 5 else 480
fa = int(sys.argv[6]) if len(sys.argv) > 6 else 0
fb = int(sys.argv[7]) if len(sys.argv) > 7 else 10 ** 9
os.makedirs(os.path.join(HERE, "logs", "peek"), exist_ok=True)
for path in sorted(glob.glob(os.path.join(HERE, "clips", shot + "__*.mp4"))):
    name = os.path.basename(path)[len(shot) + 2:-4]
    if which != "all" and name != which:
        continue
    cap = cv2.VideoCapture(path)
    total = int(cap.get(cv2.CAP_PROP_FRAME_COUNT))
    tiles = []
    f = fa
    idx = 0
    if fa > 0:
        cap.set(cv2.CAP_PROP_POS_FRAMES, fa)
    while f < min(total, fb):
        ok, img = cap.read()
        if not ok:
            break
        if (f - fa) % step == 0:
            h = int(img.shape[0] * cw / img.shape[1])
            img = cv2.resize(img, (cw, h), interpolation=cv2.INTER_AREA)
            cv2.putText(img, "%d (%.1fs)" % (f, f / 60.0), (6, 18), cv2.FONT_HERSHEY_SIMPLEX, 0.5, (0, 0, 0), 3)
            cv2.putText(img, "%d (%.1fs)" % (f, f / 60.0), (6, 18), cv2.FONT_HERSHEY_SIMPLEX, 0.5, (255, 255, 255), 1)
            tiles.append(img)
        f += 1
    if not tiles:
        continue
    while len(tiles) % cols:
        tiles.append(np.zeros_like(tiles[0]))
    rows = [np.hstack(tiles[i:i + cols]) for i in range(0, len(tiles), cols)]
    out = os.path.join(HERE, "logs", "peek", "%s__%s.jpg" % (shot, name))
    cv2.imencode(".jpg", np.vstack(rows), [cv2.IMWRITE_JPEG_QUALITY, 82])[1].tofile(out)
    print(out, "| %d frames %.1fs, %d tiles" % (total, total / 60.0, len(tiles)))
