extends SceneTree
## 把服务端真实下行的传承画面逐行播放一遍，查脚本报错、节点残留和飞龙收尾。样本由服务端 tests/inherit_show_export.ts 导出。
## godot --headless --path 游戏源码 -s res://_tasks/net_local/interpolation/inherit_show_check.gd -- --sample=<json>

const Combat := preload("res://scripts/combat.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")
const Pets := preload("res://scripts/net_v2/summon_view.gd")
const Peer := preload("res://scripts/remote_player.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var path := ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--sample="):
			path = a.substr(9)
	var runs: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not runs is Array:
		push_error("缺样本")
		quit(2)
		return
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var cam := Camera3D.new()
	world.add_child(cam)
	var fx := Node3D.new()
	world.add_child(fx)
	Vfx.root = fx
	Combat.fixed_dt = 0.05
	var peer := Peer.new()
	peer.room_mirror = true
	world.add_child(peer)
	peer.add_to_group("remote_players")
	var pets := Pets.new()
	var kinds := {}
	var played := 0
	var missing := {}
	var shown := 0
	for run: Dictionary in runs:
		var first := true
		for p: Dictionary in run.packets:
			var rows: Array = p.get("rows", [])
			for i in range(0, rows.size(), 12):
				var at := Vector3(rows[i + 5], rows[i + 6], rows[i + 7]) / 32.0
				if first:
					first = false
					peer.global_position = at - Vector3.UP * 0.95
					cam.global_position = at + Vector3(0.0, 12.0, 40.0)
					cam.look_at(at)
				var kind := int(rows[i])
				kinds[kind] = true
				if HeroFx._kit_of(kind) == null:
					missing[kind] = true
				HeroFx.play(kind, at, Vector3(rows[i + 8], rows[i + 9], rows[i + 10]) / 512.0, float(rows[i + 11]) / 100.0, Color.GOLD)
				played += 1
			if p.has("pets"):
				pets.receive(p.pets, int(p.tick), world, cam.global_position)
				if not (p.pets as Array).is_empty():
					shown = maxi(shown, get_nodes_in_group("combatants").size())
			await process_frame
		for k in 20:
			await process_frame
	for k in 400:
		await process_frame
	pets.clear()
	await process_frame
	await process_frame
	print("PF59b12 播放 %d 行 %d 种画面号，无入口 %s，飞龙同场 %d，剩余特效节点 %d" % [played, kinds.size(), missing.keys(), shown, fx.get_child_count()])
	Vfx.root = null
	world.queue_free()
	await process_frame
	print("PF59b12 %s" % ("PASS" if missing.is_empty() and played > 0 else "FAIL"))
	quit(0 if missing.is_empty() and played > 0 else 1)
