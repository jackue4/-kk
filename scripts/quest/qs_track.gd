extends Control
## NQ-01 任务追踪条 + 世界里的指路标记（设计 _tasks/newbie/DESIGN.md 第 5 节，样子照负责人给的参考图 1）：
##   小地图正下方：圆图标 + 目标一行白字 + 下面一行金色距离（或「1/3」「还差约 12 只」）。没有底板，不挡画面。
##   目标头顶一枚同样的图标；看不见（在身后 / 屏幕外）就贴到屏幕中间那圈椭圆上，带个箭头。走到 NEAR 米内收掉。
## 用法（qs_ctl / 自检调）：
##   show_quest({"goal": "到鸟居下集合"})      换目标（滑进来）；"side": true = 支线（蓝）
##   set_target(Vector3 或 Node3D 或 null)     指路目标，null = 不指路
##   set_count(1, 3) / set_note("还差约 12 只") 第二行改显示次数 / 说明；set_note("") 改回距离
##   complete({"goal": …})                      打勾 → 划掉 → 0.8 秒后换下一条（传 {} = 收起）
## 性能：字每 REFRESH 秒算一次、变了才重画；标记每帧只挪位置不重画。
## 故意不写 class_name：const QsTrack := preload("res://scripts/quest/qs_track.gd")。

signal tapped()

const VK := preload("res://scripts/vivid/vk.gd")
const VKFx := preload("res://scripts/vivid/vk_fx.gd")
const VKIcons := preload("res://scripts/vivid/vk_icons.gd")

const GOLD := Color("ffc83d")
const FACE := Color(0.075, 0.085, 0.13, 0.82)
const REFRESH := 0.25
const NEAR := 6.0              # 走到这么近，头顶标记收掉（人已经看见目标了）
const LIFT := 2.4              # 标记离目标脚下多高
const EDGE := Vector2(0.36, 0.33)      # 屏幕外的目标贴在这圈椭圆上（占宽 / 高）：让开四角的小地图、提示、触屏键
# 手机：右边一片技能键、左下摇杆，四个方向各收各的（左 / 右占宽、上 / 下占高）。标记永远落在这圈里，压不到按键
const EDGE_TOUCH := {"l": 0.28, "r": 0.2, "u": 0.33, "d": 0.13}
const ICON_R := 21.0
const TEXT_X := 56.0
const MAX_W := 330.0           # 目标文字最宽；再长先缩字
const H := 62.0

var player: Node3D = null
var near_fn := Callable()      # func(p: Vector3) -> Vector3：循环地图里离主角最近的那一份；不给 = 原样
var touch := false             # 手机布局
var compact := false: set = _set_compact      # 打 Boss / 开车时只留图标和第二行

var quest := {}
var _target: Variant = null
var _has_target := false
var _count := Vector2i(-1, -1)
var _note := ""
var _line2 := ""
var _mark_s := ""
var _dist := -1.0
var _done := 0.0               # 打勾 / 划线的进度
var _busy := false
var _next: Variant = null      # 打勾的时候又来了新目标：播完换成它
var _acc := 0.0
var _row: Control
var _mark: Control
var _arrow: Control


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	name = "QuestTrack"


func _ready() -> void:
	_row = Control.new()
	_row.name = "Row"
	_row.size = Vector2(TEXT_X + MAX_W, H)
	_row.mouse_filter = Control.MOUSE_FILTER_STOP
	_row.add_to_group("touch_ui")
	_row.draw.connect(_draw_row)
	_row.gui_input.connect(_row_input)
	_row.visible = false
	add_child(_row)
	_mark = Control.new()
	_mark.name = "Mark"
	_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mark.draw.connect(_draw_mark)
	_mark.visible = false
	add_child(_mark)
	_arrow = Control.new()
	_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrow.draw.connect(_draw_arrow)
	_mark.add_child(_arrow)


## 追踪条左上角放哪（HUD 每次排版时告诉它：小地图下沿 + 一点空）
func place(p: Vector2) -> void:
	position = p


func show_quest(q: Dictionary) -> void:
	if _busy:
		_next = q
		return
	quest = q
	_count = Vector2i(-1, -1)
	_note = ""
	_done = 0.0
	_row.visible = not q.is_empty()
	if q.is_empty():
		set_target(null)
		return
	_row.position = Vector2.ZERO
	_row.modulate.a = 1.0
	_refresh(true)
	VKFx.slide_in(_row, Vector2(-46.0, 0.0))


func set_target(t: Variant) -> void:
	_target = t
	_has_target = t != null
	_refresh(true)


func set_count(cur: int, need: int) -> void:
	_count = Vector2i(cur, need)
	_refresh(true)


func set_note(s: String) -> void:
	_note = s
	_refresh(true)


func complete(next: Dictionary) -> void:
	if quest.is_empty() or _busy:
		_next = next
		return
	_busy = true
	_next = next
	_mark.visible = false
	var tw := VKFx.tween(self)
	tw.tween_method(_set_done, 0.0, 1.0, 0.3)
	tw.tween_interval(0.5)
	tw.tween_property(_row, "modulate:a", 0.0, 0.16)
	tw.parallel().tween_property(_row, "position:x", -30.0, 0.16)
	tw.tween_callback(func() -> void:
		_busy = false
		var n: Dictionary = _next if _next is Dictionary else {}
		_next = null
		_has_target = false
		_target = null
		show_quest(n))


func busy() -> bool:
	return _busy


## 占的框（防重叠自检用，屏幕坐标）
func ui_boxes() -> Array:
	var out: Array = []
	if _row.visible:
		var w := TEXT_X + (VK.text_w(VK.body(), _goal(), _goal_fs()) if not compact else 90.0)
		out.append(Rect2(_row.global_position, Vector2(w, H)))
	if _mark.visible:
		out.append(Rect2(_mark.global_position - Vector2(34.0, 34.0), Vector2(68.0, 86.0)))
	return out


func _set_done(v: float) -> void:
	_done = v
	_row.queue_redraw()


func _set_compact(on: bool) -> void:
	compact = on
	if _row != null:
		_row.queue_redraw()


func _row_input(ev: InputEvent) -> void:
	# 只认鼠标：手指那一下引擎（或触屏层）会补一份，两样都认就点一下算两下
	if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
		VKFx.pop(_row, 1.05, 0.18)
		tapped.emit()
		_row.accept_event()


# ---------------------------------------------------------------- 每帧
func _pos() -> Vector3:
	if not _has_target:
		return Vector3.INF
	var v := Vector3.INF
	if _target is Vector3:
		v = _target
	elif is_instance_valid(_target):
		v = (_target as Node3D).global_position
	if v != Vector3.INF and near_fn.is_valid():
		v = near_fn.call(v)
	return v


func _process(dt: float) -> void:
	if quest.is_empty() or not is_visible_in_tree():
		return
	_acc += dt
	if _acc >= REFRESH:
		_acc = 0.0
		_refresh(false)
	_step_mark()


## 第二行写什么：说明 > 次数 > 距离
func _refresh(force: bool) -> void:
	if _row == null:
		return
	var v := _pos()
	_dist = player.global_position.distance_to(v) if v != Vector3.INF and is_instance_valid(player) else -1.0
	var s := ""
	if _note != "":
		s = _note
	elif _count.y > 0:
		s = "%d/%d" % [_count.x, _count.y]
	elif _dist >= 0.0:
		s = dist_text(_dist)
	if s != _line2 or force:
		_line2 = s
		_row.queue_redraw()
	var md := dist_text(_dist) if _dist >= 0.0 else ""
	if md != _mark_s or force:
		_mark_s = md
		_mark.queue_redraw()


static func dist_text(d: float) -> String:
	return "%dm" % int(roundf(d)) if d < 1000.0 else "%.1fkm" % (d / 1000.0)


func _step_mark() -> void:
	var v := _pos()
	var c := get_viewport().get_camera_3d()
	if _busy or v == Vector3.INF or c == null or (_dist >= 0.0 and _dist < NEAR):
		_mark.visible = false
		return
	v += Vector3.UP * LIFT
	var vs := get_viewport_rect().size
	var mid := vs * 0.5
	var back := c.is_position_behind(v)
	# 贴边用的方向：目标在镜头坐标里的左右 / 上下（在身后也对得上）
	var l := c.global_transform.affine_inverse() * v
	var dir := Vector2(l.x, -l.y)
	if back:
		dir.y = absf(dir.y) + absf(l.z) * 0.35      # 身后的往下沿靠：左右由 x 定，不会贴到头顶
	var sp := c.unproject_position(v) if not back else mid + dir.normalized() * vs.length()
	var rad := vs * EDGE
	if touch:
		var way := dir if back else sp - mid
		rad = vs * Vector2(float(EDGE_TOUCH["r" if way.x > 0.0 else "l"]), float(EDGE_TOUCH["d" if way.y > 0.0 else "u"]))
	var o := (sp - mid) / rad
	var out := back or o.length() > 1.0
	if out:
		var u := (o if not back else dir / rad)
		sp = mid + u.normalized() * rad
	_mark.position = sp - position
	_mark.visible = true
	_arrow.visible = out
	if out:
		_arrow.rotation = (sp - mid).angle()


# ---------------------------------------------------------------- 画
func _col() -> Color:
	return VK.SKY if bool(quest.get("side", false)) else GOLD


func _goal() -> String:
	return str(quest.get("goal", ""))


func _goal_fs() -> int:
	return VK.fit_fs(VK.body(), _goal(), 26, MAX_W, 19)


## 圆底 + 圈 + 菱形（中间一颗小芯）；打勾时变青绿对勾
func _icon(ci: CanvasItem, c: Vector2, r: float, done: float) -> void:
	var col := _col().lerp(VK.TEAL, done)
	ci.draw_circle(c, r + 1.5, Color(0.0, 0.0, 0.0, 0.35), true, -1.0, true)
	ci.draw_circle(c, r, FACE, true, -1.0, true)
	ci.draw_arc(c, r - 1.5, 0.0, TAU, 40, col, 2.5, true)
	if done > 0.5:
		var s := r * 1.15
		VKIcons.draw(ci, "check", Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)), VK.TEAL, VK.TEAL)
		return
	for a: Array in [[0.58, col], [0.3, Color(FACE, 1.0)], [0.15, Color.WHITE]]:
		var k := r * float(a[0])
		VK.fill(ci, PackedVector2Array([c + Vector2(0.0, -k), c + Vector2(k, 0.0), c + Vector2(0.0, k), c + Vector2(-k, 0.0)]), a[1])


func _draw_row() -> void:
	if quest.is_empty():
		return
	_icon(_row, Vector2(ICON_R + 3.0, H * 0.5), ICON_R, _done)
	var y2 := H * 0.5
	if not compact:
		var fs := _goal_fs()
		var one := _line2 == ""
		var y1 := H * 0.5 if one else 17.0
		var w := VK.text(_row, VK.body(), _goal(), TEXT_X, y1, fs, Color.WHITE.lerp(Color(0.8, 0.85, 0.9), _done), 0, 6)
		if _done > 0.0:
			_row.draw_line(Vector2(TEXT_X - 4.0, y1 + 1.0), Vector2(TEXT_X - 4.0 + (w + 8.0) * _done, y1 + 1.0), VK.TEAL, 3.0, true)
		y2 = 46.0
	if _line2 != "":
		VK.text(_row, VK.title(), _line2, TEXT_X, y2, 25, _col().lerp(VK.TEAL, _done), 0, 6)


func _draw_mark() -> void:
	if quest.is_empty():
		return
	_icon(_mark, Vector2.ZERO, 18.0, 0.0)
	if _mark_s != "":
		VK.text(_mark, VK.title(), _mark_s, 0.0, 34.0, 21, Color.WHITE, 1, 6)


func _draw_arrow() -> void:
	var t := PackedVector2Array([Vector2(36.0, 0.0), Vector2(24.0, -9.0), Vector2(24.0, 9.0)])
	VK.outline(_arrow, t, Color(0.0, 0.0, 0.0, 0.5), 4.0)
	VK.fill(_arrow, t, _col())
