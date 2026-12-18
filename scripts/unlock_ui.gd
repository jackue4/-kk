extends Node
## 按等级开放的两样界面（2026-12-02，设计 _tasks/unlock/DESIGN.md；表和存档在 unlocks.gd）：
##   1. 开放演出：主城里、没有别的界面开着时，把还没播过的开放项（升了级 / 新号第一次进主城）摆成一张卡：
##      上面一行「修为精进」/「突破」、大字「筑基一层」、下面一条条新东西（圆章 + 名字 + 一行说明），圆章先锁着、一个接一个开封。
##      点「知道了」（或卡片外面）收起；播完记进存档（Unl.ack）。开着的时候暂停、触屏操作层不接手指。
##   2. 第一次用的引导：关卡里挑一条开放了但还没用过的（Unl.tip_now），手机上那颗按钮外面一圈呼吸金光 + 旁边小纸条（touch_controls.gd 画），
##      按钮不在屏幕上（小地图神识）或桌面上：屏幕上方一枚对白框。用过一次（各处 Unl.mark_used）或累计显示够 Unl.TIP_MAX 秒就不再出现。
## 2026-12-08 全游戏界面换「晴空漫画」风格（规范 _tasks/vivid/STYLE.md）：墨玉卡 / 金线 / 毛笔字整套换掉——
##   开放卡：亮网格底（半透，主城隐约透出来）+ 左边一大块皇家蓝斜块（水印 UNLOCK，从左边拉出来）；中间一张白卡（墨色粗边 + 墨色硬投影，像贴纸），
##     进场是黄绿斜块擦过；黑底斜角题签「修为精进 // LEVEL UP · LV.04」+ 右上页码；
##     黄绿斜带拉出来，境界名大字一个字一个字砸进来（白字墨边 + 粉色描边残影），落定那一下身后同心圆 + 漫画放射线；
##     「新神通」大卡（白卡 + 左边一道种类色条：技能粉 / 兵器橙 / 身法蓝 / 玩法紫）一张张弹出来，圆章先锁着（淡灰 + 虚线圈 + 锁），
##     再一个接一个开封（锁飘走、填上种类色、弹一下 + 一圈环 + 小放射线）；「也开放了」一行一条淡底斜条；底下「NEXT //」下一层预告 + 粉色主按钮「知道了 →」。
##   引导：白卡 + 墨色粗边 + 底下指向小三角的对白框（左边粉色实心签「新神通」），轻轻上下浮（meta_pages_kit.TipBubble）。
## hud.gd 建（add_child），每帧由 hud.refresh 调 tick(p)。故意不写 class_name。

const Unl := preload("res://scripts/unlocks.gd")
const MetaKit := preload("res://scripts/vivid/vk_meta.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const VKFx := preload("res://scripts/vivid/vk_fx.gd")
const VKButton := preload("res://scripts/vivid/vk_button.gd")
const VKIcons := preload("res://scripts/vivid/vk_icons.gd")
const VKBg := preload("res://scripts/vivid/vk_bg.gd")
const PK := preload("res://scripts/vivid/meta_pages_kit.gd")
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
var _bar: Control                   # 引导对白框（PK.TipBubble）
var _tip_id := ""
var shown_n := 0                    # 自检用：播过几次开放演出
var last_items: Array = []          # 自检用：最近一次演出里的 id
var last_tip := ""                  # 自检用：最近显示的引导 id


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS      # 演出开着时树是暂停的：计时要照走
	_bar = PK.TipBubble.new()
	_bar.visible = false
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
##   · 内容收进一张居中的卡片（四周留白），分两区：上面「新神通」大卡（技能 / 身法 / 玩法：圆章 + 名字 + 两行以内的说明），
##     下面「也开放了」小条（去处 / 境界变化：一行一个短句）；底下一行写下一层开放什么 + 按钮
##   · 画面窄于 1500 / 矮于 820 整块缩小（手机 1701×900 不缩），字不小于 21 号；内容万一比屏幕高，卡片整张再缩一点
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
	# 底：亮网格（半透：主城隐约透出来）+ 左边一大块蓝（从左边拉出来）
	var bg := VKBg.new()
	bg.size = _root.size
	bg.base_a = 0.86
	bg.watermark = "UNLOCK"
	bg.code = "XIUXIAN // NEW ABILITY"
	_root.add_child(bg)
	VKFx.fade_in(bg, 0.0, 0.22)
	var bw := _root.size.x * 0.34
	var bh := _root.size.y
	VKFx.tween(bg).tween_method(func(v: float) -> void: bg.block = Rect2(0.0, 0.0, v, bh), 0.0, bw, 0.5).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	# 点卡片外面 = 下一页 / 收起（刚弹出来的 1.2 秒里不算，免得连点误关）
	var catcher := Control.new()
	catcher.size = _root.size
	catcher.mouse_filter = Control.MOUSE_FILTER_STOP
	catcher.gui_input.connect(func(e: InputEvent) -> void:
		if _open_t > 1.2 and ((e is InputEventMouseButton and (e as InputEventMouseButton).pressed) or (e is InputEventScreenTouch and (e as InputEventScreenTouch).pressed)):
			_next_page())
	_root.add_child(catcher)
	_build_page()
	_pause(true)


var _pages: Array = []      # [[lv, [开放项…]], …]
var _page := 0
var _root: Control
var _panel: Control


const PANEL_W := 1080.0
const PAD := 36.0
const CARD_H := 168.0
const GAP := 20.0
const TITLE_H := 124.0


## 种类色：技能粉 / 兵器橙 / 身法蓝 / 玩法紫 / 新去处青
static func kind_col(kind: String) -> Color:
	match kind:
		"skill":
			return VK.PINK
		"weapon":
			return VK.ORANGE
		"system":
			return VK.VIOLET
		"place":
			return VK.TEAL.darkened(0.12)
	return VK.BLUE


func _build_page() -> void:
	if _panel != null and is_instance_valid(_panel):
		# 上一页往左一抽、淡掉
		var old := _panel
		var t := VKFx.tween(old)
		t.set_parallel(true)
		t.tween_property(old, "modulate:a", 0.0, 0.16)
		t.tween_property(old, "position:x", old.position.x - 90.0, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		t.chain().tween_callback(old.queue_free)
	var pg: Array = _pages[_page]
	var at_lv := int(pg[0])
	var items: Array = pg[1]
	var hid := _hero_id()
	var touch_ui := hud != null and bool(hud.get("touch"))
	var us := _root.size
	var w := minf(PANEL_W, us.x - 160.0)
	var big := at_lv % 3 == 1
	var cards: Array = []
	var chips: Array = []
	for e: Dictionary in items:
		if ["skill", "weapon", "move", "system"].has(str(e.get("kind", ""))):
			cards.append(e)
		else:
			chips.append(e)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", VK.sbox({"fill": VK.PAPER, "line": VK.INK, "line_w": 3.0, "cut": 34.0, "shadow": VK.INK,
			"shadow_off": Vector2(10, 12), "margin_h": PAD, "margin_v": 22.0}))
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.custom_minimum_size = Vector2(w, 0)
	_root.add_child(panel)
	_panel = panel
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)
	var inner := w - PAD * 2.0

	# 头：黑底斜角题签 + 英文小字（左）+ 页码（右）
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	v.add_child(top)
	var head := "初入仙途" if at_lv <= 1 else ("突破 · 新的境界" if big else "修为精进")
	var en := "WELCOME" if at_lv <= 1 else ("BREAKTHROUGH" if big else "LEVEL UP")
	top.add_child(PK.head(head, "%s · LV.%02d" % [en, at_lv], 24, 42.0))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	if _pages.size() > 1:
		var pn := VK.label("%d" % (_page + 1), 34, VK.INK, true)
		pn.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		top.add_child(pn)
		var pt := VK.label("/ %d  PAGE" % _pages.size(), 16, VK.MUTE, true)
		pt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		top.add_child(pt)

	# 境界名：黄绿斜带拉出来，大字一个个砸进来，落定那一下同心圆 + 放射线
	var band := TitleBand.new()
	band.custom_minimum_size = Vector2(0, TITLE_H)
	band.lv = at_lv
	band.en = en
	v.add_child(band)
	VKFx.tween(band).tween_method(band.set_k, 0.0, 1.0, 0.34).set_delay(0.16).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	var nm := Unl.lv_name(at_lv)
	var tfs := VK.fit_fs(VK.title(), nm, 86, inner * 0.66, 48)
	var c := Vector2(inner * 0.5, TITLE_H * 0.5)
	var step := 0.08
	VKFx.kinetic(band, nm, c, tfs, VK.WHITE, VK.INK, 12, step, 0.3, VK.PINK)
	var land := 0.3 + step * float(maxi(nm.length() - 1, 0)) + 0.2
	VKFx.tween(band).tween_callback(func() -> void:
		VKFx.burst(band, c, VK.YELLOW, 70.0, 460.0 if big else 400.0, 22, 0.6)
		band.move_child(band.get_child(band.get_child_count() - 1), 0)      # 放射线垫在大字后面
		VKFx.rings(band, c, VK.BLUE, 60.0, 380.0 if big else 320.0, 3 if big else 2, 0.12, 0.7, 5.0)).set_delay(land)

	# 新神通：大卡，一行最多三张，宽度一样、居中
	var glyphs: Array = []
	if not cards.is_empty():
		var hd := PK.head("新神通" if at_lv > 1 else "先学会这几样", "NEW SKILL //", 22, 38.0)
		v.add_child(hd)
		VKFx.wipe(hd, VK.LIME, 0.42, 0.3)
		var cw := floorf((inner - GAP * 2.0) / 3.0)
		var row: HBoxContainer = null
		var made: Array = []
		for i in cards.size():
			if i % 3 == 0:
				row = HBoxContainer.new()
				row.alignment = BoxContainer.ALIGNMENT_CENTER
				row.add_theme_constant_override("separation", int(GAP))
				v.add_child(row)
			var cd := _card(cards[i], hid, Vector2(cw, CARD_H), touch_ui)
			row.add_child(cd)
			made.append(cd)
			glyphs.append(cd.get_meta("glyph_node"))
		VKFx.cascade(made, 0.1, 0.5, 0.6)
		for i in glyphs.size():
			VKFx.tween(glyphs[i] as Node).tween_callback(_unseal.bind(glyphs[i])).set_delay(0.95 + 0.18 * float(i))

	# 也开放了：淡底斜条，一行一个
	if not chips.is_empty():
		var hd2 := PK.head("也开放了" if not cards.is_empty() else "开放了", "ALSO //", 22, 38.0)
		v.add_child(hd2)
		VKFx.wipe(hd2, VK.LIME, 0.62, 0.3)
		var made2: Array = []
		for i in chips.size():
			var ch := _chip(chips[i], hid, inner)
			v.add_child(ch)
			made2.append(ch)
		VKFx.cascade(made2, 0.08, 0.75 + 0.1 * float(cards.size()), 0.8)

	# 底：一道细线；下一层开放什么（左）+ 粉色主按钮（右）
	var rule := Control.new()
	rule.custom_minimum_size = Vector2(0, 10)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rule.draw.connect(func() -> void:
		rule.draw_line(Vector2(0.0, 5.0), Vector2(rule.size.x - 70.0, 5.0), Color(VK.INK, 0.14), 1.5, true)
		VK.slashes(rule, Vector2(rule.size.x - 56.0, 0.0), 10.0, 3, [VK.BLUE, VK.PINK, VK.LIME]))
	v.add_child(rule)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 16)
	v.add_child(foot)
	var nl := Unl.next_lv(at_lv)
	var note := ""
	if _page < _pages.size() - 1:
		note = "还有 %d 页：%s" % [_pages.size() - 1 - _page, Unl.lv_name(int((_pages[_page + 1] as Array)[0]))]
	elif nl > 0:
		var nx: Array = Unl.at(nl).map(func(e: Dictionary) -> String: return _short_title(e, hid))
		note = "下一层 · %s：%s" % [Unl.lv_name(nl), "、".join(PackedStringArray(nx))]
	if note != "":
		var nt := VK.label("NEXT //", 15, VK.MUTE, true)
		nt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		foot.add_child(nt)
	var nlab := VK.label(note, 21, VK.SOFT)
	nlab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nlab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	nlab.clip_text = true
	nlab.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	foot.add_child(nlab)
	var last := _page >= _pages.size() - 1
	var ok := VKButton.make("知道了" if last else "下一页", 250.0, 66.0, "pink", 28)
	ok.set("arrow", true)
	ok.set("shine", true)
	ok.pressed.connect(_next_page)
	ok.add_to_group("touch_ui")
	foot.add_child(ok)
	VKFx.cascade([ok], 0.0, 1.0, 0.6)

	# 居中摆好（高度按内容；自动换行的说明要排过一帧才知道多高，下一帧再摆一次）；整张卡黄绿斜块擦进来
	_center(panel)
	get_tree().process_frame.connect(_center.bind(panel), CONNECT_ONE_SHOT)
	VKFx.wipe(panel, VK.LIME, 0.0, 0.36)
	Sfx.play("ui_unlock" if big else "ui_popup", -5.0 if big else -8.0)


func _center(panel: Control) -> void:
	if not is_instance_valid(panel) or _root == null:
		return
	panel.size = Vector2(panel.custom_minimum_size.x, 0)
	panel.size = panel.get_combined_minimum_size()
	panel.position = ((_root.size - panel.size) * 0.5).round()
	panel.pivot_offset = panel.size * 0.5
	# 万一比屏幕高（一层开放的东西特别多）：整张缩到放得下，不出屏
	var room := _root.size.y - 40.0
	var kk := minf(1.0, room / maxf(panel.size.y, 1.0))
	panel.scale = Vector2(kk, kk)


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


## 名字：技能写英雄那一招的名字（「热视线」），别的写开放项的名字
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


## 一张大卡：白卡 + 左边一道种类色条；左上圆章（锁着出场、再开封）、右边种类实心签 + 名字，下面两行以内的说明
func _card(e: Dictionary, hid: String, sz: Vector2, touch_ui: bool) -> Control:
	var kind := str(e.get("kind", ""))
	var col := kind_col(kind)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", VK.sbox({"fill": VK.PAPER, "line": Color(VK.INK, 0.16), "line_w": 2.0, "cut": 20.0,
			"shadow": Color(VK.INK, 0.16), "shadow_off": Vector2(5, 6), "stripe": col, "stripe_w": 8.0, "margin_h": 18.0, "margin_v": 14.0}))
	p.custom_minimum_size = sz
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	v.add_child(h)
	var g := Glyph.new()
	g.custom_minimum_size = Vector2(76, 76)
	g.size = Vector2(76, 76)
	g.glyph = Unl.glyph_of(e, hid)
	g.col = col
	g.open_k = 0.0
	h.add_child(g)
	p.set_meta("glyph_node", g)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 4)
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(tv)
	var kl := _kind_label(e, touch_ui)
	if kl != "":
		var tg := MetaKit.tag(kl, col, 18)
		tg.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		tv.add_child(tg)
	var nm := VK.label(_short_title(e, hid), 31, VK.INK, true)
	nm.clip_text = true
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tv.add_child(nm)
	var d := VK.para_label(_brief(Unl.desc_of(e, hid), 27), 21, sz.x - 44.0, VK.SOFT)
	d.max_lines_visible = 2
	v.add_child(d)
	return p


## 一条「也开放了」：淡底斜条，小圆章 + 名字 + 短句，右边一枚种类签
func _chip(e: Dictionary, hid: String, w: float) -> Control:
	var kind := str(e.get("kind", ""))
	var col := kind_col(kind)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", VK.sbox({"fill": Color("eff3fb"), "skew": VK.SKEW * 0.5, "margin_h": 18.0, "margin_v": 5.0}))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.custom_minimum_size = Vector2(w, 0)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	p.add_child(h)
	var g := Glyph.new()
	g.custom_minimum_size = Vector2(44, 44)
	g.size = Vector2(44, 44)
	g.glyph = Unl.glyph_of(e, hid)
	g.col = col
	g.open_k = 1.0
	h.add_child(g)
	var nm := VK.label(str(e["title"]), 25, VK.INK, true)
	nm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(nm)
	var d := VK.label(_clip(Unl.desc_of(e, hid), 24), 21, VK.SOFT)
	d.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	d.clip_text = true
	d.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	h.add_child(d)
	var word := {"place": "新去处", "info": "精进", "system": "玩法", "move": "身法", "weapon": "兵器"}
	if word.has(kind):
		var tg := MetaKit.tag(str(word[kind]), col, 17)
		tg.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(tg)
	return p


func _hero_id() -> String:
	return str((load("res://scripts/raid_profile.gd") as GDScript).call("hero"))


## 开封：锁飘走、圆章填上种类色，弹一下 + 一圈环 + 小放射线
func _unseal(g_v: Variant) -> void:
	if not is_instance_valid(g_v):
		return      # 卡片已经收了（点得快）
	var g := g_v as Glyph
	Sfx.play("ui_confirm", -12.0, 1.15)
	VKFx.tween(g).tween_method(g.set_open, 0.0, 1.0, 0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	VKFx.pop(g, 1.32, 0.34)
	var c := g.size * 0.5
	var r := g.size.x * 0.5
	VKFx.burst(g, c, VK.YELLOW, r * 0.9, r * 2.7, 12, 0.45)
	VKFx.rings(g, c, g.col, r * 0.8, r * 2.3, 2, 0.1, 0.55, 4.0)


func close() -> void:
	if _layer == null:
		return
	Unl.ack()
	var l := _layer
	_layer = null
	_rows.clear()
	_panel = null
	_root = null
	var t := VKFx.tween(l.get_child(0))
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

## PF-14f：引导挑哪一条（_pick_tip 扫开放表 + 一串条件）不是即时反馈，10 Hz 挑一次；中间的帧只做
## 「显示时长累计」（同一条 id，口径不变）和对白框上下浮动（每帧，动画不变）。`--pf52d-baseline` / `--pf14f-baseline` 走改前逻辑
const PF14F_TIP_MS := 100
var _pf14f_base := OS.get_cmdline_user_args().has("--pf52d-baseline") or OS.get_cmdline_user_args().has("--pf14f-baseline")
var _tip_next_ms := 0


func _tick_tip(p: Player, dt: float) -> void:
	var now_ms := Time.get_ticks_msec()
	if not _pf14f_base and now_ms < _tip_next_ms:
		if _tip_id != "":
			Unl.tip_tick(_tip_id, dt)
		if _bar.visible:
			_tip_bob()
		return
	_tip_next_ms = now_ms + PF14F_TIP_MS
	var m := _main()
	var tc: Variant = m.get("touch") if m != null else null
	# 2026-12-08 新手教学场（scripts/tutor/tutor_level.gd）：圈哪颗按钮由教学场说了算（顶上的目标条它自己画，这里的横条不出）
	var lv_t: Variant = m.get("level") if m != null else null
	if lv_t != null and is_instance_valid(lv_t) and (lv_t as Object).has_method("tutor_tip"):
		var o: Dictionary = lv_t.call("tutor_tip")
		var tb := str(o.get("btn", ""))
		if tc != null and is_instance_valid(tc) and bool(hud.get("touch")):
			var rg := tb != "" and bool(tc.call("tip_visible", tb))
			tc.set("tip_btn", tb if rg else "")
			tc.set("tip_text", str(o.get("tip", "")) if rg else "")
		_bar.visible = false
		_tip_id = ""
		return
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
	# 对白框：桌面上都用它；手机上只给圈不到按钮的（小地图神识）
	var bar := id != "" and not ring
	var was := _bar.visible
	_bar.visible = bar
	if bar:
		var txt := str(e.get("tip" if touch_on else "tip_pc", e.get("tip", "")))
		var fresh := not was or id != _tip_id
		_bar.call("set_text", txt)
		# 摆在顶上一排 HUD（左上玩家牌、右上禁地信息牌 + 小地图，到 y≈215）的下面、略偏左：
		# 12-08 换风格后右上的禁地牌变宽了，老位置（正中、y=92）会被它压住半截；偏左是让开进图时右边那块大字地名牌
		_tip_bob()
		if fresh:
			_bar.pivot_offset = Vector2(_bar.size.x * 0.5, _bar.size.y)
			VKFx.pop(_bar, 1.16, 0.3)
			_bar.pivot_offset = Vector2(_bar.size.x * 0.5, _bar.size.y)      # pop 把轴心摆在正中；对白框从小三角那头弹出来
	_tip_id = id


## 对白框的位置 + 上下浮动（每帧）
func _tip_bob() -> void:
	var vs := hud.get_viewport().get_visible_rect().size
	var bob := 4.0 * sin(Time.get_ticks_msec() * 0.004)
	var bx := clampf(vs.x * 0.4 - _bar.size.x * 0.5, 20.0, maxf(vs.x - _bar.size.x - 20.0, 20.0))
	_bar.position = Vector2(roundf(bx), 228.0 + bob)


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


# ====================================================================
# 画出来的小件
# ====================================================================

## 境界名底下那条黄绿斜带（k = 拉出来多少）：墨色硬投影、斜纹；拉满后左上一枚墨签「LV.07」、右下英文小字、右端三道斜杠
class TitleBand:
	extends Control
	var k := 0.0
	var lv := 1
	var en := ""

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_k(v: float) -> void:
		k = v
		queue_redraw()

	func _draw() -> void:
		var h := size.y
		var bh := h * 0.6
		var y0 := (h - bh) * 0.5
		var full := size.x * 0.84
		var x0 := (size.x - full) * 0.5
		var bw := full * clampf(k, 0.0, 1.0)
		if bw < 2.0:
			return
		var r := Rect2(Vector2(x0, y0), Vector2(bw, bh))
		var pts := VK.para(r)
		VK.fill(self, VK.shift(pts, Vector2(8, 8)), VK.INK)
		VK.fill(self, pts, VK.LIME)
		var st := 18.0
		var x := x0 - bh
		while x < x0 + bw:
			var ln := PackedVector2Array([Vector2(x, y0 + bh), Vector2(x + bh * 0.5, y0), Vector2(x + bh * 0.5 + 5.0, y0), Vector2(x + 5.0, y0 + bh)])
			VK.fill_clip(self, ln, pts, Color(1, 1, 1, 0.22))
			x += st
		var a := clampf((k - 0.7) / 0.3, 0.0, 1.0)
		if a > 0.0:
			VK.tag(self, Vector2(x0 - 14.0, y0 - 16.0), "LV.%02d" % lv, Color(VK.INK, a), Color(VK.LIME, a), 18, 30.0)
			if en != "":
				VK.text(self, VK.title(), en + " //", x0 + full - bh * VK.SKEW - 6.0, y0 + bh + 14.0, 15, Color(VK.MUTE, a), 2)
			VK.slashes(self, Vector2(x0 + full + 10.0, y0 + 8.0), bh - 16.0, 3, [Color(VK.PINK, a), Color(VK.BLUE, a), Color(VK.PINK, a)])


## 开放项的圆章：锁着 = 淡灰底 + 虚线圈 + 灰字 + 右下一把锁；开封后 = 种类色实心 + 墨圈 + 墨色硬投影 + 白字（墨边）
class Glyph:
	extends Control
	var glyph := "?"
	var col := VK.BLUE
	var open_k := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_open(v: float) -> void:
		open_k = v
		queue_redraw()

	func _draw() -> void:
		var k := clampf(open_k, 0.0, 1.0)
		var r := minf(size.x, size.y) * 0.5 - 3.0
		var c := size * 0.5
		draw_circle(c + Vector2(4, 5), r, Color(VK.INK, 0.12 + 0.73 * k))
		draw_circle(c, r, Color("eef1f6").lerp(col, k))
		if k < 1.0:
			var segs := 24
			for i in segs:
				if i % 2 == 0:
					var a0 := TAU * float(i) / float(segs)
					draw_arc(c, r - 1.0, a0, a0 + TAU / float(segs), 4, Color(VK.INK, 0.32 * (1.0 - k)), 2.0, true)
		if k > 0.0:
			draw_arc(c, r, 0.0, TAU, 48, Color(VK.INK, k), 3.0, true)
			draw_arc(c, r - 6.0, 0.0, TAU, 48, Color(1, 1, 1, 0.4 * k), 2.0, true)
		var f := VK.title()
		var fs := int(r * (1.12 if glyph.length() <= 1 else 0.72))
		VK.text(self, f, glyph, c.x, c.y, fs, Color(VK.INK, 0.28).lerp(VK.WHITE, k), 1, int(round(5.0 * k)), VK.INK)
		if k < 1.0:
			# 锁：开封时往上飘、淡掉（消融，不是裂开）
			var a := 1.0 - k
			var ls := r * 0.62
			VKIcons.draw(self, "lock", Rect2(c + Vector2(r * 0.42, r * 0.2 - 16.0 * k), Vector2(ls, ls)), Color(VK.INK, 0.8 * a), Color(VK.WHITE, a))
