extends "res://_tasks/promo/shots/c_base.gd"
## 木兰草原里的飞行跟拍：炼气御剑掠过台地城、化神化身遁光（音爆）、贴地疾飞（地裂碎石）、云梦山高空巡航

var _hug := false          # 贴地飞：每帧把目标点设成前方地面上 HUG_H 米
var _hug_flat := Vector3.FORWARD
const HUG_H := 2.2


func _process(delta: float) -> bool:
	if _hug and lv != null and player != null:
		var a: Vector3 = player.global_position + _hug_flat * 26.0
		_fly_at = Vector3(a.x, gy(a.x, a.z) + HUG_H, a.z)
	return super._process(delta)


func run() -> void:
	set_realm(0)
	lv = await enter_level("mulan")
	ui_hide()

	# ---- 1 炼气御剑：从出生广场起飞，低空掠过城里（侧前方跟拍，人在画面里够大）----
	var sp: Vector3 = lv.call("spawn_point")
	player.global_position = sp + Vector3(0.0, 0.2, 14.0)
	player.call("face_now", 0.0)
	cam.call("snap", 0.0, -0.2, 8.0)
	await settle(10.0)
	var d1 := Vector3(0.12, 0.05, -1.0).normalized()
	cam_follow(player, Vector3(3.4, 0.9, -5.6), Vector3(0.0, 1.0, 0.0), 46.0, 0.18)
	await frames(4)
	clip("c_fly_sword")
	await wait(0.7)
	player.call("toggle_flight")
	await wait(0.9)
	fly(d1)
	await wait(2.2)
	# 换到身后低机位：前方的城门和远山
	cam_follow(player, Vector3(-2.6, 1.6, 6.5), Vector3(0.0, 1.4, -8.0), 58.0, 0.2, false, 1.2)
	await wait(3.6)
	clip_end()
	fly_stop()
	player.call("force_ground")

	# ---- 2 化神：悬空 → 化身遁光破空（三段音爆），从镜头边上掠过去 ----
	set_realm(4)
	var a2 := Vector2(40.0, -430.0)
	player.global_position = Vector3(a2.x, gy(a2.x, a2.y) + 0.2, a2.y)
	player.call("face_now", 0.0)
	cam.call("snap", 0.0, -0.2, 8.0)
	await settle(12.0)
	await wait(1.5)
	player.call("enter_air_combat")
	await wait(1.6)
	var hp: Vector3 = player.global_position
	var st := {"l": hp + Vector3(0, 1.0, 0)}
	var eye := hp + Vector3(2.6, 0.2, -5.2)
	cam_fn(func(t: float) -> Dictionary:
		st["l"] = (st["l"] as Vector3).lerp(player.global_position + Vector3(0, 1.0, 0), 0.3)
		return {"pos": eye, "look": st["l"], "fov": lerpf(40.0, 62.0, ease_io((t - 1.2) / 0.8))})
	await frames(4)
	clip("c_dun_burst")
	await wait(1.3)
	_aim(Vector3(0.0, 0.06, -1.0))
	player.call("toggle_flight")
	fly(Vector3(0.0, 0.06, -1.0).normalized(), false, true)
	await wait(3.2)
	clip_end()
	fly_stop()

	# ---- 3 贴地疾飞：固定机位迎着来、擦着镜头过去 ----
	var b0 := Vector2(60.0, -250.0)
	player.global_position = Vector3(b0.x, gy(b0.x, b0.y) + HUG_H, b0.y)
	player.set("velocity", Vector3.ZERO)
	_hug_flat = Vector3(0.0, 0.0, -1.0)
	var pass_z := -520.0
	var pass_p := Vector3(b0.x + 5.5, gy(b0.x + 5.5, pass_z) + 1.3, pass_z)
	var st3 := {"l": player.global_position}
	cam_fn(func(_t: float) -> Dictionary:
		st3["l"] = (st3["l"] as Vector3).lerp(player.global_position + Vector3(0, 0.6, 0), 0.5)
		return {"pos": pass_p, "look": st3["l"], "fov": 60.0})
	ghost(Vector3(b0.x, gy(b0.x, pass_z) + 30.0, pass_z + 60.0))
	await settle(12.0)
	unghost()
	player.global_position = Vector3(b0.x, gy(b0.x, b0.y) + HUG_H, b0.y)
	_hug = true
	fly(Vector3(0, 0, -1), false, true)
	await frames(4)
	clip("c_dun_skim_pass")
	await wait(5.0)
	clip_end()

	# ---- 4 贴地疾飞：身后追拍（速度线 + 地裂碎石）----
	var s4 := {"p": Vector3.INF}
	cam_fn(func(t: float) -> Dictionary:
		var want: Vector3 = player.global_position + Vector3(lerpf(3.0, -3.0, ease_io(t / 5.0)), 2.6, 11.0)
		if (s4["p"] as Vector3) == Vector3.INF:
			s4["p"] = want
		s4["p"] = (s4["p"] as Vector3).lerp(want, 0.45)
		return {"pos": s4["p"], "look": player.global_position + Vector3(0.0, 1.0, -30.0), "fov": 76.0})
	await wait(0.6)
	clip("c_dun_skim_chase")
	await wait(5.0)
	clip_end()
	_hug = false
	fly_stop()

	# ---- 5 云梦山：云海石峰之间的高空巡航，镜头从侧后绕到侧前 ----
	set_realm(3)
	var c0 := Vector2(-60.0, 640.0)
	var cy := gy(c0.x, 720.0) + 70.0
	ghost(Vector3(c0.x, cy, c0.y + 120.0))
	cam_fix(Vector3(c0.x, cy + 20.0, c0.y), Vector3(c0.x, cy, c0.y + 200.0), 60.0)
	await settle(14.0)
	await wait(2.5)
	unghost()
	player.global_position = Vector3(c0.x, cy, c0.y)
	player.set("velocity", Vector3(0, 0, 60.0))
	var d5 := Vector3(0.05, 0.0, 1.0).normalized()
	fly(d5)
	cam_fn(func(t: float) -> Dictionary:
		var ang := lerpf(-0.5, 1.9, ease_io(t / 7.0))       # 绕着遁光转：身后偏左 → 右前方
		var r := lerpf(14.0, 22.0, ease_io(t / 7.0))
		var off := Vector3(sin(ang) * r, lerpf(4.0, 7.0, t / 7.0), -cos(ang) * r)
		return {"pos": player.global_position + off, "look": player.global_position + d5 * 14.0, "fov": 64.0})
	await wait(0.8)
	clip("c_cloud_cruise")
	await wait(7.0)
	clip_end()
	fly_stop()
