extends SceneTree
## PF-137：开机到大厅可动为止，距离场（MSDF）字库里现算了哪些字、每个多少毫秒。用随包字体跑，和网页一致。
## 用法：godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 -s res://_tasks/perf/pf137_msdf_census.gd -- --web-tier --quality=none --max-lv

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	(load("res://scripts/ui_style.gd") as GDScript).set("force_bundled", true)
	change_scene_to_file("res://scenes/main.tscn")
	var t0 := Time.get_ticks_msec()
	var prev := t0
	var seen := {}
	var calm := 0
	while Time.get_ticks_msec() - t0 < 90000:
		await process_frame
		var now := Time.get_ticks_msec()
		var ms := now - prev
		prev = now
		var new := _scan(seen)
		if new != "":
			print("PF137 帧 %d ms 新增 %d 字：%s" % [ms, new.length(), new])
			calm = 0
		else:
			calm += 1
		var m := current_scene
		if m != null and m.get("player") != null and calm > 600 and (m.get("player") as Node).process_mode == Node.PROCESS_MODE_INHERIT:
			break
	for k: String in seen:
		print("PF137 合计 %s：%d 字" % [k, (seen[k] as Dictionary).size()])
	# 单字成本：新开一份同参数的字体，逐字生成
	var vk: GDScript = load("res://scripts/vivid/vk.gd")
	for f: Variant in (vk.get("_msdf") as Dictionary).values():
		if not f is FontFile:
			continue
		var n := (f as FontFile).duplicate() as FontFile
		n.clear_cache()
		var t := Time.get_ticks_usec()
		var cnt := 0
		for c: String in "弹反破防斩架势崩溃被弹开觉醒追身挣脱压制擒拿":
			var g := n.get_glyph_index(48, c.unicode_at(0), 0)
			if g != 0:
				n.render_glyph(0, Vector2i(48, 0), g)
				cnt += 1
		print("PF137 单字 %s %.1f ms × %d" % [(f as FontFile).get_font_name(), float(Time.get_ticks_usec() - t) / 1000.0 / maxf(cnt, 1), cnt])
	quit()


func _scan(seen: Dictionary) -> String:
	var out := ""
	var vk: GDScript = load("res://scripts/vivid/vk.gd")
	for src: Variant in (vk.get("_msdf") as Dictionary):
		var f: Variant = vk.get("_msdf")[src]
		if not f is FontFile:
			continue
		var ff := f as FontFile
		var key := ff.get_font_name()
		if not seen.has(key):
			seen[key] = {}
		for ci in ff.get_cache_count():
			for sz: Vector2i in ff.get_size_cache_list(ci):
				for g: int in ff.get_glyph_list(ci, sz):
					var id := "%d/%s/%d" % [ci, sz, g]
					if not (seen[key] as Dictionary).has(id):
						seen[key][id] = true
						out += String.chr(ff.get_char_from_glyph_index(sz.x, g)) if g > 0 else "?"
	return out
