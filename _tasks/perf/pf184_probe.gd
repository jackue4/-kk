extends SceneTree
## PF-184：无窗口量单件开销，找出界面里那几下卡顿到底花在哪。
## 用法：godot --headless --path 游戏源码 --script res://_tasks/perf/pf184_probe.gd

const TEXTS := "落英回风百幽遁形"


func _initialize() -> void:
	_run.call_deferred()


func _ms(t0: int) -> float:
	return snappedf(float(Time.get_ticks_usec() - t0) * 0.001, 0.01)


func _run() -> void:
	var defs: GDScript = load("res://scripts/inherit/inherit_defs.gd")
	var ids: Array = defs.call("ids")
	var rows := []
	var sum := 0.0
	for id: String in ids:
		var t0 := Time.get_ticks_usec()
		defs.call("get_def", id)
		var m := _ms(t0)
		sum += m
		rows.append([m, id])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
	print("DEF 总 %.1f ms / %d 枚，最慢 %s" % [sum, ids.size(), str(rows.slice(0, 8))])
	var keep := []
	var a := 0.0
	var b := 0.0
	var c := 0.0
	var worst := [0.0, 0.0, 0.0]
	for id: String in ids:
		var t0 := Time.get_ticks_usec()
		keep.append(defs.call("tex", id))
		var m := _ms(t0)
		a += m
		worst[0] = maxf(worst[0], m)
		t0 = Time.get_ticks_usec()
		keep.append(defs.call("tex_hd", id))
		m = _ms(t0)
		b += m
		worst[1] = maxf(worst[1], m)
		var rp := "res://assets/inherit/relief/%s.png" % id
		t0 = Time.get_ticks_usec()
		if ResourceLoader.exists(rp):
			keep.append(load(rp))
		m = _ms(t0)
		c += m
		worst[2] = maxf(worst[2], m)
	print("TEX 图标 %.1f 大图 %.1f 浮雕 %.1f ms，单张最慢 %s" % [a, b, c, str(worst)])
	var vk: GDScript = load("res://scripts/vivid/vk.gd")
	var ui: GDScript = load("res://scripts/ui_style.gd")
	var ts := TextServerManager.get_primary_interface()
	var fonts := {"title": vk.call("title"), "body": vk.call("body"), "kai": ui.call("kai"), "brush": ui.call("brush")}
	for k: String in fonts:
		var f: Font = fonts[k]
		var t0 := Time.get_ticks_usec()
		var tw: Font = vk.call("msdf", f)
		var mk := _ms(t0)
		for pair: Array in [["距离场", tw, 48], ["位图64", f, 64], ["位图24", f, 24]]:
			var fs: int = pair[2]
			var out := []
			for ch: String in TEXTS:
				t0 = Time.get_ticks_usec()
				var line := TextLine.new()
				line.add_string(ch, pair[1] as Font, fs)
				for g: Dictionary in ts.shaped_text_get_glyphs(line.get_rid()):
					var rid: RID = g["font_rid"]
					if rid.is_valid() and int(g["index"]) > 0:
						ts.font_render_glyph(rid, Vector2i(fs, 0), int(g["index"]))
				out.append(_ms(t0))
			print("GLYPH %s %s 建孪生 %.1f 每字 %s 同一个=%s" % [k, pair[0], mk, str(out), str(tw == f)])
	quit()
