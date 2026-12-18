extends Node
## 野怪围攻量具（2026-12-16，负责人：「不要群起攻击……新手来玩也很容易被大量怪围殴死」）：
##   Godot --path . res://scripts/city/city_test.tscn -- --profile-tag=mass --mob-mass-test [--mass-lv=级] [--touch]
## 新手号站在刷怪点旁边不还手，每处 20 秒：同时追我的几只、同时出手的几只、出手几次、挨了几下、掉了几成血（掉了就补满，人不死）。
## 双开（两个人站同一堆怪旁边）：res://scripts/boss_kit/bk_loot_lan.tscn -- --bk-lan=host|join --bk-map=city --bk-idle --mob-mass-test --profile-tag=bkh|bkj
## 末行 [mass] RESULT；--mass-old 只量不判（改之前留底用）。故意不写 class_name。

var cr: Node = null
var level: Node3D
var mgr: Node
var player: Node3D
var cam: Node


func _ready() -> void:
	_run.call_deferred()


func _wait(t: float) -> void:
	var a := 0.0
	while a < t:
		await get_tree().process_frame
		a += get_process_delta_time()


func _arg(k: String, d: float) -> float:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(k + "="):
			return float(a.get_slice("=", 1))
	return d


func _run() -> void:
	level = cr.get("level")
	mgr = cr.get("raid")
	player = level.get("player")
	cam = level.get("cam")
	var m := level.get_parent()
	while bool(m.get("_switching")) or not player.can_process():
		await get_tree().process_frame
	cam.set("capture_mouse", false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	while str(OS.get_cmdline_user_args()).contains("--bk-lan=") and (mgr.get("net") == null or (mgr.get("net").get("remotes") as Dictionary).is_empty()):
		await get_tree().process_frame
	await _wait(2.0)
	var geo: RefCounted = mgr.get("geo")
	var want := _arg("--mass-lv", 2.0)
	var camps: Array = (geo.call("camp_points") as Array).filter(func(c: Dictionary) -> bool:
		return not c.has("roof") and absf(float(geo.call("level_at", c["pos"].x, c["pos"].z)) - want) <= 2.0)
	var spread: Array = []
	var fails: Array = []
	var old := OS.get_cmdline_user_args().has("--mass-old")
	var mel: Object = player.get("melee")
	print("[mass] 主角 Lv%s 血 %.0f，%d 级上下的刷怪点 %d 个" % [str(player.get("level")), float(mel.get("hp")), int(want), camps.size()])
	for ci in 5:
		if camps.is_empty():
			break
		var c: Dictionary = camps[(ci * camps.size()) / 5]
		var cp: Vector3 = c["pos"]
		var at := cp + Vector3(7.0, 0.0, 0.0)
		player.global_position = Vector3(at.x, float(level.call("floor_at", at.x, at.z, at.y + 1.0)) + 0.05, at.z)
		player.set("velocity", Vector3.ZERO)
		cam.set("yaw", atan2(7.0, 0.0))
		var near0: Array = []
		var lost := 0.0
		var hits := 0
		var atks := 0
		var mx_eng := 0
		var mx_atk := 0
		var st := {}
		var t := 0.0
		var hm := float(mel.get("hp"))
		mel.set("hp", hm)
		var shot := false
		while t < 24.0:
			await get_tree().process_frame
			var dt := get_process_delta_time()
			t += dt
			var hp := float(mel.get("hp"))
			if hp < hm - 0.01:
				if t > 4.0:
					lost += hm - hp
					hits += 1
				mel.set("hp", hm)
			var eng := 0
			var ak := 0
			for mb: Variant in mgr.get("_mobs"):
				if not is_instance_valid(mb) or not mb.is_alive():
					continue
				if t < 1.6 and not near0.has(mb) and mb.global_position.distance_to(cp) < 14.0:
					near0.append(mb)
				if bool(mb.call("_target_valid")) or bool(mb.boss):
					continue      # 在打别的修士 / 首领：不算围我
				var s := int(mb.state)
				if s != 0:
					eng += 1
				if s == 2 or s == 3 or s == 7:
					ak += 1
				if s == 2 and int(st.get(mb, 0)) != 2 and t > 4.0:
					atks += 1
				st[mb] = s
			mx_eng = maxi(mx_eng, eng)
			mx_atk = maxi(mx_atk, ak)
			if t > 11.0 and not shot and DisplayServer.get_name() != "headless":
				shot = true
				await m.call("_shot", "mass_%s_%d" % ["old" if old else "new", ci])
		var lo := INF
		var os: Array = []
		var cc: Dictionary = {}
		for k: Variant in (mgr.get("camps").get("_cache") as Dictionary).values():
			if (k["base"] as Vector2).distance_to(Vector2(cp.x, cp.z)) < 0.1:
				cc = k
		os = cc.get("offs", [])
		for i in os.size():
			for j in i:
				lo = minf(lo, (os[i] as Vector2).distance_to(os[j]))
		spread.append(lo)
		if bool(mgr.call("net_on")):
			var pups := 0
			for pu: Variant in (mgr.get("_puppets") as Dictionary).values():
				if is_instance_valid(pu) and pu.is_alive() and pu.global_position.distance_to(cp) < 20.0:
					pups += 1
			print("[mass] 联机：别人 %d 个，这点上别人名下的怪 %d 只" % [(mgr.get("net").get("remotes") as Dictionary).size(), pups])
		print("[mass] %s Lv%d：这点 %d 只（最近两只隔 %.1f 米）｜20 秒里同时追我 %d 只、同时出手 %d 只、出手 %d 次、挨 %d 下、掉血 %.0f%%" % [str(c["id"]),
				int(geo.call("level_at", cp.x, cp.z)), os.size(), lo, mx_eng, mx_atk, atks, hits, lost / hm * 100.0])
		if not old and (mx_atk > 2 or (want <= 10.0 and mx_atk > 1) or (want <= 3.0 and lost > hm * 0.8)):
			fails.append(str(c["id"]))
		player.set("velocity", Vector3.ZERO)
	print("[mass] RESULT %s" % ("PASS" if fails.is_empty() else "FAIL " + str(fails)))
	get_tree().quit()
