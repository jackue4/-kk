extends SceneTree
## 卡面小样（第三轮：神品卡的流光 / 质感）：暗底上摆几张大卡（正放 / 左歪 / 右歪 + 一张天阶对照），隔一会儿拍一张。
## 跑法：python -I _tasks/trailer/run_hidden.py . _shots/rv/card_lab --resolution 1600x900 -s res://_tasks/draw3d/card_lab.gd -- [--tag=x] [--ids=a,b]
## 图：_shots/preview/card_lab<tag>_<n>.jpg。不读写存档（卡不按存档同步）。

const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const Card := preload("res://scripts/inherit/inherit_card.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var tag := ""
	var ids: Array = []
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.substr(6)
		elif a.begins_with("--ids="):
			ids = Array(a.substr(6).split(","))
	var gods: Array = Defs.ids_by_tier(4)
	var his: Array = Defs.ids_by_tier(3)
	if ids.is_empty():
		ids = ["hualong", str(gods[1 % gods.size()]), str(gods[2 % gods.size()]), str(his[0])]
	var bg := ColorRect.new()
	bg.color = Color(0.045, 0.04, 0.105)
	bg.size = Vector2(1600, 900)
	root.add_child(bg)
	var k := 1.14
	var tilts := [Vector2.ZERO, Vector2(0.38, 0.1), Vector2(-0.36, -0.12), Vector2(0.2, -0.08)]
	var cards: Array = []
	for i in ids.size():
		var c: Control = Card.new()
		c.size = Vector2(Card.W0, Card.H0)
		c.set("hover_tilt", false)
		c.set("idle", false)
		root.add_child(c)
		c.scale = Vector2(k, k)
		c.position = Vector2(48.0 + float(i) * 392.0, 190.0)
		c.call("set_card", str(ids[i]), false)
		c.call("set_state", false, 3 if i == 0 else i % 4)
		c.set("ext_tilt", tilts[i % tilts.size()])
		cards.append(c)
	var dir := ProjectSettings.globalize_path("res://_shots/preview")
	for n in 4:
		await create_timer(0.25 if n == 0 else 0.9, true, false, true).timeout
		if n == 2:
			for i in cards.size():
				(cards[i] as Control).set("ext_tilt", -(tilts[i % tilts.size()] as Vector2) * 0.8 + Vector2(0.05, 0.05))
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		var path := dir.path_join("card_lab%s_%d.jpg" % [tag, n + 1])
		img.save_jpg(path, 0.92)
		print("[lab] saved ", path)
	quit(0)
