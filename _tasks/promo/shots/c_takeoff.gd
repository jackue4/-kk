extends "res://_tasks/promo/shots/c_base.gd"
## 主城起飞 → 冲出粉紫天空进星海（星球就是关卡）

func setup_profile() -> void:
	# 星球的境界锁（屏障、压暗、名字下的「××期方能飞抵」）看的是存档境界，不是主角身上临时设的：存档直接写成化神
	Profile.call("data")["realm"] = 4


func run() -> void:
	var hub: Node = m.get("hub")
	set_realm(4)
	ui_hide()
	await wait(0.6)
	var g := float(hub.call("ground", 0.0, 40.0))
	m.call("_place_in_hub", Vector3(0.0, g + 0.05, 40.0), 0.0)
	await wait(0.4)
	var P: GDScript = load("res://scripts/hub_planets.gd")
	var desert: Vector3 = P.call("planet_pos", 1)
	var p0: Vector3 = player.global_position

	# ---- A 肩后低机位：主角望着城门上方的木兰星，起飞，镜头跟着摇上去 ----
	var st := {"l": p0 + Vector3(-0.6, 2.0, -6.0)}
	var eye := p0 + Vector3(1.5, 0.45, 3.1)
	cam_fn(func(t: float) -> Dictionary:
		var want: Vector3 = p0 + Vector3(-0.6, 2.0, -6.0)
		var k := 0.14
		if t > 1.6:
			want = player.global_position + Vector3(0, 1.0, 0)
			k = 0.4
		st["l"] = (st["l"] as Vector3).lerp(want, k)
		return {"pos": eye, "look": st["l"], "fov": lerpf(44.0, 62.0, ease_io((t - 1.6) / 1.2))})
	await frames(4)
	clip("c_takeoff_low")
	await wait(1.6)
	var dir := (Vector3(0.0, 260.0, -420.0) - p0).normalized()
	player.call("toggle_flight")
	fly(dir, false, false)
	await wait(2.4)
	clip_end()
	fly_stop()

	# ---- C 星海全景：主城浮岛在脚下，木兰星正前、沙海星右上；一道遁光从岛上升起 ----
	player.call("force_ground")
	m.call("_place_in_hub", Vector3(0.0, g + 0.05, 30.0), 0.0)
	await wait(0.3)
	cam_move({"pos": Vector3(-40.0, 250.0, 560.0), "look": Vector3(60.0, 150.0, -300.0), "fov": 60.0},
			{"pos": Vector3(20.0, 300.0, 470.0), "look": Vector3(80.0, 190.0, -300.0), "fov": 56.0}, 8.0, "io")
	await frames(4)
	clip("c_space_wide")
	await wait(1.2)
	player.call("toggle_flight")
	fly(Vector3(0.0, 1.0, -0.12).normalized(), false, false)      # 几乎笔直往上：离每颗星的跃迁圈都远
	await wait(5.8)
	clip_end()
	fly_stop()

	# ---- B 追在遁光身后往上冲：粉紫天空褪成星空，沙海星在正前方，飞到跟前黑洞撕开（之后就进图了，放最后）----
	player.call("force_ground")
	m.call("_place_in_hub", Vector3(0.0, g + 0.05, 30.0), 0.0)
	await wait(0.3)
	player.call("toggle_flight")
	await wait(0.7)
	player.global_position = Vector3(-300.0, 20.0, 250.0)
	player.set("velocity", Vector3.ZERO)
	var d2 := (desert - player.global_position).normalized()
	fly(d2, false, false)
	var side := d2.cross(Vector3.UP).normalized()
	var up := side.cross(d2).normalized()
	var s2 := {"p": Vector3.INF}
	cam_fn(func(t: float) -> Dictionary:
		var back := lerpf(7.0, 12.0, ease_io(t / 3.0))
		var want: Vector3 = player.global_position - d2 * back + up * 2.2 + side * lerpf(3.4, -1.5, ease_io(t / 5.0))
		if (s2["p"] as Vector3) == Vector3.INF:
			s2["p"] = want
		s2["p"] = (s2["p"] as Vector3).lerp(want, 0.4)
		return {"pos": s2["p"], "look": player.global_position + d2 * 60.0 + up * 4.0, "fov": lerpf(62.0, 78.0, ease_io(t / 2.5))})
	await wait(0.6)
	clip("c_takeoff_chase")
	var jump: Node = m.get_node_or_null("SpaceJump")
	await wait_until(func() -> bool: return String(jump.get("phase")) != "", 9.0)
	await wait(1.1)
	clip_end()
