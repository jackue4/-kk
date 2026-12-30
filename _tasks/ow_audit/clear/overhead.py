"""Vertical clearance over every carriageway lane, coast/harbor road and pedestrian path.
python overhead.py k n   tiles k of n -> raw_over_k.npz   (columns: kind id x y z ceilSolid solidSrc ceilMesh meshLayer block)
kind 0 = lane point, 1 = road centreline +-, 2 = pavement path. Lanes carry their own height (deck or ground)."""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../.."))      # 默认查自己所在的工程
from clearlib import *
import time
SKIP = ("trees", "hama_plants", "caps")
TILE = 96.


def samples():
    L = ow.lanes(); P = L["p"]; n = np.repeat(np.arange(len(L["start"])), L["count"])
    order = np.concatenate([np.arange(a, a + c) for a, c in zip(L["start"], L["count"])]); P = P[order]
    t = np.zeros((len(P), 2)); t[1:-1] = P[2:, [0, 2]] - P[:-2, [0, 2]]; t[0] = t[1]; t[-1] = t[-2]
    e = np.flatnonzero(np.diff(n) != 0); t[e] = P[e][:, [0, 2]] - P[e - 1][:, [0, 2]]; t[e + 1] = P[np.minimum(e + 2, len(P) - 1)][:, [0, 2]] - P[e + 1][:, [0, 2]]
    t /= np.maximum(np.hypot(*t.T), 1e-6)[:, None]
    out = []
    for o in (-1.3, 0., 1.3):
        q = P.copy().astype(float); q[:, 0] -= t[:, 1] * o; q[:, 2] += t[:, 0] * o; out.append(np.c_[np.zeros(len(q)), n, q])
    for k, (nm, r) in enumerate(ow.roads().items()):
        if not nm.startswith("coast"): continue
        p = np.asarray(r["p"], float); s = np.r_[0, np.cumsum(np.hypot(*np.diff(p[:, [0, 2]], axis=0).T))]; q = np.arange(0, s[-1], 1.5)
        c = np.stack([np.interp(q, s, p[:, i]) for i in range(3)], 1); t = np.gradient(c[:, [0, 2]], axis=0); t /= np.maximum(np.hypot(*t.T), 1e-6)[:, None]
        for o in np.arange(-r["w"] / 2 + .6, r["w"] / 2, 1.5): out.append(np.c_[np.ones(len(c)), np.full(len(c), k), c[:, 0] - t[:, 1] * o, c[:, 1], c[:, 2] + t[:, 0] * o])
    N = ow.nav(); m = N["frm"] < N["to"]; a, b = N["xz"][N["frm"][m]], N["xz"][N["to"][m]]; d = np.hypot(*(b - a).T); e = np.flatnonzero(m)
    c = np.maximum(1, np.ceil(d / 1.5).astype(int)); i = np.repeat(np.arange(len(c)), c); f = (np.arange(len(i)) - np.repeat(np.r_[0, np.cumsum(c)[:-1]], c)) / c[i]
    q = a[i] + (b - a)[i] * f[:, None]; y = ow.ground(q[:, 0], q[:, 1]); isl = (q[:, 0] > 1340) & (q[:, 0] < 1920) & (q[:, 1] > -650) & (q[:, 1] < 250)
    y = np.where(isl, 6.15, y); out.append(np.c_[np.full(len(q), 2.), e[i], q[:, 0], y, q[:, 1]])
    return np.concatenate(out)


if __name__ == "__main__":
    k, n = int(sys.argv[1]), int(sys.argv[2]); S = samples(); t0 = time.time()
    ti = np.floor(S[:, [2, 4]] / TILE).astype(int); keys, inv = np.unique(ti, axis=0, return_inverse=True); inv = inv.ravel()
    cs, src = ow.solid_ceil(S[:, 2], S[:, 4], S[:, 3] + .5); names = [q for q in ow.names("near") if q not in SKIP]
    cm = np.full(len(S), 1e9); ln = np.full(len(S), -1); bl = np.full(len(S), "", dtype="<U40")
    mine = np.arange(len(keys)) % n == k
    for j in np.flatnonzero(mine):
        I = np.flatnonzero(inv == j); b = (S[I, 2].min() - .1, S[I, 4].min() - .1, S[I, 2].max() + .1, S[I, 4].max() + .1); y0 = S[I, 3].min()
        for li, nm in enumerate(names):
            m = ow.mesh(nm, b)
            if not len(m): continue
            bx = m.box(); m = m.pick((bx[:, 4] > y0 + .5) & (bx[:, 1] < y0 + 60))
            if not len(m): continue
            p, y, tr = ow.Drop(m).hits(S[I, 2], S[I, 4])
            ok = y > S[I, 3][p] + .5; p, y, tr = p[ok], y[ok], tr[ok]
            if not len(p): continue
            o = np.lexsort((y, p)); p, y, tr = p[o], y[o], tr[o]; f = np.r_[True, p[1:] != p[:-1]]; p, y, tr = p[f], y[f], tr[f]
            u = y < cm[I[p]]; cm[I[p[u]]] = y[u]; ln[I[p[u]]] = li; bl[I[p[u]]] = [m.block_name(q) for q in tr[u]]
    M = mine[inv]
    np.savez_compressed(os.path.join(HERE, "raw_over_%d.npz" % k), S=S[M], cs=cs[M], src=src[M], cm=cm[M], ln=ln[M], bl=bl[M], names=np.array(names), N=len(S))
    print("tiles", mine.sum(), "samples", M.sum(), "%.0fs" % (time.time() - t0))
