"""SCN-11：高架记录的修正表。city_bake.elevated() 出原始段后调 fix()，写进 meta.json 的 props.elevated。
原始段直接来自地图数据：每段一块直板，不看楼、不看路，桥墩按死规则（离起点 6 米一根，之后每 22 米一根）立。
这里把要留的线重新定下来（LINES / STAIRS），其余的行作废（类别 1、长度 0，各处都跳过），总行数不变。

桥墩位置不另存一张表：运行时、服务端（city_solids.ts）、地面爆破、绿道、枢纽各自按同一条死规则推，记录又只有 7 列。
所以按规则倒推：一段直线拆成几条首尾相接的记录，每条最多带一根墩，墩正好落在 piers 写的位置；不带墩的不超过 6 米。
这样任何一处读到的墩都相同，不用改格式。拆开只影响数据，girder.py 按线画，看不出接缝。

自检 python _tasks/harbor/girder_check.py（楼的范围要等 widen.py 和市中心补丁之后才定，烘焙这一步核不了）。改完只重写这一项：python _tasks/tokyo/tools/elev_fix.py（不用整图重烘）；--print 只看记录。"""
import json
import math
import os
import subprocess
import sys

RAIL, HIGHWAY, FOOT = 0, 1, 3
DEPTH = {RAIL: 1.6, HIGHWAY: 1.6, 2: 1.6, FOOT: .8}      # 桥面厚，与 city_world_scene._build_elevated 一致
FIRST, STEP, SHORT = 6., 22., 5.98      # 墩的死规则；不带墩的段最长
STAIR_W, RUN, RISE = 3., .65, .51      # 楼梯：净宽、踏面、一级最多高多少（人能迈 1.2；一级一条记录，多了查询慢）
ROWS = 145
KEEP = (13, 14, 15, 16, 17, 18, 19, 20)      # 车站里的四条线（上盖和站台按它们做）、首都高（樱丘高架已整条替掉，运行时丢 1 类）

# 线：名字 → 类别、宽、桥面高、折点、两头、墩（写世界坐标，自动投到线上）。桥面全线一个高度，没有台阶。
# 两头：("wall", 楼号, 楼面两点[, 补墙]) 贴着外墙进楼，girder.py 在那儿开门；("tee", 线名) 接在另一条线的边上；("open",) 断头，封栏杆 / 车挡。
LINES = {
    # 114 号楼这面墙在 52 号楼边上空着一段（kit.py 把整条边当成贴邻，19.5 米以下没出墙），补墙 = 那一段的两端和上下沿；kit.py 补上之后 girder.py 自动不出。
    # 轨道：西头 114 号楼（车辆段整个在它里头）→ 27-69-72 连着的车站楼 → 东口两条线到环道内沿
    "west": dict(kind=RAIL, w=7., top=12.1, pts=[(-46.27, 100.3), (1.55, 94.1)], piers=[(-36.4, 99.)],
                 ends=[("wall", 114, (-49.9, 69.1), (-45.8, 104.3), ((-46.86, 95.2), (-45.8, 104.3), .2, 19.52)), ("wall", 27, (1.3, 90.5), (1.8, 97.8))]),
    "east_a": dict(kind=RAIL, w=7., top=11., pts=[(133.45, 65.), (169.6, 48.63), (198.49, 38.83), (215.15, 33.43), (230.5, 30.), (241.3, 26.4)],
                   piers=[(140.7, 61.7), (168.6, 49.1), (203.2, 37.3), (221., 32.1), (238.1, 27.5)], ends=[("wall", 72, (132.3, 61.2), (136.9, 76.8)), ("open",)]),
    "east_b": dict(kind=RAIL, w=7., top=11., pts=[(135.85, 73.2), (178.55, 62.36), (194.97, 55.46), (211.42, 47.34), (240.3, 34.9)],
                   piers=[(143.6, 71.2), (174.6, 63.4), (207.5, 49.3), (237., 36.3)], ends=[("wall", 72, (132.3, 61.2), (136.9, 76.8)), ("open",)]),
    # 路口南的过街天桥：52 号楼 → 公交岛 → 262 号楼，中间接 26 号楼；东头下楼梯到人行道。
    # 桥底 7.55 米，比路口信号灯横臂的顶（最高 7.47）高 8 厘米；再高 26、262 号楼（顶 10.5）的门就不够高。上面 west 的桥底也跟着留够 2.1 米过人
    "scramble": dict(kind=FOOT, w=4., top=8.35, pts=[(-39., 81.2), (-.1, 77.25)], piers=[(-20.7, 79.36), (-3.2, 77.6)],
                     ends=[("wall", 52, (-39.9, 73.9), (-38.5, 85.2)), ("open",)]),
    "island": dict(kind=FOOT, w=4., top=8.35, pts=[(-20.7, 79.36), (-15.9, 106.), (-.5, 139.), (17.69, 161.74)], piers=[(-15.65, 106.5), (-3.46, 132.6)],
                   ends=[("tee", "scramble"), ("wall", 262, (13.5, 163.4), (21.3, 160.3))]),
    "island_e": dict(kind=FOOT, w=3.4, top=8.35, pts=[(10.3, 124.1), (-6.4, 126.4)], piers=[], ends=[("wall", 26, (9.6, 122.2), (11., 126.)), ("tee", "island")]),
    # 262 ↔ 259：跨路 27 米，两头都架在楼上，不落墩
    "south_w": dict(kind=FOOT, w=4., top=8.15, pts=[(9.7, 164.2), (-14.55, 177.2)], piers=[],
                    ends=[("wall", 262, (9.2, 160.8), (10.2, 167.5)), ("wall", 259, (-16.2, 174.1), (-12.9, 180.3))]),
    # 259 → 东南街角，下楼梯；8.9 米高才能从信号灯横臂上面过，线位在 (6, 222) 那盏路灯和 (37, 210) 那棵树的北边，宽 3.4 才能从 259 号楼的墙角和路灯之间过
    "south_e": dict(kind=FOOT, w=3.4, top=8.9, pts=[(-1.38, 219.97), (1.5, 219.85), (42.5, 202.6)], piers=[(3.8, 218.88), (36.5, 205.12)],
                    ends=[("wall", 259, (-3., 223.2), (-.4, 218.)), ("open",)]),
    # 63 ↔ 57
    "north_e": dict(kind=FOOT, w=4., top=8.8, pts=[(170.7, 91.4), (212.4, 68.15)], piers=[(177.7, 87.5)],
                    ends=[("wall", 63, (169.2, 87.7), (191.3, 142.5)), ("wall", 57, (211.3, 65.1), (213.5, 71.2))]),
}
# 楼梯：从桥边（不从桥头）垂直下去。(线, 直段, 沿桥多远, 侧, 落地处地面高)；侧按 perp：-1 = 走向的左手边（北面）
STAIRS = [("scramble", 0, 37.1, -1, .27), ("south_e", 1, 42.2, -1, .39)]


def perp(u):
    return (-u[1], u[0])


def frame(a, b):
    L = math.dist(a, b); return ((b[0] - a[0]) / L, (b[1] - a[1]) / L), L


def cross(a, u, p, q):
    """a + u·s 与直线 pq 的交点的 s。"""
    d = (q[0] - p[0], q[1] - p[1]); k = u[0] * d[1] - u[1] * d[0]; return ((p[0] - a[0]) * d[1] - (p[1] - a[1]) * d[0]) / k


def along(q, p):
    """点 p 在直段 q 上的 (里程, 离中线)。"""
    x, z = p[0] - q["a"][0], p[1] - q["a"][1]; return x * q["u"][0] + z * q["u"][1], x * q["v"][0] + z * q["v"][1]


def nearest(S, p):
    """p 落在哪一条直段上。"""
    def far(q): s, t = along(q, p); return abs(t) + (0 if -.1 < s < q["L"] + .1 else 1e3)
    return min(S, key=far)


def straights(name):
    """一条线的各直段：起点、走向、长；cut(off) 给离中线 off 的那条纵线的起止里程，
    按转角平分线 / 楼面 / 主桥边线切齐，相邻两块不重叠也不留缝。"""
    g = LINES[name]; P = g["pts"]; out = []
    for i, (a, b) in enumerate(zip(P, P[1:])):
        u, L = frame(a, b); v = perp(u)

        def cut(off, a=a, b=b, u=u, v=v, L=L, i=i):
            o = (a[0] + v[0] * off, a[1] + v[1] * off); r = []
            for end, at, far in ((0, a, P[i - 1] if i else None), (1, b, P[i + 2] if i + 2 < len(P) else None)):
                e = g["ends"][end]
                if far is not None:      # 转角平分线
                    w = frame(far, at)[0] if end == 0 else frame(at, far)[0]; m = perp((u[0] + w[0], u[1] + w[1])); r.append(cross(o, u, at, (at[0] + m[0], at[1] + m[1])))
                elif e[0] == "wall": r.append(cross(o, u, e[2], e[3]) + (-.3 if end == 0 else .3))      # 伸进墙里 30 厘米，端面不和墙面共面
                elif e[0] == "tee":      # 主桥这一侧的边线
                    q = nearest(straights(e[1]), at); h = math.copysign(LINES[e[1]]["w"] * .5, along(q, b if end == 0 else a)[1])
                    p = (q["a"][0] + q["v"][0] * h, q["a"][1] + q["v"][1] * h); r.append(cross(o, u, p, (p[0] + q["u"][0], p[1] + q["u"][1])))
                else: r.append(0. if end == 0 else L)
            return r[0], r[1]
        out.append(dict(line=name, i=i, a=a, b=b, u=u, v=v, L=L, cut=cut))
    return out


def gaps(name):
    """接在这条线边上的支桥和楼梯：[(直段, 侧, s0, s1)]，主桥栏杆在这一截断开（净口，支桥取栏杆内侧之间）。"""
    out = []; S = straights(name)
    for n, g in LINES.items():
        for end, e in enumerate(g["ends"]):
            if e[0] != "tee" or e[1] != name: continue
            q = straights(n)[-end]; m = nearest(S, q["b"] if end else q["a"]); h = g["w"] * .5 - .4; r = []
            for off in (-h, h):
                s = q["cut"](off)[end]; r.append(along(m, [q["a"][k] + q["u"][k] * s + q["v"][k] * off for k in (0, 1)])[0])
            out.append((m["i"], 1 if along(m, q["a"] if end else q["b"])[1] > 0 else -1, min(r), max(r)))
    return out + [(i, side, s - STAIR_W * .5, s + STAIR_W * .5) for n, i, s, side, _ in STAIRS if n == name]


def stair(k):
    """第 k 座楼梯：桥边中点 p、下行方向 d、沿桥方向 u、桥面高、级数 n（含迈上桥面那一级）、级高、踏步 [(离桥边, 面高)]、水平长。"""
    n, i, s, side, foot = STAIRS[k]; q = straights(n)[i]; g = LINES[n]; h = g["w"] * .5; d = (q["v"][0] * side, q["v"][1] * side)
    p = (q["a"][0] + q["u"][0] * s + d[0] * h, q["a"][1] + q["u"][1] * s + d[1] * h); m = math.ceil((g["top"] - foot) / RISE); r = (g["top"] - foot) / m
    return dict(line=n, p=p, d=d, u=q["u"], top=g["top"], foot=foot, n=m, rise=r, treads=[((j + .5) * RUN, g["top"] - (j + 1) * r) for j in range(m - 1)], length=(m - 1) * RUN)


def fill(a, b):
    n = math.ceil((b - a) / SHORT - 1e-6) if b - a > 1e-6 else 0
    return [(a + (b - a) * k / n, a + (b - a) * (k + 1) / n, False) for k in range(n)]


def split(s0, s1, piers):
    """[s0, s1] 拆成记录 [(起, 止, 倒着写)]：死规则在每条上推出来的墩正好是 piers。
    一根墩两种写法：正着（起点在墩前 6 米，往后最多 22 米）或倒着（对称）。全试一遍取条数最少的。"""
    best = None; n = len(piers); far = STEP - .02
    for bits in range(1 << n):
        seg, at, ok = [], s0, True; rev = [bool(bits >> k & 1) for k in range(n)]
        for k, p in enumerate(piers):
            nxt = s1 if k == n - 1 else piers[k + 1] - (.5 if rev[k + 1] else FIRST)      # 这根墩的段最远能到哪
            if rev[k]:
                hi = p + FIRST; lo = max(at, p - far)
                if hi > nxt + 1e-6 or lo > p - .3: ok = False; break
            else:
                lo = p - FIRST; hi = min(nxt, p + far)
                if k < n - 1 and rev[k + 1]: hi = min(p + far, max(p + .5, piers[k + 1] - far, (p + piers[k + 1]) * .5))
                if lo < at - 1e-6 or hi < p + .3: ok = False; break
            seg += fill(at, lo); seg.append((lo, hi, rev[k])); at = hi
        if not ok: continue
        seg += fill(at, s1)
        if min(b - a for a, b, _ in seg) >= .6 and (best is None or len(seg) < len(best)): best = seg      # 不到 0.5 米的各处都跳过
    assert best, ("拆不出来", s0, s1, piers)
    return best


def rows():
    """按线出记录：{线名: [行, ...]}，楼梯的键是 stair0、stair1……"""
    out = {}
    for n, g in LINES.items():
        S = straights(n); own = [[] for _ in S]; rs = out[n] = []
        for p in g["piers"]:
            q = nearest(S, p); s, t = along(q, p); assert abs(t) < .6, (n, p, t); own[q["i"]].append(s)
        for q, ps in zip(S, own):
            s0, s1 = 0., q["L"]
            # 实心段两头各多 0.4 米再带半圆。断头往里收，圆头大致和看得见的桥头平；岔口从主桥中线往外挪，圆头不从对面探出来
            m = [{"wall": 0., "tee": .6, "open": 1.6 if g["kind"] == FOOT else 2.4}[e[0]] for e in g["ends"]]
            if q["i"] == 0: s0 += m[0]
            if q["i"] == len(S) - 1: s1 -= m[1]
            for a, b, rev in split(s0, s1, sorted(ps)):
                pa, pb = ([round(q["a"][k] + q["u"][k] * s, 2) for k in (0, 1)] for s in ((b, a) if rev else (a, b))); rs.append([*pa, *pb, g["w"], g["top"], g["kind"]])
    for k in range(len(STAIRS)):
        s = stair(k); L = (STAIR_W - .8 - RUN * .8) * .5; rs = out["stair%d" % k] = []
        for t, y in s["treads"]:
            c = [s["p"][j] + s["d"][j] * t for j in (0, 1)]; rs.append([round(c[j] + s["u"][j] * L * e, 2) for e in (-1, 1) for j in (0, 1)] + [round(RUN + .04, 2), round(y, 2), FOOT])
    return out


def slots():
    """行号 → (线名, 线里第几条)。"""
    free = [i for i in range(ROWS) if i not in KEEP]; new = [(n, k) for n, rs in rows().items() for k in range(len(rs))]; assert len(new) <= len(free); return dict(zip(free, new))


def fix(raw, strict=True):
    """原始段 → 修正后的记录。总行数、KEEP 那几行的位置和内容不变，其余行重新排。strict：确认手里是没修正过的原始段。"""
    assert len(raw) == ROWS and [raw[13][:4], raw[17][:4]] == [[56.58, 20.23, 54.69, -11.23], [55.22, 234.93, 137.48, 200.37]], "地图数据变了，LINES 和 KEEP 要重新对一遍"
    assert not strict or [raw[62][:4], raw[84][:4]] == [[169.6, 48.63, 198.49, 38.83], [11.71, 168.08, -4.69, 130.18]], "这不是原始段"
    R = rows(); own = slots(); return [list(r) if i in KEEP else list(R[own[i][0]][own[i][1]]) if i in own else [r[0], r[1], r[0], r[1], r[4], r[5], HIGHWAY] for i, r in enumerate(raw)]


def decode(r, height=None):
    """死规则：一条记录 → 墩的中心 [(x, z)]。给了 height 就按离地高度再筛一遍，和各处读法一致。"""
    L = math.hypot(r[2] - r[0], r[3] - r[1]); o = []; t = FIRST
    while L >= .5 and t < L:
        p = (r[0] + (r[2] - r[0]) / L * t, r[1] + (r[3] - r[1]) / L * t)
        if height is None or r[5] - DEPTH[int(r[6])] - height(*p) > 2.: o.append(p)
        t += STEP
    return o


def main():
    """快路径：只重写 props.elevated（正式数据和 city_life/_base 两份 meta），再重出跟着它走的 ground_dig.bin 和精简 meta。"""
    here = os.path.dirname(os.path.abspath(__file__)); proj = os.path.abspath(os.path.join(here, "..", "..", "..")); data = os.path.join(proj, "content", "map_shibuya", "data")
    for path in (os.path.join(proj, "_tasks", "city_life", "_base", "meta.json"), os.path.join(data, "meta.json")):
        with open(path, encoding="utf-8") as f: m = json.load(f)
        m["props"]["elevated"] = fix(m["props"]["elevated"], False); m["counts"]["elevated"] = ROWS
        with open(path, "w", encoding="utf-8", newline="\r\n") as f: json.dump(m, f, ensure_ascii=False, separators=(",", ":"))      # 与 city_bake.dump_meta 同一格式
    for flag in ("--bake-dig", "--bake-props"): subprocess.run([sys.executable, "-I", "-X", "utf8", os.path.join(here, "city_bake.py"), flag, data], check=True)


if __name__ == "__main__":
    if "--print" in sys.argv:
        for n, rs in rows().items():
            print(n, len(rs))
            for r in rs: print("   ", r, [tuple(round(v, 2) for v in p) for p in decode(r)])
        print("共", sum(map(len, rows().values())), "条，空位", ROWS - len(KEEP))
    else: main()
