"""Writes every layer of one tier as raw triangles for floats.rs: <out>/<layer>.tri (T,9 f32) and .grp (T i32: block or instance row).
  python dump.py <out> [near|far|all] [layer,layer]"""
import os, sys; sys.dont_write_bytecode = True
os.environ.setdefault("OW_SRC", os.path.abspath(os.path.dirname(os.path.abspath(__file__)) + "/../../.."))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
from concurrent.futures import ProcessPoolExecutor
import numpy as np
import owlib as ow
from owgeo import Inst


def one(a):
    n, out = a
    m = ow.layer(n)
    f, g = open(out + "/" + n + ".tri", "wb"), open(out + "/" + n + ".grp", "wb")
    if not isinstance(m, Inst):
        m.tri().astype("<f4").tofile(f)
        m.blk.astype("<i4").tofile(g)
        return n, len(m)
    t = 0
    for k, p in enumerate(m.protos):
        s = np.nonzero(m.pid == k)[0]
        q = p.tri().reshape(-1, 3).astype(np.float64)
        step = max(1, 1500000 // max(1, len(p)))
        for i in range(0, len(s) if len(p) else 0, step):
            r = m.xf[s[i:i + step]].astype(np.float64).reshape(-1, 3, 4)
            (np.einsum("nij,vj->nvi", r[:, :, :3], q) + r[:, None, :, 3]).astype("<f4").tofile(f)
            np.repeat(s[i:i + step], len(p)).astype("<i4").tofile(g)
            t += len(r) * len(p)
    return n, t


if __name__ == "__main__":
    out = sys.argv[1]; tier = sys.argv[2] if len(sys.argv) > 2 else "near"
    want = sys.argv[3].split(",") if len(sys.argv) > 3 else [n for n in ow.names() if tier == "all" or ow.LAYERS[n]["tier"] == tier]
    os.makedirs(out, exist_ok=True)
    big = ["life_props", "coast_inst", "trees", "cu_dt", "hero", "ce_room"]
    want.sort(key=lambda n: big.index(n) if n in big else 9)
    with ProcessPoolExecutor(5) as ex:
        for n, t in ex.map(one, [(n, out) for n in want]):
            print(n, t, flush=True)
