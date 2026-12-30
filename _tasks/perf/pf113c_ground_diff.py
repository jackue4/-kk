"""PF-113c 同帧差异像素归属，读取 pf113c_ground 的截图和真实地表三角形。"""
import argparse
from collections import Counter
import gzip
import json
import math
from pathlib import Path
import runpy

from PIL import Image, ImageChops

# 复用已有的烘焙通道读取器。不能用碰撞高度图近似光栅表面，斜视时可能会把水面错判为岸线。
WINDOWS = runpy.run_path(str(Path(__file__).with_name("pf113c_windows.py")))
DATA = WINDOWS["DATA"]


def surface():
    heights = {}
    for verts, _, _, faces in WINDOWS["tiles"]("core"):
        if len(verts) != 65 * 65:
            raise ValueError("地表网格尺寸已变")
        for j in range(64):
            for i in range(64):
                k = j * 65 + i
                if next(faces) != (k, k + 1, k + 65) or next(faces) != (k + 1, k + 66, k + 65):
                    raise ValueError("地表三角形切向已变")
        for x, y, z in verts:
            heights[int(x), int(z)] = y
    if len(heights) != 513 * 513:
        raise ValueError("核心网格覆盖不全")
    return heights


def intersect(heights, bounds, eye, ray):
    # 射线穿过的每个 2 米格子各有两片三角面，按视线从近到远取第一次命中。
    ex, ey, ez = eye
    dx, dy, dz = ray
    if dy >= 0:
        return None
    t0, t1 = max(0.0, (bounds[1] - ey) / dy), (bounds[0] - ey) / dy
    if t0 >= t1:
        return None
    cuts = [t0, t1]
    for d, origin in ((dx, ex), (dz, ez)):
        if d == 0:
            continue
        lo, hi = sorted((origin + d * t0, origin + d * t1))
        for line in range(max(-512, math.ceil(lo / 2) * 2), min(512, math.floor(hi / 2) * 2) + 1, 2):
            cuts.append((line - origin) / d)
    cuts.sort()
    for left, right in zip(cuts, cuts[1:]):
        t = (left + right) * 0.5
        x = math.floor((ex + dx * t) / 2) * 2
        z = math.floor((ez + dz * t) / 2) * 2
        if not (-512 <= x < 512 and -512 <= z < 512):
            continue
        for corner, sign in ((0, 1), (2, -1)):
            ax, az = x + corner, z + corner
            h = heights[ax, az]
            sx = (heights[ax + sign * 2, az] - h) * 0.5 * sign
            sz = (heights[ax, az + sign * 2] - h) * 0.5 * sign
            denom = dy - sx * dx - sz * dz
            if denom == 0:
                continue
            u = (h + sx * (ex - ax) + sz * (ez - az) - ey) / denom
            px, pz = ex + u * dx, ez + u * dz
            if left <= u <= right and (px - ax + pz - az) * sign <= 2:
                return px, pz
    return None


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("shots", type=Path)
    args = parser.parse_args()
    meta = json.loads((DATA / "meta.json").read_bytes())
    classes = gzip.decompress((DATA / "core_cls.bin.gz").read_bytes())
    heights = surface()
    bounds = min(heights.values()), max(heights.values())
    sy, cy = math.sin(meta["spawn_yaw"]), math.cos(meta["spawn_yaw"])
    # 使用探针实录的出生点及高度。三台相机均为保持纵向视野，垂直视角 62 度。
    if meta["spawn"][::2] != [405, 128] or len(classes) != 1024 * 1024 * 4:
        raise ValueError("机位或地类尺寸已变")
    for name, pitch, y0 in (("low", -0.45, 12.06), ("mid", -0.50, 97.06), ("far", -0.42, 207.06)):
        a, b = [Image.open(args.shots / f"{name}-{side}.png").convert("RGB") for side in "ab"]
        if a.size != b.size:
            raise ValueError("截图尺寸不一致")
        diff = ImageChops.difference(a, b)
        x0, y1, x1, y2 = diff.getbbox() or (0, 0, 0, 0)
        w, h = a.size
        focal = h / (2 * math.tan(math.radians(31)))
        sp, cp = math.sin(pitch), math.cos(pitch)
        hits = Counter()
        for y in range(y1, y2):
            for x in range(x0, x1):
                if not any(diff.getpixel((x, y))):
                    continue
                sx, up = (x + 0.5 - w / 2) / focal, (h / 2 - y - 0.5) / focal
                ray = sx * cy + sy * (sp * up - cp), cp * up + sp, -sx * sy + cy * (sp * up - cp)
                point = intersect(heights, bounds, (405, y0, 128), ray)
                if point is None or not all(-512 <= p < 512 for p in point):
                    hits["非核心区"] += 1
                else:
                    ix, iz = [math.floor(p + 512) for p in point]
                    hits[classes[(iz * 1024 + ix) * 4]] += 1
        print(name, "差异像素", sum(hits.values()), "地类（1 为水面）", dict(hits))
    print("只定位差异，未模拟屏幕多重采样或驱动精度。不能代替同帧相等检查。")


if __name__ == "__main__":
    main()
