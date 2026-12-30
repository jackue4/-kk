extends Control
## SEASON-01 都市计划上面弹的：到手、升级、解锁成功、奖励说明、赠礼确认、买等级、收银台、开季介绍、规则。
## 弹窗是一张浅纸，页头的颜色说是什么事：蓝 = 说明和等级，橙 = 花钱，黄 = 等你拿主意；纸后面歪着露出一块套色。
## 到手、升级、解锁是横贯全屏的一条，后面两条歪的色带一左一右冲进来。每一块只画一次，动起来只改变换和透明度。
## 点击由 sp_page.gd 转进来，结果用 done 发回去。尺寸按 900 高的界面单位。故意不写 class_name。

signal done(what: String, data: Variant)

const K := preload("res://scripts/season/sp_kit.gd")
const S := preload("res://scripts/season/sp_data.gd")
const Txt := preload("res://scripts/season/sp_text.gd")
const Art := preload("res://scripts/season/sp_art.gd")
const Inh := preload("res://scripts/inherit/inherit_defs.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Cap := K.Cap
const VK := K.VK
const HK := K.HK
const Cell := K.Cell
const M := K.M

const GAIN_AUTO := 5.0           # 到手的弹窗没人点就自己收
const DIM := Color("0b1640")     # 压暗用深蓝，别用死黑
## 每种弹窗：宽、高、页头什么颜色、纸后面那块什么颜色。没有页头的写透明
const SHEET := {
	"item": [640.0, 300.0, Color.TRANSPARENT, K.GO],
	"gift": [620.0, 372.0, K.GO, VK.ACCENT],
	"levels": [780.0, 500.0, VK.ACCENT, K.GO],
	"cashier": [640.0, 470.0, K.HOT, VK.ACCENT],
	"intro": [960.0, 520.0, Color.TRANSPARENT, K.GO],
	"rules": [980.0, 620.0, VK.ACCENT, K.HOT],
}
## 横贯全屏的那几种：条是什么颜色、后面两条歪色带什么颜色
const BANDS := {
	"gain": [K.HEAD, K.GO, K.HOT],
	"level": [K.HEAD, K.GO, K.HOT],
	"unlock": [K.HOT, VK.ACCENT, K.GO],
}

var page: Node
var mode := ""
var wait := false
var s := {}
var _list: Array[Array] = []
var _full := 0
var _it: Array = []
var _note := ""
var _locked := false
var _from := 0
var _to := 0
var _n := 1
var _row: Array = []
var _season := 0
var _bill := {}
var _hits: Array:
	get:
		var out: Array = []
		for c in _parts:
			out.append_array(c.hits)
		return out
var _down := "-"                 # 不能是空串：弹窗出来之前按下的那根手指，松开时会被当成点空白
var _t := 0.0
var _mt := 0.0                   # 动作的钟：和 M.step 一样封顶
var _spark: Cell                 # 大字底下溅开的一圈
var _out := -1.0
var _title := ""
var _laid := Vector2.ZERO        # 按多大的屏摆的
var _parts: Array[Cell] = []     # 从下到上
var _on: Cell                    # 正在画哪一块
var _dim: ColorRect
var _body: Cell                  # 有按钮的那块，按下去只重画它
var _tone: Cell                  # 条上的底纹，等内容包
var _num: Cell                   # 升级时跳的数
var _v := 0
var _bird: TextureRect


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS


# ---------------------------------------------------------------- 开哪一种
func show_gain(items: Array, full: int) -> void:
	mode = "gain"
	_full = full
	_list = Art.named(items)
	# 一次领太多时，装备按品质合成一格
	if _list.size() > 14:
		var sum := {}
		var rest: Array[Array] = []
		for it: Array in _list:
			if str(it[0]) == "item":
				var q := "q%d" % int(it[5])
				sum[q] = int(sum.get(q, 0)) + 1
			else:
				rest.append(it)
		for q: String in ["q4", "q3", "q2", "q1", "q0"]:
			if sum.has(q):
				rest.append(["gear", q, int(sum[q])])
		_list = rest
	Sfx.play("ui_unlock", -7.0)
	_lay(true)


## 一张清单，看完就关
func show_list(title: String, items: Array[Array]) -> void:
	mode = "gain"
	_title = title
	_list = items
	Sfx.play("ui_popup", -8.0)
	_lay(true)


func show_item(it: Array, note: String, lock := false) -> void:
	mode = "item"
	_it = it
	_note = note
	_locked = lock
	_lay(true)


func show_level(st: Dictionary, from: int, to: int) -> void:
	mode = "level"
	s = st
	_from = from
	_to = to
	_v = from
	_list = S.items(_open_loot(from, to))
	Sfx.play("levelup", -6.0)
	_lay(true)


func show_unlock(st: Dictionary, tier: int, from: int, to: int) -> void:
	mode = "unlock"
	s = st
	_n = tier
	_from = from
	_to = to
	Sfx.play("ascend", -8.0)
	_lay(true)


func show_gift(season: int, row: Array) -> void:
	mode = "gift"
	_season = season
	_row = row
	Sfx.play("ui_popup", -8.0)
	_lay(true)


func show_levels(st: Dictionary) -> void:
	mode = "levels"
	s = st
	_n = mini(5, S.LEVELS - int(s["lv"]))
	Sfx.play("ui_popup", -8.0)
	_lay(true)


func show_cashier(bill: Dictionary) -> void:
	mode = "cashier"
	_bill = bill
	Sfx.play("ui_popup", -8.0)
	_lay(true)


func show_intro(st: Dictionary) -> void:
	mode = "intro"
	s = st
	Sfx.play("ui_popup", -8.0)
	_lay(true)


func show_rules(st: Dictionary) -> void:
	mode = "rules"
	s = st
	_lay(true)


## 从 from 级升到 to 级新开的那些格
func _open_loot(from: int, to: int) -> Dictionary:
	return S.both(s, from, to) if int(s["tier"]) > 0 else S.total(s, false, from, to)


# ---------------------------------------------------------------- 收放和点击
func shut() -> void:
	if _out < 0.0:
		_out = 0.0
		if mode == "intro":
			done.emit("seen", null)
		Sfx.play("ui_page_close", -14.0)
		_leave()


## 发出去的那一步没成，让人再按
func fail() -> void:
	wait = false
	_again()


func _again() -> void:
	if is_instance_valid(_body):
		_body.queue_redraw()


func _process(dt: float) -> void:
	_t += dt
	if _out >= 0.0:
		_out += dt / 0.16
		modulate.a = clampf(1.0 - _out * _out, 0.0, 1.0)
		if _out >= 1.0:
			set_process(false)
			queue_free()
		return
	_mt += minf(dt, 0.04)
	if is_instance_valid(_spark) and _mt > 0.28 and _mt < 0.9:
		_spark.queue_redraw()
	if mode == "gain" and _title == "" and _t > GAIN_AUTO:
		shut()


## 页面叫重画、窗口改了大小都走这里
func _draw() -> void:
	if mode == "":
		return
	if size != _laid:
		_lay(false)
	for c in _parts:
		c.queue_redraw()


func press(p: Vector2) -> void:
	# 刚弹出来就按下的，多半是上一张卡上连点的第二下。收银台盖在「下单」原来的地方，多等一会儿：没看清价钱就付了可不行
	_down = _hit(p) if _t > (0.6 if mode == "cashier" else 0.4) else "-"
	_again()


func release(p: Vector2) -> void:
	var id := _down
	_down = "-"
	_again()
	if _out >= 0.0 or wait:
		return
	if id != _hit(p):
		return
	match id:
		"":
			# 点空白收起；付款和确认那几种要点按钮
			if mode in ["gain", "item", "level", "rules"]:
				shut()
		"card":
			if mode in ["gain", "item"]:
				shut()
		"x":
			shut()
		"claim", "gifts":
			Sfx.play("ui_confirm", -8.0)
			done.emit(id, null)
			shut()
		"shop":
			done.emit(id, null)
			shut()
		"gift":
			wait = true
			Sfx.play("ui_confirm", -8.0)
			done.emit("gift", [_season, str(_row[0])])
			shut()
		"order":
			wait = true
			done.emit("order", ["lv", _n])
		"pay":
			wait = true
			done.emit("pay", [str(_bill["id"]), str(_bill["sku"])])
		_:
			if id.begins_with("n:"):
				var top := S.LEVELS - int(s["lv"])
				var v := id.trim_prefix("n:")
				_n = clampi(top if v == "max" else _n + int(v), 1, top)
				Sfx.play("ui_click", -10.0)


func _hit(p: Vector2) -> String:
	var all := _hits
	for i in range(all.size() - 1, -1, -1):
		if (all[i][1] as Rect2).has_point(p):
			return str(all[i][0])
	return ""


# ====================================================================
# 摆开：一块块放好，再从各自的方向冲进来
# ====================================================================

## 一块。坐标一律用整个弹窗的，piv 是绕哪儿转和缩
func _part(paint: Callable, piv := Vector2.INF) -> Cell:
	var c := Cell.new()
	c.size = size
	c.pivot_offset = size * 0.5 if piv == Vector2.INF else piv
	c.paint = func(pen: HK.Pen, _sz: Vector2, me: Cell) -> void:
		_on = me
		paint.call(pen)
	add_child(c)
	_parts.append(c)
	return c


## go = 要不要进场动画；改窗口大小时直接摆好
func _lay(go: bool) -> void:
	_laid = size
	for c in _parts:
		c.queue_free()
	_parts.clear()
	_num = null
	_tone = null
	for c: Control in [_dim, _bird]:
		if is_instance_valid(c):
			c.queue_free()
	_dim = M.veil(self, Rect2(Vector2.ZERO, size), Color(DIM, 0.8))
	if go:
		_dim.modulate.a = 0.0
		M.tw(_dim).tween_property(_dim, "modulate:a", 0.8, 0.14)
	if BANDS.has(mode):
		_lay_band(go)
	else:
		_lay_sheet(go)


## 一张纸：套色先歪着甩出来，纸跟着弹到位
func _lay_sheet(go: bool) -> void:
	var back := _part(_paint_back)
	back.turn = -0.03
	_body = _part(Callable(self, "_" + mode))
	if not go:
		return
	M.show(back, 0.06, 0.03)
	back.zoom = Vector2(0.7, 0.7)
	back.turn = 0.22
	var tw := M.tw(back).set_parallel()
	tw.tween_property(back, "zoom", Vector2.ONE, 0.34).set_delay(0.03).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.tween_property(back, "turn", -0.03, 0.42).set_delay(0.03).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	M.show(_body, 0.06)
	M.pop(_body, Vector2(0.78, 0.78), 0.28)
	# 从手指点的那边弹出来
	M.from(_body, ((page.get("_at") as Vector2) - size * 0.5) * 0.25, 0.24)
	_body.turn = -0.05
	M.tw(_body).tween_property(_body, "turn", 0.0, 0.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)


## 横贯全屏的一条：两条歪色带对冲，浅底从中线拉开，大字砸下来，奖励一个个弹
func _lay_band(go: bool) -> void:
	var r := _band()
	var cy := r.get_center().y
	var col: Array = BANDS[mode]
	var mid := Vector2(size.x * 0.5, cy)
	var under: Array[Cell] = []
	for i in 2:
		under.append(_part(func(pen: HK.Pen) -> void:
			var h := r.size.y * 0.5 + 12.0
			pen.poly(Transform2D([-0.034, 0.024][i], mid) * K.rect(Rect2(-size.x, -h, size.x * 2.0, h * 2.0)), col[i + 1])))
	if mode == "unlock":
		# 鸽子从条后面蹿上来，不挡字
		_lay_brush(go, r)
		_lay_bird(go, r)
	var paper := _part(Callable(self, "_paper_" + mode).bind(r), mid)
	_tone = paper
	if mode == "level":
		_lay_bird(go, r)
	if go and _title == "":
		var at := Vector2(size.x * 0.5, r.position.y + (120.0 if mode == "unlock" else 56.0))
		var cols: Array = [K.GO, VK.ACCENT if mode != "level" else K.HOT, K.HOT if mode == "gain" else Color.WHITE]
		_spark = _part(func(pen: HK.Pen) -> void: M.spark(pen, at, _mt - 0.3, true, cols))
	var head := _part(Callable(self, "_head_" + mode).bind(r), Vector2(size.x * 0.5, r.position.y + (150.0 if mode == "unlock" else 60.0)))
	if mode == "level":
		_num = head
	_body = _part(Callable(self, "_foot_" + mode).bind(r), mid)
	var t0 := 0.22
	if mode != "unlock":
		_lay_tiles(go, r, t0)
	if not go:
		_v = _to
		return
	for i in 2:
		M.from(under[i], Vector2(size.x * (-1.3 if i == 0 else 1.3), 0.0), 0.3, 0.03 * float(i))
	M.pop(paper, Vector2(1.0, 0.0), 0.24, 0.07)
	# 大字从大往小砸，落地那一刻整条一震
	M.show(head, 0.05, 0.16)
	head.zoom = Vector2(2.1, 2.1)
	var tw := M.tw(head)
	tw.tween_property(head, "zoom", Vector2(0.94, 0.94), 0.14).set_delay(0.16).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(head, "zoom", Vector2.ONE, 0.22).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	var jolt := M.tw(paper)
	jolt.tween_property(paper, "slip", Vector2(0.0, 9.0), 0.04).set_delay(0.31)
	jolt.tween_property(paper, "slip", Vector2.ZERO, 0.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	M.show(_body, 0.1, 0.36)
	M.from(_body, Vector2(0.0, 40.0), 0.3, 0.36, true)
	if mode == "level":
		var up := M.tw(_num)
		up.tween_method(_count, float(_from), float(_to), clampf(float(_to - _from) * 0.09, 0.3, 0.7)).set_delay(0.32).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


## 数往上跳，跳一下鼓一下
func _count(x: float) -> void:
	var v := roundi(x)
	if v == _v:
		return
	_v = v
	_num.queue_redraw()
	Sfx.play("ui_count", -14.0)


## 奖励：一格一块，到点才露，错开着弹
func _lay_tiles(go: bool, r: Rect2, t0: float) -> void:
	var g := _grid()
	var per: int = g[0]
	var w: float = g[1]
	var y: float = r.position.y + float(g[2])
	var step := w + 36.0
	var n: int = g[3]
	for i in n:
		var row := floori(i / float(per))
		var in_row := mini(per, n - row * per)
		var c := Vector2(size.x * 0.5 + (float(i % per) - float(in_row - 1) * 0.5) * step, y + w * 0.5 + float(row) * (w + 68.0))
		var it := _list[i]
		var q := _part(func(pen: HK.Pen) -> void:
			K.fit(pen, Art.title(it), c.x, c.y + w * 0.5 + 30.0, 18, step - 6.0, K.INK, 1)
			K.loot(pen, _on, [[c, w, it, false]]), c)
		if not go:
			continue
		q.visible = false
		M.after(q, t0 + 0.04 * float(i), func() -> void:
			q.turn = -0.3 if i % 2 == 0 else 0.3
			M.pop(q, Vector2(0.2, 0.2), 0.34)
			M.tw(q).tween_property(q, "turn", 0.0, 0.34).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
			q.show())


## 解锁：鸽子身后一道黄笔刷，从左往右冲过去
func _lay_brush(go: bool, r: Rect2) -> void:
	var c := _part(func(pen: HK.Pen) -> void:
		var tone: Texture2D = page.call("tone")
		if tone != null:
			pen.flush(_on)
			K.cut(_on, K.rect(Rect2(Vector2.ZERO, size)), Rect2(size.x * 0.5 - 560.0, r.position.y - 300.0, 1120.0, 330.0), tone, Art.TONES["brush"], K.GO))
	if go:
		M.from(c, Vector2(-size.x, 0.0), 0.42, 0.12)


## 升级是吹哨的列车长，从右边跳上来；解锁是背火箭的，从左下飞上来
func _lay_bird(go: bool, r: Rect2) -> void:
	var up := mode == "level"
	var d := 330.0 if up else 320.0
	_bird = TextureRect.new()
	_bird.texture = Art.main("conductor" if up else "pigeon_b")
	_bird.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bird.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bird.size = Vector2(d, d)
	_bird.pivot_offset = Vector2(d * 0.5, d * 0.9)
	add_child(_bird)
	var to := Vector2(size.x * 0.5 + 330.0, r.position.y - d * 0.62) if up else Vector2(size.x * 0.5 - d * 0.5, r.position.y - d + 34.0)
	_bird.position = to
	if not go:
		return
	_bird.position = Vector2(size.x + 40.0, to.y + 220.0) if up else Vector2(-d, size.y * 0.8)
	_bird.rotation = 0.5 if up else -0.4
	var late := 0.16 if up else 0.2      # 和大字同一下到
	var tw := M.tw(_bird).set_parallel()
	tw.tween_property(_bird, "position", to, 0.5).set_delay(late).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.tween_property(_bird, "rotation", 0.0, 0.56).set_delay(late).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	var fl := M.tw(_bird).set_loops().set_trans(Tween.TRANS_SINE)
	fl.tween_property(_bird, "scale", Vector2(1.03, 0.97), 0.6).set_delay(0.0)
	fl.tween_property(_bird, "scale", Vector2(0.99, 1.02), 0.6)


## 收起：色带往两边抽走，纸往里一缩
func _leave() -> void:
	for i in _parts.size():
		var c := _parts[i]
		var tw := M.tw(c)
		if BANDS.has(mode):
			if i < 2:
				tw.tween_property(c, "slip", Vector2(size.x * (1.2 if i == 0 else -1.2), 0.0), 0.16).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
			elif c == _tone:
				tw.tween_property(c, "zoom", Vector2(1.0, 0.0), 0.15).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
			else:
				tw.tween_property(c, "modulate:a", 0.0, 0.07)
		else:
			tw.tween_property(c, "zoom", Vector2(0.86, 0.86), 0.16).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)


# ====================================================================
# 画
# ====================================================================

func _sheet_r() -> Rect2:
	var v := Vector2(float(SHEET[mode][0]), float(SHEET[mode][1]))
	if mode == "intro" and not (s["last"] as Array).is_empty():
		v.y += 60.0
	return Rect2((size - v) * 0.5, v)


## 纸后面那块套色，右下角一片网点
func _paint_back(pen: HK.Pen) -> void:
	var r := _sheet_r().grow(9.0)
	var col: Color = K.HOT if _locked else SHEET[mode][3]
	var shape := Cap.rr(r, 28.0)
	pen.poly(shape, col)


## 居中的一张纸。页头带颜色的写黑字，蓝的写白字
func _sheet(pen: HK.Pen, title := "", close := true) -> Rect2:
	var r := _sheet_r()
	pen.poly(Cap.rr(r, 22.0), K.HEAD)
	_on.hits.append(["card", r])
	var face: Color = SHEET[mode][2]
	var ink := Color.WHITE if face == VK.ACCENT else K.INK
	if title != "":
		var shape := Cap.rr4(Rect2(r.position, Vector2(r.size.x, 78.0)), 22.0, 22.0, 0.0, 0.0)
		pen.poly(shape, face)
		pen.flush(_on)
		K.cut(_on, shape, Rect2(r.end.x - 300.0, r.position.y - 190.0, 300.0, 300.0), Art.main("print"), Art.print_at("half"), Color(1, 1, 1, 0.2) if face == VK.ACCENT else Color(K.AMB, 0.9))
		K.flat(pen, title, r.position.x + 40.0, r.position.y + 40.0, 34, ink, 0, Cap.slant())
	if close:
		var xc := Vector2(r.end.x - 44.0, r.position.y + 39.0)
		pen.draw_line(xc + Vector2(-9, -9), xc + Vector2(9, 9), ink, 5.0)
		pen.draw_line(xc + Vector2(9, -9), xc + Vector2(-9, 9), ink, 5.0)
		_on.hits.append(["x", Rect2(xc - Vector2(36, 36), Vector2(72, 72))])
	return r


## 序号圆点：蓝、橙、黄轮着来
func _dot(pen: HK.Pen, c: Vector2, r: float, i: int) -> void:
	pen.circle(c, r, [VK.ACCENT, K.HOT, K.GO][i % 3])
	K.flat(pen, str(i + 1), c.x, c.y, roundi(r * 1.2), Color.WHITE if i % 3 == 0 else K.INK, 1)


func _btn(pen: HK.Pen, id: String, r: Rect2, tx: String, kind := "soft") -> void:
	K.btn(pen, r, tx, 25, kind, _down == id)
	if kind != "dead":
		_on.hits.append([id, r.grow(4.0)])


## 奖励怎么排：一排几个、多大、从条顶往下多少起、一共几个
func _grid() -> Array:
	var n := _list.size()
	if mode == "level":
		return [9, 100.0, 206.0, mini(n, 9)]
	return [7 if n <= 7 else (8 if n <= 16 else 10), 118.0 if n <= 5 else (104.0 if n <= 16 else 92.0), 122.0, n]


## 横条在哪儿、多高
func _band() -> Rect2:
	var h := 316.0
	var cy := size.y * 0.5
	match mode:
		"gain":
			var g := _grid()
			h = 156.0 + float(ceili(int(g[3]) / float(g[0]))) * (float(g[1]) + 68.0) + (34.0 if _full > 0 else 0.0)
		"level":
			h = 484.0 if not _list.is_empty() else 300.0
			cy += 40.0
		"unlock":
			cy += 104.0
	return Rect2(0.0, cy - h * 0.5, size.x, h)


## 条上的底纹：左边送货的鸽子，右边一阵羽毛。排得宽时两边往外让，不垫在图标底下
func _prints(pen: HK.Pen, r: Rect2, col: Color) -> void:
	var tone: Texture2D = page.call("tone")
	if tone == null:
		return
	pen.flush(_on)
	var g := _grid()
	var clear := size.x * 0.5 - float(mini(int(g[0]), int(g[3])) - 1) * 0.5 * (float(g[1]) + 36.0) - float(g[1]) * 0.5 if int(g[3]) > 0 else INF
	var d := maxf(r.size.y * 1.12, 420.0)
	if clear < d * 0.94:
		d = minf(d, 470.0)
	var y := r.get_center().y - d * 0.5
	K.cut(_on, K.rect(r), Rect2(minf(-0.06 * d, clear - d), y, d, d), tone, Art.TONES["flyer"], col)
	K.cut(_on, K.rect(r), Rect2(maxf(size.x - 0.98 * d, size.x - clear - 0.3 * d), y, d, d), tone, Art.TONES["gust"], col)


func _paper_gain(pen: HK.Pen, r: Rect2) -> void:
	K.box(pen, r, K.HEAD)
	_on.hits.append(["card", r])
	_prints(pen, r, Color(K.PRINT_L, 0.13))


## 升级：上半截蓝的写几级，下半截白的摆奖励
func _paper_level(pen: HK.Pen, r: Rect2) -> void:
	K.box(pen, r, K.HEAD)
	_prints(pen, r, Color(K.PRINT_L, 0.13))
	var top := Rect2(r.position, Vector2(r.size.x, 172.0))
	K.box(pen, top, VK.ACCENT)
	pen.flush(_on)
	_halves(top, 460.0, Color(1, 1, 1, 0.18))
	K.dots(pen, Vector2(0.0, top.end.y), Vector2(size.x, top.end.y), Color(K.GO, 0.95), 14.0, 3.0)


func _paper_unlock(pen: HK.Pen, r: Rect2) -> void:
	K.box(pen, r, K.HOT)
	pen.flush(_on)
	_halves(r, 600.0, Color(K.AMB, 0.8))


## 条的两头各一片网点，越靠边越密。左边那片是右边那片翻过来的
func _halves(r: Rect2, d: float, col: Color) -> void:
	var src := Art.print_at("half")
	K.cut(_on, K.rect(r), Rect2(r.end.x - d, r.end.y - d, d, d), Art.main("print"), src, col)
	K.cut(_on, K.rect(r), Rect2(r.position.x, r.end.y - d, d, d), Art.main("print"), Rect2(src.end.x, src.position.y, -src.size.x, src.size.y), col)


func _hint(pen: HK.Pen, y: float) -> void:
	K.tag(pen, Vector2(size.x * 0.5, y), "点任意位置关闭", 18, 0.0, Color(K.BLACK, 0.86))


func _head_gain(pen: HK.Pen, r: Rect2) -> void:
	var tx := "到手！" if _title == "" else _title
	var fs := 56 if _title == "" else 38
	var f := K.big(tx) if fs >= VK.BIG_FS else Cap.slant()
	var c := Vector2(size.x * 0.5, r.position.y + 60.0)
	var tone: Texture2D = page.call("tone")
	if tone != null:
		# 字底下一道黄笔刷
		var w := VK.text_w(f, tx, fs) * 2.1 + 90.0
		pen.flush(_on)
		K.cut(_on, K.rect(Rect2(Vector2.ZERO, size)), Rect2(c.x - w * 0.5, c.y - 48.0, w, 96.0), tone, Art.TONES["brush"], K.GO)
	K.flat(pen, tx, c.x, c.y, fs, K.INK, 1, f)


func _foot_gain(pen: HK.Pen, r: Rect2) -> void:
	if _full > 0:
		K.flat(pen, "背包满了，还有 %d 件装备道具没领，腾出地方再来" % _full, size.x * 0.5, r.end.y - 34.0, 20, Color("c23a2a"), 1)
	_hint(pen, r.end.y + 54.0)


## 纸上印一个大图案，沿着纸的圆角裁。摆在没字没按钮的空处
func _mark(pen: HK.Pen, r: Rect2, nm: String, at: Rect2) -> void:
	pen.flush(_on)
	K.cut(_on, Cap.rr(r, 22.0), at, Art.main("print"), Art.print_at(nm), Color(K.PRINT_L, 0.06))


## 图标底下那块小方板：板子和右下角的校章，跟等级格里的一套
func _plate(pen: HK.Pen, t: Rect2, nm: String, d: float) -> void:
	var shape := Cap.rr(t, 16.0)
	pen.poly(shape, K.ROW_A)
	pen.flush(_on)
	var c := t.get_center() + Vector2(38.0, 46.0)
	for e: Array in [["ring", d], [nm, d * 0.58]]:
		var w := Vector2(e[1], e[1])
		K.cut(_on, shape, Rect2(c - w * 0.5, w), Art.main("print"), Art.print_at(e[0]), K.PRINT_L)


func _item(pen: HK.Pen) -> void:
	var r := _sheet(pen)
	var t := Rect2(r.position + Vector2(40.0, 40.0), Vector2(190.0, 220.0))
	_plate(pen, t, "ball" if str(_it[0]) == "skill" else "star", 230.0)
	K.loot(pen, _on, [[t.get_center() - Vector2(0.0, 8.0), 150.0, _it, false]])
	var x := t.end.x + 34.0
	var w := r.end.x - 44.0 - x
	K.fit(pen, Art.title(_it), x, r.position.y + 76.0, 31, w - 60.0, K.INK)
	_wrap(pen, Art.desc(_it), x, r.position.y + 128.0, 20, w, K.INK_SUB)
	if _locked:
		_btn(pen, "shop", Rect2(x, r.end.y - 100.0, 240.0, 60.0), "解锁" + Txt.NAME, "hot")
		return
	var fs := VK.fit_fs(Cap.font(), _note, 19, w - 34.0, 14)
	var nw := K.width(_note, fs) + 34.0
	pen.poly(Cap.rr(Rect2(x, r.end.y - 88.0, nw, 40.0), 999.0), K.ROW_A)
	K.flat(pen, _note, x + nw * 0.5, r.end.y - 68.0, fs, K.INK_SUB, 1)


## 左对齐折行，按字折，标点不放行首。返回下一行的 y
static func _wrap(pen: HK.Pen, tx: String, x: float, y: float, fs: int, w: float, col: Color, lead := 1.55) -> float:
	var line := ""
	for i in tx.length():
		var ch := tx[i]
		if VK.text_w(Cap.font(), line + ch, fs) > w and not ch in ["。", "，", "、", "！", "？", "」"]:
			K.flat(pen, line, x, y, fs, col)
			y += float(fs) * lead
			line = ""
		line += ch
	if line != "":
		K.flat(pen, line, x, y, fs, col)
		y += float(fs) * lead
	return y


func _head_level(pen: HK.Pen, r: Rect2) -> void:
	var cx := size.x * 0.5
	var y := r.position.y + 66.0
	var f := K.big("升到级！0123456789")
	var x := cx - (VK.text_w(f, "升到  级！", 56) + VK.text_w(f, str(_to), 104)) * 0.5
	x += K.flat(pen, "升到 ", x, y + 8.0, 56, Color.WHITE, 0, f)
	x += K.flat(pen, str(_v), x, y, 104, K.GO, 0, f)
	K.flat(pen, " 级！", x, y + 8.0, 56, Color.WHITE, 0, f)


func _foot_level(pen: HK.Pen, r: Rect2) -> void:
	# 小字不跟着大字砸，放大时会落到白的那半上
	K.flat(pen, "满级了，再来就是补给箱" if _list.is_empty() else "新开了 %d 级的奖励" % (_to - _from), size.x * 0.5, r.position.y + 138.0, 22, Color.WHITE, 1)
	_btn(pen, "claim", Rect2(size.x * 0.5 - 130.0, r.end.y - 94.0, 260.0, 66.0), "去领", "go")
	_hint(pen, r.end.y + 54.0)


func _head_unlock(pen: HK.Pen, r: Rect2) -> void:
	var tx := "%s，启动！" % Txt.TIER[_n]
	K.flat(pen, tx, size.x * 0.5, r.position.y + 82.0, 76, K.INK, 1, K.big(tx))


func _foot_unlock(pen: HK.Pen, r: Rect2) -> void:
	var cx := size.x * 0.5
	var line := "进阶档全开，%d 级以内的现在就能领" % _to
	if _to > _from:
		line = "升到 %d 级，进阶档全开，现在就能领" % _to
	elif _to == 0:
		line = "进阶档全开，升一级领一格"
	K.flat(pen, line, cx, r.position.y + 158.0, 25, K.INK, 1)
	var gifts := S.gift_open(S.state())
	var w := 230.0
	var x := cx - (w + 12.0 if gifts else w * 0.5)
	_btn(pen, "claim", Rect2(x, r.end.y - 104.0, w, 68.0), "去领奖励", "cash")
	if gifts:
		_btn(pen, "gifts", Rect2(cx + 12.0, r.end.y - 104.0, w, 68.0), "挑赠礼", "light")


func _gift(pen: HK.Pen) -> void:
	var id := str(_row[0])
	var r := _sheet(pen, "就要它？")
	var t := Rect2(r.position + Vector2(40.0, 104.0), Vector2(150.0, 150.0))
	_mark(pen, r, "ball", Rect2(r.end.x - 150.0, r.position.y + 84.0, 190.0, 190.0))
	_plate(pen, t, "ball", 180.0)
	K.loot(pen, _on, [[t.get_center() - Vector2(0.0, 6.0), 116.0, ["skill", id, int(_row[1])], false]])
	var x := t.end.x + 32.0
	K.flat(pen, Inh.name_of(id), x, t.position.y + 28.0, 30, K.INK)
	K.flat(pen, "%s传承，%d 份" % [Inh.tier_name(Inh.tier_of(id)), int(_row[1])], x, t.position.y + 72.0, 21, K.INK_SUB)
	K.flat(pen, "每季只能选一次，拿了不能换", x, t.position.y + 110.0, 20, Color("b5452b"))
	var tier := Inh.tier_of(id)
	if not S.Unl.tier_open(tier):
		K.fit(pen, "现在还用不了：" + S.Unl.tier_lock_text(tier), x, t.position.y + 144.0, 20, r.end.x - 30.0 - x, Color("b5452b"))
	_btn(pen, "x", Rect2(r.position.x + 44.0, r.end.y - 92.0, 250.0, 62.0), "再看看")
	_btn(pen, "gift", Rect2(r.end.x - 294.0, r.end.y - 92.0, 250.0, 62.0), "就它了", "go")


func _levels(pen: HK.Pen) -> void:
	var r := _sheet(pen, "买等级")
	_mark(pen, r, "star", Rect2(r.end.x - 150.0, r.position.y + 96.0, 200.0, 200.0))
	var cx := r.get_center().x
	var lv := int(s["lv"])
	var top := S.LEVELS - lv
	var y := r.position.y + 136.0
	K.flat(pen, "%d 级" % lv, cx - 190.0, y, 30, K.INK_SUB, 1)
	K.flat(pen, "%d 级" % (lv + _n), cx + 190.0, y, 38, VK.ACCENT, 1, Cap.slant())
	pen.poly(Cap.rr(Rect2(cx - 120.0, y - 29.0, 240.0, 58.0), 999.0), K.ROW_A)
	K.flat(pen, "%d" % _n, cx, y, 32, K.INK, 1)
	for e: Array in [["n:-1", -91.0, _n > 1], ["n:1", 91.0, _n < top]]:
		var c := Vector2(cx + float(e[1]), y)
		pen.circle(c, 29.0, (Color("3a3d46") if _down == str(e[0]) else K.BLACK) if bool(e[2]) else K.RULE)
		pen.poly(Cap.rr(Rect2(c.x - 10.0, c.y - 2.5, 20.0, 5.0), 2.5), Color.WHITE)
		if str(e[0]) == "n:1":
			pen.poly(Cap.rr(Rect2(c.x - 2.5, c.y - 10.0, 5.0, 20.0), 2.5), Color.WHITE)
		_on.hits.append([e[0], Rect2(c - Vector2(34, 34), Vector2(68, 68))])
	var px := cx - 186.0
	for e: Array in [["n:5", "+5"], ["n:10", "+10"], ["n:max", "到满级"]]:
		var b := Rect2(px, y + 46.0, 116.0, 44.0)
		pen.poly(Cap.rr(b, 999.0), K.RULE if _down == str(e[0]) else K.ROW_A)
		K.flat(pen, str(e[1]), b.get_center().x, b.get_center().y, 19, K.INK, 1)
		_on.hits.append([e[0], b.grow_individual(6.0, 9.0, 6.0, 9.0)])
		px += 128.0
	K.flat(pen, "这几级的奖励" if int(s["tier"]) > 0 else "这几级的奖励（普通档）", r.position.x + 44.0, y + 124.0, 19, K.INK_SUB)
	var list := S.items(_open_loot(lv, lv + _n))
	var each: Array = []
	for i in mini(list.size(), 8):
		each.append([Vector2(r.position.x + 82.0 + 88.0 * float(i), y + 178.0), 70.0, list[i], false])
	K.loot(pen, _on, each)
	var fen := int(S.Rules.RULES["SKU"]["lv"]["fen"]) * _n
	K.flat(pen, Txt.yuan(fen), r.position.x + 44.0, r.end.y - 58.0, 38, K.INK, 0, Cap.slant())
	var shutdown := int(s["pay"]) == 0
	_btn(pen, "order", Rect2(r.end.x - 264.0, r.end.y - 90.0, 220.0, 62.0), "没开卖" if shutdown else ("下单中" if wait else "下单"), "dead" if shutdown or wait else "hot")


## 收银台：演示用，不接任何真实支付
func _cashier(pen: HK.Pen) -> void:
	var r := _sheet(pen, "收银台", not wait)
	_mark(pen, r, "coins", Rect2(r.position.x + 225.0, r.position.y + 136.0, 200.0, 200.0))
	var tag := Rect2(r.position.x + 162.0, r.position.y + 25.0, 232.0, 34.0)
	K.flat(pen, "测试环境，不会扣钱", tag.position.x, tag.get_center().y, 18, K.INK)
	var sku := str(_bill.get("sku", ""))
	var nm: String = {"plus": "成长计划", "max": "典藏计划", "up": "升级典藏计划"}.get(sku, "%d 个等级" % int(_bill.get("n", 1)))
	var y := r.position.y + 128.0
	for e: Array in [["买的是", nm], ["单号", str(_bill.get("id", "")).left(8)], ["付款方式", "模拟支付"]]:
		K.flat(pen, str(e[0]), r.position.x + 44.0, y, 21, K.INK_SUB)
		K.flat(pen, str(e[1]), r.end.x - 44.0, y, 22, K.INK, 2)
		pen.poly(Cap.rr(Rect2(r.position.x + 44.0, y + 25.0, r.size.x - 88.0, 2.0), 1.0), Color(0, 0, 0, 0.09))
		y += 54.0
	K.flat(pen, "合计", r.position.x + 44.0, y + 16.0, 22, K.INK_SUB)
	K.flat(pen, Txt.yuan(int(_bill.get("fen", 0))), r.end.x - 44.0, y + 14.0, 44, K.HOT_D, 2, Cap.slant())
	if not wait:
		_btn(pen, "x", Rect2(r.position.x + 44.0, r.end.y - 92.0, 200.0, 62.0), "先不买")
	_btn(pen, "pay", Rect2(r.end.x - 344.0, r.end.y - 92.0, 300.0, 62.0), "确认中" if wait else "模拟付款", "dead" if wait else "hot")


func _intro(pen: HK.Pen) -> void:
	var last: Array = s["last"]
	var back := not last.is_empty()
	var r := _sheet(pen)
	var th := Txt.theme(S.theme_id(s))
	# 左边这一季的画
	var q := Rect2(r.position + Vector2(14.0, 14.0), Vector2(354.0, r.size.y - 28.0))
	var art: Texture2D = page.call("poster")
	pen.flush(_on)
	K.pic(_on, q, art, 14.0, K.cover(art, q, Vector2(0.4, 0.1)), Color.WHITE if art != null else VK.ACCENT)
	if art == null:
		pen.icon(Art.main("mark"), q.get_center(), 250.0)
	var x := q.end.x + 40.0
	var w := r.end.x - 44.0 - x
	K.flat(pen, "%s开张" % Txt.season(int(s["s"])), x, r.position.y + 62.0, 21, VK.ACCENT)
	K.fit(pen, str(th["title"]), x, r.position.y + 112.0, 44, w, K.INK, 0, Cap.slant())
	K.fit(pen, str(th["sub"]), x, r.position.y + 162.0, 21, w, K.INK_SUB)
	for i in Txt.INTRO.size():
		var y := r.position.y + 232.0 + 50.0 * float(i)
		_dot(pen, Vector2(x + 16.0, y), 16.0, i)
		K.fit(pen, Txt.INTRO[i], x + 48.0, y, 23, w - 48.0, K.INK)
	if back:
		var note := "，没领的都给你留着" if not (s["left"] as Dictionary).is_empty() else ""
		K.box(pen, Rect2(x, r.end.y - 186.0, w, 1.5), K.RULE)
		K.fit(pen, "上季冲到 %d 级，领了 %d 格%s" % [int(last[1]), int(last[3]), note], x, r.end.y - 152.0, 21, w, K.INK_SUB)
	_btn(pen, "x", Rect2(r.end.x - 304.0, r.end.y - 104.0, 260.0, 64.0), "开搞！", "main")


func _rules(pen: HK.Pen) -> void:
	var r := _sheet(pen, "怎么玩")
	_mark(pen, r, "feather", Rect2(r.end.x - 300.0, r.position.y + 96.0, 340.0, 340.0))
	var R := S.Rules.RULES
	var v := {"days": S.weeks() * 7, "cap": VK.fmt_int(int(R["WEEK_CAP"])), "box": VK.fmt_int(int(R["BOX"]["xp"]))}
	var y := r.position.y + 122.0
	for i in Txt.RULES.size():
		_dot(pen, Vector2(r.position.x + 58.0, y), 14.0, i)
		K.fit(pen, Txt.fill(Txt.RULES[i], v), r.position.x + 88.0, y, 21, r.size.x - 132.0, K.INK)
		y += 42.0
	# 每十级一档要多少经验
	K.flat(pen, "每级要多少经验", r.position.x + 44.0, y + 12.0, 20, K.INK_SUB)
	var xp: Array = R["XP"]
	var w := (r.size.x - 88.0 - 12.0 * 5.0) / 6.0
	for i in xp.size():
		var q := Rect2(r.position.x + 44.0 + (w + 12.0) * float(i), y + 36.0, w, 84.0)
		pen.poly(Cap.rr(q, 12.0), K.ROW_A)
		K.flat(pen, "%d~%d 级" % [i * 10 + 1, i * 10 + 10], q.get_center().x, q.position.y + 26.0, 18, K.INK_SUB, 1)
		K.flat(pen, VK.fmt_int(int(xp[i])), q.get_center().x, q.position.y + 56.0, 26, VK.ACCENT, 1)
	K.flat(pen, "今日任务 04:00 换，本周任务周一 04:00 换，本季任务一直留到季末", r.position.x + 44.0, r.end.y - 34.0, 18, K.INK_SUB)
