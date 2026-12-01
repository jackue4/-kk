extends SceneTree
## 复查探针（手机 / 网页 + 性能 + 健壮性，2026-11-26 review，只读：不改游戏文件）。
## 不起主场景：搭一片假场景当虚化背景，自检档里塞几枚传承和材料，开传承界面，按阶段量帧时 / 画布调用 / 内存，再做几项健壮性试验。
## 跑法（一次一个隐藏窗口）：
##   python -I _tasks/trailer/run_hidden.py . _shots/inh_rvmob --resolution 1280x720 --rendering-method gl_compatibility -s res://_tasks/inherit/review_mobile_probe.gd -- --inherit-ui-test --touch --web-fonts --probe=perf
##   --probe=perf | area | robust | fonts | mem | mem2 | glyph | film | layers | targets | hub
##     perf 分阶段帧时 / 画布调用 / GPU 时间 + 开关六次查泄漏；area 再加「重着色器铺了几屏」；robust 卷轴中 Esc / 触屏悬停 / 两指 / 中途改窗口 / 暂停时播放器；
##     fonts 关掉系统字体后备（= 网页）截图 + Label / Button 溢出检查，可加 --probe-font=<绝对路径>（裁好新字的毛笔字体，模拟补字之后）；
##     mem / mem2 / glyph 内存和字库开销拆账；film 神阶单抽逐帧；layers 整屏叠层；targets 按钮尺寸；hub 起真主城从 hud 开传承量卡顿 / 内存 / 新字号
## 输出每行以 [rvmob] 开头；截图 _shots/preview/inh_rvmob_<名>_<n>.jpg。

const UI_PATH := "res://scripts/inherit/inherit_ui.gd"
const CARD_PATH := "res://scripts/inherit/inherit_card.gd"
const Store := preload("res://scripts/inherit/inherit_store.gd")
const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const UiStyle := preload("res://scripts/ui_style.gd")
const Profile := preload("res://scripts/raid_profile.gd")

var ui: Control
var layer: CanvasLayer
var _mode := "perf"
var _phase := ""
var _stats := {}
var _order: Array = []
var _last_us := 0
var _rid: RID
var _dir := ""
var _shotn := {}
var _area := false
var _font_path := ""
var _frame_log: Array = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	for a: String in args:
		if a.begins_with("--probe="):
			_mode = a.get_slice("=", 1)
		elif a.begins_with("--probe-font="):
			_font_path = a.substr(13)
	if not args.has("--inherit-ui-test"):
		push_error("要带 --inherit-ui-test（走自检档）")
		quit(1)
		return
	if args.has("--web-fonts"):
		UiStyle.force_bundled = true
	_area = _mode == "area"
	if _mode == "hub":
		_dir = ProjectSettings.globalize_path("res://_shots/preview")
		_rid = root.get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(_rid, true)
		process_frame.connect(_on_frame)
		_hub.call_deferred()
		return
	_dir = ProjectSettings.globalize_path("res://_shots/preview")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_rid = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_rid, true)
	_build_scene.call_deferred()


func _build_scene() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.78, 0.66, 0.86)
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.basis = Basis.looking_at(Vector3(-0.4, -0.8, -0.5).normalized(), Vector3.UP)
	world.add_child(sun)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 40:
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var h := rng.randf_range(1.5, 9.0)
		bm.size = Vector3(rng.randf_range(1.5, 4.0), h, rng.randf_range(1.5, 4.0))
		b.mesh = bm
		var m := StandardMaterial3D.new()
		m.albedo_color = Color.from_hsv(rng.randf(), 0.4, 0.9)
		b.material_override = m
		b.position = Vector3(rng.randf_range(-45.0, 45.0), h * 0.5, rng.randf_range(-70.0, -8.0))
		world.add_child(b)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.transform = Transform3D(Basis.looking_at(Vector3(0.0, -0.12, -1.0).normalized(), Vector3.UP), Vector3(0.0, 4.0, 10.0))
	cam.current = true
	layer = CanvasLayer.new()
	layer.layer = 60
	root.add_child(layer)
	process_frame.connect(_on_frame)
	_run.call_deferred()


# ---------------------------------------------------------------- 量

func _on_frame() -> void:
	var now := Time.get_ticks_usec()
	if _last_us == 0:
		_last_us = now
		return
	var ms := float(now - _last_us) / 1000.0
	_last_us = now
	if _phase == "":
		return
	var dc := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var prim := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var proc := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(_rid)
	var cpu := RenderingServer.viewport_get_measured_render_time_cpu(_rid)
	var a := 0.0
	if _area:
		var t0 := Time.get_ticks_usec()
		a = _heavy_area()
		_last_us += Time.get_ticks_usec() - t0      # 量面积自己的时间不算进帧时
	if not _stats.has(_phase):
		_stats[_phase] = {"n": 0, "sum": 0.0, "max": 0.0, "max_at": 0, "all": [], "dc_sum": 0.0, "dc_max": 0.0, "prim_max": 0.0,
				"proc_sum": 0.0, "proc_max": 0.0, "gpu_sum": 0.0, "gpu_max": 0.0, "cpu_sum": 0.0, "area_max": 0.0, "area_sum": 0.0}
		_order.append(_phase)
	var s: Dictionary = _stats[_phase]
	s["n"] = int(s["n"]) + 1
	s["sum"] = float(s["sum"]) + ms
	(s["all"] as Array).append(ms)
	if ms > float(s["max"]):
		s["max"] = ms
		s["max_at"] = int(s["n"])
	s["dc_sum"] = float(s["dc_sum"]) + dc
	s["dc_max"] = maxf(float(s["dc_max"]), dc)
	s["prim_max"] = maxf(float(s["prim_max"]), prim)
	s["proc_sum"] = float(s["proc_sum"]) + proc
	s["proc_max"] = maxf(float(s["proc_max"]), proc)
	s["gpu_sum"] = float(s["gpu_sum"]) + gpu
	s["gpu_max"] = maxf(float(s["gpu_max"]), gpu)
	s["cpu_sum"] = float(s["cpu_sum"]) + cpu
	s["area_max"] = maxf(float(s["area_max"]), a)
	s["area_sum"] = float(s["area_sum"]) + a


## 重着色器（卡 / 卷轴 / 放射光）这一帧铺了几屏的像素（按实际窗口像素算）
func _heavy_area() -> float:
	if not is_instance_valid(ui):
		return 0.0
	var vs := Vector2(DisplayServer.window_get_size())
	var scr := vs.x * vs.y
	var fin := root.get_final_transform().get_scale()
	var tot := 0.0
	var stack: Array = [ui]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if not (n is Control):
			continue
		var c2 := n as Control
		if not c2.is_visible_in_tree():
			continue
		var m := c2.material
		if not (m is ShaderMaterial):
			continue
		var sh := (m as ShaderMaterial).shader
		if sh == null:
			continue
		var p := sh.resource_path
		var sc := c2.get_global_transform_with_canvas().get_scale() * fin
		var k := absf(sc.x * sc.y)
		if p.ends_with("inherit_card.gdshader"):
			var w := c2.size.x
			var h := c2.size.y
			tot += (w * 1.5) * (h + 0.5 * w) * k * 2.0
		elif p.ends_with("inherit_reel.gdshader") or p.ends_with("inherit_rays.gdshader"):
			tot += c2.size.x * c2.size.y * k
	return tot / maxf(scr, 1.0)


func _pct(arr: Array, q: float) -> float:
	if arr.is_empty():
		return 0.0
	var b := arr.duplicate()
	b.sort()
	return float(b[clampi(int(floor(q * float(b.size() - 1))), 0, b.size() - 1)])


func _report() -> void:
	for ph: String in _order:
		var s: Dictionary = _stats[ph]
		var n := maxi(int(s["n"]), 1)
		say("阶段 %-14s 帧 %4d  平均 %6.2f ms  p95 %6.2f  最大 %7.2f (第 %d 帧)  画布调用 平均 %5.0f 最大 %4.0f  图元最大 %6.0f  process 平均 %5.2f 最大 %6.2f  GPU 平均 %5.2f 最大 %6.2f  CPU渲染 平均 %5.2f%s" % [
				ph, int(s["n"]), float(s["sum"]) / n, _pct(s["all"], 0.95), float(s["max"]), int(s["max_at"]),
				float(s["dc_sum"]) / n, float(s["dc_max"]), float(s["prim_max"]), float(s["proc_sum"]) / n, float(s["proc_max"]),
				float(s["gpu_sum"]) / n, float(s["gpu_max"]), float(s["cpu_sum"]) / n,
				("  重着色器铺屏 平均 %.2f 屏 最大 %.2f 屏" % [float(s["area_sum"]) / n, float(s["area_max"])]) if _area else ""])


func mem(tag: String) -> Dictionary:
	var d := {"static_mb": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
			"tex_mb": Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
			"vid_mb": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
			"buf_mb": Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0,
			"objs": Performance.get_monitor(Performance.OBJECT_COUNT),
			"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
			"res": Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
			"orphan": Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)}
	say("内存 %-22s 静态 %.1f MB  贴图 %.1f MB  显存 %.1f MB  缓冲 %.1f MB  对象 %d  节点 %d  资源 %d  孤儿 %d" % [tag, d["static_mb"], d["tex_mb"], d["vid_mb"], d["buf_mb"], d["objs"], d["nodes"], d["res"], d["orphan"]])
	return d


# ---------------------------------------------------------------- 工具

func say(s: String) -> void:
	print("[rvmob] " + s)


func wait(sec: float) -> void:
	await create_timer(sec, true, false, true).timeout


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img == null:
		return
	img.convert(Image.FORMAT_RGB8)
	_shotn[name] = int(_shotn.get(name, 0)) + 1
	var path := _dir.path_join("inh_rvmob_%s_%d.jpg" % [name, int(_shotn[name])])
	img.save_jpg(path, 0.88)
	say("截图 " + path)


func scr(p: Vector2) -> Vector2:
	return root.get_final_transform() * p


func touch(idx: int, p: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = idx
	e.position = scr(p)
	e.pressed = pressed
	Input.parse_input_event(e)
	await process_frame
	await process_frame


func drag(idx: int, p: Vector2, rel: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = idx
	e.position = scr(p)
	e.relative = rel
	Input.parse_input_event(e)
	await process_frame


func key(action: String) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	Input.parse_input_event(e)
	await process_frame
	var e2 := InputEventAction.new()
	e2.action = action
	e2.pressed = false
	Input.parse_input_event(e2)
	await process_frame


func center_of(c: Control) -> Vector2:
	return c.get_global_transform_with_canvas() * (c.size * 0.5)


func _seed() -> void:
	Store.data()
	Store.grant("hualong", 12, 2, true)
	Store.grant("jiuxiao_yinlei", 3, 1, false)
	Store.grant("xuanbing_pozhenqiang", 1, 0, false)
	Store.grant("lihuo_hulu", 6, 4, false)
	Store.add_mats({"shougu": 400, "lingjing": 100, "guhun": 12})
	Store.add_shards(2, 50)
	Store.add_shards(4, 160)


func open_ui(key: String, arg := "") -> float:
	if is_instance_valid(ui):
		ui.queue_free()
		await process_frame
	var t0 := Time.get_ticks_usec()
	ui = (load(UI_PATH) as GDScript).call("open", layer, true, key, arg)
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	for _i in 80:
		if bool(ui.get("_bg_ready")):
			break
		await wait(0.05)
	var pg: Variant = ui.get("page")
	if pg != null and (pg as Object).get("wheel") != null:
		(pg as Object).set("wheel", false)
	return ms


func close_ui() -> void:
	if is_instance_valid(ui):
		ui.call("close")
	await wait(0.4)


func _seed_for_tier(t: int) -> int:
	var h := Store.data()
	h["draws"] = 5
	(h["pity"] as Dictionary)["since_hi"] = 0
	(h["pity"] as Dictionary)["since_top"] = 0
	var p: Array = Store._dist(false, 1, 1, false, 0)["p"]
	for s in range(1, 3000):
		var r := RandomNumberGenerator.new()
		r.seed = s
		var x := r.randf() * 100.0
		var acc := 0.0
		var got := -1
		for k in p.size():
			if float(p[k]) <= 0.0:
				continue
			acc += float(p[k])
			if x < acc:
				got = k
				break
		if got == t:
			return s
	return 1


func _seed_ten(boost: int) -> int:
	Store.autosave = false
	var h := Store.data()
	h["draws"] = 7
	var bak := h.duplicate(true)
	var pick := 1
	for s in range(1, 600):
		Store.seed_rng(s)
		var res := Store.draw(10, boost)
		h.clear()
		h.merge(bak.duplicate(true))
		var tiers := {}
		for r: Dictionary in res:
			tiers[int(r["tier"])] = true
		if tiers.has(4) and tiers.has(3):
			pick = s
			break
	Store.autosave = true
	return pick


## 演一次启灵，按状态分阶段记帧
func run_draw(tag: String, ten: bool) -> void:
	var pg: Control = ui.get("page")
	var sd := 3
	if ten:
		pg.call("fill")
		await wait(1.3)
		sd = _seed_ten(int((pg.call("placed") as Array)[1]))
	else:
		sd = _seed_for_tier(4)
		pg.call("_tap_slot", "shougu")
		await wait(1.0)
	Store.seed_rng(sd)
	pg.call("go")
	var t0 := Time.get_ticks_msec()
	var shots := 0
	while Time.get_ticks_msec() - t0 < 45000:
		var st := str(pg.call("state"))
		var rl: Variant = pg.get("_reel")
		var reel_run := is_instance_valid(rl) and bool((rl as Object).call("running"))
		var ph := tag + "_"
		if st == "result":
			ph += "result"
		elif reel_run:
			ph += "reel"
		elif is_instance_valid(rl):
			ph += "reveal"
		else:
			ph += "charge" if not bool(pg.get("_flipping")) else "flip"
		if bool(pg.get("_flipping")):
			ph = tag + "_flip"
		_phase = ph
		if st == "result" and Time.get_ticks_msec() - t0 > 1000:
			break
		await process_frame
	_phase = tag + "_result"
	await wait(1.5)
	_phase = ""
	var res: Array = pg.get("_results")
	var desc: Array = []
	for r: Dictionary in res:
		desc.append("%s/%d/%s" % [Defs.name_of(str(r["id"])), int(r["tier"]), str(r["outcome"])])
	say("%s 结果 %s（用时 %.1f 秒）" % [tag, " ".join(desc), float(Time.get_ticks_msec() - t0) * 0.001])


# ---------------------------------------------------------------- 主流程

func _run() -> void:
	await wait(0.4)
	# 真游戏里 Vfx（class_name，带一批大特效图）开机就载入了；这里先碰一下，别把它算到传承界面头上
	var _lite_now := Vfx.lite
	UiStyle.kai()
	await wait(0.4)
	_seed()
	say("渲染 %s，窗口 %s，画布 %s，触屏 %s" % [RenderingServer.get_current_rendering_method(), DisplayServer.window_get_size(), root.get_visible_rect().size, OS.get_cmdline_user_args().has("--touch")])
	match _mode:
		"perf", "area":
			await _perf()
		"robust":
			await _robust()
		"fonts":
			await _fonts()
		"mem":
			await _mem_break()
		"mem2":
			await _mem_iso()
		"glyph":
			await _glyph_cost()
		"film":
			await _film_top()
		"layers":
			await _layers()
		"targets":
			await _targets()
	say("结束")
	quit(0)


func _perf() -> void:
	_phase = "scene_only"
	await wait(1.5)
	_phase = ""
	var m0 := mem("开页前")
	_phase = "open_first"
	var ms := await open_ui("codex", "hualong")
	say("第一次 open() 同步用时 %.1f ms" % ms)
	await wait(1.2)
	_phase = "codex_idle"
	await wait(2.5)
	_phase = ""
	mem("图鉴开着")
	# 滑卡：手指一路往左拖六张
	var pg: Control = ui.get("page")
	var st: Control = pg.get("_stage")
	var c := center_of(st) if st != null else root.get_visible_rect().size * 0.5
	_phase = "codex_swipe"
	await touch(0, c + Vector2(260, 0), true)
	for i in 24:
		await drag(0, c + Vector2(260 - i * 30, 0), Vector2(-30, 0))
	await touch(0, c + Vector2(260 - 24 * 30, 0), false)
	await wait(1.6)
	_phase = ""
	await shot("perf_codex")
	ui.call("open_page", "grow")
	_phase = "grow_idle"
	await wait(2.0)
	_phase = ""
	await shot("perf_grow")
	ui.call("open_page", "draw")
	_phase = "draw_idle"
	await wait(2.0)
	_phase = ""
	await run_draw("draw1", false)
	await shot("perf_draw1")
	ui.call("open_page", "codex")
	await wait(0.4)
	ui.call("open_page", "draw")
	await wait(1.2)
	await run_draw("draw10", true)
	await shot("perf_draw10")
	# 炼化：五合一
	var own: Dictionary = Store.data()["owned"]
	for id: String in ["baigu_liekongzhao", "xuanbing_pozhenqiang", "qiyao_jianzhen"]:
		Store.grant(id, 1, 4, false)
		(own[id] as Dictionary)["cnt"] = 2      # 2026-11-27 消耗品：份数（原来是 spare 余份）
	ui.call("open_page", "forge", "fuse")
	await wait(1.2)
	var fp: Control = ui.get("page")
	if fp.has_method("set_mode"):
		fp.call("set_mode", "fuse")
	await wait(0.5)
	fp.call("pick_tier", 2)
	await wait(0.6)
	fp.call("auto_fill")
	await wait(1.5)
	_phase = "fuse"
	fp.call("do_fuse")
	var t0 := Time.get_ticks_msec()
	while bool(fp.call("busy")) and Time.get_ticks_msec() - t0 < 25000:
		await process_frame
	await wait(1.0)
	_phase = ""
	await shot("perf_fuse")
	mem("四页都开过")
	await close_ui()
	await wait(0.5)
	var m1 := mem("关掉以后")
	# 第二次开（热）
	_phase = "open_second"
	ms = await open_ui("codex", "hualong")
	say("第二次 open() 同步用时 %.1f ms" % ms)
	await wait(1.2)
	_phase = ""
	await close_ui()
	# 反复开关：泄漏
	for i in 6:
		await open_ui("draw")
		await wait(0.3)
		ui.call("open_page", "forge")
		await wait(0.3)
		ui.call("open_page", "codex")
		await wait(0.3)
		await close_ui()
	await wait(0.6)
	var m2 := mem("开关六次以后")
	say("泄漏：对象 %+d  节点 %+d  资源 %+d  静态 %+.1f MB（第一次关掉 → 开关六次以后）" % [int(m2["objs"]) - int(m1["objs"]), int(m2["nodes"]) - int(m1["nodes"]), int(m2["res"]) - int(m1["res"]), float(m2["static_mb"]) - float(m1["static_mb"])])
	say("贴图 / 显存：开页前 %.1f / %.1f MB → 四页开过 / 关掉 %.1f / %.1f MB" % [float(m0["tex_mb"]), float(m0["vid_mb"]), float(m1["tex_mb"]), float(m1["vid_mb"])])
	_report()


func _robust() -> void:
	# R1 卷轴转着的时候按返回（Esc）
	await open_ui("draw")
	await wait(1.0)
	var pg: Control = ui.get("page")
	var draws0 := int(Store.data().get("draws", 0))
	pg.call("_tap_slot", "shougu")
	await wait(1.0)
	pg.call("go")
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 8000:
		var rl: Variant = pg.get("_reel")
		if is_instance_valid(rl) and bool((rl as Object).call("running")):
			break
		await process_frame
	await wait(0.8)
	await shot("rob_esc_before")
	await key("ui_cancel")
	await wait(0.8)
	say("R1 卷轴中按 Esc：界面还在=%s 树暂停=%s 3D关=%s 抽数 %d→%d" % [is_instance_valid(ui) and not ui.is_queued_for_deletion(), paused, root.disable_3d, draws0, int(Store.data().get("draws", 0))])
	await wait(6.0)
	say("R1 再等 6 秒：孤儿节点 %d" % Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	# R2 触屏点完卡片以后悬停卡住
	await open_ui("codex", "hualong")
	await wait(1.2)
	var cp: Control = ui.get("page")
	var card: Control = cp.call("_cur_card")
	var cc := center_of(card) + Vector2(card.size.x * 0.3, -card.size.y * 0.3) * card.get_global_transform_with_canvas().get_scale()
	await touch(0, cc, true)
	await wait(0.3)
	await touch(0, cc, false)
	await wait(2.0)
	say("R2 触屏点卡右上角、松手 2 秒后：_hover=%s _down=%s 倾斜=%s 缩放=%s（触屏松手应回正）" % [card.get("_hover"), card.get("_down"), card.get("_tilt"), card.get("_zoom")])
	await shot("rob_touch_hover")
	# R3 多指：一指拖、二指按、先松一指
	var st: Control = cp.get("_stage")
	var c := center_of(st)
	await touch(0, c, true)
	for i in 6:
		await drag(0, c + Vector2(-i * 25, 0), Vector2(-25, 0))
	await touch(1, c + Vector2(300, 100), true)
	for i in 6:
		await drag(1, c + Vector2(300 + i * 25, 100), Vector2(25, 0))
	await touch(0, c + Vector2(-150, 0), false)
	await wait(0.2)
	await touch(1, c + Vector2(450, 100), false)
	await wait(1.5)
	say("R3 两指：_drag=%s offset=%.2f target=%.2f index=%d" % [cp.get("_drag"), float(cp.get("_offset")), float(cp.get("_target")), int(cp.get("_index"))])
	# R4 卷轴中途窗口变矮（手机浏览器地址栏收放）
	ui.call("open_page", "draw")
	await wait(1.2)
	pg = ui.get("page")
	pg.call("_tap_slot", "shougu")
	await wait(1.0)
	Store.seed_rng(_seed_for_tier(3))
	pg.call("go")
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 8000:
		var rl2: Variant = pg.get("_reel")
		if is_instance_valid(rl2) and bool((rl2 as Object).call("running")):
			break
		await process_frame
	await wait(0.6)
	var ws := DisplayServer.window_get_size()
	DisplayServer.window_set_size(Vector2i(ws.x, int(ws.y * 0.82)))
	await wait(0.3)
	await shot("rob_resize")
	t0 = Time.get_ticks_msec()
	while str(pg.call("state")) != "result" and Time.get_ticks_msec() - t0 < 20000:
		await process_frame
	await wait(1.5)
	await shot("rob_resize")
	DisplayServer.window_set_size(ws)
	await wait(0.6)
	await shot("rob_resize")
	# R5 树暂停时界面里的声音播放器能不能走
	var players := 0
	var stuck := 0
	var stack: Array = [ui]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if n is AudioStreamPlayer:
			players += 1
			if not n.can_process():
				stuck += 1
	say("R5 树暂停=%s：界面里播放器 %d 个，暂停时走不动的 %d 个" % [paused, players, stuck])
	# R6 结果页上点返回 / 页签都在
	await close_ui()
	say("R6 关掉：树暂停=%s 3D关=%s" % [paused, root.disable_3d])


func _fonts() -> void:
	if _font_path != "":
		var ff := FontFile.new()
		var err := ff.load_dynamic_font(_font_path)
		if err == OK:
			var body: Font = UiStyle.bundled(UiStyle.BODY_FILE)
			var chain: Array[Font] = [body]
			ff.fallbacks = chain
			UiStyle._kai = ff
			UiStyle._brush = ff
			say("用补字后的毛笔字体 " + _font_path)
	# 网页上没有系统字体：桌面 --web-fonts 预览时缺的字会被 Windows 系统字体悄悄补上，这里关掉，才看得到网页上的方块
	var q: Array = [UiStyle.brush(), UiStyle.kai()]
	var seen := {}
	while not q.is_empty():
		var ff: Variant = q.pop_back()
		if ff == null or seen.has(ff):
			continue
		seen[ff] = true
		for fb: Font in (ff as Font).fallbacks:
			q.append(fb)
		if ff is FontFile:
			(ff as FontFile).allow_system_fallback = false
	say("关掉系统字体后备：%d 款" % seen.size())
	var tag := "fix" if _font_path != "" else "cur"
	for key: String in ["codex", "grow", "draw", "forge"]:
		await open_ui(key, "hualong")
		await wait(1.4)
		await shot("font_%s_%s" % [tag, key])
		_overflow(key)
	var pg: Control = ui.get("page")
	ui.call("open_page", "draw")
	await wait(1.2)
	pg = ui.get("page")
	pg.call("_open_odds")
	await wait(0.6)
	await shot("font_%s_odds" % tag)
	_overflow("odds")
	await close_ui()


## 没换行、没截断的 Label / Button 里，字比框宽的（随包字体量）
func _overflow(where: String) -> void:
	var n := 0
	var stack: Array = [ui]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		for ch in nd.get_children():
			stack.append(ch)
		if not (nd is Control) or not (nd as Control).is_visible_in_tree():
			continue
		if nd is Label:
			var l := nd as Label
			if l.text == "" or l.autowrap_mode != TextServer.AUTOWRAP_OFF or l.clip_text or l.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING:
				continue
			var f := l.get_theme_font("font")
			var fs := l.get_theme_font_size("font_size")
			var w := 0.0
			for line in l.text.split("\n"):
				w = maxf(w, f.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
			if w > l.size.x + 2.0:
				n += 1
				say("溢出 %s Label「%s」字宽 %.0f > 框 %.0f" % [where, l.text.replace("\n", "/"), w, l.size.x])
		elif nd is Button:
			var b := nd as Button
			if b.text == "":
				continue
			var f2 := b.get_theme_font("font")
			var fs2 := b.get_theme_font_size("font_size")
			var w2 := f2.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2).x
			var sb := b.get_theme_stylebox("normal")
			var pad := (sb.content_margin_left + sb.content_margin_right) if sb != null else 0.0
			if w2 + pad > b.size.x + 2.0:
				n += 1
				say("溢出 %s Button「%s」字宽 %.0f+%.0f > 框 %.0f" % [where, b.text, w2, pad, b.size.x])
	say("溢出检查 %s：%d 处" % [where, n])


## 字库贴图：某款字体（含后备）现在建了几种 (字号, 描边) × 几张贴图、多大
func _font_tex(f: Font, tag: String) -> float:
	var tot := 0.0
	var seen := {}
	var q: Array = [f]
	while not q.is_empty():
		var ff: Variant = q.pop_back()
		if ff == null or seen.has(ff):
			continue
		seen[ff] = true
		for fb: Font in (ff as Font).fallbacks:
			q.append(fb)
		if not (ff is FontFile):
			continue
		var fo := ff as FontFile
		var kinds := 0
		var texn := 0
		var bytes := 0.0
		var big: Array = []
		for ci in fo.get_cache_count():
			for sz: Vector2i in fo.get_size_cache_list(ci):
				kinds += 1
				var tn := fo.get_texture_count(ci, sz)
				texn += tn
				for ti in tn:
					var img := fo.get_texture_image(ci, sz, ti)
					if img != null:
						bytes += float(img.get_data_size())
						if img.get_width() >= 1024 or img.get_height() >= 1024:
							big.append("%d/%d:%dx%d" % [sz.x, sz.y, img.get_width(), img.get_height()])
		say("字库 %s %s：%d 种(字号,描边)、%d 张贴图、%.1f MB；≥1024 的：%s" % [tag, fo.resource_path.get_file() if fo.resource_path != "" else fo.font_name, kinds, texn, bytes / 1048576.0, ", ".join(big.slice(0, 30))])
		tot += bytes
	return tot


func _mem_break() -> void:
	await wait(0.5)
	var f := UiStyle.brush()
	mem("基线")
	_font_tex(f, "基线")
	var t0 := Time.get_ticks_usec()
	var keep: Array = []
	for id: String in Defs.ids():
		keep.append(Defs.tex(id))
	say("读 48 枚图标 %.1f ms" % (float(Time.get_ticks_usec() - t0) / 1000.0))
	await wait(0.3)
	mem("48 枚图标")
	t0 = Time.get_ticks_usec()
	for p: String in ["res://assets/inherit/card_back.png", "res://assets/inherit/card_back_mono.png", "res://assets/inherit/rays.png", "res://assets/inherit/glow.png", "res://fx/cine/cine_noise.png", "res://assets/inherit/sparkle.png"]:
		keep.append(load(p))
	say("读卡背等 %.1f ms" % (float(Time.get_ticks_usec() - t0) / 1000.0))
	await wait(0.3)
	mem("卡背 / 光 / 噪声")
	var pngs: Array = []
	_list_pngs("res://", pngs)
	var c0 := _cached_set(pngs)
	t0 = Time.get_ticks_usec()
	ui = (load(UI_PATH) as GDScript).call("open", layer, true, "codex", "hualong")
	say("open(codex) %.1f ms" % (float(Time.get_ticks_usec() - t0) / 1000.0))
	await wait(2.0)
	mem("图鉴开着")
	var c1 := _cached_set(pngs)
	_tex_diff(c0, c1, "开图鉴")
	_font_tex(f, "图鉴后")
	for k: String in ["grow", "draw", "forge"]:
		t0 = Time.get_ticks_usec()
		ui.call("open_page", k)
		say("open_page(%s) %.1f ms" % [k, float(Time.get_ticks_usec() - t0) / 1000.0])
		await wait(1.5)
		mem(k + " 开着")
	_font_tex(f, "四页后")
	var pg: Control = ui.get("page")
	ui.call("open_page", "draw")
	await wait(1.0)
	pg = ui.get("page")
	Store.add_mats({"shougu": 200, "lingjing": 50})
	pg.call("fill")
	await wait(1.2)
	Store.seed_rng(_seed_ten(int((pg.call("placed") as Array)[1])))
	pg.call("go")
	var t1 := Time.get_ticks_msec()
	while str(pg.call("state")) != "result" and Time.get_ticks_msec() - t1 < 40000:
		await process_frame
	await wait(1.0)
	mem("十连演完")
	_tex_diff(c1, _cached_set(pngs), "其余三页 + 十连")
	_font_tex(f, "十连后")
	await close_ui()
	await wait(0.5)
	mem("关掉")


func _list_pngs(dir: String, out: Array) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	d.list_dir_begin()
	var f := d.get_next()
	while f != "":
		if d.current_is_dir():
			if not f.begins_with(".") and f != "_shots" and f != "_tasks":
				_list_pngs(dir.path_join(f), out)
		elif f.ends_with(".png") or f.ends_with(".jpg") or f.ends_with(".webp"):
			out.append(dir.path_join(f))
		f = d.get_next()


func _cached_set(all: Array) -> Dictionary:
	var s := {}
	for p: String in all:
		if ResourceLoader.has_cached(p):
			s[p] = true
	return s


func _tex_diff(a: Dictionary, b: Dictionary, tag: String) -> void:
	var rows: Array = []
	var tot := 0.0
	for p: String in b.keys():
		if a.has(p):
			continue
		var t: Texture2D = ResourceLoader.get_cached_ref(p) as Texture2D
		if t == null:
			continue
		var mb := float(t.get_width() * t.get_height() * 4) / 1048576.0
		tot += mb
		rows.append([mb, "%s %dx%d %.1fMB" % [p.replace("res://", ""), t.get_width(), t.get_height(), mb]])
	rows.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) > float(y[0]))
	say("新载入贴图 %s：%d 张、按 RGBA8 估 %.1f MB（不含 mip）" % [tag, rows.size(), tot])
	for r: Array in rows.slice(0, 14):
		say("   " + str(r[1]))


func _mem_iso() -> void:
	await wait(0.5)
	mem("基线")
	var box := Control.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(box)
	var ids := ["tayun_bu", "lihuo_hulu", "xuanbing_pozhenqiang", "jiuxiao_yinlei", "hualong", "danfeng_huanyang"]
	var t0 := Time.get_ticks_usec()
	for i in ids.size():
		var c: Control = (load(CARD_PATH) as GDScript).new()
		c.size = Vector2(150.0 + 30.0 * i, (150.0 + 30.0 * i) * 1.5)
		c.position = Vector2(20.0 + i * 250.0, 100.0)
		box.add_child(c)
		c.call("set_card", ids[i], i != 5)
	await process_frame
	say("6 张卡 %.1f ms（含第一帧）" % (float(Time.get_ticks_usec() - t0) / 1000.0))
	await wait(1.0)
	mem("6 张卡（含一张未得）")
	t0 = Time.get_ticks_usec()
	var txt := ""
	for e: Dictionary in Defs.ROSTER:
		txt += str(e["name"]) + str(e.get("sub", ""))
	for fs: int in [21, 22, 23, 26, 27, 30, 34, 40, 58]:
		var l := Label.new()
		l.text = txt.substr(0, 80)
		l.add_theme_font_override("font", UiStyle.brush())
		l.add_theme_font_size_override("font_size", fs)
		l.add_theme_constant_override("outline_size", 6)
		l.position = Vector2(0, fs * 4)
		box.add_child(l)
	await process_frame
	say("九种字号的名字 %.1f ms" % (float(Time.get_ticks_usec() - t0) / 1000.0))
	await wait(1.0)
	mem("九种字号的名字")
	box.queue_free()
	await wait(0.5)
	mem("删掉卡和字")
	t0 = Time.get_ticks_usec()
	ui = (load(UI_PATH) as GDScript).call("open", layer, true, "codex", "hualong")
	say("open(codex) %.1f ms" % (float(Time.get_ticks_usec() - t0) / 1000.0))
	await wait(2.0)
	mem("图鉴开着")
	await close_ui()
	await wait(0.5)
	mem("关掉")
	t0 = Time.get_ticks_usec()
	ui = (load(UI_PATH) as GDScript).call("open", layer, true, "codex", "hualong")
	say("再开 open(codex) %.1f ms" % (float(Time.get_ticks_usec() - t0) / 1000.0))
	await wait(2.0)
	mem("再开图鉴")
	await close_ui()


func _font_combo_count(f: Font) -> Array:
	var kinds := 0
	var texb := 0.0
	var seen := {}
	var q: Array = [f]
	while not q.is_empty():
		var ff: Variant = q.pop_back()
		if ff == null or seen.has(ff):
			continue
		seen[ff] = true
		for fb: Font in (ff as Font).fallbacks:
			q.append(fb)
		if ff is FontFile:
			var fo := ff as FontFile
			for ci in fo.get_cache_count():
				for sz: Vector2i in fo.get_size_cache_list(ci):
					kinds += 1
					for ti in fo.get_texture_count(ci, sz):
						var img := fo.get_texture_image(ci, sz, ti)
						if img != null:
							texb += float(img.get_data_size())
	return [kinds, texb / 1048576.0]


## 真游戏：开机进主城，从 hud 的入口开传承，量开页卡顿 / 内存 / 字库
func _hub() -> void:
	var m: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(m)
	await process_frame
	current_scene = m
	var cam: Variant = m.get("cam")
	if is_instance_valid(cam):
		cam.set("capture_mouse", false)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 300000:
		var h: Variant = m.get("hub")
		var pl: Variant = m.get("player")
		if is_instance_valid(h) and bool(h.get("active")) and is_instance_valid(pl) and (pl as Node).process_mode != Node.PROCESS_MODE_DISABLED:
			break
		await process_frame
	await wait(5.0)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	say("开机完成 %.0f 秒，渲染 %s，画布 %s" % [float(Time.get_ticks_msec() - t0) * 0.001, RenderingServer.get_current_rendering_method(), root.get_visible_rect().size])
	var fb := UiStyle.brush()
	var fk := UiStyle.kai()
	_phase = "hub_idle"
	await wait(2.0)
	_phase = ""
	var m0 := mem("主城")
	var c0 := _font_combo_count(fb)
	var sz0 := _combos(fb)
	say("字库（毛笔链）主城：%d 种(字号,描边)、贴图 %.1f MB；正文链 %s" % [c0[0], c0[1], _font_combo_count(fk)])
	var hud: Node = m.get("hud")
	var lvl: Node = m.get("level_ui")
	_phase = "hub_open_inherit"
	var tt := Time.get_ticks_usec()
	hud.call("_open_inherit")
	say("hud._open_inherit() 同步 %.1f ms" % (float(Time.get_ticks_usec() - tt) / 1000.0))
	await wait(2.0)
	_phase = ""
	for c in lvl.get_children():
		if c is Control and c.get_script() != null and (c.get_script() as Script).resource_path.ends_with("inherit_ui.gd"):
			ui = c
	if ui == null:
		say("没开出来")
		return
	await shot("hub_codex")
	var m1 := mem("开传承（图鉴）")
	var c1 := _font_combo_count(fb)
	say("字库 开图鉴：%d 种、%.1f MB" % [c1[0], c1[1]])
	for k: String in ["grow", "draw", "forge"]:
		_phase = "hub_page_" + k
		tt = Time.get_ticks_usec()
		ui.call("open_page", k)
		say("open_page(%s) 同步 %.1f ms" % [k, float(Time.get_ticks_usec() - tt) / 1000.0])
		await wait(1.5)
		_phase = ""
	var pg: Control = ui.get("page")
	ui.call("open_page", "draw")
	await wait(1.0)
	pg = ui.get("page")
	Store.add_mats({"shougu": 200, "lingjing": 50})
	pg.call("fill")
	await wait(1.2)
	Store.seed_rng(_seed_ten(int((pg.call("placed") as Array)[1])))
	pg.call("go")
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 40000:
		var st := str(pg.call("state"))
		var rl: Variant = pg.get("_reel")
		_phase = "hub_draw10_" + ("result" if st == "result" else ("reel" if is_instance_valid(rl) and bool((rl as Object).call("running")) else "other"))
		if st == "result":
			break
		await process_frame
	_phase = ""
	await wait(1.0)
	await shot("hub_draw10")
	var m2 := mem("四页 + 十连")
	var c2 := _font_combo_count(fb)
	say("字库 四页 + 十连：%d 种、%.1f MB" % [c2[0], c2[1]])
	var sz2 := _combos(fb)
	var added: Array = []
	for k in sz2.keys():
		if not sz0.has(k):
			added.append(k)
	added.sort()
	say("传承界面新建的毛笔字 (字号/描边) %d 种：%s" % [added.size(), " ".join(added)])
	await close_ui()
	await wait(1.0)
	var m3 := mem("关掉回主城")
	say("传承界面造成的增量（主城 → 关掉回主城）：静态 %+.1f MB  贴图 %+.1f MB  显存 %+.1f MB  资源 %+d" % [float(m3["static_mb"]) - float(m0["static_mb"]), float(m3["tex_mb"]) - float(m0["tex_mb"]), float(m3["vid_mb"]) - float(m0["vid_mb"]), int(m3["res"]) - int(m0["res"])])
	_phase = "hub_reopen"
	tt = Time.get_ticks_usec()
	hud.call("_open_inherit")
	say("第二次 hud._open_inherit() 同步 %.1f ms" % (float(Time.get_ticks_usec() - tt) / 1000.0))
	await wait(1.5)
	_phase = ""
	_report()
	say("结束")
	quit(0)


## 毛笔字体第一次出某个 (字号, 描边) 的字要多久：48 个传承名（约 190 字）
func _glyph_cost() -> void:
	await wait(0.5)
	var txt := ""
	for e: Dictionary in Defs.ROSTER:
		txt += str(e["name"])
	var f := UiStyle.brush()
	for combo: Array in [[35, 0], [35, 6], [59, 0], [59, 8], [121, 0], [121, 8], [29, 0], [29, 4]]:
		var fs := int(combo[0])
		var ol := int(combo[1])
		var c := Control.new()
		c.size = Vector2(10, 10)
		c.position = Vector2(-4000, -4000)
		c.draw.connect(func() -> void:
			for i in range(0, txt.length(), 10):
				var seg := txt.substr(i, 10)
				if ol > 0:
					c.draw_string_outline(f, Vector2(0, fs * (i / 10 + 1)), seg, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ol, Color.BLACK)
				c.draw_string(f, Vector2(0, fs * (i / 10 + 1)), seg, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE))
		var m0 := Performance.get_monitor(Performance.MEMORY_STATIC)
		var t0 := Time.get_ticks_usec()
		layer.add_child(c)
		await RenderingServer.frame_post_draw
		var ms := float(Time.get_ticks_usec() - t0) / 1000.0
		await process_frame
		say("毛笔字 %d 字 字号 %d 描边 %d：首帧 %.0f ms，静态内存 %+.1f MB" % [txt.length(), fs, ol, ms, (Performance.get_monitor(Performance.MEMORY_STATIC) - m0) / 1048576.0])
		c.queue_free()
		await wait(0.2)


## 神阶单抽：卷轴停下以后每 0.25 秒一张（看网页档的卡面 / 放射光 / 浮出的灵丹）
func _film_top() -> void:
	await open_ui("draw", "hualong")
	await wait(1.0)
	var pg: Control = ui.get("page")
	var sd := _seed_for_tier(4)
	pg.call("_tap_slot", "shougu")
	await wait(1.0)
	Store.seed_rng(sd)
	pg.call("go")
	var t0 := Time.get_ticks_msec()
	var landed := false
	while Time.get_ticks_msec() - t0 < 30000:
		var rl: Variant = pg.get("_reel")
		if is_instance_valid(rl) and bool((rl as Object).call("running")):
			landed = true
		elif landed:
			break
		await process_frame
	var n := 0
	while n < 22:
		await shot("film_top")
		n += 1
		await wait(0.25)
	await wait(1.0)
	await shot("film_top")


## 整屏叠了几层：界面里每个 ≥ 0.3 屏的 ColorRect / TextureRect（含透明的）
func _layers() -> void:
	for key: String in ["codex", "draw"]:
		await open_ui(key, "hualong")
		await wait(1.5)
		var vs := root.get_visible_rect().size
		var scr := vs.x * vs.y
		var tot := 0.0
		var tot_vis := 0.0
		var rows: Array = []
		var stack: Array = [ui]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			for c in n.get_children():
				stack.append(c)
			if not (n is ColorRect or n is TextureRect):
				continue
			var c2 := n as Control
			if not c2.is_visible_in_tree():
				continue
			var sc := c2.get_global_transform_with_canvas().get_scale()
			var r := c2.get_global_rect()
			var vis := r.intersection(Rect2(Vector2.ZERO, vs))
			var a := (vis.size.x * vis.size.y) / scr
			if a < 0.3:
				continue
			var alpha := c2.modulate.a * c2.self_modulate.a
			if n is ColorRect:
				alpha *= (n as ColorRect).color.a
			tot += a
			if alpha > 0.003:
				tot_vis += a
			rows.append("%s(%s) %.2f 屏 alpha %.2f%s" % [n.name, n.get_class(), a, alpha, " ←透明照画" if alpha <= 0.003 else ""])
		say("%s 页：≥0.3 屏的整块 %d 个，共 %.1f 屏（其中看得见的 %.1f 屏）" % [key, rows.size(), tot, tot_vis])
		for r2: String in rows:
			say("   " + r2)
		await close_ui()


func _combos(f: Font) -> Dictionary:
	var d := {}
	if f is FontFile:
		var fo := f as FontFile
		for ci in fo.get_cache_count():
			for sz: Vector2i in fo.get_size_cache_list(ci):
				d["%03d/%d" % [sz.x, sz.y]] = true
	return d


## 触控目标：每页看得见的 Button，按 1600×900 基准的画布像素量（界面整体缩放也算进去）
func _targets() -> void:
	for key: String in ["codex", "grow", "draw", "forge"]:
		await open_ui(key, "hualong")
		await wait(1.5)
		var small: Array = []
		var n := 0
		var stack: Array = [ui]
		while not stack.is_empty():
			var nd: Node = stack.pop_back()
			for c in nd.get_children():
				stack.append(c)
			if not (nd is BaseButton) or not (nd as Control).is_visible_in_tree():
				continue
			if (nd as Control).mouse_filter == Control.MOUSE_FILTER_IGNORE:
				continue
			n += 1
			var r := (nd as Control).get_global_rect()
			var sc := (nd as Control).get_global_transform_with_canvas().get_scale()
			var w := (nd as Control).size.x * sc.x
			var h := (nd as Control).size.y * sc.y
			if h < 58.0 or minf(w, h) < 88.0:
				var t := ""
				if nd is Button:
					t = (nd as Button).text
				small.append("%s「%s」%.0fx%.0f" % [nd.get_parent().name, t, w, h])
		say("%s 页：按钮 %d 个，低于 58 高或短边 < 88 的 %d 个：%s" % [key, n, small.size(), "；".join(small)])
		await close_ui()
