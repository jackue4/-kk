"""CL-01 · 车流用的车（原创造型，车头朝 +z，白色 = 由每辆车的染色决定车身色）：K-car、轿车、出租、面包车、小货车、公交"""
from things import *
TINT = -2      # 这一层的颜色 × 每辆车自己的车漆（cl_prop.gdshader）
GL = C(.30, .44, .58); LAMP = C(1, .97, .86, .90); TAIL = C(1, .22, .20, .85)


def body(P, W, tw, belt, c, wz, wr, T=TINT):
    """侧面轮廓挤出来的车身：P = [(z, y)] 从车尾底往上、绕到车头底；高过腰线 belt 的是车窗，往里收到 tw"""
    g = G(); top = max(p[1] for p in P); ins = lambda y: W / 2 if y <= belt + .01 else W / 2 + (tw / 2 - W / 2) * (y - belt) / (top - belt)
    for (z0, y0), (z1, y1) in zip(P[:-1], P[1:]):
        a, b = ins(y0), ins(y1); gl = min(y0, y1) >= belt - .12 and abs(y1 - y0) > .3
        if gl: g.slab(V(-a, y0, z0), V(a, y0, z0), V(b, y1, z1), V(-b, y1, z1), FLAT, GL if y0 < y1 else dim(GL, 1.3), dim(GL, 1.3) if y0 < y1 else GL, n=V(0, z1 - z0, -(y1 - y0)))
        else: g.slab(V(-a, y0, z0), V(a, y0, z0), V(b, y1, z1), V(-b, y1, z1), T, c, n=V(0, z1 - z0, -(y1 - y0)))
    hi = [p for p in P if abs(p[1] - top) < .02]; lowp = [p for p in P if p[1] <= belt + .05]; rear = [p for p in lowp if p[0] < 0]; front = [p for p in lowp if p[0] > 0]; w0, w1 = rear[-1][0], front[0][0]; ym = P[0][1]
    for s in (1, -1):
        x = W / 2 * s; n = V(s, .06, 0); low = rear + front; zs = [p[0] for p in low]; ys = [p[1] for p in low]; q = np.linspace(P[0][0], P[-1][0], 7); yy = np.interp(q, zs, ys)      # 腰线以下的侧板
        order = np.argsort(zs, kind="stable"); yy = np.interp(q, np.array(zs)[order], np.array(ys)[order]); yy[0], yy[-1] = max(p[1] for p in rear[:2]), max(p[1] for p in front[-2:])
        for a, b, ya, yb in zip(q[:-1], q[1:], yy[:-1], yy[1:]): g.slab(V(x, ym, a), V(x, ym, b), V(x, yb, b), V(x, ya, a), T, dim(c, .82), c, n)
        Q = lambda t, k, e=0.0: V((x * (1 - k) + tw / 2 * s * k) + e * s, belt + (top - belt) * k, (w0 + (w1 - w0) * t) * (1 - k) + (hi[0][0] + (hi[-1][0] - hi[0][0]) * t) * k)
        g.slab(Q(0, 0), Q(1, 0), Q(1, 1), Q(0, 1), FLAT, GL, dim(GL, 1.3), V(s, .4, 0))
        for a, b in ((0, .05), (.47, .53), (.95, 1)): g.slab(Q(a, 0, .012), Q(b, 0, .012), Q(b, 1, .012), Q(a, 1, .012), T, c, n=V(s, .4, 0))
        for z in wz:
            wheel(g, (x - .07 * s, wr, z), wr, .20)
        g.box((x * 1.07, belt - .02, w1 - .25), (.16, .12, .10), 0, T, c)
    return g


def lights(g, W, zf, zb, yf, yb, h=.14):
    for s in (1, -1): g.box((s * W * .36, yf, zf), (.34, h, .06), 0, FLAT, LAMP); g.box((s * W * .38, yb, zb), (.26, h, .05), 0, FLAT, TAIL)
    g.box((0, yf - .28, zf), (W * .42, .12, .05), 0, FLAT, C(.94, .95, .97)); g.box((0, yf - .02, zf - .01), (W * .34, h * .6, .05), 0, FLAT, INK); g.box((0, .18, (zf + zb) / 2), (W * .84, .16, zf - zb - .3), 0, FLAT, INK); return g


def cars():
    o = {}; W = C(.98, .98, .98); S = [(-2.15, .30), (-2.20, .86), (-1.62, .96), (-1.10, 1.46), (.35, 1.46), (1.02, .96), (2.06, .78), (2.16, .30)]
    o["c_kei"] = lights(body([(-1.62, .28), (-1.66, .94), (-1.56, 1.60), (.62, 1.60), (1.14, .98), (1.66, .86), (1.68, .28)], 1.50, 1.26, .95, W, (-1.05, 1.08), .30), 1.5, 1.68, -1.68, .62, .78, .16)
    o["c_sedan"] = lights(body(S, 1.74, 1.34, .94, W, (-1.32, 1.36), .33), 1.74, 2.15, -2.19, .58, .70)
    g = lights(body(S, 1.74, 1.34, .94, C(.24, .60, .54), (-1.32, 1.36), .33, FLAT), 1.74, 2.15, -2.19, .58, .70); g.box((0, 1.46, -.35), (.52, .20, .22), 0, FLAT, C(1, .86, .42, .7)); [g.face(V(.885 * q, .50, .9 * q), V(0, 0, -q), 1.8, .18, V(q, 0, 0), FLAT, C(1, .86, .40)) for q in (1, -1)]; o["c_taxi"] = g
    o["c_van"] = lights(body([(-2.2, .32), (-2.24, 1.08), (-2.14, 1.92), (1.35, 1.92), (1.92, 1.08), (2.14, .92), (2.18, .32)], 1.72, 1.52, 1.08, W, (-1.45, 1.42), .34), 1.72, 2.18, -2.25, .66, .86, .18)
    g = G(); g.box((0, .44, 1.75), (1.80, .72, 1.30), 0, TINT, dim(W, .84), W); g.slab(V(-.9, 1.16, 2.4), V(.9, 1.16, 2.4), V(.82, 1.96, 2.12), V(-.82, 1.96, 2.12), FLAT, GL, dim(GL, 1.35), V(0, .3, 1))
    for q in (1, -1): g.slab(V(.9 * q, 1.16, 1.1), V(.9 * q, 1.16, 2.4), V(.82 * q, 1.96, 2.12), V(.82 * q, 1.96, 1.1), FLAT, GL, dim(GL, 1.3), V(q, .1, 0)); g.box((.97 * q, 1.2, 2.2), (.14, .26, .08), 0, FLAT, INK)
    g.box((0, 1.96, 1.60), (1.66, .06, 1.06), 0, TINT, W); g.box((0, .56, -.85), (1.92, 2.0, 3.6), 0, FLAT, C(.92, .93, .96), C(.99, .99, 1)); tag(g, (.966, .85, -.1), -Z, 1.5, 1.5, X, "a4", hh=.62); tag(g, (-.966, .85, -1.6), Z, 1.5, 1.5, -X, "a4", hh=.62); g.box((0, .34, -.3), (1.2, .22, 4.6), 0, FLAT, INK); [wheel(g, (x, .40, z), .40, .24) for x in (-.80, .80) for z in (-1.75, 1.72)]; o["c_lorry"] = lights(g, 1.8, 2.41, -2.66, .66, .50)
    g = G(); a, b = C(.97, .96, .92), C(.28, .62, .58); L = 8.4; g.box((0, .36, 0), (2.36, .95, L), 0, FLAT, dim(b, .84), b); g.box((0, 1.31, 0), (2.34, .14, L), 0, FLAT, C(1, .80, .40)); g.box((0, 1.45, 0), (2.32, .95, L - .06), 0, FLAT, GL, dim(GL, 1.35)); g.box((0, 2.40, 0), (2.36, .42, L), 0, FLAT, a); g.box((0, 2.82, -1), (1.5, .20, 2.6), 0, FLAT, C(.86, .88, .90))
    for q in (1, -1): [g.box((1.165 * q, 1.45, z), (.04, .95, .12), 0, FLAT, a) for z in np.linspace(-L / 2 + .1, L / 2 - .1, 7)]; tag(g, (1.185 * q, .46, .6 * q - .6), V(0, 0, -q), 2.4, .78, V(q, 0, 0), "d1")
    g.face(V(1.19, .42, 3.6), -Z, 1.1, 1.95, X, FLAT, C(.44, .60, .70)); tag(g, (-.80, 2.45, L / 2 + .01), X, 1.6, .32, Z, "bus", C(1, 1, 1, .4), hh=.40); [wheel(g, (x, .48, z), .48, .26) for x in (-1.06, 1.06) for z in (-2.5, 2.7)]; o["c_bus"] = lights(g, 2.3, L / 2 + .02, -L / 2 - .02, .72, .80, .20)
    return o


if __name__ == "__main__":
    for k, g in cars().items(): print(k, len(g.weld()[5]) // 3)
