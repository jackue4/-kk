extends "res://_tasks/promo/shots/e_lib.gd"
## 镇岳（体修）· 觉醒「金身」· 主城擂台：金身平砍 / 千臂 / 碎星（两个机位）/ 撞山 / 终结技镇世（天降拳印）

var c := Vector3.ZERO
var f0: Node3D
var f1: Node3D
var f2: Node3D
var H := Vector3.ZERO
var T := Vector3.ZERO
var D := Vector3(0, 0, -1)
var R := Vector3(1, 0, 0)
var _site := 0
const SITES := [Vector3(0, 0, 6), Vector3(16, 0, -10), Vector3(-16, 0, -10), Vector3(14, 0, 16), Vector3(-14, 0, 16), Vector3(0, 0, -20), Vector3(24, 0, 4), Vector3(-24, 0, 2)]


func stage(dist: float, dir := Vector3(0, 0, -1), solo := true, center_k := 0.5) -> void:
	var o: Vector3 = c + SITES[_site % SITES.size()]
	_site += 1
	D = dir.normalized()
	R = D.cross(Vector3.UP).normalized()
	T = on_ground(o + D * dist * (1.0 - center_k), 1.3)
	reset_cds()
	set_home(f0, T)
	if solo:
		stash([f1, f2])
	await wait(0.3)
	park(f0, dist, D)
	H = P.global_position


func pre_awaken() -> void:
	cam_off()
	P.air.awaken = 100.0
	P.air.press_awaken()
	await wait(2.6)
	keep_awake(30.0)


func cast(i: int, tail := 1.6) -> void:
	keep_awake(30.0)
	skill(i)
	await wait(0.25)
	await wait_done(6.0)
	await wait(tail)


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
	await stage(6.0)
	await pre_awaken()

	# 1 金身平砍四连
	await stage(3.0, Vector3(-1, 0, -0.3))
	keep_awake(30.0)
	cam_duo(f0, 3.0, 0.4, 0.3, 42.0, 1.0, 0.5, 0.22, -0.3, 0.9, 0.08, 5.0)
	await wait(0.7)
	clip("zy_am1")
	await m1()
	await wait(1.4)
	clip_end()

	# 2 千臂：原地十拳 + 一掌全推飞，面前三个人
	await stage(2.8, Vector3(-1, 0, 0.3), false)
	set_home(f1, on_ground(T - R * 2.2 + D * 0.3, 1.3))
	set_home(f2, on_ground(T + R * 2.2 + D * 0.3, 1.3))
	keep_awake(30.0)
	cam_stage(H, T, 1.1, 4.6, 0.9, 0.55, 1.0, 46.0, 3.5, 0.5, 0.4)
	await wait(0.7)
	clip("zy_az")
	await cast(1, 1.6)
	clip_end()

	# 3a 碎星：机位在拳路尽头旁边，看它一路打穿过来
	await stage(10.0, Vector3(-1, 0, 0.0), false, 0.2)
	set_home(f1, on_ground(T + D * 6.0, 1.3))
	set_home(f2, on_ground(T + D * 12.0, 1.3))
	keep_awake(30.0)
	cam_stage(H, T, 2.6, 3.0, 0.8, 0.5, 1.2, 38.0, 3.0, 0.0, 0.0)
	await wait(0.7)
	clip("zy_ae_front")
	await cast(0, 2.0)
	clip_end()

	# 3b 碎星：侧面全景
	await stage(10.0, Vector3(0, 0, -1), false, 0.2)
	set_home(f1, on_ground(T + D * 6.0, 1.3))
	set_home(f2, on_ground(T + D * 12.0, 1.3))
	keep_awake(30.0)
	cam_stage(H, H + D * 26.0, 0.42, 12.0, 2.0, 0.42, 1.2, 52.0, 3.0, 1.2, 0.0)
	await wait(0.7)
	clip("zy_ae_side")
	await cast(0, 2.0)
	clip_end()

	# 4 撞山：迎着镜头一肩撞过来
	await stage(8.0, Vector3(-1, 0, 0.2))
	keep_awake(30.0)
	cam_stage(H, T, 1.45, 1.7, 0.8, 0.7, 1.0, 46.0, 2.5, 0.5, 0.0)
	await wait(0.7)
	clip("zy_aq")
	await cast(2, 1.6)
	clip_end()

	# 5a 镇世（终结技）：低机位仰拍，天上一只山一样的拳印砸在对手头上
	await stage(8.0, Vector3(-1, 0, -0.2), false, 0.8)
	set_home(f1, on_ground(T + D * 1.5 - R * 3.2, 1.3))
	set_home(f2, on_ground(T + D * 1.5 + R * 3.2, 1.3))
	keep_awake(30.0)
	cam_stage(H, T, 0.5, 7.5, 0.7, 0.85, 3.8, 60.0, 4.0, 0.8, 0.2)
	await wait(0.7)
	clip("zy_ar_low")
	await cast(3, 2.8)
	clip_end()

	# 5b 镇世：镇岳侧后方过肩（放完觉醒结束，所以先重新觉醒）
	await stage(6.0)
	await pre_awaken()
	await stage(8.0, Vector3(0.2, 0, -1), false, 0.8)
	set_home(f1, on_ground(T + D * 1.5 - R * 3.2, 1.3))
	set_home(f2, on_ground(T + D * 1.5 + R * 3.2, 1.3))
	keep_awake(30.0)
	cam_stage(H, T, -0.38, 2.0, 1.3, 0.9, 3.2, 56.0, 4.0, 0.5, 0.0)
	await wait(0.7)
	clip("zy_ar_back")
	await cast(3, 2.8)
	clip_end()
