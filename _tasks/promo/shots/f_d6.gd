extends "res://_tasks/promo/shots/f_lib.gd"
## 化龙 · 人形半龙的四招打野怪（木兰草原，近机位版）：龙息横扫（肩后 / 迎面）→ 龙爪突进上撩（贴身跟拍）→ 神龙摆尾（近环绕 + 掉落被吸过来）→ 召龙（仰拍龙起 + 跟拍飞龙）。
## 每段换一块没被打烂的地面。

var f := Vector3.FORWARD
var side := Vector3.RIGHT
var sun := Vector3.RIGHT
var mgr
var base := Vector3.ZERO
var burn := {}


func slow(list: Array, spd: float) -> void:
	for mb in list:
		if is_instance_valid(mb):
			mb.set("_spd", spd)


## 一排怪（沿 side 方向摆开 width 米宽、前后错开一点）
func line_mobs(center: Vector3, n: int, width: float, hp_k: float, seed: int, elite_n := 0) -> Array:
	var out: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for i in n:
		var t := (float(i) / float(maxi(n - 1, 1)) - 0.5) * width
		var q := center + side * t + f * rng.randf_range(-2.2, 2.2)
		out.append_array(spawn_mobs(mgr, q, 1, 1 if i < elite_n else 0, 0.0, hp_k, seed + i))
	return out


## 龙息烧到的怪：在火流方向 ±0.2 弧度、19 米内累计烧够 need 秒就倒
func burn_tick(list: Array, need: float) -> void:
	var br = P.kit.get("_br")
	if not (br is Dictionary) or (br as Dictionary).is_empty():
		return
	var d := dir_of(float(br["yaw"]))
	for mb in list:
		if not is_instance_valid(mb) or not bool(mb.is_alive()):
			continue
		var to: Vector3 = (mb as Node3D).global_position - P.global_position
		to.y = 0.0
		if to.length() < 19.0 and to.length() > 0.5 and to.normalized().dot(d) > 0.975:
			var id := (mb as Node).get_instance_id()
			burn[id] = float(burn.get(id, 0.0)) + 1.0 / FPS
			if float(burn[id]) >= need:
				kill_mobs([mb])


func breath_sweep(pk: Array, dur: float, amp: float, yaw0: float) -> void:
	act("air_shot", true)
	var n := int(dur * FPS)
	for i in n:
		var u := float(i) / float(n)
		P.cam.yaw = yaw0 + amp * sin(u * TAU * 0.75 + 0.6)
		burn_tick(pk, 0.45)
		await frames(1)
	act("air_shot", false)


func run() -> void:
	lib_init()
	var fld: Dictionary = await open_field(4, 0)
	ui_hide()
	f = fld["f"]
	side = fld["side"]
	sun = fld["sun"]
	mgr = fld["mgr"]
	base = fld["base"]
	inh_set(HUALONG, 30, 4)
	await wait(0.5)
	# 先在场地一角把传承开了（登场演出不录，免得把主场地砸出坑）
	var b0 := base - f * 20.0 + side * 18.0
	stand(b0, f)
	await wait(0.5)
	eat()
	await wait(3.6)
	var yaw_f := yaw_of(f)
	# ---- 1. 龙息横扫 · 肩后 ----
	var b1 := base - f * 8.0
	cds_clear()
	stand(b1, f)
	var pk := line_mobs(b1 + f * 14.0, 9, 17.0, 300.0, 51, 1)
	slow(pk, 0.7)
	await wait(0.5)
	var pc: Vector3 = P.global_position
	cam_move({"pos": pc - f * 3.4 + sun * 1.7 + Vector3(0, 1.3, 0), "look": pc + f * 9.0 + Vector3(0, 0.9, 0), "fov": 64.0},
			{"pos": pc - f * 4.4 + sun * 2.3 + Vector3(0, 1.9, 0), "look": pc + f * 10.0 + Vector3(0, 0.7, 0), "fov": 60.0}, 4.2)
	await frames(4)
	clip("f_d6_breath_ots")
	await wait(0.4)
	await breath_sweep(pk, 3.0, 0.5, yaw_f)
	await wait(0.3)
	kill_mobs(pk)
	await wait(1.1)
	clip_end()
	# ---- 2. 龙息 · 迎面低机位（火流冲着镜头来）----
	clear_mobs(mgr)
	cds_clear()
	burn.clear()
	var b2 := base - f * 8.0 + side * 17.0
	stand(b2, f)
	pk = line_mobs(b2 + f * 12.0, 7, 9.0, 300.0, 61)
	slow(pk, 0.5)
	await wait(0.5)
	pc = P.global_position
	cam_move({"pos": pc + f * 10.5 + sun * 2.6 + Vector3(0, -0.1, 0), "look": pc + Vector3(0, 1.0, 0), "fov": 42.0},
			{"pos": pc + f * 8.5 + sun * 2.0 + Vector3(0, 0.2, 0), "look": pc + Vector3(0, 1.0, 0), "fov": 44.0}, 3.6)
	await frames(4)
	clip("f_d6_breath_front")
	await wait(0.4)
	await breath_sweep(pk, 2.6, 0.22, yaw_f)
	await wait(0.2)
	kill_mobs(pk)
	await wait(1.0)
	clip_end()
	# ---- 3. 龙爪：瞬身突进三道爪痕 + 上撩（贴身跟拍）----
	clear_mobs(mgr)
	cds_clear()
	var b3 := base - f * 8.0 - side * 17.0
	stand(b3, f)
	pk = spawn_mobs(mgr, b3 + f * 10.0, 3, 1, 2.0, 300.0, 71)
	slow(pk, 0.3)
	await wait(0.5)
	P.air.target = pk[0]
	cam_follow(P, sun * 4.6 + f * 1.5 + Vector3(0, 0.9, 0), Vector3(0, 1.3, 0) + f * 1.0, 60.0, 0.16)
	await frames(4)
	clip("f_d6_claw")
	await wait(0.5)
	skill(1)
	await wait(0.34)
	skill(1)
	await wait(0.75)
	kill_mobs(pk)
	await wait(1.6)
	clip_end()
	# ---- 4. 神龙摆尾：被围住，一尾扫开；掉的传承材料被吸过来 ----
	clear_mobs(mgr)
	cds_clear()
	var b4 := base + f * 10.0
	stand(b4, f)
	pk = spawn_mobs(mgr, b4, 8, 1, 5.5, 300.0, 81)
	await wait(1.1)
	cam_orbit(P, 7.5, 6.0, 3.4, 2.2, yaw_of(sun) + PI - 0.6, yaw_of(sun) + PI + 0.5, 4.6, 58.0, 54.0, 0.9)
	await frames(4)
	clip("f_d6_tail")
	await wait(0.4)
	skill(2)
	await wait(0.5)
	kill_mobs(pk)
	await wait(3.6)
	clip_end()
	# ---- 5. 召龙：仰拍十五米灵体飞龙从身后窜起，再跟着它追怪 ----
	clear_mobs(mgr)
	cds_clear()
	var b5 := base + f * 10.0 + side * 18.0
	stand(b5, f)
	pk = spawn_mobs(mgr, b5 + f * 17.0, 7, 1, 6.0, 10.0, 91)
	slow(pk, 1.2)
	await wait(0.5)
	pc = P.global_position
	cam_move({"pos": pc + f * 5.5 + sun * 3.0 + Vector3(0, 0.2, 0), "look": pc - f * 1.0 + Vector3(0, 3.0, 0), "fov": 64.0},
			{"pos": pc + f * 7.0 + sun * 4.5 + Vector3(0, 0.5, 0), "look": pc + Vector3(0, 6.5, 0), "fov": 66.0}, 2.2)
	await frames(4)
	clip("f_d6_summon_rise")
	await wait(0.4)
	skill(3)
	await wait(2.4)
	clip_end()
	var st := {"p": Vector3.INF}
	cam_fn(func(_t: float) -> Dictionary:
		var s = P.kit.call("summon_node") if P.kit.has_method("summon_node") else null
		var tp: Vector3 = (s as Node3D).global_position if is_instance_valid(s) else P.global_position + Vector3(0, 3.0, 0)
		if s != null and is_instance_valid(s) and s.get("_head") is Vector3 and (s.get("_head") as Vector3).length() > 0.1:
			tp = s.get("_head")
		if (st["p"] as Vector3) == Vector3.INF:
			st["p"] = tp
		st["p"] = (st["p"] as Vector3).lerp(tp, 0.08)
		var c: Vector3 = st["p"]
		return {"pos": Vector3(c.x, floor_y(c.x, c.z) + 1.2, c.z) + sun * 13.0 - f * 3.0, "look": c, "fov": 58.0})
	await frames(4)
	clip("f_d6_summon_fight")
	await wait(5.4)
	clip_end()
	say("summon alive=%d" % alive_n(pk))
