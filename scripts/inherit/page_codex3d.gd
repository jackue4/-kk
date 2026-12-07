extends Control
## 上古传承 · 图鉴页（2026-11-30 重做：一本 3D 的古卷；壳 = inherit_ui.gd，书案 = codex_book.gd）。
## 用户原话：「我想你重构一下图鉴的交互流程，我希望所有的卡片式以3D场景的形式，放在一本书里面，有一种收集的感觉，玩家所有收集的传承都可以通过这本书去找到，
##   不同品阶的卡片可以通过左侧的书签去快速定位，定位其它类型的传承时，有个快速翻书的效果，书本上的卡片可以点击，点击后可以详细的把玩卡片，在屏幕上近距离的观摩……」
## 这一页只管：输入、几块点击区、把玩时右边那张「批注笺」（名字 / 品阶 / 熟练 / 四招 / 养成、吃下）。
##   书上：点卡 = 拿到眼前把玩；点没得到的那格 = 也拿出来看（墨影 + 怎么得）；横着划 / 拖 = 跟手翻一页；点左右下角、←/→、滚轮 = 翻一页；
##        左边五条书签（凡 灵 玄 天 神）/ 目录的一行 = 连翻到那一卷。
##   把玩：拖 = 转着看（松手带惯性，转过半圈停在背面）；点卡 = 转一圈；‹ › / ←→ = 上一枚 / 下一枚（书在后面跟着翻）；点卡外面 / 关闭 / Esc = 放回书里。
## 老的 2D 轮播页 page_codex.gd 没删：带 --codex2d 还能开（对照用）。
## 页约定：var shell / var arg / layout(us) / enter() / refresh() / goto(id) / on_back()；自检沿用的名字：cur_id() / go(dir) / equip() / wheel。故意不写 class_name。

const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")
const UI := preload("res://scripts/inherit/inherit_ui.gd")
const MetaKit := preload("res://scripts/ex/meta_kit.gd")
const UiStyle := preload("res://scripts/ui_style.gd")
const Fest := preload("res://scripts/fest_kit.gd")
const Book := preload("res://scripts/inherit/codex_book.gd")
const Art := preload("res://scripts/inherit/codex_page_art.gd")

const TAP_PX := 14.0
const NOTE_W := 474.0
const INK := Color(0.2, 0.125, 0.08)
const INK_DIM := Color(0.45, 0.35, 0.25)

var shell
var arg := ""
var arg_named := false           # 壳：这次是点名要看 arg 这一枚（否则 arg 只是壳记着的「当前那枚」）
var came_back := false           # 壳：是从养成 / 启灵回到书上的（回到刚才那一枚所在的页）
var wheel := true                # 滚轮翻页（自检关掉：隐藏窗口也收得到真鼠标的滚轮）

var _book: Control
var _hit: Control
var _fx: Control
var _tab_btns: Array[Button] = []
var _corner: Array[Button] = []
var _loading: Label
var _load: Control               # 载入页：星空上的书名 + 「展卷中」+ 一道进度（书搭好、盖够半秒才撤）
var _load_title: Label
var _load_bar: Control
var _started := false
var _title: Label
var _us := Vector2(1600, 900)
var _touch := false
var _t := 0.0
var _entered := false
var _want_id := ""
var _dirty := false              # 把玩时存档变过（吃下 / 「新」消掉）：放回去以后重画书页
# 手势
var _down := false
var _p0 := Vector2.ZERO
var _moved := 0.0
var _mode := ""                  # "" 还没定 / flip 拖着翻 / rot 转卡 / out 点在卡外 / dead
var _flip_dir := 0
var _flip_frac := 0.0
var _lx := 0.0
var _lt := 0
var _vx := 0.0
# 批注笺
var _note: Control
var _note_bg: Panel
var _nm: Label
var _sub: Label
var _tags: HBoxContainer
var _lv: Control
var _rows: Array[Button] = []
var _desc: Label
var _desc_bg: Panel              # 触屏：招式说明浮在批注笺左边的一小张纸上（笺里排不下）
var _btn_grow: Button
var _btn_eq: Button
var _close: Button
var _nav: Array[Button] = []
var _tip: Label
var _skill := -1
var _shown_id := ""
var _snd: Array[AudioStreamPlayer] = []       # 翻页声自己放（壳的 sfx 只认它那几条 ogg）
var _snd_i := 0
var _snd_cache := {}
var _row_y0 := 250.0
var _row_step := 66.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_touch = shell != null and bool(shell.get("touch"))
	# 开到哪一页：点名的那一枚 / 回来时刚才那一枚；新开的 = 有新卡没入册就去看它入册（_start），否则停在扉页 + 目录
	_want_id = arg if (arg_named or came_back or shell == null) and Defs.has(arg) else ""
	_build()


func _build() -> void:
	_book = Book.new()
	_book.set("shell", shell)
	_book.set("lite", shell != null and bool(shell.get("lite")))
	add_child(_book)
	_book.connect("built_done", _on_built)
	_book.connect("spread_changed", _on_spread)
	_book.connect("leaf_sound", _on_leaf_sound)
	_book.connect("inspect_closed", _on_inspect_closed)
	_book.connect("card_entry", _on_card_entry)
	# 整屏接手势的一层（顶栏 / 页签在壳里，盖在它上面）
	_hit = Control.new()
	_hit.mouse_filter = Control.MOUSE_FILTER_STOP
	_hit.gui_input.connect(_hit_input)
	_hit.mouse_exited.connect(func() -> void: _book.call("hover", Vector2(-1, -1)))
	add_child(_hit)
	_fx = Control.new()
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx.draw.connect(_draw_fx)
	add_child(_fx)
	# 书签 / 书角：透明的点击区，每帧跟着镜头里的位置摆
	for t in Defs.TIERS.size():      # 一阶一条书签（凡 → 神 + 帝）
		var b := _ghost_btn()
		b.pressed.connect(_jump_tier.bind(t))
		b.mouse_entered.connect(func() -> void: _book.call("hover_tab", t))
		b.mouse_exited.connect(func() -> void: _book.call("hover_tab", -1))
		add_child(b)
		_tab_btns.append(b)
	for d: int in [-1, 1]:
		var cb := _ghost_btn()
		cb.pressed.connect(func() -> void: go(d))
		add_child(cb)
		_corner.append(cb)
	_title = UI.outlined(UI.label("", 30, UI.GOLD.lightened(0.2), true), 6)
	add_child(_title)
	# 载入页（2026-11-30 用户：「第一次进入图鉴的时候，需要有个loading页面，现在没有loading页面，会卡一帧很丑的画面」）：
	# 书在后面一步步搭（网页上还要现编着色器），这段时间画面上只有星空 + 书名 + 进度；搭好了书再淡进来
	_load = Control.new()
	_load.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_load)
	_load_title = UI.outlined(UI.label("上古传承录", 92, Color(1.0, 0.9, 0.7), true), 10)
	_load_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_load.add_child(_load_title)
	_loading = UI.outlined(UI.label("展 卷 中", 32, Color(0.86, 0.84, 0.95), true), 6)
	_loading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_load.add_child(_loading)
	_load_bar = Control.new()
	_load_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_load_bar.draw.connect(_draw_load_bar)
	_load.add_child(_load_bar)
	_build_note()
	for i in 3:
		var pl := AudioStreamPlayer.new()
		pl.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(pl)
		_snd.append(pl)


## 放一条翻页声（assets/audio/inherit/page_flip.mp3 一页 / page_riffle.mp3 一叠连翻；生成服务出的，没人听过，音量是估的）
func _page_sfx(snd: String, db: float, pitch: float) -> void:
	var st: AudioStream = _snd_cache.get(snd)
	if st == null:
		var p := "res://assets/audio/inherit/%s.mp3" % snd
		if not ResourceLoader.exists(p):
			return
		st = load(p) as AudioStream
		_snd_cache[snd] = st
	if st == null or _snd.is_empty():
		return
	var pl := _snd[_snd_i % _snd.size()]
	_snd_i += 1
	pl.stream = st
	pl.volume_db = -4.0 + db
	pl.pitch_scale = pitch
	pl.play()


func _ghost_btn() -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.flat = true
	for k: String in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
		b.add_theme_stylebox_override(k, StyleBoxEmpty.new())
	return b


# ====================================================================
# 批注笺（把玩时右边那张纸）
# ====================================================================

func _build_note() -> void:
	_note = Control.new()
	_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_note.visible = false
	add_child(_note)
	_note_bg = Panel.new()
	_note_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := Fest.paper(14.0, 0.0)
	sb.bg_color = Color(0.972, 0.935, 0.85)
	_note_bg.add_theme_stylebox_override("panel", sb)
	_note_bg.draw.connect(_draw_note_bg)
	_note.add_child(_note_bg)
	_nm = UI.label("", 54, INK, true)
	_note.add_child(_nm)
	_sub = UI.label("", 24, INK_DIM)
	_note.add_child(_sub)
	_tags = HBoxContainer.new()
	_tags.add_theme_constant_override("separation", 10)
	_tags.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_note.add_child(_tags)
	_lv = Control.new()
	_lv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lv.draw.connect(_draw_lv)
	_note.add_child(_lv)
	for i in 4:
		var r := _ghost_btn()
		r.draw.connect(_draw_row.bind(r, i))
		r.pressed.connect(func() -> void:
			_skill = -1 if _skill == i else i
			if shell != null:
				shell.click(1.05 + 0.05 * float(i))
			_show_desc()
			for rr in _rows:
				rr.queue_redraw())
		MetaKit.press_fx(r)
		_note.add_child(r)
		_rows.append(r)
	_desc_bg = Panel.new()
	_desc_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dsb := Fest.paper(12.0, 0.0)
	dsb.bg_color = Color(0.972, 0.935, 0.85)
	_desc_bg.add_theme_stylebox_override("panel", dsb)
	_desc_bg.visible = false
	_note.add_child(_desc_bg)
	_desc = UI.label("", 22, Color(INK, 0.9))
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.add_child(_desc)
	var bh := 88.0 if _touch else 76.0
	_btn_grow = Fest.banner("养成", 196.0, bh, "cream", 30)
	_btn_grow.pressed.connect(_press_grow)
	_note.add_child(_btn_grow)
	_btn_eq = Fest.banner("吃下", 220.0, bh, "red", 34)
	_btn_eq.pressed.connect(equip)
	_note.add_child(_btn_eq)
	_close = Fest.round_btn("close", 88.0 if _touch else 68.0, "red")
	_close.pressed.connect(func() -> void:
		if shell != null:
			shell.click(0.9)
		_close_inspect())
	_note.add_child(_close)
	# 上一枚 / 下一枚
	for d: int in [-1, 1]:
		var nb := _ghost_btn()
		nb.size = Vector2(88, 132)
		nb.draw.connect(_draw_nav.bind(nb, d))
		nb.pressed.connect(func() -> void: _swap(d))
		MetaKit.press_fx(nb)
		nb.visible = false
		add_child(nb)
		_nav.append(nb)
	_tip = UI.outlined(UI.label("拖动旋转 · 点卡翻面", 24, Color(1.0, 0.94, 0.82, 0.85)), 5)
	_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip.visible = false
	add_child(_tip)


func layout(us: Vector2) -> void:
	_us = us
	size = us
	var cr: Rect2 = shell.content_rect() if shell != null else Rect2(0, 96, us.x, us.y - 200)
	_book.call("layout_stage", us, cr)
	_hit.position = Vector2(0.0, cr.position.y)
	_hit.size = Vector2(us.x, cr.size.y)
	_fx.size = us
	_title.size = Vector2(520.0, 44.0)
	_title.position = Vector2(UI.MARGIN + (104.0 if _touch else 84.0), 26.0 if not _touch else 24.0)
	_load.size = us
	_load_title.size = Vector2(us.x, 120.0)
	_load_title.position = Vector2(0.0, us.y * 0.5 - 118.0)
	_loading.size = Vector2(us.x, 48.0)
	_loading.position = Vector2(0.0, us.y * 0.5 + 20.0)
	_load_bar.size = Vector2(360.0, 16.0)
	_load_bar.position = Vector2((us.x - 360.0) * 0.5, us.y * 0.5 + 84.0)
	# 批注笺：右边一条，上下留一点
	var top := cr.position.y + (6.0 if _touch else 16.0)
	var bot := cr.end.y - (2.0 if _touch else 12.0)
	_note.position = Vector2(us.x - UI.MARGIN - NOTE_W, top)
	_note.size = Vector2(NOTE_W, bot - top)
	_note_bg.size = _note.size
	var pad := 30.0
	var w := NOTE_W - pad * 2.0
	_nm.position = Vector2(pad, 6.0 if _touch else 16.0)
	_sub.position = Vector2(pad + 4.0, 76.0 if _touch else 88.0)
	_tags.position = Vector2(pad, 112.0 if _touch else 126.0)
	_lv.position = Vector2(pad, 158.0 if _touch else 180.0)
	_lv.size = Vector2(w, 58.0 if _touch else 66.0)
	_row_y0 = 220.0 if _touch else 258.0
	_row_step = 86.0 if _touch else 66.0
	if _touch:
		# 手机上矮：四行排不下 86 高时按剩下的地方均分（不小于 64）
		var room := _note.size.y - _row_y0 - _btn_eq.size.y - 22.0
		_row_step = clampf(room / 4.0, 64.0, 86.0)
	for i in _rows.size():
		_rows[i].position = Vector2(pad - 10.0, _row_y0 + float(i) * _row_step)
		_rows[i].size = Vector2(w + 20.0, _row_step - 4.0)
	var by := _note.size.y - 18.0 - _btn_eq.size.y
	_btn_grow.position = Vector2(pad - 8.0, by)
	_btn_eq.position = Vector2(NOTE_W - pad + 8.0 - _btn_eq.size.x, by)
	_place_desc()
	_close.position = Vector2(NOTE_W - _close.size.x * 0.62, -_close.size.y * 0.3)
	# 眼前那张卡摆在批注笺左边那块地方的正中
	var cx := (UI.MARGIN + _note.position.x) * 0.5
	_book.call("set_inspect_at", Vector2(cx, cr.get_center().y - 6.0))
	var half := cr.size.y * 0.72 / 1.5 * 0.5 + 64.0
	_nav[0].position = Vector2(cx - half - 88.0, cr.get_center().y - 66.0)
	_nav[1].position = Vector2(cx + half, cr.get_center().y - 66.0)
	_tip.size = Vector2(420.0, 34.0)
	_tip.position = Vector2(cx - 210.0, cr.end.y - 40.0)


func enter() -> void:
	_entered = true
	_start()


func _on_built() -> void:
	_start()


## 书搭好了 + 页进场了：从扉页连翻到要看的那一枚所在的对开
func _start() -> void:
	if not _entered or not bool(_book.get("built")) or _load == null or _started:
		return
	if _t < 0.5:
		return      # 载入页至少盖半秒（搭得快的机器上别一闪而过）；_process 里到点再来
	_started = true
	_book.set("shown", true)
	var lt := MetaKit.tween(_load)
	lt.tween_property(_load, "modulate:a", 0.0, 0.32)
	lt.tween_callback(_load.hide)
	var sp := int(_book.call("spread_of", _want_id)) if _want_id != "" else 0
	# 有新得的卡还没入册、又没点名要看哪一枚：直接翻到品阶最高的那枚新卡那一页，看它落位
	if _want_id == "":
		var ps := int(_book.call("pending_spread"))
		if ps > 0:
			sp = ps
	if sp > 0:
		_book.call("flip_to", sp, true)
	_update_title()


func refresh() -> void:
	_book.call("refresh")
	_update_title()
	if bool(_book.call("inspecting")):
		_show_note(false)


func goto(id: String) -> void:
	if not Defs.has(id):
		return
	_want_id = id
	if bool(_book.call("inspecting")):
		_close_inspect()
	var sp := int(_book.call("spread_of", id))
	if sp >= 0 and bool(_book.get("built")):
		_book.call("flip_to", sp, true)


## 现在看的是哪一枚（把玩着的；没在把玩 = 壳记着的那枚）
func cur_id() -> String:
	var id := str(_book.call("inspect_id")) if _book != null else ""
	if id != "":
		return id
	return str(shell.sel_id) if shell != null else ""


## 往后 / 往前翻一个对开（把玩着 = 下一枚 / 上一枚）
func go(dir: int) -> void:
	if bool(_book.call("inspecting")):
		_swap(dir)
		return
	if not bool(_book.call("step", dir)):
		if shell != null:
			shell.sfx("button", -10.0, 0.7)


func on_back() -> bool:
	if _book != null and bool(_book.call("inspecting")):
		_close_inspect()
		return true
	return false


func _update_title() -> void:
	_title.text = "已集 %d / %d" % [Store.collect_count(), Defs.ROSTER.size()]


func _on_spread(_k: int) -> void:
	pass


## 新卡入册的两声：凝出来 = 一声轻的翻卡（品阶越高越亮），落进卡位 = 纸上轻轻一响 + 和「把玩完放回去」同一声
func _on_card_entry(kind: String, _id: String, tier: int) -> void:
	if kind == "start":
		if shell != null:
			shell.sfx("card_flip", -9.0, 1.24 + 0.05 * float(tier))
	else:
		_page_sfx("page_flip", -8.0, 0.7)
		if shell != null:
			shell.sfx("button", -9.0, 0.6)


func _on_leaf_sound(kind: String, i: int, n: int) -> void:
	if kind == "start":
		if n <= 1:
			_page_sfx("page_flip", 0.0, randf_range(0.94, 1.06))
		elif i == 0:
			_page_sfx("page_riffle", 0.0, 1.25 if n <= 6 else 1.1)
	elif kind == "land" and i == n - 1 and n > 1:
		_page_sfx("page_flip", -5.0, 0.85)


func _jump_tier(t: int) -> void:
	if bool(_book.call("inspecting")):
		return
	var cs: Array = _book.get("chapter_spread")
	if t < 0 or t >= cs.size():
		return
	if shell != null:
		shell.click(1.0 + 0.05 * float(t))
	if int(cs[t]) == int(_book.get("spread")) and not bool(_book.call("busy")):
		return
	_book.call("flip_to", int(cs[t]), true)


# ====================================================================
# 手势
# ====================================================================

func _hit_input(e: InputEvent) -> void:
	if not bool(_book.get("built")):
		return
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		var p := mb.position + _hit.position
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_down = true
				_p0 = p
				_moved = 0.0
				_mode = ""
				_flip_frac = 0.0
				_lx = p.x
				_lt = Time.get_ticks_msec()
				_vx = 0.0
				if bool(_book.call("inspecting")):
					var r: Rect2 = _book.call("inspect_rect")
					_mode = "rot" if r.grow(60.0).has_point(p) else "out"
			elif _down:
				_down = false
				_release(p)
			_hit.accept_event()
		elif wheel and mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_DOWN or mb.button_index == MOUSE_BUTTON_WHEEL_UP):
			go(1 if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
			_hit.accept_event()
	elif e is InputEventMouseMotion:
		var mm := e as InputEventMouseMotion
		var p2 := mm.position + _hit.position
		_book.set("ptr", p2)      # 把玩时的视差 / 卡的倾斜跟着它走
		if not _down:
			if not _touch:
				_book.call("hover", p2)
			return
		_moved = maxf(_moved, p2.distance_to(_p0))
		if _mode == "rot":
			if _moved >= TAP_PX * 0.5:
				_book.call("inspect_drag", mm.relative)
				if _tip.visible and _tip.modulate.a > 0.9:
					MetaKit.tween(_tip).tween_property(_tip, "modulate:a", 0.0, 0.5)
		elif _mode == "":
			var d := p2 - _p0
			if absf(d.x) > TAP_PX and absf(d.x) > absf(d.y) * 1.1:
				_flip_dir = 1 if d.x < 0.0 else -1
				_mode = "flip" if bool(_book.call("drag_begin", _flip_dir)) else "dead"
				if _mode == "dead" and shell != null:
					shell.sfx("button", -10.0, 0.7)
		if _mode == "flip":
			var br: Rect2 = _book.call("book_rect")
			_flip_frac = clampf(absf(p2.x - _p0.x) / maxf(br.size.x * 0.52, 60.0), 0.0, 1.0)
			# 往回拖过了头 = 不翻了
			if signf(_p0.x - p2.x) != float(_flip_dir):
				_flip_frac = 0.0
			_book.call("drag_set", _flip_frac)
			var now := Time.get_ticks_msec()
			var el := float(now - _lt) * 0.001
			if el > 0.004:
				_vx = lerpf(_vx, (p2.x - _lx) / el, 0.6)
				_lx = p2.x
				_lt = now
		_hit.accept_event()


func _release(p: Vector2) -> void:
	if _mode == "flip":
		var fast := float(Time.get_ticks_msec() - _lt) < 120.0 and _vx * float(-_flip_dir) > 500.0
		_book.call("drag_end", _flip_frac > 0.32 or fast)
		return
	if _mode == "rot":
		_book.call("inspect_release")
		if _moved < TAP_PX:
			_book.call("inspect_spin")
			if shell != null:
				shell.sfx("card_flip", -4.0, 1.0)
		return
	if _mode == "out":
		if _moved < TAP_PX:
			_close_inspect()
		return
	if _moved >= TAP_PX or _mode == "dead":
		return
	var h: Dictionary = _book.call("pick", p)
	match str(h.get("kind", "")):
		"card", "slot":
			_open_inspect(str(h["id"]))
		"toc":
			if shell != null:
				shell.click(1.0)
			_book.call("flip_to", int(h["spread"]), true)


func _unhandled_input(e: InputEvent) -> void:
	if not is_visible_in_tree() or (shell != null and bool(shell.modal_open())):
		return
	if e.is_action_pressed("ui_left"):
		go(-1)
	elif e.is_action_pressed("ui_right"):
		go(1)
	else:
		return
	get_viewport().set_input_as_handled()


# ====================================================================
# 把玩
# ====================================================================

func _open_inspect(id: String) -> void:
	if not bool(_book.call("inspect_open", id)):
		return
	if shell != null:
		shell.sel_id = id
		shell.sfx("card_flip", -3.0, 1.12)
	if Store.is_new(id):
		Store.clear_new(id)
		_dirty = true
		(_book.get("_hi_card") as Control).call("sync_store")
	_skill = -1
	_show_note(true)
	_tip.visible = true
	_tip.modulate.a = 1.0


func _close_inspect() -> void:
	if not bool(_book.call("inspecting")):
		return
	_book.call("inspect_close")
	if shell != null:
		shell.sfx("card_flip", -7.0, 0.86)


func _on_inspect_closed(_id: String) -> void:
	if _dirty:
		_dirty = false
		_book.call("refresh")
	if shell != null:
		shell.sfx("button", -9.0, 0.6)


## 上一枚 / 下一枚（按书里的顺序）
func _swap(dir: int) -> void:
	if not bool(_book.call("inspecting")):
		return
	var ids: Array = _book.call("order")
	var i := ids.find(cur_id())
	if i < 0 or ids.is_empty():
		return
	var id := str(ids[posmod(i + dir, ids.size())])
	_book.call("inspect_swap", id, dir)
	if shell != null:
		shell.sel_id = id
		shell.sfx("card_flip", -4.0, 1.06)
	if Store.is_new(id):
		Store.clear_new(id)
		_dirty = true
	_skill = -1


func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	_t += dt
	if not _started:
		_loading.modulate.a = 0.55 + 0.45 * sin(_t * 3.4)
		_load_bar.queue_redraw()
		_title.modulate.a = 0.0
		_start()
		if not _started:
			return
	var ins := bool(_book.call("inspecting"))
	var k := float(_book.get("ins_k"))
	var e := k * k * (3.0 - 2.0 * k)
	# 点击区跟着镜头里的书签 / 书角
	for t in _tab_btns.size():
		var r: Rect2 = _book.call("tab_rect", t)
		r = r.grow(6.0)
		_tab_btns[t].position = r.position
		_tab_btns[t].size = r.size
		_tab_btns[t].visible = not ins
	for i in _corner.size():
		var cr: Rect2 = _book.call("corner_rect", -1 if i == 0 else 1)
		_corner[i].position = cr.position
		_corner[i].size = cr.size
		_corner[i].visible = not ins
	_title.modulate.a = 1.0 - e
	# 批注笺：跟着卡拿出来的进度滑进来
	_note.visible = k > 0.01
	if _note.visible:
		_note.modulate.a = clampf(e * 1.6 - 0.3, 0.0, 1.0)
		_note.position.x = _us.x - UI.MARGIN - NOTE_W + (1.0 - e) * 120.0
		var id := str(_book.call("inspect_id"))
		if id != "" and id != _shown_id:
			_show_note(true)
		_lv.queue_redraw()
	for nb in _nav:
		nb.visible = k > 0.5
		nb.modulate.a = clampf(e * 2.0 - 1.0, 0.0, 1.0)
	if _tip.visible and k < 0.02 and not ins:
		_tip.visible = false
	_fx.queue_redraw()


## 载入页的进度：一道细线，两头收尖，走到哪亮到哪
func _draw_load_bar() -> void:
	var w := _load_bar.size.x
	var y := _load_bar.size.y * 0.5
	var n := float(Book.BUILD_STEPS + 1)
	var k := clampf(float(int(_book.get("build_step"))) / n, 0.0, 1.0)
	_load_bar.draw_line(Vector2(0.0, y), Vector2(w, y), Color(1.0, 1.0, 1.0, 0.16), 2.0, true)
	if k > 0.0:
		_load_bar.draw_line(Vector2(0.0, y), Vector2(w * k, y), Color(1.0, 0.86, 0.56, 0.95), 3.0, true)
		_load_bar.draw_circle(Vector2(w * k, y), 4.5, Color(1.0, 0.95, 0.8), true, -1.0, true)


## 书的左右下角各一个小箭头（能翻的那边才画），轻轻地呼吸
func _draw_fx() -> void:
	if not bool(_book.get("built")) or float(_book.get("ins_k")) > 0.01:
		return
	var sp := int(_book.get("spread"))
	var n := int(_book.call("spread_count"))
	for i in 2:
		var dir := -1 if i == 0 else 1
		if (dir < 0 and sp <= 0) or (dir > 0 and sp >= n - 1):
			continue
		var r: Rect2 = _book.call("corner_rect", dir)
		var c := Vector2(r.position.x + r.size.x * (0.3 if dir < 0 else 0.7), r.end.y - r.size.y * 0.38)
		var a := 0.5 + 0.2 * sin(_t * 2.2 + float(i))
		var s := 13.0
		var col := Color(0.5, 0.3, 0.14, a)
		var pts := PackedVector2Array([c + Vector2(-float(dir) * s * 0.5, -s), c + Vector2(float(dir) * s * 0.5, 0.0), c + Vector2(-float(dir) * s * 0.5, s)])
		_fx.draw_polyline(pts, col, 4.0, true)


func _draw_nav(b: Button, dir: int) -> void:
	var mode := b.get_draw_mode()
	var hot := mode == BaseButton.DRAW_HOVER or mode == BaseButton.DRAW_HOVER_PRESSED or mode == BaseButton.DRAW_PRESSED
	var c := b.size * 0.5
	var s := 22.0
	var pts := PackedVector2Array([c + Vector2(-float(dir) * s * 0.5, -s), c + Vector2(float(dir) * s * 0.5, 0.0), c + Vector2(-float(dir) * s * 0.5, s)])
	b.draw_polyline(pts, Color(0, 0, 0, 0.5), 9.0, true)
	b.draw_polyline(pts, Color(1.0, 0.9, 0.7, 1.0 if hot else 0.75), 5.0, true)


# ---------------- 批注笺的内容 ----------------

func _show_note(animate: bool) -> void:
	var id := str(_book.call("inspect_id"))
	if id == "" or not Defs.has(id):
		return
	_shown_id = id
	var e := Defs.entry(id)
	var t := int(e["tier"])
	var tc: Color = Art.TIER_INK[clampi(t, 0, Art.TIER_INK.size() - 1)]
	var owned := Store.is_owned(id)
	var play := Defs.playable(id)
	_nm.text = str(e["name"])
	_nm.add_theme_color_override("font_color", INK if owned else INK_DIM)
	# 名字长了缩一号（批注笺就这么宽）
	var fs := 54
	var bf := UiStyle.brush()
	while fs > 34 and bf.get_string_size(_nm.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > NOTE_W - 60.0 - 40.0:
		fs -= 2
	_nm.add_theme_font_size_override("font_size", fs)
	_sub.text = str(e.get("sub", ""))
	_sub.visible = _sub.text != ""
	for c in _tags.get_children():
		c.queue_free()
	_tags.add_child(_tag(Defs.tier_name(t), tc, true))
	_tags.add_child(_tag(Defs.type_name(str(e["type"])), INK_DIM, false))
	if Store.is_bound(id) and play:
		_tags.add_child(_tag("本命", Art.CINNABAR, true))
	elif owned and not play:
		_tags.add_child(_tag("传承未启", INK_DIM, false))
	if owned:
		_tags.add_child(UI.copies_tag(id, 23))
	for i in _rows.size():
		_rows[i].visible = play or i == 0
		_rows[i].queue_redraw()
	_show_desc()
	# 底下两颗（都能点：做不了的点了说为什么）
	if not owned:
		Fest.set_text(_btn_grow, "合成 %s/%s" % [_kfmt(Store.shards(t)), _kfmt(int(Defs.SYNTH_COST[t]))])
		Fest.set_off(_btn_grow, Store.shards(t) < int(Defs.SYNTH_COST[t]))
		Fest.set_text(_btn_eq, "去融合" if UI.no_draw(t) else "去启灵")      # 帝阶不进启灵池：去炼化页拿神阶融合
		Fest.set_off(_btn_eq, false)
	else:
		Fest.set_text(_btn_grow, "养成")
		Fest.set_off(_btn_grow, false)
		if not play:
			Fest.set_text(_btn_eq, "未启")
			Fest.set_off(_btn_eq, true)
		elif Store.is_bound(id):
			Fest.set_text(_btn_eq, "本命")
			Fest.set_off(_btn_eq, true)
		else:
			Fest.set_text(_btn_eq, "吃下")
			Fest.set_off(_btn_eq, not Store.can_use(id))
	_lv.queue_redraw()
	_note_bg.queue_redraw()
	if animate:
		for c2: Control in [_nm, _sub, _tags, _lv]:
			c2.modulate.a = 0.0
			MetaKit.tween(c2).tween_property(c2, "modulate:a", 1.0, 0.2)
		for i in _rows.size():
			var r := _rows[i]
			r.modulate.a = 0.0
			MetaKit.tween(r).tween_property(r, "modulate:a", 1.0, 0.16).set_delay(0.04 * float(i))


static func _kfmt(n: int) -> String:
	if n < 1000:
		return str(n)
	if n % 1000 == 0 or n >= 10000:
		return "%dk" % (n / 1000)
	return "%d.%dk" % [n / 1000, (n % 1000) / 100]


## 小签：solid = 实底（品阶 / 本命，像盖的印），否则一圈墨线
func _tag(text: String, col: Color, solid: bool) -> PanelContainer:
	var p := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = Color(col.darkened(0.1), 0.95) if solid else Color(col, 0.08)
	s.border_color = Color(col.darkened(0.3), 0.9) if solid else Color(col, 0.7)
	s.set_border_width_all(2)
	s.set_corner_radius_all(7)
	s.content_margin_left = 13.0
	s.content_margin_right = 13.0
	s.content_margin_top = 1.0
	s.content_margin_bottom = 3.0
	p.add_theme_stylebox_override("panel", s)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(UI.label(text, 23, Color(1.0, 0.97, 0.9) if solid else col.darkened(0.15), solid))
	return p


## 纸上的装饰：顶上一道品阶色的签头、细墨线、右下角一朵淡云
func _draw_note_bg() -> void:
	var id := _shown_id
	if id == "":
		return
	var tc: Color = Art.TIER_INK[clampi(Defs.tier_of(id), 0, Art.TIER_INK.size() - 1)]
	var w := _note_bg.size.x
	var h := _note_bg.size.y
	_note_bg.draw_rect(Rect2(14, 12, w - 28, h - 24), Color(INK.lerp(tc, 0.5), 0.5), false, 1.5)
	_note_bg.draw_rect(Rect2(20, 18, w - 40, h - 36), Color(INK.lerp(tc, 0.5), 0.22), false, 1.0)
	var y := _row_y0 - 8.0
	_note_bg.draw_line(Vector2(30, y), Vector2(w - 30, y), Color(INK, 0.22), 1.5, true)


func _show_desc() -> void:
	var id := str(_book.call("inspect_id"))
	if id == "":
		return
	var t := Defs.tier_of(id)
	if not Defs.playable(id):
		if Store.is_owned(id):
			_desc.text = "技能还在参悟，暂不能吃下；可以收藏、攒觉醒、当融合材料"
		elif UI.no_draw(t):
			_desc.text = "%s可得，或花%s ×%d 合成（现有 %d）" % [UI.fuse_src(t), Defs.shard_name(t), int(Defs.SYNTH_COST[t]), Store.shards(t)]
		else:
			_desc.text = "启灵抽取，或花%s ×%d 合成（现有 %d）" % [Defs.shard_name(t), int(Defs.SYNTH_COST[t]), Store.shards(t)]
		_desc.add_theme_color_override("font_color", Color(INK, 0.86))
		_place_desc()
		return
	if _skill < 0:
		var txt := ""
		var col := Color(INK, 0.86)
		if _touch:
			txt = ""             # 触屏：笺里四行招式已经排满，状态看底下那颗钮（本命 / 吃下发灰）
		elif not Store.is_owned(id) and UI.no_draw(t):
			txt = "尚未得到 · %s可得，或花%s ×%d 合成（现有 %d）" % [UI.fuse_src(t), Defs.shard_name(t), int(Defs.SYNTH_COST[t]), Store.shards(t)]
		elif not Store.is_owned(id):
			txt = "尚未得到 · 启灵抽取，或花%s ×%d 合成（现有 %d）" % [Defs.shard_name(t), int(Defs.SYNTH_COST[t]), Store.shards(t)]
		elif Store.is_bound(id):
			txt = "本命传承 · 化龙不限次数，只看冷却"
			col = Art.CINNABAR.darkened(0.1)
		elif not Store.can_use(id):
			txt = "没有灵丹 · %s得一份才能吃下" % UI.get_hint(t)
			col = Art.CINNABAR.darkened(0.1)
		elif not _touch:
			txt = "点一招看说明"
			col = Color(INK_DIM, 0.75)
		_desc.text = txt
		_desc.add_theme_color_override("font_color", col)
		_place_desc()
		return
	_desc.add_theme_color_override("font_color", Color(INK, 0.9))
	var row := Defs.skill_row(id, _skill)
	var txt2 := str(row.get("desc", ""))
	if Store.skill_awakened(id, _skill) and str(row.get("awake", "")) != "":
		txt2 = str(row.get("awake", ""))
	_desc.text = txt2
	_place_desc()
	_desc.modulate.a = 0.0
	MetaKit.tween(_desc).tween_property(_desc, "modulate:a", 1.0, 0.16)


## 说明摆哪：没开放的 = 第一行底下；桌面 = 四行招式底下；触屏点开某一招 = 浮在批注笺左边、对着那一行
func _place_desc() -> void:
	var pad := 30.0
	var w := NOTE_W - pad * 2.0
	var by := _note.size.y - 18.0 - _btn_eq.size.y
	var id := _shown_id
	var closed := id != "" and not Defs.playable(id)
	if closed or not _touch:
		_desc_bg.visible = false
		_desc.custom_minimum_size = Vector2(w, 0)
		_desc.position = Vector2(pad, _row_y0 + (_row_step + 6.0 if closed else 4.0 * _row_step + 2.0))
		_desc.size = Vector2(w, maxf(by - _desc.position.y - 6.0, 30.0))
		return
	var dw := 400.0
	_desc.custom_minimum_size = Vector2(dw - 44.0, 0)
	_desc.size = Vector2(dw - 44.0, 0)
	var hgt := maxf(_desc.get_minimum_size().y, 30.0)
	_desc.position = Vector2(-dw - 4.0 + 22.0, _row_y0 + float(maxi(_skill, 0)) * _row_step + 12.0)
	_desc_bg.position = _desc.position - Vector2(22, 14)
	_desc_bg.size = Vector2(dw, hgt + 30.0)
	_desc_bg.visible = _desc.text != ""


## 熟练度：「熟练」+ Lv + 经验条
func _draw_lv() -> void:
	var id := _shown_id
	if id == "":
		return
	var f := UiStyle.kai()
	var bf := UiStyle.brush()
	var w := _lv.size.x
	var tc: Color = Art.TIER_INK[clampi(Defs.tier_of(id), 0, Art.TIER_INK.size() - 1)]
	if not Store.is_owned(id):
		_lv.draw_string(bf, Vector2(0, 34), "未得", HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color(INK_DIM, 0.9))
		return
	var lv := Store.lv(id)
	_lv.draw_string(f, Vector2(0, 30), "熟练", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(INK_DIM, 0.95))
	_lv.draw_string(f, Vector2(62, 33), "Lv %d" % lv, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, INK)
	var note := "圆满" if lv >= Defs.MAX_LV else "%d / %d" % [int(Store.xp(id)), Defs.xp_need(lv)]
	var ns := f.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, 24)
	_lv.draw_string(f, Vector2(w - ns.x, 31), note, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(INK_DIM, 0.95))
	var br := Rect2(0, 42 if _touch else 46, w, 13)
	_lv.draw_style_box(UI.box(Color(0.36, 0.26, 0.15, 0.3), 6.0), br)
	var frac := Store.lv_frac(id)
	if frac > 0.0:
		var fr := Rect2(br.position + Vector2(2, 2), Vector2((br.size.x - 4) * frac, br.size.y - 4))
		_lv.draw_style_box(UI.box(tc, 5.0), fr)
		_lv.draw_circle(Vector2(fr.end.x, br.position.y + 6.5), 5.0 + 1.2 * sin(_t * 4.0), Color(tc.lightened(0.35), 0.9), true, -1.0, true)


## 一行技能：键字圆片 + 名字 + 解锁等级（没到才写）+ 觉醒珠
func _draw_row(b: Button, i: int) -> void:
	var id := _shown_id
	if id == "":
		return
	var row := Defs.skill_row(id, i)
	var open := bool(row["open"])
	var owned := Store.is_owned(id)
	var unlocked := owned and Store.skill_unlocked(id, i)
	var awake := owned and Store.skill_awakened(id, i)
	var tc: Color = Art.TIER_INK[clampi(Defs.tier_of(id), 0, Art.TIER_INK.size() - 1)]
	var mode := b.get_draw_mode()
	var hot := mode == BaseButton.DRAW_HOVER or mode == BaseButton.DRAW_HOVER_PRESSED
	var sel := _skill == i
	var r := Rect2(Vector2.ZERO, b.size)
	if hot or sel:
		b.draw_style_box(UI.box(Color(tc, 0.1 if sel else 0.06), 12.0, 0.0, Color(0, 0, 0, 0), Color(tc, 0.7) if sel else Color(0, 0, 0, 0), 2 if sel else 0), r)
	var f := UiStyle.kai()
	var bf := UiStyle.brush()
	var c := Vector2(38, r.size.y * 0.5)
	var glyph := "？"
	if open:
		glyph = Store.skill_glyph(id, i) if owned else (Defs.skill_glyph(id, i) if Defs.skill_glyph(id, i) != "" else str(row["key"]))
	var lit := open and unlocked
	if lit:
		b.draw_circle(c, 25.0, tc.darkened(0.08), true, -1.0, true)
	else:
		b.draw_circle(c, 25.0, Color(0.36, 0.26, 0.15, 0.12), true, -1.0, true)
	b.draw_arc(c, 24.0, 0.0, TAU, 40, Color(tc.darkened(0.3), 0.9) if lit else Color(INK_DIM, 0.55), 2.0, true)
	var gs := bf.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 30)
	b.draw_string(bf, c + Vector2(-gs.x * 0.5, bf.get_ascent(30) - bf.get_height(30) * 0.5), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 30,
			Color(1, 0.97, 0.9) if lit else Color(INK_DIM, 0.7))
	var nm := str(row["name"])
	if awake and str(row.get("awake_name", "")) != "":
		nm = str(row["awake_name"])
	if not open:
		nm = "传承未启 · 技能待参悟"
	var ncol := INK if lit else Color(INK_DIM, 0.85)
	if awake:
		ncol = tc.darkened(0.25)
	var fs := 26 if open else 23
	b.draw_string(f, Vector2(78, r.size.y * 0.5 + f.get_ascent(fs) - f.get_height(fs) * 0.5), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ncol)
	if not open:
		return
	# 觉醒珠
	var pc := Vector2(r.size.x - 30.0, r.size.y * 0.5)
	var pts := PackedVector2Array([pc + Vector2(0, -15), pc + Vector2(15, 0), pc + Vector2(0, 15), pc + Vector2(-15, 0)])
	if awake:
		b.draw_colored_polygon(pts, tc)
	var loop := pts.duplicate()
	loop.append(pts[0])
	b.draw_polyline(loop, Color(tc.darkened(0.3), 0.95) if awake else Color(INK_DIM, 0.5), 2.0, true)
	var as_ := bf.get_string_size("觉", HORIZONTAL_ALIGNMENT_LEFT, -1, 20)
	b.draw_string(bf, pc + Vector2(-as_.x * 0.5, bf.get_ascent(20) - bf.get_height(20) * 0.5), "觉", HORIZONTAL_ALIGNMENT_LEFT, -1, 20,
			Color(1, 0.97, 0.9) if awake else Color(INK_DIM, 0.6))
	if not unlocked:
		var u := "Lv%d" % int(row["unlock"])
		var us_ := f.get_string_size(u, HORIZONTAL_ALIGNMENT_LEFT, -1, 22)
		var ux := pc.x - 30.0 - us_.x
		b.draw_string(f, Vector2(ux, r.size.y * 0.5 + f.get_ascent(22) - f.get_height(22) * 0.5), u, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(Art.GOLD.darkened(0.25), 0.95))
		var lk := Vector2(ux - 18.0, r.size.y * 0.5 + 2.0)
		b.draw_rect(Rect2(lk + Vector2(-8, -3), Vector2(16, 12)), Color(Art.GOLD.darkened(0.25), 0.85))
		b.draw_arc(lk + Vector2(0, -4), 5.5, PI, TAU, 12, Color(Art.GOLD.darkened(0.25), 0.85), 2.5, true)


# ====================================================================
# 操作（照老图鉴页：吃下 = 花一份灵丹绑成本命；养成 / 合成 / 去启灵）
# ====================================================================

func equip() -> void:
	var id := cur_id()
	if shell != null:
		if not Store.is_owned(id):
			shell.click(1.1)
			if UI.no_draw(Defs.tier_of(id)):
				shell.open_page("forge", "fuse:%d" % (Defs.tier_of(id) - 1))      # 帝阶：开在融合台的神阶那一档（神 ×N → 帝）
			else:
				shell.open_page("draw")
			return
		if not Defs.playable(id):
			shell.warn("传承未启：技能还在参悟，暂不能吃下")
			MetaKit.pop(_btn_eq, 1.06)
			return
		if Store.is_bound(id):
			shell.toast("本命传承：局内果键化的就是「%s」，不限次数" % Defs.name_of(id), UI.GOLD)
			MetaKit.pop(_btn_eq, 1.06)
			return
		if not Store.can_use(id):
			shell.warn(("没有这枚传承的灵丹 · %s可得" % UI.get_hint(Defs.tier_of(id))) if UI.no_draw(Defs.tier_of(id)) else Defs.NO_COPY_HINT)
			MetaKit.pop(_btn_eq, 1.06)
			return
		var old := Store.bound_id()
		if old != "" and old != id:
			var cost := Store.bind_cost(id)
			var left := Store.cnt(id) - cost
			shell.confirm("%s「%s」\n吃下「%s」%s\n要换回「%s」得再花它一份灵丹" % [Defs.BIND_HINT, Defs.name_of(old), Defs.name_of(id),
					("（永久传承，不花灵丹）" if cost == 0 else "花一份灵丹（剩 ×%d）" % left), Defs.name_of(old)], "吃下替换",
					func() -> void: _do_bind(id, true))
			return
	_do_bind(id, false)


func _do_bind(id: String, force: bool) -> void:
	var err := Store.bind(id, force)
	if err != "":
		if shell != null:
			shell.warn(err)
		return
	_dirty = true
	if _book != null and bool(_book.call("inspecting")):
		(_book.get("_hi_card") as Control).call("sync_store")
		_book.call("inspect_spin")
	if shell != null:
		var tc := Defs.tier_col(Defs.tier_of(id))
		var r: Rect2 = _book.call("inspect_rect")
		var p: Vector2 = shell.to_ui(self, r.get_center())
		shell.burst(p, tc.lerp(Color.WHITE, 0.3), 34, 760.0)
		shell.burst(p, tc, 14, 260.0, "glow", 46.0)
		shell.sfx("awaken", -6.0, 1.15)
		shell.shake(0.35)
		shell.ok("本命传承：%s" % Defs.name_of(id))
	_show_note(false)
	MetaKit.pop(_btn_eq, 1.12)


func _press_grow() -> void:
	if shell == null:
		return
	shell.click(1.1)
	var id := cur_id()
	if Store.is_owned(id):
		shell.open_page("grow", id)
	else:
		shell.open_page("forge", id)


## 离开图鉴：所有「新」一起消掉
func _exit_tree() -> void:
	Store.clear_all_new()
