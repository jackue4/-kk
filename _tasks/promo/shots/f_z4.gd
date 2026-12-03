extends "res://_tasks/promo/shots/f_lib.gd"
## 金刚佛掌 · 终结技补拍（血色禁地，干净地面）：如来神掌（游戏自己的终结镜头）→ 如来神掌（外部低机位大全景）→ 伏魔印五连（近机位仰拍）。

var f := Vector3.FORWARD
var side := Vector3.RIGHT
var sun := Vector3.RIGHT
var mgr
var base := Vector3.ZERO


func slow(list: Array, spd: float) -> void:
	for mb in list:
		if is_instance_valid(mb):
			mb.set("_spd", spd)


## 开传承 + 觉醒（不录），做好放终结技的准备
func arm(at: Vector3) -> void:
	keep_awake = true
	keep_fruit = true
	stand(at, f)
	await wait(0.4)
	if not fruit_on():
		eat()
		await wait(3.0)
	if float(P.air.awake_t) <= 0.0:
		awaken()
		await wait(2.8)
	cds_clear()
	to_idle()


func finisher_go() -> void:
	keep_awake = false
	keep_fruit = false
	P.air.awake_t = 14.0
	P.fruit.set("fruit_t", 14.0)
	(P.kit.get("cds_aw") as Array)[3] = 0.0
	skill(3)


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
	var corner := base - f * 20.0 + side * 19.0
	cam_off()
	await arm(corner)
	# ---- 1. 如来神掌（游戏自己的终结镜头）----
	var s1 := base - f * 9.0
	stand(s1, f)
	var pk := spawn_mobs(mgr, s1 + f * 14.0, 8, 2, 5.0, 2.0, 211)
	slow(pk, 0.3)
	await wait(0.7)
	P.air.target = pk[0]
	await frames(4)
	clip("f_z4_ar_game")
	await wait(0.6)
	finisher_go()
	await wait(3.6)
	kill_mobs(pk)
	await wait(2.6)
	clip_end()
	say("ar1: fruit=%s awake=%.1f alive=%d" % [str(fruit_on()), float(P.air.awake_t), alive_n(pk)])
	# ---- 2. 如来神掌 · 外部低机位大全景（看清天上的法相和整只巨掌）----
	clear_mobs(mgr)
	await arm(corner)
	var s2 := base - side * 17.0 - f * 6.0
	stand(s2, f)
	pk = spawn_mobs(mgr, s2 + f * 14.0, 8, 2, 5.0, 2.0, 221)
	slow(pk, 0.3)
	await wait(0.7)
	P.air.target = pk[0]
	var tp: Vector3 = on_floor(s2 + f * 14.0, 0.0)
	cam_move({"pos": tp + sun * 13.0 - f * 20.0 + Vector3(0, 0.6, 0), "look": tp + Vector3(0, 9.0, 0), "fov": 72.0},
			{"pos": tp + sun * 16.0 - f * 23.0 + Vector3(0, 1.4, 0), "look": tp + Vector3(0, 6.0, 0), "fov": 74.0}, 5.0)
	await frames(4)
	clip("f_z4_ar_wide")
	await wait(0.6)
	finisher_go()
	await wait(3.6)
	kill_mobs(pk)
	await wait(2.4)
	clip_end()
	say("ar2: fruit=%s awake=%.1f alive=%d" % [str(fruit_on()), float(P.air.awake_t), alive_n(pk)])
	# ---- 3. 伏魔印五连（近机位仰拍：天上一只只巨掌拍在精英头上）----
	clear_mobs(mgr)
	await arm(corner)
	var s3 := base + side * 17.0 + f * 2.0
	stand(s3, f)
	pk = spawn_mobs(mgr, s3 + f * 11.0, 3, 3, 2.2, 300.0, 231)
	slow(pk, 0.2)
	await wait(0.7)
	P.air.target = pk[0]
	tp = (pk[0] as Node3D).global_position
	cam_move({"pos": tp + sun * 5.5 + f * 5.0 + Vector3(0, 0.5, 0), "look": tp + Vector3(0, 4.2, 0), "fov": 68.0},
			{"pos": tp + sun * 7.0 + f * 6.5 + Vector3(0, 1.2, 0), "look": tp + Vector3(0, 3.0, 0), "fov": 64.0}, 5.2)
	await frames(4)
	clip("f_z4_ae")
	await wait(0.3)
	for k in 5:
		if alive_n(pk) > 0:
			P.air.target = pk[0]
		skill(0)
		await wait(0.95)
	kill_mobs(pk)
	await wait(1.4)
	clip_end()
