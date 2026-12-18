"""湾岸线选线用的平面图（离线看）：hmap 地面 / 结构 + 海岸公路 + 铁路 + 桥 + 岛 + 给定中线。python _tasks/city_up/bayshore_map.py 输出.jpg [x0 x1 z0 z1 px/m]"""
import sys, os, numpy as np, cv2
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE + "/../city_coast"); sys.path.insert(0, HERE + "/parts")
import layout as L
b = open(HERE + "/out/hmap.bin", "rb").read(); n = 1024
Gd = np.frombuffer(b[16:16 + 4 * n * n], "<f4").reshape(n, n); Tp = np.frombuffer(b[16 + 4 * n * n:16 + 8 * n * n], "<f4").reshape(n, n)
def draw(out, x0=850, x1=1420, z0=-1150, z1=1150, k=1.0, lines=()):
    W, H = int((x1 - x0) * k), int((z1 - z0) * k); xs = x0 + (np.arange(W) + .5) / k; zs = z0 + (np.arange(H) + .5) / k
    I = np.clip(((xs[None, :] + 2048) / 4).astype(int), 0, n - 1); J = np.clip(((zs[:, None] + 2048) / 4).astype(int), 0, n - 1); g = Gd[J, I]; t = Tp[J, I] - g
    im = np.zeros((H, W, 3), np.uint8); v = np.clip(g / 20, 0, 1); im[..., 1] = (60 + 150 * v).astype(np.uint8); im[..., 0] = (40 + 60 * v).astype(np.uint8); im[..., 2] = (40 + 60 * v).astype(np.uint8)
    sea = g < 2.5; im[sea] = (150, 90, 30); st = t > .5; im[st] = (60, 60, 220)
    P = lambda x, z: (int((x - x0) * k), int((z - z0) * k))
    L.build_roads(); L.build_rails()
    for nm, r in list(L.ROADS.items()) + [("rail", L.RAILS["rail"])]:
        p = r["p"]; cv2.polylines(im, [np.array([P(*q) for q in p], np.int32)], False, (0, 200, 255) if nm != "rail" else (255, 255, 255), max(1, int(r["w"] * k)), cv2.LINE_AA)
    cv2.line(im, P(961, -930), P(961, 930), (0, 200, 255), max(1, int(26 * k)))
    cv2.rectangle(im, P(1075, -254.5), P(1375, -226.5), (40, 40, 200), -1)   # 悬索桥桥面
    for x in (1140, 1310): cv2.rectangle(im, P(x - 6, -258), P(x + 6, -223), (0, 0, 120), -1)
    for sz in (-1, 1): cv2.rectangle(im, P(1073, -240.5 + sz * 14.4), P(1103, -240.5 + sz * 25.5), (120, 120, 120), -1)
    cv2.rectangle(im, P(1340, -650), P(1920, 250), (90, 160, 90), 2)
    for ln, col in lines: cv2.polylines(im, [np.array([P(q[0], q[-1]) for q in ln], np.int32)], False, col, max(1, int(9.4 * k)), cv2.LINE_AA)
    for z in range(-1100, 1101, 100): cv2.putText(im, str(z), P(x0 + 2, z), 0, .4, (255, 255, 255), 1)
    for x in range(900, int(x1), 100): cv2.putText(im, str(x), P(x, z0 + 12), 0, .4, (255, 255, 255), 1)
    cv2.imencode(".jpg", im)[1].tofile(out)
if __name__ == "__main__":
    a = sys.argv[2:]; draw(sys.argv[1], *[float(v) for v in a])
