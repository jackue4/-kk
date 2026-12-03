extends "res://_tasks/promo/shots/e_lib.gd"
## 镇岳（体修）· 平时：主城擂台上的平砍四连 / 崩山（两个机位）/ 连环 / 震岳 / 对拳

var c := Vector3.ZERO
var f0: Node3D
var f1: Node3D
var f2: Node3D
var H := Vector3.ZERO
var T := Vector3.ZERO
var _site := 0
const SITES := [Vector3(0, 0, 6), Vector3(16, 0, -10), Vector3(-16, 0, -10), Vector3(14, 0, 16), Vector3(-14, 0, 16), Vector3(0, 0, -20), Vector3(24, 0, 4)]


## 换一块没砸过的台面：主角在 H、目标在 T（相距 dist，朝 dir）。只留 f0，另外两个收走
func stage(dist: float, dir := Vector3(0, 0, -1), solo := true) -> void:
	var o: Vector3 = c + SITES[_site % SITES.size()]
	_site += 1
	dir = dir.normalized()
	H = on_ground(o - dir * dist * 0.5, 0.6)
	T = on_ground(o + dir * dist * 0.5, 1.3)
	reset_cds()
	set_home(f0, T)
	if solo:
		stash([f1, f2])
	await wait(0.3)
	park(f0, dist, dir)
	H = P.global_position


func run() -> void:
	await prep("yujian", 4)
	ui_hide()
	var hub = m.get("hub")
	c = load("res://scripts/hub_arena.gd").center(1)
	c.y = float(hub.call("ground", c.x, c.z))
	f0 = spawn_foe(c + Vector3(0, 1.3, -6.0), "魔修·厉无咎")
	f1 = spawn_foe(c + Vector3(-4.0, 1.3, -8.0), "寒鸦")
	f2 = spawn_foe(c + Vector3(4.0, 1.3, -8.0), "魔修·夜枭")
	await wait(0.6)

	# 1 平砍四连：贴近的侧前机位（看得到镇岳的正脸和拳头），缓弧
	await stage(3.0, Vector3(-1, 0, -0.3))
	cam_stage(H, T, 0.85, 3.3, 0.9, 0.45, 1.0, 40.0, 3.0, 0.3, 0.25)
	await wait(0.7)
	clip("zy_m1")
	await m1()
	await wait(1.4)
	clip_end()

	# 2a 崩山：机位在目标身后外侧，镇岳迎着镜头冲过来把人轰飞
	await stage(9.0, Vector3(-1, 0, 0.2))
	cam_stage(H, T, 1.42, 1.6, 0.8, 0.7, 1.0, 46.0, 2.5, 0.6, 0.0)
	await wait(0.7)
	clip("zy_e_front")
	skill(0)
	await wait(0.2)
	await wait_done()
	await wait(1.6)
	clip_end()

	# 2b 崩山：侧面机位，看冲刺的距离和人被轰出去
	await stage(9.0, Vector3(0.3, 0, -1))
	cam_stage(H, T, 0.8, 5.5, 1.0, 0.8, 1.0, 50.0, 2.5, 0.5, 0.0, f0, 0.25, 0.5)
	await wait(0.7)
	clip("zy_e_side")
	skill(0)
	await wait(0.2)
	await wait_done()
	await wait(1.6)
	clip_end()

	# 3 连环：贴身八连拳 + 双掌推飞
	await stage(2.6, Vector3(-1, 0, -0.5))
	cam_stage(H, T, 0.9, 3.0, 0.85, 0.45, 1.0, 40.0, 3.0, 0.2, 0.35)
	await wait(0.7)
	clip("zy_z")
	skill(1)
	await wait(0.3)
	await wait_done(5.0)
	await wait(1.4)
	clip_end()

	# 4 震岳：三个人围着，一圈震波全掀上天；低机位仰拍
	await stage(4.0, Vector3(-1, 0, 0.1), false)
	var dir := (T - H).normalized()
	var perp := dir.cross(Vector3.UP).normalized()
	set_home(f1, on_ground(H + dir * 1.2 + perp * 3.6, 1.3))
	set_home(f2, on_ground(H + dir * 1.2 - perp * 3.6, 1.3))
	cam_stage(H, T, 2.0, 2.2, 0.55, 0.25, 2.0, 52.0, 3.0, 0.8, 0.2, f0, 0.3, 0.4)
	await wait(0.7)
	clip("zy_r")
	skill(3)
	await wait(0.2)
	await wait_done()
	await wait(1.8)
	clip_end()

	# 5 对拳：两边同时出手 → 时停 + 空间波动 → 高速互殴
	await stage(2.8, Vector3(-1, 0, -0.2))
	f0.set("ai_enabled", true)
	f0.set("_cd", 99.0)
	f0.set("_vanish_cd", 99.0)
	f0.set("no_react", true)
	P.air.set("_brawl_cd", 0.0)
	cam_duo(f0, 3.4, 0.45, 0.9, 42.0, 1.0, 0.5, 0.22, 0.2, 1.0, 0.1, 6.0)
	await wait(0.8)
	clip("zy_brawl")
	f0.call("force_attack", false)
	await wait_until(func() -> bool: return int(f0.get("state")) == 3, 2.0)      # S.STRIKE
	attack()
	var nat := await wait_until(func() -> bool: return bool(P.air.in_brawl()), 0.8)
	if not nat:
		P.air.start_brawl(f0)
	say("brawl natural=%s in=%s" % [str(nat), str(P.air.in_brawl())])
	P.air.demo_mash = 9.0
	await wait_until(func() -> bool: return not bool(P.air.in_brawl()), 8.0)
	P.air.demo_mash = 0.0
	f0.set("ai_enabled", false)
	await wait(2.0)
	clip_end()
