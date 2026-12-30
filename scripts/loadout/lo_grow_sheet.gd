extends Control
## UI-01 养成页右边的一张纸：左边一条斜边压着海报，铺到最右，露出来的两个角是圆的。整屏只有这一道斜边。
## 纸上的东西都是圆角块，左右对齐成一条线（left / x1），块和块之间留 GAP。三张各写各的 lay()，这里是公用的。
## 小块用 part() 加，点击范围写在小块里；坐标就是这一屏的坐标，所以纸停下时 position 是 0。故意不写 class_name。

const K := preload("res://scripts/metro/mt_kit.gd")
const MArt := preload("res://scripts/metro/mt_art.gd")
const Type := preload("res://scripts/metro/mt_type.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Inh := preload("res://scripts/inherit/inherit_defs.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")
const Text := preload("res://scripts/loadout/lo_grow_text.gd")
const Cap := K.Cap
const VK := K.VK
const HK := K.HK
const Cell := K.Cell
const M := K.M

const PAPER := Color("dfe2e9")   # 纸和灰掉的那几样，和校准页同一套灰
const OFF := Color("d0d4df")
const OFF_INK := Color("5f6679")
const DEEP := Color("26305c")    # 深蓝卡上再垫一层
const EDGE := 24.0               # 离纸的上下边
const GAP := 14.0
const RAD := K.SOFT + 4.0        # 一行一行的块；说明那种大块用 K.SHEET

var g: Control                   # lo_grow.gd
var H := 704.0
var parts: Array[Cell] = []
var touch := DisplayServer.is_touchscreen_available() or OS.get_cmdline_user_args().has("--touch")


func setup(pane: Control, arg: Dictionary) -> void:
	g = pane
	H = size.y
	g.call("raw", _paint_base, Rect2(Vector2.ZERO, size), self)
	lay(arg)


func lay(_arg: Dictionary) -> void:
	pass


## 改窗口大小时要带过去的
func keep() -> Dictionary:
	return {}


## 纸推到位的同时，上面的东西跟着一块块到
func enter(wait: float) -> void:
	for i in parts.size():
		M.from(parts[i], Vector2(150.0 + 30.0 * float(i), 0.0), 0.3, wait + 0.03 * float(i))


## 换了一枚传承
func swap(_dir: float) -> void:
	pass


func sync() -> void:
	pass


func note() -> String:
	return ""


func actions() -> Array:
	return []


func tap(_what: String, _p: Vector2) -> bool:
	return false


func slide(_p: Vector2) -> void:
	pass


# ---------------------------------------------------------------- 小工具
func part(paint: Callable, r: Rect2) -> Cell:
	var c: Cell = g.call("add", paint, r, self)
	c.pivot_offset = r.size * 0.5
	parts.append(c)
	return c


func id() -> String:
	return str(g.get("id"))


## 左右两条线，纸上所有的块都贴着它们
func left() -> float:
	return float(g.call("left"))


func x1() -> float:
	return float(g.call("x1"))


## 48 像素往上的大字用哪套字，一律斜着
static func big(s: String) -> Font:
	return VK.big(Cap.slant(), s)


## 哪个键放：手机上是 1～4
func key_of(i: int) -> String:
	return str(i + 1) if touch else str(Inh.SKILL_KEYS[i])


## 秒数、倍率：整的不带小数点
static func num(v: float, step := 0.1) -> String:
	return String.num(snappedf(v, step), 2).trim_suffix(".0")


## 一整块底
func card(pen: HK.Pen, sz: Vector2, col: Color, rad := RAD) -> void:
	K.soft(pen, Rect2(Vector2.ZERO, sz), col, rad)


## 纸底下露一道暗的，压在海报和旧的那张纸上才分得开
func _paint_base(pen: HK.Pen, _sz: Vector2, _c: Cell) -> void:
	var shape: PackedVector2Array = g.call("paper")
	pen.poly(Transform2D(0.0, Vector2(-9.0, 0.0)) * shape, Color(K.BLACK, 0.2))
	pen.poly(shape, PAPER)
