extends SceneTree
## 无界面小查：inherit_card.flip_to 同一张正面 → 翻完还是正面；卡背 → flip_to 同一张 → 翻成正面；换一张 → 正面
func _init() -> void:
	var Card: GDScript = load("res://scripts/inherit/inherit_card.gd")
	var c: Control = Card.new()
	root.add_child(c)
	c.size = Vector2(200, 300)
	await process_frame
	c.call("set_card", "hualong")
	await process_frame
	var bad := 0
	c.call("flip_to", "hualong", 0.2)
	for i in 40: await process_frame
	await create_timer(0.4).timeout
	if bool(c.call("is_back")): bad += 1; print("FAIL 正面同一张 flip_to 后停在背面")
	else: print("PASS 正面同一张 flip_to → 正面")
	c.call("flip_to_back", 0.2)
	await create_timer(0.4).timeout
	c.call("flip_to", "hualong", 0.2)
	await create_timer(0.4).timeout
	if bool(c.call("is_back")): bad += 1; print("FAIL 卡背同一张 flip_to 没翻回正面")
	else: print("PASS 卡背同一张 flip_to → 正面")
	c.call("flip_to", "tayun_bu", 0.2)
	await create_timer(0.4).timeout
	if bool(c.call("is_back")) or str(c.get("id")) != "tayun_bu": bad += 1; print("FAIL 换一张没到正面")
	else: print("PASS 换一张 → 正面")
	print("[flip] bad=%d" % bad)
	quit(bad)
