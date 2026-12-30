"""Vertical surface columns of every near layer: each steep triangle is cut every 0.25 m along its horizontal run into (x, z, ylo, yhi).
Cached in cache/cols_<layer>.npz (x z lo hi f32, id i32 = block / prototype, nx nz i8 outward normal*100). python cols.py [layers...]"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../../.."))      # 默认查自己所在的工程
from gnd import *
STEP = .25
LAY = ["city_bld", "hero", "machi_st", "machi_inst", "ce_room", "coast_st", "coast_det", "coast_inst", "hama", "hama_strand", "tide_clock", "cu_st", "cu_dt", "cu_towers",
       "fair", "harbor_base", "harbor_mid", "harbor_fine", "harbor_props", "platform", "center", "plaza", "festival", "summit", "girder", "boulevard", "haru", "city_props"]
SOFT = ("sakura", "palm", "tree", "bush", "grass", "flower", "leaf", "petal", "pine", "shrub", "wire", "ivy", "hana", "crown", "weed", "tuft", "reed", "vine")


def cols_of(tri, idt, keep=None):
    """tri (T,3,3) f64, idt (T,) -> columns"""
    n = np.cross(tri[:, 2] - tri[:, 0], tri[:, 1] - tri[:, 0])
    a = np.linalg.norm(n, axis=1)
    n = n / np.maximum(a, 1e-12)[:, None]
    ok = (a > .004) & (np.abs(n[:, 1]) < .5)
    tri, n, idt = tri[ok], n[ok], idt[ok]
    if not len(tri):
        return [np.zeros(0)] * 7
    h = np.hypot(n[:, 0], n[:, 2])
    d = np.stack([-n[:, 2] / h, n[:, 0] / h], 1)
    s = tri[:, :, 0] * d[:, None, 0] + tri[:, :, 2] * d[:, None, 1]
    lo, hi = s.min(1), s.max(1)
    k0 = np.ceil(lo / STEP - 1e-6).astype(np.int64)
    k1 = np.floor(hi / STEP + 1e-6).astype(np.int64)
    c = np.maximum(k1 - k0 + 1, 1)
    t = np.repeat(np.arange(len(tri)), c)
    off = np.arange(len(t)) - np.repeat(np.cumsum(c) - c, c)
    q = (k0[t] + off) * STEP
    q = np.where((k1 >= k0)[t], q, (lo + hi)[t] * .5)
    q = np.clip(q, lo[t] + 1e-5, hi[t] - 1e-5)
    Y0, Y1 = np.full(len(t), 1e9), np.full(len(t), -1e9)
    X0, Z0, X1, Z1 = [np.zeros(len(t)) for _ in range(4)]
    for i in range(3):
        j = (i + 1) % 3
        a_, b_ = s[t, i], s[t, j]
        m = (np.minimum(a_, b_) <= q) & (np.maximum(a_, b_) >= q) & (np.abs(a_ - b_) > 1e-7)
        f = np.where(m, (q - a_) / np.where(m, b_ - a_, 1), 0)
        P = tri[t, i] + (tri[t, j] - tri[t, i]) * f[:, None]
        u = m & (P[:, 1] < Y0)
        Y0[u], X0[u], Z0[u] = P[u, 1], P[u, 0], P[u, 2]
        u = m & (P[:, 1] > Y1)
        Y1[u], X1[u], Z1[u] = P[u, 1], P[u, 0], P[u, 2]
    m = Y1 > Y0 + .005
    return [v[m].astype(np.float32) for v in ((X0 + X1) * .5, (Z0 + Z1) * .5, Y0, Y1)] + [idt[t][m].astype(np.int32), (n[t, 0] * 100)[m].astype(np.int8), (n[t, 2] * 100)[m].astype(np.int8)]


def build(name):
    L = ow.layer(name)
    out = []
    if isinstance(L, ow.Inst):
        for k, p in enumerate(L.protos):
            nm = p.name.lower()
            if any(q in nm for q in SOFT) or nm.endswith("~") or not len(p):
                continue
            f, ar = p.face()
            t = p.tri().astype(np.float64)
            sel = np.nonzero(L.pid == k)[0]
            for s0 in range(0, len(sel), 400):
                s = sel[s0:s0 + 400]
                m = L.xf[s].astype(np.float64).reshape(-1, 3, 4)
                q = np.einsum("nij,tvj->ntvi", m[:, :, :3], t) + m[:, None, None, :, 3]
                out.append(cols_of(q.reshape(-1, 3, 3), np.repeat(s, len(t))))
        names = L.names()
    else:
        t = L.tri().astype(np.float64)
        idt = L.aux.astype(np.int64) if name in ("city_bld", "hero", "cu_towers", "center") else L.blk
        for s in range(0, len(t), 300000):
            out.append(cols_of(t[s:s + 300000], idt[s:s + 300000]))
        names = L.blocks
    A = [np.concatenate([o[i] for o in out]) for i in range(7)] if out else [np.zeros(0)] * 7
    np.savez(CD + "cols_%s.npz" % name, x=A[0], z=A[1], lo=A[2], hi=A[3], id=A[4], nx=A[5], nz=A[6], names=np.array(json.dumps(names, ensure_ascii=False)), stamp=np.array(ow._stamp(ow.LAYERS[name]["files"])))
    return len(A[0]), len(L)


def get(name):
    """columns of a layer, rebuilt when the data files changed"""
    p = CD + "cols_%s.npz" % name
    if os.path.exists(p):
        d = np.load(p)
        if str(d["stamp"]) == ow._stamp(ow.LAYERS[name]["files"]):
            return {k: d[k] for k in ("x", "z", "lo", "hi", "id", "nx", "nz")} | {"names": json.loads(str(d["names"]))}
    build(name)
    return get(name)


if __name__ == "__main__":
    for n in (sys.argv[1:] or LAY):
        c = build(n)
        say(n, "columns", c[0], "tris", c[1])
