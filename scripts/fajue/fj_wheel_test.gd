extends "res://scripts/xiu_map_selftest.gd"
## 法诀 · 风火轮跟随的自检（2026-12-04）：`-- --fj-wheel [--touch]`（main.gd 的探针表）。
## 木兰草原里：站着 3 秒量上下浮动；往前跑 2 秒（8 米 / 秒）量落后多远、有没有超出拴绳；停下量多久回到位；
## 瞬移 30 米看是不是直接贴回去。截图 _shots/preview/fj_wheel_*.jpg（待机 / 跑动中 / 刚停 / 放一发）。故意不写 class_name。

const FjStore := preload("res://scripts/fajue/fj_store.gd")


func _run() -> void:
	await wait(1.5)
	player = m.get("player")
	cam = m.get("cam")
	arg = "mulan"
	FjStore.set_own_all(true)
	FjStore.force(["tri", "sword", "ice"], 3)
	if await enter(3):
		await _steps()
	say("总计 失败 %d 项（通过 %d 项，用时 %.0f 秒）" % [fails, passes, float(Time.get_ticks_msec() - _t0) / 1000.0])
	await wait(0.5)
	get_tree().quit(0 if fails == 0 else 1)


func _shot(tag: String) -> void:
	if DisplayServer.get_name() != "headless":
		await m.call("_shot", "fj_wheel_" + tag)


func _want(w: Node3D) -> Vector3:
	var c: Vector3 = w.get("center_fn").call()
	return c + (w.call("_right") as Vector3) * float(w.get("SIDE")) + Vector3(0.0, float(w.get("UPY")), 0.0) - (w.call("_flat") as Vector3) * float(w.get("BACK"))


func _steps() -> void:
	keep = true
	await hush()
	if player.has_method("set_weapon"):
		player.call("set_weapon", "fajue", true, true)      # 2026-12-03 起法诀是三把武器之一：拿在手里才挂风火轮
	var fj: Node = player.get("fajue")
	fj.call("reload")
	await wait(1.0)
	var w: Node3D = fj.get("wheel")
	check("有风火轮、用的是自写材质", w != null and w.get("_wheel") != null and (w.get("_ov") as ShaderMaterial).shader.resource_path.ends_with("fj_wheel.gdshader"), "")
	# 1 待机浮动
	var ys: Array = []
	for i in 90:
		await get_tree().process_frame
		ys.append(w.global_position.y - _want(w).y)
	var amp := float(ys.max()) - float(ys.min())
	check("待机上下浮动", amp > 0.15 and amp < 0.4, "上下 %.2f 米" % amp)
	await _shot("1_idle")
	# 2 往前跑：每帧挪 8 米 / 秒（照镜头前方）
	var fwd: Vector3 = cam.flat_forward()
	var maxlag := 0.0
	var t := 0.0
	var shot_done := false
	var dt := 1.0 / 60.0
	while t < 2.0:
		# 先挪人、再等一帧让轮子跟（量的是轮子这一帧算完以后落后多少）
		var p := player.global_position + fwd * 8.0 * dt
		p.y = float(mgr.call("_floor", p.x, p.z, p.y + 2.0)) + 0.02
		player.global_position = p
		await get_tree().process_frame
		dt = get_process_delta_time()
		t += dt
		var lag := Vector2(w.global_position.x - _want(w).x, w.global_position.z - _want(w).z).length()
		maxlag = maxf(maxlag, lag)
		if t > 1.0 and not shot_done:
			shot_done = true
			await _shot("2_run")
	check("跑动时落在后面、不超过拴绳", maxlag > 0.12 and maxlag <= float(w.get("LEASH")) + 0.05, "最多落后 %.2f 米（拴绳 %.1f）" % [maxlag, float(w.get("LEASH"))])
	# 3 停下
	var t2 := 0.0
	var settle := -1.0
	await _shot("3_stop")
	while t2 < 2.0:
		await get_tree().process_frame
		t2 += get_process_delta_time()
		var d := Vector2(w.global_position.x - _want(w).x, w.global_position.z - _want(w).z).length()
		if d < 0.05 and settle < 0.0:
			settle = t2
	check("停下后回到位", settle > 0.0 and settle < 1.2, "%.2f 秒" % settle)
	# 4 瞬移
	player.global_position += Vector3(30.0, 0.0, 0.0)
	await get_tree().process_frame
	await get_tree().process_frame
	var dj := w.global_position.distance_to(_want(w))
	check("瞬移直接贴回去", dj < 0.6, "差 %.2f 米" % dj)
	# 5 放一发看光
	await wait(0.6)
	fj.set("cd", 0.0)
	player.mp = player.mp_max()
	fj.call("press")
	await wait(0.08)
	await _shot("4_cast")
	keep = false
