extends "res://_tasks/promo/shots/f_lib.gd"
## 化龙 · 补拍（木兰草原，干净地面）：灵体龙绕身的定妆环绕 → 神龙摆尾扫开一圈怪 → 召龙（仰拍龙起，接着跟拍它打怪）。

var f := Vector3.FORWARD
var side := Vector3.RIGHT
var sun := Vector3.RIGHT
var mgr
var base := Vector3.ZERO


func slow(list: Array, spd: float) -> void:
	for mb in list:
		if is_instance_valid(mb):
			mb.set("_spd", spd)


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
	# 在场地远角开传承（那一下会砸坑）
	stand(base + f * 23.0, f)
	await wait(0.5)
	eat()
	await wait(3.6)
	# ---- 1. 定妆：半龙形态站定，灵体龙绕身盘旋（低机位慢环绕）----
	var a1 := base - side * 20.0 - f * 14.0
	stand(a1, -sun)
	await wait(0.8)
	cam_orbit(P, 4.6, 3.6, 0.5, 1.1, yaw_of(sun) + PI - 0.7, yaw_of(sun) + PI + 0.5, 5.0, 50.0, 46.0, 1.25)
	await frames(4)
	clip("f_d7_idle")
	await wait(5.0)
	clip_end()
	# ---- 2. 神龙摆尾：被围住，一尾扫开 ----
	cds_clear()
	stand(a1, f)
	var pk := spawn_mobs(mgr, a1, 8, 1, 5.5, 300.0, 181)
	await wait(1.1)
	cam_orbit(P, 8.0, 6.2, 3.6, 2.4, yaw_of(sun) + PI - 0.6, yaw_of(sun) + PI + 0.3, 3.4, 58.0, 54.0, 0.9)
	await frames(4)
	clip("f_d7_tail")
	await wait(0.4)
	skill(2)
	await wait(0.5)
	kill_mobs(pk)
	await wait(2.4)
	clip_end()
	# ---- 3. 召龙：仰拍十五米灵体飞龙从身后窜起 → 跟拍它追着怪打 ----
	clear_mobs(mgr)
	cds_clear()
	var a2 := base + side * 20.0 - f * 14.0
	stand(a2, f)
	pk = spawn_mobs(mgr, a2 + f * 18.0, 7, 1, 6.0, 10.0, 191)
	slow(pk, 1.0)
	await wait(0.5)
	var pc: Vector3 = P.global_position
	var st := {"p": Vector3.INF, "k": 0.0}
	var c0 := pc + f * 5.0 + sun * 3.2 + Vector3(0, 0.25, 0)
	cam_fn(func(t: float) -> Dictionary:
		var s = P.kit.call("summon_node") if P.kit.has_method("summon_node") else null
		var hp: Vector3 = pc + Vector3(0, 2.5, 0)
		if s != null and is_instance_valid(s) and s.get("_head") is Vector3 and (s.get("_head") as Vector3).length() > 0.1:
			hp = s.get("_head")
		if (st["p"] as Vector3) == Vector3.INF:
			st["p"] = hp
		st["p"] = (st["p"] as Vector3).lerp(hp, 0.07)
		var c: Vector3 = st["p"]
		# 前 2.2 秒钉在人前方贴地仰拍；之后 1.2 秒滑到「跟着龙」的侧面机位
		var k := ease_io((t - 2.2) / 1.2)
		var follow := Vector3(c.x, floor_y(c.x, c.z) + 1.4, c.z) + sun * 12.0 - f * 2.0
		var look0 := (pc + Vector3(0, 1.4, 0)).lerp(c, clampf(t / 1.2, 0.0, 0.8))
		return {"pos": c0.lerp(follow, k), "look": look0.lerp(c, k), "fov": lerpf(66.0, 58.0, k)})
	await frames(4)
	clip("f_d7_summon")
	await wait(0.5)
	skill(3)
	await wait(7.5)
	clip_end()
	say("summon alive=%d" % alive_n(pk))
