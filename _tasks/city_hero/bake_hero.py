"""HR 涩谷十字路口精品楼 · 烘焙 → content/map_shibuya/data/hero.bin（MCH1，契约见 DESIGN.md §4，读法 scripts/city_machi/mc_data.gd）。
   用法（游戏源码 目录）：python _tasks/city_hero/bake_hero.py [楼号 …]（给楼号只烘这几栋，调试用，不写文件）
   每栋楼：kit.Bld（占地拟合 → 楼层 → 立面构件 → 女儿墙 / 屋面）+ blds.py 里的设计（皮肤、招牌、大屏、屋顶设备、特殊造型）。
   自检：三角数预算（d ≤ 4 万 / 栋、合计 ≤ 40 万；l ≤ 3000 / 栋、合计 ≤ 3 万）、NaN、法线和绕序一致（Godot 顺时针为正面）、
   墙出占地多远、共面重复三角（z 打架）。"""
import sys, os, json, gzip, struct, time, math
import numpy as np
import cv2
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *
import blds
import auto

T0 = time.time()
def say(*a): print("[%5.1f]" % (time.time() - T0), *a, flush=True)
OUT = os.environ.get("HR_OUT") or (DATA + "hero.bin")   # HR_OUT=别的路径 → 烘到草稿（其它代理调试用，不动正式包）
OUT_D = OUT[:-4] + "_d.bin" if OUT.endswith(".bin") else OUT + "_d"   # 电脑档精细网格另存一个文件（网页 / 手机不下载）
LO_MERGE = os.environ.get("HR_LO_MERGE", "1") != "0"   # HR_LO_MERGE=0 → l 档不合面（对比用）
CELL = 96.0                      # 合并网格的格子（米）：电脑 d / l、手机 l 都按这一格并（视锥剔除 + 绘制数少）
CELL_OFF = 48.0                  # 格子错半格：路口（原点）落在格子正中（第三轮 WEB：网页 z_core 看得见的精品楼三角 15.2k → 11.1k，绘制只 +1）
def cell_of(x, z): return int(math.floor((x + CELL_OFF) / CELL)), int(math.floor((z + CELL_OFF) / CELL))
# 草稿烘焙时旁边的名单 json 也写到草稿目录，不覆盖 _tasks/city_hero/ 里正式的
SIDE = os.path.dirname(os.path.abspath(OUT)) if os.environ.get("HR_OUT") else HERE


# ---- 墙线记录（第三轮 WEB：碰撞跟着看得见的墙走）：build() 开始时的那圈 + 退台 set_poly 换过的每一圈
_orig_build, _orig_set_poly = Bld.build, Bld.set_poly
def _rec_build(s):
    s.__dict__["_polys"] = [np.asarray(s.poly, float).copy()]; return _orig_build(s)
def _rec_set_poly(s, P, keep_open=False):
    s.__dict__.setdefault("_polys", []).append(np.asarray(P, float).copy()); return _orig_set_poly(s, P, keep_open)
Bld.build, Bld.set_poly = _rec_build, _rec_set_poly
TRIM_MIN = 0.5            # 栅格格心在看得见的墙外 ≥ 这么多米 → 这格挖掉（不再算楼：碰撞 / DK / 镜头遮挡跟着墙走）
TRIM_MAX_FRAC = 0.35      # 一栋楼最多挖掉这么多比例的格子（多了说明墙线算错了，宁可不挖）


def trim_pixels(city, B):
    """这栋楼栅格里离看得见的楼身 ≥ TRIM_MIN 米的格子：返回 ([栅格下标 j*2048+i], 最远多少米)。
       看得见的楼身 = 所有墙线多边形（build 开始那圈 + 退台换过的）∪ d 网格里朝上的屋面 / 压顶 / 平台（层 12、14）的投影。
       一栋楼栅格里有几块不连着的：没被楼身盖到一点的整块挖掉（自动楼只照最大那块建，别的块原来就是看不见的碰撞）；
       盖到的那块最多挖 TRIM_MAX_FRAC（多了说明墙线算错了，这块不挖）"""
    m, ox, oz = city.mask(B.b, pad=2); up = 4; H, W = m.shape
    pm = np.zeros((H * up, W * up), np.uint8)
    for P in getattr(B, "_polys", [B.poly]):
        cv2.fillPoly(pm, [((np.asarray(P) - [ox, oz]) * up).round().astype(np.int32)], 1)
    A = B.d.arrays(); I = A["idx"].reshape(-1, 3); Pp = A["pos"]; Nn = A["nrm"]; Ll = A["uv2"][:, 1]
    sel = (Nn[I[:, 0], 1] > .7) & np.isin(Ll[I[:, 0]].astype(int), (12, 14)) & (Pp[I].mean(1)[:, 1] > B.base + 2.5)
    for t in I[sel]:
        cv2.fillPoly(pm, [((Pp[t][:, [0, 2]] - [ox, oz]) * up).round().astype(np.int32)], 1)
    d = cv2.distanceTransform((pm == 0).astype(np.uint8), cv2.DIST_L2, 5) / up       # 离楼身多远（米）
    dc = d[np.arange(H)[:, None] * up + up // 2, np.arange(W)[None, :] * up + up // 2]    # 每格格心
    cut = m & (dc >= TRIM_MIN)
    if not cut.any(): return [], float((dc * m).max())
    k, lab = cv2.connectedComponents(m.astype(np.uint8), connectivity=4)
    keep = np.zeros_like(m)
    for c in range(1, k):
        cm = lab == c; cc = cut & cm
        if not cc.any(): continue
        if cc.sum() == cm.sum(): keep |= cc                       # 整块没盖到：挖
        elif cc.sum() <= TRIM_MAX_FRAC * cm.sum(): keep |= cc
    jj, ii = np.nonzero(keep)
    return list(((jj + int(oz) + 1024) * 2048 + (ii + int(ox) + 1024)).astype(np.int64)), float((dc * m).max())


def trim_ground(city, trims):
    """挖掉的格子周围重算地面 B 通道（离楼距离 × 31.8，封顶 8 米，同 tokyo/tools/city_bake.py）：只改变大的格子。
       返回 [(下标, 原值, 新值)]；运行时原值对得上才改（hr_patch._trim）"""
    if not trims: return []
    g = open(DATA + "grid_layers.bin", "rb").read(); sz = struct.unpack_from("<4I", g, 4); o = 20 + sz[0] + sz[1]
    gb = np.frombuffer(gzip.decompress(g[o:o + sz[2]]), "u1").reshape(2048, 2048, 4)[..., 2]
    bid = city.bid.copy(); idx = np.array([t for t, _ in trims]); bid.reshape(-1)[idx] = 0
    js, is_ = idx // 2048, idx % 2048; j0, j1, i0, i1 = max(0, js.min() - 12), min(2048, js.max() + 13), max(0, is_.min() - 12), min(2048, is_.max() + 13)
    def bd(a): return np.clip(np.minimum(cv2.distanceTransform((a == 0).astype(np.uint8), cv2.DIST_L2, 5), 8.0) * 31.8, 0, 255).astype(np.int32)
    sub = bid[j0:j1, i0:i1]; d1 = bd(sub); d0 = bd(city.bid[j0:j1, i0:i1]); ob = gb[j0:j1, i0:i1].astype(np.int32)
    nb = np.clip(ob + (d1 - d0), 0, 255)          # 原图（chamfer）上加「挖掉以后变远了多少」，没受影响的格子一格不动
    ch = (d1 > d0) & (nb != ob)
    yy, xx = np.nonzero(ch)
    return [((y + j0) * 2048 + (x + i0), int(ob[y, x]), int(nb[y, x])) for y, x in zip(yy, xx)]


class Pack:
    def __init__(s): s.b = []; s.head = {}
    def put(s, name, a, t):
        raw = np.ascontiguousarray(np.asarray(a).astype(t)).tobytes(); s.b.append((name, gzip.compress(raw, 9, mtime=0), len(raw)))
    def mesh(s, pre, A):
        s.put(pre + ".pos", np.round(A["pos"] * 1000) / 1000, "<f4"); s.put(pre + ".nrm", A["nrm"], "<f4"); s.put(pre + ".uv", A["uv"], "<f4")
        s.put(pre + ".uv2", A["uv2"], "<f4"); s.put(pre + ".col", A["col"], "u1"); s.put(pre + ".idx", A["idx"], "<i4")
    def save(s, path):
        off = 0; idx = []
        for n, b, raw in s.b: idx.append([n, off, len(b), raw]); off += len(b)
        s.head["blocks"] = idx; j = json.dumps(s.head, ensure_ascii=False, default=lambda o: o.item() if hasattr(o, "item") else o.tolist()).encode()
        with open(path, "wb") as f:
            f.write(b"MCH1" + struct.pack("<I", len(j)) + j)
            for _, b, _ in s.b: f.write(b)
        return os.path.getsize(path)


def check(A, name, F=None):
    """NaN、绕序 vs 法线、退化三角、共面重复三角、墙出占地"""
    P, N, I = A["pos"].astype(np.float64), A["nrm"].astype(np.float64), A["idx"].reshape(-1, 3); r = {}
    r["nan"] = int(np.isnan(P).sum() + np.isnan(N).sum() + np.isnan(A["uv"]).sum())
    a, b, c = P[I[:, 0]], P[I[:, 1]], P[I[:, 2]]; g = np.cross(c - a, b - a)          # Godot：顺时针为正面 → 正面法线 = (c−a)×(b−a)
    ln = np.linalg.norm(g, axis=1); r["degen"] = int((ln < 1e-7).sum()); nf = (N[I[:, 0]] + N[I[:, 1]] + N[I[:, 2]]) / 3
    ok = ln > 1e-7; r["wind_bad"] = int(((g[ok] / ln[ok, None] * nf[ok]).sum(1) < 0.5).sum())
    # 共面重复：同一平面、重心相同的三角（四舍五入到 1 厘米）
    cen = np.round((a + b + c) / 3 * 100).astype(np.int64); nn = np.round(nf * 20).astype(np.int64); key = np.concatenate([cen, nn], 1)
    _, cnt = np.unique(key, axis=0, return_counts=True); r["dup"] = int((cnt > 1).sum())
    return r


def wall_out(B):
    """lo / d 里贴墙那些竖直面（法线水平、在 0.05 米内贴外墙线）离开占地栅格的最大距离；凸出物不算"""
    A = B.d.arrays(); P = A["pos"]; N = A["nrm"]; L = A["uv2"][:, 1]
    # 只量墙材质层（0~12：混凝土 / 砖 / 金属 / 铝 / 板 / 石 / 幕墙 / 带窗 / 单窗 / 住宅 / 店面 / 百叶 / 屋顶），招牌 / 灯带 / 挑出构件不算
    I = A["idx"].reshape(-1, 3); c = P[I].mean(1); n = N[I[:, 0]]; lay = L[I[:, 0]]
    m = (np.abs(n[:, 1]) < .1) & (lay <= 12) & (c[:, 1] < B.top + .1)
    d = B.F.out_dist(c[m, 0], c[m, 2]); return float(d.max()) if len(d) else 0.0


def merge(parts):
    """几块网格表并成一块（索引加偏移）"""
    out = {k: [] for k in ("pos", "nrm", "uv", "uv2", "col", "idx")}; off = 0
    for A in parts:
        for k in ("pos", "nrm", "uv", "uv2", "col"): out[k].append(A[k])
        out["idx"].append(A["idx"] + off); off += len(A["pos"])
    return {k: np.concatenate(v) if v else np.zeros(0) for k, v in out.items()}


def street_items(pool=None):
    """_tasks/city_hero/street_kit.py（街道那边的）有 build(kit) 就并进来：返回带 d / l（kit.Mesh）的东西或 kit.Mesh，楼号 0 = 不能拆的街道小件"""
    p = HERE + "/street_kit.py"
    if not os.path.exists(p): return []
    try:
        import importlib, kit as K; sk = importlib.import_module("street_kit")
        if not hasattr(sk, "build"): return []
        out = []
        for it in sk.build(K, pool) or []:
            d = getattr(it, "d", None); l = getattr(it, "l", None)
            if d is None and isinstance(it, dict): d, l = it.get("d"), it.get("l")
            if d is None and isinstance(it, Mesh): d = l = it
            if d is not None: out.append((d, l if l is not None else d))
        return out
    except Exception as e:
        import traceback; traceback.print_exc(); say("  !! street_kit.build 出错，街道小件不烘：", e); return []


def main(only=None):
    city = City()
    # 先空跑一遍记下所有点名的招牌格，正式烘时把它们预留，随机发的不会抢走
    dry = SignPool()
    for b in blds.ORDER:
        if (city.bid == b).any(): Bld(city, b, blds.spec(b), dry).build()
    pool = SignPool([lw for lw in dry.log if lw[1] is not None]); pk = Pack(); pkd = Pack()
    head = {"ver": 2, "blds": [], "kill_bids": [], "boards": [], "probe": [0, 30, -5, 320, 120, 320], "cell": CELL, "cell_off": CELL_OFF, "cells": [], "d_file": os.path.basename(OUT_D)}
    tot_d = tot_l = 0; rep = []; meshes = []; lo_n = [0, 0]; trims = []; trim_n = {}; trim_far = {}      # meshes：[(楼号, 中心 x, z, d 表, l 表)]
    def take_bld(b, spec, B, src):
        nonlocal tot_d, tot_l
        if LO_MERGE: lo_n[0] += B.l.tris(); auto.KA.lo_merge(B.l); lo_n[1] += B.l.tris()     # l 档共面竖直矩形并大（第三轮 WEB）
        Ad, Al = B.d.arrays(), B.l.arrays(); td, tl = len(Ad["idx"]) // 3, len(Al["idx"]) // 3; tot_d += td; tot_l += tl
        cd, cl = check(Ad, "d"), check(Al, "l"); wo = wall_out(B); mo, mu = B.F.max_out(B.poly), B.F.max_under(B.poly)
        bad = cd["nan"] + cd["wind_bad"] + cl["nan"] + cl["wind_bad"]
        if src == "hand" or bad or cd["dup"] or wo > 1.6:
            say("%3d %-14s %s d %6d 三角  l %5d  层 %d 层高 %.2f 首层 %.2f→%.2f 顶 %.1f  占地出界 %.2f 欠盖 %.2f 墙出界 %.2f  d%s l%s" % (b, spec["name"], spec.get("type", "B"), td, tl, B.nf, B.fh, B.lv[0], B.lv[1], B.top, mo, mu, wo, cd, cl))
        cx, cz = B.poly.mean(0); meshes.append((b, float(cx), float(cz), Ad, Al))
        head["blds"].append({"bid": b, "name": spec["name"], "type": spec.get("type", "B"), "src": src, "x": round(float(cx), 2), "z": round(float(cz), 2), "top": round(B.top, 2), "tris_d": td, "tris_l": tl})
        head["kill_bids"].append(b); head["boards"] += B.screens
        rep.append((b, td, tl, cd, cl, wo, mo, mu))
        if spec.get("type", "B") != "K":            # 小亭子 / 地铁口是镂空的，碰撞照原样
            px, dmax = trim_pixels(city, B)
            if px: trims.extend((int(i), b) for i in px); trim_n[b] = len(px); trim_far[b] = round(dmax, 2)
            if dmax >= TRIM_MIN and not px: say("  !! 楼 %d 墙退进 %.2f 米但挖格超过 %.0f%%，不挖" % (b, dmax, TRIM_MAX_FRAC * 100))
    for b in blds.ORDER:
        if only and b not in only: continue
        if not (city.bid == b).any(): say("楼", b, "没有栅格，跳过"); continue
        spec = blds.spec(b); B = Bld(city, b, spec, pool).build()
        if B.d.tris() > 40000 or B.l.tris() > 3000: say("  !! 超预算", b)
        take_bld(b, spec, B, "hand")
    t_hand = (tot_d, tot_l)
    say("第一期手做 %d 栋：d %d l %d  招牌格 %s" % (len(rep), tot_d, tot_l, pool.report()))
    if pool.miss: say("  !! 点名没拿到的招牌", pool.miss)
    # ---- 第二期：路口 220 米内其余核心楼自动设计
    apool = None
    if not only or any(b not in blds.ORDER for b in only):
        ex = set(blds.ORDER) | {268}
        items, apool = auto.designs(city, pool, ex, say)
        typ_n = {}
        for b, S, B in items:
            if only and b not in only: continue
            B.build(); cap = auto.CAP_D.get(S["type"], 6000)
            if B.d.tris() > cap or B.l.tris() > auto.CAP_L:
                S2 = auto.simplify(S); B = Bld(city, b, S2, apool).build(); S = S2
            n2 = auto.KA.page2_fix(B.d) + auto.KA.page2_fix(B.l)
            if B.d.tris() > cap * 1.3 or B.l.tris() > auto.CAP_L * 1.3: say("  !! 自动楼超预算", b, B.d.tris(), B.l.tris())
            typ_n[S["type"]] = typ_n.get(S["type"], 0) + 1
            take_bld(b, S, B, "auto")
        say("自动楼 %d 栋：d %d l %d  招牌 %s  缺 %d" % (sum(typ_n.values()), tot_d - t_hand[0], tot_l - t_hand[1], apool.report(), len(apool.miss)))
    # ---- 街道小件（街道那边的 street_kit.py，楼号 0）
    for d, l in street_items(pool):
        Ad, Al = d.arrays(), l.arrays()
        if len(Ad["pos"]) == 0: continue
        c = Ad["pos"].mean(0); meshes.append((0, float(c[0]), float(c[2]), Ad, Al)); tot_d += len(Ad["idx"]) // 3; tot_l += len(Al["idx"]) // 3
    say("合计 d %d（≤ 45 万） l %d（≤ 4.5 万）  l 合面 %d → %d" % (tot_d, tot_l, lo_n[0], lo_n[1]))
    # ---- 碰撞跟墙：墙比占地退进 ≥ 0.5 米的格子挖掉（契约「第三轮」trim 块，hr_patch 在 world.setup 前改 d.bid / 地面 B 通道）
    gfix = trim_ground(city, trims)
    say("碰撞跟墙：%d 栋挖 %d 格（最多的 %s），地面离楼距离改 %d 格" % (len(trim_n), len(trims), sorted(trim_n.items(), key=lambda x: -x[1])[:8], len(gfix)))
    say("  挖格前墙离占地最远（米）：%s" % {b: trim_far[b] for b in (48, 32, 195, 34, 63, 9, 69, 72) if b in trim_far})
    head["signs"] = pool.report()
    if apool is not None: head["signs_auto"] = apool.report()
    used = pool.table()
    if apool is not None: used = {"hand": used, "auto": apool.table()}
    json.dump(used, open(SIDE + "/hero_signs_used.json", "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    if only: return
    # ---- 按 128 米格子并网格：hero.bin 放 l（手机 / 网页 / 电脑远处），hero_d.bin 放 d（电脑近处）
    cells = {}
    for b, x, z, Ad, Al in meshes: cells.setdefault(cell_of(x, z), []).append((b, Ad, Al))
    for (i, j), lst in sorted(cells.items()):
        k = "c%d_%d" % (i, j); Md = merge([e[1] for e in lst if len(e[1]["pos"])]); Ml = merge([e[2] for e in lst if len(e[2]["pos"])])
        pkd.mesh(k + "d", Md); pk.mesh(k + "l", Ml)
        head["cells"].append({"k": k, "x": (i + .5) * CELL - CELL_OFF, "z": (j + .5) * CELL - CELL_OFF, "d": k + "d", "lo": k + "l", "bids": sorted({e[0] for e in lst}),
                              "tris_d": len(Md["idx"]) // 3, "tris_l": len(Ml["idx"]) // 3})
    for e in head["blds"]:
        k = "c%d_%d" % cell_of(e["x"], e["z"]); e["d"] = k + "d"; e["lo"] = k + "l"
    for row in head["boards"]: row[1:8] = [round(float(v), 3) for v in row[1:8]]
    # 反射探针盒：盖住第一期精品楼（63 那根超高层只算下半截）
    hb = [e for e in head["blds"] if e["src"] == "hand" and e["bid"] != 63]
    xs = [e["x"] for e in hb]; zs = [e["z"] for e in hb]
    head["probe"] = [round((min(xs) + max(xs)) / 2, 1), 30, round((min(zs) + max(zs)) / 2, 1), round(max(xs) - min(xs) + 80, 1), 120, round(max(zs) - min(zs) + 80, 1)]
    if trims:
        pk.put("trim.px", np.array(trims, np.int64).reshape(-1, 2), "<i4")
        pk.put("trim.gb", np.array([(i, (o << 8) | n) for i, o, n in gfix], np.int64).reshape(-1, 2), "<i4")
        head["trim"] = {"grid": 2048, "px": len(trims), "gb": len(gfix), "bids": {str(k): v for k, v in sorted(trim_n.items())}, "min_m": TRIM_MIN}
    pkd.head = {"ver": 2, "of": os.path.basename(OUT)}; nd = pkd.save(OUT_D)
    pk.head = head; n = pk.save(OUT)
    say("写出", OUT, "%.2f MB" % (n / 1e6), "+", OUT_D, "%.2f MB" % (nd / 1e6), "楼", len(head["blds"]), "格", len(head["cells"]), "大屏", len(head["boards"]))
    json.dump({"bids": [e["bid"] for e in head["blds"]], "note": "HR 精品楼名单（_tasks/city_hero/DESIGN.md §7、§8）：第一期手做 + 第二期自动；bake_life 跳过这些楼的墙面小件，hr_patch 挖它们的格子网格。由 bake_hero.py 按实际烘出的楼写"},
              open(SIDE + "/hero_bids.json", "w", encoding="utf-8"), ensure_ascii=False)


if __name__ == "__main__":
    main([int(a) for a in sys.argv[1:]] or None)
