extends "res://scripts/metro/mt_kit.gd".Section
## UI-01 公用套件：整屏页里的一屏。页（mt_page.gd）管上下两条黑、余额、页签、收手指、发交易、弹窗；一屏只管中间那块自己的东西。
## size 是中间整条的大小，坐标都从中间那条的左上角算起。故意不写 class_name。

const K := preload("res://scripts/metro/mt_kit.gd")
const MArt := preload("res://scripts/metro/mt_art.gd")
const Item := preload("res://scripts/metro/mt_item.gd")
const Grid := preload("res://scripts/metro/mt_grid.gd")
const Type := preload("res://scripts/metro/mt_type.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Cap := K.Cap
const VK := K.VK
const HK := K.HK
const Cell := K.Cell
const M := K.M

const LEFT_W := 320.0            # 左边蓝牌子多宽，不算刘海让出来的那截

var key := ""                    # 在页里叫什么
var inset := 0.0                 # 两头让出来多宽
var grids: Array[Grid] = []      # 会滚的格子，页负责把手指转过去


## 摆东西。改窗口大小会整个重来一遍，arg 是打开时带的话（选中谁、从哪儿来）
func build(_arg: Dictionary) -> void:
	pass


## 重摆之前把选中的、滚到哪儿的交出来，下一次 build 当 arg 收回去
func keep() -> Dictionary:
	return {}


## 新的一屏多久「到站」：旧的那屏在这一刻收走
func hit_t() -> float:
	return 0.24


## 旧的这屏被顶开时怎么走。to 是下一屏叫什么；返回 true 表示自己走，不要页帮忙推
func leave(_to: String) -> bool:
	return false


## 页脚左边那句话；空的就不写
func note() -> String:
	return ""


## 左上角余额前头要不要一个返回箭头
func has_back() -> bool:
	return false


## 按了 Esc，这一屏自己有要先退的（多选之类）就退掉并回 true；回 false 才轮到返回和关页
func esc() -> bool:
	return false


## 选中的那格底下要红点吗之类，由页问：[页签编号]
func dots() -> Array:
	return []


func new_grid(r: Rect2, cols: int, cell: Vector2, gap: Vector2, paint: Callable, id := "g") -> Grid:
	var g := Grid.new()
	g.position = r.position
	g.size = r.size
	g.setup(cols, cell, gap, paint, id)
	add_child(g)
	grids.append(g)
	return g


func hit(p: Vector2) -> Array:
	for g in grids:
		if g.visible and Rect2(g.position, g.size).has_point(p):
			var h := g.hit(p - g.position)
			if str(h[0]) != "":
				return [h[0], (h[1] as Vector2) + g.position]
	return super(p)


func pull(p: Vector2, d: Vector2) -> bool:
	for g in grids:
		if g.visible and Rect2(g.position, g.size).has_point(p):
			return g.pull(d.y)
	return super(p, d)


func let_go(v: Vector2) -> void:
	for g in grids:
		g.let_go(v.y)
	super(v)


func wheel(d: float) -> void:
	for g in grids:
		if g.visible:
			g.wheel(d)
			return


func tick(dt: float) -> bool:
	var on := false
	for g in grids:
		on = g.tick(dt) or on
	return on


func redraw() -> void:
	super()
	for g in grids:
		g.redraw()


## 左边那块蓝牌子：两道大折痕，一枚放大的底纹，右下一片网点
func board(nm: String, w := LEFT_W) -> Cell:
	return add(func(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
		K.box(pen, Rect2(Vector2.ZERO, sz), VK.ACCENT)
		pen.poly(PackedVector2Array([Vector2.ZERO, Vector2(sz.x, 0.0), Vector2(sz.x, sz.y * 0.13), Vector2(0.0, sz.y * 0.4)]), Color(1, 1, 1, 0.055))
		pen.poly(PackedVector2Array([Vector2(0.0, sz.y * 0.74), Vector2(sz.x, sz.y * 0.47), sz, Vector2(0.0, sz.y)]), Color(K.BLACK, 0.07))
		var s := sz.x * 1.35
		K.stamp(pen, nm, Rect2(-s * 0.36, sz.y * 0.1, s, s), Rect2(Vector2.ZERO, sz), Color(1, 1, 1, 0.07))
		var hd := sz.y * 0.8
		K.stamp(pen, "half", Rect2(sz.x - hd, sz.y - hd, hd, hd), Rect2(Vector2.ZERO, sz), Color(1, 1, 1, 0.12)), Rect2(0.0, 0.0, w + inset, size.y))
