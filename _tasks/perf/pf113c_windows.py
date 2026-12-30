"""PF-113c 只读估算东京楼面远窗权重。输入默认 PFROUTE 日志或 route_probe JSON。"""
import argparse
from collections import Counter
import gzip
import json
import math
from pathlib import Path
import runpy
import struct

ROOT = Path(__file__).resolve().parents[2]
DATA = ROOT / "content/map_tokyo_tower/data"


def tiles(name):
    # 与 tt_mesh_stream 同顺序读取原通道，避免从贴图亮度倒推窗格或把远楼当成近楼。
    buf = memoryview(gzip.decompress((DATA / (name + "_mesh.bin.gz")).read_bytes()))
    pos = 4
    has_uv = name not in ("core", "far")
    for _ in range(struct.unpack_from("<I", buf)[0]):
        _, _, nv, ni = struct.unpack_from("<iiII", buf, pos)
        pos += 16
        xyz = list(struct.iter_unpack("<fff", buf[pos:pos + nv * 12]))
        pos += nv * 24
        uv = list(struct.iter_unpack("<ff", buf[pos:pos + nv * 8])) if has_uv else None
        pos += nv * 8 if has_uv else 0
        uv2 = list(struct.iter_unpack("<ff", buf[pos:pos + nv * 8])) if has_uv else None
        pos += nv * 8 if has_uv else 0
        yield xyz, uv, uv2, struct.iter_unpack("<III", buf[pos:pos + ni * 4])
        pos += ni * 4
    if pos != len(buf):
        raise ValueError("网格通道未对齐 " + name)


def grids(style):
    # 与 tt_bldg 的开间、层高一致。寺社以及屋顶没有远窗分支。
    if style <= 2:
        return 1.6, 4.0
    if 6 <= style <= 8:
        return 3.4, 3.0
    return {9: (2.4, 4.6), 10: (2.6, 4.2)}.get(style, (1.8, 3.8))


def estimate(eye, yaw, pitch, width, height, mobile, step, fov):
    # map_route 高空相机采用 YXZ 旋转。用投影后的静态深度过滤楼背、屋顶和地形遮挡。
    sy, cy = math.sin(yaw), math.cos(yaw)
    sp, cp = math.sin(pitch), math.cos(pitch)
    focal = height / (2 * math.tan(math.radians(fov) / 2))
    ex, ey, ez = eye
    offset = (step - 1) // 2 + 0.5
    cols = math.ceil((width - offset) / step)
    rows = math.ceil((height - offset) / step)
    depths = [0.0] * (cols * rows)
    hits = ["sky"] * (cols * rows)

    def project(p):
        x, y, z = p[0] - ex, p[1] - ey, p[2] - ez
        r = sy * x + cy * z
        depth = sp * y - cp * r
        if depth < 0.2 or depth > 6000:
            return None
        return ((width * 0.5 + focal * (cy * x - sy * z) / depth - offset) / step,
                (height * 0.5 - focal * (cp * y + sp * r) / depth - offset) / step, 1 / depth)

    for name in ("bldg", "filler", "tower", "core", "far", "detail", "neon"):
        for xyz, uv, uv2, indices in tiles(name):
            if name in ("detail", "neon"):
                # 可见距离按整块中心判断。这里只估静态场景，不推测角色、粒子或 HUD 的遮挡。
                radius = (190 if mobile else 420) if name == "detail" else (420 if mobile else 900)
                center = [(max(a) + min(a)) / 2 for a in zip(*xyz)]
                if math.dist(eye, center) > radius:
                    continue
            projected = [project(t) for t in xyz]
            for ia, ib, ic in indices:
                a, b, c = projected[ia], projected[ib], projected[ic]
                if a is None or b is None or c is None:
                    continue
                ax, ay, az = a
                bx, by, bz = b
                cx, cy_screen, cz = c
                area = (bx - ax) * (cy_screen - ay) - (by - ay) * (cx - ax)
                if area <= 1e-10:
                    continue
                x0, x1 = max(0, math.ceil(min(ax, bx, cx))), min(cols - 1, math.floor(max(ax, bx, cx)))
                y0, y1 = max(0, math.ceil(min(ay, by, cy_screen))), min(rows - 1, math.floor(max(ay, by, cy_screen)))
                if x1 < x0 or y1 < y0:
                    continue
                # 屏幕重心的斜率是常量；用 1/z 做透视校正，避免远城高墙的 UV 导数被线性插值低估。
                dx1, dy1 = (cy_screen - ay) / area, (ax - cx) / area
                dx2, dy2 = (ay - by) / area, (bx - ax) / area
                style = int(uv2[ia][0] + 0.5) % 256 if name in ("bldg", "filler", "detail") else 256
                if style <= 10:
                    bay, floor = grids(style)
                    ux, uy = uv[ia][0] * az / bay, uv[ia][1] * az / floor
                    du, dv = uv[ib][0] * bz / bay - ux, uv[ib][1] * bz / floor - uy
                    eu, ev = uv[ic][0] * cz / bay - ux, uv[ic][1] * cz / floor - uy
                    dzdx = dx1 * (bz - az) + dx2 * (cz - az)
                    dzdy = dy1 * (bz - az) + dy2 * (cz - az)
                for y in range(y0, y1 + 1):
                    for x in range(x0, x1 + 1):
                        s = dx1 * (x - ax) + dy1 * (y - ay)
                        t = dx2 * (x - ax) + dy2 * (y - ay)
                        if s < 0 or t < 0 or s + t > 1:
                            continue
                        z = az + (bz - az) * s + (cz - az) * t
                        i = y * cols + x
                        if z <= depths[i]:
                            continue
                        depths[i] = z
                        if style > 10:
                            hits[i] = name
                            continue
                        # 解析偏导折回单个渲染像素。实际 GPU 在相邻像素求差，阈值附近可能不同。
                        u, v = (ux + du * s + eu * t) / z, (uy + dv * s + ev * t) / z
                        wu = abs(du * dx1 + eu * dx2 - u * dzdx) + abs(du * dy1 + eu * dy2 - u * dzdy)
                        wv = abs(dv * dx1 + ev * dx2 - v * dzdx) + abs(dv * dy1 + ev * dy2 - v * dzdy)
                        lod = max(wu, wv) / (step * z) * 2.4 - 0.55
                        hits[i] = "wall_far" if lod >= 1 else "wall_mix" if lod > 0 else "wall_near"
    result = Counter(hits)
    walls = sum(result[k] for k in ("wall_near", "wall_mix", "wall_far"))
    if not walls:
        raise ValueError("没有命中窗格墙面，检查路线与网格布局")
    print("采样数", len(hits), "各类", dict(sorted(result.items())))
    print("远窗占可见普通墙面 %.2f%%，占采样画幅 %.2f%%" %
          (100 * result["wall_far"] / walls, 100 * result["wall_far"] / len(hits)))


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("log", type=Path)
    ap.add_argument("--step", type=int, default=4, help="按渲染像素等距抽样")
    ap.add_argument("--fov", type=float, default=62.0, help="相机未记录视角时按 CameraRig.BASE_FOV 估算")
    args = ap.parse_args()
    if not 1 <= args.step <= 16 or not 0 < args.fov < 180:
        ap.error("抽样步长应为 1～16，视角应在 0 至 180 度之间")
    # 复用现成同机位读取器，失败、旧入口、LOD 试验和机位缺失均不能作为普通窗格覆盖的样本。
    data = runpy.run_path(str(Path(__file__).with_name("pf113c_route.py")))["route"](args.log, False)
    meta = json.loads((DATA / "meta.json").read_bytes())
    for key, pitch, height in (("mid", -0.5, 90), ("far", -0.42, 200)):
        frame = data[key]
        # 俯角取自 map_route 的固定机位，拒绝套用别的起点和截断日志，以免把另一幅画面算成东京。
        sx, sy, sz = meta["spawn"]
        if math.dist(frame["eye"], (sx, sy + height, sz)) > 0.25 or frame["frames"]["n"] <= 0:
            raise ValueError("机位或采样不符 " + key)
        size = [round(d * frame["scale3d"]) for d in data["boot"]["win"]]
        if min(size) < args.step:
            raise ValueError("无效估计渲染尺寸")
        print(key, frame["eye"], "估计渲染尺寸", size, "档", frame["pk_lv"], "视角", args.fov)
        estimate(frame["eye"], meta["spawn_yaw"], pitch, *size, data["boot"]["mobile"], args.step, args.fov)
    print("仅估计静态网格覆盖，略去跨裁剪面的三角形、动态物体和界面。不能据此宣称 GPU 用时或帧率提升。")


if __name__ == "__main__":
    main()
