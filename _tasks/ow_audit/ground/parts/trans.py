"""Cross sections of the coast roads and the coast railway: land mesh against carriageway, shoulder and ballast.
python trans.py -> cache/trans.npz + totals"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../../.."))      # 默认查自己所在的工程
from gnd import *
import cols
DS, DU = 2., .2


def resample(p, ds):
    s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(p[:, [0, 2]], axis=0), axis=1))]
    q = np.arange(ds / 2, s[-1], ds); P = np.stack([np.interp(q, s, p[:, i]) for i in range(3)], 1)
    e = np.stack([np.interp(q + .5, s, p[:, i]) - np.interp(q - .5, s, p[:, i]) for i in (0, 2)], 1); e /= np.linalg.norm(e, axis=1)[:, None]
    return q, P, np.c_[-e[:, 1], e[:, 0]]


def top(layer, x, z, y, up, down, lay=None):
    """highest up-facing hit of layer in [y-down, y+up], nan when none"""
    out = np.full(len(x), np.nan); L = ow.layer(layer)
    if lay is not None: L = L.pick(np.isin(L.lay, lay))
    k = np.floor(np.c_[x, z] / 128).astype(int); u, inv = np.unique(k, axis=0, return_inverse=True); inv = inv.ravel()
    for i, (a, b) in enumerate(u):
        q = np.nonzero(inv == i)[0]; m = L.clip((a * 128 - 1, b * 128 - 1, a * 128 + 129, b * 128 + 129))
        if not len(m): continue
        f, ar = m.face(); m = m.pick((f[:, 1] > .3) & (ar > 1e-5))
        if not len(m): continue
        p, h, t = ow.Drop(m).hits(x[q], z[q]); ok = (h <= y[q][p] + up) & (h >= y[q][p] - down)
        np.fmax.at(out, q[p[ok]], h[ok])
    return out


def section(P, N, us):
    x = P[:, 0, None] + N[:, 0, None] * us; z = P[:, 2, None] + N[:, 1, None] * us
    return x, z, np.repeat(P[:, 1, None], len(us), 1)


if __name__ == "__main__":
    out = {}
    R = {n: r for n, r in ow.roads().items() if n.startswith("coast.")}
    for n, r in R.items():
        hw = r["w"] / 2; s, P, N = resample(np.asarray(r["p"], float), DS); us = np.arange(-(hw + 5), hw + 5.01, DU)
        x, z, y = section(P, N, us); sh = x.shape
        land, road, st = [top(l, x.ravel(), z.ravel(), y.ravel(), u, d).reshape(sh) for l, u, d in (("coast_land", 6, 6), ("coast_road", .6, .6), ("coast_st", .5, .7))]
        cen = np.abs(us) < .3
        lc = np.nanmedian(np.where(cen, land - y, np.nan), 1); tun = np.array([any(a - 6 < q < b + 6 for a, b, *_ in r["info"]["tunnels"]) for q in s])
        ground = (np.abs(np.nan_to_num(lc, nan=-9)) < .6) & ~tun; incity = np.maximum(np.abs(P[:, 0]), np.abs(P[:, 2])) < 979
        G = ground & ~incity
        a = np.abs(us)
        C = (a < hw - .15); poke = G[:, None] & C & (land > np.where(np.isnan(road), y + .03, road) + .005)
        S = (a > hw + .1) & (a < hw + 1.2); sho = np.where(np.isnan(st), np.nan, st); psh = G[:, None] & S & (land > sho + .005)
        ho = G[:, None] & S & ~np.isnan(sho)
        e = (a > hw + 1.3) & (a < hw + 1.6); lout = np.stack([np.nanmedian(np.where(e & (us * sg > 0), land, np.nan), 1) for sg in (-1, 1)], 1); sout = np.stack([np.nanmax(np.where(S & (us * sg > 0), sho, np.nan), 1) for sg in (-1, 1)], 1)
        step = (sout - lout)[G]
        flips = 0
        for sg in (-1, 1):
            q = np.nanmax(np.where(S & (us * sg > 0), land - sho, np.nan), 1)[G] > .005; flips += int((q[1:] != q[:-1]).sum())
        say(n, "sections", len(s), "on ground", int(G.sum()), "carriageway poke m2", round(poke.sum() * DS * DU, 1), "max", round(float(np.nanmax(np.where(poke, land - y, np.nan))) if poke.any() else 0, 2),
            "| shoulder samples", int(ho.sum()), "land over shoulder %.1f%%" % (100 * psh.sum() / max(1, ho.sum())), "max", round(float(np.nanmax(np.where(psh, land - sho, np.nan))) if psh.any() else 0, 2), "patch changes", flips,
            "| drop at shoulder edge pct", np.nanpercentile(step, [1, 25, 50, 75, 99]).round(2).tolist() if (~np.isnan(step)).any() else "", ">.15", int((step > .15).sum()), "floating >.6", int((step > .62).sum()), "of", int((~np.isnan(step)).sum()))
        out[n + "|x"], out[n + "|z"], out[n + "|y"], out[n + "|land"], out[n + "|road"], out[n + "|st"], out[n + "|G"], out[n + "|s"], out[n + "|us"] = x, z, y, land, road, st, G, s, us
    np.savez_compressed(CD + "trans.npz", **out)
