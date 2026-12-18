"""湾岸线（parts/bayshore.py）审查用：量宽度、净空、和 hmap 结构 / coast.bin 实例的穿插，出一张平面图。
   python _tasks/city_up/bayshore_check.py [输出.jpg]"""
import os, sys
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE + "/parts"); sys.path.insert(0, HERE)
import importlib.util
sp = importlib.util.spec_from_file_location("cu_part_bayshore", HERE + "/parts/bayshore.py"); BS = importlib.util.module_from_spec(sp); sp.loader.exec_module(BS)
import viaduct as VD

b = open(HERE + "/out/hmap.bin", "rb").read(); n = 1024
Gd = np.frombuffer(b[16:16 + 4 * n * n], "<f4").reshape(n, n); Tp = np.frombuffer(b[16 + 4 * n * n:16 + 8 * n * n], "<f4").reshape(n, n)
f = lambda A, x, z: A[np.clip(((np.asarray(z) + 2048) / 4).astype(int), 0, n - 1), np.clip(((np.asarray(x) + 2048) / 4).astype(int), 0, n - 1)]

r = BS.build(); Ln = r["_info"]["lines"]; p, s, y, R, i0, i1 = Ln["p"], Ln["s"], Ln["y"], Ln["R"], Ln["i0"], Ln["i1"]
print("断面：单幅 W %.2f，幅中线偏 %.2f，外缘总宽 %.2f m（E 级要求 22~24）" % (BS.W, BS.OFF, 2 * BS.HALF))
st, dt = r["static"], r["detail"]
print("static %d  detail %d  碰撞 %d  灯 %d" % (VD.tris(st) if hasattr(VD, "tris") else 0, 0, len(st.solids) + len(dt.solids), len(r["lamps"])))
# 净空：桥面 − 箱梁 − 地面 / 结构顶（每 2 米、横向 ±HALF 每 1 米）
worst = []; minc = 1e9
for k in range(i0, i1, 4):
    for o in np.arange(-BS.HALF, BS.HALF + .01, 1.0):
        X, Z = p[k, 0] + R[k, 0] * o, p[k, 1] + R[k, 2] * o
        g = float(f(Gd, X, Z)); t = float(f(Tp, X, Z)); bot = y[k] - (VD.DEPTH if abs(abs(o) - BS.OFF) < 2.2 else .55)
        c = bot - max(g, t)
        if c < minc: minc = c
        if c < 6.0 and g > 2.6: worst.append((round(s[k]), round(X, 1), round(Z, 1), round(g, 1), round(t - g, 1), round(c, 1)))
print("桥面范围内最小净空 %.2f m；陆上净空 < 6 m 的点 %d 个" % (minc, len(worst)))
for w in worst[:: max(1, len(worst) // 25)]: print("   s %5d (%7.1f, %7.1f) 地 %5.1f 结构高 %4.1f 净空 %4.1f" % w)
print("coast.bin 冲突：", BS.conflicts(Ln))
if len(sys.argv) > 1:
    import cv2
    x0, x1, z0, z1, kk = 940, 1180, -760, 760, 2.0
    W, H = int((x1 - x0) * kk), int((z1 - z0) * kk); xs = x0 + (np.arange(W) + .5) / kk; zs = z0 + (np.arange(H) + .5) / kk
    g = f(Gd, xs[None, :], zs[:, None]); t = f(Tp, xs[None, :], zs[:, None]) - g
    im = np.zeros((H, W, 3), np.uint8); v = np.clip(g / 20, 0, 1); im[..., 1] = (60 + 150 * v).astype(np.uint8); im[..., 0] = (40 + 60 * v).astype(np.uint8); im[..., 2] = (40 + 60 * v).astype(np.uint8)
    im[g < 2.5] = (150, 90, 30); im[t > .5] = (60, 60, 220)
    P = lambda x, z: (int((x - x0) * kk), int((z - z0) * kk))
    for sg in (-1, 1):
        e = p + R[:, [0, 2]] * BS.HALF * sg; cv2.polylines(im, [np.array([P(*q) for q in e[::4]], np.int32)], False, (255, 255, 255), 1, cv2.LINE_AA)
    cv2.polylines(im, [np.array([P(*q) for q in p[::4]], np.int32)], False, (0, 220, 255), 1, cv2.LINE_AA)
    for k_, X, y0, Z, top, rr in BS.props(): cv2.circle(im, P(X, Z), max(1, int(rr * kk * .5)), (0, 120, 0) if k_ in ("palm", "pine") else (200, 0, 200), -1)
    for t_ in r["_info"]["piers"]: cv2.circle(im, P(t_[2], t_[3]), 4, (0, 0, 255), -1)
    for z in range(-700, 701, 100): cv2.putText(im, str(z), P(x0 + 2, z), 0, .5, (255, 255, 255), 1)
    for x in range(950, x1, 50): cv2.putText(im, str(x), P(x, z0 + 14), 0, .5, (255, 255, 255), 1)
    cv2.imencode(".jpg", im)[1].tofile(sys.argv[1]); print("图", sys.argv[1])
