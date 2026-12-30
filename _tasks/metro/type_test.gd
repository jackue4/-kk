extends "res://_tasks/metro/ui_case.gd"
## 斜体大字（VK.big + 笔里推斜）：一个字形都不许现算、不许留下几百号的位图页、样子和真的斜体对得上。一律照网页那样只认烘好的。
## --part=words 传承名、报幕、写死的斜体字挨个画 / pages 真的页上换十枚传承、翻商店 / pass 都市计划的弹窗和三栏、任务页 / clean 关页放手、回城清干净 / look 和真斜体比画面（要窗口）/ 不给 = 全走

const Inh := preload("res://scripts/inherit/inherit_defs.gd")
const Ws := preload("res://scripts/weapon_skin/ws.gd")
const Type := preload("res://scripts/metro/mt_type.gd")
const FontCache := preload("res://scripts/pf104_font_cache.gd")
const VK := K.VK
const Cap := K.Cap
const MENU := "res://content/common_cards/textures/msdf_menu.res"
const TALL := 100                # 这么大的位图字，一页就是一两兆


func cases() -> void:
	name_ = "type"
	VK._names_plain = true
	VK.msdf(VK.body())
	VK.msdf(VK.title())
	need(VK._baked_has.size() == 2, "烘好的大字没读进来")
	if part in ["", "words"]:
		await words()
	if part in ["", "pages"]:
		await pages()
	if part in ["", "pass"]:
		await passes()
	if part in ["", "clean"]:
		await clean()
	if part in ["", "look"] and not check:
		await look()


# ==================================================================== 数字形
func files() -> Array[FontFile]:
	var out: Array[FontFile] = []
	for t: Font in VK._msdf.values():
		if t is FontFile:
			out.append(t)
	if not VK._menu.is_empty():
		out.append(VK._menu[0])
	return out


## 现在一共有多少个大字的字形。空格不算：没有笔画，现算不花时间
func glyphs() -> int:
	var n := 0
	for t in files():
		var space := t.get_glyph_index(VK.MSDF_SIZE, 32, 0)
		for ci in t.get_cache_count():
			for sz: Vector2i in t.get_size_cache_list(ci):
				for g: int in t.get_glyph_list(ci, sz):
					n += 1 if g != space else 0
	return n


## 正文、标题两份位图字里留着几号的贴图。斜体在同一份里另占一套，也数进来
func bitmaps(from: int) -> Array:
	var out: Array = []
	for t: FontFile in [VK.body(), VK.title()]:
		for ci in t.get_cache_count():
			for sz: Vector2i in t.get_size_cache_list(ci):
				if sz.x >= from and t.get_texture_count(ci, sz) > 0:
					out.append([ci, sz.x, t.get_texture_count(ci, sz)])
	return out


## 真的斜体大字：另开一份字现算，不和页上用的混在一起
func real() -> Font:
	var v := VK._twin_var(Cap.slant() as FontVariation)
	v.base_font = VK._twin_file(VK.body() as FontFile)
	return v


func cell(paint: Callable, r := Rect2(0, 0, 1600, 900)) -> K.Cell:
	var c := K.Cell.new()
	c.paint = paint
	c.position = r.position
	c.size = r.size
	c.pivot_offset = r.size * 0.5
	root.add_child(c)
	return c


# ==================================================================== 每个字
## 源码里写死的斜体大字：报幕那两行、办成了的标题、VK.big(Cap.slant(), "…")
func written() -> Array:
	var out: Array = []
	for dir: String in ["loadout", "shop", "metro"]:
		for file in DirAccess.get_files_at("res://scripts/" + dir):
			if not file.ends_with(".gd"):
				continue
			var src := FileAccess.get_file_as_string("res://scripts/%s/%s" % [dir, file])
			for m in RegEx.create_from_string("\"([^\"%\\n]+／)\"").search_all(src):
				out.append(m.get_string(1))
			for m in RegEx.create_from_string("slant\\(\\), \"([^\"%]+)\"").search_all(src):
				out.append(m.get_string(1))
			for m in RegEx.create_from_string("(?:return|_res =) \\{\"title\": (\"[^,}\\n]+)").search_all(src):
				for s in RegEx.create_from_string("\"([^\"]+)\"").search_all(m.get_string(1)):
					out.append(s.get_string(1))
					out.append(s.get_string(1).trim_suffix("！") + "／")      # 结果那面的报幕没另写就用标题
	return out


func words() -> void:
	VK.menu_big(load(MENU))
	var list := written()
	need(list.size() >= 25, "源码里只找到 %d 句报幕和标题，写法变了，这里跟着改" % list.size())
	for id: String in Inh.ids():
		if Inh.playable(id):
			list.append(Inh.name_of(id) + "／")
	for k: Dictionary in Ws.SKINS.values():
		list.append(str(k["name"]))
	list.append_array(["+0123456789", "×1234567890.", "0 级开放"])
	var now := [""]
	var c := cell(func(pen: K.HK.Pen, _sz: Vector2, _c: K.Cell) -> void:
		var f := VK.big(Cap.slant(), now[0])
		for i in 3:
			pen.text(f, now[0], 800.0, 200.0 + 200.0 * i, [58, 198, 436][i], Color.WHITE, i, 14 * (i % 2), K.INK))
	await process_frame
	for s: String in list:
		var was := glyphs()
		var draws := K.Cell.draws
		now[0] = s
		c.queue_redraw()
		await process_frame
		need(K.Cell.draws > draws, "没画出来")
		need(VK.big(Cap.slant(), s).has_meta(VK.LEAN), "「%s」有字没烘，退回位图了" % s)
		need(glyphs() == was, "「%s」现算了 %d 个字形" % [s, glyphs() - was])
	need(bitmaps(VK.BIG_FS).is_empty(), "画距离场大字，位图也留了 %s" % str(bitmaps(VK.BIG_FS)))
	c.free()
	# 字宽和真斜体一样，排版才不会动
	var slow := real()
	for s: String in list:
		for fs: int in [58, 213]:
			var d := absf(VK.text_w(VK.big(Cap.slant(), s), s, fs) - VK.text_w(slow, s, fs))
			need(d < 0.01, "「%s」%d 号宽差了 %.2f" % [s, fs, d])
	# 直接画画布的、Label 不会推斜，拿到的得是自己就斜的字
	var l := Label.new()
	l.text = "满了"
	l.add_theme_font_override(&"font", Cap.slant())
	l.add_theme_font_size_override(&"font_size", 60)
	root.add_child(l)
	await secs(0.05)
	need(l.get_theme_font(&"font") == Cap.slant(), "Label 换成了不会自己斜的字")
	l.free()
	var bare := Control.new()
	bare.draw.connect(func() -> void: VK.text(bare, Cap.slant(), "满了", 200.0, 200.0, 61, Color.WHITE))
	root.add_child(bare)
	await secs(0.05)
	need(bitmaps(61).any(func(e: Array) -> bool: return e[0] > 0 and e[1] == 61), "VK.text 直接画画布，用了不会自己斜的字")
	bare.free()
	VK.menu_big(null)


# ==================================================================== 真的页
func pages() -> void:
	f.rich()
	need(f.bind(), "假账号没被收下")
	open("res://scripts/loadout/lo_page.gd", "grow:jingang_fozhang")
	for i in 600:
		await process_frame
		if bool(page.call("settled")):
			break
	await secs(0.3)
	need(not VK._menu.is_empty(), "页上那份大字没拿到")
	var was := glyphs()
	var ids: Array = pane().get("_ids")
	need(ids.size() >= 10, "假账号的传承不够十枚")
	for i in 10:
		pane().call("pick", str(ids[(i + 1) % ids.size()]))
		await secs(0.25)
	for t: String in ["skills", "wake", "stats"]:
		page.call("on_tab", t)
		await secs(0.25)
	need(glyphs() == was, "换十枚传承现算了 %d 个字形" % (glyphs() - was))
	need(bitmaps(TALL).is_empty(), "换十枚传承留下了大位图 [第几套, 几号, 几页] %s" % str(bitmaps(TALL)))
	await shut_page()
	open("res://scripts/shop/sh_page.gd")
	await secs(1.0)
	was = glyphs()
	for t: String in ["gear", "order", "blade", "tool"]:
		await click("cat:" + t)
		await secs(0.3)
	need(glyphs() == was, "翻商店现算了 %d 个字形" % (glyphs() - was))
	need(bitmaps(TALL).is_empty(), "翻商店留下了大位图 %s" % str(bitmaps(TALL)))
	var hold: WeakRef = weakref(VK._menu[0])
	await shut_page()
	await secs(0.2)
	need(VK._menu.is_empty() and VK._leans.is_empty(), "关了页，那份大字没撤干净")
	need(hold.get_ref() == null, "关了页还有人拿着那份大字")
	f.unbind()


## 都市计划有自己那份大字：三栏、购买页、每种弹窗都开一遍，不许现算、不许退回位图（原来退回去，全开一遍留下 9 MB）
func passes() -> void:
	f.rich()
	f.level(12, 4)
	need(f.bind(), "假账号没被收下")
	var none := glyphs()
	var p: CanvasLayer = (load("res://scripts/season/sp_page.gd") as GDScript).new()
	root.add_child(p)
	await secs(1.2)
	var was := glyphs()
	need(was > none, "都市计划那份大字没拿到")
	for t: String in ["tab1", "tab2", "tab0", "shop"]:
		p.call("tap", t)
		await secs(0.7)
	var st: Dictionary = p.get("_s")
	for go: Callable in [
			func(m: Object) -> void: m.call("show_gain", [["d", "", 300], ["c", "", 41000]], 0),
			func(m: Object) -> void: m.call("show_level", st, 12, 25),
			func(m: Object) -> void: m.call("show_unlock", st, 1, 12, 12),
			func(m: Object) -> void: m.call("show_unlock", st, 2, 12, 22),
			func(m: Object) -> void: m.call("show_intro", st),
			func(m: Object) -> void: m.call("show_levels", st),
			func(m: Object) -> void: m.call("show_rules", st),
			func(m: Object) -> void: m.call("show_cashier", {"id": "0", "sku": "lv", "n": 5, "fen": 3000})]:
		go.call(p.call("_pop"))
		await secs(0.9)
	need(glyphs() == was, "都市计划现算了 %d 个字形" % (glyphs() - was))
	need(bitmaps(VK.BIG_FS).is_empty(), "都市计划留下了大位图 %s" % str(bitmaps(VK.BIG_FS)))
	p.queue_free()
	await secs(0.2)
	need(VK._menu.is_empty() and glyphs() == none, "关了都市计划，那份大字没撤干净")
	var q: CanvasLayer = (load("res://scripts/dailyquest/dq_page.gd") as GDScript).new()
	root.add_child(q)
	await secs(1.0)
	q.call("_popup").call("show_gain", [36, 1500, 20])
	await secs(0.9)
	need(glyphs() == none and bitmaps(VK.BIG_FS).is_empty(), "任务页现算了 %d 个字形，大位图 %s" % [glyphs() - none, str(bitmaps(VK.BIG_FS))])
	q.queue_free()
	await secs(0.2)
	f.unbind()


# ==================================================================== 清
func clean() -> void:
	VK.menu_big(load(MENU))
	var t := Type.new()
	t.size = Vector2(1600, 300)
	root.add_child(t)
	t.setup("金刚佛掌／", 240, Color.WHITE, 60.0)
	await secs(0.1)
	var hold: WeakRef = weakref(VK._menu[0])
	VK.menu_big(null)
	need(hold.get_ref() == null, "滚动大字还拿着撤掉的那份字")
	# 撤了以后没烘的退回位图，还是斜的；再给一份又换回来
	t.setup("天羽剑诀／", 240, Color.WHITE, 60.0)
	await secs(0.1)
	need(VK.big(Cap.slant(), "天羽剑诀／") == Cap.slant() and not bitmaps(TALL).is_empty(), "没烘的大字没有退回位图斜体")
	VK.big_miss.erase("天")          # 故意的，别报成漏烘
	# 回城：斜体那套位图也要清，常驻那份烘好的一个都不能少
	var was := glyphs()
	FontCache._clear_for_platform(root.get_child(0), true)
	need(bitmaps(1).filter(func(e: Array) -> bool: return e[0] > 0).is_empty(), "回城没清掉斜体的位图 %s" % str(bitmaps(1)))
	need(glyphs() == was, "回城把烘好的大字清掉了 %d 个" % (was - glyphs()))
	t.free()


# ==================================================================== 看
## 同样几笔，一遍用真斜体（现算）、一遍用推斜的，缩到八分之一再比：半个像素的出入看不见，摆错、没斜、斜反了都躲不掉
func look() -> void:
	VK.menu_big(load(MENU))
	var use := [null]
	var paint := func(pen: K.HK.Pen, sz: Vector2, _c: K.Cell) -> void:
		pen.poly(Cap.rr(Rect2(Vector2.ZERO, sz), 26.0), K.BLACK)
		for i in 3:
			var s: String = ["金刚佛掌", "满了", "+12"][i]
			var fnt: Font = use[0] if use[0] != null else VK.big(Cap.slant(), s)
			var fs: int = [110, 84, 78][i]
			var at := Vector2([30.0, sz.x * 0.5, sz.x - 30.0][i], 70.0 + 95.0 * i)
			pen.text(fnt, s, at.x + 5.0, at.y + 6.0, fs, Color(K.HOT, 0.6), i)
			var w := pen.text(fnt, s, at.x, at.y, fs, Color.WHITE, i, [0, 10, 14][i], K.ACC)
			if i == 0:
				K.flat(pen, "旁边", at.x + w + 12.0, at.y, 26, K.GO)      # 推完要摆回原样，后面的字不能跟着歪
	var cells: Array[K.Cell] = []
	for i in 4:
		cells.append(cell(paint, Rect2(60.0 + 800.0 * (i % 2), 40.0 + 430.0 * floorf(i / 2.0), 640.0, 340.0)))
	cells[1].turn = 0.3
	cells[2].zoom = Vector2(1.2, 0.7)
	cells[2].turn = -0.15
	cells[3].slip = Vector2(24.0, 10.0)
	cells[3].zoom = Vector2(0.6, 0.6)
	var ims: Array[Image] = []
	for fnt: Font in [real(), null]:
		use[0] = fnt
		for c in cells:
			c.queue_redraw()
		await secs(0.05)
		await snap("real" if fnt != null else "lean", 0.05)
		await RenderingServer.frame_post_draw
		var im := root.get_texture().get_image()
		im.convert(Image.FORMAT_RGB8)
		for i in 3:
			im.shrink_x2()
		ims.append(im)
	var d: Dictionary = ims[0].compute_image_metrics(ims[1], false)
	print("[type] 和真斜体差 %s" % str(d))
	need(float(d["max"]) < 40.0, "推斜的和真斜体对不上，最大差 %.0f" % float(d["max"]))
	for c in cells:
		c.free()
	VK.menu_big(null)
