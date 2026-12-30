extends Node2D
## 切换盘：一张圆盘，焦点在正中，别的可选项按蜂窝排在四周，滑动整片图标来挑（2026-12-28，规范 docs/10 第 5 节「切换盘」）。
## 节点原点 = 盘心。这里只管排布、滑动和画；有哪些项由 source 回调给（switch_opts.gd 的 build），选中以后做什么归调用方。
##   · 只有能用的项（ok）能当焦点；锁着 / 冷却中的压暗、排在外圈，滑过去也不会停在它上面。
##   · +N = 还有几个能用的没落在焦点和它周围那一圈里，跟着可选项实时变；胶囊挂在盘沿、指着它们在的方向。
##   · 越靠盘沿越小、越淡、越虚。虚化是取图标的低一级缩略图（shaders/vivid/soft_icon.gdshader），不读屏幕。
## 性能：收着不跑 _process、不画；开着时只有东西动了才重画。
## 用法：open(source, 盘心) → drag(位移) / flick(速度) / step(±1) / tap(相对盘心的点) → 读 focus → close()。
## 故意不写 class_name：const PickWheel := preload("res://scripts/vivid/pick_wheel.gd")

const VK := preload("res://scripts/vivid/vk.gd")
const HK := preload("res://scripts/vivid/hud_pen.gd")
const Cap := preload("res://scripts/vivid/cap.gd")
const Sfx := preload("res://scripts/sfx.gd")
const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const SOFT := preload("res://shaders/vivid/soft_icon.gdshader")

const RAD := 198.0               # 盘的半径
const CELL := 94.0               # 两颗图标隔多远
const R_MID := 47.0              # 焦点那颗 / 旁边一圈 / 盘沿的半径
const R_RING := 32.0
const R_EDGE := 17.0
const GAIN := 1.35               # 手指滑 1 像素，图标走几像素
const FLICK := 0.14              # 松手时按现在的速度再往前冲这么多秒
const NEXT := CELL * 1.3         # 离焦点这么近算「看得见的那一圈」
const REFRESH := 0.1             # 多久问一次可选项
const NOTE_T := 1.3              # 「为什么不能用」停多久
const DISC := Color(0.173, 0.196, 0.267)      # 图标底（和触屏圆钮同色）

static var _cells: Array[Vector2] = []
static var _icons := {}          # 路径 → Texture2D（没有这张图存 null）

var live := false
var focus := ""                  # 正中那一项的 id（"" = 没有一项能用）
var more := 0                    # +N 的 N
var dragging := false
var idle := 0.0                  # 多久没碰过了

var _source: Callable
var _opts: Array = []
var _by := {}                    # id → 可选项
var _cell := {}                  # id → 蜂窝里的位置
var _pos := {}                   # id → 现在画在哪（重排时滑过去）
var _pan := Vector2.ZERO         # 蜂窝上正对盘心的点
var _t := 0.0
var _k := 0.0                    # 展开 0 → 1
var _dir := 0.0                  # +N 胶囊的方位
var _note := ""
var _note_t := 0.0
var _load_n := 0                 # 这一帧新载了几张图
var _back: Node2D
var _discs: Node2D
var _art: Node2D
var _front: Node2D


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_back = _layer(_draw_back)
	_discs = _layer(_draw_discs)
	_art = _layer(_draw_art)
	_front = _layer(_draw_front)
	var m := ShaderMaterial.new()
	m.shader = SOFT
	_art.material = m
	visible = false


## 建好先画两帧几乎看不见的：着色器和图标在进场时备好，头一次打开不卡
func _ready() -> void:
	set_process(false)      # 要写在这里：进场时引擎会按「有没有 _process」把它重新打开
	_opts = [{"id": "", "img": "res://assets/ui/touch/w_fist.png", "ok": true, "tier": -1, "num": "", "lock": "", "why": ""}]
	_pos = {"": Vector2.ZERO}
	modulate.a = 0.02
	visible = true
	_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	if not live:
		visible = false


func _layer(fn: Callable) -> Node2D:
	var n := Node2D.new()
	n.draw.connect(fn)
	add_child(n)
	return n


## 蜂窝第 i 格：一圈一圈往外；同一圈先左右、再上下（横着滑最顺手）
static func cell(i: int) -> Vector2:
	if _cells.is_empty():
		var tmp: Array = []
		for q in range(-5, 6):
			for r in range(-5, 6):
				var ring := maxi(maxi(absi(q), absi(r)), absi(q + r))
				if ring <= 5:
					tmp.append([ring, Vector2(float(q) + float(r) * 0.5, float(r) * 0.8660254) * CELL])
		tmp.sort_custom(func(a: Array, b: Array) -> bool:
			var u: Vector2 = a[1]
			var v: Vector2 = b[1]
			if a[0] != b[0]:
				return int(a[0]) < int(b[0])
			if absf(absf(u.y) - absf(v.y)) > 1.0:
				return absf(u.y) < absf(v.y)
			if absf(u.y - v.y) > 1.0:
				return u.y < v.y
			return u.x > v.x)
		for e: Array in tmp:
			_cells.append(e[1])
	return _cells[mini(i, _cells.size() - 1)]


# ---------- 开关 / 操作 ----------

func open(source: Callable, center: Vector2) -> void:
	_source = source
	position = center
	live = true
	dragging = false
	idle = 0.0
	focus = ""
	more = 0
	_opts = []
	_pos = {}
	_pan = Vector2.ZERO
	_note = ""
	_k = 0.0
	refresh()
	for id: String in _cell:
		_pos[id] = _cell[id]
	_dir = _more_dir()
	visible = true
	set_process(true)
	_place()
	_redraw()
	Sfx.play("ui_tab", -8.0)


func close() -> void:
	if not live:
		return
	live = false
	dragging = false
	set_process(false)
	visible = false


## 手指 / 鼠标按着滑了 v 像素
func drag(v: Vector2) -> void:
	dragging = true
	idle = 0.0
	_pan -= v * GAIN
	_focus_near(true)
	_redraw()


## 松手：按速度再冲一点，然后停在最近的能用的那一项上
func flick(vel := Vector2.ZERO) -> void:
	if dragging:
		_pan -= (vel * GAIN * FLICK).limit_length(CELL * 1.5)
		_focus_near(false)
	dragging = false
	idle = 0.0
	refresh()


## 滚轮：按顺序跳到上 / 下一个能用的
func step(d: int) -> void:
	idle = 0.0
	var ids: Array = usable()
	if ids.is_empty():
		return
	_set_focus(str(ids[posmod(ids.find(focus) + d, ids.size())]))


## 点在盘上（相对盘心）：点中能用的返回它的 id；点中不能用的抖一下、写原因，返回 ""
func tap(at: Vector2) -> String:
	idle = 0.0
	for o: Dictionary in _opts:
		var id := str(o["id"])
		var c: Vector2 = _pos[id] - _pan
		if c.length() > RAD or at.distance_to(c) > maxf(_radius(c.length()) * 1.2, 26.0):
			continue
		if bool(o["ok"]):
			return id
		say_why(id)
		return ""
	return ""


func say_why(id: String) -> void:
	_note = str((_by.get(id, {}) as Dictionary).get("why", ""))
	_note_t = NOTE_T
	Sfx.play("ui_deny", -10.0)
	_front.queue_redraw()


func has_point(at: Vector2) -> bool:
	return live and at.length() <= RAD + 20.0


func usable() -> Array:
	var out: Array = []
	for o: Dictionary in _opts:
		if bool(o["ok"]):
			out.append(str(o["id"]))
	return out


func is_ok(id: String) -> bool:
	return bool((_by.get(id, {}) as Dictionary).get("ok", false))


func opt(id: String) -> Dictionary:
	return _by.get(id, {})


## 这一项现在离盘心多远（自检：往反方向滑这么多 ÷ GAIN 就到它）
func offset_of(id: String) -> Vector2:
	return (_cell[id] as Vector2) - _pan


# ---------- 可选项 / 焦点 ----------

## 重新问一遍可选项。按着滑的时候只更新能不能用，不挪位置（别让图标在手指底下乱跑），松手再重排
func refresh() -> void:
	_t = REFRESH
	var now: Array = _source.call()
	if now == _opts and (dragging or not _stale()):
		return
	_opts = now
	_by = {}
	for o: Dictionary in _opts:
		_by[str(o["id"])] = o
	var same := _by.size() == _cell.size()
	for id: String in _by:
		same = same and _cell.has(id)
	if not dragging or not same:
		_layout()
	if focus == "" or not is_ok(focus):
		if dragging or focus != "":
			_focus_near(dragging)
		else:
			var ids := usable()
			focus = str(ids[0]) if not ids.is_empty() else ""
			_pan = _cell.get(focus, Vector2.ZERO)
	_count()
	_redraw()


func _stale() -> bool:
	for i in _opts.size():
		if _cell.get(str(_opts[i]["id"])) != cell(i):
			return true
	return false


## 按次序分格子。焦点那一项在屏幕上不动，别的滑到新格子
func _layout() -> void:
	var was: Variant = _cell.get(focus)
	_cell = {}
	for i in _opts.size():
		_cell[str(_opts[i]["id"])] = cell(i)
	var shift := Vector2.ZERO
	if was != null and _cell.has(focus):
		shift = (_cell[focus] as Vector2) - (was as Vector2)
	_pan += shift
	var pos := {}
	for id: String in _cell:
		pos[id] = (_pos[id] as Vector2) + shift if _pos.has(id) else _cell[id]
	_pos = pos


## 焦点 = 离盘心最近的能用的那一项（要近出一截才换，免得在两颗中间来回跳）
func _focus_near(clamp_pan: bool) -> void:
	var best := ""
	var bd := INF
	for id: String in usable():
		var d := _pan.distance_to(_cell[id]) - (CELL * 0.08 if id == focus else 0.0)
		if d < bd:
			bd = d
			best = id
	if best != "" and clamp_pan:
		# 滑过头：最多离最近那一项半格多一点，不会滑进一片空的地方
		var c: Vector2 = _cell[best]
		_pan = c + (_pan - c).limit_length(CELL * 0.62)
	_set_focus(best)


func _set_focus(id: String) -> void:
	if id == focus:
		return
	focus = id
	_note_t = 0.0
	if live and id != "":
		Sfx.play("ui_click", -16.0)
	_count()
	_redraw()


func _count() -> void:
	more = 0
	var c: Vector2 = _cell.get(focus, _pan)
	for id: String in usable():
		if c.distance_to(_cell[id]) > NEXT:
			more += 1


## 没露出来的那些能用的大致在哪个方向。盘底留给名字
func _more_dir() -> float:
	var c: Vector2 = _cell.get(focus, _pan)
	var s := Vector2.ZERO
	for id: String in usable():
		var v: Vector2 = _cell[id] - c
		if v.length() > NEXT:
			s += v.normalized()
	if s.length() < 0.2:
		return 0.0
	var a := s.angle()
	if absf(angle_difference(a, PI * 0.5)) < 0.7:
		a = PI * 0.5 + (0.7 if s.x < 0.0 else -0.7)
	return a


# ---------- 每帧 ----------

func _process(dt: float) -> void:
	dt = minf(dt, 0.1)
	idle += dt
	_t -= dt
	if _t <= 0.0:
		refresh()
	var moved := _load_n > 0
	_load_n = 0
	var f := 1.0 - exp(-16.0 * dt)
	if not dragging and focus != "":
		var to: Vector2 = _cell[focus]
		if _pan != to:
			_pan = to if _pan.distance_to(to) < 0.4 else _pan.lerp(to, f)
			moved = true
	for id: String in _pos:
		var c: Vector2 = _cell[id]
		var p: Vector2 = _pos[id]
		if p != c:
			_pos[id] = c if p.distance_to(c) < 0.4 else p.lerp(c, f)
			moved = true
	var a := _more_dir()
	if absf(angle_difference(_dir, a)) > 0.01:
		_dir = lerp_angle(_dir, a, f)
		_front.queue_redraw()
	if _k < 1.0:
		_k = minf(_k + dt / 0.18, 1.0)
		_place()
	if _note_t > 0.0:
		_note_t -= dt
		if _note_t <= 0.0:
			_front.queue_redraw()
	if moved:
		_redraw()


func _place() -> void:
	var u := _k - 1.0
	scale = Vector2.ONE * (0.82 + 0.18 * (1.0 + u * u * (2.2 * u + 1.2)))
	modulate.a = minf(_k * 1.6, 1.0)


func _redraw() -> void:
	_discs.queue_redraw()
	_art.queue_redraw()
	_front.queue_redraw()


# ---------- 画 ----------

## 离盘心 d 处图标多大 / 多实 / 多虚
static func _radius(d: float) -> float:
	if d < CELL:
		return lerpf(R_MID, R_RING, smoothstep(0.0, 1.0, d / CELL))
	return lerpf(R_RING, R_EDGE, clampf((d - CELL) / (RAD - CELL), 0.0, 1.0))


static func _fade(d: float) -> float:
	return (1.0 - smoothstep(CELL * 0.95, RAD * 1.15, d)) * (1.0 - smoothstep(RAD - 12.0, RAD + 4.0, d))      # 盘沿留一点虚影，出了盘沿就没有


static func _blur(d: float) -> float:
	return smoothstep(CELL * 1.02, RAD * 0.92, d)


static func _dim(o: Dictionary) -> float:
	return 1.0 if bool(o["ok"]) else 0.36


func _tex(path: String) -> Texture2D:
	if not _icons.has(path):
		if _load_n >= 2:
			_load_n += 1
			return null      # 一帧最多现载两张，别的下一帧再说
		_load_n += 1
		_icons[path] = load(path) if ResourceLoader.exists(path) else null
	return _icons[path]


func _draw_back() -> void:
	var p := HK.Pen.new()
	p.radial(Vector2.ZERO, RAD - 1.0, RAD + 20.0, Color(Cap.PLATE, 0.5), Color(Cap.PLATE, 0.0))
	p.circle(Vector2.ZERO, RAD, Color(Cap.PLATE, 0.84))
	p.radial(Vector2.ZERO, 0.0, RAD * 0.8, Color(DISC, 0.42), Color(DISC, 0.0))
	p.draw_arc(Vector2.ZERO, RAD, 0.0, TAU, 0, Color(1, 1, 1, 0.16), 2.0)
	p.flush(_back)


func _draw_discs() -> void:
	var p := HK.Pen.new()
	for o: Dictionary in _opts:
		var id := str(o["id"])
		var c: Vector2 = _pos[id] - _pan
		var d := c.length()
		var a := _fade(d)
		if a <= 0.05:
			continue
		var r := _radius(d)
		var ok := bool(o["ok"])
		var fill := DISC.lightened(0.1) if ok else DISC.darkened(0.25)
		if int(o["tier"]) >= 0:
			fill = InhDefs.tier_col(int(o["tier"])).darkened(0.42 if ok else 0.7)
		var soft := _blur(d) * r * 0.55
		if soft > 0.8:
			# 靠边的底片边缘化开，和图标一起虚下去
			p.circle(c, maxf(r - soft, 1.0), Color(fill, a * 0.9))
			p.radial(c, maxf(r - soft, 1.0), r + soft * 0.6, Color(fill, a * 0.9), Color(fill, 0.0))
		else:
			p.circle(c, r, Color(fill, a * 0.95))
			if id != focus:
				p.draw_arc(c, r, 0.0, TAU, 0, Color(1, 1, 1, (0.5 if ok else 0.16) * a), 1.8)
		if id == focus:
			p.radial(c, r * 0.96, r * 1.34, Color(VK.ACCENT, 0.7), Color(VK.ACCENT, 0.0))
			p.draw_arc(c, r + 3.0, 0.0, TAU, 0, VK.LIME, 5.0)
			p.draw_arc(c, r + 3.0, 0.0, TAU, 0, VK.WHITE, 2.4)
	p.flush(_discs)


## 图标层：材质只有一份，每张图的「虚 / 暗 / 透明」走顶点色（见 soft_icon.gdshader）
func _draw_art() -> void:
	for o: Dictionary in _opts:
		var c: Vector2 = _pos[str(o["id"])] - _pan
		var d := c.length()
		var a := _fade(d)
		if a <= 0.05:
			continue
		var t := _tex(str(o["img"]))
		if t == null:
			continue
		var s := _radius(d) * (1.62 if int(o["tier"]) < 0 else 1.78)
		var dim := _dim(o)
		_art.draw_texture_rect(t, Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)), false,
				Color(_blur(d), 1.0 if bool(o["ok"]) else 0.55, 0.0, a * (dim if str(o["num"]) == "" and str(o["lock"]) == "" else dim * 0.6)))


func _draw_front() -> void:
	var p := HK.Pen.new()
	for o: Dictionary in _opts:
		if bool(o["ok"]):
			continue
		var c: Vector2 = _pos[str(o["id"])] - _pan
		var d := c.length()
		var a := _fade(d)
		if a <= 0.25:
			continue
		var r := _radius(d)
		if str(o["lock"]) != "":
			HK.lock(p, c, r, str(o["lock"]), Color(1, 1, 1, a))
		elif float(o["cd"]) > 0.0:
			HK.cd_sector(p, c, r * 0.98, float(o["cd"]), Color(0.04, 0.047, 0.086, 0.5 * a), Color(0, 0, 0, 0))
			if str(o["num"]) != "":
				HK.glyph(p, c, str(o["num"]), int(r * 0.86), Color(VK.LIME, a))
	# 盘沿一圈往里压暗：外圈的图标像沉进盘里
	p.radial(Vector2.ZERO, RAD * 0.7, RAD, Color(Cap.PLATE, 0.0), Color(Cap.PLATE, 0.72))
	var fo: Dictionary = _by.get(focus, {})
	if bool(fo.get("cur", false)):
		_check(p, (_pos[focus] as Vector2) - _pan + Vector2(0.72, -0.72) * R_MID)
	if more > 0:
		var s := "+%d" % more
		var w := VK.text_w(Cap.font(), s, 26) + 28.0
		var box := Rect2(Vector2.from_angle(_dir) * (RAD - 12.0) - Vector2(w, 42.0) * 0.5, Vector2(w, 42.0))
		p.fill(VK.rr(box.grow(4.0), 25.0), Color(Cap.EDGE, 0.8))
		p.fill(VK.rr(box, 21.0), Cap.BTN)
		p.text(Cap.font(), s, box.get_center().x, box.get_center().y, 26, Cap.INK, 1)
	var cap_s := _note if _note_t > 0.0 else str(fo.get("name", ""))
	if cap_s == "" and not _opts.is_empty():
		cap_s = str(_opts[0]["why"])      # 一项都用不了：直说为什么
	if cap_s != "":
		var cw := maxf(VK.text_w(Cap.font(), cap_s, 24) + 48.0, 110.0)
		var cb := Rect2(Vector2(-cw * 0.5, RAD - 24.0), Vector2(cw, 46.0))
		p.fill(VK.rr(cb.grow(3.0), 26.0), Color(Cap.EDGE, 0.7))
		p.fill(VK.rr(cb, 23.0), Color(Cap.PLATE, 0.97))
		p.text(Cap.font(), cap_s, 0.0, cb.get_center().y, 24, Cap.TXT if _note_t <= 0.0 else VK.LIME, 1)
	p.flush(_front)


## 手里正拿着的那一项右上角一枚蓝底白勾
static func _check(p: HK.Pen, c: Vector2) -> void:
	p.circle(c, 14.5, Color(Cap.EDGE, 0.9))
	p.circle(c, 12.5, VK.ACCENT)
	p.draw_polyline(PackedVector2Array([c + Vector2(-5.5, 0.5), c + Vector2(-1.5, 4.5), c + Vector2(6.0, -4.0)]), VK.WHITE, 3.4)
