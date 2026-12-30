extends Control
## UI-01 商店：贩卖机里的一层货（换类时整层往上往下推）和几样公用的画法：隔板、货、价签。
## 格子都登记在商店那一屏（sh_counter.gd）的 cells 里，这里只多记一份 mine，换层时一起收走。故意不写 class_name。

const D := preload("res://scripts/shop/sh_data.gd")
const K := preload("res://scripts/metro/mt_kit.gd")
const MArt := preload("res://scripts/metro/mt_art.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Cap := K.Cap
const VK := K.VK
const HK := K.HK
const Cell := K.Cell
const M := K.M

const RAIL := 60.0               # 隔板前沿多高，价签挂在上面
const RAIL_C := Color("2b3a7c")
const RAIL_L := Color("5f78d6")
const ROUND := 16.0
const WORDS := ["生命", "目标", "伤害", "撤离", "读条", "受到", "减半", "地图", "探测", "半径", "搜点", "多出", "一件", "重击", "命中", "几率", "追斩", "一次",
		"魔法", "一轮", "放完", "冷却", "变身", "时长", "击败", "一个", "敌人", "完美", "闪避", "弹反"]

var pane: K.Section              # 商店那一屏
var page: Node
var cat := ""
var win := Rect2()               # 橱窗，那一屏里的坐标
var mine: Array[Cell] = []


func setup(to: K.Section, which: String, r: Rect2) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	pane = to
	page = to.page
	cat = which
	win = r


## 摆东西。keep 是改窗口大小前交出来的那份
func build(_keep: Dictionary) -> void:
	pass


func keep() -> Dictionary:
	return {}


func sync() -> void:
	redraw()


func actions() -> Array:
	return []


func tap(_id: String) -> bool:
	return false


## 买成了的那件
func bought(_what: String) -> void:
	pass


## 这一层落定时货怎么进来，过 wait 秒开始
func land(_wait: float) -> void:
	pass


func put(paint: Callable, r: Rect2) -> Cell:
	var c: Cell = pane.add(paint, r, self)
	c.pivot_offset = r.size * 0.5
	mine.append(c)
	return c


func redraw() -> void:
	for c in mine:
		c.queue_redraw()


## 折行：先在逗号、句号后头断，断出来那截太短才照宽度断；照宽度断的时候不把一个词拆成两行
static func even(t: String, fs: int, w: float, most: int) -> PackedStringArray:
	var out := PackedStringArray()
	while t != "" and out.size() < most:
		var ls := K.wrap(t, fs, w)
		if K.width(ls[0], fs) > w:      # 折行时行尾的逗号、百分号会挂到外头，窄屏上就顶到块边了：留一个字的空再折
			ls = K.wrap(t, fs, w - float(fs))
		var l := ls[0]
		if ls.size() > 1:
			var n := l.length()
			while n > 0 and not l[n - 1] in "，。；、":
				n -= 1
			if K.width(l.left(n), fs) > w * 0.42:
				l = l.left(n)
			elif WORDS.has(l.right(1) + ls[1].left(1)):
				l = l.left(-1)
		t = t.substr(l.length()).strip_edges()
		out.append(l.strip_edges())
	if t != "":
		out[most - 1] += "…"
	return out


## 一件件掉到隔板上，弹一下
static func drop(c: Cell, wait: float) -> void:
	c.slip = Vector2(0.0, -260.0)
	M.show(c, 0.04, wait)
	var t := M.tw(c)
	t.tween_property(c, "slip", Vector2.ZERO, 0.14).set_delay(wait).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	t.tween_property(c, "slip", Vector2(0.0, -11.0), 0.05).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	t.tween_property(c, "slip", Vector2.ZERO, 0.06).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)


# ====================================================================
# 画
# ====================================================================

## 几层隔板：上沿一道亮边，底下投一片影子
func shelves(rows: int, r: Rect2) -> void:
	put(func(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
		var h := sz.y / float(rows)
		for i in rows:
			var y := h * float(i + 1) - RAIL
			K.box(pen, Rect2(0.0, y, sz.x, RAIL), RAIL_C, RAIL_C.lerp(K.BLACK, 0.25))
			K.box(pen, Rect2(0.0, y, sz.x, 4.0), RAIL_L)
			if i < rows - 1:
				K.box(pen, Rect2(0.0, y + RAIL, sz.x, 30.0), Color(K.BLACK, 0.4), Color(K.BLACK, 0.001)), r)


## 选中：黄圈，底下露一版橙。整个商店都用这一种
static func ring(pen: HK.Pen, r: Rect2, rad := ROUND) -> void:
	K.soft(pen, Rect2(r.position + Vector2(-3.0, -3.0), r.size + Vector2(12.0, 13.0)), K.HOT, rad + 6.0)
	K.soft(pen, r.grow(6.0), K.GO, rad + 6.0)


## 一件货：黑头写名字，彩底上压一角网点，图标在上面。sel = 选中
## d = {name, hi 上沿的颜色, low 下沿的颜色, tex 图, tag 品质小牌, tint 小牌上那颗点}；head 黑头多高，foot 底下留多高给说明
static func pack(pen: HK.Pen, c: Cell, r: Rect2, d: Dictionary, sel: bool, head := 48.0, foot := 0.0, size := 0.86) -> void:
	if sel:
		ring(pen, r)
	K.soft(pen, r, K.BLACK, ROUND)
	var b := Rect2(r.position.x, r.position.y + head, r.size.x, r.size.y - head - foot)
	var low := 0.0 if foot > 0.0 else ROUND
	var body := Cap.rr4(b, 0.0, 0.0, low, low)
	shade(pen, body, b, d["hi"], d["low"])
	pen.flush(c)
	var s := maxf(b.size.x, b.size.y)
	K.cut(c, body, Rect2(b.end - Vector2(s, s) * 0.92, Vector2(s, s)), MArt.sheet(), MArt.print_at("half"), Color(1, 1, 1, 0.24))
	pen.icon(d["tex"], b.get_center() - Vector2(0.0, b.size.y * 0.02), minf(b.size.x, b.size.y) * size)
	# 品质、手里有几张写在牌头右边：原来那枚小牌子压在图上，手机上字也看不清
	var y := r.position.y + head * 0.5
	var end := r.end.x - 16.0
	if str(d["tag"]) != "":
		end -= K.width(str(d["tag"]), 22) + 20.0
		pen.circle(Vector2(end + 6.0, y), 6.0, d["tint"])
		K.flat(pen, str(d["tag"]), end + 20.0, y, 22, Color(1, 1, 1, 0.86))
	K.fit(pen, str(d["name"]), r.position.x + 18.0, y, roundi(head * 0.5), end - r.position.x - 26.0, Color.WHITE)


## 任意形状从上往下渐变
static func shade(pen: HK.Pen, shape: PackedVector2Array, b: Rect2, hi: Color, low: Color) -> void:
	var cols := PackedColorArray()
	for p in shape:
		cols.append(hi.lerp(low, clampf((p.y - b.position.y) / b.size.y, 0.0, 1.0)))
	pen.draw_polygon(shape, cols)


## 白价签，挂在隔板前沿。poor = 钱不够，褪成灰的
static func price_tag(pen: HK.Pen, r: Rect2, price: int, poor: bool) -> void:
	K.soft(pen, Rect2(r.position + Vector2(0.0, 4.0), r.size), Color(K.BLACK, 0.35), 12.0)
	K.soft(pen, r, K.ROW_B if poor else K.HEAD, 12.0)
	var s := VK.fmt_int(price)
	var fs := VK.fit_fs(Cap.font(), s, 27, r.size.x - 62.0, 18)
	var x := r.get_center().x - (K.width(s, fs) + 38.0) * 0.5
	var y := r.get_center().y
	pen.icon(MArt.icon("lingshi"), Vector2(x + 15.0, y), 32.0, Color(1, 1, 1, 0.6) if poor else Color.WHITE)
	K.flat(pen, s, x + 38.0, y, fs, K.INK_SUB if poor else K.INK)
