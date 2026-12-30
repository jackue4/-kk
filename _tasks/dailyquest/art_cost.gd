extends SceneTree
## 活动插画读一张要多久、占多少显存：godot --path . --rendering-method gl_compatibility -s res://_tasks/dailyquest/art_cost.gd（隐藏窗口跑）
const P := preload("res://scripts/dailyquest/dq_paint.gd")


func _initialize() -> void:
	for id: String in P.ART:
		var t := Time.get_ticks_usec()
		var tex := P.art_tex(id)
		print("[art] %s %.1f ms %dx%d 显存 %.1f MB" % [id, float(Time.get_ticks_usec() - t) / 1000.0, tex.get_width(), tex.get_height(), float(tex.get_image().get_data().size()) / 1048576.0])
	quit()
