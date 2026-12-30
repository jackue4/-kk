extends Control
## QUEST-01 任务页上面弹的两种：领到东西（gain）和自选传承（pick）。点击由 dq_page.gd 转进来。
## 尺寸按 900 高的界面单位，父节点已经整体缩放。故意不写 class_name。

signal closed
signal chosen(pick: String, id: String)

const P := preload("res://scripts/dailyquest/dq_paint.gd")
const Cap := P.Cap
const VK := P.VK
const HK := P.HK
const Inh := preload("res://scripts/inherit/inherit_defs.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")
const Sfx := preload("res://scripts/sfx.gd")
const VKFx := preload("res://scripts/vivid/vk_fx.gd")

const PICK_TITLE := {"first": "第一枚，挑个顺眼的", "common": "凡阶灵阶，挑一枚！", "t2": "玄阶，随便挑", "t3": "天阶，随便挑！"}
const GAIN_AUTO := 4.0          # 领到东西的弹窗没人点就自己收

var mode := ""
var pick := ""
var ids: Array = []
var gain: Array = [0, 0, 0]
var skill := ""
var sel := ""
var wait := false
var hits: Array = []
var down := "-"                  # 不能是空串：弹窗出来之前按下的那根手指，松开时会把弹窗关掉
var hover := ""

var _t := 0.0
var _k := 0.0
var _out := -1.0
var _hold: Array[Texture2D] = []      # 拿着贴图，理由同 dq_page.gd


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS


func show_gain(got: Array, skill_id := "") -> void:
	mode = "gain"
	gain = got
	skill = skill_id
	if skill != "":
		_hold = [Inh.tex(skill)]
	Sfx.play("ui_unlock", -7.0)


func show_pick(kind: String, list: Array) -> void:
	mode = "pick"
	pick = kind
	ids = list
	for id: String in ids:
		_hold.append(Inh.tex(id))
	Sfx.play("ui_popup", -8.0)


func shut() -> void:
	if _out < 0.0:
		_out = 0.0
		Sfx.play("ui_page_close", -14.0)


func _process(dt: float) -> void:
	_t += dt
	_k = minf(_t / 0.26, 1.0)
	if _out >= 0.0:
		_out += dt / 0.16
		if _out >= 1.0:
			set_process(false)
			closed.emit()
			queue_free()
			return
	elif mode == "gain" and _t > GAIN_AUTO:
		shut()
	# 进场放完就不再每帧重画，只在悬停、选中变化时画
	if _t < 0.9 or _out >= 0.0:
		queue_redraw()


func press(p: Vector2) -> void:
	down = _hit(p)
	queue_redraw()


func release(p: Vector2) -> void:
	var id := down
	down = "-"
	queue_redraw()
	if _out >= 0.0 or _t < 0.2 or wait or id == "-":
		return
	if mode == "gain":
		shut()
		return
	if id == "" or _hit(p) != id:
		return
	if id == "x":
		shut()
	elif id == "go":
		if sel != "":
			wait = true
			Sfx.play("ui_confirm", -8.0)
			chosen.emit(pick, sel)
	elif id.begins_with("s:"):
		sel = id.trim_prefix("s:")
		Sfx.play("ui_click", -9.0)


func move(p: Vector2) -> void:
	var h := _hit(p)
	if h != hover:
		hover = h
		queue_redraw()


func _hit(p: Vector2) -> String:
	for h: Array in hits:
		if (h[1] as Rect2).has_point(p):
			return str(h[0])
	return ""


static func _oc(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return 1.0 - pow(1.0 - x, 3.0)


static func _ob(x: float) -> float:
	x = clampf(x, 0.0, 1.0) - 1.0
	return 1.0 + 2.3 * x * x * x + 1.3 * x * x


func _draw() -> void:
	hits.clear()
	var a := _oc(_k) * (1.0 - maxf(_out, 0.0))
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.02, 0.03, 0.62 * a))
	var pen := HK.Pen.new()
	if mode == "gain":
		_gain(pen, a)
	else:
		_pick(pen, a)
	pen.flush(self)


# ---------------------------------------------------------------- 领到东西：横着一条浅纸带，格子一个个弹出来
func _gain(pen: HK.Pen, a: float) -> void:
	var h := 300.0 * _oc(_k) * (1.0 - 0.4 * maxf(_out, 0.0))
	var cy := size.y * 0.5
	var w := minf(size.x * 0.62, 980.0)
	var r := Rect2(size.x * 0.5 - w * 0.5, cy - h * 0.5, w, h)
	pen.poly(Cap.rr(r.grow(6.0), 48.0), Color(Cap.EDGE, 0.8 * a))
	pen.poly(Cap.rr(r, 42.0), Color(Cap.PAPER, a))
	if h < 200.0:
		return
	Cap.flat(pen, "到手！" if skill == "" else "归你了！", size.x * 0.5, r.position.y + 44.0, 30, Color(Cap.INK, a), 1)
	var list: Array[Array] = []
	if skill != "":
		list.append([Inh.tex(skill), Inh.name_of(skill), Inh.tier_col(Inh.tier_of(skill))])
	for i in gain.size():
		if int(gain[i]) > 0:
			list.append([P.UiStyle.icon(P.KINDS[i]), "×" + P.num(int(gain[i])), [VK.ACCENT, Color("e2a93b"), Color("7f8cff")][i]])
	var tw := 132.0
	var x := size.x * 0.5 - (float(list.size()) * (tw + 26.0) - 26.0) * 0.5
	for i in list.size():
		var q := _ob((_t - 0.16 - 0.08 * float(i)) / 0.32)
		if q > 0.02:
			var c := Vector2(x + tw * 0.5, r.position.y + 140.0)
			var s := tw * q
			var tr := Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s))
			pen.poly(Cap.rr(tr.grow(3.0), 27.0 * q), Color(0, 0, 0, 0.2 * a))
			pen.poly(Cap.rr(tr, 24.0 * q), Color(0.97, 0.97, 0.98, a))
			# 底边一截品质色
			pen.poly(Cap.rr4(Rect2(tr.position.x, tr.end.y - 13.0 * q, s, 13.0 * q), 0.0, 0.0, 13.0 * q, 13.0 * q), Color(list[i][2], a))
			pen.icon(list[i][0], c - Vector2(0.0, 5.0), 88.0 * q, Color(1, 1, 1, a))
			Cap.flat(pen, str(list[i][1]), c.x, r.position.y + 228.0, 25, Color(Cap.INK, a * clampf(q, 0.0, 1.0)), 1)
		x += tw + 26.0
	Cap.text(pen, "点任意位置关闭", size.x * 0.5, r.end.y + 44.0, 20, Color(1, 1, 1, 0.8 * a), 1)


# ---------------------------------------------------------------- 自选传承
func _pick(pen: HK.Pen, a: float) -> void:
	var cols := ids.size() if ids.size() <= 6 else ceili(float(ids.size()) / ceilf(float(ids.size()) / 9.0))
	var rows := ceili(float(ids.size()) / float(maxi(cols, 1)))
	var big := rows == 1
	var tile := 150.0 if big else 104.0
	var gap := Vector2(24.0, 58.0) if big else Vector2(20.0, 44.0)
	var gw := float(cols) * (tile + gap.x) - gap.x
	var gh := float(rows) * (tile + gap.y)
	var w := maxf(gw + 96.0, 720.0)
	var h := 104.0 + gh + 116.0
	var y0 := size.y * 0.5 - h * 0.5 + 40.0 * (1.0 - _oc(_k))
	var r := Rect2(size.x * 0.5 - w * 0.5, y0, w, h)
	pen.poly(Cap.rr(r.grow(6.0), 48.0), Color(Cap.EDGE, 0.8 * a))
	pen.poly(Cap.rr(r, 42.0), Color(Cap.PANEL, a))
	Cap.flat(pen, str(PICK_TITLE.get(pick, "")), r.position.x + 44.0, r.position.y + 52.0, 29, Color(1, 1, 1, a))
	var xc := Vector2(r.end.x - 50.0, r.position.y + 50.0)
	Cap.close_x(pen, xc, 25.0)
	hits.append(["x", Rect2(xc - Vector2(32, 32), Vector2(64, 64))])
	for i in ids.size():
		var id := str(ids[i])
		var q := _oc((_t - 0.08 - 0.018 * float(i)) / 0.26)
		var line := floori(float(i) / float(cols))
		var in_row := cols if line < rows - 1 or ids.size() % cols == 0 else ids.size() % cols
		var x := size.x * 0.5 - (float(in_row) * (tile + gap.x) - gap.x) * 0.5 + float(i % cols) * (tile + gap.x)
		var tr := Rect2(x, r.position.y + 100.0 + float(line) * (tile + gap.y) + 16.0 * (1.0 - q), tile, tile)
		var on := sel == id
		var aa := a * q
		var col := Inh.tier_col(Inh.tier_of(id))
		if on:
			pen.poly(Cap.rr(tr.grow(5.0), 27.0), Color(VK.ACCENT, aa))
		pen.poly(Cap.rr(tr, 22.0), Color(Color("3d3d43") if on or hover == "s:" + id else Color("303035"), aa))
		pen.poly(Cap.rr4(Rect2(tr.position.x, tr.end.y - 9.0, tile, 9.0), 0.0, 0.0, 9.0, 9.0), Color(col, aa))
		pen.icon(Inh.tex(id), tr.get_center() - Vector2(0.0, 4.0), tile * 0.8, Color(1, 1, 1, aa))
		var nm := Inh.name_of(id)
		Cap.flat(pen, nm, tr.get_center().x, tr.end.y + 21.0, VK.fit_fs(Cap.font(), nm, 22 if big else 18, tile + gap.x - 6.0, 13), Color(1, 1, 1, aa * (1.0 if on else 0.78)), 1)
		if q > 0.9:
			hits.append(["s:" + id, tr.grow_individual(6.0, 6.0, 6.0, 34.0)])
	# 底下：选中的是哪枚 + 确定
	var by := r.end.y - 58.0
	if sel != "":
		var n := Store.cnt(sel)
		var line2 := "%s · %s" % [Inh.tier_name(Inh.tier_of(sel)), Inh.name_of(sel)]
		Cap.flat(pen, line2, r.position.x + 44.0, by, 23, Color(1, 1, 1, a))
		if n > 0:
			Cap.flat(pen, "现有 %d 份" % n, r.position.x + 44.0 + VK.text_w(Cap.font(), line2, 23) + 20.0, by, 19, Color(Cap.TXT_SUB, a))
	else:
		Cap.flat(pen, "点一枚看看", r.position.x + 44.0, by, 21, Color(Cap.TXT_SUB, a))
	var b := Rect2(r.end.x - 44.0 - 200.0, by - 30.0, 200.0, 60.0)
	Cap.button(pen, b, "确认中" if wait else "就它了", 24, "main" if sel != "" and not wait else "off", down == "go")
	hits.append(["go", b])
