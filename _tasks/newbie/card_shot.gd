extends Node3D
## 教学卡版式小样（不进关卡，几秒出图）：python _tasks/trailer/run_hidden.py . _shots/nqc --resolution 1701x900 [--rendering-method gl_compatibility] res://_tasks/newbie/card_shot.tscn -- --qa-nq --profile-tag=nqc --tag=m [--touch] [--cards=dodge:0,dragon:1]
## 图：_shots/preview/nqc_<tag>_<卡>_<页>.jpg
## 试看（开看得见的窗口，14 张卡依次弹，点「下一页 / 知道了」往下走，看完从头来）：
##   Godot --path . res://_tasks/newbie/card_shot.tscn -- --qa-nq --profile-tag=nqplay --play [--touch]
const QsCard := preload("res://scripts/quest/qs_card.gd")
const QD := preload("res://scripts/quest/qs_defs.gd")

func _arg(k: String, d: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(k + "="):
			return a.get_slice("=", 1)
	return d


func _secs(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var bg := TextureRect.new()
	var im := Image.load_from_file(ProjectSettings.globalize_path("res://_shots/preview/pha_drive.jpg"))
	bg.texture = ImageTexture.create_from_image(im)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var cl := CanvasLayer.new()
	add_child(cl)
	cl.add_child(bg)
	bg.size = get_viewport().get_visible_rect().size
	await _secs(0.3)
	if OS.get_cmdline_user_args().has("--play"):
		while true:
			for id: String in QD.CARDS:
				var k := QsCard.new()
				add_child(k)
				k.open(id, {"touch": OS.get_cmdline_user_args().has("--touch")})
				await k.closed
				await _secs(0.5)
	var tag := _arg("--tag", "m")
	for it: String in _arg("--cards", "dodge:0,dragon:1").split(","):
		var c := QsCard.new()
		add_child(c)
		c.open(it.get_slice(":", 0), {"touch": OS.get_cmdline_user_args().has("--touch")})
		await _secs(1.4)
		for i in int(it.get_slice(":", 1)):
			c.next()
			await _secs(0.7)
		await RenderingServer.frame_post_draw
		var shot := get_viewport().get_texture().get_image()
		shot.save_jpg("res://_shots/preview/nqc_%s_%s.jpg" % [tag, it.replace(":", "_")], 0.9)
		print("[nqc] ", it, " 视频 ", c.vid != null and c.vid.is_playing(), " 字高 ", (c.get("_text") as RichTextLabel).get_content_height(), " 绘制 ",
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		c.close()
		await _secs(0.6)
	get_tree().quit()
