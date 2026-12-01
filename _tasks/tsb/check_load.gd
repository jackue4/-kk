extends SceneTree
## 语法 / 类型自检：把这次改到的脚本挨个载入一遍（警告当错误的工程里，载不进来就是有错）。
## 用法：Godot --headless --path . -s res://_tasks/tsb/check_load.gd [-- 额外脚本路径 ...]
func _init() -> void:
	var bad := 0
	var list: Array = ["combat_poses", "hero_defs", "hero_fx", "kit_base", "air_moves", "air_melee", "player", "remote_player", "ally_puppet",
		"net", "touch_controls", "hud", "heroes/poses_zhenyue", "heroes/poses_canghong", "heroes/poses_shuanghua",
		"heroes/def_zhenyue", "heroes/def_canghong", "heroes/def_shuanghua", "heroes/kit_zhenyue", "heroes/kit_canghong2", "heroes/cg_mark_view", "heroes/kit_shuanghua",
		"kit_canghong", "ex/hero_doll", "ex/hero_select_ui", "ex/ex_hud", "main", "air_foe", "destruct", "destruct_fx",
		"fruit_layer", "heroes/def_dragon", "heroes/kit_dragon", "heroes/poses_dragon",
		"heroes/dragon_body", "heroes/dragon_serpent", "heroes/dragon_fx", "heroes/dragon_breath", "heroes/dragon_cine", "heroes/dragon_rider",
		"inherit/inherit_defs", "inherit/inherit_store", "inherit/kit_inherit", "inherit/inherit_cine", "raid_manager", "raid_items", "raid_hud", "tsb_show"]
	for a: String in OS.get_cmdline_user_args():
		list.append(a)
	for f: String in list:
		var p := "res://scripts/%s.gd" % f
		if not FileAccess.file_exists(p):
			print("[check] 没有 ", p)
			continue
		var s: Variant = load(p)
		var ok: bool = s != null and (s as GDScript).can_instantiate()
		print("[check] ", f, " ", "ok" if ok else "FAILED")
		if not ok:
			bad += 1
	# 姿势包：每条时间轴用到的姿势都得有
	var poses: GDScript = load("res://scripts/combat_poses.gd")
	if poses != null:
		for pk: Variant in poses.get("PACKS"):
			for sn: String in (pk.SEQ as Dictionary).keys():
				for k: Array in pk.SEQ[sn]:
					if not bool(poses.call("has_def", str(k[1]))):
						print("[check] 时间轴 ", sn, " 用了不存在的姿势 ", k[1])
						bad += 1
	# 英雄表：招式的 seq / next 都得存在
	var hd: GDScript = load("res://scripts/hero_defs.gd")
	var mv: GDScript = load("res://scripts/air_moves.gd")
	if hd != null and poses != null and mv != null:
		for id: String in hd.call("ids"):
			var d: Dictionary = hd.call("def_of", id)
			var moves: Dictionary = d.get("moves", {})
			var base: Dictionary = mv.get("MOVES")
			for m: String in moves.keys():
				var a: Dictionary = moves[m]
				if not bool(poses.call("has_seq", str(a["seq"]))):
					print("[check] ", id, " 招式 ", m, " 的时间轴不存在：", a["seq"])
					bad += 1
				var nx := str(a.get("next", ""))
				if nx != "" and not moves.has(nx) and not base.has(nx):
					print("[check] ", id, " 招式 ", m, " 的 next 不存在：", nx)
					bad += 1
			for m2: String in (d.get("chain", []) as Array) + (d.get("chain_awake", []) as Array):
				if not moves.has(m2) and not base.has(m2):
					print("[check] ", id, " 连段表里的招式不存在：", m2)
					bad += 1
			print("[check] 英雄 ", id, " ", d.get("name", "?"), "：招式 ", moves.size(), " 个，M1 ", hd.call("m1_units", id, false), " 单位")
	# 化龙果实（不是英雄，不在 hero_defs 里）：龙招的 seq / next 也得存在
	if poses != null and FileAccess.file_exists("res://scripts/heroes/def_dragon.gd"):
		var dd: Dictionary = (load("res://scripts/heroes/def_dragon.gd") as GDScript).get("DEF")
		var dm: Dictionary = dd.get("moves", {})
		for m: String in dm.keys():
			var a: Dictionary = dm[m]
			if not bool(poses.call("has_seq", str(a["seq"]))):
				print("[check] 化龙 招式 ", m, " 的时间轴不存在：", a["seq"])
				bad += 1
			var nx := str(a.get("next", ""))
			if nx != "" and not dm.has(nx):
				print("[check] 化龙 招式 ", m, " 的 next 不存在：", nx)
				bad += 1
		if not dm.has(str(dd.get("awake_move", ""))):
			print("[check] 化龙 awake_move 不在招式表里")
			bad += 1
		print("[check] 化龙：招式 ", dm.size(), " 个，技能 ", (dd.get("skills", []) as Array).size(), " 个")
	# 2026-11-26 上古传承：名录里每枚开放了的传承（def 不空）—— def 载得进来、kit 是 kit_inherit 的子类、外形脚本在、字形 / 配色 / 时长齐全、
	# 觉醒开场招在招式表里、招式的 seq / next 都在
	var idefs: GDScript = load("res://scripts/inherit/inherit_defs.gd")
	if idefs != null and poses != null:
		var kit_base_inh: GDScript = load("res://scripts/inherit/kit_inherit.gd")
		for e: Dictionary in idefs.get("ROSTER"):
			if str(e["def"]) == "":
				continue
			var d2: Dictionary = idefs.call("get_def", str(e["id"]))
			if d2.is_empty():
				print("[check] 传承 ", e["id"], " 的 def 载不进来：", e["def"])
				bad += 1
				continue
			var kp := str(d2.get("kit", ""))
			var ks: Variant = load(kp) if kp != "" and ResourceLoader.exists(kp) else null
			var sub_ok := false
			var sc: Variant = ks
			while sc is GDScript:
				if sc == kit_base_inh:
					sub_ok = true
					break
				sc = (sc as GDScript).get_base_script()
			if not sub_ok:
				print("[check] 传承 ", e["id"], " 的 kit 不是 kit_inherit 的子类：", kp)
				bad += 1
			var lk := str(d2.get("look", ""))
			if lk != "" and not ResourceLoader.exists(lk):
				print("[check] 传承 ", e["id"], " 的外形脚本不存在：", lk)
				bad += 1
			var pal: Variant = d2.get("palette")
			if str(d2.get("glyph", "")) == "" or not (pal is Dictionary) or not ((pal as Dictionary).get("base") is Color) or not ((pal as Dictionary).get("aw") is Color) \
					or float(d2.get("dur", 0.0)) <= 0.0 or float(d2.get("cd", 0.0)) <= 0.0 or (d2.get("skills", []) as Array).size() != 4:
				print("[check] 传承 ", e["id"], " 的 glyph / palette / dur / cd / skills 不齐")
				bad += 1
			var mv2: Dictionary = d2.get("moves", {})
			for m: String in mv2.keys():
				if not bool(poses.call("has_seq", str(mv2[m]["seq"]))):
					print("[check] 传承 ", e["id"], " 招式 ", m, " 的时间轴不存在：", mv2[m]["seq"])
					bad += 1
				var nx2 := str(mv2[m].get("next", ""))
				if nx2 != "" and not mv2.has(nx2):
					print("[check] 传承 ", e["id"], " 招式 ", m, " 的 next 不存在：", nx2)
					bad += 1
			if str(d2.get("awake_move", "")) != "" and not mv2.has(str(d2["awake_move"])):
				print("[check] 传承 ", e["id"], " 的 awake_move 不在招式表里")
				bad += 1
			print("[check] 传承 ", e["id"], " ", e["name"], "：kit ", kp.get_file(), "，招式 ", mv2.size(), " 个，字形 ", d2.get("glyph", ""))
	print("[check] bad=", bad)
	quit(1 if bad > 0 else 0)
