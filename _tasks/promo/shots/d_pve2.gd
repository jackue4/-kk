extends "res://_tasks/promo/shots/d_common.gd"
## 打野怪（空战）：剑修冲进刷怪点的一群怪——冲阵、贴身环绕连段、飞光刀光横扫、觉醒大招清场、精英遗物炸开；再来一段带界面的真实游玩
## 用法：rec.py d_pve2 -- --x=<x> --z=<z> [--realm=2] [--hero=canghong]

var site := Vector3.INF
var site_ri := 1
var hero_id := "canghong"
var realm_i := 2


func pack_at(c: Vector3, pool: Array, n: int, elite_n: int, hp_k: float, r := 5.0) -> Array:
	var out: Array = []
	for i in n:
		var a := TAU * float(i) / float(n) + 0.3
		var rr := r * (0.45 + 0.55 * float((i * 7) % 5) / 4.0)
		out.append(spawn(int(pool[i % pool.size()]), c + Vector3(cos(a) * rr, 0, sin(a) * rr), i < elite_n, hp_k))
	return out


func run() -> void:
	for a: String in args:
		if a.begins_with("--x="):
			site = Vector3(float(a.get_slice("=", 1)), 0, 0 if site == Vector3.INF else site.z)
		elif a.begins_with("--z="):
			site = Vector3(0 if site == Vector3.INF else site.x, 0, float(a.get_slice("=", 1)))
		elif a.begins_with("--hero="):
			hero_id = a.get_slice("=", 1)
		elif a.begins_with("--realm="):
			realm_i = int(a.get_slice("=", 1))
		elif a.begins_with("--ri="):
			site_ri = int(a.get_slice("=", 1))
	await boot_raid("mulan", realm_i, hero_id)
	god = true
	ui_hide()
	if site == Vector3.INF:
		site = await find_site(site_ri)
	await tp(on_ground(site.x, site.z + 12.0), 0.0, 3.0)
	clear_mobs()
	var p0 := player.global_position
	var ri := int(Data.call("region_at", site.x, site.z))
	var pool: Array = Data.REGIONS[ri]["mobs"]
	var c := on_ground(site.x, site.z - 12.0)
	var pack := pack_at(c, pool, 8, 1, 1.6, 6.0)
	await wait(1.0)
	for mb: Variant in pack:
		hold(mb)
	var air: Node = player.get("air")
	await air_up()
	player.global_position = p0 + Vector3(0, 1.2, 0)
	await wait(0.6)

	# ---- 1 冲阵：怪群当前景，主角从远处遁进来 ----
	var fwd := (c - p0)
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := Vector3(-fwd.z, 0, fwd.x)
	cam_fn(func(t: float) -> Dictionary:
		var u := ease_io(t / 2.6)
		return {"pos": c + fwd * lerpf(9.0, 7.5, u) + right * 3.5 + Vector3(0, 1.0, 0), "look": player.global_position + Vector3(0, 1.2, 0), "fov": lerpf(42.0, 50.0, u)})
	await frames(4)
	clip("d_pve_rush")
	await wait(0.9)
	air.set("target", pack[0])
	air.set("_engage", 99.0)
	air.set("demo_dash", true)
	await wait_until(func() -> bool: return player.global_position.distance_to((pack[0] as Node3D).global_position) < 7.0, 3.0)
	air.set("demo_dash", false)
	# ---- 2 贴身环绕：连段 + 飞光三连 ----
	for mb: Variant in pack:
		if is_instance_valid(mb):
			mb.set("_cd", 0.6)
			mb.set("_slam_cd", 3.0)
			mb.call("alert")
	cam_orbit(player, 6.5, 5.5, 0.9, 1.8, atan2(right.x, right.z) + 0.3, atan2(right.x, right.z) + 2.4, 9.0, 54.0, 50.0, 1.1, "lin", 0.3)
	brawl(pack, 30.0, [[2.6, 0], [6.5, 2], [9.5, 1], [13.0, -1], [16.0, 3], [19.0, 0], [22.0, 2]])
	await wait(8.5)
	# ---- 3 拉高：看一片横扫 + 觉醒清场 ----
	clip("d_pve_sweep")
	cam_orbit(player, 9.0, 11.0, 4.5, 6.5, atan2(right.x, right.z) + 2.4, atan2(right.x, right.z) + 4.4, 11.0, 52.0, 52.0, 0.8, "lin", 0.5)
	await wait(6.5)
	for mb: Variant in pack:
		if alive(mb):
			mb.set("hp", minf(float(mb.get("hp")), float(mb.get("hp_max")) * 0.12))
	await wait(4.5)
	await wait_until(func() -> bool: return nearest(pack) == null, 6.0)
	await wait(1.6)
	clip_end()
	say("pack left=%s drops=%d" % [str(nearest(pack) != null), (rd.get("_pickups") as Array).size()])

	# ---- 4 带界面的真实游玩：第二群，镜头用游戏自己的跟随机位 ----
	for pk: Variant in (rd.get("_pickups") as Array).duplicate():
		if is_instance_valid(pk):
			rd.call("pick_up", pk, -1)
	await wait(1.0)
	player.call("force_ground")
	await wait(0.6)
	var p1 := player.global_position
	var c2 := on_ground(p1.x - 14.0, p1.z - 10.0)
	var pack2 := pack_at(c2, pool, 7, 1, 1.4, 5.0)
	await wait(0.8)
	ui_show()
	cam_off(0.0)
	(cam as Node).call("snap", yaw_to(p1, c2), -0.2, 8.5)
	await air_up()
	await wait(0.4)
	clip("d_pve_hud")
	brawl(pack2, 16.0, [[1.5, 0], [5.0, 2], [8.0, 1], [11.0, 3]])
	await wait(13.0)
	await wait_until(func() -> bool: return nearest(pack2) == null, 5.0)
	await wait(1.5)
	clip_end()
