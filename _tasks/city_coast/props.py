"""CO-01 · 摆很多份的东西（原点在脚下、正面朝 +z）：房子、树、灯杆、道口件、车、列车车厢。全部原创造型。"""
import numpy as np
from geo import *
from scene import WHITE, NAVY, TEAL, GREEN, CREAM, RED, DARK, GREY, STEEL, YEL, WOODC

S_, N_, E_, W_ = (V(1, 0, 0), V(0, 0, 1)), (V(-1, 0, 0), V(0, 0, -1)), (V(0, 0, -1), V(1, 0, 0)), (V(0, 0, 1), V(-1, 0, 0))      # (右方向, 法线)


def window(g, o, u, n, w, h, lay=WIN_HOME, frame=WHITE, sill=True):
    g.pane(o + n * .04, u, w, h, n, lay, C(1, 1, 1, .12)); 
    if sill: g.box(o + u * w / 2 - V(0, .12, 0) + n * .10, (w + .24 if abs(u[0]) > .5 else .22, .12, .22 if abs(u[0]) > .5 else w + .24), 0, FLAT, frame)


def house(seed, w, d, fl, wall, roof, wl=STUCCO, hip=False, shop=None, balcony=True):
    g = G(); r = np.random.default_rng(seed); h = 2.9 * fl + .4; fr = C(.95, .95, .95); x, z = w / 2, d / 2
    g.box((0, -3.2, 0), (w + .3, 3.55, d + .3), 0, STONE, C(.80, .80, .86), C(.92, .92, .95)); g.box((0, .35, 0), (w, h - .35, d), 0, wl, dim(wall, .93), wall)
    g.box((0, .35 + 2.75, 0), (w + .1, .16, d + .1), 0, FLAT, dim(wall, .82))
    faces = [(V(-x, 0, z), *S_, w), (V(x, 0, -z), *N_, w), (V(x, 0, z), *E_, d), (V(-x, 0, -z), *W_, d)]
    for fi, (o, u, n, ln) in enumerate(faces):
        for f in range(fl):
            y = .35 + 2.9 * f
            if fi == 0 and f == 0:
                if shop is not None:
                    g.pane(o + u * .4 + V(0, .4, 0) + n * .05, u, ln - .8, 2.3, n, shop[0], C(1, 1, 1, .25), round((ln - .8) / 2.6)); aw = shop[1]
                    k = int((ln - .4) / .6); e = (ln - .4) / k
                    for i in range(k): a = o + u * (.2 + e * i) + V(0, 3.15, 0); c = aw if i % 2 else WHITE; g.slab(a, a + u * e, a + u * e + n * 1.35 - V(0, .55, 0), a + n * 1.35 - V(0, .55, 0), FLAT, c, n=V(0, 1, 0) + n); g.slab(a + n * 1.35 - V(0, .8, 0), a + u * e + n * 1.35 - V(0, .8, 0), a + u * e + n * 1.35 - V(0, .55, 0), a + n * 1.35 - V(0, .55, 0), FLAT, dim(c, .95), n=n)
                    g.sign(o + u * (ln / 2 - 1.9) + V(0, 3.25, 0) + n * .12, u, 3.8, .95, n, 3 if shop[2] >= 100 else 1, shop[2] % 100, C(1, 1, 1, .12)); continue
                dx = ln * .24; g.box(o + u * dx + V(0, .0, 0) + n * .5, (1.9, .34, 1.1), 0, FLAT, C(.86, .86, .88)); g.face(o + u * (dx - .5) + V(0, .36, 0) + n * .05, u, 1.0, 2.1, n, WOOD, C(.62, .40, .30)); g.box(o + u * dx + V(0, 2.65, 0) + n * .55, (2.2, .12, 1.2), 0, FLAT, roof, bottom=True); window(g, o + u * (ln * .58) + V(0, y + .75, 0), u, n, min(2.4, ln * .3), 1.45); continue
            k = max(1, int(ln // 3.4))
            for i in range(k):
                if fi and r.random() < .3: continue
                ww = 1.7; window(g, o + u * (ln * (i + .5) / k - ww / 2) + V(0, y + .85, 0), u, n, ww, 1.35)
        if fi == 0 and balcony and fl > 1:
            b = .35 + 2.9; g.box(o + u * ln / 2 + V(0, b - .05, 0) + n * .6, (ln * .86, .14, 1.2), 0, FLAT, C(.92, .92, .93), bottom=True); g.box(o + u * ln / 2 + V(0, b + .09, 0) + n * 1.16, (ln * .86, .9, .08), 0, FLAT, dim(wall, 1.0) if seed % 2 else C(.96, .97, .98))
            for e in (-.43, .43): g.box(o + u * ln * (.5 + e) + V(0, b + .09, 0) + n * .6, (.08, .9, 1.2), 0, FLAT, dim(wall, .96))
    g.box((x + .28, .4, -z * .3), (.45, .6, .8), 0, FLAT, C(.93, .94, .95))      # 空调外机
    ov = .7; t = h; rise = (d / 2 + ov) * .5; X, Z = x + ov, z + ov; dk = dim(roof, .8)
    if hip:
        rx = max(X - Z, .6); a, b, c, e = V(-X, t, Z), V(X, t, Z), V(X, t, -Z), V(-X, t, -Z); p, q = V(-rx, t + rise, 0), V(rx, t + rise, 0)
        g.slab(a, b, q, p, KAWARA, roof, n=V(0, 1, 1)); g.slab(c, e, p, q, KAWARA, roof, n=V(0, 1, -1)); g.slab(b, c, q, q, KAWARA, dim(roof, .95), n=V(1, 1, 0)); g.slab(e, a, p, p, KAWARA, dim(roof, .95), n=V(-1, 1, 0)); g.beam(p + V(0, .1, 0), q + V(0, .1, 0), .4, .35, FLAT, dk)
    else:
        for sg in (1, -1): g.slab(V(-X, t, Z * sg), V(X, t, Z * sg), V(X, t + rise, 0), V(-X, t + rise, 0), KAWARA, roof, n=V(0, 1, sg)); g.beam(V(-X, t - .04, Z * sg), V(X, t - .04, Z * sg), .16, .22, FLAT, C(.94, .94, .95))
        for sg in (1, -1): g.slab(V(x * sg, t, z), V(x * sg, t, -z), V(x * sg, t + z * .5 + .33, 0), V(x * sg, t + z * .5 + .33, 0), wl, wall, n=V(sg, 0, 0)); [g.beam(V(X * sg, t, Z * e), V(X * sg, t + rise, 0), .2, .26, FLAT, C(.94, .94, .95)) for e in (1, -1)]
        g.beam(V(-X, t + rise + .1, 0), V(X, t + rise + .1, 0), .42, .34, FLAT, dk)
    g.slab(V(-X, t - .02, Z), V(X, t - .02, Z), V(X, t - .02, -Z), V(-X, t - .02, -Z), FLAT, C(.82, .82, .86), n=V(0, -1, 0))
    if seed % 3 == 0: g.beam(V(-x * .5, t + rise, 0), V(-x * .5, t + rise + 2.4, 0), .06, .06, FLAT, DARK); [g.beam(V(-x * .5 - .7, t + rise + y, 0), V(-x * .5 + .7, t + rise + y, 0), .04, .04, FLAT, DARK) for y in (1.7, 2.05, 2.35)]
    return g


PALS = {"sakura": (C(.93, .56, .70), C(1.0, .86, .91), C(.42, .31, .33)), "green": (C(.20, .54, .34), C(.62, .84, .38), C(.46, .36, .30)), "pine": (C(.12, .42, .38), C(.38, .68, .44), C(.40, .31, .28))}


def canopy_tree(seed, kind, lod=0, h=1.0):
    g = G(); r = np.random.default_rng(seed); lo, hi, tr = PALS[kind]
    if kind == "pine":
        g.prism((0, -.4, 0), 6, .26, .10, 6.2, FLAT, dim(tr, .8), tr, False)
        for i in range(10):
            y = 1.15 + i * .62; rr = 1.85 - i * .175; k = max(4, 9 - i)
            for j in range(k): a = j * 6.283 / k + i * .9 + r.uniform(-.15, .15); t = i / 9 * .6 + .15 + r.uniform(0, .15); c = lo * (1 - t) + hi * t; g.card((np.cos(a) * rr * .62, y + r.uniform(-.1, .25), np.sin(a) * rr * .62), (1.65 - i * .10) * r.uniform(.85, 1.15), 4, (np.cos(a), .7, np.sin(a)), dim(c, .80), dim(c, 1.08))
        g.card((0, 7.3, 0), 1.3, 4, (0, 1, 0), hi * .9, hi); return g
    g.prism((0, -.4, 0), 6 if lod == 0 else 4, .30, .17, 3.0 * h, FLAT, dim(tr, .8), tr, False)
    if lod == 0:
        for i in range(4): a = i * 1.57 + r.uniform(-.4, .4); g.beam(V(0, 2.3 * h, 0), V(np.cos(a) * 1.5, 4.0 * h + r.uniform(-.2, .5), np.sin(a) * 1.5), .15, .15, FLAT, tr)
    cells = (2, 3) if kind == "sakura" else (0, 1); R = (2.75, 1.85, 2.75) if kind == "sakura" else (2.35, 2.15, 2.35); c = V(0, 4.7 * h, 0)
    if lod: g.crown(c, np.array(R) * .72, 11, 3.0, cells, lo, hi, r, -.55, .7); return g
    g.crown(c, R, 34, 1.95, cells, lo, hi, r, -.75); q = r.uniform(0, 6.28); g.crown(c + V(np.cos(q) * 1.5, .75, np.sin(q) * 1.5), (1.4, 1.1, 1.4), 12, 1.6, cells, lo, hi, r, -.3); g.crown(c + V(-np.cos(q) * 1.7, -.35, -np.sin(q) * 1.7), (1.3, .95, 1.3), 10, 1.5, cells, lo, hi, r, -.5); return g


def bush_clump(seed, lod):
    """山坡上的矮林：三四个圆头树冠挤在一起，近看一簇簇叶子、远看毛茸茸的山"""
    g = G(); r = np.random.default_rng(seed); pal = [(C(.16, .48, .36), C(.50, .78, .38)), (C(.20, .54, .33), C(.63, .84, .37)), (C(.14, .43, .38), C(.40, .70, .44))][seed % 3]
    for i in range(4 if lod == 0 else 3):
        a = i * 2.2 + r.uniform(0, 1); d = 0 if i == 0 else r.uniform(2.0, 3.0); R = 2.7 if i == 0 else r.uniform(1.6, 2.2); c = (np.cos(a) * d, R * .5, np.sin(a) * d)
        if lod == 2: g.crown(c, (R * .88, R * .8, R * .88), 8 if i == 0 else 5, R * 1.28, (0, 1), pal[0], pal[1], r, -.1, .6)
        elif lod == 0: g.crown(c, (R, R * .9, R), 13 if i == 0 else 8, R * .98, (0, 1), pal[0], pal[1], r, -.1, .6)
        else: g.crown(c, (R * .6, R * .6, R * .6), 4 if i == 0 else 2, R * 2.0, (0, 1), pal[0], pal[1], r, .1, .8)
    return g


def palm():
    g = G(); p = V(0, -.4, 0)
    for i in range(6): q = p + V(.12 + i * .05, 1.35, .04); g.beam(p, q + (q - p) * .05, .34 - i * .025, .34 - i * .025, FLAT, C(.58, .46, .38) if i % 2 else C(.66, .54, .44)); p = q
    for i in range(10):
        a = i * .628; d = V(np.cos(a), 0, np.sin(a)); rt = V(-d[2], 0, d[0]); pr = p; dr = .9
        for j in range(4): nx = p + d * (j + 1) * .85 + V(0, .75 - (j + 1 - 1.3) ** 2 * .34, 0); w0, w1 = [.18, .62, .55, .34, .03][j:j + 2]; lo, hi = C(.16, .52, .32), C(.50, .80, .34); [g.slab(pr, nx, nx + rt * s * w1 - V(0, w1 * .5, 0), pr + rt * s * w0 - V(0, w0 * .5, 0), FLAT, lo if s > 0 else hi, hi, n=V(0, 1, 0)) for s in (1, -1)]; pr = nx
    return g


def car(body, kind=0):
    """小轿车：圆润的 K-car / 跑车，长 3.8 / 4.4，车头朝 +z"""
    g = G(); L_, W, H = (3.5, 1.62, 1.62) if kind == 0 else (4.4, 1.86, 1.24); hl = L_ / 2; gl = C(.30, .42, .56); lo = dim(body, .80)
    P = [(-hl, .34), (-hl, .80), (-hl * .92, .98), (-hl * .80, H), (hl * .22, H), (hl * .55, 1.0), (hl * .97, .86), (hl, .34)] if kind == 0 else [(-hl, .30), (-hl, .78), (-hl * .86, .90), (-hl * .42, H), (hl * .08, H), (hl * .48, .84), (hl * .96, .62), (hl, .30)]
    tw = W * .40; ins = lambda y: W / 2 if y <= .99 else tw
    for (z0, y0), (z1, y1) in zip(P[:-1], P[1:]):
        a, b = ins(y0), ins(y1); glass = (y0 > .95) != (y1 > .95) or (y0 > .8 and y1 > .8 and abs(y1 - y0) > .25); c = gl if glass and max(y0, y1) == H else body
        g.slab(V(-a, y0, z0), V(a, y0, z0), V(b, y1, z1), V(-b, y1, z1), FLAT, c, n=V(0, (z1 - z0), -(y1 - y0)))
    bl = P[1][1] + .1; bl = min(bl, .98)
    for sg in (1, -1):
        x = W / 2 * sg; g.slab(V(x, .32, -hl), V(x, .32, hl), V(x, bl * .9, hl * .97), V(x, bl, -hl), FLAT, lo, body, V(sg, 0, 0)); cab = [(z, y) for z, y in P if y > .83]; c0, c1 = cab[0], cab[-1]; top = [p for p in P if p[1] == H]
        g.slab(V(x, bl, -hl * .9), V(x, bl * .95, hl * .55), V(tw * sg, H, top[1][0]), V(tw * sg, H, top[0][0]), FLAT, gl, gl, V(sg, .4, 0)); zc = (top[0][0] + top[1][0]) / 2; g.beam(V(x * 1.0, bl, zc), V(tw * sg * 1.02, H, zc), .10, .05, FLAT, body)
        for z in (-hl * .62, hl * .62):
            c = V(x - .02 * sg, .33, z); a = np.linspace(0, 2 * np.pi, 13); ri = np.stack([0 * a, np.cos(a), np.sin(a)], 1)
            for i in range(12): g.slab(c + V(.05 * sg, 0, 0), c + ri[i] * .33 + V(.05 * sg, 0, 0), c + ri[i + 1] * .33 + V(.05 * sg, 0, 0), c + V(.05 * sg, 0, 0), FLAT, DARK, n=V(sg, 0, 0)); g.slab(c + V(.06 * sg, 0, 0), c + ri[i] * .19 + V(.06 * sg, 0, 0), c + ri[i + 1] * .19 + V(.06 * sg, 0, 0), c + V(.06 * sg, 0, 0), FLAT, C(.86, .88, .92), n=V(sg, 0, 0)); g.slab(c + ri[i] * .33 + V(.05 * sg, 0, 0), c + ri[i + 1] * .33 + V(.05 * sg, 0, 0), c + ri[i + 1] * .33 - V(.2 * sg, 0, 0), c + ri[i] * .33 - V(.2 * sg, 0, 0), FLAT, DARK, n=ri[i])
        g.box((x * .68, .58, hl * .98), (.34, .16, .08), 0, FLAT, C(1, .97, .86, .7)); g.box((x * .72, .62, -hl * .995), (.30, .16, .08), 0, FLAT, C(.95, .20, .18, .5))
    g.box((0, .30, 0), (W * .98, .16, L_ + .12), 0, FLAT, C(.34, .37, .44)); g.box((0, .36, hl + .03), (.5, .14, .04), 0, FLAT, WHITE); return g


CAR_L = 12.6; CAR_W = 2.62; FLOOR_Y = 1.02; ROOF_Y = 3.72      # 车厢：相对轨面
def tram(kind):
    """列车车厢（原创的绿白小电车）。kind 0 车头（朝 +z）/ 1 中间 / 2 露天观景车（木地板 + 栏杆 + 长椅，站人的地方）"""
    g = G(); hl = CAR_L / 2; x = CAR_W / 2; gr, cr = C(.08, .48, .34), C(.99, .94, .80); ye = C(.98, .80, .30); gl = C(.40, .60, .74, .12); dk = C(.24, .27, .33); und = C(.40, .43, .50)
    g.box((0, .42, 0), (CAR_W - .5, .5, CAR_L - 1.0), 0, FLAT, und)
    for z in (-hl + 2.3, hl - 2.3):
        g.box((0, .28, z), (CAR_W - .35, .34, 2.5), 0, FLAT, dk)
        for zz in (-.8, .8):
            for sg in (1, -1):
                c = V(.80 * sg, .36, z + zz); a = np.linspace(0, 2 * np.pi, 11); ri = np.stack([0 * a, np.cos(a), np.sin(a)], 1)
                for i in range(10): g.slab(c + V(.08 * sg, 0, 0), c + ri[i] * .36 + V(.08 * sg, 0, 0), c + ri[i + 1] * .36 + V(.08 * sg, 0, 0), c + V(.08 * sg, 0, 0), FLAT, C(.55, .58, .64), n=V(sg, 0, 0))
    if kind == 2:
        g.box((0, .86, 0), (CAR_W, .16, CAR_L), 0, FLAT, gr, gr, WOOD, WOODC); g.box((0, .70, 0), (CAR_W + .02, .20, CAR_L + .02), 0, FLAT, ye)
        for sg in (1, -1):
            for e in (1, -1):      # 栏杆中间留 2 米上下车的口
                for y, t in ((.28, .06), (.62, .06), (1.0, .10)): g.beam(V(x * sg * .97, FLOOR_Y + y, hl * e), V(x * sg * .97, FLOOR_Y + y, e), t, t, FLAT, WHITE if y < 1 else WOODC)
                for i in range(6): g.box((x * sg * .97, FLOOR_Y, e * (1.0 + (hl - 1.05) * i / 5)), (.08, 1.0, .08), 0, FLAT, WHITE)
            for z in (-hl + .05, hl - .05): g.beam(V(x * sg * .97, FLOOR_Y + 1.0, z), V(x * sg * .42, FLOOR_Y + 1.0, z), .08, .08, FLAT, WOODC); g.box((x * sg * .42, FLOOR_Y, z), (.08, 1.0, .08), 0, FLAT, WHITE)
            for z in (-3.2, 3.2): g.box((x * sg * .60, FLOOR_Y + .42, z), (.5, .08, 2.6), 0, WOOD, WOODC); g.box((x * sg * .60, FLOOR_Y, z), (.3, .42, 2.2), 0, FLAT, gr)
            for z in (-hl + .4, hl - .4): g.prism((x * sg * .9, FLOOR_Y + 1.0, z), 6, .05, .05, 1.1, FLAT, gr, gr, False); g.blob((x * sg * .9, FLOOR_Y + 2.2, z), .17, C(1, .86, .60, .8), C(1, .95, .80, .8), 7, 5)
        for z in (-5.5, 5.5): g.box((0, FLOOR_Y, z), (.9, .35, .4), 0, FLAT, C(.66, .42, .32))
        return g
    y0, y1, y2, y3 = .72, 1.78, 2.92, 3.42
    for sg in (1, -1):
        u = V(0, 0, -sg); n = V(sg, 0, 0); o = V(x * sg, 0, hl * sg)
        g.face(o + V(0, y0, 0), u, CAR_L, y1 - y0, n, FLAT, dim(gr, .86), gr); g.face(o + V(0, y1, 0), u, CAR_L, y2 - y1, n, FLAT, cr); g.face(o + V(0, y2, 0), u, CAR_L, y3 - y2, n, FLAT, gr); g.face(o + V(0, y1 - .07, 0) + n * .02, u, CAR_L, .10, n, FLAT, ye); g.face(o + V(0, y2 - .02, 0) + n * .02, u, CAR_L, .07, n, FLAT, ye)
        for a, w, door in ((.9, 1.5, 0), (2.7, 1.1, 1), (4.2, 1.9, 0), (6.4, 1.9, 0), (8.6, 1.1, 1), (10.1, 1.5, 0)):
            if door: g.face(o + u * a + V(0, y0 + .1, 0) + n * .025, u, w, y2 - y0 - .2, n, FLAT, dim(gr, 1.12), dim(cr, .96)); [g.face(o + u * (a + .10 + i * .5) + V(0, y0 + .85, 0) + n * .045, u, .40, 1.15, n, FLAT, gl, C(.62, .82, .92, .15)) for i in (0, 1)]
            else: g.face(o + u * (a - .07) + V(0, y1 + .12, 0) + n * .02, u, w + .14, .96, n, FLAT, dk); g.face(o + u * a + V(0, y1 + .19, 0) + n * .04, u, w, .82, n, FLAT, gl, C(.66, .86, .94, .2)); g.face(o + u * a + V(0, y1 + .74, 0) + n * .05, u, w, .05, n, FLAT, WHITE)
        g.slab(V(x * sg, y3, hl), V(x * sg, y3, -hl), V(x * .72 * sg, ROOF_Y, -hl), V(x * .72 * sg, ROOF_Y, hl), FLAT, dim(gr, .95), C(.80, .84, .86), V(sg, 1, 0))
    g.slab(V(-x * .72, ROOF_Y, hl), V(x * .72, ROOF_Y, hl), V(x * .72, ROOF_Y, -hl), V(-x * .72, ROOF_Y, -hl), FLAT, C(.80, .84, .86), n=V(0, 1, 0))
    for z in (-3.4, 2.6): g.box((0, ROOF_Y, z), (1.5, .30, 2.4), 0, METAL, C(.80, .83, .87), C(.90, .92, .94))
    for e in (1, -1):
        front = e > 0 and kind == 0; u = V(e, 0, 0); n = V(0, 0, e); z = hl * e; o = V(-x * e, 0, z)
        g.face(o + V(0, y0, 0), u, CAR_W, y1 - y0, n, FLAT, dim(gr, .88), gr); g.face(o + V(0, y1, 0), u, CAR_W, y2 - y1, n, FLAT, cr); g.face(o + V(0, y2, 0), u, CAR_W, y3 - y2, n, FLAT, gr); g.slab(V(-x, y3, z), V(x, y3, z), V(x * .72, ROOF_Y, z), V(-x * .72, ROOF_Y, z), FLAT, gr, n=n); g.face(o + V(0, y1 - .07, 0) + n * .02, u, CAR_W, .10, n, FLAT, ye)
        if front:
            g.face(o + u * .12 + V(0, y1 + .06, 0) + n * .03, u, CAR_W - .24, 1.02, n, FLAT, dk)
            for i in range(3): g.face(o + u * (.20 + i * .76) + V(0, y1 + .14, 0) + n * .05, u, .70, .86, n, FLAT, gl, C(.66, .86, .94, .25))
            g.box((0, y2 + .08, z + .06), (1.3, .34, .12), 0, FLAT, C(1, .96, .84, .7)); g.prism((0, 1.05, z), 12, .24, .24, .001, FLAT, YEL)
            for sx in (-.86, .86): g.box((sx, 1.12, z + .06), (.34, .34, .14), 0, FLAT, C(1, .97, .84, .95)); g.box((sx, .86, z + .05), (.30, .14, .12), 0, FLAT, C(.95, .22, .20, .4))
            g.box((0, .44, z + .12), (2.2, .26, .34), 0, FLAT, dk)
        else: g.face(o + u * .86 + V(0, y0 + .1, 0) + n * .03, u, .9, 2.0, n, FLAT, dk); g.box((0, .78, z + .22 * e), (.9, .12, .5), 0, FLAT, dk); [g.box((s * .55, 1.0, z + .2 * e), (.12, 1.9, .42), 0, FLAT, C(.30, .33, .40)) for s in (1, -1)]
    if kind == 1: g.beam(V(0, ROOF_Y + .1, -.5), V(0, ROOF_Y + .95, .5), .08, .08, FLAT, dk); g.beam(V(0, ROOF_Y + .95, .5), V(0, ROOF_Y + 1.75, -.4), .08, .08, FLAT, dk); g.beam(V(-.8, ROOF_Y + 1.78, -.4), V(.8, ROOF_Y + 1.78, -.4), .07, .07, FLAT, dk)
    return g


def small():
    o = {}; g = G(); g.box((0, -.3, 0), (.12, 1.15, .10), 0, FLAT, C(.90, .91, .93)); o["gpost"] = g
    g = G(); g.prism((0, 0, 0), 8, .13, .07, 6.2, FLAT, C(.20, .42, .46), C(.30, .52, .55), False); g.prism((0, 0, 0), 8, .22, .18, .8, FLAT, C(.18, .36, .42)); g.beam(V(0, 6.1, 0), V(0, 6.5, 1.5), .09, .09, FLAT, C(.30, .52, .55)); g.box((0, 6.38, 1.75), (.36, .12, .8), 0, FLAT, C(.86, .90, .92)); g.box((0, 6.32, 1.75), (.28, .06, .66), 0, FLAT, C(1, .95, .80, .8)); o["lamp"] = g
    g = G(); g.prism((0, 0, 0), 8, .30, .30, .5, FLAT, C(.24, .30, .42)); g.prism((0, .5, 0), 8, .11, .09, 2.7, FLAT, C(.24, .30, .42), cap=False); [g.beam(V(0, 3.15, 0), V(.42 * np.cos(a), 3.15, .42 * np.sin(a)), .05, .05, FLAT, C(.24, .30, .42)) for a in (0, 2.1, 4.2)]; g.blob((0, 3.5, 0), (.34, .40, .34), C(1, .84, .56, .75), C(1, .94, .78, .75), 9, 6); g.prism((0, 3.82, 0), 8, .36, .05, .28, FLAT, C(.24, .30, .42)); o["lantern"] = g
    g = G(); yb = C(.14, .14, .16); g.prism((0, 0, 0), 8, .10, .10, 3.6, HAZARD, WHITE, WHITE, False); 
    for s in (1, -1): g.beam(V(-.62, 3.0 + .34 * s, .14), V(.62, 3.0 - .34 * s, .14), .20, .05, HAZARD, WHITE)
    for sx in (-.45, .45): g.prism((sx, 2.12, .0), 12, .26, .26, .001, FLAT, yb); g.box((sx, 1.92, .10), (.50, .50, .10), 0, FLAT, yb); g.blob((sx, 2.17, .18), (.15, .15, .06), C(1, .24, .18, .75), C(1, .36, .28, .75), 8, 4)
    g.beam(V(-.6, 2.17, .02), V(.6, 2.17, .02), .08, .08, FLAT, yb); g.box((0, 0, 0), (.62, 1.1, .5), 0, FLAT, YEL); g.box((0, .5, .0), (.64, .22, .52), 0, HAZARD, WHITE); o["signal"] = g
    g = G(); g.box((0, 0, 0), (.62, 1.1, .5), 0, FLAT, YEL); g.box((0, .5, .0), (.64, .22, .52), 0, HAZARD, WHITE); o["barrier_box"] = g
    g = G(); g.box((0, -.3, 0), (.36, 1.45, .36), 0, FLAT, C(.98, .70, .12)); g.box((0, .62, 0), (.38, .16, .38), 0, HAZARD, WHITE); o["hazpost"] = g
    g = G(); g.prism((0, -.3, 0), 6, .05, .05, 3.6, FLAT, C(.80, .83, .88), cap=False); a = .62; q = [V(0, 2.9 - a, .06), V(a, 2.9, .06), V(0, 2.9 + a, .06), V(-a, 2.9, .06)]; g.slab(*[V(v[0] * 1.07, 2.9 + (v[1] - 2.9) * 1.07, .05) for v in q], FLAT, DARK, n=V(0, 0, 1)); g.slab(*q, FLAT, YEL, n=V(0, 0, 1)); g.slab(*[V(v[0], v[1], .04) for v in q], FLAT, GREY, n=V(0, 0, -1)); g.sign((-.42, 2.48, .08), V(1, 0, 0), .84, .84, V(0, 0, 1), 4, 0, C(1, 1, 1)); o["warnsign"] = g
    for nm, i in (("sign40", 2), ("signcurve", 4)): g = G(); g.prism((0, -.3, 0), 6, .05, .05, 3.2, FLAT, C(.80, .83, .88), cap=False); g.sign((-.42, 2.2, .07), V(1, 0, 0), .84, .84, V(0, 0, 1), 4, i, C(1, 1, 1)); g.box((0, 2.2, .02), (.84, .84, .04), 0, FLAT, GREY, sides=14); o[nm] = g
    g = G(); [g.box((0, .42, z), (2.0, .07, .16), 0, WOOD, WOODC) for z in (-.18, .0, .18)]; [g.box((0, .62 + i * .18, -.30), (2.0, .13, .06), 0, WOOD, WOODC) for i in range(2)]; [g.box((x, 0, -.05), (.08, .9 if 0 else .42, .5), 0, FLAT, C(.20, .40, .42)) for x in (-.8, .8)]; [g.box((x, .42, -.32), (.07, .5, .07), 0, FLAT, C(.20, .40, .42)) for x in (-.8, .8)]; o["bench"] = g
    for nm, c in (("vending", C(.90, .24, .24)), ("vending2", C(.20, .52, .86))):
        g = G(); g.box((0, 0, 0), (1.05, 1.9, .72), 0, FLAT, dim(c, .9), c); g.pane(V(-.46, .95, .37), V(1, 0, 0), .92, .8, V(0, 0, 1), SHOP, C(1, 1, 1, .5)); g.box((0, .25, .34), (.8, .22, .06), 0, FLAT, DARK); g.box((.28, .6, .34), (.22, .26, .06), 0, FLAT, WHITE); o[nm] = g
    g = G(); c = C(.86, .16, .18); g.box((0, 0, 0), (1.1, .25, 1.1), 0, FLAT, dim(c, .8)); g.box((0, 2.25, 0), (1.16, .32, 1.16), 0, FLAT, c); g.box((0, 2.57, 0), (.9, .16, .9), 0, FLAT, dim(c, .92))
    for sx in (-.5, .5): [g.box((sx, .25, sz), (.12, 2.0, .12), 0, FLAT, c) for sz in (-.5, .5)]
    for (u, n) in (S_, N_, E_, W_):
        g.face(n * .47 - u * .45 + V(0, .5, 0), u, .9, 1.75, n, FLAT, C(.60, .80, .88, .1), C(.80, .94, .98, .2)); [g.face(n * .5 - u * (.45 - .28 * i) - u * .03 + V(0, .25, 0), u, .06, 2.0, n, FLAT, c) for i in range(1, 3)]; [g.face(n * .5 - u * .45 + V(0, .25 + y, 0), u, .9, .07, n, FLAT, c) for y in (.0, .25, .65, 1.05, 1.45, 1.9)]
    o["phonebox"] = g
    g = G(); g.box((0, 0, 0), (2.0, .5, .6), 0, BRICK, C(.86, .62, .54), C(.96, .72, .62)); g.box((0, .42, 0), (1.9, .1, .5), 0, FLAT, C(.42, .32, .28))
    for i in range(6): x = -.8 + i * .32; g.blob((x, .68, (i % 2 - .5) * .18), (.26, .24, .24), C(.20, .52, .30), C(.46, .74, .34), 6, 4); c = [C(.96, .40, .56), C(1, .80, .30), C(.56, .42, .92)][i % 3]; [g.blob((x + dx, .86 + dy, (i % 2 - .5) * .18 + dz), .085, dim(c, .9), c, 5, 3) for dx, dy, dz in ((0, .04, .06), (.12, 0, -.05), (-.1, -.02, .1))]
    o["planter"] = g
    g = G(); r = np.random.default_rng(5)
    for i in range(9): a, d = r.uniform(0, 6.28), r.uniform(.1, 1.0) ** .5 * 1.1; g.card((np.cos(a) * d, .26, np.sin(a) * d), r.uniform(.55, .75), 6, (0, 1, 0), C(.34, .64, .36), C(.64, .85, .44))
    o["flowers"] = g
    g = G(); c = C(.30, .34, .40); g.prism((0, -.5, 0), 7, .17, .12, 8.2, CONCRETE, C(.70, .72, .76), C(.82, .83, .86)); g.box((0, 7.0, 0), (2.0, .1, .1), 0, FLAT, c); g.box((0, 6.3, 0), (1.5, .1, .1), 0, FLAT, c); [g.prism((x, 7.1, 0), 6, .07, .05, .22, FLAT, C(.92, .94, .96)) for x in (-.9, -.45, .45, .9)]; g.prism((.35, 5.1, 0), 8, .24, .24, .75, FLAT, C(.62, .68, .74)); o["epole"] = g
    g = G(); [g.prism((0, 0, 0), 6, .05, .05, 2.5, FLAT, WHITE, cap=False)]; 
    for i in range(8): a = i * np.pi / 4; b = a + np.pi / 4; c = C(.96, .36, .34) if i % 2 else WHITE; g.slab(V(0, 2.75, 0), V(1.6 * np.cos(a), 2.15, 1.6 * np.sin(a)), V(1.6 * np.cos(b), 2.15, 1.6 * np.sin(b)), V(0, 2.75, 0), FLAT, c, n=V(0, 1, 0)); g.slab(V(0, 2.73, 0), V(1.6 * np.cos(a), 2.13, 1.6 * np.sin(a)), V(1.6 * np.cos(b), 2.13, 1.6 * np.sin(b)), V(0, 2.73, 0), FLAT, dim(c, .8), n=V(0, -1, 0))
    for x in (-1.1, 1.1): g.slab(V(x - .35, .30, 1.0), V(x + .35, .30, 1.0), V(x + .35, .34, -.2), V(x - .35, .34, -.2), FLAT, C(.96, .95, .90), n=V(0, 1, 0)); g.slab(V(x - .35, .34, -.2), V(x + .35, .34, -.2), V(x + .35, .85, -.9), V(x - .35, .85, -.9), FLAT, C(.50, .78, .90), n=V(0, 1, 1))
    o["parasol"] = g
    g = G(); hull = C(.96, .96, .97); g.slab(V(-.8, .7, -2.6), V(.8, .7, -2.6), V(.9, .8, .6), V(-.9, .8, .6), WOOD, WOODC, n=V(0, 1, 0)); g.slab(V(-.9, .8, .6), V(.9, .8, .6), V(0, 1.1, 3.0), V(0, 1.1, 3.0), WOOD, WOODC, n=V(0, 1, 0))
    for s in (1, -1): g.slab(V(.45 * s, -.3, -2.5), V(.45 * s, -.3, .6), V(.9 * s, .95, .6), V(.8 * s, .85, -2.6), FLAT, C(.24, .46, .72), hull, V(s, 0, 0)); g.slab(V(.45 * s, -.3, .6), V(0, -.2, 2.5), V(0, 1.25, 3.1), V(.9 * s, .95, .6), FLAT, C(.24, .46, .72), hull, V(s, 0, .6))
    g.slab(V(-.8, .85, -2.6), V(.8, .85, -2.6), V(.45, -.3, -2.5), V(-.45, -.3, -2.5), FLAT, hull, n=V(0, 0, -1)); g.box((0, .78, -.9), (1.1, .9, 1.2), 0, FLAT, hull); g.prism((0, .8, .3), 6, .06, .04, 5.2, FLAT, WOODC, cap=False); g.slab(V(0, 1.6, .2), V(0, 1.6, -2.3), V(0, 5.8, .2), V(0, 5.8, .2), FLAT, C(1, .98, .94), n=V(1, 0, 0)); g.slab(V(-.01, 1.6, .2), V(-.01, 1.6, -2.3), V(-.01, 5.8, .2), V(-.01, 5.8, .2), FLAT, C(1, .98, .94), n=V(-1, 0, 0)); o["boat"] = g
    g = G(); r = np.random.default_rng(11)
    for i in range(4): R = r.uniform(.7, 1.5); g.blob((r.uniform(-1.3, 1.3), R * .25, r.uniform(-1.3, 1.3)), (R, R * .72, R * .9), C(.50, .54, .64), C(.82, .84, .86), 6, 4, .22, i)
    o["rocks"] = g
    return o


def tuft(cell, h=.62):
    g = G(); g.card((0, h * .48, 0), h, cell, (0, 1, 0), C(.36, .64, .36), C(.66, .85, .44)); return g


def roofs():
    """楼顶小件：空调机组、水箱、太阳能板、屋顶花园、楼梯间"""
    o = {}; w, gy = C(.93, .95, .96), C(.78, .82, .86); g = G()
    for x in (-1.5, 0, 1.5): g.box((x, 0, 0), (1.15, 1.25, .95), 0, FLAT, gy, w); g.prism((x, 1.25, 0), 10, .40, .40, .10, FLAT, C(.46, .52, .58)); g.face(V(x - .45, .25, .49), V(1, 0, 0), .9, .8, V(0, 0, 1), SHUTTER, C(.80, .84, .88))
    o["rf_ac"] = g; g = G(); [g.box((x, 0, z), (.14, 1.5, .14), 0, FLAT, C(.50, .56, .62)) for x in (-.9, .9) for z in (-.9, .9)]; g.box((0, 1.5, 0), (2.3, .14, 2.3), 0, FLAT, gy); g.prism((0, 1.64, 0), 12, 1.05, 1.05, 2.0, FLAT, C(.84, .88, .90), C(.95, .97, .97)); g.prism((0, 3.64, 0), 12, 1.10, .12, .45, FLAT, C(.52, .74, .78)); o["rf_tank"] = g; g = G()
    for z in (-1.6, 0, 1.6): g.slab(V(-2.2, .25, z + .6), V(2.2, .25, z + .6), V(2.2, .95, z - .5), V(-2.2, .95, z - .5), FLAT, C(.20, .34, .58), C(.34, .54, .80), V(0, 1, .6)); g.slab(V(-2.2, .2, z - .5), V(2.2, .2, z - .5), V(2.2, .95, z - .5), V(-2.2, .95, z - .5), FLAT, gy, n=V(0, 0, -1)); [g.box((x, .25 if 0 else 0, z - .46), (.06, .9, .06), 0, FLAT, w) for x in (-2, 0, 2)]
    o["rf_solar"] = g; g = G(); g.box((0, 0, 0), (5.4, .35, 3.6), 0, WOOD, C(.80, .62, .48), C(.86, .68, .52)); g.box((0, .30, 0), (5.1, .12, 3.3), 0, FLAT, C(.52, .78, .42))
    for i in range(9): a = i * 2.4; g.blob((np.cos(a) * 1.9 * ((i % 3 + 1) / 3), .55, np.sin(a) * 1.1 * ((i % 3 + 1) / 3)), (.42, .34, .42), C(.24, .56, .34), [C(.56, .80, .38), C(1, .72, .80), C(1, .86, .46)][i % 3], 7, 4)
    g.box((3.6, .42, 0), (.5, .08, 2.2), 0, WOOD, WOODC); o["rf_garden"] = g; g = G(); g.box((0, 0, 0), (3.4, 2.7, 3.0), 0, STUCCO, C(.90, .91, .93), C(.97, .97, .97)); g.box((0, 2.7, 0), (3.7, .16, 3.3), 0, FLAT, gy); g.face(V(-.5, .05, 1.53), V(1, 0, 0), 1.0, 2.1, V(0, 0, 1), FLAT, C(.46, .60, .68)); o["rf_stair"] = g
    return o


PROTO = None
def protos():
    P = small(); w1, w2, w3, w4 = C(.98, .96, .91), C(.94, .90, .84), C(.90, .94, .97), C(.99, .90, .82); r1, r2, r3, r4 = C(.42, .52, .70), C(.90, .56, .44), C(.40, .62, .60), C(.56, .56, .64)
    P["home0"] = house(0, 9, 7.6, 2, w1, r1); P["home1"] = house(1, 8.2, 7.2, 2, w2, r2, hip=True); P["home2"] = house(2, 9.6, 7.8, 2, w3, r3, BRICK); P["home3"] = house(3, 8.6, 7.4, 1, w4, r4, hip=True); P["home4"] = house(4, 7.4, 7.2, 3, w1, r2, TILE_W); P["home5"] = house(5, 8.8, 7.6, 2, w4, r1, hip=True)
    P["shop0"] = house(6, 9.2, 8, 2, w1, r3, shop=(SHOP, C(.20, .60, .62), 111)); P["shop1"] = house(7, 8.8, 8, 2, w4, r1, shop=(CAFE, C(.96, .50, .52), 112)); P["shop2"] = house(8, 9.6, 8, 2, w3, r2, shop=(SHOP, C(.30, .56, .86), 113)); P["shop3"] = house(9, 9.0, 8, 1, w2, r4, shop=(SHOJI, C(.84, .30, .28), 7), hip=True)
    P["ctree"] = canopy_tree(50, "green", 0, 1.08); P["ctreel"] = canopy_tree(50, "green", 1, 1.08); P["tuft"] = tuft(5); P["tuftf"] = tuft(6); P["reed"] = tuft(7, 1.5); P.update(roofs())
    for i in range(2): P["sakura%d" % i] = canopy_tree(20 + i, "sakura"); P["tree%d" % i] = canopy_tree(30 + i, "green")
    P["pine"] = canopy_tree(40, "pine"); P["palm"] = palm()
    for i in range(3): P["clump%d" % i] = bush_clump(i, 0); P["fclump%d" % i] = bush_clump(i, 1); P["mclump%d" % i] = bush_clump(i, 2)
    for i, c in enumerate([C(.98, .97, .95), C(.96, .42, .36), C(.44, .76, .84), C(1, .82, .38), C(.62, .82, .56)]): P["car%d" % i] = car(c, 1 if i == 1 else 0)
    g = G(); r = np.random.default_rng(3)
    for z in (-5.5, 5.5): g.crown((0, FLOOR_Y + .42, z), (.40, .20, .18), 12, .40, (2, 3), C(.96, .52, .66), C(1, .84, .90), r, -.2)
    P["carbed"] = g; P["tram0"], P["tram1"], P["tram2"] = tram(0), tram(1), tram(2); return P
SIZE = {"home0": (9, 7.6, 7.8), "home1": (8.2, 7.2, 7.8), "home2": (9.6, 7.8, 7.8), "home3": (8.6, 7.4, 4.8), "home4": (7.4, 7.2, 10.6), "home5": (8.8, 7.6, 7.8), "shop0": (9.2, 8, 7.8), "shop1": (8.8, 8, 7.8), "shop2": (9.6, 8, 7.8), "shop3": (9, 8, 4.8)}
if __name__ == "__main__":
    n = 0
    for k, g in protos().items(): a = g.weld(); n += len(a[0]); print("%-10s 顶点 %5d 三角 %5d" % (k, len(a[0]), len(a[5]) // 3))
