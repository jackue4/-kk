extends Node
## 进图玩法自检的基类（2026-11-25 主干解耦 W2a 起；2026-12-10 体素关卡下线后瘦身）：
## 原来这里是 `--level-test desert|lab|mulan` 的整局自检（境界守卫 / 点表 / 刷怪点 / 搜点 / 首领 / 撤离 / 陨落 / 局域网双开），
## 沙海古墟 / 天工秘所 / 木兰草原跟着删了，那些步骤一起删；现在只留派生自检（--loot-test、--fj-*、--note-test、--raid-result-test、
## --unlock-test、--xp-pop-test …，`extends "res://scripts/xiu_map_selftest.gd"`）共用的几样：
##   enter(境界) 单人进涩谷（常驻世界，挂 raid_manager）、wait_hub 等回主城、put 摆位置、hush 清场、_kill 打死一只、set_realm、say / check。
## 用测试存档（raid_profile 的 selftest 档）。故意不写 class_name。

const Data := preload("res://scripts/raid_data.gd")
const Prog := preload("res://scripts/progression.gd")
const CS := preload("res://scripts/combat_stats.gd")
const Items := preload("res://scripts/raid_items.gd")
const Profile := preload("res://scripts/raid_profile.gd")

const LIMIT := 600.0

var m: Node                    # main.gd
var arg := ""
var map_id := "city"           # 进哪张图（2026-12-10 起只有涩谷挂搜打撤管理器）
var fails := 0
var passes := 0
var level: Node3D
var mgr: Node3D
var player: Player
var cam: CameraRig
var keep := false              # 每帧把气血拉满
var _t0 := 0


func _ready() -> void:
	var c: Node = m.get("cam")
	if c != null:
		c.set("capture_mouse", false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_t0 = Time.get_ticks_msec()
	_run()


func _process(_dt: float) -> void:
	if keep and player != null and is_instance_valid(player) and not player.dead:
		player.melee.hp = player.melee.HP_MAX
	if Time.get_ticks_msec() - _t0 > int(LIMIT * 1000.0):
		say("超时 %.0f 秒：退出" % LIMIT)
		print("[xiu] 总计 失败 %d 项（超时）" % (fails + 1))
		get_tree().quit(1)


func say(s: String) -> void:
	print("[xiu] " + s)


func check(name: String, ok: bool, detail := "") -> bool:
	if ok:
		passes += 1
	else:
		fails += 1
	say("%s %s · %s" % [name, "PASS" if ok else "FAIL", detail])
	return ok


func wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## 派生自检各自重写 _run；直接挂这个基类（老的 --level-test）没有东西可跑
func _run() -> void:
	await wait(0.5)
	say("--level-test 的整局自检 2026-12-10 跟着沙海古墟 / 天工秘所 / 木兰草原删了；常驻世界见 --world-test，涩谷搜打撤见 --city-raid-test")
	get_tree().quit(0)


## 设境界（存档 + 主角）：测试模式下 main 进图时保留主角现在的境界（_apply_combat_mode）
func set_realm(r: int) -> void:
	Profile.data()["realm"] = r
	player.set_realm(r, false)
	var cu := Profile.cult(r)
	Profile.set_cult(int(cu[0]), float(cu[1]))


func enter(realm: int) -> bool:
	set_realm(realm)
	m.get("level_ui").set("mode", "solo")
	var t0 := Time.get_ticks_msec()
	await m.call("_enter_level", map_id)
	while bool(m.get("_switching")):
		await get_tree().process_frame
	level = m.get("level")
	if level == null:
		check("进图（境界 %d）" % realm, false, "进不了 " + map_id)
		return false
	mgr = level.get("raid")
	if mgr == null:
		check("进图（境界 %d）" % realm, false, "关卡没有建管理器")
		return false
	var ok := str((mgr.get_script() as Script).resource_path).ends_with("scripts/raid_manager.gd") and bool(mgr.get("running"))
	return check("进图（境界 %d）" % realm, ok, "%s 用时 %d ms 出生 %s 境界 %s 管理器 %s" % [map_id, Time.get_ticks_msec() - t0,
			str(player.global_position.snapped(Vector3.ONE)), str(player.realm.get("name", "")), str((mgr.get_script() as Script).resource_path)])


## 等关卡退出、回到主城
func wait_hub(limit := 25.0) -> bool:
	var tw := 0.0
	while m.get("level") != null and tw < limit:
		await get_tree().process_frame
		tw += get_process_delta_time()
	while bool(m.get("_switching")) and tw < limit + 10.0:
		await get_tree().process_frame
		tw += get_process_delta_time()
	await wait(0.5)
	return m.get("level") == null


## 把主角摆到 p（落脚处），等脚下地块
func put(p: Vector3) -> void:
	player.force_ground()
	var y: float = level.call("floor_at", p.x, p.z, p.y + 1.0)
	player.global_position = Vector3(p.x, y + 0.05, p.z)
	player.velocity = Vector3.ZERO
	await frames(2)
	var world: Variant = level.get("world")
	var t := 0.0
	while t < 6.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		# 涩谷的城市世界没有 ready_near（整张图一次建好），等 0.25 秒就行
		var near_ok: bool = not (world is Object and (world as Object).has_method("ready_near")) or bool((world as Object).call("ready_near", player.global_position))
		if near_ok and t > 0.25:
			break
	player.global_position = Vector3(p.x, float(level.call("floor_at", p.x, p.z, p.y + 1.0)) + 0.05, p.z)
	player.velocity = Vector3.ZERO
	await frames(2)


func _kill(mb: Node3D, limit := 6.0) -> bool:
	var t := 0.0
	while is_instance_valid(mb) and bool(mb.is_alive()) and t < limit:
		mb.call("net_damage", float(mb.get("hp")) + 1.0, Vector3.FORWARD, true, "", 2.0)
		await wait(0.1)
		t += 0.1
	return not is_instance_valid(mb) or not bool(mb.is_alive())


## 自检要清场：收掉身边所有怪、压住刷怪（点数压成负的）
func hush() -> void:
	mgr.set("_credits", -1.0e9)
	for mb: Variant in (mgr.get("_mobs") as Array).duplicate():
		if is_instance_valid(mb):
			(mgr.get("_mobs") as Array).erase(mb)
			(mb as Node).queue_free()
	for f: Variant in (mgr.get("_rivals") as Array):
		if is_instance_valid(f):
			(f as Node).queue_free()
	(mgr.get("_rivals") as Array).clear()
	mgr.set("_rival_t", 1.0e9)
	await frames(2)
