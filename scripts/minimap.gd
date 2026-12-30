extends Control
## 局内左上角小地图（2026-12-28 重做，MAP-01）：圆角方块，上方 = 镜头正前方，主角在正中。
##   点一下 = 开全屏世界地图（电脑也可按 M）；按住约半秒 = 近景 / 远景切换。神识一扫挪到旁边那颗按钮了（worldmap/scan_button.gd）。
## 底图、探索、标记都不在这里：
##   · 底图是离线烘好的切片（worldmap/map_view.gd），这里每帧只改一个变换，不重画、不往显卡传东西；
##   · 去没去过由 worldmap/map_explore.gd 管；画哪些标记由 worldmap/map_markers.gd 给。要加新标记去那边登记，别加在这里。
## raid_hud.gd（搜打撤）和 vivid/level_minimap.gd（没有搜打撤管理器的关卡）各建一个，mgr 指向它们各自的数据源。
## 故意不写 class_name：用 preload 引用。

const PerfFlags := preload("res://scripts/perf_flags.gd")
const Cap := preload("res://scripts/vivid/cap.gd")
const HK := preload("res://scripts/vivid/hud_pen.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const MapHost := preload("res://scripts/worldmap/map_host.gd")
const MapView := preload("res://scripts/worldmap/map_view.gd")
const MapPen := preload("res://scripts/worldmap/map_pen.gd")
const Marks := preload("res://scripts/worldmap/map_markers.gd")
const WorldPage := preload("res://scripts/worldmap/world_map.gd")

const SIZE := 200.0
const CHIP_H := 28.0                              # 底下那枚距离牌占的高
const CORNER := 24.0
const RANGES: Array[float] = [140.0, 320.0]       # 从中心到边是多少米
const LONG_PRESS := 0.45

# 标记层什么时候重画：平时一秒 18 次；挪了几个像素、转了镜头当帧就画
const COLLECT_MS := 55
const COLLECT_LITE_MS := 200   # 网页 / 手机：图标、光点一秒收 5 次（怪这会儿在图上挪不到一像素）；底图和已有标记的挪动不受影响
const REDRAW_PX := 3.0
const REDRAW_YAW := 0.02

var mgr: Node3D                # raid_manager.gd 或 level_minimap.gd
var font: Font                 # 旧接口，建的人还在传
var touch := false             # 右下角写「M」还是画地图图标
var host: MapHost
var taps := 0                  # 点了几下（自检看）

var _range_i := 0
var _auto_t := 0.0             # 扫了一下：自动拉到远景还剩几秒
var _seen_scans := 0
var _down_src := 0             # 谁按下的：1 鼠标 / 2 触点；谁按下只认谁抬起，同一下不会算两次
var _down_t := 0.0
var _long_done := false

var _clip: Control
var _view: MapView
var _layer: Control            # 标记
var _me: Node2D                # 主角箭头
var _north: Control
var _frame: Panel
var _chip: Control
var _chip_txt := ""
var _chip_icon := ""
var _chip_col := Color.WHITE
var _box: StyleBoxFlat

var _batch := Marks.Batch.new()
var _list: Array[Marks.Mark] = []
var _pen := MapPen.new()       # 这一批标记的图案
var _looks := {}               # 样子 → [顶点, 贴图坐标, 颜色]：同样的标记只拼一次图案
var _pulse := false            # 这一批里有一圈圈闪的：图案照旧一秒 18 次重拼
var _next_ms := 0
var _pulse_ms := 0
var _zoom := 0.0               # 一米几个像素（换范围时滑过去）
var _rd_p := Vector2.INF
var _rd_yaw := 0.0
var _rd_zoom := 0.0
var _clip_at := Vector2.INF
var _yaw := 0.0
var _at := Vector2.ZERO
var _seen_at := Vector2.INF    # 底图上次摆成什么样，没变就不重摆
var _seen_yaw := INF
var _seen_zoom := 0.0
var _seen_turn := INF
var _lite := OS.has_feature("web") or OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--web-tier")
var _rt := 0.0
var _saved := 0.0              # 没轮到的那几帧攒下的秒数
var _base := PerfFlags.baseline("PF-14e")      # 对照：标记每帧收、每帧画
var pf14e_us := 0              # 探针读：累计耗时（微秒）
var pf14e_draws := 0           # 探针读：标记层画了几次


func _ready() -> void:
	custom_minimum_size = Vector2(SIZE, SIZE + CHIP_H)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_to_group(&"drop_press")
	_zoom = SIZE * 0.5 / RANGES[0]
	_clip = _sub(Control.new())
	_clip.clip_contents = true
	host = MapHost.new()
	host.mgr = mgr
	host.loaded.connect(_rebuild)
	add_child(host)
	_rebuild()
	_layer = Control.new()
	_layer.size = Vector2(SIZE, SIZE)
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.draw.connect(_draw_marks)
	_clip.add_child(_layer)
	_me = Node2D.new()
	_me.position = Vector2(SIZE, SIZE) * 0.5
	_me.draw.connect(_draw_me)
	_clip.add_child(_me)
	_box = StyleBoxFlat.new()
	_box.draw_center = false
	_box.set_border_width_all(3)
	_box.set_corner_radius_all(int(CORNER))
	_box.corner_detail = 10
	_box.border_color = Color(1, 1, 1, 0.92)
	_box.shadow_color = Color(0.02, 0.025, 0.05, 0.75)      # 白框外一圈墨色：压在亮天空上也看得出边
	_box.shadow_size = 2
	_frame = _sub(Panel.new()) as Panel
	_frame.add_theme_stylebox_override("panel", _box)
	var hint := _sub(Control.new())
	hint.draw.connect(_draw_hint.bind(hint))
	_north = _sub(Control.new())
	_north.size = Vector2.ZERO
	_north.draw.connect(_draw_north)
	_chip = _sub(Control.new())
	_chip.draw.connect(_draw_chip)


func _sub(c: Control) -> Control:
	c.size = Vector2(SIZE, SIZE)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	return c


## 底图到了（或者这一关没有底图，先铺空的）
func _rebuild() -> void:
	if _view != null:
		_view.queue_free()
	_view = MapView.new()
	_view.build(host.sheet, host.explore, host.rings())
	_clip.add_child(_view)
	_clip.move_child(_view, 0)
	_clip_at = Vector2.INF
	_seen_at = Vector2.INF
	_next_ms = 0


# ---------- 点按 ----------

func _gui_input(e: InputEvent) -> void:
	var b := e as InputEventMouseButton
	if b != null and b.button_index == MOUSE_BUTTON_LEFT:
		_press(1, b.pressed)
		accept_event()


## touch_controls.gd 转来的触点（第二根手指点小地图时只有这一路）
func ui_touch(_idx: int, pressed: bool) -> void:
	_press(2, pressed)


## 松开传不到了（断线层盖上来、面板打开）：放掉，不算点
func drop() -> void:
	_down_src = 0
	_box.border_color = Color(1, 1, 1, 0.92)


func _press(src: int, down: bool) -> void:
	if down:
		if _down_src == 0:
			_down_src = src
			_down_t = float(Time.get_ticks_msec()) / 1000.0
			_long_done = false
			_box.border_color = VK.LIME
		return
	if _down_src != src:
		return
	_down_src = 0
	_box.border_color = Color(1, 1, 1, 0.92)
	if not _long_done:
		taps += 1
		host.open_world()


## 从中心到边多少米
func radius() -> float:
	return maxf(RANGES[_range_i], RANGES[-1] if _auto_t > 0.0 else 0.0)


# ---------- 每帧 ----------

func _process(dt: float) -> void:
	if mgr == null or WorldPage.showing:
		return
	# 网页 / 手机一秒 30 次：底图、箭头、标记一起动，不会错开。按着的时候每帧看，长按到点不晚
	if _lite:
		_rt -= dt
		_saved += dt
		if _rt > 0.0 and _down_src == 0:
			return
	var pl := host.player()
	if pl == null:
		return
	var t0 := Time.get_ticks_usec()
	if _down_src != 0 and not _long_done and float(Time.get_ticks_msec()) / 1000.0 - _down_t >= LONG_PRESS:
		_long_done = true
		_range_i = (_range_i + 1) % RANGES.size()
		_auto_t = 0.0
	if _lite:
		if _rt > 0.0:
			pf14e_us += Time.get_ticks_usec() - t0
			return
		_rt = maxf(_rt + 0.0333, 0.0)
		dt = _saved
		_saved = 0.0
	# 刚扫了一下：扫得比近景远就拉到远景，标记留多久拉多久
	_auto_t = maxf(_auto_t - dt, 0.0)
	var ss: Variant = mgr.get("shenshi")
	var scan := ss != null and is_instance_valid(ss)
	if scan and int(ss.scans) != _seen_scans:
		_seen_scans = int(ss.scans)
		_next_ms = 0
		if float(ss.wave_max) > RANGES[_range_i]:
			_auto_t = float(ss.cur["hold"])
	var p3 := pl.global_position
	_at = Vector2(p3.x, p3.z)
	_yaw = host.cam_yaw()
	var want := SIZE * 0.5 / radius()
	_zoom = want if absf(_zoom - want) < want * 0.005 else lerpf(_zoom, want, 1.0 - exp(-(0.0333 if _lite else dt) * 12.0))
	if _at != _seen_at or _yaw != _seen_yaw or _zoom != _seen_zoom:
		if _yaw != _seen_yaw:
			_north.position = Vector2(SIZE, SIZE) * 0.5 + _rim(Vector2(0.0, -SIZE).rotated(_yaw), 2.0)
		_seen_at = _at
		_seen_yaw = _yaw
		_seen_zoom = _zoom
		_view.look(_at, Vector2(SIZE, SIZE) * 0.5, _zoom, _yaw)
	var turn := _yaw - host.facing()
	if turn != _seen_turn:
		_seen_turn = turn
		_me.rotation = turn
	var gp := _clip.get_global_rect()
	if gp.position != _clip_at:
		_clip_at = gp.position
		_view.clip_to(gp, CORNER)
	var now := Time.get_ticks_msec()
	if now >= _next_ms or _base:
		_next_ms = now + (COLLECT_LITE_MS if _lite else COLLECT_MS)
		_pulse_ms = now + COLLECT_MS
		_collect(p3)
		_layer.queue_redraw()
	elif _pulse and now >= _pulse_ms:
		_pulse_ms = now + COLLECT_MS
		_paint()
		_layer.queue_redraw()
	elif (_at - _rd_p).length() * _zoom > REDRAW_PX or absf(angle_difference(_rd_yaw, _yaw)) > REDRAW_YAW \
			or _rd_zoom != _zoom or (scan and bool(ss.get("wave_on"))):
		_layer.queue_redraw()
	pf14e_us += Time.get_ticks_usec() - t0


func _collect(p3: Vector3) -> void:
	var r := SIZE * 0.5 / _zoom * 1.45      # 方块转起来，角上比边上远
	_list = Marks.collect(_batch, Rect2(_at - Vector2(r, r), Vector2(r, r) * 2.0), true, p3, host.explore.is_open)
	_paint()
	_tell()


## 图案在这里画好，各画在原点；之后转镜头、走动只挪位置
func _paint() -> void:
	_pen = MapPen.new()
	_pulse = false
	var t := float(Time.get_ticks_msec()) / 1000.0
	for m: Marks.Mark in _list:
		var trk := m.id != "" and m.id == Marks.tracked
		if m.pulse:
			_pulse = true
		var look: Array
		if m.pulse or m.alpha != 1.0:      # 一直在变的不记
			look = _shape_of(m, trk, t)
		else:
			var key := [m.shape, m.icon, m.col, m.size, m.dim, trk]
			var hit: Variant = _looks.get(key)
			if hit == null:
				if _looks.size() >= 96:
					_looks.clear()
				look = _shape_of(m, trk, t)
				_looks[key] = look
			else:
				look = hit
		_pen.group()
		_pen._pts.append_array(look[0])
		_pen._uvs.append_array(look[1])
		_pen._cols.append_array(look[2])


## 一个标记的图案：[顶点, 贴图坐标, 颜色]
func _shape_of(m: Marks.Mark, trk: bool, t: float) -> Array:
	var pen := MapPen.new()
	if trk:
		pen.icon("ring", Vector2.ZERO, m.size + 13.0, Color(1, 1, 1, 0.95))
	pen.mark(m, Vector2.ZERO, 1.0, t)
	return [pen._pts, pen._uvs, pen._cols]


## 收进圆角方块里（离边 inset 像素）；q 从中心算起
static func _rim(q: Vector2, inset: float) -> Vector2:
	var h := SIZE * 0.5 - inset
	var k := maxf(absf(q.x), absf(q.y)) / h
	if k > 1.0:
		q /= k
	var r := maxf(CORNER - inset, 2.0)
	var c := Vector2(signf(q.x), signf(q.y)) * (h - r)
	if absf(q.x) > absf(c.x) and absf(q.y) > absf(c.y) and (q - c).length() > r:
		q = c + (q - c).normalized() * r
	return q


func _draw_marks() -> void:
	var t0 := Time.get_ticks_usec()
	pf14e_draws += 1
	_rd_p = _at
	_rd_yaw = _yaw
	_rd_zoom = _zoom
	var mid := Vector2(SIZE, SIZE) * 0.5
	var turn := Transform2D(_yaw, Vector2(_zoom, _zoom), 0.0, Vector2.ZERO)
	var half := SIZE * 0.5
	var spots := PackedVector2Array()
	spots.resize(_list.size())
	for i in _list.size():
		var m := _list[i]
		var q := turn * (Vector2(m.pos.x, m.pos.z) - _at)
		var inset := m.size * 0.5 + 5.0
		if maxf(absf(q.x), absf(q.y)) > half - inset:
			if not m.edge and m.id != Marks.tracked:
				if maxf(absf(q.x), absf(q.y)) > half + m.size:
					q = Vector2(1.0e5, 0.0)      # 出界了：挪到裁切框外面
			else:
				q = _rim(q, inset)
		elif m.edge:
			q = _rim(q, inset)
		spots[i] = mid + q
	_pen.flush_at(_layer, spots)
	var ss: Variant = mgr.get("shenshi")
	if ss != null and is_instance_valid(ss) and bool(ss.get("wave_on")):
		var w: Array = ss.map_wave()
		if not w.is_empty():
			var c: Vector3 = w[0]
			_layer.draw_arc(mid + turn * (Vector2(c.x, c.z) - _at), maxf(float(w[1]) * _zoom, 1.0), 0.0, TAU, 48, Color(ss.wave_color() as Color, 0.9 * float(w[2])), 2.4, true)
	pf14e_us += Time.get_ticks_usec() - t0


## 底下那枚牌：正在追踪的有多远；没追踪就写最近的撤离点
func _tell() -> void:
	var best: Marks.Mark = null
	var bd := INF
	for m: Marks.Mark in _list:
		if m.id != "" and m.id == Marks.tracked:
			best = m
			bd = (Vector2(m.pos.x, m.pos.z) - _at).length()
			break
		if m.group == "exit" and not m.pulse and mgr.get("no_exits") != true:
			var d := (Vector2(m.pos.x, m.pos.z) - _at).length()
			if d < bd:
				best = m
				bd = d
	var s := ""
	if best != null:
		s = "%s %dm" % ["撤离点" if best.type == "extract" else best.name, int(bd)]
		_chip_icon = best.icon
		_chip_col = best.col
	if s != _chip_txt:
		_chip_txt = s
		_chip.queue_redraw()


# ---------- 只画一次的 ----------

func _draw_me() -> void:
	var pen := MapPen.new()
	pen.icon("arrow", Vector2.ZERO, 27.0, Color(0.03, 0.04, 0.07, 0.95))
	pen.icon("arrow", Vector2(0.0, 0.5), 20.0, Color.WHITE)
	pen.icon("arrow", Vector2(0.0, 1.0), 13.0, VK.ACCENT)
	pen.flush(_me)


func _draw_hint(ci: Control) -> void:
	# 视野：朝上一片渐隐的白扇面。跟着镜头、不跟身体，所以不和箭头画在一起
	var c := Vector2(SIZE, SIZE) * 0.5
	var far := Color(1, 1, 1, 0.0)
	ci.draw_polygon(PackedVector2Array([c, c + Vector2(-42.0, -62.0), c + Vector2(0.0, -75.0), c + Vector2(42.0, -62.0)]),
			PackedColorArray([Color(1, 1, 1, 0.3), far, far, far]))
	# 右下角告诉人能点开
	var q := Vector2(SIZE - 21.0, SIZE - 21.0)
	var pen := HK.Pen.new()
	pen.circle(q, 13.0, Color(Cap.PLATE, 0.86))
	if not touch:
		Cap.flat(pen, "M", q.x, q.y, 16, Cap.TXT, 1)
	pen.flush(ci)
	if touch:
		var ip := MapPen.new()
		ip.icon("map", q, 14.0, Color.WHITE)
		ip.flush(ci)


func _draw_north() -> void:
	var pen := HK.Pen.new()
	pen.circle(Vector2.ZERO, 11.5, Color(Cap.EDGE, 0.95))
	pen.circle(Vector2.ZERO, 9.5, VK.ACCENT)
	Cap.flat(pen, "北", 0.0, 0.0, 13, Cap.TXT, 1)
	pen.flush(_north)


func _draw_chip() -> void:
	if _chip_txt == "":
		return
	var fs := 16
	var f := Cap.font()
	while fs > 11 and f.get_string_size(_chip_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > SIZE - 40.0:
		fs -= 1
	var w := f.get_string_size(_chip_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 44.0
	var r := Rect2(SIZE * 0.5 - w * 0.5, SIZE + 6.0, w, CHIP_H - 5.0)
	var pen := HK.Pen.new()
	pen.poly(Cap.rr(r, 999.0), Color(Cap.PLATE, 0.86))
	Cap.flat(pen, _chip_txt, r.position.x + 28.0, r.get_center().y, fs, Cap.TXT)
	pen.flush(_chip)
	var ip := MapPen.new()
	var q := Vector2(r.position.x + 14.0, r.get_center().y)
	ip.icon("circle", q, 17.0, _chip_col)
	ip.icon(_chip_icon, q, 11.0, Color.WHITE)
	ip.flush(_chip)
