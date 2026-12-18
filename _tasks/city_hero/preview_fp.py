"""HR · 占地拟合检查：栅格（1 米）vs 拟合多边形 → _shots/preview/hr_fp_*.jpg"""
import sys, json, numpy as np, cv2
from kit import *
import blds


def draw(city, b, poly, F, sc=12):
    m = F.m; H, W = m.shape; img = np.full((H * sc, W * sc, 3), 40, np.uint8)
    big = cv2.resize(m.astype(np.uint8), (W * sc, H * sc), interpolation=cv2.INTER_NEAREST); img[big > 0] = (120, 120, 120)
    oth = cv2.resize(((city.bid[F.oz + 1024:F.oz + 1024 + H, F.ox + 1024:F.ox + 1024 + W] > 0) & ~m).astype(np.uint8), (W * sc, H * sc), interpolation=cv2.INTER_NEAREST); img[oth > 0] = (60, 60, 90)
    for i in range(0, W * sc, sc): img[:, i] = img[:, i] * .8
    for j in range(0, H * sc, sc): img[j] = img[j] * .8
    q = ((poly - [F.ox, F.oz]) * sc).round().astype(np.int32)
    pm = np.zeros(img.shape[:2], np.uint8); cv2.fillPoly(pm, [q], 1); img[(big > 0) & (pm == 0)] = (60, 60, 230)
    cv2.polylines(img, [q], True, (0, 230, 255), 2)
    for i, p in enumerate(q): cv2.circle(img, tuple(int(v) for v in p), 3, (0, 0, 255), -1)
    cv2.putText(img, "%d out %.2f n=%d" % (b, F.max_out(poly), len(poly)), (5, 18), cv2.FONT_HERSHEY_SIMPLEX, .55, (255, 255, 255), 1)
    return img


if __name__ == "__main__":
    city = City(); bids = json.load(open(HERE + "/hero_bids.json", encoding="utf-8"))["bids"]; tiles = []
    for b in bids:
        if city.R[b]["area"] == 0 or not (city.bid == b).any(): print(b, "空"); continue
        F = Foot(city, b, **blds.FP.get(b, {})); poly = F.poly
        print(b, "顶点", len(poly), "出界 %.2f 欠盖 %.2f" % (F.max_out(poly), F.max_under(poly)))
        im = draw(city, b, poly, F); s = 300 / max(im.shape[:2]); tiles.append(cv2.resize(im, None, fx=s, fy=s, interpolation=cv2.INTER_AREA))
    hmax = 300; row = []; rows = []
    for t in tiles:
        c = np.full((hmax, 300, 3), 20, np.uint8); c[:t.shape[0], :t.shape[1]] = t; row.append(c)
        if len(row) == 6: rows.append(np.concatenate(row, 1)); row = []
    if row: row += [np.full((hmax, 300, 3), 20, np.uint8)] * (6 - len(row)); rows.append(np.concatenate(row, 1))
    cv2.imencode(".jpg", np.concatenate(rows, 0))[1].tofile(ROOT + "/_shots/preview/hr_fp_all.jpg")
