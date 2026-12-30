"""Camera for every floating piece in <out>/float*.json: tries 48 directions, keeps the one with the clearest line of sight.
  python views.py <out> <float json> <list of "layer|index" or "all"> <hour> > takes.txt      one --take=... per line for _tasks/scn12/scene_shot.gd"""
import json, os, sys; sys.dont_write_bytecode = True
import numpy as np
OUT, J, HOUR = sys.argv[1], sys.argv[2], sys.argv[3]
R = json.load(open(OUT + "/" + J)); SKIP = ("rocks", "buoy", "boat"); PRE = sys.argv[4] if len(sys.argv) > 4 else "f"; PICK = [int(v) for v in sys.argv[5].split(",")] if len(sys.argv) > 5 else None
names = [f[:-4] for f in sorted(os.listdir(OUT)) if f.endswith(".tri") and f != "caps.tri"]
T = np.concatenate([np.fromfile(OUT + "/" + n + ".tri", "<f4").reshape(-1, 3, 3) for n in names]); LO, HI = T.min(1), T.max(1)

def hits(o, pts, tri):
    a, e1, e2 = tri[:, 0], tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]; n = 0
    for p in pts:
        d = p - o; h = np.cross(d, e2); q = (e1 * h).sum(1); ok = np.abs(q) > 1e-12; f = np.where(ok, 1 / np.where(ok, q, 1), 0); s = o - a
        u = f * (s * h).sum(1); w = np.cross(s, e1); v = f * (w @ d); t = f * (e2 * w).sum(1)
        n += bool((ok & (u >= 0) & (v >= 0) & (u + v <= 1) & (t > .0) & (t < .93)).any())
    return n

K, N = (int(v) for v in os.environ.get("PART", "0/1").split("/")); seen = {}; todo = []
for i, r in enumerate(R):      # no more than --keep alike (same source, same size)
    key = (r["what"], *(round(v) for v in r["dim"])); seen[key] = seen.get(key, 0) + 1
    if seen[key] <= int(os.environ.get("KEEP", "2")): todo.append(i)
for i in todo[K::N]:
    r = R[i]
    if r["what"].split("/")[-1] in SKIP or (PICK is not None and i not in PICK): continue
    c, dim = np.array(r["at"]), np.array(r["dim"]); L = max(5., 1.25 * r["size"] + 3.)
    box = c - L - 1, c + L + 1; near = T[((HI > box[0]) & (LO < box[1])).all(1)].astype(np.float64)
    pts = [c + dim * np.array(k) * .42 for k in ((0, 0, 0), (1, 1, 1), (-1, 1, -1), (1, -1, -1), (-1, -1, 1))]
    best = None
    for el in (12, 32, -14):
        if best is not None and best[0] < .35: break
        for az in range(0, 360, 30):
            a, e = np.radians(az), np.radians(el); o = c + L * np.array([np.cos(a) * np.cos(e), np.sin(e), np.sin(a) * np.cos(e)])
            if o[1] < 1.5: continue
            flat = abs(np.dot(o - c, dim * [1, 0, 1])) / (np.linalg.norm(dim * [1, 0, 1]) * L + 1e-6)      # prefers a slanted look at thin things
            s = hits(o, pts, near) + .25 * abs(flat - .6) + (.0 if el == 12 else .3)
            if best is None or s < best[0]: best = (s, o)
    print("--take=%s%d,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,55,%s" % (PRE, i, *best[1], *c, HOUR), flush=True)
