"""VH-01 · 把 miniw_assets 里选中的车烘成「车身 + 前轮 + 后轮」、飞行器烘成「机身」：python bake_lib.py [--info] [--only 名,名]
   → _base/cars.bin（再由 bake_cars.gd 存成 .res）、assets/vehicle/<名>.webp（贴图，原尺寸，不带没用的）
   车头朝 +z、底盘贴地、左右对中；尺寸按 SIZE 缩好（米）。轮子按「绑在哪根骨头 + 形状像不像轮子」认，认不准的车在 opts 里按骨头名点名。
   --only：只烘这几台（别的车的 .res / 贴图不动）。2026-12-17 VS-01 加：多张贴图拼一张图集（atlas）、点名轮子、三轮车、飞行器（AIR）。"""
import sys, os, json, struct, math
HERE_ = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE_ + "/../city_life"); INFO = "--info" in sys.argv
ONLY = sys.argv[sys.argv.index("--only") + 1].split(",") if "--only" in sys.argv else None; sys.argv = sys.argv[:1]
from folk import *
from PIL import Image
pi = np.pi; B_ = "05_生物动画"; OUT = HERE_ + "/../../assets/vehicle/"
# 名 → (资源前缀, 车长米, 转多少, 不要的骨骼, opts)。车长 = 负责人 12-17 第二次「车还是有点大」之后的尺寸（街上的轿车 4.36 米）
#   战狼座椅后面的圆盘（Bone030）在追尾镜头里正好挡住主角的头，去掉。骨骼名以 * 结尾 = 前缀匹配。
#   opts：wheels = {"wf": 左前轮骨头, "wr": 左后轮骨头, "right": 右边轮子骨头（扔掉，游戏里由左边的转 180 度）}；atlas = 多张贴图拼一张
#   2026-12-17 VS-01 新四台：扭扭车（史诗）/ 先行者（传说，三轮：前面一个轮子在正中）/ 观光车（至臻）/ 南瓜车（至臻），都去掉气球（高出车身一大截）
CARS = {"meteor": ("小汽车0级", 3.00, pi, ()), "wolf": ("战狼传说0级", 2.20, pi, ("Bone030",)), "cat": ("喵萌敞篷车", 2.35, pi, ()), "wild": ("狂野四驱0级", 2.70, pi, ()),
        "twist": ("庆典扭扭车0级", 2.30, pi, ("Balloon_*",), {"wheels": {"wf": ("wheel_B",), "wr": ("wheel_C",), "right": ("wheel_A", "wheel_D")}}),
        "pioneer": ("先行者0级", 1.95, pi, (), {"wheels": {"wf": ("Bone076",), "wr": ("Bone074",), "right": ("Bone072",)}}),
        "duck": ("观光车0级", 2.90, pi, ("Bone013", "Bone014", "Bone015", "Bone017", "Bone018", "Bone019", "Bone020", "Bone022", "Bone023", "Bone024", "Bone025", "Bone026"),
                 {"wheels": {"wf": ("Bone003",), "wr": ("Bone007",), "right": ("Bone005", "Bone009")}}),
        "pump": ("南瓜车0", 2.90, pi, (), {"wheels": {"wf": ("Bone004",), "wr": ("Bone007",), "right": ("Bone005", "Bone006")}, "atlas": True})}
# 飞行器（2026-12-17 VS-01 占位：飞行器系统还没做，只烘个机身给车库看）。名 → (资源前缀, 最长边米, 转多少, 不要的骨骼, opts)
#   迷你资源的模型车头都朝 -z：一律转半圈。御剑剑柄上的长剑穗（Bone061~068）甩出去两米多、撑大外接框，去掉
AIR = {"bamboo": ("竹蜻蜓0级", 1.60, pi, (), {}), "sword": ("御剑0级", 2.40, pi, ("Bone061", "Bone062", "Bone063", "Bone066", "Bone067", "Bone068"), {"atlas": True}),
       "jet": ("黑飞机0级", 3.40, pi, (), {"atlas": True}), "kite": ("逸韵飞鸢0级0级", 3.20, pi, (), {})}


def comps(p, tri):
    k = np.round(p / (np.ptp(p, axis=0).max()) * 4000).astype(int); _, inv = np.unique(k, axis=0, return_inverse=True); inv = inv.ravel(); par = np.arange(inv.max() + 1)
    def f(x):
        while par[x] != x: par[x] = par[par[x]]; x = par[x]
        return x
    for a, b, c in inv[tri]: par[f(a)] = f(b); par[f(b)] = f(c)
    return np.array([f(x) for x in range(len(par))])[inv]


def dropped(name, drop):
    return any(name == d or (d.endswith("*") and name.startswith(d[:-1])) for d in drop)


def atlas(t, tri, imgs):
    """用到的几张贴图拼一张（每张缩到一样大，网格排开）。返回 (图, 每个三角每个角的新 uv)"""
    ks = sorted({int(k) for k in t[tri[:, 0]] if k >= 0}); S = max(max(imgs[k].size) for k in ks); cols = math.ceil(math.sqrt(len(ks))); rows = math.ceil(len(ks) / cols)
    A = Image.new("RGB", (cols * S, rows * S)); cell = {}
    for i, k in enumerate(ks): A.paste(imgs[k].convert("RGB").resize((S, S), Image.LANCZOS), ((i % cols) * S, (i // cols) * S)); cell[k] = (i % cols, i // cols)
    return A, cols, rows, cell


blob = b""; head = {}
TODO = [(nm, v, False) for nm, v in CARS.items()] + [(nm, v, True) for nm, v in AIR.items()]
for nm, spec, air in TODO:
    if ONLY and nm not in ONLY: continue
    pre, size, yaw, drop = spec[:4]; opt = spec[4] if len(spec) > 4 else {}
    js, bl, m, bones, imgs = build(B_, pre); T, _ = tracks(js, bl, IDLE); M = mats(js, T, 0, bones); p = skin(m, M); n = np.einsum("nij,nj->ni", M[m["j"][:, 0]][:, :3, :3], m["n"]); n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-9
    c, s = np.cos(yaw), np.sin(yaw); R = np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]]); p, n = p @ R.T, n @ R.T; p[:, 0] *= -1; n[:, 0] *= -1; tri = m["i"]; t = m["t"]      # 资源里骨骼带了一次镜像（车牌字是反的）：x 镜像回来，三角面也就跟着翻正了
    big = int(np.bincount(t[t >= 0]).argmax())
    tri = tri[t[tri[:, 0]] >= 0] if opt.get("atlas") else tri[t[tri[:, 0]] == big]      # 别的小贴图是尾焰片、星星这种，不要（atlas 的车 = 几张贴图都是车身的一部分）
    bn = [js["nodes"][b[0]].get("name", "?") for b in bones]; tb = np.array([bn[m["j"][a, 0]] for a in tri[:, 0]]); keep = np.array([not dropped(x, drop) for x in tb], bool); tri = tri[keep]; tb = tb[keep]
    lo, hi = p[np.unique(tri)].min(0), p[np.unique(tri)].max(0); mid = (lo + hi) / 2; H = hi[1] - lo[1]
    info = {}
    if air:      # 飞行器：只有机身，最长的一边（左右 / 前后）缩到 size
        g = np.zeros(len(tri), int); K = size / max(hi[0] - lo[0], hi[2] - lo[2]); off = np.array([mid[0], lo[1], mid[2]]); P = (p - off) * K; info = {"k": round(K, 4), "size": [round(float(v), 3) for v in (hi - lo) * K], "air": 1}; NP = 1
        if INFO: print("== 飞", nm, len(tri), "三角", (hi - lo).round(2), "→", info["size"]); continue
    elif "wheels" in opt:      # 点名的轮子：绑在哪根骨头
        W = opt["wheels"]; g = np.zeros(len(tri), int)
        for q, key in ((1, "wf"), (2, "wr"), (3, "right")): g[np.isin(tb, W[key])] = q
        K = size / (hi[2] - lo[2]); off = np.array([mid[0], lo[1], mid[2]]); P = (p - off) * K; info = {"k": round(K, 4), "size": [round(float(v), 3) for v in (hi - lo) * K]}; NP = 3
        if INFO:
            print("==", nm, len(tri), "三角", info["size"], {q: int((g == q).sum()) for q in range(4)}, "贴图", sorted({int(k) for k in t[tri[:, 0]]}))
            continue
    else:
        lab = comps(p, tri); tl = lab[tri[:, 0]]; names = bn
        # 每一块：外接框
        box = {k: (p[np.unique(tri[tl == k])].min(0), p[np.unique(tri[tl == k])].max(0), int((tl == k).sum())) for k in np.unique(tl)}
        whe = []      # 轮胎：侧面看是圆的（高 ≈ 长）、贴地、偏在一边
        for k, (a, b, q) in box.items():
            d = b - a
            if q >= 20 and abs(d[1] - d[2]) < .14 * max(d[1], d[2]) and d[1] > .16 * H and a[1] < lo[1] + .12 * H and abs((a[0] + b[0]) / 2 - mid[0]) > .18 * (hi[0] - lo[0]) and d[0] < d[1] * 1.1: whe.append((k, (a + b) / 2, d, q))
        if INFO:
            print("==", nm, len(tri), "三角", (hi - lo).round(2), "贴图", imgs[big].size)
            for k, ce, d, q in whe: print("   轮", q, ce.round(2), d.round(2), names[m["j"][tri[tl == k][0, 0], 0]])
            for k, (a, b, q) in sorted(box.items(), key=lambda e: -e[1][2])[:14]: print("     块", q, a.round(2), b.round(2), names[m["j"][tri[tl == k][0, 0], 0]])
            continue
        # 四个位置各收一堆：轮胎 + 圈在它外接框里的小件（轮毂、螺丝）
        pos = {}
        for k, ce, d, q in whe:
            key = (0 if ce[2] > mid[2] else 1, 1 if ce[0] > mid[0] else -1); o = pos.get(key)
            if o is None or d[1] > o[1][1]: pos[key] = (ce, d)
        assert len(pos) == 4, (nm, pos)
        g = np.zeros(len(tri), int)      # 0 车身 1 左前 2 左后 3 右边（不要）
        for (fr, sd), (ce, d) in pos.items():
            r = max(d[1], d[2]) / 2 * 1.06
            for k, (a, b, q) in box.items():
                cc = (a + b) / 2
                if np.hypot(cc[1] - ce[1], cc[2] - ce[2]) < r * .35 and max(b[1] - a[1], b[2] - a[2]) < r * 2.05 and abs(cc[0] - ce[0]) < d[0] * .9 + .05 and (b[0] - a[0]) < d[0] * 1.5: g[tl == k] = (1 + fr) if sd > 0 else 3
        K = size / (hi[2] - lo[2]); off = np.array([mid[0], lo[1], mid[2]]); P = (p - off) * K; info = {"k": round(K, 4), "size": [round(float(v), 3) for v in (hi - lo) * K]}; NP = 3
    if not air:
        for fr, w in ((0, "wf"), (1, "wr")):
            use = np.unique(tri[g == 1 + fr]); a, b = P[use].min(0), P[use].max(0); info[w] = [round(float(v), 3) for v in (a + b) / 2]; info["r" + w[1]] = round(float(max(b[1] - a[1], b[2] - a[2]) / 2), 3); info["t" + w[1]] = round(float(b[0] - a[0]), 3)
        if abs(info["wf"][0]) < 0.12: info["trike"] = 1      # 前面只有正中一个轮子
    # 每个三角每个角一份 uv：单张贴图 = 整体挪到 0 起（原样）；图集 = 每个三角挪进 0~1 再放进自己那一格
    if opt.get("atlas"):
        im, cols, rows, cell = atlas(t, tri, imgs); UC = m["uv"][tri].copy(); UC -= np.floor(UC.min(1, keepdims=True)); UC = np.clip(UC, 0.0, 1.0); ce_ = np.array([cell[int(k)] for k in t[tri[:, 0]]], float)
        UC = (UC + ce_[:, None, :]) / np.array([cols, rows], float)
    else:
        im = imgs[big].convert("RGB"); U = m["uv"] - np.floor(m["uv"][np.unique(tri)].min(0)); UC = U[tri]
    parts = []
    for q in range(NP):
        sel = g == q; I = tri[sel]; ce = np.zeros(3) if q == 0 else np.array(info["wf" if q == 1 else "wr"]); Pc = P[I].reshape(-1, 3) - ce; Nc = n[I].reshape(-1, 3); Uc = UC[sel].reshape(-1, 2)
        key = np.c_[np.round(Pc * 2000), np.round(Nc * 30), np.round(Uc * 2048)].astype(int); _, a, inv = np.unique(key, axis=0, return_index=True, return_inverse=True); I2 = inv.ravel().reshape(-1, 3)
        I2 = I2[(I2[:, 0] != I2[:, 1]) & (I2[:, 1] != I2[:, 2]) & (I2[:, 0] != I2[:, 2])]
        parts.append([len(blob), len(a), int(I2.size)]); blob += Pc[a].astype("<f4").tobytes() + Nc[a].astype("<f4").tobytes() + Uc[a].astype("<f4").tobytes() + I2.astype("<i4").tobytes()
    info["parts"] = parts; head[nm] = info; im.save(OUT + nm + ".webp", quality=92, method=6); print(nm, [q[2] // 3 for q in parts], "右边", int((g == 3).sum()), json.dumps(info))
if not INFO: os.makedirs(HERE_ + "/_base", exist_ok=True); h = json.dumps(head).encode(); open(HERE_ + "/_base/cars.bin", "wb").write(struct.pack("<I", len(h)) + h + blob)
