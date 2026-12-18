"""核对传承施放表、源文件证据与可重现性，不运行 Godot 或修改正式产物。"""

import ast
from collections import Counter
import json
import re
import unittest

from inherit_cast_data import CATALOG_NAME, EXPORT_ROOT, GAME, OUTPUT, build, literal, load_zeus, number, render, zeus_repress


class InheritCastTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.catalog = (EXPORT_ROOT / CATALOG_NAME).read_bytes()
        cls.version, cls.data, cls.sources = build(cls.catalog)

    def test_catalog_and_account(self):
        # 账号抽取池含尚未开放的传承，必须与可绑定名单交叉核对，不能拿抽取池补足空槽。
        rules = (OUTPUT.parent.parent / "account/inherit_rules_data.ts").read_text(encoding="utf-8")
        playable = re.search(r"(?s)export const PLAYABLE = \[(.*?)\] as const", rules)[1]
        self.assertEqual(set(re.findall(r'"(\w+)"', playable)), set(self.data))
        self.assertEqual(len(self.data), 29)
        expected = json.loads(self.catalog)
        self.assertEqual(self.version, expected["dataVersion"])
        found = {}
        for owner, forms in self.data.items():
            for form, slots in forms.items():
                self.assertEqual("".join(row["key"] for row in slots), "EZQR")
                for i, row in enumerate(slots):
                    key = f"inherit:{owner}:{i}" + (":awake" if form == "awake" else "")
                    found[key] = row["name"]
                    self.assertEqual(row["mp"], 0)
                    self.assertGreater(row["cd"], 0)
                    self.assertEqual(row["finisher"], form == "awake" and i == 3)
        self.assertEqual(len(found), 232)
        self.assertEqual(found, {k: r["name"] for k, r in expected["rows"].items() if k.startswith("inherit:")})

    def test_cooldowns_and_resources(self):
        # 黄样横跨别名、分数秒冷却、外部常量和特殊资源，避免读错普通/觉醒字段仍然同表自证。
        for owner, expected in {
            "hualong": [8, 7, 9, 14, 7, 6, 8, 3],
            "jingang_fozhang": [10, 9, 11, 18, 9, 8, 10, 3],
            "zhusha_pilidan": [2.6, 8, 12, 15, 6, 8, 11, 3],
            "zhuying_feixing": [3.5, 8, 12, 15, 5, 8, 11, 3],
            "leishen_zeus": [8, 9, 12, 16, 8, 9, 12, 3],
        }.items():
            self.assertEqual([row["cd"] for f in ("base", "awake") for row in self.data[owner][f]], expected)
        self.assertEqual(self.sources["chiji_xuechi"]["constants"], {"COST": [4, 5, 6, 8], "COST_KEEP": 5})
        self.assertEqual(self.sources["tianyu_jianjue"]["constants"], {"E_COST": 4, "Z_COST": 2})
        self.assertEqual(self.sources["hongxian_tongxin"]["constants"]["PULL_CD"], 5)
        self.assertEqual(self.sources["xukong_sheshi"]["constants"]["R_MIN"], 2)

    def test_branches(self):
        # 辅助分派不推测命中，低空、复燃等条件分支也不能只留一种动作。
        all_rows = [r for forms in self.data.values() for slots in forms.values() for r in slots]
        self.assertEqual(Counter(len(r["actions"]) for r in all_rows), {0: 10, 1: 219, 2: 3})
        self.assertEqual({r["branch"] for r in all_rows if not r["actions"]},
                         {"_q_cast", "_stance_begin", "_brace_begin", "_screen_begin", "_rewind_begin"})
        for owner, form, slot, expected in [
            ("baixiao_yufeng", "base", 3, {"by2_r": 0.8, "by2_r2": 1.3}),
            ("hualong", "base", 0, {"dr_e", "dr_e2"}),
            ("hualong", "awake", 0, {"dr_ae", "dr_ae2"}),
        ]:
            actual = {a["move"]: a["hitSeconds"] for a in self.data[owner][form][slot]["actions"]}
            self.assertEqual(actual if isinstance(expected, dict) else set(actual), expected)
        self.assertEqual(self.data["jinmang_poxie"]["base"][0]["branch"], "_paint_fire")
        self.assertEqual(self.data["liuli_huti"]["awake"][0]["branch"], "_place")
        # 逐槽写死新雷神的动作、三个时点与入口，避免两栏互换后仍与同一份源常量自证。
        zeus = self.data["leishen_zeus"]
        for form, names in (("base", ("lz48_re", "lz48_rz", "lz48_rq")), ("awake", ("lz48_rae", "lz48_raz", "lz48_raq"))):
            for slot, (hit, cancel, end) in enumerate(((0.14, 0.26, 0.44), (0.10, 0.48, 0.66), (0.22, 0.42, 0.62))):
                act = zeus[form][slot]["actions"][0]
                self.assertEqual((act["move"], act["hitSeconds"], act["cancelSeconds"], act["endSeconds"]),
                                 (names[slot], hit, cancel, end))
                self.assertEqual(zeus[form][slot]["branch"], "lz_skr._cast_" + "ezq"[slot])
        r = zeus["base"][3]["actions"][0]
        self.assertEqual((r["move"], r["hitSeconds"], r["cancelSeconds"], r["endSeconds"]), ("lz48_rr", 0.44, 0.86, 1.1))
        self.assertEqual([zeus["awake"][3]["branch"], zeus["awake"][3]["actions"][0]["endSeconds"]], ["lz_final.cast", 7.4])

    def test_evidence(self):
        for owner, source in self.sources.items():
            kit = (GAME / source["kit"]).read_text(encoding="utf-8").splitlines()
            self.assertIn("_cast", source["hooks"])
            for name, line in source["hooks"].items():
                self.assertTrue(kit[line - 1].startswith("func " + name + "("), owner)
            for line in source["cooldownLines"]:
                self.assertRegex(kit[line - 1], r"cds(_aw)?\[")
        self.assertIn("_commit", self.sources["jingang_fozhang"]["hooks"])
        self.assertTrue(self.sources["hongxian_tongxin"]["cooldownLines"])

    def test_reject_partial_or_unverified_inputs(self):
        for mutation in ("whole", "one", "name", "source"):
            catalog = json.loads(self.catalog)
            rows = catalog["rows"]
            key = "inherit:baixiao_yufeng:0"
            if mutation == "whole":
                catalog["rows"] = {k: r for k, r in rows.items() if not k.startswith("inherit:baixiao_yufeng:")}
            elif mutation == "one":
                del rows[key]
            else:
                rows[key][mutation] = "scripts/heroes/def_dragon.gd"
            with self.subTest(mutation=mutation), self.assertRaises(ValueError):
                build(json.dumps(catalog).encode())
        for expression in ['{"cd":1, "cd":2}', "IDS.UNKNOWN", "calc_cd()", "x * 2"]:
            with self.assertRaises(ValueError):
                literal(ast.parse(expression, mode="eval").body, {})
        for invalid in (-1, True, "1", float("inf"), float("nan")):
            with self.assertRaises(ValueError):
                number(invalid)

    def test_constant_index(self):
        # 下标仅限常量脚本里的数值表。越界、负数、布尔、切片、变量、行内列表和标量取下标均不能静默通过。
        ids = {"T": [[0.13], [0.14, 0.25]], "ONE": [1, 2], "N": 3}
        read = lambda text: literal(ast.parse(text, mode="eval").body, ids)
        self.assertEqual(read("IDS.T[1][1]"), 0.25)
        self.assertEqual(read('{"hit": IDS.T[0][0], "end": IDS.ONE[1] + 0.5}'), {"hit": 0.13, "end": 2.5})
        for bad in ("IDS.T[2][0]", "IDS.T[0][1]", "IDS.T[-1][0]", "IDS.T[True]", "IDS.T[0:1]", "IDS.T[i]", "IDS.N[0]",
                    "IDS.MISSING[0]", "[1, 2][0]", "OTHER.T[0][0]", "T[0]", 'IDS.T["0"]', "IDS.T[0][0][0]", "IDS.T[N()]"):
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                read(bad)

    def test_zeus_constant_script(self):
        # 只解析定义明确 preload 的那份常量，公式、名称和字符串表不进入可引用范围。
        folder = GAME / "scripts/inherit/leishen_zeus"
        definition = (folder / "def_leishen_zeus.gd").read_text(encoding="utf-8")
        zeus = load_zeus(folder, definition)
        self.assertEqual(zeus["values"]["RN_T"], [[0.13], [0.14, 0.25], [0.16], [0.20], [0.34]])
        self.assertEqual(zeus["files"], {"m1": "lz_m1r", "charge": "lz_charge", "skills": "lz_skr",
                                         "sky": "lz_sky", "final": "lz_final"})
        for name in ("MV_N", "MVR", "SCRIPTS", "SP_OK", "RHIT", "DIR"):
            self.assertNotIn(name, zeus["values"])
        with self.assertRaises(ValueError):
            load_zeus(folder, definition.replace("lz_ids.gd", "lz_pal.gd"))

    def test_zeus_repress(self):
        # 二段途中退觉醒仍沿用开门形态，改成当前形态或把重按交回普通冷却都会算错。
        folder = GAME / "scripts/inherit/leishen_zeus"
        kit = (folder / "kit_leishen_zeus.gd").read_text(encoding="utf-8")
        zeus = load_zeus(folder, (folder / "def_leishen_zeus.gd").read_text(encoding="utf-8"))
        zeus_repress(kit, zeus)
        with self.assertRaises(ValueError):
            zeus_repress(kit.replace("super.press(i)", "pass"), zeus)
        for term in ('bool(_gates["aw"])', "IDS.HX_E2_AFTER", "_gates_close()"):
            with self.subTest(term=term), self.assertRaises(ValueError):
                zeus_repress(kit, {**zeus, "skills": zeus["skills"].replace(term, "false")})

    def test_reproducible(self):
        # 目录对象的键顺序与换行不应影响运行包，生成结果按字节比对也能识别手改与换行损坏。
        payload = render(self.catalog)
        original = json.loads(self.catalog)
        original["rows"] = dict(reversed(original["rows"].items()))
        self.assertEqual(payload, render(json.dumps(original).encode()))
        self.assertEqual(payload, OUTPUT.read_bytes())
        self.assertNotRegex(payload.decode("utf-8"), r"(?<!\r)\n|\r(?!\n)|\ufffd")


if __name__ == "__main__":
    unittest.main()
