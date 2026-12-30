"""搬过来的步道（trails_port.py）里，个别新路段会擦到街具或楼角。逐段加一个拐点绕开，拐点紧挨着东西时先把路口点挪开（SCN-12）。
只改 hb_trails.bin 里已有的四种修正：shift 挪点、turn 改去向、corner 加拐点、space 队形让出的宽度。life.bin 的编号不动。
  python detour.py <写到哪> [--dry]        读工程里的 hb_trails.bin；排在 trails_port.py 之后；台面高（decks.py）只在动到栈道附近时才要重跑"""
import os
import sys
from pathlib import Path

import numpy as np

import fixtures as F
import footpath as fp
from fairspace import GAME, Package
from mesh import Pack

sys.dont_write_bytecode = True
os.environ.setdefault('OW_SRC', str(GAME).replace('\\', '/'))
sys.path.append(str(GAME/'_tasks/ow_audit/lib'))
import owlib as ow

NEAR = .39                 # 比这近就算擦到（人的半径 .25 加一点摆动）
WANT = .52                 # 新路段至少离东西这么远
KINDS = {'groups': 'u1', 'rest': '<f4', 'shift': '<f4', 'tight': '<i4', 'turn': '<i4', 'corner': '<f4', 'space': 'u1', 'seats': '<u2', 'stand': 'i1', 'deck.at': '<i4', 'deck.y': '<f4'}


def wall(a, b, sides=(-.3, 0., .3)):
    """线段上（默认两边各让 .3 米）有没有比人高的实心东西：楼、墙、柱"""
    d = b-a
    size = np.linalg.norm(d, axis=1)
    n = np.maximum(2, np.ceil(size/.25).astype(int)+1)
    row = np.repeat(np.arange(len(a)), n)
    t = (np.arange(n.sum())-np.repeat(np.cumsum(n)-n, n))/(n[row]-1)
    side = np.column_stack([-d[:, 1], d[:, 0]])/np.maximum(size, .01)[:, None]
    hit = np.zeros(len(a), bool)
    for off in sides:
        x, z = (a[row]+d[row]*t[:, None]+side[row]*off).T
        g = ow.ground(x, z)
        y, _ = ow.solid_top(x, z, g+1.6)
        np.logical_or.at(hit, row, (y > g+1.2) & (ow.ground_src(x, z) != 3))      # 水面上走的是平台面，台面本身不算墙
    return hit


def main(path, dry):
    labels, rects = F.placed()
    bins = F.index(rects)
    pack = Package('hb_trails')
    data = {k: pack.read(k, 1, KINDS[k]).ravel().copy() for k in pack.blocks}
    head = {k: v for k, v in pack.head.items() if k != 'blocks'}
    pack.file.close()
    p, s, d, k, z = F.live()
    base, edges = head['nodes'], head['edges']
    src = np.repeat(np.arange(len(p)), np.diff(s))
    was = p.copy()
    rev = {(int(a), int(b)): e for e, (a, b) in enumerate(zip(src, d))}

    def near(a, b, limit=1.7):
        """每条线段到最近街具的距离"""
        out = np.full(len(a), limit)
        h = F.query(a, b, rects, bins, limit)
        np.minimum.at(out, h[:, 0].astype(int), h[:, 2])
        return out

    def kerbside(q):
        """画出来的路沿的哪一侧；中心区外不判"""
        v = ow.kerb_dist(*np.atleast_2d(q).T)
        return np.where(np.isfinite(v) & (np.abs(v) < 4.9), np.sign(v), 0)

    def bad():
        i, j, c = F.links((p, s, d, k, z))
        n, w = near(p[i], p[j], .6), wall(p[i], p[j], (0.,))
        q = (n < NEAR) | w
        return i[q], j[q], c[q], n[q], w[q]

    i, j, c, n, w = bad()
    print('擦到的路段', len(i), '其中碰到街具', int((n < .001).sum()), '碰到墙', int(w.sum()))
    # 1. 路口点自己就挨着东西：挪到最近的空处，连着的路段不能变差
    moved = []
    for v in np.unique(np.r_[i, j]):
        if near(p[[v]], p[[v]])[0] >= .5 and not wall(p[[v]], p[[v]])[0]:
            continue
        nb = d[s[v]:s[v+1]]
        g = np.arange(-2.5, 2.51, .25)
        q = p[v]+np.array([(a, b) for a in g for b in g])
        q = q[np.argsort(np.linalg.norm(q-p[v], axis=1))]
        q = q[(near(q, q) >= .6) & ~wall(q, q)]
        q = q[kerbside(q) == kerbside(p[v])[0]] if len(q) else q
        if not len(q):
            print('  没有空处可挪', v, p[v].round(1))
            continue
        a, t = np.repeat(np.arange(len(q)), len(nb)), np.tile(nb, len(q))
        cost = (near(q[a], p[t]) < NEAR) | wall(q[a], p[t])
        cost = cost.reshape(len(q), -1).sum(1)*1.5+np.linalg.norm(q-p[v], axis=1)
        p[v] = q[np.argmin(cost)]
        moved.append(int(v))
    # 2. 还擦着的路段：中间加一个拐点
    i, j, c, n, w = bad()
    corner, turn, extra, left = data['corner'].reshape(-1, 7), {int(a): (int(b), int(e)) for a, b, e in data['turn'].reshape(-1, 3)}, [], []
    for a, b, kind, free, hit in zip(i, j, c, n, w):
        A, B = p[a], p[b]
        if (a, b) not in rev or (b, a) not in rev:
            left.append((a, b, 'one way', free, hit))
            continue
        size = np.linalg.norm(B-A)
        if size < 1.:
            left.append((a, b, 'short', free, hit))
            continue
        u = (B-A)/size
        side = np.array([-u[1], u[0]])
        reach = 1.25 if kind & 127 else 4.
        q = np.array([A+(B-A)*t+side*o for o in sorted(np.r_[np.arange(.2, reach, .2), -np.arange(.2, reach, .2)], key=abs) for t in (.5, .4, .6, .3, .7, .2, .8)])
        off = np.abs((q-A)@side)
        q, off = q[(np.linalg.norm(q-A, axis=1) >= .5) & (np.linalg.norm(q-B, axis=1) >= .5)], off[(np.linalg.norm(q-A, axis=1) >= .5) & (np.linalg.norm(q-B, axis=1) >= .5)]
        if not kind & 127 and kerbside(A)[0] == kerbside(B)[0] != 0:      # 人行道上的路段不拐到车道上去
            ok = kerbside(q) == kerbside(A)[0]
            q, off = q[ok], off[ok]
        if not len(q):
            left.append((a, b, 'kerb', free, hit))
            continue
        room = np.minimum(near(np.tile(A, (len(q), 1)), q), near(q, np.tile(B, (len(q), 1))))
        good = np.minimum(room, WANT)
        for m in np.lexsort((off, -good)):
            if good[m] <= max(free, .1) and not hit:
                m = -1
                break
            if not wall(np.array([A, q[m]]), np.array([q[m], B])).any():
                break
        else:
            m = -1
        if m < 0:
            left.append((a, b, 'none', free, hit))
            continue
        extra.append((int(a), int(b), q[m], int(kind) | 128, float(room[m])))
    print('挪开的路口点', len(moved), '加的拐点', len(extra), '没办法的', len(left), [(int(a), int(b), p[a].round(0).tolist(), t, round(float(f), 2), bool(h)) for a, b, t, f, h in left][:12])

    # 3. 写回
    corner = corner.copy()
    for v in moved:
        if v >= base:
            corner[v-base, :2] = p[v]
    shift = {int(r[0]): r[1:].copy() for r in data['shift'].reshape(-1, 3)}
    shift.update({v: p[v] for v in moved if v < base})

    def redirect(e, to, kind):
        if e < edges:
            turn[e] = (to, kind)
        else:
            corner[(e-edges)//2, 3+(e-edges) % 2] = to
            corner[(e-edges)//2, 5+(e-edges) % 2] = kind

    count, rows, wide = len(corner), [], []
    for t, (a, b, q, kind, room) in enumerate(extra):
        me = base+count+t
        redirect(rev[a, b], me, kind)
        redirect(rev[b, a], me, kind)
        rows.append([*q, z[a], a, b, kind, kind])
        v = int(round(100*np.clip(room-.488, .038, .873)))
        data['space'][[rev[a, b], rev[b, a]]] = v
        wide += [v, v]
    corner = np.vstack([corner, np.array(rows).reshape(-1, 7)]).astype('<f4')
    space = np.r_[data['space'][:edges+2*count], np.array(wide, 'u1')]
    seats = np.r_[data['seats'], np.zeros(len(rows), '<u2')]
    out = Pack()
    out.head.update(head)
    new = dict(data, corner=corner, space=space, seats=seats, turn=np.array([(e, *v) for e, v in sorted(turn.items())], '<i4'), shift=np.array([(v, *q) for v, q in sorted(shift.items())], '<f4'))
    if dry:
        return
    for name in pack.blocks:
        out.put(name, new[name].ravel(), KINDS[name])
    print('写', path, out.save(path), '字节 | 最多挪', round(float(np.linalg.norm(p-was, axis=1).max()), 2), '米')


if __name__ == '__main__':
    main(Path(sys.argv[1]), '--dry' in sys.argv)
