extends "res://_tasks/promo/shots/f_lib.gd"
## 金刚佛掌 · 大世界 PvE（血色禁地，对野怪）：登场 → 佛光掌三连（迎面 / 肩后两个机位）→ 裂缝飞掌 → 不动明王 → 神识压制。

var f := Vector3.FORWARD
var side := Vector3.RIGHT
var sun := Vector3.RIGHT
var mgr
var base := Vector3.ZERO

func tap(i: int) -> void:
	skill(i)
	await frames(1)
	skill_up(i)


func slow(list: Array, spd: float) -> void:
	for mb in list:
		if is_instance_valid(mb):
			mb.set("_spd", spd)


func run() -> void:
	lib_init()
	var RaidData: GDScript = load("res://scripts/raid_data.gd")
	var rp: Vector2 = RaidData.call("region_point", 2, 560.0)
	var fld: Dictionary = await open_field(4, 2, Vector3(rp.x, 0.0, rp.y))
	ui_hide()
	f = fld["f"]
	side = fld["side"]
	sun = fld["sun"]
	mgr = fld["mgr"]
	base = fld["base"]
	say("region=%d" % int(mgr.get("region")))
	inh_set(FOZHANG, 30, 4)
	await wait(0.5)
	stand(base, f)
	await wait(0.8)
	# ---- 环视一圈看场地（只为挑机位，不进成片）----
	cam_orbit(base + Vector3(0, 1.0, 0), 14.0, 14.0, 5.0, 5.0, 0.0, TAU, 4.0, 60.0, 60.0, 0.0, "lin")
	await frames(4)
	clip("f_z1_site")
	await wait(4.0)
	clip_end()
	# ---- 登场（游戏自己的镜头）----
	var b0 := base - f * 18.0 + side * 17.0
	var pk := spawn_mobs(mgr, b0 + f * 18.0, 6, 0, 5.0, 300.0)
	slow(pk, 1.2)
	stand(b0, f)
	cam_off()
	await wait(0.6)
	clip("f_z_eat")
	await wait(0.5)
	var ok := eat()
	say("eat=%s kit=%s" % [str(ok), str(P.kit.name)])
	await wait(3.6)
	clip_end()
	# ---- 佛光掌三连 · 迎面：怪群后面低机位，巨掌一掌掌推到镜头跟前 ----
	clear_mobs(mgr)
	cds_clear()
	var b1 := base - f * 10.0
	stand(b1, f)
	pk = spawn_mobs(mgr, b1 + f * 9.5, 6, 1, 3.2, 300.0, 21)
	slow(pk, 0.4)
	await wait(0.5)
	var pc: Vector3 = P.global_position
	cam_move({"pos": pc + f * 16.0 + sun * 2.6 + Vector3(0, 0.5, 0), "look": pc + f * 2.0 + Vector3(0, 1.7, 0), "fov": 46.0},
			{"pos": pc + f * 14.0 + sun * 1.8 + Vector3(0, 0.9, 0), "look": pc + f * 2.0 + Vector3(0, 1.7, 0), "fov": 50.0}, 4.2)
	await frames(4)
	clip("f_z_e_front")
	await wait(0.5)
	await tap(0)
	await wait(0.95)
	await tap(0)
	await wait(0.95)
	await tap(0)
	await wait(0.75)
	kill_mobs(pk)
	await wait(1.6)
	clip_end()
	# ---- 佛光掌 · 肩后：蓄满的大掌推出去，把一排怪轰飞 ----
	clear_mobs(mgr)
	cds_clear()
	var b2 := base - f * 10.0 + side * 17.0
	stand(b2, f)
	pk = spawn_mobs(mgr, b2 + f * 13.0, 7, 0, 4.0, 300.0, 22)
	slow(pk, 0.6)
	await wait(0.5)
	pc = P.global_position
	cam_move({"pos": pc - f * 3.4 + sun * 1.8 + Vector3(0, 1.1, 0), "look": pc + f * 9.0 + Vector3(0, 1.7, 0), "fov": 64.0},
			{"pos": pc - f * 4.6 + sun * 2.4 + Vector3(0, 1.7, 0), "look": pc + f * 11.0 + Vector3(0, 1.5, 0), "fov": 60.0}, 4.0)
	await frames(4)
	clip("f_z_e_back")
	await wait(0.4)
	skill(0)
	await wait(0.85)
	skill_up(0)
	await wait(1.0)
	skill(0)
	await wait(0.85)
	skill_up(0)
	await wait(0.8)
	kill_mobs(pk)
	await wait(1.4)
	clip_end()
	# ---- 金刚伏魔（裂缝飞掌）：精英身边撕开裂缝、巨掌拍下 ----
	clear_mobs(mgr)
	cds_clear()
	var b3 := base - f * 10.0 - side * 17.0
	stand(b3, f)
	pk = spawn_mobs(mgr, b3 + f * 12.0, 1, 1, 0.0, 300.0, 23)
	slow(pk, 0.3)
	await wait(0.5)
	var tp: Vector3 = (pk[0] as Node3D).global_position
	P.air.target = pk[0]
	cam_move({"pos": tp + f * 5.0 + sun * 4.2 + Vector3(0, 0.6, 0), "look": tp + Vector3(0, 2.8, 0), "fov": 60.0},
			{"pos": tp + f * 6.5 + sun * 3.0 + Vector3(0, 1.2, 0), "look": tp + Vector3(0, 1.8, 0), "fov": 56.0}, 2.6)
	await frames(4)
	clip("f_z_z")
	await wait(0.5)
	skill(1)
	await wait(1.1)
	kill_mobs(pk)
	await wait(1.5)
	clip_end()
	# ---- 不动明王：被围着打，反震 ----
	clear_mobs(mgr)
	cds_clear()
	var b4 := base + f * 10.0 - side * 17.0
	stand(b4, f)
	pk = spawn_mobs(mgr, b4, 6, 0, 5.5, 300.0, 24)
	await wait(1.3)
	keep_safe = false
	cam_orbit(P, 6.0, 4.6, 1.2, 2.0, yaw_of(sun) + PI + 0.5, yaw_of(sun) + PI - 0.3, 3.0, 56.0, 52.0, 1.2)
	await frames(4)
	clip("f_z_q")
	await wait(0.4)
	skill(2)
	await wait(1.5)
	kill_mobs(pk)
	await wait(1.4)
	clip_end()
	keep_safe = true
	# ---- 神识压制（游戏自己的远景）：一大群冲过来被压住，接裂缝飞掌 + 佛光掌 ----
	clear_mobs(mgr)
	cds_clear()
	var b5 := base + f * 6.0 + side * 6.0
	stand(b5, f)
	pk = spawn_mobs(mgr, b5 + f * 10.0, 10, 2, 6.5, 300.0, 25)
	await wait(0.6)
	P.air.target = pk[0]
	cam_off()
	await frames(4)
	clip("f_z_r")
	await wait(0.5)
	skill(3)
	await wait(2.6)
	await wait_move_done()
	skill(1)
	await wait(1.4)
	await tap(0)
	await wait(0.9)
	await tap(0)
	await wait(0.9)
	await tap(0)
	await wait(0.7)
	kill_mobs(pk)
	await wait(1.6)
	clip_end()
