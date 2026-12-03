extends "res://_tasks/promo/shots/f_ride.gd"
## 化龙 · 驭龙的外部机位（木兰草原上空，飞在树冠以上）：贴地仰拍掠过头顶 / 侧面跟拍 / 迎面 / 背后追拍俯冲。

func run() -> void:
	lib_init()
	var fld: Dictionary = await open_field(4, 0)
	ui_hide()
	f = fld["f"]
	side = fld["side"]
	sun = fld["sun"]
	var base: Vector3 = fld["base"]
	inh_set(HUALONG, 30, 4)
	await wait(0.5)
	stand(base, f)
	await wait(0.6)
	cam_off()
	var rode := await join_ride()
	say("rode=%s" % str(rode))
	await wait(0.8)
	# ---- A：贴地仰拍，神龙低空游来、从头顶掠过、远去 ----
	var cpos: Vector3 = on_floor(base + sun * 6.0, 0.9)
	ride_place(on_floor(base - f * 62.0, 12.0), f)
	keys(["move_forward"], true)
	await wait(0.9)
	cam_fn(func(_t: float) -> Dictionary:
		return {"pos": cpos, "look": head() - hv() * 4.0 + Vector3(0, 0.5, 0), "fov": 64.0})
	await frames(6)
	clip("f_dr_flyover")
	await wait(5.4)
	clip_end()
	# ---- B：侧面跟拍（顺光，整条龙横在天上）----
	ride_place(on_floor(base - f * 70.0, 24.0), f)
	await wait(0.9)
	cam_fn(func(t: float) -> Dictionary:
		var h := head()
		var d := hv()
		var u := ease_io(t / 5.5)
		return {"pos": h + sun * lerpf(21.0, 14.0, u) - d * lerpf(1.0, 7.0, u) + Vector3(0, lerpf(-5.0, -1.5, u), 0), "look": h - d * lerpf(7.5, 4.0, u), "fov": 58.0})
	await frames(6)
	clip("f_dr_side_sun")
	await wait(2.6)
	keys(["sprint"], true)
	await wait(3.0)
	clip_end()
	keys(["sprint"], false)
	# ---- C：侧面跟拍（逆光，晚霞衬着龙的剪影和金边）----
	ride_place(on_floor(base - f * 70.0, 24.0), f)
	await wait(0.9)
	cam_fn(func(t: float) -> Dictionary:
		var h := head()
		var d := hv()
		var u := ease_io(t / 5.0)
		return {"pos": h - sun * lerpf(17.0, 22.0, u) - d * lerpf(9.0, 3.0, u) + Vector3(0, lerpf(-3.0, -6.0, u), 0), "look": h - d * 6.0, "fov": 56.0})
	await frames(6)
	clip("f_dr_side_back")
	await wait(5.0)
	clip_end()
	# ---- D：迎面（龙头冲着镜头，镜头后退）----
	ride_place(on_floor(base - f * 60.0, 24.0), f)
	await wait(0.9)
	cam_fn(func(t: float) -> Dictionary:
		var h := head()
		var d := hv()
		var sd := d.cross(Vector3.UP).normalized()
		return {"pos": h + d * lerpf(17.0, 8.5, ease_io(t / 4.5)) + sd * 2.6 + Vector3(0, -1.8, 0), "look": h + Vector3(0, 0.3, 0), "fov": 54.0})
	await frames(6)
	clip("f_dr_front")
	await wait(4.5)
	clip_end()
	# ---- E：背后追拍，疾游 + 转弯 + 俯冲贴地 ----
	ride_place(on_floor(base - f * 90.0, 30.0), f)
	await wait(0.9)
	cam_fn(func(_t: float) -> Dictionary:
		var h := head()
		var d := hv()
		var sd := d.cross(Vector3.UP).normalized()
		return {"pos": h - d * 26.0 + sd * 5.0 + Vector3(0, 7.5, 0), "look": h + d * 10.0, "fov": 66.0})
	await frames(6)
	clip("f_dr_chase")
	keys(["sprint"], true)
	await wait(1.4)
	ride_pitch = -0.44 - 0.12 - 0.3
	await ride_turn(0.9, 1.6)
	await wait(0.6)
	ride_pitch = -0.44
	await ride_turn(-1.2, 1.8)
	await wait(0.8)
	clip_end()
	keys(["sprint", "move_forward"], false)
