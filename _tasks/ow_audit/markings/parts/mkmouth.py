"""SCN-11 markings: coast / hill roads blocked by a pavement or kerb that runs across the carriageway."""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../../.."))      # 默认查自己所在的工程
import mkcore as M, mkcoast as C, numpy as np, json, owlib as ow
st, rd, land = ow.layer("coast_st"), ow.layer("coast_road"), ow.layer("coast_land"); out = {}
for n in [k[5:] for k in C.P.names() if k.startswith("road.") and k[5:] not in ("pos", "nrm", "uv", "lay", "col", "idx", "rail")]:
    p = C.centre(n); s = C.arc(p[:, [0, 2]]); q = np.arange(0, s[-1], .5); x, y, z = [np.interp(q, s, p[:, i]) for i in range(3)]; a = np.gradient(x), np.gradient(z); l = np.hypot(*a); nx, nz = -a[1] / l, a[0] / l; hit = []
    b = (x.min() - 12, z.min() - 12, x.max() + 12, z.max() + 12); f = st.clip(b); fn, _ = f.face(); f = f.pick(fn[:, 1] > .7); D = ow.Drop(f); R = ow.Drop(rd.clip(b))
    for o in (-2.5, 0., 2.5):
        X, Z = x + nx * o, z + nz * o; ys = D.top(X, Z, below=y + 1.2)[0]; yr = R.top(X, Z, below=y + 1.2)[0]; d = ys - yr; k = np.nonzero((d > .03) & (d < 1.2))[0]; hit += [(round(float(q[i]), 1), o, round(float(X[i]), 1), round(float(ys[i]), 2), round(float(Z[i]), 1), round(float(d[i]), 2)) for i in k]
    out[n] = dict(n=len(hit), hits=hit[:400]); g = np.array([h[0] for h in hit]); print(n, "len", round(float(s[-1])), "hits", len(hit), "s range", (g.min(), g.max()) if len(g) else "-", hit[:3])
json.dump(out, open(M.OUT + "/mouth.json", "w"))
