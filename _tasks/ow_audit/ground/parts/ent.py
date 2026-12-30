"""Storefront glass panels (vertical quads of the shop layers) against the floor 0.5 m in front of them.
python ent.py -> totals per source; cache/ent_<src>.npz"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../../.."))      # 默认查自己所在的工程
from gnd import *
import cols
from stand import walk0
SRC_L = {"hero": range(16, 24), "harbor_mid": list(range(71, 79)) }


def quads(m, k):
    m = m.pick(k); f, a = m.face(); T = m.tri(); kk = (np.abs(f[:, 1]) < .2) & (a > .05); T, f, aux, lay = T[kk], f[kk], m.aux[kk], m.lay[kk]
    c = np.round(f[:, 0] * 50) * 1e6 + np.round(f[:, 2] * 50) * 1e3
    # pair triangles that share the same bounding box
    key = np.round(np.c_[T.min(1), T.max(1), f[:, [0, 2]]], 2)
    _, u = np.unique(key, axis=0, return_index=True)
    T, f, aux, lay = T[u], f[u], aux[u], lay[u]
    lo = T[:, :, 1].min(1); hi = T[:, :, 1].max(1)
    t = np.stack([-f[:, 2], f[:, 0]], 1); d = (T[:, :, [0, 2]] * t[:, None]).sum(2); r = np.arange(len(T))
    A, B = T[r, d.argmin(1)][:, [0, 2]], T[r, d.argmax(1)][:, [0, 2]]
    return A, B, lo, hi, f, aux, lay


def test(A, B, lo, f, out=.5):
    """floor in front at 5 positions: (n,5)"""
    F = []
    for q in (.1, .3, .5, .7, .9):
        p = A + (B - A) * q
        x, z = p[:, 0] + f[:, 0] * out, p[:, 1] + f[:, 2] * out
        g = walk0(x, z); y, _ = ow.solid_top(x, z, g + 1.0, bld=False); F.append(np.maximum(g, y))
    return np.stack(F, 1)


if __name__ == "__main__":
    for nm, L in SRC_L.items():
        m = ow.layer(nm); A, B, lo, hi, f, aux, lay = quads(m, np.isin(m.lay, list(L)))
        F = test(A, B, lo, f); ln = np.linalg.norm(B - A, axis=1)
        k = (lo - F.min(1) < 1.6) & (hi > F.min(1) + .3) & (hi - lo > .6)
        bur = F.max(1) - lo; gap = lo - F.min(1)
        say(nm, "panels", len(lo), "near street", int(k.sum()), "len", round(ln[k].sum()))
        print("   buried max pct", np.percentile(bur[k], [1, 5, 25, 50, 75, 95, 99, 100]).round(2).tolist(), ">.15", int((bur[k] > .15).sum()), ">.3", int((bur[k] > .3).sum()), ">1", int((bur[k] > 1).sum()))
        print("   sill above floor pct", np.percentile(gap[k], [1, 5, 25, 50, 75, 95, 99, 100]).round(2).tolist(), ">.5", int((gap[k] > .5).sum()), ">1", int((gap[k] > 1).sum()))
        c = (A + B) / 2
        for t, v in (("buried", bur), ("raised", gap)):
            for i in [q for q in np.argsort(-np.where(k, v, -9))[:10]]:
                print("     ", t, "%.2f" % v[i], "len %.1f lo %.2f hi %.2f" % (ln[i], lo[i], hi[i]), "floor", F[i].round(2).tolist(), "at", c[i].round(1).tolist(), "lay", int(lay[i]), "id", int(aux[i]))
        np.savez_compressed(CD + "ent_%s.npz" % nm, A=A, B=B, lo=lo, hi=hi, f=f, aux=aux, lay=lay, F=F, k=k)
