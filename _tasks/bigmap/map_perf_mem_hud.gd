extends CanvasLayer
## PF-80 内存曲线面板 + 给页面钩子喂读数（2026-12-10，仅开发：在 _tasks/ 下，正式导出包里没有）。
## 旧入口由 main.gd 的探针表挂上，联机内存包由 build_mem_sim.py 注册，以免联机提前返回漏掉采集。
##   `--mem-hud`       屏幕上方一块可收起的小面板：wasm 堆 / 静态内存 / 显存三条曲线（最近 KEEP 条，2 s 一条 ≈ 10 分钟）+ 当前读数；
##   `--mem-hud=feed`  不出面板，只喂数据。
## 两种都在网页上每 2 s 经 JavaScriptBridge 写 window.__xxmem_game（静态 / 显存 / 贴图 / 缓冲 / 节点 / 对象 / user:// / 关卡），
## 页面钩子 _tasks/web_mem/mem_hud.js 一并写进 localStorage，读数页 mem_report.html 画出来。
## 读数口径和 F10 面板、pf_mem_tex.gd 一致：都走 map_perf_mem.gd 的 read()（RenderingServer 显存 / 贴图 / 缓冲、OS 静态内存）。
## user:// 文件合计每 USER_EVERY 次（10 s）数一次，最多 USER_MAX_FILES 个文件（方案第 2 节：user:// 开机整份读进内存文件系统）。
## 每次读数自己的耗时（含写 JS）记在面板和下一次喂给页面的 gc 里。

const Mem := preload("res://_tasks/bigmap/map_perf_mem.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const PERIOD := 2.0
const KEEP := 300
const USER_EVERY := 5
const USER_MAX_FILES := 400
const MIB := 1048576.0
const SIZE_OPEN := Vector2(340, 138)
const SIZE_SHUT := Vector2(170, 24)
const FS := 13
## [读数字段, 图例名, 颜色]
const SERIES := [["wasm", "wasm 堆", VK.SKY], ["static", "静态", VK.PINK], ["vram", "显存", VK.LIME]]

var m: Node = null          # main（探针表设置）
var arg := ""               # "feed" = 只喂数据
var _rows: Array = []       # [{t, wasm, static, vram}]
var _last: Dictionary = {}
# 目录遍历只公布已完成的总量。分帧的最慢一次也计入页面成本，避免只把耗时挪出采样。
var _scanning := false
var _scan_peak_us := 0
var _usr := -1.0
var _tick_n := 0
var _cost_ms := 0.0
var _lv := "hub"
var _view: Control
var _font: Font
var _shut := false
var _touch_ms := -1000


func _ready() -> void:
	# 联机模拟包的主场景会在旧探针表之前返回。专用包自动加载此节点，
	# 仅测量页等主场景就绪后采集，普通页不创建计时器、界面或存储记录。
	if m == null and OS.has_feature("pf69_sim"):
		var args := OS.get_cmdline_user_args()
		if not args.has("--mem-hud") and not args.has("--mem-hud=feed"):
			return
		arg = "feed" if args.has("--mem-hud=feed") else ""
		await get_tree().process_frame
		m = get_tree().current_scene
		if m == null:
			push_error("内存测量未找到当前主场景")
			return
	layer = 110
	process_mode = Node.PROCESS_MODE_ALWAYS
	# 首条记录也使用已完成的统计，等待期间只延迟面板，不阻塞进场。
	await _scan_user_files()
	var t := Timer.new()
	t.wait_time = PERIOD
	t.autostart = true
	t.process_mode = Node.PROCESS_MODE_ALWAYS
	t.timeout.connect(_tick)
	add_child(t)
	if arg != "feed":
		_font = (m.get("font") as Font) if m != null else null
		if _font == null:
			_font = ThemeDB.fallback_font
		_view = Control.new()
		_view.mouse_filter = Control.MOUSE_FILTER_STOP
		_view.draw.connect(_draw_view)
		_view.gui_input.connect(_on_input)
		add_child(_view)
		get_viewport().size_changed.connect(_place)
		_place()
	print("[mem-hud] PF-80 内存读数：%s，每 %.0f s 一条" % ["只喂页面" if arg == "feed" else "面板 + 喂页面", PERIOD])
	_tick()


func _tick() -> void:
	var t0 := Time.get_ticks_usec()
	var d := Mem.read()
	if _tick_n > 0 and _tick_n % USER_EVERY == 0 and not _scanning:
		_scan_user_files()
	_tick_n += 1
	var sc := "主城"
	_lv = "hub"
	if m != null:
		var lvn: Variant = m.get("level")
		if is_instance_valid(lvn) and lvn is Node:
			var s := (lvn as Node).get_script() as Script
			sc = s.resource_path.get_file().get_basename() if s != null else str((lvn as Node).name)
			var id := str(m.get("_level_id"))
			_lv = id if id != "" else sc
	d["usr"] = _usr
	d["lv"] = _lv
	_last = d
	_rows.append({"t": float(Time.get_ticks_msec()) / 1000.0, "wasm": d["wasm"], "static": d["static"], "vram": d["vram"]})
	if _rows.size() > KEEP:
		_rows.pop_front()
	# gc 反映上次采集和两次采集间各扫描片段中的最大值，覆盖 user:// 的工作。
	var peak := maxf(_cost_ms, float(_scan_peak_us) / 1000.0)
	_scan_peak_us = 0
	if OS.has_feature("web"):
		var g := {"st": d["static"], "vr": d["vram"], "tx": d["tex"], "bf": d["buf"], "nd": d["nodes"], "ob": d["objects"],
				"usr": _usr, "gc": peak, "lv": _lv, "sc": sc}
		JavaScriptBridge.eval("window.__xxmem_game=%s;window.__xxmem_game.at=Date.now();" % JSON.stringify(g), true)
	_cost_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	if _view != null:
		_view.queue_redraw()


## 逐个读取目录项，避免两个排序列表与所有文件打开操作挤在同一帧。
func _scan_user_files() -> void:
	_scanning = true
	var total := 0
	var files := 0
	var stack: Array[String] = ["user://"]
	var da: DirAccess
	var dir := ""
	while (da != null or not stack.is_empty()) and files < USER_MAX_FILES:
		await get_tree().process_frame
		var start := Time.get_ticks_usec()
		while Time.get_ticks_usec() - start < 300 and files < USER_MAX_FILES:
			if da == null:
				if stack.is_empty():
					break
				dir = stack.pop_back()
				da = DirAccess.open(dir)
				if da != null:
					da.include_hidden = true
					if da.list_dir_begin() != OK:
						da = null
				continue
			var entry := da.get_next()
			if entry.is_empty():
				da.list_dir_end()
				da = null
			elif da.current_is_dir():
				if entry != "." and entry != ".." and not da.is_link(entry):
					stack.append(dir.path_join(entry))
			else:
				var fa := FileAccess.open(dir.path_join(entry), FileAccess.READ)
				if fa != null:
					total += fa.get_length()
					fa.close()
				files += 1
		_scan_peak_us = maxi(_scan_peak_us, Time.get_ticks_usec() - start)
	_usr = float(total) / MIB
	_scanning = false


func _place() -> void:
	if _view == null:
		return
	var vs := get_viewport().get_visible_rect().size
	_view.size = SIZE_SHUT if _shut else SIZE_OPEN
	_view.position = Vector2(round((vs.x - _view.size.x) * 0.5), 4.0)
	_view.queue_redraw()


func _on_input(ev: InputEvent) -> void:
	# 触屏会再模拟一次鼠标点击：触屏后 400 ms 内的鼠标按下不算
	if ev is InputEventScreenTouch and (ev as InputEventScreenTouch).pressed:
		_touch_ms = Time.get_ticks_msec()
		_toggle()
	elif ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		if Time.get_ticks_msec() - _touch_ms > 400:
			_toggle()


func _toggle() -> void:
	_shut = not _shut
	_place()
	_view.accept_event()


func _draw_view() -> void:
	var sz := _view.size
	_view.draw_rect(Rect2(Vector2.ZERO, sz), VK.GLASS)
	_view.draw_rect(Rect2(0, 0, 4, sz.y), VK.LIME)
	if _last.is_empty():
		return
	if _shut:
		_text(Vector2(10, 17), "MEM · wasm %s · 静态 %s" % [Mem.mb(float(_last["wasm"])), Mem.mb(float(_last["static"]))], VK.WHITE, sz.x - 14)
		return
	var est := "（估）" if bool(_last.get("est", false)) else ""
	_text(Vector2(10, 16), "wasm %s · 静态 %s · 显存%s %s MB" % [Mem.mb(float(_last["wasm"])), Mem.mb(float(_last["static"])), est,
			Mem.mb(float(_last["vram"]))], VK.WHITE, sz.x - 14)
	_text(Vector2(10, 32), "贴图 %s 缓冲 %s · user %s · 节点 %d · %s · %.2f ms" % [Mem.mb(float(_last["tex"])), Mem.mb(float(_last["buf"])),
			Mem.mb(_usr), int(_last["nodes"]), _lv, _cost_ms], Color(1, 1, 1, 0.75), sz.x - 14)
	# 曲线
	var area := Rect2(10, 40, sz.x - 18, sz.y - 58)
	_view.draw_rect(area, Color(1, 1, 1, 0.05))
	var hi := 1.0
	for r: Dictionary in _rows:
		for s: Array in SERIES:
			hi = maxf(hi, float(r[s[0]]))
	hi = _nice(hi)
	for k in 3:
		var y := area.position.y + area.size.y * float(k) / 2.0
		_view.draw_line(Vector2(area.position.x, y), Vector2(area.end.x, y), Color(1, 1, 1, 0.12), 1.0)
	_text(Vector2(area.end.x - 44, area.position.y + 11), "%d MB" % int(hi), Color(1, 1, 1, 0.55), 44)
	var n := _rows.size()
	for s: Array in SERIES:
		var pts := PackedVector2Array()
		for i in n:
			var v := float((_rows[i] as Dictionary)[s[0]])
			if v < 0.0:
				continue
			var x := area.position.x + (area.size.x * float(i) / float(maxi(n - 1, 1)) if n > 1 else area.size.x * 0.5)
			pts.append(Vector2(x, area.end.y - v / hi * area.size.y))
		if pts.size() >= 2:
			_view.draw_polyline(pts, s[2], 2.0, true)
	# 图例
	var lx := 10.0
	for s: Array in SERIES:
		_view.draw_rect(Rect2(lx, sz.y - 11, 12, 4), s[2])
		_text(Vector2(lx + 15, sz.y - 5), str(s[1]), Color(1, 1, 1, 0.8), 60)
		lx += 70.0
	_text(Vector2(sz.x - 90, sz.y - 5), "%d 分钟 · 点我收起" % int(ceil(float(n) * PERIOD / 60.0)), Color(1, 1, 1, 0.5), 86)


func _text(pos: Vector2, s: String, col: Color, w: float) -> void:
	_view.draw_string(_font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, w, FS if pos.y < 36 else 11, col)


static func _nice(v: float) -> float:
	var p := pow(10.0, floor(log(v) / log(10.0)))
	for k: float in [1.0, 2.0, 2.5, 5.0, 10.0]:
		if k * p >= v:
			return k * p
	return 10.0 * p
