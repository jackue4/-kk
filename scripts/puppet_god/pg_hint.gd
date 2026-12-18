extends CanvasLayer
## 「牵丝之神」的提示条（2026-12-16）：屏幕下方一条斜切深色片 —— 第一次绷线教你斩、缠身 / 拽神时提示连按攻 + 进度。画法照晴空漫画的局内套件。故意不写 class_name。

const VK := preload("res://scripts/vivid/vk.gd")
const HK := preload("res://scripts/vivid/hud_kit_raid.gd")

var _c: Control
var _txt := ""
var _key := ""
var _prog := -1.0
var _left := 0.0
var _a := 0.0
var _pop := 0.0
var _col := VK.YELLOW


func _ready() -> void:
	layer = 12
	_c = Control.new()
	_c.set_anchors_preset(Control.PRESET_FULL_RECT)
	_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_c)
	_c.draw.connect(_draw_hint)


## 说一句话 sec 秒；key = 左边的小签（按哪个键），prog >= 0 画进度
func say(txt: String, sec: float, key := "", prog := -1.0, col := VK.YELLOW) -> void:
	if txt != _txt:
		_pop = 1.0
	_txt = txt
	_key = key
	_prog = prog
	_left = sec
	_col = col


func bump() -> void:
	_pop = 1.0


func off() -> void:
	_left = 0.0


func _process(dt: float) -> void:
	_left = maxf(_left - dt, 0.0)
	_pop = maxf(_pop - dt * 5.0, 0.0)
	_a = move_toward(_a, 1.0 if _left > 0.0 else 0.0, dt * 6.0)
	_c.visible = _a > 0.01
	if _c.visible:
		_c.queue_redraw()


func _draw_hint() -> void:
	var vs := _c.size
	var k := clampf(vs.y / 720.0, 0.62, 2.0)
	var fs := int(26.0 * k)
	var h := 46.0 * k
	var tw := VK.text_w(VK.title(), _txt, fs)
	var kw := HK.chip_w(_key, int(22.0 * k), h * 0.74) + 12.0 * k if _key != "" else 0.0
	var w := tw + kw + 64.0 * k
	var r := Rect2(Vector2((vs.x - w) * 0.5, vs.y * 0.60 - _pop * 5.0 * k), Vector2(w, h))
	HK.glass(_c, r, _col, HK.K, _a)
	var x := r.position.x + 30.0 * k
	if _key != "":
		HK.chip(_c, Vector2(x, r.get_center().y - h * 0.37), _key, _col, int(22.0 * k), h * 0.74, _a)
		x += kw
	VK.text(_c, VK.title(), _txt, x, r.get_center().y, fs, Color(VK.WHITE, _a), 0)
	if _prog >= 0.0:
		var b := Rect2(r.position + Vector2(0.0, h + 6.0 * k), Vector2(w, 9.0 * k))
		VK.fill(_c, VK.para(b), Color(VK.GLASS.r, VK.GLASS.g, VK.GLASS.b, 0.8 * _a))
		VK.fill(_c, VK.para(Rect2(b.position, Vector2(maxf(w * clampf(_prog, 0.0, 1.0), 10.0 * k), b.size.y))), Color(_col, _a))
