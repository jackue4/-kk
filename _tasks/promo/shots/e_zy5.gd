extends "res://_tasks/promo/shots/e_lib.gd"
## 镇岳（体修）· 补拍（主城擂台）：平时的平砍四连（贴近跟拍）/ 震岳（机位不跟着被掀飞的人走）/ 终结技镇世的侧面全景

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

	# 1 平砍四连（刺拳 / 重拳 / 顶膝 / 炮拳）：贴近的双人跟拍
	await stage(3.0, Vector3(-1, 0, -0.3))
	cam_duo(f0, 3.0, 0.4, 0.3, 42.0, 1.0, 0.5, 0.22, -0.3, 0.9, 0.08, 5.0)
	await wait(0.7)
	clip("zy_m1")
	await m1()
	await wait(1.4)
	clip_end()

	# 1b 平砍四连 · 换一侧、再低一点
	await stage(3.0, Vector3(1, 0, -0.4))
	cam_duo(f0, 2.8, 0.4, 0.0, 40.0, -1.0, 0.45, 0.2, -0.45, 0.95, 0.06, 5.0)
	await wait(0.7)
	clip("zy_m1_b")
	await m1()
	await wait(1.4)
	clip_end()

	# 2 震岳：三个人围着，机位留在镇岳身上
	await stage(4.0, Vector3(-1, 0, 0.1), false)
	set_home(f1, on_ground(H + D * 1.2 + R * 3.6, 1.3))
	set_home(f2, on_ground(H + D * 1.2 - R * 3.6, 1.3))
	cam_stage(H, T, 1.9, 2.4, 0.6, 0.2, 1.5, 54.0, 3.0, 0.6, 0.3)
	await wait(0.7)
	clip("zy_r")
	skill(3)
	await wait(0.2)
	await wait_done()
	await wait(1.6)
	clip_end()

	# 3 镇世（终结技）：侧面全景，镇岳在左、三个人在右，拳印从天上砸下来
	await stage(6.0)
	await pre_awaken()
	await stage(8.0, Vector3(-1, 0, -0.2), false, 0.7)
	set_home(f1, on_ground(T + D * 1.5 - R * 3.2, 1.3))
	set_home(f2, on_ground(T + D * 1.5 + R * 3.2, 1.3))
	keep_awake(30.0)
	cam_stage(H, T, 0.62, 13.0, 1.0, 0.62, 4.2, 54.0, 4.0, 1.5, 0.12)
	await wait(0.7)
	clip("zy_ar_wide")
	await cast(3, 2.6)
	clip_end()
