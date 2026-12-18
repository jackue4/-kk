extends SceneTree
## PF-09a 探针：全屏 2D 读屏特效（R-20）的开销和画面对比。窗口跑（主控执行；_tasks/ 不进导出包），不载主场景，自己搭一个静止的小场景。
##
## 档位按渲染器定（和 manga_frame.gdshader 里的 MANGA_LITE 同一口径）：Forward+ = 桌面档（desk），其余（gl_compatibility）= 手机 / 网页档（lite）。
## 两个模式：
##   新路径（默认）：impact_warp 按 main.gd 的 warp_clip_rects 裁到效果覆盖的那块 + BackBufferCopy 只拷那块；着色器用现在的文件。
##   旧路径（--pf09a-baseline）：impact_warp 整屏画、引擎整屏拷；两个着色器都注入 PF09A_BASELINE 宏，走改前算法。
## 流程：
##   1. 对比（新旧都在同一次里画，和 --pf09a-baseline 无关）：
##      · 冲击帧（只开 impact，不开带 TIME 的扭曲）：旧路径整屏 vs 新路径裁剪，逐像素比 → warp_eq_frac（差 > 3/255 的像素占比）、warp_vis_frac（和无特效比，确认效果真画出来了）；
##      · 漫画帧：旧着色器 vs 新着色器 → manga_flip_frac（黑白翻转的像素占比）。桌面档应为 0（画面不变）；手机档是线稿错开 w 带来的差。
##   2. 计时三段，各 FRAMES 帧（每段丢掉开头 WARMUP 帧）：idle（无特效）/ warp（每 24 帧打一次冲击 + 扭曲，连续不断）/ manga（每 12 帧切一次正反白，带黑边和集中线）。
##      每帧记 RenderingServer.viewport_get_measured_render_time_gpu / _cpu 和帧间隔；GPU 计时为 0 时说明该渲染器没给 GPU 时间，只看帧时。
##   3. 截图三张（新旧各跑一次凑成三对）：warp、manga、ui（界面清晰度）。
##      ui：lite 档新路径用子视口按 2/DPR 的分辨率画界面再放大回来，模拟网页版把设备像素比从 DPR（默认 3）封顶到 2 的样子；旧路径 / 桌面档原生画。
##      存 res://_shots/pf09a_<base|new>_<desk|lite>_<warp|manga|ui>.png，缩略图 res://_shots/preview/ 同名 .jpg。
## 末行：PF09A RESULT pass=<bool> mode=… tier=… gpu_idle_ms=… gpu_warp_ms=… gpu_manga_ms=… d_warp_ms=… d_manga_ms=… frame_*_ms=… warp_eq_frac=… manga_flip_frac=…
## 判定（只看画面核对，耗时由主控拿新旧两次的读数对比）：
##   warp_eq_frac ≤ 0.001 且 warp_vis_frac ≥ 0.01；桌面档 manga_flip_frac ≤ 0.001；lite 档 manga_flip_frac ≤ 0.10；计时三段都跑满。
## 参数（都在 `--` 之后）：
##   --pf09a-baseline    旧路径计时 / 截图
##   --pf09a-size=WxH    窗口像素（默认 1920x1080：工程基准 1600x900、canvas_items 拉伸，缩放 1.2，顺带验证 BackBufferCopy 矩形随拉伸变换）
##   --pf09a-frames=N    每段计时帧数（默认 240）
##   --pf09a-dpr=N       ui 截图模拟的原设备像素比（默认 3）
## 例：Godot_console.exe --path 游戏源码 [--rendering-method gl_compatibility] -s res://_tasks/perf/pf09a_fullscreen_fx.gd -- [--pf09a-baseline]
## 故意不写 class_name。

const WARP_SHADER := preload("res://shaders/impact_warp.gdshader")
const MANGA_SHADER := preload("res://shaders/manga_frame.gdshader")
const MAIN_GD_PATH := "res://scripts/main.gd"
const SHOT_DIR := "res://_shots"
const WARMUP := 20

var _legacy := false
var _lite := false
var _tag := ""
var _frames := 240
var _dpr := 3.0
var _size := Vector2i(1920, 1080)
var _notes: PackedStringArray = []
var _main_gd: GDScript
var _scene: Node3D
var _ui_layer: CanvasLayer
var _ui_root: Control
var _bbc: BackBufferCopy
var _warp_rect: ColorRect
var _warp_mat: ShaderMaterial
var _manga_rect: ColorRect
var _manga_mat: ShaderMaterial
var _warp_new: Shader
var _warp_old: Shader
var _manga_new: Shader
var _manga_old: Shader


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_legacy = args.has("--pf09a-baseline")
	for a: String in args:
		if a.begins_with("--pf09a-size="):
			var p := a.get_slice("=", 1).split("x")
			if p.size() == 2:
				_size = Vector2i(maxi(int(p[0]), 320), maxi(int(p[1]), 240))
		elif a.begins_with("--pf09a-frames="):
			_frames = maxi(int(a.get_slice("=", 1)), WARMUP + 10)
		elif a.begins_with("--pf09a-dpr="):
			_dpr = maxf(float(a.get_slice("=", 1)), 2.0)
	_lite = RenderingServer.get_current_rendering_method() != "forward_plus"
	_tag = ("base" if _legacy else "new") + ("_lite" if _lite else "_desk")
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR + "/preview"))
	root.size = _size
	_main_gd = load(MAIN_GD_PATH) as GDScript
	_warp_new = WARP_SHADER
	_manga_new = MANGA_SHADER
	_warp_old = _baseline_variant(WARP_SHADER)
	_manga_old = _baseline_variant(MANGA_SHADER)
	_build_scene()
	await _frames_n(8)
	print("PF09A START mode=%s tier=%s renderer=%s window=%s visible=%s" % ["baseline" if _legacy else "new", "lite" if _lite else "desk",
			RenderingServer.get_current_rendering_method(), root.size, _vs()])
	# 几个着色器先各画一帧（新旧都编好），免得首编算进计时
	for sh: Shader in [_warp_new, _warp_old]:
		_warp_mat.shader = sh
		_set_warp(0.5, 0.95, Vector2(0.5, 0.5), 0.03, Vector2(0.5, 0.5), 0.2, false)
		await _frames_n(3)
	_warp_rect.visible = false
	_bbc.visible = false
	for sh: Shader in [_manga_new, _manga_old]:
		_manga_mat.shader = sh
		_manga_rect.visible = true
		await _frames_n(3)
	_manga_rect.visible = false
	await _frames_n(4)

	var eq := await _compare()
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	_warp_mat.shader = _warp_old if _legacy else _warp_new
	_manga_mat.shader = _manga_old if _legacy else _manga_new
	var idle := await _bench("idle")
	var warp := await _bench("warp")
	var manga := await _bench("manga")
	RenderingServer.viewport_set_measure_render_time(vp, false)
	await _shots()

	var ok := float(eq["warp_eq"]) <= 0.001 and float(eq["warp_vis"]) >= 0.01
	ok = ok and float(eq["manga_flip"]) <= (0.10 if _lite else 0.001)
	for b: Dictionary in [idle, warp, manga]:
		ok = ok and int(b["n"]) >= _frames - WARMUP
	if float(idle["gpu"]) <= 0.0:
		_notes.append("GPU 计时为 0：%s 渲染器在这台机器上没给 GPU 时间，只能看帧时" % RenderingServer.get_current_rendering_method())
	for s: String in _notes:
		print("PF09A NOTE " + s)
	print(("PF09A RESULT pass=%s mode=%s tier=%s renderer=%s window=%dx%d gpu_idle_ms=%.3f gpu_warp_ms=%.3f gpu_manga_ms=%.3f d_warp_ms=%.3f d_manga_ms=%.3f"
			+ " gpu_warp_p95_ms=%.3f gpu_manga_p95_ms=%.3f cpu_idle_ms=%.3f frame_idle_ms=%.2f frame_warp_ms=%.2f frame_manga_ms=%.2f"
			+ " warp_eq_frac=%.5f warp_vis_frac=%.4f manga_flip_frac=%.5f warp_clip_area=%.3f") % [
			ok, "baseline" if _legacy else "new", "lite" if _lite else "desk", RenderingServer.get_current_rendering_method(), root.size.x, root.size.y,
			float(idle["gpu"]), float(warp["gpu"]), float(manga["gpu"]), float(warp["gpu"]) - float(idle["gpu"]), float(manga["gpu"]) - float(idle["gpu"]),
			float(warp["gpu_p95"]), float(manga["gpu_p95"]), float(idle["cpu"]), float(idle["frame"]), float(warp["frame"]), float(manga["frame"]),
			float(eq["warp_eq"]), float(eq["warp_vis"]), float(eq["manga_flip"]), float(warp["clip_area"])])
	quit(0 if ok else 1)


# ---------- 场景 ----------

func _build_scene() -> void:
	_scene = Node3D.new()
	_scene.name = "PF09A"
	root.add_child(_scene)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.74, 0.92)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.64, 0.7)
	we.environment = env
	_scene.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, 35.0, 0.0)
	_scene.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(120.0, 120.0)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.4, 0.5, 0.36)
	ground.material_override = gm
	_scene.add_child(ground)
	# 一片高低、颜色各异的方块：漫画帧要有边可描、有明暗可涂，冲击帧的碎片错位才看得出来
	var rng := RandomNumberGenerator.new()
	rng.seed = 909_001
	for i in 9:
		for j in 7:
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			var h := rng.randf_range(0.8, 5.0)
			bm.size = Vector3(1.6, h, 1.6)
			mi.mesh = bm
			var m := StandardMaterial3D.new()
			m.albedo_color = Color.from_hsv(rng.randf(), rng.randf_range(0.4, 0.9), rng.randf_range(0.35, 1.0))
			mi.material_override = m
			mi.position = Vector3((float(i) - 4.0) * 3.2, h * 0.5, (float(j) - 4.0) * 3.2)
			_scene.add_child(mi)
	var cam := Camera3D.new()
	_scene.add_child(cam)
	cam.position = Vector3(0.0, 12.0, 22.0)
	cam.look_at(Vector3(0.0, 1.5, -2.0))
	cam.current = true

	# 界面层：几档字号的中文 + 数字（界面清晰度截图看它）
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 0
	root.add_child(_ui_layer)
	_ui_root = Control.new()
	_ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_layer.add_child(_ui_root)
	var panel := PanelContainer.new()
	panel.position = Vector2(24.0, 24.0)
	_ui_root.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	for fs: int in [12, 14, 18, 24, 36]:
		var lb := Label.new()
		lb.text = "%d 号字 · 灵力 1234/5678 · 元婴境 · 天雷劫 ABCxyz" % fs
		lb.add_theme_font_size_override("font_size", fs)
		box.add_child(lb)

	# 冲击帧层（照 main.gd._build_postfx：BackBufferCopy 在前，ColorRect 在后，同一个 CanvasLayer）
	var fx_layer := CanvasLayer.new()
	fx_layer.layer = 1
	root.add_child(fx_layer)
	_bbc = BackBufferCopy.new()
	_bbc.copy_mode = BackBufferCopy.COPY_MODE_RECT
	_bbc.visible = false
	fx_layer.add_child(_bbc)
	_warp_mat = ShaderMaterial.new()
	_warp_mat.shader = _warp_new
	_warp_rect = ColorRect.new()
	_warp_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_warp_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_warp_rect.material = _warp_mat
	_warp_rect.visible = false
	fx_layer.add_child(_warp_rect)

	# 漫画帧层（入口脚本都是 CanvasLayer + 整屏 ColorRect）
	var mg_layer := CanvasLayer.new()
	mg_layer.layer = 2
	root.add_child(mg_layer)
	_manga_mat = ShaderMaterial.new()
	_manga_mat.shader = _manga_new
	_manga_rect = ColorRect.new()
	_manga_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_manga_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_manga_rect.material = _manga_mat
	_manga_rect.visible = false
	mg_layer.add_child(_manga_rect)
	_set_manga(1.0, 0.0, 0.7, 0.08)


## 改前算法：在 shader_type 那行后面注入 PF09A_BASELINE 宏，另编一份
func _baseline_variant(sh: Shader) -> Shader:
	var s := Shader.new()
	var code := sh.code
	if not code.contains("shader_type canvas_item;"):
		_notes.append("着色器 %s 找不到 shader_type 行，旧路径没注入宏" % sh.resource_path)
	s.code = code.replace("shader_type canvas_item;", "shader_type canvas_item;\n#define PF09A_BASELINE")
	return s


func _vs() -> Vector2:
	return root.get_visible_rect().size


## 摆冲击帧层：clip = true 走 main.gd 的裁剪（新路径），false 整屏（旧路径）。返回画的面积占整屏的比例
func _set_warp(impact: float, shatter_r: float, c: Vector2, wk: float, wc: Vector2, wr: float, clip: bool) -> float:
	_warp_mat.set_shader_parameter("impact", impact)
	_warp_mat.set_shader_parameter("shatter_r", shatter_r)
	_warp_mat.set_shader_parameter("center", c)
	_warp_mat.set_shader_parameter("tint", Color(0.55, 0.8, 1.0))
	_warp_mat.set_shader_parameter("warp_k", wk if wk > 0.0005 else 0.0)
	_warp_mat.set_shader_parameter("warp_c", wc)
	_warp_mat.set_shader_parameter("warp_r", wr)
	_warp_rect.visible = true
	var vs := _vs()
	var d := Rect2(Vector2.ZERO, vs)
	_bbc.visible = false
	if clip:
		var rr: Array[Rect2] = _main_gd.call("warp_clip_rects", vs, impact, shatter_r, c, wk, wc, wr)
		if not rr.is_empty():
			d = rr[0]
			_bbc.rect = rr[1]
			_bbc.visible = true
	_warp_rect.offset_left = d.position.x
	_warp_rect.offset_top = d.position.y
	_warp_rect.offset_right = d.end.x - vs.x
	_warp_rect.offset_bottom = d.end.y - vs.y
	return d.get_area() / maxf(vs.x * vs.y, 1.0)


func _set_manga(k: float, invert: float, lines: float, bars: float) -> void:
	var vs := _vs()
	_manga_mat.set_shader_parameter("k", k)
	_manga_mat.set_shader_parameter("invert", invert)
	_manga_mat.set_shader_parameter("center", Vector2(0.52, 0.48))
	_manga_mat.set_shader_parameter("lines", lines)
	_manga_mat.set_shader_parameter("tone", 1.0)
	_manga_mat.set_shader_parameter("seed", 3.0)
	_manga_mat.set_shader_parameter("aspect", vs.x / maxf(vs.y, 1.0))
	_manga_mat.set_shader_parameter("bars", bars)
	_manga_mat.set_shader_parameter("hole", 0.2)


# ---------- 1 新旧画面对比 ----------

func _compare() -> Dictionary:
	_warp_rect.visible = false
	_bbc.visible = false
	_manga_rect.visible = false
	var ref := await _grab()
	# 冲击帧：只开 impact（不带 TIME），冲击点偏左，范围按平时打斗（0.95 → 实画 0.4 屏高）
	var c := Vector2(0.38, 0.55)
	_warp_mat.shader = _warp_old
	_set_warp(0.8, 0.95, c, 0.0, c, 0.2, false)
	var a := await _grab()
	_warp_mat.shader = _warp_new
	var area := _set_warp(0.8, 0.95, c, 0.0, c, 0.2, true)
	var b := await _grab()
	_warp_rect.visible = false
	_bbc.visible = false
	var warp_eq := _diff_frac(a, b, 3.0 / 255.0, false)
	var warp_vis := _diff_frac(ref, b, 3.0 / 255.0, false)
	print("PF09A COMPARE warp eq_frac=%.5f vis_frac=%.4f clip_area=%.3f" % [warp_eq, warp_vis, area])
	if warp_eq > 0.001:
		_notes.append("冲击帧裁剪后和整屏画的不一致（%.4f 的像素差 > 3/255）：查 BackBufferCopy 矩形的坐标变换 / 读屏外扩是否够" % warp_eq)
	# 漫画帧：同一组参数，旧着色器 vs 新着色器
	_set_manga(1.0, 0.0, 0.7, 0.08)
	_manga_mat.shader = _manga_old
	_manga_rect.visible = true
	var ma := await _grab()
	_manga_mat.shader = _manga_new
	var mb := await _grab()
	_manga_rect.visible = false
	var flip := _diff_frac(ma, mb, 0.5, true)
	print("PF09A COMPARE manga flip_frac=%.5f" % flip)
	return {"warp_eq": warp_eq, "warp_vis": warp_vis, "manga_flip": flip}


func _grab() -> Image:
	await _frames_n(3)
	await RenderingServer.frame_post_draw
	var tex := root.get_texture()
	var img: Image = tex.get_image() if tex != null else null
	if img == null or img.is_empty():
		_notes.append("没拿到画面（无窗口跑？）")
		return Image.create(4, 4, false, Image.FORMAT_RGBA8)
	img.convert(Image.FORMAT_RGBA8)
	return img


## 两张图隔 3 像素抽样：lum = true 比亮度差，否则比各通道最大差；返回超过阈值的像素占比
func _diff_frac(a: Image, b: Image, th: float, lum: bool) -> float:
	if a.get_size() != b.get_size():
		_notes.append("对比的两张图尺寸不同 %s / %s" % [a.get_size(), b.get_size()])
		return 1.0
	var n := 0
	var bad := 0
	var w := a.get_width()
	var h := a.get_height()
	for y in range(1, h, 3):
		for x in range(1, w, 3):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			var d := 0.0
			if lum:
				d = absf(ca.get_luminance() - cb.get_luminance())
			else:
				d = maxf(maxf(absf(ca.r - cb.r), absf(ca.g - cb.g)), absf(ca.b - cb.b))
			n += 1
			if d > th:
				bad += 1
	return float(bad) / float(maxi(n, 1))


# ---------- 2 计时 ----------

func _bench(phase: String) -> Dictionary:
	var vp := root.get_viewport_rid()
	var gpu := PackedFloat64Array()
	var cpu := PackedFloat64Array()
	var frame := PackedFloat64Array()
	var area_sum := 0.0
	var area_n := 0
	_warp_rect.visible = false
	_bbc.visible = false
	_manga_rect.visible = false
	var t_prev := Time.get_ticks_usec()
	for f in _frames:
		match phase:
			"warp":
				# 连续触发：每 24 帧打一次，冲击从 1 往下掉、扭曲跟着收；冲击点 / 扭曲中心轮换几处
				var t := f % 24
				var hit := int(f / 24.0)
				var c := Vector2(0.38 + 0.12 * float(hit % 3), 0.42 + 0.08 * float(hit % 2))
				var imp := maxf(1.0 - float(t) * 0.08, 0.0)
				var wk := 0.05 * (1.0 - float(t) / 24.0)
				var a := _set_warp(imp, 0.95, c, wk, c + Vector2(0.06, -0.04), 0.25, not _legacy)
				if f >= WARMUP:
					area_sum += a
					area_n += 1
			"manga":
				var inv := float(int(f / 12.0) % 2)
				_set_manga(1.0, inv, 0.7, 0.08)
				_manga_rect.visible = true
		await process_frame
		var t_now := Time.get_ticks_usec()
		if f >= WARMUP:
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
			cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(vp))
			frame.append(float(t_now - t_prev) / 1000.0)
		t_prev = t_now
	_warp_rect.visible = false
	_bbc.visible = false
	_manga_rect.visible = false
	await _frames_n(4)
	var gs := gpu.duplicate()
	gs.sort()
	var res := {"n": gpu.size(), "gpu": _mean(gpu), "gpu_p95": _q(gs, 0.95), "cpu": _mean(cpu), "frame": _mean(frame),
			"clip_area": area_sum / float(maxi(area_n, 1)) if area_n > 0 else 1.0}
	print("PF09A PHASE name=%s frames=%d gpu_ms=%.3f gpu_p50_ms=%.3f gpu_p95_ms=%.3f cpu_ms=%.3f frame_ms=%.2f clip_area=%.3f" % [phase, gpu.size(),
			float(res["gpu"]), _q(gs, 0.5), float(res["gpu_p95"]), float(res["cpu"]), float(res["frame"]), float(res["clip_area"])])
	return res


# ---------- 3 截图 ----------

func _shots() -> void:
	_warp_mat.shader = _warp_old if _legacy else _warp_new
	_manga_mat.shader = _manga_old if _legacy else _manga_new
	var c := Vector2(0.45, 0.5)
	_set_warp(0.7, 0.95, c, 0.04, c + Vector2(0.06, -0.04), 0.25, not _legacy)
	await _shot("warp")
	_warp_rect.visible = false
	_bbc.visible = false
	_set_manga(1.0, 0.0, 0.7, 0.08)
	_manga_rect.visible = true
	await _shot("manga")
	_manga_rect.visible = false
	# 界面清晰度：lite 档新路径模拟网页版设备像素比封顶 2（原 DPR 默认 3）：子视口按 2/DPR 的像素画界面，再拉回整屏
	var sub: SubViewport = null
	var tr: TextureRect = null
	if _lite and not _legacy:
		var k := 2.0 / _dpr
		sub = SubViewport.new()
		sub.transparent_bg = true
		sub.size = Vector2i(maxi(int(float(root.size.x) * k), 1), maxi(int(float(root.size.y) * k), 1))
		sub.size_2d_override = Vector2i(_vs())
		sub.size_2d_override_stretch = true
		sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_ui_layer.add_child(sub)
		_ui_root.reparent(sub, false)
		tr = TextureRect.new()
		tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_SCALE
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		tr.texture = sub.get_texture()
		_ui_layer.add_child(tr)
		_notes.append("ui 截图：子视口 %s 像素画界面、拉回 %s（模拟 DPR %.1f → 2）" % [sub.size, root.size, _dpr])
	await _shot("ui")


func _shot(key: String) -> void:
	var img := await _grab()
	var base := "pf09a_%s_%s" % [_tag, key]
	var ok := img.save_png("%s/%s.png" % [SHOT_DIR, base]) == OK
	var w := 800
	img.resize(w, maxi(int(float(img.get_height()) * float(w) / float(img.get_width())), 1), Image.INTERPOLATE_BILINEAR)
	ok = img.save_jpg("%s/preview/%s.jpg" % [SHOT_DIR, base], 0.85) == OK and ok
	print("PF09A SHOT %s saved=%s" % [base, ok])
	if not ok:
		_notes.append("截图 %s 没存上" % base)


# ---------- 工具 ----------

func _frames_n(n: int) -> void:
	for i in n:
		await process_frame


func _mean(a: PackedFloat64Array) -> float:
	if a.is_empty():
		return 0.0
	var s := 0.0
	for v in a:
		s += v
	return s / float(a.size())


func _q(sorted: PackedFloat64Array, frac: float) -> float:
	if sorted.is_empty():
		return 0.0
	return sorted[clampi(ceili(float(sorted.size()) * frac) - 1, 0, sorted.size() - 1)]
