"""SCN-11：行人脚下的台面高。步道和活动点有些落在栈道、桥头平台上，那里地形低、只有实心盒，cl_folk.gd 只查地形，人就陷在台面里。
把步道中线（和活动点）脚下 0.1 ~ 1.2 米高的台面，按半米格写进 hb_trails.bin 的 deck.at / deck.y；trails.gd decks() 读。
只收大于 MIN_AREA 的台面，长椅、花坛不算。步道、海滨、小岛、晴湾任何一个重烘以后都要再跑一次（walkway.py 之后）。
  python decks.py [--dry] [--publish <母版 hb_trails.bin>]"""
import collections, os, sys
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__)).replace("\\", "/"); GAME = os.path.dirname(os.path.dirname(HERE)); os.environ.setdefault("OW_SRC", GAME)
sys.dont_write_bytecode = True
for p in (HERE + "/lib", HERE + "/ground/parts", GAME + "/../audit/lib", GAME + "/../audit/ground/parts", GAME + "/_tasks/city_machi"): sys.path.append(p)
import owlib as ow, owio, nav, spots, stand
from kit import Pack
STEP, REACH, LOW, HIGH, MIN_AREA = .5, 2.0, .1, 1.2, 8.0      # 半米格；队形最多偏中线 2 米；台面比地形高多少才算；多大才算台面


def deck(x, z):
    g = stand.walk0(x, z); y, who = ow.solid_top(x, z, g + 1.6); return np.where((y > g + LOW) & (y <= g + HIGH) & (np.asarray(who).astype(str) != "bld"), y, np.nan)


def main():
    xz = nav.samples()[2]; s = spots.spots()[:, [0, 2]]; P = np.r_[xz, s]; seed = np.isfinite(deck(P[:, 0], P[:, 1])); print("步道 / 活动点样本", len(P), "陷在台面里", int(seed.sum()))
    r = int(6 / STEP); off = np.array([(a, b) for a in range(-r, r + 1) for b in range(-r, r + 1)]); c0 = np.unique(np.floor(P[seed] / STEP).astype(int), axis=0)
    C = np.unique((c0[:, None] + off[None]).reshape(-1, 2), axis=0); y = deck(*((C + .5) * STEP).T); k = np.isfinite(y); H = {tuple(c): float(v) for c, v in zip(C[k], y[k])}
    keep = {}; done = set()
    for c in map(tuple, c0):      # 从步道踩到的格子往外连：高差 0.3 米以内算同一块台面
        if c not in H or c in done: continue
        part = [c]; done.add(c); q = collections.deque(part)
        while q:
            a = q.popleft()
            for d in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                n = (a[0] + d[0], a[1] + d[1])
                if n in H and n not in done and abs(H[n] - H[a]) < .3: done.add(n); part.append(n); q.append(n)
        if len(part) * STEP ** 2 >= MIN_AREA: keep.update((p, H[p]) for p in part)
    A = np.array(sorted(keep), int).reshape(-1, 2); near = np.zeros(len(A), bool); w = int(REACH / STEP); base = {tuple(c) for c in c0}
    for i, (a, b) in enumerate(A): near[i] = any((a + u, b + v) in base for u in range(-w, w + 1) for v in range(-w, w + 1))
    A = A[near]; Y = np.array([keep[tuple(a)] for a in A], "<f4"); inside = {tuple(a) for a in A}; left = [p for p in P[seed] if tuple(np.floor(p / STEP).astype(int)) not in inside]
    print("台面格", len(A), "| 没收进来的样本", len(left), [tuple(np.round(p, 1)) for p in left[::max(1, len(left) // 8)]][:10])
    if "--dry" in sys.argv: return
    src = owio.Pack("hb_trails.bin"); out = Pack(); out.head = {k: v for k, v in src.head.items() if k != "blocks"}
    for n in src.names():
        if not n.startswith("deck."): out.put(n, np.frombuffer(src.raw(n), "u1"), "u1")
    out.put("deck.at", A, "<i4"); out.put("deck.y", Y, "<f4"); path = src.path; src.f.close(); print("写", path, out.save(path))
    if "--publish" in sys.argv: import shutil; shutil.copy2(path, sys.argv[sys.argv.index("--publish") + 1])


main()
