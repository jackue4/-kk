"""HR 精品楼 · 离线软件渲染预览（不开 Godot）：读 content/map_shibuya/data/hero.bin，z-buffer 光栅化 + 背面剔除（按绕序，Godot 顺时针为正面）
   + 简单 lambert + 贴图（hr_trim.png / hr_sign.png 有就采样，跟 hr_bldg 着色器一样直接用 UV），周围的普通楼用占地多边形拉伸的灰盒子垫背。
   用法（游戏源码 目录）：python _tasks/city_hero/preview_bake.py [视角名 …] [--lo] [--night]
   输出 _shots/preview/hr_bake_<视角>.jpg"""
import sys, os, json, gzip, struct, math, time
import numpy as np
import cv2
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import City, DATA, TEX, ROOT, earclip, orient, area2

W, H = 1280, 720
VIEWS = {   # 名: (眼, 看向, 竖直视角)
    "n": ((0, 1.7, 40), (0, 1.7, -200), 62), "ne": ((-25, 1.7, 30), (40, 8, -40), 66), "sw": ((30, 1.7, -30), (-40, 8, 40), 66),
    "e": ((-30, 1.7, -5), (80, 8, -10), 66), "air": ((-90, 70, 110), (10, 10, -10), 55), "air2": ((120, 90, -120), (-10, 10, 10), 55),
    "w": ((40, 1.7, 5), (-80, 10, 0), 66), "sw2": ((14, 1.7, -22), (-40, 10, 40), 66),
    "z48": ((-6, 1.7, -8), (-14, 12, -31), 55), "z32": ((8, 1.7, -8), (26, 10, -22), 60), "z195": ((-22, 1.7, 12), (-45, 10, 24), 60),
    "z248": ((-36, 1.7, -14), (-50, 8, -30), 60), "z9": ((28, 1.7, 22), (45, 4, 40), 60), "zk": ((-20, 1.7, 6), (-36, 2, 22), 50), "up": ((-8, 1.7, -14), (-15, 30, -38), 80), "tow": ((30, 1.7, -10), (150, 90, 125), 62), "tow2": ((260, 60, 40), (150, 120, 125), 62),
}


def read_hero(path, which="d"):
    f = open(path, "rb").read(); assert f[:4] == b"MCH1"; n = struct.unpack_from("<I", f, 4)[0]; head = json.loads(f[8:8 + n]); base = 8 + n
    blk = {b[0]: b for b in head["blocks"]}
    def get(nm, dt):
        b = blk[nm]; return np.frombuffer(gzip.decompress(f[base + b[1]:base + b[1] + b[2]]), dt)
    out = []
    for e in head["blds"]:
        pre = e["d"] if which == "d" else e["lo"]
        P = get(pre + ".pos", "<f4").reshape(-1, 3); N = get(pre + ".nrm", "<f4").reshape(-1, 3); U = get(pre + ".uv", "<f4").reshape(-1, 2); U2 = get(pre + ".uv2", "<f4").reshape(-1, 2)
        C = get(pre + ".col", "u1").reshape(-1, 4); I = get(pre + ".idx", "<i4").reshape(-1, 3)
        out.append((P, N, U, U2, C, I))
    return head, out


def context(city, kill, R=330):
    """周围的普通楼：占地轮廓拉伸成灰盒子（只有墙 + 屋顶）"""
    P, N, U, U2, C, I = [], [], [], [], [], []; o = 0
    sub = city.bid[1024 - R:1024 + R, 1024 - R:1024 + R]; ids = np.unique(sub); ids = ids[(ids > 0)]
    for b in ids:
        if b in kill: continue
        m = (sub == b).astype(np.uint8); cs, _ = cv2.findContours(m, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
        if not cs: continue
        c = max(cs, key=cv2.contourArea)
        if cv2.contourArea(c) < 6: continue
        c = cv2.approxPolyDP(c, 1.0, True).reshape(-1, 2).astype(float) + .5 - R
        if len(c) < 3: continue
        c = orient(c); r = city.R[b]; y0, y1 = float(r["base"]), float(r["top"]); col = np.array([r["r"], r["g"], r["b"]], float) * .85
        n = len(c)
        for i in range(n):
            a, bb = c[i], c[(i + 1) % n]; d = bb - a; L = np.hypot(*d)
            if L < .1: continue
            nn = np.array([-d[1], 0, d[0]]) / L
            q = [[a[0], y0, a[1]], [bb[0], y0, bb[1]], [bb[0], y1, bb[1]], [a[0], y1, a[1]]]
            P += q; N += [nn] * 4; U += [[0, 0]] * 4; U2 += [[b, 200]] * 4; C += [list(col) + [255]] * 4; I += [[o, o + 2, o + 1], [o, o + 3, o + 2]]; o += 4
        try: T = earclip(c)
        except Exception: T = []
        for t in T:
            q = [[c[k][0], y1, c[k][1]] for k in t]; P += q; N += [[0, 1, 0]] * 3; U += [[0, 0]] * 3; U2 += [[b, 200]] * 3; C += [list(col * .9) + [255]] * 3
            I += [[o, o + 1, o + 2]] if area2(c) < 0 else [[o, o + 2, o + 1]]; o += 3
    return (np.array(P, np.float32), np.array(N, np.float32), np.array(U, np.float32), np.array(U2, np.float32), np.array(C, np.uint8), np.array(I, np.int32))


def ground(city, R=330, step=4):
    """地面：按地类上色的格子（马路深灰、人行道浅灰、绿地）"""
    g = open(DATA + "grid_layers.bin", "rb").read(); sz = struct.unpack_from("<4I", g, 4); o = 20 + sz[0] + sz[1]
    gr = np.frombuffer(gzip.decompress(g[o:o + sz[2]]), np.uint8).reshape(2048, 2048, 4)[:, :, 0]
    xs = np.arange(-R, R + 1, step); X, Z = np.meshgrid(xs, xs); Y = city.t(X, Z)
    nx = len(xs); P = np.stack([X, Y, Z], -1).reshape(-1, 3).astype(np.float32); I = []
    cl = {0: (150, 150, 148), 1: (78, 80, 86), 2: (170, 168, 162), 3: (90, 130, 80), 4: (110, 100, 90), 5: (70, 110, 150), 6: (120, 120, 120)}
    C = []; PP = []; II = []; o = 0
    for j in range(nx - 1):
        for i in range(nx - 1):
            x, z = xs[i] + step / 2, xs[j] + step / 2; k = int(gr[int(z) + 1024, int(x) + 1024]); c = cl.get(k, (120, 120, 120))
            a, b, cc, d = j * nx + i, j * nx + i + 1, (j + 1) * nx + i + 1, (j + 1) * nx + i
            PP += [P[a], P[b], P[cc], P[d]]; C += [list(c) + [255]] * 4; II += [[o, o + 1, o + 2], [o, o + 2, o + 3]]; o += 4
    PP = np.array(PP, np.float32); n = len(PP)
    return (PP, np.tile([[0, 1, 0]], (n, 1)).astype(np.float32), np.zeros((n, 2), np.float32), np.tile([[0, 200]], (n, 1)).astype(np.float32), np.array(C, np.uint8), np.array(II, np.int32))


def boards(rows):
    """大屏占位：city_props 在屏心外 0.2 米画一块 w × h 的屏，这里画成彩色渐变，方便看构图"""
    P, N, U, U2, C, I = [], [], [], [], [], []; o = 0
    for b, x, y, z, nx, nz, w, h, kind, ad in rows:
        n = np.array([nx, 0, nz], float); n /= np.linalg.norm(n); r = np.array([n[2], 0, -n[0]]); c = np.array([x, y, z]) + n * .2
        q = [c - r * w / 2 - [0, h / 2, 0], c + r * w / 2 - [0, h / 2, 0], c + r * w / 2 + [0, h / 2, 0], c - r * w / 2 + [0, h / 2, 0]]
        rng = np.random.RandomState(int(ad)); cc = [list(rng.randint(60, 255, 3)) + [255] for _ in range(4)]
        P += q; N += [n] * 4; U += [[0, 0]] * 4; U2 += [[b, 201]] * 4; C += cc; I += [[o, o + 2, o + 1], [o, o + 3, o + 2]]; o += 4
    return (np.array(P, np.float32), np.array(N, np.float32), np.array(U, np.float32), np.array(U2, np.float32), np.array(C, np.uint8), np.array(I, np.int32))


class Tex:
    def __init__(s):
        s.trim = s.sign = None
        if os.path.exists(TEX + "hr_trim.png"):
            t = cv2.imdecode(np.fromfile(TEX + "hr_trim.png", np.uint8), cv2.IMREAD_UNCHANGED)
            if t.shape[2] == 3: t = np.concatenate([t, np.full(t.shape[:2] + (1,), 255, np.uint8)], 2)
            t = cv2.resize(t, (2048, 2048), interpolation=cv2.INTER_AREA); s.trim = t[:, :, [2, 1, 0, 3]].astype(np.float32) / 255
        if os.path.exists(TEX + "hr_sign.png"):
            t = cv2.imdecode(np.fromfile(TEX + "hr_sign.png", np.uint8), cv2.IMREAD_UNCHANGED)
            if t.shape[2] == 3: t = np.concatenate([t, np.full(t.shape[:2] + (1,), 255, np.uint8)], 2)
            s.sign = t[:, :, [2, 1, 0, 3]].astype(np.float32) / 255   # 全分辨率（招牌字小）

    def sample(s, L, uv):
        out = np.ones((len(L), 4), np.float32)
        tl = L < 16
        if tl.any() and s.trim is not None:
            l = L[tl].astype(int); u = uv[tl]; fu = u[:, 0] - np.floor(u[:, 0]); fv = u[:, 1] - np.floor(u[:, 1])
            px = ((l % 4) * 512 + np.clip(fu * 512, 0, 511)).astype(int); py = ((l // 4) * 512 + np.clip(fv * 512, 0, 511)).astype(int)
            out[tl] = s.trim[py, px]
        sg = (L == 100) | (L == 101)
        if sg.any() and s.sign is not None:
            u = np.clip(uv[sg], 0, .99999); px = (u[:, 0] * s.sign.shape[1]).astype(int); py = (u[:, 1] * s.sign.shape[0]).astype(int); out[sg] = s.sign[py, px]
        return out


def render(meshes, eye, look, fov, tex, night=False, ssaa=1):
    Wr, Hr = W * ssaa, H * ssaa
    eye = np.array(eye, float); look = np.array(look, float); f = look - eye; f /= np.linalg.norm(f); r = np.cross(f, [0, 1, 0]); r /= np.linalg.norm(r); u = np.cross(r, f)
    fy = 1 / math.tan(math.radians(fov) / 2); fx = fy * Hr / Wr; near = .3
    zb = np.full((Hr, Wr), np.inf, np.float32); tid = np.full((Hr, Wr), -1, np.int64); b1 = np.zeros((Hr, Wr), np.float32); b2 = np.zeros((Hr, Wr), np.float32)
    allP, allN, allU, allL, allC, allT = [], [], [], [], [], []; o = 0
    for P, N, U, U2, C, I in meshes:
        allP.append(P); allN.append(N); allU.append(U); allL.append(U2[:, 1]); allC.append(C); allT.append(I + o); o += len(P)
    P = np.concatenate(allP).astype(np.float64); Nn = np.concatenate(allN); Uv = np.concatenate(allU); Ly = np.concatenate(allL); Cc = np.concatenate(allC).astype(np.float32) / 255; T = np.concatenate(allT)
    V = P - eye; cz = V @ f; cx = V @ r; cy = V @ u
    sx = (cx / np.maximum(cz, 1e-6) * fx * .5 + .5) * Wr; sy = (.5 - cy / np.maximum(cz, 1e-6) * fy * .5) * Hr
    # 剔除：都在近平面后 / 屏外
    z3 = cz[T]; keep = (z3 > near).all(1)
    x3, y3 = sx[T], sy[T]
    keep &= ~((x3 < 0).all(1) | (x3 >= Wr).all(1) | (y3 < 0).all(1) | (y3 >= Hr).all(1))
    area = (x3[:, 1] - x3[:, 0]) * (y3[:, 2] - y3[:, 0]) - (x3[:, 2] - x3[:, 0]) * (y3[:, 1] - y3[:, 0])
    front = area > 0                 # 屏幕 y 向下：面积 > 0 = 看上去顺时针 = Godot 正面
    keep &= front
    idx = np.nonzero(keep)[0]; t0 = time.time()
    for k in idx:
        xs, ys, zs = x3[k], y3[k], z3[k]
        x0, x1 = max(int(xs.min()), 0), min(int(xs.max()) + 1, Wr - 1); y0, y1 = max(int(ys.min()), 0), min(int(ys.max()) + 1, Hr - 1)
        if x1 < x0 or y1 < y0: continue
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + .5, np.arange(y0, y1 + 1) + .5)
        A = area[k]; w0 = ((xs[1] - gx) * (ys[2] - gy) - (xs[2] - gx) * (ys[1] - gy)) / A; w1 = ((xs[2] - gx) * (ys[0] - gy) - (xs[0] - gx) * (ys[2] - gy)) / A; w2 = 1 - w0 - w1
        m = (w0 >= -1e-6) & (w1 >= -1e-6) & (w2 >= -1e-6)
        if not m.any(): continue
        iz = w0 / zs[0] + w1 / zs[1] + w2 / zs[2]; z = 1 / iz
        sub = zb[y0:y1 + 1, x0:x1 + 1]; m &= z < sub
        if not m.any(): continue
        sub[m] = z[m]; tid[y0:y1 + 1, x0:x1 + 1][m] = k
        p1 = w1 / zs[1] * z; p2 = w2 / zs[2] * z; b1[y0:y1 + 1, x0:x1 + 1][m] = p1[m]; b2[y0:y1 + 1, x0:x1 + 1][m] = p2[m]
    # 着色
    sky_t = np.linspace(0, 1, Hr)[:, None, None]
    img = (np.array([.62, .75, .92]) * (1 - sky_t) + np.array([.86, .88, .9]) * sky_t).repeat(Wr, 1) if not night else (np.array([.04, .05, .1]) * (1 - sky_t) + np.array([.12, .1, .14]) * sky_t).repeat(Wr, 1)
    hit = tid >= 0; k = tid[hit]; tri = T[k]; a1 = b1[hit][:, None]; a2 = b2[hit][:, None]; a0 = 1 - a1 - a2
    uv = Uv[tri[:, 0]] * a0 + Uv[tri[:, 1]] * a1 + Uv[tri[:, 2]] * a2; L = Ly[tri[:, 0]]
    col = Cc[tri[:, 0]] * a0 + Cc[tri[:, 1]] * a1 + Cc[tri[:, 2]] * a2; nrm = Nn[tri[:, 0]]
    t = tex.sample(L, uv); alb = t[:, :3] * col[:, :3] * col[:, 3:4]
    sun = np.array([.45, .75, .35]); sun /= np.linalg.norm(sun)
    lam = np.clip(nrm @ sun, 0, 1)[:, None]; sh = (.55 + .45 * lam) if not night else (.18 + .1 * lam)
    c = alb * sh
    if night:
        glow = np.isin(L, [100, 201]) | ((L >= 6) & (L <= 10) & (t[:, 3] > .5) & (np.random.RandomState(0).rand(len(L)) < .0))
        c = np.where(glow[:, None], alb * 1.1, c); shop = (L == 10)
        c = np.where(shop[:, None], alb * .9, c)
    else:
        c = np.where((L == 201)[:, None], alb, c)
    dist = zb[hit][:, None]; fog = np.clip((dist - 150) / 900, 0, .6); fc = np.array([.8, .84, .9]) if not night else np.array([.08, .08, .12])
    c = c * (1 - fog) + fc * fog
    img[hit] = np.clip(c, 0, 1)
    out = (img[:, :, ::-1] * 255).astype(np.uint8)
    if ssaa > 1: out = cv2.resize(out, (W, H), interpolation=cv2.INTER_AREA)
    return out, len(idx), time.time() - t0


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]; lo = "--lo" in sys.argv; night = "--night" in sys.argv
    views = args or ["n", "ne", "sw", "e", "air"]
    head, hm = read_hero(DATA + "hero.bin", "l" if lo else "d"); city = City(); kill = set(head["kill_bids"])
    meshes = hm + [context(city, kill), ground(city), boards(head["boards"])]; tex = Tex()
    for v in views:
        eye, look, fov = VIEWS[v]; img, n, dt = render(meshes, eye, look, fov, tex, night, ssaa=1)
        p = ROOT + "/_shots/preview/hr_bake_%s%s%s.jpg" % (v, "_lo" if lo else "", "_night" if night else ""); cv2.imencode(".jpg", img, [cv2.IMWRITE_JPEG_QUALITY, 90])[1].tofile(p)
        print(v, "三角", n, "%.1fs" % dt, p)
