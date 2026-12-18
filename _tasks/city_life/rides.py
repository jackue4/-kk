"""CL-02 · 帅车和飞机。两类：
   ① 迷你资源库挑的 5 件（小汽车、狂野四驱、喵萌敞篷车、幻-猩红战机、云野漫游热气球）：静态网格 + 一张小图集 cl_rides.webp（1024²，跑车另出三种换色），远档由 rides_lod.gd 减面；
   ② 原创造型：双门轿跑、宽体赛车、大翅膀改装车；客机、拉横幅的双翼机、直升机。车头 / 机头都朝 +z。
   python _tasks/city_life/rides.py  →  _base/rides.pkl、rides_in.bin；再跑 folk_lod.gd -- rides 出远档；bake_life.py 打包"""
import sys, json, struct, pickle, colorsys
import wheels, things
from wheels import *
OUT = H_.replace("\\", "/") + "/../../"; B = "05_生物动画"
# 库里的车头朝 -z，转半圈
# 名字: (资源名前缀, 尺寸 米, 按哪个轴量, 转多少, 近 / 远三角, 换色)
LIBR = {"r_super": ("小汽车0级", 4.7, 2, pi, 3800, 1500, [None, (.955, 1.25), (.50, 1.1), (.60, 1.2)]), "r_jeep": ("狂野四驱", 4.2, 2, pi, 4200, 3200, [None]), "r_cat": ("喵萌敞篷车", 3.7, 2, pi, 2600, 1500, [None, (.93, .8)]),
        "a_jet": ("幻-猩红战机", 13.0, 0, pi, 3132, 700, [None]), "a_balloon": ("云野漫游", 24.0, 1, 0, 3600, 1000, [None, (.55, .9)])}


def hue(im, h, s):
    """把画里有颜色的地方换成这个色相（灰的、黑的不动）"""
    a = np.asarray(im.convert("RGB"), float) / 255; mx, mn = a.max(2), a.min(2); sat = (mx - mn) / np.maximum(mx, 1e-6); o = np.array(colorsys.hsv_to_rgb(h, 1, 1)); S = np.clip(sat * s, 0, 1)[..., None]; b = mx[..., None] * (1 - S + S * o); k = np.clip((sat - .16) / .12, 0, 1)[..., None]; from PIL import Image; return Image.fromarray((np.clip(a * (1 - k) + b * k, 0, 1) * 255).astype(np.uint8))


def library():
    import folk; from PIL import Image
    S = 1024; sheet = Image.new("RGB", (S, S), (255, 255, 255)); out = {}; head = {}; blob = b""; x = y = 0
    for nm, (pre, size, ax, yaw, near, far, cols) in LIBR.items():
        js, bl, m, bones, imgs = folk.build(B, pre); T, _ = folk.tracks(js, bl, folk.IDLE); M = folk.mats(js, T, 0, bones); p = folk.skin(m, M); n = np.einsum("nij,nj->ni", M[m["j"][:, 0]][:, :3, :3], m["n"]); n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-9; i = m["i"]
        c, s = np.cos(yaw), np.sin(yaw); R_ = np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]]); p, n = p @ R_.T, n @ R_.T; lo, hi = p[np.unique(i)].min(0), p[np.unique(i)].max(0); k = size / (hi - lo)[ax]; p = (p - [(lo[0] + hi[0]) / 2, lo[1] if nm[0] == "r" else (lo[1] + hi[1]) / 2, (lo[2] + hi[2]) / 2]) * k
        cell = 512 if max(v.width for v in imgs.values()) > 300 else 256; U = np.zeros_like(m["uv"]); off = []
        if x + cell > S: x, y = 0, y + row
        row = cell
        for q, cv_ in enumerate(cols):
            if x + cell > S: x, y = 0, y + row
            big = int(np.bincount(m["t"][m["t"] >= 0]).argmax())
            for t in np.unique(m["t"]):
                im = imgs[None if t < 0 else int(t)].convert("RGB"); im = im if cv_ is None else hue(im, *cv_); w = cell - 8; w = w if t == big else 0
                if w: sheet.paste(Image.fromarray(np.pad(np.array(im.resize((w, w), Image.LANCZOS)), ((4, 4), (4, 4), (0, 0)), mode="edge")), (x, y))
                if q == 0 and w: sel = m["t"] == t; a = np.clip(m["uv"][sel] - np.floor(m["uv"][sel].min(0)), 0, 1); U[sel] = (np.array([x + 4, y + 4]) + a * w) / S
                if q == 0 and not w: i = i[m["t"][i[:, 0]] != t]      # 小汽车的第二张贴图是尾焰片，不要
            off.append([x / S, y / S]); x += cell
        key = np.c_[np.round(p * 500), np.round(n * 24), np.round(U * 2048)].astype(int); _, a, inv = np.unique(key, axis=0, return_index=True, return_inverse=True); i = inv.ravel()[i]; i = i[(i[:, 0] != i[:, 1]) & (i[:, 1] != i[:, 2]) & (i[:, 0] != i[:, 2])]; u, inv = np.unique(i, return_inverse=True); a = a[u]; i = inv.reshape(-1, 3)
        out[nm] = {"p": p[a], "n": n[a], "u": U[a], "i": i, "off": [[v[0] - off[0][0], v[1] - off[0][1]] for v in off]}; head[nm] = [len(blob), len(a), i.size, [near, far]]; blob += b"".join(v.astype("<f4").tobytes() for v in (p[a], n[a], U[a])) + i.astype("<i4").tobytes(); print(nm, len(i), "三角", p[a].min(0).round(2), p[a].max(0).round(2), "格", off)
    print("图集用到", y + row); H2 = 1024; sheet.save(OUT + "content/map_shibuya/textures/cl_rides.webp", quality=92, method=6); sheet.save(OUT + "_shots/preview/_cl_rides.jpg"); pickle.dump(out, open(H_ + "/_base/rides.pkl", "wb"), 4); h = json.dumps(head).encode(); open(H_ + "/_base/rides_in.bin", "wb").write(struct.pack("<I", len(h)) + h + blob)


def rim(g, c, r, w, col):
    """跑车轮子：厚胎 + 五辐亮轮毂"""
    c = np.asarray(c, float); s = np.sign(c[0]); a = np.arange(17) * 2 * pi / 16; q = np.stack([0 * a, np.sin(a), np.cos(a)], 1); o = X * s * w / 2; A, D = c + o + q * r, c - o + q * r; g.raw([A[:-1], A[1:], D[1:], D[:-1]], [q[:-1], q[1:], q[1:], q[:-1]], [np.broadcast_to(INK, (16, 4))] * 4)
    f = c + o
    for k in range(0, 16, 2): g.slab(f, f + q[k] * r, f + q[k + 1] * r, f + q[k + 2] * r, FLAT, INK, n=X * s)
    f = f + X * s * .012
    for k in range(5): t = k * 2 * pi / 5; d = V(0, np.sin(t), np.cos(t)); e = V(0, np.cos(t), -np.sin(t)); g.slab(f - e * .05, f + e * .05, f + d * r * .70 + e * .085, f + d * r * .70 - e * .085, FLAT, col, n=X * s)
    for k in range(16): g.slab(f + q[k] * r * .66, f + q[k + 1] * r * .66, f + q[k + 1] * r * .76, f + q[k] * r * .76, FLAT, dim(col, 1.1), n=X * s)


def sport(P, W, tw, belt, wz, wr, rc, stripe=None, wing=0.0, lamp=.62, zf=2.2, zb=-2.2):
    old = wheels.wheel; wheels.wheel = lambda g, c, r, w: rim(g, (c[0] + np.sign(c[0]) * .06, c[1], c[2]), r, .26, rc)
    try: g = body(P, W, tw, belt, C(.98, .98, .98), wz, wr)
    finally: wheels.wheel = old
    W1 = C(.98, .98, .98)
    for s in (1, -1):
        g.box((s * W * .34, lamp, zf - .10), (.46, .07, .16), 0, FLAT, LAMP); g.box((s * W * .40, .30, zf - .03), (.24, .20, .08), 0, FLAT, INK)      # 细长大灯 + 进气口
        for z in wz: g.box((s * (W / 2 + .02), wr * 1.1, z), (.10, wr * 1.05, wr * 2.35), 0, TINT, dim(W1, .92), W1)      # 宽体轮眉
        g.box((s * (W / 2 + .03), .20, 0), (.12, .10, wz[1] - wz[0] - .9), 0, FLAT, INK); g.box((s * .42, .22, zb - .02), (.16, .13, .14), 0, FLAT, C(.80, .83, .88))      # 侧裙、排气
    g.box((0, lamp + .06, zb - .02), (W * .84, .07, .06), 0, FLAT, TAIL); g.box((0, .22, zb), (W * .80, .22, .12), 0, FLAT, INK); g.box((0, .18, zf), (W * .92, .06, .34), 0, FLAT, INK); g.box((0, .16, 0), (W * .84, .12, zf - zb - .3), 0, FLAT, INK)
    g.box((0, .40, zf - .015), (W * .34, .13, .05), 0, FLAT, INK); g.box((0, .60, zf - .03), (.16, .06, .07), 0, FLAT, C(.96, .80, .40))      # 中间的进气口、车标
    (z0, y0), (z1, y1) = [(a, b) for a, b in zip(P[:-1], P[1:]) if b[0] > .8 and b[0] - a[0] > .8][-1]; n = V(0, z1 - z0, -(y1 - y0)); n = n / np.linalg.norm(n); at = lambda x, t: V(x, y0 + (y1 - y0) * t, z0 + (z1 - z0) * t) + n * .014      # 引擎盖
    for s in (1, -1):
        g.slab(at(s * .42, .30), at(s * .66, .24), at(s * .66, .50), at(s * .42, .56), FLAT, INK, n=n); g.slab(at(s * .70, .06), at(s * .73, .06), at(s * .62, .96), at(s * .59, .96), FLAT, C(.60, .60, .64), n=n)      # 散热口、棱线
        x = s * (W / 2 + .006)
        for z in (.62, -.46): g.slab(V(x, .34, z), V(x, .34, z - .025), V(x, belt - .05, z - .025), V(x, belt - .05, z), FLAT, dim(W1, .35), n=X * s)      # 车门缝
        g.slab(V(x, .34, wz[0] + .5), V(x, .34, wz[1] - .5), V(x, .44, wz[1] - .5), V(x, .44, wz[0] + .5), TINT, dim(W1, .70), n=X * s); g.slab(V(x, belt - .16, -.20), V(x, belt - .16, -.40), V(x, belt - .12, -.40), V(x, belt - .12, -.20), FLAT, INK, n=X * s)      # 下半截深一档、门把手
        g.slab(V(x, .50, wz[0] + .50), V(x, .50, wz[0] + .82), V(x, belt - .10, wz[0] + .70), V(x, belt - .10, wz[0] + .50), FLAT, INK, n=X * s)      # 后轮前面的侧进气
    if stripe is not None:      # 从车头拉到车尾的双条纹
        for (z0, y0), (z1, y1) in zip(P[1:-1], P[2:]):
            if abs(y1 - y0) > .3 and abs(z1 - z0) < .5 and min(y0, y1) < .5: continue
            for s in (-.20, .20): n = V(0, z1 - z0, -(y1 - y0)); n = n / np.linalg.norm(n); g.slab(V(s - .11, y0, z0) + n * .012, V(s + .11, y0, z0) + n * .012, V(s + .11, y1, z1) + n * .012, V(s - .11, y1, z1) + n * .012, FLAT, stripe, n=n)
    if wing: g.box((0, belt + wing, zb + .22), (W * .98, .05, .42), 0, FLAT, INK); [g.box((s * W * .30, belt - .1, zb + .26), (.06, wing + .1, .20), 0, FLAT, INK) for s in (1, -1)]; [g.box((s * W * .49, belt + wing - .10, zb + .22), (.04, .24, .46), 0, TINT, W1) for s in (1, -1)]
    return g


def cars():
    o = {}; GOLD, SIL = C(.96, .80, .40), C(.88, .90, .94)
    o["c_gt"] = sport([(-2.16, .26), (-2.22, .80), (-1.75, .90), (-.95, 1.24), (.10, 1.24), (.98, .82), (2.10, .62), (2.20, .26)], 1.86, 1.28, .84, (-1.36, 1.40), .36, SIL, None, 0, .56)      # 双门轿跑
    o["c_race"] = sport([(-2.14, .24), (-2.18, .84), (-1.20, .92), (-.70, 1.12), (.30, 1.12), (1.20, .76), (2.22, .46), (2.30, .22)], 1.98, 1.14, .78, (-1.32, 1.46), .37, GOLD, C(.97, .97, .98), .46, .44, 2.3, -2.16)      # 中置宽体 + 尾翼 + 双条纹
    o["c_tune"] = sport([(-1.98, .28), (-2.02, .92), (-1.72, 1.00), (-1.30, 1.40), (.18, 1.40), (.86, .96), (1.94, .80), (2.02, .28)], 1.80, 1.36, .96, (-1.24, 1.26), .34, GOLD, None, .52, .64, 2.0, -2.02); g = o["c_tune"]      # 掀背改装车
    for s in (1, -1):
        for k in range(3): g.slab(V(s * .915, .42 + .10 * k, -1.5 + .7 * k), V(s * .915, .42 + .10 * k, .9 + .3 * k), V(s * .915, .50 + .10 * k, 1.1 + .3 * k), V(s * .915, .50 + .10 * k, -1.2 + .7 * k), FLAT, (C(.98, .42, .48), C(1, .80, .34), C(.30, .74, .84))[k], n=X * s)      # 侧面三色拉花
    return o


def tube(g, rows, seg, col):
    """沿 z 的机身：rows = [(z, 半宽, 半高, 中心 y)]，col(角度, z) = 颜色"""
    a = np.arange(seg + 1) * 2 * pi / seg
    for (z0, w0, h0, y0), (z1, w1, h1, y1) in zip(rows[:-1], rows[1:]):
        A = np.stack([np.cos(a) * w0, np.sin(a) * h0 + y0, 0 * a + z0], 1); D = np.stack([np.cos(a) * w1, np.sin(a) * h1 + y1, 0 * a + z1], 1); sl = -(max(w1, h1) - max(w0, h0)) / max(z1 - z0, .01); q = np.stack([np.cos(a), np.sin(a), 0 * a + sl], 1); q /= np.linalg.norm(q, axis=1)[:, None]; cc = np.array([col((a[k] + a[k + 1]) / 2, (z0 + z1) / 2) for k in range(seg)]); g.raw([A[:-1], A[1:], D[1:], D[:-1]], [q[:-1], q[1:], q[1:], q[:-1]], [cc] * 4)


def fin(g, a, b, c, d, t, col, col2=None, up=Y):
    """薄翼：a b 翼根前后、c d 翼尖后前，上下两面 + 前后缘"""
    a, b, c, d = (np.asarray(v, float) for v in (a, b, c, d)); u = np.asarray(up, float) * t / 2; g.slab(a + u, b + u, c + u * .5, d + u * .5, FLAT, col, n=up); g.slab(a - u, b - u, c - u * .5, d - u * .5, FLAT, col if col2 is None else col2, n=-np.asarray(up, float)); g.slab(a - u, a + u, d + u * .5, d - u * .5, FLAT, col); g.slab(b - u, b + u, c + u * .5, c - u * .5, FLAT, col)


def liner(acc, acc2):
    """客机，39 米长（原创涂装：白机身 + 彩色腰线和尾翼）"""
    g = G(); W1, GR = C(.98, .98, .99), C(.84, .87, .92); c = lambda a, z: (acc2 if np.sin(a) > -.35 and z < -13.5 else (C(.30, .38, .50, .25) if .16 < np.sin(a) < .42 and -13 < z < 15 else (acc if -.28 < np.sin(a) <= .16 else (W1 if np.sin(a) > 0 else GR))))
    tube(g, [(-20, .35, .35, 1.3), (-16, 1.1, 1.2, .85), (-11, 1.9, 1.95, .1), (-4, 2.05, 2.1, 0), (4, 2.05, 2.1, 0), (11, 2.05, 2.1, 0), (15.5, 1.85, 1.9, -.05), (18, 1.25, 1.25, -.25), (19.4, .45, .45, -.45)], 20, c)
    g.slab(V(-1.0, .75, 17.15), V(1.0, .75, 17.15), V(.85, 1.15, 16.2), V(-.85, 1.15, 16.2), FLAT, C(.24, .32, .44), n=V(0, 1, 1))
    for s in (1, -1):
        fin(g, (s * 1.7, -.8, 5.5), (s * 1.7, -.8, -2.5), (s * 17.5, .5, -7.6), (s * 17.5, .5, -5.4), .55, GR, dim(GR, .86)); fin(g, (s * 17.4, .5, -5.4), (s * 17.4, .5, -7.6), (s * 17.9, 2.2, -8.6), (s * 17.9, 2.2, -7.4), .18, acc, up=X); fin(g, (s * .9, 1.2, -15), (s * .9, 1.2, -18.4), (s * 6.4, 1.6, -19.6), (s * 6.4, 1.6, -18.2), .28, GR)
        e = G(); tube(e, [(-2.1, .55, .55, 0), (0, 1.0, 1.0, 0), (2.0, 1.08, 1.08, 0), (2.3, .98, .98, 0)], 14, lambda a, z: acc if z > 1 else W1); tube(e, [(2.3, .98, .98, 0), (1.6, .8, .8, 0), (1.55, .02, .02, 0)], 14, lambda a, z: INK); g.add(e, (s * 6.2, -1.9, 2.6))
    fin(g, (0, 1.6, -12.5), (0, 1.4, -18.6), (0, 8.2, -20.6), (0, 8.2, -17.8), .4, acc2, up=X); fin(g, (0, 4.4, -15.7), (0, 4.2, -19.4), (0, 5.8, -19.8), (0, 5.8, -16.4), .46, W1, up=X); g.box((0, 2.1, 1), (.3, .25, .3), 0, FLAT, C(1, .25, .22, .95)); return g


def planes():
    o = {"a_liner": liner(C(.26, .70, .72), C(.16, .50, .62)), "a_liner2": liner(C(.98, .56, .62), C(.92, .34, .46))}; W1, RD = C(.99, .97, .92), C(.94, .36, .34)
    g = G(); tube(g, [(-4.4, .12, .16, .25), (-2.6, .36, .45, .1), (0, .62, .72, 0), (2.0, .66, .72, 0), (2.9, .60, .62, 0), (3.1, .25, .25, 0)], 12, lambda a, z: RD if z > 1.9 or np.sin(a) < -.2 else W1)      # 双翼机，拖着横幅
    for y, w in ((1.45, 5.2), (-.35, 4.7)): g.box((0, y, .9), (w * 2, .14, 1.5), 0, FLAT, RD, RD, bottom=True); [g.box((s * w * .86, y + .002, .9), (w * .18, .15, 1.52), 0, FLAT, W1, bottom=True) for s in (1, -1)]
    for s in (1, -1): [g.beam(V(s * 3.4, -.3, z), V(s * 3.4, 1.5, z), .08, .08, FLAT, W1) for z in (.4, 1.4)]; g.beam(V(s * .4, .5, .9), V(s * .5, 1.5, .9), .07, .07, FLAT, INK); rim(g, (s * .8, -1.25, 1.5), .36, .18, C(.88, .90, .94)); g.beam(V(s * .4, -.5, 1.4), V(s * .8, -1.2, 1.5), .1, .1, FLAT, INK); fin(g, (s * .1, .3, -3.2), (s * .1, .3, -4.3), (s * 1.7, .3, -4.4), (s * 1.7, .3, -3.6), .1, RD)
    fin(g, (0, .4, -3.2), (0, .3, -4.4), (0, 1.9, -4.7), (0, 1.9, -4.0), .12, RD, up=X); things.disc(g, (0, 0, 3.2), 1.35, Z, C(.80, .82, .86), 14); g.box((0, .62, -.2), (.6, .34, .5), 0, FLAT, GL); g.beam(V(0, 0, -4.4), V(0, 0, -9), .05, .05, FLAT, INK)
    for k, nm in enumerate(("p4", "p0", "p5", "p1", "p3")):      # 横幅：五张亮色海报连成一条，上下粉边
        for q in (1, -1): z0 = -9 - 3.7 * (k if q > 0 else k + 1); tag(g, (.03 * q, -1.95, z0), V(0, 0, -q), 3.7, 3.9, V(q, 0, 0), nm, C(1, 1, 1, .15), hh=.76)
    for y in (-2.2, 1.95): g.box((0, y, -18.25), (.08, .25, 18.6), 0, FLAT, C(1, .45, .56), bottom=True)
    o["a_prop"] = g; g = G(); TE = C(.20, .56, .70)      # 直升机
    tube(g, [(-1.9, .3, .4, .5), (-1.2, .95, 1.0, .25), (.4, 1.15, 1.25, 0), (1.6, 1.05, 1.1, -.05), (2.5, .6, .62, -.25), (2.8, .1, .1, -.35)], 14, lambda a, z: GL if z > .9 and np.sin(a) > -.1 else (W1 if np.sin(a) > -.3 else TE)); tube(g, [(-6.2, .14, .16, .95), (-1.6, .32, .42, .55)], 8, lambda a, z: TE if z < -4 else W1); fin(g, (0, .9, -5.5), (0, .8, -6.3), (0, 2.4, -6.9), (0, 2.4, -6.3), .14, TE, up=X); g.prism((0, 1.2, 0), 8, .22, .16, .55, FLAT, INK)
    for s in (1, -1): g.beam(V(s * .95, -1.65, -1.5), V(s * .95, -1.65, 1.9), .10, .10, FLAT, INK); [g.beam(V(s * .6, -.9, z), V(s * .95, -1.65, z), .08, .08, FLAT, INK) for z in (-.6, 1.0)]
    g.box((0, -1.2, .6), (.2, .16, .2), 0, FLAT, C(1, .25, .22, .95)); o["a_heli"] = g; g = G()
    for k in range(2): t = k * pi / 2 + .4; d = V(np.cos(t), 0, np.sin(t)); g.beam(V(0, 1.75, 0) - d * 5.4, V(0, 1.75, 0) + d * 5.4, .34, .05, FLAT, C(.34, .38, .46))
    o["a_rotor"] = g; return o


if __name__ == "__main__":
    library()
    for k, g in list(cars().items()) + list(planes().items()): print(k, len(g.weld()[5]) // 3)
