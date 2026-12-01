extends SceneTree
## 复查探针（2026-11-27 §十三 视觉复查，只读：不改游戏文件）。起真主场景 → 进图（木兰 / 沙海）→
##   1) 果键份数：化龙 ×1 / ×0（再按一下出提示）/ ×12 / ×120 各拍一张（桌面看第 5 格，--touch 看果键角标）；
##   2) 地上传承图标：三种材料 + 五阶碎片排一排，四个朝向各拍近景（9 米）和远景（40 米），挑没被挡的看；
##   3) 普通单件掉落（丹丸 / 灵材 / 灵草）摆在旁边对照大小和风格。
## 跑法（一次一个隐藏窗口）：
##   python -I _tasks/trailer/run_hidden.py . _shots/rv/rvdrop_mulan_fw --resolution 1600x900 -s res://_tasks/inherit/review_drop_probe.gd -- --rv-level=mulan --rv-tag=_mfw
##   python -I _tasks/trailer/run_hidden.py . _shots/rv/rvdrop_mulan_gl --resolution 1600x720 --rendering-method gl_compatibility -s res://_tasks/inherit/review_drop_probe.gd -- --rv-level=mulan --rv-tag=_mgl --touch --web-fonts
## 截图 _shots/preview/inh_rvdrop_<名><tag>.jpg；输出行以 [rvdrop] 开头。

const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const ID := "hualong"

var m: Node
var player: Node
var _lvl := "mulan"
var _tag := ""


func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--rv-level="):
			_lvl = a.get_slice("=", 1)
		elif a.begins_with("--rv-tag="):
			_tag = a.get_slice("=", 1)
	_run.call_deferred()


func say(s: String) -> void:
	print("[rvdrop] " + s)


func wait(sec: float) -> void:
	await create_timer(sec, true, false, true).timeout


func shot(nm: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var p := "res://_shots/preview/inh_rvdrop_%s%s.jpg" % [nm, _tag]
	img.save_jpg(p, 0.9)
	say("shot " + p)


func _set_cnt(n: int) -> void:
	InhStore.grant(ID, 1, 0, true)
	var e: Dictionary = (InhStore.data()["owned"] as Dictionary)[ID]
	e["lv"] = InhDefs.MAX_LV
	e["aw"] = 4
	e["cnt"] = maxi(n, 0)
	e["perm"] = false
	InhStore.data()["eq"] = ID
	var fr: Node = player.get("fruit")
	if fr != null:
		fr.call("equipped_id", true)
		fr.call("refresh", ID)


func _run() -> void:
	m = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(m)
	await process_frame
	current_scene = m
	var cam0: Variant = m.get("cam")
	if is_instance_valid(cam0):
		cam0.set("capture_mouse", false)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 300000:
		var h: Variant = m.get("hub")
		var pl: Variant = m.get("player")
		if is_instance_valid(h) and bool(h.get("active")) and is_instance_valid(pl) and (pl as Node).process_mode != Node.PROCESS_MODE_DISABLED:
			break
		await process_frame
	await wait(2.0)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	player = m.get("player")
	m.get("level_ui").set("mode", "solo")
	player.call("set_realm", 3, false)
	await m.call("_enter_level", _lvl)
	while bool(m.get("_switching")):
		await process_frame
	await wait(3.0)
	var lvl: Variant = m.get("level")
	var mgr: Variant = lvl.get("raid") if lvl != null else null
	if mgr == null:
		say("FAIL 没有 raid_manager")
		quit(1)
		return
	say("进图 %s 渲染 %s 画布 %s touch=%s" % [_lvl, RenderingServer.get_current_rendering_method(), root.get_visible_rect().size, str(m.get("_touch"))])
	player.call("set_hero", "yujian")
	mgr.set("_credits", -1.0e9)
	mgr.set("_rival_t", 1.0e9)
	_clear(mgr)
	# 离出生点走开一段（出生点有保护圈 / 传送阵）
	var f0: Vector3 = player.get("cam").call("flat_forward")
	var to: Vector3 = (player as Node3D).global_position + f0 * 24.0
	to.y = float(mgr.call("_ground", to.x, to.z)) + 0.2
	(player as Node3D).global_position = to
	player.set("velocity", Vector3.ZERO)
	await wait(1.5)
	_clear(mgr)
	# ---- 1) 果键份数 ----
	var fr: Node = player.get("fruit")
	for n: int in [1, 0, 12, 120]:
		_set_cnt(n)
		fr.set("cd_t", 0.0)
		fr.set("weak_t", 0.0)
		await wait(0.6)
		await shot("cnt%d" % n)
		if n == 0:
			var ate := bool(fr.call("eat"))
			await wait(0.35)
			await shot("cnt0_press")
			say("×0 再按 吃=%s can_eat=%s out_of_copies=%s" % [str(ate), str(fr.call("can_eat")), str(fr.call("out_of_copies"))])
	# 吃掉最后一份的那一下（份数 1 → 0，角标跳）
	_set_cnt(1)
	await wait(0.4)
	var ok := bool(fr.call("eat"))
	await wait(0.1)
	await shot("cnt_eatbump")
	say("×1 吃 %s → 份数 %d bump %.2f" % [str(ok), InhStore.cnt(ID), float(fr.call("bump_k"))])
	await wait(1.0)
	await shot("cnt_eating")
	if bool(fr.get("active")):
		fr.call("end", "reset")
	fr.set("cd_t", 0.0)
	fr.set("weak_t", 0.0)
	if float(player.get("air").get("awake_t")) > 0.0:
		player.get("air").set("awake_t", 0.0)
	await wait(0.6)
	_set_cnt(3)
	# ---- 2) 地上的传承图标：四个朝向，近景 9 米 / 远景 40 米 ----
	var o: Vector3 = (player as Node3D).global_position
	var items: Array = []
	for mk: Array in InhDefs.MATS:
		items.append(InhDefs.mat_item(str(mk[0]), 1))
	for t in 5:
		items.append(InhDefs.shard_item(t, 1))
	var cam: Node = player.get("cam")
	for k in 4:
		var yaw := float(k) * PI * 0.5
		var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var side := fwd.cross(Vector3.UP).normalized()
		for dist: float in [9.0, 40.0]:
			_clear(mgr)
			(player as Node3D).global_position = o
			player.set("velocity", Vector3.ZERO)
			for i in items.size():
				var q: Vector3 = o + fwd * dist + side * ((float(i) - 3.5) * (1.9 if dist < 20.0 else 2.4) + (2.6 if dist < 20.0 else 0.0))
				q.y = float(mgr.call("_ground", q.x, q.z))
				mgr.call("_drop_item", q, items[i], 999.0)
			cam.call("snap", yaw, float(cam.get("PITCH_DEFAULT")) if dist < 20.0 else -0.1, float(cam.get("zoom")))
			await wait(1.0)
			await shot("%s_y%d" % ["near" if dist < 20.0 else "far", k])
	# ---- 3) 对照：普通单件掉落（丹丸 / 灵材 / 灵草 / 符箓）和传承图标并排 ----
	_clear(mgr)
	(player as Node3D).global_position = o
	var fwd2: Vector3 = Vector3(-sin(0.0), 0.0, -cos(0.0))
	var side2 := fwd2.cross(Vector3.UP).normalized()
	var mix: Array = []
	var Items: GDScript = load("res://scripts/raid_items.gd")
	var ri := int(mgr.get("region"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var pool: Array = []
	for tries in 20:
		pool.append_array(Items.call("roll", ri, 8, rng) as Array)
	for kind: String in ["pill", "mat", "herb", "tool"]:
		var it: Dictionary = {}
		for r: Variant in pool:
			if r is Dictionary and str((r as Dictionary).get("kind", "")) == kind:
				it = r
				break
		if it.is_empty():
			it = {"kind": kind, "tier": 2, "region": ri, "name": kind}
		mix.append(it)
	mix.append(InhDefs.mat_item("shougu", 1))
	mix.append(InhDefs.mat_item("lingjing", 1))
	mix.append(InhDefs.shard_item(4, 1))
	mix.append(InhDefs.shard_item(0, 1))
	for i in mix.size():
		var q2: Vector3 = o + fwd2 * 8.0 + side2 * ((float(i) - 3.5) * 1.9 + 2.6)
		q2.y = float(mgr.call("_ground", q2.x, q2.z))
		mgr.call("_drop_item", q2, mix[i], 999.0)
	cam.call("snap", 0.0, float(cam.get("PITCH_DEFAULT")), float(cam.get("zoom")))
	await wait(1.0)
	await shot("mix")
	var kinds := []
	for it2: Dictionary in mix:
		kinds.append(str(it2.get("kind", "")))
	say("对照摆放 %s" % str(kinds))
	# ---- 4) 神识一扫扫过地上的传承图标（--rv-shenshi）：影子网格挂在公告板四边形上会不会画成方片 ----
	if OS.get_cmdline_user_args().has("--rv-shenshi"):
		_clear(mgr)
		(player as Node3D).global_position = o
		var yaw3 := PI * 0.5
		var fwd3 := Vector3(-sin(yaw3), 0.0, -cos(yaw3))
		var side3 := fwd3.cross(Vector3.UP).normalized()
		for i in items.size():
			var q3: Vector3 = o + fwd3 * 9.0 + side3 * ((float(i) - 3.5) * 1.9 + 2.6)
			q3.y = float(mgr.call("_ground", q3.x, q3.z))
			mgr.call("_drop_item", q3, items[i], 999.0)
		cam.call("snap", yaw3, float(cam.get("PITCH_DEFAULT")), float(cam.get("zoom")))
		await wait(1.0)
		var ss: Node = mgr.get("shenshi")
		ss.set("cd_left", 0.0)
		var sc := bool(ss.call("scan"))
		say("神识 scan=%s" % str(sc))
		var tt := 0.0
		for at: float in [0.5, 1.2, 2.5, 5.0, 9.0]:
			await wait(at - tt)
			tt = at
			await shot("ss_%02d" % int(at * 10.0))
		var gn := 0
		for pk: Variant in (mgr.get("_pickups") as Array):
			if is_instance_valid(pk):
				for n: Node in (pk as Node).find_children("*", "MeshInstance3D", true, false):
					if n.has_meta("shenshi_ghost"):
						gn += 1
		say("神识影子网格挂在传承图标上 %d 个" % gn)
	say("结束")
	await wait(0.3)
	quit(0)


func _clear(mgr: Variant) -> void:
	for mb: Variant in (mgr.get("_mobs") as Array).duplicate():
		if is_instance_valid(mb):
			(mgr.get("_mobs") as Array).erase(mb)
			(mb as Node).queue_free()
	for pk0: Variant in (mgr.get("_pickups") as Array).duplicate():
		if is_instance_valid(pk0):
			(pk0 as Node).queue_free()
	(mgr.get("_pickups") as Array).clear()
