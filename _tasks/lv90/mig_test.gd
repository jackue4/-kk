extends SceneTree
## LV-90 老存档迁移自检（raid_profile VER 5 → 6）：写几份老版本存档到 user://lv90_mig_*.json，按正式流程读一遍，核对等级 / 修为 / 段位 / 装备等级。
## `--headless --path . -s res://_tasks/lv90/mig_test.gd -- --keep-profile`（要带 --keep-profile：带 -- 参数算测试模式，不带它会直接清成满级档）。
## 不碰正式存档、也不碰别的会话的自检存档。故意不写 class_name。

const Profile := preload("res://scripts/raid_profile.gd")
const Prog := preload("res://scripts/progression.gd")

var fails := 0


func _case(tag: String, old_lv: int, old_realm: int, xp_frac: float, gear_ilv: int, want_lv: Array, want_ilv: int) -> void:
	var path := "user://lv90_mig_%s.json" % tag
	var xp := Prog.old_xp_need(old_lv) * xp_frac if old_lv < Prog.OLD_MAX_LV else 0.0
	var src := {"ver": 5, "lingshi": 100, "realm": old_realm, "lv": old_lv, "xp": xp, "stash": [], "carry": [], "ring": [],
			"gear": [{"kind": "gear", "uid": "t1", "slot": "badge", "tier": 2, "set": "assault", "ilv": gear_ilv, "lvl": 0, "exp": 0.0,
				"ident": true, "main": {"k": "hp_flat", "v": 1.0}, "subs": []}]}
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(src))
	f.close()
	Profile.path_override = path
	Profile._d = {}
	var d := Profile.data()
	var lv := int(d["lv"])
	var r := int(d["realm"])
	var g: Array = d.get("gear", [])
	var il := int((g[0] as Dictionary).get("ilv", -1)) if not g.is_empty() else -1
	var ok := lv >= int(want_lv[0]) and lv <= int(want_lv[1]) and r == Prog.realm_of(lv) and il == want_ilv and int(d["ver"]) == Profile.VER
	if not ok:
		fails += 1
	print("[mig] %s 老 Lv.%d（境界 %d，这一级修为 %.0f%%）装备 %d 级 → Lv.%d 修为 %.0f / %.0f 段位 %d、装备 %d 级（应为 Lv.%d~%d、装备 %d 级）ver %d" % [
			"OK " if ok else "BAD", old_lv, old_realm, xp_frac * 100.0, gear_ilv, lv, float(d["xp"]), Prog.xp_need(lv), r, il,
			int(want_lv[0]), int(want_lv[1]), want_ilv, int(d["ver"])])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _init() -> void:
	_case("a", 1, 0, 0.0, 1, [1, 1], 1)
	_case("b", 3, 0, 0.5, 3, [8, 10], 10)
	_case("c", 7, 2, 0.5, 7, [21, 23], 21)
	_case("d", 13, 4, 0.5, 13, [41, 43], 41)
	_case("e", 22, 7, 0.5, 22, [71, 73], 71)
	_case("f", 99, 7, 0.0, 30, [90, 90], 80)
	Profile.path_override = ""
	print("[mig] RESULT %s（%d 项不对）" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(0 if fails == 0 else 1)
