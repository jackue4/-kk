extends "res://_tasks/promo/shots/f_lib.gd"
## 金刚佛掌 · 觉醒（血色禁地，对首领 + 野怪）：觉醒漫画帧 → 伏魔印五连（天上巨掌连拍首领）→ 伏魔金刚（抓起连摔）→ 金钟罩 → 终结「如来神掌」。

var f := Vector3.FORWARD
var side := Vector3.RIGHT
var sun := Vector3.RIGHT
var mgr
var base := Vector3.ZERO


func slow(list: Array, spd: float) -> void:
	for mb in list:
		if is_instance_valid(mb):
			mb.set("_spd", spd)


func boss_def() -> int:
	var RaidData: GDScript = load("res://scripts/raid_data.gd")
	return int((RaidData.get("REGIONS") as Array)[int(mgr.get("region"))]["boss"])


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
	inh_set(FOZHANG, 30, 4)
	await wait(0.5)
	stand(base - f * 20.0 + side * 18.0, f)
	await wait(0.6)
	eat()
	await wait(3.2)
	# ---- 觉醒（游戏自己的漫画帧镜头），面前是首领 ----
	cds_clear()
	var bA := base - f * 14.0
	var boss := spawn_mobs(mgr, bA + f * 13.0, 1, 0, 0.0, 400.0, 31, [boss_def()])
	slow(boss, 0.25)
	stand(bA, f)
	P.air.target = boss[0]
	cam_off()
	await wait(0.8)
	clip("f_z_awk")
	await wait(0.4)
	var aw := awaken()
	say("awaken=%s move=%s boss=%s" % [str(aw), str(P.air.move_id), str(boss[0].get("display_name"))])
	await wait(3.2)
	clip_end()
	# ---- 伏魔印五连：贴地仰拍，天上一只只巨掌拍在首领头上 ----
	cds_clear()
	stand(bA, f)
	P.air.target = boss[0]
	await wait(0.3)
	var bp: Vector3 = (boss[0] as Node3D).global_position
	cam_move({"pos": bp - f * 9.0 + sun * 7.0 + Vector3(0, 0.6, 0), "look": bp + Vector3(0, 5.5, 0), "fov": 62.0},
			{"pos": bp - f * 6.0 + sun * 10.0 + Vector3(0, 1.6, 0), "look": bp + Vector3(0, 3.5, 0), "fov": 58.0}, 5.2)
	await frames(4)
	clip("f_z_ae_low")
	await wait(0.3)
	for k in 5:
		skill(0)
		await wait(0.95)
	await wait(1.0)
	clip_end()
	# ---- 伏魔印 · 高处俯拍（第二机位）----
	cds_clear()
	stand(bA, f)
	P.air.target = boss[0]
	await wait(0.3)
	bp = (boss[0] as Node3D).global_position
	cam_move({"pos": bp - f * 16.0 - sun * 5.0 + Vector3(0, 11.0, 0), "look": bp + Vector3(0, 2.0, 0), "fov": 52.0},
			{"pos": bp - f * 12.0 - sun * 8.0 + Vector3(0, 8.0, 0), "look": bp + Vector3(0, 2.0, 0), "fov": 50.0}, 3.4)
	await frames(4)
	clip("f_z_ae_high")
	await wait(0.3)
	for k in 3:
		skill(0)
		await wait(0.95)
	await wait(0.6)
	clip_end()
	# ---- 伏魔金刚：瞬身抓住精英，左右连摔、举起砸穿地面 ----
	clear_mobs(mgr)
	cds_clear()
	var bB := base - f * 4.0 + side * 18.0
	stand(bB, f)
	var pk := spawn_mobs(mgr, bB + f * 9.0, 1, 1, 0.0, 300.0, 32)
	slow(pk, 0.3)
	await wait(0.5)
	P.air.target = pk[0]
	var tp: Vector3 = (pk[0] as Node3D).global_position
	cam_move({"pos": tp + sun * 8.5 - f * 2.0 + Vector3(0, 0.8, 0), "look": tp + Vector3(0, 2.2, 0), "fov": 58.0},
			{"pos": tp + sun * 7.0 + f * 3.0 + Vector3(0, 1.4, 0), "look": tp + Vector3(0, 2.0, 0), "fov": 56.0}, 4.0)
	await frames(4)
	clip("f_z_az")
	await wait(0.3)
	skill(1)
	for k in 12:
		await wait(0.25)
		skill(1)
	kill_mobs(pk)
	await wait(1.4)
	clip_end()
	# ---- 金钟罩：被围着打，钟罩下来、钟鸣震开 ----
	clear_mobs(mgr)
	cds_clear()
	var bC := base - f * 4.0 - side * 18.0
	stand(bC, f)
	pk = spawn_mobs(mgr, bC, 7, 0, 6.0, 300.0, 33)
	await wait(1.2)
	cam_orbit(P, 8.5, 6.8, 2.0, 3.0, yaw_of(sun) + PI + 0.6, yaw_of(sun) + PI - 0.2, 3.6, 56.0, 52.0, 1.6)
	await frames(4)
	clip("f_z_aq")
	await wait(0.3)
	skill(2)
	await wait(2.3)
	kill_mobs(pk)
	await wait(1.6)
	clip_end()
	# ---- 终结「如来神掌」（游戏自己的终结镜头）：首领 + 一群怪 ----
	clear_mobs(mgr)
	cds_clear()
	var bD := base + f * 2.0
	stand(bD, f)
	boss = spawn_mobs(mgr, bD + f * 15.0, 1, 0, 0.0, 400.0, 34, [boss_def()])
	pk = spawn_mobs(mgr, bD + f * 15.0, 6, 0, 6.0, 300.0, 35)
	slow(boss, 0.3)
	slow(pk, 0.5)
	await wait(0.6)
	P.air.target = boss[0]
	cam_off()
	await frames(4)
	clip("f_z_ar")
	await wait(0.6)
	keep_awake = false
	keep_fruit = false
	P.air.awake_t = 14.0
	P.fruit.set("fruit_t", 14.0)
	skill(3)
	await wait(3.4)
	kill_mobs(pk)
	kill_mobs(boss)
	await wait(3.6)
	clip_end()
	say("after ar: fruit=%s awake=%.1f" % [str(fruit_on()), float(P.air.awake_t)])
