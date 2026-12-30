"""PF-56a 轻量回归。只改真实输入的临时副本，不运行整图烘焙或游戏引擎。"""

import gzip
import json
from pathlib import Path
import runpy
import shutil
import tempfile
import unittest
from unittest.mock import Mock, patch

api = runpy.run_path(str(Path(__file__).with_name("map_version.py")))
export = api["export"]
source = api["DATA"]


class MapVersionTest(unittest.TestCase):
    def setUp(self):
        # 各例隔离，保留实际二进制布局，避免手工夹具与烘焙器一起写错字段位置。
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.data = Path(temp.name) / "data"
        self.data.mkdir()
        # 差量依赖完整的变换输入，测试副本也必须保留这些文件才能检出单层失配。
        for name in runpy.run_path(str(Path(__file__).with_name("city_effective.py")))["FILES"]:
            shutil.copyfile(source / name, self.data / name)
        self.server = self.data.parent / "map_shibuya.ts"
        self.pack = self.data.parent / "pack.json"
        shutil.copyfile(source.parent / "pack.json", self.pack)
        shutil.copyfile(api["SERVER"], self.server)
        # 运行声明是否过期由 test_current_and_content_manifest 独立拦截。其余用例只对照最新隔离几何。
        self.version = json.loads(self.pack.read_bytes())["map_version"]
        if self._testMethodName != "test_current_and_content_manifest":
            export(self.data, self.server)
            self.version = json.loads(self.pack.read_bytes())["map_version"]

    def test_current_and_content_manifest(self):
        self.assertIn("check=OK", export(source, api["SERVER"], check=True))
        self.assertIn("updated=0", export(self.data, self.server))
        self.assertRegex(self.version, r"^[0-9a-f]{16}$")
        # 只调用内容打包共用的源清单扫描，不启动导出或重写正式内容。
        gate = runpy.run_path(str(api["GAME"] / "_tasks/web_mem/web_release_check.py"))
        packs, errors, _ = gate["scan_content"](api["GAME"])
        self.assertFalse(errors)
        self.assertEqual(packs["map_shibuya"]["map_version"], self.version)

    def test_mixed_assets_keep_geometry_version_and_identity_checks(self):
        # 增加专属纹理时可从 data 变为 mixed，不应把 PCK 的美术变更当成几何变更。
        desc = json.loads(self.pack.read_bytes())
        desc["kind"] = "mixed"
        self.pack.write_bytes(json.dumps(desc).encode("utf-8"))
        self.assertIn("check=OK", export(self.data, self.server, check=True))
        desc["id"] = "map_other"
        self.pack.write_bytes(json.dumps(desc).encode("utf-8"))
        with self.assertRaisesRegex(ValueError, "身份不符"):
            export(self.data, self.server)
        desc["id"] = "map_shibuya"
        self.pack.write_bytes(json.dumps(desc).encode("utf-8"))
        (self.data / "bldg.bin").write_bytes(b"")
        with self.assertRaisesRegex(ValueError, "楼表数量不符"):
            export(self.data, self.server)

    def test_numeric_metadata_is_canonical(self):
        # 按值序列化元数据，原始排版和键序不能影响版本，异常浮点不能静默入库。
        meta = json.loads((self.data / "meta.json").read_bytes())
        canonical = api["metadata"](meta)
        self.assertEqual(api["metadata"](dict(reversed(list(meta.items())))), canonical)
        meta["props"]["elevated"][0][0] = float("nan")
        with self.assertRaises(ValueError):
            api["metadata"](meta)

    def test_real_geometry_invalidates_both_outputs(self):
        path = self.data / "bldg.bin"
        table = bytearray(path.read_bytes())
        table[4 + 32 + 4] ^= 1  # 只改第一栋楼的顶高最低有效位，旧版本也必须过期。
        path.write_bytes(table)
        before = self.pack.read_bytes(), self.server.read_bytes()
        # 基底失配必须先重导差量，普通发布命令也不得把旧墙线配给新楼表。
        for check in (True, False):
            with self.assertRaisesRegex(ValueError, "基底过期 楼表"):
                export(self.data, self.server, check=check)
            self.assertEqual(before, (self.pack.read_bytes(), self.server.read_bytes()))

    def test_effective_patch_must_match_inputs(self):
        # 即使声明没变，MC/HR 任一层换过，构建也应指出过期文件且不写回。
        for name in ("hero.bin", "machi.bin", "coast.bin", "cu_sites.bin"):
            path = self.data / name
            body = path.read_bytes()
            path.write_bytes(body[:-1])
            with self.assertRaisesRegex(ValueError, "来源过期 " + name):
                export(self.data, self.server, check=True)
            path.write_bytes(body)

    def test_art_does_not_invalidate_geometry(self):
        path = self.data / "bldg.bin"
        table = bytearray(path.read_bytes())
        table[4 + 32 + 13] ^= 1  # 更改外墙颜色，不应让同图玩家无法切图。
        path.write_bytes(table)
        self.assertIn("check=OK", export(self.data, self.server, check=True))

    def test_grid_uses_clearance_and_checks_dig_source(self):
        grid = api["GRID"]
        path = self.data / "grid_layers.bin"
        raw = path.read_bytes()
        start = grid.size
        blocks = []
        for size in grid.unpack_from(raw)[1:]:
            blocks.append(raw[start:start + size])
            start += size

        def change(layer, offset):
            entry = bytearray(gzip.decompress(blocks[layer]))
            entry[offset] ^= 1
            blocks[layer] = gzip.compress(entry, compresslevel=1, mtime=0)
            path.write_bytes(grid.pack(b"CSG2", *map(len, blocks)) + b"".join(blocks))

        # MC 会覆盖地类和离楼距离，两个通道的旧基底都必须先拦住。
        for channel in (0, 2):
            change(2, channel)
            with self.assertRaisesRegex(ValueError, "基底过期 地表"):
                api["map_info"](self.data)
            change(2, channel)
        change(0, 0)
        with self.assertRaisesRegex(ValueError, "来源不一致"):
            export(self.data, self.server)

    def test_inconsistent_metadata_and_stale_server(self):
        self.server.write_bytes(b"")
        with self.assertRaisesRegex(ValueError, "map_shibuya.ts"):
            export(self.data, self.server, check=True)
        compact = self.data / "meta_props_compact.json"
        meta = json.loads(compact.read_bytes())
        meta["props"]["elevated"][0][0] += 1
        compact.write_bytes(json.dumps(meta).encode("utf-8"))
        with self.assertRaisesRegex(ValueError, "精简元数据"):
            export(self.data, self.server)
        self.assertEqual(self.server.read_bytes(), b"")

    def test_bake_only_publishes_official_directory(self):
        hook = api["after_bake"]
        # 用替身检查路径判断，防止自检把临时版本发布到真实工程。
        publish = Mock(return_value="")
        with patch.dict(hook.__globals__, {"export": publish}):
            hook(self.data)
            publish.assert_not_called()
            hook(source)
            publish.assert_called_once_with(source, api["SERVER"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
