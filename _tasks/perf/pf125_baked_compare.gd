extends SceneTree
## 只在已有离线字库的隔离工程内运行。比较同一字体的两个独立距离场缓存，避免把字形读回差异直接当作排版差异。
## godot --path . --rendering-method gl_compatibility -s res://_tasks/perf/pf125_baked_compare.gd -- --web-tier
const VK := preload("res://scripts/vivid/vk.gd")
const Style := preload("res://scripts/ui_style.gd")
var ts := TextServerManager.get_primary_interface()
var checked := 0
var body_checked := 0
var brush_checked := 0
var differences := 0
var errors := 0


func _initialize() -> void:
	_run.call_deferred()


func _variant(base: FontFile, c: Array) -> FontVariation:
	# 变体在真实使用时由字体查找对应缓存，若回填错了索引也应当暴露。
	var f := FontVariation.new()
	f.base_font = base
	f.variation_embolden = c[0]
	f.variation_transform = c[1]
	f.variation_face_index = c[2]
	f.variation_opentype = c[3]
	return f


func _layout(f: Font, text: String, size: int, width: float) -> Array:
	# 用实际整行量宽和文字服务折行，覆盖加粗后字宽恰好跨过一行边界的情形。
	var p := TextParagraph.new()
	p.break_flags = TextServer.BREAK_GRAPHEME_BOUND
	p.width = width
	p.add_string(text, f, size)
	var result := [f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size), p.get_size()]
	for i in p.get_line_count():
		result.append(p.get_line_range(i))
	return result


func _pixels(rid: RID, sz: Vector2i, g: int) -> PackedByteArray:
	# 现场生成顺序可能不同，比较各自坐标下的字形像素，不要求图集页号和坐标相同。
	var rect := Rect2i(ts.font_get_glyph_uv_rect(rid, sz, g))
	var page := ts.font_get_glyph_texture_idx(rid, sz, g)
	if not rect.has_area() or page < 0 or page >= ts.font_get_texture_count(rid, sz):
		return PackedByteArray()
	var im := ts.font_get_texture_image(rid, sz, page)
	return im.get_region(rect).get_data()


func _compare(path: String, c: Array, entry: Array, baked: FontVariation, live: FontVariation) -> void:
	var a: RID = baked.get_rids()[0]
	var b: RID = live.get_rids()[0]
	var sz: Vector2i = entry[0]
	var rows: Array = entry[2]
	# 先拍初值。读取 advance 会触发缺字现场生成，先读会掩盖烘焙页或字形缺失。
	var existing := ts.font_get_glyph_list(a, sz)
	var pages := ts.font_get_texture_count(a, sz)
	var expect_pages: int = entry[1].size()
	var missing := 0
	var ink := 0
	var pixel_diff := 0
	var metric_diff := 0
	var adv_diff := 0
	var max_dx := 0.0
	var sample := ""
	var layout_diff := 0
	var layouts: Array = []
	if a == b or not ts.font_get_glyph_list(b, sz).is_empty():
		push_error("PF125B 现场对照缓存不独立 " + path)
		errors += 1
		return
	for row: Array in rows:
		var g: int = row[0]
		if not existing.has(g):
			missing += 1
			continue
		var da := ts.font_get_glyph_advance(a, sz.x, g)
		var db := ts.font_get_glyph_advance(b, sz.x, g)
		if not da.is_equal_approx(db):
			adv_diff += 1
			if absf(da.x - db.x) > absf(max_dx):
				max_dx = da.x - db.x
		if not ts.font_get_glyph_offset(a, sz, g).is_equal_approx(ts.font_get_glyph_offset(b, sz, g)) \
				or not ts.font_get_glyph_size(a, sz, g).is_equal_approx(ts.font_get_glyph_size(b, sz, g)):
			metric_diff += 1
		var px := _pixels(b, sz, g)
		if px != _pixels(a, sz, g):
			pixel_diff += 1
		if px.is_empty():
			continue
		ink += 1
		var cp := ts.font_get_char_from_glyph_index(b, sz.x, g)
		if cp > 32 and sample.length() < 24 and ts.font_get_glyph_index(b, sz.x, cp, 0) == g:
			sample += String.chr(cp)
	if not sample.is_empty():
		# 只排本变体已烘焙且可反查的字，避免未烘字或后备字体干扰加粗对照。
		while sample.length() < 12:
			sample += sample
		for size: int in [48, 60, 136]:
			var width := live.get_string_size(sample.left(6), HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
			var l := _layout(live, sample, size, width)
			var r := _layout(baked, sample, size, width)
			if l != r:
				layout_diff += 1
			layouts.append([size, width, l, r])
	if pages != expect_pages or existing.size() != rows.size() or missing + pixel_diff + metric_diff + adv_diff + layout_diff > 0:
		differences += 1
	checked += rows.size() - missing
	if path == Style.BODY_FILE and is_equal_approx(float(c[0]), 0.45) and not layouts.is_empty():
		body_checked += ink
	# 只给单独、非空、实际装齐且量过排版的毛笔组豁免正文要求，数值和像素差异仍按原规则报错。
	if path == Style.BRUSH_WEB_FILE and missing == 0 and existing.size() == rows.size() and pages == expect_pages and not layouts.is_empty():
		brush_checked += ink
	print("PF125B row ", JSON.stringify({"path": path, "strength": c[0], "size": sz, "glyphs": rows.size(),
			"loaded": existing.size(), "missing": missing, "ink": ink, "pages_expected_baked_live": [expect_pages, pages, ts.font_get_texture_count(b, sz)],
			"pixel_diff": pixel_diff, "metric_diff": metric_diff, "advance_diff": adv_diff, "max_signed_dx": max_dx,
			"layout_diff": layout_diff, "sample": sample, "size_width_live_baked": layouts}))


func _brush_row(res: Resource, full: bool) -> Dictionary:
	# 只有已知字体、相同距离场参数及单套无加粗缓存才允许单独对照，防止把错误或不完整资源当作通过。
	if res == null or res.get_meta("size", 0) != VK.MSDF_SIZE or res.get_meta("range", 0) != VK.MSDF_RANGE:
		return {}
	var table: Variant = res.get_meta("msdf", {})
	if not table is Dictionary or not table.has(Style.BRUSH_WEB_FILE):
		return {}
	if (full and not table.has(Style.BODY_FILE)) or (not full and table.size() != 1):
		return {}
	var src := load(Style.BRUSH_WEB_FILE) as FontFile
	var row: Variant = table[Style.BRUSH_WEB_FILE]
	if src == null or not row is Dictionary or row.get("data") != hash(src.data):
		return {}
	var caches: Variant = row.get("caches")
	if not caches is Array or caches.size() != 1:
		return {}
	var c: Variant = caches[0]
	if not c is Array or c.size() != 5 or c[0] != 0.0 or not c[4] is Array or c[4].size() != 1:
		return {}
	var e: Variant = c[4][0]
	if not e is Array or e.size() != 3 or e[0] != Vector2i(VK.MSDF_SIZE, 0):
		return {}
	if not e[1] is Array or e[1].is_empty() or not e[2] is Array or e[2].is_empty():
		return {}
	for page: Variant in e[1]:
		if not page is Array or page.size() != 2 or not page[0] is Image or page[0].is_empty() \
				or not page[1] is PackedInt32Array or page[1].size() % 4 != 0:
			return {}
	var seen := {}
	var has_ink := false
	for g: Variant in e[2]:
		if not g is Array or g.size() != 6 or not g[0] is int or seen.has(g[0]) or not g[4] is Rect2 or not g[5] is int:
			return {}
		if not g[1] is Vector2 or not g[2] is Vector2 or not g[3] is Vector2:
			return {}
		if g[4].has_area():
			if g[5] < 0 or g[5] >= e[1].size() or not Rect2i(Vector2i.ZERO, e[1][g[5]][0].get_size()).encloses(Rect2i(g[4])):
				return {}
			has_ink = true
		seen[g[0]] = true
	return row if has_ink else {}


func _make_brush(path: String) -> bool:
	# 仅显式指定外部完整资源时建立隔离样本，不修改来源，也不替换已有目标。
	var dest := VK.MSDF_BAKED
	if not path.is_absolute_path() or path.contains("://") or path.get_extension().to_lower() != "res" \
			or not FileAccess.file_exists(path) or FileAccess.file_exists(dest) or ResourceLoader.exists(dest):
		return false
	var source := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	var row := _brush_row(source, true)
	if row.is_empty():
		return false
	var only := {}
	only[Style.BRUSH_WEB_FILE] = row
	var target := Resource.new()
	target.set_meta("msdf", only)
	target.set_meta("size", VK.MSDF_SIZE)
	target.set_meta("range", VK.MSDF_RANGE)
	return not FileAccess.file_exists(dest) and ResourceSaver.save(target, dest, ResourceSaver.FLAG_COMPRESS) == OK


func _run() -> void:
	Style.force_bundled = true
	var args := OS.get_cmdline_user_args()
	var brush_only := args.has("--pf125-brush-only")
	if not VK.pf10d_enabled() or args.has("--msdf-live"):
		push_error("PF125B 需要启用距离场和烘焙回填")
		quit(2)
		return
	var sources := PackedStringArray()
	for arg: String in args:
		if arg.begins_with("--pf125-brush-from="):
			sources.append(arg.trim_prefix("--pf125-brush-from="))
	if not sources.is_empty() and (not brush_only or sources.size() != 1 or not _make_brush(sources[0])):
		push_error("PF125B 仅支持毛笔单组模式从完整资源绝对路径创建一次，来源无效或目标已存在")
		quit(2)
		return
	if not ResourceLoader.exists(VK.MSDF_BAKED):
		push_error("PF125B 缺少隔离工程烘焙资源")
		quit(2)
		return
	var resource := load(VK.MSDF_BAKED) as Resource
	if resource == null or (brush_only and _brush_row(resource, false).is_empty()):
		push_error("PF125B 无法读取资源或毛笔单组校验失败")
		quit(2)
		return
	var table: Dictionary = resource.get_meta("msdf", {})
	for path: String in table:
		var source := load(path) as FontFile
		# 新建无路径来源只绕过离线索引，两边都由 VK 创建孪生体。对照阶段不写资源、不清原字库。
		var copy := source.duplicate() as FontFile
		var baked := VK.msdf(source) as FontFile
		var live := VK.msdf(copy) as FontFile
		for c: Array in table[path]["caches"]:
			var a := _variant(baked, c)
			var b := _variant(live, c)
			for entry: Array in c[4]:
				_compare(path, c, entry, a, b)
	print("PF125B done ", JSON.stringify({"server": ts.get_name(), "glyphs": checked, "body045": body_checked,
			"different_rows": differences, "errors": errors}))
	var coverage := brush_checked if brush_only else body_checked
	quit(2 if errors > 0 or checked == 0 or coverage == 0 else (1 if differences > 0 else 0))
