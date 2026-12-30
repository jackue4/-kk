"""从海岸烘焙源生成海面、路桥、隧道和轨道，不把装饰网格带入服务端。"""
import ast
import json
import math
from pathlib import Path
import re
import struct

TRACK = Path(__file__).resolve().parents[2] / "scripts/city_coast/co_train.gd"


def train_parameters():
    # 时刻表的站点与线路取自真实运行脚本。改名或改成运行时表达式都必须显式适配。
    text = TRACK.read_text("utf8")
    def constant(name):
        match = re.search(r"^const " + name + r"(?:\s*:\s*Array\[int\])?\s*:?=\s*(.*)", text, re.M)
        if not match:
            raise ValueError(f"缺列车常量 {name}")
        value = match.group(1).split("#")[0].strip()
        if value.startswith(("[", "{")):
            end = "]" if value[0] == "[" else "}"
            if not value.endswith(end):
                value = text[match.start(1):].split("\nconst ", 1)[0].split("\n\n", 1)[0].strip()
        return ast.literal_eval(value.replace("Vector2(", "("))

    params = {k.lower(): constant(k) for k in ["PERIOD", "DWELL", "TRAINS", "CARS", "PITCH", "ACC", "DECK", "ROOF"]}
    params["lines"] = constant("ROUTES")
    params["stops"] = constant("STOPS")
    return params


def rail_paths(params, raw):
    # 与 CoTrain._make_route 一样忽略重复接缝，里程和站点选用单精度值。服务端按世界毫秒查询，不能按开房时间重置。
    result = bytearray()
    routes = []
    def f32(x):
        return struct.unpack("<f", struct.pack("<f", x))[0]
    for names in params.pop("lines"):
        origin = len(result) // 16
        total = 0
        last = None
        stops = []
        for key in names:
            choices = []
            for point in struct.iter_unpack("<3f", raw["sky." + key]):
                if not all(math.isfinite(x) and abs(x) <= 4096 for x in point):
                    raise ValueError(f"轨道越界 {key}")
                if last is not None:
                    # Godot 的 Vector3 逐项按单精度舍入，跨上千段不能用双精度汇总后才截断。
                    dx, dy, dz = (f32(a - b) for a, b in zip(last, point))
                    length = f32(math.sqrt(f32(f32(f32(dx*dx) + f32(dy*dy)) + f32(dz*dz))))
                    if length < 0.05:
                        continue
                    total += length
                result.extend(struct.pack("<4f", *point, total))
                choices.append((point[0], point[2], f32(total)))
                last = point
            for (x, z), _ in params["stops"].get(key, []):
                stops.append(min(choices, key=lambda p: (p[0] - x)**2 + (p[1] - z)**2)[2])
        if not stops or any(a >= b for a, b in zip([0, *stops], [*stops, total])):
            raise ValueError("轨道站点或里程异常")
        routes.append(dict(first=origin, count=len(result) // 16 - origin, stops=stops, length=total))
    del params["stops"]
    params["routes"] = routes
    return bytes(result)


def inputs(data, blocks):
    head, _ = blocks(data, "coast.bin", [])
    mode = {k: head[k] for k in ("city", "sea", "limit", "n", "cell", "half", "cells", "tunnels")}
    if [mode[k] for k in ("city", "sea", "limit", "n", "cell", "half", "cells")] != [960, 2, 2010, 2049, 2, 2048, 260]:
        raise ValueError("海岸边界或网格变化，需先同步双端")
    keys = ["height", "solids", "cell_start", "cell_idx"]
    for i, (_, _, w, h) in enumerate(mode["tunnels"]):
        if not (1 < w <= 2049 and 1 < h <= 2049):
            raise ValueError("隧道尺寸错误")
        keys.append(f"tun{i}")
    head, raw = blocks(data, "coast.bin", keys + ["sky." + k for k in head["sky"]])
    train = train_parameters()
    out = {"coast/" + k: raw[k] for k in keys}
    out["coast/rail"] = rail_paths(train, raw)
    mode["train"] = train
    out["coast/header"] = json.dumps(mode, sort_keys=True, separators=(",", ":")).encode()
    return out


def append(geo, source, raster):
    # 原城的周期只用于烘焙内部数据。开启海岸的对局不跨边折回。
    head = json.loads(source["coast/header"])
    geo.header.update(coast=head, wrap=0, terrainMode="coast")
    geo.header["coverage"]["coast"] = "CST1"
    geo.add("coast_height", source["coast/height"], "u16", **raster(-2048, -2048, 2049, 2049, 2), scale=0.01, bias=-20)
    geo.add("coast_start", source["coast/cell_start"], "i32-offset", **raster(-2080, -2080, 260, 260, 16))
    geo.add("coast_index", source["coast/cell_idx"], "i32-box-index")
    for key, width, encoding in [("rail", 16, "f32-track"), ("solids", 36, "f32-coast-box")]:
        data = source["coast/" + key]
        geo.add("coast_" + key, data, encoding, count=len(data)//width)
    for i, (x, z, w, h) in enumerate(head["tunnels"]):
        geo.add(f"coast_tun{i}", source[f"coast/tun{i}"], "u16-cap-floor",
                **raster(x * 2 - 2048, z * 2 - 2048, w, h, 2))
