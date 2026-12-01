extends SceneTree
## 如来神掌（scripts/inherit/fozhang/rulai_palm.gd）独立自检，工作者 B。起真主场景 → 试剑台（或 --level=desert 进沙海看真坑）→
## 落点前方 16 米，木桩摆在落点 0 / 6 / 12 米处 → 拿一个裸的 kit_inherit 当 kit 调 play() → 判：
##   圈内两个掉血、圈外那个不掉、finished 发了、出了漫画冲击帧；再调一次 remote_play()：不掉血、finished 发了。
## 截图（先留内存，演完再存盘）：_shots/preview/rulai_<tag>_<时刻>.jpg
## 跑法：
##   python -I _tasks/trailer/run_hidden.py . _tasks/inherit/fozhang/run_check --resolution 1600x900 -s res://_tasks/inherit/fozhang/rulai_check.gd -- --tag=hall
##   …同上 -- --level=desert --tag=desert
##   手机档：加 --rendering-method gl_compatibility（放在 -s 前面），-- 后加 --touch
## 输出以 [rulai] 开头；PASS / FAIL 各一行，最后 RESULT。

const KitInherit := preload("res://scripts/inherit/kit_inherit.gd")
const Rulai := preload("res://scripts/inherit/fozhang/rulai_palm.gd")

var m: Node
var player: Node3D
var _tag := "hall"
var _lvl := ""
var _snaps: Array = []
var _fail := 0


func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = a.get_slice("=", 1)
		elif a.begins_with("--level="):
			_lvl = a.get_slice("=", 1)
	_run.call_deferred()
	# 兜底：脚本出错卡住时自己退（不然隐藏窗口要等 run_hidden 的 20 分钟）
	create_timer(240.0, true, false, true).timeout.connect(func() -> void:
		say("FAIL 超时")
		quit(2))


func say(s: String) -> void:
	print("[rulai] " + s)


func check(ok: bool, what: String) -> void:
	say(("PASS " if ok else "FAIL ") + what)
	if not ok:
		_fail += 1


func wait(sec: float) -> void:
	await create_timer(sec, true, false, true).timeout


func snap(nm: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	_snaps.append([nm, root.get_texture().get_image()])


func flush() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	for s: Array in _snaps:
		var img: Image = s[1]
		img.resize(960, int(960.0 * img.get_height() / img.get_width()), Image.INTERPOLATE_BILINEAR)
		img.save_jpg("res://_shots/preview/rulai_%s_%s.jpg" % [_tag, s[0]], 0.86)
		say("shot rulai_%s_%s" % [_tag, s[0]])
	_snaps.clear()


func _run() -> void:
	m = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(m)
	await process_frame
	current_scene = m
	root.gui_disable_input = true
	var cam0: Variant = m.get("cam")
	if is_instance_valid(cam0):
		cam0.set("capture_mouse", false)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 300000:
		var h: Variant = m.get("hub")
		var pl: Variant = m.get("player")
		if is_instance_valid(h) and bool(h.get("active")) and is_instance_valid(pl) and (pl as Node).process_mode != Node.PROCESS_MODE_DISABLED:
			break
		await process_frame
	await wait(1.5)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	player = m.get("player")
	var host: Node3D = null
	if _lvl != "":
		m.get("level_ui").set("mode", "solo")
		player.call("set_realm", 3, false)
		await m.call("_enter_level", _lvl)
		while bool(m.get("_switching")):
			await process_frame
		host = m.get("level")
		await wait(2.0)
		var cam: Node = player.get("cam")
		var f0: Vector3 = cam.call("flat_forward")
		var to: Vector3 = player.global_position + f0 * 26.0
		var fv: Variant = cam.get("floor_fn")
		if fv is Callable and (fv as Callable).is_valid():
			to.y = float((fv as Callable).call(to.x, to.z)) + 0.2
		player.global_position = to
		player.set("velocity", Vector3.ZERO)
		await wait(1.5)
	else:
		await m.call("_goto_test_hall")
		await wait(1.0)
		host = m.get("_hall_root")
	if host == null:
		say("FAIL 没有场地")
		quit(1)
		return
	var camn: Node = player.get("cam")
	var fwd: Vector3 = camn.call("flat_forward")
	var side := fwd.cross(Vector3.UP).normalized()
	var ffv: Variant = camn.get("floor_fn")
	var y_def := player.global_position.y
	var ffn := func(x: float, z: float) -> float:
		if ffv is Callable and (ffv as Callable).is_valid():
			return float((ffv as Callable).call(x, z))
		return y_def
	var tp := player.global_position + fwd * 16.0
	tp.y = float(ffn.call(tp.x, tp.z))
	var dums: Array = []
	for k in 3:
		var d := EnemyDummy.new()
		d.max_hp = 1000000.0
		d.hp = d.max_hp
		var p := tp + side * (6.0 * float(k))
		p.y = float(ffn.call(p.x, p.z))
		d.position = p
		host.add_child(d)
		dums.append(d)
	var kit: Node = KitInherit.new()
	kit.set("player", player)
	player.add_child(kit)
	await wait(0.6)
	say("落点 %s，木桩离落点 0 / 6 / 12 米" % str(tp.snapped(Vector3.ONE * 0.1)))

	# ---------- 本机 ----------
	var hp0: Array = dums.map(func(d: Node) -> float: return float(d.get("hp")))
	var got := {"fin": false}
	var t_start := Time.get_ticks_msec()
	var node: Node = Rulai.play(kit, tp, Color(1.0, 0.7, 0.28))
	check(node != null, "play() 返回节点")
	if node == null:
		quit(1)
		return
	node.connect("finished", func() -> void: got["fin"] = true)
	var marks := [0.3, 0.65, 0.9, 0.98, 1.3, 1.75, 2.2]
	var mi := 0
	var frame_shot := false
	while is_instance_valid(node) and Time.get_ticks_msec() - t_start < 8000:
		var t := float(node.get("_t"))
		if mi < marks.size() and t >= float(marks[mi]):
			await snap("%02d_t%.2f" % [mi, float(marks[mi])])
			mi += 1
			continue
		if not frame_shot and bool(node.get("_hit")) and float(node.get("_rt")) > 0.03:
			frame_shot = true
			await snap("impact")
			continue
		await process_frame
	var el := (Time.get_ticks_msec() - t_start) * 0.001
	await wait(0.3)
	var hp1: Array = dums.map(func(d: Node) -> float: return float(d.get("hp")))
	var dmg: Array = []
	for i in 3:
		dmg.append(float(hp0[i]) - float(hp1[i]))
	say("本机：用时 %.2f 秒，掉血 %s，last=%s，单位基数 %.1f" % [el, str(dmg), str(Rulai.last), float(kit.call("units", 1.0))])
	say("场景破坏统计 %s" % str((load("res://scripts/destruct.gd") as GDScript).get("stat")))
	check(bool(got["fin"]), "finished 发了")
	check(float(dmg[0]) > 0.0, "落点上的木桩掉血（0 米）")
	check(float(dmg[1]) > 0.0, "圈内的木桩掉血（6 米）")
	check(float(dmg[2]) <= 0.0, "圈外的木桩不掉血（12 米）")
	check(int(Rulai.last.get("hits", -1)) == 2, "hit_area 打中 2 个")
	check(el > 2.3 and el < 4.5, "整段 2.6 秒上下（%.2f）" % el)
	if DisplayServer.get_name() != "headless":
		check(int(Rulai.last.get("frames", 0)) > 0, "放招的人看到了漫画冲击帧（%d 帧）" % int(Rulai.last.get("frames", 0)))
	var cam_k := float(camn.get("cine_k"))
	check(cam_k <= 0.001, "镜头还回去了（cine_k=%.2f）" % cam_k)
	# 俯拍一张坑（新图里看五指形的真坑；试剑台只有叠上去的碎石）
	if DisplayServer.get_name() != "headless":
		var prev := root.get_viewport().get_camera_3d()
		var top := Camera3D.new()
		host.add_child(top)
		top.fov = 50.0
		top.global_position = tp + Vector3.UP * 34.0 + fwd * 0.5
		top.look_at(tp, fwd)
		top.make_current()
		await wait(0.8)
		await snap("crater_top")
		if is_instance_valid(prev):
			prev.make_current()
		top.queue_free()
	flush()

	# ---------- 远端 ----------
	for d: Node in dums:
		d.set("hp", d.get("max_hp"))
	await wait(1.0)
	var hp2: Array = dums.map(func(d: Node) -> float: return float(d.get("hp")))
	var got2 := {"fin": false}
	var rn: Node = Rulai.remote_play(tp, fwd, Color(1.0, 0.7, 0.28))
	check(rn != null, "remote_play() 返回节点")
	if rn != null:
		rn.connect("finished", func() -> void: got2["fin"] = true)
	var t2 := Time.get_ticks_msec()
	var rshot := false
	while is_instance_valid(rn) and Time.get_ticks_msec() - t2 < 8000:
		if not rshot and float(rn.get("_t")) >= 0.9:
			rshot = true
			await snap("remote_t0.90")
			continue
		await process_frame
	await wait(0.3)
	var hp3: Array = dums.map(func(d: Node) -> float: return float(d.get("hp")))
	var same := true
	for i in 3:
		same = same and is_equal_approx(float(hp2[i]), float(hp3[i]))
	check(bool(got2["fin"]), "远端 finished 发了")
	check(same, "远端不判伤害")
	flush()

	# ---------- 预热节点 ----------
	var wn: Array = Rulai.warm_nodes()
	check(wn.size() >= 5, "warm_nodes 交出 %d 个节点" % wn.size())
	var holder := Node3D.new()
	host.add_child(holder)
	for n: Variant in wn:
		holder.add_child(n as Node)
		(n as Node3D).global_position = player.global_position + fwd * 3.0 + Vector3.UP * 1.5
	await process_frame
	await process_frame
	holder.queue_free()
	await process_frame
	say("RESULT %s（失败 %d 项）" % ["PASS" if _fail == 0 else "FAIL", _fail])
	quit(0 if _fail == 0 else 1)
