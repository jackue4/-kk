"""DK-02 旧金山：把 content/map_sfgate/data/meta.json 的楼烘成 DK 的占地栅格 + 部件表，写 content/map_sfgate/data/dk.bin.gz。

用法（在 游戏源码 目录下）：  python -I _tasks/destruct_kit/sf_dk_bake.py
meta.json 改了（SF 的 bake.py 重烘过）就要重跑这个；关卡载入时发现 dk.bin.gz 比 meta.json 旧会打警告。

楼的几何照 scripts/sfgate/sf_level.gd 的 _build_buildings：
- 有 parts 的（Fort Point、连成一片的联排）：每个轴对齐矩形立到 base + h，整栋一个部件
- 其余：中心 (x, z)、长 w 宽 d、朝向 a（弧度）的斜盒子，墙从 base - 2 到 base + h
  - 四坡顶（不是街区联排 u != 1、h ≤ 16、短边 < 30）：墙到 eave = base + h - rh，rh = min(短边一半 × 0.55, h × 0.45)；
    坡顶在 DK 里做成台阶（按格子算坡面高度，分 nlev 档，一档一个部件）
楼号 = meta 里的序号 + 1（和 sf_level 循环里的 i 一样，楼网格 UV2 里记的也是它）。

格子：1 米一格，格子中心落在楼的占地里就算楼。栅格是 64 米一块的稀疏分块（大部分是海 / 公园）。
文件（小端）：
  头 8 × s32：x0 z0 w h  np（部件数，不含 0 号）nb（楼数，不含 0 号）nt（块数）0
  块键 nt × s32：(块行 << 16) | 块列（相对 x0 z0）
  块池 nt × 8192 字节：64 × 64 个 u16 部件号（行优先）
  部件表（np + 1 项，0 号空）：base f32、top f32、floor f32、bld s32、eave f32、kind s32（0 平顶女儿墙 1 联排 2 四坡 3 砖）、
    lat s32（这个部件占的 2 米承重格点数 = 世界 x、z 都是奇数的格子数；DK 的 _bparts 直接用，不用开局现扫栅格）
  楼表（nb + 1 项）：rect 4 × s32（x0 z0 x1 z1，含）、top f32
"""
import gzip
import json
import math
import os
import struct
import sys

import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
META = os.path.join(ROOT, "content", "map_sfgate", "data", "meta.json")
OUT = os.path.join(ROOT, "content", "map_sfgate", "data", "dk.bin.gz")
RT = 64
FLOOR_H = 3.4
MAX_LEV = 4


def main() -> None:
    with open(META, encoding="utf-8") as f:
        meta = json.load(f)
    bl = meta["buildings"]
    # 先算每栋的格子范围（含）
    shapes = []
    gx0 = gz0 = 10 ** 9
    gx1 = gz1 = -(10 ** 9)
    for b in bl:
        if "parts" in b:
            rects = [(float(p[0]), float(p[1]), float(p[2]), float(p[3])) for p in b["parts"]]
            x0 = min(r[0] for r in rects)
            z0 = min(r[1] for r in rects)
            x1 = max(r[2] for r in rects)
            z1 = max(r[3] for r in rects)
            shapes.append(("rects", rects))
        else:
            a = float(b["a"])
            hx = float(b["w"]) * 0.5
            hz = float(b["d"]) * 0.5
            c, s = abs(math.cos(a)), abs(math.sin(a))
            ex = hx * c + hz * s
            ez = hx * s + hz * c
            x0, x1 = float(b["x"]) - ex, float(b["x"]) + ex
            z0, z1 = float(b["z"]) - ez, float(b["z"]) + ez
            shapes.append(("obox", None))
        gx0 = min(gx0, math.floor(x0) - 1)
        gz0 = min(gz0, math.floor(z0) - 1)
        gx1 = max(gx1, math.ceil(x1) + 1)
        gz1 = max(gz1, math.ceil(z1) + 1)
    w = gx1 - gx0
    h = gz1 - gz0
    tiles = {}

    def tile(ti, tj):
        k = (tj << 16) | ti
        t = tiles.get(k)
        if t is None:
            t = np.zeros((RT, RT), dtype=np.uint16)
            tiles[k] = t
        return t

    def stamp(ci0, cj0, mask, ids):
        """ci0 / cj0：mask[0,0] 的格子（相对栅格原点）；ids：同形状的部件号（只写 mask 为真的）"""
        nj, ni = mask.shape
        for tj in range(cj0 // RT, (cj0 + nj - 1) // RT + 1):
            for ti in range(ci0 // RT, (ci0 + ni - 1) // RT + 1):
                a0 = max(ci0, ti * RT)
                a1 = min(ci0 + ni, ti * RT + RT)
                b0 = max(cj0, tj * RT)
                b1 = min(cj0 + nj, tj * RT + RT)
                if a0 >= a1 or b0 >= b1:
                    continue
                sub = mask[b0 - cj0:b1 - cj0, a0 - ci0:a1 - ci0]
                if not sub.any():
                    continue
                t = tile(ti, tj)
                dst = t[b0 - tj * RT:b1 - tj * RT, a0 - ti * RT:a1 - ti * RT]
                src = ids[b0 - cj0:b1 - cj0, a0 - ci0:a1 - ci0]
                dst[sub] = src[sub]

    p_rows = [(0.0, 0.0, FLOOR_H, 0, 0.0, 0)]
    b_rows = [((0, 0, 0, 0), 0.0)]
    n_hip_lev = 0
    for i, b in enumerate(bl):
        bid = i + 1
        base = float(b["base"])
        hh = float(b["h"])
        urban = int(b.get("u", 0)) == 1
        brick = str(b.get("name", "")) == "Fort Point"
        kind_sh, data = shapes[i]
        if kind_sh == "rects":
            rects = data
            x0 = math.floor(min(r[0] for r in rects))
            z0 = math.floor(min(r[1] for r in rects))
            x1 = math.ceil(max(r[2] for r in rects))
            z1 = math.ceil(max(r[3] for r in rects))
            xs = np.arange(x0, x1) + 0.5
            zs = np.arange(z0, z1) + 0.5
            X, Z = np.meshgrid(xs, zs)
            mask = np.zeros(X.shape, dtype=bool)
            for r in rects:
                mask |= (X >= r[0]) & (X <= r[2]) & (Z >= r[1]) & (Z <= r[3])
            pid = len(p_rows)
            p_rows.append((base - 2.0, base + hh, FLOOR_H, bid, base + hh, 3 if brick else (1 if urban else 0)))
            ids = np.full(X.shape, pid, dtype=np.uint16)
            top = base + hh
        else:
            a = float(b["a"])
            dx, dz = math.cos(a), math.sin(a)
            hx = float(b["w"]) * 0.5
            hz = float(b["d"]) * 0.5
            cx, cz = float(b["x"]), float(b["z"])
            c, s = abs(dx), abs(dz)
            ex = hx * c + hz * s
            ez = hx * s + hz * c
            x0, x1 = math.floor(cx - ex), math.ceil(cx + ex)
            z0, z1 = math.floor(cz - ez), math.ceil(cz + ez)
            xs = np.arange(x0, x1) + 0.5
            zs = np.arange(z0, z1) + 0.5
            X, Z = np.meshgrid(xs, zs)
            U = (X - cx) * dx + (Z - cz) * dz            # 沿 dir（半长 hx）
            V = -(X - cx) * dz + (Z - cz) * dx           # 沿 (-dir.y, dir.x)（半长 hz）
            mask = (np.abs(U) <= hx) & (np.abs(V) <= hz)
            hip = (not urban) and hh <= 16.0 and min(hx, hz) * 2.0 < 30.0
            kind = 3 if brick else (2 if hip else (1 if urban else 0))
            if hip:
                rh = min(min(hx, hz) * 0.55, hh * 0.45)
                eave = base + hh - rh
                # 坡面高：四面同坡（短半边 run 升 rh）；分 nlev 档台阶
                run = min(hx, hz)
                hr = np.clip(np.minimum(hx - np.abs(U), hz - np.abs(V)) / run, 0.0, 1.0) * rh
                nlev = max(1, min(MAX_LEV, int(math.ceil(rh / 1.5))))
                lev = np.clip(np.floor(hr / rh * nlev + 0.5), 0, nlev).astype(np.int64)
                ids = np.zeros(X.shape, dtype=np.uint16)
                for k in range(nlev + 1):
                    mk = mask & (lev == k)
                    if not mk.any():
                        continue
                    pid = len(p_rows)
                    p_rows.append((base - 2.0, eave + rh * k / nlev, FLOOR_H, bid, eave, kind))
                    ids[mk] = pid
                    n_hip_lev += 1
                top = base + hh
            else:
                pid = len(p_rows)
                p_rows.append((base - 2.0, base + hh, FLOOR_H, bid, base + hh, kind))
                ids = np.full(X.shape, pid, dtype=np.uint16)
                top = base + hh
        if mask.any():
            jj, ii = np.nonzero(mask)
            rect = (int(x0 + ii.min()), int(z0 + jj.min()), int(x0 + ii.max()), int(z0 + jj.max()))
            stamp(x0 - gx0, z0 - gz0, mask, ids)
        else:
            rect = (int(cx if kind_sh == "obox" else x0), int(cz if kind_sh == "obox" else z0)) * 2
        b_rows.append((rect, top))
    if len(p_rows) > 65535:
        sys.exit("部件超过 65535")
    keys = sorted(tiles.keys())
    # 承重格点数：世界坐标奇数格（相对栅格原点要看 gx0 / gz0 的奇偶）
    lat = np.zeros(len(p_rows), dtype=np.int64)
    oi = (1 - gx0) & 1
    oj = (1 - gz0) & 1
    for k in keys:
        tj, ti = k >> 16, k & 0xFFFF
        t = tiles[k]
        sub = t[(oj - tj * RT) % 2::2, (oi - ti * RT) % 2::2]
        v = sub[sub > 0]
        if v.size:
            lat += np.bincount(v.astype(np.int64), minlength=len(p_rows))[:len(p_rows)]
    out = bytearray()
    out += struct.pack("<8i", gx0, gz0, w, h, len(p_rows) - 1, len(b_rows) - 1, len(keys), 0)
    out += struct.pack("<%di" % len(keys), *keys)
    for k in keys:
        out += tiles[k].astype("<u2").tobytes()
    for col in range(6):
        fmt = "<f" if col in (0, 1, 2, 4) else "<i"
        for r in p_rows:
            out += struct.pack(fmt, r[col])
    out += struct.pack("<%di" % len(p_rows), *[int(x) for x in lat])
    for r in b_rows:
        out += struct.pack("<4i", *r[0])
    for r in b_rows:
        out += struct.pack("<f", r[1])
    with gzip.open(OUT, "wb", compresslevel=9) as f:
        f.write(bytes(out))
    print("承重格点 %d、" % int(lat.sum()), end="")
    print("栅格 %d×%d（x %d z %d）、块 %d（%.1f MB 原始）、部件 %d（坡顶台阶 %d）、楼 %d、文件 %.2f MB" % (
        w, h, gx0, gz0, len(keys), len(keys) * RT * RT * 2 / 1e6, len(p_rows) - 1, n_hip_lev, len(b_rows) - 1,
        os.path.getsize(OUT) / 1e6))


if __name__ == "__main__":
    main()
