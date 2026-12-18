"""CU-01 车道能不能开：拿烘好的实心盒（out/island.npz 的 S9）沿车道每 0.5 米查一遍。
   check(lanes, S9, ground=None) -> 问题列表（空 = 全过）
     脚下：底 < y + 1 的盒子里顶最高的那个（斜顶按长轴插值）和车道 y 差 ≤ 0.15；相邻采样顶高差 ≤ 0.15；没盒子且 ground 也接不住 = 掉下去
     车身：横向 ±1.1 米、y + 0.4 ~ y + 3.8 里有盒子 = 撞墙
   S9 一行 9 个数：x z ux uz 半长 半宽 头顶高（长轴 −端）尾顶高（+端）底。
   命令行：python -X utf8 _tasks/city_up/drive_check.py → 查引桥 + 桥 + 岛上桥尾的四条车道（±3.2 / ±6.8）和湾岸线六条车道，打印结果。"""
import os, sys
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__))
TOL_Y, TOL_STEP, BODY_W, BODY_Y0, BODY_Y1, STEP = .15, .15, 1.1, .4, 3.8, .5


def resample(P, step=STEP):
    P = np.asarray(P, float); s = np.r_[0, np.cumsum(np.hypot(*np.diff(P[:, [0, 2]], axis=0).T))]; k = np.arange(0, s[-1] + 1e-6, step)
    return np.stack([np.interp(k, s, P[:, i]) for i in range(3)], 1)


class Boxes:
    """按 8 米格子索引的实心盒"""
    def __init__(s, S9, cell=8.0):
        S = np.asarray(S9, float).reshape(-1, 9); s.S = S; s.cell = cell
        ex = np.abs(S[:, 2]) * S[:, 4] + np.abs(S[:, 3]) * S[:, 5]; ez = np.abs(S[:, 3]) * S[:, 4] + np.abs(S[:, 2]) * S[:, 5]; s.idx = {}
        for i in range(len(S)):
            for gx in range(int(np.floor((S[i, 0] - ex[i]) / cell)), int(np.floor((S[i, 0] + ex[i]) / cell)) + 1):
                for gz in range(int(np.floor((S[i, 1] - ez[i]) / cell)), int(np.floor((S[i, 1] + ez[i]) / cell)) + 1): s.idx.setdefault((gx, gz), []).append(i)

    def at(s, x, z):
        """(x, z) 落在哪些盒子里：返回 [(顶, 底, 下标)]"""
        c = s.idx.get((int(np.floor(x / s.cell)), int(np.floor(z / s.cell))))
        if not c: return []
        B = s.S[c]; dx = x - B[:, 0]; dz = z - B[:, 1]; al = dx * B[:, 2] + dz * B[:, 3]; ac = -dx * B[:, 3] + dz * B[:, 2]
        m = (np.abs(al) <= B[:, 4] + 1e-4) & (np.abs(ac) <= B[:, 5] + 1e-4)
        if not m.any(): return []
        B = B[m]; t = np.clip((al[m] + B[:, 4]) / np.maximum(2 * B[:, 4], 1e-6), 0, 1); top = B[:, 6] + (B[:, 7] - B[:, 6]) * t
        return list(zip(top, B[:, 8], np.asarray(c)[m]))


def check(lanes, S9, ground=None, names=None):
    bx = S9 if isinstance(S9, Boxes) else Boxes(S9); out = []
    for li, L in enumerate(lanes):
        nm = names[li] if names else "车道 %d" % li; P = resample(L); n = len(P)
        if n < 2: continue
        t = np.gradient(P[:, [0, 2]], axis=0); t /= np.maximum(np.hypot(*t.T), 1e-9)[:, None]; r = np.stack([-t[:, 1], t[:, 0]], 1)
        worst = (0.0, None); step = (0.0, None); fall = []; hit = []; prev = None
        for i, (x, y, z) in enumerate(P):
            c = [q for q in bx.at(x, z) if q[1] < y + 1.0]
            top = max(q[0] for q in c) if c else None
            if top is None and ground is not None:
                gy = float(ground(x, z)); top = gy if abs(gy - y) <= TOL_Y else None
            if top is None: fall.append((x, y, z))
            else:
                if abs(top - y) > abs(worst[0]): worst = (top - y, (x, y, z))
                if prev is not None and abs(top - prev) > abs(step[0]): step = (top - prev, (x, y, z))
            prev = top
            for o in (-BODY_W, 0.0, BODY_W):
                q = (x + r[i, 0] * o, z + r[i, 1] * o)
                for tp, bt, k in bx.at(*q):
                    if bt < y + BODY_Y1 and tp > y + BODY_Y0: hit.append((round(q[0], 1), round(y, 1), round(q[1], 1), int(k), round(float(bt), 2), round(float(tp), 2))); break
        bad = []
        if abs(worst[0]) > TOL_Y: bad.append("脚下离车道 %.2f（%s）" % (worst[0], np.round(worst[1], 1).tolist()))
        if abs(step[0]) > TOL_STEP: bad.append("相邻采样顶高差 %.2f（%s）" % (step[0], np.round(step[1], 1).tolist()))
        if fall: bad.append("掉下去 %d 处（首个 %s）" % (len(fall), np.round(fall[0], 1).tolist()))
        if hit: bad.append("撞 %d 处（首个 x z=%s 盒 %d 底 %.2f 顶 %.2f）" % (len(hit), (hit[0][0], hit[0][2]), hit[0][3], hit[0][4], hit[0][5]))
        out += ["%s：%s" % (nm, "；".join(bad))] if bad else []
        check.stats = getattr(check, "stats", {}); check.stats[nm] = (n, worst[0], step[0], len(fall), len(hit))
    return out


def hmap_ground():
    f = HERE + "/out/hmap.bin"
    if not os.path.exists(f): return None
    G = np.frombuffer(open(f, "rb").read()[16:16 + 4 * 1024 * 1024], "<f4").reshape(1024, 1024)
    def g(x, z):
        u = (x + 2048) / 4 - .5; v = (z + 2048) / 4 - .5; i = int(np.clip(np.floor(u), 0, 1022)); j = int(np.clip(np.floor(v), 0, 1022)); fu = np.clip(u - i, 0, 1); fv = np.clip(v - j, 0, 1)
        return (G[j, i] * (1 - fu) + G[j, i + 1] * fu) * (1 - fv) + (G[j + 1, i] * (1 - fu) + G[j + 1, i + 1] * fu) * fv
    return g


def main():
    sys.path.insert(0, HERE + "/parts"); sys.path.insert(0, HERE + "/../city_machi")
    import approach, bayshore
    S9 = np.load(HERE + "/out/island.npz")["S9"]; bx = Boxes(S9); gr = hmap_ground()
    pf = approach.road_profile(); lanes = []; names = []
    for o in (-6.8, -3.2, 3.2, 6.8):
        lanes.append(np.stack([pf["x"], pf["y"], np.full_like(pf["x"], -240.5 + o)], 1)); names.append("引桥+桥 z%+.1f" % o)
    Ln = bayshore.lines(); R = Ln["R"]
    for nm, P in (("湾岸线西幅", Ln["A"]), ("湾岸线东幅", Ln["B"])):
        for o in (-3.12, 0.0, 3.12): lanes.append(P + R * o); names.append("%s %+.2f" % (nm, o))
    bad = check(lanes, bx, gr, names)
    for nm, (n, w, st, f, h) in check.stats.items(): print("  %-18s 采样 %5d  脚下最大偏差 %+.3f  相邻顶高差 %+.3f  掉 %d  撞 %d" % (nm, n, w, st, f, h))
    print("drive_check：%s" % ("PASS" if not bad else "FAIL %d 条" % len(bad)))
    for b in bad: print("   " + b)


if __name__ == "__main__": main()
