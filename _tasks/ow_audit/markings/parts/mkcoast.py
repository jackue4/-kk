"""SCN-11 markings: coast / hill road ribbons, their shader lines (UV.x), and the 8 level crossings.
python mkcoast.py            prints totals and writes coast.json"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../../.."))      # 默认查自己所在的工程
import mkcore as M, numpy as np, json, sys
import owlib as ow, owio
P = owio.pack("coast.bin")


def ribbon():
    """road mesh: pos, uv, col, idx (global), one row per triangle"""
    pos = P.f32("road.pos", 3).copy(); uv = P.f32("road.uv", 2); col = P.f32("road.col", 4); ix = P.i32("road.idx").copy()
    for r in P.head["tiles"]["road"]:
        v0, nv, i0, ni = [int(v) for v in r[2:6]]; ix[i0:i0 + ni] += v0
    return pos, uv, col, ix.reshape(-1, 3)


def menger(p):
    """signed curvature (1/m) at the inner vertices of a plan polyline"""
    a, b, c = p[:-2], p[1:-1], p[2:]; u, v = b - a, c - b; cr = u[:, 0] * v[:, 1] - u[:, 1] * v[:, 0]; return 2 * cr / np.maximum(np.linalg.norm(u, axis=1) * np.linalg.norm(v, axis=1) * np.linalg.norm(c - a, axis=1), 1e-9)


def arc(p): return np.r_[0, np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))]


def centre(name):
    """baked 2 m centreline of a road and the cross sections the mesh really has on it (vertices with UV.x = 0)"""
    p = P.f32("road." + name, 3).astype(float); return p


def sections(name, p):
    pos, uv, col, ix = ribbon(); m = np.abs(uv[:, 0]) < 1e-4; q = pos[m]; d, s = ow.seg_dist(q[:, 0], q[:, 2], p[:, [0, 2]]); k = d < .05; s = s[k]; q = q[k]; o = np.argsort(s); s, q = s[o], q[o]; u = np.r_[True, np.diff(s) > .05]; return s[u], q[u].astype(float)


def main():
    out = {}; R = [n[5:] for n in P.names() if n.startswith("road.") and n[5:] not in ("pos", "nrm", "uv", "lay", "col", "idx", "rail")]
    for n in R:
        p = centre(n); s = arc(p[:, [0, 2]]); k = menger(p[:, [0, 2]]); s0, q = sections(n, p)
        if len(q) < 3: out[n] = dict(len=round(float(s[-1]), 1), sections=len(q)); continue
        t = np.diff(q[:, [0, 2]], axis=0); h = np.unwrap(np.arctan2(t[:, 1], t[:, 0])); kink = np.degrees(np.abs(np.diff(h))); ln = np.linalg.norm(t, axis=1)
        x, z = np.interp(s, s0, q[:, 0]), np.interp(s, s0, q[:, 2]); dev = np.hypot(p[:, 0] - x, p[:, 2] - z); dy = np.abs(p[:, 1] - np.interp(s, s0, q[:, 1]))
        # design curve smoothness: heading noise about a 30 m trend
        hd = np.unwrap(np.arctan2(np.gradient(p[:, 2]), np.gradient(p[:, 0]))); w = 15; ke = np.ones(w) / w; tr = np.convolve(np.pad(hd, w // 2, mode="edge"), ke, "valid"); noise = np.degrees(np.abs(hd - tr))
        sg = np.sign(np.where(np.abs(k) > 1 / 400, k, 0)); nz = sg[sg != 0]; flips = int((np.diff(nz) != 0).sum())
        out[n] = dict(len=round(float(s[-1]), 1), sections=len(q), seg_med=round(float(np.median(ln)), 2), seg_max=round(float(ln.max()), 2), kink_p50=round(float(np.median(kink)), 2), kink_p95=round(float(np.percentile(kink, 95)), 2), kink_max=round(float(kink.max()), 2), kinks_over_3deg=int((kink > 3).sum()),
                      chord_dev_max=round(float(dev.max()), 3), dy_max=round(float(dy.max()), 3), s_flips=flips, worst=[round(float(v), 1) for v in q[1:-1][np.argmax(kink)]], min_r=round(float(1 / np.abs(k[2:-2]).max()), 1), bends=[[round(float(v), 2) for v in q[j + 1]] + [round(float(kink[j]), 2)] for j in np.flatnonzero(kink > 2.5)])
    for n, r in out.items(): print(n, {k: v for k, v in r.items() if k != 'bends'}, 'bends', len(r.get('bends', [])))
    json.dump(out, open(M.OUT + "/coast_roads.json", "w"), indent=1); return out


if __name__ == "__main__": main()
