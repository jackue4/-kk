extends SceneTree
## PF-84 渲染目标与画布探针：主城（和可选的涩谷）里每个渲染目标的尺寸、格式、估算显存，以及几处改动前后的引擎贴图显存实测差值。
## 窗口运行（在 游戏源码/ 下；headless 没有显存读数，直接退出）：
##   新路径：godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 -s res://_tasks/perf/pf84_render_targets.gd -- --web-tier --max-lv
##   旧路径：同上再加 --pf84-baseline
##   低内存档：同上再加 --low-mem（阴影图集 1024）
## 可选：--pf84-city（最后进一次涩谷列渲染目标，再回城）· --pf84-no-jump（不量隧道视口）· --pf84-no-shots（不截图）
##       · --pf84-canvas=1468x566（估算表用的目标画布，默认 iPhone 14 Pro 横屏 DPR 2 封顶后的画布）
## 输出：
##   PF84 SETUP / PF84 READ（引擎读数）/ PF84 RT（逐个渲染目标：尺寸、格式、估算）
##   / PF84 DIFF（截图对照）/ PF84 EST（目标画布下的估算表）/ PF84 HUBLEFT（进涩谷后主城残留）/ 末行 PF84 RESULT
## 截图：_shots/preview/pf84_<模式>_<机位>.jpg（阴影：当前图集 / 1024）
## 读数口径：
##   · 引擎「贴图显存」（Performance RENDER_TEXTURE_MEM_USED）包含渲染目标、3D 内部缓冲、辉光链、读屏缓冲（GLES3 都走 texture_allocated_data），
##     不含平行光阴影图集（GLES3 建图集时不记账）和浏览器画布自己的默认帧缓冲 —— 这两项只能估算，行里标 est
##   · est 按 4.7.2 兼容渲染器源码的格式算：渲染目标颜色 RGB10_A2 / RGBA8 4 字节（use_hdr_2d 时 RGBA16F 8 字节）+ 深度 D24S8 4 字节；
##     3D 内部缓冲（有辉光 / 调色 / 3D 缩放时才建）颜色 + 深度各 4 字节；辉光链 4 级（1/2…1/16）；2D 读屏缓冲带 mip（约 4/3）；阴影图 16 位
## 自检代码只放 _tasks/，不进导出包。

const MAIN_SCENE := "res://scenes/main.tscn"
const MB := 1048576.0
const WATCHDOG_S := 600.0
const SHOT_DIR := "res://_shots/preview"
const OVERVIEW := [Vector3(0.0, 88.0, 132.0), Vector3(0.0, 0.0, -6.0), 52.0]
const SQUARE := [Vector3(0.0, 13.0, 32.0), Vector3(0.0, 1.0, -8.0), 62.0]

var _args := OS.get_cmdline_user_args()
var m: Node = null
var _mode := ""
var _notes: Array = []
var _done_flag := false
var _pass := true
var _fails: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _arg(prefix: String, def: String) -> String:
	for a: String in _args:
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return def


func _check(ok: bool, what: String) -> void:
	if not ok:
		_pass = false
		_fails.append(what)


func _run() -> void:
	create_timer(WATCHDOG_S, true, false, true).timeout.connect(func() -> void: _done("reason=watchdog"))
	if DisplayServer.get_name() == "headless":
		_done("reason=headless（要窗口跑：显存读数在 headless 下是 0）")
		return
	if change_scene_to_file(MAIN_SCENE) != OK:
		_done("reason=scene")
		return
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 300_000:
		await process_frame
		m = current_scene
		if m == null or not is_instance_valid(m) or m.get("hub") == null:
			continue
		var fade: Variant = (m.get("level_ui") as Node).get("_fade") if m.get("level_ui") != null else null
		var player: Node = m.get("player")
		if not bool(m.get("_switching")) and m.get("level") == null and player != null and player.process_mode == Node.PROCESS_MODE_INHERIT \
				and fade is ColorRect and (fade as ColorRect).color.a < 0.02:
			break
	if m == null or m.get("hub") == null:
		_done("reason=no_hub（主城没开：别带会走老大厅的自检参数）")
		return
	var hub: Node = m.get("hub")
	var cam: Node = m.get("cam")
	if cam != null:
		cam.set("capture_mouse", false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var base := _args.has("--pf84-baseline")
	var wgd := load("res://scripts/warmup.gd") as GDScript
	var low := wgd != null and bool(wgd.get("low_mem"))
	_mode = ("base" if base else ("low" if low else "new")) + ("_web" if _args.has("--web-tier") or _args.has("--touch") else "_desk")
	var dpr := "n/a（非网页）"
	if OS.has_feature("web"):
		dpr = str(JavaScriptBridge.eval("(function(){try{return window.devicePixelRatio+'/cap='+window.__dprCap;}catch(e){return '?';}})()", true))
	print("PF84 SETUP mode=%s low_mem=%s renderer=%s window=%s root_vp=%s scale3d=%.3f scaling_mode=%d msaa=%d shadow_atlas=%s dpr_cap_meta=%s dpr=%s boot_s=%.1f" % [
		_mode, str(low), RenderingServer.get_current_rendering_method(), str(root.size), str(root.get_visible_rect().size),
		root.scaling_3d_scale, root.scaling_3d_mode, root.msaa_3d, str(m.get_meta("pf84_shadow_atlas", "未设（非手机档：项目设置值）")),
		str(m.get_meta("pf84_dpr_cap", "-")), dpr, float(Time.get_ticks_msec() - t0) / 1000.0])
	# ---- A 出生点 ----
	_to_spawn()
	await _settle(3.0)
	var a := _read("A 主城出生点")
	_list_rts("A")

	var shots := not _args.has("--pf84-no-shots")

	# ---- S 阴影图集对照截图（当前尺寸 vs 1024） ----
	var cur_atlas := int(m.get_meta("pf84_shadow_atlas", int(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size", 4096))))
	if shots and cur_atlas != 1024:
		for v: Array in [["overview", OVERVIEW], ["square", SQUARE]]:
			_view(cam, v[1])
			await _settle(1.0)
			var s_cur := await _shot()
			_save(s_cur, "%s_s%d" % [v[0], cur_atlas])
			RenderingServer.directional_shadow_atlas_set_size(1024, true)
			await _frames(4)
			var s_lo := await _shot()
			_save(s_lo, "%s_s1024" % v[0])
			_diff(s_cur, s_lo, "%s_shadow_%d_vs_1024" % [v[0], cur_atlas])
			RenderingServer.directional_shadow_atlas_set_size(cur_atlas, true)
			await _frames(4)
			var s_cur2 := await _shot()
			_diff(s_cur, s_cur2, "%s_noise" % v[0])
	elif shots:
		_view(cam, OVERVIEW)
		await _settle(1.0)
		_save(await _shot(), "overview_s%d" % cur_atlas)

	if cam != null:
		cam.set("cine_k", 0.0)
	_to_spawn()
	await _settle(1.0)

	# ---- B 引擎按需建、建了不放的 3D 读屏缓冲（量：拨一下 3D 缩放让场景缓冲重建，再读差值；画面不变，读完还原） ----
	var b0 := _read("B0 拨缩放前")
	var k0 := root.scaling_3d_scale
	root.scaling_3d_scale = k0 * 0.97 if k0 > 0.3 else k0 + 0.03
	await _frames(3)
	root.scaling_3d_scale = k0
	await _frames(4)
	var b1 := _read("B1 场景缓冲重建后")
	_notes.append("scene_buffers_rebuilt_tex=%+.2f" % _d(b1, b0, "tex_mb"))
	print("PF84 NOTE B 段差值 = 场景缓冲重建前后贴图显存差：负值多半是开机预热里读屏类 3D 着色器（space_wave / qi_bubble 等）建的 3D 读屏缓冲，按需建、建了不放")

	# ---- J 空间跳跃的隧道视口 ----
	var j: Node = m.get_node_or_null("SpaceJump")
	if j != null and not _args.has("--pf84-no-jump") and j.has_method("_show_tunnel_view"):
		var sub0: Variant = j.get("_sub")
		var j0 := _read("J0 隧道视口（平时）")
		print("PF84 RT J0 SpaceJump/_sub %s" % (_vp_desc(sub0 as SubViewport) if sub0 is SubViewport else "无（按需建，平时不存在）"))
		if not base:
			_check(not (sub0 is SubViewport), "tunnel_vp_absent_idle")
		j.call("_show_tunnel_view", true)
		await _frames(5)
		var j1 := _read("J1 隧道视口开着")
		var sub1: Variant = j.get("_sub")
		if sub1 is SubViewport:
			print("PF84 RT J1 SpaceJump/_sub %s %s" % [_vp_desc(sub1 as SubViewport), _vp_est(sub1 as SubViewport)])
		j.call("_show_tunnel_view", false)
		await _frames(5)
		var j2 := _read("J2 隧道视口关掉")
		var sub2: Variant = j.get("_sub")
		print("PF84 RT J2 SpaceJump/_sub %s" % (_vp_desc(sub2 as SubViewport) if sub2 is SubViewport else "无（已释放）"))
		if not base:
			_check(not (sub2 is SubViewport), "tunnel_vp_freed")
		_notes.append("tunnel_on_tex=%+.2f tunnel_off_tex=%+.2f" % [_d(j1, j0, "tex_mb"), _d(j2, j0, "tex_mb")])

	# ---- C 涩谷（可选） ----
	if _args.has("--pf84-city"):
		(m.get("level_ui") as Node).set("mode", "solo")
		var td := Time.get_ticks_msec()
		m.call("_enter_level", "city")
		var ok := false
		while Time.get_ticks_msec() - td < 300_000:
			await process_frame
			var lv: Variant = m.get("level")
			if lv != null and is_instance_valid(lv) and not bool(m.get("_switching")):
				ok = true
				break
		if ok:
			await _settle(6.0)
			var c := _read("C 涩谷内")
			_list_rts("C")
			print("PF84 HUBLEFT 涩谷内 %s" % _hub_left())
			_notes.append("city_tex=%.1f city_buf=%.1f" % [c["tex_mb"], c["buf_mb"]])
			await m.call("_return_to_hall")
			_to_spawn()
			await _settle(4.0)
			_read("C 涩谷→回城")
			print("PF84 HUBLEFT 回城 %s" % _hub_left())
		else:
			_check(false, "enter_city")

	# ---- 估算表 ----
	var cv := _arg("--pf84-canvas=", "1468x566").split("x")
	var cw := int(cv[0]) if cv.size() == 2 else 1468
	var ch := int(cv[1]) if cv.size() == 2 else 566
	var est_main := _est_table("target_dpr2", cw, ch, cur_atlas)
	var est_dpr3 := _est_table("target_dpr3", int(round(cw * 1.5)), int(round(ch * 1.5)), cur_atlas)
	_est_table("this_window", root.size.x, root.size.y, cur_atlas)

	_done("pass=%s mode=%s low_mem=%s shadow_atlas=%d a_tex=%.2f a_buf=%.2f a_static=%.1f est_total_dpr2_mb=%.1f est_total_dpr3_mb=%.1f %s%s" % [
		str(_pass), _mode, str(low), cur_atlas, a["tex_mb"], a["buf_mb"], a["static_mb"], est_main, est_dpr3,
		" ".join(PackedStringArray(_notes)), (" fails=" + ",".join(PackedStringArray(_fails))) if not _fails.is_empty() else ""])


# ---------------------------------------------------------------- 渲染目标清单

## 场景树里所有 Viewport（含根窗口）：尺寸、更新模式、3D、MSAA、HDR、缩放，估算显存
func _list_rts(tag: String) -> void:
	var vps: Array = []
	_collect_vps(root, vps)
	var total := 0.0
	for v: Viewport in vps:
		var est := _vp_est_mb(v)
		total += est
		print("PF84 RT %s %s %s %s" % [tag, str(v.get_path()).right(70), _vp_desc(v), _vp_est(v)])
	print("PF84 RT %s total_viewports=%d est_sum_mb=%.2f（不含阴影图集、浏览器默认帧缓冲、2D 读屏缓冲）" % [tag, vps.size(), total])


func _collect_vps(n: Node, out: Array) -> void:
	if n is Viewport:
		out.append(n)
	for c in n.get_children():
		_collect_vps(c, out)


func _vp_size(v: Viewport) -> Vector2i:
	if v is SubViewport:
		return (v as SubViewport).size
	if v is Window:
		return (v as Window).size
	return Vector2i(v.get_visible_rect().size)


func _vp_desc(v: Viewport) -> String:
	if v == null:
		return "无"
	var s := _vp_size(v)
	var upd := (v as SubViewport).render_target_update_mode if v is SubViewport else -1
	return "%dx%d upd=%d 3d=%s own_world=%s transparent=%s hdr=%s msaa=%d scale3d=%.2f post=%s" % [s.x, s.y, upd, str(not v.disable_3d),
		str(v.own_world_3d), str(v.transparent_bg), str(v.use_hdr_2d), v.msaa_3d, v.scaling_3d_scale, str(_env_post(v))]


## 这个视口的 3D 环境要不要后处理（辉光 / 调色 / SSAO）：要的话兼容渲染器另建 3D 内部缓冲
func _env_post(v: Viewport) -> bool:
	if v.disable_3d:
		return false
	var env: Environment = null
	var c := v.get_camera_3d()
	if c != null and c.environment != null:
		env = c.environment
	var w := v.find_world_3d()
	if env == null and w != null:
		env = w.environment
	return env != null and (env.glow_enabled or env.adjustment_enabled or env.ssao_enabled)


func _env_glow(v: Viewport) -> bool:
	if v.disable_3d:
		return false
	var c := v.get_camera_3d()
	var env: Environment = c.environment if c != null and c.environment != null else null
	var w := v.find_world_3d()
	if env == null and w != null:
		env = w.environment
	return env != null and env.glow_enabled


func _vp_est_mb(v: Viewport) -> float:
	var d := _vp_est_parts(v)
	return float(d["rt"]) + float(d["msaa"]) + float(d["internal"]) + float(d["glow"])


func _vp_est(v: Viewport) -> String:
	var d := _vp_est_parts(v)
	return "est_rt=%.2f est_msaa=%.2f est_3d_internal=%.2f est_glow=%.2f est_mb=%.2f" % [d["rt"], d["msaa"], d["internal"], d["glow"], _vp_est_mb(v)]


func _vp_est_parts(v: Viewport) -> Dictionary:
	var s := _vp_size(v)
	var px := float(s.x) * float(s.y)
	var col := 8.0 if v.use_hdr_2d else 4.0
	var d := {"rt": px * (col + 4.0) / MB, "msaa": 0.0, "internal": 0.0, "glow": 0.0}
	if v.disable_3d or v.get_camera_3d() == null:
		return d
	var samples: int = [1, 2, 4, 8][clampi(v.msaa_3d, 0, 3)]
	var k := v.scaling_3d_scale
	var isz := Vector2i(maxi(int(round(s.x * k)), 1), maxi(int(round(s.y * k)), 1))
	var ipx := float(isz.x) * float(isz.y)
	if samples > 1:
		d["msaa"] = ipx * float(samples) * (col + 4.0) / MB
	if absf(k - 1.0) > 0.001 or _env_post(v):
		d["internal"] = ipx * (col + 4.0) / MB
	if _env_glow(v):
		d["glow"] = _glow_px(isz) * col / MB
	return d


## 兼容渲染器辉光链：4 级，每级长宽减半（最小 4）
static func _glow_px(isz: Vector2i) -> float:
	var sz := isz
	var t := 0.0
	for i in 4:
		sz = Vector2i(maxi(sz.x >> 1, 4), maxi(sz.y >> 1, 4))
		t += float(sz.x) * float(sz.y)
	return t


## 目标画布下的估算表（不读引擎，按源码格式算），返回合计 MB
func _est_table(tag: String, w: int, h: int, atlas: int) -> float:
	var px := float(w) * float(h)
	var k := clampf(720.0 / maxf(float(h), 1.0), 0.33, 1.0)
	var isz := Vector2i(int(round(w * k)), int(round(h * k)))
	var ipx := float(isz.x) * float(isz.y)
	var rows := [
		["主视口渲染目标（颜色 RGB10_A2 + 深度 D24S8）", px * 8.0],
		["主视口 3D 内部缓冲（有辉光 / 调色就建；颜色 + 深度）", ipx * 8.0],
		["主视口辉光链 4 级", _glow_px(isz) * 4.0],
		["主视口 2D 读屏缓冲（冲击帧 / 漫画帧 / 背景虚化等读屏 2D 效果第一次用时建，带 mip，建了不放）", px * 4.0 * 4.0 / 3.0],
		["主视口 3D 读屏缓冲（空间波动等读屏 3D 着色器第一次画时建，颜色 + 深度，建了不放）", ipx * 8.0],
		["浏览器画布默认帧缓冲（RGBA8 + 深度，外加合成用的显示缓冲一份；引擎建上下文时默认带深度）", px * 12.0],
		["平行光阴影图集 %d²（16 位）" % atlas, float(atlas) * float(atlas) * 2.0],
		["空间跳跃隧道视口（只在隧道里；整屏渲染目标 + 3D 内部缓冲 + 辉光链）", px * 8.0 + ipx * 8.0 + _glow_px(isz) * 4.0],
		["左上角头像小视口 192²（MSAA 4×，常驻）", 192.0 * 192.0 * 8.0 * 5.0],
	]
	var total := 0.0
	print("PF84 EST %s canvas=%dx%d 3d=%dx%d(k=%.2f)" % [tag, w, h, isz.x, isz.y, k])
	for r: Array in rows:
		total += float(r[1])
		print("PF84 EST %s %7.2f MB  %s" % [tag, float(r[1]) / MB, r[0]])
	print("PF84 EST %s total=%.1f MB（估算上限：隧道视口只在跳跃时有；读屏缓冲要用过才有）" % [tag, total / MB])
	return total / MB


# ---------------------------------------------------------------- 工具

func _view(cam: Node, v: Array) -> void:
	if cam == null:
		return
	var eye: Vector3 = v[0]
	var at: Vector3 = v[1]
	cam.set("cine_xf", Transform3D(Basis.looking_at(at - eye, Vector3.UP), eye))
	cam.set("cine_fov", float(v[2]))
	cam.set("cine_k", 1.0)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _settle(sec: float) -> void:
	await create_timer(sec, true, false, true).timeout
	await process_frame
	await process_frame


func _read(tag: String) -> Dictionary:
	var d := {
		"tag": tag,
		"static_mb": float(OS.get_static_memory_usage()) / MB,
		"tex_mb": Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / MB,
		"buf_mb": Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / MB,
		"vid_mb": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / MB,
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
	}
	print("PF84 READ %-18s static %7.1f MB | tex %7.2f MB | buf %6.2f MB | video %7.2f MB | node %6d" % [tag, d["static_mb"], d["tex_mb"], d["buf_mb"], d["vid_mb"], d["nodes"]])
	return d


func _d(x: Dictionary, y: Dictionary, k: String) -> float:
	return float(x[k]) - float(y[k])


func _to_spawn() -> void:
	var hub: Node = m.get("hub")
	var player: Node3D = m.get("player")
	if hub == null or player == null or not bool(hub.get("active")):
		return
	# 多人出生点有随机偏移，对比要按学院烘焙的迎宾台中心和开场相机复位。
	var campus: Node = hub.get("campus")
	var spawn: Array = (campus.get("data") as Dictionary)["spawn"]
	var p := Vector3(float(spawn[0]), float(spawn[1]) + 0.1, float(spawn[2]))
	var rig := m.get("cam") as CameraRig
	if rig != null:
		rig.snap(0.0, CameraRig.PITCH_DEFAULT, CameraRig.ZOOM_DEFAULT)
	player.global_position = p
	player.set("velocity", Vector3.ZERO)


func _hub_left() -> String:
	var parts: PackedStringArray = []
	var j: Node = m.get_node_or_null("SpaceJump")
	var sub: Variant = j.get("_sub") if j != null else null
	parts.append("SpaceJump=%s" % (("%dx%d" % [(sub as SubViewport).size.x, (sub as SubViewport).size.y]) if sub is SubViewport else "无"))
	return " ".join(parts)


func _shot() -> Image:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img != null:
		img.convert(Image.FORMAT_RGBA8)
	return img


func _save(img: Image, key: String) -> void:
	if img == null:
		_check(false, "shot_" + key)
		return
	var out := img.duplicate() as Image
	if out.get_width() > 1600:
		out.resize(1600, int(1600.0 * out.get_height() / out.get_width()), Image.INTERPOLATE_BILINEAR)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR))
	var path := "%s/pf84_%s_%s.jpg" % [SHOT_DIR, _mode, key]
	var ok := out.save_jpg(path, 0.9) == OK
	print("PF84 SHOT %s saved=%s" % [path, str(ok)])


## 逐像素比（隔 2 像素取样）：平均差（0–255）、差 > 8 的像素占比
func _diff(a_img: Image, b_img: Image, key: String) -> void:
	if a_img == null or b_img == null or a_img.get_size() != b_img.get_size():
		print("PF84 DIFF %s invalid" % key)
		return
	var sum := 0.0
	var over := 0
	var n := 0
	for y in range(0, a_img.get_height(), 2):
		for x in range(0, a_img.get_width(), 2):
			var ca := a_img.get_pixel(x, y)
			var cb := b_img.get_pixel(x, y)
			var dd := (absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b)) / 3.0 * 255.0
			sum += dd
			if dd > 8.0:
				over += 1
			n += 1
	print("PF84 DIFF %s mean=%.2f over8=%.4f" % [key, sum / maxf(float(n), 1.0), float(over) / maxf(float(n), 1.0)])


func _done(msg: String) -> void:
	if _done_flag:
		return
	_done_flag = true
	if m != null and is_instance_valid(m):
		var cam: Node = m.get("cam")
		if cam != null:
			cam.set("cine_k", 0.0)
	print("PF84 RESULT " + msg)
	# 让批跑能区分测量失败和真正通过。
	quit(0 if _pass and msg.begins_with("pass=") else 1)
