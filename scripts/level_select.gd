extends CanvasLayer
## 择境：走进大厅传送门弹出的关卡选择（游戏暂停、放出鼠标；回车 / 点卡片进入，Esc 返回）。
## 也负责切关时的黑场淡入淡出和"载入中"字样。关卡表 LEVELS 加一行就多一张卡片
## （art = assets/ui/ 里的一张画，没有就用 sky / land 两个颜色画一张渐变小景）。
## 2026-12-08 换成「晴空漫画」风格（规范 _tasks/vivid/STYLE.md；原来是墨玉 / 宣纸面板 + 云纹 + 朱印）：
##   · 卡片页：浅灰蓝网格底（左边一块斜切蓝 + 大水印「SELECT」），左上黑底斜角题签「择境」+ 英文小字；
##     关卡卡 = 白卡（右上切角、硬投影）+ 上半一块斜切蓝色画框（关卡画压成蓝调 + 斜纹 + 网点）+ 压在画框左下的黑底题签（关卡名）
##     + 右上黄绿斜签写推荐境界（不够境界时画框压暗、中间一把锁 + 「××期方可入内」）+ 下面粉色标签行和说明；
##     悬停 / 选中 = 墨色粗描边 + 粉色错位投影、弹一下；卡片依次弹进来；左上角白底「返回」
##   · 入境页：同样的底，中间一张白卡：顶上一条斜切蓝色画框（关卡名大字 + 黑底题签「入境」+ 推荐境界签），
##     下面一排「组队」斜签 + 独行 / 双人队 / 四人队（选中墨底），「这次带什么」+ 蓝色「备战」，粉色主按钮「开始匹配 →」（扫光），一行说明；左上「返回」
##   · 载入字：得意黑白字墨描边（黑场 / 空间隧道上都看得清）
## 自检按按钮的字找（「开始匹配」）、读 _size_btns / _hero_btns / _loadout_lab / _fade / _lv，这些都没改；
## lan_presence.gd 在「组队人数那一排」（_size_btns[0] 的父节点）后面插一行局域网道友，所以那一排还是 VBox 里的一个 HBox。
## 故意不写 class_name：用 preload 引用。

signal picked(id: String)
signal closed

const LEVELS := [
	{"id": "mulan", "title": "木兰草原", "tag": "开放世界 · 搜打撤 · 最多 40 人",
		"desc": "暮色草海，四方是黄枫谷、血色禁地、云梦山、坠魔谷。\n采灵药、破禁制、杀怪夺宝，20 分钟内找到亮着的阵撤离，东西才归洞府。\n可单人进入，也可局域网组队。",
		"art": "level_mulan", "sky": Color(0.96, 0.52, 0.24), "land": Color(0.12, 0.36, 0.32)},
	# 两张新图（主城门 2 / 3 直接进入境页，不在门 0 的选关里出现）。2026-11-25 主干解耦：hard = 元婴以上的高危禁地，规矩和木兰草原一样
	{"id": "desert", "title": "沙海古墟", "tag": "结丹及以上 · 高危禁地 · 地面 + 地下", "hard": true, "min_realm": 2,
		"desc": "黄沙埋着上古神塔，地底还有暗窟与首领巢穴。\n妖兽比大世界更凶，灵药、法宝、破境丹也更多；找到亮着的传送阵撤出，东西才归洞府。\n可单人进入，也可局域网组队。",
		"art": "", "sky": Color(0.98, 0.72, 0.38), "land": Color(0.62, 0.42, 0.22)},
	{"id": "lab", "title": "天工秘所", "tag": "元婴及以上 · 高危禁地 · 楼宇 + 密窟", "hard": true, "min_realm": 3,
		"desc": "被尸傀占了的机关坊园区，楼里有禁制宝库、楼下有密窟。\n比沙海古墟更凶险，深处是化神以上的妖物；找到亮着的传送阵撤出，东西才归洞府。\n可单人进入，也可局域网组队。",
		"art": "", "sky": Color(0.62, 0.56, 0.86), "land": Color(0.26, 0.28, 0.34)},
]
const EX_META := "res://scripts/ex/meta_ui.gd"           # 2026-11-24 界面重做：全屏的「元界面」（备战 / 坊市 / 境界三张页）；2026-11-25 起走修仙存档 raid_profile
const Profile := preload("res://scripts/raid_profile.gd")
const HeroDefs := preload("res://scripts/hero_defs.gd")

const UiStyle := preload("res://scripts/vivid/vk_style.gd")     # 2026-12-08 晴空漫画（亮底，接口同 ui_style.gd）：这里只用它的 tex()
const VK := preload("res://scripts/vivid/vk.gd")
const VKFx := preload("res://scripts/vivid/vk_fx.gd")
const VKBg := preload("res://scripts/vivid/vk_bg.gd")
const VKButton := preload("res://scripts/vivid/vk_button.gd")
const VKIcons := preload("res://scripts/vivid/vk_icons.gd")
const OKit := preload("res://scripts/vivid/overlay_kit.gd")
const Abode := preload("res://scripts/abode_ui.gd")
const CARD_W := 470.0

var font: Font
var _abode: Control = null        # 开着的洞府界面
var _loadout_lab: Label = null    # 入境页上「这次带什么」那一行
var net: Node = null          # 联机（net.gd）：列房间用
## 选好的进入方式（main.gd 在 picked 之后读）：match 一键匹配（界面上只有这一种）；solo 单机 / host 建房 / join 加入 join_ip 留给自检脚本
var mode := "solo"
var team_size := 1
var join_ip := ""
var _lv := 0
var _size_btns: Array[Button] = []
var _menu: Control
var _fade: ColorRect
var _loading: Label
var _first: Button
var _hero_btns: Array = []        # 入境页的英雄按钮 [[id, Button], …]（2026-11-25 起每张图都有）
var _load_fx: Control             # 载入字底下的细进度（_LoadFx）


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	_fade = ColorRect.new()
	_fade.color = Color(0.035, 0.04, 0.07, 0.0)      # 黑场：压一点墨蓝（和晴空漫画的墨色同调），alpha 由 fade() / main.gd 管

	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_fade)
	_loading = Label.new()
	_loading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_loading.add_theme_font_override("font", VK.title())
	_loading.add_theme_font_size_override("font_size", 36)
	_loading.add_theme_color_override("font_color", VK.WHITE)
	_loading.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_loading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_loading.grow_vertical = Control.GROW_DIRECTION_BOTH
	# 2026-11-26 星球飞行：载入字会写在空间隧道的亮色流光上，加一圈墨色描边
	_loading.add_theme_constant_override("outline_size", 12)
	_loading.add_theme_color_override("font_outline_color", VK.INK)
	add_child(_loading)
	# 载入字底下那条细进度：只在有字的时候画、走自己的进程
	_load_fx = _LoadFx.new()
	_load_fx.label = _loading
	_load_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_load_fx)


func is_open() -> bool:
	return _menu != null


## 2026-11-24 F_ui：画面这会儿是亮的（没开选关、没在黑场里）—— hud.gd 在主城里排的提示（段位题字 / 离线结算 / 新号引导）等到这时才说
func is_clear() -> bool:
	return _menu == null and _fade.color.a < 0.05


func fade(to_alpha: float, dur: float) -> void:
	# 2026-11-21 QA BUG-01：黑场盖着的时候吃掉点击（以前一直是 IGNORE，载入黑场里点击会落到下面主城的洞府按钮上）
	if to_alpha > 0.0:
		_fade.mouse_filter = Control.MOUSE_FILTER_STOP
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(_fade, "color:a", to_alpha, dur)
	await tw.finished
	if to_alpha <= 0.0:
		_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE


## 进图 / 匹配时盖在黑场上的那行字（「正在匹配道友…」「木兰草原 · 载入中」）。空 = 收起。
## 2026-12-08 晴空漫画：得意黑白字墨描边，底下一条细斜切墨槽里一段黄绿斜块往右扫 + 三枚小斜块轮流亮 + 英文小字「NOW LOADING」（类 _LoadFx）；字从无到有时进度条从中间拉开
func set_loading(text: String) -> void:
	var fresh := _loading.text == "" and text != ""
	_loading.text = text
	_load_fx.call("set_on", text != "", fresh)


## 一张页底：网格 + 左边斜切蓝块 + 水印 + 右上英文
func _page_bg(watermark: String, code: String, wk := 0.36) -> VKBg:
	var vs := get_viewport().get_visible_rect().size
	var bg := VKBg.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.block = Rect2(Vector2(-40.0, vs.y * 0.16), Vector2(vs.x * wk, vs.y * 0.7))
	bg.watermark = watermark
	bg.code = code
	return bg


## 左上角「返回」（白底斜切 + 返回图标）
func _back_btn(parent: Control) -> Button:
	var back := VKButton.make("返回", 170.0, 62.0, "white", 24)
	back.set("icon_name", "back")
	back.position = Vector2(34.0, 30.0)
	back.pressed.connect(close)
	parent.add_child(back)
	VKFx.slide_in(back, Vector2(-60.0, 0.0), 0.05)
	return back


func open() -> void:
	if _menu != null:
		return
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_menu = Control.new()
	_menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_menu)
	move_child(_menu, 0)
	_menu.add_child(_page_bg("GATE", "XIUXIAN // GATE SELECT", 0.24))
	var head := _Head.new()
	head.title = "择境"
	head.en = "SELECT STAGE // %02d" % LEVELS.size()
	head.sub = "踏入传送门，择一方天地"
	head.position = Vector2(230.0, 34.0)
	_menu.add_child(head)
	_back_btn(_menu)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.offset_top = 70.0
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu.add_child(center)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 40)
	center.add_child(row)
	_first = null
	var cards: Array = []
	for i in LEVELS.size():
		if bool(LEVELS[i].get("hard", false)):
			continue        # 新图走主城门 2 / 3（open_level）
		var b := _card(LEVELS[i], i)
		row.add_child(b)
		b.pressed.connect(pick.bind(i))
		cards.append(b)
		if _first == null:
			_first = b
	VKFx.cascade(cards, 0.06, 0.12, 0.7)
	if _first != null:
		_first.grab_focus()


func close() -> void:
	if _menu == null:
		return
	if net != null:
		net.stop_discovery()
	if is_instance_valid(_abode):
		_abode.queue_free()
	_size_btns.clear()
	_hero_btns.clear()
	_menu.queue_free()
	_menu = null
	get_tree().paused = false
	closed.emit()


## 主城门 2 / 3：直接打开 id 那张图的入境页（不经过卡片页）。境界不到门槛就不开（主城门口、main._on_hub_gate 已经挡过，这里兜底）
func open_level(id: String) -> void:
	var idx := -1
	for i in LEVELS.size():
		if String(LEVELS[i]["id"]) == id:
			idx = i
	if idx < 0:
		open()
		return
	if realm_lock(idx) != "":
		return
	open()
	pick(idx)


## 第 i 张图的境界门槛：够了返回 ""，不够返回提示（存档境界，和主城门口同一个口径）
func realm_lock(i: int) -> String:
	var need := int(LEVELS[clampi(i, 0, LEVELS.size() - 1)].get("min_realm", 0))
	var r := Profile.realm()
	if r >= need:
		return ""
	return "%s凶险 · %s期方可入内（你现在是%s期）" % [str(LEVELS[i]["title"]), str(Realm.LIST[need]["name"]),
			str(Realm.LIST[clampi(r, 0, Realm.LIST.size() - 1)]["name"])]


## 推荐境界（画框右上那枚签）
func _rec(i: int) -> String:
	var need := int(LEVELS[clampi(i, 0, LEVELS.size() - 1)].get("min_realm", 0))
	return "炼气起 · 全境界" if need <= 0 else "推荐 %s期+" % str(Realm.LIST[need]["name"])


## 入境页那一行「这次带什么」：出战英雄 + 洞府里带的法宝 / 丹符（abode_ui.summary）
func _summary() -> String:
	# 2026-12-03 不再选英雄：写手里那把武器（局内一颗「换」切）
	var nm := HeroDefs.weapon_name(Profile.weapon())
	var s := Abode.summary()
	return "兵器 %s　%s" % [nm, s]


## 开始前的入场检查，返回原因；空 = 能进：一局没结束不能再进（Profile.in_raid）、新图要元婴
func _entry_err() -> String:
	if Profile.in_raid():
		return Profile.RAID_LOCK
	return realm_lock(_lv)


## 点了关卡卡片：换成「入境」一页（选组队人数 → 开始匹配）。quick = 直接单机进入（自检脚本用；境界不够照样挡）
func pick(i: int, quick := false) -> void:
	if _menu == null:
		return
	_lv = i
	if quick or net == null:
		if realm_lock(i) != "":
			push_warning("[select] " + realm_lock(i))
			return
		mode = "solo"
		_go()
		return
	_show_modes()


func _go() -> void:
	var id: String = LEVELS[_lv]["id"]
	if net != null and mode != "match":
		net.stop_discovery()
	if is_instance_valid(_abode):
		_abode.queue_free()
	_menu.queue_free()
	_menu = null
	_size_btns.clear()
	_hero_btns.clear()
	get_tree().paused = false
	picked.emit(id)


func _btn(text: String, w := 420.0, kind := "white", h := 60.0, fs := 24) -> Button:
	return VKButton.make(text, w, h, kind, fs)


func _set_size(n: int) -> void:
	team_size = n
	for i in _size_btns.size():
		var on: bool = int([1, 2, 4][i]) == n
		_size_btns[i].button_pressed = on
		_size_btns[i].set("selected", on)
		_size_btns[i].queue_redraw()


## 一行小节名：黑底斜签（「组队」「英雄」）
func _section(text: String) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var f := VK.title()
	c.custom_minimum_size = Vector2(VK.text_w(f, text, 22) + 70.0, 44.0)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.draw.connect(func() -> void: VK.head_tab(c, Vector2(0.0, 0.0), text, 22, 44.0))
	return c


## 入境页：选组队人数（独行 / 双人 / 四人）→「开始匹配」。
## 匹配由 main.gd 接手：局域网里有房间就进去、和同样人数还有空位的队伍拼到一起；没有房间就自己开一间等别人进来；
## 队伍里缺的人先由 AI 道友补上，之后有真人进队再把 AI 换下来。
func _show_modes() -> void:
	for c in _menu.get_children():
		c.queue_free()
	net.start_discovery()
	var lv: Dictionary = LEVELS[_lv]
	_menu.add_child(_page_bg(str(lv["id"]).to_upper(), "XIUXIAN // ENTRY %02d" % (_lv + 1)))
	_back_btn(_menu)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", VK.sbox({"fill": VK.PAPER, "cut": 34.0, "shadow": Color(VK.INK, 0.16), "shadow_off": Vector2(8, 10),
			"stripe": VK.BLUE, "stripe_w": 8.0, "stripe2": VK.PINK, "margin_h": 36.0, "margin_v": 26.0}))
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_menu.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 16)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(col)
	# 顶上一条画框：关卡名大字 + 「入境」题签 + 推荐境界
	var thumb := _Thumb.new()
	thumb.lv = lv
	thumb.idx = _lv
	thumb.big = true
	thumb.rec = _rec(_lv)
	thumb.lock = realm_lock(_lv)
	thumb.custom_minimum_size = Vector2(820.0, 176.0)
	col.add_child(thumb)
	var r2 := HBoxContainer.new()
	r2.add_theme_constant_override("separation", 16)
	r2.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(r2)
	r2.add_child(_section("组队"))
	_size_btns.clear()
	for n: int in [1, 2, 4]:
		var b := _btn(["独行", "双人队", "四人队"][[1, 2, 4].find(n)], 176.0, "white", 66.0, 26)
		b.toggle_mode = true
		b.pressed.connect(_set_size.bind(n))
		r2.add_child(b)
		_size_btns.append(b)
	_set_size(team_size)
	_hero_row(col)      # 英雄到处都用（2026-11-25 起每张图的入境页都有这一排）
	# 备战（2026-11-20）：这次带什么进去 + 去洞府整理
	var prep := HBoxContainer.new()
	prep.add_theme_constant_override("separation", 16)
	prep.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(prep)
	prep.add_child(_section("携带"))
	_loadout_lab = _label(_summary(), 21, VK.INK)
	_loadout_lab.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	prep.add_child(_loadout_lab)
	var abode := _btn("备战", 190.0, "blue", 62.0, 24)
	abode.set("icon_name", "prep")
	abode.pressed.connect(open_abode)
	prep.add_child(abode)
	var go := _btn("开始匹配", 540.0, "pink", 84.0, 36)
	go.set("arrow", true)
	go.set("shine", true)
	go.set("sub", "ENTER STAGE")
	go.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(go)
	var tip := _label("自动匹配同队道友，人不够由 AI 道友补位；队友之间互不伤害。\n佩戴的法宝和背包陨落即失，储物戒里的保得住；20 分钟内找到亮着的阵撤离。", 20, VK.SOFT)
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(tip)
	if bool(lv.get("hard", false)):
		tip.text += "\n元婴及以上方可入境；妖兽更凶，掉落更好。"
	go.pressed.connect(func() -> void:
		var err := _entry_err()
		if err != "":
			tip.text = err
			tip.add_theme_color_override("font_color", VK.PINK)
			VKFx.pop(tip, 1.08)
			return
		mode = "match"
		_go())
	# 进场：整张卡从下面弹上来，里面一行行依次冒出来
	VKFx.cascade(col.get_children(), 0.05, 0.08, 0.8)
	panel.modulate.a = 0.0
	VKFx.tween(panel).tween_property(panel, "modulate:a", 1.0, 0.12)


## 入境页上一排英雄按钮（2026-11-24 F_ui 起；2026-11-25 主干解耦：读写 raid_profile，全部免费、每张图都有），点一下就换（存档 + 主城里的主角当场换）。
## 新号（一局都没进过）上面多一行粉字提示先挑英雄
func _hero_row(col: VBoxContainer) -> void:
	_hero_btns.clear()
	var ids: Array = Profile.hero_ids()
	if ids.size() < 2:
		return
	if int(Profile.stats().get("raids", 0)) == 0:
		var first := _label("第一次入境：先挑一位英雄（右上角「英雄」能看每一招）", 21, VK.PINK)
		first.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(first)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(row)
	row.add_child(_section("英雄"))
	for id: Variant in ids:
		var d: Dictionary = HeroDefs.def_of(str(id))
		var nm := str(d.get("name", id))
		var tt := str(d.get("title", ""))
		var b := _btn(nm + ("·" + tt if tt != "" else ""), 210.0, "white", 64.0, 24)
		b.toggle_mode = true
		b.pressed.connect(_pick_hero.bind(str(id)))
		row.add_child(b)
		_hero_btns.append([str(id), b])
	_sync_hero_btns()


func _sync_hero_btns() -> void:
	var cur := Profile.hero()
	for e: Array in _hero_btns:
		if is_instance_valid(e[1]):
			var on := str(e[0]) == cur
			(e[1] as Button).set_pressed_no_signal(on)
			(e[1] as Button).set("selected", on)
			(e[1] as Button).queue_redraw()


func _pick_hero(id: String) -> void:
	var err := Profile.set_hero(id)
	if err == "":
		# 主城里（还没进图）主角当场换，和「英雄」界面一样
		var m := get_parent()
		if m != null and m.get("level") == null:
			var p: Variant = m.get("player")
			if p != null and is_instance_valid(p) and (p as Object).has_method("set_hero"):
				p.call("set_hero", id)
	_sync_hero_btns()
	if is_instance_valid(_loadout_lab):
		_loadout_lab.text = _summary()


func _unhandled_input(e: InputEvent) -> void:
	if _menu == null or is_instance_valid(_abode):
		return
	if e.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


## 开新的全屏元界面（meta_ui.gd，备战 / 坊市 / 境界）还是老的洞府三页（abode_ui.gd）：
## 命令行带 --old-abode（或老洞府自己的自检 --abode-test / --abode-open-test）时开老的
func _use_meta() -> bool:
	if not ResourceLoader.exists(EX_META):
		return false
	for a: String in OS.get_cmdline_user_args():
		if a == "--old-abode" or a.begins_with("--abode-test") or a.begins_with("--abode-open-test"):
			return false
	return true


## 洞府：主城右上角「备战」/ 仓库 / 商店 / 入境页的「备战」都走这里。2026-11-25 主干解耦：默认开修仙版的 meta_ui.gd
## （接口 closed / _set_tab / _tab / _close，和 abode_ui.gd 一样），关掉后刷新入境页「这次带什么」那一行
func open_abode() -> void:
	if is_instance_valid(_abode):
		return
	_abode = (load(EX_META) as GDScript).new() if _use_meta() else Abode.new()
	_abode.set("font", font)
	add_child(_abode)
	_abode.closed.connect(func() -> void:
		_sync_hero_btns()
		if is_instance_valid(_loadout_lab):
			_loadout_lab.text = _summary())


## 关卡卡片：白卡（右上切角、硬投影），上半一块斜切蓝色画框（_Thumb），下面粉色标签行和说明。
## 悬停 / 键盘选中：墨色粗描边 + 粉色错位投影（样式盒），弹一下
func _card(lv: Dictionary, i := 0) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(CARD_W, 452.0)
	b.focus_mode = Control.FOCUS_ALL
	var normal := VK.sbox({"fill": VK.PAPER, "cut": 30.0, "shadow": Color(VK.INK, 0.16), "shadow_off": Vector2(7, 9)})
	var hot := VK.sbox({"fill": VK.PAPER, "cut": 30.0, "line": VK.INK, "line_w": 4.0, "shadow": VK.PINK, "shadow_off": Vector2(11, 13)})
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hot)
	b.add_theme_stylebox_override("focus", hot)
	b.add_theme_stylebox_override("pressed", hot)
	b.add_theme_stylebox_override("hover_pressed", hot)
	var pop := func() -> void:
		b.pivot_offset = b.size * 0.5
		VKFx.tween(b).tween_property(b, "scale", Vector2(1.035, 1.035), 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var unpop := func() -> void:
		if not b.has_focus() and not b.is_hovered():
			VKFx.tween(b).tween_property(b, "scale", Vector2.ONE, 0.12)
	b.mouse_entered.connect(pop)
	b.focus_entered.connect(pop)
	b.mouse_exited.connect(unpop)
	b.focus_exited.connect(unpop)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 22.0
	box.offset_right = -22.0
	box.offset_top = 22.0
	box.offset_bottom = -24.0
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 10)
	b.add_child(box)
	var thumb := _Thumb.new()
	thumb.lv = lv
	thumb.idx = i
	thumb.rec = _rec(i)
	thumb.lock = realm_lock(i)
	thumb.custom_minimum_size = Vector2(0.0, 214.0)
	box.add_child(thumb)
	var gap := Control.new()        # 题签压在画框下沿，下面空一点
	gap.custom_minimum_size = Vector2(0.0, 14.0)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(gap)
	var tag := _label(String(lv["tag"]), 21, VK.PINK)
	tag.add_theme_font_override("font", VK.title())
	box.add_child(tag)
	var d := _label(String(lv["desc"]), 20, VK.SOFT)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(d)
	# 卡片的高度跟着内容走：说明文字折几行、字体行高多少，网页 / 手机和桌面不一样，写死会顶出卡面。
	# 直接拿字体量（自动换行的 Label 在排版之前报的最小高度不可信）。
	var df: Font = VK.body()
	var text_w := b.custom_minimum_size.x - 44.0
	var dh := df.get_multiline_string_size(String(lv["desc"]), HORIZONTAL_ALIGNMENT_LEFT, text_w, 20).y
	dh += 3.0 * ceilf(dh / maxf(df.get_height(20), 1.0))      # Label 每行另加的行距
	var need := 22.0 + 214.0 + 14.0 + VK.title().get_height(21) + dh + 10.0 * 3.0 + 24.0 + 6.0
	b.custom_minimum_size.y = maxf(b.custom_minimum_size.y, ceilf(need))
	return b


func _label(text: String, size: int, c: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", VK.body())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	return l


## 载入字底下的细进度：载入是一步步 await 的、不知道真实进度，所以是一段黄绿斜块在墨槽里匀速扫（不闪、不铺满屏）
## 按真实时间走（不吃慢动作）；槽宽跟着字宽平滑变（Warm 逐步改字的时候不跳）；字从无到有时槽从中间拉开
class _LoadFx:
	extends Control
	const VK := preload("res://scripts/vivid/vk.gd")
	const OKit := preload("res://scripts/vivid/overlay_kit.gd")
	const H := 8.0          # 槽高
	const SK := 1.0         # 两头斜切（= 槽高）
	var label: Label
	var _t := 0.0
	var _in := 0.0
	var _w := 0.0
	var _on := false
	var _last_us := 0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		process_mode = Node.PROCESS_MODE_ALWAYS
		visible = false
		set_process(false)

	func set_on(on: bool, fresh: bool) -> void:
		_on = on
		if fresh:
			_in = 0.0
			_w = _target_w()
		_last_us = Time.get_ticks_usec()
		visible = on
		set_process(on)
		queue_redraw()

	func _target_w() -> float:
		if not is_instance_valid(label):
			return 360.0
		return maxf(VK.text_w(VK.title(), label.text, 36) + 60.0, 360.0)

	func _process(_dt: float) -> void:
		var us := Time.get_ticks_usec()
		var dt := clampf(float(us - _last_us) * 1e-6, 0.0, 0.05)
		_last_us = us
		_t += dt
		_in = minf(_in + dt / 0.32, 1.0)
		_w = lerpf(_w, _target_w(), 1.0 - exp(-dt * 9.0))
		queue_redraw()

	func _draw() -> void:
		if not _on or not is_instance_valid(label) or label.text == "":
			return
		var lr := label.get_rect()
		var w := _w * OKit.out_cubic(_in)
		if w < H * SK * 2.0 + 4.0:
			return
		var cx := lr.get_center().x
		var y := lr.end.y + 12.0
		var tr := Rect2(Vector2(cx - w * 0.5, y), Vector2(w, H))
		var pts := VK.para(tr, SK)
		VK.fill(self, VK.shift(pts, Vector2(3.0, 3.0)), Color(VK.INK, 0.45))
		VK.fill(self, pts, Color(VK.INK, 0.75))
		VK.fill(self, pts, Color(1, 1, 1, 0.09))      # 黑场上也看得出槽
		# 一段黄绿斜块匀速往右扫（到头从左边重新进来），被墨槽裁掉；前面跟一小截淡的
		var seg := maxf(w * 0.24, 40.0)
		var x := fmod(_t * 0.8, 1.0) * (w + seg * 1.6) - seg * 1.6
		VK.fill_clip(self, VK.para(Rect2(Vector2(tr.position.x + x, y), Vector2(seg, H)), SK), pts, VK.LIME)
		VK.fill_clip(self, VK.para(Rect2(Vector2(tr.position.x + x + seg + 6.0, y), Vector2(seg * 0.22, H)), SK), pts, Color(VK.LIME, 0.45))
		if _in < 0.6:
			return
		var a := clampf((_in - 0.6) / 0.4, 0.0, 1.0)
		# 左下三枚小斜块轮流亮（一次只换一枚的颜色，不闪）、右下英文小字
		var on_i := int(floorf(_t * 3.0)) % 3
		for i in 3:
			var r := Rect2(Vector2(tr.position.x + 4.0 + float(i) * 15.0, y + 17.0), Vector2(11.0, 7.0))
			VK.fill(self, VK.para(r, 0.6), Color(VK.LIME, a) if i == on_i else Color(1, 1, 1, 0.3 * a))
		VK.text(self, VK.title(), "NOW LOADING", tr.end.x - 4.0, y + 21.0, 14, Color(1, 1, 1, 0.72 * a), 2, 4, Color(VK.INK, 0.8 * a))


## 页面左上的题签：黑底斜角「择境」+ 英文小字 + 一行副题；出来时题签从左边拉出来
class _Head:
	extends Control
	const VK := preload("res://scripts/vivid/vk.gd")
	const OKit := preload("res://scripts/vivid/overlay_kit.gd")
	var title := ""
	var en := ""
	var sub := ""
	var _t := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _process(dt: float) -> void:
		_t += dt
		queue_redraw()
		if _t > 0.6:
			set_process(false)

	func _draw() -> void:
		var e := OKit.out_cubic(clampf(_t / 0.32, 0.0, 1.0))
		var tw := VK.head_tab(self, Vector2(-40.0 * (1.0 - e), 0.0), title, 34, 60.0)
		VK.text(self, VK.title(), en, tw + 6.0, 30.0, 16, Color(VK.MUTE, e))
		if sub != "":
			VK.text(self, VK.body(), sub, 6.0, 86.0, 21, Color(VK.SOFT, clampf((_t - 0.15) / 0.2, 0.0, 1.0)))


## 关卡画框：斜切蓝块里铺关卡画（没有画就画天色 → 地色渐变 + 几道山脊），压一层蓝、斜纹、网点；
## 左下黑底题签写关卡名（big = 入境页顶上那条：名字写成白色大字）、右上黄绿签写推荐境界；境界不够 = 压暗 + 锁 + 提示
class _Thumb:
	extends Control
	const VK := preload("res://scripts/vivid/vk.gd")
	const OKit := preload("res://scripts/vivid/overlay_kit.gd")
	const VKIcons := preload("res://scripts/vivid/vk_icons.gd")
	const UiStyle := preload("res://scripts/vivid/vk_style.gd")
	var lv: Dictionary = {}
	var idx := 0
	var big := false
	var rec := ""
	var lock := ""
	var _art: Texture2D

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var a := str(lv.get("art", ""))
		_art = UiStyle.tex(a) if a != "" else null
		resized.connect(queue_redraw)

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if r.size.x < 10.0:
			return
		var pts := VK.para(r, 0.12)
		VK.fill(self, VK.shift(pts, Vector2(6.0, 7.0)), VK.BLUE_D)
		var sky: Color = lv.get("sky", Color(0.5, 0.6, 0.9))
		var land: Color = lv.get("land", Color(0.2, 0.4, 0.3))
		if _art != null:
			OKit.photo(self, _art, pts)
		else:
			VK.fill_vgrad(self, pts, sky, sky.lerp(Color(0.9, 0.92, 0.95), 0.5))
			for k in 3:
				var hp := PackedVector2Array()
				var base := r.size.y * (0.5 + 0.13 * float(k))
				var amp := r.size.y * (0.13 - 0.03 * float(k))
				for i in 33:
					var x := r.size.x * float(i) / 32.0
					hp.append(Vector2(x, base - amp * (0.6 * sin(x * 0.021 + float(k) * 1.7) + 0.4 * sin(x * 0.057 + float(k) * 0.6))))
				hp.append(Vector2(r.size.x, r.size.y))
				hp.append(Vector2(0.0, r.size.y))
				VK.fill_clip(self, hp, pts, land.darkened(0.25 - 0.1 * float(k)).lerp(Color(0.62, 0.7, 0.78), 0.45 - 0.2 * float(k)))
		# 压蓝：左深右浅（字压在左边），斜纹 + 右下网点
		VK.fill_hgrad(self, pts, Color(VK.BLUE, 0.62), Color(VK.BLUE, 0.08))
		OKit.stripes(self, pts, r, 24.0, 0.0, Color(1, 1, 1, 0.08), 2.0)
		VK.halftone(self, Rect2(r.position + Vector2(r.size.x * 0.6, r.size.y * 0.45), Vector2(r.size.x * 0.38, r.size.y * 0.55)), 12.0, Color(1, 1, 1, 0.16))
		var en := "STAGE // %02d  %s" % [idx + 1, str(lv.get("id", "")).to_upper()]
		if not big:
			VK.text(self, VK.title(), en, 22.0 + r.size.y * 0.12, 22.0, 15, Color(1, 1, 1, 0.8))
		# 右上推荐境界签
		if rec != "":
			var tf := VK.title()
			var tw := VK.text_w(tf, rec, 18) + 34.0
			VK.tag(self, Vector2(r.end.x - tw - 14.0, 12.0), rec, VK.LIME, VK.INK, 18, 32.0)
		if lock != "":
			VK.fill(self, pts, Color(VK.INK, 0.6))
			var c := r.get_center()
			VKIcons.draw(self, "lock", Rect2(c - Vector2(30.0, 50.0), Vector2(60.0, 60.0)), VK.WHITE, VK.PINK)
			var need := int(lv.get("min_realm", 0))
			VK.text(self, VK.body(), "%s期方可入内" % str(Realm.LIST[need]["name"]), c.x, c.y + 34.0, 22, VK.WHITE, 1, 5, VK.INK)
		# 关卡名
		var title := str(lv.get("title", ""))
		if big:
			var hw := VK.head_tab(self, Vector2(26.0 + r.size.y * 0.12, 18.0), "入境", 22, 40.0)
			VK.text(self, VK.title(), en, 26.0 + r.size.y * 0.12 + hw + 6.0, 38.0, 15, Color(1, 1, 1, 0.85))
			VK.text(self, VK.title(), title, 34.0, r.size.y * 0.64, 68, VK.WHITE, 0, 12, VK.INK)
		else:
			VK.head_tab(self, Vector2(14.0, r.size.y - 30.0), title, 34, 58.0)
