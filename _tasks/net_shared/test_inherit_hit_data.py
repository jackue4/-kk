"""逐动作核对原表，并验证脚本变化时不会默默放行。"""
import unittest
from collections import Counter

import inherit_hit_data as hit
from inherit_cast_data import CATALOG_NAME, EXPORT_ROOT, GAME, build as cast, load_zeus, read_table


class InheritHitTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.catalog = (EXPORT_ROOT / CATALOG_NAME).read_bytes()
        cls.version, cls.groups, cls.air = hit.build(cls.catalog)
        cls.cast_version, cls.forms, cls.sources = cast(cls.catalog)

    def raw(self, owner):
        path = GAME / self.sources[owner]["definition"]
        source = path.read_text(encoding="utf-8")
        ids = load_zeus(path.parent, source)["values"] if owner == hit.ZEUS else {}
        return read_table(source, "moves", ids)

    def test_every_move_and_entry(self):
        # 不能只对总数，两个键位互换或一条后继丢失都必须检出。
        self.assertEqual(self.version, self.cast_version)
        self.assertEqual(self.groups.keys(), self.forms.keys())
        self.assertEqual(len(self.groups), 29)
        modes, routes = Counter(), Counter()
        for owner, group in self.groups.items():
            moves = group["moves"]
            raw = self.raw(owner)
            if owner == hit.ZEUS:
                # 定义表留着备用的十二条旧招不进服务端表，名单须与源脚本「老」注释下的条目逐一相同。
                self.assertEqual(raw.keys() - moves.keys(), {"lz48_fetch", "lz48_m1b", "lz48_m1c", "lz48_m1d", "lz48_m1e",
                                 "lz48_e", "lz48_z", "lz48_q", "lz48_r", "lz48_ae", "lz48_az", "lz48_aq"})
                raw = {k: v for k, v in raw.items() if k not in hit.ZEUS_RETIRED}
            self.assertEqual(moves.keys(), raw.keys())
            for name, row in raw.items():
                actual = moves[name]
                for key in row.keys() - {"name", "seq", "trauma", "push"}:
                    self.assertEqual(row[key], actual[key], (name, key))
                modes[actual["resolve"]] += 1
            for form in ("base", "awake"):
                self.assertEqual(len(group[form]), 4)
                for slot, rule in enumerate(group[form]):
                    cast_row = self.forms[owner][form][slot]
                    self.assertEqual(rule["entries"], [a["move"] for a in cast_row["actions"]])
                    self.assertEqual(rule.get("branch"), cast_row["branch"])
                    routes[rule["route"]] += 1
                    linked = []
                    for move in rule["entries"]:
                        while raw[move]["next"]:
                            self.assertTrue(raw[move]["auto"])
                            move = raw[move]["next"]
                            linked.append(move)
                    self.assertEqual(linked, rule.get("follow", []))
        self.assertEqual(modes, dict(direct=21, area=10, projectile=31, kit=237, visual=40))
        self.assertEqual(routes, dict(kit=229, onFoot=3))

    def test_real_air_precedence(self):
        # 明珠带双标记；当前实表没有直线动作，另用边界夹具复现原判定顺序。
        row = self.raw("canghai_mingzhu")["cm4_ap3"]
        self.assertTrue(row["show"])
        self.assertEqual(hit.resolve(row), "projectile")
        self.assertEqual(hit.resolve({"show": True, "aoe": 1}), "kit")
        self.assertEqual(hit.resolve({"show": True}, visual=True), "visual")
        self.assertEqual(hit.resolve({"aoe": 2, "line": 0}), "area")
        self.assertEqual(hit.resolve({"aoe": 2, "line": 0.01}), "line")
        self.assertEqual(hit.resolve({"reach": 0}), "direct")
        air = (GAME / "scripts/air_melee.gd").read_text(encoding="utf-8")
        for old, new in (('if a.has("proj"):', 'if a.has("show"):'), ("along < -1.0", "along < 0"),
                         ("_gap(t) + 1.7", "_gap(t) + 9"), ("_seen(from, ec)", "true"),
                         ("n >= CLEAVE_MAX", "n > 50")):
            with self.assertRaises(ValueError):
                hit.air_parameters(air.replace(old, new))

    def test_invalid_parameters_and_links(self):
        moves = self.raw("hualong")
        row = moves["dr_z"]
        for bad in ({"dmg": True}, {"hit": float("nan")}, {"stun": float("inf")}, {"kb": -1},
                    {"hit": row["end"] + 1}, {"chain": 99}, {"chain": 0}, {"auto": 1}, {"next": ""},
                    {"aoe": 0}, {"aoe_fwd": 1}, {"line": 2}, {"aoe": 2, "line": -1}, {"unknown": 1}):
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                hit.check_move("dr_z", {**row, **bad})
        for target in ("dr_z", "dr_az", "missing"):
            with self.assertRaises(ValueError):
                hit.chain({**moves, "dr_z": {**row, "next": target}}, "dr_z", False)

    def test_handlers_and_dynamic_dependencies(self):
        # 同一方法仍存在但已换了触发键，也必须要求人工核查。
        for owner, before, after in (("jingang_fozhang", "held >= E_MIN", "false"),
                                     ("zidian_shuangzhan", "* PERFECT_K", "* 5")):
            kit = (GAME / self.sources[owner]["kit"]).read_text(encoding="utf-8")
            group = self.groups[owner]
            with self.assertRaises(ValueError):
                hit.dynamic_actions(owner, group["moves"], kit.replace(before, after), group["params"], {})
        # 雷神改回旧模块、调换首支时点、或又从现行模块起旧招，都必须停下来重新核对。
        folder = GAME / "scripts/inherit/leishen_zeus"
        definition = (folder / "def_leishen_zeus.gd").read_text(encoding="utf-8")
        kit = (GAME / self.sources[hit.ZEUS]["kit"]).read_text(encoding="utf-8")
        zeus = load_zeus(folder, definition)
        zeus["blink"] = (folder / "lz_blink.gd").read_text(encoding="utf-8")
        hit.drop_retired(self.raw(hit.ZEUS), kit, zeus)
        for part, extra in (("skills", "\tair.kit_move(IDS.MV_E, null)\n"), ("m1", '\t_goto("lz48_m1b", null)\n'),
                            ("charge", "\ta.kit_move(str(IDS.MV[0][0]), null)\n")):
            with self.subTest(part=part), self.assertRaises(ValueError):
                hit.drop_retired(self.raw(hit.ZEUS), kit, {**zeus, part: zeus[part] + extra})
        row = self.groups[hit.ZEUS]["moves"]["lz48_rr"]
        self.assertEqual(hit.skill_hook(hit.ZEUS, row, "lz_skr._r_dart", kit, zeus, ""), "hit")
        for change in ({"files": {**zeus["files"], "skills": "lz_skills"}},
                       {"skills": zeus["skills"].replace('"next": IDS.RR_HIT', '"next": 0.0')}):
            with self.assertRaises(ValueError):
                hit.skill_hook(hit.ZEUS, row, "lz_skr._r_dart", kit, {**zeus, **change}, "")
        with self.assertRaises(ValueError):
            hit.match_arm('\t\t"q":\n\t\t\t_x()\n\t\t"r":\n\t\t\t_y()\n', "q", "_y(")
        self.assertEqual(hit.constants("const E := [1, 2]\nconst Z := 1 + 1\nconst FX0 := 4"), {"E": [1, 2]})

    def test_zeus_projectiles(self):
        # 总支数保留源值；模拟漏乘左右手、错写门数和归矛上限，必须在重导时拦截。
        folder = GAME / "scripts/inherit/leishen_zeus"
        zeus = load_zeus(folder, (folder / "def_leishen_zeus.gd").read_text(encoding="utf-8"))
        params = self.groups[hit.ZEUS]["params"]
        self.assertEqual(params["RN_SHOTS"], 29)
        self.assertEqual(params["RN_SIDE"], [2, 1, 0, 0, 4])
        for key, value in (("RN_SHOTS", 28), ("RN_SIDE", [2, 0, 0, 0, 4]), ("HX_GATES", 13), ("HX_CALL_CAP_REAL", 9)):
            with self.subTest(key=key), self.assertRaises(ValueError):
                hit.zeus_projectiles(zeus, {**params, key: value})

    def test_reproducible(self):
        data = hit.render(self.catalog)
        self.assertEqual(hit.OUTPUT.read_bytes(), data)
        self.assertNotIn("\ufffd", data.decode("utf-8"))
        self.assertNotRegex(data, rb"(?<!\r)\n|\r(?!\n)")


if __name__ == "__main__":
    unittest.main()
