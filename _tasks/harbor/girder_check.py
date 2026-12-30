"""SCN-11：高架自检。读包里的 meta.json、分层栅格和 hb_girder.bin，核对线位、桥墩、净高、楼梯和运行时对账锚点。
python _tasks/harbor/girder_check.py（只读，几秒）。有问题退出码 1。"""
import sys, json, math, gzip, struct
sys.dont_write_bytecode = True
from mesh import *
from center import Atlas
sys.path.insert(0, str(GAME / '_tasks/tokyo/tools'))
import elev_fix as E

ROAD, GREEN, WATER = 1, 3, 5
SPAN, CLEAR, HEAD = 40.05, 6., 2.1      # 跨度、车行道净高、桥下过人净高
PROPS = (('signals', '信号灯', 4.3, 6.56), ('lamps', '路灯', 2.45, 7.95))      # 横臂多长、顶离地多高（模型量的）


def main():
    A = Atlas(); bad = []; note = []; props = json.loads((GAME / 'content/map_shibuya/data/meta.json').read_bytes())['props']; rs = props['elevated']; half = A.bid.shape[0] // 2
    raw = open(GAME / 'content/map_shibuya/data/grid_layers.bin', 'rb').read(); sz = struct.unpack_from('<4I', raw, 4); at = 20 + sum(sz[:3]); land = np.frombuffer(gzip.decompress(raw[at:at + sz[3]]), np.uint8).reshape(A.bid.shape)
    def grid(G, x, z): return int(G[int(z // 1) + half, int(x // 1) + half])
    def ground(x, z):
        i, j = int((x + half - .5) // 1), int((z + half - .5) // 1); a, b = x + half - .5 - i, z + half - .5 - j; h = A.elev[j:j + 2, i:i + 2]; return float(np.array([1 - b, b]) @ h @ np.array([1 - a, a]))
    def disc(x, z, r): return [(x + a * r, z + b * r) for a in (-1, 0, 1) for b in (-1, 0, 1)]

    if rs != E.fix(rs, False): bad.append('meta.json 的高架记录和 elev_fix 的表不一致，先跑 elev_fix.py')
    R = E.rows(); decks = []
    for n, g in E.LINES.items():
        S = E.straights(n); bot = g['top'] - E.DEPTH[g['kind']]; piers = [p for r in R[n] for p in E.decode(r, ground)]
        if len(piers) != len(g['piers']) or any(min(math.dist(p, q) for q in piers) > .6 for p in g['piers']): bad.append((n, '推出来的墩和表里不一样', piers))
        stop = [0. if g['ends'][0][0] != 'open' else None]; run = 0.
        for q in S:
            for p in piers:
                if E.nearest(S, p) is q: stop.append(run + E.along(q, p)[0])
            run += q['L']
        if g['ends'][1][0] != 'open': stop.append(run)
        stop = sorted(s for s in stop if s is not None); spans = [round(b - a, 1) for a, b in zip(stop, stop[1:])]; tail = (round(stop[0], 1), round(run - stop[-1], 1))
        if max(spans, default=0) > SPAN or max(tail) > 9.: bad.append((n, '跨度', spans, '悬挑', tail))
        for x, z in piers:
            for p in disc(x, z, .8):
                if grid(A.bid, *p): bad.append((n, '墩在楼里', p)); break
                if grid(land, *p) == ROAD: note.append((n, '墩脚 1 米栅格压到车行道', tuple(round(v, 1) for v in p))); break
        low = 99.; pen = set()
        for q in S:
            for s in np.arange(0., q['L'], .5):
                for off in (-g['w'] / 2, 0., g['w'] / 2):
                    x, z = (q['a'][k] + q['u'][k] * s + q['v'][k] * off for k in (0, 1)); b = grid(A.bid, x, z)
                    if grid(land, x, z) == ROAD and not b: low = min(low, bot - ground(x, z))
                    end = min([math.dist((x, z), (q['a'], q['b'])[e]) for e in (0, 1) if q['i'] == (0, len(S) - 1)[e] and g['ends'][e][0] == 'wall'] or [99.])
                    if b and A.top[b] > bot and end > g['w'] / 2 + 1.2: pen.add((b, round(x), round(z)))
        if low < CLEAR: bad.append((n, '车行道净高', round(low, 2)))
        if pen: bad.append((n, '桥面进楼', sorted(pen)[:6]))
        decks.append((n, S, g)); print('%-9s 长 %5.1f 面高 %5.2f 墩 %d 跨度 %s 悬挑 %s 路面以上 %s' % (n, run, g['top'], len(piers), spans, tail, '%.2f' % low if low < 99 else '-'))
    # 上下交叉的两条线：下面的桥面到上面的桥底要能过人
    for i, (n, S, g) in enumerate(decks):
        for m, T, h in decks[i + 1:]:
            if abs(g['top'] - h['top']) < .5: continue
            up, lo = (g, h) if g['top'] > h['top'] else (h, g)
            hit = any(abs(E.along(q, [t['a'][k] + t['u'][k] * s for k in (0, 1)])[1]) < q_w / 2 and 0 < E.along(q, [t['a'][k] + t['u'][k] * s for k in (0, 1)])[0] < q['L'] for q in S for t in T for s in np.arange(0, t['L'], 1.) for q_w in (g['w'],))
            if hit and up['top'] - E.DEPTH[up['kind']] - lo['top'] < HEAD: bad.append((n, m, '交叉处只剩', round(up['top'] - E.DEPTH[up['kind']] - lo['top'], 2)))
    # 街上的灯：杆和横臂（朝 yaw）落在桥面范围里的，顶要在桥底 4 厘米以下
    for key, name, arm, tall in PROPS:
        for x, y, z, yaw in props[key]:
            if abs(x) > 330 or abs(z) > 330: continue
            for n, S, g in decks:
                if y > g['top'] or y + tall < g['top'] - E.DEPTH[g['kind']] - .04: continue
                P = [E.along(q, (x + math.sin(yaw) * a, z + math.cos(yaw) * a)) + (q['L'],) for q in S for a in np.arange(0., arm + .1, .2)]
                if any(0 < s < L and abs(o) < g['w'] / 2 + .05 for s, o, L in P): bad.append((n, name + '穿桥', round(x, 1), round(z, 1), '顶 %.2f' % (y + tall)))
    for k in range(len(E.STAIRS)):
        s = E.stair(k); f = [s['p'][j] + s['d'][j] * (s['length'] + .3) for j in (0, 1)]; g = ground(*f); hit = set()
        for t in np.arange(.3, s['length'] + 1.5, .5):
            for o in (-1.6, 0., 1.6):
                x, z = (s['p'][j] + s['d'][j] * t + s['u'][j] * o for j in (0, 1))
                if grid(A.bid, x, z): hit.add('楼 %d' % grid(A.bid, x, z))
                if grid(land, x, z) in (ROAD, WATER, GREEN): hit.add('地类 %d' % grid(land, x, z))
        last = s['treads'][-1][1] - g; print('stair%d 接 %s：%d 级，级高 %.3f，长 %.2f，落点 (%.1f, %.1f) 地面 %.2f，末级离地 %.2f' % (k, s['line'], s['n'], s['rise'], s['length'], *f, g, last))
        if hit: bad.append(('stair%d' % k, sorted(hit)))
        if not .2 < last < .6: bad.append(('stair%d' % k, '末级离地', round(last, 2)))
    # hb_girder.bin 的对账锚点：和运行时 _elev 同序（每条记录先墩后桥面）
    raw = (GAME / 'content/map_shibuya/data/hb_girder.bin').read_bytes(); n = struct.unpack_from('<I', raw, 4)[0]; head = json.loads(raw[8:8 + n]); blk = next(b for b in head['blocks'] if b[0] == 'anchors')
    want = []
    for r in rs:
        L = math.hypot(r[2] - r[0], r[3] - r[1])
        if r[6] == 1 or L < .5: continue
        u = ((r[2] - r[0]) / L, (r[3] - r[1]) / L); th = E.DEPTH[r[6]]
        for p in E.decode(r, ground): want.append([p[0] - u[0] * .8, p[1] - u[1] * .8, p[0] + u[0] * .8, p[1] + u[1] * .8, .8, r[5] - th, ground(*p) - .5])
        want.append([r[0] - u[0] * .4, r[1] - u[1] * .4, r[2] + u[0] * .4, r[3] + u[1] * .4, r[4] / 2, r[5], r[5] - th])
    have = np.frombuffer(gzip.decompress(raw[8 + n + blk[1]:8 + n + blk[1] + blk[2]]), '<f4').reshape(-1, 7)
    if have.shape != np.shape(want) or abs(have - np.array(want)).max() > .002: bad.append(('hb_girder.bin', '锚点对不上', have.shape, np.shape(want)))
    else: print('锚点 %d 条，全部对上' % len(want))
    for b in note: print('  注意', b)
    for b in bad: print('  问题', b)
    print('问题 %d 处' % len(bad)); return 1 if bad else 0


if __name__ == '__main__': sys.exit(main())
