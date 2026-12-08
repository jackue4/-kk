extends SceneTree
## 「晴空漫画」组件样张：不进游戏，把 scripts/vivid/ 的底 / 按钮 / 条 / 页签 / 签 / 图标 / 卡片 / 动效摆出来截图（调样式用）。
## 用法（要真窗口，走 run_hidden）：
##   python _tasks/trailer/run_hidden.py . _shots/vk --resolution 1600x900 -s res://_tasks/vivid/gallery.gd -- <输出目录> [--web-fonts] [--page=a|b]
## 出 <目录>/vk_gallery_<page>_0.jpg（静）、_1.jpg（动效中途）、_2.jpg（转场盖满前）。

const UiStyle := preload("res://scripts/ui_style.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const VKButton := preload("res://scripts/vivid/vk_button.gd")
const VKBar := preload("res://scripts/vivid/vk_bar.gd")
const VKTabs := preload("res://scripts/vivid/vk_tabs.gd")
const VKBg := preload("res://scripts/vivid/vk_bg.gd")
const VKFx := preload("res://scripts/vivid/vk_fx.gd")
const VKIcons := preload("res://scripts/vivid/vk_icons.gd")

var _n := 0
var _dir := ""
var _page := "a"
var base: Control
var deco: Control
var bars: Array = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	UiStyle.force_bundled = args.has("--web-fonts")
	_dir = args[0] if args.size() > 0 and not str(args[0]).begins_with("--") else ProjectSettings.globalize_path("res://_shots/preview")
	for a in args:
		if a.begins_with("--page="):
			_page = a.get_slice("=", 1)
	base = Control.new()
	base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var th := Theme.new()
	th.default_font = VK.body()
	th.default_font_size = 22
	base.theme = th
	root.add_child(base)
	if _page == "b":
		_build_b()
	else:
		_build_a()


func _build_a() -> void:
	var bg := VKBg.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.block = Rect2(0, 80, 760, 740)
	bg.watermark = "REALM"
	bg.code = "XIUXIAN // UI KIT 01"
	base.add_child(bg)
	deco = Control.new()
	deco.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	deco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	deco.draw.connect(_draw_deco)
	base.add_child(deco)
	# 按钮
	var kinds := ["pink", "blue", "white", "ink", "lime", "glass"]
	for i in kinds.size():
		var b := VKButton.make(["开始战斗", "突破详情", "编队调整", "返回", "领取", "背包"][i], 250.0, 74.0, str(kinds[i]))
		b.position = Vector2(820.0 + float(i % 3) * 262.0, 140.0 + float(i / 3) * 92.0)
		if i == 0:
			b.set("arrow", true)
			b.set("shine", true)
		if i == 4:
			b.set("badge", "GO!")
		if i == 1:
			b.set("dot", true)
		if i == 5:
			b.set("icon_name", "bag")
		base.add_child(b)
	# 页签
	var t := VKTabs.new()
	t.items = ["属性", "关系", "故事"]
	t.current = 0
	t.position = Vector2(830, 340)
	base.add_child(t)
	var t2 := VKTabs.new()
	t2.items = ["全部", "法宝", "丹药", "材料"]
	t2.style = "chip"
	t2.fs = 24
	t2.item_h = 50.0
	t2.current = 1
	t2.position = Vector2(830, 430)
	base.add_child(t2)
	# 条
	var specs := [[VK.BLUE, 0.72, 0, "气血", "8,420"], [VK.PINK, 0.4, 5, "", ""], [VK.TEAL, 0.9, 10, "", ""], [VK.LIME, 0.55, 0, "", ""]]
	for i in specs.size():
		var sp: Array = specs[i]
		var b2 := VKBar.new()
		b2.col = sp[0]
		b2.segs = int(sp[2])
		b2.text_l = str(sp[3])
		b2.text_r = str(sp[4])
		b2.size = Vector2(420.0, 30.0 if i == 0 else 22.0)
		b2.position = Vector2(830.0, 520.0 + float(i) * 44.0)
		base.add_child(b2)
		b2.set_value(float(sp[1]))
		bars.append(b2)
	# 卡片里的数值格
	var cards := Control.new()
	cards.position = Vector2(60, 130)
	cards.size = Vector2(640, 600)
	cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cards.draw.connect(_draw_cards.bind(cards))
	base.add_child(cards)
	# 动效：一行大字
	var kin := VKFx.kinetic(base, "境界突破", Vector2(1280, 760), 84, VK.WHITE, VK.INK, 14, 0.08, 0.3)
	kin.name = "Kin"
	VKFx.rings(base, Vector2(380, 470), VK.LIME, 40.0, 300.0, 4, 0.22, 1.4, 8.0)
	VKFx.burst(base, Vector2(1280, 760), VK.YELLOW, 70.0, 360.0, 24, 1.6)


func _draw_cards(c: Control) -> void:
	var f := VK.title()
	var b := VK.body()
	VK.head_tab(c, Vector2(0, 0), "基础属性", 26, 48.0)
	VK.text(c, f, "BASE PARAMETERS // 04", 270.0, 24.0, 14, Color(1, 1, 1, 0.75))
	var names := ["气血", "攻击", "防御", "灵力"]
	var ens := ["VITALITY", "ATTACK", "DEFENSE", "SPIRIT"]
	var vals := ["8,420", "1,260", "540", "300"]
	var ks := [0.8, 0.94, 0.66, 0.87]
	for i in 4:
		var r := Rect2(Vector2(float(i % 2) * 318.0, 76.0 + float(i / 2) * 128.0), Vector2(300.0, 112.0))
		VK.card(c, r, {"fill": VK.PAPER, "shadow": Color(VK.INK, 0.16), "shadow_off": Vector2(5, 6), "stripe": VK.BLUE if i != 1 else VK.PINK, "stripe_w": 6.0})
		VKIcons.draw(c, ["heart", "sword", "shield", "drop"][i], Rect2(r.position + Vector2(22, 20), Vector2(26, 26)), VK.INK, VK.PINK)
		VK.text(c, b, names[i], r.position.x + 58.0, r.position.y + 30.0, 22, VK.INK)
		VK.text(c, f, ens[i], r.position.x + 58.0, r.position.y + 54.0, 13, VK.MUTE)
		VK.text(c, f, vals[i], r.end.x - 18.0, r.position.y + 40.0, 40, VK.INK, 2)
		var br := Rect2(r.position + Vector2(22, 80), Vector2(r.size.x - 44.0, 10.0))
		c.draw_rect(br, VK.BLUE_L)
		c.draw_rect(Rect2(br.position, Vector2(br.size.x * float(ks[i]), br.size.y)), VK.BLUE if i != 1 else VK.PINK)
		if i == 1:
			VK.outline(c, VK.cut(r), VK.PINK, 3.0)
			VK.tag(c, Vector2(r.end.x - 64.0, r.position.y - 12.0), "TOP", VK.PINK, VK.WHITE, 14)
	# 图标墙
	var icons := ["bag", "shop", "realm", "inherit", "draw", "codex", "fajue", "back", "settings", "mail", "lingshi", "power",
			"heart", "drop", "sword", "shield", "lock", "star", "map", "exit", "skull", "clock", "chest", "user", "flag", "eye", "trophy", "gift", "fist", "flame", "wave", "check"]
	for i in icons.size():
		var p := Vector2(float(i % 8) * 76.0, 350.0 + float(i / 8) * 64.0)
		VK.card(c, Rect2(p, Vector2(62, 54)), {"fill": VK.WHITE, "shadow": Color(VK.INK, 0.1), "shadow_off": Vector2(3, 4)})
		VKIcons.draw(c, str(icons[i]), Rect2(p + Vector2(15, 9), Vector2(34, 34)), VK.BLUE, VK.PINK)


func _draw_deco() -> void:
	var f := VK.title()
	VK.text(deco, f, "角色属性", 70.0, 44.0, 44, VK.INK)
	VK.text(deco, f, "XIUXIAN // UNIT 01", 270.0, 38.0, 15, VK.BLUE)
	VK.rule(deco, Vector2(270.0, 56.0), Vector2(1500.0, 56.0))
	VK.tag(deco, Vector2(820, 80), "SSR", VK.YELLOW, VK.INK, 16)
	VK.tag(deco, Vector2(880, 80), "通天灵宝", VK.ORANGE, VK.WHITE, 16)
	VK.tag(deco, Vector2(990, 80), "主线", VK.INK, VK.WHITE, 16)
	VK.slashes(deco, Vector2(1080, 80), 26.0)
	VK.dots(deco, Rect2(1180, 82, 120, 24), 8.0, 1.4)


func _build_b() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.4, 0.6, 0.85)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	base.add_child(bg)
	var bg2 := ColorRect.new()
	bg2.color = Color(0.32, 0.56, 0.3)
	bg2.position = Vector2(0, 450)
	bg2.size = Vector2(1600, 450)
	base.add_child(bg2)
	VKFx.transition(base, func() -> void: pass, [], 0.6, 0.4, 0.6)


func _process(_dt: float) -> bool:
	_n += 1
	if _n == 6:
		for b in bars:
			(b as VKBar).set_value((b as VKBar).k - 0.25)
	var shots := {14: 0, 40: 1} if _page == "a" else {12: 0, 24: 1, 40: 2}
	if shots.has(_n):
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		var out := _dir.path_join("vk_gallery_%s_%d.jpg" % [_page, int(shots[_n])])
		img.save_jpg(out, 0.9)
		print("saved ", out)
	return _n >= 44
