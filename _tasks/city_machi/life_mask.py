"""给城市生活层（_tasks/city_life/bake_life.py）用：把樱丘街区的地形 / 地类 / 占地贴进它读的栅格，行人能走进街区，旧的路沿小件、摊位不再往里摆。"""
import os, json, gzip, struct, numpy as np, cv2
F = os.path.dirname(os.path.abspath(__file__)) + "/../../content/map_shibuya/data/machi.bin"
CROSS = []      # 街区自己画的斑马线（x, z），行人从这儿过马路


def load():
    f = open(F, "rb").read(); n = struct.unpack("<I", f[4:8])[0]; h = json.loads(f[8:8 + n]); ix = {b[0]: b for b in h["blocks"]}; return h, lambda k, t: np.frombuffer(gzip.decompress(f[8 + n + ix[k][1]:8 + n + ix[k][1] + ix[k][2]]), t)


def apply(g, bid, terr, meta):
    """返回 (g, bid, terr, meta, 地界掩码 2048²)"""
    h, B = load(); x0, z0, w, hh = h["rect"]; s = slice(z0 + 1024, z0 + 1024 + hh), slice(x0 + 1024, x0 + 1024 + w); own = B("own", "u1").reshape(hh, w) > 0; g, bid, terr = g.copy(), bid.copy(), terr.copy()
    bid[np.isin(bid, h["kill"])] = 0; q = B("life", "u1").reshape(hh, w); g[s] = np.where(own, q, g[s]); terr[s] = np.where(own, B("terr", "<u2").reshape(hh, w) / 100.0 - 50, terr[s]); m = np.zeros((2048, 2048), np.uint8); O = np.zeros((2048, 2048), bool); O[s] = own
    for x, z, r in h.get("clear", []): O[int(z - r) + 1024:int(z + r) + 1025, int(x - r) + 1024:int(x + r) + 1025] = True      # 匝道口：不摆护栏和牌子
    for x, z, ux, uz, hl, hw, a, b, c in B("solids", "<f4").reshape(-1, 9):
        i, j = int(np.clip(x + 1024, 0, 2047)), int(np.clip(z + 1024, 0, 2047))
        if min(a, b) < terr[j, i] + .35 or c > terr[j, i] + 2.2: continue
        u = np.array([ux, uz]); v = np.array([-uz, ux]); p = np.array([[x, z] + u * (hl + .3) * e + v * (hw + .3) * f_ for e, f_ in ((1, 1), (1, -1), (-1, -1), (-1, 1))]); cv2.fillPoly(m, [np.round((p + 1023.5) * 16).astype(np.int32)], 1, 8, 4)
    bid[(m > 0) & (O | (bid == 0))] = 60000; inn = lambda a, b: 0 <= a + 1024 < 2048 and 0 <= b + 1024 < 2048 and O[int(np.floor(b)) + 1024, int(np.floor(a)) + 1024]
    meta = {k: ([r for r in v if not inn(r[0], r[2])] if k in ("lamps", "trees", "poles", "signals", "hedges", "stripes", "dashes") else v) for k, v in meta.items()}; meta["stripes"] = meta["stripes"] + [[x, 0, z, 0, .5, 4] for x, z in h["cross"]]; return g, bid, terr, meta, O
