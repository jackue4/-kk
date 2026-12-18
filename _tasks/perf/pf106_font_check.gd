extends SceneTree
## PF-106 自检：开机进大厅，等传承字形预排（glyph_prime）排完，读字库缓存总量。
## 用法：godot --path . --rendering-method gl_compatibility -s res://_tasks/perf/pf106_font_check.gd -- --web-tier --quality=none [--pf106-baseline]

const Census := preload("res://_tasks/perf/pf10e_census.gd")


func _initialize() -> void:
	# 网页 / 手机才用随包字体，PC 上强制同样走随包字体
	(load("res://scripts/ui_style.gd") as GDScript).set("force_bundled", true)
	change_scene_to_file.call_deferred("res://scenes/main.tscn")
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	# 开机预热 + glyph_prime 的 2.5 s 延迟 + 分帧排字，留足 45 s
	while Time.get_ticks_msec() - t0 < 45000:
		await process_frame
		var main := current_scene
		if main == null:
			continue
		var gp := _find_prime(main)
		if Time.get_ticks_msec() - t0 > 20000 and gp == null:
			break
	var m: Node = current_scene
	var r0: Dictionary = Census._font_mb(m)
	print("PF106 PRIMED font=%s" % JSON.stringify(r0))
	# 再把传承各页都开一遍（页面实际画字用哪套字库，才是该比的）
	if OS.get_cmdline_user_args().has("--pf106-pages"):
		var hud: Node = m.get("hud")
		hud.call("_open_inherit")
		await _wait(2.0)
		var ui := _find_script(m, "inherit_ui.gd")
		if ui != null:
			for k: String in ["codex", "grow", "draw", "forge"]:
				ui.call("open_page", k)
				await _wait(2.5)
		else:
			print("PF106 no inherit_ui")
	var info: Dictionary = Census._font_mb(m)
	print("PF106 RESULT baseline=%s font=%s static_mb=%.1f tex_mb=%.1f" % [OS.get_cmdline_user_args().has("--pf106-baseline"),
			JSON.stringify(info), float(OS.get_static_memory_usage()) / 1048576.0,
			float(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)) / 1048576.0])
	quit()


func _wait(sec: float) -> void:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < int(sec * 1000.0):
		await process_frame


func _find_prime(n: Node) -> Node:
	return _find_script(n, "glyph_prime.gd")


func _find_script(n: Node, file: String) -> Node:
	if n.get_script() != null and str((n.get_script() as Script).resource_path).ends_with(file):
		return n
	for c: Node in n.get_children():
		var r := _find_script(c, file)
		if r != null:
			return r
	return null
