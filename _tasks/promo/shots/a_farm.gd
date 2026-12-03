extends "res://_tasks/promo/promo_base.gd"
## 主城线 3：灵田农场（穿牌坊门进农场 / 全景 / 生长延时 / 收获 / 整备播种）

var FarmPlots: GDScript
var FarmData: GDScript
var hub: Node
var P: Node
var O := Vector3(0, 0, -760)

func setup_profile() -> void:
	Profile.call("data")["realm"] = 4
	Profile.call("data")["lingshi"] = 60000


func go(pos: Vector3, yaw: float) -> void:
	player.call("force_ground")
	player.global_position = pos
	player.set("velocity", Vector3.ZERO)
	player.call("face_now", yaw)
	cam.call("snap", yaw, -0.26, 8.0)
	hub.set("_last_xz", Vector2(pos.x, pos.z))
	hub.set("_prev_p", pos)


## 所有格子按 u（0~1 的生长进度）摆：fields = 哪几块地；rows = true 时每块地四排各差一截（同屏看到各阶段）
func fill(fields: Array, u: float, rows := false, only_id := "") -> void:
	var cells: Array = FarmPlots.call("cells")
	var plants: Array = FarmData.get("PLANTS")
	var now: float = FarmPlots.call("now")
	for f: int in fields:
		for k in 16:
			var c := f * 16 + k
			var pd: Dictionary = plants[(f * 2 + k / 4 + (k % 4) / 2) % plants.size()] if only_id == "" else FarmData.call("plant", only_id)
			var frac := u
			if rows:
				frac = [1.0, 0.72, 0.42, 0.12][k / 4]
			cells[c] = {"id": str(pd["id"]), "t0": now - float(pd["grow"]) * frac - (1.0 if frac >= 1.0 else 0.0)}
	P.call("refresh_all")


func clear(fields: Array) -> void:
	var cells: Array = FarmPlots.call("cells")
	for f: int in fields:
		for k in 16:
			cells[f * 16 + k] = {}
	P.call("refresh_all")


func run() -> void:
	FarmPlots = load("res://scripts/farm_plots.gd")
	FarmData = load("res://scripts/farm_data.gd")
	hub = m.get("hub")
	P = hub.get("farm").get("plots")
	O = (load("res://scripts/hub_farm.gd") as GDScript).get("ORIGIN")
	set_realm(4)
	FarmPlots.call("data")["seed"] = ""
	FarmPlots.set("time_offset", 0.0)
	fill([0, 1, 2, 3, 4, 5], 1.0, true)
	ui_hide()
	(hub.get("_ui") as CanvasLayer).offset = Vector2(0, 9000)      # 主城自己的提示条 / 底部按钮：电影镜头里不要，整备播种那段再打开
	await wait(1.0)
	# ================= 穿牌坊门进农场 =================
	var G: Vector3 = hub.get("FARM_GATE")
	go(Vector3(G.x - 22.0, 0.1, G.z), -PI * 0.5)
	await wait(0.4)
	var off_p := Vector3(-1.3, 1.5, 5.6)
	var off_l := Vector3(0.2, 1.7, -9.0)
	cam_fn(func(t: float) -> Dictionary:
		var b := Basis(Vector3.UP, float(cam.get("yaw")))
		var pp: Vector3 = player.global_position
		var rise := clampf((t - 5.2) / 3.5, 0.0, 1.0)
		rise = rise * rise * (3.0 - 2.0 * rise)
		return {"pos": pp + b * (off_p + Vector3(0, 5.5, 4.0) * rise), "look": pp + b * (off_l + Vector3(0, 1.0, -8.0) * rise), "fov": lerpf(50.0, 56.0, rise)})
	Input.action_press("move_forward")
	await frames(6)
	clip("a_farm_gate")
	var crossed := await wait_until(func() -> bool: return str(hub.get("area")) == "farm", 9.0)
	say("crossed=%s pos=%s" % [str(crossed), str(player.global_position)])
	await wait(4.2)
	Input.action_release("move_forward")
	await wait(0.6)
	clip_end()
	if not crossed:
		hub.set("area", "farm")
		hub.call("_apply_area")
		go(hub.get("farm").call("spawn_point"), 0.0)
	# ================= 农场全景（各阶段同屏） =================
	player.visible = false
	cam_path([
		{"pos": O + Vector3(2, 6, 33), "look": O + Vector3(28, 1, 10), "fov": 52.0},
		{"pos": O + Vector3(14, 13, 40), "look": O + Vector3(32, 0, 9), "fov": 52.0},
		{"pos": O + Vector3(36, 24, 42), "look": O + Vector3(34, 0, 9), "fov": 50.0},
	], 7.0, "io")
	await frames(4)
	clip("a_farm_wide")
	await wait(7.0)
	# 贴着菜畦低飞
	cam_path([
		{"pos": O + Vector3(10, 2.6, 13.5), "look": O + Vector3(24, 1.2, 9.5), "fov": 48.0},
		{"pos": O + Vector3(24, 2.4, 12.5), "look": O + Vector3(38, 1.2, 8.5), "fov": 48.0},
		{"pos": O + Vector3(38, 3.0, 12.0), "look": O + Vector3(50, 1.2, 7.0), "fov": 46.0},
	], 7.0, "lin")
	await frames(4)
	clip("a_farm_rows")
	await wait(7.0)
	clip_end()
	# ================= 生长延时：从嫩芽长到成熟 =================
	fill([0, 1, 2, 3, 4, 5], 0.02)
	cam_move({"pos": O + Vector3(12.5, 3.2, 12.0), "look": O + Vector3(26, 0.8, 1.5), "fov": 50.0},
			{"pos": O + Vector3(14.5, 4.2, 14.0), "look": O + Vector3(27, 0.9, 2.0), "fov": 47.0}, 8.0, "lin")
	await frames(4)
	clip("a_farm_grow")
	await wait(0.8)
	var n := 6 * FPS
	for i in n:
		if i % 2 == 0:
			fill([0, 1, 2, 3, 4, 5], lerpf(0.02, 1.0, float(i + 1) / float(n)))
		await process_frame
	fill([0, 1, 2, 3, 4, 5], 1.0)
	await wait(1.4)
	clip_end()
	# ================= 收获：一下收一整块 =================
	player.visible = true
	fill([0], 1.0, false, "berry")
	var f0: Vector3 = O + (FarmPlots.get("FIELDS") as Array)[0]
	go(f0 + Vector3(0.0, 0.1, 5.0), 0.0)
	await wait(0.8)
	say("farm btn text=%s ripe=%s" % [str(P.call("use_text", player.global_position)), str(FarmPlots.call("ripe_count"))])
	cam_move({"pos": f0 + Vector3(-4.6, 2.0, 10.2), "look": f0 + Vector3(1.2, 1.3, 0.5), "fov": 48.0},
			{"pos": f0 + Vector3(-3.6, 1.7, 9.4), "look": f0 + Vector3(1.0, 1.5, 1.0), "fov": 46.0}, 5.0)
	await frames(4)
	clip("a_farm_harvest")
	await wait(1.2)
	await press("attack", 0.08)
	await wait(0.4)
	say("after harvest: ripe=%s stash=%d" % [str(FarmPlots.call("ripe_count")), (Profile.call("stash") as Array).size()])
	await wait(3.2)
	clip_end()
	# ================= 整备 → 选灵种 → 播种 =================
	ui_show()
	(hub.get("_ui") as CanvasLayer).offset = Vector2.ZERO
	cam_off()
	go(f0 + Vector3(0.0, 0.1, 5.2), 0.0)
	cam.call("snap", 0.35, -0.42, 9.5)
	await wait(0.8)
	clip("a_farm_bag")
	await wait(0.5)
	await press("attack", 0.08)
	await wait(1.4)
	say("bag_open=%s" % str(P.call("bag_open")))
	P.call("set_tab", 1)
	await wait(1.0)
	P.call("pick", "berry")
	await wait(1.0)
	P.call("choose", "berry")
	await wait(0.6)
	clip("a_farm_sow")
	say("seed=%s btn=%s" % [str(FarmPlots.call("seed_id")), str(P.call("use_text", player.global_position))])
	cam_move({"pos": f0 + Vector3(6.5, 4.6, 8.5), "look": f0 + Vector3(-0.5, 0.4, 0.5), "fov": 46.0},
			{"pos": f0 + Vector3(5.0, 3.6, 7.0), "look": f0 + Vector3(-0.5, 0.5, 0.0), "fov": 44.0}, 4.0, "io", 0.5)
	await wait(0.7)
	await press("attack", 2.9)
	var nf := 0
	for k in 16:
		if not (FarmPlots.call("cell_state", k) as Dictionary).is_empty():
			nf += 1
	say("sown cells in field0 = %d" % nf)
	await wait(1.2)
	clip_end()
