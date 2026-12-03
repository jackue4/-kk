extends "res://_tasks/promo/shots/f_ride.gd"
## 化龙 · 驭龙打野怪（木兰草原）：俯冲喷火扫过怪群 → 扑咬 / 甩尾 / 火球打首领 → 龙卷 + 裂空爪 → 终结「神龙降世」砸地。

var mgr
var base := Vector3.ZERO


func slow(list: Array, spd: float) -> void:
	for mb in list:
		if is_instance_valid(mb):
			mb.set("_spd", spd)


func boss_def() -> int:
	var RaidData: GDScript = load("res://scripts/raid_data.gd")
	return int((RaidData.get("REGIONS") as Array)[int(mgr.get("region"))]["boss"])


## 龙头（或火头）扫到跟前的怪就倒：r 米内的打死
func kill_near(list: Array, at: Vector3, r: float) -> void:
	for mb in list:
		if is_instance_valid(mb) and bool(mb.is_alive()):
			var d: Vector3 = (mb as Node3D).global_position - at
			d.y = 0.0
			if d.length() < r:
				kill_mobs([mb])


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
	stand(base, f)
	await wait(0.6)
	cam_off()
	var rode := await join_ride()
	say("rode=%s" % str(rode))
	await wait(0.8)
	# ---- A：俯冲喷火扫过怪群（贴地机位在怪群旁，看神龙迎面压下来）----
	var pk := spawn_mobs(mgr, base, 9, 1, 6.5, 300.0, 41)
	slow(pk, 0.6)
	ride_place(on_floor(base - f * 52.0, 17.0), f)
	ride_pitch = -0.44 - 0.12 - 0.22
	var cpos: Vector3 = on_floor(base + sun * 10.0 + f * 7.0, 0.8)
	cam_fn(func(_t: float) -> Dictionary:
		return {"pos": cpos, "look": (head() - hv() * 3.0).lerp(base + Vector3(0, 2.0, 0), 0.35), "fov": 62.0})
	keys(["move_forward"], true)
	await frames(6)
	clip("f_d3_strafe")
	await wait(0.5)
	keys(["attack"], true)
	for i in int(4.6 * FPS):
		kill_near(pk, head() + hv() * 9.0, 7.0)
		if (head() - base).dot(f) > 4.0:
			ride_pitch = -0.44 + 0.12 + 0.3
		await frames(1)
	keys(["attack"], false)
	await wait(0.6)
	clip_end()
	keys(["move_forward"], false)
	ride_pitch = -0.44
	say("strafe: alive=%d breath_stat=%s" % [alive_n(pk), str(rider().get("stat").get("breath")) if rider() != null else "-"])
	# ---- B：扑咬 / 甩尾 / 火球打首领（侧面低机位）----
	clear_mobs(mgr)
	await wait(0.2)
	var boss := spawn_mobs(mgr, base + f * 4.0, 1, 0, 0.0, 400.0, 42, [boss_def()])
	slow(boss, 0.3)
	ride_place(on_floor(base - f * 14.0, 4.5), f)
	await wait(0.6)
	P.air.target = boss[0]
	var mid: Vector3 = on_floor(base - f * 4.0, 3.0)
	cam_orbit(mid, 24.0, 19.0, 2.0, 3.5, yaw_of(sun) + PI - 0.25, yaw_of(sun) + PI + 0.35, 4.6, 58.0, 54.0, 1.0)
	await frames(6)
	clip("f_d3_m1")
	await wait(0.4)
	for k in 3:
		P.air.press_attack()
		await wait(0.82)
	await wait(1.2)
	clip_end()
	say("m1 stat=%s" % str(rider().get("stat")) if rider() != null else "rider gone")
	# ---- C：龙卷 + 裂空爪（斜俯视）----
	clear_mobs(mgr)
	cds_clear()
	pk = spawn_mobs(mgr, base + f * 6.0, 8, 1, 6.0, 300.0, 43)
	slow(pk, 0.6)
	ride_place(on_floor(base - f * 10.0, 5.0), f)
	await wait(0.6)
	cam_move({"pos": on_floor(base + sun * 20.0 - f * 16.0, 13.0), "look": on_floor(base + f * 3.0, 3.0), "fov": 56.0},
			{"pos": on_floor(base + sun * 15.0 - f * 6.0, 8.0), "look": on_floor(base + f * 5.0, 3.0), "fov": 54.0}, 5.0)
	await frames(6)
	clip("f_d3_skills")
	await wait(0.4)
	skill(2)
	await wait(2.0)
	skill(1)
	for k in 6:
		await wait(0.22)
		skill(1)
	await wait(0.4)
	kill_mobs(pk)
	await wait(1.4)
	clip_end()
	say("skills last_cast=%s" % str(rider().get("last_cast")) if rider() != null else "rider gone")
	# ---- D：终结「神龙降世」（游戏自己的终结镜头）：从高处俯冲砸进怪群 ----
	clear_mobs(mgr)
	cds_clear()
	boss = spawn_mobs(mgr, base + f * 2.0, 1, 0, 0.0, 1.0, 44, [boss_def()])
	pk = spawn_mobs(mgr, base + f * 2.0, 8, 0, 7.0, 1.0, 45)
	slow(boss, 0.3)
	slow(pk, 0.5)
	ride_place(on_floor(base - f * 20.0, 20.0), f)
	await wait(0.6)
	P.air.target = boss[0]
	cam_off()
	await frames(6)
	clip("f_d3_finisher")
	await wait(0.8)
	keep_awake = false
	keep_fruit = false
	P.air.awake_t = 14.0
	P.fruit.set("fruit_t", 14.0)
	(P.kit.get("cds_aw") as Array)[3] = 0.0
	boss[0].set("hp", float(boss[0].get("hp_max")) * 0.3)
	skill(3)
	await wait_until(func() -> bool: return not fruit_on(), 7.0)
	await wait(0.2)
	kill_mobs(pk)
	kill_mobs(boss)
	await wait(2.6)
	clip_end()
	say("after: fruit=%s awake=%.1f alive=%d" % [str(fruit_on()), float(P.air.awake_t), alive_n(pk)])
