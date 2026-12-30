"""SCN-11 markings: harbor (Seiwan). Lines drawn by hb_surface land(): centre / lane / edge line position as the shader samples hb_lanes.png and hb_zones.png,
against the design centreline; zebra, stop bar, arrow and box decals against the land mesh and each other. -> harbor.json"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../../.."))      # 默认查自己所在的工程
import mkcore as M, numpy as np, json, cv2, owlib as ow, owio
from PIL import Image
T = lambda n: np.asarray(Image.open(owio.SRC + "content/map_shibuya/textures/%s.png" % n).convert("RGBA")).astype(float)
EXT, CELLS = np.array([-64., 1280.]), np.array([1920., 640.])


def tex(a, x, z):
    h, w = a.shape[:2]; u = (x - EXT[0]) / CELLS[0] * w - .5; v = (z - EXT[1]) / CELLS[1] * h - .5; i, j = np.floor(u).astype(int), np.floor(v).astype(int); fu, fv = (u - i)[..., None], (v - j)[..., None]; g = lambda p, q: a[np.clip(q, 0, h - 1), np.clip(p, 0, w - 1)]
    return (g(i, j) * (1 - fu) + g(i + 1, j) * fu) * (1 - fv) + (g(i, j + 1) * (1 - fu) + g(i + 1, j + 1) * fu) * fv


def smooth(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


def root(f, t):
    """first sign change of f (rows = stations) along the offsets t"""
    s = f[:, :-1] * f[:, 1:] <= 0; ok = s.any(1) & np.isfinite(f).all(1); i = np.argmax(s, 1); n = np.arange(len(f)); a, b = f[n, i], f[n, i + 1]; return np.where(ok, t[i] + (t[i + 1] - t[i]) * a / np.where(abs(a - b) > 1e-9, a - b, 1), np.nan)


def main():
    L, Z = T("hb_lanes"), T("hb_zones"); R = {k: v for k, v in ow.roads().items() if k.startswith("harbor.")}; out = {}; rows = []; tot = {}; near = []
    others = {k: v["p"] for k, v in R.items()}
    for k, v in R.items():
        p, w = v["p"][:, [0, 2]], v["w"]; ln = np.hypot(*np.diff(p, axis=0).T); s0 = np.r_[0, np.cumsum(ln)]; s = np.arange(4, s0[-1] - 4, .5)
        if len(s) < 8: continue
        c = np.stack([np.interp(s, s0, p[:, 0]), np.interp(s, s0, p[:, 1])], 1); i = np.clip(np.searchsorted(s0, s) - 1, 0, len(ln) - 1); u = (p[i + 1] - p[i]) / ln[i][:, None]; v2 = np.stack([-u[:, 1], u[:, 0]], 1); far = np.full(len(s), 99.)
        for k2, q in others.items():
            if k2 != k: far = np.minimum(far, ow.seg_dist(c[:, 0], c[:, 1], q)[0] - R[k2]["w"] / 2)
        clear = far > w / 2 + 7
        t = np.arange(-2., 2.01, .1); X = c[:, None] + v2[:, None] * t[None, :, None]; m = tex(L, X[..., 0], X[..., 1]); dx = (m[..., 0] + m[..., 1] / 255) * .125 - 16; e = root(dx, t); mask = smooth(.105, .337, m[:, 20, 2] / 255)
        ok = clear & (mask > .5) & np.isfinite(e); rec = dict(name=k, w=round(w, 1), length=round(float(s0[-1]), 1), visible=round(float(ok.mean()), 2))
        lines = {"centre": e}
        for sg, nm in ((-1, "edgeL"), (1, "edgeR")):
            t2 = np.arange(-1.6, 1.61, .08); X = c[:, None] + v2[:, None] * (sg * (w / 2 - .52 + t2))[None, :, None]; z = tex(Z, X[..., 0], X[..., 1])[..., 0]; lines[nm] = root((z / 255 - .5) * 32 + .52, t2)
            if w >= 14:
                X = c[:, None] + v2[:, None] * (sg * (w / 4 + t2))[None, :, None]; m2 = tex(L, X[..., 0], X[..., 1]); lines["lane" + nm[-1]] = root(abs((m2[..., 0] + m2[..., 1] / 255) * .125 - 16) - m2[..., 3] / 255 * 25 * .25, t2)
        nr = ~clear & (mask > .3) & np.isfinite(e)
        if nr.any(): near.append(np.c_[e[nr], c[nr], mask[nr]])
        for nm, q in lines.items():
            o = ok & np.isfinite(q)
            if o.sum() < 12: continue
            d = np.abs(np.gradient(q, s)); h = np.degrees(np.arctan(d[o])); base = np.array([np.nanmean(np.where(ok, q, np.nan)[max(0, a - 12):a + 13]) for a in range(len(s))]); wob = (q - base)[o]
            tot.setdefault(nm[:4], []).append(np.c_[q[o], h, wob, c[o]]); rec[nm] = dict(bias=round(float(q[o].mean()), 3), p95=round(float(np.percentile(abs(q[o]), 95)), 3), max=round(float(abs(q[o]).max()), 3), wobble_max=round(float(abs(wob).max()), 3), heading_p95=round(float(np.percentile(h, 95)), 1))
        rows.append(rec)
    out["roads"] = rows
    for nm, a in tot.items():
        a = np.concatenate(a); w = np.argsort(-abs(a[:, 2]))[:5]; out["total_" + nm] = dict(samples=len(a), abs_p50=round(float(np.median(abs(a[:, 0]))), 3), abs_p95=round(float(np.percentile(abs(a[:, 0]), 95)), 3), abs_max=round(float(abs(a[:, 0]).max()), 3), wobble_p95=round(float(np.percentile(abs(a[:, 2]), 95)), 3), wobble_max=round(float(abs(a[:, 2]).max()), 3), over_5cm=round(float((abs(a[:, 2]) > .05).mean()), 4), heading_p95=round(float(np.percentile(a[:, 1], 95)), 1), worst=[[round(float(x), 1) for x in a[i, 3:]] + [round(float(a[i, 2]), 3)] for i in w]); print(nm, out["total_" + nm])
    nq = np.concatenate(near); w = np.argsort(-abs(nq[:, 0]))[:12]; out['near_junction'] = dict(samples=len(nq), p95=round(float(np.percentile(abs(nq[:, 0]), 95)), 3), max=round(float(abs(nq[:, 0]).max()), 3), over_15cm=int((abs(nq[:, 0]) > .15).sum()), worst=[[round(float(v), 2) for v in nq[i]] for i in w]); print('near', out['near_junction'])
    for r in rows[:0]: print({k: (v if not isinstance(v, dict) else list(v.values())) for k, v in r.items()})
    json.dump(out, open(M.OUT + "/harbor.json", "w"), indent=1)


if __name__ == "__main__": main()
