extends Control
## 上古传承（fix 轮，2026-11-26）：主城里提前把传承页要用的字（按 字号 / 描边 分组）排一遍。
## 为什么：网页 / 手机用的是随包的毛笔字体，每个「字号 × 描边」第一次画到时现场光栅化——第一次开传承页、第一次换页时，
## 桌面上一下卡两三百毫秒，手机网页估计一秒上下（review_mobile_probe 的 hub / glyph 两档量的）。
## 怎么做：hud._inh_prime 在主城建好后挂一个这个；开机先等 DELAY 秒，之后每帧只排一小段（一组里最多 CHUNK 个字），
## 排完自己删掉。几乎透明、1×1、不挡点击。表在 glyph_table.gd（_tasks/inherit/ui_test.gd 的 glyphs 档倒出来、
## _tasks/inherit/make_glyph_table.py 生成）：只列界面真用到的 字号 / 描边 / 字，别多排（多排一种字号 = 多开一页字库贴图）。
## 只在用随包字体时排（桌面版用的是系统字体，表对不上，也不缺这点内存）。故意不写 class_name。

const UiStyle := preload("res://scripts/ui_style.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const TABLE_PATH := "res://scripts/inherit/glyph_table.gd"
const DELAY := 2.5
const CHUNK := 24

## 传承页的几个脚本开机时（hud._ready 里，本来就在载入）就先载好、一直拿着：第一次点「传承」时现编这些脚本要一百多毫秒（手机网页更久）
const SCRIPTS := ["res://scripts/inherit/inherit_ui.gd", "res://scripts/inherit/page_codex.gd", "res://scripts/inherit/page_grow.gd",
		"res://scripts/inherit/page_draw.gd", "res://scripts/inherit/page_forge.gd"]
static var _keep: Array = []

var _rows: Array = []          # [size, outline, text]
var _row := 0
var _pos := 0
var _wait := DELAY
var _font: Font
var _done_n := 0
var _t0 := 0
var _pf106_base: bool = OS.get_cmdline_user_args().has("--pf106-baseline")


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(1, 1)
	modulate = Color(1, 1, 1, 0.01)
	process_mode = Node.PROCESS_MODE_ALWAYS
	if _keep.is_empty():
		for p: String in SCRIPTS:
			if ResourceLoader.exists(p):
				_keep.append(load(p))
	if UiStyle.system_fonts() or not ResourceLoader.exists(TABLE_PATH):
		queue_free()
		return
	_font = UiStyle.kai()
	var tab: Variant = (load(TABLE_PATH) as GDScript).get_script_constant_map().get("TABLE")
	if tab is Array:
		_rows = tab
	if _rows.is_empty() or _font == null:
		queue_free()


func _process(dt: float) -> void:
	if _wait > 0.0:
		_wait -= dt
		if _wait <= 0.0:
			_t0 = Time.get_ticks_msec()
		return
	if _row >= _rows.size():
		if OS.get_cmdline_user_args().has("--inh-prime-log"):
			print("[inh-prime] 排完 %d 组 / %d 段，%.1f 秒" % [_rows.size(), _done_n, float(Time.get_ticks_msec() - _t0) * 0.001])
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	if _wait > 0.0 or _row >= _rows.size():
		return
	var r: Array = _rows[_row]
	var fs := int(r[0])
	var ow := int(r[1])
	var txt := str(r[2])
	var seg := txt.substr(_pos, CHUNK)
	# PF-106（2026-12-11）：≥ VK.BIG_FS 号的字在页面上实际用的是 PF-10d 的 MSDF 孪生体（vk._pf10d_label2d），
	# 这里也排孪生体：MSDF 一套距离场管所有字号 / 描边，不再给 52 号等大字各排一套位图字库（--pf106-baseline 走旧路）。
	var f := _font
	if fs >= VK.BIG_FS and not _pf106_base:
		f = VK.msdf(_font)
	if ow > 0:
		draw_string_outline(f, Vector2(0, float(fs)), seg, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ow, Color(0, 0, 0, 1))
	else:
		draw_string(f, Vector2(0, float(fs)), seg, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 1))
	_done_n += 1
	_pos += CHUNK
	if _pos >= txt.length():
		_pos = 0
		_row += 1


## 都排完了没有（自检用）
func finished() -> bool:
	return _row >= _rows.size()
