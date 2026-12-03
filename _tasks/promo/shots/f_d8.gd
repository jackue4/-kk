extends "res://_tasks/promo/shots/f_ride.gd"
## 化龙 · 驭龙打首领补拍（木兰草原，机位都收在空地里，不进树冠）：扑咬 / 甩尾 / 火球三连 → 龙卷 + 裂空爪清场。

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
	var fld: Dictionary = await open_field(4, 0)
	ui_hide()
	f = fld["f"]
	side = fld["side"]
	sun = fld["sun"]
	mgr = fld["mgr"]
	base = fld["base"]
	inh_set(HUALONG, 30, 4)
	await wait(0.5)
	stand(base + f * 22.0, f)
	await wait(0.6)
	cam_off()
	var rode := await join_ride()
	say("rode=%s" % str(rode))
	await wait(0.8)
	# ---- A：扑咬 / 甩尾 / 火球打首领（首领身后贴地机位，逆光看神龙迎面扑来）----
	var bpos := base + f * 3.0
	var boss := spawn_mobs(mgr, bpos, 1, 0, 0.0, 400.0, 42, [boss_def()])
	slow(boss, 0.2)
	ride_place(on_floor(base - f * 13.0, 4.2), f)
	await wait(0.6)
	P.air.target = boss[0]
	var c0: Vector3 = on_floor(bpos + f * 6.5 - sun * 6.0, 0.7)
	var c1: Vector3 = on_floor(bpos + f * 4.0 - sun * 9.0, 1.6)
	cam_fn(func(t: float) -> Dictionary:
		var u := ease_io(t / 4.4)
		var look := (head() - hv() * 2.0).lerp((boss[0] as Node3D).global_position + Vector3(0, 1.5, 0) if is_instance_valid(boss[0]) else bpos, 0.4)
		return {"pos": c0.lerp(c1, u), "look": look, "fov": lerpf(60.0, 56.0, u)})
	await frames(6)
	clip("f_d8_m1")
	await wait(0.5)
	for k in 3:
		P.air.press_attack()
		await wait(0.82)
	await wait(1.3)
	clip_end()
	# ---- B：同一套三连 · 高处斜俯视（看清龙身甩尾和火球炸开的范围）----
	clear_mobs(mgr)
	await wait(0.2)
	bpos = base - side * 14.0
	boss = spawn_mobs(mgr, bpos, 1, 0, 0.0, 400.0, 46, [boss_def()])
	slow(boss, 0.2)
	ride_place(on_floor(bpos - f * 16.0, 4.2), f)
	await wait(0.6)
	P.air.target = boss[0]
	cam_move({"pos": on_floor(bpos - f * 10.0 - sun * 11.0, 9.0), "look": on_floor(bpos - f * 5.0, 2.5), "fov": 60.0},
			{"pos": on_floor(bpos - f * 4.0 - sun * 12.0, 7.0), "look": on_floor(bpos - f * 3.0, 2.5), "fov": 56.0}, 4.4)
	await frames(6)
	clip("f_d8_m1_high")
	await wait(0.5)
	for k in 3:
		P.air.press_attack()
		await wait(0.82)
	await wait(1.3)
	clip_end()
	# ---- C：龙卷 + 裂空爪清一群怪（斜俯视）----
	clear_mobs(mgr)
	cds_clear()
	var cpos := base + side * 12.0 - f * 6.0
	var pk := spawn_mobs(mgr, cpos + f * 5.0, 9, 1, 5.5, 300.0, 43)
	slow(pk, 0.6)
	ride_place(on_floor(cpos - f * 9.0, 5.0), f)
	await wait(0.6)
	cam_move({"pos": on_floor(cpos - f * 15.0 - sun * 10.0, 10.0), "look": on_floor(cpos + f * 3.0, 2.5), "fov": 60.0},
			{"pos": on_floor(cpos - f * 8.0 - sun * 12.0, 6.5), "look": on_floor(cpos + f * 4.0, 2.5), "fov": 56.0}, 5.0)
	await frames(6)
	clip("f_d8_skills")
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
