extends Control
## 「境界」页（挂在 meta_ui.gd 的壳里；主城右上角入口）。2026-11-24 用户：「段位也单独独立一个入口」——
## 2026-11-25 主干解耦：主干回到吃丹修仙，这一页改成「境界」，数据全走 raid_profile.gd / progression.gd。
## 2026-12-08 整页换成「晴空漫画」风（规范 _tasks/vivid/STYLE.md；参考图 CITY SIGNAL「角色属性」页）：
##   左：壳底上铺一大块斜切皇家蓝（set_backdrop，水印「REALM」），上面一枚大境界徽记（身后同心刻度环慢转、进场一圈圈扩散），
##       右边境界名大字（白字墨边）+ 英文名 + 「LV 2 / 3」大号斜体层数 + 斜切修为条（瓶颈时变粉、呼吸）+ 本层修为 / 下一个开放；
##       瓶颈时那一行（渡劫要什么）放在一枚粉色斜签里
##   右：黑底斜角题签「修行战绩 //」+ 六张白卡（左色条 + 图标 + 大号斜体数字，进场数字滚上去）+ 一张「战力」大卡（墨底、黄绿角、蓝色大数字）+「新手教学」
##   底：八境之路：一串斜切小卡（走过的白卡 + 境界色条、当前这一境墨底 + 黄绿角 + 粉影、没到的灰虚线），之间粗线相连；每一境底下写到了开放什么
## 进场：蓝块和徽记弹出 + 同心圆扩散、名字黄绿斜块擦出、修为条从零涨、数字滚动、卡片 / 路依次冒出来。只读存档，不改东西。故意不写 class_name。

const MetaKit := preload("res://scripts/vivid/vk_meta.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const VKFx := preload("res://scripts/vivid/vk_fx.gd")
const VKBar := preload("res://scripts/vivid/vk_bar.gd")
const VKButton := preload("res://scripts/vivid/vk_button.gd")
const VKIcons := preload("res://scripts/vivid/vk_icons.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const Items := preload("res://scripts/raid_items.gd")
const Prog := preload("res://scripts/progression.gd")
const NumFmt := preload("res://scripts/num_fmt.gd")
const Unl := preload("res://scripts/unlocks.gd")      # 2026-12-02 按等级开放：底下那条路每一境写开放什么、进度条下面写下一个开放（unlocks.gd）

const BAR_H := 96.0
const MARGIN := 28.0
const NODE := Vector2(184.0, 178.0)
const CARD_H := 112.0
## 每一境到了能做什么（底下那条路上的小字；一行放不下用 \n 分两行）
const OPENS := ["初入仙途", "御器腾空", "遁光空战", "开放沙海古墟\n天工秘所", "借天地元气", "五行遁术", "法相合一", "大罡剑阵"]
## 境界的英文装饰名（只当装饰）
const EN := ["QI REFINING", "FOUNDATION", "GOLDEN CORE", "NASCENT SOUL", "SPIRIT SEVERING", "VOID REFINING", "BODY FUSION", "MAHAYANA"]

var shell: Control
var start := ""

var _realm := 0
var _lv := 1
var _k := 0.0                    # 本层修为走了多少（0~1）
var _cap := false                # 修为到了瓶颈
var _t := 0.0
var _us := Vector2(1600, 900)
var _block := Rect2()            # 左边蓝块（页坐标）

var _ring: Control               # 徽记身后的刻度环（慢转）
var _crest: Control
var _name: Label
var _en: Label
var _sum: Label
var _lvbig: Control              # 「LV 2 / 3」
var _bar: Control                # vk_bar.gd
var _next: Label
var _cap_box: PanelContainer     # 瓶颈时 _next 装在这枚粉签里
var _up: Label          # 2026-12-02：下一个开放什么
var _head: Control               # 右边的题签
var _cards: GridContainer
var _vals: Array[Label] = []
var _note: Label                 # 战力（数字）
var _pw: PanelContainer
var _tut: Button        # 2026-12-08：「新手教学」（重温教学场，scripts/tutor/）
var _path: ScrollContainer
var _path_box: Control
var _nodes: Array = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_realm = Profile.realm()
	var cu := Profile.cult(_realm)
	_lv = int(cu[0])
	_cap = Prog.profile_at_cap() and _realm < Prog.REALMS - 1
	_k = 1.0 if _cap else clampf(float(cu[1]) / maxf(Prog.xp_need(_lv), 1.0), 0.0, 1.0)
	var col := MetaKit.realm_col(_realm)
	var step := clampi(_lv - _realm * Prog.LV_PER_REALM - 1, 0, 2) if _realm < Prog.REALMS - 1 else -1
	var in_realm := _lv - _realm * Prog.LV_PER_REALM

	_ring = Control.new()
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.draw.connect(_draw_ring)
	add_child(_ring)
	_crest = Control.new()
	_crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crest.draw.connect(func() -> void:
		MetaKit.draw_realm_crest(_crest, _crest.size * 0.5, _crest.size.x * 0.4, _realm, step, _t))
	add_child(_crest)
	_name = VK.outlined(VK.label("%s期" % str(Realm.LIST[_realm]["name"]), 92, Color.WHITE, true), 12)
	add_child(_name)
	_en = VK.label(EN[clampi(_realm, 0, EN.size() - 1)] + "  //  REALM %02d" % (_realm + 1), 20, Color(1, 1, 1, 0.78), true)
	add_child(_en)
	_sum = VK.label("", 24, Color.WHITE)
	if _realm >= Prog.REALMS - 1:
		_sum.text = "第 %d 层 · 修为再无瓶颈" % in_realm
	else:
		_sum.text = "第 %d 层 / 共 %d 层" % [in_realm, Prog.LV_PER_REALM]
	_sum.visible = false          # 层数改由 _lvbig 画（大号斜体）；字留着给自检 / 读屏
	add_child(_sum)
	_lvbig = Control.new()
	_lvbig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lvbig.custom_minimum_size = Vector2(320, 64)
	_lvbig.draw.connect(func() -> void:
		var f := VK.title()
		var x := VK.text(_lvbig, f, "LV", 0.0, 40.0, 30, VK.LIME, 0, 6, VK.INK)
		x += VK.text(_lvbig, f, str(in_realm), x + 10.0, 32.0, 64, Color.WHITE, 0, 10, VK.INK)
		VK.text(_lvbig, f, "/ %d 层" % Prog.LV_PER_REALM if _realm < Prog.REALMS - 1 else "层 · 圆满", x + 22.0, 42.0, 26, Color(1, 1, 1, 0.85), 0, 5, VK.INK))
	add_child(_lvbig)
	_bar = VKBar.new()
	_bar.set("col", VK.PINK if _cap else VK.LIME)
	_bar.set("col_hi", Color(1, 1, 1, 0) if not _cap else VK.PINK.lightened(0.3))
	_bar.set("track", Color(0.06, 0.1, 0.32, 0.55))
	_bar.set("tip", Color.WHITE)
	_bar.set("segs", 10)
	_bar.set("pulse", 1.0 if _cap else 0.0)
	add_child(_bar)
	_next = VK.label("", 23, Color.WHITE)
	_next.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_next.text = _bottleneck_text() if _cap else ("本层修为 %s / %s" % [NumFmt.fmt(float(cu[1])), NumFmt.fmt(Prog.xp_need(_lv))])
	_cap_box = PanelContainer.new()
	_cap_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cap_box.add_theme_stylebox_override("panel", VK.sbox({"fill": VK.PINK, "skew": VK.SKEW * 0.4, "shadow": VK.INK, "shadow_off": Vector2(5, 5), "margin_h": 18.0, "margin_v": 8.0}))
	add_child(_cap_box)
	if _cap:
		_cap_box.add_child(_next)
	else:
		_cap_box.visible = false
		add_child(_next)
	_up = VK.label("", 22, VK.LIME)
	_up.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	VK.outlined(_up, 5, VK.BLUE_D)
	add_child(_up)
	var nl := Unl.next_lv()
	if nl > 0:
		var nx: Array = Unl.at(nl).map(func(e: Dictionary) -> String: return Unl.title_of(e).get_slice(" · ", 0))
		_up.text = "▶ %s开放：%s" % [Unl.lv_name(nl), "、".join(PackedStringArray(nx))]

	# 右：题签 + 战绩
	_head = Control.new()
	_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_head.custom_minimum_size = Vector2(600, 50)
	_head.draw.connect(func() -> void:
		var w := VK.head_tab(_head, Vector2.ZERO, "修行战绩", 26, 48.0)
		var tw := VK.text(_head, VK.title(), "RECORD // 06", w + 8.0, 24.0, 15, VK.SOFT)
		VK.dots(_head, Rect2(w + tw + 26.0, 16.0, 90.0, 18.0), 9.0, 1.6, Color(VK.INK, 0.25)))
	add_child(_head)
	_cards = GridContainer.new()
	_cards.columns = 3
	_cards.add_theme_constant_override("h_separation", 16)
	_cards.add_theme_constant_override("v_separation", 16)
	add_child(_cards)
	var st: Dictionary = Profile.stats()
	var rows := [["入境", "RAIDS", float(int(st.get("raids", 0))), VK.BLUE, "map", false],
			["撤离", "EXTRACT", float(int(st.get("out", 0))), VK.TEAL, "exit", false],
			["陨落", "FALLEN", float(int(st.get("dead", 0))), VK.RED, "skull", false],
			["单局最高", "BEST RUN", float(st.get("best", 0)), VK.ORANGE, "trophy", true],
			["擂台胜", "ARENA", float(int(st.get("arena_wins", 0))), VK.PINK, "sword", false],
			["身家", "WEALTH", float(Profile.wealth()), VK.YELLOW, "lingshi", true]]
	for r: Array in rows:
		_cards.add_child(_card(str(r[0]), str(r[1]), float(r[2]), r[3], str(r[4]), bool(r[5])))
	# 战力大卡
	var pw := MetaKit.power(_realm, _lv, Profile.gear())
	_pw = PanelContainer.new()
	_pw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pw.add_theme_stylebox_override("panel", VK.sbox({"fill": VK.INK, "cut": 22.0, "shadow": VK.BLUE, "shadow_off": Vector2(8, 8), "margin_h": 26.0, "margin_v": 10.0}))
	var ph := HBoxContainer.new()
	ph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ph.add_theme_constant_override("separation", 18)
	_pw.add_child(ph)
	var pic := Control.new()
	pic.custom_minimum_size = Vector2(54, 54)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pic.draw.connect(func() -> void: VKIcons.draw(pic, "power", Rect2(Vector2.ZERO, pic.size), VK.LIME, VK.PINK))
	ph.add_child(pic)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", -6)
	pv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ph.add_child(pv)
	pv.add_child(VK.label("战力", 24, Color.WHITE, false))
	pv.add_child(VK.label("COMBAT POWER", 14, Color(1, 1, 1, 0.5), true))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ph.add_child(sp)
	_note = VK.label("战力 %s" % MetaKit.fmt_int(pw), 60, VK.LIME, true)
	_note.text = MetaKit.fmt_int(pw)
	_note.set_meta("pw", pw)
	ph.add_child(_note)
	add_child(_pw)
	# 右下角黄绿三角（_pw 的装饰，跟着它走）
	_pw.draw.connect(func() -> void:
		var br := _pw.size
		var t2 := 26.0
		VK.fill(_pw, PackedVector2Array([br, br - Vector2(t2, 0.0), br - Vector2(0.0, t2)]), VK.LIME))
	_tut = VKButton.make("新手教学", 236.0, 60.0, "white", 24)
	_tut.set("icon_name", "flag")
	_tut.set("sub", "TUTORIAL")
	_tut.add_to_group("touch_ui")
	_tut.pressed.connect(_go_tutorial)
	add_child(_tut)

	# 底下那条路：八个境界
	_path = ScrollContainer.new()
	_path.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_path.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	add_child(_path)
	_path_box = Control.new()
	var n := Realm.LIST.size()
	_path_box.custom_minimum_size = Vector2(float(n) * NODE.x + 40.0, NODE.y)
	_path_box.draw.connect(_draw_path)
	_path.add_child(_path_box)
	for i in n:
		var nd := Control.new()
		nd.custom_minimum_size = NODE
		nd.size = NODE
		nd.position = Vector2(20.0 + float(i) * NODE.x, 0.0)
		nd.mouse_filter = Control.MOUSE_FILTER_IGNORE
		nd.draw.connect(_draw_node.bind(nd, i))
		_path_box.add_child(nd)
		_nodes.append(nd)


## 瓶颈时那一行：渡下一境要什么（破境丹有没有、灵石够不够）
func _bottleneck_text() -> String:
	var to := _realm + 1
	var key := str(Items.KEYS[to])
	var have := Profile.count(key)
	var cost := Prog.break_cost(to)
	return "修为已至瓶颈 · 需%s ×1（有 %d）+ 灵石 %s，主城底部点「渡劫突破」" % [key, have, NumFmt.fmt(float(cost))]


## 一张战绩小卡：白卡 + 左色条 + 图标 + 中文名 / 英文小字 + 右边大号斜体数字（进场滚上去）
func _card(title: String, en: String, value: float, col: Color, icon: String, short: bool) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", VK.sbox({"fill": VK.PAPER, "cut": 16.0, "shadow": Color(VK.INK, 0.14), "shadow_off": Vector2(5, 6),
			"stripe": col, "stripe_w": 7.0, "margin_h": 18.0, "margin_v": 10.0}))
	p.custom_minimum_size = Vector2(200.0, CARD_H)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(top)
	var ic := Control.new()
	ic.custom_minimum_size = Vector2(26, 26)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.draw.connect(func() -> void: VKIcons.draw(ic, icon, Rect2(Vector2.ZERO, ic.size), VK.INK, col))
	top.add_child(ic)
	top.add_child(VK.label(title, 21, VK.INK))
	var enl := VK.label(en, 13, VK.MUTE, true)
	enl.size_flags_vertical = Control.SIZE_SHRINK_END
	top.add_child(enl)
	var val := VK.label(NumFmt.fmt(value) if short else str(int(value)), 44, VK.INK, true)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val.set_meta("v", value)
	val.set_meta("short", short)
	v.add_child(val)
	_vals.append(val)
	return p


func layout(us: Vector2) -> void:
	_us = us
	var bottom := us.y - 14.0
	var path_y := bottom - NODE.y
	_path.position = Vector2(MARGIN, path_y)
	_path.size = Vector2(us.x - MARGIN * 2.0, NODE.y)
	var top := BAR_H + 10.0
	var mid_h := path_y - top - 18.0
	# 左：蓝块（壳的底上铺）
	var lw := clampf(us.x * 0.5, 620.0, 900.0)
	_block = Rect2(0.0, top, lw, mid_h)
	if shell != null and is_instance_valid(shell) and shell.has_method("set_backdrop"):
		shell.call("set_backdrop", _block, "REALM", VK.BLUE)
	var cr := clampf(mid_h * 0.3, 92.0, 150.0)
	var cc := Vector2(MARGIN + 34.0 + cr * 1.1, top + 26.0 + cr * 1.2)
	_ring.size = Vector2(cr * 2.9, cr * 2.9)
	_ring.position = cc - _ring.size * 0.5
	_crest.size = Vector2(cr * 2.5, cr * 2.5)
	_crest.pivot_offset = _crest.size * 0.5
	_crest.position = cc - _crest.size * 0.5
	var tx := cc.x + cr * 1.45
	var tw := maxf(lw - tx - 60.0, 220.0)
	_name.add_theme_font_size_override("font_size", 92 if tw > 330.0 else 72)
	_name.size = _name.get_minimum_size()
	_name.position = Vector2(tx, top + 30.0)
	_en.size = _en.get_minimum_size()
	_en.position = Vector2(tx + 6.0, _name.position.y + _name.size.y - 10.0)
	_lvbig.size = _lvbig.custom_minimum_size
	_lvbig.position = Vector2(tx + 4.0, _en.position.y + _en.size.y + 14.0)
	# 修为条 + 两行字：横在徽记下面，占满蓝块
	var by := maxf(cc.y + cr * 1.35, _lvbig.position.y + 80.0)
	var bx := MARGIN + 30.0
	var bw := lw - bx - 80.0
	_bar.size = Vector2(bw, 30.0)
	_bar.position = Vector2(bx, by)
	var ny := by + 44.0
	if _cap:
		# 自动换行的字要先给宽度，最小高度才按这个宽算（不然按 0 宽一个字一行，粉签被撑得老高）
		_next.custom_minimum_size = Vector2(bw - 40.0, 0.0)
		_next.size = Vector2(bw - 40.0, 0.0)
		_next.size = Vector2(bw - 40.0, _next.get_minimum_size().y)
		_cap_box.reset_size()
		_cap_box.size = _cap_box.get_combined_minimum_size()
		_cap_box.position = Vector2(bx, ny)
		ny += _cap_box.size.y + 10.0
	else:
		_next.custom_minimum_size = Vector2(bw, 0.0)
		_next.size = Vector2(bw, _next.get_minimum_size().y)
		_next.position = Vector2(bx, ny)
		ny += _next.size.y + 4.0
	_up.custom_minimum_size = Vector2(bw, 0.0)
	_up.size = Vector2(bw, _up.get_minimum_size().y)
	_up.position = Vector2(bx, ny)
	# 右：题签 + 六张卡 + 战力
	var rx := lw + 64.0
	var rw := us.x - MARGIN - rx
	var cw := floorf((rw - 32.0) / 3.0)
	for c in _cards.get_children():
		(c as Control).custom_minimum_size = Vector2(cw, CARD_H)
	_cards.size = _cards.get_combined_minimum_size()
	_pw.custom_minimum_size = Vector2(rw, 0.0)
	_pw.size = _pw.get_combined_minimum_size()
	var block_h := 50.0 + 18.0 + _cards.size.y + 24.0 + _pw.size.y + 18.0 + 60.0
	var ry := top + maxf((mid_h - block_h) * 0.5, 0.0)
	_head.size = Vector2(rw, 50.0)
	_head.position = Vector2(rx, ry)
	_cards.position = Vector2(rx, ry + 68.0)
	_pw.position = Vector2(rx, _cards.position.y + _cards.size.y + 24.0)
	_tut.size = _tut.custom_minimum_size
	_tut.position = Vector2(rx + rw - _tut.size.x, _pw.position.y + _pw.size.y + 18.0)


## 重温新手教学：关掉这一页（壳淡完、解除暂停）再进教学场
func _go_tutorial() -> void:
	_tut.disabled = true
	var main := get_tree().current_scene
	if shell != null and is_instance_valid(shell) and shell.has_method("close"):
		shell.call("close")
	if main != null and main.has_method("enter_tutorial"):
		# 这一页跟着壳一起被收掉：等的事交给 main（定时器连到 main 身上）
		get_tree().create_timer(0.45, true, false, true).timeout.connect(Callable(main, "enter_tutorial").bind("basic"))


func enter() -> void:
	# 徽记弹出来 + 身后一圈圈扩散（远光 84 人物身后那种同心圆）
	_crest.scale = Vector2(0.3, 0.3)
	_crest.modulate.a = 0.0
	var t := VKFx.tween(_crest)
	t.set_parallel(true)
	t.tween_property(_crest, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(0.18)
	t.tween_property(_crest, "modulate:a", 1.0, 0.16).set_delay(0.18)
	VKFx.fade_in(_ring, 0.3, 0.4)
	var cc := _crest.position + _crest.size * 0.5
	VKFx.rings(self, cc, Color(1, 1, 1, 0.85), _crest.size.x * 0.32, _crest.size.x * 0.9, 3, 0.16, 0.9, 6.0)
	# 名字：黄绿斜块擦出；英文 / 层数 / 条 / 字依次滑进来
	VKFx.wipe(_name, VK.LIME, 0.28, 0.4)
	VKFx.slide_in(_en, Vector2(-40, 0), 0.42)
	VKFx.slide_in(_lvbig, Vector2(-40, 0), 0.48)
	VKFx.stretch_in(_bar, 0.5)
	if _cap:
		VKFx.slide_in(_cap_box, Vector2(0, 24), 0.6)
	else:
		VKFx.fade_in(_next, 0.6)
	VKFx.fade_in(_up, 0.68)
	# 进度条从零涨上去
	(_bar as Object).call("snap", 0.0)
	VKFx.tween(self).tween_method(func(v: float) -> void: (_bar as Object).call("snap", v), 0.0, _k, 0.9).set_delay(0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	# 右边：题签擦入、卡片一张张冒、数字滚上去、战力卡从右边弹进来
	VKFx.wipe(_head, VK.BLUE, 0.12, 0.36)
	VKFx.cascade(_cards.get_children(), 0.05, 0.22)
	for i in _vals.size():
		var l := _vals[i]
		var v := float(l.get_meta("v"))
		var short := bool(l.get_meta("short"))
		l.text = "0"
		VKFx.tween(l).tween_method(func(x: float) -> void: l.text = NumFmt.fmt(x) if short else str(int(roundf(x))), 0.0, v, 0.7).set_delay(0.3 + 0.05 * float(i)).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	VKFx.slide_in(_pw, Vector2(90, 0), 0.5)
	var pw := float(_note.get_meta("pw"))
	VKFx.tween(_note).tween_method(func(x: float) -> void: _note.text = MetaKit.fmt_int(int(roundf(x))), pw * 0.6, pw, 0.8).set_delay(0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	VKFx.fade_in(_tut, 0.7)
	# 底下那条路：整条滑上来，一格格冒，再滑到当前这一境
	VKFx.slide_in(_path, Vector2(0, 60), 0.2)
	VKFx.cascade(_nodes, 0.04, 0.32)
	var want := maxf(20.0 + (float(_realm) + 0.5) * NODE.x - _path.size.x * 0.5, 0.0)
	VKFx.tween(_path).tween_property(_path, "scroll_horizontal", int(want), 0.6).set_delay(0.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _process(dt: float) -> void:
	_t += dt
	_ring.queue_redraw()
	_crest.queue_redraw()
	if int(_t * 12.0) != int((_t - dt) * 12.0) and _realm < _nodes.size():
		(_nodes[_realm] as Control).queue_redraw()      # 当前这一境的徽记慢慢转（一秒 12 次就够）


## 徽记身后：两圈刻度环（一快一慢反着转）+ 一圈白色细环 + 四个方位的小「+」
func _draw_ring() -> void:
	var c := _ring.size * 0.5
	var r := _ring.size.x * 0.5
	var n := 60
	for i in n:
		var a := -_t * 0.12 + TAU * float(i) / float(n)
		var long := i % 5 == 0
		var d := Vector2.from_angle(a)
		_ring.draw_line(c + d * r * (0.9 if long else 0.94), c + d * r, Color(1, 1, 1, 0.55 if long else 0.3), 3.0 if long else 2.0, true)
	for i in 6:
		var a0 := _t * 0.2 + TAU * float(i) / 6.0
		_ring.draw_arc(c, r * 0.8, a0, a0 + 0.6, 12, Color(VK.LIME, 0.85), 4.0, true)
	_ring.draw_arc(c, r * 0.72, 0.0, TAU, 72, Color(1, 1, 1, 0.35), 1.5, true)
	for i in 4:
		VK.cross(_ring, c + Vector2.from_angle(PI * 0.25 + PI * 0.5 * float(i)) * r * 1.02, 8.0, Color(1, 1, 1, 0.7), 2.0)


## 境与境之间的连线：走过的粗蓝、没到的灰虚线
func _draw_path() -> void:
	var y := 50.0
	for i in _nodes.size() - 1:
		var a := Vector2(20.0 + (float(i) + 1.0) * NODE.x - 14.0, y)
		var b := Vector2(20.0 + (float(i) + 1.0) * NODE.x + 14.0, y)
		if i < _realm:
			_path_box.draw_line(a, b, VK.BLUE, 6.0, true)
		else:
			_path_box.draw_line(a, b, Color(VK.INK, 0.2), 3.0, true)


func _draw_node(nd: Control, i: int) -> void:
	var cur := i == _realm
	var past := i < _realm
	var r := Rect2(8.0, 4.0, NODE.x - 22.0, 92.0)
	var shape := VK.cut(r, 0.0, 14.0, 0.0, 0.0)
	var col := MetaKit.realm_col(i)
	if cur:
		VK.fill(nd, VK.shift(shape, Vector2(6, 6)), VK.PINK)
		VK.fill(nd, shape, VK.INK)
		var br := r.end
		VK.fill(nd, PackedVector2Array([br, br - Vector2(24.0, 0.0), br - Vector2(0.0, 24.0)]), VK.LIME)
	elif past:
		VK.fill(nd, VK.shift(shape, Vector2(4, 5)), Color(VK.INK, 0.12))
		VK.fill(nd, shape, VK.PAPER)
		nd.draw_rect(Rect2(r.position, Vector2(6.0, r.size.y)), col)
	else:
		VK.fill(nd, shape, Color(1, 1, 1, 0.45))
		VK.outline(nd, shape, Color(VK.INK, 0.16), 2.0)
	MetaKit.draw_realm_crest(nd, Vector2(r.position.x + 46.0, r.get_center().y), 28.0 if not cur else 31.0, i, -1, _t if cur else 0.0, i > _realm)
	var f := VK.body()
	var tf := VK.title()
	var nm := "%s期" % str(Realm.LIST[i]["name"])
	var tc := Color.WHITE if cur else (VK.INK if past else VK.MUTE)
	VK.text(nd, f, nm, r.position.x + 86.0, r.position.y + 36.0, 24, tc)
	VK.text(nd, tf, "%02d" % (i + 1), r.position.x + 88.0, r.position.y + 66.0, 22, VK.LIME if cur else (col.darkened(0.1) if past else Color(VK.INK, 0.25)))
	if cur:
		VK.tag(nd, Vector2(r.end.x - 66.0, r.position.y - 12.0), "NOW", VK.PINK, Color.WHITE, 14)
	# 底下：这一境开放什么
	var lines := _opens(i)
	for li in lines.size():
		var hi := i == 3      # 元婴那一格：新两关
		var lc := (VK.BLUE if hi else VK.SOFT) if i <= _realm else (Color(VK.BLUE, 0.6) if hi else VK.MUTE)
		VK.text(nd, f, lines[li], r.get_center().x, 118.0 + float(li) * 26.0, 19, lc, 1)


# ====================================================================
# 自检用
# ====================================================================

## 2026-12-02：这一境三层开放的东西（短名，两个一行、最多两行；没有的退回老的 OPENS）
func _opens(i: int) -> PackedStringArray:
	var names: Array = []
	for e: Dictionary in Unl.between(i * 3, i * 3 + 3):
		names.append(Unl.title_of(e).get_slice(" · ", 0))
	if names.is_empty():
		return str(OPENS[i]).split("\n")
	var out := PackedStringArray()
	var k := 0
	while k < names.size() and out.size() < 2:
		var a := str(names[k])
		if k + 1 < names.size() and a.length() + str(names[k + 1]).length() <= 7:
			out.append(a + "·" + str(names[k + 1]))
			k += 2
		else:
			out.append(a)
			k += 1
	if k < names.size():
		out[out.size() - 1] = out[out.size() - 1] + "…"
	return out


## 这一页显示的境界 / 层 / 是否瓶颈 / 瓶颈那一行
func info() -> Dictionary:
	return {"realm": _realm, "lv": _lv, "cap": _cap, "next": _next.text, "name": _name.text, "cards": _cards.get_child_count(), "nodes": _nodes.size()}
