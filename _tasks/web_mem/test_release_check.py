"""用临时导出样本验收发布门禁。
用法：python -I _tasks/web_mem/test_release_check.py
PF-61 起另覆盖内容包门禁的 4 类违规（主包混入 content/、清单缺文件或哈希不符、文件数 / 条目数超限、
主包 preload / 场景直接引用 content/），以及 export_content.py 的内容包导出（--packer python，不需要 Godot）。
"""
import hashlib
import json
import runpy
import struct
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.dont_write_bytecode = True  # 不在 _tasks 里留 __pycache__

SCRIPTS = Path(__file__).resolve().parent
CONTENT_PACK = SCRIPTS.parent / "content_pack"
UNPATCHED = b"getAudioBuffer(){return this._duplicateAudioBuffer()}"
PATCHED = b"getAudioBuffer(){return this._audioBuffer}"
GATE = runpy.run_path(str(SCRIPTS / "web_release_check.py"))
PCK_WRITER = runpy.run_path(str(CONTENT_PACK / "make_test_pck.py"))["write_pck"]


def write_pck(path, names, payload_size=0, flags=2):
    # 构造 Godot 4.7 的目录表即可验证扫描，预留数据区用于测试包体阈值。
    directory = 104 + payload_size
    with path.open("wb") as f:
        f.write(struct.pack("<4s5I2Q", b"GDPC", 4, 4, 7, 2, flags, 104, directory))
        f.seek(directory)
        f.write(struct.pack("<I", len(names)))
        for name in names:
            encoded = name.encode("utf-8")
            encoded += b"\0" * (-len(encoded) % 4)
            f.write(struct.pack("<I", len(encoded)))
            f.write(encoded)
            f.write(bytes(36))


def run_py(script, *args):
    # 子进程也在 -I 下运行，覆盖发布人员执行的入口及真实返回码。
    return subprocess.run(
        [sys.executable, "-I", "-X", "utf8", str(script), *map(str, args)],
        capture_output=True,
        encoding="utf-8",
    )


def make_project(root):
    root.mkdir(parents=True, exist_ok=True)
    (root / "project.godot").write_text("config_version=5\n", encoding="utf-8")
    return root


def write(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    if isinstance(data, str):
        data = data.encode("utf-8")
    path.write_bytes(data)
    return path


class ReleaseCheckTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.export = Path(temp.name) / "export"
        self.export.mkdir()
        # 源码扫描指向一个空工程，避免单测去扫真实工程
        self.project = make_project(Path(temp.name) / "proj")
        self.js = self.export / "index.js"
        self.js.write_bytes(PATCHED)
        self.pck = self.export / "index.pck"
        write_pck(self.pck, ["maps/地图/map.json", "assets/preview/example.png.import"])

    def run_script(self, script, *args):
        return run_py(SCRIPTS / script, *args)

    def release_check(self, *args):
        return self.run_script("web_release_check.py", self.export, "--project", self.project, *args)

    def test_audio_patch_exit_codes(self):
        for source, status, message in (
            (PATCHED, 0, "已打补丁"),
            (UNPATCHED, 1, "没打"),
            (b"getAudioBuffer(){return other()}", 2, "认不出（引擎版本变了？）"),
            (PATCHED + UNPATCHED, 1, "没打"),
        ):
            with self.subTest(status=status, source=source):
                self.js.write_bytes(source)
                single = self.run_script("patch_index_js.py", self.js, "--check")
                self.assertEqual(single.returncode, status, single.stderr)
                self.assertEqual(single.stdout.strip(), message)
                self.assertEqual(self.js.read_bytes(), source)
                release = self.release_check("--allow-growth")
                self.assertEqual(release.returncode, int(status != 0), release.stdout + release.stderr)
                self.assertIn(message, release.stdout)
                self.assertIn("通过 PCK 地图资源", release.stdout)
                self.assertIn("跳过 PCK 增长检查", release.stdout)
                self.assertIn("通过 主包内容隔离", release.stdout)
                self.assertIn("跳过 内容清单", release.stdout)

    def test_patch_writes_once_and_preserves_line_endings(self):
        # 整包导出仍然靠原有打补丁入口，覆盖重复运行和源文件换行保留。
        source = UNPATCHED + b"\r\nfirst.getAudioBuffer()\r\nsecond.getAudioBuffer()\r\n"
        self.js.write_bytes(source)
        result = self.run_script("patch_index_js.py", self.js)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("打好了", result.stdout)
        written = source.replace(UNPATCHED, PATCHED)
        self.assertEqual(self.js.read_bytes(), written)
        result = self.run_script("patch_index_js.py", self.js)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.strip(), "已经打过了")
        self.assertEqual(self.js.read_bytes(), written)

    def test_growth_threshold_in_bytes(self):
        write_pck(self.pck, ["project.binary"], payload_size=5_000_000)
        size = self.pck.stat().st_size
        for growth, status in ((4_999_999, 0), (5_000_000, 1), (5_000_001, 1)):
            with self.subTest(growth=growth):
                result = self.release_check("--prev-pck", size - growth)
                self.assertEqual(result.returncode, status, result.stdout + result.stderr)
                self.assertIn(f"{growth:+,} 字节", result.stdout)
                if status:
                    self.assertIn("需在发布记录说明原因", result.stdout)

    def test_previous_pack_path_and_growth_override(self):
        previous = self.export / "上次.pck"
        write_pck(previous, ["project.binary"])
        write_pck(self.pck, ["project.binary"], payload_size=5_000_000)
        result = self.release_check("--prev-pck", previous, "--allow-growth")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("已用 --allow-growth 放行", result.stdout)
        self.assertIn("需在发布记录说明原因", result.stdout)

    def test_bundled_map_assets_fail(self):
        paths = ["maps/地图/regions/r_0_0.bin", "res://maps/地图/preview/overview.png.import", "maps/地图/preview.png"]
        write_pck(self.pck, paths)
        result = self.release_check("--allow-growth")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("失败 PCK 地图资源：发现 3 个", result.stdout)
        for path in paths:
            self.assertIn(path, result.stdout)

    def test_moved_map_data_in_main_pck_fails(self):
        # content/ 另有主包隔离检查，同名子目录和相近目录名不能被这条误伤。
        moved = ["assets/nyc/meta.json", "res://assets/sfgate/props_atlas.bin", "assets/tokyo_tower/coll.bin.gz"]
        write_pck(self.pck, moved + ["assets/nyc_icons/a.bin", "assets/city/nyc/a.bin"])
        result = self.release_check("--allow-growth")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("失败 PCK 地图资源：发现 3 个", result.stdout)
        for path in moved:
            self.assertIn(path, result.stdout)
        for path in ("content/map_nyc/data/meta.json", "content/map_sfgate/data/props.json"):
            self.assertFalse(GATE["is_external_map_asset"](path))

    def test_unreadable_file_table_is_skipped(self):
        self.pck.write_bytes(b"fake pck")
        result = self.release_check()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("跳过 PCK 地图资源：无法读取文件表", result.stdout)
        self.assertIn("跳过 主包内容隔离：无法读取文件表", result.stdout)

        write_pck(self.pck, ["project.binary"], flags=3)
        result = self.release_check()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("PCK 文件表已加密", result.stdout)

    def test_missing_current_or_previous_pack_fails(self):
        result = self.release_check("--prev-pck", self.export / "missing.pck")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("失败 PCK 大小", result.stdout)
        self.assertIn("通过 PCK 地图资源", result.stdout)

        self.pck.unlink()
        result = self.release_check()
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("失败 PCK 大小", result.stdout)
        self.assertIn("跳过 PCK 地图资源：主包不可用", result.stdout)


# ======================================================================
# PF-61 内容包门禁
# ======================================================================

PNG = b"\x89PNG\r\n\x1a\n fake texture source"
TEX_RES = "res://content/common_t/textures/t.png"
TEX_BASE = "t.png-" + hashlib.md5(TEX_RES.encode("utf-8")).hexdigest()
TEX_IMPORT = f"""[remap]

importer="texture"
type="CompressedTexture2D"
uid="uid://b1pf61test"
path="res://.godot/imported/{TEX_BASE}.ctex"
metadata={{
"vram_texture": false
}}

[deps]

source_file="{TEX_RES}"
dest_files=["res://.godot/imported/{TEX_BASE}.ctex"]

[params]

compress/mode=0
"""


class ContentGateTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.tmp = Path(temp.name)
        self.export = self.tmp / "export"
        self.export.mkdir()
        write(self.export / "index.js", PATCHED)
        self.pck = self.export / "index.pck"
        write_pck(self.pck, ["project.binary", "scripts/main.gd.remap", "assets/ui/icon.png.import"])
        self.project = make_project(self.tmp / "proj")
        self.pack_dir = self.project / "content" / "common_t"
        write(self.pack_dir / "pack.json", json.dumps({
            "id": "common_t", "version": "dev", "kind": "mixed", "deps": [],
            "required": ["data/a.json", "materials/*"], "warmup": ["materials/a.tres"], "owner": "PF-61 单测",
        }))
        write(self.pack_dir / "materials" / "a.tres", '[gd_resource type="StandardMaterial3D" format=3]\n')
        write(self.pack_dir / "data" / "a.json", '{"hello": "内容包"}')
        write(self.pack_dir / "data" / "b.bin", bytes(range(256)) * 4)
        write(self.pack_dir / "textures" / "t.png", PNG)
        write(self.pack_dir / "textures" / "t.png.import", TEX_IMPORT)
        write(self.project / ".godot" / "imported" / f"{TEX_BASE}.ctex", b"GST2 imported texture bytes")
        write(self.project / ".godot" / "imported" / f"{TEX_BASE}.md5",
              f'source_md5="{hashlib.md5(PNG).hexdigest()}"\ndest_md5="0"\n')
        # 主包里合规的写法：ensure 之后 load / load_res，注释里提到 preload 不算
        write(self.project / "scripts" / "ok.gd",
              'extends Node\n# 不要 preload("res://content/common_t/materials/a.tres")\n'
              'func _go() -> void:\n\tvar m = load("res://content/common_t/materials/a.tres")  # preload("res://content/x")\n'
              '\tvar s := "# preload(\\"res://content/x\\")"\n')

    def gate(self, *args):
        return run_py(SCRIPTS / "web_release_check.py", self.export, "--project", self.project, *args)

    def source_check(self):
        return run_py(SCRIPTS / "web_release_check.py", "--source-only", "--project", self.project)

    def export_content(self, *args):
        return run_py(CONTENT_PACK / "export_content.py", "--out", self.export, "--project", self.project,
                      "--skip-main", "--packer", "python", "--no-check", *args)

    def manifest(self):
        return json.loads((self.export / "content_manifest.json").read_text(encoding="utf-8"))

    def exported(self):
        result = self.export_content()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        entry = self.manifest()["packs"]["common_t"]
        return entry, self.export / "content" / "common_t" / entry["version"]

    # ---- 导出脚本 ----

    def test_export_layout_and_manifest(self):
        entry, base = self.exported()
        manifest = self.manifest()
        self.assertEqual(manifest["format"], 1)
        self.assertEqual(manifest["root"], "content/")
        self.assertEqual(entry["id"], "common_t")
        self.assertEqual(entry["kind"], "mixed")
        self.assertEqual(entry["deps"], [])
        self.assertEqual(entry["map_version"], "")
        self.assertRegex(entry["version"], r"^[0-9a-f]{16}$")
        files = {f["path"]: f for f in entry["files"]}
        self.assertEqual(set(files), {"common_t.pck", "data/a.json", "data/b.bin"})
        self.assertEqual(files["common_t.pck"]["load"], "required")
        self.assertEqual(files["data/a.json"]["load"], "required")
        self.assertEqual(files["data/b.bin"]["load"], "stream")
        for rel, item in files.items():
            self.assertEqual((base / rel).stat().st_size, item["bytes"])
            self.assertEqual(GATE["file_sha256"](base / rel), item["sha256"])
        self.assertEqual((base / "data" / "b.bin").read_bytes(), (self.pack_dir / "data" / "b.bin").read_bytes())
        self.assertEqual(GATE["content_version"](entry["files"]), entry["version"])
        self.assertFalse((self.export / "content" / "common_t" / ".staging").exists())
        # pck 里：pack.json、免导入的 .tres、贴图的 .import 和导入产物；没有 data/、没有贴图源文件
        stats = runpy.run_path(str(CONTENT_PACK / "pck_stats.py"))
        pack = stats["read_pck"](str(base / "common_t.pck"))
        names = {e["path"] for e in pack["ents"]}
        pack["f"].close()
        self.assertEqual(names, {
            "content/common_t/pack.json", "content/common_t/materials/a.tres",
            "content/common_t/textures/t.png.import", f".godot/imported/{TEX_BASE}.ctex",
        })
        # 再导一次：内容没变，版本不变（地址可长期缓存）
        again, _ = self.exported()
        self.assertEqual(again["version"], entry["version"])
        # 门禁整体通过
        result = self.gate("--require-content")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("通过 内容清单：1 个包", result.stdout)
        self.assertIn("通过 内容包上限", result.stdout)
        self.assertIn("通过 主包引用 content/", result.stdout)

    def test_export_refuses_stale_or_missing_import(self):
        write(self.pack_dir / "textures" / "t.png", PNG + b" changed")
        result = self.export_content()
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("导入产物过期", result.stdout)
        write(self.pack_dir / "textures" / "t.png", PNG)
        (self.project / ".godot" / "imported" / f"{TEX_BASE}.ctex").unlink()
        result = self.export_content()
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("缺导入产物", result.stdout)
        self.assertFalse((self.export / "content_manifest.json").exists())

    # ---- 1. 主包混进 content/ ----

    def test_main_pck_with_content_fails(self):
        write_pck(self.pck, ["project.binary", "content/common_t/pack.json", "res://content/common_t/materials/a.tres"])
        result = self.gate("--no-source-scan")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("失败 主包内容隔离：index.pck 里有 2 项来自 content/", result.stdout)
        # 导入产物经包内 .import 映射回 content/ 下的源文件
        remap = f'[remap]\nimporter="texture"\npath="res://.godot/imported/{TEX_BASE}.ctex"\n'.encode("utf-8")
        PCK_WRITER(self.pck, [
            ("project.binary", b"x"),
            ("content/common_t/textures/t.png.import", remap),
            (f".godot/imported/{TEX_BASE}.ctex", b"tex"),
        ])
        result = self.gate("--no-source-scan")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("2 项来自 content/", result.stdout)
        self.assertIn(f".godot/imported/{TEX_BASE}.ctex（源 content/common_t/textures/t.png）", result.stdout)

    # ---- 2. 清单缺文件或哈希不符 ----

    def test_manifest_missing_file_or_bad_hash_fails(self):
        entry, base = self.exported()
        self.assertEqual(self.gate("--require-content").returncode, 0)
        original = (base / "data" / "a.json").read_bytes()
        # 同长度改一个字节：字节数对得上，SHA-256 对不上
        write(base / "data" / "a.json", original[:-1] + b"]")
        result = self.gate("--require-content")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("失败 内容清单", result.stdout)
        self.assertIn("common_t/data/a.json：SHA-256 不符", result.stdout)
        # 长度变了：字节数不符
        write(base / "data" / "a.json", original + b" ")
        result = self.gate("--content-only", "--require-content")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("字节数不符", result.stdout)
        # 文件没了
        (base / "data" / "a.json").unlink()
        result = self.gate("--content-only")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("common_t：缺文件 data/a.json", result.stdout)
        # 文件都对，但清单里的 version 被手改
        write(base / "data" / "a.json", original)
        manifest = self.manifest()
        manifest["packs"]["common_t"]["version"] = "0" * 16
        (self.export / "content_manifest.json").write_text(json.dumps(manifest), encoding="utf-8")
        result = self.gate("--content-only")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("缺文件", result.stdout)  # 版本目录对不上，文件按新地址找不到
        # 没有清单：缺省跳过，--require-content 判失败
        (self.export / "content_manifest.json").unlink()
        self.assertIn("跳过 内容清单", self.gate().stdout)
        result = self.gate("--require-content")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("失败 内容清单：导出目录没有 content_manifest.json", result.stdout)

    def test_manifest_version_and_deps_rules(self):
        entry, _ = self.exported()
        manifest = self.manifest()
        pack = manifest["packs"]["common_t"]
        pack["deps"] = ["map_other"]
        (self.export / "content_manifest.json").write_text(json.dumps(manifest), encoding="utf-8")
        result = self.gate("--content-only")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("依赖的内容包 map_other 不在清单里", result.stdout)
        self.assertIn("依赖 map_other 违反依赖方向", result.stdout)

    # ---- 3. 文件数 / 条目数超限 ----

    def make_data_pack(self, pid, count, root=None):
        files = []
        stage = (root or self.export / "content") / pid / "tmp"
        for i in range(count):
            rel = f"data/r_{i:04d}.bin"
            path = write(stage / rel, i.to_bytes(4, "little"))
            files.append({"path": rel, "bytes": path.stat().st_size, "sha256": GATE["file_sha256"](path),
                          "load": "stream"})
        version = GATE["content_version"](files)
        stage.rename(stage.parent / version)
        return {"id": pid, "kind": "data", "version": version, "map_version": "", "deps": [], "files": files}

    def write_manifest(self, packs):
        (self.export / "content_manifest.json").write_text(
            json.dumps({"format": 1, "root": "content/", "packs": {p["id"]: p for p in packs}}), encoding="utf-8")

    def test_pack_file_count_and_zip_entries_fail(self):
        self.write_manifest([self.make_data_pack("map_ok", 200), self.make_data_pack("map_big", 201)])
        result = self.gate("--content-only")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("通过 内容清单：2 个包", result.stdout)
        self.assertIn("失败 内容包上限", result.stdout)
        self.assertIn("map_big：201 个文件，超过单包上限 200", result.stdout)
        self.assertNotIn("map_ok：", result.stdout)
        # 平台 ZIP 条目：content/ 下已有约 400 项；再放 1400 个文件，越过 1800 的余量线
        junk = self.export / "content" / "junk"
        for i in range(1400):
            write(junk / f"f{i}.txt", b"")
        self.write_manifest([self.make_data_pack("map_ok2", 3)])
        result = self.gate("--content-only")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("接近 2000 上限", result.stdout)
        # 内容包放 CDN 时 content/ 不进平台 ZIP，不计条目
        result = self.gate("--content-only", "--content-on-cdn")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("content/ 放 CDN，不计入", result.stdout)

    def test_pck_over_art_limit_fails(self):
        stage = self.export / "content" / "map_huge" / "tmp"
        pck = stage / "map_huge.pck"
        pck.parent.mkdir(parents=True)
        with pck.open("wb") as f:
            f.truncate(GATE["PCK_ART_LIMIT"] + 1)
        files = [{"path": "map_huge.pck", "bytes": pck.stat().st_size, "sha256": GATE["file_sha256"](pck),
                  "load": "required"}]
        version = GATE["content_version"](files)
        stage.rename(stage.parent / version)
        self.write_manifest([{"id": "map_huge", "kind": "pck", "version": version, "map_version": "m1",
                              "deps": [], "files": files}])
        result = self.gate("--content-only")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("超过单包美术上限 16 MiB", result.stdout)

    def test_source_pack_file_count_fails(self):
        for i in range(200):
            write(self.pack_dir / "data" / "many" / f"c{i}.bin", b"x")
        result = self.source_check()
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("超过单包上限 200", result.stdout)
        result = self.export_content()
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("源码检查没通过", result.stdout)

    # ---- 4. 主包 preload / 场景直接引用 content/ ----

    def test_moved_map_sources_fail(self):
        good = {
            "scripts/ok.gd": '## 原来在 assets/nyc/\nvar a := "res://content/map_nyc/data/a"  # res://assets/sfgate/\n'
                             'var b := "res://assets/nyc_icons/a.png"\nvar c := "res://shaders/sfgate/a.gdshader"\n',
            "shaders/ok.gdshader": 'shader_type spatial;\n// assets/nyc/*_cls.bin.gz\n/* assets/sfgate/\n assets/nyc/ */\n',
            "_tasks/nyc/ok.py": '"""旧目录是 assets/nyc/。"""\nimport os\n# os.path.join("assets", "nyc")\n'
                                'def f():\n    """assets/sfgate/"""\n    return os.path.join("content", "map_nyc", "data")\n',
            "_tasks/backup_1/old.gd": 'const D := "res://assets/nyc/"\n',
            "docs/a.md": "assets/nyc/meta.json\n",
        }
        for name, text in good.items():
            write(self.project / name, text)
        result = self.source_check()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("通过 三图旧目录", result.stdout)
        bad = {
            "scripts/bad.gd": ('## 说明 assets/nyc/\n\nconst D := "res://assets/nyc/"\n', 3),
            "shaders/bad.gdshader": ('// 说明\nuniform sampler2D t;\n#include "res://assets/sfgate/a.gdshaderinc"\n', 3),
            "_tasks/sfgate/bake.py": ('"""说明。"""\nimport os\nOUT = os.path.join(ROOT, "assets", "sfgate")\n', 3),
            "_tasks/tokyo_tower/bake.py": ('OUT = os.path.join(\n    ROOT, "assets",\n    "tokyo_tower")\n', 2),
            "_tasks/nyc/paths.py": ('A = GAME / "assets" / "nyc"\n', 1),
            "_tasks/nyc/whole.py": ('A = GAME / "assets/nyc"\n', 1),
            "export_presets.cfg": ('[preset.0]\ninclude_filter="assets/academy/*.bin,assets/nyc/*.bin"\n', 2),
        }
        for name, (text, _) in bad.items():
            # 仓库里两种换行都有，行号不能受影响。
            write(self.project / name, text.replace("\n", "\r\n") if name.endswith("bad.gd") else text)
        write(self.project / "assets" / "sfgate" / "props.json", "{}")
        result = self.source_check()
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn(f"1 个回流文件、{len(bad)} 处旧路径", result.stdout)
        self.assertIn("assets/sfgate/props.json 应在 content/map_sfgate/data/", result.stdout)
        for name, (_, number) in bad.items():
            self.assertIn(f"  {name}:{number} ", result.stdout)
        for name in good:
            self.assertNotIn(f"  {name}:", result.stdout)

    def test_main_preload_and_scene_refs_fail(self):
        result = self.source_check()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("通过 主包引用 content/", result.stdout)
        write(self.project / "scripts" / "bad.gd",
              'extends Node\nconst MAT := preload("res://content/common_t/materials/a.tres")\n')
        write(self.project / "scripts" / "bad_extends.gd", 'extends "res://content/common_t/scenes/base.tscn"\n')
        write(self.project / "scenes" / "bad.tscn",
              '[gd_scene format=3]\n\n[ext_resource type="Material" uid="uid://x" '
              'path="res://content/common_t/materials/a.tres" id="1"]\n\n[node name="N" type="Node3D"]\n')
        write(self.project / "shaders" / "bad.gdshader",
              'shader_type spatial;\n#include "res://content/common_t/shaders/inc.gdshaderinc"\n')
        # 不扫：_tasks/、带 .gdignore 的目录、content/ 自身
        write(self.project / "_tasks" / "probe.gd", 'var x = preload("res://content/common_t/materials/a.tres")\n')
        write(self.project / "ignored" / ".gdignore", "")
        write(self.project / "ignored" / "x.gd", 'var x = preload("res://content/common_t/materials/a.tres")\n')
        write(self.pack_dir / "scenes" / "level.tscn",
              '[gd_scene format=3]\n[ext_resource type="Material" path="res://content/common_t/materials/a.tres" id="1"]\n')
        result = self.source_check()
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("失败 主包引用 content/：4 处", result.stdout)
        self.assertIn("scripts/bad.gd:2 [preload]", result.stdout)
        self.assertIn("scripts/bad_extends.gd:1 [extends]", result.stdout)
        self.assertIn("scenes/bad.tscn:3 [ext_resource]", result.stdout)
        self.assertIn("shaders/bad.gdshader:2 [#include]", result.stdout)
        self.assertNotIn("ok.gd", result.stdout)
        self.assertNotIn("probe.gd", result.stdout)
        self.assertNotIn("ignored/", result.stdout)
        self.assertNotIn("level.tscn", result.stdout)
        # 整体门禁同样拦下；导出脚本拒绝导出
        result = self.gate("--content-only")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("失败 主包引用 content/", result.stdout)
        result = self.export_content()
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("直接引用 content/", result.stdout)

    # ---- 源目录规则（方案 3.2 节「开发时的检查」） ----

    def test_source_pack_rules(self):
        write(self.project / "content" / "map_b" / "pack.json", json.dumps({"id": "map_b"}))
        write(self.project / "content" / "map_a" / "pack.json", json.dumps({"id": "map_a", "deps": ["map_b"]}))
        write(self.project / "content" / "map_a" / "scenes" / "logic.gd", "extends Node\n")
        write(self.project / "content" / "map_a" / "loose.tres", "[gd_resource format=3]\n")
        write(self.project / "content" / "common_c1" / "pack.json", json.dumps({"id": "common_c1", "deps": ["common_c2"]}))
        write(self.project / "content" / "common_c2" / "pack.json", json.dumps({"id": "common_c2", "deps": ["common_c1"]}))
        write(self.project / "content" / "Bad-Name" / "pack.json", json.dumps({"id": "Bad-Name"}))
        result = self.source_check()
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("content/map_a：依赖 map_b 违反依赖方向", result.stdout)
        self.assertIn("scenes/logic.gd 是脚本，脚本不进内容包", result.stdout)
        self.assertIn("loose.tres 不在固定子目录", result.stdout)
        self.assertIn("内容包依赖成环：common_c1, common_c2", result.stdout)
        self.assertIn("content/Bad-Name：包名不合法", result.stdout)


if __name__ == "__main__":
    unittest.main(verbosity=2)
