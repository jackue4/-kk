"""复现两端共用旧版本、错档、点表及内嵌包装错。只写独立临时目录。"""
from pathlib import Path
import json
import runpy
import tempfile
import unittest
from unittest.mock import patch

SYNC = runpy.run_path(str(Path(__file__).with_name("check_map_sync.py")))


class MapSyncTests(unittest.TestCase):
    def test_both_old(self):
        # 客户端与服务端同时抄旧值不能放行。用真实生成器写隔离正样本，再逐项破坏。
        version = SYNC["CITY"]["VERSION"]
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            data = root / "data"
            pack = root / "pack.json"
            shared = root / "map_shibuya.ts"
            pack.write_bytes(b'{"id":"map_shibuya","version":"art","kind":"mixed"}\r\n')
            export = version["export"]
            with patch.dict(export.__globals__, map_info=lambda _: ("1234567890abcdef", 1920, "b"*16)):
                export(data, shared)
                export(data, shared, check=True)
                # 纯内容版本变化不能改变房间版本。
                pack.write_bytes(pack.read_bytes().replace(b'"art"', b'"texture"'))
                export(data, shared, check=True)
            before = pack.read_bytes(), shared.read_bytes()
            for digest, wrap in [("0123456789abcdef", 1920), ("1234567890abcdef", 0)]:
                with patch.dict(export.__globals__, map_info=lambda _: (digest, wrap, "b"*16)):
                    with self.assertRaisesRegex(ValueError, "过期"):
                        export(data, shared, check=True)
                self.assertEqual((pack.read_bytes(), shared.read_bytes()), before)

    def test_module(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "package.ts"
            same = SYNC["same_text"]
            with self.assertRaises(FileNotFoundError):
                same(path, "data")
            path.write_bytes(b"points\r\ngeometry\r\n")
            same(path, "points\ngeometry\n")
            for data in [b"points\ngeometry\r\n", b"points\r\n", b"points2\r\ngeometry\r\n"]:
                path.write_bytes(data)
                with self.assertRaisesRegex(ValueError, "正文"):
                    same(path, "points\ngeometry\n")
                self.assertEqual(path.read_bytes(), data)

    def test_west(self):
        # 无历史手机夹具也不能漏检 H-17。既测正文缺失，又让一份真实脚本的来源失配。
        module = (SYNC["SRC"] / "shared/maps/sfgate/package.ts").read_text("utf8")
        decode = SYNC["embedded_sf"]
        for name in ("obstacles", "deck"):
            digest, _, table = decode(module, name)
            self.assertEqual(len(digest), 64)
            with self.assertRaisesRegex(ValueError, "应恰有一份"):
                decode("", name)
            table["sha256"] = "0" * 64
            with self.assertRaisesRegex(ValueError, "摘要"):
                decode(f"export const {name} = {json.dumps(table)};", name)
        sf = SYNC["PACK"]["sf_body"]
        with self.assertRaisesRegex(ValueError, "脚本摘要"):
            sf(b'{"sources":{}}', deck=True)

    def test_rail_change(self):
        # 使用正式轨道提取器，改一处路线顶点或站点停留时间都必须失配，不能仅靠假字典测哈希。
        tools = runpy.run_path(str(Path(__file__).with_name("city_coast.py")))
        effective = runpy.run_path(str(Path(__file__).with_name("city_effective.py")))
        load, blocks = tools["inputs"], effective["blocks"]
        data = SYNC["CITY"]["VERSION"]["DATA"]
        digest = SYNC["CITY"]["VERSION"]["version_from_inputs"]
        current = digest(load(data, blocks))
        def change(root, name, keys):
            head, values = blocks(root, name, keys)
            if not keys:
                head["limit"] -= 1
            return head, values
        with self.assertRaisesRegex(ValueError, "海岸边界"):
            load(data, change)

        def changed_line(root, name, keys):
            import struct
            head, values = blocks(root, name, keys)
            if keys:
                key = "sky." + tools["train_parameters"]()["lines"][0][0]
                raw = values[key]
                values[key] = struct.pack("<f", struct.unpack_from("<f", raw)[0] + 0.5) + raw[4:]
            return head, values
        self.assertNotEqual(digest(load(data, changed_line)), current)
        params = tools["train_parameters"]()
        params["dwell"] += 1
        with patch.dict(load.__globals__, train_parameters=lambda: params):
            self.assertNotEqual(digest(load(data, blocks)), current)

    def test_snapshot(self):
        # 独立于开发目录的旧快照不可搭便车。只改贴图时仍应允许复用同份玩法几何。
        check = SYNC["check_snapshot"]
        check(SYNC["GAME"])
        read = Path.read_bytes
        target = SYNC["GAME"] / "content/map_shibuya/data/points.json"
        seen = []
        def stale(path):
            raw = read(path)
            if path == target:
                seen.append(path)
                if len(seen) == 2:
                    return raw + b" "
            return raw
        with patch.object(Path, "read_bytes", stale):
            with self.assertRaisesRegex(ValueError, "points.json"):
                check(SYNC["GAME"])

    def test_identity(self):
        # 补丁、顺序、轨道、场地和模式都应影响有效身份，文件的枚举顺序不影响。
        version = SYNC["CITY"]["VERSION"]["version_from_inputs"]
        fixture = {"mode": b"coast", "order": b"ce,co,mc,hr,cu", "track": b"118", "sites": b"1"}
        current = version(fixture)
        self.assertEqual(current, version(dict(reversed(fixture.items()))))
        for key, value in {"mode": b"wrap", "order": b"ce,co,hr,mc,cu", "track": b"119", "sites": b"2"}.items():
            self.assertNotEqual(current, version({**fixture, key: value}))


if __name__ == "__main__":
    unittest.main()
