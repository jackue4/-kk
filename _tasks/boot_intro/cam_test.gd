extends SceneTree
## 镜头对账：网页（painter.js）和 Windows（boot_screen.gd）各写了一份镜头算式，拿同一组画面比例 / 时刻 / 进度算两遍，差一点都不行。由 cam_test.cjs 起。


func _initialize() -> void:
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("BOOT_CAM")))
	var scr: Control = (load("res://scripts/boot/boot_screen.gd") as GDScript).new()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/boot_signal.gdshader")
	scr.set("_mat", mat)
	var worst := 0.0
	for r: Dictionary in rows:
		scr.size = Vector2(float(r["asp"]) * 1000.0, 1000.0)
		scr.set("_clock", float(r["clock"]))
		scr.set("_day", float(r["day"]))
		scr.set("_leave", float(r["leave"]))
		scr.call("_camera", float(r["loopt"]))
		var have: Array[float] = []
		for k: String in ["cam_x", "cam_y", "cam_z"]:
			var v: Vector3 = mat.get_shader_parameter(k)
			have.append_array([v.x, v.y, v.z])
		for k: String in ["grain", "fit", "wide"]:
			have.append(float(mat.get_shader_parameter(k)))
		for i in have.size():
			var d := absf(have[i] - float((r["got"] as Array)[i])) / maxf(1.0, absf(have[i]))
			if d > 1e-4:
				print("差 ", d, " 第 ", i, " 个数 ", r)
			worst = maxf(worst, d)
	scr.free()
	var ok := worst < 1e-4 and rows.size() > 100
	print("[cam] ", "PASS" if ok else "FAIL", " 两边镜头一致：", rows.size(), " 组，最大差 ", worst)
	quit(0 if ok else 1)
