extends RefCounted
## 涩谷统一时间（2026-12-16）· 截图 / 自检 / 性能（city_boot.gd 的 `--tod-shot` / `--tod-test` / `--tod-perf` 分派到这里）
##   Godot --path . res://scripts/city/city_test.tscn -- --city-no-raid --tod-shot [--tag=名] [--hours=6,9,12] [--only=机位前缀]
##        每个钟点 × 每个机位拍一张 _shots/preview/tod<名>_<机位>_<钟点×10>.jpg；`python _tasks/city_tod/sheet.py <名>` 拼成一张表
##   Godot --path . res://scripts/city/city_test.tscn -- --city-no-raid --tod-test     一整天逐秒走一遍，查有没有跳变、换区天光变不变，最后 PASS / FAIL
##   Godot --path . res://scripts/city/city_test.tscn -- --city-no-raid --tod-perf     白天（平台期）/ 黄昏（一直在变）各量一段帧时间
## 故意不写 class_name。

static var _fails := 0

## [名, 站位 x, z, 看向 x, z, pitch, zoom, 高度（<0 = 站地上）]
const VIEWS := [
	["core", 22.0, 26.0, -22.0, -14.0, 0.06, 9.0, -1.0],
	["air", 260.0, 420.0, -400.0, -100.0, -0.16, 12.0, 170.0],
	["shrine", -668.0, -586.0, -726.0, -740.0, -0.20, 12.0, 50.0],
	["take", 720.0, -486.0, 720.0, -600.0, 0.10, 9.0, -1.0],
	["dogen", -676.0, 600.0, -790.0, 600.0, 0.10, 8.0, -1.0],
	["sea", 140.0, 1119.0, -60.0, 1124.0, 0.02, 8.0, -1.0],
	["beach", 60.0, 1165.0, 40.0, 1000.0, -0.02, 9.0, -1.0],
	["street", 0.0, 0.0, 0.0, 0.0, 0.0, 8.0, -1.0],      # 现找：路口附近一根路灯旁，朝同一条街的下一根看（_street）
	["pocket", 716.0, 196.0, 724.0, 250.0, 0.14, 9.0, -1.0],
]


static func _arg(k: String, d := "") -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(k + "="):
			return a.get_slice("=", 1)
	return d


static func _secs(m: Node, t: float) -> void:
	var a := 0.0
	while a < t:
		await m.get_tree().process_frame
		a += m.get_process_delta_time()


static func run(lv: Node, m: Node, place: Callable) -> void:
	(m.get("cam") as Node).set("capture_mouse", false)
	for ch in m.get_tree().root.find_children("*", "CanvasLayer", true, false):
		(ch as CanvasLayer).visible = false
	var mood: Object = lv.get("_mood")
	var args := OS.get_cmdline_user_args()
	if args.has("--tod-gm-test"):
		await _gm_test(lv, m, mood)
	elif args.has("--tod-test"):
		await _test(lv, m, place, mood)
	elif args.has("--tod-perf"):
		await _perf(lv, m, place, mood)
	else:
		await _shots(lv, m, place, mood)


## GM 面板（F10 → 时段页）：真发 F10 按键、真按按钮，查钟点和颜色跟着走；每个时段连面板拍一张
static func _gm_test(lv: Node, m: Node, mood: Object) -> void:
	var entry: Node = m.get_node("GameDebugEntry")
	await _key(m, KEY_F10)
	await _secs(m, 1.5)      # 第一次开面板要分帧读脚本
	var panel: Node = entry.get("_panel")
	_chk(bool(entry.call("panel_open")) and bool(panel.call("show_page", "时段")), "F10 打开面板、翻到时段页")
	await _secs(m, 0.3)
	var gm: Node = (panel.get("_gm") as Dictionary).get("时段")
	var lum := {}
	for k: float in gm.get("_hour_btns"):
		((gm.get("_hour_btns") as Dictionary)[k] as Button).pressed.emit()
		await _secs(m, 0.5)
		_chk(absf(float(mood.get("hour")) - k) < 0.01, "点时段 → %.1f 点" % k)
		lum[k] = ((lv.get("cel") as Dictionary)["lit"] as Color).get_luminance()
		await m.call("_shot", "todgm_%03d" % roundi(k * 10.0))
	_chk(float(lum[23.0]) < float(lum[12.0]) * 0.7, "深夜受光 %.2f 比正午 %.2f 暗" % [lum[23.0], lum[12.0]])
	(gm.get("_sl") as HSlider).value = 18.7
	await _secs(m, 0.3)
	_chk(absf(float(mood.get("hour")) - 18.7) < 0.06, "拖时间条")
	gm.call("_step", 1.0)
	await _secs(m, 0.3)
	_chk(absf(float(mood.get("hour")) - 19.7) < 0.06, "晚一小时")
	(gm.get("_play_btn") as Button).pressed.emit()
	await _secs(m, 2.0)
	_chk(float(mood.get("hour")) > 20.2, "快进走到 %.2f 点" % float(mood.get("hour")))
	for id: String in gm.PLACES:
		gm.call("go", id)
		await _secs(m, 0.4)
		_chk((lv.get("player") as Node3D).global_position.y > -50.0, "去 %s" % gm.PLACES[id])
	(gm.get("_live_btn") as Button).pressed.emit()
	await _secs(m, 0.4)
	_chk(float(mood.get("_pin")) < 0.0 and not bool(gm.get("playing")), "还给公共时钟：%.2f 点" % float(mood.get("hour")))
	await _key(m, KEY_F10)
	_chk(not bool(entry.call("panel_open")), "F10 收起")
	print("[tod-gm] %s（%d 项不过）" % ["PASS" if _fails == 0 else "FAIL", _fails])


static func _key(m: Node, code: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await _secs(m, 0.25)


## 画面上真正生效的光 = 这个时辰的配色：查环境和主光本身，不只查 cel 表（12-16 漏过一次：cel_mode 每帧盖回白天，表是对的、画面是错的）
static func _live(lv: Node, m: Node, mood: Object, h: float) -> void:
	mood.call("gm_hour", h)
	await _secs(m, 1.2)
	var cel: Dictionary = lv.get("cel")
	var env: Environment = m.get_viewport().find_world_3d().environment
	var sun: DirectionalLight3D = lv.get("sun")
	var want := (_lin(cel["lit"]) - _lin(cel["shadow"])).max(Vector3.ZERO)      # 光不能是负的
	var got := _lin(sun.light_color) * sun.light_energy
	_chk(_dist(env.ambient_light_color, cel["shadow"]) < 0.02 and (got - want).length() < 0.03,
			"%.1f 点真正生效的光：环境 %s 主光强度 %.2f（应为 %s / %.2f）" % [h, env.ambient_light_color.to_html(false), got.length(), (cel["shadow"] as Color).to_html(false), want.length()])


static func _lin(c: Color) -> Vector3:
	var l := c.srgb_to_linear()
	return Vector3(l.r, l.g, l.b)


static func _street(lv: Node, v: Array) -> Array:
	var pts: PackedVector3Array = ((((lv.get("world") as Object).get("props") as Object).get("_kinds") as Dictionary)["lamp"] as Dictionary)["pts"]
	var best := v.duplicate()
	var bd := INF
	for i in pts.size():
		var d := Vector2(pts[i].x, pts[i].z).length()
		if d < 90.0 or d > 260.0 or d > bd:
			continue
		for j in range(i + 1, mini(i + 4, pts.size())):
			var g := pts[i].distance_to(pts[j])
			if g > 15.0 and g < 45.0:
				var n := (pts[j] - pts[i]).normalized().cross(Vector3.UP) * 1.5
				best = [v[0], pts[i].x + n.x, pts[i].z + n.z, pts[j].x + n.x, pts[j].z + n.z, v[5], v[6], v[7]]
				bd = d
	return best


static func _put(lv: Node, place: Callable, v: Array) -> void:
	if v[0] == "street":
		v = _street(lv, v)
	var fly := float(v[7]) >= 0.0
	var yaw := atan2(-(float(v[3]) - float(v[1])), -(float(v[4]) - float(v[2])))
	place.call(lv, Vector3(float(v[1]), float(v[7]) if fly else 0.0, float(v[2])), yaw, float(v[5]), float(v[6]), fly)


static func _shots(lv: Node, m: Node, place: Callable, mood: Object) -> void:
	var tag := _arg("--tag")
	var only := _arg("--only")
	for v: Array in VIEWS:
		if only != "" and not Array(only.split(",")).any(func(o: String) -> bool: return str(v[0]).begins_with(o)):
			continue
		_put(lv, place, v)
		await _secs(m, 2.0)
		for h: String in _arg("--hours", "5.3,7.5,12,16.5,18.7,19.8,20.6,0").split(","):
			mood.set("_pin", h.to_float())
			mood.call("_place_sun")
			mood.call("refresh")
			await _secs(m, 0.5)
			await m.call("_shot", "tod%s_%s_%03d" % [tag, v[0], roundi(h.to_float() * 10.0)])


static func _chk(ok: bool, msg: String) -> void:
	if not ok:
		_fails += 1
	print("[tod-test] %s %s" % ["OK " if ok else "BAD", msg])


static func _dist(a: Variant, b: Variant) -> float:
	if a is float:
		return absf(a - b)
	if a is Color:
		return maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b)))
	if a is Vector3 or a is Vector4 or a is Vector2:
		var d: Variant = (a - b).abs()
		return d[d.max_axis_index()]
	return 0.0


## 屏幕上看得到的颜色量（亮度 / 角度类的数值量纲不一样，不混在一起比）
static func _snap(lv: Node, mood: Object) -> Dictionary:
	var sm: ShaderMaterial = mood.call("_sky_mat")
	var o := {}
	var cel: Dictionary = lv.get("cel")
	for k: String in ["shadow", "lit", "haze"]:
		o["cel." + k] = cel[k]
	for k: String in ["zenith", "horizon", "horizon_sun", "haze", "haze_sun", "band", "band_sun", "cloud_lit", "cloud_mid", "cloud_dark", "cumulus_lit", "cumulus_mid", "cumulus_dark", "halo_col", "wide_col", "star_k", "cosmos_k", "moon_k"]:
		o["sky." + k] = sm.get_shader_parameter(k)
	o["bldg.m_lit_win"] = ((lv.get("world") as Object).get("mat_bldg") as ShaderMaterial).get_shader_parameter("m_lit_win")
	return o


static func _test(lv: Node, m: Node, place: Callable, mood: Object) -> void:
	mood.set_process(false)
	var sun: DirectionalLight3D = lv.get("sun")
	# 1. 一整天，每真实一秒一步（1440 步）：任何颜色一步最多变多少；主光转向只许发生在主光为 0 的时候
	var prev := {}
	var pd := Vector3.ZERO
	var ps := Vector3.ZERO
	var worst := 0.0
	var wk := ""
	var turn := 0.0
	var th := 0.0
	var sky_turn := 0.0
	var dark := 0.0
	var t_write: Array[int] = []
	for i in 1441:
		var h := fposmod(float(i) / 60.0, 24.0)
		mood.set("_pin", h)
		mood.call("_place_sun")
		var t0 := Time.get_ticks_usec()
		mood.set("_tb", 0.0)
		mood.call("_write", false)
		t_write.append(Time.get_ticks_usec() - t0)
		var now := _snap(lv, mood)
		for k: String in prev:
			var d := _dist(prev[k], now[k])
			if d > worst:
				worst = d
				wk = "%s @ %.2f 点" % [k, h]
		prev = now
		var dir := sun.transform.basis.z.normalized()
		var lk: float = mood.get("light_k")
		if pd != Vector3.ZERO:
			var a := rad_to_deg(pd.angle_to(dir))
			if lk > 0.001 and a > turn:
				turn = a
				th = h
			sky_turn = maxf(sky_turn, rad_to_deg(ps.angle_to(mood.get("sky_sun"))))
		if lk < 0.001:
			dark += 1.0
		pd = dir
		ps = mood.get("sky_sun")
	_chk(worst < 0.03, "全天逐秒：颜色一秒最多变 %.4f（%s）" % [worst, wk])
	_chk(turn < 0.6, "主光亮着的时候一秒最多转 %.2f°（%.2f 点）；天上的太阳一秒最多 %.2f°" % [turn, th, sky_turn])
	_chk(dark < 90.0, "日月交接、没有主光的时间一天共 %.0f 秒" % dark)
	t_write.sort()
	print("[tod-test] 一次全量写入（含楼的材质）：中位 %.2f ms，p99 %.2f，最慢 %.2f" % [t_write[720] / 1000.0, t_write[1426] / 1000.0, t_write[-1] / 1000.0])
	# 2. 同一个钟点走遍各区：除了异象口袋，天光必须一模一样
	mood.set_process(true)
	for h: float in [9.0, 18.7, 23.0]:
		mood.set("_pin", h)
		var ref := {}
		var rdir := Vector3.ZERO
		for v: Array in VIEWS:
			if str(v[0]) == "pocket":
				continue
			_put(lv, place, v)
			await _secs(m, 2.2)
			var s := _snap(lv, mood)
			if ref.is_empty():
				ref = s
				rdir = sun.transform.basis.z
				continue
			var bad := ""
			for k: String in ref:
				if _dist(ref[k], s[k]) > 0.0005:
					bad += " " + k
			_chk(bad == "" and rdir.is_equal_approx(sun.transform.basis.z), "%.1f 点 %s 和路口的天光一样%s" % [h, v[0], bad])
	# 3. 口袋：颜色变、太阳不变；走开褪干净
	mood.set("_pin", 12.0)
	_put(lv, place, VIEWS[0])
	await _secs(m, 3.0)
	var s0 := _snap(lv, mood)
	var d0 := sun.transform.basis.z
	_put(lv, place, VIEWS[VIEWS.size() - 1])      # 口袋固定排在最后一个
	var peak := 0.0
	var last := _snap(lv, mood)
	for i in 12:
		await _secs(m, 0.25)
		var s1 := _snap(lv, mood)
		peak = maxf(peak, _dist(last["sky.zenith"], s1["sky.zenith"]))
		last = s1
	_chk(_dist(s0["sky.zenith"], last["sky.zenith"]) > 0.1 and d0.is_equal_approx(sun.transform.basis.z), "口袋里天色变了 %.2f、太阳没动；传进去每 1/4 秒最多变 %.2f" % [_dist(s0["sky.zenith"], last["sky.zenith"]), peak])
	_put(lv, place, VIEWS[0])
	await _secs(m, 3.5)
	_chk(_dist(s0["sky.zenith"], _snap(lv, mood)["sky.zenith"]) < 0.0005, "走出口袋，天色还原")
	# 4. Boss 压暗：压满 → 时间往前走 → 撤掉，回到的是「现在」的天色，不是开打那一刻的
	var bs := {"zenith": Color(0.05, 0.03, 0.18)}
	var bc := {"shadow": Color(0.42, 0.37, 0.72)}
	mood.set("_pin", 15.0)
	mood.call("_place_sun")
	mood.call("set_boss", bs, bc, 1.0)
	await _secs(m, 0.6)
	_chk(_dist((_snap(lv, mood)["sky.zenith"] as Vector3), Vector3(0.05, 0.03, 0.18)) < 0.001, "Boss 战把天压到位")
	mood.set("_pin", 18.7)
	await _secs(m, 0.8)
	mood.call("set_boss", bs, bc, 0.0)
	await _secs(m, 0.8)
	var got := _snap(lv, mood)
	mood.call("refresh")
	var want := _snap(lv, mood)
	_chk(_dist(got["sky.zenith"], want["sky.zenith"]) < 0.0005 and _dist(got["cel.shadow"], Color(0.51, 0.50, 0.77)) < 0.01, "Boss 打完回到当前时辰（18.7 点黄昏）")
	# 6. 正式配置（带搜打撤 + 三渲二）下真正生效的光
	mood.set_process(true)
	for hh: float in [12.0, 18.7, 19.8, 23.0]:
		await _live(lv, m, mood, hh)
	mood.set_process(false)
	print("[tod-test] 搜打撤=%s 三渲二档=%d" % [lv.get("raid") != null, int((load("res://scripts/cel/cel_mode.gd") as GDScript).get("level"))])
	# 5. 深夜开打：街面不许比平时亮
	mood.set("_pin", 23.0)
	mood.call("_place_sun")
	mood.call("refresh")
	var lum0 := ((lv.get("cel") as Dictionary)["lit"] as Color).get_luminance()
	mood.call("set_boss", bs, {"shadow": Color(0.42, 0.37, 0.72), "lit": Color(0.96, 0.86, 1.0)}, 1.0)
	await _secs(m, 0.6)
	var lum1 := ((lv.get("cel") as Dictionary)["lit"] as Color).get_luminance()
	mood.call("set_boss", bs, bc, 0.0)
	_chk(lum1 < lum0 * 1.15, "深夜 Boss 战受光面亮度 %.2f → %.2f，没有亮成白天" % [lum0, lum1])
	print("[tod-test] %s（%d 项不过）" % ["PASS" if _fails == 0 else "FAIL", _fails])


static func _perf(lv: Node, m: Node, place: Callable, mood: Object) -> void:
	var rid := lv.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	for v: Array in [VIEWS[0], VIEWS[1]]:
		_put(lv, place, v)
		for c: Array in [["白天 钉死", 12.0, 0.0], ["黄昏 钉死", 18.7, 0.0], ["黄昏 在走", 18.4, 1.0], ["夜 钉死", 23.0, 0.0], ["正常走 12 点", 12.0, 1.0]]:
			mood.set("_pin", c[1])
			mood.call("_place_sun")
			mood.call("refresh")
			await _secs(m, 2.0)
			var fs: Array[float] = []
			var gs: Array[float] = []
			var t := 0.0
			while t < 5.0:
				await m.get_tree().process_frame
				var dt := m.get_process_delta_time()
				t += dt
				if float(c[2]) > 0.0:
					mood.set("_pin", float(c[1]) + t / 60.0)
				fs.append(dt * 1000.0)
				gs.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
			fs.sort()
			gs.sort()
			print("[tod-perf] %s · %s：帧中位 %.2f ms，p99 %.2f，最慢 %.2f；GPU 中位 %.2f ms" % [v[0], c[0], fs[fs.size() / 2], fs[int(fs.size() * 0.99)], fs[-1], gs[gs.size() / 2]])
