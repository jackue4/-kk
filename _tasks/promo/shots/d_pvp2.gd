extends "res://_tasks/promo/shots/d_common.gd"
## 杀人夺宝（第二版）：远处发现一名修士在打怪 → 锁定（红描边）→ 遁上去 → 空战斗法 → 砸地终结 → 储物袋炸开 → 落地捡走
## 用法：rec.py d_pvp2 -- --no-fajue --pvp-x=<x> --pvp-z=<z> [--pvp-hero=yujian] [--pvp-realm=3] [--pvp-alt=5]

var site := Vector3(627, 0, -212)
var hero_id := "yujian"
var realm_i := 3
var alt := 5.0
var foe: Node3D
var line_k := 0.0            # 对手身上红色锁定描边的强度（每帧写）


func _process(delta: float) -> bool:
	if foe != null and is_instance_valid(foe) and foe.get("hero") != null and is_instance_valid(foe.get("hero")):
		(foe.get("hero") as Node).call("set_lock_outline", line_k)
	return super(delta)


func foe_dead() -> bool:
	return foe == null or not is_instance_valid(foe) or int(foe.get("state")) == 11


func up(p: Vector3, min_h := 0.7) -> Vector3:
	return Vector3(p.x, maxf(p.y, ground(p.x, p.z) + min_h), p.z)


func run() -> void:
	for a: String in args:
		if a.begins_with("--pvp-x="):
			site.x = float(a.get_slice("=", 1))
		elif a.begins_with("--pvp-z="):
			site.z = float(a.get_slice("=", 1))
		elif a.begins_with("--pvp-hero="):
			hero_id = a.get_slice("=", 1)
		elif a.begins_with("--pvp-realm="):
			realm_i = int(a.get_slice("=", 1))
		elif a.begins_with("--pvp-alt="):
			alt = float(a.get_slice("=", 1))
	await boot_raid("mulan", realm_i, hero_id)
	god = true
	ui_hide()
	await tp(on_ground(site.x, site.z + 17.0), 0.0, 3.2)
	clear_mobs()
	var p0 := player.global_position
	var fwd := Vector3(0, 0, -1)
	var right := Vector3(1, 0, 0)
	# 对手在前方 34 米，身边一只厚血的怪让他打着
	var fp := on_ground(p0.x, p0.z - 34.0, 2.5)
	foe = rd.call("spawn_rival", fp, false)
	foe.set("engage_ok", Callable())
	foe.set("roam_skill", 0.75)
	foe.set("roam_near", 0.0)
	var ri := int(Data.call("region_at", fp.x, fp.z))
	var prey := spawn(int((Data.REGIONS[ri]["mobs"] as Array)[0]), fp + Vector3(-4.0, 0, -2.0), false, 8.0)
	prey.set("decoy", foe)
	prey.call("alert")
	await wait(1.0)
	say("rival %s lv=%d hp=%.0f look=%d region=%d" % [str(foe.get("display_name")), int(foe.get("lv")), float(foe.get("hp_max")), int(foe.get("look_i")), ri])
	await air_up()
	player.global_position = p0 + Vector3(0, alt, 0)
	player.call("face_now", 0.0)
	await wait(1.2)
	var air: Node = player.get("air")

	# ---- 1 发现：主角在左前景，长焦压过去，远处的修士在打怪 ----
	cam_fn(func(t: float) -> Dictionary:
		var pc := player.global_position + Vector3(0, 1.0, 0)
		var fc := (foe.global_position + Vector3(0, 1.0, 0)) if is_instance_valid(foe) else pc + fwd * 34.0
		var u := ease_io(t / 3.6)
		var pos := pc - fwd * lerpf(10.5, 9.0, u) + right * lerpf(2.6, 1.7, u) + Vector3(0, lerpf(1.6, 1.1, u), 0)
		return {"pos": pos, "look": pc.lerp(fc, 0.9) + right * 0.6, "fov": lerpf(22.0, 15.0, u)})
	await frames(4)
	clip("d_pvp_spot")
	await wait(3.6)
	# ---- 2 锁定：对手近景，红色描边亮起（这时把主角悄悄挪远，给下一镜留出冲刺的距离）----
	cam_fn(func(t: float) -> Dictionary:
		if not is_instance_valid(foe):
			return {}
		var fc := foe.global_position + Vector3(0, 0.9, 0)
		var a := 2.5 + 0.22 * t
		return {"pos": up(fc + Vector3(sin(a) * 4.4, 0.7, cos(a) * 4.4), 0.9), "look": fc, "fov": 38.0})
	await frames(4)
	clip("d_pvp_lock")
	player.global_position = p0 + Vector3(0, alt, 30.0)
	await wait(0.6)
	for i in 24:
		line_k = float(i + 1) / 24.0
		await frames(1)
	await wait(1.5)
	# ---- 3 逼近：先贴着主角侧面跟拍起步，再切到对手身后看他撞进来 ----
	air.set("target", foe)
	air.set("_engage", 99.0)
	cam_follow(player, Vector3(3.0, 0.4, -2.2), Vector3(0, 0.9, -3.0), 60.0, 0.05)
	await frames(4)
	clip("d_pvp_rush")
	await wait(0.7)
	air.set("demo_dash", true)
	await wait(0.45)
	cam_fn(func(_t: float) -> Dictionary:
		if not is_instance_valid(foe):
			return {}
		var fc := foe.global_position + Vector3(0, 1.0, 0)
		var to_p := (player.global_position - foe.global_position)
		to_p.y = 0.0
		to_p = to_p.normalized() if to_p.length() > 0.1 else Vector3(0, 0, 1)
		var sd := Vector3(to_p.z, 0, -to_p.x)
		return {"pos": up(fc - to_p * 3.4 + sd * 1.5 + Vector3(0, 0.5, 0), 0.9), "look": fc.lerp(player.global_position + Vector3(0, 1.0, 0), 0.55), "fov": 50.0})
	if is_instance_valid(prey):
		prey.queue_free()
	foe.set("hostile", true)
	await wait_until(func() -> bool: return player.global_position.distance_to(foe.global_position) < 8.0, 3.0)
	# ---- 4 开打：双人近机位环绕 ----
	duel(foe, 60.0, [[4.0, 0], [8.0, 2], [12.0, 1], [16.5, -1], [19.5, 3], [22.5, 0], [26.0, 2]], 0.4)
	await wait(1.2)
	clip("d_pvp_fight_a")
	cam_two(player, foe, 2.2, 0.2, 1.2, 42.0, 5.5, 0.75, 0.25)
	await wait(10.0)
	# ---- 5 真实游玩视角（带界面）----
	clip("d_pvp_fight_hud")
	ui_show()
	cam_off(0.5)
	await wait(8.0)
	ui_hide()
	# ---- 6 再来一段贴地仰拍 ----
	clip("d_pvp_fight_b")
	cam_two(player, foe, -0.8, -0.24, 0.3, 40.0, 5.0, 0.7, 0.3)
	await wait(7.0)
	# ---- 7 终结：对手露了破绽，一记下劈砸进地里 ----
	duel_stop = true
	await frames(4)
	foe.set("ai_enabled", false)
	foe.set("no_react", true)
	foe.set("hp", float(foe.get("hp_max")) * 0.03)
	clip("d_pvp_finish")
	cam_two(player, foe, 0.5, 0.35, 0.9, 42.0, 5.5, 0.75, 0.3)
	var dead_pos := foe.global_position
	var slowed := false
	for _k in 60:
		if foe_dead():
			break
		dead_pos = foe.global_position
		air.set("target", foe)
		air.set("_engage", 99.0)
		foe.set("hp", minf(float(foe.get("hp")), float(foe.get("hp_max")) * 0.03))
		if int(air.get("state")) == 0:
			if player.global_position.distance_to(foe.global_position) > 6.0:
				air.set("demo_dash", true)
			else:
				air.set("demo_dash", false)
				air.call("demo_heavy", "down", 0.4)
		await wait(0.1)
	air.set("demo_dash", false)
	say("rival dead=%s at %s" % [str(foe_dead()), str(dead_pos)])
	line_k = 0.0
	Combat.call("slowmo", 0.2, 0.3, 0.5)
	# ---- 8 夺宝：储物袋炸开，主角落下来，逐件拾取 ----
	var c := on_ground(dead_pos.x, dead_pos.z)
	cam_orbit(c, 8.5, 6.0, 3.0, 1.5, 0.6, 1.5, 4.5, 48.0, 44.0, 0.5, "io", 0.5)
	await wait(1.6)
	clip("d_pvp_loot")
	var drops: Array = []
	for pk: Variant in rd.get("_pickups"):
		if is_instance_valid(pk):
			drops.append(pk)
	say("drops %d" % drops.size())
	if drops.size() > 0:
		c = Vector3.ZERO
		for pk: Variant in drops:
			c += (pk as Node3D).global_position
		c /= float(drops.size())
	player.call("force_ground")
	if player.global_position.distance_to(c) > 12.0:
		player.global_position = on_ground(c.x + 6.0, c.z + 6.0, 5.0)
	await wait(1.4)
	walk_to(c, 3.0, 3.0)
	await wait(1.6)
	clip("d_pvp_pick")
	ui_show()
	cam_off(0.9)
	await wait(0.9)
	for pk: Variant in drops:
		if not is_instance_valid(pk):
			continue
		await walk_to((pk as Node3D).global_position, 1.6, 3.0)
		if is_instance_valid(pk):
			rd.call("pick_up", pk, -1)
		await wait(0.3)
	await wait(2.2)
	clip_end()
