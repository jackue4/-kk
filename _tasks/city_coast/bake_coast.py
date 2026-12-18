"""CO-01 涩谷海岸 · 总烘焙。用法（在 游戏源码 目录）：python _tasks/city_coast/bake_coast.py
   输入：_tasks/worlds/atami_coast（热海真实高程）、涩谷现有栅格（grid.py 读 grid_layers.bin）
   输出：content/map_shibuya/data/coast.bin（CST1：高程、隧道盖、路线、实心盒、网格）
         content/map_shibuya/textures/co_land.png（沙 / 岩 / 铺装 / 噪声）、co_shore.png（离岸距离）、co_map.webp（小地图底图）、co_signs.webp"""
import sys, json, gzip, struct, time, os, pickle
import numpy as np, cv2
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import layout as L, grid, terrain, sky, rtin, scene, places, props, signs
from layout import CELL, HALF, N, XX, ZZ, SEA
from geo import *
DATA = L.ROOT + "/content/map_shibuya/data/"; TEX = L.ROOT + "/content/map_shibuya/textures/"
blocks = []


def put(name, a, t): raw = np.ascontiguousarray(np.asarray(a).astype(t)).tobytes(); blocks.append((name, gzip.compress(raw, 9, mtime=0), len(raw), t))


def put_mesh(name, A):
    P, Nn, U, La, Cc, I = A; put(name + ".pos", P, "<f4"); put(name + ".nrm", np.round(Nn * 64) / 64, "<f4"); put(name + ".uv", np.round(U * 256) / 256, "<f4")
    put(name + ".lay", np.stack([La, 0 * La], 1), "<f4"); put(name + ".col", np.clip(np.round(Cc * 255), 0, 255) / 255, "<f4"); put(name + ".idx", I, "<i4")


def split(A, size):
    """按三角形中心分格，格内顶点重排；返回一张大表 + [格 x, z, 顶点起, 顶点数, 索引起, 索引数]"""
    P, Nn, U, La, Cc, I = A; t = I.reshape(-1, 3); c = P[t].mean(1); k = np.floor(c[:, [0, 2]] / size).astype(int); key = (k[:, 0] + 64) * 256 + (k[:, 1] + 64); out = [[] for _ in range(6)]; T = []; v0 = i0 = 0
    for q in np.unique(key):
        tt = t[key == q]; u, inv = np.unique(tt, return_inverse=True); T.append([int(q // 256 - 64), int(q % 256 - 64), v0, len(u), i0, int(tt.size)])
        for i, x in enumerate((P, Nn, U, La, Cc)): out[i].append(x[u])
        out[5].append(inv.ravel()); v0 += len(u); i0 += int(tt.size)
    return [np.concatenate(o) for o in out], T


def land_mesh(T, thr, mw, grid=0):
    H = T["vis"].copy(); road = T["rdist"] < .4; H = np.where(road & (T["lidT"] < -50), H - .22, H); H = np.where(H < .4, np.maximum(H, -3), H)
    near = np.clip(1 - T["rdist"] / 30, 0, 1); W = np.where(H < -.5, .15, 1 + mw * near).astype(np.float32); F = np.zeros((N, N), bool); e = int((960 + HALF) / CELL); o = int((HALF - 960) / CELL)
    for q in range(o, e + 1, 16): F[q, o] = F[q, e] = F[o, q] = F[e, q] = True
    if grid: F[::grid, ::grid] = True
    inn = (np.abs(XX) < 960) & (np.abs(ZZ) < 960); W[inn] = 0; E = rtin.errors(H.astype(np.float32), W, F); t = rtin.extract(E, thr); v = t.reshape(-1, 3, 2); y = H[v[..., 0], v[..., 1]]; x = v[..., 1] * CELL - HALF; z = v[..., 0] * CELL - HALF
    cx, cz = x.mean(1), z.mean(1); keep = ~((np.abs(cx) < 960) & (np.abs(cz) < 960)) & (y.max(1) > .6)
    lid = T["lidT"][v[..., 0], v[..., 1]] > -50; mix = lid.any(1) & ~lid.all(1); hole = np.zeros(len(v), bool)      # 洞口那一圈从山顶拉到路面的陡三角去掉，由洞门补上
    for r in L.ALL:
        for a, b, *_ in r["tunnels"]:
            for s in (a, b): p = r["p"][int(np.argmin(np.abs(r["s"] - s)))]; hole |= mix & (np.hypot(cx - p[0], cz - p[1]) < r["w"] / 2 + 5.5)
    ids = v[keep & ~hole]; key = ids[..., 0] * N + ids[..., 1]; u, inv = np.unique(key, return_inverse=True); j, i = u // N, u % N; P = np.stack([i * CELL - HALF, H[j, i], j * CELL - HALF], 1)
    Hs = cv2.GaussianBlur(H.astype(np.float32), (0, 0), .7); gy, gx = np.gradient(Hs, CELL); Nn = np.stack([-gx[j, i], np.ones(len(j)), -gy[j, i]], 1); Nn /= np.linalg.norm(Nn, axis=1)[:, None]
    I = inv.reshape(-1, 3); a, b, c = P[I[:, 0]], P[I[:, 1]], P[I[:, 2]]; up = np.cross(b - a, c - a)[:, 1] > 0; I = np.where(up[:, None], I[:, [0, 2, 1]], I)
    return P, Nn, np.zeros((len(P), 2)), np.zeros(len(P)), np.ones((len(P), 4)), I.ravel()


def vista(T):
    """手机档远景：粗一档的山和海岸（最大 64 米一格，顶点会被压进视距，格子太大会扭）+ 一栋一个盒子的城市轮廓，合成一张带颜色的网格"""
    P, Nn, _, _, _, I = land_mesh(T, 6.5, .2, 32); j = np.clip(((P[:, 2] + HALF) / CELL).round().astype(int), 0, N - 1); i = np.clip(((P[:, 0] + HALF) / CELL).round().astype(int), 0, N - 1)
    beach = (T["sd"][j, i] < 44) & (T["rock"][j, i] < .4) & (T["quay"][j, i] < .4) & (P[:, 1] < 4.6); rock = (Nn[:, 1] < .62) | ((T["sd"][j, i] < 8) & ~beach); col = np.tile(np.array([.44, .70, .40, 1.0]), (len(P), 1)); col[P[:, 1] > 60] = (.38, .65, .40, 1); col[T["pave"][j, i] > .5] = (.86, .84, .80, 1); col[rock] = (.70, .71, .78, 1); col[beach] = (.97, .90, .76, 1)
    bid = grid.bid(); b = open(sky.DATA + "bldg.bin", "rb").read(); n = int.from_bytes(b[:4], "little"); G_ = G(); pal = [(.86, .90, .95), (.93, .90, .85), (.80, .87, .94), (.95, .94, .92), (.84, .82, .84)]; m = 0
    q = 964.0; e = np.linspace(-q, q, 31); [G_.flat((a, 15.3, c), (b_, 15.3, c), (b_, 15.3, d), (a, 15.3, d), np.array([0, 1.0, 0]), FLAT, C(.70, .74, .78)) for a, b_ in zip(e[:-1], e[1:]) for c, d in zip(e[:-1], e[1:])]; from struct import unpack
    order = np.argsort(bid.ravel(), kind="stable"); sb = bid.ravel()[order]; st = np.searchsorted(sb, np.arange(1, n + 1))
    for k in range(1, n):
        px = order[st[k - 1]:st[k]]
        if len(px) < 60: continue
        top = unpack("<f", b[4 + 32 * k + 4:12 + 32 * k][:4])[0]; z, x = px // 2048, px % 2048
        if x.max() < 64 or x.min() > 1983 or z.max() < 64 or z.min() > 1983 or top < 18: continue
        (cx, cz), (w, h), ang = cv2.minAreaRect(np.stack([x, z], 1).astype(np.float32)); G_.box((cx - 1024, 14.0, cz - 1024), (w, top - 14.0, h), -np.radians(ang), FLAT, C(*pal[k % 5])); m += 1
    A = G_.weld(); print("远景 山", len(I) // 3, "三角，楼", m, "栋", len(A[5]) // 3, "三角"); return [np.vstack([P, A[0]]), np.vstack([Nn, A[1]]), np.zeros((len(P) + len(A[0]), 2)), np.zeros(len(P) + len(A[0])), np.vstack([col, A[4]]), np.concatenate([I, A[5] + len(P)])]


def textures(T, E):
    g4 = lambda F, n=1024: cv2.resize(F.astype(np.float32)[:2048, :2048], (n, n), interpolation=cv2.INTER_AREA); V_ = T["vis"]; gy, gx = np.gradient(cv2.GaussianBlur(V_.astype(np.float32), (0, 0), .8), CELL); sl = np.hypot(gx, gy)
    beach = np.clip((46 - T["sd"]) / 6, 0, 1) * (T["rock"] < .4) * (T["quay"] < .4) * (V_ < 4.9); south = np.clip((ZZ - 1119.5) / 1.5, 0, 1) * np.clip((ZZ + XX * 0 - 1100), 0, 1) * (XX > -1010) * (XX < 1010) * (V_ < 6.9) * (T["quay"] < .4) * (T["rock"] < .4); beach = np.maximum(beach, south)      # 海滨大道的防浪堤外面直接就是沙滩
    beach = np.where(T["isle"], np.clip((3.6 - V_) / .6, 0, 1), beach)
    rn = np.random.default_rng(21); rz = sum(cv2.GaussianBlur(rn.normal(size=(N, N)).astype(np.float32), (0, 0), q) * q for q in (3, 8, 18)); rock = np.clip((sl + rz / rz.std() * .22 - 1.5) / .2, 0, 1) * (1 - beach); rock = np.maximum(rock, np.clip((8 - T["sd"]) / 4, 0, 1) * ((T["rock"] > .4) | (np.asarray(T["isle"]) & (V_ > 3.2)))); pave = T["pave"].astype(np.float32).copy()
    for q in T["pave2"]: i0, j0, i1, j1 = [int(round((v + HALF) / CELL)) for v in q]; pave[j0:j1 + 1, i0:i1 + 1] = 1
    pave[T["lidT"] > -50] = 0; rng = np.random.default_rng(9); nz = sum(cv2.GaussianBlur(rng.normal(size=(N, N)).astype(np.float32), (0, 0), q) * q for q in (5, 14, 40)); nz = np.clip(nz / nz.std() * .22 + .5, 0, 1)
    img = np.clip(np.stack([g4(beach), g4(rock), g4(pave), g4(nz)], 2), 0, 1); cv2.imencode(".png", (img[..., [2, 1, 0, 3]] * 255).round().astype(np.uint8))[1].tofile(TEX + "co_land.png")
    # 离岸距离：0.5 = 水线，±200 米，带符号平方根拉伸（岸边精度高）
    wet = (T["H"] < SEA).astype(np.uint8); wet[(np.abs(XX) < 1000) & (np.abs(ZZ) < 1000)] = 0; d = (cv2.distanceTransform(wet, cv2.DIST_L2, 5) - cv2.distanceTransform(1 - wet, cv2.DIST_L2, 5)) * CELL
    d = cv2.GaussianBlur(d, (0, 0), 1.0); q = np.sign(d) * np.sqrt(np.clip(np.abs(d) / 200, 0, 1)) * .5 + .5; cv2.imencode(".png", (g4(q) * 255).round().astype(np.uint8))[1].tofile(TEX + "co_shore.png"); signs.main(TEX + "co_signs.webp")
    # 小地图
    sh = np.clip((.55 * gx + .55 * gy + .63) / np.sqrt(gx * gx + gy * gy + 1), 0, 1) * .5 + .6; c = np.zeros((N, N, 3), np.float32); c[:] = (120, 186, 128); mix = lambda c, col, k: c + (np.array(col, np.float32) - c) * k[..., None]
    c = mix(mix(c, (228, 214, 172), beach), (150, 156, 168), rock * .7) * sh[..., None]; dd = np.clip(d / 160, 0, 1)[..., None]; sea = np.array((92, 196, 214)) * (1 - dd) + np.array((46, 120, 186)) * dd; c = np.where((V_ < SEA)[..., None], sea, c); c = mix(c, (206, 212, 222), (pave > .5) * 1.0); c = np.ascontiguousarray(c.astype(np.float32)); px = lambda p: np.round((p + HALF) / CELL).astype(np.int32)
    for r in L.ALL: rail = r["name"] == "rail"; cv2.polylines(c, [px(r["p"])], False, (70, 96, 84) if rail else (238, 242, 250), 3 if rail else 6, cv2.LINE_AA)
    for e in E.values():
        if "ground" in e: continue
        q = px(e["p"])
        for i in range(0, len(q) - 12, 24): cv2.line(c, tuple(map(int, q[i])), tuple(map(int, q[i + 12])), (255, 206, 120), 3, cv2.LINE_AA)
    m = cv2.resize(np.clip(c, 0, 255).astype(np.uint8)[:2048, :2048], (1024, 1024), interpolation=cv2.INTER_AREA); cv2.imencode(".webp", m[..., ::-1], [cv2.IMWRITE_WEBP_QUALITY, 90])[1].tofile(TEX + "co_map.webp"); cv2.imencode(".jpg", m[..., ::-1])[1].tofile(L.ROOT + "/_shots/preview/_co_map.jpg")


def main():
    t0 = time.time(); fast = os.environ.get("CO_FAST")
    if fast: L.build_roads(); L.build_rails()
    T, E = pickle.load(open(L.ROOT + "/_shots/_coast.pkl", "rb")) if fast else (terrain.build(), None); T["pave2"] = []; E = E or sky.build(T); sky.carve(T, E); print("地形 + 天空线", round(time.time() - t0), "秒", flush=True)
    S = scene.Scene(T, E); S.coast = np.asarray(L.coastline())
    for f in (scene.roads, scene.rails, scene.crossings, scene.stations, places.town, places.east, places.island, places.summit, places.landmarks, places.forest): f(S)
    put("height", np.clip(np.round((T["H"] + 20) * 100), 0, 65535), "<u2"); tun = []      # 高程：厘米 + 2000
    for r in L.ALL:
        for a, b, *_ in r["tunnels"]:
            p = r["p"][(r["s"] > a - 12) & (r["s"] < b + 12)]; i0, j0 = np.floor((p.min(0) - 14 + HALF) / CELL).astype(int); i1, j1 = np.ceil((p.max(0) + 14 + HALF) / CELL).astype(int); t, c = T["lidT"][j0:j1 + 1, i0:i1 + 1], T["lidC"][j0:j1 + 1, i0:i1 + 1]
            put("tun%d" % len(tun), np.stack([np.where(t > -50, (t + 20) * 100, 0), np.where(t > -50, (c + 20) * 100, 0)], 2).round(), "<u2"); tun.append([int(i0), int(j0), int(i1 - i0 + 1), int(j1 - j0 + 1)])
    info = {}
    for nm, thr, mw in (("land0", .40, 2.5), ("land1", 2.2, 1.0)):
        A, t = split(land_mesh(T, thr, mw), 256); info[nm] = t; put(nm + ".pos", A[0], "<f4"); put(nm + ".nrm", np.round(A[1] * 64) / 64, "<f4"); put(nm + ".idx", A[5], "<i4"); print(nm, len(A[0]), "顶点", len(A[5]) // 3, "三角", flush=True)
    for nm, g, sz in (("road", S.road, 384), ("st", S.st, 256), ("det", S.det, 256), ("far", S.far, 99999)): A, t = split(g.weld(), sz); info[nm] = t; put_mesh(nm, A); print(nm, len(A[0]), "顶点", len(A[5]) // 3, "三角", len(t), "块")
    put_mesh("vista", vista(T)); pi = {}
    for k, g in props.protos().items(): A = g.weld(); put_mesh("p." + k, A); pi[k] = [len(A[0]), len(A[5]), float(np.abs(A[0]).max())]
    inst = {}; tot = 0
    for k, v in S.inst.items():
        a = np.array(v, float); key = np.floor(a[:, 0] / 320).astype(int) * 1000 + np.floor(a[:, 2] / 320).astype(int); o = np.argsort(key, kind="stable"); a = a[o]; key = key[o]; c, s = np.cos(a[:, 3]) * a[:, 4], np.sin(a[:, 3]) * a[:, 4]; z = 0 * c
        B = np.stack([c, z, s, a[:, 0], z, a[:, 4], z, a[:, 1], -s, z, c, a[:, 2], a[:, 5], a[:, 5], a[:, 5], z + 1], 1); u, st = np.unique(key, return_index=True); put("i." + k, B, "<f4"); inst[k] = [[int(q), int(n)] for q, n in zip(st, np.diff(np.append(st, len(a))))]; tot += len(a); print("   %-9s %5d 份 %9d 三角" % (k, len(a), len(a) * pi[k][1] // 3))
    print("实例", tot); s = np.array(S.solids, "<f4"); put("solids", s, "<f4"); n = 260; cells = [[] for _ in range(n * n)]      # 实心盒 + 16 米格索引
    for i, (x, z, ux, uz, hl, hw, *_) in enumerate(s):
        ex = abs(ux) * hl + abs(uz) * hw; ez = abs(uz) * hl + abs(ux) * hw
        for j in range(max(0, int((z - ez + 2080) // 16)), min(n - 1, int((z + ez + 2080) // 16)) + 1):
            for q in range(max(0, int((x - ex + 2080) // 16)), min(n - 1, int((x + ex + 2080) // 16)) + 1): cells[j * n + q].append(i)
    put("cell_start", np.concatenate([[0], np.cumsum([len(c) for c in cells])]), "<i4"); put("cell_idx", np.concatenate([np.array(c, int) for c in cells]), "<i4"); print("实心盒", len(s))
    paths = {}
    for k, e in E.items(): i = np.unique(np.append(np.arange(0, len(e["s"]), 2), len(e["s"]) - 1)); put("sky." + k, np.stack([e["p"][i, 0], (e["y"] + 0 * e["s"])[i], e["p"][i, 1]], 1), "<f4"); paths[k] = {"len": float(e["s"][-1]), "ground": int("ground" in e)}
    rd = {}
    for k, r in L.ROADS.items():
        m = (r["s"] >= r["a"]) & (r["s"] <= r["b"]); put("road." + k, np.stack([r["p"][m, 0], r["y"][m], r["p"][m, 1]], 1), "<f4")
        rd[k] = {"w": r["w"], "len": float(r["b"] - r["a"]), "min_r": round(float(L.radius(r["p"])[3:-3].min()), 1), "max_grade": round(float(np.abs(np.diff(r["y"]) / np.diff(r["s"])).max()), 3), "tunnels": [[float(a - r["a"]), float(b - r["a"])] for a, b, *_ in r["tunnels"]]}
    # 外圈环线（车跑的）：海滨大道 → 峠顶 → 峠道倒着走 → 东边环城大道，首尾相接
    q3 = lambda r: np.stack([r["p"][:, 0], r["y"], r["p"][:, 1]], 1); c, t = q3(L.ROADS["coast"]), q3(L.ROADS["touge"])[::-1]; z = np.arange(t[-1, 2], c[0, 2], 4.0)[2:-2]; av = np.stack([0 * z + (t[-1, 0] + c[0, 0]) / 2, 0 * z + L.EDGE_Y, z], 1); print("环线接头", t[-1].round(1), c[0].round(1), c[-1].round(1), t[0].round(1))
    P = np.vstack([c, t, av]); d = np.linalg.norm(np.roll(P, -1, 0) - P, axis=1); P = P[d > .3]; P = np.vstack([P, P[:1]]); s_ = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]); n_ = int(s_[-1] / 4); u = np.arange(n_) * s_[-1] / n_; P = np.stack([np.interp(u, s_, P[:, i]) for i in range(3)], 1); P = L.smooth1(P, 1.6, True); put("loop", P, "<f4"); loop_len = float(np.linalg.norm(np.roll(P, -1, 0) - P, axis=1).sum())
    rl = L.RAILS["rail"]; put("road.rail", np.stack([rl["p"][:, 0], rl["y"], rl["p"][:, 1]], 1), "<f4"); textures(T, E)
    head = {"n": N, "cell": CELL, "half": HALF, "sea": SEA, "city": 960.0, "limit": 2010.0, "tunnels": tun, "tiles": info, "protos": pi, "inst": inst, "cross": [[round(float(v), 3) for v in q] for q in S.cross], "marks": [m for m in S.marks if m[0] != "wall"], "sky": paths, "roads": rd, "cells": 260, "loop": loop_len,
            "credit": "地形起伏取自热海实测高程：国土地理院 / Project PLATEAU（CC BY 4.0）；道路特征参考 © OpenStreetMap contributors（ODbL）"}
    off = 0; idx = []
    for n, b, raw, t in blocks: idx.append([n, off, len(b), raw, t]); off += len(b)
    head["blocks"] = idx; j = json.dumps(head, ensure_ascii=False, default=lambda o: o.item()).encode()
    with open(DATA + "coast.bin", "wb") as f: f.write(b"CST1" + struct.pack("<I", len(j)) + j); [f.write(b) for _, b, _, _ in blocks]
    big = {}
    for n, b, _, _ in blocks: k = n.split(".")[0]; big[k] = big.get(k, 0) + len(b)
    print("coast.bin %.2f MB" % (os.path.getsize(DATA + "coast.bin") / 1e6), {k: round(v / 1e3) for k, v in sorted(big.items(), key=lambda q: -q[1])[:9]}); print("用时", round(time.time() - t0), "秒")
    if not fast and os.environ.get("CO_KEEP"): pickle.dump((T, E), open(L.ROOT + "/_shots/_coast.pkl", "wb"), 4)


if __name__ == "__main__": main()
