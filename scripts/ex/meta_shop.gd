extends Control
## 「坊市」页（商店，挂在 meta_ui.gd 的壳里）。2026-11-24 用户：「商店也独立成一个单独的入口，重构这块的交互布局，美术」。
## 2026-11-25 主干解耦：改成修仙版坊市，数据全走 raid_profile.gd / raid_items.gd（老洞府 abode_ui.gd 的坊市 + 丹房 + 出售并在这一页），只用灵石。
## 2026-12-08 全游戏界面换「晴空漫画」风格（规范 _tasks/vivid/STYLE.md，参考图是 CITY SIGNAL 的「背包」页），亮底白卡、重新排版：
##   左：竖排分类页签（vk_icons 图标 + 中文 + 英文小字；选中 = 墨底白字 + 黄绿角 + 蓝色硬影、往右挪）——
##       符箓 / 法宝 / 破境丹（货来自 Items.shop()）｜丹房（Items.recipes()，残片合破境丹）/ 储物戒（扩格）/ 出售；最底下一张仓库牌（格数 + 细条，买的东西进仓库）
##   中：黑底斜角题签「符箓 //」+ 英文小字 + 件数；下面淡彩品阶卡网格（vk_meta Tile，底下一行价钱，买不起是红的）；「出售」那一栏底下一颗粉色一键出售
##   右：白卡详情栏 —— 蓝色斜块托着大图标（斜纹 / 网点 / 水印英文 / 身后慢转的环）、黑底斜角题签写名字、品阶 / 种类实心斜签、属性行（虚点引线）、
##       说明、得意黑大号斜体价钱（买不起变红 + 「灵石不足」），最底下粉色主按钮（「买 1 →」「炼制 →」「扩到 N 格 →」「全部卖出 →」，右下黄绿三角、隔一会儿扫光）；
##       大图的高度按剩下的地方定（内容少大图就大，地方还宽裕就加一枚「属性 // 说明 // 炼制材料」小标题 —— _fit_detail）
## 动效：进场页签错开滑入、题签黄绿色块擦入、格子一格格弹出来、详情栏从右滑进来；换一件 = 大图标弹出来 + 一圈环、名字题签擦入；
##   买到手图标飞进仓库牌（到了冒漫画放射线 + 两圈环、格数滚动），卖掉时灵石图标飞向右上灵石牌（壳的灵石数字自己滚）。
## 古宝以上 / 破境丹卖之前问一句；一键出售先问一句（件数、总价）。
## 自检用的接口：goto / select / press_action / action_texts / press_bulk / cat_key / find_id（按名字找）。按钮字的开头（买 1 / 买 10 / 炼制 / 扩到 / 卖 1 个 / 全部卖出 / 卖出）别改。
## 故意不写 class_name。

const MetaKit := preload("res://scripts/vivid/vk_meta.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const VKFx := preload("res://scripts/vivid/vk_fx.gd")
const VKButton := preload("res://scripts/vivid/vk_button.gd")
const VKIcons := preload("res://scripts/vivid/vk_icons.gd")
const PK := preload("res://scripts/vivid/meta_pages_kit.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const Items := preload("res://scripts/raid_items.gd")
const Abode := preload("res://scripts/abode_ui.gd")
const UiStyle := preload("res://scripts/ui_style.gd")
const NumFmt := preload("res://scripts/num_fmt.gd")

const BAR_H := 96.0
const MARGIN := 28.0
const RAIL_W := 214.0
const TAB_H := 74.0
const GAP := 14.0
const TILE_TARGET := 140.0       # 格子大约多宽（按中间多宽排几列，至少 4 列）
const HDR_H := 50.0
## 分类：[键, 名字, 图标（vk_icons）, 英文小字]。前三栏是 Items.shop() 按物品种类分的；"|" = 一道分隔
## 第三列 = 图标名：cat_* 是美术的彩色分类图（vk_icons.ART，没图退回程序画的 fajue / sword / pill / flame / wave / lingshi）
const CATS := [["tool", "符箓", "cat_tool", "TALISMAN"], ["gear", "法宝", "cat_gear", "ARTIFACT"], ["key", "破境丹", "cat_key", "ELIXIR"], ["|", "", "", ""],
		["alchemy", "丹房", "cat_alchemy", "ALCHEMY"], ["ring", "储物戒", "cat_ring", "RING"], ["sell", "出售", "cat_sell", "SELL"]]
const FX_ICON := {"atk": "sword", "guard": "shield", "seek": "eye", "vital": "heart"}

var shell: Control
var start := ""

var _cat := "tool"
var _sel := -1                   # 货架上第几件
var _us := Vector2(1600, 900)
var _goods: Array = []           # 这一栏的货：[{item, price, cur（"ls" 买 / "craft" 炼 / "ring" 扩格 / "sell" 卖）, good / recipe / i, n, key}]
var _tiles: Array = []

var _rail: Control
var _cat_btns := {}
var _bag_chip: Control           # 仓库牌（PK.BagChip；飞图标的落点）
var _mid: Control
var _hdr: Control                # 中间顶上的题签
var _scroll: ScrollContainer
var _grid: GridContainer
var _bulk: HBoxContainer
var _detail: PanelContainer
var _d_box: VBoxContainer
var _acts: HFlowContainer
var _hero: Control               # PK.Hero（详情栏顶上那块）
var _tile_w := 150.0
var _cols := 5
var _dw := 430.0                 # 详情栏宽
var _fit_anchor: Control         # 详情栏「属性」小标题插在它后面（名字题签 / 种类签那一排）
var _fit_head := ["", ""]        # 小标题 [中文, 英文]；空 = 不加
var _head_node: Control
var _det_h := 0.0                # 详情栏该多高（layout 定；内容撑大了 PanelContainer 自己会长，别拿它的 size 算）


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if start == "sell" or start == "alchemy" or start == "ring":
		_cat = start
	_build()
	_rebuild(false)


func _build() -> void:
	_rail = Control.new()
	_rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rail)
	var y := 0.0
	for c: Array in CATS:
		var key := str(c[0])
		if key == "|":
			var sep := Control.new()
			sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sep.position = Vector2(0.0, y)
			sep.size = Vector2(RAIL_W, 26.0)
			sep.draw.connect(func() -> void:
				var yy := sep.size.y * 0.5
				sep.draw_line(Vector2(4.0, yy), Vector2(RAIL_W - 60.0, yy), Color(VK.INK, 0.16), 1.5, true)
				VK.slashes(sep, Vector2(RAIL_W - 50.0, yy - 7.0), 14.0, 3, [VK.BLUE, VK.PINK, VK.LIME]))
			_rail.add_child(sep)
			y += 26.0
			continue
		var b := PK.RailTab.new()
		b.text = str(c[1])
		b.icon_name = str(c[2])
		b.en = str(c[3])
		b.position = Vector2(0.0, y)
		b.size = Vector2(RAIL_W, TAB_H)
		b.custom_minimum_size = Vector2(RAIL_W, TAB_H)
		b.pressed.connect(goto.bind(key))
		_rail.add_child(b)
		_cat_btns[key] = b
		y += TAB_H + 6.0
	var chip := PK.BagChip.new()
	chip.size = Vector2(RAIL_W, 92.0)
	_rail.add_child(chip)
	_bag_chip = chip

	_mid = Control.new()
	_mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_mid)
	_hdr = Control.new()
	_hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hdr.draw.connect(_draw_hdr)
	_mid.add_child(_hdr)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	PK.style_scroll(_scroll)
	_mid.add_child(_scroll)
	_grid = GridContainer.new()
	_grid.columns = _cols
	_grid.add_theme_constant_override("h_separation", int(GAP))
	_grid.add_theme_constant_override("v_separation", int(GAP))
	_scroll.add_child(_grid)
	_bulk = HBoxContainer.new()
	_bulk.add_theme_constant_override("separation", 12)
	_mid.add_child(_bulk)

	_detail = PanelContainer.new()
	_detail.add_theme_stylebox_override("panel", PK.card_box(22.0, 30.0))
	add_child(_detail)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	_detail.add_child(v)
	_d_box = VBoxContainer.new()
	_d_box.add_theme_constant_override("separation", 10)
	_d_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_d_box)
	_acts = HFlowContainer.new()
	_acts.add_theme_constant_override("h_separation", 12)
	_acts.add_theme_constant_override("v_separation", 10)
	_acts.layout_direction = Control.LAYOUT_DIRECTION_RTL      # 主按钮是第一个孩子（自检按字头找，「买 1」要排在「买 10」前面），摆在最右（拇指够得着）
	v.add_child(_acts)


func layout(us: Vector2) -> void:
	_us = us
	var top := BAR_H + 14.0
	var bottom := us.y - 20.0
	_dw = clampf(us.x * 0.26, 404.0, 452.0)
	var dx := us.x - MARGIN - _dw
	_detail.position = Vector2(dx, top)
	_det_h = bottom - top
	_detail.size = Vector2(_dw, _det_h)
	_fit_detail()
	_rail.position = Vector2(MARGIN, top + 4.0)
	_rail.size = Vector2(RAIL_W, bottom - top - 4.0)
	_bag_chip.size = Vector2(RAIL_W, 92.0)
	_bag_chip.position = Vector2(0.0, _rail.size.y - 92.0)
	var mx := MARGIN + RAIL_W + 30.0
	var mw := dx - 30.0 - mx
	_mid.position = Vector2(mx, top)
	_mid.size = Vector2(mw, bottom - top)
	_hdr.position = Vector2.ZERO
	_hdr.size = Vector2(mw, HDR_H)
	var bulk_h := 82.0 if _cat == "sell" else 0.0
	_scroll.position = Vector2(-6.0, HDR_H + 14.0)
	_scroll.size = Vector2(mw + 12.0, _mid.size.y - HDR_H - 14.0 - bulk_h)
	_bulk.position = Vector2(0.0, _mid.size.y - 70.0)
	_bulk.size = Vector2(mw, 70.0)
	# 几列：按目标宽度排，至少 4 列；格子留出右边滚动条和硬投影的地方
	var avail := mw - 16.0
	var cols := clampi(int(floorf((avail + GAP) / (TILE_TARGET + GAP))), 4, 7)
	var tw := floorf((avail - float(cols - 1) * GAP) / float(cols))
	if cols != _cols or absf(tw - _tile_w) > 0.5:
		_cols = cols
		_tile_w = tw
		_grid.columns = cols
		for t: Variant in _tiles:
			(t as Control).custom_minimum_size = Vector2(_tile_w, _tile_h())
	_grid.position = Vector2(6.0, 4.0)


func _tile_h() -> float:
	return _tile_w + 22.0


func enter() -> void:
	var i := 0
	for k: String in _cat_btns:
		VKFx.slide_in(_cat_btns[k] as Control, Vector2(-90, 0), 0.03 + 0.045 * float(i))
		i += 1
	VKFx.slide_in(_bag_chip, Vector2(0, 60), 0.28)
	VKFx.wipe(_hdr, VK.LIME, 0.1)
	VKFx.slide_in(_detail, Vector2(110, 0), 0.12, 0.4)
	_cascade(0.18)


# ====================================================================
# 数据
# ====================================================================

## 储物戒那一栏格子里摆的「物品」（只为了画一格：图标 icon_ring，品阶色按格数走）
static func _ring_item() -> Dictionary:
	var c := Profile.ring_cap()
	return {"kind": "ring", "name": "储物戒 %d 格" % c, "tier": clampi(c - 1, 0, 4)}


func _load_goods() -> void:
	_goods.clear()
	match _cat:
		"alchemy":
			for r: Dictionary in Items.recipes():
				_goods.append({"item": r["out"], "price": int(r["cost"]), "cur": "craft", "recipe": r})
		"ring":
			_goods.append({"item": _ring_item(), "price": Profile.ring_next_price(), "cur": "ring"})
		"sell":
			var st := Profile.stash()
			for row: Array in Abode._stacks(st):
				var it: Dictionary = st[int(row[0])]
				if int(it.get("value", 0)) > 0:
					_goods.append({"item": it, "price": int(it.get("value", 0)) * int(row[1]), "cur": "sell", "i": int(row[0]), "n": int(row[1]),
							"key": Abode._stack_key(it)})
		_:
			for g: Dictionary in Items.shop():
				if str((g["item"] as Dictionary).get("kind", "")) == _cat:
					_goods.append({"item": g["item"], "price": int(g["price"]), "cur": "ls", "good": g})


func _have(name: String) -> int:
	return Profile.count(name)


func _can_pay(g: Dictionary, n := 1) -> bool:
	if str(g["cur"]) == "craft":
		return Profile.can_craft(g["recipe"])
	return int(g["price"]) > 0 and Profile.lingshi() >= int(g["price"]) * n


func _price_text(g: Dictionary) -> String:
	if str(g["cur"]) == "ring" and int(g["price"]) <= 0:
		return "已是最大"
	return NumFmt.fmt(float(g["price"]))


## 一键出售会卖掉的东西（和 Profile.sell_junk 一个口径：凡品法宝、灵材）：[件数, 灵石]
static func _junk_preview() -> Array:
	var n := 0
	var v := 0
	for it: Dictionary in Profile.stash():
		var k := str(it.get("kind", ""))
		if (k == "gear" and int(it.get("tier", 0)) == 0) or k == "mat":
			n += 1
			v += int(it.get("value", 0))
	return [n, v]


func _cat_row(key: String) -> Array:
	for c: Array in CATS:
		if str(c[0]) == key:
			return c
	return ["", "", "", ""]


# ====================================================================
# 刷新
# ====================================================================

func _rebuild(animate: bool) -> void:
	_load_goods()
	if _sel >= _goods.size():
		_sel = -1
	for k: String in _cat_btns:
		(_cat_btns[k] as Button).button_pressed = k == _cat
	if _sel < 0 and not _goods.is_empty():
		_sel = 0          # 一进来 / 换一栏 / 卖空了当前这件：自动选第一件，右边不空着
	(_bag_chip as PK.BagChip).set_count(Profile.stash_slots(), Profile.STASH_CAP, animate or is_inside_tree())
	for c in _grid.get_children():
		(c as CanvasItem).visible = false
		c.queue_free()
	_tiles.clear()
	_grid.columns = _cols
	for i in _goods.size():
		var g: Dictionary = _goods[i]
		var t := MetaKit.tile(g["item"], Vector2(_tile_w, _tile_h()), i == _sel, _price_text(g))
		if str(g["cur"]) == "sell":
			t.note_col = VK.BLUE
			if int(g["n"]) > 1:
				t.corner = "×%d" % int(g["n"])
		else:
			t.note_col = VK.BLUE if _can_pay(g) else VK.RED
		t.pressed.connect(select.bind(i))
		_grid.add_child(t)
		_tiles.append(t)
	if _goods.is_empty():
		var none := VK.label("没有可卖的东西", 24, VK.MUTE, true)
		none.custom_minimum_size = Vector2(_tile_w * float(_cols), 160.0)
		none.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		none.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_grid.columns = 1
		_grid.add_child(none)
	_hdr.queue_redraw()
	_rebuild_bulk()
	_rebuild_detail()
	shell.call("refresh_money")
	if _us.x > 0.0:
		layout(_us)
	if animate:
		VKFx.wipe(_hdr, VK.LIME, 0.0, 0.3)
		_cascade(0.04)


func _cascade(delay: float) -> void:
	VKFx.cascade(_tiles.slice(0, 30), 0.02, delay)


## 中间顶上：黑底斜角题签「符箓 //」+ 英文小字；右边件数（大号斜体）+ 三道斜杠
func _draw_hdr() -> void:
	var row := _cat_row(_cat)
	var w := VK.head_tab(_hdr, Vector2(0.0, 2.0), str(row[1]), 26, 44.0)
	var tf := VK.title()
	VK.text(_hdr, tf, "SHOP // %s" % str(row[3]), w + 10.0, 26.0, 15, VK.MUTE)
	var n := _goods.size()
	var x := _hdr.size.x - 6.0
	var sw := VK.text(_hdr, tf, "ITEMS", x, 30.0, 14, VK.MUTE, 2)
	VK.text(_hdr, tf, "%d" % n, x - sw - 8.0, 24.0, 36, VK.INK, 2)
	_hdr.draw_line(Vector2(0.0, HDR_H - 1.0), Vector2(_hdr.size.x, HDR_H - 1.0), Color(VK.INK, 0.14), 1.5)


## 出售那一栏底下：一键出售（凡品法宝、灵材）
func _rebuild_bulk() -> void:
	for c in _bulk.get_children():
		(c as CanvasItem).visible = false
		c.queue_free()
	_bulk.visible = _cat == "sell"
	if _cat != "sell":
		return
	var jp := _junk_preview()
	var w := maxf(_mid.size.x, 400.0) if _mid != null else 600.0
	var b := VKButton.make("一键出售 · 凡品法宝 / 灵材　%s 灵石" % NumFmt.fmt(float(jp[1])), w, 66.0, "pink", 25)
	b.set("icon_name", "lingshi")
	b.set("shine", int(jp[0]) > 0)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.disabled = int(jp[0]) == 0
	b.set_meta("src", "junk")
	b.pressed.connect(_do_bulk)
	_bulk.add_child(b)


func _clear(box: Node) -> void:
	for c in box.get_children():
		(c as CanvasItem).visible = false
		c.queue_free()


func _rebuild_detail() -> void:
	_clear(_d_box)
	_clear(_acts)
	_hero = null
	_head_node = null
	_fit_anchor = null
	_fit_head = ["", ""]
	var w := _dw - 44.0
	var has := _sel >= 0 and _sel < _goods.size()
	_detail.visible = has
	if not has:
		_sel = -1
		return
	var g: Dictionary = _goods[_sel]
	var it: Dictionary = g["item"]
	var cur := str(g["cur"])
	var qc := MetaKit.item_col(it)
	var row := _cat_row(_cat)
	var n := int(g.get("n", 1))
	# 大图：蓝色斜块（出售那一栏是粉的）托着图标
	var hero := PK.Hero.new()
	hero.custom_minimum_size = Vector2(w, 200.0)          # 高度最后 _fit_detail 按剩下的地方定
	hero.tex = MetaKit.icon(it)
	hero.col = VK.PINK if cur == "sell" else VK.BLUE
	hero.accent = qc if int(it.get("tier", 0)) > 0 else VK.LIME
	hero.mark = str(row[3])
	hero.code = "No.%02d // %s" % [_sel + 1, str(row[3])]
	var tw := Items.tier_word(it) if cur != "ring" else ""
	hero.badge = tw
	hero.badge_col = qc
	_d_box.add_child(hero)
	_hero = hero
	hero.bump()
	# 名字题签 + 种类签
	var nt := PK.NameTag.new()
	nt.text = str(it.get("name", "")) + (("  ×%d" % n) if n > 1 else "")
	nt.accent = qc
	_d_box.add_child(nt)
	VKFx.wipe(nt, VK.LIME, 0.04, 0.3)
	_fit_anchor = nt
	if cur != "ring":
		var tags := HBoxContainer.new()
		tags.add_theme_constant_override("separation", 8)
		tags.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if tw != "" and tw != MetaKit.kind_name(it):      # 品阶「法宝」和种类「法宝」同名时只写一个
			tags.add_child(MetaKit.tag(tw, qc, 19))
		tags.add_child(MetaKit.tag(MetaKit.kind_name(it), VK.INK, 19))
		if cur == "sell":
			tags.add_child(MetaKit.tag("出售", VK.PINK, 19))
		_d_box.add_child(tags)
		_fit_anchor = tags
	var price := PK.Price.new()
	match cur:
		"ring":
			var p := int(g["price"])
			_fit_head = ["容量", "CAPACITY //"]
			_d_box.add_child(PK.attr("bag", "现在", "%d 格" % Profile.ring_cap()))
			if p > 0:
				_d_box.add_child(PK.attr("up", "扩到", "%d 格" % (Profile.ring_cap() + 1), VK.BLUE))
			_d_box.add_child(_desc("放在储物戒里的东西陨落也不会丢", w))
			_spacer()
			if p > 0:
				price.value = float(p)
				price.ok = Profile.lingshi() >= p
				price.note = "" if price.ok else "灵石不足"
				_d_box.add_child(price)
				_act("扩到 %d 格" % (Profile.ring_cap() + 1), "pink", _do_ring, not price.ok, w, true)
			else:
				_act("储物戒已是最大", "white", _do_ring, true, w)
		"craft":
			var need: Dictionary = (g["recipe"] as Dictionary)["need"]
			_fit_head = ["炼制材料", "RECIPE //"]
			for k: String in need.keys():
				var have := Profile.count(k)
				var enough := have >= int(need[k])
				_d_box.add_child(PK.attr("check" if enough else "close", k, "%d / %d" % [have, int(need[k])], VK.TEAL.darkened(0.15) if enough else VK.RED))
			_d_box.add_child(PK.attr("bag", "仓库里已有", "%d" % _have(str(it.get("name", "")))))
			_d_box.add_child(_desc(Items.desc(it), w))
			_spacer()
			price.cap = "COST"
			price.value = float(g["price"])
			price.ok = _can_pay(g)
			price.note = "" if price.ok else ("灵石不足" if Profile.lingshi() < int(g["price"]) else "残片不够")
			_d_box.add_child(price)
			_act("炼制", "pink", _do_craft, not price.ok, w, true)
		"sell":
			var unit := int(it.get("value", 0))
			_fit_head = ["说明", "INFO //"]
			_d_box.add_child(_desc(Items.desc(it), w))
			_d_box.add_child(PK.attr("lingshi", "单价", NumFmt.fmt(float(unit))))
			if n > 1:
				_d_box.add_child(PK.attr("list", "数量", "×%d" % n))
			_spacer()
			price.cap = "VALUE"
			price.value = float(unit * n)
			_d_box.add_child(price)
			if n > 1:
				_act("全部卖出", "pink", _do_sell.bind(-1), false, w * 0.58, true)
				_act("卖 1 个　%s" % NumFmt.fmt(float(unit)), "white", _do_sell.bind(1), false, w * 0.42 - 12.0)
			else:
				_act("卖出", "pink", _do_sell.bind(-1), false, w, true)
		_:
			_fit_head = ["属性", "STATUS //"] if str(it.get("kind", "")) == "gear" else ["说明", "INFO //"]
			if str(it.get("kind", "")) == "gear":
				_d_box.add_child(PK.attr(str(FX_ICON.get(str(it.get("fx", "")), "sword")), "佩戴效果", Items.fx_line(str(it.get("fx", "")), int(it.get("amt", 0))), VK.BLUE))
			else:
				_d_box.add_child(_desc(Items.desc(it), w))
			_d_box.add_child(PK.attr("bag", "仓库里已有", "%d" % _have(str(it.get("name", "")))))
			_spacer()
			price.value = float(g["price"])
			price.ok = _can_pay(g)
			price.note = "" if price.ok else "灵石不足"
			_d_box.add_child(price)
			var multi := str(it.get("kind", "")) != "gear"
			_act("买 1", "pink", _do_buy.bind(1), not _can_pay(g), w * 0.56 if multi else w, true)
			if multi:
				_act("买 10　%s" % NumFmt.fmt(float(int(g["price"]) * 10)), "white", _do_buy.bind(10), not _can_pay(g, 10), w * 0.44 - 12.0)
	_fit_detail()
	VKFx.fade_in(_d_box, 0.0, 0.16)


## 大图吃掉详情栏剩下的高度（内容少的时候中间不空一大片）；地方还宽裕就在属性前面加一枚小标题「属性 //」
func _fit_detail() -> void:
	if _hero == null or not is_instance_valid(_hero) or _det_h < 200.0:
		return
	var w := _dw - 44.0
	var room := _det_h - 44.0 - 12.0 - PK.flow_h(_acts, w, 12.0, 10.0)
	var left := PK.fit_hero(_d_box, _hero, room, 150.0, 290.0, 10.0)
	if _head_node == null and left >= 48.0 and str(_fit_head[0]) != "" and _fit_anchor != null and is_instance_valid(_fit_anchor):
		_head_node = PK.head(str(_fit_head[0]), str(_fit_head[1]))
		_d_box.add_child(_head_node)
		_d_box.move_child(_head_node, _fit_anchor.get_index() + 1)
		PK.fit_hero(_d_box, _hero, room, 150.0, 290.0, 10.0)


## 说明：说明里用分号隔开的几项一项一行，最多三行
func _desc(text: String, w: float) -> Label:
	var l := VK.para_label(text.replace("；", "\n"), 21, w, VK.SOFT)
	l.max_lines_visible = 3
	return l


func _spacer() -> void:
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_d_box.add_child(sp)


func _act(text: String, kind: String, fn: Callable, off: bool, w: float, primary := false) -> void:
	var b := VKButton.make(text, floorf(w), 70.0 if primary else 66.0, kind, 28 if primary else 22)
	if primary:
		b.set("arrow", true)
		b.set("shine", not off)
	PK.fit_button(b, 28 if primary else 22)
	b.disabled = off
	b.pressed.connect(fn)
	_acts.add_child(b)


# ====================================================================
# 操作
# ====================================================================

## 翻到哪一栏：tool / gear / key / alchemy / ring / sell
func goto(cat: String) -> void:
	if not _cat_btns.has(cat):
		return
	if cat == _cat:
		(_cat_btns[cat] as Button).button_pressed = true
		return
	_cat = cat
	_sel = -1
	shell.call("click", 1.1)
	_rebuild(true)
	_scroll.scroll_vertical = 0


func select(i: int) -> void:
	_sel = i
	shell.call("click")
	for k in _tiles.size():
		(_tiles[k] as MetaKit.Tile).set_selected(k == _sel)
	_rebuild_detail()


func _center(c: Control) -> Vector2:
	return c.get_global_transform() * (c.size * 0.5)


## 到账那一下：落点上冒放射线 + 环（挂在壳的飞图标层上，压在顶栏 / 页的上面；没有就挂自己）
func _burst(global_pos: Vector2, col: Color) -> void:
	var host: Control = shell.get("_fx") as Control if shell != null else null
	if host == null or not is_instance_valid(host):
		host = self
	PK.burst_at(host, PK.to_local(host, global_pos), col)


## 做完一件事之后重画，还选着同一格（货架顺序不变）
func _after(keep: int, it: Dictionary, fly_to_bag: bool) -> void:
	var from: Control = _tiles[keep] if keep >= 0 and keep < _tiles.size() else null
	var p0 := _center(from) if from != null else Vector2.ZERO
	_rebuild(false)
	_sel = keep if keep < _goods.size() else -1
	for k in _tiles.size():
		(_tiles[k] as MetaKit.Tile).set_selected(k == _sel)
	_rebuild_detail()
	if fly_to_bag and from != null:
		var chip := _bag_chip
		shell.call("fly", MetaKit.icon(it), p0, _center(chip), func() -> void:
			if is_instance_valid(chip):
				VKFx.pop(chip, 1.12)
				_burst(_center(chip), VK.YELLOW))


## 卖掉：灵石图标从格子飞向右上的灵石牌（壳的灵石数字自己滚）
func _fly_coin(p0: Vector2) -> void:
	var m: Control = shell.get("_money") as Control if shell != null else null
	if m == null or not is_instance_valid(m):
		return
	var to := m.get_global_transform() * Vector2(30.0, m.size.y * 0.5)
	shell.call("fly", UiStyle.icon("lingshi"), p0, to, func() -> void:
		if is_instance_valid(m):
			_burst(to, VK.YELLOW))


## 买 n 个：一个个买（Profile.buy），中途灵石不够 / 仓库满了就停，说一声
func _do_buy(n: int) -> void:
	if _sel < 0:
		return
	var g: Dictionary = _goods[_sel]
	var got := 0
	var e := ""
	for _k in n:
		e = Profile.buy(g["good"])
		if e != "":
			break
		got += 1
	if got == 0:
		shell.call("warn", e)
		return
	_after(_sel, g["item"], true)
	shell.call("sfx", "pickup", -8.0, 1.0)
	if e != "":
		shell.call("warn", "买了 %d 个 · %s" % [got, e])


func _do_craft() -> void:
	if _sel < 0:
		return
	var g: Dictionary = _goods[_sel]
	var e := Profile.craft(g["recipe"])
	if e != "":
		shell.call("warn", e)
		return
	_after(_sel, g["item"], true)
	shell.call("sfx", "ascend", -10.0, 1.2)
	shell.call("ok", "炼成 %s" % str((g["item"] as Dictionary).get("name", "")))


func _do_ring() -> void:
	var e := Profile.upgrade_ring()
	if e != "":
		shell.call("warn", e)
		return
	_after(0, _ring_item(), false)
	if is_instance_valid(_hero):
		_burst(_center(_hero), VK.LIME)
	shell.call("sfx", "pickup", -8.0, 0.9)
	shell.call("ok", "储物戒扩到 %d 格" % Profile.ring_cap())


## 卖出这一叠里的 cnt 件（-1 = 整叠）：古宝以上 / 破境丹先问一句
func _do_sell(cnt: int) -> void:
	if _sel < 0:
		return
	var g: Dictionary = _goods[_sel]
	var it: Dictionary = g["item"]
	var key := str(g["key"])
	var n := int(g["n"]) if cnt < 0 else 1
	var gain := int(it.get("value", 0)) * n
	var go := func() -> void:
		if Profile.in_raid():
			shell.call("warn", Profile.RAID_LOCK)
			return
		var from: Control = _tiles[_sel] if _sel >= 0 and _sel < _tiles.size() else null
		var p0 := _center(from) if from != null else _center(_detail)
		var got := 0
		var left := n
		var st := Profile.stash()
		var j := st.size() - 1
		while j >= 0 and left > 0:
			if Abode._stack_key(st[j]) == key:
				got += Profile.sell(j)
				left -= 1
			j -= 1
		var keep := _sel
		_rebuild(false)
		# 还是同一样东西（一叠卖掉一个）就接着选它
		_sel = keep if keep < _goods.size() and str(_goods[keep].get("key", "")) == key else (0 if not _goods.is_empty() else -1)
		for k in _tiles.size():
			(_tiles[k] as MetaKit.Tile).set_selected(k == _sel)
		_rebuild_detail()
		_fly_coin(p0)
		shell.call("sfx", "pickup", -8.0, 1.3)
		shell.call("ok", "+%s 灵石" % NumFmt.fmt(float(got)))
	if int(it.get("tier", 0)) >= 3 or str(it.get("kind", "")) == "key":
		shell.call("confirm", "%s%s 卖出得 %s 灵石\n确定卖掉吗？" % [str(it.get("name", "")), (" ×%d" % n) if n > 1 else "", NumFmt.fmt(float(gain))], "卖出", go)
	else:
		go.call()


## 一键出售（Profile.sell_junk）：先问一句件数和总价
func _do_bulk() -> void:
	var jp := _junk_preview()
	if int(jp[0]) == 0:
		return
	var go := func() -> void:
		var p0 := _center(_bulk)
		var r := Profile.sell_junk()
		_sel = -1
		_rebuild(true)
		_fly_coin(p0)
		shell.call("sfx", "pickup", -8.0, 1.3)
		shell.call("ok", "卖了 %d 件 · +%s 灵石" % [int(r[0]), NumFmt.fmt(float(r[1]))])
	shell.call("confirm", "凡品法宝、灵材\n一共 %d 件、%s 灵石\n确定全卖掉吗？" % [int(jp[0]), NumFmt.fmt(float(jp[1]))], "全部卖出", go)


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


## 点底下的一键出售（参数留着兼容老自检，不看）
func press_bulk(_src := "") -> bool:
	for c in _bulk.get_children():
		if c is Button and not (c as Button).disabled and not c.is_queued_for_deletion():
			(c as Button).pressed.emit()
			return true
	return false


func cat_key() -> String:
	return _cat


## 货架上第一件名字是 nm 的货（没有 = -1；老自检按 id 找，修仙物品没有 id，用名字）
func find_id(nm: String) -> int:
	for i in _goods.size():
		if str((_goods[i]["item"] as Dictionary).get("name", "")) == nm:
			return i
	return -1
