extends Node
## 按等级开放的两样界面（2026-12-02，设计 _tasks/unlock/DESIGN.md；表和存档在 unlocks.gd）：
##   1. 开放演出：主城里、没有别的界面开着时，把还没播过的开放项（升了级 / 新号第一次进主城）摆成一张卡：
##      上面一行「修为精进」/「突破」、大字「筑基一层」、下面一条条新东西（圆片 + 名字 + 一行说明），圆片先锁着、一个接一个化开变金。
##      点「知道了」（或卡片外面）收起；播完记进存档（Unl.ack）。开着的时候暂停、触屏操作层不接手指。
##   2. 第一次用的引导：关卡里挑一条开放了但还没用过的（Unl.tip_now），手机上那颗按钮外面一圈呼吸金光 + 旁边小纸条（touch_controls.gd 画），
##      按钮不在屏幕上（小地图神识）或桌面上：屏幕上方一行横条。用过一次（各处 Unl.mark_used）或累计显示够 Unl.TIP_MAX 秒就不再出现。
## hud.gd 建（add_child），每帧由 hud.refresh 调 tick(p)。故意不写 class_name。

const Unl := preload("res://scripts/unlocks.gd")
const MetaKit := preload("res://scripts/ex/meta_kit.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")

var hud: CanvasLayer
var _chk := 0.0
var _layer: CanvasLayer = null      # 开放演出（开着时非空）
var _open_t := 0.0
var _paused_by_me := false
var _mouse_was := Input.MOUSE_MODE_VISIBLE
var _rows: Array = []
var _bar: PanelContainer
var _bar_lab: Label
var _tip_id := ""
var shown_n := 0                    # 自检用：播过几次开放演出
var last_items: Array = []          # 自检用：最近一次演出里的 id
var last_tip := ""                  # 自检用：最近显示的引导 id


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS      # 演出开着时树是暂停的：计时要照走
	_bar = PanelContainer.new()
	var sb := MetaKit.box(Color(0.07, 0.065, 0.08, 0.9), Color(MetaKit.GOLD, 0.85), 2.0, 14.0)
	sb.content_margin_left = 26.0
	sb.content_margin_right = 26.0
	sb.content_margin_top = 10.0
	sb.content_margin_bottom = 10.0
	_bar.add_theme_stylebox_override("panel", sb)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.visible = false
	_bar_lab = MetaKit.label("", 26, MetaKit.TEXT)
	_bar.add_child(_bar_lab)
	hud.add_child(_bar)
	if OS.get_cmdline_user_args().has("--unlock-test"):
		# 自检（unlock_selftest.gd）：正常开机流程 + 主城，探针自己改等级、进图
		var st: Node = (load("res://scripts/unlock_selftest.gd") as GDScript).new()
		st.set("m", hud.get_parent())
		st.process_mode = Node.PROCESS_MODE_ALWAYS
		hud.get_parent().add_child.call_deferred(st)


func _main() -> Node:
	return hud.get_parent()


func is_open() -> bool:
	return _layer != null


# ====================================================================
# 每帧
# ====================================================================

func _process(dt: float) -> void:
	if _layer != null:
		_open_t += dt


func tick(p: Player) -> void:
	var dt := get_process_delta_time()
	if _layer != null:
		return
	_tick_tip(p, dt)
	_chk -= dt
	if _chk > 0.0:
		return
	_chk = 0.5
	var m := _main()
	if m == null or m.get("level") != null or bool(hud.get("trailer")):
		return
	var hub: Variant = m.get("hub")
	if hub == null or not is_instance_valid(hub) or not bool(hub.get("active")):
		return
	if not bool(hud.call("_hall_clear")) or bool(hud.call("_in_duel")) or bool(hub.get("meditating")):
		return
	var items := Unl.pending()
	if items.is_empty():
		return
	show_items(items, Unl.lv())


# ====================================================================
# 开放演出
# ====================================================================

## 摆开放卡（自检也直接调）。2026-12-02 下午改版（用户：「一下展示的信息太多了，满屏的ui，也没有布局……手机端也方便看」）：
##   · 一层一页：一次跨好几层时按层翻页（「下一页 1/3」），一页最多三张大卡
##   · 内容收进一张居中的墨玉卡片（四周留白），分两区：上面「新神通」大卡（技能 / 身法 / 玩法：圆片 + 名字 + 两行以内的说明），
##     下面「也开放了」小标签（去处 / 境界变化：一行一个短句）；底下一行写下一层开放什么 + 按钮
##   · 画面窄于 1500 / 矮于 820 整块缩小（手机 1701×900 不缩），字不小于 21 号
func show_items(items: Array, at_lv: int) -> void:
	if _layer != null:
		return
	shown_n += 1
	last_items = items.map(func(e: Dictionary) -> String: return str(e["id"]))
	# 按层分页
	_pages.clear()
	for e: Dictionary in items:
		var l := int(e["lv"])
		if _pages.is_empty() or int((_pages[_pages.size() - 1] as Array)[0]) != l:
			_pages.append([l, []])
		((_pages[_pages.size() - 1] as Array)[1] as Array).append(e)
	_page = 0
	_layer = CanvasLayer.new()
	_layer.layer = 60
	_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_layer)
	_open_t = 0.0
	var vs := hud.get_viewport().get_visible_rect().size
	var k := minf(minf(vs.x / 1500.0, vs.y / 820.0), 1.0)
	_root = Control.new()
	_root.size = vs / k
	_root.scale = Vector2(k, k)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_to_group("touch_ui")
	_layer.add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.02, 0.03, 0.55)
	dim.size = _root.size
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(func(e: InputEvent) -> void:
		if _open_t > 1.2 and ((e is InputEventMouseButton and (e as InputEventMouseButton).pressed) or (e is InputEventScreenTouch and (e as InputEventScreenTouch).pressed)):
			_next_page())
	_root.add_child(dim)
	MetaKit.fade_in(dim, 0.0, 0.25)
	_build_page()
	_pause(true)


var _pages: Array = []      # [[lv, [开放项…]], …]
var _page := 0
var _root: Control
var _panel: Control


const PANEL_W := 1080.0
const PAD := 36.0
const CARD_H := 154.0
const GAP := 20.0


func _build_page() -> void:
	if _panel != null and is_instance_valid(_panel):
		var old := _panel
		var t := MetaKit.tween(old)
		t.tween_property(old, "modulate:a", 0.0, 0.15)
		t.tween_callback(old.queue_free)
	var pg: Array = _pages[_page]
	var at_lv := int(pg[0])
	var items: Array = pg[1]
	var hid := _hero_id()
	var touch_ui := hud != null and bool(hud.get("touch"))
	var us := _root.size
	var w := minf(PANEL_W, us.x - 120.0)
	var big := at_lv % 3 == 1
	var realm_i := clampi(int(floorf(float(at_lv - 1) / 3.0)), 0, Realm.LIST.size() - 1)
	var col := MetaKit.realm_col(realm_i).lightened(0.2)
	var cards: Array = []
	var chips: Array = []
	for e: Dictionary in items:
		if ["skill", "weapon", "move", "system"].has(str(e.get("kind", ""))):
			cards.append(e)
		else:
			chips.append(e)

	var panel := PanelContainer.new()
	var sb := MetaKit.box(Color(0.075, 0.07, 0.085, 0.96), Color(MetaKit.GOLD, 0.55), 1.5, 18.0, 24.0)
	sb.content_margin_left = PAD
	sb.content_margin_right = PAD
	sb.content_margin_top = 20.0
	sb.content_margin_bottom = 22.0
	panel.add_theme_stylebox_override("panel", sb)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.custom_minimum_size = Vector2(w, 0)
	_root.add_child(panel)
	_panel = panel
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	var inner := w - PAD * 2.0

	# 头：小字（左）+ 页码（右）；大字境界名居中；一道金线
	var top := HBoxContainer.new()
	v.add_child(top)
	var head := "初入仙途" if at_lv <= 1 else ("突破 · 新的境界" if big else "修为精进")
	top.add_child(MetaKit.label(head, 24, MetaKit.GOLD))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	if _pages.size() > 1:
		top.add_child(MetaKit.label("%d / %d" % [_page + 1, _pages.size()], 22, MetaKit.TEXT_DIM))
	var title := MetaKit.label(Unl.lv_name(at_lv), 56, col, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var dv := MetaKit.divider(minf(520.0, inner), Color(MetaKit.GOLD, 0.75))
	dv.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(dv)

	# 新神通：大卡，一行最多三张，宽度一样、居中
	if not cards.is_empty():
		v.add_child(_section("新神通" if at_lv > 1 else "先学会这几样"))
		var cw := (inner - GAP * 2.0) / 3.0
		var row: HBoxContainer = null
		for i in cards.size():
			if i % 3 == 0:
				row = HBoxContainer.new()
				row.alignment = BoxContainer.ALIGNMENT_CENTER
				row.add_theme_constant_override("separation", int(GAP))
				v.add_child(row)
			var c := _card(cards[i], hid, Vector2(cw, CARD_H), touch_ui)
			row.add_child(c)
			MetaKit.fade_in(c, 0.25 + 0.12 * float(i), 0.28)
			get_tree().create_timer(0.55 + 0.16 * float(i), true, false, true).timeout.connect(_unseal.bind(c.get_meta("glyph_node")))

	# 也开放了：小标签，一行一个
	if not chips.is_empty():
		v.add_child(_section("也开放了" if not cards.is_empty() else "开放了"))
		for i in chips.size():
			var ch := _chip(chips[i], hid)
			v.add_child(ch)
			MetaKit.fade_in(ch, 0.45 + 0.1 * float(i + cards.size()), 0.25)

	# 底：下一层开放什么（左）+ 按钮（右）
	v.add_child(MetaKit.rule(inner, Color(MetaKit.GOLD, 0.3)))
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 20)
	v.add_child(foot)
	var nl := Unl.next_lv(at_lv)
	var note := ""
	if _page < _pages.size() - 1:
		note = "还有 %d 页：%s" % [_pages.size() - 1 - _page, Unl.lv_name(int((_pages[_page + 1] as Array)[0]))]
	elif nl > 0:
		var nx: Array = Unl.at(nl).map(func(e: Dictionary) -> String: return _short_title(e, hid))
		note = "下一层 · %s：%s" % [Unl.lv_name(nl), "、".join(PackedStringArray(nx))]
	var nlab := MetaKit.label(note, 21, MetaKit.TEXT_DIM)
	nlab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nlab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	nlab.clip_text = true
	nlab.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	foot.add_child(nlab)
	var last := _page >= _pages.size() - 1
	var ok := MetaKit.button("知道了" if last else "下一页", 240.0, 62.0, "primary", 27)
	ok.pressed.connect(_next_page)
	ok.add_to_group("touch_ui")
	foot.add_child(ok)

	# 居中摆好（高度按内容；自动换行的说明要排过一帧才知道多高，下一帧再摆一次）
	_center(panel)
	get_tree().process_frame.connect(_center.bind(panel), CONNECT_ONE_SHOT)
	panel.scale = Vector2(0.94, 0.94)
	panel.modulate.a = 0.0
	var tw := MetaKit.tween(panel)
	tw.set_parallel(true)
	tw.tween_property(panel, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(panel, "modulate:a", 1.0, 0.2)
	Sfx.play("ascend" if big else "perfect", -8.0, 0.9)


func _center(panel: Control) -> void:
	if not is_instance_valid(panel) or _root == null:
		return
	panel.size = Vector2(panel.custom_minimum_size.x, 0)
	panel.size = panel.get_combined_minimum_size()
	panel.position = ((_root.size - panel.size) * 0.5).round()
	panel.pivot_offset = panel.size * 0.5


## 自检用：一共几页 / 现在第几页
func page_info() -> Vector2i:
	return Vector2i(_page, _pages.size())


## 翻到下一页；最后一页就收起
func _next_page() -> void:
	if _layer == null:
		return
	if _page < _pages.size() - 1:
		_page += 1
		_open_t = 0.6
		_build_page()
	else:
		close()


## 区块标题：小金字 + 右边一道淡线
func _section(text: String) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	var l := MetaKit.label(text, 22, MetaKit.GOLD.darkened(0.05))
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(l)
	var r := MetaKit.rule(200.0, Color(MetaKit.GOLD, 0.22))
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(r)
	return h


func _kind_label(e: Dictionary, touch_ui: bool) -> String:
	var k := ""
	match str(e.get("kind", "")):
		"skill":
			k = str(e["title"])
		"weapon":
			k = "兵器"
		"move":
			k = "身法"
		"system":
			k = "玩法"
	if not touch_ui and e.has("key"):
		k += " · " + str(e["key"])
	return k


## 名字：技能写英雄那一招的名字（「崩山」），别的写开放项的名字
func _short_title(e: Dictionary, hid: String) -> String:
	var t := Unl.title_of(e, hid)
	return t.get_slice(" · ", 1) if str(e.get("kind", "")) == "skill" and t.contains(" · ") else str(e["title"])


func _clip(s: String, n: int) -> String:
	return s if s.length() <= n else s.left(n - 1) + "…"


## 卡上的说明：去掉括号里的数（「（1.3）」「（9 米内）」），按标点一截截往上加，不超过 n 个字（两行以内），不在半句话上断
static var _paren: RegEx = null
func _brief(text: String, n: int) -> String:
	if _paren == null:
		_paren = RegEx.create_from_string("（[^）]*）|\\([^)]*\\)")
	var s := _paren.sub(text.split("\n")[0], "", true).strip_edges()
	if s.length() <= n:
		return s.trim_suffix("。")
	var out := ""
	var seg := ""
	for ch in s:
		seg += ch
		if "，；。：、".contains(ch):
			if (out + seg).length() > n:
				break
			out += seg
			seg = ""
	if out == "":
		return _clip(s, n)
	return out.left(out.length() - 1)


## 一张大卡：左上圆片（锁着出场、再化开）、右边小字类别 + 名字，下面两行以内的说明
func _card(e: Dictionary, hid: String, sz: Vector2, touch_ui: bool) -> Control:
	var p := PanelContainer.new()
	var sb := MetaKit.box(Color(0.12, 0.11, 0.12, 0.9), Color(MetaKit.GOLD, 0.28), 1.0, 12.0)
	sb.content_margin_left = 18.0
	sb.content_margin_right = 16.0
	sb.content_margin_top = 12.0
	sb.content_margin_bottom = 12.0
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = sz
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	v.add_child(h)
	var g := Control.new()
	g.custom_minimum_size = Vector2(72, 72)
	g.size = Vector2(72, 72)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.set_meta("glyph", Unl.glyph_of(e, hid))
	g.set_meta("open_k", 0.0)
	g.set_meta("kind", str(e.get("kind", "")))
	g.draw.connect(_draw_row.bind(g))
	h.add_child(g)
	p.set_meta("glyph_node", g)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 0)
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(tv)
	tv.add_child(MetaKit.label(_kind_label(e, touch_ui), 20, MetaKit.TEXT_DIM))
	var nm := MetaKit.label(_short_title(e, hid), 30, MetaKit.TEXT)
	nm.clip_text = true
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tv.add_child(nm)
	var d := MetaKit.para(_brief(Unl.desc_of(e, hid), 27), 21, sz.x - 34.0, MetaKit.TEXT_DIM)
	d.max_lines_visible = 2
	v.add_child(d)
	return p


## 一个小标签：小圆片 + 名字 + 短句，一行
func _chip(e: Dictionary, hid: String) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	var g := Control.new()
	g.custom_minimum_size = Vector2(40, 40)
	g.size = Vector2(40, 40)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.set_meta("glyph", Unl.glyph_of(e, hid))
	g.set_meta("open_k", 1.0)
	g.set_meta("kind", str(e.get("kind", "")))
	g.draw.connect(_draw_row.bind(g))
	h.add_child(g)
	var nm := MetaKit.label(str(e["title"]), 25, MetaKit.TEXT)
	nm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(nm)
	var d := MetaKit.label(_clip(Unl.desc_of(e, hid), 24), 21, MetaKit.TEXT_DIM)
	d.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(d)
	return h


func _hero_id() -> String:
	return str((load("res://scripts/raid_profile.gd") as GDScript).call("hero"))


func _draw_row(row: Control) -> void:
	var r := row.size.y * 0.42
	var c := Vector2(row.size.y * 0.5, row.size.y * 0.5)
	var k := float(row.get_meta("open_k", 0.0))
	var kind := str(row.get_meta("kind", ""))
	var gold := MetaKit.GOLD
	var hot := Color(0.98, 0.42, 0.28) if kind == "skill" else gold
	# 底：锁着是灰的，化开后是深色底 + 金圈（技能是朱砂圈）
	row.draw_circle(c, r, Color(0.08, 0.075, 0.09, 0.92).lerp(Color(0.14, 0.11, 0.08, 0.95), k), true, -1.0, true)
	row.draw_arc(c, r, 0.0, TAU, 48, Color(0.5, 0.5, 0.55, 0.6).lerp(hot, k), 2.5 + 1.5 * k, true)
	if k > 0.0 and k < 1.0:
		row.draw_arc(c, r + 18.0 * k, 0.0, TAU, 48, Color(hot, 0.8 * (1.0 - k)), 4.0, true)
	var f := MetaKit.brush()
	var g := str(row.get_meta("glyph", "?"))
	var fs := int(r * (1.05 if g.length() <= 1 else 0.7))
	var ts := f.get_string_size(g, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	row.draw_string(f, c + Vector2(-ts.x * 0.5, ts.y * 0.32), g, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
			Color(0.55, 0.55, 0.6, 0.6).lerp(MetaKit.TEXT, k))
	if k < 1.0:
		# 锁：化开时往上飘、淡掉（消融，不是裂开）
		var a := 1.0 - k
		var lc := Color(0.86, 0.86, 0.9, 0.9 * a)
		var w := r * 0.5
		var h := r * 0.4
		var top := c + Vector2(r * 0.62, r * 0.32 - 14.0 * k)
		row.draw_arc(top + Vector2(0.0, -h * 0.05), w * 0.3, PI, TAU, 14, lc, 3.0, true)
		row.draw_rect(Rect2(top + Vector2(-w * 0.5, -h * 0.05), Vector2(w, h)), lc, true)


func _unseal(row_v: Variant) -> void:
	if not is_instance_valid(row_v):
		return      # 卡片已经收了（点得快）
	var row := row_v as Control
	Sfx.play("perfect", -14.0, 1.3)
	MetaKit.tween(row).tween_method(func(v: float) -> void:
		row.set_meta("open_k", v)
		row.queue_redraw(), 0.0, 1.0, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func close() -> void:
	if _layer == null:
		return
	Unl.ack()
	var l := _layer
	_layer = null
	_rows.clear()
	_panel = null
	_root = null
	var t := MetaKit.tween(l.get_child(0))
	t.tween_property(l.get_child(0), "modulate:a", 0.0, 0.2)
	t.tween_callback(l.queue_free)
	_pause(false)


func _pause(on: bool) -> void:
	var m := _main()
	var tc: Variant = m.get("touch") if m != null else null
	if on:
		_paused_by_me = not get_tree().paused
		get_tree().paused = true
		_mouse_was = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if tc != null and is_instance_valid(tc):
			tc.set("blocked", true)
	else:
		if _paused_by_me:
			get_tree().paused = false
		_paused_by_me = false
		Input.mouse_mode = _mouse_was
		if tc != null and is_instance_valid(tc):
			tc.set("blocked", false)


# ====================================================================
# 第一次用的引导
# ====================================================================

func _tick_tip(p: Player, dt: float) -> void:
	var m := _main()
	var tc: Variant = m.get("touch") if m != null else null
	var e := {}
	if p != null and m != null and m.get("level") != null and not get_tree().paused and not p.dead and not p.is_downed() \
			and p.hero_id != "" and not bool(hud.get("trailer")):
		e = _pick_tip(p, tc)
	var id := str(e.get("id", ""))
	var touch_on := tc != null and is_instance_valid(tc) and bool(hud.get("touch"))
	var ring := id != "" and touch_on and e.has("btn") and bool(tc.call("tip_visible", str(e["btn"])))
	if touch_on:
		tc.set("tip_btn", str(e["btn"]) if ring else "")
		tc.set("tip_text", str(e.get("tip", "")) if ring else "")
	if id != "":
		Unl.tip_tick(id, dt)
		last_tip = id
	# 横条：桌面上都用它；手机上只给圈不到按钮的（小地图神识）
	var bar := id != "" and not ring
	_bar.visible = bar
	if bar:
		var txt := "新神通 · " + str(e.get("tip" if touch_on else "tip_pc", e.get("tip", "")))
		if _bar_lab.text != txt:
			_bar_lab.text = txt
			_bar.size = _bar.get_combined_minimum_size()
		var vs := hud.get_viewport().get_visible_rect().size
		var bob := 3.0 * sin(Time.get_ticks_msec() * 0.005)
		_bar.position = Vector2((vs.x - _bar.size.x) * 0.5, 96.0 + bob)
	_tip_id = id


func _pick_tip(p: Player, tc: Variant) -> Dictionary:
	# 新号的化龙试用：最先提（钩子）
	var fr: Node = p.fruit
	if fr != null and Unl.trial_ready(str(fr.call("equipped_id"))) and int(fr.call("btn_mode")) == 1 and not bool(fr.get("active")):
		if float((Unl._st()["shown"] as Dictionary).get("trial", 0.0)) < Unl.TIP_MAX:
			return {"id": "trial", "btn": "fruit", "tip": "试用：上古传承 · 化龙（只此一次）", "tip_pc": "按 X 试用上古传承 · 化龙（只此一次）"}
	var lvl: Variant = _main().get("level")
	var raid: Variant = lvl.get("raid") if lvl != null else null
	var running := raid != null and bool(raid.get("running"))
	return Unl.tip_now(func(e: Dictionary) -> bool:
		match str(e["id"]):
			"shenshi":
				return running
			"inherit":
				return fr != null and int(fr.call("btn_mode")) == 1 and not bool(fr.get("active"))
			"fajue":
				return p.fajue != null and bool(p.fajue.call("has_units"))
			"vanish":
				return p.air.vanish_cue()
			"awaken":
				return p.air.awaken >= 100.0 and p.st == Player.St.AIR
			"skill1", "skill2", "skill3", "skill4":
				return p.fruit == null or not bool(p.fruit.get("active"))
		return true)
