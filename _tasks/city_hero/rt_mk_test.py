"""HR 运行时自检数据：写 content/map_shibuya/data/hero_test.bin（MCH1，格式见 _tasks/city_hero/DESIGN.md §4）。
两个简单的盒子顶替 48（QFRONT 位置）和 32（MAGNET 位置）的占地（bbox 从 bldg.bin 取），带：
  朝路口一面玻璃（48 用层 6 幕墙、32 用层 7 带形窗，跨 / 层 UV）、别的面层 0 / 1、屋面层 12、
  招牌一块（层 100）、霓虹条（层 14 的第 14 条带）、纯色框（200）、纯色灯条（201）、屋顶栏杆（15）、一行大屏（kind 0）。
只给运行时自检用，测完删掉 hero_test.bin（生成器留着）。
用法：python _tasks/city_hero/rt_mk_test.py
"""
import gzip
import json
import os
import struct

import numpy as np

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
DATA = os.path.join(ROOT, "content", "map_shibuya", "data")


def bldg(bid):
    t = open(os.path.join(DATA, "bldg.bin"), "rb").read()
    base, top, fh, sty, r, g, b, core, seed, x0, z0, x1, z1, _, area = struct.unpack_from("<fffBBBBBBHHHHHI", t, 4 + bid * 32)
    return base, top, (x0 - 1024, z0 - 1024, x1 - 1024 + 1, z1 - 1024 + 1)


class Mesh:
    def __init__(self, bid):
        self.bid = bid
        self.p, self.n, self.uv, self.uv2, self.c, self.i = [], [], [], [], [], []

    def quad(self, a, r, up, w, h, layer, uvs, col=(255, 255, 255), ao_bot=255, ao_top=255):
        """a = 左下角，r = 朝右（从外面看）的单位向量，up = 朝上，w / h = 宽高；uvs = 四角 UV（左下、右下、右上、左上）"""
        a = np.array(a, float)
        r = np.array(r, float)
        up = np.array(up, float)
        n = np.cross(r, up)
        n = n / np.linalg.norm(n)
        pts = [a, a + r * w, a + r * w + up * h, a + up * h]      # 从外面看逆时针
        k = len(self.p)
        for j, q in enumerate(pts):
            self.p.append(q)
            self.n.append(n)
            self.uv.append(uvs[j])
            self.uv2.append((self.bid, layer))
            self.c.append((*col, ao_bot if j < 2 else ao_top))
        self.i += [k, k + 2, k + 1, k, k + 3, k + 2]                # 顺时针 = Godot 正面（同城里的墙）

    def blocks(self, pre):
        out = {}
        out[pre + ".pos"] = np.array(self.p, np.float32).tobytes()
        out[pre + ".nrm"] = np.array(self.n, np.float32).tobytes()
        out[pre + ".uv"] = np.array(self.uv, np.float32).tobytes()
        out[pre + ".uv2"] = np.array(self.uv2, np.float32).tobytes()
        out[pre + ".col"] = np.array(self.c, np.uint8).tobytes()
        out[pre + ".idx"] = np.array(self.i, np.int32).tobytes()
        return out


def box(bid, glass_side, glass_layer, wall_layer, span, bay, fh, sign_cell):
    base, top, (x0, z0, x1, z1) = bldg(bid)
    m = Mesh(bid)
    h = top - base
    # 四面墙：(左下角, 朝右, 宽, 名)；从外面看
    walls = {
        "s": ((x0, base, z1), (1, 0, 0), x1 - x0),   # 法线 +z
        "e": ((x1, base, z1), (0, 0, -1), z1 - z0),  # 法线 +x
        "n": ((x1, base, z0), (-1, 0, 0), x1 - x0),  # 法线 -z
        "w": ((x0, base, z0), (0, 0, 1), z1 - z0),   # 法线 -x
    }
    for nm, (a, r, w) in walls.items():
        if nm == glass_side:
            u1, v1 = w / bay, h / fh
            m.quad(a, r, (0, 1, 0), w, h, glass_layer, [(0, 0), (u1, 0), (u1, v1), (0, v1)], ao_bot=170)
        else:
            u1, v1 = w / span, h / span
            m.quad(a, r, (0, 1, 0), w, h, wall_layer, [(0, 0), (u1, 0), (u1, v1), (0, v1)], ao_bot=170)
    # 屋面（层 12，8 米一张）
    m.quad((x0, top, z1), (1, 0, 0), (0, 0, -1), x1 - x0, z1 - z0, 12,
           [(x0 / 8, z1 / 8), (x1 / 8, z1 / 8), (x1 / 8, z0 / 8), (x0 / 8, z0 / 8)], col=(235, 235, 235))
    # 朝路口那面：招牌（层 100，wide 第 sign_cell 格）、霓虹条（层 14 第 14 条带）、纯色框（200）、灯条（201）
    a, r, w = walls[glass_side]
    a = np.array(a, float)
    r = np.array(r, float)
    n = np.cross(r, (0, 1, 0))
    out = n * 0.15
    cx, cy = sign_cell % 4, sign_cell // 4
    su0, sv0, su1, sv1 = cx * 1024 / 4096, cy * 256 / 4096, (cx + 1) * 1024 / 4096, (cy + 1) * 256 / 4096
    sw = min(12.0, w * 0.6)
    sa = a + r * (w - sw) * 0.5 + np.array([0, h - 6.0, 0]) + out
    m.quad(sa, r, (0, 1, 0), sw, sw / 4, 100, [(su0, sv1), (su1, sv1), (su1, sv0), (su0, sv0)])
    m.quad(sa - np.array([0, 0.25, 0]) - out * 0.5 + r * -0.25, r, (0, 1, 0), sw + 0.5, sw / 4 + 0.5, 200,
           [(0, 0)] * 4, col=(60, 62, 66))
    v14 = (14 + 0.5) / 16
    m.quad(a + np.array([0, 4.6, 0]) + out, r, (0, 1, 0), w, 0.25, 14, [(0, v14), (w, v14), (w, v14), (0, v14)], col=(120, 220, 255))
    m.quad(a + np.array([0, 4.2, 0]) + out, r, (0, 1, 0), w, 0.12, 201, [(0, 0)] * 4, col=(255, 120, 200))
    # 屋顶栏杆（层 15，两面）
    ra = a + np.array([0, h, 0]) - n * 0.3
    m.quad(ra, r, (0, 1, 0), w, 1.1, 15, [(0, 0), (w / 2.7, 0), (w / 2.7, 1), (0, 1)], col=(230, 230, 230))
    m.quad(ra + r * w, -r, (0, 1, 0), w, 1.1, 15, [(0, 0), (w / 2.7, 0), (w / 2.7, 1), (0, 1)], col=(230, 230, 230))
    return m, (base, top, x0, z0, x1, z1)


def main():
    blocks = {}
    blds = []
    m48, b48 = box(48, "s", 6, 0, 4.0, 2.7, 4.2, 0)
    m32, b32 = box(32, "w", 7, 1, 2.0, 2.7, 3.8, 5)
    for m, bb, nm in ((m48, b48, "测试楼甲"), (m32, b32, "测试楼乙")):
        for pre in (f"b{m.bid}d", f"b{m.bid}l"):
            blocks.update(m.blocks(pre))
        blds.append({"bid": m.bid, "name": nm, "type": "T", "x": (bb[2] + bb[4]) / 2, "z": (bb[3] + bb[5]) / 2, "top": bb[1],
                     "d": f"b{m.bid}d", "lo": f"b{m.bid}l", "tris_d": len(m.i) // 3, "tris_l": len(m.i) // 3})
    # 大屏：48 朝路口那面（+z），中部
    base, top, x0, z0, x1, z1 = b48
    boards = [[48, (x0 + x1) / 2, base + 22.0, z1 + 0.05, 0.0, 1.0, 16.0, 9.0, 0, 3]]
    order = []
    blob = b""
    for k, raw in blocks.items():
        z = gzip.compress(raw, 6)
        order.append([k, len(blob), len(z), len(raw)])
        blob += z
    head = {"ver": 1, "blocks": order, "blds": blds, "kill_bids": [48, 32], "boards": boards, "probe": [0.0, 45.0, 0.0, 360.0, 140.0, 360.0]}
    hj = json.dumps(head, ensure_ascii=False).encode("utf-8")
    out = os.path.join(DATA, "hero_test.bin")
    with open(out, "wb") as f:
        f.write(b"MCH1" + struct.pack("<I", len(hj)) + hj + blob)
    print("wrote", out, os.path.getsize(out), "bytes", [(b["bid"], b["tris_d"]) for b in blds])


if __name__ == "__main__":
    main()
