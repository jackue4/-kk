extends RefCounted
## CL-01 · 太阳投影各级联档在平地上会不会起条纹：量地面的高频起伏，> 12 算有条纹（`--co-shot --cl-acne`，要带画面跑）


static func _m(m: Node) -> float:
	await RenderingServer.frame_post_draw
	var im := m.get_viewport().get_texture().get_image()
	var w := im.get_width()
	var h := im.get_height()
	var s := 0.0
	for y in range(int(h * 0.80), int(h * 0.95), 3):
		for x in range(int(w * 0.15), int(w * 0.40), 3):
			s += absf(im.get_pixel(x, y).get_luminance() - 0.5 * (im.get_pixel(x - 1, y).get_luminance() + im.get_pixel(x + 1, y).get_luminance()))
	return s * 1000.0 / (w * h * 0.15 * 0.25 / 9.0)


static func run(lv: Node, m: Node, place: Callable) -> void:
	var pk := lv.find_child("PkLevel", true, false)
	if pk != null:
		pk.process_mode = Node.PROCESS_MODE_DISABLED
	var sun: DirectionalLight3D = lv.get("sun")
	var bad := 0
	for v: Array in [["沙滩", Vector3(160.0, 0.0, 1150.0), 1.4, "beach"], ["步道", Vector3(1040.0, 0.0, 346.0), 1.4, "prom"], ["路口", Vector3(0.0, 0.0, 0.0), 0.8, "cross"]]:
		place.call(lv, v[1], v[2], 0.04, 8.0, false)
		await m.get_tree().create_timer(2.0).timeout
		for md: Array in [[2, 380.0], [1, 209.0], [1, 380.0], [0, 209.0], [2, 209.0]]:
			sun.shadow_enabled = true
			sun.directional_shadow_mode = int(md[0]) as DirectionalLight3D.ShadowMode
			sun.directional_shadow_max_distance = md[1]
			for i in 4:
				await m.get_tree().process_frame
			var a: float = await _m(m)
			bad += 1 if a > 12.0 else 0
			print("[cl-acne] %s 级联档%d 远%.0f 偏%.1f → %.2f" % [v[0], md[0], md[1], sun.shadow_normal_bias, a])
			if int(md[0]) == 1 and float(md[1]) < 300.0:
				await m.call("_shot", "cl_acne_%s" % v[3])
	print("[cl-acne] ", "PASS" if bad == 0 else "FAIL %d" % bad)
