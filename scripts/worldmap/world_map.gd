extends CanvasLayer
## 全屏世界地图（2026-12-28，MAP-01）。点小地图或按 M 打开；再按 M、Esc 或右上角关闭。游戏不暂停。
##   手指：拖动、双指缩放、点标记看详情、长按插点。鼠标：左键拖、滚轮缩放、右键插点。
##   新开的地方先演一遍揭开（地形 → 路 → 楼），演过就记下，下次不演。
## 省的办法：底图只改变换；标记和地名各画在一层上，平移时整层挪，缩放和内容变了才重画；开着时主画面的 3D 停掉。
## 不认识任何玩法：画什么、点了干什么都由 map_markers.gd 里登记的标记给。
## 数据从 host（map_host.gd）拿。故意不写 class_name。

const Cap := preload("res://scripts/vivid/cap.gd")
const HK := preload("res://scripts/vivid/hud_pen.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const MapView := preload("res://scripts/worldmap/map_view.gd")
const MapPen := preload("res://scripts/worldmap/map_pen.gd")
const MapTypes := preload("res://scripts/worldmap/map_types.gd")
const Marks := preload("res://scripts/worldmap/map_markers.gd")

const ZOOM_MAX := 3.6             # 一米最多几个像素
const ZOOM_OPEN := 0.75           # 打开时
const SLOP := 9.0                 # 挪过这么多像素才算拖
const HOLD := 0.5                 # 长按插点
const MARGIN := 220.0             # 标记和地名多画屏幕外这么多，平移时不用重画
const COLLECT := 0.1
const LABEL_ZOOM: Array[float] = [0.0, 0.0, 0.3, 0.7]      # 地名三级：放大到多少才写
const LABEL_FS: Array[int] = [0, 25, 20, 17]

static var showing := false       # 开着没有：小地图停画、触屏层让出触摸都看它

var host: Node
var opens := 0                    # 自检看
var us := 0                       # 探针读：开着时每帧耗时累计（微秒）

var _root: Control
var _view: MapView
var _names: Control
var _marks: Control
var _me: Node2D
var _ui: Control
var _built_for: RefCounted        # 底图换了要重建

# 镜头
var _at := Vector2.ZERO           # 屏幕正中是世界哪里
var _zoom := 1.0
var _zoom_to := 1.0
var _focal := Vector2.ZERO        # 缩放时哪个屏幕点不动
var _zoom_min := 0.1
var _follow := true               # 跟着主角走；一拖就不跟了
var _vel := Vector2.ZERO          # 松手后的惯性（像素 / 秒）
var _vs := Vector2.ZERO

# 标记层、地名层上次画的时候镜头在哪
var _batch := Marks.Batch.new()
var _list: Array[Marks.Mark] = []
var _collect_t := 0.0
var _mk_at := Vector2.INF
var _mk_zoom := 0.0
var _nm_at := Vector2.INF
var _nm_zoom := 0.0
var _nm_stamp := -1
var _name_w := {}

# 手势
const MOUSE := 1 << 40            # 鼠标在 _pts 里的编号：手指编号是任意 32 位整数，正负都有，要避开
var _pts := {}                    # 指头编号 → 现在在哪
var _start := Vector2.ZERO
var _start_ms := 0
var _moved := false
var _held := false
var _ui_down := ""                # 按着哪颗按钮

# 界面
var _hits: Array[Array] = []      # [编号, 矩形]
var _groups: Array[String] = []   # 这一关出现过的标记类别
var _off := {}                    # 关掉的类别
var _sel := {}                    # 选中的标记
var _sel_txt := ""
var _wave := 1.0
var _wave_k := 0.0                # 一秒走多少
var _share0 := 0.0
var _share_txt := ""
var _gain_t := 0.0
var _mouse := Input.MOUSE_MODE_VISIBLE
var _off_3d := false
var _tw: Tween
var _head_w := 0.0                # 页名那块占到多宽


func _init() -> void:
	layer = 58
	process_mode = Node.PROCESS_MODE_ALWAYS      # 别处暂停游戏时要能自己收起来


func _ready() -> void:
	visible = false
	add_to_group(&"drop_press")
	_root = _full(Control.new(), self)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP      # 底下的界面收不到悬停和点击
	_names = _full(Control.new(), _root)
	_names.draw.connect(_draw_names)
	_marks = _full(Control.new(), _root)
	_marks.draw.connect(_draw_marks)
	_me = Node2D.new()
	_me.draw.connect(_draw_me)
	_root.add_child(_me)
	_ui = _full(Control.new(), _root)
	_ui.draw.connect(_draw_ui)
	set_process(false)
	set_process_input(false)


func _full(c: Control, to: Node) -> Control:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	to.add_child(c)
	return c


# ====================================================================
# 开 / 关
# ====================================================================

func open() -> void:
	if showing:
		return
	showing = true
	opens += 1
	visible = true
	if _built_for != host.sheet:
		_built_for = host.sheet
		if _view != null:
			_view.queue_free()
		_view = MapView.new()
		_view.build(host.sheet, host.explore, host.rings())
		_root.add_child(_view)
		_root.move_child(_view, 0)
	_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_pts.clear()
	_ui_down = ""
	_sel = {}
	_groups.clear()
	_follow = true
	_vel = Vector2.ZERO
	_vs = Vector2.ZERO
	_measure()
	var me: Vector2 = _my_pos()
	_at = me
	_zoom_to = clampf(ZOOM_OPEN, _zoom_min, ZOOM_MAX)
	_focal = _vs * 0.5
	# 有新开的地方：先把那一整片放进画面再演
	_share0 = _shown_share()
	var secs: float = host.explore.plan(me)
	_wave = 1.0
	_gain_t = 0.0
	if secs > 0.0:
		_wave = 0.0
		_wave_k = 1.0 / secs
		var r: Rect2 = (host.explore.fresh_rect as Rect2).expand(me)
		_zoom_to = clampf(minf(_vs.x / (r.size.x + 160.0), _vs.y / (r.size.y + 160.0)), _zoom_min, 1.4)
		_at = r.get_center()
		_follow = false
	_view.mat.set_shader_parameter("wave", _wave)
	_zoom = _zoom_to * 1.22
	_collect_t = 0.0
	_nm_at = Vector2.INF
	_ui.queue_redraw()
	_fade(1.0, 0.2, _hide_3d)
	set_process(true)
	set_process_input(true)
	_process(0.0)


## now = 立刻关（离开关卡时）
func shut(now := false) -> void:
	if not showing:
		return
	showing = false
	set_process(false)
	set_process_input(false)
	host.explore.commit()
	host.explore.save()
	_show_3d()
	Input.mouse_mode = _mouse
	if now:
		if _tw != null:
			_tw.kill()
		visible = false
	else:
		_fade(0.0, 0.14, func() -> void: visible = false)


func _exit_tree() -> void:
	if showing:
		showing = false
		_show_3d()
		Input.mouse_mode = _mouse


func _fade(to: float, secs: float, then: Callable) -> void:
	if _tw != null:
		_tw.kill()
	else:
		_root.modulate.a = 0.0
	_tw = _root.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_tw.tween_property(_root, "modulate:a", to, secs)
	_tw.tween_callback(then)


## 地图不透明，盖着的 3D 不用画。别人已经关了的不动，关页时也不替人家打开
func _hide_3d() -> void:
	var vp := get_viewport()
	if showing and not vp.disable_3d:
		vp.disable_3d = true
		_off_3d = true


func _show_3d() -> void:
	if _off_3d:
		_off_3d = false
		var vp := get_viewport()
		if vp != null:
			vp.disable_3d = false


# ====================================================================
# 坐标
# ====================================================================

func _my_pos() -> Vector2:
	var p: Node3D = host.player()
	return Vector2(p.global_position.x, p.global_position.z) if p != null else _at


func to_screen(w: Vector2) -> Vector2:
	return (w - _at) * _zoom + _vs * 0.5


func to_world(px: Vector2) -> Vector2:
	return (px - _vs * 0.5) / _zoom + _at


func _measure() -> void:
	var vs := _root.get_viewport_rect().size
	if vs == _vs:
		return
	_vs = vs
	var r: Rect2 = host.sheet.rect
	_zoom_min = minf(minf(vs.x / r.size.x, vs.y / r.size.y) * 0.94, ZOOM_OPEN)
	_mk_at = Vector2.INF
	_nm_at = Vector2.INF
	_ui.queue_redraw()


# ====================================================================
# 每帧
# ====================================================================

func _process(dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	if host.player() == null or get_tree().paused:
		shut()
		return
	_measure()
	_step_hold()
	_step_camera(dt)
	_step_wave(dt)
	_view.look(_at, _vs * 0.5, _zoom)
	_me.position = to_screen(_my_pos())
	_me.rotation = -float(host.facing())
	# 开着图时又走到的新地方已经当场淡入了，不用下次再演一遍
	if _wave >= 1.0 and host.explore.has_new():
		host.explore.commit()
	_collect_t -= dt
	if _collect_t <= 0.0:
		_collect_t = COLLECT
		_collect()
		_mk_at = Vector2.INF
	if _mk_zoom != _zoom or (_mk_at - _at).length() * _zoom > MARGIN * 0.8:
		_marks.position = Vector2.ZERO
		_marks.queue_redraw()
		_mk_at = _at
		_mk_zoom = _zoom
	else:
		_marks.position = (_mk_at - _at) * _zoom
	if _nm_zoom != _zoom or _nm_stamp != host.explore.stamp or (_nm_at - _at).length() * _zoom > MARGIN * 0.8:
		_names.position = Vector2.ZERO
		_names.queue_redraw()
		_nm_at = _at
		_nm_zoom = _zoom
		_nm_stamp = host.explore.stamp
	else:
		_names.position = (_nm_at - _at) * _zoom
	_tell()
	us += Time.get_ticks_usec() - t0


func _step_camera(dt: float) -> void:
	if _follow:
		var me := _my_pos()
		var d := me - _at
		_at = me if d.length() * _zoom < 1.0 else _at + d * (1.0 - exp(-dt * 9.0))
	elif _vel != Vector2.ZERO and _pts.is_empty():
		_at -= _vel * dt / _zoom
		_vel *= exp(-dt * 5.0)
		if _vel.length() < 12.0:
			_vel = Vector2.ZERO
	if _zoom != _zoom_to:
		var z := _zoom_to if absf(_zoom / _zoom_to - 1.0) < 0.002 else lerpf(_zoom, _zoom_to, 1.0 - exp(-dt * 13.0))
		_set_zoom(z, _vs * 0.5 if _follow else _focal)
	_pen_in()


## 屏幕上 px 那一点保持不动
func _set_zoom(z: float, px: Vector2) -> void:
	var w := to_world(px)
	_zoom = z
	_at = w - (px - _vs * 0.5) / _zoom


## 屏幕正中不出地图
func _pen_in() -> void:
	var r: Rect2 = host.sheet.rect
	if host.sheet.ready:
		_at = _at.clamp(r.position, r.end)


func _step_wave(dt: float) -> void:
	if _wave < 1.0:
		_wave = minf(_wave + dt * _wave_k, 1.0)
		if _collect_t <= dt:      # 地名跟着揭开的地方出来，和标记一个节拍
			_nm_at = Vector2.INF
		_view.mat.set_shader_parameter("wave", _wave)
		if _wave >= 1.0:
			_gain_t = 2.2
			host.explore.commit()
	elif _gain_t > 0.0:
		_gain_t -= dt
		if _gain_t <= 0.0:
			_ui.queue_redraw()


## 演之前那一刻的完成度：演的时候数字从它往上走
func _shown_share() -> float:
	var ex: RefCounted = host.explore
	return ex.shown_share() if ex.on else 1.0


# ====================================================================
# 标记
# ====================================================================

func _collect() -> void:
	var half := (_vs * 0.5 + Vector2(MARGIN, MARGIN)) / _zoom
	var p: Vector3 = (host.player() as Node3D).global_position
	var all := Marks.collect(_batch, Rect2(_at - half, half * 2.0), false, p, _lit)
	_list.clear()
	for m: Marks.Mark in all:
		if m.group != "" and not _groups.has(m.group):
			_groups.append(m.group)
			_ui.queue_redraw()
		if _off.has(m.group) and (m.id == "" or m.id != Marks.tracked):
			continue
		# 正在揭开：站在新地方上的标记等地面出来了再出来
		var q := Vector2(m.pos.x, m.pos.z)
		if _wave < 1.0 and host.explore.is_open(q) and not _lit(q):
			continue
		_list.append(m)


func _lit(p: Vector2) -> bool:
	return host.explore.is_lit(p, _wave)


## 图标在世界地图上放大一点，手指点得中；小点不放大
func _mark_k(m: Marks.Mark) -> float:
	return 1.0 if m.size < 12.0 else (1.0 if _zoom < 0.25 else 1.35)


func _draw_marks() -> void:
	var t0 := Time.get_ticks_usec()
	var pen := MapPen.new()
	var t := float(Time.get_ticks_msec()) / 1000.0
	# 挤在一起的图标只留要紧的：从高到低占位，小点不参与
	var kept: Array[Marks.Mark] = []
	for i in range(_list.size() - 1, -1, -1):
		var m := _list[i]
		m.at = to_screen(Vector2(m.pos.x, m.pos.z))
		if m.size < 12.0 or m.type == "pin":
			continue
		var r := m.size * _mark_k(m)
		for o: Marks.Mark in kept:
			if o.at.distance_squared_to(m.at) < pow((r + o.size * _mark_k(o)) * 0.36, 2.0):
				m.at = Vector2.INF
				break
		if m.at != Vector2.INF:
			kept.append(m)
	for m: Marks.Mark in _list:
		if m.at == Vector2.INF or _covered(m.at):
			continue
		var k := _mark_k(m)
		if m.id != "" and m.id == Marks.tracked:
			pen.icon("ring", _eye(m, k), m.size * k + 16.0, Color(1, 1, 1, 0.95))
		pen.mark(m, m.at, k, t)
	if not _sel.is_empty():
		var q := to_screen(_sel["at"])
		pen.icon("ring", q - Vector2(0.0, float(_sel["lift"])), float(_sel["d"]) + 12.0 + 3.0 * sin(t * 5.0), VK.LIME)
	pen.flush(_marks)
	us += Time.get_ticks_usec() - t0


## 被左上角的页名挡着的不画：牌子半透，图标透出来很脏
func _covered(p: Vector2) -> bool:
	return p.y < 76.0 and p.x < _head_w


## 看上去的中心：图钉的尖对着地点，身子在上面
func _eye(m: Marks.Mark, k: float) -> Vector2:
	return m.at - Vector2(0.0, m.size * k * 0.5 if m.shape == "pin" else 0.0)


func _draw_names() -> void:
	var t0 := Time.get_ticks_usec()
	var f := Cap.font()
	var taken: Array[Rect2] = []
	var pen := HK.Pen.new()
	var view := Rect2(Vector2.ZERO, _vs).grow(MARGIN)
	for rank in range(1, 4):
		if _zoom < LABEL_ZOOM[rank]:
			break
		var fs := LABEL_FS[rank]
		for q: Dictionary in host.sheet.places:
			if int(q["rank"]) != rank or not _lit(q["at"]):
				continue
			var c := to_screen(q["at"])
			if not view.has_point(c):
				continue
			var s := str(q["name"])
			var w: float = _name_w.get(s, 0.0)      # 量字宽比画还贵，缩放时每帧都要用，记下来
			if w == 0.0:
				w = f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				_name_w[s] = w
			var box := Rect2(c - Vector2(w * 0.5 + 6.0, float(fs) * 0.7), Vector2(w + 12.0, float(fs) * 1.4))
			var free := true
			for o: Rect2 in taken:
				if o.intersects(box):
					free = false
					break
			if free:
				taken.append(box)
				Cap.text(pen, s, c.x, c.y, fs, Color(1, 1, 1, [0.0, 0.96, 0.86, 0.74][rank]), 1)
	pen.flush(_names)
	us += Time.get_ticks_usec() - t0


func _draw_me() -> void:
	var pen := MapPen.new()
	pen.icon("glow", Vector2.ZERO, 92.0, Color(VK.LIME, 0.5))
	pen.icon("arrow", Vector2.ZERO, 40.0, Color(0.03, 0.04, 0.07, 0.95))
	pen.icon("arrow", Vector2(0.0, 0.5), 31.0, Color.WHITE)
	pen.icon("arrow", Vector2(0.0, 1.5), 21.0, VK.ACCENT)
	pen.flush(_me)


# ====================================================================
# 界面
# ====================================================================

func _draw_ui() -> void:
	_hits.clear()
	var pen := HK.Pen.new()
	var ip := MapPen.new()
	# 左上：地名 + 探索了多少
	var title := str(host.sheet.title) if host.sheet.title != "" else "地图"
	var tw := Cap.font().get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 27).x
	var hw := 60.0 + 18.0 + tw + 30.0
	var hc := Cap.header(pen, Vector2(22.0, 18.0), title, 60.0, hw)
	ip.icon("map", hc, 30.0, Color.WHITE)
	_head_w = 22.0 + hw
	if host.explore.on:
		var x := 22.0 + hw + 14.0
		var gain := roundi((host.explore.share() - _share0) * 100.0)
		var grow := _gain_t > 0.0 and gain > 0
		var r := Rect2(x, 24.0, 148.0 + (62.0 if grow else 0.0), 48.0)
		_head_w = r.end.x
		Cap.pill(pen, r)
		Cap.flat(pen, "已探索", x + 22.0, 48.0, 20, Cap.TXT_SUB)
		Cap.flat(pen, _share_txt, x + 90.0, 48.0, 22, Cap.TXT)
		if grow:
			Cap.flat(pen, "+%d%%" % gain, r.end.x - 20.0, 48.0, 22, VK.TEAL, 2)
	# 右上：关
	_disc(pen, ip, "close", Vector2(_vs.x - 54.0, 48.0), 30.0, "close")
	# 右下：放大、缩小、回到自己
	_disc(pen, ip, "in", Vector2(_vs.x - 56.0, _vs.y - 214.0), 32.0, "plus", _zoom_to < ZOOM_MAX * 0.99)
	_disc(pen, ip, "out", Vector2(_vs.x - 56.0, _vs.y - 138.0), 32.0, "minus", _zoom_to > _zoom_min * 1.01)
	_disc(pen, ip, "me", Vector2(_vs.x - 56.0, _vs.y - 56.0), 34.0, "focus")
	# 左下：看哪几类标记
	var i := 0
	for g: Array in MapTypes.GROUPS:
		if not _groups.has(str(g[0])):
			continue
		var c := Vector2(56.0 + 70.0 * float(i), _vs.y - 56.0)
		var on := not _off.has(str(g[0]))
		_disc(pen, ip, "g:" + str(g[0]), c, 29.0, str(g[1]), on)
		i += 1
	# 地图数据出处：关卡里那行字这会儿被盖着
	if host.sheet.credit != "":
		Cap.flat(pen, host.sheet.credit, _vs.x * 0.5, _vs.y - 14.0, 12, Color(1, 1, 1, 0.45), 1)
	if not _sel.is_empty():
		_draw_card(pen, ip)
	pen.flush(_ui)
	ip.flush(_ui)


## 圆钮；on = false 画暗（到头了、关掉的类别）
func _disc(pen: HK.Pen, ip: MapPen, id: String, c: Vector2, rad: float, icon: String, on := true) -> void:
	if _ui_down == id:
		pen.circle(c, rad + 5.0, Color(Cap.EDGE, 0.42))
		pen.circle(c, rad, VK.ACCENT)
	else:
		Cap.disc(pen, c, rad)
	ip.icon(icon, c, rad * 0.92, Color(1, 1, 1, 1.0 if on or _ui_down == id else 0.3))
	_hits.append([id, Rect2(c - Vector2(rad, rad), Vector2(rad, rad) * 2.0).grow(5.0)])


## 点开的标记：名字、多远、能做什么
func _draw_card(pen: HK.Pen, ip: MapPen) -> void:
	var acts: Array[Array] = []
	if str(_sel["action"]) != "":
		acts.append(["act", str(_sel["action"]), "main"])
	acts.append(["track", "取消追踪" if _tracking() else "追踪", "normal" if not acts.is_empty() or _tracking() else "main"])
	if str(_sel["type"]) == "pin":
		acts.append(["drop", "移除", "normal"])
	var bw := 128.0
	var nw := Cap.font().get_string_size(str(_sel["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 25).x
	var w := 88.0 + maxf(nw, 90.0) + 26.0 + (bw + 12.0) * float(acts.size()) + 12.0
	var r := Rect2(_vs.x * 0.5 - w * 0.5, _vs.y - 116.0, w, 80.0)
	Cap.pill(pen, r, 1.0, 0.94)
	_hits.append(["card", r])
	var c := Vector2(r.position.x + 44.0, r.get_center().y)
	ip.icon("circle", c, 50.0, _sel["col"])
	ip.icon(str(_sel["icon"]) if str(_sel["icon"]) != "" else "target", c, 30.0, Color.WHITE)
	Cap.flat(pen, str(_sel["name"]), r.position.x + 88.0, c.y - 15.0, 25, Cap.TXT)
	Cap.flat(pen, _sel_txt, r.position.x + 88.0, c.y + 17.0, 20, Cap.TXT_SUB)
	var x := r.end.x - 12.0 - (bw + 12.0) * float(acts.size()) + 6.0
	for a: Array in acts:
		var br := Rect2(x, c.y - 29.0, bw, 58.0)
		Cap.button(pen, br, str(a[1]), 21, str(a[2]), _ui_down == str(a[0]))
		_hits.insert(0, [str(a[0]), br])
		x += bw + 12.0


## 会变的字：变了才重画
func _tell() -> void:
	var k := smoothstep(0.35, 1.0, _wave)
	var s := "%d%%" % roundi(lerpf(_share0, host.explore.share(), k) * 100.0) if host.explore.on else ""
	var d := ""
	if not _sel.is_empty():
		var m := Marks.find(str(_sel["id"]))
		if m != null:
			var p: Variant = Marks.place_of(m)
			if p is Vector3:
				_sel["at"] = Vector2((p as Vector3).x, (p as Vector3).z)
		d = "%d 米" % int((_sel["at"] as Vector2).distance_to(_my_pos()))
	if s != _share_txt or d != _sel_txt:
		_share_txt = s
		_sel_txt = d
		_ui.queue_redraw()


func _tracking() -> bool:
	return str(_sel["id"]) != "" and str(_sel["id"]) == Marks.tracked


# ====================================================================
# 操作
# ====================================================================

func _input(e: InputEvent) -> void:
	if e is InputEventKey:
		var k := e as InputEventKey
		if k.pressed and not k.echo and (k.physical_keycode == KEY_M or k.keycode == KEY_ESCAPE):
			shut()
			get_viewport().set_input_as_handled()
		return
	if e is InputEventScreenTouch:
		var t := e as InputEventScreenTouch
		if t.canceled:
			drop()
		else:
			_touch(t.index, t.position, t.pressed)
	elif e is InputEventScreenDrag:
		_slide((e as InputEventScreenDrag).index, (e as InputEventScreenDrag).position, (e as InputEventScreenDrag).velocity)
	elif e is InputEventMagnifyGesture:
		_zoom_by((e as InputEventMagnifyGesture).factor, (e as InputEventMagnifyGesture).position, true)
	elif e is InputEventPanGesture:
		_follow = false
		_at += (e as InputEventPanGesture).delta * 14.0 / _zoom
	elif e is InputEventMouse:
		if e.device != InputEvent.DEVICE_ID_EMULATION:      # 第一根手指系统还会再发一份假鼠标，不认
			_mouse_event(e)
	else:
		return
	get_viewport().set_input_as_handled()


func _mouse_event(e: InputEvent) -> void:
	var b := e as InputEventMouseButton
	if b == null:
		var mv := e as InputEventMouseMotion
		if mv != null and _pts.has(MOUSE):
			_slide(MOUSE, mv.position, mv.velocity)
		return
	match b.button_index:
		MOUSE_BUTTON_LEFT:
			_touch(MOUSE, b.position, b.pressed)
		MOUSE_BUTTON_RIGHT:
			if b.pressed and _hit(b.position) == "":
				_plant(b.position)
		MOUSE_BUTTON_WHEEL_UP:
			if b.pressed:
				_zoom_by(1.22, b.position)
		MOUSE_BUTTON_WHEEL_DOWN:
			if b.pressed:
				_zoom_by(1.0 / 1.22, b.position)


func _hit(p: Vector2) -> String:
	for h: Array in _hits:
		if (h[1] as Rect2).has_point(p):
			return str(h[0])
	return ""


func _touch(i: int, p: Vector2, down: bool) -> void:
	if down:
		if _pts.is_empty():
			_ui_down = _hit(p)
			if _ui_down != "":
				_pts[i] = p
				_ui.queue_redraw()
				return
			_moved = false
			_held = false
			_start = p
			_start_ms = Time.get_ticks_msec()
		_vel = Vector2.ZERO
		_pts[i] = p
		if _pts.size() > 1:
			_moved = true
		return
	if not _pts.has(i):
		return
	_pts.erase(i)
	if _ui_down != "":
		var id := _ui_down
		_ui_down = ""
		_ui.queue_redraw()
		if _hit(p) == id:
			_do(id)
		return
	if _pts.is_empty() and not _moved and not _held:
		_pick(p)
	elif not _pts.is_empty():
		_vel = Vector2.ZERO


## 松开传不到了（断线层盖上来、切到别的窗口）：全放掉，不算点。不然留着的那根会让下一下变成两根手指在捏
func drop() -> void:
	_pts.clear()
	_ui_down = ""
	_vel = Vector2.ZERO
	_ui.queue_redraw()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED] and is_node_ready():
		drop()


func _slide(i: int, p: Vector2, vel: Vector2) -> void:
	if not _pts.has(i) or _ui_down != "":
		return
	var old: Vector2 = _pts[i]
	if not _moved:
		if _held or p.distance_to(_start) < SLOP:
			return
		_moved = true
	_pts[i] = p
	_follow = false
	if _pts.size() == 1:
		_at -= (p - old) / _zoom
		_vel = vel.limit_length(4200.0)
		return
	# 两根手指：两指中点跟着走，间距变多少就缩放多少
	_vel = Vector2.ZERO
	var ks := _pts.keys()
	if not i in [ks[0], ks[1]]:
		return
	var other: Vector2 = _pts[ks[1] if ks[0] == i else ks[0]]
	var m0 := (old + other) * 0.5
	var m1 := (p + other) * 0.5
	_at -= (m1 - m0) / _zoom
	var k := maxf(p.distance_to(other), 24.0) / maxf(old.distance_to(other), 24.0)
	_set_zoom(clampf(_zoom * k, _zoom_min, ZOOM_MAX), m1)
	_zoom_to = _zoom


func _step_hold() -> void:
	if _pts.size() == 1 and _ui_down == "" and not _moved and not _held and Time.get_ticks_msec() - _start_ms > int(HOLD * 1000.0) and not _pts.has(MOUSE):
		_held = true
		_plant(_start)


func _zoom_by(k: float, px: Vector2, now := false) -> void:
	_focal = px
	_vel = Vector2.ZERO
	if px.distance_to(_vs * 0.5) > 1.0:
		_follow = false
	_zoom_to = clampf(_zoom_to * k, _zoom_min, ZOOM_MAX)
	if now:
		_set_zoom(_zoom_to, px)
	_ui.queue_redraw()


func _do(id: String) -> void:
	match id:
		"close":
			shut()
		"in":
			_zoom_by(1.6, _vs * 0.5)
		"out":
			_zoom_by(1.0 / 1.6, _vs * 0.5)
		"me":
			_follow = true
			_vel = Vector2.ZERO
			if _zoom_to < 0.4:
				_zoom_to = clampf(ZOOM_OPEN, _zoom_min, ZOOM_MAX)
		"track":
			# 怪、箱子这类没有编号的跟不住：在那儿插个点来追
			if str(_sel["id"]) == "":
				_plant(to_screen(_sel["at"]))
			Marks.track(str(_sel["id"]))
		"drop":
			host.drop_pin(str(_sel["id"]))
			_sel = {}
		"act":
			var m := Marks.find(str(_sel["id"]))
			if m != null and m.on_tap.is_valid():
				m.on_tap.call(m.id)
		_:
			if id.begins_with("g:"):
				var g := id.trim_prefix("g:")
				if not _off.erase(g):
					_off[g] = true
	_collect_t = 0.0
	_ui.queue_redraw()


func _pick(p: Vector2) -> void:
	var best: Marks.Mark = null
	var bd := 34.0
	var shift := _marks.position      # 标记层平移过，画的时候记的位置要跟着挪
	for m: Marks.Mark in _list:
		if m.at == Vector2.INF or _covered(m.at):
			continue
		var d := (_eye(m, _mark_k(m)) + shift).distance_to(p)
		if d <= bd:                   # 一样近的取后画的（在上面的）
			bd = d
			best = m
	if best != null and best.direct and best.on_tap.is_valid():
		best.on_tap.call(best.id)
		return
	_select(best)


func _select(m: Marks.Mark) -> void:
	_sel = {}
	if m != null:
		var d := m.size * _mark_k(m)
		_sel = {"id": m.id, "type": m.type, "name": m.name if m.name != "" else "标记", "icon": m.icon, "col": m.col,
				"action": m.action if m.on_tap.is_valid() else "", "at": Vector2(m.pos.x, m.pos.z), "d": d, "lift": d * 0.5 if m.shape == "pin" else 0.0}
	_sel_txt = ""
	_mk_at = Vector2.INF
	_ui.queue_redraw()


func _plant(px: Vector2) -> void:
	var id: String = host.add_pin(to_world(px))
	_off.erase("pin")
	_collect_t = 0.0
	_select(Marks.find(id))
