"""路网小改以后，把 hb_trails.bin 的修正搬到新编号上（SCN-12）。
步道修正按 life.bin + hb_city.bin 的节点号、边号、活动点号存；路网多一个点、少一条边，游戏就整份不用。
位置没变的点、两头都在的边、位置没变的活动点照搬；变了的那几处先不修正。整份重烘还是走 footpath.py / walkway.py 的流程。
  python trails_port.py <旧数据目录（life.bin、hb_city.bin、hb_trails.bin）> <写到哪>"""
import sys
from pathlib import Path
from fairspace import GAME, Package, np
from mesh import Pack


def graph(folder):
    """节点位置、每条边的 (起点, 终点)、活动点"""
    life, city = Package(str(folder/'life')), Package(str(folder/'hb_city'))
    p, s, d = (np.concatenate([life.read('nav.'+k, c, t), city.read('extra.nav.'+k, c, t)]) for k, c, t in (('p', 2, '<f4'), ('start', 1, '<i4'), ('to', 1, '<i4')))
    return p, np.repeat(np.arange(len(p)), np.diff(s.ravel())), d.ravel(), life.read('spots', 7)


def index(old, new):
    """旧号 → 新号，没了的 -1"""
    at = {k: i for i, k in enumerate(new)}
    return np.array([at.get(k, -1) for k in old])


def main(folder, dest):
    p, src, dst, spot = graph(folder)
    q, src2, dst2, spot2 = graph(GAME/'content/map_shibuya/data')
    was = Package(str(folder/'hb_trails'))
    assert was.head['nodes'] == len(p) and was.head['edges'] == len(dst) and was.head['spots'] == len(spot)
    node = index(map(tuple, p.tolist()), map(tuple, q.tolist()))
    edge = index(zip(node[src].tolist(), node[dst].tolist()), zip(src2.tolist(), dst2.tolist()))
    place = index(map(tuple, spot[:, [0, 2, 4]].tolist()), map(tuple, spot2[:, [0, 2, 4]].tolist()))

    # 绕行点一串一串接在节点后面：串里有一头断了，整串不要
    corner = was.read('corner', 7).copy()
    turn = was.read('turn', 3, '<i4').copy()
    n, ends = len(p), corner[:, 3:5].astype(int)
    live = np.ones(len(corner), bool)
    lost = np.concatenate([node < 0, np.zeros(len(corner), bool)])
    bad = {int(b)-n for e, b, _ in turn if edge[e] < 0 and b >= n}
    live[list(bad)] = False
    while True:
        lost[n:] = ~live
        keep = live & ~lost[ends].any(1)
        if (keep == live).all():
            break
        live = keep
    full = np.concatenate([node, np.where(live, len(q)+np.cumsum(live)-1, -1)])
    corner[:, 3:5] = full[ends]
    turn = np.column_stack([edge[turn[:, 0]], full[turn[:, 1]], turn[:, 2]])

    out = Pack()
    out.head.update({k: v for k, v in was.head.items() if k != 'blocks'}, nodes=len(q), edges=len(dst2), spots=len(spot2))
    groups = np.zeros(len(spot2), 'u1')
    groups[place[place >= 0]] = was.read('groups', 1, 'u1').ravel()[place >= 0]
    out.put('groups', groups, 'u1')
    for name, ids in (('rest', place), ('shift', node)):
        a = was.read(name, 4 if name == 'rest' else 3).copy()
        a[:, 0] = ids[a[:, 0].astype(int)]
        if name == 'rest':
            a[:, 3] = node[a[:, 3].astype(int)]
        out.put(name, a[(a[:, [0, -1]] if name == 'rest' else a[:, :1]).min(1) >= 0], '<f4')
    tight = edge[was.read('tight', 1, '<i4').ravel()]
    out.put('tight', np.sort(tight[tight >= 0]), '<i4')
    out.put('turn', turn[turn[:, :2].min(1) >= 0], '<i4')
    out.put('corner', corner[live], '<f4')
    room, hold = was.read('space', 1, 'u1').ravel(), was.read('seats', 1, '<u2').ravel()
    space = np.full(len(dst2), 115, 'u1')
    space[edge[edge >= 0]] = room[:len(dst)][edge >= 0]
    out.put('space', np.concatenate([space, room[len(dst):].reshape(-1, 2)[live].ravel()]), 'u1')
    seats = np.zeros(len(q), '<u2')
    seats[node[node >= 0]] = hold[:n][node >= 0]
    out.put('seats', np.concatenate([seats, hold[n:][live]]), '<u2')
    for name, kind in (('stand', 'i1'), ('deck.at', '<i4'), ('deck.y', '<f4')):
        out.put(name, was.read(name, 1, kind).ravel(), kind)
    print('没搬过去的：点', int((node < 0).sum()), '/', n, '边', int((edge < 0).sum()), '/', len(dst), '活动点', int((place < 0).sum()), '/', len(spot), '绕行点', int((~live).sum()), '/', len(live),
          '| 新的点', len(q)-int((node >= 0).sum()), '边', len(dst2)-int((edge >= 0).sum()), '活动点', len(spot2)-int((place >= 0).sum()))
    print('写', dest, out.save(dest), '字节')


if __name__ == '__main__':
    main(Path(sys.argv[1]), Path(sys.argv[2]))
