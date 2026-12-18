extends Control
## 「备战」页（挂在 meta_ui.gd 的壳里）。2026-11-24 用户定的：原来的「备战」和「仓库」合成一个入口 ——
## 「左侧是玩家形象，周围是装备的武器，右侧就是仓库」（给的参考是：左边人物 + 装备格，中间物品格子，右边选中那件的说明）。
## 同一天第二轮（用户看过第一版）：「现在有太多废话文字了，备战标题可以不要，穿在身上的...不掉落，这些提示词也不用」
## 「备战的界面我不希望能跳到换角色的入口」「角色下面不用说明打怪，打人的伤害值，我希望是一个战力值在这里，玩家穿脱装备这里的数值实时更新，让玩家看的更爽」。
## 2026-11-25 主干解耦：数据全走 raid_profile.gd（老洞府 abode_ui.gd 那套）。
## 2026-12-08 全游戏界面换「晴空漫画」风格（规范 _tasks/vivid/STYLE.md），亮底白卡、重新排版：
##   左：壳在亮色网格底上铺一大块斜切皇家蓝（shell.set_backdrop，水印「LOADOUT」），出战的英雄（3D 小像）压在上面；
##       左列 3 格 = 佩戴法宝（陨落即失），下面一枚圆形「本命」印槽；右列 4 格 = 随身符箓（2026-12-10 破境丹删了），顺着蓝块的斜边一格格往左错（跟着斜切走）；
##       格子是白卡切角，空格 = 虚线 + 淡字（法宝 / 符箓）；人物脚下：境界 · 第几层（白字墨边）+ 斜切修为条 + 墨底「战力」大卡（黄绿大号斜体数字），
##       佩戴 / 取下法宝时数字滚动、弹一下、旁边一枚「+N / -N」带箭头往上飘，人身后一圈圈环扩散。局内（洞府锁着）时左上角一枚粉色斜签，平时不写（2026-12-10 没有瓶颈了）
##   中：「仓库 15/60」「储物戒 0/1」两个大字页签（粉色下划线滑动）+ 一排筛选斜签（全部 / 法宝 / 异植 / 能晶 / 符箓 / 传承）+ 淡彩品阶卡网格（仓库里一样的东西叠成一格）；
##       仓库底下「领取散修行囊」（穷到没法宝时才有），储物戒底下「扩到 N 格」
##   右：白卡详情栏 —— 蓝色斜块托着大图标、黑底斜角题签写名字、品阶 / 种类实心斜签、属性行、佩戴 / 取下后战力变多少、得意黑大号「VALUE」价值，最底下的按钮：
##       （大图的高度按剩下的地方定：内容少大图就大、地方还宽裕就在属性前加一枚「属性 //」小标题，矮屏塞不下时说明少一行、价值换成一行小字 —— _fit_detail）
##       粉色主按钮（佩戴 / 随身带上 / 吃下 / 养成）、蓝色（取下 / 放回仓库 / 取回仓库）、白色次按钮（收进储物戒 / 卖出 / 卖出这一摞）
## 一进来 / 换一边 / 做完一件事都自动选中一件（右边不会空着）；一件都没有时右边那块收起来。
## 点空的法宝格 = 筛出法宝、点空的随身格 = 筛出符箓。穿戴 / 挪动时图标飞过去、到了冒漫画放射线、人亮个相。
## 2026-11-30 上古传承（用户：「玩家获取的传承，应该在背包内可见，有个槽位方便玩家装卸」「传承是消耗的，用了一次后，会永久获得传承的能力，
## 用了新的传承后，会替代之前的传承技能，养成新的传承」）：
##   左：法宝列下面一枚圆形「本命」印槽 = 现在的本命传承（图标 + Lv）；空着写淡淡的「传承」，点了筛出传承。
##   中：筛选多一个「传承」（只在仓库；储物戒里没有传承，那颗按钮灰着）：手里有灵丹的（cnt > 0）每枚一格（×N），本命那枚哪怕 0 份也在（标「本命」）；
##       「全部」里也列，排在普通物品后面（不占仓库格）。
##   右：传承的品阶 / 类型 / 灵丹份数、熟练 Lv + 进度条、E Z Q R 四招（没解锁的灰着写「Lv N」，觉醒的标「觉」）；
##       不是本命 →「吃下」（InheritStore.bind：花一份、替换旧本命前先确认，文案同图鉴）；是本命 →「养成」（开传承界面的养成页）。
##       没有「卸下」：吃下去就是永久的能力，槽位只会被新吃的那枚替换。历练中整排灰掉（LOCK_EQUIP）。
## 自检用的接口：goto / set_filter / select / select_inh / press_action / action_texts / detail_name / power_shown / list_key / foot_text / press_foot /
## inh_slot_id / inh_grid_ids；节点 _detail / _pw_num / _rl / _entry / _doll / _tiles / _filter 照旧。按钮字（佩戴 / 取下 / 卖出…）别改。故意不写 class_name。
## 2026-12-10 装备系统（参考原神圣遗物，scripts/gear/）：左列 5 格 = 徽章 / 手套 / 腕表 / 核心 / 护目镜（格子按部位固定，"gear:<部位序号>"），
##   本命印槽挪到右列随身格下面；详情栏写品质 / 部位 / 套装 / 装备等级、主词条、副词条、套装 2 / 4 件；按钮：鉴定 / 佩戴 / 强化（一键吃材料到下一个
##   副词条成长点）/ 上锁；仓库底下的那颗：没装备时领新手补给，有未鉴定的时「一键鉴定」。

const MetaKit := preload("res://scripts/vivid/vk_meta.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const VKFx := preload("res://scripts/vivid/vk_fx.gd")
const VKButton := preload("res://scripts/vivid/vk_button.gd")
const VKIcons := preload("res://scripts/vivid/vk_icons.gd")
const SlimBar := preload("res://scripts/vivid/slim_bar.gd")      # 2026-12-17 全游戏进度条统一成圆润描边细条（老的斜切 vk_bar 删了）
const PK := preload("res://scripts/vivid/meta_pages_kit.gd")
const HeroDoll := preload("res://scripts/ex/hero_doll.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const GearUI := preload("res://scripts/net_v2/gear_ui.gd")
const Items := preload("res://scripts/raid_items.gd")
const Prog := preload("res://scripts/progression.gd")
const Abode := preload("res://scripts/abode_ui.gd")
const UiStyle := preload("res://scripts/ui_style.gd")
const NumFmt := preload("res://scripts/num_fmt.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")
const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const INHERIT_UI := "res://scripts/inherit/inherit_ui.gd"
const Gear := preload("res://scripts/gear/gear.gd")

const BAR_H := 96.0
const MARGIN := 28.0
const SLOT := Vector2(98.0, 98.0)
const GAP := 10.0
const COLS := 5
const POWER_H := 156.0
const FILTERS := [["all", "全部"], ["gear", "装备"], ["herb", "异植"], ["mat", "能晶"], ["tool", "符箓"], ["inh", "传承"]]
const FILTER_SEP := 6.0
const FILTER_H := 58.0
const TABS_H := 66.0
const SEAL := 98.0               # 本命传承印槽的直径（和法宝格一样宽，摆在法宝列下面）
const SKEW_BG := 0.12            # 壳的蓝块（vk_bg.gd）右边斜边的斜率：右列格子顺着它往左错
## 穿戴时人摆的姿势（combat_poses.gd 的 SEQ；没有的英雄只亮石台）
const WEAR_POSE := {"canghong": ["ck_iai"], "yujian": ["f_point"]}
const FX_ICON := {"atk": "sword", "guard": "shield", "seek": "eye", "vital": "heart"}

var shell: Control               # meta_ui.gd
var start := ""                  # 一进来翻到哪（"ring" = 储物戒，别的 = 仓库）

var _list := "stash"             # 中间显示哪一边：stash / ring
var _filter := "all"
var _sel := {}                   # {src: stash / ring / gear / carry, i, key（仓库里那一叠的叠放键）}
var _us := Vector2(1600, 900)
var _power := -1                 # 现在显示的战力（-1 = 还没算过）
var _power_n := 0

var _doll: HeroDoll
var _doll_c := Vector2.ZERO      # 人的中心（页坐标；环从这里扩散）
var _slots := {}                 # "gear:0" / "carry:2" → Tile
var _slot_box: Control
var _seal: InhSeal               # 本命传承印槽
var _inh_tiles := {}             # 格子里的传承：id → InhTile
var _inh_ui: Control             # 从「养成」开出来的传承界面（盖在壳上面）
var _pw_box: Control             # 境界 + 修为条 + 战力卡
var _pw_num: Label
var _pw_delta: Label
var _rl: Label                   # 「元婴期 · 第 2 层」
var _xb: Control                 # 修为条（slim_bar）
var _xb_k := 0.0
var _xb_cap := false
var _entry: Label
var _mid: Control
var _tab_bag: Button             # 「仓库」（变量名照旧：飞图标都认它）
var _tab_stash: Button           # 「储物戒」
var _filter_row: HBoxContainer
var _filter_btns := {}
var _scroll: ScrollContainer
var _grid: GridContainer
var _grow: Button
var _tiles: Array = []           # 现在格子里的 [下标, Tile]
var _tile := Vector2(112.0, 128.0)
var _detail: PanelContainer
var _d_box: VBoxContainer
var _acts: HFlowContainer
var _hero: Control
var _dw := 420.0
var _det_h := 0.0                # 详情栏该多高（layout 定；内容撑大了 PanelContainer 自己会长，别拿它的 size 算）
var _fit_anchor: Control         # 详情栏小标题插在它后面
var _fit_head := ["", ""]        # 小标题 [中文, 英文]；空 = 不加
var _head_node: Control
var _desc_lab: Label             # 物品说明（塞不下时少显示一行）
var _price_node: Control         # 价值（得意黑大数字；塞不下时换成一行小字）
var _price_line := ""
var _blk := Rect2()              # 壳的蓝块（页坐标）


# 旧页只读本人确认档。页面退场时由适配器解绑，不在客户端提前结算。
var _remote: GearUI


func _ready() -> void:
	_remote = GearUI.new(self, shell)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if start == "ring":
		_list = "ring"
	_build_left()
	_build_mid()
	_build_detail()
	refresh()


# ====================================================================
# 搭
# ====================================================================

func _build_left() -> void:
	_doll = HeroDoll.new()
	_doll.hero_id = Profile.hero()
	add_child(_doll)
	_slot_box = Control.new()
	_slot_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slot_box.draw.connect(_draw_slot_heads)
	add_child(_slot_box)
	_seal = InhSeal.new()
	_seal.size = Vector2(SEAL, SEAL)
	_seal.custom_minimum_size = Vector2(SEAL, SEAL)
	_seal.pressed.connect(_on_seal)
	_slot_box.add_child(_seal)
	# 境界 + 修为条 + 战力卡（墨底斜卡 + 闪电 + 黄绿大号斜体数字），卡是 _pw_box 自己画的
	_pw_box = Control.new()
	_pw_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pw_box.draw.connect(_draw_power_card)
	add_child(_pw_box)
	_rl = VK.outlined(VK.label("", 27, VK.WHITE, true), 7, VK.INK)
	_rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_pw_box.add_child(_rl)
	var bar := SlimBar.new()
	bar.col = Color("7fb80e")
	bar.col2 = Color("c4e335")
	bar.tips = false
	_xb = bar
	_pw_box.add_child(_xb)
	_pw_num = VK.label("", 58, VK.LIME, true)
	_pw_num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_pw_box.add_child(_pw_num)
	_pw_delta = VK.outlined(VK.label("", 30, VK.TEAL, true), 6, VK.INK)
	_pw_delta.modulate.a = 0.0
	var arrow := Control.new()
	arrow.name = "Arrow"
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrow.custom_minimum_size = Vector2(26, 26)
	arrow.size = Vector2(26, 26)
	arrow.position = Vector2(-30, 8)
	arrow.draw.connect(func() -> void:
		var up := _pw_delta.get_meta("up", true) as bool
		var c: Color = VK.TEAL if up else VK.RED
		arrow.draw_set_transform(Vector2(13, 13), 0.0 if up else PI, Vector2.ONE)
		VKIcons.draw(arrow, "up", Rect2(Vector2(-14, -14), Vector2(28, 28)), VK.INK, VK.INK)
		VKIcons.draw(arrow, "up", Rect2(Vector2(-11, -11), Vector2(22, 22)), c, c))
	_pw_delta.add_child(arrow)
	_pw_box.add_child(_pw_delta)
	# 局内锁着：左上角一枚粉色斜签（Label 自己的底框）
	_entry = VK.label("", 21, VK.WHITE, true)
	_entry.add_theme_stylebox_override("normal", VK.sbox({"fill": VK.PINK, "skew": VK.SKEW * 0.5, "shadow": VK.INK, "shadow_off": Vector2(4, 4), "margin_h": 16.0, "margin_v": 5.0}))
	_entry.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_entry.visible = false
	add_child(_entry)


func _build_mid() -> void:
	_mid = Control.new()
	_mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_mid)
	var tb := PK.LineTab.new()
	tb.text = "仓库"
	tb.en = "STASH"
	tb.custom_minimum_size = Vector2(236.0, TABS_H)
	tb.size = Vector2(236.0, TABS_H)
	tb.pressed.connect(goto.bind("stash"))
	_mid.add_child(tb)
	_tab_bag = tb
	var tr := PK.LineTab.new()
	tr.text = "储物戒"
	tr.en = "SPIRIT RING"
	tr.custom_minimum_size = Vector2(236.0, TABS_H)
	tr.size = Vector2(236.0, TABS_H)
	tr.pressed.connect(goto.bind("ring"))
	_mid.add_child(tr)
	_tab_stash = tr
	_filter_row = HBoxContainer.new()
	_filter_row.add_theme_constant_override("separation", int(FILTER_SEP))
	_mid.add_child(_filter_row)
	for f: Array in FILTERS:
		var b := MetaKit.tab(str(f[1]), 70.0, FILTER_H, 22)
		PK.tab_disabled_look(b)
		b.pressed.connect(set_filter.bind(str(f[0])))
		_filter_row.add_child(b)
		_filter_btns[str(f[0])] = b
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	PK.style_scroll(_scroll)
	_mid.add_child(_scroll)
	_grid = GridContainer.new()
	_grid.columns = COLS
	_grid.add_theme_constant_override("h_separation", int(GAP))
	_grid.add_theme_constant_override("v_separation", int(GAP))
	_scroll.add_child(_grid)
	_grow = VKButton.make("", 420.0, 62.0, "blue", 23)
	_grow.set("icon_name", "plus")
	_grow.pressed.connect(_do_foot)
	_mid.add_child(_grow)


func _build_detail() -> void:
	_detail = PanelContainer.new()
	_detail.add_theme_stylebox_override("panel", PK.card_box(22.0, 30.0))
	add_child(_detail)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	_detail.add_child(v)
	_d_box = VBoxContainer.new()
	_d_box.add_theme_constant_override("separation", 9)
	_d_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_d_box)
	_acts = HFlowContainer.new()
	_acts.add_theme_constant_override("h_separation", 12)
	_acts.add_theme_constant_override("v_separation", 10)
	v.add_child(_acts)


## 蓝块右边斜边在 y 处的 x（页坐标）
func _edge_x(y: float) -> float:
	if _blk.size.y <= 0.0:
		return _blk.end.x
	return _blk.end.x - _blk.size.y * SKEW_BG * clampf((y - _blk.position.y) / _blk.size.y, 0.0, 1.0)


## 壳告诉这一页画面多大（界面单位）：摆位置
func layout(us: Vector2) -> void:
	_us = us
	var top := BAR_H + 14.0
	var bottom := us.y - 20.0
	# 右：说明
	_dw = clampf(us.x * 0.25, 400.0, 440.0)
	var dx := us.x - MARGIN - _dw
	_detail.position = Vector2(dx, top)
	_det_h = bottom - top
	_detail.size = Vector2(_dw, _det_h)
	_fit_detail()
	# 中：格子（宽度在左右之间分：中间约 54%）
	var room := dx - 30.0 - MARGIN
	var mw := clampf(room * 0.54, 540.0, 660.0)
	var gw := mw - 16.0
	var tw := floorf((gw - float(COLS - 1) * GAP) / float(COLS))
	var nt := Vector2(tw, tw + 16.0)
	if not nt.is_equal_approx(_tile):
		_tile = nt
		for e: Array in _tiles:
			(e[1] as Control).custom_minimum_size = _tile
		for id: String in _inh_tiles:
			(_inh_tiles[id] as Control).custom_minimum_size = _tile
		for c in _grid.get_children():
			if c is Control and not c.is_queued_for_deletion():
				(c as Control).custom_minimum_size = _tile
	gw = _tile.x * float(COLS) + GAP * float(COLS - 1)
	var mx := dx - 30.0 - mw
	_mid.position = Vector2(mx, top - 6.0)
	_mid.size = Vector2(mw, bottom - top + 6.0)
	_tab_bag.position = Vector2(4.0, 0.0)
	_tab_stash.position = Vector2(4.0 + 236.0 + 18.0, 0.0)
	_filter_row.position = Vector2(0.0, TABS_H + 8.0)
	var fw := floorf((gw - FILTER_SEP * float(FILTERS.size() - 1)) / float(FILTERS.size()))      # 几颗正好排满格子那么宽
	for k: String in _filter_btns:
		(_filter_btns[k] as Control).custom_minimum_size = Vector2(fw, FILTER_H)
	_filter_row.size = Vector2(gw, FILTER_H)
	var foot := 78.0 if _grow.visible else 0.0
	var gy := TABS_H + 8.0 + FILTER_H + 14.0
	_scroll.position = Vector2(-4.0, gy)
	_scroll.size = Vector2(mw + 8.0, _mid.size.y - gy - foot)
	_grid.position = Vector2(4.0, 4.0)
	_grow.position = Vector2(0.0, _mid.size.y - 66.0)
	_grow.custom_minimum_size = Vector2(gw, 62.0)
	_grow.size = Vector2(gw, 62.0)
	# 左：壳的蓝块（从画面左缘铺到中间那列前面）
	_blk = Rect2(0.0, BAR_H + 10.0, mx - 34.0, us.y - (BAR_H + 10.0) - 10.0)
	if shell != null and is_instance_valid(shell) and shell.has_method("set_backdrop"):
		shell.call("set_backdrop", _blk, "LOADOUT", VK.BLUE)
	_slot_box.position = Vector2.ZERO
	_slot_box.size = us
	var lx := MARGIN
	var gtop := top + 40.0
	var carry_l := INF
	var carry_end := gtop
	# 2026-12-10 装备 5 格：格间距按战力卡上面剩下的高度定（4 ~ 14）
	var ggap := clampf((bottom - POWER_H - 14.0 - gtop - float(Profile.GEAR_SLOTS) * SLOT.y) / float(maxi(Profile.GEAR_SLOTS - 1, 1)), 4.0, 14.0)
	for k: String in _slots:
		var t := _slots[k] as Control
		var parts := k.split(":")
		var idx := int(parts[1])
		if parts[0] == "gear":
			t.position = Vector2(lx, gtop + float(idx) * (SLOT.y + ggap))
		else:
			# 右列顺着蓝块的斜边一格格往左错
			var y := gtop + float(idx) * (SLOT.y + 12.0)
			var x := _edge_x(y + SLOT.y) - 18.0 - SLOT.x
			t.position = Vector2(x, y)
			carry_l = minf(carry_l, x)
			carry_end = maxf(carry_end, y + SLOT.y)
	if carry_l == INF:
		carry_l = _edge_x(top) - 18.0 - SLOT.x
	# 本命传承印槽（圆的，和方格子一眼分得开）：2026-12-10 左列放满 5 件装备了，挪到右列随身格下面
	var sy := carry_end + 14.0
	_seal.position = Vector2(_edge_x(sy + SEAL) - 18.0 - SEAL, sy)
	# 人：两列之间，脚停在境界那行字上面
	var d0 := lx + SLOT.x + 8.0
	var d1 := carry_l - 8.0
	_doll.position = Vector2(d0, top - 14.0)
	_doll.size = Vector2(maxf(d1 - d0, 120.0), bottom - POWER_H + 10.0 - (top - 14.0))
	_doll_c = _doll.position + _doll.size * Vector2(0.5, 0.5)
	# 境界 + 战力：贴在蓝块底部，左对齐法宝列
	var pw := minf(_edge_x(bottom) - 22.0 - lx, 480.0)
	_pw_box.position = Vector2(lx, bottom - POWER_H)
	_pw_box.size = Vector2(pw, POWER_H)
	_pw_box.pivot_offset = _pw_box.size * 0.5
	_rl.position = Vector2(4.0, 0.0)
	_rl.size = Vector2(pw, _rl.get_minimum_size().y)
	var bw := minf(pw - 16.0, 360.0)
	_xb.position = Vector2(4.0, 40.0)
	_xb.size = Vector2(bw, 10.0)
	_pw_num.size = Vector2(pw - 150.0, _pw_num.get_minimum_size().y)
	_pw_num.position = Vector2(110.0, POWER_H - 46.0 - _pw_num.size.y * 0.5)
	_pw_num.pivot_offset = Vector2(_pw_num.size.x, _pw_num.size.y * 0.5)
	_pw_delta.size = _pw_delta.get_minimum_size()
	_entry.custom_minimum_size = Vector2(minf(_edge_x(top) - lx - 30.0, 520.0), 0.0)
	_entry.size = Vector2(_entry.custom_minimum_size.x, 0.0)
	_entry.position = Vector2(lx, top - 6.0)
	_slot_box.queue_redraw()
	_pw_box.queue_redraw()


## 左列 / 右列顶上的英文小字
func _draw_slot_heads() -> void:
	if _slots.is_empty():
		return
	var tf := VK.title()
	var g0 := _slots.get("gear:0") as Control
	if g0 != null and not _entry.visible:
		VK.text(_slot_box, tf, "GEAR ×%d" % Profile.GEAR_SLOTS, g0.position.x, g0.position.y - 16.0, 15, Color(1, 1, 1, 0.75))
	var c0 := _slots.get("carry:0") as Control
	if c0 != null and not _entry.visible:
		VK.text(_slot_box, tf, "CARRY ×%d" % Profile.CARRY_SLOTS, c0.position.x + c0.size.x, c0.position.y - 16.0, 15, Color(1, 1, 1, 0.75), 2)


## 战力卡：墨底斜卡 + 黄绿右下三角 + 闪电 + 「战力 / COMBAT POWER」，数字是 _pw_num
func _draw_power_card() -> void:
	var s := _pw_box.size
	var r := Rect2(Vector2(0.0, 66.0), Vector2(s.x, s.y - 70.0))
	var pts := VK.para(r, VK.SKEW * 0.45)
	VK.fill(_pw_box, VK.shift(pts, Vector2(6, 6)), VK.BLUE_D)
	VK.fill(_pw_box, pts, VK.INK)
	var br := r.end - Vector2(r.size.y * VK.SKEW * 0.45, 0.0)
	VK.fill(_pw_box, PackedVector2Array([br, br - Vector2(24, 0), br + Vector2(VK.SKEW * 0.45 * 24.0, -24.0)]), VK.LIME)
	var cy := r.get_center().y
	VKIcons.draw(_pw_box, "power", Rect2(Vector2(22.0, cy - 22.0), Vector2(40, 44)), VK.LIME, VK.LIME)
	VK.text(_pw_box, VK.title(), "战力", 66.0, cy - 9.0, 24, VK.WHITE)
	VK.text(_pw_box, VK.title(), "POWER", 66.0, cy + 15.0, 12, Color(1, 1, 1, 0.5))


## 进场：格子 / 印槽一格格弹出来、人身后环扩散、战力卡从下面滑上来、数字从低处滚上去；中间页签 / 筛选 / 格子错开，右边详情从右滑进来
func enter() -> void:
	var arr: Array = []
	for k: String in _slots:
		arr.append(_slots[k])
	arr.append(_seal)
	VKFx.cascade(arr, 0.04, 0.06)
	VKFx.fade_in(_doll, 0.02, 0.3)
	VKFx.rings(self, _doll_c, Color(1, 1, 1, 0.85), 40.0, minf(_doll.size.x, 360.0), 3, 0.2, 1.1, 5.0)
	VKFx.slide_in(_pw_box, Vector2(0, 60), 0.12)
	VKFx.slide_in(_tab_bag, Vector2(0, -30), 0.06)
	VKFx.slide_in(_tab_stash, Vector2(0, -30), 0.1)
	VKFx.cascade(_filter_row.get_children(), 0.03, 0.1, 0.7)
	VKFx.slide_in(_detail, Vector2(110, 0), 0.14, 0.4)
	_cascade(0.18)
	var to := float(maxi(_power, 0))
	VKFx.tween(_pw_num).tween_method(func(v: float) -> void: _pw_num.text = MetaKit.fmt_int(int(roundf(v))), to * 0.6, to, 0.7).set_delay(0.15).set_trans(
			Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


# ====================================================================
# 数据
# ====================================================================

func _src_list(src: String) -> Array:
	match src:
		"stash":
			return Profile.stash()
		"ring":
			return Profile.ring()
		"gear":
			return Profile.gear()
		"carry":
			return Profile.carry()
	return []


func _items() -> Array:
	return _src_list(_list)


static func _match(it: Dictionary, f: String) -> bool:
	var kind := str(it.get("kind", ""))
	match f:
		"all":
			return true
	return kind == f


func _sel_item() -> Dictionary:
	if _sel.is_empty():
		return {}
	var l := _src_list(str(_sel["src"]))
	var i := int(_sel["i"])
	return l[i] if i >= 0 and i < l.size() else {}


## 仓库里选中那一叠有几件（不是仓库 = 1）
func _sel_count() -> int:
	if str(_sel.get("src", "")) != "stash":
		return 1
	# 超过九十九件时只出售点中的这一摞，另一摞留在仓库。
	if Profile.is_remote():
		for row: Array in Abode._stacks(Profile.stash()):
			if int(row[0]) == int(_sel.i):
				return int(row[1])
		return 1
	var key := str(_sel.get("key", ""))
	var n := 0
	for it: Dictionary in Profile.stash():
		if Abode._stack_key(it) == key:
			n += 1
	return maxi(n, 1)


func _power_of(gear: Array) -> int:
	var r := Profile.realm()
	return MetaKit.power(r, int(Profile.cult(r)[0]), gear)


## 选中的法宝佩戴上（仓库里的）或取下（身上的）之后战力变多少；算不了的（法宝栏满了、不是法宝）返回 null
func _power_change(it: Dictionary) -> Variant:
	if it.is_empty() or str(it.get("kind", "")) != "gear":
		return null
	var g: Array = Profile.gear().duplicate()
	var now := _power_of(g)
	var src := str(_sel.get("src", ""))
	if src == "gear":
		g.remove_at(int(_sel["i"]))
		return _power_of(g) - now
	if src != "stash" or Gear.unid(it) or Profile.lv() < Gear.ilv(it):
		return null
	# 2026-12-10：同部位的那件换下来
	var j := Profile.worn_index(Gear.slot_of(it))
	if j >= 0:
		g.remove_at(j)
	g.append(it)
	return _power_of(g) - now


# ====================================================================
# 刷新
# ====================================================================

## 整页按存档重画（做完一件事之后；英雄换了也走这里）
func _gear_redraw(op: String, args: Array) -> void:
	# 仓库排序可能改变。成功后按实例找回目标，其他页面造成的改动不复用旧索引。
	if op in ["identify", "set_lock", "enhance", "equip", "unequip"]:
		var key := "gear" if op == "equip" or (op in ["set_lock", "enhance"] and _sel.get("src") == "gear") else "stash"
		_select_uid(key, str(args[0]))
	elif op == "submit_inherit":
		_sel = {"src": "inh", "id": Store.bound_id()}
	elif _sel.get("src") == "stash":
		_reselect(str(_sel.get("key", "")))
	elif _sel.get("src") != "inh":
		_sel = {}
	refresh()


func refresh() -> void:
	_doll.set_hero(Profile.hero())
	_rebuild_slots()
	_rebuild_status()
	_rebuild_grid(false)
	_rebuild_detail()
	shell.call("refresh_money")
	if _us.x > 0.0:
		layout(_us)


## 空槽剪影（assets/ui/slot/<名>.png；没有 = null，格子照旧写字）
static func _slot_art(nm: String) -> Texture2D:
	var path := "res://assets/ui/slot/%s.png" % nm
	return load(path) if nm != "" and ResourceLoader.exists(path) else null


func _rebuild_slots() -> void:
	for k: String in _slots:
		(_slots[k] as Node).queue_free()
	_slots.clear()
	var defs: Array = []
	# 2026-12-10 装备：左列按部位固定 5 格（徽章 / 手套 / 腕表 / 核心 / 护目镜）
	for s in Profile.GEAR_SLOTS:
		var sl: String = Gear.D.SLOTS[s]
		defs.append(["gear", s, Profile.worn(sl), Gear.slot_name(sl)])
	var carry := Profile.carry()
	for s in Profile.CARRY_SLOTS:
		defs.append(["carry", s, carry[s] if s < carry.size() else {}, "符箓"])
	for e: Array in defs:
		var slot := str(e[0])
		var idx := int(e[1])
		var it: Dictionary = e[2]
		var li := _slot_list_i(slot, idx)
		var t := MetaKit.tile(it, SLOT, str(_sel.get("src", "")) == slot and li >= 0 and int(_sel.get("i", -1)) == li)
		t.empty_text = str(e[3])
		# 2026-12-09 美术的空槽剪影（有图就不写字）；装备按部位找 assets/ui/gear/slot_<部位>.png
		t.empty_icon = Gear.slot_art(Gear.D.SLOTS[idx]) if slot == "gear" else _slot_art("tool")
		t.show_name = false
		t.pressed.connect(_on_slot.bind(slot, idx))
		_slot_box.add_child(t)
		_slots["%s:%d" % [slot, idx]] = t
	var bid := Store.bound_id_raw()
	_seal.set_id(bid if Store.is_owned(bid) else "")
	_seal.set_selected(str(_sel.get("src", "")) == "inh" and str(_sel.get("id", "")) == _seal.id and _seal.id != "")


## 左右两列第 idx 格对应存档列表里的第几件（装备格按部位找；没有 = -1）
func _slot_list_i(slot: String, idx: int) -> int:
	if slot == "gear":
		return Profile.worn_index(Gear.D.SLOTS[clampi(idx, 0, Gear.D.SLOTS.size() - 1)])
	return idx if idx < _src_list(slot).size() else -1


## 境界 / 修为条、战力（变了就滚过去、弹一下、冒出带箭头的差值）和左上角那枚签（局内锁着才有）
func _rebuild_status() -> void:
	var r := Profile.realm()
	var cu := Profile.cult(r)
	var lv := int(cu[0])
	_rl.text = "%s · %d 级" % [str(Realm.LIST[r]["name"]), lv - r * Prog.LV_PER_REALM]
	_xb_cap = lv >= Prog.MAX_LV      # 2026-12-10 没有瓶颈了：只有满级时条是满的粉色
	_xb_k = 1.0 if _xb_cap else clampf(float(cu[1]) / maxf(Prog.xp_need(lv), 1.0), 0.0, 1.0)
	_xb.set("col", VK.PINK if _xb_cap else Color("7fb80e"))
	_xb.set("col2", VK.PINK.lightened(0.3) if _xb_cap else Color("c4e335"))
	_xb.set("pulse", 1.0 if _xb_cap else 0.0)
	_xb.call("set_value", _xb_k)
	var v := _power_of(Profile.gear())
	if _power < 0:
		_power = v
		_pw_num.text = MetaKit.fmt_int(v)
	elif v != _power:
		var d := v - _power
		var from := _power
		_power = v
		_power_n += 1
		var n := _power_n
		VKFx.tween(_pw_num).tween_method(func(x: float) -> void: _pw_num.text = MetaKit.fmt_int(int(roundf(x))), float(from), float(v), 0.5).set_trans(
				Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_pw_num.pivot_offset = Vector2(_pw_num.size.x, _pw_num.size.y * 0.5)
		_pw_num.scale = Vector2(1.22, 1.22)
		VKFx.tween(_pw_num).tween_property(_pw_num, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		var col := VK.TEAL if d > 0 else VK.RED
		_pw_num.add_theme_color_override("font_color", VK.WHITE)
		VKFx.tween(_pw_num).tween_callback(func() -> void:
			if n == _power_n:
				_pw_num.add_theme_color_override("font_color", VK.LIME)).set_delay(0.6)
		# 差值：战力卡右上冒出来往上飘（前面一枚箭头）
		_pw_delta.text = ("+" if d > 0 else "-") + MetaKit.fmt_int(absi(d))
		_pw_delta.set_meta("up", d > 0)
		_pw_delta.add_theme_color_override("font_color", col)
		_pw_delta.size = _pw_delta.get_minimum_size()
		(_pw_delta.get_node("Arrow") as CanvasItem).queue_redraw()
		var p0 := Vector2(_pw_box.size.x - _pw_delta.size.x - 10.0, 30.0)
		_pw_delta.position = p0
		_pw_delta.modulate.a = 1.0
		var t := VKFx.tween(_pw_delta)
		t.set_parallel(true)
		t.tween_property(_pw_delta, "position:y", p0.y - 40.0, 1.1).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		t.tween_property(_pw_delta, "modulate:a", 0.0, 0.5).set_delay(0.8)
		if is_inside_tree():
			PK.burst_at(_pw_box, _pw_num.position + _pw_num.size * Vector2(0.75, 0.5), VK.LIME if d > 0 else VK.RED, 0.8)
		shell.call("sfx", "pickup", -9.0, 1.25 if d > 0 else 0.75)
	var err := ""
	if Profile.in_raid():
		err = Profile.RAID_LOCK
	_entry.visible = err != ""
	_entry.text = err
	_entry.add_theme_stylebox_override("normal", VK.sbox({"fill": VK.RED if Profile.in_raid() else VK.PINK, "skew": VK.SKEW * 0.5, "shadow": VK.INK,
			"shadow_off": Vector2(4, 4), "margin_h": 16.0, "margin_v": 5.0}))
	_slot_box.queue_redraw()


func _rebuild_grid(animate: bool) -> void:
	_tab_bag.text = "仓库 %d/%d" % [Profile.stash_slots(), Profile.STASH_CAP]
	_tab_stash.text = "储物戒 %d/%d" % [Items.slots_used(Profile.ring()), Profile.ring_cap()]
	_tab_bag.button_pressed = _list == "stash"
	_tab_stash.button_pressed = _list == "ring"
	_tab_bag.queue_redraw()
	_tab_stash.queue_redraw()
	for k: String in _filter_btns:
		(_filter_btns[k] as Button).button_pressed = k == _filter
	# 储物戒里不放传承：那颗筛选灰着
	(_filter_btns["inh"] as Button).disabled = _list != "stash"
	for c in _grid.get_children():
		(c as CanvasItem).visible = false
		c.queue_free()
	_tiles.clear()
	_inh_tiles.clear()
	var items := _items()
	var sel_src := str(_sel.get("src", ""))
	# 仓库：一样的东西叠成一格（abode_ui._stacks，和老洞府一致）；储物戒一件一格
	var rows: Array = []
	if _list == "stash":
		rows = Abode._stacks(items)
	else:
		for i in items.size():
			rows.append([i, 1])
	for st: Array in rows:
		var i := int(st[0])
		var it: Dictionary = items[i]
		if not _match(it, _filter):
			continue
		var on := sel_src == _list and (int(_sel.get("i", -1)) == i or (_list == "stash" and str(_sel.get("key", "")) == Abode._stack_key(it)))
		var t := MetaKit.tile(it, _tile, on)
		if int(st[1]) > 1:
			t.corner = "×%d" % int(st[1])
		elif Items.size_of(it) > 1 and _list == "ring":
			t.corner = "2格"
		t.pressed.connect(select.bind(_list, i))
		_grid.add_child(t)
		_tiles.append([i, t])
	# 传承：仓库的「全部」/「传承」里列出来，排在普通物品后面（不占仓库格）
	if _list == "stash" and (_filter == "all" or _filter == "inh"):
		for id: String in inh_grid_ids():
			var it2 := InhTile.new()
			it2.setup(id, sel_src == "inh" and str(_sel.get("id", "")) == id)
			it2.custom_minimum_size = _tile
			it2.size = _tile
			it2.pressed.connect(select_inh.bind(id))
			_grid.add_child(it2)
			_inh_tiles[id] = it2
	# 空格子补到上限（看得出还有多少地方）；筛选时不补
	if _filter == "all":
		var left := (Profile.STASH_CAP - Profile.stash_slots()) if _list == "stash" else (Profile.ring_cap() - Items.slots_used(Profile.ring()))
		for _i in maxi(left, 0):
			var e := MetaKit.tile({}, _tile)
			e.disabled = true
			_grid.add_child(e)
	_grid.columns = COLS
	# 底下一颗：仓库 = 领散修行囊（穷到没法宝时才有）；储物戒 = 扩格
	if _list == "stash":
		# 2026-12-10 装备：没装备时领新手补给；有未鉴定的装备时「一键鉴定」
		# 远端档未下发装备随机底价，鉴定费直接读取本人视图。
		var ac := GearUI.identify_cost()
		var kit := GearUI.kit_ok()
		_grow.visible = kit or int(ac[0]) > 0
		_grow.disabled = false
		_grow.text = "领取新手补给" if kit else "一键鉴定 %d 件　%s" % [int(ac[0]), NumFmt.fmt(float(ac[1]))]
		_grow.set("kind", "pink")
		_grow.set("icon_name", "gift" if kit else "eye")
	else:
		var price := GearUI.ring_price()
		_grow.visible = true
		_grow.disabled = price <= 0
		_grow.text = ("扩到 %d 格　%s 灵石" % [Profile.ring_cap() + 1, NumFmt.fmt(float(price))]) if price > 0 else "储物戒已是最大"
		_grow.set("kind", "blue")
		_grow.set("icon_name", "plus")
	_grow.queue_redraw()
	# 没选着东西（刚进来 / 刚做完一件事 / 换了一边）：自动选第一件，右边不空着
	if _sel.is_empty() and not _tiles.is_empty():
		var i0 := int((_tiles[0] as Array)[0])
		_sel = {"src": _list, "i": i0, "key": Abode._stack_key(items[i0]) if _list == "stash" else ""}
		((_tiles[0] as Array)[1] as MetaKit.Tile).set_selected(true)
	elif _sel.is_empty() and not _inh_tiles.is_empty():
		var id0 := str(_inh_tiles.keys()[0])
		_sel = {"src": "inh", "id": id0}
		(_inh_tiles[id0] as InhTile).set_selected(true)
		_seal.set_selected(_seal.id == id0)
	if animate:
		_cascade(0.0)


func _cascade(delay: float) -> void:
	var arr: Array = []
	for c in _grid.get_children():
		if not c.is_queued_for_deletion() and c is Control:
			arr.append(c)
	VKFx.cascade(arr.slice(0, 40), 0.016, delay)


func _clear(box: Node) -> void:
	for c in box.get_children():
		(c as CanvasItem).visible = false
		c.queue_free()


## 详情栏顶上那几样：大图（蓝色斜块）+ 名字题签 + 一排实心斜签
func _detail_head(tex: Texture2D, accent: Color, badge: String, mark: String, code: String, title: String, tags: Array, round_icon := false) -> void:
	var w := _dw - 44.0
	var hero := PK.Hero.new()
	hero.custom_minimum_size = Vector2(w, 190.0)          # 高度最后 _fit_detail 按剩下的地方定
	hero.tex = tex
	hero.accent = accent
	hero.badge = badge
	hero.badge_col = accent
	hero.mark = mark
	hero.code = code
	hero.round_icon = round_icon
	_d_box.add_child(hero)
	hero.bump()
	_hero = hero
	var nt := PK.NameTag.new()
	nt.text = title
	nt.accent = accent
	_d_box.add_child(nt)
	VKFx.wipe(nt, VK.LIME, 0.04, 0.3)
	_fit_anchor = nt
	if not tags.is_empty():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for tg: Control in tags:
			row.add_child(tg)
		_d_box.add_child(row)
		_fit_anchor = row


func _spacer() -> void:
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_d_box.add_child(sp)


func _rebuild_detail() -> void:
	_clear(_d_box)
	_clear(_acts)
	_hero = null
	_head_node = null
	_fit_anchor = null
	_fit_head = ["", ""]
	_desc_lab = null
	_price_node = null
	_detail_body()
	_fit_detail()


## 大图吃掉详情栏剩下的高度（内容少的时候中间不空一大片）；塞不下就让说明少一行；地方还宽裕就加一枚小标题「属性 //」
func _fit_detail() -> void:
	if _hero == null or not is_instance_valid(_hero) or _det_h < 200.0:
		return
	var w := _dw - 44.0
	var room := _det_h - 44.0 - 12.0 - PK.flow_h(_acts, w, 12.0, 10.0)
	var left := PK.fit_hero(_d_box, _hero, room, 140.0, 280.0, 9.0)
	if left < 0.0 and _desc_lab != null and is_instance_valid(_desc_lab) and _desc_lab.max_lines_visible > 2:
		_desc_lab.max_lines_visible = 2
		left = PK.fit_hero(_d_box, _hero, room, 140.0, 280.0, 9.0)
	if left < 0.0 and _price_node != null and is_instance_valid(_price_node):
		# 还塞不下（一摞 + 三颗按钮，矮屏）：大数字换成一行
		var at := _price_node.get_index()
		_price_node.visible = false
		_price_node.queue_free()
		var a := PK.attr("lingshi", "价值", _price_line)
		_d_box.add_child(a)
		_d_box.move_child(a, at)
		_price_node = null
		left = PK.fit_hero(_d_box, _hero, room, 140.0, 280.0, 9.0)
	if _head_node == null and left >= 47.0 and str(_fit_head[0]) != "" and _fit_anchor != null and is_instance_valid(_fit_anchor):
		_head_node = PK.head(str(_fit_head[0]), str(_fit_head[1]))
		_d_box.add_child(_head_node)
		_d_box.move_child(_head_node, _fit_anchor.get_index() + 1)
		PK.fit_hero(_d_box, _hero, room, 140.0, 280.0, 9.0)


func _detail_body() -> void:
	if str(_sel.get("src", "")) == "inh":
		_inh_detail()
		return
	var it := _sel_item()
	var w := _dw - 44.0
	var has := not it.is_empty()
	_detail.visible = has
	if not has:
		_sel = {}
		return
	var qc := MetaKit.item_col(it)
	var n := _sel_count()
	var src := str(_sel["src"])
	var i := int(_sel["i"])
	var kind := str(it.get("kind", ""))
	if kind == "gear":
		_gear_detail(it, src, i)      # 2026-12-10 装备系统
		return
	var val := int(it.get("value", 0))
	var tags: Array = []
	var tw := Items.tier_word(it)
	if tw != "" and tw != MetaKit.kind_name(it):      # 品阶「法宝」和种类「法宝」同名时只写一个
		tags.append(MetaKit.tag(tw, qc, 19))
	tags.append(MetaKit.tag(MetaKit.kind_name(it), VK.INK, 19))
	var where := {"gear": "佩戴中", "carry": "随身", "ring": "储物戒"}
	if where.has(src):
		tags.append(MetaKit.tag(str(where[src]), VK.BLUE, 19))
	var en := {"gear": "ARTIFACT", "herb": "HERB", "mat": "MATERIAL", "tool": "TALISMAN"}
	var mark := str(en.get(kind, "ITEM"))
	_detail_head(MetaKit.icon(it), qc if int(it.get("tier", 0)) > 0 else VK.LIME, tw, mark, "%s // %s" % [src.to_upper(), mark],
			str(it.get("name", "")) + (("  ×%d" % n) if n > 1 else ""), tags)
	_fit_head = ["属性", "STATUS //"] if kind == "gear" else ["说明", "INFO //"]
	if kind == "gear":
		_d_box.add_child(PK.attr(str(FX_ICON.get(str(it.get("fx", "")), "sword")), "佩戴效果", Items.fx_line(str(it.get("fx", "")), int(it.get("amt", 0))), VK.BLUE))
	else:
		var l := VK.para_label(Items.desc(it).replace("；", "\n"), 21, w, VK.SOFT)      # 说明里用分号隔开的几项：一项一行
		l.max_lines_visible = 3
		_d_box.add_child(l)
		_desc_lab = l
	# 佩戴 / 取下之后战力变多少
	var pc: Variant = _power_change(it)
	if pc != null:
		var d := int(pc)
		_d_box.add_child(PK.attr("power", "佩戴后战力" if src == "stash" else "取下后战力", ("+" if d > 0 else ("-" if d < 0 else "")) + MetaKit.fmt_int(absi(d)),
				VK.TEAL.darkened(0.2) if d > 0 else (VK.RED if d < 0 else VK.SOFT)))
	_spacer()
	# 价值：得意黑大数字（一摞的写每件多少 + 右边「×N」）
	if val > 0:
		var pr := PK.Price.new()
		pr.cap = "VALUE"
		pr.value = float(val)
		pr.note = ("×%d" % n) if n > 1 else ""
		_d_box.add_child(pr)
		_price_node = pr
		_price_line = ("%s × %d" % [NumFmt.fmt(float(val)), n]) if n > 1 else NumFmt.fmt(float(val))
	VKFx.fade_in(_d_box, 0.0, 0.16)
	# 能做的事
	match src:
		"gear":
			_act("取下", "blue", _do_move.bind("gear", i, "stash"), w, true)
			return
		"carry":
			_act("放回仓库", "blue", _do_move.bind("carry", i, "stash"), w, true)
			return
		"ring":
			_act("取回仓库", "blue", _do_move.bind("ring", i, "stash"), w, true)
			return
	if kind == "gear":
		_act("佩戴", "pink", _do_move.bind("stash", i, "gear"), w, true)
	elif kind == "tool":
		_act("随身带上", "pink", _do_move.bind("stash", i, "carry"), w, true)
	var half := floorf((w - 12.0) * 0.5)
	_act("收进储物戒", "white", _do_move.bind("stash", i, "ring"), half)
	if val > 0:
		_act("卖出　%s" % NumFmt.fmt(float(val)), "white", _do_sell.bind(i, 1), half)
		if n > 1:
			_act("卖出这一摞　%s" % NumFmt.fmt(float(GearUI.sell_price(Profile.stash(), i, n))), "white", _do_sell.bind(i, -1), w)


## 2026-12-10 装备的详情：品质 / 部位 / 套装 / 装备等级签、主词条（蓝字）、副词条、套装 2 / 4 件（凑齐的亮）、穿上后战力，按钮
func _gear_detail(it: Dictionary, src: String, i: int) -> void:
	var w := _dw - 44.0
	var q := Gear.q_of(it)
	var qc := MetaKit.item_col(it)
	var st := Gear.set_of(it)
	var need := Gear.ilv(it)
	var lv_ok := Profile.lv() >= need
	var tags: Array = [MetaKit.tag(Gear.q_name(q), qc, 19), MetaKit.tag(Gear.slot_name(Gear.slot_of(it)), VK.INK, 19)]
	if st != "":
		tags.append(MetaKit.tag(Gear.set_label(st), Gear.set_col(st), 19))
	tags.append(MetaKit.tag("Lv.%d" % need, VK.INK if lv_ok else VK.RED, 19))
	var lvs := ("  +%d" % Gear.lv(it)) if Gear.lv(it) > 0 else ""
	_detail_head(MetaKit.icon(it), qc if q > 0 else VK.LIME, Gear.q_name(q), "GEAR", "%s // %s" % [src.to_upper(), str(Gear.D.SLOT_EN.get(Gear.slot_of(it), ""))],
			str(it.get("name", "")) + lvs, tags)
	_fit_head = ["词条", "STATS //"]
	if Gear.unid(it):
		var l := VK.para_label("未鉴定：鉴定后显示主词条、副词条", 21, w, VK.SOFT)
		l.max_lines_visible = 3
		_d_box.add_child(l)
		_desc_lab = l
	else:
		var ml: Array = Gear.main_line(it)
		_d_box.add_child(PK.attr(str(ml[0]), str(ml[1]), str(ml[2]), VK.BLUE))
		for sl: Array in Gear.sub_lines(it):
			var a := PK.attr(str(sl[0]), str(sl[1]), str(sl[2]), VK.INK)
			a.custom_minimum_size = Vector2(0, 34)
			a.set("fs", 22)
			_d_box.add_child(a)
		if Gear.lv(it) < Gear.max_lv(it):
			var nx := VK.para_label("+%d / +%d · 强化到 +%d 时副词条成长一次" % [Gear.lv(it), Gear.max_lv(it), Gear.next_mark(it)], 18, w, VK.MUTE)
			_d_box.add_child(nx)
	for row: Array in Gear.set_lines(it, Profile.gear()):
		var on := bool(row[2])
		_d_box.add_child(VK.para_label("%d 件：%s" % [int(row[0]), str(row[1])], 19, w, Gear.set_col(st).darkened(0.2) if on else VK.MUTE))
	var pc: Variant = _power_change(it)
	if pc != null:
		var d := int(pc)
		_d_box.add_child(PK.attr("power", "佩戴后战力" if src == "stash" else "取下后战力", ("+" if d > 0 else ("-" if d < 0 else "")) + MetaKit.fmt_int(absi(d)),
				VK.TEAL.darkened(0.2) if d > 0 else (VK.RED if d < 0 else VK.SOFT)))
	_spacer()
	VKFx.fade_in(_d_box, 0.0, 0.16)
	var half := floorf((w - 12.0) * 0.5)
	var val := int(it.get("value", 0))
	match src:
		"gear":
			_act("取下", "blue", _do_move.bind("gear", i, "stash"), w, true)
			_act("强化", "pink", _do_enhance.bind("gear", i), half)
			_act("解锁" if Gear.locked(it) else "上锁", "white", _do_lock.bind("gear", i), half)
			return
		"ring":
			_act("取回仓库", "blue", _do_move.bind("ring", i, "stash"), w, true)
			return
	if Gear.unid(it):
		var c := int(it.ident_cost) if Profile.is_remote() else Gear.ident_cost(it)
		_act("鉴定" + ("　%s" % NumFmt.fmt(float(c)) if c > 0 else ""), "pink", _do_identify.bind(i), w, true)
	elif not lv_ok:
		_act_off("要 Lv.%d 才能佩戴" % need)
	else:
		_act("佩戴", "pink", _do_move.bind("stash", i, "gear"), w, true)
	# 装备鉴定过就永远不丢、未鉴定的放在仓库里也不会丢：不用「收进储物戒」，省一排按钮
	var third := floorf((w - 24.0) / 3.0)
	var sell_w := third if not Gear.unid(it) else w
	if not Gear.unid(it):
		_act("强化", "blue", _do_enhance.bind("stash", i), third)
		_act("解锁" if Gear.locked(it) else "上锁", "white", _do_lock.bind("stash", i), third)
	if val > 0 and not Gear.locked(it):
		_act("卖出　%s" % NumFmt.fmt(float(val)), "white", _do_sell.bind(i, 1), sell_w)
	elif not Gear.unid(it):
		_act_small_off("卖不掉", third)


## 选中存档里 key 列 uid 那件（做完鉴定 / 强化 / 上锁后接着选它）
func _select_uid(key: String, uid: String) -> void:
	var j := Profile.find_uid(key, uid)
	_sel = {"src": key, "i": j, "key": Abode._stack_key(_src_list(key)[j]) if key == "stash" else ""} if j >= 0 else {}


func _do_identify(i: int) -> void:
	var it := _sel_item()
	var uid := str(it.get("uid", ""))
	# 只发选中实例，鉴定词条由确认后的视图重绘。
	if Profile.is_remote():
		_remote.request("identify", [uid])
		return
	if _fail(Profile.identify(i)):
		return
	var j := Profile.find_uid("stash", uid)
	var got: Dictionary = Profile.stash()[j] if j >= 0 else {}
	_select_uid("stash", uid)
	refresh()
	shell.call("sfx", "ui_confirm", -6.0, 1.1)
	if not got.is_empty():
		var ml: Array = Gear.main_line(got)
		shell.call("ok", "鉴定出 %s %s · %d 条副词条" % [str(ml[1]), str(ml[2]), (got.get("subs", []) as Array).size()])
	if _hero != null and is_instance_valid(_hero):
		PK.burst_at(self, PK.to_local(self, _center(_hero)), VK.YELLOW, 1.0)


func _do_lock(key: String, i: int) -> void:
	var it: Dictionary = _src_list(key)[i]
	var on := not Gear.locked(it)
	if Profile.is_remote():
		_remote.request("set_lock", [str(it.uid), on])
		return
	if _fail(Profile.set_lock(key, i, on)):
		return
	_select_uid(key, str(it.get("uid", "")))
	refresh()
	shell.call("click", 1.1)
	shell.call("ok", "上锁了：不会被当成强化材料，也卖不掉" if on else "解锁了")


## 强化：一键挑仓库里的材料（稀有及以下、没上锁的），吃到下一个副词条成长点；先问一句
func _do_enhance(key: String, i: int) -> void:
	var it: Dictionary = _src_list(key)[i]
	var uid := str(it.get("uid", ""))
	if Gear.lv(it) >= Gear.max_lv(it):
		_fail("已经强化满了")
		return
	var feed := Profile.enhance_auto(key, i)
	if feed.is_empty():
		_fail("仓库里没有能当材料的装备（稀有及以下、没上锁的）")
		return
	var pv := Profile.enhance_preview(key, i, feed)
	var go := func() -> void:
		var r := Profile.enhance(key, Profile.find_uid(key, uid), feed)
		if _fail(str(r["err"])):
			return
		_select_uid(key, uid)
		refresh()
		var tg := _sel_item()
		var parts: Array = ["强化到 +%d" % int(r["to"])]
		for ev: Dictionary in r["evs"]:
			parts.append(Gear.ev_text(tg, ev))
		shell.call("sfx", "ui_enhance", -5.0, 1.0)
		shell.call("ok", "　".join(parts))
		if _hero != null and is_instance_valid(_hero):
			PK.burst_at(self, PK.to_local(self, _center(_hero)), VK.LIME, 1.0)
	if Profile.is_remote():
		# 预览仍沿用原规则。弹窗确认绑定这一版选中的材料实例，不发送预览经验或结果。
		var ids: Array = []
		var inventory := Profile.stash()
		for index: int in feed:
			ids.append(str(inventory[index].uid))
		go = _remote.guard(_remote.request.bind("enhance", [uid, ids]))
	shell.call("confirm", "吃掉仓库里 %d 件装备当材料\n经验 +%s，+%d → +%d\n花费 %s" % [feed.size(), NumFmt.fmt(float(pv["exp"])), Gear.lv(it), int(pv["to"]),
			NumFmt.fmt(float(pv["cost"]))], "强化", go)


func _act(text: String, kind: String, fn: Callable, w: float, primary := false) -> Button:
	var b := VKButton.make(text, floorf(w), 68.0 if primary else 60.0, kind, 28 if primary else 22)
	if primary:
		b.set("arrow", true)
		b.set("shine", kind == "pink")
	PK.fit_button(b, 28 if primary else 22)
	# 淡出时旧按钮可能还留到帧末，不能对新选择发送上一格的操作。
	b.pressed.connect(_remote.guard(fn) if Profile.is_remote() else fn)
	_acts.add_child(b)
	return b


## 一颗灰着的小按钮（上锁的装备那一格「卖出」）
func _act_small_off(text: String, w: float) -> void:
	var b := _act(text, "white", func() -> void: pass, w)
	b.disabled = true


func _act_off(text: String) -> void:
	var b := _act(text, "white", func() -> void: pass, _dw - 44.0, true)
	b.set("arrow", false)
	b.disabled = true


# ====================================================================
# 上古传承
# ====================================================================

## 格子里列哪几枚：手里有灵丹的（cnt > 0）+ 本命那枚（0 份也列）。本命排第一，其余品阶高的在前、同阶按名录顺序
func inh_grid_ids() -> Array:
	var bid := Store.bound_id_raw()
	var out: Array = []
	for id: String in Store.owned_ids():
		if Store.cnt(id) > 0 or id == bid:
			out.append(id)
	out.sort_custom(func(a: String, b: String) -> bool:
		if (a == bid) != (b == bid):
			return a == bid
		if Defs.tier_of(a) != Defs.tier_of(b):
			return Defs.tier_of(a) > Defs.tier_of(b)
		return Defs.index_of(a) < Defs.index_of(b))
	return out


## 右边：一枚传承的说明 + 吃下 / 养成
func _inh_detail() -> void:
	var id := str(_sel.get("id", ""))
	var has := Defs.has(id) and Store.is_owned(id)
	_detail.visible = has
	if not has:
		_sel = {}
		return
	var w := _dw - 44.0
	var t := Defs.tier_of(id)
	var tc := Defs.tier_col(t)
	var bound := Store.is_bound(id)
	var playable := Defs.playable(id)
	var n := Store.cnt(id)
	var tags: Array = [MetaKit.tag(Defs.tier_name(t), tc, 19), MetaKit.tag(Defs.type_name(Defs.type_of(id)), VK.INK, 19),
			MetaKit.tag("永久" if Store.perm(id) else "灵丹 ×%d" % n, VK.BLUE if n > 0 or Store.perm(id) else Color("c3cad8"), 19)]
	if bound:
		tags.append(MetaKit.tag("本命", VK.PINK, 19))
	_detail_head(Defs.tex(id), tc, "", "INHERIT", "LEGACY // %s" % Defs.tier_name(t), Defs.name_of(id), tags, true)
	# 熟练：Lv + 一道斜切进度条
	var lv := Store.lv(id)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ll := VK.label("Lv %d" % lv, 28, VK.BLUE, true)
	ll.custom_minimum_size = Vector2(70, 0)
	row.add_child(ll)
	var bar := SlimBar.new()      # 亮底页：浅槽 + 淡描边
	bar.col = Color("3f8cff")
	bar.col2 = Color("74c6ff")
	bar.track = Color("e4e8f0")
	bar.edge = Color(VK.INK, 0.28)
	bar.tips = false
	bar.custom_minimum_size = Vector2(0, 12)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(bar)
	bar.call("snap", Store.lv_frac(id))
	_d_box.add_child(row)
	_fit_anchor = row
	if playable:
		_fit_head = ["招式", "SKILLS //"]
	# 四招：E Z Q R（未开放的传承不列，下面按钮写「传承未启」）
	if playable:
		for i in 4:
			_d_box.add_child(_skill_row(id, i, w))
	_spacer()
	VKFx.fade_in(_d_box, 0.0, 0.16)
	# 能做的事
	if Profile.in_raid():
		_d_box.add_child(VK.para_label(Store.LOCK_EQUIP, 21, w, VK.RED))
		_act_off("养成" if bound else "吃下")
		return
	if bound:
		_act("养成", "pink", _open_grow.bind(id), w, true)
		return
	if not playable:
		_act_off("传承未启")
		return
	if not Store.can_use(id):
		_d_box.add_child(VK.para_label(Defs.NO_COPY_HINT, 21, w, VK.RED))
		_act_off("吃下")
		return
	_act("吃下", "pink", _do_bind.bind(id), w, true)


## 一招一行：键字斜块（开了 = 墨底白字 / 没开 = 灰）+ 招名（觉醒了用觉醒名）+ 右边「觉」黄绿签或「Lv N」（没解锁的整行灰着）
func _skill_row(id: String, i: int, w: float) -> Control:
	var sr: Dictionary = Defs.skill_row(id, i)
	var open := Store.skill_unlocked(id, i)
	var awake := Store.skill_awakened(id, i)
	var nm := str(sr["awake_name"]) if awake and str(sr["awake_name"]) != "" else str(sr["name"])
	var key := str(sr["key"])
	var unlock := int(sr["unlock"])
	var c := Control.new()
	c.custom_minimum_size = Vector2(w, 40)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void:
		var h := c.size.y
		var kr := Rect2(Vector2(0.0, 4.0), Vector2(44.0, h - 8.0))
		VK.fill(c, VK.para(kr), VK.INK if open else Color("d3d9e5"))
		VK.text(c, VK.title(), key, kr.get_center().x, kr.get_center().y, 21, VK.WHITE if open else VK.MUTE, 1)
		var col: Color = VK.INK if open else VK.MUTE
		if awake:
			col = VK.BLUE
		var tf := VK.body()
		var right := 0.0
		if not open:
			right = VK.text(c, VK.title(), "Lv %d" % unlock, c.size.x - 2.0, h * 0.5, 20, VK.MUTE, 2) + 10.0
		elif awake:
			right = VK.tag(c, Vector2(c.size.x - 40.0, h * 0.5 - 13.0), "觉", VK.LIME, VK.INK, 17, 26.0).x + 10.0
		var fs := VK.fit_fs(tf, nm, 22, c.size.x - 58.0 - right, 16)
		VK.text(c, tf, nm, 56.0, h * 0.5, fs, col)
		c.draw_line(Vector2(56.0, h - 1.0), Vector2(c.size.x, h - 1.0), VK.LINE, 1.0))
	return c


## 选中一枚传承（格子 / 印槽点的都走这里）
func select_inh(id: String) -> void:
	_remote.changed()
	_sel = {"src": "inh", "id": id}
	shell.call("click")
	_sync_selected()
	_rebuild_detail()


## 点本命印槽：有本命 = 选中它；空的 = 仓库里筛出传承（一枚灵丹都没有就提示一句）
func _on_seal() -> void:
	_remote.changed()
	if _seal.id != "":
		if _list != "stash" or not _inh_tiles.has(_seal.id):
			_list = "stash"
			_filter = "inh"
			_sel = {"src": "inh", "id": _seal.id}
			_rebuild_grid(true)
			if _us.x > 0.0:
				layout(_us)
		select_inh(_seal.id)
		VKFx.pop(_seal, 1.1)
		return
	if inh_grid_ids().is_empty():
		shell.call("toast", "还没有传承灵丹")
		return
	_list = "stash"
	_sel = {}
	_filter = "inh"
	shell.call("click", 1.2)
	_rebuild_grid(true)
	_rebuild_detail()
	if _us.x > 0.0:
		layout(_us)
	VKFx.pop(_seal, 1.15)


## 吃下：花一份灵丹绑成本命（InheritStore.bind）；要替换别的本命时先问（文案同图鉴）
func _do_bind(id: String, force := false) -> void:
	if Profile.is_remote():
		# 旧备战也必须确认原本命。不能把替换弹窗里的旧选择套到新账本。
		var previous := Store.bound_id_raw()
		var intent := {"op": "bind", "id": id}
		if previous.is_empty():
			_remote.request("submit_inherit", [intent])
		else:
			intent["replace"] = previous
			var price := "永久传承，不花灵丹" if Store.bind_cost(id) == 0 else "花一份灵丹"
			shell.call("confirm", "%s「%s」\n吃下「%s」%s\n要换回「%s」得再花它一份灵丹" % [
					Defs.BIND_HINT, Defs.name_of(previous), Defs.name_of(id), price, Defs.name_of(previous)],
					"吃下替换", _remote.guard(_remote.request.bind("submit_inherit", [intent])))
		return
	var from: Control = _inh_tiles.get(id)
	var p0 := _center(from) if from != null else _center(_detail)
	var err := Store.bind(id, force)
	if err != "":
		if Store.last_replace and not force:
			var old := Store.bound_id_raw()
			var cost := Store.bind_cost(id)
			shell.call("confirm", "%s「%s」\n吃下「%s」%s\n要换回「%s」得再花它一份灵丹" % [Defs.BIND_HINT, Defs.name_of(old), Defs.name_of(id),
					("（永久传承，不花灵丹）" if cost == 0 else "花一份灵丹（剩 ×%d）" % (Store.cnt(id) - cost)), Defs.name_of(old)], "吃下替换",
					_do_bind.bind(id, true))
			return
		_fail(err)
		return
	_sel = {"src": "inh", "id": id}
	refresh()
	_doll.flourish(WEAR_POSE.get(Profile.hero(), []))
	VKFx.rings(self, _doll_c, Color(1, 1, 1, 0.9), 40.0, minf(_doll.size.x, 340.0), 3, 0.16, 0.9, 5.0)
	shell.call("sfx", "awaken", -8.0, 1.15)
	var to := _seal
	shell.call("fly", Defs.tex(id), p0, _center(to), func() -> void:
		if is_instance_valid(to):
			VKFx.pop(to, 1.2)
			to.flash()
			PK.burst_at(self, PK.to_local(self, _center(to)), VK.LIME))
	shell.call("ok", "本命传承：%s" % Defs.name_of(id))


## 养成：开传承界面的养成页（盖在壳上面，壳先藏起来；关掉回来刷新——熟练 / 觉醒可能变了）
func _open_grow(id: String) -> void:
	if is_instance_valid(_inh_ui) or not ResourceLoader.exists(INHERIT_UI):
		return
	var host := shell.get_parent()
	if host == null:
		return
	shell.call("click", 1.1)
	var ui: Control = (load(INHERIT_UI) as GDScript).call("open", host, false, "grow", id)
	if ui == null:
		return
	_inh_ui = ui
	shell.visible = false
	shell.set_process_unhandled_input(false)
	shell.tree_exiting.connect(ui.queue_free)
	ui.connect("closed", func() -> void:
		if not is_instance_valid(shell):
			return
		_inh_ui = null
		shell.visible = true
		shell.set_process_unhandled_input(true)
		shell.modulate.a = 0.0
		VKFx.tween(shell).tween_property(shell, "modulate:a", 1.0, 0.18)
		if is_inside_tree():
			refresh())


# ====================================================================
# 操作
# ====================================================================

## 翻到仓库 / 储物戒（老的 bag 当仓库）
func goto(which: String) -> void:
	which = "ring" if which == "ring" else "stash"
	if which == _list and not _tiles.is_empty():
		_tab_bag.button_pressed = _list == "stash"
		_tab_stash.button_pressed = _list == "ring"
		return
	_remote.changed()
	_list = which
	_sel = {}
	if _list == "ring" and _filter == "inh":      # 储物戒里没有传承
		_filter = "all"
	_sync_selected()
	shell.call("click", 1.1)
	_rebuild_grid(true)
	_rebuild_detail()
	_scroll.scroll_vertical = 0
	if _us.x > 0.0:
		layout(_us)


func set_filter(f: String) -> void:
	_remote.changed()
	_filter = f
	if f == "inh":
		_list = "stash"
	_sel = {}
	_sync_selected()
	shell.call("click", 1.2)
	_rebuild_grid(true)
	_rebuild_detail()
	_scroll.scroll_vertical = 0
	if _us.x > 0.0:
		layout(_us)
	var b := _filter_btns.get(f) as Control
	if b != null:
		VKFx.pop(b, 1.1)


## 选中一件。src：stash / ring / gear / carry（第三个参数留着兼容老调用，不用）
func select(src: String, i: int, _slot := "") -> void:
	_remote.changed()
	var l := _src_list(src)
	_sel = {"src": src, "i": i, "key": Abode._stack_key(l[i]) if src == "stash" and i >= 0 and i < l.size() else ""}
	shell.call("click")
	_sync_selected()
	_rebuild_detail()


func _sync_selected() -> void:
	var src := str(_sel.get("src", ""))
	var key := str(_sel.get("key", ""))
	var items := _items()
	for e: Array in _tiles:
		var i := int(e[0])
		var on := src == _list and (int(_sel.get("i", -1)) == i or (key != "" and i < items.size() and Abode._stack_key(items[i]) == key))
		(e[1] as MetaKit.Tile).set_selected(on)
	for k: String in _slots:
		var parts := k.split(":")
		var li := _slot_list_i(parts[0], int(parts[1]))
		(_slots[k] as MetaKit.Tile).set_selected(src == parts[0] and li >= 0 and int(_sel.get("i", -1)) == li)
	var sid := str(_sel.get("id", "")) if src == "inh" else ""
	for id: String in _inh_tiles:
		(_inh_tiles[id] as InhTile).set_selected(id == sid)
	_seal.set_selected(sid != "" and sid == _seal.id)


## 点左右两列：有东西 = 选中它；空的 = 仓库里筛出能放进这一格的（法宝 / 符箓）
func _on_slot(slot: String, idx: int) -> void:
	var li := _slot_list_i(slot, idx)
	if li >= 0:
		select(slot, li)
		return
	var want := "gear" if slot == "gear" else "tool"
	var has := false
	for it: Dictionary in Profile.stash():
		if str(it.get("kind", "")) == want:
			has = true
	if not has:
		shell.call("toast", "仓库里还没有%s" % ("装备" if slot == "gear" else "符箓"))
		return
	_list = "stash"
	_sel = {}
	_filter = want
	_sync_selected()
	shell.call("click", 1.2)
	_rebuild_grid(true)
	_rebuild_detail()
	if _us.x > 0.0:
		layout(_us)
	VKFx.pop(_slots["%s:%d" % [slot, idx]] as Control, 1.15)


func _center(c: Control) -> Vector2:
	return c.get_global_transform() * (c.size * 0.5)


func _tile_at(i: int) -> Control:
	for e: Array in _tiles:
		if int(e[0]) == i:
			return e[1]
	return null


func _fail(e: String) -> bool:
	if e != "":
		shell.call("warn", e)
		_rebuild_detail()
		return true
	return false


## 做完一件事之后：仓库里那一叠还有剩的就接着选它（连着卖、连着带，不用回头再点）
func _reselect(key: String) -> void:
	_sel = {}
	if key == "" or _list != "stash":
		return
	var st := Profile.stash()
	for j in st.size():
		if Abode._stack_key(st[j]) == key:
			_sel = {"src": "stash", "i": j, "key": key}
			return


## 挪一件：stash → gear 佩戴 / carry 随身带上 / ring 收进储物戒；gear / carry / ring → stash 取下 / 放回 / 取回
func _do_move(src: String, i: int, dst: String) -> void:
	var it := _sel_item()
	if Profile.is_remote():
		# 仅提交移动方向和位置，账号门面补齐版本或实例编号。
		_remote.move(src, i, dst, it)
		return
	var key := str(_sel.get("key", ""))
	var from: Control = _tile_at(i) if src == "stash" or src == "ring" else _slots.get("%s:%d" % [src, Gear.slot_index(it) if src == "gear" else i])
	var p0 := _center(from) if from != null else Vector2.ZERO
	var e := "动不了"
	match src + ">" + dst:
		"stash>gear":
			e = Profile.equip(i)
		"stash>carry":
			e = Profile.pack(i)
		"stash>ring":
			e = Profile.to_ring(i)
		"gear>stash":
			e = Profile.unequip(i)
		"carry>stash":
			e = Profile.unpack(i)
		"ring>stash":
			e = Profile.from_ring(i)
	if _fail(e):
		return
	_reselect(key if src == "stash" else "")
	refresh()
	var to: Control = null
	match dst:
		"gear":
			to = _slots.get("gear:%d" % Gear.slot_index(it))      # 2026-12-10：装备格按部位
			_doll.flourish(WEAR_POSE.get(Profile.hero(), []))
			VKFx.rings(self, _doll_c, Color(1, 1, 1, 0.9), 40.0, minf(_doll.size.x, 340.0), 3, 0.16, 0.9, 5.0)
		"carry":
			to = _slots.get("carry:%d" % (Profile.carry().size() - 1))
		"ring":
			to = _tab_stash
		_:
			to = _tab_bag
			if src == "gear":
				_doll.flourish()
	shell.call("sfx", "ui_equip" if dst == "gear" else ("ui_unequip" if src == "gear" else "ui_slot_in"), -7.0, 1.0)
	if to != null and from != null:
		shell.call("fly", MetaKit.icon(it), p0, _center(to), func() -> void:
			if is_instance_valid(to):
				VKFx.pop(to, 1.12)
				PK.burst_at(self, PK.to_local(self, _center(to)), VK.YELLOW, 0.8))


## 卖出仓库第 i 件那一叠里的 cnt 件（-1 = 整叠）：古宝以上先问一句
func _do_sell(i: int, cnt: int) -> void:
	var it := _sel_item()
	if it.is_empty():
		return
	if Profile.in_raid():
		_fail(Profile.RAID_LOCK)
		return
	if Gear.is_gear(it) and Gear.locked(it):
		_fail("上锁的装备卖不掉，先解锁")
		return
	var key := str(_sel.get("key", ""))
	var n := _sel_count() if cnt < 0 else 1
	var gain := GearUI.sell_price(Profile.stash(), i, n)
	var go := func() -> void:
		var from := _tile_at(i)
		var p0 := _center(from) if from != null else _center(_detail)
		var got := 0
		var left := n
		var st := Profile.stash()
		if left == 1 and i < st.size():
			got += Profile.sell(i)
			left = 0
		var j := st.size() - 1
		while j >= 0 and left > 0:
			if Abode._stack_key(st[j]) == key:
				got += Profile.sell(j)
				left -= 1
			j -= 1
		_reselect(key)
		refresh()
		_fly_coin(p0)
		shell.call("sfx", "ui_buy", -7.0, 1.08)
		shell.call("ok", "+%s 灵石" % NumFmt.fmt(float(got)))
	if Profile.is_remote():
		# 整摞一次提交，不能在旧闭包中连续扣除多件。
		go = _remote.guard(_remote.request.bind("sell", [i, n]))
	if int(it.get("tier", 0)) >= 3:
		shell.call("confirm", "%s%s 卖出得 %s 灵石\n确定卖掉吗？" % [str(it.get("name", "")), (" ×%d" % n) if n > 1 else "", NumFmt.fmt(float(gain))], "卖出", go)
	else:
		go.call()


## 卖掉：灵石图标从格子飞向右上的灵石牌（壳的灵石数字自己滚），到了冒放射线
func _fly_coin(p0: Vector2) -> void:
	var m: Control = shell.get("_money") as Control if shell != null else null
	if m == null or not is_instance_valid(m):
		return
	var to := m.get_global_transform() * Vector2(30.0, m.size.y * 0.5)
	shell.call("fly", UiStyle.icon("lingshi"), p0, to, func() -> void:
		var host: Control = shell.get("_fx") as Control if is_instance_valid(shell) else null
		if host != null and is_instance_valid(host):
			PK.burst_at(host, PK.to_local(host, to), VK.YELLOW))


## 底下那一颗：仓库 = 领散修行囊；储物戒 = 扩格
func _do_foot() -> void:
	var kit := _list == "stash" and GearUI.kit_ok()
	var ident := _list == "stash" and not kit
	if Profile.is_remote():
		_remote.request("take_kit" if kit else ("identify_all" if ident else "upgrade_ring"))
		return
	var e := Profile.take_kit() if kit else (Profile.identify_all() if ident else Profile.upgrade_ring())
	if e == "":
		shell.call("sfx", "pickup", -8.0, 0.9)
		var tb: Control = _tab_stash if _list == "ring" else _tab_bag
		VKFx.pop(tb, 1.1)
		PK.burst_at(self, PK.to_local(self, _center(tb)), VK.LIME, 0.8)
		shell.call("ok", "领了一份新手补给：徽章、手套" if kit else ("仓库里的装备都鉴定好了" if ident else "储物戒扩到 %d 格" % Profile.ring_cap()))
	else:
		shell.call("warn", e)
	_sel = {}
	refresh()


# ====================================================================
# 自检用
# ====================================================================

func press_action(prefix: String) -> bool:
	for c in _acts.get_children():
		if c is Button and not (c as Button).disabled and (c as Button).text.begins_with(prefix) and not c.is_queued_for_deletion():
			(c as Button).pressed.emit()
			return true
	return false


func action_texts() -> Array:
	var out: Array = []
	for c in _acts.get_children():
		if c is Button and not c.is_queued_for_deletion():
			out.append((c as Button).text)
	return out


func detail_name() -> String:
	if str(_sel.get("src", "")) == "inh":
		return Defs.name_of(str(_sel.get("id", ""))) if _detail.visible else ""
	return str(_sel_item().get("name", ""))


## 本命印槽里现在是哪一枚（"" = 空）
func inh_slot_id() -> String:
	return _seal.id


func list_key() -> String:
	return _list


## 现在算出来的战力（数字可能还在滚）
func power_shown() -> int:
	return _power


## 底下那颗按钮现在写什么（自检用；藏着时返回 ""）
func foot_text() -> String:
	return _grow.text if _grow.visible else ""


func press_foot() -> bool:
	if not _grow.visible or _grow.disabled:
		return false
	_grow.pressed.emit()
	return true


# ====================================================================
# 传承的格子 / 本命印槽（自己画）
# ====================================================================

## 两种传承按钮共用：去掉默认底框、按下缩一点（照 vk_meta.Tile）
class InhBtn:
	extends Button

	func _init() -> void:
		focus_mode = Control.FOCUS_NONE
		for k: String in ["normal", "hover", "pressed", "disabled", "focus"]:
			add_theme_stylebox_override(k, StyleBoxEmpty.new())

	func _ready() -> void:
		button_down.connect(func() -> void:
			pivot_offset = size * 0.5
			create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).tween_property(self, "scale", Vector2(0.93, 0.93), 0.05))
		button_up.connect(func() -> void:
			pivot_offset = size * 0.5
			create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).tween_property(self, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)


## 仓库格子里的一枚传承：样子照物品卡（白卡切角 + 顶上一抹品阶淡色 + 底边品阶色条），右上「×N」墨签，左上粉色「本命」签；
## 选中 = 粗墨边 + 粉色错位硬影 + 右下黄绿三角
class InhTile:
	extends InhBtn
	var id := ""
	var selected := false
	var bound := false
	var n := 0
	var tex: Texture2D           # 自己拿着（_draw 里现 load 的图画完就被放掉，画出来是白块）

	func setup(the_id: String, sel: bool) -> void:
		id = the_id
		selected = sel
		bound = Store.is_bound(id)
		n = Store.cnt(id)
		tex = Defs.tex(id)

	func set_selected(v: bool) -> void:
		if v != selected:
			selected = v
			queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var mode := get_draw_mode()
		var hot := mode == BaseButton.DRAW_HOVER or mode == BaseButton.DRAW_HOVER_PRESSED
		var t := Defs.tier_of(id)
		var tc := Defs.tier_col(t)
		var cut := minf(size.x, size.y) * 0.14
		var shape := VK.cut(r, 0.0, cut, 0.0, 0.0)
		VK.fill(self, VK.shift(shape, Vector2(7, 8) if selected else Vector2(5, 6)), Color(VK.PINK, 0.9) if selected else Color(VK.INK, 0.13))
		VK.fill_vgrad(self, shape, tc.lerp(Color.WHITE, 0.55), Color.WHITE)
		var bar_h := maxf(5.0, size.y * 0.045)
		draw_rect(Rect2(0.0, size.y - bar_h, size.x, bar_h), tc)
		var name_h := 30.0
		var room := size.y - name_h - 14.0 - bar_h
		var ic_s := clampf(minf(size.x - 26.0, room), 24.0, 112.0)
		if tex != null:
			draw_texture_rect(tex, Rect2((size.x - ic_s) * 0.5, 8.0 + (room - ic_s) * 0.5, ic_s, ic_s), false)
		var f := VK.body()
		var fs := 21 if size.x < 150.0 else 23
		var nm := Defs.name_of(id)
		var full := nm
		while VK.text_w(f, nm + ("…" if nm != full else ""), fs) > size.x - 10.0 and nm.length() > 2:
			nm = nm.left(nm.length() - 1)
		if nm != full:
			nm += "…"
		VK.text(self, f, nm, size.x * 0.5, size.y - bar_h - name_h * 0.5 - 4.0, fs, VK.INK, 1)
		var tf := VK.title()
		# 右上：份数（本命 0 份时不写）
		if n > 0:
			var cn := "×%d" % n
			var tw := VK.text_w(tf, cn, 16) + 16.0
			var tr := Rect2(Vector2(size.x - cut - tw + 6.0, 5.0), Vector2(tw, 22.0))
			VK.fill(self, VK.para(tr), VK.INK)
			VK.text(self, tf, cn, tr.get_center().x, tr.get_center().y, 16, VK.WHITE, 1)
		# 左上：本命小签
		if bound:
			VK.tag(self, Vector2(5.0, 5.0), "本命", VK.PINK, VK.WHITE, 15, 22.0)
		if selected:
			VK.outline(self, shape, VK.INK, 3.5)
			var t2 := maxf(16.0, size.x * 0.16)
			var br := Vector2(size.x, size.y)
			VK.fill(self, PackedVector2Array([br, br - Vector2(t2, 0.0), br - Vector2(0.0, t2)]), VK.LIME)
			draw_line(br - Vector2(t2, 0.0), br - Vector2(0.0, t2), VK.INK, 2.0, true)
		else:
			VK.outline(self, shape, VK.INK if hot else Color(tc, 0.6), 2.5 if hot else 2.0)


## 本命传承印槽：圆的白章（粗墨圈 + 蓝色硬影），里面一圈品阶色、正中图标，外面一圈慢转的虚线刻度；底下一枚墨底「Lv N」，右上粉色「本命」；
## 空着 = 半透白圆 + 虚线圈 + 淡淡的「传承」
class InhSeal:
	extends InhBtn
	const SEAL_ART := "res://assets/ui/slot/seal.png"
	var id := ""
	var selected := false
	var _t := 0.0
	var _fl := 0.0               # 刚吃下：一圈光往外散
	var tex: Texture2D           # 自己拿着（同 InhTile）

	func set_id(v: String) -> void:
		id = v
		tex = Defs.tex(id) if id != "" else null
		set_process(id != "")
		queue_redraw()

	func set_selected(v: bool) -> void:
		if v != selected:
			selected = v
			queue_redraw()

	func flash() -> void:
		_fl = 1.0
		set_process(true)

	func _process(dt: float) -> void:
		_t += dt
		_fl = maxf(_fl - dt * 1.6, 0.0)
		queue_redraw()
		if id == "" and _fl <= 0.0:
			set_process(false)

	func _draw() -> void:
		var c := size * 0.5
		var rr := minf(size.x, size.y) * 0.5 - 5.0
		var mode := get_draw_mode()
		var hot := mode == BaseButton.DRAW_HOVER or mode == BaseButton.DRAW_HOVER_PRESSED
		var tf := VK.title()
		if id == "":
			draw_circle(c, rr, Color(1, 1, 1, 0.5 if hot else 0.32), true, -1.0, true)
			var seg := 24
			for i in seg:
				if i % 2 == 0:
					var a0 := TAU * float(i) / float(seg)
					draw_arc(c, rr, a0, a0 + TAU / float(seg), 4, Color(VK.INK, 0.5 if hot or selected else 0.3), 2.0, true)
			var sa: Texture2D = load(SEAL_ART) if ResourceLoader.exists(SEAL_ART) else null      # 2026-12-09 美术的印章剪影，淡淡压在空槽里
			if sa != null:
				var es := rr * 1.25
				draw_texture_rect(sa, Rect2(c - Vector2(es, es) * 0.5, Vector2(es, es)), false, Color(0.35, 0.4, 0.5, 0.42 if hot else 0.3))
			else:
				VK.text(self, tf, "传承", c.x, c.y, 24, Color(VK.INK, 0.4 if hot else 0.28), 1)
			return
		var tc := Defs.tier_col(Defs.tier_of(id))
		# 外圈慢转的虚线刻度
		var n := 20
		for i in n:
			var a1 := _t * 0.4 + TAU * float(i) / float(n)
			draw_arc(c, rr + 6.0, a1, a1 + TAU / float(n) * 0.5, 4, Color(1, 1, 1, 0.8), 2.0, true)
		# 硬影 + 白章 + 品阶色内圈
		draw_circle(c + Vector2(4, 5), rr, VK.BLUE_D if not selected else VK.PINK, true, -1.0, true)
		draw_circle(c, rr, Color.WHITE, true, -1.0, true)
		draw_circle(c, rr - 6.0, tc.lerp(Color.WHITE, 0.6), true, -1.0, true)
		if tex != null:
			var s := rr * 1.4
			draw_texture_rect(tex, Rect2(c - Vector2(s, s) * 0.5 - Vector2(0.0, 3.0), Vector2(s, s)), false)
		draw_arc(c, rr, 0.0, TAU, 64, VK.INK, 3.0, true)
		draw_arc(c, rr - 6.0, -_t * 0.7, -_t * 0.7 + PI * 0.8, 24, tc, 4.0, true)
		if selected:
			draw_arc(c, rr + 2.0, 0.0, TAU, 64, VK.PINK, 3.0, true)
		if _fl > 0.0:
			draw_arc(c, rr + 4.0 + (1.0 - _fl) * 30.0, 0.0, TAU, 64, Color(VK.LIME, _fl), 5.0 * _fl + 1.0, true)
		# 底下：Lv N（墨底斜签）
		var lt := "Lv %d" % Store.lv(id)
		var lw := VK.text_w(tf, lt, 17) + 20.0
		var lr := Rect2(Vector2(c.x - lw * 0.5, size.y - 18.0), Vector2(lw, 24.0))
		VK.fill(self, VK.para(lr), VK.INK)
		VK.text(self, tf, lt, lr.get_center().x, lr.get_center().y, 17, VK.LIME, 1)
		# 右上：本命
		VK.tag(self, Vector2(size.x - 44.0, -6.0), "本命", VK.PINK, VK.WHITE, 15, 22.0)
