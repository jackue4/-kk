"""CL-02 · 拓宽涩谷中心的商业街（负责人 12-16：「一些商业街道还是有点小拥挤，扩展一下」）：临街的楼往后退，车道、地形、楼高、招牌图都不动。
   读 _base/ 里没拓宽过的数据包（city_bake.py 刚烘出来的那四个文件，不进 git），写回 content/map_shibuya/data/：
   grid_layers.bin（楼号、地类、离楼距离）、bldg.bin（外框、面积）、mesh.bin.gz、meta*.json（招牌 / 屋顶设备跟着墙走）、ground_dig.bin。
   做法：街道中线上每一点量到两边楼的距离 d，不到 9 米的按 min(9, d + 3.5) 往两边扫开；楼被削剩的薄片去掉。
   python _tasks/city_life/widen.py [--take-base] [--check]
      --take-base 刚跑完 city_bake.py 时用：先把 data/ 里的新输出收进 _base/ 再拓宽（data/ 已经拓宽过就不收，免得拓宽两遍）
      --check     只拿原数据重出一遍网格，核对和原包逐字节一致
   之后要重跑：bake_life.py（店面、小件、行人路网）、地图底图（_tasks/worldmap/bake_sheets.py city）"""
import os, sys, json, gzip, math, struct, shutil
import numpy as np, cv2
HERE = os.path.dirname(os.path.abspath(__file__)).replace("\\", "/"); ROOT = HERE + "/../.."; DATA = ROOT + "/content/map_shibuya/data"; B0 = HERE + "/_base"; FILES = ("grid_layers.bin", "bldg.bin", "mesh.bin.gz", "meta.json")
os.environ["AREA"] = "shibuya"; sys.path.insert(0, ROOT + "/_tasks/tokyo/tools"); import city_bake as CB
from pathlib import Path
N, H = 2048, 1024; REC = np.dtype([("base", "<f4"), ("top", "<f4"), ("fh", "<f4"), ("style", "u1"), ("rgb", "u1", 3), ("core", "u1"), ("seed", "u1"), ("x0", "<u2"), ("z0", "<u2"), ("x1", "<u2"), ("z1", "<u2"), ("pad", "<u2"), ("area", "<u4")])
WIDE, ADD, MIN_LOT = 9.0, 3.5, 40      # 中线到楼最多退到这么远 / 每边最多退多少 / 剩下不到这么多平米的楼拆掉


def stop(msg): sys.exit("!! widen.py 停下：" + msg)
def widened(d): return bool((np.frombuffer(open(d + "/bldg.bin", "rb").read(), REC, offset=4)["area"][1:] == 0).any())      # 拓宽时拆掉的楼面积记 0；city_bake.py 刚出来的没有这种


def base():
    """_base/ 只由 --take-base 写：缺了、旧了都停下来说清楚，不自己去别的版本里找"""
    os.makedirs(B0, exist_ok=True); open(B0 + "/.gdignore", "w").close(); read = lambda d, f: open(d + "/" + f, "rb").read(); fresh = all(os.path.exists(DATA + "/" + f) for f in FILES) and not widened(DATA)
    if "--take-base" in sys.argv:
        if not fresh: stop("data/ 里的数据已经拓宽过（或不全），不能当原数据收。先跑 city_bake.py，紧接着再 --take-base")
        for f in FILES: shutil.copyfile(DATA + "/" + f, B0 + "/" + f)
        print("收进 _base/：", *FILES)
    miss = [f for f in FILES if not os.path.exists(B0 + "/" + f)]
    if miss: stop("_base/ 里缺 " + "、".join(miss) + "（没拓宽过的底图，不进 git）。先跑 python -I -X utf8 _tasks/tokyo/tools/city_bake.py，再 python _tasks/city_life/widen.py --take-base")
    if widened(B0): stop("_base/ 里是拓宽过的数据，再跑会拓宽两遍。重跑 city_bake.py，再 --take-base")
    if fresh and "--check" not in sys.argv:
        old = [f for f in FILES if read(DATA, f) != read(B0, f)]
        if old: stop("data/ 里是 city_bake.py 新烘的、_base/ 还是旧的（" + "、".join(old) + " 不一样），照旧跑会把新结果盖掉。要新的就加 --take-base")
    p = open(B0 + "/grid_layers.bin", "rb").read(); n = struct.unpack("<4I", p[4:20]); o = 20; L = []
    for k in n[:3]: L.append(gzip.decompress(p[o:o + k])); o += k
    return L[0], np.frombuffer(L[1], "<u2").reshape(N, N).astype(np.int32), np.frombuffer(L[2], "u1").reshape(N, N, 4).copy(), np.frombuffer(open(B0 + "/bldg.bin", "rb").read(), REC, offset=4).copy(), json.load(open(B0 + "/meta.json", encoding="utf-8"))


def mesh(bid, T, cen, path):
    tops, bases, core = T["top"].astype(float), T["base"].astype(float), T["core"] == 1; geo = CB.Geo(); nq = CB.ring_geo(geo, bid, tops, bases, core)
    for b in np.nonzero(core)[0]:
        x0, z0, x1, z1 = (int(T[b][k]) for k in ("x0", "z0", "x1", "z1")); m = np.zeros((z1 - z0 + 3, x1 - x0 + 3), bool); m[1:-1, 1:-1] = bid[z0:z1 + 1, x0:x1 + 1] == b
        if m.any(): nq += CB.building_geo(geo, int(b), m, x0 - 1, z0 - 1, bases[b], tops[b], ("c", math.floor(cen[b][0] / CB.TILE_CORE), math.floor(cen[b][1] / CB.TILE_CORE)), None)
    return (nq,) + CB.write_mesh(geo, path)


def centroids(bid, n):
    f = bid.ravel(); a = np.maximum(np.bincount(f, minlength=n), 1); return np.stack([np.bincount(f, np.tile(np.arange(N), N), n) / a - H, np.bincount(f, np.repeat(np.arange(N), N), n) / a - H], 1)


def erode(bid, land, core):
    """要扫开的楼像素"""
    X, Z = np.meshgrid(np.arange(N) - H + .5, np.arange(N) - H + .5); R = np.hypot(X, Z); free = bid == 0; D = cv2.distanceTransform(free.astype(np.uint8), cv2.DIST_L2, 5); rid = (D >= cv2.dilate(D, np.ones((3, 3))) - .05) & (D >= 2.0) & (D < WIDE)
    street = (land == 1) | (land == 2); mall = (land == 0) & (X > -172) & (X < -14) & (Z > -96) & (Z < -14)      # 中心街是步行街，地类是「空地」
    rid &= (R < 238) & (street | mall); q = np.zeros((N, N), np.uint8); q[rid] = 1; k, lab, st, _ = cv2.connectedComponentsWithStats(cv2.dilate(q, np.ones((7, 7), np.uint8))); big = np.isin(lab, np.nonzero(np.maximum(st[:, 2], st[:, 3]) >= 26)[0]) & (lab > 0); rid &= big      # 太短的是楼缝，不是街
    F = np.full((N, N), -99., np.float32)
    for j, i in np.argwhere(rid):
        r = min(WIDE, float(D[j, i]) + ADD); k = int(r) + 3; s = np.s_[j - k:j + k + 1, i - k:i + k + 1]; F[s] = np.maximum(F[s], r - np.hypot(X[s] - X[j, i], Z[s] - Z[j, i]))
    F = cv2.GaussianBlur(np.maximum(F, -6), (0, 0), 2.2); return (F > 0) & core[bid] & (bid > 0), rid


def main():
    terr, bid, g, T, meta = base(); n = len(T); cen = centroids(bid, n); core = T["core"] == 1
    if "--check" in sys.argv: p = B0 + "/mesh_check.gz"; print("网格", mesh(bid, T, cen, p), "和原包一致" if gzip.decompress(open(p, "rb").read()) == gzip.decompress(open(B0 + "/mesh.bin.gz", "rb").read()) else "和原包不一致！"); os.remove(p); return
    land = g[..., 0]; cut, rid = erode(bid, land, core & (np.hypot(*cen.T) < 250)); old = bid.copy(); bid = np.where(cut, 0, bid); hit = np.unique(old[cut]); gone = []; far = cv2.distanceTransform((~cut).astype(np.uint8), cv2.DIST_L2, 5) > 7
    for b in hit:      # 削剩的薄片（不到 3 米厚）、碎块去掉
        r = T[b]; s = np.s_[r["z0"]:r["z1"] + 1, r["x0"]:r["x1"] + 1]; m = (bid[s] == b).astype(np.uint8); o = cv2.morphologyEx(np.pad(m, 3), cv2.MORPH_OPEN, np.ones((4, 4), np.uint8))[3:-3, 3:-3] & m; k, lab, st, _ = cv2.connectedComponentsWithStats(o, connectivity=4); ok = np.zeros_like(o)
        for q in range(1, k):
            if st[q, 4] >= MIN_LOT: ok |= (lab == q).astype(np.uint8)
        v = bid[s]; v[(m > 0) & (ok == 0) & ~(far[s] & ok.any())] = 0      # 离退线远的地方原样不动
        if ok.any():      # 退出来的新墙拉直：沿街是一段段直墙，不是锯齿
            q = bid[s] == b; e = np.zeros((q.shape[0] + 4, q.shape[1] + 4), np.uint8); e[2:-2, 2:-2] = q; cs, _ = cv2.findContours(e, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE); f = np.zeros_like(e); cv2.fillPoly(f, [cv2.approxPolyDP(c, 1.45, True) for c in cs if len(c) > 12], 1); v[q & (f[2:-2, 2:-2] == 0) & ~far[s]] = 0
        else: gone.append(int(b))
    new = (old > 0) & (bid == 0); near, lab = cv2.distanceTransformWithLabels((old > 0).astype(np.uint8), cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL); lut = np.zeros(lab.max() + 1, np.uint8); z = old == 0; lut[lab[z]] = land[z]; c = lut[lab]; land[new] = np.where(np.isin(c[new], (1, 2)), 2, 0)      # 退出来的地：挨着马路的当人行道，挨着步行街的当空地铺装
    g[..., 2] = np.clip(CB.chamfer(bid > 0, 8.0) * 31.8, 0, 255).astype(np.uint8)
    f = bid.ravel(); T["area"] = np.bincount(f, minlength=n); T["area"][0] = np.frombuffer(open(B0 + "/bldg.bin", "rb").read(), REC, offset=4)["area"][0]
    for b in hit:
        j, i = np.nonzero(bid == b) if b not in gone else ([0], [0]); T["x0"][b], T["z0"][b], T["x1"][b], T["z1"][b] = min(i), min(j), max(i), max(j)
        if b in gone: T["core"][b] = 0
    print("退楼 %d 栋，其中拆掉 %d 栋；腾出 %d 平米" % (len(hit), len(gone), int(new.sum())))
    P = meta["props"]; ch = set(int(b) for b in hit); B, lost = [], 0
    for e in P["boards"]:
        b, x, y, z_, nx, nz, w = e[:7]
        if b not in ch or b in gone: B += [e] if b not in gone else []; lost += b in gone; continue
        d = []
        for u in np.linspace(-w / 2 + .3, w / 2 - .3, max(3, int(w / .7))):
            px, pz = x - nz * u, z_ + nx * u; s = np.arange(-1.5, 9, .1); k = bid[(pz - nz * s + H).astype(int), (px - nx * s + H).astype(int)] == b; d.append(s[k.argmax()] if k.any() else 99)
        d = np.array(d); ok = d < 9
        if ok.mean() < .7 or np.ptp(d[ok]) > 2.6: lost += 1; continue
        t = float(d[ok].min()) - .15; t = 0.0 if abs(t) < .25 else t; B.append([b, round(x - nx * t, 2), y, round(z_ - nz * t, 2)] + e[4:])
    P["boards"] = B; n0 = len(P["roof"]); ins = lambda e: (bid[int(e[3] - e[6] / 2 - .5) + H:int(e[3] + e[6] / 2 + .5) + H + 1, int(e[1] - e[4] / 2 - .5) + H:int(e[1] + e[4] / 2 + .5) + H + 1] == e[0]).all(); P["roof"] = [e for e in P["roof"] if e[0] not in ch or ins(e)]; print("招牌去掉", lost, "剩", len(B), "屋顶设备去掉", n0 - len(P["roof"]))
    for e in meta["named"]: b = int(bid[int(e["z"]) + H, int(e["x"]) + H]); e["bid"] = b; e["top"] = round(float(T["top"][b]), 1) if b else None
    meta["counts"]["boards"], meta["counts"]["roof"] = len(B), len(P["roof"]); meta["quads"], meta["tiles"], meta["verts"] = mesh(bid, T, cen, DATA + "/mesh.bin.gz"); meta["core_buildings"] = int((T["core"] == 1).sum()); meta.pop("ground_dig", None)
    open(DATA + "/bldg.bin", "wb").write(struct.pack("<I", n) + T.tobytes()); gm = open(DATA + "/ground_mesh.bin", "rb").read(); CB.write_loading_data(DATA, terr, bid.astype("<u2").tobytes(), g.tobytes(), N, float(meta["period"])); open(DATA + "/ground_mesh.bin", "wb").write(gm)      # 地形没动，地面网格留原文件
    meta["ground_dig"] = CB.write_ground_dig(terr, bid.astype("<u2").tobytes(), N, float(meta["period"]), P["elevated"], meta.get("subway_entrances", [])); CB.dump_meta(meta, DATA + "/meta.json"); CB.bake_compact_meta(Path(DATA), Path(DATA))
    s = np.s_[H - 250:H + 250, H - 250:H + 250]; im = np.array([(214, 216, 220), (120, 120, 126), (190, 225, 240), (150, 205, 160), (170, 150, 120), (0, 0, 0), (60, 60, 60)], np.uint8)[land][s]; im[(bid > 0)[s]] = (90, 80, 150); im[new[s]] = (80, 190, 250); im[rid[s]] = (0, 0, 220); cv2.imencode(".jpg", cv2.resize(im, None, fx=2.2, fy=2.2, interpolation=cv2.INTER_NEAREST))[1].tofile(ROOT + "/_shots/preview/_cl_wide.jpg")


if __name__ == "__main__": main()
