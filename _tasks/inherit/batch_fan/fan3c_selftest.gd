extends Node
## 凡阶 3C 接口自检（2026-12-02，接口说明 .claude/skills/inherit-forge/references/framework.md 第十一节）。
## 跑法：python -I _tasks/trailer/run_hidden.py . _shots/fan3c_probe --resolution 1280x720 -- --fan3c-test --touch
## 正常开机 → 试剑台 → 主角换成英雄（御剑）、元婴 → 挂一个假传承 kit（fan3c_probe_kit.gd）→ 逐个验：
##   drive_move（空战 / 地面接管、空战不自动落地、land_now）· jump_press（地面 / 空战）· blink_press · cam_req（各量平滑到位、回位、focus / follow）
##   · 触屏 btn_text / btn_act · 第 18 位隐身（远端木偶淡没、stealthed、Proj.hidden / nearest / pick_target 跳过、近身幽影、关掉复原）
## 每条一行 [fan3c] PASS / FAIL，最后一行汇总，退出码 = 有没有 FAIL。

const ProbeKit := preload("res://_tasks/inherit/batch_fan/fan3c_probe_kit.gd")
const Remote := preload("res://scripts/remote_player.gd")
const Proj := preload("res://scripts/spell_projectile.gd")

var m: Node
var arg := ""
var player: Player
var cam: CameraRig
var kit: Node
var passes := 0
var fails := 0


func _ready() -> void:
	_run.call_deferred()


func wait(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout


func check(tag: String, ok: bool, detail: String) -> void:
	if ok:
		passes += 1
	else:
		fails += 1
	print("[fan3c] %s %s  %s" % ["PASS" if ok else "FAIL", tag, detail])


func _press(action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)
	await get_tree().process_frame
	await get_tree().process_frame
	var ev2 := InputEventAction.new()
	ev2.action = action
	ev2.pressed = false
	Input.parse_input_event(ev2)
	await get_tree().process_frame


func _run() -> void:
	await wait(1.5)
	player = m.get("player")
	cam = m.get("cam")
	cam.capture_mouse = false
	await m.call("_goto_test_hall")
	await wait(1.0)
	player.set_hero("yujian")
	player.set_realm(3, false)
	await wait(0.4)
	var hero_kit: Node = player.kit
	kit = ProbeKit.new()
	kit.name = "Fan3cProbeKit"
	kit.set("player", player)
	player.add_child(kit)
	player.kit = kit
	await _t_drive()
	await _t_jump()
	await _t_blink()
	await _t_cam()
	await _t_touch()
	await _t_stealth()
	# 换回英雄 kit：镜头请求全部回位、接管标记清掉
	player.kit = hero_kit
	kit.queue_free()
	await wait(2.5)
	check("restore", cam.req == cam.REQ_ZERO and cam.req_focus_k == 0.0 and cam.req_follow_k == 0.0 and not player.kit_drv,
			"req=%s focus=%.3f follow=%.3f kit_drv=%s" % [str(cam.req), cam.req_focus_k, cam.req_follow_k, str(player.kit_drv)])
	print("[fan3c] 结果 %d PASS / %d FAIL" % [passes, fails])
	await wait(0.3)
	get_tree().quit(1 if fails > 0 else 0)


# ---------- drive_move / land_now ----------

func _t_drive() -> void:
	player.enter_air_combat()
	await wait(0.9)
	kit.set("drive", null)
	await wait(0.3)
	check("drive_off", player.st == Player.St.AIR and not player.kit_drv, "st=%d kit_drv=%s" % [player.st, str(player.kit_drv)])
	var p0 := player.global_position
	var n0 := int(kit.get("drive_n"))
	kit.set("drive", Vector3(6.0, 0.0, 0.0))
	await wait(0.5)
	var dx := player.global_position.x - p0.x
	check("drive_air", player.st == Player.St.AIR and player.kit_drv and dx > 2.0 and dx < 4.2 and int(kit.get("drive_n")) - n0 > 10,
			"dx=%.2f（期望约 3）drive_n+%d kit_drv=%s" % [dx, int(kit.get("drive_n")) - n0, str(player.kit_drv)])
	# 往下压到地面：接管时不自动落地
	kit.set("drive", Vector3(0.0, -10.0, 0.0))
	await wait(1.2)
	var y_floor := float(kit.call("floor_y", player.global_position))
	check("drive_no_autoland", player.st == Player.St.AIR and player.global_position.y - y_floor < 0.6,
			"st=%d 离地 %.2f" % [player.st, player.global_position.y - y_floor])
	var landed := bool(kit.call("land_now"))
	check("land_now", landed and player.st == Player.St.GROUND, "landed=%s st=%d" % [str(landed), player.st])
	await wait(0.3)
	var p1 := player.global_position
	kit.set("drive", Vector3(0.0, -1.0, 5.0))
	await wait(0.6)
	var dz := player.global_position.z - p1.z
	check("drive_ground", player.st == Player.St.GROUND and player.kit_drv and dz > 2.0 and dz < 4.0, "dz=%.2f（期望约 3）st=%d" % [dz, player.st])
	kit.set("drive", null)
	await wait(0.3)


# ---------- jump_press ----------

func _t_jump() -> void:
	# 地面：kit 接住 = 不腾空
	kit.set("jump_consume", true)
	var j0 := int(kit.get("jump_n"))
	await _press("jump")
	await wait(0.3)
	check("jump_ground_eat", int(kit.get("jump_n")) > j0 and player.st == Player.St.GROUND, "jump_n+%d st=%d" % [int(kit.get("jump_n")) - j0, player.st])
	# 地面：kit 不接 = 照常（结丹起按跳腾空进空战）
	kit.set("jump_consume", false)
	var j1 := int(kit.get("jump_n"))
	await _press("jump")
	await wait(0.4)
	check("jump_ground_pass", int(kit.get("jump_n")) > j1 and player.st == Player.St.AIR, "jump_n+%d st=%d" % [int(kit.get("jump_n")) - j1, player.st])
	# 空战：钩子被问到、不改状态
	await wait(0.4)
	var j2 := int(kit.get("jump_n"))
	await _press("jump")
	await wait(0.2)
	check("jump_air", int(kit.get("jump_n")) > j2 and player.st == Player.St.AIR, "jump_n+%d st=%d" % [int(kit.get("jump_n")) - j2, player.st])


# ---------- blink_press ----------

func _t_blink() -> void:
	await wait(0.5)
	player.set("_blink_cd", 0.0)
	player.dash_n = 2.0
	kit.set("blink_consume", true)
	var b0 := int(kit.get("blink_n"))
	var ok := player.blink()
	check("blink_eat", ok and not player.is_dashing() and absf(player.dash_n - 2.0) < 0.01 and int(kit.get("blink_n")) == b0 + 1,
			"ret=%s dashing=%s dash_n=%.2f" % [str(ok), str(player.is_dashing()), player.dash_n])
	kit.set("blink_consume", false)
	await wait(0.2)
	player.set("_blink_cd", 0.0)
	var ok2 := player.blink()
	check("blink_pass", ok2 and player.is_dashing() and player.dash_n < 1.99, "ret=%s dashing=%s dash_n=%.2f" % [str(ok2), str(player.is_dashing()), player.dash_n])
	await wait(0.6)


# ---------- cam_req ----------

func _t_cam() -> void:
	var want := {"dist": 1.5, "height": 0.8, "fov": 10.0, "roll": 0.06, "pitch": -0.3, "side": 0.6, "lag": 0.3, "rate": 6.0}
	kit.set("cam", want)
	await wait(0.1)
	var early := float(cam.req["dist"])
	await wait(1.6)
	var bad := []
	for k: String in ["dist", "height", "fov", "roll", "pitch", "side", "lag"]:
		var tv := float(want[k])
		if absf(float(cam.req[k]) - tv) > maxf(absf(tv) * 0.03, 0.002):
			bad.append("%s=%.3f" % [k, float(cam.req[k])])
	check("cam_req", bad.is_empty() and early > 1.01 and early < 1.35, "0.1 秒时 dist=%.3f（平滑，不跳）到位后 %s" % [early, str(cam.req) if not bad.is_empty() else "全部到位"])
	check("cam_roll", absf(cam.cam.rotation.z - 0.06) < 0.03, "roll=%.3f" % cam.cam.rotation.z)
	kit.set("cam", {})
	await wait(2.5)
	check("cam_back", cam.req == cam.REQ_ZERO, "req=%s" % str(cam.req))
	# focus / follow
	var mk := Node3D.new()
	(m.get("_hall_root") as Node).add_child(mk) if m.get("_hall_root") != null else add_child(mk)
	mk.global_position = player.global_position + cam.flat_forward() * 10.0 + Vector3(4.0, 0.0, 0.0)
	kit.set("cam", {"focus": mk})
	await wait(2.0)
	check("cam_focus", cam.req_focus_k > 0.95, "focus_k=%.3f" % cam.req_focus_k)
	kit.set("cam", {"follow": mk})
	await wait(2.0)
	var piv_d := cam.global_position.distance_to(mk.global_position)
	check("cam_follow", cam.req_follow_k > 0.95 and cam.req_focus_k < 0.05 and piv_d < 14.0,
			"follow_k=%.3f focus_k=%.3f 镜头离跟随点 %.1f 米" % [cam.req_follow_k, cam.req_focus_k, piv_d])
	mk.queue_free()      # 节点没了：平滑退回主角
	await wait(2.5)
	check("cam_follow_gone", cam.req_follow_k == 0.0 and cam.req_focus_k == 0.0, "follow_k=%.3f" % cam.req_follow_k)
	kit.set("cam", {})


# ---------- 触屏 btn_text / btn_act ----------

func _t_touch() -> void:
	var tc: Node = m.get("touch")
	if tc == null:
		check("touch", false, "没有触屏层（跑的时候加 --touch）")
		return
	kit.set("btn_text_map", {"move": "踏", "dash": "影"})
	kit.set("btn_act_map", {"move": "jump"})
	var t_move := str(tc.call("_kit_btn", "btn_text", "move"))
	var a_move := str(tc.call("_kit_btn", "btn_act", "move"))
	var t_shot := str(tc.call("_kit_btn", "btn_text", "shot"))
	var t_guard := str(tc.call("_kit_btn", "btn_text", "guard"))
	check("touch_hooks", t_move == "踏" and a_move == "jump" and t_shot == "" and t_guard == "", "move=%s/%s shot=%s guard=%s" % [t_move, a_move, t_shot, t_guard])
	# 真按一下「飞」那颗：这一下发的是 jump（kit 接走）
	var btns: Array = tc.get("BUTTONS")
	var mv := -1
	for i in btns.size():
		if str((btns[i] as Dictionary)["id"]) == "move":
			mv = i
	if mv >= 0 and bool(tc.call("_btn_on", btns[mv])):
		var j0 := int(kit.get("jump_n"))
		tc.call("_touch_down", 4242, tc.call("_btn_pos", btns[mv]))
		var act := str((tc.get("_acts") as Dictionary).get(4242, ""))
		await get_tree().process_frame
		await get_tree().process_frame
		tc.call("_touch_up", 4242)
		await wait(0.2)
		check("touch_move_jump", act == "jump" and int(kit.get("jump_n")) > j0 and player.st == Player.St.AIR,
				"发的动作 %s jump_n+%d st=%d" % [act, int(kit.get("jump_n")) - j0, player.st])
	else:
		check("touch_move_jump", false, "「飞」键没露出来")
	kit.set("btn_text_map", {})
	kit.set("btn_act_map", {})


# ---------- 第 18 位隐身（远端木偶）----------

func _t_stealth() -> void:
	var host: Node = m.get("_hall_root")
	if host == null:
		host = self
	var r: Node3D = Remote.new()
	r.set("player", player)
	r.set("peer_id", 4242)
	host.add_child(r)
	r.call("set_info", {"name": "探针"}, false)
	var fwd := cam.flat_forward()
	var far := player.global_position + fwd * 12.0 + Vector3.UP * 2.0
	var near := player.global_position + fwd * 3.0 + Vector3.UP * 0.5
	var sb: int = Remote.STEALTH_BIT
	for k in 6:
		r.call("push_state", far, 0.0, 3, 3, 100.0, "", 0, 1, Vector3.ZERO, 0)
		await wait(0.1)
	var vis0 := bool((r.get("visual") as Node3D).visible)
	var in0 := Proj.nearest(get_tree(), r.call("center"), 1.5, 4).has(r)
	check("stealth_off", vis0 and not bool(r.call("stealthed")) and in0 and not Proj.hidden(r), "visible=%s 在 nearest 里=%s" % [str(vis0), str(in0)])
	for k in 8:
		r.call("push_state", far, 0.0, 3, 3, 100.0, "", 0, 1, Vector3.ZERO, sb)
		await wait(0.1)
	var vis1 := bool((r.get("visual") as Node3D).visible)
	var in1 := Proj.nearest(get_tree(), r.call("center"), 1.5, 4).has(r)
	var pk := Proj.pick_target(player, 60.0, r)
	check("stealth_far", not vis1 and bool(r.call("stealthed")) and Proj.hidden(r) and not in1 and pk != r and not bool((r.get("_tag") as Node3D).visible),
			"visible=%s stealthed=%s nearest=%s pick=%s" % [str(vis1), str(r.call("stealthed")), str(in1), str(pk == r)])
	for k in 8:
		r.call("push_state", near, 0.0, 3, 3, 100.0, "", 0, 1, Vector3.ZERO, sb)
		await wait(0.1)
	var tr := _first_tr(r.get("visual"))
	check("stealth_near", bool((r.get("visual") as Node3D).visible) and not bool(r.call("stealthed")) and tr > 0.6 and tr < 0.8,
			"近身幽影 transparency=%.2f（期望约 0.7）" % tr)
	for k in 8:
		r.call("push_state", near, 0.0, 3, 3, 100.0, "", 0, 1, Vector3.ZERO, 0)
		await wait(0.1)
	var tr2 := _first_tr(r.get("visual"))
	check("stealth_back", tr2 == 0.0 and bool((r.get("_tag") as Node3D).visible) and not bool(r.call("stealthed")), "transparency=%.2f 名牌=%s" % [tr2, str((r.get("_tag") as Node3D).visible)])
	r.queue_free()


func _first_tr(n: Node) -> float:
	if n is GeometryInstance3D and (n as GeometryInstance3D).visible:
		return (n as GeometryInstance3D).transparency
	for c in n.get_children():
		var v := _first_tr(c)
		if v >= 0.0:
			return v
	return -1.0
