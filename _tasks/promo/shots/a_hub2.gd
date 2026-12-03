extends "res://_tasks/promo/promo_base.gd"
## 主城线 1 补拍：广场仰摇到星球（主角在前景往北走）、岛外仰拍瀑布

static func dir(az_deg: float, el_deg: float) -> Vector3:
	var az := deg_to_rad(az_deg)
	var el := deg_to_rad(el_deg)
	return Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el))      # az 0 = 北（−Z），往东为正


func run() -> void:
	var hub: Node = m.get("hub")
	ui_hide()
	(hub.get("_ui") as CanvasLayer).offset = Vector2(0, 9000)
	await wait(1.0)
	# ---- 仰摇：主角从灵泉东侧往北走，镜头从身后低处抬起，先到拱门上方的木兰星，再摇到东边高处的沙海星 ----
	player.call("force_ground")
	player.global_position = Vector3(13.0, 0.1, 19.0)
	player.set("velocity", Vector3.ZERO)
	player.call("face_now", 0.0)
	cam.call("snap", 0.0, -0.26, 8.0)
	await wait(0.4)
	var p0 := player.global_position + Vector3(1.9, 0.8, 5.2)
	var keys := [[0.0, 0.0, 3.0], [3.2, 2.0, 13.0], [8.6, 68.0, 36.0]]      # [时刻, 方位, 仰角]
	cam_fn(func(t: float) -> Dictionary:
		var az := 0.0
		var el := 0.0
		if t <= float(keys[1][0]):
			var u := ease_io(t / float(keys[1][0]))
			az = lerpf(keys[0][1], keys[1][1], u)
			el = lerpf(keys[0][2], keys[1][2], u)
		else:
			var u2 := ease_io((t - float(keys[1][0]) - 0.5) / (float(keys[2][0]) - float(keys[1][0]) - 0.5))
			az = lerpf(keys[1][1], keys[2][1], u2)
			el = lerpf(keys[1][2], keys[2][2], u2)
		var pos := p0 + Vector3(0.0, 0.35, -0.5) * t
		return {"pos": pos, "look": pos + dir(az, el) * 50.0, "fov": lerpf(58.0, 52.0, clampf(t / 8.6, 0.0, 1.0))})
	Input.action_press("move_forward")
	await frames(4)
	clip("a_hub_gaze")
	await wait(2.6)
	Input.action_release("move_forward")
	await wait(7.0)
	clip_end()
	# ---- 岛外仰拍瀑布：从岛沿下面升上来 ----
	player.visible = false
	cam_path([
		{"pos": Vector3(-84, -14, 86), "look": Vector3(-48, -2, 50), "fov": 52.0},
		{"pos": Vector3(-80, -4, 90), "look": Vector3(-44, 2, 46), "fov": 52.0},
		{"pos": Vector3(-70, 8, 92), "look": Vector3(-36, 6, 40), "fov": 50.0},
	], 8.0, "io")
	await frames(4)
	clip("a_hub_fall")
	await wait(8.0)
	clip_end()
