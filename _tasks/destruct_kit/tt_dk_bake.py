"""DK-03 东京铁塔一带：全城楼的 DK 占地栅格（assets/tokyo_tower/dk_city.bin.gz）。
跑：python -I _tasks/destruct_kit/tt_dk_bake.py   （在 游戏源码/ 下）

不重跑 _tasks/tokyo_tower/bake.py（那边要原始 PLATEAU / OSM、还带随机样式）：直接从烘好的楼网格 bldg_mesh.bin.gz 里读。
· 一栋楼 = 顶点 UV2.x 里的楼号（UV2.x = 种类 × 32 + 样式 + 256 × 楼号）。
· 占地 = 这栋的平屋顶三角形（种类 1、法线朝上）按 bake.py 碰撞同一个规则画进 1 米格（4× 超采样过半）。
· 楼脚 = 墙最低点（bake.py 的 g_min - 0.6），楼顶 = 屋顶高，样式 = 墙的样式。
· 寺社（样式 11，歇山顶）、森 JP 塔（墙收分，样式 10）：屋顶不平，按「每格碰撞柱顶」切成一层层（寺社 1 米、收分楼 4 米一档），
  一档一个部件（同一栋楼）：体素顶跟着坡 / 收分一台阶一台阶下来（2026-12-14 第二版：用户「周围的矮房子破坏不了」= 这些）。
· 不进 DK 的：Boss 场那圈 22 栋（meta.boss.ring，tb_dk.gd 自己按矩形填、DK 部件号 1..22）、没有墙 / 屋顶的（楼号 0 = 首都高、铁塔这些）。
DK 部件号：环形楼 1..R，这里的从 R + 1 起；一栋楼一个或几个部件（连着的、烘焙楼号相同的几条记录 = 同一栋，第一条的号 = 楼号）。

文件（gzip，小端）：
  头 8 个 s32：魔数 0x334B4454（"TDK3"）、栅格 x0、z0、宽、高、部件数 n（不含环形楼）、环形楼数 R、版本 2
  栅格 u16 × 宽 × 高（DK 楼号，0 = 没楼）
  涨了 2 格的栅格 u16 × 宽 × 高（给体素四边形着色器查「这个面是哪栋楼的」：只往空格里涨）
  每个部件（n 个，DK 部件号 R+1 起按序）：f32 楼脚、f32 这档的顶、s32 样式、s32 烘焙楼号、s32 这档的承重格点数、s32 整栋的外接框 x0 z0 x1 z1（含）
"""
import gzip
import json
import os
import struct
import sys

import numpy as np
import cv2

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
DIR = os.path.join(ROOT, "content", "map_tokyo_tower", "data")
OUT = os.path.join(DIR, "dk_city.bin.gz")
HALF = 512
N = 1024
ST_MORI, ST_TEMPLE = 10, 11


def read_mesh(path):
    raw = gzip.open(path).read()
    n, = struct.unpack_from("<I", raw, 0)
    o = 4
    out = []
    for _ in range(n):
        kx, kz, nv, ni = struct.unpack_from("<iiII", raw, o)
        o += 16
        P = np.frombuffer(raw, np.float32, nv * 3, o).reshape(-1, 3); o += nv * 12
        Nn = np.frombuffer(raw, np.float32, nv * 3, o).reshape(-1, 3); o += nv * 12
        o += nv * 8
        U2 = np.frombuffer(raw, np.float32, nv * 2, o).reshape(-1, 2); o += nv * 8
        I = np.frombuffer(raw, np.uint32, ni, o).reshape(-1, 3); o += ni * 4
        out.append((P, Nn, U2, I))
    return out


def main():
    meta = json.load(open(os.path.join(DIR, "meta.json"), encoding="utf-8"))
    ring = meta.get("boss", {}).get("ring", [])
    ring_bids = {int(r["bid"]) for r in ring}
    R = len(ring)
    B = {}
    for P, Nn, U2, I in read_mesh(os.path.join(DIR, "bldg_mesh.bin.gz")):
        code = np.floor(U2[:, 0] + 0.5).astype(np.int64)
        bid = code >> 8
        kind = (code & 255) >> 5
        sty = code & 31
        tb = bid[I[:, 0]]
        tk = kind[I[:, 0]]
        for b in np.unique(tb):
            b = int(b)
            sel = I[tb == b]
            ks = tk[tb == b]
            d = B.setdefault(b, {"roof": [], "wmin": 1e9, "sty": {}, "taper": False})
            d.setdefault("all", []).append(P[sel])
            w = sel[ks == 0].reshape(-1)
            if len(w):
                d["wmin"] = min(d["wmin"], float(P[w, 1].min()))
                for s, c in zip(*np.unique(sty[w], return_counts=True)):
                    d["sty"][int(s)] = d["sty"].get(int(s), 0) + int(c)
                if (np.abs(Nn[w, 1]) > 0.05).any():
                    d["taper"] = True
            r = sel[ks == 1]
            if len(r):
                d.setdefault("roof_all", []).append(P[r])
                r = r[Nn[r[:, 0], 1] > 0.9]
                if len(r):
                    d["roof"].append(P[r])
    blds = []
    skip = {"环形楼": 0, "没墙 / 屋顶": 0}
    slope = []     # 寺社 / 收分楼：按碰撞柱顶切档
    for b in sorted(B):
        d = B[b]
        if b in ring_bids:
            skip["环形楼"] += 1
            continue
        if not d.get("roof_all") or not d["sty"] or b == 0:
            skip["没墙 / 屋顶"] += 1
            continue
        sty = max(d["sty"], key=d["sty"].get)
        if sty == ST_TEMPLE or d["taper"] or sty == ST_MORI or not d["roof"]:
            # 占地 = 整栋（墙 + 屋顶 + 细节）往下投：收分楼的屋顶只有塔尖那一小块，光看屋顶会漏掉下面一大圈
            slope.append({"bid": b, "tris": np.concatenate(d["all"]), "base": d["wmin"], "sty": sty, "step": 1.0 if sty == ST_TEMPLE else 4.0})
            continue
        tris = np.concatenate(d["roof"])
        blds.append({"bid": b, "tris": tris, "top": float(tris[:, :, 1].max()), "base": d["wmin"], "sty": sty})
    # 占地：同 bake.py 的碰撞（4× 超采样、过半）。楼按烘焙楼号的顺序画，后画的不盖先画的
    ras = np.zeros((N, N), np.uint16)
    col = gzip.open(os.path.join(DIR, "coll.bin.gz")).read()
    col_s = np.frombuffer(col, np.uint16, N * N, 0).reshape(N, N)
    h_off = float(meta.get("h_off", 20.0))
    out = []
    mism = 0
    col_m = col_s.astype(np.float32) / 100.0 - h_off
    for k, e in enumerate(blds):
        t = e["tris"]
        xs = t[:, :, 0] + HALF
        zs = t[:, :, 2] + HALF
        i0, i1 = max(int(np.floor(xs.min())), 0), min(int(np.ceil(xs.max())) + 1, N)
        j0, j1 = max(int(np.floor(zs.min())), 0), min(int(np.ceil(zs.max())) + 1, N)
        if i1 <= i0 or j1 <= j0:
            continue
        big = np.zeros(((j1 - j0) * 4, (i1 - i0) * 4), np.uint8)
        pts = np.round(np.stack([xs - i0, zs - j0], 2) * 4 * 16).astype(np.int32)
        cv2.fillPoly(big, list(pts), 1, shift=4)
        c4 = big.reshape(j1 - j0, 4, i1 - i0, 4).sum(axis=(1, 3)) >= 8
        reg = ras[j0:j1, i0:i1]
        c4 &= reg == 0
        if c4.sum() < 4:
            continue
        pid = R + 1 + len(out)
        reg[c4] = pid
        jj, ii = np.nonzero(c4)
        wx = ii + i0 - HALF
        wz = jj + j0 - HALF
        lat = int((((wx & 1) == 1) & ((wz & 1) == 1)).sum())
        # 和烘焙碰撞对一下：占地里碰撞柱顶 ≈ 楼顶的比例
        cs = col_s[jj + j0, ii + i0].astype(np.float32) / 100.0 - h_off
        mism += int((np.abs(cs - e["top"]) > 1.0).sum())
        out.append({**e, "lat": lat, "rect": (int(wx.min()), int(wz.min()), int(wx.max()), int(wz.max())), "cells": int(c4.sum())})
    # 寺社 / 收分楼：整栋投下来的占地 × 碰撞柱比楼脚高 1.5 米以上；一格的顶 = 碰撞柱顶，按档分部件
    n_slope = 0
    for e in slope:
        t = e["tris"]
        xs = t[:, :, 0] + HALF
        zs = t[:, :, 2] + HALF
        i0, i1 = max(int(np.floor(xs.min())), 0), min(int(np.ceil(xs.max())) + 1, N)
        j0, j1 = max(int(np.floor(zs.min())), 0), min(int(np.ceil(zs.max())) + 1, N)
        if i1 <= i0 or j1 <= j0:
            continue
        big = np.zeros(((j1 - j0) * 4, (i1 - i0) * 4), np.uint8)
        pts = np.round(np.stack([xs - i0, zs - j0], 2) * 4 * 16).astype(np.int32)
        cv2.fillPoly(big, list(pts), 1, shift=4)
        c4 = big.reshape(j1 - j0, 4, i1 - i0, 4).sum(axis=(1, 3)) >= 8
        reg = ras[j0:j1, i0:i1]
        hc = col_m[j0:j1, i0:i1]
        c4 &= (reg == 0) & (hc > e["base"] + 1.5)
        if c4.sum() < 4:
            continue
        jj, ii = np.nonzero(c4)
        wx = ii + i0 - HALF
        wz = jj + j0 - HALF
        rect = (int(wx.min()), int(wz.min()), int(wx.max()), int(wz.max()))
        st = e["step"]
        band = np.floor((hc[jj, ii] - e["base"]) / st).astype(np.int32)
        for bv in np.unique(band):
            sel = band == bv
            if sel.sum() == 0:
                continue
            pid = R + 1 + len(out)
            reg[jj[sel], ii[sel]] = pid
            bx = wx[sel]
            bz = wz[sel]
            lat = int((((bx & 1) == 1) & ((bz & 1) == 1)).sum())
            top = float(hc[jj[sel], ii[sel]].max())
            out.append({"bid": e["bid"], "top": top, "base": e["base"], "sty": e["sty"], "lat": lat, "rect": rect, "cells": int(sel.sum())})
        n_slope += 1
    # 涨 2 格（只往空格里涨）：给四边形着色器
    dil = ras.copy()
    for _ in range(2):
        m = dil == 0
        for dj, di in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            sh = np.zeros_like(dil)
            sj0, sj1 = max(dj, 0), N + min(dj, 0)
            si0, si1 = max(di, 0), N + min(di, 0)
            sh[sj0:sj1, si0:si1] = dil[sj0 - dj:sj1 - dj, si0 - di:si1 - di]
            put = m & (sh > 0)
            dil[put] = sh[put]
            m &= ~put
    with gzip.open(OUT, "wb", compresslevel=6) as f:
        f.write(struct.pack("<8i", 0x334B4454, -HALF, -HALF, N, N, len(out), R, 2))
        f.write(ras.astype("<u2").tobytes())
        f.write(dil.astype("<u2").tobytes())
        for e in out:
            x0, z0, x1, z1 = e["rect"]
            f.write(struct.pack("<ffiiiiiii", e["base"], e["top"], e["sty"], e["bid"], e["lat"], x0, z0, x1, z1))
    cells = sum(e["cells"] for e in out)
    tall = max(out, key=lambda e: e["top"] - e["base"])
    nb = len({e["bid"] for e in out})
    print("楼 %d 栋 / 部件 %d 个（其中寺社 / 收分楼 %d 栋按坡切档；环形楼另 %d 栋）、占地 %d 格、平顶楼和碰撞对不上（差 > 1 米）%d 格 %.2f%%、最高 %.0f 米（烘焙楼号 %d）、不进 DK：%s" % (
        nb, len(out), n_slope, R, cells, mism, 100.0 * mism / max(cells, 1), tall["top"] - tall["base"], tall["bid"], skip))
    print("→ %s %.1f KB" % (OUT, os.path.getsize(OUT) / 1024))


if __name__ == "__main__":
    sys.exit(main())
