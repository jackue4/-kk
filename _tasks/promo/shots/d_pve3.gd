extends "res://_tasks/promo/shots/d_common.gd"
## 打野怪（空战，第二版）：剑修冲进一群毒蝎——冲阵、身后高机位连段、侧面看飞光刀光横扫、觉醒（用游戏自己的漫画帧）、俯拍清场 + 精英遗物炸开
## 用法：rec.py d_pve3 -- --no-fajue [--x=923 --z=32 --realm=3 --hero=canghong]

var site := Vector3(923, 0, 32)
var hero_id := "canghong"
var realm_i := 3


func pack_at(c: Vector3, ids: Array, n: int, elite_n: int, hp_k: float, r := 5.0) -> Array:
	var out: Array = []
	for i in n:
		var a := TAU * float(i) / float(n) + 0.3
		var rr := r * (0.45 + 0.55 * float((i * 7) % 5) / 4.0)
		out.append(spawn(int(ids[i % ids.size()]), c + Vector3(cos(a) * rr, 0, sin(a) * rr), i < elite_n, hp_k))
	return out


func run() -> void:
	for a: String in args:
		if a.begins_with("--x="):
			site.x = float(a.get_slice("=", 1))
		elif a.begins_with("--z="):
			site.z = float(a.get_slice("=", 1))
		elif a.begins_with("--hero="):
			hero_id = a.get_slice("=", 1)
		elif a.begins_with("--realm="):
			realm_i = int(a.get_slice("=", 1))
	await boot_raid("mulan", realm_i, hero_id)
	god = true
	ui_hide()
	await tp(on_ground(site.x, site.z + 14.0), 0.0, 3.2)
	clear_mobs()
	var p0 := player.global_position
	var ri := int(Data.call("region_at", site.x, site.z))
	var pool: Array = Data.REGIONS[ri]["mobs"]
	var beast := int(pool[0])
	var brute := int(pool[1])
	say("site solids r20=%.1f pool=%s" % [solids_near(site.x, site.z, 20.0), str(pool)])
	var c := on_ground(site.x, site.z - 8.0)
	# 九只：一只精英毒蝎打头，其余大多是毒蝎，夹两只尸傀
	var pack := pack_at(c, [beast, beast, beast, brute, beast, beast, brute, beast, beast], 9, 1, 4.0, 6.5)
	await wait(1.0)
	for mb: Variant in pack:
		hold(mb)
	var air: Node = player.get("air")
	await air_up()
	player.global_position = p0 + Vector3(0, 1.0, 0)
	player.call("face_now", 0.0)
	await wait(0.6)
	var fwd := (c - p0)
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := Vector3(-fwd.z, 0, fwd.x)
	var back_yaw := atan2(-fwd.x, -fwd.z)      # 机位在主角身后（朝怪群看）的方位角

	# ---- 1 冲阵：怪群当前景（贴地），主角从远处遁进来撞上第一下 ----
	var st1 := {}
	cam_fn(func(t: float) -> Dictionary:
		var u := ease_io(t / 2.4)
		return guard({"pos": c + fwd * lerpf(10.5, 9.0, u) + right * 4.0 + Vector3(0, 1.1, 0), "look": c.lerp(player.global_position, 0.5) + Vector3(0, 1.2, 0), "fov": lerpf(40.0, 46.0, u)}, st1))
	await frames(4)
	clip("d_pve_rush")
	await wait(1.0)
	air.set("target", pack[0])
	air.set("_engage", 99.0)
	air.set("demo_dash", true)
	await wait_until(func() -> bool: return player.global_position.distance_to((pack[0] as Node3D).global_position) < 6.5, 3.0)
	air.set("demo_dash", false)
	for mb: Variant in pack:
		if is_instance_valid(mb):
			mb.set("_cd", 0.5)
			mb.set("_slam_cd", 3.0)
			mb.call("alert")
	brawl(pack, 60.0, [[9.4, 0], [16.6, -1], [20.4, 3], [23.5, 0], [26.5, 2], [29.5, 1]])
	await wait(1.2)
	# ---- 2 连段：身后斜上方的机位，慢慢从左后绕到右后 ----
	clip("d_pve_combo")
	orbit_g(player, 6.8, 6.0, 3.0, 2.4, back_yaw - 0.7, back_yaw + 0.5, 8.0, 46.0, 44.0, 0.9, "lin", 0.35)
	await wait(8.0)
	# ---- 3 飞光：侧面远一点看三道刀光贯穿怪群（技能 0 在这一段开头放）----
	clip("d_pve_skill")
	orbit_g(player, 10.5, 9.5, 2.2, 2.0, back_yaw + 1.35, back_yaw + 1.75, 7.0, 42.0, 40.0, 1.0, "lin", 0.3)
	await wait(7.0)
	# ---- 4 觉醒：镜头还给游戏（它自己有漫画冲击帧）；之后俯拍清场 ----
	clip("d_pve_awaken")
	cam_off(0.25)
	await wait(2.6)
	for mb: Variant in pack:
		if alive(mb):
			mb.set("hp", minf(float(mb.get("hp")), float(mb.get("hp_max")) * 0.16))
	orbit_g(player, 8.5, 10.0, 6.5, 8.0, back_yaw + 0.4, back_yaw + 1.6, 9.0, 50.0, 50.0, 0.6, "lin", 0.5)
	await wait(6.0)
	for mb: Variant in pack:
		if alive(mb):
			mb.set("hp", minf(float(mb.get("hp")), float(mb.get("hp_max")) * 0.03))
	await wait_until(func() -> bool: return nearest(pack) == null, 6.0)
	await wait(2.2)
	clip_end()
	say("pack left=%s drops=%d" % [str(nearest(pack) != null), (rd.get("_pickups") as Array).size()])
