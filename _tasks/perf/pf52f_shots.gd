extends SceneTree
## PF-52f 截图探针（窗口跑，不能 headless；主控跑）：手机档辉光只留 2–3 级、3D 缩放下限 0.5 → 0.33，改前 / 改后同一进程里各截一组。
## 开机到主城（主城机位）→ 用 city_boot.gd 进涩谷（远 / 中 / 近景、朝太阳、最近一块 LED 大屏）。每个机位依次截：
##   after  = 改后（涩谷环境辉光 2–3 级；3D 缩放 clamp(720 / 窗口高, 0.33, 1)）
##   before = 改前（辉光 2–5 级；3D 缩放 clamp(720 / 窗口高, 0.5, 1)）
##   after2 = 再截一次改后，当噪声底（大屏按 TIME 换图、粒子等两帧之间本来就有的差）
##   glowold =（只在两项都有差时）旧辉光 + 新缩放，用来把总差拆成「辉光」和「缩放」两份
## 两种设置都由探针直接写环境和视口（不靠 --pf52f-baseline），同一进程、相隔几帧，差异只来自这两项；截完还原游戏自己的设置。
## 另核对游戏自己定的值（PF52F LIVE）：手机档不带 --pf52f-baseline 应是 2–3 级 / 0.33 下限，带了应是 2–5 级 / 0.5 下限；桌面档应是 2–5 级、不调缩放。
##
## 用法（在 游戏源码/ 下；网页档 = 兼容渲染器 + --web-tier）：
##   godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 -s res://_tasks/perf/pf52f_shots.gd -- --max-lv --web-tier
##   高 DPR 大屏（缩放下限只在窗口高 > 1440 时起作用）：--resolution 2560x1600 或更高；也可加 --pf52f-win=3840x2160 让探针开机后改窗口
##     （系统可能把窗口压到屏幕大小以内，实际尺寸以 PF52F SETUP 为准）
##   核对开关：再加 --pf52f-baseline 跑一遍（LIVE 应为旧值）；桌面档去掉 --web-tier（LIVE 应为 2–5 级，只截 cur）
##   Forward+ 对照（看辉光分级在支持分级的渲染器上的样子）：去掉 --rendering-method，保留 --web-tier
## 输出：_shots/preview/pf52f_<tag>_<机位>_<before|after>.jpg、pf52f_<tag>_<机位>_diff.jpg（after 与 before 的差 ×8）；
##   tag 默认 web / desktop + 渲染器 + 窗口高，--pf52f-tag= 可改。
## 差异（每对一行 PF52F DIFF）：mean = 逐像素 RGB 平均绝对差（0–255），max = 最大单通道差，over = 任一通道差 > 阈值（--pf52f-thresh=，默认 8）的像素比例；
##   画面超过 1.5 MP 时隔一个像素取一个（stride=2，不模糊）。末行 PF52F RESULT。
## 判定：只判开关核对和截图是否存下来；差异大小由主控对照噪声底判断，不写死门槛。

const MAIN_SCENE := "res://scenes/main.tscn"
const CITY_BOOT := "res://scripts/city/city_boot.gd"
const SHOT_DIR := "res://_shots/preview"
const OLD_TOP := 5            # 改前：涩谷辉光 2–5 级（下标从 0 起，同 city_level_env.gd）
const NEW_TOP := 3            # 改后（手机档）：2–3 级
const OLD_KMIN := 0.5
const NEW_KMIN := 0.33

var _args := OS.get_cmdline_user_args()
var _baseline := _args.has("--pf52f-baseline")
var m: Node
var _camera: Camera3D
var _mobile := false
var _tag := ""
var _thresh := 8
var _forced_scale := false
var _failures := PackedStringArray()
var _rows := PackedStringArray()


func _initialize() -> void:
	_thresh = int(_arg("--pf52f-thresh=", "8"))
	for a: String in _args:
		if a.begins_with("--scale3d="):
			_forced_scale = true
	var ps := load(MAIN_SCENE) as PackedScene
	if ps == null:
		_finish("reason=main_scene")
		return
	m = ps.instantiate()
	root.add_child.call_deferred(m)
	_run.call_deferred()


func _run() -> void:
	await process_frame
	current_scene = m
	if DisplayServer.get_name() == "headless":
		_finish("reason=headless")
		return
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR)) != OK:
		_finish("reason=shot_directory")
		return
	var cam_rig: Node = m.get("cam")
	if cam_rig != null:
		cam_rig.set("capture_mouse", false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# ---- 主城 ----
	var ok := await _wait_until(func() -> bool:
		var h: Variant = m.get("hub")
		var p := m.get("player") as Node
		return h != null and bool((h as Node).get("active")) and p != null and p.process_mode != Node.PROCESS_MODE_DISABLED, 240.0)
	if not ok:
		_finish("reason=hub_timeout")
		return
	_mobile = bool(m.get("_mobile"))
	var win := _arg("--pf52f-win=", "")
	if not win.is_empty() and win.contains("x"):
		DisplayServer.window_set_size(Vector2i(int(win.get_slice("x", 0)), int(win.get_slice("x", 1))))
		await _wait(1.0)
	var h_px := float(root.size.y)
	_tag = _arg("--pf52f-tag=", "%s_%s_%d" % ["web" if _mobile else "desktop",
			"gl" if RenderingServer.get_current_rendering_method() == "gl_compatibility" else "fp", int(h_px)])
	print("PF52F SETUP tag=%s mobile=%s baseline=%s renderer=%s window=%s viewport=%s scale3d_live=%.3f k_old=%.3f k_new=%.3f forced_scale=%s adapter=%s" % [
		_tag, _mobile, _baseline, RenderingServer.get_current_rendering_method(), str(DisplayServer.window_get_size()), str(root.size),
		root.scaling_3d_scale, _k(OLD_KMIN), _k(NEW_KMIN), _forced_scale, RenderingServer.get_video_adapter_name()])
	_check_scale_live()
	await _wait(2.5)
	var hud := m.get("hud") as CanvasItem
	if hud != null:
		hud.visible = false
	var player := m.get("player") as Node
	var player_mode := player.process_mode
	player.process_mode = Node.PROCESS_MODE_DISABLED
	var prev_cam := root.get_camera_3d()
	_camera = Camera3D.new()
	if prev_cam != null:
		_camera.fov = prev_cam.fov
		_camera.near = prev_cam.near
		_camera.far = prev_cam.far
		_camera.cull_mask = prev_cam.cull_mask
	m.add_child(_camera)
	_camera.make_current()
	var hub_views := [
		["hub_overview", Vector3(0.0, 112.0, 176.0), Vector3(0.0, 0.0, -8.0), 56.0],
		["hub_plaza", Vector3(10.0, 12.0, 46.0), Vector3(0.0, 8.0, -10.0), 62.0],
	]
	for v: Array in hub_views:
		await _view(v, null)       # 主城辉光级数本卡不改（引擎默认 1–3 级），只比缩放
	_camera.queue_free()
	_camera = null
	if prev_cam != null:
		prev_cam.make_current()
	player.process_mode = player_mode

	# ---- 涩谷 ----
	var boot := Node.new()
	boot.set_script(load(CITY_BOOT))
	boot.name = "PF52FCityBoot"
	m.add_child(boot)
	ok = await _wait_until(func() -> bool:
		var lv: Variant = m.get("level")
		return lv != null and not bool(m.get("_switching")) and (lv as Node).get("world") != null and bool((lv as Node).get("_load_ready")), 240.0)
	if not ok:
		_finish("reason=city_load_timeout")
		return
	var city := m.get("level") as Node
	var env := city.get("env") as Environment
	_check(env != null, "city_env")
	if env == null:
		_finish("reason=city_env")
		return
	_check_glow_live(env)
	await _wait(3.0)        # 等黑场后的预热、道具显示和远景切换稳定
	if hud != null:
		hud.visible = false
	var cplayer := city.get("player") as Node
	if cplayer != null:
		cplayer.process_mode = Node.PROCESS_MODE_DISABLED
	city.set_physics_process(false)
	var world := city.get("world") as Node
	var debris: Node = null
	if world != null:
		debris = world.get("debris") as Node
	if debris != null:
		debris.process_mode = Node.PROCESS_MODE_DISABLED
	var cur := root.get_camera_3d()
	_camera = Camera3D.new()
	if cur != null:
		_camera.fov = cur.fov
		_camera.near = cur.near
		_camera.far = cur.far
		_camera.cull_mask = cur.cull_mask
	city.add_child(_camera)
	_camera.make_current()
	var street_y := float(city.call("ground", 22.0, 26.0)) + 2.5
	var views := [
		["city_far", Vector3(-160.0, 200.0, 260.0), Vector3(20.0, 12.0, -40.0), 0.0],      # 同 pf52c / pf52d 三机位
		["city_mid", Vector3(150.0, 55.0, 170.0), Vector3(-60.0, 18.0, -40.0), 0.0],
		["city_near", Vector3(22.0, street_y, 26.0), Vector3(-14.0, street_y + 4.0, -34.0), 0.0],
	]
	var sun := city.get("sun") as DirectionalLight3D
	if sun != null:
		# 朝太阳看（太阳光晕主要靠辉光）：平行光沿自身 -Z 照，指向太阳 = +Z
		var to_sun := sun.global_transform.basis.z.normalized()
		var eye := Vector3(22.0, street_y + 1.0, 26.0)
		views.append(["city_sun", eye, eye + to_sun * 200.0, 0.0])
	var screen := _screen_view(world)
	if screen.is_empty():
		_check(false, "screen_board")
	else:
		views.append(screen)
	for v: Array in views:
		await _view(v, env)
	_finish("mode=%s %s" % [_tag, " ".join(_rows)])


## 一个机位：after / before / after2（/ glowold）。env 为空 = 不比辉光（主城）
func _view(v: Array, env: Environment) -> void:
	var key: String = v[0]
	_camera.look_at_from_position(v[1], v[2])
	if float(v[3]) > 0.0:
		_camera.fov = float(v[3])
	var live_scale := root.scaling_3d_scale
	var live_levels := PackedFloat32Array()
	if env != null:
		for i in 7:
			live_levels.append(env.get_glow_level(i))
	await _wait(1.5)
	if not _mobile:
		# 桌面档本卡不改：只截当前画面，看开关没误伤
		var img0 := await _shot()
		_save(img0, key, "cur")
		return
	var k_old := _k(OLD_KMIN)
	var k_new := _k(NEW_KMIN)
	var scale_differs := not _forced_scale and not is_equal_approx(k_old, k_new)
	var glow_differs := env != null
	await _apply(env, NEW_TOP, k_new if not _forced_scale else live_scale)
	var after := await _shot()
	await _apply(env, OLD_TOP, k_old if not _forced_scale else live_scale)
	var before := await _shot()
	await _apply(env, NEW_TOP, k_new if not _forced_scale else live_scale)
	var after2 := await _shot()
	var mixed: Image = null
	if glow_differs and scale_differs:
		await _apply(env, OLD_TOP, k_new)
		mixed = await _shot()
	# 还原游戏自己的设置
	root.scaling_3d_scale = live_scale
	if env != null:
		for i in 7:
			env.set_glow_level(i, live_levels[i])
	_save(after, key, "after")
	_save(before, key, "before")
	print("PF52F VIEW %s glow_pair=%s scale_pair=%s k_old=%.3f k_new=%.3f" % [key, glow_differs, scale_differs, k_old, k_new])
	_diff(after, before, key, "total", true)
	_diff(after, after2, key, "noise", false)
	if mixed != null:
		_diff(after, mixed, key, "glow", false)
		_diff(mixed, before, key, "scale", false)


func _apply(env: Environment, top: int, k: float) -> void:
	if env != null:
		for i in 7:
			env.set_glow_level(i, 1.0 if i >= 2 and i <= top else 0.0)
	root.scaling_3d_scale = k
	for _i in 3:
		await process_frame


## 3D 缩放：同 main.gd 的 _fit_3d_scale
func _k(k_min: float) -> float:
	return clampf(720.0 / maxf(float(root.size.y), 1.0), k_min, 1.0)


## 核对游戏自己定的缩放：手机档应是新下限（--pf52f-baseline 为旧下限）；--scale3d= 覆盖时不核对
func _check_scale_live() -> void:
	if not _mobile or _forced_scale:
		print("PF52F LIVE scale skipped (mobile=%s forced=%s) scale3d=%.3f" % [_mobile, _forced_scale, root.scaling_3d_scale])
		return
	var want := _k(OLD_KMIN if _baseline else NEW_KMIN)
	var ok := absf(root.scaling_3d_scale - want) < 0.001
	_check(ok, "live_scale")
	print("PF52F LIVE scale3d=%.3f want=%.3f ok=%s" % [root.scaling_3d_scale, want, ok])


## 核对涩谷环境的辉光级数：手机档 2–3（baseline 2–5），桌面档 2–5
func _check_glow_live(env: Environment) -> void:
	var top := NEW_TOP if _mobile and not _baseline else OLD_TOP
	var lv := PackedStringArray()
	var ok := true
	for i in 7:
		var g := env.get_glow_level(i)
		lv.append("%.1f" % g)
		var want := 1.0 if i >= 2 and i <= top else 0.0
		if not is_equal_approx(g, want):
			ok = false
	_check(ok, "live_glow_levels")
	print("PF52F LIVE glow_enabled=%s levels=[%s] want_top=%d ok=%s" % [env.glow_enabled, ",".join(lv), top, ok])


## 离出生点最近的一块 LED 大屏（招牌种类 0，自发光最强），镜头沿它的朝向退开、正对着拍
func _screen_view(world: Node) -> Array:
	var props: Node = null
	if world != null:
		props = world.get("props") as Node
	if props == null:
		return []
	var info: Array = props.get("_board_info")
	var best: Array = []
	var best_d := INF
	for e: Array in info:
		var c: Color = e[2]
		if int(c.g + 0.5) != 0 or not bool(e[3]):
			continue
		var t: Transform3D = e[1]
		var d := Vector2(t.origin.x, t.origin.z).length()
		if d < best_d:
			best_d = d
			best = e
	if best.is_empty():
		return []
	var bt: Transform3D = best[1]
	var nrm := bt.basis.z.normalized()
	var size := maxf(bt.basis.x.length(), bt.basis.y.length())
	var eye := bt.origin + nrm * (size * 1.6 + 8.0) + Vector3(0.0, 1.0, 0.0)
	print("PF52F SCREEN at=%s size=%.1f dist_from_origin=%.0f" % [str(bt.origin), size, best_d])
	return ["city_screen", eye, bt.origin, 0.0]


func _shot() -> Image:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img != null:
		img.convert(Image.FORMAT_RGBA8)
	return img


func _save(img: Image, key: String, variant: String) -> void:
	if img == null:
		_check(false, "shot_%s_%s" % [key, variant])
		return
	var out := img.duplicate() as Image
	if out.get_width() > 1600:
		out.resize(1600, int(1600.0 * out.get_height() / out.get_width()), Image.INTERPOLATE_BILINEAR)
	var path := "%s/pf52f_%s_%s_%s.jpg" % [SHOT_DIR, _tag, key, variant]
	var ok := out.save_jpg(path, 0.9) == OK
	_check(ok, "save_%s_%s" % [key, variant])
	print("PF52F SHOT %s saved=%s size=%s" % [path, ok, str(img.get_size())])


## 逐像素比：mean / max / over（见文件头）；save_img 时另存一张 ×8 的差异图
func _diff(a_img: Image, b_img: Image, key: String, pair: String, save_img: bool) -> void:
	if a_img == null or b_img == null or a_img.get_size() != b_img.get_size():
		print("PF52F DIFF %s %s invalid" % [key, pair])
		_check(false, "diff_%s_%s" % [key, pair])
		return
	var a := a_img.get_data()
	var b := b_img.get_data()
	var w := a_img.get_width()
	var h := a_img.get_height()
	var stride := 2 if w * h > 1_500_000 else 1
	var dw := (w + stride - 1) / stride
	var dh := (h + stride - 1) / stride
	var dimg := PackedByteArray()
	if save_img:
		dimg.resize(dw * dh * 3)
	var total := 0
	var max_d := 0
	var over := 0
	var n := 0
	for y in range(0, h, stride):
		var row := y * w
		var drow := (y / stride) * dw
		for x in range(0, w, stride):
			var o := (row + x) * 4
			var dr := absi(int(a[o]) - int(b[o]))
			var dg := absi(int(a[o + 1]) - int(b[o + 1]))
			var db := absi(int(a[o + 2]) - int(b[o + 2]))
			total += dr + dg + db
			var mx := maxi(dr, maxi(dg, db))
			if mx > max_d:
				max_d = mx
			if mx > _thresh:
				over += 1
			n += 1
			if save_img:
				var q := (drow + x / stride) * 3
				var vv := mini(mx * 8, 255)
				dimg[q] = vv
				dimg[q + 1] = vv
				dimg[q + 2] = vv
	var mean := float(total) / float(maxi(n * 3, 1))
	var over_pct := 100.0 * float(over) / float(maxi(n, 1))
	print("PF52F DIFF %s %s mean=%.4f max=%d over%d=%.4f%% stride=%d" % [key, pair, mean, max_d, _thresh, over_pct, stride])
	_rows.append("%s/%s:mean=%.4f,max=%d,over=%.4f%%" % [key, pair, mean, max_d, over_pct])
	if save_img:
		var di := Image.create_from_data(dw, dh, false, Image.FORMAT_RGB8, dimg)
		if di.get_width() > 1600:
			di.resize(1600, int(1600.0 * di.get_height() / di.get_width()), Image.INTERPOLATE_BILINEAR)
		di.save_jpg("%s/pf52f_%s_%s_diff.jpg" % [SHOT_DIR, _tag, key], 0.85)


func _wait(sec: float) -> void:
	await create_timer(sec, true, false, true).timeout


func _wait_until(cond: Callable, sec: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		if bool(cond.call()):
			return true
		await process_frame
	return bool(cond.call())


func _arg(prefix: String, fallback: String) -> String:
	for a: String in _args:
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return fallback


func _check(ok: bool, name: String) -> void:
	if not ok:
		_failures.append(name)


func _finish(note: String) -> void:
	var ok := _failures.is_empty() and not note.begins_with("reason=")
	print("PF52F RESULT pass=%s %s failures=%s" % [ok, note, ",".join(_failures)])
	quit(0 if ok else 1)
