extends SceneTree
## VS-01 · 载具拥有 / 买车自检（不碰玩家存档：存读档改到 user://xiuxian_profile_owntest.json）
##   Godot --headless --path . -s res://_tasks/vehicle/own_test.gd     末行 [own] RESULT PASS
const TEST := "user://xiuxian_profile_owntest.json"
var fails := 0


func _ck(nm: String, c: bool) -> void:
	print("[own] ", "PASS " if c else "FAIL ", nm)
	if not c:
		fails += 1


func _init() -> void:
	var Profile: GDScript = load("res://scripts/raid_profile.gd")
	var Own: GDScript = load("res://scripts/vehicle/vh_own.gd")
	var Tune: GDScript = load("res://scripts/vehicle/vh_tune.gd")
	var Air: GDScript = load("res://scripts/vehicle/vh_air.gd")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST))
	Profile.set("path_override", TEST)
	Profile.set("_d", {})
	var order: Array = Tune.get_script_constant_map()["ORDER"]
	var aorder: Array = Air.get_script_constant_map()["ORDER"]
	# 表
	var all: Array = Own.call("ids")
	_ck("车 %d 台 + 飞行器 %d 台都在列表里" % [order.size(), aorder.size()], all.size() == order.size() + aorder.size() and order.size() == 8)
	var qmap: Dictionary = Own.get_script_constant_map()["QUALITY"]
	_ck("每台都定了品质", all.all(func(id: String) -> bool: return qmap.has(id)))
	var cp: Array = Own.get_script_constant_map()["CAR_PRICE"]
	var ap: Array = Own.get_script_constant_map()["AIR_PRICE"]
	var up := true
	for i in range(1, cp.size()):
		up = up and int(cp[i]) > int(cp[i - 1]) * 1.6 and int(ap[i]) > int(ap[i - 1])
	_ck("品质越高越贵（每档至少贵六成）", up)
	_ck("同品质飞行器比车贵", range(cp.size()).all(func(i: int) -> bool: return int(ap[i]) > int(cp[i])))
	_ck("最便宜的车也要 3 万灵石以上（不能卖太便宜）", int(cp[0]) >= 30000)
	var last := -1
	var sorted_ok := true
	for id: String in all:
		if Own.call("is_air", id):
			break
		sorted_ok = sorted_ok and int(Own.call("price", id)) >= last
		last = int(Own.call("price", id))
	_ck("列表里车按价格从低到高", sorted_ok and str(all[0]) == "cat")
	# 新号
	_ck("新号：喵喵免费、已拥有", bool(Own.call("owned", "cat")) and int(Own.call("price", "cat")) == 0)
	_ck("新号：别的车和飞行器都没有", all.filter(func(id: String) -> bool: return id != "cat" and bool(Own.call("owned", id))).is_empty())
	_ck("新号：pick 没买的车 → 喵喵", str(Own.call("pick", "meteor")) == "cat" and str(Own.call("pick", "cat")) == "cat")
	_ck("新号：手柄换车只在喵喵上转", str(Own.call("next_owned", "cat")) == "cat")
	# 买
	var ls0 := int(Profile.call("lingshi"))
	_ck("灵石不够买不了，也不扣", str(Own.call("buy", "meteor")) == "灵石不足" and int(Profile.call("lingshi")) == ls0 and not bool(Own.call("owned", "meteor")))
	Profile.call("add_lingshi", 500000)
	var ls1 := int(Profile.call("lingshi"))
	var pm := int(Own.call("price", "meteor"))
	_ck("买流星：成功、扣的正好是标价", str(Own.call("buy", "meteor")) == "" and int(Profile.call("lingshi")) == ls1 - pm and bool(Own.call("owned", "meteor")))
	_ck("已经有了再买：拒绝、不扣", str(Own.call("buy", "meteor")) == "已经拥有" and int(Profile.call("lingshi")) == ls1 - pm)
	_ck("喵喵不用买", str(Own.call("buy", "cat")) == "已经拥有")
	_ck("不认识的 id 买不了", str(Own.call("buy", "ufo")) == "没有这辆车")
	_ck("买飞行器：竹蜻蜓", str(Own.call("buy", "bamboo")) == "" and bool(Own.call("owned", "bamboo")))
	_ck("飞行器能开（2026-12-17 VA-01 起）", bool(Air.call("usable", "bamboo")) and not bool(Air.call("usable", "ufo")))
	_ck("手柄换车：喵喵 → 流星 → 喵喵（飞行器不算）", str(Own.call("next_owned", "cat")) == "meteor" and str(Own.call("next_owned", "meteor")) == "cat")
	_ck("拥有的车 = 流星、喵喵", Own.call("owned_cars") == ["meteor", "cat"])
	# 存读档
	var ls2 := int(Profile.call("lingshi"))
	Profile.set("_d", {})
	_ck("重读存档：拥有和灵石都在", bool(Own.call("owned", "meteor")) and bool(Own.call("owned", "bamboo")) and int(Profile.call("lingshi")) == ls2 and not bool(Own.call("owned", "wolf")))
	# 坏数据
	(Profile.call("data") as Dictionary)["garage"] = {"own": ["meteor", "meteor", 3, "ufo", "cat", null]}
	_ck("坏数据：去重、去掉不认识的", (Own.call("_store") as Dictionary)["own"] == ["meteor"])
	(Profile.call("data") as Dictionary)["garage"] = "坏了"
	_ck("坏数据：整块不是字典 → 当空的", not bool(Own.call("owned", "meteor")) and bool(Own.call("owned", "cat")))
	# 资源都在
	var miss: Array = []
	for id: String in order:
		for q: String in ["body", "wf", "wr"]:
			if not ResourceLoader.exists("res://assets/vehicle/%s_%s.res" % [id, q]):
				miss.append("%s_%s" % [id, q])
		if not ResourceLoader.exists("res://assets/vehicle/%s.webp" % id):
			miss.append(id + ".webp")
	for id: String in aorder:
		var m: Node3D = Air.call("model", id)
		if m.get_child_count() == 0 or (m.get_child(0) as MeshInstance3D).mesh == null:
			miss.append(id + "_body")
		m.free()
	_ck("车和飞行器的网格、贴图都在 %s" % str(miss), miss.is_empty())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST))
	print("[own] RESULT ", "PASS" if fails == 0 else "FAIL × %d" % fails)
	quit(0 if fails == 0 else 1)
