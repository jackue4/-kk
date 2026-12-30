"""PF-56b 格式、确定性和四图实际烘焙源的回归检查。"""

from array import array
from collections import Counter
from copy import deepcopy
import gzip
import hashlib
import json
import math
from pathlib import Path
import runpy
import struct
from tempfile import TemporaryDirectory
import unittest

GEO = runpy.run_path(str(Path(__file__).with_name("geometry.py")))
GAME = GEO["GAME"]


def decode(packed):
    raw = gzip.decompress(packed)
    magic, size = struct.unpack_from("<4sI", raw)
    if magic != b"GEO1":
        raise ValueError("共享几何标识不符")
    return raw, json.loads(raw[8:8 + size]), raw[8 + size:]


class GeometryTest(unittest.TestCase):
    def test_city_terrain_2m(self):
        # 偶数整米处应该按周围四像素平均，避免误用最近邻使爆破下限和地面不同步。
        grid = array("H", [10 * j + i for j in range(8) for i in range(8)])
        converted = GEO["city_terrain_2m"](GEO["little"](grid), 8, 4)
        self.assertEqual(struct.unpack("<4H", converted), (16, 18, 36, 38))

    def test_support_uses_odd_world_centers_and_inclusive_heights(self):
        # 同栋楼多个部件要累加，而且 CY 为负时仍须按真实 8 米块归属。
        geo = GEO["Geometry"]("fixture", 0, {})
        labels = array("H", (2, 0, 0, 0, 0, 1, 0, 2, 0, 0, 0, 0, 0, 1, 0, 0))
        parts = [(0, 0, 0, 0), (1, 7, 3, 1), (-1, 1, 3, 1)]
        bounds = [(0, 0, 0, 0), (-2, -2, 1, 1)]
        GEO["support"](geo, GEO["little"](labels), GEO["raster"](-2, -2, 4, 4, 1), parts, bounds)
        self.assertEqual(struct.unpack("<4H", geo.sections["dk_columns_2m"][0]), (1, 2, 1, 0))
        self.assertEqual(list(struct.iter_unpack("<IiI", geo.sections["dk_support_2m"][0])), [(1, -1, 1), (1, 0, 9)])
        labels[0] = 3
        with self.assertRaisesRegex(ValueError, "部件越界"):
            GEO["support"](geo, GEO["little"](labels), GEO["raster"](-2, -2, 4, 4, 1), parts, bounds)

    def test_sfgate_bridge_and_building_height(self):
        # 固定同源桥顶与墩顶，并确认楼下支撑会改变实际墩表而不是只改外观。
        bridge_info = {
            "deck": [[0, z, 100, 0] for z in range(0, 401, 40)],
            "axis": [0, 1], "tower_n": [0, 120], "tower_s": [0, 280],
            "anchor_n": [0, 80], "anchor_s": [0, 320], "tower_h": 227, "deck_tower": 100,
            "deck_anchor": 100, "truss_d": 8, "deck_w": 22, "cable_gap": 28,
        }
        boxes, spawn, yaw = GEO["sf_bridge"](bridge_info, lambda _x, _z: 0, [])
        self.assertAlmostEqual(spawn[1], 100.05, places=4)
        self.assertEqual(yaw, 0)
        self.assertEqual(sum(box[0] == 2 for box in boxes), 10)
        # 南塔断梁变为两盒，西侧残墩截短，桥面和墩脚均已外移。
        self.assertEqual(sum(box[0] == 3 for box in boxes), 33)
        self.assertAlmostEqual(boxes[0][5], 17.3, places=4)
        self.assertAlmostEqual([box[-1] for box in boxes if box[0] == 4][4], 115.6, places=4)
        self.assertEqual(sum(box[0] == 4 for box in boxes), 6)
        self.assertEqual([box[-1] for box in boxes if box[0] == 5], [92] * 4)
        blocker = GEO["obb"](1, 1, (15.3, 40), (2, 2), (1, 0), 0, 20)
        blocked, _, _ = GEO["sf_bridge"](bridge_info, lambda _x, _z: 0, [blocker])
        self.assertEqual(sum(box[0] == 5 for box in blocked), 2)
        slope = GEO["obb"](2, 1, (0, 0), (5, 4), (1, 0), 0, 10, 20)
        self.assertEqual([GEO["box_top"](slope, x, 0, 1) for x in (-5, 0, 5)], [10, 15, 20])
        self.assertEqual(GEO["box_top"](slope, 0, 0, 0), -float("inf"))

    def test_bridge_cutouts_share_the_client_limits(self):
        # 桥面中央东半幅断裂，西半幅仍通行。所有洞内中心都不得被补回整条旧桥面。
        desc = GEO["metadata"](GAME / "content/map_sfgate/data")["bridge"]
        line = GEO["BridgeLine"](desc["deck"])
        widen, holes, gap = GEO["bridge_profile"]()
        self.assertTrue(holes and gap[0] < gap[1])
        deck = list(GEO["deck_strips"](line, (desc["deck_w"]+widen)/2, desc["truss_d"], holes))

        def walkable(distance, side):
            (x, z, _), (dx, dz) = line.at(distance)
            return any(math.isfinite(GEO["box_top"](box, x-dz*side, z+dx*side, math.inf)) for box in deck)

        for start, end, left, right in holes:
            self.assertFalse(walkable((start + end) / 2, (left + right) / 2))
        # 取当前桥面第一段完整区间，分别核对内侧与桥外。
        free = next((a+b)/2 for a, b in zip(line.distances, line.distances[1:])
                    if not any(start < b and end > a for start, end, *_ in holes))
        self.assertTrue(walkable(free, 0))
        self.assertFalse(walkable(free, (desc["deck_w"] + widen) / 2 + 2))

    def test_sf_shared_collision(self):
        # 以原关卡中的楼号和九个单精度字段为基准，覆盖每个桥段及近岸引桥柱。
        data = GEO["source_paths"]()["sfgate"]
        packed = (data / GEO["SF_COLLISION"]).read_bytes()
        self.assertEqual(gzip.decompress(GEO["sf_collision_bytes"](data)), gzip.decompress(packed))
        # 地图更新会改变拆段和桥洞数量，按当前源数据生成期望值，不能绑定某次产物。
        rows = GEO["metadata"](data)["buildings"]
        buildings, bridge, _, _ = GEO["read_sf_collision"](data, len(rows))
        self.assertEqual(buildings, list(GEO["sf_buildings"](rows)))
        self.assertTrue(bridge)
        # 服务端只封装已校验的成品，记录的顺序和浮点字节不能再由另一套公式计算。
        geo = GEO["san_francisco"](data)
        self.assertEqual(geo.sections["buildings"][0] + geo.sections["bridge"][0], gzip.decompress(packed)[32:-32])

    def test_invalid_sf_collision(self):
        # 缺表、旧表和损坏数据一律失败，不能自动退回按网格生成碰撞的路径。
        name = GEO["SF_COLLISION"]
        data = GEO["source_paths"]()["sfgate"]
        count = len(GEO["metadata"](data)["buildings"])
        raw = gzip.decompress((data / name).read_bytes())
        with TemporaryDirectory() as folder:
            root = Path(folder)
            with self.assertRaises(FileNotFoundError):
                GEO["read_sf_collision"](root, count)
            for broken in (raw[:8], raw[:-1], raw[:-1] + bytes([raw[-1] ^ 1])):
                (root / name).write_bytes(gzip.compress(broken))
                with self.assertRaises(ValueError):
                    GEO["read_sf_collision"](root, count)
            for offset, fmt, value in [(4, "I", 0), (32, "I", 5), (36, "I", 0),
                                       (40, "f", math.nan), (48, "f", -1), (56, "f", 8.0)]:
                bad = bytearray(raw[:-32])
                struct.pack_into("<" + fmt, bad, offset, value)
                (root / name).write_bytes(gzip.compress(bad + hashlib.sha256(bad).digest()))
                with self.assertRaises(ValueError):
                    GEO["read_sf_collision"](root, count)

    def test_render_metadata_is_not_geometry(self):
        # 楼名、颜色和描边样式的编辑不能让内容版本重算成不同的几何版本。
        sfgate = [{"x": 2, "z": 3, "w": 12, "d": 6, "a": .6, "base": 3, "h": 5,
                   "name": "Fort Point", "u": 0, "fill": 0.6}]
        edited = deepcopy(sfgate)
        edited[0].update(name="Edited", u=1, fill=0.2, colored_roof=True)
        before = list(GEO["sf_buildings"](sfgate))
        self.assertEqual(before, list(GEO["sf_buildings"](edited)))
        for _, z, x, size in GEO["row_spans"](before[0]):
            for xi in range(x, x + size):
                self.assertGreater(GEO["box_top"](before[0], xi + 0.5, z + 0.5, 100), 0)
        shibuya = {"N": 2048, "period": 1920, "core": 1024, "chunk": 64, "buildings": 1,
                   "props": {"elevated": [[0, 0, 2, 0, 2, 3, 1]], "trees": [1]}}
        edited_city = deepcopy(shibuya)
        edited_city["props"].update(trees=[2], lines=[3])
        canonical = GEO["VERSION"]["metadata"]
        self.assertEqual(canonical(shibuya), canonical(edited_city))
        edited_city["props"]["elevated"][0][5] = 4
        self.assertNotEqual(canonical(shibuya), canonical(edited_city))

    def test_check_reads_and_publishing_is_all_or_nothing(self):
        with TemporaryDirectory() as directory:
            base = Path(directory)
            target = base / "new"
            files = {"test.bin": b"geometry", "other.bin": b"colliders"}
            with self.assertRaises(ValueError):
                GEO["output_files"](target, files, check=True)
            self.assertFalse(target.exists())
            GEO["output_files"](target, files)
            names = sorted(target.iterdir())
            before = [(p.stat().st_mtime_ns, p.read_bytes()) for p in names]
            GEO["output_files"](target, files, check=True)
            GEO["output_files"](target, files)
            with self.assertRaises(ValueError):
                GEO["output_files"](target, {**files, "test.bin": b"changed"})
            self.assertEqual(before, [(p.stat().st_mtime_ns, p.read_bytes()) for p in names])
            self.assertEqual(list(base.iterdir()), [target])
            bad = base / "bad.bin.gz"
            bad.write_bytes(gzip.compress(b"x" * 3))
            with self.assertRaisesRegex(ValueError, "解压长度异常"):
                GEO["read_gz"](bad, 2)


class RealSourceTest(unittest.TestCase):
    def test_missing_or_crossed_dk_sources(self):
        # 不按文件时间判断新旧。核验原表关系，确保同数量错楼、漏包和坏承重都失败。
        paths = GEO["source_paths"]()
        sf, tt = paths["sfgate"], paths["tokyo_tower"]
        rows = GEO["metadata"](sf)["buildings"]
        meta = GEO["metadata"](tt)
        with TemporaryDirectory() as temp:
            root = Path(temp)
            with self.assertRaises(FileNotFoundError):
                GEO["sf_dk"](None, root, rows)
            with self.assertRaises(FileNotFoundError):
                GEO["tokyo_dk"](None, root, meta)
            wrong = deepcopy(rows)
            wrong[0]["h"] += 1
            with self.assertRaisesRegex(ValueError, "高度不符"):
                GEO["sf_dk"](None, sf, wrong)
            raw = bytearray(gzip.decompress((sf / "dk.bin.gz").read_bytes()))
            struct.pack_into("<i", raw, 36, struct.unpack_from("<i", raw, 32)[0])
            (root / "dk.bin.gz").write_bytes(gzip.compress(raw, compresslevel=1))
            with self.assertRaisesRegex(ValueError, "瓦片索引"):
                GEO["sf_dk"](None, root, rows)
            raw = bytearray(gzip.decompress((tt / "dk_city.bin.gz").read_bytes()))
            struct.pack_into("<i", raw, 32 + 1024*1024*4 + 16, -1)
            (root / "dk_city.bin.gz").write_bytes(gzip.compress(raw, compresslevel=1))
            with self.assertRaisesRegex(ValueError, "承重列"):
                GEO["tokyo_dk"](GEO["Geometry"]("tokyo_tower", 0, {}), root, meta)
            meta["boss"]["ring"].pop()
            with self.assertRaisesRegex(ValueError, "环形楼"):
                GEO["tokyo_dk"](None, tt, meta)

    def test_tokyo_render_dilation_and_styles_do_not_change_geometry(self):
        # 着色器扩边和同层高材质只影响渲染；读取的实心栅格、承重与完整摘要均不应变化。
        data = GEO["source_paths"]()["tokyo_tower"]
        meta = GEO["metadata"](data)
        def build(root):
            geo = GEO["Geometry"]("tokyo_tower", 0, {})
            GEO["tokyo_dk"](geo, root, meta)
            return geo.encode()
        with TemporaryDirectory() as temp:
            raw = bytearray(gzip.decompress((data / "dk_city.bin.gz").read_bytes()))
            raw[32 + 2*1024*1024] ^= 1
            struct.pack_into("<i", raw, 32 + 4*1024*1024 + 8, 1)
            (Path(temp) / "dk_city.bin.gz").write_bytes(gzip.compress(raw, compresslevel=1))
            self.assertEqual(build(data), build(Path(temp)))

    def test_four_maps_repeat_and_match_actual_layers(self):
        # 用真正的四图源分别转换两次，验证每张图、每层、现役涩谷版本和整套压缩结果。
        sources = GEO["source_paths"]()
        refs = [sources[name].parent / "pack.json" for name in ("city", "tokyo_tower")]
        refs.extend([GEO["VERSION"]["SERVER"], GEO["VERSION"]["SERVER"].with_name("map_tokyo_tower.ts")])
        before = [(p.stat().st_mtime_ns, p.read_bytes()) for p in refs]
        files, entries = GEO["export_files"](sources)
        second, second_entries = GEO["export_files"](sources)
        self.assertEqual(files, second)
        self.assertEqual(entries, second_entries)
        self.assertEqual([(p.stat().st_mtime_ns, p.read_bytes()) for p in refs], before)
        self.assertEqual({e["mapId"]: e["wrap"] for e in entries},
                         {"city": 0, "nyc": 0, "sfgate": 0, "tokyo_tower": 0})

        results = {}
        for e in entries:
            packed = files[e["file"]]
            raw, header, body = decode(packed)
            results[e["mapId"]] = header, body
            self.assertEqual((len(raw), GEO["sha"](raw)), (e["rawBytes"], e["rawSha256"]))
            self.assertEqual((len(packed), GEO["sha"](packed)), (e["bytes"], e["sha256"]))
            self.assertEqual(header["unit"], "m")
            consumed = 0
            for section in header["sections"].values():
                self.assertEqual(section["offset"], consumed)
                if section.get("count", 1) == 0:
                    self.assertEqual(section["bytes"], 0)
                else:
                    self.assertGreater(section["bytes"], 0)
                consumed += section["bytes"]
            self.assertEqual(consumed, len(body))

        city, _ = results["city"]
        # 整图按海岸硬边验收，旧城的周期仅用于核烘焙底图，不能再充当房间版本。
        pack = json.loads((sources["city"].parent / "pack.json").read_bytes())
        self.assertEqual(city["sourceMapVersion"], pack["map_version"])
        self.assertEqual(city["coast"]["limit"], 2010)
        self.assertEqual(city["sections"]["coast_height"]["dimensions"], [2049, 2049])
        self.assertEqual(city["coverage"]["sites"], "MCH1")
        self.assertEqual(city["coverage"]["coast"], "CST1")
        self.assertEqual(city["sections"]["terrain_1m"]["dimensions"], [2048, 2048])
        self.assertEqual(city["sections"]["terrain_2m"]["dimensions"], [960, 960])
        for layer in ("dk_support_2m", "dig_piers", "elevated", "static_clearance_1m"):
            self.assertGreater(city["sections"][layer]["bytes"], 0)

        ny, body = results["nyc"]
        self.assertEqual(ny["sections"]["buildings"]["count"], 2124)
        self.assertEqual(ny["sections"]["parts"]["count"], 2142)
        self.assertEqual(ny["sections"]["static_boxes"]["count"], 44421)
        dk = ny["sections"]["footprint_1m"]
        self.assertEqual(body[dk["offset"]:dk["offset"] + dk["bytes"]],
                         gzip.decompress((sources["nyc"] / "dk.bin.gz").read_bytes())[24:24 + dk["bytes"]])

        sf, body = results["sfgate"]
        # 同源核对覆盖每种桥盒，不用旧地图的盒数或承重层数锁死后续合法变更。
        count = len(GEO["metadata"](sources["sfgate"])["buildings"])
        buildings, bridge, _, _ = GEO["read_sf_collision"](sources["sfgate"], count)
        self.assertEqual(sf["sections"]["buildings"]["buildings"], count)
        self.assertEqual(sf["sections"]["buildings"]["count"], len(buildings))
        self.assertEqual(sf["sections"]["bridge"]["parts"], dict(Counter(str(b[0]) for b in bridge)))
        self.assertEqual(sf["coverage"]["destruction"], "dk")
        support = sf["sections"]["dk_support_2m"]
        self.assertGreater(support["count"], 0)
        self.assertEqual(support["count"] * 12, support["bytes"])
        # 原点是负奇数，源瓦片的局部偶数列才是世界奇数米。逐格比较块池和列投影。
        source = gzip.decompress((sources["sfgate"] / "dk.bin.gz").read_bytes())
        ox, oz, _, _, _, _, nt, _ = struct.unpack_from("<8i", source)
        keys = sf["sections"]["dk_tile_keys"]
        self.assertEqual(keys["worldOrigin"], [ox, oz])
        self.assertEqual(body[keys["offset"]:keys["offset"]+keys["bytes"]], source[32:32+4*nt])
        table = sf["sections"]["dk_footprint_1m"]
        raw = source[32+4*nt:32+4*nt+8192*nt]
        self.assertEqual(body[table["offset"]:table["offset"]+table["bytes"]], raw)
        col = sf["sections"]["dk_columns_2m"]
        cells = GEO["native"]("H", raw)
        sampled = array("H")
        for j in range((1-oz) & 1, 64*nt, 2):
            sampled.extend(cells[j*64+((1-ox) & 1):(j+1)*64:2])
        self.assertEqual(body[col["offset"]:col["offset"]+col["bytes"]], GEO["little"](sampled))

        tokyo, body = results["tokyo_tower"]
        self.assertEqual(tokyo["coverage"]["buildingId"], "tokyo-dk-first-part")
        self.assertEqual(tokyo["sections"]["dk_support_2m"]["count"], 1604)
        # 单图发布仍采用原静态版本，合并升版必须另行同步双端。
        old = GEO["tokyo"](sources["tokyo_tower"])
        self.assertEqual(GEO["sha"](old.encode())[:16], "e0f3c7679711a34e")
        desc = tokyo["sections"]["dk_footprint_1m"]
        raster = body[desc["offset"]:desc["offset"] + desc["bytes"]]
        ring = GEO["metadata"](sources["tokyo_tower"])["boss"]["ring"]
        self.assertEqual(len(ring), 22)
        for i, row in enumerate(ring, 1):
            x, z = row["x0"] + 512, row["z0"] + 512
            self.assertEqual(struct.unpack_from("<H", raster, (z*1024+x)*2)[0], i)
        desc = tokyo["sections"]["dk_parts"]
        self.assertEqual(desc["count"], 436)
        owners = [r[-1] for r in struct.iter_unpack("<3fi", body[desc["offset"]:desc["offset"]+desc["bytes"]])]
        self.assertEqual(len(set(owners[1:])), 400)
        self.assertEqual(owners[1:23], list(range(1, 23)))
        actual = gzip.decompress((sources["tokyo_tower"] / "coll.bin.gz").read_bytes())
        layers = [tokyo["sections"][key] for key in ("footprint_1m", "slab_bottom_1m", "slab_top_1m")]
        self.assertEqual(b"".join(body[layer["offset"]:layer["offset"] + layer["bytes"]] for layer in layers), actual)


if __name__ == "__main__":
    unittest.main()
