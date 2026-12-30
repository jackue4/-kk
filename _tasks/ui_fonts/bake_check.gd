extends SceneTree
## PF-182：核对烘好的字形（assets/fonts/msdf_baked.res）和现场算的是否一样：字距、偏移、尺寸、像素逐项比，
## 再往烘好的字库里补几个新字，看补完以后旧字没被盖掉、新字也对。
## 最后照 big_texts.gd 查有没有漏烘的大字：漏一个，K20 上头一回露面就多卡一百多毫秒。
## 用法：godot --headless --path . -s res://_tasks/ui_fonts/bake_check.gd
const MORE := "测试补字甲乙丙丁戊己庚辛壬癸子丑寅卯辰巳午未申酉戌亥天地玄黄宇宙洪荒"


func _initialize() -> void:
	(load("res://scripts/ui_style.gd") as GDScript).set("force_bundled", true)
	var vk: GDScript = load("res://scripts/vivid/vk.gd")
	var bad := 0
	var row: Dictionary = (load("res://assets/fonts/msdf_baked.res") as Resource).get_meta("msdf")
	var texts: Dictionary = (load("res://_tasks/ui_fonts/big_texts.gd") as GDScript).call("texts")
	vk.set("_names_plain", true)      # 照网页那样只认烘好的
	for e: Array in [[vk.call("title"), str(texts["title"])], [vk.call("body"), str(texts["body"])], [vk.call("smiley"), ""],
			[vk.call("body"), str((load("res://_tasks/ui_fonts/big_texts.gd") as GDScript).call("menus")), "res://content/common_cards/textures/msdf_menu.res"],
			[vk.call("body"), str((load("res://_tasks/ui_fonts/big_texts.gd") as GDScript).call("season")), "res://content/common_season/textures/msdf_season.res"]]:
		var src: FontFile = e[0]
		var key := str(src.get_meta("msdf_key", src.resource_path))
		var t0 := Time.get_ticks_usec()
		var baked: FontFile
		if e.size() > 2:
			vk.call("menu_big", load(str(e[2])))
			baked = (vk.get("_menu") as Array)[0]
			key = str(e[2])
			row = {key: 1}
		else:
			baked = vk.call("msdf", src) as FontFile
		var ms := float(Time.get_ticks_usec() - t0) / 1000.0
		var live := FontFile.new()
		for p: String in ["antialiasing", "disable_embedded_bitmaps", "force_autohinter", "hinting", "subpixel_positioning", "keep_rounding_remainders",
				"allow_system_fallback", "modulate_color_glyphs", "opentype_feature_overrides", "multichannel_signed_distance_field", "msdf_pixel_range", "msdf_size"]:
			live.set(p, baked.get(p))
		live.data = src.data
		var sz := Vector2i(int(vk.get("MSDF_SIZE")), 0)
		var old: PackedInt32Array = baked.get_glyph_list(0, sz)
		var ids: Array = Array(old)
		var lost := ""
		for ch: String in str(e[1]):
			var want := baked.get_glyph_index(sz.x, ch.unicode_at(0), 0)
			if want > 0 and not old.has(want) and not lost.contains(ch):
				lost += ch
		if lost != "":
			bad += 1
			print("BAKE_CHECK %s 漏烘 %d 个大字：%s" % [key.get_file(), lost.length(), lost])
		for ch: String in MORE:
			var g := live.get_glyph_index(sz.x, ch.unicode_at(0), 0)
			if g > 0 and not ids.has(g):
				ids.append(g)
		for g: int in ids:
			live.render_glyph(0, sz, g)
			if not old.has(g):
				baked.render_glyph(0, sz, g)
		var diff := 0
		for g: int in ids:
			if baked.get_glyph_advance(0, sz.x, g) != live.get_glyph_advance(0, sz.x, g) or baked.get_glyph_offset(0, sz, g) != live.get_glyph_offset(0, sz, g) \
					or baked.get_glyph_size(0, sz, g) != live.get_glyph_size(0, sz, g) or _cut(baked, sz, g) != _cut(live, sz, g):
				diff += 1
		bad += diff + (0 if row.has(key) and old.size() > 0 else 1)
		print("BAKE_CHECK %s 烘好 %d 字、补 %d 字，不一致 %d，读入 %.1f ms，%d 页" % [key.get_file(), old.size(), ids.size() - old.size(), diff, ms, baked.get_texture_count(0, sz)])
	# 撤掉以后不许还留着那份字
	vk.call("menu_big", null)
	bad += 0 if (vk.get("_menu") as Array).is_empty() and (vk.get("_leans") as Dictionary).is_empty() else 1
	print("BAKE_CHECK ", "PASS" if bad == 0 else "FAIL")
	quit(0 if bad == 0 else 1)


func _cut(f: FontFile, sz: Vector2i, g: int) -> PackedByteArray:
	var r := f.get_glyph_uv_rect(0, sz, g)
	if r.size.x <= 0.0:
		return PackedByteArray()
	return f.get_texture_image(0, sz, f.get_glyph_texture_idx(0, sz, g)).get_region(Rect2i(r)).get_data()
