extends "res://_tasks/promo/shots/d_common.gd"
## 杀人夺宝：远处发现一名修士在打怪 → 锁定（红描边）→ 遁上去 → 空战斗法 → 砸地终结 → 储物袋炸开 → 落地捡走
## 用法：rec.py d_pvp -- --pvp-x=<x> --pvp-z=<z> [--pvp-hero=yujian] [--pvp-realm=4] [--pvp-alt=10]

var site := Vector3.INF
var site_ri := 3
var hero_id := "yujian"
var realm_i := 4
var alt := 9.0
var foe: Node3D
var line_k := 0.0            # 对手身上红色锁定描边的强度（每帧写）


func _process(delta: float) -> bool:
	if foe != null and is_instance_valid(foe) and foe.get("hero") != null and is_instance_valid(foe.get("hero")):
		(foe.get("hero") as Node).call("set_lock_outline", line_k)
	return super(delta)


func run() -> void:
	for a: String in args:
		if a.begins_with("--pvp-x="):
			site = Vector3(float(a.get_slice("=", 1)), 0, 0 if site == Vector3.INF else site.z)
		elif a.begins_with("--pvp-z="):
			site = Vector3(0 if site == Vector3.INF else site.x, 0, float(a.get_slice("=", 1)))
		elif a.begins_with("--pvp-ri="):
			site_ri = int(a.get_slice("=", 1))
		elif a.begins_with("--pvp-hero="):
			hero_id = a.get_slice("=", 1)
		elif a.begins_with("--pvp-realm="):
			realm_i = int(a.get_slice("=", 1))
		elif a.begins_with("--pvp-alt="):
			alt = float(a.get_slice("=", 1))
	await boot_raid("mulan", realm_i, hero_id)
	god = true
	no_rival = true
	ui_hide()
	if site == Vector3.INF:
		site = await find_site(site_ri)
	await tp(on_ground(site.x, site.z), 0.0, 3.0)
	clear_mobs()
	var p0 := player.global_position
	var fwd := Vector3(0, 0, -1)
	var right := Vector3(1, 0, 0)
	# 对手在前方 46 米，身边一只怪让他打着
	var fp := p0 + fwd * 46.0
	fp = on_ground(fp.x, fp.z, 5.0)
	foe = rd.call("spawn_rival", fp, false)
	foe.set("engage_ok", Callable())
	foe.set("roam_skill", 0.72)
	foe.set("roam_near", 0.0)
	var prey := spawn(int((Data.REGIONS[int(Data.call("region_at", fp.x, fp.z))]["mobs"] as Array)[0]), fp + Vector3(5.0, 0, -3.0), false, 6.0)
	prey.set("decoy", foe)
	await wait(1.2)
	say("rival %s lv=%d hp=%.0f look=%d" % [str(foe.get("display_name")), int(foe.get("lv")), float(foe.get("hp_max")), int(foe.get("look_i"))])
	await air_up()
	player.global_position = p0 + Vector3(0, alt, 0)
	player.call("face_now", 0.0)
	await wait(1.0)
	var air: Node = player.get("air")

	# ---- 1 发现：越过主角的肩，长焦看远处的修士在打怪 ----
	cam_fn(func(t: float) -> Dictionary:
		var pc := player.global_position + Vector3(0, 1.3, 0)
		var fc := foe.global_position + Vector3(0, 1.0, 0) if is_instance_valid(foe) else pc + fwd * 40.0
		var u := ease_io(t / 3.4)
		return {"pos": pc - fwd * lerpf(3.6, 2.6, u) + right * lerpf(1.5, 1.1, u) + Vector3(0, 0.5, 0), "look": pc.lerp(fc, 0.85), "fov": lerpf(34.0, 24.0, u)})
	await frames(4)
	clip("d_pvp_spot")
	await wait(3.4)
	# ---- 2 锁定：对手近景，红色描边亮起 ----
	cam_fn(func(t: float) -> Dictionary:
		if not is_instance_valid(foe):
			return {}
		var fc := foe.global_position + Vector3(0, 1.1, 0)
		var a := 0.7 + 0.25 * t
		return {"pos": fc + Vector3(sin(a) * 4.6, 0.5, cos(a) * 4.6), "look": fc, "fov": 40.0})
	await frames(4)
	clip("d_pvp_lock")
	await wait(0.7)
	for i in 30:
		line_k = float(i + 1) / 30.0
		await frames(1)
	await wait(1.4)
	# ---- 3 逼近：贴着主角侧面跟拍，遁过去 ----
	air.set("target", foe)
	air.set("_engage", 99.0)
	cam_follow(player, Vector3(3.2, 0.3, 1.4), Vector3(0, 1.0, -1.5), 62.0, 0.08)
	await frames(4)
	clip("d_pvp_rush")
	await wait(0.5)
	air.set("demo_dash", true)
	await wait_until(func() -> bool: return player.global_position.distance_to(foe.global_position) < 9.0, 4.0)
	# ---- 4 开打：双人机位环绕 ----
	foe.set("hostile", true)
	clip("d_pvp_fight_a")
	cam_two(player, foe, 1.2, 0.2, 1.4, 48.0, 8.0, 0.9, 0.35)
	duel(foe, 60.0, [[5.0, 0], [9.0, 2], [13.0, 1], [17.0, -1], [20.0, 3], [23.0, 0]], 0.35)
	await wait(10.0)
	# ---- 5 真实游玩视角（带界面）----
	clip("d_pvp_fight_hud")
	ui_show()
	cam_off(0.5)
	await wait(8.0)
	ui_hide()
	# ---- 6 再来一段低机位 ----
	clip("d_pvp_fight_b")
	cam_two(player, foe, -0.6, -0.22, 0.5, 44.0, 7.0, 0.85, 0.3)
	await wait(7.0)
	# ---- 7 终结：压到残血，下一记重手砸地 ----
	clip("d_pvp_finish")
	duel_stop = true
	await frames(3)
	cam_two(player, foe, 0.4, 0.3, 1.0, 46.0, 7.5, 0.9, 0.3)
	foe.set("hp", float(foe.get("hp_max")) * 0.04)
	foe.set("no_react", true)
	var dead_pos := foe.global_position
	for _k in 40:
		if not is_instance_valid(foe) or int(foe.get("state")) == 11:
			break
		dead_pos = foe.global_position
		air.set("target", foe)
		air.set("_engage", 99.0)
		if int(air.get("state")) == 0:
			if player.global_position.distance_to(foe.global_position) > 7.0:
				air.set("demo_dash", true)
			else:
				air.set("demo_dash", false)
				air.call("demo_heavy", "down", 0.4)
		await wait(0.2)
	air.set("demo_dash", false)
	say("rival dead=%s at %s" % [str(not is_instance_valid(foe) or int(foe.get("state")) == 11), str(dead_pos)])
	line_k = 0.0
	Combat.call("slowmo", 0.25, 0.5, 0.6)
	await wait(2.2)
	# ---- 8 夺宝：储物袋炸开，落地，逐件拾取 ----
	var drops: Array = []
	for pk: Variant in rd.get("_pickups"):
		if is_instance_valid(pk):
			drops.append(pk)
	say("drops %d" % drops.size())
	var c := dead_pos
	if drops.size() > 0:
		c = Vector3.ZERO
		for pk: Variant in drops:
			c += (pk as Node3D).global_position
		c /= float(drops.size())
	clip("d_pvp_loot")
	cam_orbit(c, 9.0, 7.0, 3.2, 2.0, 0.4, 1.2, 4.0, 50.0, 46.0, 0.4)
	player.call("force_ground")
	player.global_position = on_ground(c.x + 5.0, c.z + 5.0, 6.0)
	await wait(1.6)
	ui_show()
	cam_off(0.8)
	for pk: Variant in drops:
		if not is_instance_valid(pk):
			continue
		await walk_to((pk as Node3D).global_position, 1.6, 3.0)
		if is_instance_valid(pk):
			rd.call("pick_up", pk, -1)
		await wait(0.35)
	await wait(2.0)
	clip_end()
