extends RefCounted
## 走 F10 GM 面板「场景」页的「樱丘街区」传送一次，拍玩家视角（mc_boot 的 `--mc-key`；2026-12-17 前是数字键 7）：city_test.tscn -- --city-no-raid --mc-shot --mc-key

static func run(lv: Node, m: Node) -> void:
	for d: Array in lv.call("gm_places"):
		if str(d[0]) == "樱丘街区":
			(d[1] as Callable).call()
	await m.get_tree().create_timer(3.0).timeout
	await RenderingServer.frame_post_draw
	m.get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("res://_shots/preview/mckey.jpg"), 0.9)
	print("[mc-key] 主角在 ", (m.get("player") as Node3D).global_position)
