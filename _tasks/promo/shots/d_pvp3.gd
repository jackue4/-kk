extends "res://_tasks/promo/shots/d_common.gd"
## 杀人夺宝补镜头：「远处发现」（主角在前景一侧、远处修士在打怪，机位按两人连线摆，左右各拍一条）+「起步冲刺」的侧面跟拍
## 用法：rec.py d_pvp3 -- --no-fajue [--pvp-x=627 --pvp-z=-248 --pvp-realm=3 --pvp-hero=yujian]

var site := Vector3(627, 0, -248)
var hero_id := "yujian"
var realm_i := 3
var alt := 4.0
var foe: Node3D


func spot_cam(sgn: float, dur: float) -> void:
	var st := {}
	cam_fn(func(t: float) -> Dictionary:
		if not is_instance_valid(foe):
			return {}
		var pc := player.global_position + Vector3(0, 1.0, 0)
		var fc := foe.global_position + Vector3(0, 1.0, 0)
		var back := pc - fc
		back.y = 0.0
		back = back.normalized()
		var perp := Vector3(back.z, 0.0, -back.x) * sgn
		var u := ease_io(t / dur)
		# 机位在「修士 → 主角」连线的延长线上再往后 8 米、往侧面错开：主角落在画面一侧三分之一处，修士在画面中间偏另一侧
		var pos := pc + back * lerpf(8.5, 7.5, u) + perp * lerpf(2.6, 2.1, u) + Vector3(0, lerpf(1.3, 0.9, u), 0)
		var look := fc.lerp(pc, 0.12) - perp * 1.6
		return guard({"pos": pos, "look": look, "fov": lerpf(19.0, 13.5, u)}, st))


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
	await boot_raid("mulan", realm_i, hero_id)
	god = true
	ui_hide()
	await tp(on_ground(site.x, site.z + 17.0), 0.0, 3.2)
	clear_mobs()
	var p0 := player.global_position
	var fp := on_ground(p0.x, p0.z - 27.0, 2.0)
	foe = rd.call("spawn_rival", fp, false)
	foe.set("engage_ok", Callable())
	foe.set("roam_near", 0.0)
	var ri := int(Data.call("region_at", fp.x, fp.z))
	var prey := spawn(int((Data.REGIONS[ri]["mobs"] as Array)[0]), fp + Vector3(-3.0, 0, -2.0), false, 30.0)
	prey.set("decoy", foe)
	prey.call("alert")
	await air_up()
	player.global_position = p0 + Vector3(0, alt, 0)
	player.call("face_now", 0.0)
	await wait(2.0)
	say("rival %s at %s player %s" % [str(foe.get("display_name")), str(foe.global_position), str(player.global_position)])
	# ---- 1 发现（右侧机位 / 左侧机位各一条）----
	spot_cam(1.0, 4.0)
	await frames(4)
	clip("d_pvp_spot_r")
	await wait(4.0)
	spot_cam(-1.0, 4.0)
	await frames(4)
	clip("d_pvp_spot_l")
	await wait(4.0)
	say("rival now %s dist %.1f" % [str(foe.global_position), foe.global_position.distance_to(player.global_position)])
	# ---- 2 起步冲刺：侧面跟拍（主角在画面中间偏左，朝画面右前方冲出去）----
	clip_end()
	player.global_position = p0 + Vector3(0, alt, 34.0)
	await wait(0.8)
	var air: Node = player.get("air")
	air.set("target", foe)
	air.set("_engage", 99.0)
	var to_f := (foe.global_position - player.global_position)
	to_f.y = 0.0
	to_f = to_f.normalized()
	var sd := Vector3(-to_f.z, 0.0, to_f.x)
	cam_follow(player, sd * 3.4 - to_f * 1.2 + Vector3(0, 0.5, 0), to_f * 1.4 + Vector3(0, 0.9, 0), 58.0, 0.06)
	await frames(4)
	clip("d_pvp_rush_side")
	await wait(0.8)
	air.set("demo_dash", true)
	await wait_until(func() -> bool: return player.global_position.distance_to(foe.global_position) < 8.0, 3.0)
	await wait(0.4)
	air.set("demo_dash", false)
	clip_end()
