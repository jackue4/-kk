extends SceneTree
## 评审探针（2026-11-27，§十三 份数逻辑）：老存档无 granted + spare / 读两遍不写 / 见面礼只发一次 / 留一份 + force / 得到一份的顺序。
## 用法：Godot --headless --path . -s res://_tasks/inherit/review_copy_probe.gd ；存档走 user://xiuxian_profile_inhreview.json，跑完删掉。

const Profile := preload("res://scripts/raid_profile.gd")
const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")
const P := "user://xiuxian_profile_inhreview.json"

var bad := 0


func ok(c: bool, label: String, d := "") -> void:
	if not c:
		bad += 1
	print("PASS " if c else "FAIL ", label, "  ", d)


func _w(d: Dictionary) -> void:
	var f := FileAccess.open(P, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f = null


func _reload() -> void:
	Profile._d = {}
	Profile.data()
	Store.data()


func _disk() -> Dictionary:
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(P))
	return v if v is Dictionary else {}


func _init() -> void:
	Profile.path_override = P
	Store.autosave = true
	# 1) v1 存档，没有 granted（更早的老档），化龙 spare 2 → cnt 3，见面礼补发：份数取 max(3, 3) = 3、材料加一次
	var old := Profile._fresh()
	old["inherit"] = {"v": 1, "owned": {"hualong": {"n": 7.0, "spare": 2.0, "lv": 3.0, "xp": 0.0, "aw": 4.0, "new": false}},
			"eq": "hualong", "mats": {"shougu": 1.0, "lingjing": 0.0, "guhun": 0.0}, "shards": [0, 0, 0, 0, 0], "pity": {}, "draws": 3.0}
	_w(old)
	_reload()
	ok(Store.cnt("hualong") == 3 and Store.mat("shougu") == 81 and bool(Store.data()["granted"]), "v1 无 granted、spare 2 → ×3，见面礼材料只加一次",
			"cnt %d shougu %d" % [Store.cnt("hualong"), Store.mat("shougu")])
	_reload()
	_reload()
	ok(Store.cnt("hualong") == 3 and Store.mat("shougu") == 81, "再读两遍：不再加份数 / 材料", "cnt %d shougu %d" % [Store.cnt("hualong"), Store.mat("shougu")])
	var dk: Dictionary = _disk()
	var e0: Dictionary = (dk["inherit"]["owned"] as Dictionary)["hualong"]
	ok(int(e0.get("cnt", -1)) == 3 and not e0.has("spare"), "盘上：cnt 3、没有 spare", str(e0))
	# 2) v1 有 granted、只读不写两遍（迁移只在内存里，盘上还是 v1）
	old["inherit"]["granted"] = true
	_w(old)
	_reload()
	var c1 := Store.cnt("hualong")
	_reload()
	ok(c1 == 3 and Store.cnt("hualong") == 3, "v1 有 granted：读两遍都是 ×3")
	# 3) 新档：×3 → 吃光 → 读两遍：0，不补见面礼
	DirAccess.remove_absolute(ProjectSettings.globalize_path(P))
	_reload()
	var m0 := Store.mat("shougu")
	ok(Store.cnt("hualong") == 3, "新档 ×3", str(Store.cnt("hualong")))
	for i in 3:
		Store.use_one("hualong")
	_reload()
	_reload()
	ok(Store.cnt("hualong") == 0 and Store.mat("shougu") == m0 and Store.equipped() == "hualong", "吃光后重读两遍：×0、材料没再发、还装配着")
	# 4) 得到一份的顺序：0 份时再得 → 觉醒下一招；满了 → copy
	Store.grant("hualong", 1, 2, true, 0)
	var seq: Array = []
	Store.add_shards(4, 100 * 4)
	for i in 4:
		var r := Store.synth("hualong")
		seq.append("%s:%d:%d" % [str(r.get("outcome")), int(r.get("aw", -1)), int(r.get("cnt", -1))])
	ok(seq == ["awaken:3:1", "awaken:4:2", "copy:4:3", "copy:4:4"], "0 份 aw2 → 合成 4 次：觉醒 3、4，再之后只加份数", str(seq))
	# 5) 留一份：装配中 ×4，分解 4 → 只分 3（last_keep），再分 1 → 拒绝；force → 分掉、装配不变
	var g := Store.decompose("hualong", 4)
	ok(g == 3 * int(Defs.DUP_SHARDS[4]) and Store.last_keep and Store.cnt("hualong") == 1, "分解 4 份：只分 3、last_keep", "%d %s" % [g, str(Store.last_keep)])
	ok(Store.decompose("hualong", 1) == 0 and Store.last_err == Defs.KEEP_HINT, "最后一份：拒绝")
	ok(Store.decompose("hualong", 1, true) > 0 and Store.cnt("hualong") == 0 and Store.equipped() == "hualong", "force：分掉，装配不变")
	# 6) 永久 + 装配：吃不扣、分解不留
	var e: Dictionary = (Store.data()["owned"] as Dictionary)["hualong"]
	e["perm"] = true
	e["cnt"] = 2
	ok(Store.use_one("hualong") and Store.cnt("hualong") == 2 and Store.decompose("hualong", 2) > 0 and Store.cnt("hualong") == 0 and Store.can_use("hualong"),
			"永久：吃不扣；分解全能动；0 份照样能吃")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(P))
	Profile.path_override = ""
	print("[review-copy] bad=", bad)
	quit(1 if bad > 0 else 0)
