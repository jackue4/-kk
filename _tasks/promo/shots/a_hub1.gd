extends "res://_tasks/promo/promo_base.gd"
## 主城线 1：主城定场（云海浮岛远景 / 贴地掠过莲池樱花 / 广场仰摇到星球 / 主角从南口进城）

func go(pos: Vector3, yaw: float) -> void:
	player.call("force_ground")
	player.global_position = pos
	player.set("velocity", Vector3.ZERO)
	player.call("face_now", yaw)
	cam.call("snap", yaw, -0.26, 8.0)


func run() -> void:
	var hub: Node = m.get("hub")
	ui_hide()
	(hub.get("_ui") as CanvasLayer).offset = Vector2(0, 9000)      # 主城自己的提示条（电影镜头里不要）
	await wait(1.0)
	# ---- 远景：云海里的浮岛，侧向滑过去 ----
	player.visible = false
	cam_path([
		{"pos": Vector3(-300, 46, 250), "look": Vector3(0, 34, -70), "fov": 36.0},
		{"pos": Vector3(-190, 58, 260), "look": Vector3(0, 28, -70), "fov": 38.0},
		{"pos": Vector3(-80, 70, 235), "look": Vector3(0, 22, -60), "fov": 41.0},
	], 9.0, "lin")
	await frames(4)
	clip("a_hub_far")
	await wait(9.0)
	# ---- 贴地掠过：莲池 → 拱桥 → 樱花 → 灵泉 ----
	cam_path([
		{"pos": Vector3(-66, 4.5, 66), "look": Vector3(-40, 2.5, 44), "fov": 58.0},
		{"pos": Vector3(-44, 4.2, 50), "look": Vector3(-16, 5.0, 22), "fov": 56.0},
		{"pos": Vector3(-24, 5.5, 30), "look": Vector3(0, 9.0, 0), "fov": 54.0},
		{"pos": Vector3(-12, 8.0, 17), "look": Vector3(0, 11.5, 0), "fov": 50.0},
	], 8.0, "io")
	await frames(4)
	clip("a_hub_low")
	await wait(8.0)
	# ---- 商店街：沿着摊位低机位滑过去 ----
	cam_path([
		{"pos": Vector3(-12, 3.4, 10), "look": Vector3(-44, 3.5, -12), "fov": 50.0},
		{"pos": Vector3(-20, 3.0, 2), "look": Vector3(-46, 3.5, -14), "fov": 50.0},
		{"pos": Vector3(-27, 2.8, -5), "look": Vector3(-48, 3.8, -15), "fov": 48.0},
	], 6.0, "io")
	await frames(4)
	clip("a_hub_street")
	await wait(6.0)
	clip_end()
	# ---- 仰望星球：主角站在广场上，镜头从身后低处升起来，天上是木兰星和沙海星 ----
	player.visible = true
	go(Vector3(-6.0, 0.1, 30.0), -0.5)
	await wait(0.5)
	var hp0 := player.global_position
	Input.action_press("move_forward")
	cam_path([
		{"pos": hp0 + Vector3(-3.6, 0.9, 5.4), "look": hp0 + Vector3(3.0, 2.2, -8.0), "fov": 62.0},
		{"pos": hp0 + Vector3(-3.0, 1.2, 4.4), "look": hp0 + Vector3(40.0, 34.0, -80.0), "fov": 66.0},
		{"pos": hp0 + Vector3(-2.2, 1.5, 3.6), "look": hp0 + Vector3(60.0, 62.0, -90.0), "fov": 70.0},
	], 8.0, "io")
	await frames(4)
	clip("a_hub_gaze")
	await wait(1.4)
	Input.action_release("move_forward")
	await wait(6.6)
	clip_end()
	# ---- 主角从南口进城 ----
	player.visible = true
	go(Vector3(0, 0.1, 88), 0.0)
	await wait(0.4)
	Input.action_press("move_forward")
	await wait(1.0)
	# 机位一：前侧低机位，退着拍（看得到脸，人在跑）
	cam_follow(player, Vector3(2.4, 0.9, -5.2), Vector3(0, 1.0, 0), 42.0, 0.12)
	await frames(4)
	await wait(0.4)
	clip("a_hub_walk_front")
	await wait(3.0)
	# 机位二：身后低机位跟拍，前面是主城和木兰星，最后摇臂升起来
	var st := {"t": 0.0}
	cam_fn(func(t: float) -> Dictionary:
		var u := clampf((t - 2.2) / 3.6, 0.0, 1.0)
		u = u * u * (3.0 - 2.0 * u)
		var pp: Vector3 = player.global_position
		return {"pos": pp + Vector3(lerpf(-1.5, -3.0, u), lerpf(0.7, 9.0, u), lerpf(4.6, 12.0, u)),
				"look": pp + Vector3(0, lerpf(1.6, 3.0, u), lerpf(-6.0, -22.0, u)), "fov": lerpf(50.0, 56.0, u)})
	await frames(4)
	clip("a_hub_walk_back")
	await wait(6.2)
	clip_end()
	Input.action_release("move_forward")
	say("hero at %s" % str(player.global_position))
