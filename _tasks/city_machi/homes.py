"""MC-01 樱丘街区 · 住宅 11 种。build(名, seed) -> {"main": G, "det": G}；CATALOG = {名: {"w", "d"}}。
   坐标：原点 = 地块临街边线中点，地块 x ∈ [−w/2, w/2]、z ∈ [−d, 0]，正面朝 +z；y = 0 是步道高，地基 / 围墙往下到 −1.6。
   main = 体块、屋顶、窗洞（洞底贴窗里画）、围墙、大构件 + 碰撞；det = 窗框、窗台、檐沟、落水管、椽子、空调、电表、门灯、盆栽、晾衣…（近处才画）。
   seed 换墙色、窗帘、小件位置；0 = 主推的那套颜色。marks 里的 ("tree_*", 位置) = 留给植物的树位；lamps = 门灯位置。
   直接跑：python homes.py count ｜ python homes.py one 名字… ｜ python homes.py street ｜ python homes.py all [gl] ｜ python homes.py far（只画 main 的远景）   （样板间前缀 homes_）"""
import os, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *
import kit, atlas

CATALOG = {"home_white": dict(w=11, d=11), "home_timber": dict(w=10, d=11), "home_yellow": dict(w=9, d=10.1), "home_blue": dict(w=8.6, d=13), "home_tile": dict(w=6.5, d=10),
           "home_modern": dict(w=10, d=10.5), "home_longhouse": dict(w=14, d=9.1), "home_old": dict(w=12.5, d=12.9), "apart_brick": dict(w=14, d=10.6), "apart_stair": dict(w=13.2, d=10.1), "apart_white": dict(w=14, d=11)}

ALU = C(.80, .82, .85); BRONZE = C(.25, .22, .22); WHT = C(.93, .93, .92); BROWN = C(.48, .33, .24); GUT = C(.50, .45, .42); CONC = C(.70, .70, .70); SLATE = C(.50, .53, .58); SOFFIT = C(.62, .46, .34); RUST = C(.62, .24, .19)
LEAF = [(C(.16, .32, .12), C(.56, .74, .28)), (C(.13, .28, .15), C(.42, .62, .30)), (C(.20, .35, .10), C(.60, .76, .34))]
IVY = (C(.12, .26, .12), C(.42, .62, .26))
PETALS = [(C(.80, .52, .62), C(.98, .84, .90)), (C(.84, .80, .86), C(.97, .96, .97)), (C(.80, .52, .12), C(.99, .86, .36)), (C(.52, .46, .80), C(.82, .78, .97))]
FALL = dict(win_curtain=C(.62, .63, .64), win_room=C(.24, .26, .31), win_shoji=C(.90, .85, .72), win_frost=C(.60, .68, .72), door_home=C(.36, .25, .19), door_slide=C(.40, .28, .20), door_auto=C(.5, .6, .7), shutter=C(.7, .72, .74))


def ao(c, k):
    """压暗：檐下、墙脚、缝里。略偏暖（暗面的环境光本来就偏蓝，再往蓝推白墙会发紫）"""
    c = np.array(c, float); c[:3] *= np.array([k + (1 - k) * .10, k + (1 - k) * .03, k - (1 - k) * .05]); return c


def lit(c, k): c = np.array(c, float); c[:3] = np.clip(c[:3] * k, 0, .97); return c
def _st(c): c = np.array(c, float); c[3] = 0.0; return c              # 草类叶卡：a < 0.5 = 站直不转


class F:
    """一面墙的局部坐标：a 往右、y 往上、t 往外"""
    def __init__(s, o, u, n, w): s.o, s.u, s.n, s.w = np.asarray(o, float), np.asarray(u, float), np.asarray(n, float), w
    def p(s, a, y, t=0.0): return s.o + s.u * a + UP * y + s.n * t


def sides(x0, x1, z0, z1):
    """盒子的四面（S 正面、N 背面、E +x、W −x）"""
    return F((x0, 0, z1), *S_, x1 - x0), F((x1, 0, z0), *N_, x1 - x0), F((x1, 0, z1), *E_, z1 - z0), F((x0, 0, z0), *W_, z1 - z0)


class W:
    """窗 / 门：a, y = 左下角（y 是世界高），w × h；img = 图集名；dp 进深；flush = 不挖洞（背面省面）；grid = 窗外竖栅几根；trans = 上亮子高；hood = 雨搭挑出"""
    def __init__(s, a, y, w, h, img, dp=.16, fc=ALU, sash=2, sill=True, flush=False, grid=0, e=.06, trans=0, case=True, hood=0, gc=None):
        s.a, s.y, s.w, s.h, s.img, s.dp, s.fc, s.sash, s.sill, s.flush, s.grid, s.e, s.trans, s.case, s.hood, s.gc = a, y, w, h, img, dp, fc, sash, sill, flush, grid, e, trans, case, hood, gc


def wq(g, a, b, c, d, u, n, layer, lo, hi=None):
    """竖墙上的任意四边形（山墙三角用），贴图坐标和 face 接得上"""
    u = np.asarray(u, float); k = 1 / span(layer); q = lambda p: (p @ u * k, -p[1] * k); g.quads(a, b, c, d, n, layer, q(a), q(b), q(c), q(d), lo, hi)


def slope(g, a, b, c, d, layer, lo, hi=None):
    """坡屋面：a→b 沿檐口，d / c 在上坡；贴图的上方 = 上坡"""
    a, b, c, d = (np.asarray(v, float) for v in (a, b, c, d)); u = (b - a) / np.linalg.norm(b - a); m = np.cross(b - a, d - a); m /= np.linalg.norm(m); m = m if m[1] > 0 else -m; v = np.cross(u, m); v = v if v[1] > 0 else -v; k = 1 / span(layer)
    q = lambda p: (p @ u * k, -(p @ v) * k); g.quads(a, b, c, d, m, layer, q(a), q(b), q(c), q(d), lo, hi)


def blk(g, f, a, y, w, h, t0, t1, c, layer=FLAT, faces="ftblr"):
    """贴墙的条 / 盒：从离墙 t0 到 t1；faces = 前 / 顶 / 底 / 左 / 右"""
    p = f.p
    if "f" in faces: g.face(p(a, y, t1), f.u, w, h, f.n, layer, dim(c, .95), c)
    if "t" in faces: g.slab(p(a, y + h, t0), p(a + w, y + h, t0), p(a + w, y + h, t1), p(a, y + h, t1), layer, lit(c, 1.10), n=UP)
    if "b" in faces: g.slab(p(a, y, t0), p(a + w, y, t0), p(a + w, y, t1), p(a, y, t1), FLAT, ao(c, .62), n=-UP)
    if "l" in faces: g.face(p(a, y, t0), f.n, t1 - t0, h, -f.u, layer, ao(c, .80), ao(c, .88))
    if "r" in faces: g.face(p(a + w, y, t1), -f.n, t1 - t0, h, f.u, layer, ao(c, .80), ao(c, .88))


def bar(g, a, b, r, c, k=3):
    """细杆：k 边，无盖"""
    a, b = np.asarray(a, float), np.asarray(b, float); d = b - a; f = d / np.linalg.norm(d); x = np.cross(f, UP if abs(f[1]) < .9 else V(0, 0, 1)); x /= np.linalg.norm(x); y = np.cross(x, f); y = -y if y[1] < 0 else y; t = np.arange(k) * 2 * np.pi / k + (np.pi / 2 if k == 3 else np.pi / 4); Q = [a + (x * np.cos(i) + y * np.sin(i)) * r for i in t]
    for i in range(k):
        j = (i + 1) % k; n = (Q[i] + Q[j]) / 2 - a; n = n / np.linalg.norm(n); g.quads(Q[i], Q[j], Q[j] + d, Q[i] + d, n, FLAT, (0, 0), (1, 0), (1, 1), (0, 1), c if n[1] > -.3 else ao(c, .7))


def disc(g, c, u, v, r, k, col):
    c, u, v = (np.asarray(x, float) for x in (c, u, v)); t = np.arange(k) * 2 * np.pi / k; Q = [c + (u * np.cos(i) + v * np.sin(i)) * r for i in t]
    for i in range(1, k - 1, 2): g.slab(Q[0], Q[i], Q[i + 1], Q[(i + 2) % k], FLAT, col, n=np.cross(u, v))


class House:
    def __init__(s, seed):
        s.M, s.D, s.r, s.seed = G(), G(), np.random.default_rng(1000 + seed * 77), seed; s.k = 0; s.front = True; s.base = []; s.doors = []; s.yside = []; s.fside = []; s.fend = []
        c = int(s.r.integers(0, 6)); s.cur = ["win_curtain_%d" % ((c + i) % 6) for i in (0, 2, 5)]; s.rooms = ["win_room_%d" % i for i in s.r.permutation(6)]

    def pick(s, *a): return a[s.seed % len(a)]
    def win(s):
        """下一扇窗里是什么：窗帘多、屋内少，同一栋只用三种窗帘"""
        s.k += 1; return s.rooms[s.k % 6] if s.k % 3 == 1 else s.cur[int(s.r.integers(0, 3))]

    # ---- 窗里的图：按窗的比例裁，不拉扁；图集还没画好时给一块底色
    def art(s, g, o, u, n, w, h, name, e=.06, top=.72, bot=1.0):
        lo, hi = C(bot, bot, bot, e), C(top, top, top * 1.04, e); up = name == "frost_up"; name = "win_frost" if up else name      # frost_up = 磨砂玻璃只取上半（楼梯间，没有瓶瓶罐罐）
        if name == "lobby":                                   # 公寓门厅：暖光 + 往里上的楼梯
            o, u = np.asarray(o, float), np.asarray(u, float); g.face(o, u, w, h, n, FLAT, C(.50, .45, .38, .16), C(.80, .73, .60, .22)); n = np.asarray(n, float)
            for i in range(7): k = .86 - i * .07; g.face(o + u * w * (1 - k) * .62 + UP * h * (.02 + i * .062) + n * .02, u, w * k, h * .040, n, FLAT, C(.74, .70, .64, .12), C(.84, .80, .74, .12))
            return
        if name not in atlas.T:
            c = FALL[name.rsplit("_", 1)[0] if name[-1].isdigit() else name]; g.face(o, u, w, h, n, FLAT, C(*(c[:3] * bot), e), C(*(c[:3] * top), e)); return
        x0, y0, x1, y1 = atlas.rect(name, 2.0); a = atlas.aspect(name); b = w / h
        if up: y1 = y0 + (y1 - y0) * .5; a *= 2
        if not name.startswith(("door", "shutter")):
            if b > a: y1 = y0 + (y1 - y0) * max(a / b, .5)
            else: m = (x0 + x1) / 2; q = (x1 - x0) / 2 * max(b / a, .4); x0, x1 = m - q, m + q
        o, u = np.asarray(o, float), np.asarray(u, float); t = UP * h; g.quads(o, o + u * w, o + u * w + t, o + t, n, atlas.kind(name), (x0, y1), (x1, y1), (x1, y0), (x0, y0), lo, hi)

    def stick(s, f, a, y, w, h, t, name, e=.06, g=None):
        g = s.D if g is None else g
        if name in atlas.T: g.atlas(f.p(a, y, t), f.u, f.n, w, h, atlas.kind(name), atlas.rect(name), C(1, 1, 1, e))
        else: g.face(f.p(a, y, t), f.u, w, h, f.n, FLAT, C(.85, .85, .82))

    # ---- 一面墙：挖洞、脚下和檐下压暗、窗全套
    def wall(s, f, y0, y1, layer, c, wins=(), a0=0.0, a1=None, foot=.5, top=.45, fk=.70, tk=.62, rc=None):
        g = s.M; a1 = f.w if a1 is None else a1; H = [w for w in wins if not w.flush]; yb = y0 + foot; yt = y1 - top; xs = [y0, y0 + max(foot, 1e-3), y1 - max(top, 1e-3), y1]
        K = lambda y: ao(c, float(np.interp(y, xs, [fk if foot else 1, 1, 1, tk if top else 1])))
        q = lambda a, b, p, r: g.face(f.p(a, p), f.u, b - a, r - p, f.n, layer, K(p), K(r))
        for p0, p1 in ((y0, yb), (yb, yt), (yt, y1)):         # 脚下、中段、檐下各自分列，渐变才接得齐
            if p1 - p0 < 1e-3: continue
            h2 = [w for w in H if w.y < p1 - 1e-3 and w.y + w.h > p0 + 1e-3]; X = sorted({a0, a1, *[x for w in h2 for x in (w.a, w.a + w.w)]})
            for a, b in zip(X[:-1], X[1:]):
                if b - a < 1e-4: continue
                m = (a + b) / 2; y = p0
                for p, r in sorted((w.y, w.y + w.h) for w in h2 if w.a < m < w.a + w.w) + [(p1, p1)]:
                    if p - y > 1e-3: q(a, b, y, min(p, p1))
                    y = max(y, r)
        for w in wins: s.window(f, w, c if rc is None else rc)

    def window(s, f, w, c):
        M, D, u, n, P = s.M, s.D, f.u, f.n, f.p; a, y, ww, hh, dp = w.a, w.y, w.w, w.h, w.dp; door = w.img is not None and w.img.startswith("door"); lite = w.flush or n[2] < -.5; t = .032 if w.flush else -dp; z0 = (0, 0)
        if w.flush: hb = max([b[4] for b in s.base if y < b[4] < y + .2] + [y]); hh -= hb - y; y = hb      # 背面贴图的门：底边落在墙基顶上，不和墙基同面
        else: s.doors.append((f, a, ww, y))
        if not w.flush:
            rc = ao(c, .66); M.quads(P(a, y), P(a, y, -dp), P(a, y + hh, -dp), P(a, y + hh), u, FLAT, z0, z0, z0, z0, rc); M.quads(P(a + ww, y), P(a + ww, y, -dp), P(a + ww, y + hh, -dp), P(a + ww, y + hh), -u, FLAT, z0, z0, z0, z0, rc)
            M.slab(P(a, y + hh), P(a + ww, y + hh), P(a + ww, y + hh, -dp), P(a, y + hh, -dp), FLAT, ao(c, .42), n=-UP)
            if y > .041: M.slab(P(a, y), P(a + ww, y), P(a + ww, y, -dp), P(a, y, -dp), FLAT, lit(c, .98) if dp < .5 else C(.60, .60, .61), n=UP)
        if w.img is None: return
        s.art(M, P(a, y, t), u, n, ww, hh, w.img, w.e, top=.62 if dp > .5 else .74)
        fc = w.fc; b = .055
        if w.case:                                            # 外框：凸出墙面 4 厘米 + 窗台
            K = M if s.front and n[2] > .5 else D; o = .04; e = .07; blk(K, f, a - e, y + hh, ww + 2 * e, e, 0, o, fc, faces="fb" if lite else "ftb"); blk(K, f, a - e, y, e, hh, 0, o, fc, faces="f"); blk(K, f, a + ww, y, e, hh, 0, o, fc, faces="f")
            if w.sill: blk(K, f, a - .10, y - .06, ww + .20, .07, 0, .10, lit(fc, 1.04), faces="ft" if lite else "ftb")
        z = t + .045; st = lambda x, yy, w2, h2, fcs="flr": blk(D, f, x, yy, w2, h2, t, z, fc, faces=fcs)
        if w.flush: pass
        elif not door:
            st(a, y, b, hh, "f" if lite else "fr"); st(a + ww - b, y, b, hh, "f" if lite else "fl"); st(a + b, y, ww - 2 * b, b * 1.1, "f" if lite else "ft"); st(a + b, y + hh - b, ww - 2 * b, b, "f")
        elif not w.case: st(a, y, b, hh, "fr"); st(a + ww - b, y, b, hh, "fl"); st(a + b, y + hh - b, ww - 2 * b, b, "fb")
        for i in range(1, w.sash): st(a + ww * i / w.sash - .035, y + .04, .07, hh - .08, "f" if lite else "flr")
        if w.trans: st(a + b, y + hh - w.trans, ww - 2 * b, .06, "ftb")
        gc = fc if w.gc is None else w.gc
        for i in range(w.grid): x = a + ww * (i + .5) / w.grid; blk(D, f, x - .022, y + .02, .044, hh - .04, -.06, .0, gc, faces="flr")
        if w.grid: blk(D, f, a, y + hh * .5, ww, .05, -.07, .015, gc, faces="ftb")
        if w.hood:
            y2 = y + hh + .16; blk(M, f, a - .18, y2, ww + .36, .07, 0, w.hood, ao(fc, .92))
            for x in (a + .02, a + ww - .02): bar(D, P(x, y2, w.hood - .08), P(x, y2 - .30, .01), .016, fc)

    # ---- 地基：四面一圈，往下到 −1.6
    def plinth(s, x0, x1, z0, z1, h=.3, c=CONC, layer=CONCRETE, out=.03, skip=""): s.base.append((x0, x1, z0, z1, h, c, layer, out, skip))

    def finish(s):
        """SCN-11：地基在门洞处落到门槛高（原来一圈墙基横在门和车库口前面）；院子侧面和围墙端头让开同一个面上的围墙（同面两色会闪）"""
        M = s.M
        for x0, x1, z0, z1, h, c, layer, out, skip in s.base:
            for k, f in zip("SNEW", sides(x0 - out, x1 + out, z0 - out, z1 + out)):
                if k in skip: continue
                D = [((q.p(a, 0) - f.o) @ f.u, w, y) for q, a, w, y in s.doors if y < h - .005 and q.n @ f.n > .99 and abs((q.o - f.o) @ f.n + out) < .01]; X = sorted({0.0, f.w, *[min(max(v, 0.0), f.w) for a, w, y in D for v in (a, a + w)]})
                for a, b in zip(X[:-1], X[1:]):
                    if b - a < 1e-3: continue
                    y = min([h] + [d[2] for d in D if d[0] < (a + b) / 2 < d[0] + d[1]])
                    if y < .045: continue                 # 齐院子地面的门洞：墙基整段在铺装底下
                    M.face(f.p(a, -1.6), f.u, b - a, 1.6 + y, f.n, layer, ao(c, .72), mix(ao(c, .72), c, (1.6 + y) / (1.6 + h))); M.slab(f.p(a, y), f.p(b, y), f.p(b, y, -out), f.p(a, y, -out), FLAT, lit(c, 1.12), n=UP)
        def rest(sg, x, lo, hi, cut):
            for a, b in sorted((a, b) for q, v, a, b in cut if q == sg and abs(v - x) < .006):
                if a > lo + .01: yield lo, min(a, hi)
                lo = max(lo, b)
                if lo >= hi: return
            if hi > lo + .01: yield lo, hi
        for sg, x, lo, hi, y0, y1, c0, c1 in s.yside: [M.face((x, y0, b if sg > 0 else a), (0, 0, -sg), b - a, y1 - y0, (sg, 0, 0), FLAT, c0, c1) for a, b in rest(sg, x, lo, hi, s.fside + [e[:4] for e in s.fend])]
        for sg, x, lo, hi, y0, y1, c0, c1 in s.fend: [M.face((x, y0, b if sg > 0 else a), (0, 0, -sg), b - a, y1 - y0, (sg, 0, 0), FLAT, c0, c1) for a, b in rest(sg, x, lo, hi, s.fside)]
        s.base = []; s.yside = []; s.fend = []

    def body(s, x0, x1, z0, z1, h): s.M.solid(((x0 + x1) / 2, -1.6, (z0 + z1) / 2), (x1 - x0, h + 1.6, z1 - z0))

    # ---- 檐口近景：露椽、瓦当、檐沟、落水管。A = 檐外下角起点，u 沿檐，n 往外，k 坡度，run 挑出多少。down = 落水管位置（沿檐米数，或 (米数, 落到的高度)）
    def eave(s, A, u, n, L, k, run, th, rc=BROWN, raft=.6, caps=0, gut=ALU, down=(), yb=.05, capc=SLATE, wall=None, cut=False):
        wall = run if wall is None else wall; D = s.D; A, u, n = (np.asarray(v, float) for v in (A, u, n)); p = lambda a, t, y: A + u * a + n * t + UP * y
        if raft:
            m = max(2, int(round(L / raft))); w = .035
            for i in range(m):
                a = .14 + (L - .28) * i / (m - 1); rl = min(run, a * .92, (L - a) * .92) if cut else run; q = [p(a + e, t, -t * k + dy) for e, t, dy in ((-w, -.04, -.005), (w, -.04, -.005), (w, -rl, -.005), (-w, -rl, -.005), (-w, -.04, -.10), (w, -.04, -.10), (w, -rl, -.10), (-w, -rl, -.10))]
                D.slab(q[4], q[5], q[6], q[7], FLAT, ao(rc, .72), n=-UP); D.slab(q[0], q[4], q[7], q[3], FLAT, ao(rc, .86), n=-u); D.slab(q[1], q[5], q[6], q[2], FLAT, rc, n=u)
                if gut is None: D.slab(q[4], q[5], q[1], q[0], FLAT, lit(rc, 1.25), n=n)
        if caps:
            m = int(L / caps)
            for i in range(m): a = L * (i + .5) / m; D.slab(p(a - caps * .30, .03, th * .30), p(a + caps * .30, .03, th * .30), p(a + caps * .26, .03, th * 1.04), p(a - caps * .26, .03, th * 1.04), FLAT, lit(capc, 1.22), n=n)
        if gut is not None:
            y = .03; pr = [(-.004, y), (.04, y - .085), (.11, y - .105), (.16, y - .04), (.16, y + .012)]
            for (t0, y0), (t1, y1), cc, nn in zip(pr[:-1], pr[1:], (ao(gut, .7), ao(gut, .68), ao(gut, .92), lit(gut, 1.08)), (-n, -UP, n - UP, n)): D.slab(p(0, t0, y0), p(L, t0, y0), p(L, t1, y1), p(0, t1, y1), FLAT, cc, n=nn)
            D.slab(p(0, -.004, y - .01), p(L, -.004, y - .01), p(L, .16, y - .01), p(0, .16, y - .01), FLAT, ao(gut, .45), n=UP)
            for a, e in ((0, -1), (L, 1)): D.slab(p(a, .02, y), p(a, .05, y - .09), p(a, .12, y - .10), p(a, .16, y), FLAT, ao(gut, .85), n=u * e)
            for d in down: a, b = d if isinstance(d, tuple) else (d, yb); q = p(a, -wall + .07, 0); s.pipe([p(a, .09, -.06), p(a, .09, -.20), p(a, -wall + .07, -.20 - min(.5, wall * .7)), V(q[0], b, q[2])], gut)

    def pipe(s, pts, c=ALU, r=.042, g=None):
        (s.D if g is None else g).tube(pts, r, c, k=5); a, b = np.asarray(pts[-2], float), np.asarray(pts[-1], float)
        for k in (.45,): s.D.prism(a + (b - a) * k, 5, r * 1.45, r * 1.45, .05, FLAT, ao(c, .7), cap=False)

    # ---- 双坡顶：ax = 屋脊方向。ye = 檐檩高（墙顶），rise = 屋脊比它高多少；oe / oe2 = 两侧挑檐（先 +z / +x 侧）；og = 山墙挑出；gw / gc = 山墙三角的材质和颜色
    def gable(s, x0, x1, z0, z1, ye, rise, ax="x", oe=.6, og=.4, th=.14, layer=KAWARA, c=SLATE, sc=SOFFIT, bc=BROWN, gw=None, gc=None, ridge=.17, caps=.30, raft=.6, gut=ALU, down=((), ()), edge=True, oe2=None, gband=None, yb=(.05, .05)):
        M, D = s.M, s.D; cx, cz = (x0 + x1) / 2, (z0 + z1) / 2; X = ax == "x"; L2 = ((x1 - x0) if X else (z1 - z0)) / 2; S2 = ((z1 - z0) if X else (x1 - x0)) / 2; k = rise / S2
        T = (lambda r, q, y: V(cx + r, y, cz + q)) if X else (lambda r, q, y: V(cx + q, y, cz + r)); R = V(1, 0, 0) if X else V(0, 0, 1); Q = V(0, 0, 1) if X else V(1, 0, 0); Le = L2 + og; yr = ye + rise; tc = lit(c, 1.12)
        for j, sg in enumerate((1, -1)):
            o = oe if sg > 0 or oe2 is None else oe2; q1 = S2 + o; y1 = ye - o * k; n = Q * sg; a, b, d, e = T(-Le, sg * q1, y1), T(Le, sg * q1, y1), T(Le, 0, yr), T(-Le, 0, yr); t = UP * th
            slope(M, a + t, b + t, d + t, e + t, layer, dim(c, .94), tc); M.slab(a, b, d, e, FLAT, ao(sc, .80), ao(sc, .62), n=-UP); M.slab(a, b, b + t, a + t, FLAT, dim(c, .86), dim(c, 1.0), n=n)
            for eg in (-1, 1):                                # 破风板 + 沿山墙边的压边瓦
                f0, f1 = T(eg * (Le + .02), sg * (q1 + .02), y1 - .07), T(eg * (Le + .02), 0, yr - .07); h = UP * (th + .05); M.slab(f0, f1, f1 + h, f0 + h, FLAT, bc, lit(bc, 1.1), n=R * eg); g0, g1 = f0 - R * eg * .07, f1 - R * eg * .07; D.slab(f0, f1, g1, g0, FLAT, ao(bc, .6), n=-UP); D.slab(g0, g1, g1 + h * .4, g0 + h * .4, FLAT, ao(bc, .7), n=-R * eg)
                if edge: i0, i1 = (a, e) if eg < 0 else (b, d); i0 = i0 + t + R * eg * .03; i1 = i1 + t + R * eg * .03; w = -R * eg * .20; v = UP * .07; M.slab(i0 + v, i1 + v, i1 + v + w, i0 + v + w, FLAT, lit(c, 1.22), n=UP); D.slab(i0 + w, i1 + w, i1 + v + w, i0 + v + w, FLAT, ao(c, .72), n=-R * eg); M.slab(i0 - v * .4, i1 - v * .4, i1 + v, i0 + v, FLAT, lit(c, 1.05), n=R * eg)
            u = -np.cross(n, UP); s.eave(a if u @ R > 0 else b, u, n, 2 * Le, k, o, th, bc, raft if j == 0 or not X else 0, caps if j == 0 else 0, gut, down[j], yb[j], capc=c)
        if ridge: s._ridge(F(T(-Le - .06, 0, yr + th - ridge * .55), R, np.cross(R, UP), 2 * Le + .12), ridge, ridge * 1.5, c)       # SCN-11：端头离破风板 4 厘米（原来 1 厘米，远看闪）
        if gw is not None:
            for eg in (-1, 1):
                n = R * eg; u = -np.cross(n, UP); a = T(eg * L2, 0, 0); p = lambda q, y: a + u * q + UP * y
                wq(M, p(-S2, ye), p(S2, ye), p(S2 * .5, ye + rise * .5), p(-S2 * .5, ye + rise * .5), u, n, gw, gc, ao(gc, .88)); wq(M, p(-S2 * .5, ye + rise * .5), p(S2 * .5, ye + rise * .5), p(0, yr), p(0, yr), u, n, gw, ao(gc, .88), ao(gc, .70))
                if gband is not None: blk(M, F(p(-S2, 0), u, n, 2 * S2), -.02, ye - .14, 2 * S2 + .04, .22, 0, .05, gband, faces="ftb")

    def _ridge(s, f, w, h, c):
        """屋脊：下宽上窄的一条 + 两头鬼瓦"""
        M = s.M; p = f.p; L = f.w; a, b = w * .85, w * .45
        for sg in (1, -1): M.slab(p(0, 0, sg * a), p(L, 0, sg * a), p(L, h, sg * b), p(0, h, sg * b), FLAT, ao(c, .78), lit(c, 1.1), n=f.n * sg + UP * .4)
        M.slab(p(0, h, b), p(L, h, b), p(L, h, -b), p(0, h, -b), FLAT, lit(c, 1.30), n=UP)
        for q, sg in ((0, -1), (L, 1)): M.slab(p(q, -.08, a * 1.2), p(q, -.08, -a * 1.2), p(q, h * 1.15, -b * 1.2), p(q, h * 1.15, b * 1.2), FLAT, ao(c, .86), n=f.u * sg)
        for q in (-.02, L - .10): blk(s.D, F(p(q, 0, -a * 1.1), f.u, f.n, 1), 0, -.05, .12, h * 1.5, 0, a * 2.2, lit(c, 1.1), faces="flrt")

    # ---- 四坡顶
    def hip(s, x0, x1, z0, z1, ye, rise, oe=.65, th=.14, layer=KAWARA, c=SLATE, sc=SOFFIT, bc=BROWN, caps=.30, raft=.6, gut=ALU, down=((), (), (), ()), ridge=.17):
        M = s.M; cx, cz = (x0 + x1) / 2, (z0 + z1) / 2; w, d = (x1 - x0) / 2, (z1 - z0) / 2; m = min(w, d); k = rise / m; y = ye - oe * k; r = max(w, d) - m; X = w >= d; R0, R1 = (V(cx - r, ye + rise, cz), V(cx + r, ye + rise, cz)) if X else (V(cx, ye + rise, cz + r), V(cx, ye + rise, cz - r)); t = UP * th
        P = [V(x0 - oe, y, z1 + oe), V(x1 + oe, y, z1 + oe), V(x1 + oe, y, z0 - oe), V(x0 - oe, y, z0 - oe)]; top = [(R1, R0), (R1, R1), (R0, R1), (R0, R0)] if X else [(R0, R0), (R1, R0), (R1, R1), (R0, R1)]
        for i, f in enumerate((S_, E_, N_, W_)):
            a, b = P[i], P[(i + 1) % 4]; q, e = top[i]; n = f[1]; q = (b + e) / 2 if q is e else q
            slope(M, a + t, b + t, q + t, e + t, layer, dim(c, .94), lit(c, 1.1)); M.slab(a, b, q, e, FLAT, ao(sc, .78), ao(sc, .6), n=-UP); M.slab(a, b, b + t, a + t, FLAT, dim(c, .86), c, n=n); s.eave(a, f[0], n, np.linalg.norm(b - a), k, oe, th, bc, raft * (1, 1.8, 0, 1.8)[i], caps if i == 0 else 0, gut, down[i], capc=c, cut=True)
            if ridge: e2 = R0 if (X and i in (0, 3)) or (not X and i in (0, 1)) else R1; M.beam(a + t * .9 + UP * .02, e2 + t * .9 + UP * .05, .20, .13, FLAT, lit(c, 1.08))
        if r > .05 and ridge: u = (R1 - R0) / np.linalg.norm(R1 - R0); s._ridge(F(R0 + UP * (th - .05) - u * .12, u, np.cross(u, UP), 2 * r + .24), ridge, ridge * 1.5, c)

    # ---- 单坡披檐：贴在墙 f 上，y = 檐外沿下皮，dr = 往墙里升多少，pr = 挑出
    def lean(s, f, a0, a1, y, pr, dr, layer=KAWARA, c=SLATE, sc=SOFFIT, bc=BROWN, th=.12, caps=.30, raft=.6, gut=ALU, down=(), yb=.05, ends=True, flash=True, wall=None):
        M, D = s.M, s.D; p = f.p; k = dr / pr; t = UP * th; a, b, d, e = p(a0, y, pr), p(a1, y, pr), p(a1, y + dr), p(a0, y + dr); slope(M, a + t, b + t, d + t, e + t, layer, dim(c, .95), lit(c, 1.1)); M.slab(a, b, d, e, FLAT, ao(sc, .78), ao(sc, .55), n=-UP); M.slab(a, b, b + t, a + t, FLAT, dim(c, .86), c, n=f.n)
        if ends:
            for q, v, sg in ((a, e, -1), (b, d, 1)): h = UP * (th + .07); o = UP * .05; M.slab(q - o, v - o, v - o + h, q - o + h, FLAT, bc, lit(bc, 1.08), n=f.u * sg)
        if flash: blk(D, f, a0, y + dr + th - .03, a1 - a0, .10, 0, .06, lit(c, 1.1), faces="ft")
        s.eave(a, f.u, f.n, a1 - a0, k, min(pr, 1.5), th, bc, raft, caps, gut, down, yb, capc=c, wall=pr if wall is None else wall)

    # ---- 平屋顶：女儿墙 + 压顶 + 防水层。墙本身由 wall() 一直砌到 y + ph
    def flat(s, x0, x1, z0, z1, y, ph, c=WHT, cap=WHT, rc=C(.60, .62, .63), th=.20):
        M = s.M; o = .05; M.flat((x0, y, z0), (x1, y, z0), (x1, y, z1), (x0, y, z1), UP, ROOFTAR, rc)
        for f in sides(x0, x1, z0, z1):
            p = f.p; h = y + ph; M.slab(p(-o, h + .06, o), p(f.w + o, h + .06, o), p(f.w - th, h + .06, -th), p(th, h + .06, -th), FLAT, lit(cap, 1.06), n=UP); M.slab(p(-o, h - .06, o), p(f.w + o, h - .06, o), p(f.w + o, h + .06, o), p(-o, h + .06, o), FLAT, ao(cap, .92), n=f.n); M.slab(p(th, y, -th), p(f.w - th, y, -th), p(f.w - th, h + .06, -th), p(th, h + .06, -th), FLAT, ao(c, .62), ao(c, .85), n=-f.n)
            s.D.slab(p(0, h - .06, 0), p(f.w, h - .06, 0), p(f.w + o, h - .06, o), p(-o, h - .06, o), FLAT, ao(cap, .5), n=-UP)

    # ---- 围墙：p0 → p1（x, z），外侧 = 走向的右手边（u = +x 时朝 +z）。piers = 墩子位置（沿墙米数）；holes = 花格孔间距
    def fence(s, p0, p1, h=1.5, layer=BLOCKWALL, c=C(.90, .88, .84), th=.16, piers=(), holes=1.6, cap=True, ph=.16, hy=.62, capc=None, solid=True, pw=.46, ends=(1, 1)):
        M = s.M; a, b = V(p0[0], 0, p0[1]), V(p1[0], 0, p1[1]); L = np.linalg.norm(b - a); u = (b - a) / L; n = np.cross(u, UP); f = F(a, u, n, L); g = F(b - n * th, -u, -n, L); capc = lit(c, 1.04) if capc is None else capc; yaw = np.arctan2(-u[2], u[0])
        if abs(n[0]) > .99: s.fside.append((int(np.sign(n[0])), a[0], min(a[2], b[2]), max(a[2], b[2])))
        M.face(f.p(0, -1.6), f.u, L, 2.0, f.n, layer, ao(c, .7), ao(c, .84)); M.face(f.p(0, .4), f.u, L, h - .4, f.n, layer, ao(c, .84), c); M.face(g.p(0, 0), g.u, L, h, g.n, layer, ao(c, .78), c)      # 里侧脚下是院子铺装，一片就够
        if cap: blk(M, f, -.02, h, L + .04, .09, -th - .04, .04, capc, faces="ftb" + ("l" if ends[0] else "") + ("r" if ends[1] else "")); M.slab(f.p(0, h, -th - .04), f.p(L, h, -th - .04), f.p(L, h + .09, -th - .04), f.p(0, h + .09, -th - .04), FLAT, capc, n=-n)
        for q, e, sg in ((0, ends[0], -1), (L, ends[1], 1)):
            if not e or any(abs(q - a) < pw / 2 + .05 for a in piers): continue      # 墩子包着的墙头不画（SCN-11）
            if abs(u[0]) > .99: p, r = f.p(q, 0), f.p(q, 0, -th); s.fend.append((int(np.sign(u[0] * sg)), p[0], min(p[2], r[2]), max(p[2], r[2]), -1.6, h, ao(c, .80), ao(c, .9))); continue
            M.slab(f.p(q, -1.6, -th), f.p(q, -1.6), f.p(q, h), f.p(q, h, -th), FLAT, ao(c, .80), ao(c, .9), n=u * sg)
        for q in piers: s.pier(f.p(q, 0, -th / 2), h + ph, pw, layer, c, capc, yaw)
        if holes:
            m = int((L - .8) / holes)
            for i in range(m): s.lace(f, L / 2 + (i - (m - 1) / 2) * holes, hy, c)
        if solid: q = f.p(L / 2, 0, -th / 2); M.solid((q[0], -1.6, q[2]), (L, max(h, 1.35) + 1.6, .5), yaw)
        return f

    def lace(s, f, a, y, c, w=.40, h=.26):
        """花格孔：深洞 + 三瓣扇形"""
        D = s.D; p = f.p; t = .032; D.slab(p(a - w / 2, y, t), p(a + w / 2, y, t), p(a + w / 2, y + h, t), p(a - w / 2, y + h, t), FLAT, C(.14, .14, .17), C(.10, .10, .13), n=f.n); t = .048; cc = ao(c, .92)
        for x0, x1, x2, x3 in ((-.5, -.38, -.06, -.12), (.5, .38, .06, .12)): D.slab(p(a + x0 * w, y + h * .45, t), p(a + x1 * w, y + h * .72, t), p(a + x2 * w, y + h * .12, t), p(a + x3 * w, y, t), FLAT, cc, n=f.n)
        D.slab(p(a - .06 * w, y, t), p(a + .06 * w, y, t), p(a + .06 * w, y + h, t), p(a - .06 * w, y + h, t), FLAT, cc, n=f.n)

    def pier(s, p, h, w=.4, layer=BLOCKWALL, c=WHT, capc=WHT, yaw=0.0, solid=True):
        M = s.M; p = np.asarray(p, float); M.box(p - UP * 1.6, (w, 1.6 + h, w), yaw, layer, ao(c, .76), c, top=FLAT); q = w / 2 + .05; cy, sy = np.cos(yaw), np.sin(yaw); X = V(cy, 0, -sy); Z = V(sy, 0, cy); I = [p + X * a + Z * b + UP * (h + .10) for a, b in ((-q, q), (q, q), (q, -q), (-q, -q))]; T = p + UP * (h + .19)
        for i, n in enumerate((Z, X, -Z, -X)): a, b = I[i], I[(i + 1) % 4]; M.slab(a - UP * .10, b - UP * .10, b, a, FLAT, ao(capc, .9), capc, n=n); M.slab(a, b, (b + T) / 2, T, FLAT, lit(capc, 1.08), n=UP + n * .3)
        if solid: M.solid((p[0], -1.6, p[2]), (max(w, .5), max(h, 1.35) + 1.6, max(w, .5)), yaw)

    # ---- 近景小件 -------------------------------------------------------------------------------------------------
    def ac(s, f, a, y, shelf=True, pipe=None, c=C(.91, .91, .89), g=None):
        """空调外机 0.9×0.64×0.34：风扇网罩、侧格栅、贴纸、托架、冷媒管"""
        D = s.D if g is None else g; w, h, d = .90, .64, .34; t = .06; T = t + d; blk(D, f, a, y, w, h - .03, t, T, c, faces="flrb"); D.slab(f.p(a, y + h - .03, T), f.p(a + w, y + h - .03, T), f.p(a + w, y + h, T - .03), f.p(a, y + h, T - .03), FLAT, lit(c, 1.1), n=f.n + UP); D.slab(f.p(a, y + h, t), f.p(a + w, y + h, t), f.p(a + w, y + h, T - .03), f.p(a, y + h, T - .03), FLAT, lit(c, 1.05), n=UP); cc = f.p(a + .33, y + .31, T + .034); disc(D, cc, f.u, UP, .27, 10, C(.20, .21, .25)); disc(D, cc + f.n * .03, f.u, UP, .07, 4, C(.60, .62, .64))
        for i in range(3): b = i * np.pi / 3; e = f.u * np.cos(b) + UP * np.sin(b); v = np.cross(f.n, e) * .010; o = cc + f.n * .018; D.slab(o - e * .26 - v, o + e * .26 - v, o + e * .26 + v, o - e * .26 + v, FLAT, C(.66, .68, .70), n=f.n)
        for i in range(4): D.face(f.p(a + .66, y + .10 + i * .095, T + .034), f.u, .18, .036, f.n, FLAT, C(.34, .36, .40))
        s.stick(f, a + .67, y + .49, .10, .10, T + .034, "sticker_ac", g=D)
        if shelf:
            for x in (.12, .72): blk(D, f, a + x, y - .05, .05, .05, 0, T, C(.55, .57, .60), faces="flr"); bar(D, f.p(a + x + .025, y - .04, T - .06), f.p(a + x + .025, y - .34, .02), .018, C(.55, .57, .60))
        else:
            for x in (.10, .70): blk(D, f, a + x, y - .08, .12, .08, .04, T + .02, C(.45, .46, .48), faces="flr")
        if pipe is not None: blk(D, f, a + w + .04, y + .12, .075, pipe - y - .12, .0, .07, ao(c, .95), faces="flrt"); blk(D, f, a + w - .02, y + .10, .135, .08, .0, .10, c, faces="ftbr")

    def meter(s, f, a, y, k=0):
        """k = 0 电表 1 配电箱（带警示贴）2 燃气表"""
        D = s.D; pc = C(.62, .63, .66)
        if k == 0: blk(D, f, a, y, .24, .36, 0, .13, C(.80, .82, .82)); D.face(f.p(a + .04, y + .15, .145), f.u, .16, .15, f.n, FLAT, C(.24, .27, .32), C(.36, .40, .45)); bar(D, f.p(a + .12, y, .05), f.p(a + .12, y - .5, .05), .018, pc); bar(D, f.p(a + .12, y + .36, .05), f.p(a + .12, y + 1.0, .05), .018, pc)
        elif k == 1: blk(D, f, a, y, .46, .62, 0, .18, C(.84, .85, .84)); blk(D, f, a - .02, y + .62, .50, .04, 0, .22, C(.90, .90, .89)); D.face(f.p(a + .225, y + .03, .192), f.u, .012, .54, f.n, FLAT, C(.40, .42, .45)); s.stick(f, a + .06, y + .14, .13, .13, .20, "sticker_meter"); bar(D, f.p(a + .34, y, .07), f.p(a + .34, .02, .07), .028, pc)
        else: blk(D, f, a, y, .26, .30, .03, .20, C(.86, .85, .78)); D.face(f.p(a + .05, y + .16, .212), f.u, .16, .08, f.n, FLAT, C(.20, .22, .26)); [bar(D, f.p(a + x, y, .11), f.p(a + x, .02, .11), .020, C(.78, .77, .70)) for x in (.06, .20)]

    def vent(s, f, a, y, c=ALU): blk(s.D, f, a, y, .20, .17, 0, .13, c); s.D.face(f.p(a + .03, y + .012, .138), f.u, .14, .05, f.n, FLAT, C(.25, .26, .29))
    def lamp(s, f, a, y, c=BRONZE): blk(s.D, f, a - .05, y + .05, .10, .05, 0, .16, c); blk(s.D, f, a - .065, y - .16, .13, .21, .05, .18, C(1.0, .90, .68, .45), faces="fblr"); s.M.lamps.append(tuple(f.p(a, y - .05, .25)))
    def plate(s, f, a, y, k=0):
        """表札 + 对讲机"""
        blk(s.D, f, a, y, .26, .14, 0, .03, C(.30, .26, .24), faces="ftb"); s.stick(f, a + .015, y + .01, .23, .12, .042, "nameplate_%d" % ((s.seed + k) % 6)); blk(s.D, f, a + .06, y - .24, .12, .18, 0, .035, C(.86, .86, .85), faces="ftb"); s.D.face(f.p(a + .085, y - .15, .046), f.u, .07, .05, f.n, FLAT, C(.18, .20, .24))
    def mail(s, f, a, y, c=REDP): blk(s.D, f, a, y, .34, .30, 0, .20, c); blk(s.D, f, a - .015, y + .30, .37, .045, 0, .23, lit(c, 1.12)); s.D.face(f.p(a + .05, y + .20, .212), f.u, .24, .035, f.n, FLAT, C(.10, .10, .12))
    def wire(s, f, a, y0, y1, c=C(.74, .74, .74)): blk(s.D, f, a, y0, .035, y1 - y0, 0, .03, c, faces="flr")

    def pot(s, x, z, sc=1.0, kind=0, y=0.0, c=None, plant=None):
        """盆栽：kind 0 方陶盆 1 圆灰盆；plant 0 灌木 1 花 2 草状 3 小树"""
        D, r = s.D, s.r; plant = int(r.integers(0, 4)) if plant is None else plant; c = (TERRA if kind == 0 else C(.60, .62, .64)) if c is None else c; h = .34 * sc; w = .20 * sc; k = 4 if kind == 0 else 7; rot = np.pi / 4 + float(r.uniform(-.2, .2)); p = V(x, y, z)
        D.prism(p, k, w * .74, w, h, FLAT, ao(c, .72), c, cap=False, smooth=kind != 0, rot=rot); D.prism(p + UP * h, k, w * 1.14, w * 1.14, .05 * sc, FLAT, lit(c, 1.05), lit(c, 1.12), smooth=False, rot=rot, cap=False); t = np.arange(4) * np.pi / 2 + rot; Q = [p + V(np.cos(a) * w * 1.12, h + .045 * sc, np.sin(a) * w * 1.12) for a in t]; D.slab(*Q, FLAT, C(.24, .17, .14), n=UP); lo, hi = LEAF[int(r.integers(0, 3))]; b = h + .02
        if plant == 3:
            bar(D, p + UP * b, p + UP * (b + .55 * sc), .018 * sc, C(.36, .26, .20))
            for i in range(7): a = i * 2.4; q = .17 * sc; D.card(p + V(np.cos(a) * q, b + (.36 + i * .10) * sc, np.sin(a) * q), .50 * sc, i % 2, V(np.cos(a), .5 + i * .1, np.sin(a)), mix(lo, hi, i / 9), mix(lo, hi, .35 + i / 10))
        elif plant == 2:
            for i in range(4): a = i * 1.6; D.card(p + V(np.cos(a) * .08, b + .24 * sc, np.sin(a) * .08), .62 * sc, 5 if i < 3 else 6, V(np.cos(a) * .4, 1, np.sin(a) * .4), _st(lo), _st(hi))
        else:
            for i in range(5): a = i * 2.2; q = .11 * sc; D.card(p + V(np.cos(a) * q, b + (.10 + .07 * i) * sc, np.sin(a) * q), .40 * sc, i % 2, V(np.cos(a), .9, np.sin(a)), mix(lo, hi, i / 7), mix(lo, hi, .4 + i / 8))
            if plant == 1:
                fc = PETALS[int(r.integers(0, 4))]
                for i in range(3): a = i * 2.1 + .5; D.card(p + V(np.cos(a) * .12 * sc, b + (.30 + .05 * i) * sc, np.sin(a) * .12 * sc), .28 * sc, 2 + i % 2, V(np.cos(a), 1.2, np.sin(a)), *fc)

    def planter(s, x, z, L, yaw=0.0, y=0.0, c=TERRA, flowers=True, h=.30, w=.30):
        D, r = s.D, s.r; D.tub((x, y, z), (L, h - .05, w), yaw, FLAT, ao(c, .72), c); D.box((x, y + h - .05, z), (L + .05, .05, w + .05), yaw, FLAT, lit(c, 1.06), top=FLAT, topc=C(.24, .17, .14)); cy, sy = np.cos(yaw), np.sin(yaw); n = max(3, int(L / .26)); lo, hi = LEAF[int(r.integers(0, 3))]
        for i in range(n): q = -L / 2 + L * (i + .5) / n; D.card((x + cy * q, y + h + .10 + .05 * (i % 2), z - sy * q), .42, i % 2, (.2, 1, .5), mix(lo, hi, .2), mix(lo, hi, .8))
        if flowers:
            fc = PETALS[int(r.integers(0, 3))]
            for i in range(n): q = -L / 2 + L * (i + .3) / n; D.card((x + cy * q, y + h + .22, z - sy * q + .05), .26, 2 + i % 2, (.1, 1, .5), *fc)

    def bush(s, x, y, z, rx, ry, rz, k, sz=.55, pal=None, cells=(0, 1), g=None):
        lo, hi = LEAF[int(s.r.integers(0, 3))] if pal is None else pal; (s.D if g is None else g).crown((x, y, z), (rx, ry, rz), k, sz, cells, lo, hi, s.r, y0=-.35, inner=.5)

    def vine(s, f, a0, a1, y0, y1, n, t=.10, sz=.46, pal=IVY, hang=False):
        """爬藤：叶卡沿墙往上爬，上稀下密（hang = 从上往下垂）"""
        r = s.r; cols = max(2, int((a1 - a0) / .55)); top = [r.uniform(.60, 1.0) for _ in range(cols)]
        for i in range(n): j = int(r.integers(0, cols)); v = r.uniform(0, 1) ** 1.25 * top[j]; yy = y1 - (y1 - y0) * v if hang else y0 + (y1 - y0) * v; aa = a0 + (a1 - a0) * (j + r.uniform(.1, .9)) / cols; k = r.uniform(.0, .55); s.D.card(f.p(aa, yy, t + r.uniform(-.03, .05)), sz * r.uniform(.8, 1.2), 7, f.n + UP * .5 + f.u * r.uniform(-.3, .3), mix(*pal, k), mix(*pal, k + .42))

    def laundry(s, f, a0, a1, y, t, n=5):
        """晾衣杆 + 衣服（前后两面）"""
        D, r = s.D, s.r; bar(D, f.p(a0 - .15, y, t), f.p(a1 + .15, y, t), .016, C(.80, .84, .88)); P = [C(.93, .93, .95), C(.42, .60, .80), C(.92, .70, .66), C(.95, .86, .60), C(.50, .52, .60), C(.62, .78, .70)]; x = a0; i = 0; c0 = int(r.integers(0, 6))
        while x < a1 - .3 and i < n:
            w = float(r.uniform(.36, .62)); h = float(r.uniform(.45, .78)); c = P[(c0 + i) % 6]; sw = float(r.uniform(-.05, .05)); w = min(w, a1 - x)
            for sg in (1, -1): D.slab(f.p(x, y - h, t + sw + sg * .012), f.p(x + w, y - h, t + sw * .5 + sg * .012), f.p(x + w, y + .01, t + sg * .012), f.p(x, y + .01, t + sg * .012), FLAT, ao(c, .86), c, n=f.n * sg)
            if i % 2 == 0:                                    # T 恤的袖子
                for e, q in ((x, -1), (x + w, 1)): D.slab(f.p(e, y - .24, t + .012), f.p(e + q * .13, y - .20, t + .012), f.p(e + q * .13, y - .04, t + .012), f.p(e, y + .01, t + .012), FLAT, ao(c, .92), n=f.n)
                x += .08
            x += w + float(r.uniform(.10, .26)); i += 1

    def rail(s, p0, p1, h=1.0, c=BRONZE, gap=.16, r=.016, main=True, top=.045, low=.09):
        """竖条栏杆：上横杆进 main，竖条进 det"""
        a, b = np.asarray(p0, float), np.asarray(p1, float); L = np.linalg.norm((b - a)[[0, 2]]); n = max(2, int(L / gap)); (s.M if main else s.D).beam(a + UP * h, b + UP * h, top, top * 1.1, FLAT, c); s.D.beam(a + UP * low, b + UP * low, .035, .035, FLAT, c)
        for i in range(n + 1): q = a + (b - a) * i / n; e = i % 8 == 0 or i == n; bar(s.D, q + UP * (0 if e else low), q + UP * h, r * (1.9 if e else 1), c, 4 if e else 3)

    def stairs(s, p0, d, w, n, rise, run, c=BRONZE, tc=C(.50, .50, .53), rails=(1, 1), solid=True):
        """钢楼梯：p0 = 起步中点，d = 水平方向"""
        M, D = s.M, s.D; p = np.asarray(p0, float); d = np.asarray(d, float); r = np.cross(d, UP); top = p + d * run * n + UP * rise * n
        for sg in (-1, 1): e = r * sg * w / 2; M.beam(p + e + UP * .02, top + e + UP * .02, .05, .24, FLAT, c)
        for i in range(n): q = p + d * run * i + UP * rise * (i + 1); a, b = q - r * w / 2, q + r * w / 2; e = d * (run + (.02 if i < n - 1 else -.02)); M.slab(a, b, b + e, a + e, FLAT, lit(tc, 1.12), n=UP); M.slab(a - UP * .05, b - UP * .05, b, a, FLAT, ao(tc, .95), n=-d); M.slab(a - UP * .05, b - UP * .05, b - UP * .05 + e, a - UP * .05 + e, FLAT, ao(tc, .55), n=-UP)
        for sg, on in zip((-1, 1), rails):
            if on:
                e = r * sg * w / 2; M.beam(p + e + UP * 1.0, top + e + UP * 1.0, .05, .05, FLAT, lit(c, 1.1)); D.beam(p + e + UP * .55, top + e + UP * .55, .03, .03, FLAT, c)
                for i in range(0, 2 * n + 1, 3): q = p + e + (top - p) * i / (2 * n); bar(D, q, q + UP * 1.0, .016, c)
        if solid: c0 = (p + top) / 2; M.solid((c0[0], p[1], c0[2]), (run * n, rise * .6, w), np.arctan2(-d[2], d[0]), rise * n)

    def tank(s, x, y, z, c=C(.86, .87, .84)):
        """高置水箱：架子 + 圆水箱 + 箍 + 出水管"""
        M, D = s.M, s.D; M.prism((x, y + .55, z), 10, .78, .78, 1.25, FLAT, ao(c, .80), c, cap=False); M.prism((x, y + 1.80, z), 10, .80, .28, .20, FLAT, lit(c, 1.06)); M.box((x, y + .42, z), (1.7, .13, 1.7), 0, FLAT, C(.56, .58, .60))
        for i in range(4): bar(D, (x + (-.7, .7)[i % 2], y, z + (-.7, .7)[i // 2]), (x + (-.7, .7)[i % 2], y + .42, z + (-.7, .7)[i // 2]), .07, C(.46, .48, .50), 4)
        for q in (1.1,): D.prism((x, y + q, z), 10, .81, .81, .05, FLAT, ao(c, .7), cap=False)
        bar(D, (x - .5, y + .12, z + .6), (x - .5, y + .12, z + 1.9), .045, ALU, 4)

    def antenna(s, x, y, z, h=2.2, yaw=.5):
        """八木天线"""
        D = s.D; c = C(.66, .68, .72); bar(D, (x, y, z), (x, y + h, z), .022, c, 4); d = V(np.cos(yaw), 0, np.sin(yaw)); r = V(-d[2], 0, d[0]); o = V(x, y + h - .15, z); bar(D, o - d * .55, o + d * .75, .014, c)
        for i in range(5): q = o + d * (-.5 + i * .29); e = .34 - i * .03; bar(D, q - r * e, q + r * e, .009, c)
        for i in range(2): a = i * 2.6 + .4; bar(D, (x, y + h * .62, z), (x + np.cos(a) * .9, y + .02, z + np.sin(a) * .9), .006, C(.5, .5, .52))

    def dish(s, f, a, y, t=.28):
        """卫星锅"""
        D = s.D; c = C(.90, .90, .88); bar(D, f.p(a, y - .2, 0), f.p(a, y, t), .022, ALU); n = f.n * .8 + UP * .45 + f.u * .35; n /= np.linalg.norm(n); u = np.cross(UP, n); u /= np.linalg.norm(u); v = np.cross(n, u); o = f.p(a, y + .05, t + .05); disc(D, o, u, v, .30, 10, lit(c, 1.03)); disc(D, o - n * .03, -u, v, .30, 10, ao(c, .7)); bar(D, o - v * .28, o + n * .34, .011, ALU); bar(D, o + n * .30, o + n * .40, .035, C(.8, .8, .8), 4)

    def step(s, x0, x1, z0, z1, y0, y1, c=C(.74, .73, .71), layer=FLAT, g=None, solid=True, bed=None):
        """台阶 / 台子（带亮边）；bed = (x0, x1, z0, z1, 颜色) 顶上嵌的土"""
        cx, cz = (x0 + x1) / 2, (z0 + z1) / 2; g = s.M if g is None else g; g.bevel((cx, y0, cz), (x1 - x0, y1 - y0, z1 - z0), 0, layer, c, .025, bed=None if bed is None else (bed[0] - cx, bed[1] - cx, bed[2] - cz, bed[3] - cz, bed[4]))
        if solid and g is s.M: s.M.solid(((x0 + x1) / 2, y0, (z0 + z1) / 2), (x1 - x0, y1 - y0, z1 - z0))

    def balcony(s, f, a0, a1, y, pr, kind="bars", c=CONC, rc=BRONZE, th=.16, h=1.05, gap=.16, ends=True):
        """阳台：楼板 + 三面栏杆（bars 竖条 / panel 实心板）"""
        M, D, p = s.M, s.D, f.p; blk(M, f, a0, y - th, a1 - a0, th, 0, pr, c); blk(D, f, a0 - .02, y - .03, a1 - a0 + .04, .05, pr - .02, pr + .03, lit(c, 1.08), faces="ftb")
        if kind == "bars":
            e = .05; s.rail(p(a0 + e, y, pr - e), p(a1 - e, y, pr - e), h, rc, gap)
            for a in (a0 + e, a1 - e) if ends else (): s.rail(p(a, y, .02), p(a, y, pr - e), h, rc, gap)
        else:
            e = .09
            for q0, q1, n in ((p(a0, y, pr), p(a1, y, pr), f.n), (p(a0, y, 0), p(a0, y, pr), -f.u), (p(a1, y, pr), p(a1, y, 0), f.u)): M.slab(q0, q1, q1 + UP * h, q0 + UP * h, FLAT if kind == "panel" else kind, ao(rc, .90), rc, n=n); M.slab(q0 - n * e, q1 - n * e, q1 - n * e + UP * h, q0 - n * e + UP * h, FLAT, ao(rc, .72), n=-n); M.slab(q0 + UP * h, q1 + UP * h, q1 + UP * h - n * e, q0 + UP * h - n * e, FLAT, lit(rc, 1.06), n=UP)

    def pack(s): s.finish(); return {"main": s.M, "det": s.D}


# ==================================================================================================== 小工具
def yard(h, x0, x1, z0, z1, y=.04, layer=SLAB, c=C(.80, .79, .77)):
    """院子 / 门前铺装：薄台，四周做到 −1.6（坡地也不露空）"""
    h.M.box(((x0 + x1) / 2, -1.6, (z0 + z1) / 2), (x1 - x0, 1.6 + y, z1 - z0), 0, FLAT, C(.50, .50, .51), C(.66, .66, .66), top=layer, topc=c, sides=1); h.yside += [(sg, x, z0, z1, -1.6, y, C(.50, .50, .51), C(.66, .66, .66)) for sg, x in ((1, x1), (-1, x0))]; h.M.solid(((x0 + x1) / 2, -1.6, (z0 + z1) / 2), (x1 - x0, 1.6 + y, z1 - z0))


def posts(h, f, As, y0, y1, w, t, c, g=None, layer=WOOD):
    for a in As: blk(h.M if g is None else g, f, a - w / 2, y0, w, y1 - y0, 0, t, c, layer, faces="flr")


def recess(h, f, a, y, w, hh, dp, layer, c, wins=(), **k):
    """内凹门廊：洞口交给 wall(…)（img=None），这里砌里面那道墙"""
    h.wall(F(f.p(a, 0, -dp), f.u, f.n, w), y, y + hh, layer, c, wins, top=.6, tk=.45, **k)


def pent(h, b, y, c):
    """屋顶楼梯间：压顶一圈 + 墙脚线"""
    for f in b: blk(h.M, f, -.08, y, f.w + .16, .14, -.05, .08, c, faces="ftb")


def mullions(h, f, a, y, w, hh, n, c, t=.05): [blk(h.D, f, a + w * i / n - .03, y, .06, hh, -.05, t, c, faces="flr") for i in range(n + 1)]


# ==================================================================================================== 1 白灰墙黑瓦日式二层
def home_white(h):
    c = h.pick(C(.93, .92, .89), C(.91, .88, .81), C(.88, .90, .90)); bc = h.pick(C(.58, .43, .32), C(.44, .32, .26), C(.66, .51, .38)); rf = C(.50, .53, .58); x0, x1, z0, z1 = -4.7, 4.7, -10.1, -3.2; Y = 6.0; S, N, E, Wt = sides(x0, x1, z0, z1); M, D = h.M, h.D
    yard(h, -5.4, 5.4, -10.9, 0, .04, SLAB); h.plinth(x0, x1, z0, z1, .30)
    # 正面：右半是玄关，左半被前屋挡住；二层一排带格栅的长窗
    up = [W(.75, 3.95, 4.3, 1.35, h.win(), fc=bc, sash=4, dp=.18, case=False, sill=False), W(6.0, 4.0, 2.4, 1.25, h.win(), fc=bc, dp=.18)]
    h.wall(S, 3.0, Y, PLASTER, c, up, foot=0)
    h.wall(S, .0, 3.0, PLASTER, c, [W(5.75, .18, 1.75, 2.15, "door_slide_0", fc=bc, sash=2, sill=False, dp=.30), W(8.1, .9, .85, 1.35, "win_shoji", fc=bc, grid=5, sill=True, dp=.12)], a0=5.3, top=.35)
    blk(D, S, .65, 3.72, 4.5, .10, 0, .42, bc, WOOD); h.rail(S.p(.70, 3.82, .38), S.p(5.10, 3.82, .38), .62, bc, .24, .018); posts(h, S, (.72, 1.83, 2.9, 3.97, 5.06), 3.82, 5.4, .10, .10, bc, D)
    h.wall(E, 0, Y, PLASTER, c, [W(1.0, 1.0, 1.3, 1.1, h.win(), dp=.14), W(4.4, 1.5, .7, .7, "win_frost", sash=1, dp=.12), W(1.6, 4.0, 1.5, 1.15, h.win(), dp=.14), W(4.7, 4.1, 1.1, .95, h.win(), dp=.14)])
    h.wall(Wt, 0, Y, PLASTER, c, [W(1.4, 1.0, 1.5, 1.1, h.win(), dp=.14), W(4.4, 1.5, .7, .7, "win_frost", sash=1, dp=.12), W(2.6, 4.0, 1.6, 1.15, h.win(), dp=.14)])
    h.wall(N, 0, Y, PLASTER, c, [W(.9, .25, .85, 2.0, "door_home_3", sash=1, dp=.12, sill=False), W(2.6, 1.1, 1.5, 1.0, h.win(), dp=.12), W(5.8, 1.5, .8, .6, "win_frost", dp=.12), W(1.4, 4.0, 1.6, 1.1, h.win(), dp=.12), W(5.4, 4.0, 1.6, 1.1, h.win(), dp=.12)])
    # 露明木构：角柱、腰梁、檐梁
    for f in (E, Wt): blk(M, f, -.03, 2.95, f.w + .06, .20, 0, .06, bc, WOOD, "ftb"); blk(M, f, 0, 0.30, .18, 5.6, 0, .05, bc, WOOD, "flr"); blk(M, f, f.w - .18, .30, .18, 5.6, 0, .05, bc, WOOD, "flr"); blk(M, f, 3.5, .3, .14, 5.6, 0, .04, bc, WOOD, "flr")
    blk(M, S, 0, 5.62, S.w, .20, 0, .07, bc, WOOD, "fb"); blk(M, S, -.03, 3.1, .21, 2.6, 0, .07, bc, WOOD, "flr"); blk(M, S, S.w - .18, .3, .18, 5.4, 0, .07, bc, WOOD, "flr"); blk(M, S, 5.35, 3.4, .16, 2.3, 0, .06, bc, WOOD, "flr")
    h.gable(x0, x1, z0, z1, Y, 2.0, "x", .75, .55, layer=KAWARA, c=rf, bc=bc, gw=PLASTER, gc=c, gband=bc, gut=GUT, down=((.68, (9.8, 3.9)), (.68,)))
    # 左前屋：格栅墙 + 爬藤 + 绣球花坛
    w0, w1, zf = -4.7, .55, -1.35; fs, _, fe, fw = sides(w0, w1, z1, zf); H1 = 2.92
    h.wall(fs, 0, H1, PLASTER, c, [W(.45, .45, 3.35, 2.1, "win_shoji", dp=.30, fc=bc, sash=3, case=False, sill=False), W(4.15, .95, .75, 1.4, "win_shoji", dp=.14, fc=bc, sash=1, grid=4)], top=.3)
    for f, sg in ((fe, 0), (fw, 1)): h.wall(f, 0, H1, PLASTER, c, [W(.62, 1.05, .70, 1.05, "win_shoji", fc=bc, sash=1, flush=True, sill=False)] if sg else (), top=.2); q = (0, f.w) if sg == 0 else (f.w, 0); wq(M, f.p(min(q), H1), f.p(max(q), H1), f.p(f.w if sg == 0 else 0, H1 + .82), f.p(f.w if sg == 0 else 0, H1 + .82), f.u, f.n, PLASTER, ao(c, .7), ao(c, .6))
    blk(M, fw, 0, 2.60, fw.w, .20, 0, .06, bc, WOOD, "ftb"); blk(M, fw, fw.w - .18, .30, .18, 2.3, 0, .05, bc, WOOD, "fl"); blk(M, fw, 0, .30, fw.w - .18, .55, 0, .04, ao(bc, .9), PLANK_V, "ft")
    blk(M, fs, 0, 2.60, fs.w, .22, 0, .10, bc, WOOD, "ftb"); posts(h, fs, (.12, 3.98, fs.w - .12), .30, 2.6, .20, .10, bc)
    for i in range(13): blk(D, fs, .52 + i * .26, .45, .075, 2.12, -.06, .05, bc, faces="flr")
    M.face(fs.p(.45, .45, -.10), fs.u, 3.35, 2.1, fs.n, LATTICE, lit(bc, 1.1), ao(bc, .9)); [blk(D, fs, .45, y, 3.35, .06, .02, .07, lit(bc, .9), faces="ftb") for y in (.55, 1.45, 2.32)]
    h.lean(S, -.45, 5.65, 2.62, 2.62, 1.12, c=rf, bc=bc, down=(.25,), gut=GUT, wall=.77); h.lean(S, 5.65, 9.85, 2.72, 1.35, .58, c=rf, bc=bc, down=(3.95,), gut=GUT)
    M.beam(V(*S.p(5.65, 2.8, 2.62)), V(*S.p(5.65, 3.92, 0)), .22, .20, FLAT, lit(rf, 1.1))
    yz = -.22; h.step(-4.9, .55, zf, yz, .04, .38, C(.85, .84, .81), g=M, bed=(-4.75, .4, zf, yz - .14, C(.30, .22, .17))); h.vine(fs, .55, 3.7, .5, 2.45, 36, .16, .50)
    for i, x in enumerate((-4.3, -3.3, -2.2, -1.2, -.2)): h.bush(x, .60, -.80, .46, .30, .26, 5, .48); h.bush(x + .45, .50, -.52, .44, .12, .10, 4, .34); h.bush(x + .1, .80, -.60, .36, .20, .24, 3, .30, PETALS[(h.seed + i % 2 * 3) % 4 if h.seed % 4 != 2 else i % 2], (2, 3))
    # 玄关：台阶、门灯、表札、信箱
    h.step(.95, 2.75, -3.2, -2.45, .04, .18, C(.66, .66, .67)); h.lamp(S, 7.75, 2.1); h.plate(S, 7.72, 1.45); h.pot(3.1, -2.7, 1.0, 0, .04, plant=3); h.pot(.82, -2.75, .8, 0, .04, plant=1)
    h.fence((2.7, -.28), (5.4, -.28), 1.45, piers=(.2, 2.5)); h.fence((5.4, -.35), (5.4, -10.8), 1.45, holes=0, ends=(0, 1)); h.mail(F((2.7, 0, -.28), *S_, 2.7), .62, .95); h.bush(4.0, 1.1, -1.1, 1.0, .8, .55, 10, .75); h.M.marks.append(("shrub", (4.0, .04, -1.3)))
    h.ac(E, 2.6, .16, False, 2.5); h.ac(Wt, 5.2, 4.0); h.meter(E, .25, 1.45, 0); h.meter(E, 3.7, .75, 2); h.vent(E, 5.6, 2.35); h.vent(N, 4.6, 2.3); h.ac(N, 7.2, .16, False, 2.6); h.antenna(-2.5, 8.05, -6.8, 1.7); h.dish(E, .6, 5.0)
    h.body(x0, x1, z0, z1, Y + 1.0); h.body(w0, w1, z1, zf, 3.2)


# ==================================================================================================== 2 深褐竖木板 + 室外楼梯
def home_timber(h):
    c = h.pick(C(.58, .43, .34), C(.44, .41, .42), C(.70, .52, .37)); pc = h.pick(C(.72, .55, .39), C(.64, .50, .39), C(.46, .34, .27)); rf = h.pick(C(.64, .33, .28), C(.36, .39, .45), C(.42, .50, .44)); x0, x1, z0, z1 = -3.1, 4.3, -10.0, -2.0; Y = 5.9; S, N, E, Wt = sides(x0, x1, z0, z1); M, D = h.M, h.D
    yard(h, -4.9, 4.9, -10.9, 0, .04, SLAB); h.plinth(x0, x1, z0, z1, .35, C(.72, .71, .69))
    h.wall(S, 0, Y, PLANK_V, c, [W(.75, .22, 1.0, 2.1, "door_home_0", fc=pc, sash=1, sill=False, dp=.55), W(3.1, .85, 3.5, 1.45, h.win(), sash=4, dp=.18), W(.85, 3.95, 1.0, 1.1, h.win(), dp=.16), W(3.4, 3.3, 3.0, 2.0, h.win(), sash=4, dp=.18, sill=False, fc=ALU)])
    h.wall(Wt, 0, Y, PLANK_V, c, [W(1.2, 1.1, 1.3, .9, h.win()), W(3.3, 3.12, .9, 2.0, "door_home_3", fc=pc, sash=1, sill=False, dp=.14), W(5.6, 4.0, 1.4, 1.1, h.win())])
    h.wall(E, 0, Y, PLANK_V, c, [W(.9, 1.0, 1.6, 1.2, h.win()), W(4.2, 1.6, .7, .6, "win_frost", sash=1), W(6.0, 1.0, 1.3, 1.1, h.win()), W(1.3, 4.0, 1.5, 1.1, h.win()), W(5.4, 4.0, 1.5, 1.1, h.win())])
    h.wall(N, 0, Y, PLANK_V, c, [W(.8, .25, .85, 2.0, "door_home_1", sash=1, sill=False, dp=.12), W(2.6, 1.1, 1.4, 1.0, h.win(), dp=.12), W(5.4, 1.5, .8, .6, "win_frost", dp=.12), W(1.0, 4.0, 1.5, 1.1, h.win(), dp=.12), W(4.8, 4.0, 1.5, 1.1, h.win(), dp=.12)])
    # 浅木色框架：角柱、层间梁、门边柱
    for f in (S, N, E, Wt): blk(M, f, -.04, 2.86, f.w + .08, .26, 0, .07, pc, WOOD, "ftb"); posts(h, f, (.10, f.w - .10), .35, Y, .20, .06, pc)
    posts(h, S, (2.35,), .35, Y, .16, .06, pc); posts(h, S, (2.95, 6.75), .35, 2.86, .14, .05, pc, D); posts(h, E, (3.5,), .35, Y, .14, .05, pc, D)
    h.gable(x0, x1, z0, z1, Y, 2.1, "z", .52, .85, layer=METALROOF, c=rf, bc=pc, gw=PLANK_V, gc=c, gband=pc, caps=0, down=((1.0, 8.7), (1.0,)), sc=C(.72, .56, .42))
    blk(D, S, 3.35, 6.55, 1.0, .75, 0, .04, pc, LATTICE, "f"); blk(D, S, 3.27, 6.47, 1.16, .09, 0, .08, pc); blk(D, S, 3.27, 7.28, 1.16, .07, 0, .08, pc)
    h.lean(S, -.35, 2.65, 2.62, 1.05, .40, METALROOF, rf, bc=pc, caps=0, down=(.15,)); [bar(D, S.p(a, 2.72, .95), S.p(a, 2.15, .04), .035, pc, 4) for a in (.12, 2.3)]
    # 二层木栏阳台
    bx0, bx1, yb, pr = 2.95, 7.1, 3.1, 1.05; blk(M, S, bx0, yb - .18, bx1 - bx0, .18, 0, pr, pc, WOOD)
    for a0, t0, a1, t1 in ((bx0, pr - .05, bx1, pr - .05), (bx0 + .04, 0, bx0 + .04, pr), (bx1 - .04, 0, bx1 - .04, pr)):
        M.beam(S.p(a0, yb + .95, t0), S.p(a1, yb + .95, t1), .10, .08, WOOD, pc); D.beam(S.p(a0, yb + .16, t0), S.p(a1, yb + .16, t1), .07, .06, FLAT, pc); n = 15 if a0 != a1 else 4
        for i in range(n + 1): k = i / n; D.beam(S.p(a0 + (a1 - a0) * k, yb, t0 + (t1 - t0) * k), S.p(a0 + (a1 - a0) * k, yb + .93, t0 + (t1 - t0) * k), .055, .055, FLAT, ao(pc, .92))
    for a in (bx0 + .12, bx1 - .12): bar(D, S.p(a, yb - .2, pr - .1), S.p(a, yb - .85, .05), .05, pc, 4)
    h.laundry(S, 3.5, 6.0, yb + 1.9, .62, 4)
    # 室外楼梯（左侧往里上）
    sx = -3.95; n = 15; rise, run = 3.1 / n, .28; zt = -1.35 - n * run; h.stairs((sx, .04, -1.35), (0, 0, -1), 1.05, n, (3.1 - .04) / n, run, C(.30, .27, .27), rails=(1, 0)); zl = zt - 1.5; M.box((sx - .03, 2.98, (zt + zl) / 2), (1.65, .12, zt - zl), 0, FLAT, C(.46, .46, .48), bottom=True); M.solid((sx - .03, 2.86, (zt + zl) / 2), (1.65, .24, zt - zl)); h.rail((sx - .78, 3.1, zt), (sx - .78, 3.1, zl), 1.0, C(.30, .27, .27)); h.rail((sx - .78, 3.1, zl), (x0, 3.1, zl), 1.0, C(.30, .27, .27))
    for x, z in ((sx - .75, zl + .08), (sx - .75, zt - .08)): M.beam((x, 0, z), (x, 3.0, z), .09, .09, FLAT, C(.30, .27, .27))
    h.lean(Wt, 2.75, 4.75, 5.35, .85, .22, METALROOF, rf, bc=pc, caps=0, raft=0, gut=None); h.lamp(Wt, 4.45, 5.0)
    h.step(-2.6, -1.0, -2.0, -1.15, .04, .20, C(.68, .67, .66)); h.lamp(S, 2.10, 2.1); h.plate(S, 2.02, 1.5); h.pot(-.75, -1.5, 1.05, 0, .04, plant=3); h.pot(-.25, -1.45, .7, 1, .04, plant=1); h.pot(-2.85, -1.3, .75, 0, .04, plant=2); h.pot(sx + .25, -.9, .6, 0, .04, plant=1)
    h.fence((.9, -.28), (4.9, -.28), 1.25, piers=(.2, 3.8)); h.fence((4.9, -.35), (4.9, -10.8), 1.25, holes=0, ends=(0, 1)); h.mail(F((.9, 0, -.28), *S_, 4), .55, .78, YELP); h.planter(2.9, -.36, 1.0, y=1.35, h=.2, w=.22); h.bush(3.2, .95, -1.2, 1.2, .65, .45, 11, .7)
    h.ac(E, 2.7, .16, False, 2.6); h.ac(E, 3.2, 4.0); h.ac(N, 3.9, 3.9); h.meter(E, .3, 1.5, 0); h.meter(E, 5.2, .8, 2); h.vent(E, 4.4, 2.5); h.wire(E, 3.0, .3, 4.0); h.antenna(.75, 7.9, -8.6, 1.6, 1.2); h.vent(N, 3.2, 2.45)
    h.body(x0, x1, z0, z1, Y + 1.0)


# ==================================================================================================== 3 黄灰上下分色 + 凸窗
def home_yellow(h):
    c = h.pick(C(.94, .78, .44), C(.88, .66, .55), C(.68, .78, .66)); g0 = C(.86, .85, .82); fr = C(.42, .50, .62); x0, x1, z0, z1 = -4.1, 3.9, -9.5, -1.8; Y1, Y = 2.95, 6.2; S, N, E, Wt = sides(x0, x1, z0, z1); o = .10; US, UN, UE, UW = sides(x0 - o, x1 + o, z0 - o, z1 + o); M, D = h.M, h.D
    yard(h, -4.4, 4.4, -9.95, 0, .04, SLAB); h.plinth(x0, x1, z0, z1, .22)
    h.wall(S, 0, Y1, CORRUG, g0, [W(.45, .04, 2.75, 2.35, None, dp=.35), W(3.75, .45, .62, 1.95, h.win(), fc=BRONZE, sash=1, trans=.5), W(5.0, .16, 2.55, 2.4, None, dp=1.0)], foot=.4)
    M.face(S.p(.45, .04, -.35), S.u, 2.75, 2.35, S.n, SHUTTER, C(.66, .68, .72), C(.46, .48, .53)); blk(D, S, .45, 2.12, 2.75, .27, -.35, -.12, C(.74, .75, .78)); blk(D, S, .45, .04, 2.75, .10, -.35, -.30, C(.5, .52, .56)); blk(D, S, .33, .04, .12, 2.45, 0, .05, g0, faces="flr"); blk(D, S, 3.20, .04, .12, 2.45, 0, .05, g0, faces="flr"); blk(D, S, .33, 2.39, 2.99, .14, 0, .07, g0)
    recess(h, S, 5.0, .16, 2.55, 2.4, 1.0, PLASTER, C(.82, .78, .70), [W(.25, .16, .98, 2.1, "door_home_0", fc=BRONZE, sash=1, sill=False, dp=.10), W(1.55, .9, .65, 1.3, "win_frost", fc=BRONZE, sash=1, dp=.10)])
    h.step(.95, 3.4, -1.8, -1.35, .04, .16, C(.70, .69, .68)); blk(M, S, 4.85, 2.60, 2.85, .12, 0, .75, BRONZE)
    h.wall(E, 0, Y1, CORRUG, g0, [W(1.2, 1.0, 1.4, 1.1, h.win()), W(4.4, 1.5, .7, .7, "win_frost", sash=1)], foot=.4); h.wall(Wt, 0, Y1, CORRUG, g0, [W(1.3, 1.0, 1.4, 1.1, h.win())], foot=.4); h.wall(N, 0, Y1, CORRUG, g0, [W(.8, .2, .85, 2.0, "door_home_1", sash=1, sill=False, dp=.12), W(2.8, 1.2, 1.3, .9, h.win()), W(5.6, 1.5, .8, .6, "win_frost")], foot=.4)
    P = Y + .95
    h.wall(US, Y1 - .05, P, PLASTER, c, [W(.85, 3.95, 1.7, 1.25, h.win(), hood=.45, fc=fr)], top=0, foot=0, fk=1); h.wall(UE, Y1 - .05, P, PLASTER, c, [W(3.4, 4.0, 1.5, 1.15, h.win(), fc=fr, hood=.4), W(6.2, 4.3, .6, .8, "win_frost", sash=1, fc=fr)], top=0, foot=0)
    h.wall(UW, Y1 - .05, P, PLASTER, c, [W(1.4, 4.0, 1.5, 1.15, h.win(), fc=fr, hood=.4), W(4.9, 4.0, 1.5, 1.15, h.win(), fc=fr, hood=.4)], top=0, foot=0); h.wall(UN, Y1 - .05, P, PLASTER, c, [W(1.0, 4.0, 1.5, 1.1, h.win(), fc=fr), W(4.6, 3.3, 1.7, 2.0, h.win(), fc=fr, sill=False)], top=0, foot=0); h.balcony(UN, 4.2, 6.7, 3.2, .45, "panel", rc=c, h=.9)
    for f in (US, UN, UE, UW): blk(M, f, -.04, Y1 - .12, f.w + .08, .16, -.10, .05, lit(c, .55), faces="ftb"); blk(D, f, -.01, Y - .02, f.w + .02, .07, 0, .03, ao(c, .82), faces="ftb")
    # 右上角的大凸窗（转角）
    a0, a1, yb, hb, pr = 4.75, 8.2, 3.55, 1.75, .72; W1 = a1 - a0; blk(M, US, a0, yb - .10, W1, .10, 0, pr, fr); blk(M, US, a0 - .06, yb + hb, W1 + .12, .14, 0, pr + .08, fr); p = US.p; fl = F(US.p(a0, 0, 0), US.n, -US.u, pr); fr2 = F(US.p(a1, 0, pr), -US.n, US.u, pr); ff = F(US.p(a0, 0, pr), US.u, US.n, W1); im = h.cur[0]
    for q, n in ((fl, 1), (ff, 4), (fr2, 1)): h.art(M, q.p(0, yb, 0), q.u, q.n, q.w, hb, im if n == 1 else "win_room_%d" % (2 if h.seed % 2 == 0 else 5)); mullions(h, q, .03, yb, q.w - .06, hb, n, fr, .035); blk(D, q, 0, yb, q.w, .07, 0, .03, fr, faces="ft"); blk(D, q, 0, yb + hb - .38, q.w, .05, 0, .03, fr, faces="ftb")
    blk(D, US, a0 + .3, yb - .38, .08, .28, 0, pr - .2, ao(c, .8), faces="fblr"); blk(D, US, a1 - .38, yb - .38, .08, .28, 0, pr - .2, ao(c, .8), faces="fblr")
    h.flat(x0 - o, x1 + o, z0 - o, z1 + o, Y, .95, c, WHT)
    h.M.box((-2.4, Y, -7.9), (2.2, 2.1, 2.4), 0, PLASTER, ao(c, .85), c, top=ROOFTAR, topc=C(.62, .63, .64)); b = sides(-3.5, -1.3, -9.1, -6.7); pent(h, b, Y + 2.0, WHT); h.window(b[0], W(.6, Y + .1, .85, 1.85, "door_home_1", flush=True, sash=1, sill=False), c); h.laundry(F((-.6, 0, -5.2), *S_, 4), .2, 3.2, Y + 1.75, 0, 5); [bar(D, (x, Y, -5.2), (x, Y + 1.8, -5.2), .03, ALU, 4) for x in (-.6, 3.0)]; h.antenna(-2.9, Y + 2.1, -8.6, 2.0); h.ac(F((3.6, 0, -8.6), *W_, 2), .2, Y + .08, False)
    h.fence((2.35 + 1.15, -.28), (4.4, -.28), 1.35, piers=(.2,), holes=0); h.fence((4.4, -.5), (4.4, -9.8), 1.35, holes=0, ends=(1, 1)); h.mail(F((3.5, 0, -.28), *S_, 1), .45, .85, C(.30, .42, .60)); h.pot(4.12, -.36, .55, 0, 1.44, plant=1)
    h.pipe([S.p(4.62, 5.9, .18), S.p(4.62, 3.0, .18), S.p(4.62, 2.75, .07), S.p(4.62, .05, .07)], C(.62, .60, .60), .05); blk(D, US, 4.50, 5.85, .24, .22, 0, .18, C(.62, .60, .60)); h.plate(S, 4.66, 1.5); h.lamp(S, 4.86, 2.15); h.ac(E, 2.9, .16, False, 2.6); h.ac(UE, .7, 3.75); h.meter(E, .4, 1.5, 1); h.meter(E, 5.6, .8, 2); h.ac(N, 4.4, .16, False, 2.6); h.vent(E, 5.5, 2.3); h.pipe([UW.p(.3, 6.0, .07), UW.p(.3, 3.0, .07), UW.p(.3, .1, .05)], C(.62, .60, .60))
    h.pot(1.0, -1.15, .95, 0, .04, plant=3); h.pot(3.15, -1.15, .8, 1, .04, plant=1); h.pot(-.62, -1.5, .85, 0, .04, plant=0); h.pot(-.2, -1.55, .6, 1, .04, plant=2)
    h.body(x0, x1, z0, z1, P)


# ==================================================================================================== 4 亮蓝山墙长屋
def home_blue(h):
    c = h.pick(C(.40, .59, .80), C(.40, .62, .62), C(.70, .46, .42)); wt = C(.92, .93, .93); x0, x1, z0, z1 = -3.6, 3.6, -12.3, -1.0; Y, R = 4.7, 1.75; S, N, E, Wt = sides(x0, x1, z0, z1); M, D = h.M, h.D; dk = C(.20, .22, .26)
    yard(h, -3.95, 3.95, -12.95, 0, .04, CONCRETE, C(.78, .78, .78)); h.plinth(x0, x1, z0, z1, .28)
    h.wall(S, 0, Y, SIDING, c, [W(.55, .04, 2.9, 2.52, "door_slide_2", fc=wt, sash=2, sill=False, dp=.20), W(4.55, .18, .95, 2.05, "door_home_1", fc=wt, sash=1, sill=False, dp=.22), W(5.95, 1.1, .75, 1.0, "win_frost", fc=wt, sash=1, grid=4), W(.55, 3.35, 2.65, .95, h.rooms[4], fc=dk, sash=4, dp=.12), W(4.0, 3.35, 2.65, .95, h.rooms[4], fc=dk, sash=4, dp=.12)], top=.0)
    sd = lambda: [W(1.0, 1.2, 1.7, 1.0, h.win(), fc=wt), W(4.2, 1.2, 1.7, 1.0, h.win(), fc=wt), W(7.6, 1.5, .8, .7, "win_frost", fc=wt, sash=1), W(1.0, 3.35, 1.7, .9, h.win(), fc=dk, sash=3, dp=.12), W(4.2, 3.35, 1.7, .9, h.win(), fc=dk, sash=3, dp=.12), W(8.0, 3.35, 1.7, .9, h.win(), fc=dk, sash=3, dp=.12)]
    h.wall(E, 0, Y, SIDING, c, sd(), top=.3); h.wall(Wt, 0, Y, SIDING, c, sd(), top=.3); h.wall(N, 0, Y, SIDING, c, [W(1.0, .2, .9, 2.0, "door_home_1", fc=wt, sash=1, sill=False), W(3.0, 1.2, 1.6, 1.0, h.win(), fc=wt), W(2.7, 3.35, 1.9, .9, h.win(), fc=dk, sash=3, dp=.12)], top=0)
    for f in (S, N, E, Wt): blk(M, f, -.04, 2.92, f.w + .08, .15, 0, .05, wt, faces="ftb"); blk(M, f, 0, .28, .14, Y - .28, 0, .05, wt, faces="flr"); blk(M, f, f.w - .14, .28, .14, Y - .28, 0, .05, wt, faces="flr")
    for a in (1.85, 3.6, 5.35): blk(D, S, a - .02, 3.07, .04, 1.63 + R * (1 - abs(a - 3.6) / 3.6) - .1, 0, .025, dim(c, 1.15), faces="flr")
    blk(D, S, .14, 4.55, S.w - .28, .05, 0, .03, dim(c, 1.15), faces="ftb")
    h.gable(x0, x1, z0, z1, Y, R, "z", .50, .65, layer=METALROOF, c=C(.40, .43, .49), bc=wt, sc=C(.78, .80, .82), gw=SIDING, gc=c, caps=0, raft=0, gut=wt, down=((.8, 11.5), (.8, 11.5)))
    vy = 5.25; blk(D, S, 3.2, vy, .8, .6, 0, .05, wt); [blk(D, S, 3.26, vy + .06 + i * .10, .68, .05, .05, .075, C(.60, .63, .67), faces="ft") for i in range(5)]
    for i in range(9): z = -1.4 - i * 1.3; [D.beam(V(sg * .16, Y + R + .12, z), V(sg * 3.95, Y + R + .12 - 3.79 * R / 3.6, z), .05, .06, FLAT, C(.48, .51, .57)) for sg in (-1, 1)] if i % 2 == 0 else None
    # 门前薄钢雨棚 + 台阶 + 滑门轨
    blk(M, S, .30, 2.68, 5.5, .10, 0, .92, wt); [bar(D, S.p(a, 2.78, .85), S.p(a, 3.28, .03), .018, C(.55, .58, .62)) for a in (.5, 2.2, 3.9, 5.6)]; h.step(.80, 2.1, -1.0, -.45, .04, .18, C(.72, .72, .72)); blk(D, S, .45, 2.545, 3.1, .10, 0, .10, C(.55, .57, .60)); blk(D, S, 1.88, .95, .05, .40, -.16, -.10, dk); h.lamp(S, 4.2, 2.1); h.plate(S, 4.02, 1.45); h.mail(S, 3.75, .8)
    h.ac(E, 2.9, .16, False, 2.6); h.ac(E, 6.2, .16, False, 2.6); h.ac(Wt, 8.6, 1.4); h.meter(E, .35, 1.4, 1); h.meter(E, 9.0, .8, 2); h.vent(E, 8.6, 2.45); h.vent(Wt, 3.2, 2.45); h.wire(E, .55, 2.0, 4.5); h.antenna(-.2, Y + R + .1, -10.5, 1.8, .9); h.ac(N, 5.2, .16, False, 2.6)
    h.pot(2.75, -.6, .9, 0, .04, plant=3); h.pot(3.2, -.65, .7, 1, .04, plant=2); h.pot(.35, -.55, .8, 0, .04, plant=1); h.planter(-3.45, -1.9 + 1.2, .8, flowers=True, y=.04); D.prism((2.35, .04, -.75), 9, .20, .24, .34, FLAT, C(.14, .32, .62), C(.22, .46, .80), cap=False, smooth=True)
    h.body(x0, x1, z0, z1, Y + .9)


# ==================================================================================================== 5 白竖条瓷砖窄楼
def home_tile(h):
    c = h.pick(C(.95, .95, .95), C(.95, .90, .82), C(.82, .88, .90)); ac_ = h.pick(C(.32, .50, .74), C(.66, .36, .30), C(.30, .50, .46)); dk = C(.24, .22, .23); wd = C(.40, .28, .21); x0, x1, z0, z1 = -2.8, 2.8, -9.6, -.75; Y, P = 9.0, 9.85; S, N, E, Wt = sides(x0, x1, z0, z1); M, D = h.M, h.D
    yard(h, -3.0, 3.0, -9.9, 0, .04, SLAB); h.plinth(x0, x1, z0, z1, .18, C(.66, .66, .67))
    h.wall(S, 0, P, TILE_V, c, [W(1.55, .04, 3.6, 2.65, None, dp=1.05), W(.75, 3.3, 1.75, 2.0, h.win(), fc=dk, sash=2, sill=False, dp=.22), W(3.35, 3.85, 1.55, 1.2, h.win(), fc=dk, dp=.22), W(.75, 6.35, 1.75, 2.0, h.win(), fc=dk, sill=False, dp=.22), W(3.35, 6.9, .62, 1.2, h.win(), fc=dk, sash=1, dp=.22), W(4.28, 6.9, .62, 1.2, h.win(), fc=dk, sash=1, dp=.22)], foot=.5, top=0)
    recess(h, S, 1.55, .04, 3.6, 2.65, 1.05, WOOD, wd, [W(.35, .2, 1.05, 2.15, "door_home_3", fc=dk, sash=1, sill=False, dp=.08), W(1.75, .2, 1.55, 2.15, h.cur[0], fc=dk, sash=2, sill=False, dp=.10, e=.06)]); h.step(-1.25, 2.35, -1.80, -.85, .04, .18, C(.70, .70, .71)); blk(D, S, 1.55, 2.60, 3.6, .09, -1.0, -.06, C(.93, .92, .88)); blk(D, S, 3.1, 2.57, .5, .035, -.62, -.40, C(1, .95, .82, .55))
    blk(M, S, 1.3, 2.70, 4.1, .22, 0, .68, C(.90, .90, .90)); blk(M, S, -.05, 0, .42, P + .0, 0, .12, ac_, faces="flr")
    blk(M, S, 3.05, 5.28, 2.15, .16, 0, .45, C(.88, .88, .88))
    for yb in (3.12, 6.17): h.balcony(S, .50, 2.78, yb, .62, "bars", C(.84, .84, .84), dk, h=1.02, gap=.15)
    side = lambda k: [W(1.6, y, 1.2, 1.1, h.win(), flush=True) for y in (1.0, 4.0, 7.0)] + [W(4.6, y, .65, .65, "win_frost", sash=1, flush=True) for y in (1.5, 4.5, 7.5)] + [W(6.7, y, 1.2, 1.1, h.win(), flush=True) for y in (4.0, 7.0)]
    for f in (E, Wt): h.wall(f, 0, P, PLASTER, ao(c, .95), side(0), top=0); blk(M, f, 0, .18, .30, P - .2, 0, .04, c, TILE_V, "flr") if f is E else blk(M, f, f.w - .30, .18, .30, P - .2, 0, .04, c, TILE_V, "flr")
    h.wall(N, 0, P, PLASTER, ao(c, .95), [W(.8, .2, .85, 2.0, "door_home_1", sash=1, sill=False, flush=True)] + [W(a, y, 1.4, 1.1, h.win(), flush=True) for a in (.8, 3.3) for y in (3.95, 6.95)] + [W(3.3, 1.0, 1.4, 1.1, h.win(), flush=True)], top=0)
    for f in (E, N, Wt): [blk(D, f, 0, y, f.w, .06, 0, .03, ao(c, .82), faces="ftb") for y in (3.0, 6.0, 9.0)]
    h.flat(x0, x1, z0, z1, Y, .85, c, C(.86, .87, .88))
    M.box((.9, Y, -7.9), (2.5, 2.3, 2.3), 0, PLASTER, ao(c, .82), c, top=ROOFTAR, topc=C(.62, .63, .64)); b = sides(-.35, 2.15, -9.05, -6.75); pent(h, b, Y + 2.2, WHT); h.window(b[0], W(.4, Y + .12, .85, 1.95, "door_home_3", flush=True, sash=1, sill=False), c); h.tank(-1.6, Y, -8.0); h.antenna(1.8, Y + 2.3, -8.6, 2.0, .9); h.ac(F((2.45, 0, -5.8), *W_, 3), .2, Y + .08, False); h.ac(F((2.45, 0, -4.4), *W_, 3), .2, Y + .08, False)
    h.ac(S, 3.55, 5.50 + .0, False); h.ac(E, 3.1, 3.95); h.ac(E, 3.1, 6.95); h.ac(E, 2.95, .16, False, 2.6); h.ac(Wt, 3.2, 3.95); h.ac(Wt, 2.0, .16, False, 2.6); h.pipe([Wt.p(8.2, 9.2, .07), Wt.p(8.2, 4, .07), Wt.p(8.2, .1, .07)], C(.80, .80, .80), .05); h.vent(Wt, 4.2, 5.5); h.vent(Wt, 4.2, 8.5); h.wire(Wt, 5.6, .3, 9.0); h.meter(S, .62, 1.35, 1); h.plate(S, 5.22, 1.5); h.lamp(S, 5.35, 2.15); h.vent(S, .72, 2.45); h.vent(S, 5.15, 8.4); h.vent(S, .95, 8.6)
    h.pipe([S.p(5.42, 9.2, .07), S.p(5.42, 5.0, .07), S.p(5.42, .06, .07)], C(.80, .80, .80), .05); h.pipe([E.p(.6, 9.2, .07), E.p(.6, 4, .07), E.p(.6, .1, .07)], C(.80, .80, .80), .05); h.wire(E, 5.5, 2.2, 9.0); h.wire(S, .50, 2.0, 9.4, C(.60, .62, .66)); h.meter(E, 5.9, 1.3, 1)
    h.pot(-2.4, -.40, 1.15, 1, .04, plant=3); h.pot(-1.75, -.38, .7, 0, .04, plant=1); h.pot(2.50, -.38, .8, 0, .04, plant=0); h.pot(1.95, -1.4, .8, 1, .18, plant=2)
    h.body(x0, x1, z0, z1 - 1.05, P); M.solid((-2.02, -1.6, z1 - .5), (1.55, P + 1.6, 1.05)); M.solid((2.58, -1.6, z1 - .5), (.5, P + 1.6, 1.05)); M.solid((.55, 2.7, z1 - .5), (3.6, P - 2.7, 1.05))


# ==================================================================================================== 6 现代小住宅
def home_modern(h):
    c = h.pick(C(.82, .82, .82), C(.92, .91, .88), C(.36, .37, .41)); wd = h.pick(C(.74, .57, .43), C(.60, .44, .35), C(.80, .66, .50)); dk = C(.17, .17, .19); M, D = h.M, h.D; cl = CONCRETE if h.seed % 3 == 0 else PLASTER
    x0, x1, z0, z1 = -4.5, 4.5, -10.0, -2.6; Y1 = 2.95; S, N, E, Wt = sides(x0, x1, z0, z1); ux0, ux1, uz0, uz1 = -4.8, 2.1, -9.7, -1.35; Y, P = 6.0, 6.35; US, UN, UE, UW = sides(ux0, ux1, uz0, uz1)
    yard(h, -5.0, 5.0, -10.4, 0, .04, CONCRETE, C(.80, .80, .79)); h.plinth(x0, x1, z0, z1, .12, C(.55, .55, .56))
    # 下层：车库凹口 + 木饰面玄关
    h.wall(S, 0, Y1, cl, dim(c, .90), [W(.25, .04, 3.55, 2.55, None, dp=.9)], a1=4.1, foot=.3, top=.3)
    M.face(S.p(.25, .04, -.9), S.u, 3.55, 2.55, S.n, SHUTTER, C(.42, .43, .47), C(.22, .23, .27)); blk(D, S, .25, 2.36, 3.55, .23, -.9, -.6, dk); [blk(D, S, a, 2.57, .22, .03, -.55, -.33, C(1, .95, .85, .5)) for a in (1.1, 2.7)]
    h.wall(S, 0, Y1, PLANK_V, wd, [W(4.7, .16, 1.05, 2.3, "door_home_3", fc=dk, sash=1, sill=False, dp=.35), W(6.25, .5, .42, 1.95, h.rooms[0], fc=dk, sash=1, sill=False, dp=.20, case=False), W(7.15, 1.75, 1.45, .5, h.rooms[2], fc=dk, sash=1, sill=False, dp=.20, case=False)], a0=4.1, foot=.3, top=.5, tk=.5)
    h.wall(E, 0, Y1 + .9, PLANK_V, wd, [W(1.2, .9, 1.8, 1.2, h.win(), fc=dk), W(4.8, 1.5, .7, .6, "win_frost", sash=1, fc=dk)], top=0); h.wall(Wt, 0, Y1, cl, dim(c, .92), [W(1.0, 1.6, 2.2, .55, h.win(), fc=dk), W(4.6, 1.6, 1.2, .55, "win_frost", fc=dk)]); h.wall(N, 0, Y1, cl, dim(c, .92), [W(.7, .16, .85, 2.0, "door_home_3", sash=1, fc=dk, sill=False), W(2.4, .2, 2.4, 2.1, h.win(), fc=dk, sill=False, sash=3), W(6.4, 1.3, 1.2, .8, h.win(), fc=dk)])
    # 上层：挑出的混凝土盒子
    h.wall(US, Y1, P, cl, c, [W(.7, 3.65, 2.35, 1.7, h.rooms[1], fc=dk, sash=1, sill=False, dp=.30, case=False, e=.10), W(4.0, 3.2, .45, 2.5, h.cur[0], fc=dk, sash=1, sill=False, dp=.25, case=False), W(5.1, 4.9, 1.45, .55, h.cur[1], fc=dk, sash=1, sill=False, dp=.22, case=False)], foot=0, top=0)
    h.wall(UE, Y1, P, cl, c, [W(.45, 3.15, 2.5, 2.2, h.win(), fc=dk, sash=2, sill=False, dp=.18), W(5.2, 4.2, 1.4, 1.0, h.win(), fc=dk)], foot=0, top=0); h.wall(UW, Y1, P, cl, c, [W(1.3, 4.1, 1.5, 1.1, h.win(), fc=dk), W(5.3, 3.5, .45, 2.0, h.win(), fc=dk, sash=1)], foot=0, top=0); h.wall(UN, Y1, P, cl, c, [W(.9, 4.0, 1.7, 1.2, h.win(), fc=dk), W(4.0, 4.0, 1.7, 1.2, h.win(), fc=dk)], foot=0, top=0)
    M.slab((ux0, Y1, uz1), (ux1, Y1, uz1), (ux1, Y1, z1 - .02), (ux0, Y1, z1 - .02), FLAT, ao(c, .62), ao(c, .42), n=-UP); M.slab((ux0, Y1, uz0), (x0, Y1, uz0), (x0, Y1, uz1), (ux0, Y1, uz1), FLAT, ao(c, .5), n=-UP)
    a, y, ww, hh = .7, 3.65, 2.35, 1.7                           # 大窗的黑钢外框，凸出 25 厘米
    for q in ((a - .10, y - .10, ww + .2, .10, "ftb"), (a - .10, y + hh, ww + .2, .10, "ftb"), (a - .10, y, .10, hh, "flr"), (a + ww, y, .10, hh, "flr")): blk(M, US, *q[:4], 0, .25, dk, faces=q[4])
    blk(D, US, a + 1.55, y, .05, hh, -.28, -.2, dk, faces="flr")
    for f in (US, UE, UN, UW): blk(D, f, 0, Y1, f.w, .06, 0, .035, ao(c, .6), faces="ftb")
    h.flat(ux0, ux1, uz0, uz1, Y, .35, c, C(.32, .33, .36), th=.16)
    # 露台（玄关和右侧上面）：木地板 + 玻璃感细栏杆
    ty = Y1 + .02; M.flat((ux1, ty, z0), (x1, ty, z0), (x1, ty, z1), (ux1, ty, z1), UP, PLANK_H, C(.66, .50, .38)); M.slab((x1 - .14, ty, z1), (x1 - .14, ty, z0), (x1 - .14, Y1 + .9, z0), (x1 - .14, Y1 + .9, z1), FLAT, ao(wd, .6), ao(wd, .85), n=(-1, 0, 0)); M.slab((x1 - .14, Y1 + .9, z1), (x1 - .14, Y1 + .9, z0), (x1, Y1 + .9, z0), (x1, Y1 + .9, z1), FLAT, dk, n=UP); blk(M, S, 6.9, Y1 - .02, 2.1, .12, 0, .06, dk, faces="ftb"); h.rail((ux1 + .05, ty, z1 - .06), (x1 - .1, ty, z1 - .06), 1.0, dk, .12, .011); h.rail((ux1 + .05, ty, z0 + .06), (x1 - .1, ty, z0 + .06), 1.0, dk, .16, .011); h.pot(3.9, -3.2, 1.1, 1, ty, C(.36, .37, .40), 3); h.pot(3.95, -3.9, .8, 1, ty, C(.86, .86, .84), 2)
    h.ac(F((1.2, 0, -8.8), *W_, 3), .2, Y + .08, False); h.ac(F((1.2, 0, -7.4), *W_, 3), .2, Y + .08, False); D.box((-2.6, Y, -5.2), (1.5, .28, 1.1), 0, FLAT, C(.50, .52, .55), top=FLAT, topc=C(.40, .55, .66)); D.box((-2.6, Y, -5.2), (1.7, .16, 1.3), 0, FLAT, C(.82, .83, .84)); D.beam((-4.4, Y + .1, -9.2), (1.6, Y + .1, -9.2), .08, .08, FLAT, ALU)
    for i in range(3): D.slab((-3.9 + i * 1.15, Y + .18, -6.6), (-2.85 + i * 1.15, Y + .18, -6.6), (-2.85 + i * 1.15, Y + .72, -8.1), (-3.9 + i * 1.15, Y + .72, -8.1), FLAT, C(.13, .17, .30), C(.18, .24, .42), n=UP); D.slab((-3.9 + i * 1.15, Y, -8.12), (-2.85 + i * 1.15, Y, -8.12), (-2.85 + i * 1.15, Y + .72, -8.12), (-3.9 + i * 1.15, Y + .72, -8.12), FLAT, C(.45, .47, .50), n=(0, 0, -1))
    # 前庭：混凝土矮墙 + 树池 + 踏步
    h.step(-.2, 1.5, -2.6, -1.75, .04, .16, C(.74, .74, .74)); f = h.fence((2.35, -.28), (5.0, -.28), 1.35, CONCRETE, C(.80, .80, .80), th=.2, holes=0, capc=C(.70, .70, .71)); h.fence((5.0, -.35), (5.0, -10.3), 1.35, CONCRETE, C(.80, .80, .80), holes=0, ends=(0, 1), capc=C(.70, .70, .71)); blk(D, f, .55, .92, .42, .28, 0, .05, dk); D.face(f.p(.60, 1.10, .062), f.u, .32, .035, f.n, FLAT, C(.75, .76, .78)); h.stick(f, 1.15, 1.0, .42, .20, .03, "nameplate_%d" % (h.seed % 6)); blk(D, f, 1.15, 1.27, .42, .03, 0, .08, C(1, .92, .74, .5))
    h.M.marks.append(("tree_small", (3.7, .04, -1.5))); bar(D, (3.6, .04, -1.45), (3.75, 2.3, -1.5), .045, C(.42, .33, .27), 4); bar(D, (3.72, 1.1, -1.48), (3.3, 2.5, -1.25), .03, C(.42, .33, .27)); bar(D, (3.7, 1.3, -1.5), (4.15, 2.6, -1.6), .03, C(.42, .33, .27)); h.bush(3.7, 2.75, -1.5, .95, .75, .70, 18, .85); h.bush(3.8, .42, -1.2, 1.0, .35, .5, 7, .55); h.pot(1.75, -2.2, 1.0, 1, .04, C(.36, .37, .40), 3); h.pot(-4.6, -1.9, .9, 1, .04, C(.36, .37, .40), 2)
    h.lamp(S, 5.95, 2.15, dk); h.ac(E, 3.3, .16, False, 2.6); h.ac(N, 5.2, .16, False, 2.6); h.meter(E, .3, 1.4, 1); h.meter(E, 5.8, .8, 2); h.vent(Wt, 3.6, 2.4); h.vent(UW, 4.2, 5.4); h.vent(UE, 4.6, 5.4); h.pipe([UW.p(.25, 6.0, .07), UW.p(.25, 4, .07), UW.p(.25, 2.95, .07)], dk); h.pipe([E.p(.15, 2.9, .07), E.p(.15, 1.5, .07), E.p(.15, .1, .07)], dk)
    h.body(x0, x1, z0, z1, Y1 + .02); M.solid(((ux0 + ux1) / 2, Y1, (uz0 + uz1) / 2), (ux1 - ux0, P - Y1, uz1 - uz0)); M.solid((x1 - .25, Y1, (z0 + z1) / 2), (.5, 1.3, z1 - z0))


# ==================================================================================================== 7 平房长屋
def home_longhouse(h):
    c = h.pick(C(.93, .92, .90), C(.90, .86, .76), C(.80, .84, .85)); pc = h.pick(C(.72, .54, .38), C(.50, .37, .29), C(.40, .34, .32)); rf = h.pick(C(.52, .54, .58), C(.58, .50, .47), C(.46, .54, .56)); x0, x1, z0, z1 = -6.6, 6.6, -8.3, -1.35; Y, R = 3.35, 1.75; S, N, E, Wt = sides(x0, x1, z0, z1); M, D = h.M, h.D
    yard(h, -6.95, 6.95, -8.9, 0, .04, SLAB); h.plinth(x0, x1, z0, z1, .20)
    band = lambda a, im: W(a, 1.28, 3.35, 1.05, im, sash=5, dp=.18, fc=C(.88, .89, .90))
    h.wall(S, 0, Y, PLASTER, c, [W(.50, .18, 1.65, 2.15, "door_slide_0", fc=pc, sash=2, sill=False, dp=.25), band(2.95, h.cur[0]), band(6.95, h.rooms[0]), W(11.05, .18, 1.65, 2.15, "door_slide_1", fc=pc, sash=2, sill=False, dp=.25)], top=.5)
    h.wall(E, 0, Y, PLASTER, c, [W(.9, 1.25, 1.5, 1.05, h.win()), W(3.9, 1.6, .7, .65, "win_frost", sash=1), W(5.0, .9, 1.2, 1.4, h.win())]); h.wall(Wt, 0, Y, PLASTER, c, [W(1.0, 1.25, 1.5, 1.05, h.win()), W(4.3, 1.25, 1.5, 1.05, h.win())]); h.wall(N, 0, Y, PLASTER, c, [W(1.0, .2, .85, 2.0, "door_home_1", sash=1, sill=False, dp=.12), W(3.0, 1.2, 1.6, 1.0, h.win(), dp=.12), W(6.0, 1.6, .7, .6, "win_frost", sash=1, dp=.12), W(8.0, 1.2, 1.6, 1.0, h.win(), dp=.12), W(10.8, .2, .85, 2.0, "door_home_1", sash=1, sill=False, dp=.12)])
    # 石裙墙 + 压顶；柱、檐梁
    for f, seg in ((S, ((2.40, 6.60), (6.60, 10.80))), (E, ((0, E.w),)), (Wt, ((0, Wt.w),))):
        for a, b in seg: blk(M, f, a, -.2, b - a, 1.05, 0, .08, C(.88, .86, .83), STONEWALL, "flr"); blk(M, f, a - .02, .85, b - a + .04, .08, 0, .15, C(.86, .85, .82), faces="ftb")
    for f in (S, E, Wt, N): blk(M, f, -.05, 2.78, f.w + .10, .24, 0, .09, pc, WOOD, "ftb")
    posts(h, S, (.12, 2.30, 6.60, 10.90, S.w - .12), .2, 2.8, .22, .12, pc); posts(h, E, (.12, 3.2, E.w - .12), .93, 2.8, .22, .08, pc); posts(h, Wt, (.12, 3.4, Wt.w - .12), .93, 2.8, .22, .08, pc)
    h.gable(x0, x1, z0, z1, Y, R, "x", 1.0, .37, layer=KAWARA, c=rf, bc=pc, sc=C(.80, .70, .58), gw=PLASTER, gc=c, gband=pc, oe2=.6, raft=.62, gut=GUT, down=((.50, 13.44), (.50,)))
    for a in (.12, 2.30, 4.45, 6.60, 8.75, 10.90, S.w - .12): bar(D, S.p(a, 2.42, .10), S.p(a, 2.95, .72), .030, C(.28, .27, .29), 4); bar(D, S.p(a, 2.95, .72), S.p(a, 2.95, .10), .026, C(.28, .27, .29), 4)
    for f in (E, Wt): blk(D, f, f.w / 2 - .35, 3.75, .7, .55, 0, .05, pc, LATTICE, "f"); blk(D, f, f.w / 2 - .42, 3.67, .84, .08, 0, .09, pc); blk(D, f, f.w / 2 - .42, 4.30, .84, .07, 0, .09, pc)
    # 空调两台、水桶、扫帚、木箱、门前
    h.ac(S, 3.10, .04 + .08, False); h.ac(S, 8.55, .04 + .08, False); blk(D, S, 4.10, .3, .08, .64, .10, .17, C(.72, .70, .68), faces="flr"); blk(D, S, 9.55, .3, .08, .64, .10, .17, C(.72, .70, .68), faces="flr")
    def tub(x, z, r, hh, cc, water=True): D.prism((x, .04, z), 10, r * .82, r, hh, FLAT, ao(cc, .75), cc, cap=False); D.prism((x, .04 + hh, z), 10, r * 1.08, r * 1.08, .035, FLAT, lit(cc, 1.1), lit(cc, 1.15), cap=False); disc(D, (x, .04 + hh - .02, z), (1, 0, 0), (0, 0, -1), r, 10, C(.40, .58, .66) if water else C(.2, .2, .22))
    tub(-1.35, -.92, .30, .42, C(.80, .22, .18)); tub(-.72, -.95, .22, .36, C(.24, .48, .76)); D.box((.55, .04, -.98), (.62, .34, .42), .06, WOOD, C(.60, .42, .28), C(.74, .53, .36)); D.box((.55, .38, -.98), (.50, .30, .36), -.1, WOOD, C(.66, .48, .34), C(.80, .60, .42)); bar(D, (.02, .1, -.95), (.10, 1.45, -1.18), .016, C(.80, .66, .42)); D.prism((.02, .04, -.93), 5, .13, .05, .26, FLAT, C(.70, .55, .30), C(.82, .68, .40), cap=False)
    for x0_, k in ((-6.1, 0), (4.45, 1)): h.step(x0_ - .1, x0_ + 1.75, -1.35, -.70, .04, .18, C(.72, .71, .70)); h.lamp(S, 2.42 if k == 0 else 10.78, 2.3)
    h.plate(S, 2.17, 1.62); h.plate(S, 10.79, 1.62, 1); h.mail(S, 2.34, 1.10); h.pot(-4.05, -.85, .95, 0, .04, plant=3); h.pot(-3.55, -.80, .7, 1, .04, plant=1); h.planter(1.85, -.72, .95, y=.04); h.pot(3.95, -.85, 1.0, 0, .04, plant=0); h.pot(6.45, -.8, .8, 1, .04, plant=2); h.pot(-6.5, -.8, .75, 0, .04, plant=1); h.meter(S, 6.82, 1.5 - .0, 0)
    h.laundry(F((0, 0, -8.75), *N_, 5), .2, 2.4, 2.1, .0, 4); h.ac(N, 5.0, .14, False, 2.4); h.ac(E, 2.75, .14, False, 2.6); h.meter(E, 6.4, .8, 2); h.vent(E, 4.75, 2.45); h.vent(N, 7.0, 2.4); h.antenna(4.2, Y + R + .1, -4.8, 1.8, 2.1); h.dish(N, 10.0, 2.5); h.wire(Wt, 3.9, .3, 2.7)
    h.body(x0, x1, z0, z1, Y + .9)


# ==================================================================================================== 8 昭和老宅
def home_old(h):
    h.front = False
    c = h.pick(C(.90, .84, .70), C(.88, .87, .82), C(.80, .72, .56)); bd = h.pick(C(.42, .31, .25), C(.34, .28, .26), C(.48, .34, .24)); pc = C(.46, .32, .24); rf = C(.48, .51, .56); M, D = h.M, h.D; x0, x1, z0, z1 = -5.2, 4.4, -11.8, -4.3; Y = 3.25; S, N, E, Wt = sides(x0, x1, z0, z1)
    yard(h, -5.9, 5.9, -12.4, 0, .04, PAVE_S, C(.62, .60, .56)); h.plinth(x0, x1, z0, z1, .38, C(.70, .68, .65))
    # 缘侧：一排玻璃格子门，里面是障子
    h.wall(S, 0, Y, PLASTER, c, [W(.55, .50, 4.9, 1.95, "win_shoji", sash=6, dp=.32, fc=pc, sill=False, case=False, e=.12)], top=.4)
    M.slab(S.p(.35, .50, 0), S.p(5.65, .50, 0), S.p(5.65, .46, .72), S.p(.35, .46, .72), PLANK_H, C(.62, .46, .34), n=UP); blk(M, S, .35, .34, 5.3, .12, .0, .72, pc, WOOD, "flr"); posts(h, S, (.45, 2.95, 5.55), .1, 2.5, .13, .06, pc); [blk(D, S, a, .04, .12, .32, .50, .62, ao(pc, .8), faces="flr") for a in (.5, 2.0, 3.5, 5.0)]; h.step(-4.0, -2.9, -3.55, -3.0, .04, .24, C(.60, .60, .60), g=D)
    blk(D, S, .55, 1.22, 4.9, .06, -.28, -.22, pc, faces="ftb"); blk(D, S, .55, .50, 4.9, .34, -.285, -.24, bd, WOOD, "ft")
    sw = lambda f, wins: (h.wall(f, 0, 1.35, PLANK_V, bd, (), top=0, foot=.5), h.wall(f, 1.35, Y, PLASTER, c, wins, foot=0, top=.5), blk(M, f, 0, 1.30, f.w, .10, 0, .05, pc, faces="ftb"), posts(h, f, [x for x in np.linspace(.08, f.w - .08, 5)], .38, Y, .15, .075, pc))
    sw(E, [W(.45, 1.42, 1.1, 1.0, "win_frost", fc=pc, grid=4), W(4.2, 1.42, 1.3, 1.0, h.win(), fc=pc)]); sw(Wt, [W(.6, 1.42, 1.0, 1.0, "win_shoji", fc=pc, sash=1, grid=3), W(4.3, 1.42, 1.1, 1.0, "win_shoji", fc=pc)]); sw(N, [W(.8, 1.42, 1.2, .95, h.win(), fc=pc), W(3.1, 1.6, .7, .6, "win_frost", fc=pc, sash=1), W(5.6, 1.42, 1.5, .95, h.win(), fc=pc)])
    h.hip(x0, x1, z0, z1, Y, 2.05, .85, c=rf, bc=pc, down=((.4,), (.4,), (), ()), raft=.72, gut=GUT)
    # 二层小楼
    a0, a1, b0, b1 = -3.9, 2.1, -10.6, -6.2; Y2 = 6.05; s2, n2, e2, w2 = sides(a0, a1, b0, b1); pw = lambda ww: [W(.75, 4.35, 2.1, 1.15, "win_shoji", fc=pc, sash=4, dp=.20), W(3.45, 4.35, 1.6, 1.15, "win_shoji", fc=pc, sash=2, dp=.20)]
    h.wall(s2, 3.5, Y2, PLASTER, c, pw(0), foot=.5, top=.4); h.wall(e2, 3.5, Y2, PLASTER, c, [W(1.2, 4.4, 1.5, 1.05, h.win(), fc=pc)]); h.wall(w2, 3.5, Y2, PLASTER, c, [W(1.4, 4.4, 1.5, 1.05, "win_shoji", fc=pc)]); h.wall(n2, 3.5, Y2, PLASTER, c, [W(1.8, 4.4, 1.6, 1.0, h.win(), fc=pc)])
    for f in (s2, n2, e2, w2): posts(h, f, (.08, f.w - .08), 3.5, Y2, .16, .05, pc); blk(M, f, 0, 5.62, f.w, .14, 0, .08, pc, faces="ftb")
    blk(M, s2, 5.20 - .02, 4.28, .72, 1.3, 0, .16, bd, PLANK_V, "ftblr"); posts(h, s2, (3.15,), 3.9, Y2, .14, .05, pc); h.rail(s2.p(.65, 4.22, .22), s2.p(5.1, 4.22, .22), .42, pc, .30, .018, low=.04); blk(D, s2, .6, 4.14, 4.55, .08, 0, .28, pc)
    h.hip(a0, a1, b0, b1, Y2, 1.65, .75, c=rf, bc=pc, down=((.3,), (), (), ()), raft=1.0, gut=GUT)
    # 玄关：前凸 + 破风小屋顶
    px0, px1, pz = 1.35, 4.05, -2.75; ps, _, pe, pw_ = sides(px0, px1, z1, pz); h.wall(ps, 0, 2.75, PLASTER, c, [W(.42, .20, 1.86, 2.12, "door_slide_0", fc=pc, sash=2, sill=False, dp=.35, case=False)], top=.3); [(h.wall(f, 0, 1.05, PLANK_V, bd, (), top=0), h.wall(f, 1.05, 2.75, PLASTER, c, (), foot=0, top=.3)) for f in (pe, pw_)]
    posts(h, ps, (.11, .34, px1 - px0 - .34, px1 - px0 - .11), 0, 2.75, .14, .07, pc); blk(M, ps, -.05, 2.42, px1 - px0 + .1, .22, 0, .12, pc, WOOD, "ftb"); h.gable(px0, px1, z1 - .9, pz, 2.75, .95, "z", .55, .65, th=.12, c=rf, bc=pc, gw=PLASTER, gc=c, ridge=.13, raft=.5, gut=None); blk(D, ps, 1.28, 2.75, .14, .75, 0, .06, pc, faces="flr"); blk(D, ps, 1.05, 2.66, .6, .10, .05, .85, pc, faces="fblr")
    h.step(px0 - .1, px1 + .1, pz, pz + .55, .04, .20, C(.66, .65, .63)); h.lamp(ps, .2, 2.1); h.plate(ps, 2.39, 1.55)
    # 前院：黑板塀 + 瓦压顶 + 数寄屋小门
    gx0, gx1 = 1.6, 3.9
    for p0, p1, e in (((-5.9, -.30), (gx0, -.30), (1, 0)), ((gx1, -.30), (5.9, -.30), (0, 1))):
        f = h.fence(p0, p1, 1.62, PLANK_V, bd, th=.14, holes=0, cap=False, ends=e); L = f.w; M.face(f.p(0, -1.6, .05), f.u, L, 2.0, f.n, STONEWALL, C(.86, .85, .82)); M.slab(f.p(0, .4, 0), f.p(L, .4, 0), f.p(L, .4, .05), f.p(0, .4, .05), FLAT, C(.86, .85, .83), n=UP); blk(D, f, 0, 1.45, L, .10, 0, .05, pc, faces="ftb"); n = max(1, int(L / 1.5)); posts(h, f, np.linspace(.07, L - .07, n + 1), .4, 1.6, .12, .045, pc, D)
        for sg, t in ((1, .22), (-1, -.36)): slope(M, f.p(0, 1.62, t), f.p(L, 1.62, t), f.p(L, 1.86, -.07), f.p(0, 1.86, -.07), KAWARA, rf, lit(rf, 1.15)); M.slab(f.p(0, 1.56, t), f.p(L, 1.56, t), f.p(L, 1.62, t), f.p(0, 1.62, t), FLAT, ao(rf, .8), n=f.n * sg)
        M.slab(f.p(0, 1.56, .22), f.p(L, 1.56, .22), f.p(L, 1.56, -.36), f.p(0, 1.56, -.36), FLAT, ao(pc, .7), n=-UP); blk(D, f, 0, 1.84, L, .10, -.13, -.01, lit(rf, 1.2), faces="ftlr"); [M.slab(f.p(q, 1.56, .22), f.p(q, 1.56, -.36), f.p(q, 1.62, -.36), f.p(q, 1.88, -.07), FLAT, ao(pc, .9), n=f.u * sg) for q, sg in ((0, -1), (L, 1))]; [M.slab(f.p(q, 1.56, .22), f.p(q, 1.62, .22), f.p(q, 1.88, -.07), f.p(q, 1.56, -.07), FLAT, ao(pc, .9), n=f.u * sg) for q, sg in ((0, -1), (L, 1))]
    for x in (gx0 + .05, gx1 - .05): M.box((x, -1.6, -.335), (.24, 4.28, .24), 0, WOOD, ao(pc, .7), lit(pc, 1.15)); M.solid((x, -1.6, -.38), (.5, 3.9, .5))
    M.beam((gx0 - .35, 2.62, -.38), (gx1 + .35, 2.62, -.38), .16, .22, WOOD, pc); h.gable(gx0 - .15, gx1 + .15, -.76, 0.0, 2.92, .36, "x", .22, .25, th=.10, c=rf, bc=pc, ridge=.11, caps=.28, raft=.52, gut=None, oe2=.22); D.beam((gx0 + .1, 2.14, -.38), (gx1 - .1, 2.14, -.38), .08, .10, FLAT, pc)
    for x, yaw in ((gx0 + .22, 1.15), (gx1 - .22, np.pi - 1.15)): d = V(np.cos(yaw), 0, -np.sin(yaw)); g = F(V(x, 0, -.42), d, np.cross(d, UP), .95); M.face(g.p(0, .08), g.u, .95, 1.9, g.n, LATTICE, pc, lit(pc, 1.1)); M.face(g.p(.95, .08, -.03), -g.u, .95, 1.9, -g.n, LATTICE, pc, lit(pc, 1.1)); blk(D, g, 0, .08, .95, .5, 0, .03, bd, WOOD, "ft"); blk(D, g, .88, .08, .07, 1.9, -.04, .035, pc, faces="flr")
    g = F((-5.9, 0, -.30), *S_, 7.5); h.plate(g, 7.05, 1.12); h.mail(g, 6.45, .82, C(.30, .26, .24)); h.fence((5.9, -.5), (5.9, -12.3), 1.45, holes=0, ends=(0, 1)); h.fence((-5.9, -12.3), (-5.9, -.5), 1.45, holes=0, ends=(1, 0))
    for i, (x, z) in enumerate(((2.75, -.95), (2.60, -1.65), (2.80, -2.1))): D.prism((x, .02, z), 8, .34, .30, .06, FLAT, C(.66, .66, .66), C(.80, .80, .79), rot=i * .7)
    h.M.marks.append(("tree_pine", (-3.5, .04, -1.9))); h.bush(-4.9, .55, -1.3, .7, .55, .45, 8, .6); h.bush(-1.1, .5, -1.5, .8, .5, .5, 8, .6); h.bush(4.95, .6, -1.4, .55, .6, .5, 7, .6); x, z = -1.9, -2.3
    for r_, y0, hh in ((.26, .04, .10), (.09, .14, .55), (.22, .69, .12), (.15, .81, .24), (.34, 1.05, .16), (.07, 1.21, .13)): M.prism((x, y0, z), 6, r_, r_ * (.35 if r_ > .3 else 1), hh, FLAT, C(.56, .56, .55), C(.70, .70, .67), smooth=False)
    h.ac(E, 2.3, .12, False, 2.6); h.ac(Wt, 2.4, .12, False, 2.6); h.meter(E, 6.0, 1.7, 0); h.meter(E, 6.6, .8, 2); h.antenna(.8, 7.35, -8.6, 1.9, .3)
    h.body(x0, x1, z0, z1, Y + .6); h.body(px0, px1, z1, pz, 2.75); M.solid(((a0 + a1) / 2, 3.0, (b0 + b1) / 2), (a1 - a0, 3.6, b1 - b0)); M.solid(((x0 + .35 + x0 + 5.65) / 2, 0, z1 + .36), (5.3, .5, .72))


# ==================================================================================================== 9 红砖三层公寓
def apart_brick(h):
    h.front = False
    c = h.pick(C(1, 1, 1), C(1.0, .86, .80), C(.80, .78, .80)); wt = C(.88, .87, .84); dk = C(.26, .25, .27); M, D = h.M, h.D; x0, x1, z0, z1 = -6.6, 6.6, -10.1, -1.75; Y, P = 9.15, 10.0; S, N, E, Wt = sides(x0, x1, z0, z1); FL = (0, 3.1, 6.1)
    yard(h, -7, 7, -10.45, 0, .04, SLAB); h.plinth(x0, x1, z0, z1, .25)
    # 左端楼梯间（浅色竖带 + 玻璃砖窗），右侧两户阳台
    CW = 2.75; core = [W(.80, .04, 1.35, 2.37, None, dp=.9)] + [W(.95, y, 1.0, 1.55, "frost_up", fc=dk, sash=2, dp=.20, trans=.75) for y in (3.45, 6.45)]
    h.wall(S, 0, P, PLASTER, wt, core, a1=CW, top=0)
    recess(h, S, .80, .04, 1.35, 2.37, .9, PLASTER, dim(wt, .9), [W(.10, .10, 1.15, 2.05, "lobby", fc=dk, sash=2, sill=False, dp=.05, e=.12)]); blk(M, S, .35, 2.62, 2.25, .16, 0, .95, wt); blk(M, S, 2.6, 0, .18, P - .02, 0, .14, wt, faces="flr"); blk(M, S, 0, 0, .18, P - .02, 0, .14, wt, faces="flr")
    wins = []
    for y in FL:
        for a, m in ((3.25, 1), (8.40, 0)):
            big, sm = W(a + (.35 if m else 2.35), y + .22, 1.75, 2.0, h.win(), fc=ALU, sash=2, sill=False, dp=.18), W(a + (2.75 if m else .45), y + (1.0 if y == 0 else .95), 1.25, 1.2, h.win(), fc=ALU, dp=.18); wins += [big, sm]
    h.wall(S, 0, P, BRICK, c, wins, a0=CW, top=0)
    for y in (3.1, 6.1, 9.15): blk(M, S, CW, y - .22, S.w - CW, .20, 0, .06, wt, faces="ftb")
    for y in FL[1:]:
        for a in (3.25, 8.40):
            h.balcony(S, a, a + 4.6, y + .04, 1.15, "bars", wt, dk, th=.18, h=1.05, gap=.29, ends=False); blk(M, S, a, y - .14, .10, 1.12, 0, 1.15, wt, faces="flrt"); blk(M, S, a + 4.5, y - .14, .10, 1.12, 0, 1.15, wt, faces="flrt")
    h.laundry(S, 5.9, 7.6, 3.1 + 1.95, .72, 3); h.laundry(S, 8.75, 10.6, 6.1 + 1.95, .72, 4); h.ac(S, 8.65, 3.22, False); h.ac(S, 6.6, 6.22, False)
    for a in (7.95, 13.08): h.pipe([S.p(a, 9.1, .08), S.p(a, 5.0, .08), S.p(a, .06, .08)], C(.78, .77, .74), .048, g=M)
    # 侧面、背面
    sw = lambda: [W(a, y + 1.0, 1.15, 1.15, h.win(), flush=True) for y in FL for a in (1.1, 5.9)] + [W(3.8, y + 1.5, .65, .6, "win_frost", sash=1, flush=True) for y in FL]
    for f in (E, Wt): h.wall(f, 0, P, BRICK, c, sw(), top=0); [blk(M if y == 9.15 else D, f, 0, y - .22, f.w, .20, 0, .05, wt, faces="ftb") for y in (3.1, 6.1, 9.15)]
    h.wall(N, 0, P, BRICK, c, [W(a, y + .95, 1.3, 1.15, h.win(), flush=True) for y in FL for a in (1.2, 4.4, 8.0)] + [W(11.0, y + .2, .85, 2.0, "door_home_1", sash=1, flush=True, sill=False) for y in FL[:1]], top=0); [blk(D, N, 0, y - .22, N.w, .20, 0, .05, wt, faces="ftb") for y in (3.1, 6.1, 9.15)]
    h.flat(x0, x1, z0, z1, Y, .85, C(.72, .60, .55), wt)
    M.box((-5.2, Y, -7.6), (2.3, 2.5, 3.0), 0, PLASTER, ao(wt, .82), wt, top=ROOFTAR, topc=C(.62, .63, .64)); b = sides(-6.35, -4.05, -9.1, -6.1); pent(h, b, Y + 2.4, wt); h.window(b[2], W(1.0, Y + .12, .85, 1.95, "door_home_3", flush=True, sash=1, sill=False), wt); h.tank(4.6, Y, -8.2); h.antenna(-5.6, Y + 2.5, -8.4, 2.1, .6); [h.ac(F((x, 0, -4.2), *S_, 2), 0, Y + .08, False, g=M) for x in (.4, 1.7)]
    # 门口：集中信箱、楼名牌、矮花坛、门灯
    _mailboxes(h, F(S.p(2.15, 0, -.88), S.n, -S.u, .9), .06, .85, 3, 3); h.lamp(S, .55, 2.15, dk); h.stick(S, .30, 1.35, .42, .22, .02, "nameplate_%d" % (h.seed % 6)); h.step(x0 + .5, x0 + 2.4, z1, z1 + .55, .04, .12, C(.72, .72, .72))
    M.box((1.9, -.2, -.42), (9.0, .70, .50), 0, BRICK, ao(c, .7), c, top=FLAT, topc=C(.26, .19, .15)); [blk(D, F((-2.6, 0, z), *uu, 9.0), 0, .46, 9.0, .07, -.02, .03, wt, faces="ftb") for z, uu in ((-.17, S_),)]
    for i in range(12): x = -2.25 + i * .75; h.bush(x, .68, -.42, .30, .20, .14, 3, .74, LEAF[1], (0,))
    h.pot(-3.6, -1.4, 1.0, 1, .04, plant=3); h.ac(E, 2.5, .16, False, 2.6); h.ac(Wt, 4.6, 4.1); h.ac(N, 6.0, 4.0); h.meter(E, .3, 1.3, 1); h.meter(E, 5.0, .75, 2); h.pipe([E.p(8.0, 9.1, .08), E.p(8.0, 5, .08), E.p(8.0, .1, .08)], C(.78, .77, .74), .048, g=M); h.wire(E, .62, 2.0, 9.0); h.pipe([Wt.p(.4, 9.1, .08), Wt.p(.4, 5, .08), Wt.p(.4, .1, .08)], C(.78, .77, .74), .048, g=M)
    h.body(x0, x1, z0, z1, P); M.solid(((1.9), -1.6, -.42), (9.0, 2.95, .5)); [M.solid((x0 + a + 2.3, y - .14, z1 + .6), (4.6, .2, 1.2)) for a in (3.25, 8.40) for y in FL[1:]]


def _mailboxes(h, f, a, y, nx, ny, w=.26, hh=.22):
    """集中信箱：不锈钢，一格一格投信口"""
    D = h.D; blk(D, f, a - .03, y - .03, nx * w + .06, ny * hh + .06, 0, .10, C(.52, .54, .58))
    for i in range(nx):
        for j in range(ny): blk(D, f, a + i * w + .012, y + j * hh + .012, w - .024, hh - .024, .10, .125, C(.78, .80, .83), faces="ft"); D.face(f.p(a + i * w + .05, y + j * hh + .145, .150), f.u, w - .10, .028, f.n, FLAT, C(.16, .17, .20))


# ==================================================================================================== 10 二层木造公寓 + 外楼梯
def apart_stair(h):
    c = h.pick(C(.95, .89, .75), C(.80, .88, .86), C(.92, .80, .72)); st = h.pick(C(.24, .42, .43), C(.50, .25, .20), C(.28, .33, .42)); rf = h.pick(C(.45, .52, .60), C(.56, .34, .28), C(.42, .50, .46)); dk = C(.30, .31, .34); M, D = h.M, h.D; x0, x1, z0, z1 = -6.1, 5.6, -9.4, -2.7; Y = 5.95; S, N, E, Wt = sides(x0, x1, z0, z1)
    yard(h, -6.5, 6.5, -9.95, 0, .04, CONCRETE, C(.78, .78, .77)); h.plinth(x0, x1, z0, z1, .22); U = 2.9; yf = 3.0; pr = 1.35; cw = 3 * U; dr = "door_home_%d" % h.pick(2, 1, 0)
    wins = []
    for j, y in enumerate((.18, yf + .04)):
        for i in range(3 + (j == 0)): a = i * U; wins += [W(a + .30, y, .92, 2.05, dr, fc=dk, sash=1, sill=False, dp=.12)] + ([W(a + 1.62, y + 1.05, .95, .85, "win_frost", fc=ALU, grid=4, dp=.14, gc=ALU)] if i < 3 else [W(a + 1.62, y + .95, .95, 1.0, h.win(), fc=ALU, dp=.14)])
    wins += [W(9.6, 4.05, 1.5, 1.1, h.win(), dp=.14)]
    h.wall(S, 0, Y, SIDING, c, wins, top=.5)
    sd = lambda: [W(1.0, 1.05, 1.5, 1.1, h.win(), dp=.14), W(4.2, 1.05, 1.5, 1.1, h.win(), dp=.14), W(1.0, 4.05, 1.5, 1.1, h.win(), dp=.14), W(4.2, 4.05, 1.5, 1.1, h.win(), dp=.14)]
    h.wall(E, 0, Y, SIDING, c, sd()); h.wall(Wt, 0, Y, SIDING, c, sd()[:2] if h.seed % 2 else sd()); h.wall(N, 0, Y, SIDING, c, [W(i * U + .6, y, 1.7, 2.0 if y < 1 else 1.2, h.win(), sill=y > 1, flush=True) for i in range(4) for y in (.25, 4.0)])
    for f in (S, E, Wt, N): blk(M, f, -.03, yf - .22, f.w + .06, .18, 0, .05, dim(c, .80), faces="ftb"); blk(D, f, 0, .22, .12, Y - .22, 0, .04, lit(c, 1.04), faces="fr"); blk(D, f, f.w - .12, .22, .12, Y - .22, 0, .04, lit(c, 1.04), faces="fl")
    h.gable(x0, x1, z0, z1, Y, 1.25, "x", 1.45, .45, layer=METALROOF, c=rf, bc=lit(c, 1.04), gw=SIDING, gc=c, caps=0, raft=0, sc=C(.80, .78, .74), oe2=.5, down=((.5, (9.9, 3.1)), (.5, 12.1)), th=.11)
    # 二层外廊：楼板、柱、铁栏 + 波纹板
    f = S; blk(M, f, -.05, yf - .18, cw + .25, .18, 0, pr, C(.74, .74, .73)); blk(M, f, -.05, yf - .30, cw + .25, .12, pr - .10, pr, st, faces="fbr"); [D.beam(f.p(a, yf - .24, 0), f.p(a, yf - .24, pr - .05), .08, .12, FLAT, st) for a in np.linspace(.1, cw, 5)]
    for a in (.05, 4.35, cw + .10): M.beam(f.p(a, 0, pr - .06), f.p(a, Y - (pr - .06) * 1.25 / 3.35 + .03, pr - .06), .10, .10, FLAT, st)
    h.rail(f.p(0, yf, pr - .05), f.p(cw + .05, yf, pr - .05), 1.08, st, .30, .013); h.rail(f.p(-.03, yf, 0), f.p(-.03, yf, pr - .05), 1.08, st, .165, .012)
    for a in (1.45, 4.35, 7.25): M.slab(f.p(a, yf + .12, pr - .02), f.p(a + 1.25, yf + .12, pr - .02), f.p(a + 1.25, yf + .95, pr - .02), f.p(a, yf + .95, pr - .02), CORRUG, C(.86, .90, .90), n=f.n); M.slab(f.p(a, yf + .12, pr - .08), f.p(a + 1.25, yf + .12, pr - .08), f.p(a + 1.25, yf + .95, pr - .08), f.p(a, yf + .95, pr - .08), CORRUG, C(.66, .70, .72), n=-f.n)
    M.solid(((x0 + cw / 2 + .05), yf - .2, z1 + pr / 2), (cw + .2, .2, pr))
    # 外楼梯：从右端上来，接外廊
    n = 15; run = .245; sx = x0 + cw + .18; h.stairs((sx + n * run, .04, z1 + pr / 2 + .02), (-1, 0, 0), 1.10, n, (yf - .04) / n, run, st, C(.56, .58, .60)); M.beam((sx + 2.0, 0, z1 + pr - .1), (sx + 2.0, 1.45, z1 + pr - .1), .09, .09, FLAT, st)
    # 每户：门灯、门牌、燃气表、洗衣机、空调
    for j, y in enumerate((0.04, yf)):
        for i in range(3 + (j == 0)):
            a = i * U; h.lamp(S, a + 1.36, y + 2.12, dk) if (i + j) % 2 == 0 else None; h.stick(S, a + 1.28, y + 1.45, .20, .10, .015, "nameplate_%d" % ((i + j * 3 + h.seed) % 6)); h.meter(S, a + 2.60, y + 1.2 if j else 1.35, 0) if i == 0 else None
            if (i + j + h.seed) % 2 == 0 and i < 3: _washer(h, S, a + 1.72, y)
            elif i < 3 and j == 0: h.ac(S, a + 1.66, y + .08, False)
            elif i < 3: h.pot(*S.p(a + 2.1, 0, .32)[[0, 2]], .7, i % 2, yf, plant=1)
    _mailboxes(h, S, 10.35, .95, 2, 4); D.prism((x0 + 10.0, .04, z1 + .35), 9, .20, .24, .40, FLAT, C(.20, .40, .70), C(.26, .50, .82), cap=False)
    h.stick(Wt, 5.1, 2.1, 1.1, .55, .03, "nameplate_%d" % ((h.seed + 2) % 6)); h.planter(-5.3, -.35, 1.3, y=.04); h.pot(-4.2, -.4, .9, 0, .04, plant=3); h.pot(2.25, -.4, .8, 1, .04, plant=2)
    h.fence((-6.5, -9.8), (-6.5, -2.4), 1.3, holes=0, ends=(1, 1)); h.ac(E, 2.8, 4.05); h.ac(Wt, 2.75, 4.05); h.ac(N, 2.3, .14, False); h.meter(E, 6.0, .8, 2); h.vent(Wt, 3.0, 2.5); h.wire(Wt, 6.2, .3, 5.6); h.antenna(-3.6, Y + 1.36, -6.05, 1.9); h.laundry(F((0, 0, -9.4), *N_, 6), .5, 3.2, 2.15, .35, 5)
    h.body(x0, x1, z0, z1, Y + .6)


def _washer(h, f, a, y):
    """门口的洗衣机"""
    D = h.M; c = C(.92, .92, .93); blk(D, f, a, y, .60, .78, .06, .62, c); blk(D, f, a + .03, y + .78, .54, .05, .10, .50, C(.70, .76, .82), faces="ftlr"); blk(D, f, a, y + .78, .60, .14, .06, .14, c, faces="ftlr"); D.face(f.p(a + .06, y + .62, .632), f.u, .48, .09, f.n, FLAT, C(.46, .54, .64)); bar(D, f.p(a + .5, y + 1.15, .02), f.p(a + .5, y + .9, .16), .014, C(.6, .62, .65))


# ==================================================================================================== 11 三层白公寓
def apart_white(h):
    h.front = False
    c = h.pick(C(.95, .95, .94), C(.93, .89, .82), C(.84, .88, .92)); ac_ = h.pick(C(.34, .45, .60), C(.72, .45, .36), C(.40, .54, .48)); dk = C(.24, .25, .28); M, D = h.M, h.D; x0, x1, z0, z1 = -6.6, 6.6, -10.5, -1.85; Y, P = 9.15, 9.95; S, N, E, Wt = sides(x0, x1, z0, z1); FL = (0, 3.1, 6.1); UW_ = 3.45; BW = 3 * UW_
    yard(h, -7, 7, -10.95, 0, .04, SLAB); h.plinth(x0, x1, z0, z1, .25)
    wins = []
    for j, y in enumerate(FL):
        for i in range(3): a = i * UW_; wins += [W(a + .35, y + .22, 1.85, 2.05, h.win(), fc=ALU, sash=2, sill=False, dp=.18)]
    h.wall(S, 0, P, PLASTER, c, wins, a1=BW, top=0)
    # 楼梯间：深色瓷砖竖带
    cs = [W(BW + .65, .04, 1.55, 2.42, None, dp=.95)] + [W(BW + 1.18, y, .50, 2.1, "frost_up", fc=dk, sash=1, dp=.22, sill=False, trans=1.0) for y in (3.4, 6.4)]
    h.wall(S, 0, P, TILE_S, ac_, cs, a0=BW, top=0); recess(h, S, BW + .65, .04, 1.55, 2.42, .95, PLASTER, dim(c, .92), [W(.10, .10, 1.35, 2.1, "lobby", fc=dk, sash=2, sill=False, dp=.05, e=.12)]); blk(M, S, BW + .15, 2.64, 2.45, .16, 0, 1.0, C(.90, .90, .90)); blk(M, S, BW - .06, 0, .14, P, 0, .18, c, faces="flr")
    # 阳台：通长实心栏板（带横缝）+ 分隔板 + 一排空调
    pr = 1.35
    for y in FL[1:]:
        yb = y + .04; blk(M, S, 0, yb - .20, BW - .06, .20, 0, pr, C(.86, .86, .86))
        for (q0, q1, nn) in ((S.p(0, yb, pr), S.p(BW - .06, yb, pr), S.n), (S.p(0, yb, 0), S.p(0, yb, pr), -S.u), (S.p(BW - .06, yb, pr), S.p(BW - .06, yb, 0), S.u)): M.slab(q0, q1, q1 + UP * .78, q0 + UP * .78, FLAT, ao(c, .90), c, n=nn); M.slab(q0 + UP * .78, q1 + UP * .78, q1 + UP * .78 - nn * .10, q0 + UP * .78 - nn * .10, FLAT, lit(c, 1.05), n=UP)
        M.slab(S.p(.1, yb, pr - .10), S.p(BW - .16, yb, pr - .10), S.p(BW - .16, yb + .78, pr - .10), S.p(.1, yb + .78, pr - .10), FLAT, ao(c, .62), n=-S.n); M.beam(S.p(0, yb + 1.08, pr - .05), S.p(BW - .06, yb + 1.08, pr - .05), .055, .05, FLAT, ALU); [bar(D, S.p(a, yb + .76, pr - .05), S.p(a, yb + 1.08, pr - .05), .016, ALU) for a in np.linspace(.05, BW - .12, 7)]
        blk(D, S, 0, yb + .05, BW - .06, .035, pr, pr + .03, ao(c, .66), faces="f"); blk(D, S, 0, yb + .70, BW - .06, .025, pr, pr + .03, ao(c, .78), faces="f")
        for i in range(1, 3): a = i * UW_; M.slab(S.p(a, yb, 0), S.p(a, yb, pr - .12), S.p(a, yb + 1.95, pr - .12), S.p(a, yb + 1.95, 0), FLAT, C(.70, .76, .78), C(.80, .86, .88), n=S.u); M.slab(S.p(a - .04, yb, 0), S.p(a - .04, yb, pr - .12), S.p(a - .04, yb + 1.95, pr - .12), S.p(a - .04, yb + 1.95, 0), FLAT, C(.62, .68, .72), C(.72, .78, .82), n=-S.u); blk(D, S, a - .05, yb, .06, 2.0, pr - .14, pr - .09, ALU, faces="flr")
        for i in range(3): a = i * UW_; h.ac(S, a + 2.38, yb + 1.10)
    for i in range(3): h.ac(S, i * UW_ + 2.38, .12, False, g=M); blk(D, S, i * UW_ + 3.36, .3, .08, 2.3, 0, .07, C(.86, .86, .85), faces="flr")
    blk(M, S, 0, 9.0 + .04, BW - .06, .14, 0, pr - .1, C(.88, .88, .88)); h.laundry(S, .55, 2.2, 3.14 + 1.92, 1.0, 3); h.laundry(S, 7.2, 8.9, 6.14 + 1.92, 1.0, 3)
    h.pipe([S.p(UW_ * 2 + .10, 9.0, .09), S.p(UW_ * 2 + .10, 5, .09), S.p(UW_ * 2 + .10, .06, .09)], C(.82, .82, .82), .048, g=M); h.pipe([S.p(.10, 9.0, .09), S.p(.10, 5, .09), S.p(.10, .06, .09)], C(.82, .82, .82), .048, g=M)
    sw = lambda: [W(a, y + 1.0, 1.15, 1.15, h.win(), flush=True) for y in FL for a in (1.2, 6.2)] + [W(3.9, y + 1.5, .65, .6, "win_frost", sash=1, flush=True) for y in FL]
    for f in (E, Wt): h.wall(f, 0, P, PLASTER, c, sw(), top=0)
    h.wall(N, 0, P, PLASTER, c, [W(i * 4.2 + .6, y + .2, .88, 2.0, "door_home_3", fc=dk, sash=1, sill=False, flush=True) for y in FL for i in range(3)] + [W(i * 4.2 + 2.1, y + 1.2, 1.0, .85, "win_frost", flush=True) for y in FL for i in range(3)], top=0)
    for y in FL[1:]: blk(M, N, 0, y - .16, N.w, .16, 0, .40, C(.84, .84, .84), faces="ftb"); h.rail(N.p(.05, y, .36), N.p(N.w - .05, y, .36), 1.05, ALU, .95, .016)
    for f in (E, Wt): [blk(D, f, 0, y - .16, f.w, .14, 0, .03, ac_, faces="ftb") for y in FL[1:]]
    for f in (S, E, Wt, N): blk(D, f, 0, 9.12, f.w, .05, 0, .03, ao(c, .78), faces="ftb")
    h.flat(x0, x1, z0, z1, Y, .80, c, C(.88, .89, .90), C(.56, .62, .60))
    M.box((5.2, Y, -7.2), (2.4, 2.5, 3.2), 0, PLASTER, ao(c, .82), c, top=ROOFTAR, topc=C(.62, .63, .64)); b = sides(4.0, 6.4, -8.8, -5.6); pent(h, b, Y + 2.4, c); h.window(b[3], W(1.2, Y + .12, .85, 1.95, "door_home_3", flush=True, sash=1, sill=False), c); h.tank(-5.0, Y, -8.6); h.antenna(5.4, Y + 2.5, -8.0, 2.2, .4); [h.ac(F((x, 0, -3.9), *S_, 2), 0, Y + .08, False, g=M) for x in (-1.8, -.5)]
    _mailboxes(h, F(S.p(BW + 2.20, 0, 0), -S.n, -S.u, .9), .06, .85, 3, 3); h.lamp(S, BW + .40, 2.15, dk); h.stick(S, BW + .18, 1.35, .40, .20, .02, "nameplate_%d" % ((h.seed + 1) % 6)); h.step(x0 + BW + .4, x0 + BW + 2.5, z1, z1 + .55, .04, .12, C(.72, .72, .72))
    # 门前：低砌块花坛 + 绿篱
    h.fence((-6.9, -.28), (3.2, -.28), 1.05, c=C(.90, .89, .87), holes=1.8, hy=.45, piers=(.2, 9.9), solid=True); [h.bush(-6.45 + i * .86, .85, -.62, .46, .40, .26, 3, .82, LEAF[0]) for i in range(11)]; h.pot(3.75, -1.3, 1.1, 1, .04, plant=3)
    h.ac(E, 2.6, 4.1); h.ac(Wt, 4.8, 4.1); h.meter(E, .3, 1.3, 1); h.meter(E, 5.0, .75, 2); h.pipe([E.p(8.3, 9.1, .08), E.p(8.3, 5, .08), E.p(8.3, .1, .08)], C(.82, .82, .82), .048, g=M); h.wire(E, .62, 2.0, 9.0); h.pipe([Wt.p(.4, 9.1, .08), Wt.p(.4, 5, .08), Wt.p(.4, .1, .08)], C(.82, .82, .82), .048, g=M)
    h.body(x0, x1, z0, z1, P); [M.solid((x0 + BW / 2, y - .16, z1 + pr / 2), (BW, .2, pr)) for y in FL[1:]]


FN = {n: globals()[n] for n in CATALOG}


def build(name, seed=0):
    h = House(int(seed)); FN[name](h); return h.pack()


# ==================================================================================================== 样板间
def whole(name, seed=0): g = G(); p = build(name, seed); g.add(p["main"]); g.add(p["det"]); return g


def street_ground(L=90):
    """拍照用的路面（步道、排水板、沥青），不交付"""
    g = G(); q = lambda z0, z1, y, l, c: g.flat((-L, y, z0), (L, y, z0), (L, y, z1), (-L, y, z1), UP, l, c); q(0, 1.9, .0, SLAB, C(.80, .79, .78)); q(1.9, 2.15, .0, CURB, C(.86, .86, .85)); g.face((-L, -.14, 2.15), (1, 0, 0), 2 * L, .14, (0, 0, 1), CURB, C(.6, .6, .6)); q(2.15, 2.7, -.012, GUTTER, C(.78, .78, .78)); q(2.7, 9, -.010, ASPHALT, C(.50, .51, .56)); return g


def prof(name):
    """数一栋里每类零件用了多少三角形（det）"""
    import collections
    t = collections.Counter(); depth = [0]
    def wrap(k, fn):
        def g(s, *a, **q):
            n = len(np.concatenate(s.D.I)) // 3 if s.D.I else 0; depth[0] += 1
            try: return fn(s, *a, **q)
            finally:
                depth[0] -= 1; m = len(np.concatenate(s.D.I)) // 3 if s.D.I else 0
                if depth[0] == 0: t[k] += m - n
        return g
    old = {k: v for k, v in vars(House).items() if callable(v) and not k.startswith("__") and k not in ("pick", "win", "art", "pack")}
    for k, v in old.items(): setattr(House, k, wrap(k, v))
    try: tot = kit.tris(build(name)["det"])
    finally: [setattr(House, k, v) for k, v in old.items()]
    print(name, tot, dict(t.most_common()), "散件", tot - sum(t.values()))


if __name__ == "__main__":
    from lab import shoot
    a = sys.argv[1:] or ["count"]; gl = "gl" in a; a = [x for x in a if x != "gl"]; names = list(CATALOG)
    if a[0] == "count":
        for n in names:
            for s in (0, 1, 2) if "all" in a else (0,):
                p = build(n, s); w, d = CATALOG[n]["w"], CATALOG[n]["d"]; P = np.vstack([p["main"].arrays()[0], p["det"].arrays()[0]]); lo, hi = P.min(0), P.max(0); pm = p["main"].arrays()[0]
                print("%-15s s%d main %5d det %5d  x %.2f..%.2f (±%.2f) z %.2f..%.2f (−%.1f) y %.2f..%.2f 碰撞 %d %s" % (n, s, kit.tris(p["main"]), kit.tris(p["det"]), lo[0], hi[0], w / 2, lo[2], hi[2], d, lo[1], hi[1], len(p["main"].solids), "超" if kit.tris(p["main"]) > 1100 or kit.tris(p["det"]) > 2200 else ""))
    elif a[0] == "prof": [prof(n) for n in a[1:] or names]
    elif a[0] == "one":
        for nm in a[1:]:
            nm, sd = (nm.split(":") + ["0"])[:2]; w, d = CATALOG[nm]["w"], CATALOG[nm]["d"]; H = 10 if nm.startswith("apart") and nm != "apart_stair" or nm == "home_tile" else 7
            shoot("homes_" + nm, {"h": whole(nm, int(sd)), "g": street_ground()}, [("h", 0, 0, 0, 0, 1), ("g", 0, 0, 0, 0, 1)], [("f", (1.0, 1.6, 8.6), (0, 3.0 if H < 9 else 4.4, -3), 66), ("e", (w * .75 + 5, 2.4, 6.0), (0, H * .42, -d * .4), 56), ("w", (-w * .75 - 5, 2.4, 6.0), (0, H * .42, -d * .4), 56), ("b", (w * .7 + 4, 5, -d - 9), (0, H * .4, -d * .5), 56), ("t", (9, H + 9, 11), (0, H * .45, -d * .5), 50), ("n1", (-w * .30, 1.6, 2.9), (-w * .12, 1.9, -3), 66), ("n2", (w * .34, 1.6, 2.9), (w * .10, 1.9, -3), 66)], gl=gl, ruler=False)
    elif a[0] == "far":                                       # 只画 main：远处成不成立
        ins, pr, x = [("g", 0, 0, 0, 0, 1)], {"g": street_ground()}, -60.0
        for n in names: w = CATALOG[n]["w"]; pr[n] = build(n, 0)["main"]; ins.append((n, x + w / 2, 0, 0, 0, 1)); x += w + .6
        shoot("homes_far", pr, ins, [("a", (-38, 2.2, 30), (-10, 3, -4), 50), ("b", (40, 14, 46), (8, 2, -4), 50)], gl=gl, ruler=False)
    elif a[0] in ("street", "all"):
        order = [["home_timber", "home_white", "home_yellow", "home_longhouse", "home_tile"], ["home_blue", "apart_brick", "home_modern", "home_old", "apart_stair"], ["apart_white", "home_white:1", "home_tile:1", "home_yellow:1", "home_timber:1"]]
        for k, row in enumerate(order):
            if len(a) > 1 and str(k) not in a[1:]: continue
            pr, ins, x = {"g": street_ground()}, [("g", 0, 0, 0, 0, 1)], 0.0; W_T = sum(CATALOG[n.split(":")[0]]["w"] + .6 for n in row); x = -W_T / 2
            for i, n in enumerate(row): nm, sd = (n.split(":") + ["0"])[:2]; w = CATALOG[nm]["w"]; pr["h%d" % i] = whole(nm, int(sd)); ins.append(("h%d" % i, x + w / 2, 0, 0, 0, 1)); x += w + .6
            shoot("homes_row%d" % k, pr, ins, [("a", (-W_T / 2 + 2, 1.6, 5.2), (W_T * .1, 2.6, -2.0), 52), ("b", (W_T / 2 - 2, 1.6, 5.2), (-W_T * .1, 2.6, -2.0), 52), ("c", (0, 1.6, 8.6), (0, 3.4, -3), 78), ("t", (W_T * .32, 26, 24), (0, 1, -5), 50)], gl=gl, ruler=False)
