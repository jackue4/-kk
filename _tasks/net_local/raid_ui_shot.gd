extends SceneTree
## 不连服，用样例数据画联机收获提示、撤离结算页和阵亡页并截图，只看排版。
## godot --path . --script res://_tasks/net_local/raid_ui_shot.gd -- --shots=目录

func _initialize() -> void:
	_run.call_deferred()


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(name, 0.85)


func _run() -> void:
	var dir := "user://"
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			dir = a.trim_prefix("--shots=")
	var Result := load("res://scripts/net_v2/raid_result_view.gd") as GDScript
	var gear := {"kind": "gear", "slot": "glove", "set": "", "tier": 3}
	var base := {"kills": 23, "value": 5230, "stashed": 3, "identified": 1, "ring": 1, "sold": 2, "soldValue": 860, "paid": 750, "balance": 104500,
		"insight": 18230.0, "lv": 35, "xp": 1200.0, "items": [gear, {"kind": "herb", "region": 2}, {"kind": "tool", "use": "rune"}],
		"books": [], "mastery": [{"id": "hualong", "lv": 3, "xp": 10.0, "gained": 320.0, "endLv": 4, "endXp": 20.0}],
		"mats": {"shougu": 5, "lingjing": 2, "guhun": 1}, "shards": [3, 0, 1, 0, 0], "lost": {"shougu": 2, "lingjing": 1, "guhun": 0}, "lostShards": [1, 0, 0, 0, 0],
		"dropped": 4, "lostUnid": 2, "spells": 1, "kept": 1, "worn": 4}
	var feed: Control = (load("res://scripts/net_v2/raid_feed.gd") as GDScript).new()
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var th := Theme.new()
	th.default_font = feed.get_script().get_script_constant_map().get("VK", load("res://scripts/vivid/vk.gd")).body()
	feed.theme = th
	layer.add_child(feed)
	feed.call("receive", {"kills": 3, "items": base.items, "mats": base.mats, "shards": [[0, 2]], "spells": 1, "mastery": 120.0, "insight": 860.0, "level": 36})
	await create_timer(1.0).timeout
	await _shot(dir + "/ui_feed.jpg")
	layer.queue_free()
	for kind: String in ["out", "dead"]:
		var page: CanvasLayer = Result.new()
		root.add_child(page)
		var s := base.duplicate(true)
		s.kind = kind
		page.call("present", s)
		await create_timer(2.6 if kind == "out" else 0.5).timeout
		await _shot(dir + "/ui_" + kind + ".jpg")
		page.queue_free()
	quit()
