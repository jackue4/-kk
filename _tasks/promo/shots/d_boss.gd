extends "res://_tasks/promo/shots/d_common.gd"
## 首领战：沙海古墟「黄金神塔」的金塔守灵 · 凌幽（ExBoss：追踪弹 + 螺旋弹幕）

func run() -> void:
	await boot_raid("desert", 3, "canghong")
	god = true
	var lv: Node = m.get("level")
	var b: Dictionary = {}
	for e: Dictionary in rd.get("_bosses"):
		say("lair %s id=%s layer=%s pos=%s" % [str(e.get("name", "")), str(e.get("id", "")), str(e.get("layer", "")), str(e["pos"])])
		if str(e.get("id", "")) == "lingyou":
			b = e
	if b.is_empty():
		b = (rd.get("_bosses") as Array)[0]
	var bp: Vector3 = b["pos"]
	var stand: Vector3 = lv.call("find_spawn_near", bp, 24.0, 40.0, null)
	say("boss pos %s stand %s" % [str(bp), str(stand)])
	ui_hide()
	await tp3(stand, yaw_to(stand, bp), 2.5)
	await wait_until(func() -> bool: return int(b["state"]) == 1, 8.0)
	var bm: Node3D = b.get("node")
	if bm == null or not is_instance_valid(bm):
		say("FAIL boss not spawned")
		return
	say("boss %s hp=%.0f at %s arena=%s" % [str(bm.get("display_name")), float(bm.get("hp")), str(bm.global_position), str(b.get("arena"))])
	var hp0: float = float(bm.get("hp_max"))
	var bpos := bm.global_position
	var to_p := (player.global_position - bpos)
	to_p.y = 0.0
	to_p = to_p.normalized()
	var side := Vector3(to_p.z, 0.0, -to_p.x)
	# 1 首领登场：从脚下贴地仰拍，摇上去
	cam_move({"pos": bpos + to_p * 9.0 + side * 3.0 + Vector3(0, 0.8, 0), "look": bpos + Vector3(0, 2.0, 0), "fov": 50.0},
			{"pos": bpos + to_p * 13.0 + side * 1.0 + Vector3(0, 2.2, 0), "look": bpos + Vector3(0, 5.5, 0), "fov": 42.0}, 3.2)
	await frames(4)
	clip("d_boss_intro")
	await wait(3.2)
	clip_end()
	# 2 主角背后低机位：首领压在画面上方，弹幕迎面来
	await air_up()
	(player.get("air") as Node).set("target", bm)
	cam_follow(player, to_p * 6.5 + side * 2.6 + Vector3(0, 0.4, 0), (bpos - player.global_position) * 0.5 + Vector3(0, 3.0, 0), 58.0, 0.3)
	await frames(4)
	clip("d_boss_face")
	await wait(4.0)
	# 3 开打：大全景环绕，看螺旋弹幕
	brawl([bm], 26.0, [[2.0, 0], [6.0, 2], [9.5, 1], [13.0, 3], [16.5, 0], [20.0, 2]], 0.24, 2.6)
	await wait(5.0)
	say("fight: boss hp %.2f dist %.1f player y %.1f" % [float(bm.get("hp")) / hp0, player.global_position.distance_to(bm.global_position), player.global_position.y])
	clip("d_boss_wide")
	cam_two(player, bm, atan2(to_p.x, to_p.z) + 0.9, 0.16, 9.0, 52.0, 17.0, 0.9)
	await wait(9.0)
	clip("d_boss_close")
	cam_two(player, bm, atan2(to_p.x, to_p.z) - 0.5, -0.14, 2.2, 46.0, 9.5, 0.8)
	await wait(8.0)
	# 4 终结：觉醒 + 大招，首领倒下，遗藏炸开
	say("pre-kill: boss hp %.2f dist %.1f" % [float(bm.get("hp")) / hp0, player.global_position.distance_to(bm.global_position)])
	clip("d_boss_kill")
	bm.set("hp", minf(float(bm.get("hp")), hp0 * 0.03))
	var air: Node = player.get("air")
	air.set("awaken", 100.0)
	air.call("press_awaken")
	await wait(2.2)
	cam_two(player, bm, atan2(to_p.x, to_p.z) + 0.3, 0.2, 3.0, 50.0, 11.0, 0.8)
	brawl([bm], 6.0, [[0.2, 3], [2.5, 0]])
	await wait_until(func() -> bool: return not alive(bm), 5.0)
	if alive(bm):
		# 兜底：大招没收掉就直接补一记（照常走受击 → 倒下 → 遗藏）
		say("fallback kill, boss hp %.3f" % (float(bm.get("hp")) / hp0))
		bm.set("hp", 0.5)
		bm.call("air_hit", player, {"dmg": 1.0e12, "dir": Vector3(0, 0, -1), "heavy": true, "kb": 0.0, "stun": 0.3})
		await wait(0.3)
	say("boss dead=%s" % str(not alive(bm)))
	await wait(3.0)
	clip_end()
