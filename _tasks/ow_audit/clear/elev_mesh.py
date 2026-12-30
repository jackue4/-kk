"""OSM bridge records: drawn meshes and crowns inside the deck body (between underside and parapet top) and in the walk/track space.
python elev_mesh.py -> raw_elev_mesh.json"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../.."))      # 默认查自己所在的工程
from clearlib import *
from decks import frames
import time

if __name__ == "__main__":
    raw = np.asarray(ow.meta()["props"]["elevated"], float); keep = [i for i in np.flatnonzero(raw[:, 6] != 1) if np.hypot(raw[i, 2] - raw[i, 0], raw[i, 3] - raw[i, 1]) >= .5]
    box, own, S = [], [], []
    for i in keep:
        ax, az, bx, bz, w, top, k = raw[i]; L = np.hypot(bx - ax, bz - az); n = max(1, int(np.ceil(L / 4.))); u = np.array([bx - ax, bz - az]) / L; th = 1.6 if k == 0 else .8
        for j in range(n):
            c = np.array([ax, az]) + u * L * (j + .5) / n; box.append([c[0], c[1], u[0], u[1], L / n / 2, w / 2, top, top, top - th]); own.append(i); S.append(L * (j + .5) / n)
    box, own, S = np.array(box), np.array(own), np.array(S); K = raw[own, 6]; rows = []; t = time.time()
    # arc coordinate unique per record: 1000 * record + chainage
    s = own * 1000. + S; o = np.argsort(s); box, own, S, K, s = box[o], own[o], S[o], K[o], s[o]
    f0 = frames(box, 0, 0, 0)
    for what, kind, lo, hi, side in (("body", None, .05, 1.1, .05), ("space", 0, .25, 4.0, .6), ("space", 3, .1, 2.5, .45)):
        m = np.ones(len(box), bool) if kind is None else K == kind; b = box[m]
        if what == "body": q = b.copy(); q[:, 8] += .1; q[:, 6:8] += 1.0; q[:, 5] -= .06; F = sheared(q)
        else: F = frames(b, lo, hi, side)
        for g in group(sweep_hits(F, s[m], skip=("girder", "trees", "hama_plants", "ground_core"), tile=64.), gap=8.):
            i = int((g["s0"] + 1) // 1000); rows.append(dict(rec=i, kind=int(raw[i, 6]), what=what, layer=g["layer"], block=g["block"], aux=g["aux"], n=g["n"], deep=g["deep"], s0=round(g["s0"] - 1000 * i, 1), s1=round(g["s1"] - 1000 * i, 1), lo=r2(g["lo"]), hi=r2(g["hi"]), lays=sorted(g["lays"])[:5]))
    C = ow.tree_canopy(); x = C[:, [0, 2]]
    for j in np.flatnonzero((np.abs(x) < 330).all(1)):
        r = x[j] - box[:, :2]; al = np.abs((r * box[:, 2:4]).sum(1)) - box[:, 4]; ac = np.abs(r[:, 0] * -box[:, 3] + r[:, 1] * box[:, 2]) - box[:, 5]; e = np.hypot(np.maximum(al, 0), np.maximum(ac, 0)); ok = (e < C[j, 3] * .75) & (C[j, 5] > box[:, 8] + .3) & (C[j, 4] < box[:, 6] + 2.5)
        if ok.any(): i = int(np.where(ok, e, 1e9).argmin()); rows.append(dict(rec=int(own[i]), kind=int(K[i]), what="crown", layer="trees", block="trunk under deck" if e[i] == 0 else "crown", aux=int(j), n=1, deep=round(float(C[j, 3] - e[i]), 1), s0=round(float(S[i]), 1), s1=round(float(S[i]), 1), lo=r2(C[j, [0, 4, 2]]), hi=r2(C[j, [0, 5, 2]]), lays=[]))
    rows.sort(key=lambda q: (q["rec"], q["what"], q["s0"])); save("raw_elev_mesh.json", rows)
    for r in rows: print(r["rec"], r["kind"], r["what"], r["layer"], r["block"], "aux %g" % r["aux"], "n", r["n"], "deep", r["deep"], "s", r["s0"], r["s1"], r["lo"], r["hi"], r["lays"])
    print("%.0fs" % (time.time() - t))
