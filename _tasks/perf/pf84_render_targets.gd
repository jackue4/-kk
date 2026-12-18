extends SceneTree
## PF-84 渲染目标与画布探针：主城（和可选的涩谷）里每个渲染目标的尺寸、格式、估算显存，以及几处改动前后的引擎贴图显存实测差值。
## 窗口运行（在 游戏源码/ 下；headless 没有显存读数，直接退出）：
##   新路径：godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 -s res://_tasks/perf/pf84_render_targets.gd -- --web-tier --max-lv
##   旧路径：同上再加 --pf84-baseline
##   低内存档：同上再加 --low-mem（透视门静态、阴影图集 1024）
## 可选：--pf84-city（最后进一次涩谷列渲染目标，再回城）· --pf84-no-jump（不量隧道视口）· --pf84-no-shots（不截图）
##       · --pf84-canvas=1468x566（估算表用的目标画布，默认 iPhone 14 Pro 横屏 DPR 2 封顶后的画布）
## 输出：
##   PF84 SETUP / PF84 READ（引擎读数）/ PF84 RT（逐个渲染目标：尺寸、格式、估算）/ PF84 PORTAL（门里副本）/ PF84 TIME（门多画一遍的耗时）
##   / PF84 DIFF（截图对照）/ PF84 EST（目标画布下的估算表）/ PF84 HUBLEFT（进涩谷后主城残留）/ 末行 PF84 RESULT
## 截图：_shots/preview/pf84_<模式>_<机位>.jpg（门：实时 / 静态门面预览；阴影：当前图集 / 1024）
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
const GATE_NEAR := [Vector3(36.0, 5.5, 16.5), Vector3(58.0, 3.6, 16.0), 62.0]      # 同 hub_hall.farm_selftest 的 gate_near
const GATE_FAR := [Vector3(6.0, 11.0, 34.0), Vector3(58.0, 4.0, 16.0), 62.0]
const OVERVIEW := [Vector3(0.0, 88.0, 132.0), Vector3(0.0, 0.0, -6.0), 52.0]
const AWAY := [Vector3(0.0, 8.0, 30.0), Vector3(-60.0, 5.0, 30.0), 62.0]          # 背对农场门（门在 +X）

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
	var pt: Node = hub.get("_portal_town")
	var pf: Node = hub.get("_portal_farm")
	var live := pt != null and pt.get_node_or_null("PortalView") != null
	_mode = ("base" if base else ("low" if low else "new")) + ("_web" if _args.has("--web-tier") or _args.has("--touch") else "_desk")
	var dpr := "n/a（非网页）"
	if OS.has_feature("web"):
		dpr = str(JavaScriptBridge.eval("(function(){try{return window.devicePixelRatio+'/cap='+window.__dprCap;}catch(e){return '?';}})()", true))
	print("PF84 SETUP mode=%s low_mem=%s renderer=%s window=%s root_vp=%s scale3d=%.3f scaling_mode=%d msaa=%d shadow_atlas=%s dpr_cap_meta=%s dpr=%s portal=%s boot_s=%.1f" % [
		_mode, str(low), RenderingServer.get_current_rendering_method(), str(root.size), str(root.get_visible_rect().size),
		root.scaling_3d_scale, root.scaling_3d_mode, root.msaa_3d, str(m.get_meta("pf84_shadow_atlas", "未设（非手机档：项目设置值）")),
		str(m.get_meta("pf84_dpr_cap", "-")), dpr, "live" if live else "static", float(Time.get_ticks_msec() - t0) / 1000.0])
	var expect_live := not (low and not base)
	_check(live == expect_live, "portal_mode")

	# ---- A 出生点 ----
	_to_spawn()
	await _settle(3.0)
	var a := _read("A 主城出生点")
	_list_rts("A")
	var farm: Node = hub.get("farm")
	_portal_info(pt, "town", farm.get("root") as Node if farm != null else null)
	_portal_info(pf, "farm", hub.get("_root") as Node)

	# ---- G 门前（门在画面里、近） ----
	_view(cam, GATE_NEAR)
	await _settle(1.5)
	var g := _read("G 农场门前")
	_list_rts("G")
	_notes.append("gate_vs_spawn_tex=%+.2f" % _d(g, a, "tex_mb"))
	var shots := not _args.has("--pf84-no-shots")
	if shots:
		var img_live := await _shot()
		_save(img_live, "gate")
		if live:
			# 静态门面的样子（同一道门把 live 拨成 0；低内存档实际就是这样）
			var mat := pt.get("_mat") as ShaderMaterial
			if mat != null:
				mat.set_shader_parameter("live", 0.0)
				await _frames(3)
				var img_static := await _shot()
				_save(img_static, "gate_static_preview")
				_diff(img_live, img_static, "gate_live_vs_static")
				mat.set_shader_parameter("live", 1.0)
				await _frames(3)
	# 门多画一遍的耗时：门开着 / 门关着（on = false 停画）各量 2 秒
	if live:
		var t_on := await _time_phase("gate_on", pt)
		pt.set("on", false)
		await _frames(3)
		var t_off := await _time_phase("gate_off", pt)
		pt.set("on", true)
		await _frames(3)
		_notes.append("gate_frame_on_ms=%.2f gate_frame_off_ms=%.2f gate_root_gpu_on=%.2f gate_root_gpu_off=%.2f portal_gpu_ms=%.2f portal_dc=%d portal_prim=%d" % [
			t_on["frame_ms"], t_off["frame_ms"], t_on["root_gpu"], t_off["root_gpu"], t_on["portal_gpu"], t_on["portal_dc"], t_on["portal_prim"]])

	# ---- S 阴影图集对照截图（当前尺寸 vs 1024） ----
	var cur_atlas := int(m.get_meta("pf84_shadow_atlas", int(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size", 4096))))
	if shots and cur_atlas != 1024:
		for v: Array in [["overview", OVERVIEW], ["gate_far", GATE_FAR]]:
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

	# ---- H 背对门站 3 秒（新路径：门视口过 2 秒缩到 4×4） ----
	_view(cam, AWAY)
	await _settle(3.0)
	var h := _read("H 背对门 3 秒")
	_list_rts("H")
	_notes.append("away_vs_gate_tex=%+.2f" % _d(h, g, "tex_mb"))
	var vp_t: SubViewport = pt.get_node_or_null("PortalView") as SubViewport if pt != null else null
	var vp_f: SubViewport = pf.get_node_or_null("PortalView") as SubViewport if pf != null else null
	if vp_t != null:
		_notes.append("away_town_vp=%dx%d away_farm_vp=%s" % [vp_t.size.x, vp_t.size.y, ("%dx%d" % [vp_f.size.x, vp_f.size.y]) if vp_f != null else "无"])
		if not base:
			_check(vp_t.size.x <= 4, "town_portal_shrunk_when_away")
		if not base and vp_f != null:
			_check(vp_f.size.x <= 4, "farm_portal_shrunk_in_town")
	# 回门前：视口当帧长回去（新路径应和 G 段同尺寸）
	_view(cam, GATE_NEAR)
	await _settle(0.8)
	if vp_t != null:
		var want := Vector2i(root.get_visible_rect().size * float(pt.get("scale_k")))
		_notes.append("regrow_town_vp=%dx%d" % [vp_t.size.x, vp_t.size.y])
		_check(vp_t.size.x >= 64, "town_portal_regrow")
		_notes.append("regrow_want=%dx%d" % [want.x, want.y])
		if shots:
			var img_back := await _shot()
			_save(img_back, "gate_regrow")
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
	var est_main := _est_table("target_dpr2", cw, ch, cur_atlas, float(pt.get("scale_k")) if pt != null else 0.45, live)
	var est_dpr3 := _est_table("target_dpr3", int(round(cw * 1.5)), int(round(ch * 1.5)), cur_atlas, float(pt.get("scale_k")) if pt != null else 0.45, live)
	_est_table("this_window", root.size.x, root.size.y, cur_atlas, float(pt.get("scale_k")) if pt != null else 0.45, live)

	_done("pass=%s mode=%s low_mem=%s portal=%s shadow_atlas=%d a_tex=%.2f a_buf=%.2f a_static=%.1f est_total_dpr2_mb=%.1f est_total_dpr3_mb=%.1f %s%s" % [
		str(_pass), _mode, str(low), "live" if live else "static", cur_atlas, a["tex_mb"], a["buf_mb"], a["static_mb"], est_main, est_dpr3,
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
func _est_table(tag: String, w: int, h: int, atlas: int, portal_k: float, live: bool) -> float:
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
		["透视门副本视口 ×1（门在画面里时；%.2f 倍主画面，颜色 + 深度）" % portal_k, float(int(w * portal_k)) * float(int(h * portal_k)) * 8.0 if live else 0.0],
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


## 门里副本：网格 / 材质是不是和对面场景共用同一份（按资源实例比），Label3D 副本几个（每个自带一份文字网格和材质）
func _portal_info(p: Node, nm: String, src: Node) -> void:
	if p == null:
		print("PF84 PORTAL %s 无" % nm)
		return
	var src_mesh := {}
	var src_mat := {}
	if src != null:
		_collect_res(src, src_mesh, src_mat)
	var holder: Node = p.get("_holder")
	var meshes := 0
	var labels := 0
	var mesh_shared := 0
	var mat_shared := 0
	var mat_n := 0
	if holder != null:
		for c in holder.get_children():
			if c is Label3D:
				labels += 1
			elif c is MeshInstance3D:
				var mi := c as MeshInstance3D
				meshes += 1
				if mi.mesh != null and src_mesh.has(mi.mesh.get_instance_id()):
					mesh_shared += 1
				if mi.material_override != null:
					mat_n += 1
					if src_mat.has(mi.material_override.get_instance_id()):
						mat_shared += 1
	var vp := p.get_node_or_null("PortalView") as SubViewport
	print("PF84 PORTAL %s mode=%s copies=%d mesh_copies=%d mesh_shared=%d mat_override=%d mat_shared=%d label3d_copies=%d vp=%s" % [nm,
		"live" if vp != null else "static", int(p.call("copies")), meshes, mesh_shared, mat_n, mat_shared, labels, _vp_desc(vp)])
	if vp != null:
		_check(mesh_shared == meshes and mat_shared == mat_n, "portal_%s_shares_resources" % nm)


func _collect_res(n: Node, meshes: Dictionary, mats: Dictionary) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh != null:
			meshes[mi.mesh.get_instance_id()] = true
		if mi.material_override != null:
			mats[mi.material_override.get_instance_id()] = true
	for c in n.get_children():
		_collect_res(c, meshes, mats)


# ---------------------------------------------------------------- 工具

func _time_phase(tag: String, p: Node) -> Dictionary:
	var rv := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rv, true)
	var pv := p.get_node_or_null("PortalView") as SubViewport
	var prid := pv.get_viewport_rid() if pv != null else RID()
	if prid.is_valid():
		RenderingServer.viewport_set_measure_render_time(prid, true)
	var fts: Array[float] = []
	var gpu := 0.0
	var pgpu := 0.0
	var n := 0
	var t_prev := Time.get_ticks_usec()
	var t_end := Time.get_ticks_msec() + 2000
	while Time.get_ticks_msec() < t_end:
		await process_frame
		var now := Time.get_ticks_usec()
		fts.append(float(now - t_prev) / 1000.0)
		t_prev = now
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(rv)
		if prid.is_valid():
			pgpu += RenderingServer.viewport_get_measured_render_time_gpu(prid)
		n += 1
	fts.sort()
	var dc := 0
	var prim := 0
	if prid.is_valid():
		dc = RenderingServer.viewport_get_render_info(prid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		prim = RenderingServer.viewport_get_render_info(prid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
	var d := {"frame_ms": fts[fts.size() / 2] if not fts.is_empty() else 0.0, "root_gpu": gpu / maxf(float(n), 1.0),
		"portal_gpu": pgpu / maxf(float(n), 1.0), "portal_dc": dc, "portal_prim": prim}
	print("PF84 TIME %s frames=%d frame_p50_ms=%.2f root_gpu_ms=%.2f portal_gpu_ms=%.2f portal_draw_calls=%d portal_prims=%d total_draw_calls=%d" % [tag, n,
		d["frame_ms"], d["root_gpu"], d["portal_gpu"], dc, prim, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))])
	return d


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
	var p: Vector3 = hub.call("spawn_point")
	p.y = float(hub.call("ground", p.x, p.z)) + 0.1
	player.global_position = p
	player.set("velocity", Vector3.ZERO)


func _hub_left() -> String:
	var hub: Node = m.get("hub")
	var parts: PackedStringArray = []
	for nm: String in ["FarmGatePortal", "FarmBackPortal"]:
		var p: Node = hub.get_node_or_null(nm) if hub != null else null
		var vp: SubViewport = p.get_node_or_null("PortalView") as SubViewport if p != null else null
		parts.append("%s=%s" % [nm, ("%dx%d/upd%d" % [vp.size.x, vp.size.y, vp.render_target_update_mode]) if vp != null else ("静态门" if p != null else "无")])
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
	quit(0)
