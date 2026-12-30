extends SceneTree
## PF-137：把开机到大厅用到的大字（距离场字形）离线烘好，存成 assets/fonts/msdf_baked.res，网页运行时由 vk.gd 直接贴上。
## 为什么：距离场要按笔画逐像素算，PC 上一个毛笔字约 9 ms，网页单线程慢近十倍，开机约 300 个字，黑鲨 4S 上要 20 秒左右。
## 做法：用随包字体把主场景按手机档真跑一遍，等传承页预排（glyph_prime）和大厅招牌都排完，把引擎刚算好的字形和贴图原样导出，
## 所以和现场算的逐像素一样。改了字体、招牌文字或传承页大字后重跑；忘了重跑也只是那几个新字现场算，不会缺字。
## PF-182（2026-12-23）：默认只烘界面用的圆润粗体（正文、标题两套）和伤害数字的斜体，开机、大厅、名牌、连击数和涩谷怪名都在内；
## 毛笔字和补字字体要加 --all（主包会大两三 MiB，补字字体的加粗字距有误差，见 docs/性能优化/2026-12-17-资源分包实测.md）。
## UI-01（2026-12-29）：备战、商店那几页的大字另存一份 content/common_cards/textures/msdf_menu.res，开页才读、关页就撤；都市计划那十几个字同样存在 content/common_season。
## 一定要带 --rendering-method gl_compatibility：桌面那一档会把一大堆网页上用不着的字也烘进来，文件大三倍。
## 用法：godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 -s res://_tasks/ui_fonts/bake_msdf.gd -- --web-tier --quality=none --max-lv --msdf-live
## 只改了 big_texts.gd 的 menus() / season()：godot --headless --path . -s res://_tasks/ui_fonts/bake_msdf.gd -- --msdf-live --menus，不开游戏，只重烘内容包那两份，几秒就好
const OUT := "res://assets/fonts/msdf_baked.res"
const OUT_PACK := {"menus": "res://content/common_cards/textures/msdf_menu.res", "season": "res://content/common_season/textures/msdf_season.res"}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	(load("res://scripts/ui_style.gd") as GDScript).set("force_bundled", true)
	var ok := true
	if not OS.get_cmdline_user_args().has("--menus"):
		ok = await _hall()
	for which: String in OUT_PACK:
		ok = _menus(which) and ok
	quit(0 if ok and not _bad else 1)


## 常驻那份：开机到大厅真跑一遍
func _hall() -> bool:
	change_scene_to_file("res://scenes/main.tscn")
	var vk: GDScript = load("res://scripts/vivid/vk.gd")
	var t0 := Time.get_ticks_msec()
	var last := 0
	var calm := 0
	while Time.get_ticks_msec() - t0 < 150000 and calm < 900:
		await process_frame
		var n := 0
		for f: Variant in (vk.get("_msdf") as Dictionary).values():
			if f is FontFile:
				for ci in (f as FontFile).get_cache_count():
					for sz: Vector2i in (f as FontFile).get_size_cache_list(ci):
						n += (f as FontFile).get_glyph_list(ci, sz).size()
		calm = calm + 1 if n == last and n > 0 else 0
		last = n
	# 开机这一遍没画到、但进图或打起来会用到的大字：清单在 big_texts.gd
	var more: Dictionary = (load("res://_tasks/ui_fonts/big_texts.gd") as GDScript).call("texts")
	_more(vk.call("title"), str(more["title"]))
	_more(vk.call("body"), str(more["body"]))
	var all := OS.get_cmdline_user_args().has("--all")
	var out := {}
	var twins: Dictionary = vk.get("_msdf")
	for src: Variant in twins:
		if not (src is FontFile and twins[src] is FontFile):
			continue
		var key := str((src as FontFile).get_meta("msdf_key", (src as FontFile).resource_path))
		if key.is_empty():
			continue
		var caches := _dump(twins[src] as FontFile, key)
		if not all and key not in [str(vk.get("TITLE_KEY")), str(vk.get("ROUND_FILE")), str(vk.get("SMILEY_FILE"))]:
			continue
		out[key] = {"data": hash((src as FontFile).data), "caches": caches}
	return _save(OUT, out) and not out.is_empty()


## 备战、商店那几页和都市计划的大字各自单独一份字，装进内容包（vk.gd 的 menu_big）
func _menus(which: String) -> bool:
	var vk: GDScript = load("res://scripts/vivid/vk.gd")
	var body := vk.call("body") as FontFile
	var one := vk.call("_twin_file", body) as FontFile
	for ch: String in str((load("res://_tasks/ui_fonts/big_texts.gd") as GDScript).call(which)):
		var g := one.get_glyph_index(int(vk.get("MSDF_SIZE")), ch.unicode_at(0), 0)
		if g > 0:
			one.render_glyph(0, Vector2i(int(vk.get("MSDF_SIZE")), 0), g)
	var bkey := str(body.get_meta("msdf_key", body.resource_path))
	return _save(str(OUT_PACK[which]), {bkey: {"data": hash(body.data), "caches": _dump(one, which)}})


var _bad := false

## 一份字里现成的字形和贴图，原样倒出来
func _dump(f: FontFile, key: String) -> Array:
	var caches: Array = []
	for ci in f.get_cache_count():
		var sizes: Array = []
		for sz: Vector2i in f.get_size_cache_list(ci):
			var pages: Array = []
			for i in f.get_texture_count(ci, sz):
				var im := f.get_texture_image(ci, sz, i)
				var packed := im.save_webp_to_buffer(false)      # 无损，约是直接存的三分之一；透明处的颜色也要一模一样
				var back := Image.new()
				if back.load_webp_from_buffer(packed) != OK or back.get_format() != im.get_format() or back.get_data() != im.get_data():
					push_error("[msdf] 第 %d 页压缩后对不上" % i)
					_bad = true
				pages.append([packed, f.get_texture_offsets(ci, sz, i)])
			var glyphs: Array = []
			for g: int in f.get_glyph_list(ci, sz):
				glyphs.append([g, f.get_glyph_advance(ci, sz.x, g), f.get_glyph_offset(ci, sz, g), f.get_glyph_size(ci, sz, g),
					f.get_glyph_uv_rect(ci, sz, g), f.get_glyph_texture_idx(ci, sz, g)])
			sizes.append([sz, pages, glyphs])
			print("[msdf] %s 第 %d 套 %s：%d 页 %d 字" % [key.get_file(), ci, sz, pages.size(), glyphs.size()])
		caches.append([f.get_embolden(ci), f.get_transform(ci), f.get_face_index(ci), f.get_variation_coordinates(ci), sizes])
	return caches


func _save(to: String, rows: Dictionary) -> bool:
	var vk: GDScript = load("res://scripts/vivid/vk.gd")
	var res := Resource.new()
	res.set_meta("msdf", rows)
	res.set_meta("size", int(vk.get("MSDF_SIZE")))
	res.set_meta("range", int(vk.get("MSDF_RANGE")))
	var err := ResourceSaver.save(res, to)
	print("[msdf] 存盘 %s %s，%d 款字体，%d 字节" % [to.get_file(), error_string(err), rows.size(), FileAccess.get_file_as_bytes(to).size()])
	return err == OK


func _more(src: Font, text: String) -> void:
	var vk: GDScript = load("res://scripts/vivid/vk.gd")
	var ts := TextServerManager.get_primary_interface()
	for ch: String in text:
		var line := TextLine.new()
		line.add_string(ch, vk.call("msdf", src) as Font, int(vk.get("MSDF_SIZE")))
		for g: Dictionary in ts.shaped_text_get_glyphs(line.get_rid()):
			var rid: RID = g["font_rid"]
			if rid.is_valid() and ts.font_is_multichannel_signed_distance_field(rid) and int(g["index"]) > 0:
				ts.font_render_glyph(rid, Vector2i(int(vk.get("MSDF_SIZE")), 0), int(g["index"]))
