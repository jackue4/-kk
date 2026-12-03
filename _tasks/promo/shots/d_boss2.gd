extends "res://_tasks/promo/shots/d_common.gd"
## 首领战（第二版，补「首领出招、主角躲闪」）：金塔守灵 · 凌幽残血时的密集螺旋弹幕——主角在弹幕里瞬身穿行、俯瞰弹幕图案、贴身反击、觉醒终结
## 用法：rec.py d_boss2 -- --no-fajue

var bm: Node3D
var hp_floor := 0.12       # 首领的血压在这个比例（螺旋弹幕的弹数随掉血变多：一成二时一轮约 45 发）
var hold_hp := true


func _process(delta: float) -> bool:
	if hold_hp and bm != null and is_instance_valid(bm) and bool(bm.call("is_alive")):
		bm.set("hp", float(bm.get("hp_max")) * hp_floor)
	return super(delta)


func blink_side(left: bool) -> void:
	var act := "move_left" if left else "move_right"
	Input.action_press(act)
	player.call("request_blink")
	await frames(8)
	Input.action_release(act)


func run() -> void:
	await boot_raid("desert", 3, "canghong")
	god = true
	var lv: Node = m.get("level")
	var b: Dictionary = {}
	for e: Dictionary in rd.get("_bosses"):
		if str(e.get("id", "")) == "lingyou":
			b = e
	var bp: Vector3 = b["pos"]
	var out := Vector3(-0.83, 0.0, 0.55)        # 首领 → 主角站位的方向（上一版的站位，开阔）
	var side := Vector3(out.z, 0.0, -out.x)
	var stand := bp + out * 15.0
	ui_hide()
	await tp3(stand, yaw_to(stand, bp), 2.5)
	await wait_until(func() -> bool: return int(b["state"]) == 1, 8.0)
	bm = b.get("node")
	if bm == null or not is_instance_valid(bm):
		say("FAIL boss not spawned")
		return
	var hp0: float = float(bm.get("hp_max"))
	var bpos := bm.global_position
	say("boss at %s stand %s floor %.1f" % [str(bpos), str(stand), float(rd.call("_floor", stand.x, stand.z, stand.y + 1.0))])
	await air_up()
	var air: Node = player.get("air")
	air.set("target", null)
	cam.set("yaw", yaw_to(player.global_position, bpos))
	await wait(5.5)        # 等第一轮密集螺旋放出来

	# ---- 1 弹幕里穿行：主角身后斜上方，弹幕迎面压过来，主角左右瞬身 ----
	var st1 := {"p": Vector3.INF}
	cam_fn(func(_t: float) -> Dictionary:
		var pc := player.global_position
		var want := pc + out * 7.5 + side * 2.2 + Vector3(0, 3.6, 0)
		if (st1["p"] as Vector3) == Vector3.INF:
			st1["p"] = want
		st1["p"] = (st1["p"] as Vector3).lerp(want, 1.0 - exp(-(1.0 / FPS) / 0.35))
		return guard({"pos": st1["p"], "look": pc.lerp(bpos, 0.55) + Vector3(0, 1.6, 0), "fov": 52.0}, st1))
	await frames(4)
	clip("d_boss_barrage")
	for i in 5:
		await wait(1.5)
		cam.set("yaw", yaw_to(player.global_position, bpos))
		await blink_side(i % 2 == 0)
	await wait(1.5)
	# ---- 2 俯瞰：弹幕的螺旋图案 ----
	clip("d_boss_spiral")
	orbit_g(bpos, 13.0, 15.0, 17.0, 19.0, 0.6, 1.5, 8.0, 52.0, 50.0, 0.5, "lin")
	for i in 4:
		await wait(1.7)
		cam.set("yaw", yaw_to(player.global_position, bpos))
		await blink_side(i % 2 == 1)
	await wait(0.6)
	# ---- 3 反击：遁进去贴身连斩（首领身后有弹幕），双人近机位 ----
	clip("d_boss_strike")
	air.set("target", bm)
	air.set("_engage", 99.0)
	cam_two(player, bm, atan2(out.x, out.z) + 0.9, 0.18, 1.6, 44.0, 7.0, 0.8, 0.3)
	air.set("demo_dash", true)
	await wait_until(func() -> bool: return player.global_position.distance_to(bm.global_position) < 7.0, 2.0)
	air.set("demo_dash", false)
	brawl([bm], 40.0, [[1.5, 0], [5.0, 2], [8.0, 1]], 0.24, 3.2)
	await wait(9.0)
	# ---- 4 终结：觉醒 + 一线天（游戏自己的演出镜头），首领倒下，遗藏炸开 ----
	clip("d_boss_kill")
	hold_hp = false
	bm.set("hp", hp0 * 0.03)
	cam_off(0.3)
	air.set("awaken", 100.0)
	air.call("press_awaken")
	await wait(2.2)
	cam_two(player, bm, atan2(out.x, out.z) + 0.3, 0.2, 2.6, 48.0, 9.0, 0.8, 0.3)
	(player.get("kit") as Node).call("press", 3)
	await wait_until(func() -> bool: return not alive(bm), 5.0)
	if alive(bm):
		say("fallback kill")
		bm.set("hp", 0.5)
		bm.call("air_hit", player, {"dmg": 1.0e12, "dir": Vector3(0, 0, -1), "heavy": true, "kb": 0.0, "stun": 0.3})
	say("boss dead=%s" % str(not alive(bm)))
	orbit_g(bpos, 9.0, 11.0, 3.0, 5.0, atan2(out.x, out.z) + 0.3, atan2(out.x, out.z) + 1.0, 4.0, 48.0, 50.0, 1.0, "io", 0.6)
	await wait(4.0)
	clip_end()
