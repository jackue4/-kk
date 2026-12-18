extends SceneTree
## 通用载入页（scripts/load_veil.gd，2026-12-14 斜条扫入 → 白线拼框 → 菱形窗打开）的逐帧样张：不进游戏，把载入页盖在一张假页面上，
## 按写死的时间点一帧帧摆（不靠墙钟，隐藏窗口卡不卡都一样），拼成一张胶片 _shots/preview/veil_film_<tag>.jpg（从左到右、从上到下）。
## 用法（要真窗口，走 run_hidden）：
##   python _tasks/trailer/run_hidden.py . _shots/vg --resolution 1600x900 [--rendering-method gl_compatibility] -s res://_tasks/vivid/veil_gallery.gd -- [--tag=xx] [--web-fonts] [--title=法 诀] [--sub=开 台 试 诀] [--big=时间,时间]
##   --big：另外把这几个时间点各存一张大图 veil_big_<tag>_<n>.jpg（时间 ≥ 10 = 打开阶段，10.2 = 打开后 0.2 秒）

const UiStyle := preload("res://scripts/ui_style.gd")
const LoadVeil := preload("res://scripts/load_veil.gd")
const VK := preload("res://scripts/vivid/vk.gd")

## [盖上后的秒数, 打开后的秒数（< 0 = 还没打开）, 进度]
const PLAN := [[0.1, -1.0, 0.0], [0.18, -1.0, 0.0], [0.26, -1.0, 0.0], [0.34, -1.0, 0.05],
		[0.42, -1.0, 0.1], [0.5, -1.0, 0.15], [0.57, -1.0, 0.2], [0.66, -1.0, 0.3],
		[0.8, -1.0, 0.45], [1.1, -1.0, 0.7], [1.6, -1.0, 0.93], [1.7, 0.06, 1.0],
		[1.7, 0.16, 1.0], [1.7, 0.26, 1.0], [1.7, 0.34, 1.0], [1.7, 0.44, 1.0]]

var _tag := "d"
var _title := "法 诀"
var _sub := "开 台 试 诀"
var _big: Array = []
var _veil: Control
var _i := -2
var _wait := 0
var _film: Image
var _started := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	UiStyle.force_bundled = args.has("--web-fonts")
	for a: String in args:
		if a.begins_with("--tag="):
			_tag = a.get_slice("=", 1)
		elif a.begins_with("--title="):
			_title = a.get_slice("=", 1)
		elif a.begins_with("--sub="):
			_sub = a.get_slice("=", 1)
		elif a.begins_with("--big="):
			for v: String in a.get_slice("=", 1).split(","):
				_big.append(float(v))
	# 假页面：晴空漫画的浅底 + 一块白卡 + 标题（看菱形窗里露出来的是什么）
	var page := Control.new()
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.draw.connect(func() -> void:
		var s := page.size
		page.draw_rect(Rect2(Vector2.ZERO, s), VK.BG)
		var x := 0.0
		while x < s.x:
			page.draw_line(Vector2(x, 0.0), Vector2(x, s.y), VK.GRID, 1.0)
			x += 64.0
		page.draw_rect(Rect2(s.x * 0.08, s.y * 0.2, s.x * 0.38, s.y * 0.62), VK.BLUE)
		page.draw_rect(Rect2(s.x * 0.52, s.y * 0.2, s.x * 0.4, s.y * 0.62), VK.PAPER)
		VK.text(page, VK.title(), "页面搭好了", s.x * 0.54, s.y * 0.3, 54, VK.INK)
		for i in 5:
			page.draw_rect(Rect2(s.x * 0.54, s.y * (0.4 + 0.07 * float(i)), s.x * 0.34, s.y * 0.04), Color(VK.INK, 0.12)))
	root.add_child(page)


func _process(_dt: float) -> bool:
	if not _started:
		_started = true
		_veil = LoadVeil.make(root, _title, _sub)
		_veil.set_process(false)      # 时间自己摆
		for b: float in _big:
			PLAN.is_empty()
		return false
	var plan: Array = PLAN.duplicate()
	for b: float in _big:
		plan.append([1.7, b - 10.0, 1.0] if b >= 10.0 else [b, -1.0, clampf(b / 1.7, 0.0, 0.95)])
	if _wait > 0:
		_wait -= 1
		return false
	if _i >= 0:
		# 上一格画完了：收
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		if _i < PLAN.size():
			var cols := 4
			var tw := 800
			var th := int(round(float(img.get_height()) * float(tw) / float(img.get_width())))
			if _film == null:
				_film = Image.create(cols * tw, ((PLAN.size() + cols - 1) / cols) * th, false, Image.FORMAT_RGB8)
			var sm := img.duplicate() as Image
			sm.resize(tw, th, Image.INTERPOLATE_LANCZOS)
			_film.blit_rect(sm, Rect2i(Vector2i.ZERO, Vector2i(tw, th)), Vector2i((_i % cols) * tw, (_i / cols) * th))
		else:
			var out := "res://_shots/preview/veil_big_%s_%d.jpg" % [_tag, _i - PLAN.size()]
			img.save_jpg(out, 0.9)
			print("saved ", out)
	_i = maxi(_i, -1) + 1
	if _i >= plan.size():
		var path := "res://_shots/preview/veil_film_%s.jpg" % _tag
		_film.save_jpg(path, 0.86)
		print("saved ", path)
		return true
	var st: Array = plan[_i]
	_veil.set("_t", float(st[0]))
	_veil.set("_out", float(st[1]))
	_veil.set("_shown", float(st[2]))
	(_veil.get("_fg") as Control).queue_redraw()
	_wait = 2
	return false
