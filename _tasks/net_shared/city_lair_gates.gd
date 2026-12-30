extends SceneTree
## 镇守阵位置用作者同版的 boss_gate_at 抽取。城外数值和技能也取自同一份源码，避免手工抄表串用东京参数。
const Lib := preload("res://_tasks/net_shared/shibuya_points_lib.gd")
const Mobs := preload("res://scripts/ex/ex_mobs.gd")
const Boss := preload("res://scripts/ex/ex_boss.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].begins_with("--out="):
		quit(1)
		return
	var path := args[0].trim_prefix("--out=").replace("\\", "/").simplify_path()
	if not path.is_absolute_path() or FileAccess.file_exists(path) or path.contains("://") \
			or ProjectSettings.localize_path(path).begins_with("res://") or not path.ends_with(".ts"):
		quit(1)
		return
	var env := await Lib.offline_geo(self)
	if env.is_empty():
		quit(1)
		return
	var geo: RefCounted = env.geo
	var raw := Lib.collect(geo)
	var version := Lib.map_version()
	var text := FileAccess.get_file_as_string(Lib.out_path(version))
	if version.is_empty() or text.replace("\r\n", "\n") != Lib.encode(raw, version).replace("\r\n", "\n"):
		printerr("城外点表未与本轮离线扫描对齐")
		env.level.free()
		quit(1)
		return
	var points: Dictionary = JSON.parse_string(text)
	var gates := []
	var defs := {}
	for slot: Dictionary in raw.lairs:
		var id := str(slot.id)
		var d := Mobs.def(id)
		var field := bool(d.get("field", false))
		# raid_manager 只为非野外精英建阵。野外精英转入冷却不能开启额外的撤离通道。
		if not field:
			var p: Vector3 = geo.call("boss_gate_at", slot)
			if not p.is_finite():
				env.level.free()
				quit(1)
				return
			gates.append({"id": id, "lid": int(slot.lid), "position": [p.x, p.y, p.z]})
		var skills: Array = Boss.SKILLS[id].duplicate(true)
		for skill: Dictionary in skills:
			skill.erase("col")
		defs[id] = {"hp": d.hp, "atk": d.atk, "size": d.size, "speed": d.spd, "points": d.atk_pts,
				"respawn": d.respawn, "field": field, "xp": d.get("xp_k", 14), "skills": skills}
	env.level.free()
	if gates.size() != 2 or defs.size() != 8 or raw.lairs.size() != 14:
		quit(1)
		return
	var payload := {"mapVersion": version, "pointsHash": points.pointsHash, "gates": gates, "defs": defs}
	var result := "// 由 city_lair_gates.gd 从同版实图及怪物定义生成，与点表版本绑定，避免野外精英误开镇守阵。\r\n"
	result += "export const CITY_LAIRS = " + JSON.stringify(payload, "  ", true, true).replace("\n", "\r\n") + " as const;\r\n"
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		quit(1)
		return
	file.store_string(result)
	file.close()
	if FileAccess.get_file_as_string(path) != result:
		quit(1)
		return
	print("SV13 gates=", gates.size(), " defs=", defs.size(), " version=", version, " points=", points.pointsHash)
	quit(0)
