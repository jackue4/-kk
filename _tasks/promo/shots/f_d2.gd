extends "res://_tasks/promo/shots/f_lib.gd"
## 化龙 · 驭龙（木兰草原）：英雄觉醒 → 觉醒中开传承 → 22 米神龙从身后升起、骑上 → 游动（游戏远机位 + 外部机位：掠过头顶 / 侧面跟拍 / 迎面）

var f := Vector3.FORWARD
var side := Vector3.RIGHT
var ride_yaw := INF          # 每帧把跟随机位的朝向钉在这（驭龙按镜头朝向转弯）
var ride_pitch := -0.44      # dragon_rider.P0 = 平飞

func _process(delta: float) -> bool:
	if ride_yaw != INF and P != null and rider() != null:
		P.cam.yaw = ride_yaw
		P.cam.pitch = ride_pitch
	return super._process(delta)


func head() -> Vector3:
	return P.center()


func hv() -> Vector3:
	var r := rider()
	return dir_of(float(r.get("h_yaw"))) if r != null else f


## 驭龙中把龙头瞬移到 at、朝 dir
func ride_place(at: Vector3, dir: Vector3) -> void:
	var r := rider()
	P.global_position = at - Vector3.UP * 0.95
	P.velocity = Vector3.ZERO
	if r != null:
		r.set("h_yaw", yaw_of(dir))
		r.set("h_pitch", 0.0)
		r.set("spd", 0.0)
		r.call("warp_reset")
	ride_yaw = yaw_of(dir)
	P.cam.snap(ride_yaw, ride_pitch, P.cam.zoom)


func keys(list: Array, on: bool) -> void:
	for a: String in list:
		if on:
			Input.action_press(a)
		else:
			Input.action_release(a)


func run() -> void:
	lib_init()
	var fld: Dictionary = await open_field(4, 0)
	ui_hide()
	f = fld["f"]
	side = fld["side"]
	var base: Vector3 = fld["base"]
	await wait(0.5)
	var mgr = fld["mgr"]
	inh_set(HUALONG, 30, 4)
	await wait(0.5)
	var pk := spawn_mobs(mgr, base + f * 16.0, 6, 1, 5.0, 300.0)
	stand(base, f)
	await wait(0.8)
	# ---- 英雄觉醒 → 觉醒中开传承 → 骑上（全用游戏自己的镜头）----
	cam_off()
	clip("f_d_join")
	await wait(0.3)
	var aw := awaken()
	await wait(2.3)
	to_idle()
	var ok := eat()
	say("awaken=%s eat=%s joined=%s" % [str(aw), str(ok), str(P.fruit.get("awake_joined"))])
	var rode := await wait_until(func() -> bool: return rider() != null and int(rider().get("ph")) == 2, 7.0)
	say("rode=%s" % str(rode))
	ride_yaw = yaw_of(f)
	await wait(0.6)
	# ---- 游戏远机位：前进 → 右转 → 升 → 疾游 ----
	keys(["move_forward"], true)
	await wait(2.2)
	var y0 := ride_yaw
	for i in 120:
		ride_yaw = y0 - 1.3 * ease_io(float(i) / 119.0)
		await frames(1)
	keys(["jump"], true)
	await wait(1.0)
	keys(["jump"], false)
	keys(["sprint"], true)
	await wait(2.0)
	keys(["sprint", "move_forward"], false)
	await wait(0.8)
	clip_end()
	say("pos=%s alt=%.1f" % [str(P.global_position), P.global_position.y - floor_y(P.global_position.x, P.global_position.z)])
	# ---- 外部机位 A：贴地仰拍，神龙从远处游来、掠过头顶 ----
	var cpos: Vector3 = on_floor(base + side * 7.0, 1.1)
	ride_place(on_floor(base - f * 85.0, 11.0), f)
	await wait(0.4)
	cam_fn(func(_t: float) -> Dictionary:
		var h := head() - hv() * 5.0
		return {"pos": cpos, "look": h, "fov": 62.0})
	keys(["move_forward", "sprint"], true)
	await frames(6)
	clip("f_d_ride_flyover")
	await wait(4.6)
	clip_end()
	keys(["sprint"], false)
	# ---- 外部机位 B：侧面跟拍（整条龙横在画面里）----
	ride_place(on_floor(base - f * 60.0, 9.0), f)
	await wait(0.3)
	cam_fn(func(t: float) -> Dictionary:
		var h := head()
		var d := hv()
		var sd := d.cross(Vector3.UP).normalized()
		var u := ease_io(t / 5.0)
		return {"pos": h + sd * lerpf(20.0, 13.0, u) - d * lerpf(2.0, 8.0, u) + Vector3(0, lerpf(-3.0, 1.0, u), 0), "look": h - d * lerpf(7.0, 3.0, u), "fov": 60.0})
	await frames(6)
	clip("f_d_ride_side")
	await wait(2.4)
	keys(["sprint"], true)
	await wait(2.6)
	clip_end()
	keys(["sprint"], false)
	# ---- 外部机位 C：迎面（龙头冲着镜头游，镜头后退）----
	ride_place(on_floor(base - f * 50.0, 7.0), f)
	await wait(0.3)
	cam_fn(func(t: float) -> Dictionary:
		var h := head()
		var d := hv()
		var sd := d.cross(Vector3.UP).normalized()
		return {"pos": h + d * lerpf(15.0, 9.0, ease_io(t / 4.0)) + sd * 3.0 + Vector3(0, -1.6, 0), "look": h + Vector3(0, 0.4, 0), "fov": 56.0})
	await frames(6)
	clip("f_d_ride_front")
	await wait(4.0)
	clip_end()
	keys(["move_forward"], false)
