"""terrain against the ballast strip and the coast road ribbons: how often the land mesh comes through"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../../.."))      # 默认查自己所在的工程
import mkcore as M, mkcoast as C, numpy as np, json, owlib as ow
P = C.P; land = ow.layer("coast_land"); S = ow.layer("coast_st"); road = ow.layer("coast_road"); track = S.pick(np.abs(S.lay - 33) < .01); out = {}
def probe(nm, mesh, p, hw, a, b):
    s = C.arc(p[:, [0, 2]]); t = np.gradient(p[:, [0, 2]], axis=0); t /= np.hypot(*t.T)[:, None]; k = np.flatnonzero((s > a) & (s < b)); off = np.linspace(-hw, hw, 15); q = p[k][:, None, [0, 2]] + np.stack([-t[k, 1], t[k, 0]], 1)[:, None] * off[None, :, None]; x, z = q[..., 0].ravel(), q[..., 1].ravel(); G, L = [], []
    for i in range(0, len(x), 4000):
        bx = (x[i:i+4000].min() - 9, z[i:i+4000].min() - 9, x[i:i+4000].max() + 9, z[i:i+4000].max() + 9); u = ow.Drop(mesh.clip(bx)).top(x[i:i+4000], z[i:i+4000])[0]; v = ow.Drop(land.clip(bx)).top(x[i:i+4000], z[i:i+4000], u + 1.5)[0]; G.append(v - u); L.append(u)
    d = np.concatenate(G).reshape(len(k), -1); ok = np.isfinite(d); return dict(n=int(ok.sum()), above=round(float((d[ok] > 0).mean()), 4), within_3cm=round(float((np.abs(d[ok]) < .03).mean()), 4), within_6cm=round(float((np.abs(d[ok]) < .06).mean()), 4), p50=round(float(np.median(d[ok])), 3), p95=round(float(np.percentile(d[ok], 95)), 3), max=round(float(d[ok].max()), 3), sections_hit=int(((d > 0) & ok).any(1).sum()), sections=int(ok.any(1).sum())), k, d
r = P.f32("road.rail", 3).astype(float); s = C.arc(r[:, [0, 2]]); j = int(np.argmin(np.hypot(r[:, 0] - 1060, r[:, 2] - 1064)))
res, k, d = probe("rail", track, r - [0, .2, 0], 1.65, s[j] + 2, s[-1] - 2); out["rail ballast"] = res; print("rail ballast", res)
hit = np.nanmax(np.where(np.isfinite(d), d, -9), 1); w = np.argsort(-hit)[:12]; print([(round(float(r[k[i], 0]), 1), round(float(r[k[i], 2]), 1), round(float(hit[i]), 2)) for i in w])
for n in ("coast", "touge", "north", "west_link", "north_link", "s0", "s240", "s480", "s720", "s-240", "s-480", "s-720", "island"):
    p = C.centre(n); s = C.arc(p[:, [0, 2]]); hw = P.head["roads"][n]["w"] / 2; res, k, d = probe(n, road, p, hw - .05, 1, s[-1] - 1); out[n] = res; h = np.nanmax(np.where(np.isfinite(d), d, -9), 1); w = np.argsort(-h)[:4]; print(n, res, [(round(float(p[k[i], 0]), 1), round(float(p[k[i], 2]), 1), round(float(h[i]), 2)) for i in w])
json.dump(out, open(M.OUT + "/ballast.json", "w"), indent=1)
