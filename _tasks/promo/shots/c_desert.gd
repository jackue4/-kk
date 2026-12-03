extends "res://_tasks/promo/shots/c_base.gd"
## 沙海古墟风光：黄金神塔、戈壁遗迹、下行峡谷的洞口、地下洞窟（绛罗场地 / 沙虫竞技场）

func run() -> void:
	set_realm(4)
	lv = await enter_level("desert")
	ui_hide()
	var rd: Variant = lv.get("raid")
	say("spawn=%s layer=%s raid=%s" % [str(lv.call("spawn_point")), str(lv.get("layer")), str(rd)])
	if rd != null:
		for e: Dictionary in (rd.get("_extracts") as Array):
			say("extract %s %s active=%s" % [str(e.get("name", "")), str(e["pos"]), str(e.get("active", false))])
	for e2: Dictionary in lv.call("points", "link"):
		say("link %s a=%s b=%s" % [str(e2.get("id", "")), str(e2["a"]), str(e2["b"])])
	var Y := 20.0
	# 1 黄金神塔：大环绕
	await orbit_clip("c_desert_pyramid", Vector3(12, Y + 40.0, 82), Vector3(12, Y + 12.0, 82), 150.0, 105.0, 62.0, 30.0, 0.5, 1.7, 7.0, 55.0, 50.0)
	# 2 贴着沙地的低机位：近处的遗迹，远处的神塔
	await path_clip("c_desert_low", Vector3(80, Y + 40.0, -10), [
		{"pos": Vector3(170, gy(170, -90) + 2.2, -90), "look": Vector3(12, Y + 16.0, 82), "fov": 46.0},
		{"pos": Vector3(150, gy(150, -60) + 3.5, -60), "look": Vector3(12, Y + 18.0, 82), "fov": 46.0},
		{"pos": Vector3(128, gy(128, -34) + 6.0, -34), "look": Vector3(12, Y + 20.0, 82), "fov": 44.0}], 6.0)
	# 3 北峡：沿峡谷往下飞到洞口
	await path_clip("c_desert_canyon", Vector3(-34, Y + 30.0, -91), [
		{"pos": Vector3(-110, Y + 16.0, -62), "look": Vector3(-60, Y + 2.0, -84), "fov": 58.0},
		{"pos": Vector3(-78, Y + 5.0, -76), "look": Vector3(-34, Y - 4.0, -91), "fov": 58.0},
		{"pos": Vector3(-44, Y - 2.0, -88), "look": Vector3(6, Y - 10.0, -100), "fov": 56.0},
		{"pos": Vector3(-16, Y - 6.5, -96), "look": Vector3(14, Y - 10.5, -101), "fov": 52.0}], 7.0)
	# 4 地下洞窟：绛罗场地大厅
	await orbit_clip("c_desert_cave_hall", Vector3(860, 21.0, 36), Vector3(860, 19.0, 36), 26.0, 20.0, 7.0, 12.0, 0.3, 2.2, 7.0, 62.0, 58.0)
	# 5 地下洞窟：沙虫竞技场
	await orbit_clip("c_desert_cave_arena", Vector3(1186, 20.0, -184), Vector3(1186, 18.0, -184), 36.0, 28.0, 8.0, 16.0, 3.6, 5.2, 7.0, 62.0, 58.0)
	# 6 洞里的隧道：贴着地往前飞
	await path_clip("c_desert_tunnel", Vector3(830, 20.0, 60), [
		{"pos": Vector3(862, 19.0, 70), "look": Vector3(842, 18.5, 112), "fov": 66.0},
		{"pos": Vector3(846, 19.5, 104), "look": Vector3(800, 19.0, 162), "fov": 66.0},
		{"pos": Vector3(806, 20.0, 154), "look": Vector3(768, 19.5, 198), "fov": 66.0}], 6.0)
