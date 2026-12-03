extends "res://_tasks/promo/shots/c_base.gd"
## 天工秘所风光：机关古坊全景（天工楼 / 围墙光幕）、双子斗场、坊间低机位、地下尸傀密窟

func run() -> void:
	set_realm(4)
	lv = await enter_level("lab")
	ui_hide()
	var rd: Variant = lv.get("raid")
	say("spawn=%s layer=%s raid=%s" % [str(lv.call("spawn_point")), str(lv.get("layer")), str(rd)])
	if rd != null:
		for e: Dictionary in (rd.get("_extracts") as Array):
			say("extract %s %s active=%s" % [str(e.get("name", "")), str(e["pos"]), str(e.get("active", false))])
	for e2: Dictionary in lv.call("points", "link"):
		say("link %s a=%s b=%s" % [str(e2.get("id", "")), str(e2["a"]), str(e2["b"])])
	var Y := 50.0
	# 1 全景：绕天工楼的大环绕
	await orbit_clip("c_lab_wide", Vector3(0, Y + 30.0, 4), Vector3(2, Y + 6.0, 4), 150.0, 100.0, 70.0, 38.0, 2.5, 3.7, 7.0, 55.0, 50.0)
	# 2 双子斗场：下沉的圆形斗场
	await orbit_clip("c_lab_bowl", Vector3(312, Y + 20.0, 21), Vector3(312, Y - 12.0, 21), 74.0, 52.0, 46.0, 26.0, 4.2, 5.4, 6.5, 55.0, 50.0)
	# 3 坊间：贴着路面推向天工楼
	await path_clip("c_lab_street", Vector3(2, Y + 30.0, 70), [
		{"pos": Vector3(14, gy(14, 150) + 2.0, 150), "look": Vector3(2, Y + 8.0, 4), "fov": 50.0},
		{"pos": Vector3(6, gy(6, 100) + 3.0, 100), "look": Vector3(2, Y + 8.0, 4), "fov": 50.0},
		{"pos": Vector3(0, gy(0, 56) + 5.0, 56), "look": Vector3(2, Y + 9.0, 4), "fov": 48.0}], 6.5)
	# 4 百炼坊
	await orbit_clip("c_lab_factory", Vector3(6, Y + 30.0, 251), Vector3(6, Y + 5.0, 251), 96.0, 72.0, 40.0, 24.0, 0.2, 1.3, 6.5, 55.0, 50.0)
	# 5 地下：尸傀密窟
	await orbit_clip("c_lab_under", Vector3(901, 14.0, -2), Vector3(901, 13.0, -2), 24.0, 18.0, 5.0, 10.0, 0.4, 2.4, 7.0, 64.0, 60.0)
