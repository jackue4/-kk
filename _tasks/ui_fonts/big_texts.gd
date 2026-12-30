extends RefCounted
## PF-182：全游戏会用大字（≥ 48 号的界面字、3D 名牌）写出来的固定文案。bake_msdf.gd 照这份烘字形，bake_check.gd 照这份查漏。
## 网页上现场算一个字的距离场，K20 要一百多毫秒：玩家头一回倒下时「陨落 · 等待再起」少烘三个字，就卡了半秒。
## `VK.label("固定文案", 48 以上, …)` 会从源码里自动扫到，别的写法（拼出来的、从表里取的）加在 texts() 里。
## 只有备战、商店那几页用的加在 menus() 里。


## {"title": 标题字体要用的字, "body": 正文字体要用的字}
static func texts() -> Dictionary:
	var prime: Dictionary = (load("res://scripts/inherit/glyph_prime.gd") as GDScript).get_script_constant_map()
	var gp: GDScript = load("res://scripts/inherit/glyph_prime.gd")
	var out := {"title": str(prime["COMBO"]) + str(prime["ELITE"]) + str(gp.call("_mob_names", true)),
			"body": str(prime["PLATE"]) + str(gp.call("_mob_names", false))}
	# 学院里学生头上的话：走近才说，碰上哪句算哪句
	for one: Dictionary in (load("res://scripts/academy/ac_people.gd") as GDScript).get_script_constant_map()["ROSTER"]:
		out["title"] += str(one.get("say", ""))
	# 公告标题、两块大屏和两张全屏页的页头、擂台灯牌、传送门
	for one: Variant in JSON.parse_string(FileAccess.get_file_as_string("res://assets/academy/notices.json")):
		if one is Dictionary:
			out["title"] += str((one as Dictionary).get("title", ""))
	out["title"] += "学院公告学院排行榜FIGHTING1V1 BATTLE择境门回主城"
	# 段位页的大段位名、升级页的「觉醒者 3 级」、装备舱卡头的英文、价钱
	for r: Dictionary in (load("res://scripts/realm.gd") as GDScript).get_script_constant_map()["LIST"]:
		out["title"] += str(r["name"])
	for en: Variant in ((load("res://scripts/gear/gear_defs.gd") as GDScript).get_script_constant_map()["SLOT_EN"] as Dictionary).values():
		out["title"] += str(en)
	out["title"] += "LEGACY级0123456789.,/%+-万亿"
	# 开门转场那两行（UI-01）
	for key: String in ["ENTRIES", "OTHER"]:
		for v: Array in ((load("res://scripts/entry_gate.gd") as GDScript).get_script_constant_map()[key] as Dictionary).values():
			out["title"] += str(v[0]) + str(v[1])
	# 解锁提示的大字：开了什么
	for v: Dictionary in (load("res://scripts/unlocks.gd") as GDScript).get_script_constant_map()["LIST"]:
		out["title"] += str(v["title"])
	var re := RegEx.create_from_string("\\blabel\\(\"([^\"]+)\", *(\\d+)([^\\n]*)")
	for path in _scripts("res://scripts"):
		for m in re.search_all(FileAccess.get_file_as_string(path)):
			if int(m.get_string(2)) >= 48:
				out["title" if m.get_string(3).contains("true") else "body"] += m.get_string(1)
	return out


## 备战、养成、商店和买卖弹窗的大字（UI-01，正文字）：能到手的传承名、剑光名、段位名、等级价钱、弹窗报幕。
## 只在这几页用，烘进内容包 common_cards，开页才读、关页就撤（vk.gd 的 menu_big），不占开机和常驻内存。
## 斜体大字也用这份正的（VK.big 推斜），不用另烘。改完只重烘这一份：bake_msdf.gd 带 --menus
static func menus() -> String:
	var out := "0123456789.,×+-/%?！／万亿级拳剑魔法空着如也满了开放第格抽换到手做好出传说穿上脱下卖掉扩容带亮相补给拳头先打再说一刀两断排好队放鉴定开盒回血爆仓道具走材料钱装备挑清场最大点买入单工新换人上场它"
	var defs: GDScript = load("res://scripts/inherit/inherit_defs.gd")
	for id: String in defs.call("ids"):
		if bool(defs.call("playable", id)):
			out += str(defs.call("name_of", id))
	for k: Dictionary in ((load("res://scripts/weapon_skin/ws.gd") as GDScript).get_script_constant_map()["SKINS"] as Dictionary).values():
		out += str(k["name"])
	for r: Dictionary in (load("res://scripts/realm.gd") as GDScript).get_script_constant_map()["LIST"]:      # 段位页的段位名
		out += str(r["name"])
	return out


## 都市计划的大字：弹窗报幕、购买页页头、下一季的「S2」。烘进它自己的包 common_season，用法和 menus() 一样
static func season() -> String:
	var t: Dictionary = (load("res://scripts/season/sp_text.gd") as GDScript).get_script_constant_map()
	return "S0123456789升到级！启动，到手解锁" + str(t["NAME"]) + "".join(PackedStringArray(t["TIER"]))


static func _scripts(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_scripts(dir.path_join(d)))
	return out
