extends SceneTree
## PF-10d（总表 M-06）字库贴图探针：主城 / 涩谷静置时，每款字体 × 字号 × 描边 × 缩放倍率各占多少字库贴图。
## 窗口运行（在 游戏源码/ 下）：
##   godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 -s res://_tasks/perf/pf10d_fonts.gd -- --max-lv --web-tier [--memtex-city] [--pf10d-web-fonts] [--pf10d-baseline] [--pf10d-shots] [--pf10d-wait=12]
##   --memtex-city      进涩谷（city_test.tscn，同 pf_mem_tex.gd），不带进主城（main.tscn）
##   --pf10d-web-fonts  桌面上也用随包字体（网页 / 手机实际用的那套；不带时 Windows 走系统字体：正文微软雅黑 SystemFont）
##   --pf10d-baseline   走改动前的位图字库（vk.gd 的 msdf() 原样返回、不挂 Label3D / 大字钩子）——前后对比用
##   --pf10d-shots      量完再截图：当前画面、最近的 Label3D 放大、测试板（2D 大字 + Label3D 样字 + 四档伤害字），
##                      存 _shots/preview/pf10d_<场景>_<msdf|base>[_web]_*.jpg
## 数据来源：TextServer.font_get_size_cache_info（4.7.2 有）。textures_size 是引擎算的「图像内存 ×2」（内存一份 + 显存一份），
## 这里拆成 img_mb（内存里那份）；显存那份只有真画过的字号才上传（只量过字宽、没画过的字号不上传），所以 img_mb 是显存的上限。
## 字体来源：场景树上所有 Label3D / TextMesh / Control 的字体，加上各处静态缓存（VK、UiStyle、Vfx、DmgPop、ComicSfx）和 ThemeDB 默认字体；
## 桌面上缺字时引擎自己找的系统后备字体不在 get_rids() 里，量不到（网页上没有系统字体，不受影响）。
## 末行：PF10D RESULT …

const CITY_SCENE := "res://scripts/city/city_test.tscn"
const MAIN_SCENE := "res://scenes/main.tscn"
const VK_PATH := "res://scripts/vivid/vk.gd"
const UI_STYLE := "res://scripts/ui_style.gd"
const DMG_POP := "res://scripts/dmg_pop.gd"
const COMIC_SFX := "res://scripts/comic_sfx.gd"
const SHOT_DIR := "res://_shots/preview/"
const SAMPLE := "境界突破 斩 12345 万!"

var _args := OS.get_cmdline_user_args()
var _fonts := {}          # Font → 第一次在哪儿见到
var _finished := false
var _tag := ""


func _initialize() -> void:
	if _args.has("--pf10d-web-fonts"):
		(load(UI_STYLE) as GDScript).set("force_bundled", true)
	create_timer(300.0, true, false, true).timeout.connect(func() -> void: _done("reason=watchdog"))
	_run.call_deferred()


func _arg(prefix: String, def: String) -> String:
	for a: String in _args:
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return def


func _run() -> void:
	var city := _args.has("--memtex-city")
	var wait := float(_arg("--pf10d-wait=", _arg("--memtex-wait=", "12")))
	var baseline := _args.has("--pf10d-baseline")
	var web_fonts := _args.has("--pf10d-web-fonts")
	_tag = "%s_%s%s" % ["city" if city else "hub", "base" if baseline else "msdf", "_web" if web_fonts else ""]
	if DisplayServer.get_name() == "headless" or change_scene_to_file(CITY_SCENE if city else MAIN_SCENE) != OK:
		_done("reason=window_or_scene")
		return
	var watchdog := Time.get_ticks_msec() + 240_000
	if city:
		while Time.get_ticks_msec() < watchdog and not _finished:
			await process_frame
			if is_instance_valid(current_scene) and not bool(current_scene.get("_switching")):
				var lv := current_scene.get("level") as Node
				if is_instance_valid(lv) and lv.get("world") != null and bool(lv.get("_load_ready")):
					break
	await create_timer(wait, true, false, true).timeout
	if _finished:
		return
	var vk := load(VK_PATH) as GDScript
	print("PF10D SETUP scene=%s mode=%s fonts=%s renderer=%s mobile=%s window=%s oversampling=%.3f nodes=%d" % [
		"city" if city else "hub", "baseline" if baseline else "msdf", "bundled" if web_fonts else "system(win)",
		RenderingServer.get_current_rendering_method(), str(_args.has("--web-tier") or _args.has("--touch")),
		str(root.size), root.get_oversampling(), get_node_count()])
	var m := _measure()
	var rep_tex := int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED))
	var l3d := _label3d_census()
	var summary := "scene=%s mode=%s fonts=%s rids=%d caches=%d big_caches=%d img_mb=%.2f big_img_mb=%.2f msdf_img_mb=%.2f engine_tex_mb=%.1f font_share_max=%.0f%% label3d=%d label3d_msdf=%d hook_l3d=%d hook_l2d=%d" % [
		"city" if city else "hub", "baseline" if baseline else "msdf", "bundled" if web_fonts else "system",
		int(m["rids"]), int(m["caches"]), int(m["big_caches"]), float(m["img"]) / 1048576.0, float(m["big"]) / 1048576.0,
		float(m["msdf"]) / 1048576.0, rep_tex / 1048576.0, 100.0 * float(m["img"]) / maxf(float(rep_tex), 1.0),
		int(l3d[0]), int(l3d[1]), int(vk.get("n_msdf_l3d")), int(vk.get("n_msdf_l2d"))]
	if _args.has("--pf10d-shots"):
		await _shots()
	_done(summary)


# ---------------------------------------------------------------- 量
func _measure() -> Dictionary:
	_fonts.clear()
	_walk(root)
	var vk := load(VK_PATH) as GDScript
	_font_add(vk.get("_title"), "VK.title")
	_font_add(vk.get("_body"), "VK.body")
	var twins: Variant = vk.get("_msdf")
	if twins is Dictionary:
		for k: Variant in (twins as Dictionary).keys():
			_font_add((twins as Dictionary)[k], "VK.msdf")
	var ui := load(UI_STYLE) as GDScript
	_font_add(ui.get("_kai"), "UiStyle.kai")
	_font_add(ui.get("_brush"), "UiStyle.brush")
	_font_add(Vfx.font, "Vfx.font")
	_font_add((load(DMG_POP) as GDScript).get("_font"), "DmgPop.font")
	_font_add((load(COMIC_SFX) as GDScript).get("_font"), "ComicSfx.font")
	_font_add(ThemeDB.fallback_font, "ThemeDB.fallback")
	var pt := ThemeDB.get_project_theme()
	if pt != null:
		_font_add(pt.default_font, "project_theme")
	# 字体 → RID（含后备链），按 RID 去重
	var rid_src := {}     # rid_id → [RID, 来源]
	for f: Variant in _fonts.keys():
		for r: RID in (f as Font).get_rids():
			if r.is_valid() and not rid_src.has(r.get_id()):
				rid_src[r.get_id()] = [r, String(_fonts[f])]
	var ts := TextServerManager.get_primary_interface()
	var rows: Array = []        # [img_bytes, 名字, msdf, embolden, caches, tex, glyphs, big_bytes, 来源, 指纹]
	var sizes: Array = []       # [img_bytes, 名字, px, ol, os, glyphs, tex]
	var seen_sig := {}
	var tot := {"img": 0, "big": 0, "msdf": 0, "caches": 0, "big_caches": 0, "rids": 0}
	for id: Variant in rid_src.keys():
		var r: RID = rid_src[id][0]
		var nm := "%s %s" % [ts.font_get_name(r), ts.font_get_style_name(r)]
		var is_msdf := ts.font_is_multichannel_signed_distance_field(r)
		var emb := ts.font_get_embolden(r)
		var info: Array = ts.font_get_size_cache_info(r)
		var sig := "%s|%s|%.3f|%s" % [nm, str(is_msdf), emb, str(info)]
		if not info.is_empty() and seen_sig.has(sig):
			continue        # 只改了字距的「链接变体」和本体共用一份缓存，别算两遍
		seen_sig[sig] = true
		var img := 0
		var big := 0
		var ntex := 0
		var ngl := 0
		for d: Dictionary in info:
			var sp: Vector2i = d.get("size_px", Vector2i.ZERO)
			var b := int(d.get("textures_size", 0)) / 2
			var os_k := float(d.get("viewport_oversampling", 0.0))
			img += b
			ntex += int(d.get("textures", 0))
			ngl += int(d.get("glyphs", 0))
			if not is_msdf and sp.x >= 65:
				big += b
				tot["big_caches"] = int(tot["big_caches"]) + 1
			sizes.append([b, nm + (" msdf" if is_msdf else "") + (" emb%.2f" % emb if emb != 0.0 else ""), sp.x, sp.y, os_k, int(d.get("glyphs", 0)), int(d.get("textures", 0))])
		tot["img"] = int(tot["img"]) + img
		tot["big"] = int(tot["big"]) + big
		if is_msdf:
			tot["msdf"] = int(tot["msdf"]) + img
		tot["caches"] = int(tot["caches"]) + info.size()
		tot["rids"] = int(tot["rids"]) + 1
		rows.append([img, nm, is_msdf, emb, info.size(), ntex, ngl, big, String(rid_src[id][1])])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) > int(b[0]))
	for rw: Array in rows:
		print("PF10D FONTS %7.2f MB  %-34s msdf=%d emb=%.2f caches=%-3d tex=%-3d glyphs=%-5d big(≥65)=%.2f MB  ← %s" % [
			float(rw[0]) / 1048576.0, rw[1], 1 if rw[2] else 0, rw[3], rw[4], rw[5], rw[6], float(rw[7]) / 1048576.0, rw[8]])
	sizes.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) > int(b[0]))
	for s: Array in sizes.slice(0, 80):
		print("PF10D SIZE %6.2f MB  %-40s px=%-4d ol=%-3d os=%-5.2f glyphs=%-5d tex=%d" % [float(s[0]) / 1048576.0, s[1], s[2], s[3], s[4], s[5], s[6]])
	return tot


func _font_add(v: Variant, where: String) -> void:
	if v is Font and not _fonts.has(v):
		_fonts[v] = where


func _walk(n: Node) -> void:
	if n is Label3D:
		var l := n as Label3D
		_font_add(l.font if l.font != null else ThemeDB.fallback_font, "Label3D " + str(n.get_path()).right(48))
	elif n is MeshInstance3D and (n as MeshInstance3D).mesh is TextMesh:
		_font_add(((n as MeshInstance3D).mesh as TextMesh).font, "TextMesh " + str(n.get_path()).right(48))
	elif n is Control:
		var c := n as Control
		if c is RichTextLabel:
			for k: StringName in [&"normal_font", &"bold_font", &"italics_font", &"bold_italics_font", &"mono_font"]:
				_font_add(c.get_theme_font(k), "RTL " + str(n.get_path()).right(48))
		else:
			_font_add(c.get_theme_font(&"font"), c.get_class() + " " + str(n.get_path()).right(48))
	for ch in n.get_children():
		_walk(ch)


## [Label3D 总数, 其中 MSDF 的]；顺手按「字号 / 描边 / msdf」列一张表
func _label3d_census() -> Array:
	var ls: Array = []
	_collect_l3d(root, ls)
	var ts := TextServerManager.get_primary_interface()
	var hist := {}
	var nm := 0
	for l: Label3D in ls:
		var f: Font = l.font if l.font != null else ThemeDB.fallback_font
		var rids := f.get_rids()
		var is_msdf := not rids.is_empty() and ts.font_is_multichannel_signed_distance_field(rids[0])
		if is_msdf:
			nm += 1
		var k := "fs=%d ol=%d msdf=%d" % [l.font_size, l.outline_size, 1 if is_msdf else 0]
		hist[k] = int(hist.get(k, 0)) + 1
	for k: Variant in hist.keys():
		print("PF10D L3D %-26s ×%d" % [String(k), int(hist[k])])
	return [ls.size(), nm]


func _collect_l3d(n: Node, out: Array) -> void:
	if n is Label3D:
		out.append(n)
	for ch in n.get_children():
		_collect_l3d(ch, out)


# ---------------------------------------------------------------- 截图
func _shots() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR))
	var full := await _grab()
	_save(full, "ui")
	var cam := root.get_camera_3d()
	# 画面里最近的一块 Label3D（主城牌匾 / 名牌）放大两倍
	if cam != null:
		var ls: Array = []
		_collect_l3d(root, ls)
		var best: Label3D = null
		var best_d := 1e9
		for l: Label3D in ls:
			if not l.is_visible_in_tree() or l.text.strip_edges() == "" or cam.is_position_behind(l.global_position):
				continue
			var sp := cam.unproject_position(l.global_position)
			if sp.x < 0.0 or sp.y < 0.0 or sp.x > float(full.get_width()) or sp.y > float(full.get_height()):
				continue
			var d := cam.global_position.distance_to(l.global_position)
			if d < best_d:
				best_d = d
				best = l
		if best != null:
			print("PF10D SHOT l3d_near=%s text=%s dist=%.1f" % [str(best.get_path()).right(60), best.text.replace("\n", " "), best_d])
			_save(_zoom(full, cam.unproject_position(best.global_position), Vector2i(400, 225)), "l3d_near")
	# 测试板：左边 2D 大字（得意黑 / 正文，带描边），右边 Label3D 样字，中间四档伤害字
	var vk := load(VK_PATH) as GDScript
	var layer := CanvasLayer.new()
	layer.layer = 120
	root.add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color(0.93, 0.95, 0.98, 0.92)
	bg.position = Vector2(8, 8)
	bg.size = Vector2(minf(float(full.get_width()) * 0.52, 760.0), float(full.get_height()) - 16.0)
	layer.add_child(bg)
	var y := 14.0
	for row: Array in [[22, 6, true], [36, 8, true], [48, 10, true], [64, 12, false], [72, 14, true], [98, 16, true]]:
		var l: Label = vk.call("label", SAMPLE, int(row[0]), Color.WHITE, bool(row[2]))
		vk.call("outlined", l, int(row[1]), Color("161a26"))
		l.position = Vector2(16.0, y)
		layer.add_child(l)
		y += float(row[0]) * 1.35
	var l3d_nodes: Array = []
	if cam != null and is_instance_valid(current_scene):
		var bs := cam.global_transform.basis
		var o := cam.global_position - bs.z * 7.0 + bs.x * 2.2
		var specs: Array = [[Vfx.font, 46, 12, "名牌 46/12"], [vk.call("title"), 40, 13, "得意黑 40/13"], [Vfx.font, 96, 18, "大字 96/18"], [Vfx.font, 96, 0, "牌匾 96/0"]]
		for i in specs.size():
			var sp: Array = specs[i]
			var l3 := Label3D.new()
			l3.text = String(sp[3])
			l3.font = sp[0] as Font
			l3.font_size = int(sp[1])
			l3.outline_size = int(sp[2])
			l3.pixel_size = 0.42 / float(int(sp[1]))
			l3.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			l3.no_depth_test = true
			l3.modulate = Color(1.0, 0.95, 0.6) if int(sp[2]) > 0 else Color(0.12, 0.1, 0.08)
			l3.outline_modulate = Color(0.05, 0.04, 0.08)
			current_scene.add_child(l3)
			l3.global_position = o + bs.y * (1.1 - 0.75 * float(i))
			l3d_nodes.append(l3)
		var dp := load(DMG_POP) as GDScript
		for t in 4:
			dp.call("spawn_text", o - bs.x * 1.2 + bs.y * (1.2 - 0.8 * float(t)), "%d" % [128, 2345, 36789, 987654][t], t, {})
	await create_timer(0.45, true, false, true).timeout
	var board := await _grab()
	_save(board, "board")
	_save(board.get_region(Rect2i(Vector2i(8, 8), Vector2i(mini(760, board.get_width() - 8), mini(int(y) + 12, board.get_height() - 8)))), "board_2d")
	for n: Variant in l3d_nodes:
		if is_instance_valid(n):
			(n as Node).queue_free()
	layer.queue_free()


func _grab() -> Image:
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _zoom(img: Image, c: Vector2, sz: Vector2i) -> Image:
	var x := clampi(int(c.x) - sz.x / 2, 0, maxi(img.get_width() - sz.x, 0))
	var y := clampi(int(c.y) - sz.y / 2, 0, maxi(img.get_height() - sz.y, 0))
	var r := img.get_region(Rect2i(x, y, mini(sz.x, img.get_width()), mini(sz.y, img.get_height())))
	r.resize(r.get_width() * 2, r.get_height() * 2, Image.INTERPOLATE_NEAREST)
	return r


func _save(img: Image, name: String) -> void:
	if img == null or img.is_empty():
		return
	if img.get_format() != Image.FORMAT_RGB8:
		img.convert(Image.FORMAT_RGB8)
	var p := ProjectSettings.globalize_path(SHOT_DIR + "pf10d_%s_%s.jpg" % [_tag, name])
	var err := img.save_jpg(p, 0.9)
	print("PF10D SHOT %s %s" % [p, "ok" if err == OK else "err=%d" % err])


func _done(msg: String) -> void:
	if _finished:
		return
	_finished = true
	print("PF10D RESULT ", msg)
	quit(0)
