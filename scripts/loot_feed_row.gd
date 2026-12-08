extends Control
## 顶部「获得」提示的一条（2026-11-30 起：每拿到一件在屏幕顶部正中弹一条，raid_hud.gd 的 feed / _tick_feed 管排队、进场、退场）。
## 2026-12-08「晴空漫画」换风格（_tasks/vivid/STYLE.md，局内 = 暗）：原来的国风朱橙绶带 + 米白圆章换成
##   · 深色斜切卡（VK.GLASS）+ 左边一道品阶色条 + 细白边 + 硬投影（hud_kit_raid.glass）
##   · 图标压在一块淡彩品阶色的白斜片上（比卡高一点、探出上下沿，像贴上去的贴纸），斜片底边一道品阶色
##   · 字：「获得」黄绿小斜签（raid_hud 建 Label 时套的样式盒）、物品名白色得意黑、「×N」黄色大号斜体数字
##   · 古宝 / 通天灵宝（hot）：图标身后炸一圈漫画放射线，卡面隔一会儿扫过一道斜光（只有这种开 _process）
## 进场（从右边滑进来带回弹）、退场（往右上斜着收走）是 raid_hud._tick_feed 每帧摆位置 / 缩放 / 透明度。
## 尺寸由 setup / relayout 按字宽算好写进 custom_minimum_size。故意不写 class_name：用 preload 引用（raid_hud.gd）。

const VK := preload("res://scripts/vivid/vk.gd")
const HK := preload("res://scripts/vivid/hud_kit_raid.gd")

const H := 58.0
const PLATE := Vector2(58.0, 52.0)     # 图标那块白斜片
const BAND_H := 44.0                  # 深色卡的高度（上下各让一点给斜片探出来）

var accent := Color.WHITE     # 品阶色（左色条 / 斜片底边 / 放射线）
var hot := false
var _w := 300.0
var _icon: TextureRect
var _labels: Array = []       # [Label, ...] 从左到右
var _gap := 10.0
var _t := 0.0
var _last := 0
var _seed := 0


## tier >= 3（古宝 / 通天灵宝）= hot
func setup(tex: Texture2D, labels: Array, tier_col: Color, tier := 0) -> void:
	accent = tier_col
	hot = tier >= 3
	_seed = randi()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if tex != null:
		_icon = TextureRect.new()
		_icon.texture = tex
		_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_icon.size = Vector2(42.0, 42.0)
		_icon.position = _plate_rect().get_center() - _icon.size * 0.5 + Vector2(0.0, -2.0)
		_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_icon)
	_labels = labels
	for l: Label in labels:
		if not l.has_theme_stylebox_override("normal"):
			l.add_theme_color_override("font_outline_color", HK.OUT)
			l.add_theme_constant_override("outline_size", 3)
		add_child(l)
	relayout()
	set_process(hot)


func _plate_rect() -> Rect2:
	return Rect2(Vector2(16.0, (H - PLATE.y) * 0.5), PLATE)


## 字宽变了（×N 跳数）重新排
func relayout() -> void:
	var x := _plate_rect().end.x + 14.0
	for l: Label in _labels:
		if not l.visible:
			continue
		var ms := l.get_minimum_size()
		l.size = ms
		l.position = Vector2(x, H * 0.5 - ms.y * 0.5 - 1.0)
		x += ms.x + _gap
	_w = x + 22.0
	custom_minimum_size = Vector2(_w, H)
	size = custom_minimum_size
	queue_redraw()


func _process(_dt: float) -> void:
	var us := Time.get_ticks_usec()
	var dt := clampf(float(us - _last) * 1e-6, 0.0, 0.1) if _last > 0 else 0.0
	_last = us
	_t += dt
	queue_redraw()


func _draw() -> void:
	var pr := _plate_rect()
	var ic := pr.get_center()
	# 古宝 / 通天灵宝：图标身后一圈放射线（先画，卡压在上面，只露出上下两头）
	if hot and _t < 0.8:
		HK.rays(self, ic, VK.YELLOW, 14.0, 96.0, 18, _t / 0.8, _seed)
		HK.rays(self, ic, accent, 10.0, 70.0, 12, clampf((_t - 0.08) / 0.7, 0.0, 1.0), _seed + 7)
	var r := Rect2(Vector2(0.0, (H - BAND_H) * 0.5), Vector2(_w - 6.0, BAND_H))
	var pts := HK.glass(self, r, accent, 0.2, 1.0, 0.2, 7.0)
	# 扫光（hot）：每 1.6 秒一道
	if hot:
		var ph := fmod(_t + 1.2, 1.6) / 0.5
		if ph < 1.0:
			var sx := lerpf(-BAND_H, _w + BAND_H * 0.3, ph)
			var g := PackedVector2Array([Vector2(sx, r.end.y), Vector2(sx + 20.0, r.end.y), Vector2(sx + 20.0 + BAND_H * 0.6, r.position.y), Vector2(sx + BAND_H * 0.6, r.position.y)])
			VK.fill_clip(self, g, pts, Color(1, 1, 1, 0.2))
	# 图标的白斜片：硬投影 + 淡彩品阶色 → 白 + 墨边 + 底边一道品阶色
	var pp := VK.para(pr, 0.14)
	VK.fill(self, VK.shift(pp, Vector2(3.0, 4.0)), Color(VK.INK, 0.6))
	VK.fill_vgrad(self, pp, accent.lerp(Color.WHITE, 0.62), Color.WHITE)
	VK.fill_clip(self, VK.para(Rect2(Vector2(pr.position.x - 10.0, pr.end.y - 6.0), Vector2(pr.size.x + 20.0, 6.0)), 0.0), pp, accent)
	VK.outline(self, pp, VK.INK, 2.0)
