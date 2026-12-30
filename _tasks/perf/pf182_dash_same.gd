extends SceneTree
## PF-182：空格子的虚线边框合成一个多边形（vk.gd 的 dash_loop），和原来一段段抗锯齿 draw_line 的画面逐像素对比。
## 跑法（要开窗口，用隐藏窗口跑）：run_hidden.py . <日志前缀> [--rendering-method gl_compatibility] -s res://_tasks/perf/pf182_dash_same.gd

const SIZES: Array[Vector2] = [Vector2(132, 150), Vector2(150, 62), Vector2(112, 124), Vector2(96, 96), Vector2(61, 47)]


class Page extends Control:
	var old := false
	var vk: GDScript

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.93, 0.95, 0.98))
		var x := 10.0
		for i in SIZES.size():
			var r := Rect2(Vector2(x, 10.0 + float(i) * 0.37), SIZES[i]).grow(-3.0)
			var pts: PackedVector2Array = vk.call("cut", r, 0.0, minf(r.size.x, r.size.y) * 0.14, 0.0, 0.0)
			for col: Color in [Color(0.086, 0.102, 0.149, 0.16), Color(0.086, 0.102, 0.149, 0.35)]:
				if old:
					_lines(pts, col)
				else:
					vk.call("dash_loop", self, pts, col)
				for k in pts.size():
					pts[k].y += 170.0
			x += SIZES[i].x + 14.0

	func _lines(pts: PackedVector2Array, col: Color) -> void:
		for i in pts.size():
			var p0 := pts[i]
			var p1 := pts[(i + 1) % pts.size()]
			var n := maxi(int(p0.distance_to(p1) / 12.0), 1)
			for k in n:
				var u0 := float(k) / float(n)
				draw_line(p0.lerp(p1, u0), p0.lerp(p1, u0 + 0.5 / float(n)), col, 2.0, true)


func _initialize() -> void:
	_go()


func _go() -> void:
	var shots: Array[Image] = []
	for old: bool in [true, false]:
		var sv := SubViewport.new()
		sv.size = Vector2i(640, 360)
		sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		var p := Page.new()
		p.old = old
		p.vk = load("res://scripts/vivid/vk.gd")
		p.size = Vector2(640, 360)
		sv.add_child(p)
		root.add_child(sv)
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		shots.append(sv.get_texture().get_image())
		print("PF182DASH %s 图元 %d" % ["旧" if old else "新", sv.get_render_info(Viewport.RENDER_INFO_TYPE_CANVAS, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)])
		sv.queue_free()
	var worst := 0
	var off := 0
	var drawn := 0
	var bg := shots[0].get_pixel(0, 0)
	for y in 360:
		for x in 640:
			var a := shots[0].get_pixel(x, y)
			var b := shots[1].get_pixel(x, y)
			drawn += int(a != bg)
			var d := maxi(maxi(absi(a.r8 - b.r8), absi(a.g8 - b.g8)), absi(a.b8 - b.b8))
			worst = maxi(worst, d)
			off += int(d > 0)
	var ok := worst <= 1 and drawn > 3000
	print("PF182DASH %s 画到的像素 %d，不同的 %d，最大差 %d / 255" % ["PASS" if ok else "FAIL", drawn, off, worst])
	quit(0 if ok else 1)
