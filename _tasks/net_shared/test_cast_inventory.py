import contextlib
import io
import json
from pathlib import Path
import re
import tempfile
import unittest

from cast_inventory import InventoryError, build_index, main


VERSION = "0123456789abcdef"
KIT = "scripts/heroes/kit_jade.gd"
SHARED = "scripts/kit_base.gd"


def _bytes(value: dict) -> bytes:
    return json.dumps(value, ensure_ascii=False).encode("utf-8")


def _fixture() -> tuple[dict, dict]:
    version = {"schemaVersion": 2, "dataVersion": VERSION}
    owner = "hero:jade"
    base = {"owner": owner, "slot": 0, "key": "E", "name": "拂云", "form": "base", "source": "scripts/hero_defs.gd"}
    skills = {
        "hero:jade:0": base,
        "hero:jade:0:awake": {**base, "name": "拂云觉醒", "form": "awake"},
        "hero:jade:1": {**base, "slot": 1, "key": "Z", "name": "踏云"},
        "hero:jade:2": {**base, "slot": 2, "key": "Q", "name": "翻云"},
        "fajue:spell:beam": {"owner": "fajue:spell", "slot": 0, "key": "beam", "name": "曜光",
                             "form": "base", "source": "scripts/fajue/fj_defs.gd"},
    }
    ref = {"file": KIT, "function": "", "kind": "constant", "line": 6,
           "owner": owner, "scope": "slot_candidate", "skillIds": ["hero:jade:1"], "symbol": "Z_REACH"}
    rows = [
        {**ref, "file": SHARED, "line": 2, "owner": "shared", "scope": "kit", "skillIds": [], "symbol": "ALL"},
        {**ref, "line": 8, "skillIds": ["hero:jade:0", "hero:jade:0:awake"], "symbol": "E_REACH"},
        {**ref, "line": 4, "scope": "kit", "skillIds": [], "symbol": "COOLDOWN"},
        ref,
    ]
    return {**version, "rows": skills}, {**version, "rows": rows, "scannedFiles": {KIT: 3, SHARED: 1}}


class CastInventoryTest(unittest.TestCase):
    def test_preserves_catalog_and_sources_by_scope(self):
        catalog, inventory = _fixture()
        report = build_index(_bytes(catalog), _bytes(inventory))
        # 同一按键的两种形态保留一份原始记录，整套和全局常量不下发为技能专属证据。
        self.assertEqual(report["dataVersion"], VERSION)
        self.assertEqual(set(report["skills"]), set(catalog["rows"]))
        self.assertEqual(report["references"], sorted(inventory["rows"], key=lambda row: (row["file"], row["line"])))
        self.assertEqual(report["sharedRefs"], [3])
        self.assertEqual(report["kitRefsByOwner"], {"hero:jade": [0]})
        for skill_id, original in catalog["rows"].items():
            self.assertEqual({k: report["skills"][skill_id][k] for k in original}, original)
        self.assertEqual(report["skills"]["hero:jade:1"]["skillCandidateRefs"], [1])
        self.assertEqual(report["skills"]["hero:jade:1"]["candidateStatus"], "skill_candidate")
        self.assertEqual(report["skills"]["hero:jade:0"]["ambiguousCandidateRefs"], [2])
        self.assertEqual(report["skills"]["hero:jade:0:awake"]["ambiguousCandidateRefs"], [2])
        self.assertEqual(report["gaps"]["ambiguousCandidatesOnly"], ["hero:jade:0", "hero:jade:0:awake"])
        self.assertEqual(report["gaps"]["missingSkillCandidates"], ["fajue:spell:beam", "hero:jade:2"])
        self.assertEqual(report["summary"]["skillReferenceEdges"], 3)
        self.assertEqual(report["skills"]["hero:jade:2"]["skillCandidateRefs"], [])
        self.assertEqual(report["skills"]["hero:jade:2"]["ambiguousCandidateRefs"], [])

    def test_no_references_leaves_all_catalog_as_gaps(self):
        catalog, inventory = _fixture()
        inventory["rows"].clear()
        inventory["scannedFiles"] = {KIT: 0}
        report = build_index(_bytes(catalog), _bytes(inventory))
        self.assertEqual(report["gaps"]["missingSkillCandidates"], sorted(catalog["rows"]))
        self.assertEqual(report["scannedFiles"], {KIT: 0})

    def test_invalid_references_fail_without_promoting_candidates(self):
        for change, error in (
            ({"skillIds": ["hero:jade:999"]}, "未知技能"),
            ({"skillIds": ["hero:jade:1", "hero:jade:1"]}, "重复引用了同一技能"),
            ({"skillIds": ["fajue:spell:beam"]}, "归属不符"),
            ({"skillIds": ["hero:jade:1", "hero:jade:2"]}, "跨槽位"),
            ({"scope": "kit"}, "共享范围"),
            ({"skillIds": []}, "共享范围"),
            ({"line": True}, "位置无效"),
            ({"line": 4}, "重复引用行"),
            ({"file": "scripts/../hero.gd"}, "位置无效"),
            ({"file": "scripts/unlisted.gd"}, "未登记的扫描文件"),
        ):
            with self.subTest(change=change):
                catalog, inventory = _fixture()
                inventory["rows"][-1].update(change)
                with self.assertRaisesRegex(InventoryError, error):
                    build_index(_bytes(catalog), _bytes(inventory))

    def test_bad_json_metadata_or_file_counts_are_rejected(self):
        catalog, inventory = _fixture()
        dup = _bytes(catalog).replace(b'"rows": {', b'"schemaVersion": 2, "rows": {', 1)
        with self.assertRaisesRegex(InventoryError, "重复 JSON 键"):
            build_index(dup, _bytes(inventory))
        with self.assertRaisesRegex(InventoryError, "数值"):
            build_index(_bytes({**catalog, "schemaVersion": float("nan")}), _bytes(inventory))
        with self.assertRaisesRegex(InventoryError, "数据版本不同"):
            build_index(_bytes(catalog), _bytes({**inventory, "dataVersion": "0" * 16}))
        with self.assertRaisesRegex(InventoryError, "扫描声明"):
            build_index(_bytes(catalog), _bytes({**inventory, "scannedFiles": {KIT: 8, SHARED: 1}}))
        catalog["rows"]["hero:jade:9"] = catalog["rows"]["hero:jade:1"]
        with self.assertRaisesRegex(InventoryError, "重复所有者"):
            build_index(_bytes(catalog), _bytes(inventory))

    def test_cli_is_repeatable_and_leaves_inputs_or_last_good_output_intact(self):
        catalog, inventory = _fixture()
        original = _bytes(catalog)
        with tempfile.TemporaryDirectory() as temp, contextlib.redirect_stdout(io.StringIO()), \
                contextlib.redirect_stderr(io.StringIO()):
            base = Path(temp)
            catalog_file, inventory_file, output = (base / name for name in ("skills.json", "inventory.json", "report.json"))
            catalog_file.write_bytes(original)
            inventory_file.write_bytes(_bytes(inventory))
            flags = ["--skills", str(catalog_file), "--inventory", str(inventory_file), "--out"]
            self.assertEqual(main([*flags, str(output)]), 0)
            first = output.read_bytes()
            self.assertIsNone(re.search(rb"(?<!\r)\n|\r(?!\n)", first))
            self.assertIn("拂云觉醒".encode("utf-8"), first)
            self.assertEqual(main([*flags, str(output)]), 0)
            self.assertEqual(output.read_bytes(), first)
            with self.assertRaises(SystemExit) as same_file:
                main([*flags, str(catalog_file)])
            self.assertEqual(same_file.exception.code, 1)
            self.assertEqual(catalog_file.read_bytes(), original)
            inventory["rows"][0]["skillIds"] = ["hero:jade:1"]
            inventory_file.write_bytes(_bytes(inventory))
            with self.assertRaises(SystemExit) as invalid:
                main([*flags, str(output)])
            self.assertEqual(invalid.exception.code, 1)
            self.assertEqual(output.read_bytes(), first)


if __name__ == "__main__":
    unittest.main()
