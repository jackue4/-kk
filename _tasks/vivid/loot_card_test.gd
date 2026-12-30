extends SceneTree
## 大世界拾取卡样张 + 自检（2026-12-29，规范 docs/10_界面设计规范.md 第 5 节「拾取卡」）。不进关卡，约 5 秒：
##   python _tasks/trailer/run_hidden.py . _shots/lootcard --resolution 1600x900 [--rendering-method gl_compatibility] -s res://_tasks/vivid/loot_card_test.gd -- [--tag=名] [--web-fonts]
## 左半边亮底、右半边暗底，各摆电脑一列、手机一列；真的把鼠标移上去 / 按下去各拍一张。
## 图 _shots/preview/lootcard_<名>_{rest,hover,down}.jpg；日志 [lc]，末行 [lc] RESULT 失败 N 项。
const ItemView := preload("res://scripts/item_view.gd")
const Items := preload("res://scripts/raid_items.gd")
const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const RaidHud := preload("res://scripts/raid_hud.gd")

var tag := "d"
var fails := 0
var clicks := 0
var first: Button


func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.get_slice("=", 1)
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
	print("[lc] ", "PASS " if ok else "FAIL ", what)


func wait(s: float) -> void:
	await create_timer(s).timeout


func items() -> Array:
	var g: Dictionary = Items.gear(2, 1, -1, 24, true)
	var g2: Dictionary = Items.gear(4, 3, -1, 60)
	return [Items.mat(3), Items.herb(0), g, g2, Items.mat(0), Items.herb(1), InhDefs.copy_item(str(InhDefs.ids()[0]))]


func column(x: float, y: float, touch: bool, list: Array) -> Array:
	var h: Object = RaidHud.new()
	h.set("touch", touch)
	var sz: Vector2 = h.call("_card_size")
	h.free()
	var out: Array = []
	for i in list.size():
		var b: Button = ItemView.card(list[i], sz, "T" if i == 0 and not touch else "", 0.05 * float(i), not touch, [2, 12, 1][mini(i, 2)], [1580, 2040, 0][mini(i, 2)])
		b.position = Vector2(x, y + float(i) * (sz.y + 6.0))
		root.add_child(b)
		out.append(b)
	return out


func shot(n: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var im := root.get_texture().get_image()
	im.convert(Image.FORMAT_RGB8)
	im.save_jpg(ProjectSettings.globalize_path("res://_shots/preview/lootcard_%s_%s.jpg" % [tag, n]), 0.94)


func mouse(p: Vector2, down: Variant = null) -> void:
	var e: InputEventMouse
	if down == null:
		e = InputEventMouseMotion.new()
	else:
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		mb.pressed = bool(down)
		e = mb
	e.position = p
	e.global_position = p
	root.push_input(e, true)


func _run() -> void:
	var vs := root.get_visible_rect().size
	for i in 2:
		var bg := ColorRect.new()
		bg.color = Color("cfe6f7") if i == 0 else Color("2a4a5c")
		bg.position = Vector2(vs.x * 0.5 * float(i), 0.0)
		bg.size = Vector2(vs.x * 0.5, vs.y)
		root.add_child(bg)
	var list := items()
	for i in 2:
		var x := vs.x * 0.5 * float(i) + 40.0
		var pc := column(x, 40.0, false, list)
		column(x + 380.0, 40.0, true, list)
		if i == 1:
			first = pc[0]
	first.pressed.connect(func() -> void: clicks += 1)
	await wait(0.16)
	await shot("enter")
	await wait(1.6)
	await shot("rest")
	var busy := 0
	for c: Node in root.get_children():
		if c is Button and c.is_processing():
			busy += 1
	check(busy == 0, "进场完全部停下，不再每帧跑（还在跑 %d 张）" % busy)
	var at := first.position + first.size * 0.5
	mouse(at)
	await wait(0.1)
	await shot("hover")
	mouse(at, true)
	await wait(0.1)
	await shot("down")
	mouse(at, false)
	await wait(0.1)
	check(clicks == 1, "点一下只触发一次拾取（%d 次）" % clicks)
	if first.has_method("name_fit"):
		_names()
	print("[lc] RESULT 失败 %d 项" % fails)
	quit(0 if fails == 0 else 1)


## 能出现在卡上的名字全量过一遍：不许省略号，字号不许小到看不清
func _names() -> void:
	var names := {}
	for t in 5:
		names[str(Items.herb(t)["name"])] = true
		names[str(Items.mat(t)["name"])] = true
	for k: String in Items.TOOLS:
		names[str(Items.TOOLS[k][0])] = true
	for sl: String in Items.Gear.D.SLOTS:
		names[Items.Gear.make_name(sl, "")] = true
		for st: String in Items.Gear.D.SET_IDS:
			names[Items.Gear.make_name(sl, st)] = true
	var fj: GDScript = load("res://scripts/fajue/fj_loot.gd")
	for id: Variant in fj.get_script_constant_map().get("ITEM_TIER", {}):
		names[str(fj.call("name_of", {"k": "item", "id": id}))] = true
	for id: Variant in fj.get_script_constant_map().get("XINFA_TIER", {}):
		names[str(fj.call("name_of", {"k": "xinfa", "id": id}))] = true
	for id: Variant in fj.get_script_constant_map().get("HINT_TIER", {}):
		names[str(fj.call("name_of", {"k": "hint", "id": id}))] = true
	var worst := ""
	var low := 99
	var cut: Array = []
	for touch: bool in [false, true]:
		var h: Object = RaidHud.new()
		h.set("touch", touch)
		var sz: Vector2 = h.call("_card_size")
		h.free()
		for n: String in names:
			var c: Button = ItemView.card({"kind": "herb", "name": n, "tier": 0, "value": 1}, sz, "", -1.0, not touch)
			var f: Array = c.call("name_fit")
			if int(f[0]) < low:
				low = int(f[0])
				worst = n
			if bool(f[1]):
				cut.append(n)
			c.free()
	check(cut.is_empty(), "%d 个名字都放得下 %s" % [names.size(), str(cut)])
	check(low >= 16, "名字最小字号 %d（%s）" % [low, worst])
