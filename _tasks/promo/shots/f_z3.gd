extends "res://_tasks/promo/shots/f_lib.gd"
## 金刚佛掌 · 大世界 PvE 补拍（血色禁地，近机位）：三连掌擦着镜头推过去 / 斜俯视看三掌轰进怪群 / 裂缝飞掌近景 / 仰拍十六米法相升起的神识压制。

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


func line_mobs(center: Vector3, n: int, width: float, hp_k: float, seed: int, elite_n := 0) -> Array:
	var out: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for i in n:
		var t := (float(i) / float(maxi(n - 1, 1)) - 0.5) * width
		var q := center + side * t + f * rng.randf_range(-2.0, 2.0)
		out.append_array(spawn_mobs(mgr, q, 1, 1 if i < elite_n else 0, 0.0, hp_k, seed + i))
	return out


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
	stand(base - f * 18.0 + side * 17.0, f)
	await wait(0.5)
	eat()
	await wait(3.2)
	# ---- 1. 三连掌 · 侧前近机位：巨掌一掌掌擦着镜头推过去 ----
	cds_clear()
	var b1 := base - f * 10.0
	stand(b1, f)
	var pk := line_mobs(b1 + f * 15.0, 6, 6.0, 300.0, 121, 1)
	slow(pk, 0.4)
	await wait(0.5)
	var pc: Vector3 = P.global_position
	cam_move({"pos": pc + f * 5.2 + sun * 3.6 + Vector3(0, 0.7, 0), "look": pc + f * 0.6 + Vector3(0, 1.5, 0), "fov": 60.0},
			{"pos": pc + f * 6.4 + sun * 4.4 + Vector3(0, 1.1, 0), "look": pc + f * 1.6 + Vector3(0, 1.6, 0), "fov": 58.0}, 4.0)
	await frames(4)
	clip("f_z3_e3_close")
	await wait(0.5)
	await tap(0)
	await wait(0.95)
	await tap(0)
	await wait(0.95)
	await tap(0)
	await wait(0.8)
	kill_mobs(pk)
	await wait(1.2)
	clip_end()
	# ---- 2. 三连掌 · 身后斜俯视：看三掌一路轰进怪群 ----
	clear_mobs(mgr)
	cds_clear()
	var b2 := base - f * 12.0 + side * 17.0
	stand(b2, f)
	pk = line_mobs(b2 + f * 15.0, 8, 7.0, 300.0, 131, 1)
	slow(pk, 0.5)
	await wait(0.5)
	pc = P.global_position
	cam_move({"pos": pc - f * 5.5 + sun * 4.5 + Vector3(0, 3.8, 0), "look": pc + f * 9.0 + Vector3(0, 0.6, 0), "fov": 58.0},
			{"pos": pc - f * 4.0 + sun * 5.5 + Vector3(0, 4.6, 0), "look": pc + f * 11.0 + Vector3(0, 0.6, 0), "fov": 55.0}, 4.2)
	await frames(4)
	clip("f_z3_e3_high")
	await wait(0.5)
	await tap(0)
	await wait(0.95)
	await tap(0)
	await wait(0.95)
	await tap(0)
	await wait(0.8)
	kill_mobs(pk)
	await wait(1.4)
	clip_end()
	# ---- 3. 裂缝飞掌 · 近景 ----
	clear_mobs(mgr)
	cds_clear()
	var b3 := base - f * 12.0 - side * 17.0
	stand(b3, f)
	pk = spawn_mobs(mgr, b3 + f * 12.0, 1, 1, 0.0, 300.0, 141)
	slow(pk, 0.2)
	await wait(0.5)
	var tp: Vector3 = (pk[0] as Node3D).global_position
	P.air.target = pk[0]
	cam_move({"pos": tp + f * 3.6 + sun * 3.4 + Vector3(0, 0.5, 0), "look": tp + Vector3(0, 2.4, 0), "fov": 64.0},
			{"pos": tp + f * 4.6 + sun * 2.6 + Vector3(0, 0.9, 0), "look": tp + Vector3(0, 1.6, 0), "fov": 60.0}, 2.4)
	await frames(4)
	clip("f_z3_z_close")
	await wait(0.5)
	skill(1)
	await wait(1.1)
	kill_mobs(pk)
	await wait(1.3)
	clip_end()
	# ---- 4. 神识压制 · 仰拍：法相从身后升起、威压场铺开、冲过来的怪被压住 ----
	clear_mobs(mgr)
	cds_clear()
	var b4 := base + f * 8.0
	stand(b4, f)
	pk = spawn_mobs(mgr, b4 + f * 9.0, 9, 2, 5.5, 300.0, 151)
	await wait(0.5)
	P.air.target = pk[0]
	pc = P.global_position
	cam_move({"pos": pc + f * 13.0 + sun * 5.0 + Vector3(0, 0.4, 0), "look": pc - f * 2.0 + Vector3(0, 4.5, 0), "fov": 66.0},
			{"pos": pc + f * 17.0 + sun * 7.0 + Vector3(0, 1.0, 0), "look": pc - f * 3.0 + Vector3(0, 7.5, 0), "fov": 68.0}, 3.4)
	await frames(4)
	clip("f_z3_sup_low")
	await wait(0.4)
	skill(3)
	await wait(3.6)
	kill_mobs(pk)
	await wait(1.2)
	clip_end()
