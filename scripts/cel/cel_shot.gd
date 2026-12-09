extends RefCounted
## 三渲二渲染测试的对照截图（scripts/cel/cel_mode.gd）：`-- --raid-shot --cel-shot [区域序号…]`（不给序号拍 3 云梦山、0 木兰草原）。
## 每个区域一个地面机位（日头在镜头侧后方，受光面朝镜头、侧面有影子），面前摆几只小怪 + 一只首领，同一机位按 0~3 档各拍一张：
##   cel_<区>_<档>：0 原画面 / 1 光照 + 地形 / 2 + 角色和怪 / 3 + 描边
##   cel_<区>_3w：全套 + 场景也描线（对照）
##   cel_<区>_far<档>：抬高镜头看远景（0 和 3 两档）
## 截图在 _shots/preview/，拼图另由 _tasks/cel/sheet.py 出。

const RaidData := preload("res://scripts/raid_data.gd")


static func run(m: Node) -> void:
	var cm: Node = m.get_node_or_null("CelMode")
	if cm == null:
		print("[cel] 没有 CelMode（不是电脑 Forward+？），不拍")
		return
	var rd = m.level.raid
	rd._credits = -100000.0      # 导演不再刷怪
	var regs: Array = []
	for a: String in OS.get_cmdline_user_args():
		if a.is_valid_int():
			regs.append(int(a))
	if regs.is_empty():
		regs = [3, 0]
	m._raid_immortal()
	for ri: int in regs:
		var d: Vector2 = RaidData.REGIONS[ri]["dir"] if ri > 0 else Vector2(0.6, 0.8)
		var side2 := Vector2(-d.y, d.x)
		var sun: Vector3 = RaidData.sun_to(ri)
		var sun_yaw := atan2(-sun.x, -sun.z)
		var base := 780.0 if ri > 0 else 150.0
		var at := d * (base - 110.0) + side2 * (16.0 if ri > 0 else -14.0)      # 草原那个点左边贴着一棵树，换到路另一侧
		var yaw := sun_yaw + PI * 0.78
		cm.set_level(0)
		m.player.set_realm(4, false)
		await m._raid_goto(at, yaw)
		for mob: Variant in rd._mobs.duplicate():
			if is_instance_valid(mob):
				mob.queue_free()
		rd._mobs.clear()
		await m._wait(0.3)
		var p: Vector3 = m.player.global_position
		var fwd := Basis(Vector3.UP, yaw) * Vector3.FORWARD
		var rt := Basis(Vector3.UP, yaw) * Vector3.RIGHT
		var defs: Array = RaidData.REGIONS[ri]["mobs"]
		var lv: int = rd.enemy_level(ri)
		var made: Array = []
		var slots := [[0, -6.0, 9.0, false], [1, -2.5, 7.5, false], [0, 3.0, 10.0, false], [1, 6.5, 8.5, true], [0, -3.5, 17.0, false]]
		for sl: Array in slots:
			var q := p + rt * float(sl[1]) + fwd * float(sl[2])
			q.y = m.level.ground(q.x, q.z)
			var mob: Node3D = rd._spawn_mob(int(defs[int(sl[0])]), ri, q, bool(sl[3]), lv)
			made.append(mob)
		# 首领：右后方一只大的（参考图里那只大机甲的位置）
		var bq := p + rt * 9.0 + fwd * 19.0
		bq.y = m.level.ground(bq.x, bq.z)
		var boss: Node3D = rd._spawn_mob(int(RaidData.REGIONS[ri]["boss"]), ri, bq, false, lv)
		made.append(boss)
		for mob: Variant in made:
			if mob == null or not is_instance_valid(mob):
				continue
			mob.set_process(false)
			mob.rotation.y = yaw + PI * 0.85
			if mob.get("_float"):
				mob.global_position.y += 1.6
		m.cam.snap(yaw, -0.16, 8.5)
		await m._wait(2.4)
		for mob: Variant in made:
			if mob != null and is_instance_valid(mob) and mob.has_method("_tick_edge"):
				mob.call("_tick_edge")
		for lvl in 4:
			cm.set_level(lvl)
			await m._wait(1.4)
			await m._shot("cel_%d_%d" % [ri, lvl])
		cm.set("world_lines", 0.6)
		await m._wait(0.3)
		await m._shot("cel_%d_3w" % ri)
		cm.set("world_lines", 0.0)
		# 近景：镜头贴近主角，看皮肤 / 怪的明暗交界、描线粗细
		m.cam.snap(yaw + 0.35, -0.1, 4.2)
		for lvl: int in [0, 3]:
			cm.set_level(lvl)
			await m._wait(1.4)
			await m._shot("cel_%d_near%d" % [ri, lvl])
		# 出招：普攻三连，第二下出手时拍（看特效压在描线上面、动漫硬边特效和三渲二搭不搭）
		m.cam.snap(yaw, -0.14, 7.0)
		for lvl: int in [0, 3]:
			cm.set_level(lvl)
			await m._wait(1.2)
			m._hx_tap("attack", 3, 0.3)
			await m._wait(0.62)
			await m._shot("cel_%d_act%d" % [ri, lvl])
			await m._wait(1.6)
		# 远景：镜头拉远抬高
		m.cam.snap(yaw, -0.3, 22.0)
		for lvl: int in [0, 3]:
			cm.set_level(lvl)
			await m._wait(1.4)
			await m._shot("cel_%d_far%d" % [ri, lvl])
		# `--cel-gpu`：远景机位上量 0 / 3 档的显卡耗时（各 120 帧平均）
		if OS.get_cmdline_user_args().has("--cel-gpu"):
			var vr: RID = m.get_viewport().get_viewport_rid()
			RenderingServer.viewport_set_measure_render_time(vr, true)
			var res: Array = []
			for lvl: int in [0, 3, 0, 3]:
				cm.set_level(lvl)
				await m._wait(1.0)
				var g := 0.0
				for _i in 120:
					await m.get_tree().process_frame
					g += RenderingServer.viewport_get_measured_render_time_gpu(vr)
				res.append("%d档 %.2f ms" % [lvl, g / 120.0])
			print("[cel-gpu] 区域 %d 远景：%s" % [ri, " / ".join(res)])
		for mob: Variant in made:
			if mob != null and is_instance_valid(mob):
				mob.queue_free()
		if not is_instance_valid(rd):
			break          # --cel-gpu 量得久，这一局可能已经结算了
		rd._mobs.clear()
	cm.set_level(0)
	print("[cel] 拍完")


## 主城（12-08 用户：「大厅这个场景光照太亮了吧」）：`-- --hub-shot --cel-hub`（hub_hall.selftest 里转过来）。
## 出生点朝择境门 / 斗法场的宇宙之门（用户截图那个机位）和侧面各一个机位，0~3 档各拍一张：cel_hub_<机位>_<档>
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
## `-- --hub-shot --cel-hub --cel-scenes`：主城拍完接着进教学场、斗法场、沙海、天工、试剑台，每张图两个机位 × 0 / 3 档：cel_sc_<图>_<机位><档>
const SCENES := ["tutor_basic", "brawl", "desert", "lab", "test_hall"]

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
		await m._wait(12.0 if id in ["desert", "lab"] else 4.0)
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
		# 新两关再拍夜里：房间时钟往后拨到入夜（clock_off，ex_level 自检用的那个），等天色渐变过去
		if id in ["desert", "lab"] and m.get("level") != null:
			var lv: Node = m.level
			lv.set("clock_off", float(lv.get("clock_off")) + 600.0 - float(lv.call("day_phase")) + 20.0)
			await m._wait(4.0)
			print("[cel] %s 夜里 night_k=%.2f" % [id, float(lv.call("night_k"))])
			for lvl: int in [0, 3]:
				cm.call("set_level", lvl)
				await m._wait(1.3)
				m.cam.snap(yaw0 + 2.4, -0.5, 24.0)
				await m._wait(0.15)
				await m._shot("cel_sc_%s_n%d" % [id, lvl])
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
