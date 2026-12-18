extends Control
## 关卡载入页画廊（2026-12-17）：不进图，直接用真的载入页把每张背景配一条讲解画一遍，看构图 / 字有没有压到主体。
##   python -I _tasks/trailer/run_hidden.py . _shots/lsg --resolution 1600x900 res://_tasks/load_screen/ls_gallery.tscn [-- --tag=web]
## 出 _shots/preview/lsg_<tag>_<n>.jpg（n = 背景编号）。

const LoadScreen := preload("res://scripts/vivid/load_screen.gd")
const LoadData := preload("res://scripts/vivid/load_screen_data.gd")


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_run.call_deferred()


func _run() -> void:
	var tag := "pc"
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.get_slice("=", 1)
	var sc: Control = LoadScreen.new()
	add_child(sc)
	var e := LoadData.entry("city")
	var bgs: Array = e["bg"]
	var tips: Array = e["tips"]
	for i in bgs.size():
		LoadScreen._pick_key = str(e["name"])
		LoadScreen._pick_bg = load(LoadData.DIR + str(bgs[i])) as Texture2D
		LoadScreen._pick_tip = tips[i % tips.size()]
		sc.call("setup", "city")
		sc.set("content_k", 1.0)
		sc.set("cover_a", 1.0)
		sc.set("target", 0.37)
		for f in 40:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.resize(1280, int(1280.0 * img.get_height() / img.get_width()), Image.INTERPOLATE_BILINEAR)
		img.save_jpg("res://_shots/preview/lsg_%s_%d.jpg" % [tag, i + 1], 0.86)
		print("[lsg] ", i + 1, " ", bgs[i], " 「", tips[i % tips.size()][0], "」")
		sc.call("release")
	get_tree().quit()
