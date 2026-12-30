"""SCN-13 "float": finds things that hang in the air. Every triangle of the near tier goes into a voxel grid; pieces that never touch the piece with the ground are listed.
  python check.py [--dump] [--voxel .25] [--grow .03] [--min .3]    --dump rewrites the triangles first (needed after a bake)
Output: audit/float.json next to the project copy, table on stdout, biggest first. Exit 1 = something unknown floats (known sky pieces are in KNOWN)."""
import json, os, subprocess, sys, time; sys.dont_write_bytecode = True
os.environ.setdefault("OW_SRC", os.path.abspath(os.path.dirname(os.path.abspath(__file__)) + "/../../.."))
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE + "/../lib")
import numpy as np
import owlib as ow
def arg(k, d): return sys.argv[sys.argv.index(k) + 1] if k in sys.argv else d
OUT = arg("--out", os.path.join(os.environ.get("TEMP", "."), "ow_float"))
KNOWN = {}
INST = {"machi_inst", "coast_inst", "roof_items", "hama_plants", "harbor_props", "trees", "city_props", "life_props", "boulevard", "cars_parked"}      # instanced layers: one instance = one piece
if __name__ == "__main__":
    t0 = time.time()
    if "--dump" in sys.argv or not os.path.isdir(OUT):
        subprocess.run([sys.executable, HERE + "/dump.py", OUT, "near"], check=True, stdout=subprocess.DEVNULL)
    names = [n for n in ow.names("near") if n != "caps" and os.path.exists(OUT + "/" + n + ".tri")]
    print(subprocess.run([HERE + "/floats.exe", OUT, arg("--voxel", ".25"), arg("--grow", ".03"), arg("--threads", "8"), *[n + ("+" if n in INST else "") for n in names]], check=True, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True).stdout.strip())
    comp = np.fromfile(OUT + "/comp.bin", "<u4")
    T = np.concatenate([np.fromfile(OUT + "/" + n + ".tri", "<f4").reshape(-1, 9) for n in names])
    G = np.concatenate([np.fromfile(OUT + "/" + n + ".grp", "<i4") for n in names])
    L = np.concatenate([np.full(os.path.getsize(OUT + "/" + n + ".grp") // 4, i, np.int16) for i, n in enumerate(names)])
    print("read %.0f s" % (time.time() - t0), flush=True)
    cnt = np.bincount(comp); root = cnt.argmax()
    print("pieces", int((cnt > 0).sum()), "world piece", int(cnt[root]), "of", len(comp), flush=True)
    sel = np.nonzero(comp != root)[0]; o = sel[np.argsort(comp[sel], kind="stable")]
    k = comp[o]; st = np.nonzero(np.r_[True, k[1:] != k[:-1]])[0]
    P = T[o].reshape(-1, 3, 3)
    lo, hi = np.minimum.reduceat(P.min(1), st), np.maximum.reduceat(P.max(1), st)
    area = np.add.reduceat(np.linalg.norm(np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0]), axis=1) * .5, st)
    en = np.r_[st[1:], len(o)]; size = np.linalg.norm(hi - lo, axis=1); m = float(arg("--min", ".3"))
    rows = []
    for i in np.nonzero((size >= m) & (area > .004))[0]:
        s = o[st[i]:en[i]]
        rows.append(dict(size=round(float(size[i]), 2), tris=len(s), at=[round(float(v), 2) for v in (lo[i] + hi[i]) / 2], dim=[round(float(v), 2) for v in hi[i] - lo[i]], y0=round(float(lo[i][1]), 2),
                         src=sorted({(names[a], int(b)) for a, b in zip(L[s][:400].tolist(), G[s][:400].tolist())})[:6]))
    rows.sort(key=lambda r: -r["size"])
    big = rows
    print("floating pieces %d, over %.1f m: %d, %.0f s" % (len(st), m, len(big), time.time() - t0), flush=True)
    by, pn = {}, {}
    def label(n, g):
        if n not in INST: return n
        if n not in pn: pn[n] = ow.layer(n)
        return n + "/" + pn[n].protos[pn[n].pid[g]].name
    for r in big:
        r["what"] = "+".join(sorted({label(a, b) for a, b in r["src"]}))
        by.setdefault(r["what"], []).append(r)
    json.dump(rows, open(OUT + "/float" + arg("--tag", "") + ".json", "w"))
    for n, q in sorted(by.items(), key=lambda a: -len(a[1])):
        print("%-60s %5d" % (n, len(q)))
        for r in q[:int(arg("--show", "4"))]: print("      at %s dim %s y0 %.2f tris %d %s" % (r["at"], r["dim"], r["y0"], r["tris"], r["src"][:2]))
