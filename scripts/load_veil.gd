extends Control
## 通用载入页（2026-12-03，用户：「现在进入法诀，启灵的界面，都会卡加载，需要加载的情况，我希望你跟图鉴界面一样，有一个loading的界面，避免卡顿」）。
## 照图鉴的载入页（page_codex3d.gd）：星空（图鉴同一张 codex_present 着色器，scene_k = 0 = 只画星空）+ 大字题名 + 一行「…中」呼吸 + 一道两头收尖的细进度线。
## 用法：var v := LoadVeil.make(page, "上古启灵", "引 星 入 界")   # 先盖上（页在后面一步步搭）
##       v.progress = 0..1                                       # 搭到哪了（显示的线会缓缓追过去）
##       v.finish()                                              # 搭好了：线走满、至少盖够 MIN_S 秒，再淡出、自己删（发 gone）
## 盖着的时候吃掉鼠标（底下的页还没好），树暂停也照走。故意不写 class_name：const LoadVeil := preload("res://scripts/load_veil.gd")。

signal gone

const SELF_PATH := "res://scripts/load_veil.gd"
const SH_SPACE := "res://shaders/codex_present.gdshader"
const STAR_PATH := "res://assets/inherit/draw3d/stars.png"
const NOISE_PATH := "res://fx/cine/cine_noise.png"
const UiStyle := preload("res://scripts/ui_style.gd")
const MIN_S := 0.5          # 至少盖这么久（搭得快的机器上别一闪而过）
const FADE_S := 0.32
const BAR_W := 360.0

var title_text := ""
var sub_text := ""
var progress := 0.0

var _shown := 0.0
var _t := 0.0
var _done := false
var _fade := -1.0           # ≥ 0 = 在淡出（已经走了几秒）
var _bg: ColorRect
var _mat: ShaderMaterial
var _title: Label
var _sub: Label
var _bar: Control


static func make(parent: Node, title: String, sub: String) -> Control:
	var v: Control = (load(SELF_PATH) as GDScript).new()
	v.set("title_text", title)
	v.set("sub_text", sub)
	parent.add_child(v)
	return v


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_bg = ColorRect.new()
	_bg.color = Color(0.03, 0.03, 0.08)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(SH_SPACE):
		_mat = ShaderMaterial.new()
		_mat.shader = load(SH_SPACE) as Shader
		_mat.set_shader_parameter("star_tex", load(STAR_PATH) as Texture2D)
		_mat.set_shader_parameter("noise_tex", load(NOISE_PATH) as Texture2D)
		_mat.set_shader_parameter("scene_k", 0.0)
		_bg.material = _mat
	add_child(_bg)
	_title = _label(title_text, 92, Color(1.0, 0.9, 0.7), true, 10)
	_sub = _label(sub_text, 32, Color(0.86, 0.84, 0.95), true, 6)
	_bar = Control.new()
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.draw.connect(_draw_bar)
	add_child(_bar)
	resized.connect(_layout)
	_layout()


func _label(text: String, fs: int, col: Color, brush: bool, outline: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", UiStyle.brush() if brush else UiStyle.kai())
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0.03, 0.025, 0.035, 0.92))
	l.add_theme_constant_override("outline_size", outline)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


func _layout() -> void:
	var us := size
	_bg.size = us
	if _mat != null:
		_mat.set_shader_parameter("aspect", us.x / maxf(us.y, 1.0))
	_title.size = Vector2(us.x, 120.0)
	_title.position = Vector2(0.0, us.y * 0.5 - 118.0)
	_sub.size = Vector2(us.x, 48.0)
	_sub.position = Vector2(0.0, us.y * 0.5 + 20.0)
	_bar.size = Vector2(BAR_W, 16.0)
	_bar.position = Vector2((us.x - BAR_W) * 0.5, us.y * 0.5 + 84.0)


## 搭好了：线走满、盖够 MIN_S 秒后淡出、自己删
func finish() -> void:
	_done = true


## 还盖着（没开始淡出）
func covering() -> bool:
	return _fade < 0.0


func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	_t += dt
	var want := 1.0 if _done else clampf(progress, 0.0, 0.97)
	_shown = move_toward(_shown, want, dt * (3.0 if _done else 1.6))
	_sub.modulate.a = 0.55 + 0.45 * sin(_t * 3.4)
	_bar.queue_redraw()
	if _fade < 0.0:
		if _done and _t >= MIN_S and _shown >= 0.999:
			_fade = 0.0
			mouse_filter = Control.MOUSE_FILTER_IGNORE
		return
	_fade += dt
	modulate.a = 1.0 - clampf(_fade / FADE_S, 0.0, 1.0)
	if _fade >= FADE_S:
		gone.emit()
		queue_free()


## 进度：一道细线，两头收尖，走到哪亮到哪（同图鉴）
func _draw_bar() -> void:
	var w := _bar.size.x
	var y := _bar.size.y * 0.5
	_bar.draw_line(Vector2(0.0, y), Vector2(w, y), Color(1.0, 1.0, 1.0, 0.16), 2.0, true)
	if _shown > 0.0:
		_bar.draw_line(Vector2(0.0, y), Vector2(w * _shown, y), Color(1.0, 0.86, 0.56, 0.95), 3.0, true)
		_bar.draw_circle(Vector2(w * _shown, y), 4.5, Color(1.0, 0.95, 0.8), true, -1.0, true)
