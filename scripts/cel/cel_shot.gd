extends RefCounted
## 三渲二渲染测试的对照截图（scripts/cel/cel_mode.gd）：主城四档（run_hub）、调参面板（run_tuner_test）、其它场景（run_scenes），
## 都从 `-- --hub-shot --cel-hub` 进来。截图在 _shots/preview/，拼图另由 _tasks/cel/sheet.py 出。
## （2026-12-10 木兰草原那套 `--raid-shot --cel-shot` 区域对照 run() 删了：开关早就没人接、要的 main._raid_goto 也没了）


## 主城（12-08 用户：「大厅这个场景光照太亮了吧」）：`-- --hub-shot --cel-hub`（hub_hall.selftest 里转过来）。
## 出生点朝斗法场的宇宙之门（用户截图那个机位）和侧面各一个机位，0~3 档各拍一张：cel_hub_<机位>_<档>
static func run_hub(hub: Node) -> void:
	var cm: Node = hub.get_tree().root.find_child("CelMode", true, false)
	if cm == null:
		print("[cel] 没有 CelMode（不是电脑 Forward+？），不拍")
		return
	var cam: Node = hub.get("cam")
	await hub.get_tree().create_timer(2.5).timeout
	if OS.get_cmdline_user_args().has("--cel-tune-test"):
		await run_tuner_test(hub, cm)
		return
	var yaw0: float = cam.get("yaw")
	for v: Array in [["a", yaw0, -0.2, 9.0], ["b", yaw0 + 2.3, -0.22, 10.0]]:
		for lvl in 4:
			cm.call("set_level", lvl)
			await hub.get_tree().create_timer(1.2).timeout
			# 拍之前再摆一次镜头：用户在用鼠标时，移动会漏进隐藏的自检窗口把镜头转走（见 lan-presence 记的坑）
			cam.call("snap", float(v[1]), float(v[2]), float(v[3]))
			await hub.get_tree().create_timer(0.12).timeout
			await RenderingServer.frame_post_draw
			var img := hub.get_viewport().get_texture().get_image()
			var tag := "cel_hub_%s_%d" % [v[0], lvl]
			img.save_png("res://_shots/%s.png" % tag)
			var pv := img.duplicate() as Image
			pv.resize(800, int(800.0 * img.get_height() / img.get_width()), Image.INTERPOLATE_BILINEAR)
			pv.save_jpg("res://_shots/preview/%s.jpg" % tag, 0.85)
			print("[shot] ", tag)
	cm.call("set_level", 0)
	print("[cel] 主城拍完")
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--cel-scenes"):
			await run_scenes(hub.get("main"), cm)
			break


## 调参面板自检（12-08 晚）：`-- --hub-shot --cel-hub --cel-tune-test`。存档走 user://cel_tune_selftest.json，不碰用户那份。
## 开面板截图 → 拖「地形饱和度」「暗部亮度」看全局参数 / 画面变没变 → 等自动保存 → 点两下恢复默认 → 存档删掉、参数回默认
static func run_tuner_test(hub: Node, cm: Node) -> void:
	var Tune: GDScript = load("res://scripts/cel/cel_tune.gd")
	var tree := hub.get_tree()
	var tp := ProjectSettings.globalize_path(str(Tune.call("path")))
	if FileAccess.file_exists(tp):
		DirAccess.remove_absolute(tp)
	cm.call("set_level", 3)
	(hub.get("cam") as Node).call("snap", float((hub.get("cam") as Node).get("yaw")) + 2.3, -0.22, 10.0)
	await tree.create_timer(1.5).timeout
	await _snap(hub, "cel_tune_0")
	cm.call("toggle_tuner")
	await tree.create_timer(0.6).timeout
	var tu: Node = cm.get("_tuner")
	var res: PackedStringArray = []
	res.append("面板打开=%s 鼠标可见=%s" % [tu != null and bool(tu.get("visible")), Input.mouse_mode == Input.MOUSE_MODE_VISIBLE])
	await _snap(hub, "cel_tune_open")
	var rows: Dictionary = tu.get("_rows")
	(rows["cel_sat"]["s"] as HSlider).value = 1.7
	(rows["shadow_k"]["s"] as HSlider).value = 0.7
	await tree.create_timer(0.5).timeout
	res.append("地形饱和度=%.2f（应 1.70）暗部亮度=%.2f（应 0.70）面板数字=%s" % [float(Tune.call("val", "cel_sat")), float(Tune.call("val", "shadow_k")), (rows["cel_sat"]["v"] as Label).text])
	tu.call("close")
	await tree.create_timer(0.3).timeout
	await _snap(hub, "cel_tune_1")
	var saved := FileAccess.get_file_as_string(tp)
	res.append("关面板后存档=%s" % saved.replace("
", " ").replace("	", ""))
	cm.call("toggle_tuner")
	await tree.create_timer(0.3).timeout
	tu.call("_on_reset")
	var once := float(Tune.call("val", "cel_sat"))
	tu.call("_on_reset")
	await tree.create_timer(0.3).timeout
	res.append("恢复默认：点一下后=%.2f（应还是 1.70）点两下后=%.2f（应 1.25）存档还在=%s" % [once, float(Tune.call("val", "cel_sat")), FileAccess.file_exists(tp)])
	tu.call("close")
	await tree.create_timer(0.5).timeout
	await _snap(hub, "cel_tune_2")
	print("[cel-tune] " + "；".join(res))


static func _snap(n: Node, tag: String) -> void:
	await RenderingServer.frame_post_draw
	var img := n.get_viewport().get_texture().get_image()
	img.save_png("res://_shots/%s.png" % tag)
	var pv := img.duplicate() as Image
	pv.resize(800, int(800.0 * img.get_height() / img.get_width()), Image.INTERPOLATE_BILINEAR)
	pv.save_jpg("res://_shots/preview/%s.jpg" % tag, 0.85)
	print("[shot] ", tag)


## 其它场景（12-08 晚用户：「以后起游戏都默认用这个风格」——地形 / 皮肤 / 方块人的着色器是全局换的，主城和大世界以外的图也跟着变）：
## `-- --hub-shot --cel-hub --cel-scenes`：主城拍完接着进教学场、斗法场、试剑台，每张图两个机位 × 0 / 3 档：cel_sc_<图>_<机位><档>
## （2026-12-10 沙海 desert、天工 lab 两关下线，从表里去掉，连带它们的入夜对照）
const SCENES := ["tutor_basic", "brawl", "test_hall"]

static func run_scenes(m: Node, cm: Node) -> void:
	if m == null:
		print("[cel] 找不到 main，不拍其它场景")
		return
	var ids: Array = SCENES
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--cel-scenes="):
			ids = Array(a.substr(13).split(","))
	for id: String in ids:
		if id == "test_hall":
			await m._goto_test_hall()
		else:
			m._enter_level(id)
			await m._wait(0.5)
			var t := 0.0
			while (m.get("_switching") or m.get("level") == null) and t < 40.0:
				await m._wait(0.25)
				t += 0.25
		await m._wait(4.0)
		var c3 := m.get_viewport().get_camera_3d()
		print("[cel] %s：场景判定=%s 镜头=%s 主角=%s 镜头位置=%s" % [id, cm.call("_scene"), c3.get_path() if c3 != null else "无", m.player.global_position, c3.global_position if c3 != null else Vector3.ZERO])
		# 教学卡挡着画面：这一轮只看场景，界面层先藏起来
		if id.begins_with("tutor_") and m.get("level") != null:
			for cl: Node in (m.level as Node).find_children("*", "CanvasLayer", true, false):
				(cl as CanvasLayer).visible = false
		var yaw0: float = m.cam.get("yaw")
		for v: Array in [["a", yaw0, -0.42, 16.0], ["b", yaw0 + 2.4, -0.5, 24.0]]:
			for lvl: int in [0, 3]:
				cm.call("set_level", lvl)
				await m._wait(1.3)
				m.cam.snap(float(v[1]), float(v[2]), float(v[3]))
				await m._wait(0.15)
				await m._shot("cel_sc_%s_%s%d" % [id, v[0], lvl])
		cm.call("set_level", 0)
		if id == "test_hall":
			await m._goto_hub()
		else:
			await m._return_to_hall()
		var t2 := 0.0
		while (m.get("_switching") or m.get("level") != null) and t2 < 20.0:
			await m._wait(0.25)
			t2 += 0.25
		await m._wait(1.0)
	print("[cel] 其它场景拍完")
