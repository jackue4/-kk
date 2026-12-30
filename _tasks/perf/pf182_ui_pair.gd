extends SceneTree
## 界面合批前后对图：背包钮（三种角标）、手机入口钮、大厅时间牌（白天 / 夜里）单独画出来，放大存图。
## 用法：godot --path <工程目录> --rendering-method gl_compatibility --windowed --resolution 960x540 -s <本文件绝对路径> -- --out=<png 绝对路径>
## 新旧两份源码各跑一次，再逐像素比。同时打印这组控件的界面绘制次数。

class FakeDay extends Node:
	var hour := 11.33
	var cur := {"m": Color("8fd0ff")}
	var night := 0.0
	func label() -> String:
		return "正午" if night < 0.5 else "深夜"

class FakeHub extends Node:
	var daynight := FakeDay.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var bg := ColorRect.new()
	bg.color = Color("5b7fb8")
	bg.size = Vector2(960, 540)
	root.add_child(bg)
	await _frames(6)
	var before := _draws()
	var skin := load("res://scripts/vivid/vk_skin.gd") as GDScript
	var i := 0
	for bd: Array in [["", false], ["3/12", false], ["12/12", true]]:
		for dark: bool in [true, false]:
			var b := skin.call("round_icon_button", dark, "bag") as Button
			if bd[0] != "":
				b.set_meta("badge", bd[0])
				b.set_meta("badge_hot", bd[1])
			b.position = Vector2(10 + 120 * i, 10)
			root.add_child(b)
			i += 1
	await _frames(6)
	print("PAIR 背包钮 6 颗 ", _draws() - before)
	before = _draws()
	i = 0
	for st: Array in [[true, false], [true, true], [false, false]]:
		var c := Control.new()
		c.size = Vector2(300, 160)
		c.position = Vector2(10 + 160 * i, 140)
		var ph := (load("res://scripts/phone/ph_ctl.gd") as GDScript).new() as Node
		ph.set("_c", c)
		ph.set("touch", st[0])
		ph.set("_seen_car", st[1])
		ph.set("_btn", Rect2(20, 20, 84, 84))
		c.draw.connect(Callable(ph, "_draw_top"))
		root.add_child(c)
		i += 1
	await _frames(6)
	print("PAIR 手机钮 3 颗 ", _draws() - before)
	before = _draws()
	i = 0
	for night: float in [0.0, 1.0]:
		var ac := (load("res://scripts/academy/ac_hud.gd") as GDScript).new() as Node
		var hub := FakeHub.new()
		hub.daynight.night = night
		if night > 0.5:
			hub.daynight.cur = {"m": Color("26305c")}
		var clk := Control.new()
		clk.size = Vector2(236, 54)
		clk.position = Vector2(20 + 280 * i, 300)
		ac.set("hub", hub)
		ac.set("_hm", "11:20")
		ac.set("_clk", clk)
		clk.draw.connect(Callable(ac, "_draw_clock"))
		root.add_child(clk)
		i += 1
	await _frames(6)
	print("PAIR 时间牌 2 块 ", _draws() - before)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	print("PAIR 存图 ", out)
	quit()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _draws() -> int:
	return int(root.get_render_info(Viewport.RENDER_INFO_TYPE_CANVAS, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
