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
	var Econ: GDScript = load("res://scripts/economy/econ_rules.gd")
	var prices: Dictionary = Econ.get_script_constant_map()["VEHICLES"]
	_ck("经济表里正好是除喵喵外的每一台", prices.size() == all.size() - 1 and all.all(func(id: String) -> bool: return id == "cat" or int(prices.get(id, 0)) > 0))
	_ck("界面标价就是经济表的价", all.all(func(id: String) -> bool: return int(Own.call("price", id)) == int(prices.get(id, 0))))
	var paid := all.filter(func(id: String) -> bool: return id != "cat")
	var up := true
	for a: String in paid:
		for b: String in paid:
			if int(qmap[a]) > int(qmap[b]) and bool(Own.call("is_air", a)) == bool(Own.call("is_air", b)):
				up = up and int(prices[a]) > int(prices[b])
			elif int(qmap[a]) == int(qmap[b]) and bool(Own.call("is_air", a)) and not bool(Own.call("is_air", b)):
				up = up and int(prices[a]) > int(prices[b])
	_ck("品质越高越贵，同品质飞行器比车贵", up)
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
	var gap := int(Own.call("price", "meteor")) - ls0
	_ck("信用点不够买不了，也不扣", str(Own.call("buy", "meteor")) == "还差 %s 信用点" % (load("res://scripts/vivid/vk.gd") as GDScript).call("fmt_int", gap) and int(Own.call("short", "meteor")) == gap and int(Profile.call("lingshi")) == ls0 and not bool(Own.call("owned", "meteor")))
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
	_ck("重读存档：拥有和信用点都在", bool(Own.call("owned", "meteor")) and bool(Own.call("owned", "bamboo")) and int(Profile.call("lingshi")) == ls2 and not bool(Own.call("owned", "wolf")))
	# 坏数据
	(Profile.call("data") as Dictionary)["garage"] = {"own": ["meteor", "meteor", 3, "ufo", "cat", null]}
	_ck("坏数据：去重、去掉不认识的", (Own.call("_store") as Dictionary)["own"] == ["meteor"])
	(Profile.call("data") as Dictionary)["garage"] = "坏了"
	_ck("坏数据：整块不是字典 → 当空的", not bool(Own.call("owned", "meteor")) and bool(Own.call("owned", "cat")))
	_remote(Own, Profile)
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


## 联机：只发意图，拥有和余额等账号确认；一次只有一笔在途
func _remote(Own: GDScript, Profile: GDScript) -> void:
	var fake: RefCounted = (load("res://_tasks/vehicle/remote_fake.gd") as GDScript).new()
	var sent: Array = fake.t.sent
	fake.bind(100000, ["wolf"], false)
	_ck("联机：账号没到，只有喵喵、买不了", bool(Own.call("owned", "cat")) and not bool(Own.call("owned", "wolf")) and str(Own.call("buy", "meteor")) != "" and sent.is_empty())
	fake._push("")
	_ck("联机：拥有读服务端下发的表", bool(Own.call("owned", "wolf")) and not bool(Own.call("owned", "meteor")) and int(Own.call("owned_count", true)) == 2)
	_ck("联机：已有的、买不起的不发请求", str(Own.call("buy", "wolf")) == "已经拥有" and str(Own.call("buy", "kite")) == "还差 388,800 信用点" and str(Own.call("buy", "cat")) == "已经拥有" and sent.is_empty())
	_ck("联机：买流星只发出一条意图", str(Own.call("buy", "meteor")) == "" and sent.size() == 1 and sent[0].op == "gear" and sent[0].action == {"op": "buy-vehicle", "id": "meteor"})
	_ck("联机：确认前不扣钱、不给车", int(Profile.call("lingshi")) == 100000 and not bool(Own.call("owned", "meteor")))
	_ck("联机：等结果时再点不会买第二次", str(Own.call("buy", "meteor")) != "" and str(Own.call("buy", "twist")) != "" and sent.size() == 1)
	fake.confirm_buy(38800)
	_ck("联机：确认后才扣钱、给车", int(Profile.call("lingshi")) == 61200 and bool(Own.call("owned", "meteor")))
	_ck("联机：被拒绝时什么都不变", str(Own.call("buy", "twist")) == "")
	fake.reject("INSUFFICIENT_LINGSHI")
	_ck("联机：拒绝后可以再试", int(Profile.call("lingshi")) == 61200 and not bool(Own.call("owned", "twist")) and sent.size() == 2)
	Own.call("buy", "twist")
	fake.reject("COMMIT_UNKNOWN")
	Own.call("buy", "twist")
	_ck("联机：结果不明时再点只核对账号", sent.size() == 4 and sent[3].op == "refresh" and not bool(Own.call("owned", "twist")))
	fake.refresh_done()
	_ck("联机：核对完可以继续买", bool(Profile.call("remote_ready")) and str(Own.call("why_not", "twist")) == "")
	fake.t.deliver("baseline", {"recoveryId": 1, "scene": {"mapId": "city"}})
	fake._push("")
	_ck("联机：历练中买不了", str(Own.call("buy", "twist")) == "回主城才能买载具" and sent.size() == 4)
	Profile.call("unbind_remote")
	Profile.set("_remote_mode", false)
