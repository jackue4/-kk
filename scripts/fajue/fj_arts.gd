extends RefCounted
## 法诀 · 神通：藏在诀链里的配方。某一道法术名下的修饰**恰好**是某个组合时，它不再只是数值相叠，而是质变成一道有名字的神通
## （另一套形态 + 专属表现 + 出手题字）。配方不公开：玩家自己试出来，或者拿到残谱（只写一半）。试出来就记进存档（FjStore.learn）。
## 匹配只看「这道法术 + 它名下修饰的种类和层数」，修饰之间的先后不论；多一条少一条都不算。
## 「剑冰合璧」是唯一一条跨两道法术的：双发 + 光秃秃的飞剑 + 光秃秃的玄冰锥。
## 故意不写 class_name：const FjArts := preload("res://scripts/fajue/fj_arts.gd")。

const GOLD := Color(1.0, 0.86, 0.5)
## 万剑归宗的柄数：配方里的两个一化三 = WANJIAN_BASE 柄，每多一个添 WANJIAN_STEP 柄，叠到 WANJIAN_TRI_MAX 个为止（15 / 24 / 33）
const WANJIAN_TRI := 2
const WANJIAN_TRI_MAX := 4
const WANJIAN_BASE := 15
const WANJIAN_STEP := 9

## id → {name, spell, mods（排好序的修饰 id）, tip 一句话, hint 残谱上露出来的那几枚（配方里的下标，法术算最后一枚）}
const ARTS := {
	"wanjian": {"name": "万剑归宗", "spell": "sword", "mods": ["seek", "tri", "tri"], "more": "tri",
		"tip": "身后拼成剑伞，齐发追魂；一化三越多伞越满", "hint": [0, 3]},
	"tianjian": {"name": "天剑", "spell": "sword", "mods": ["giant", "sky"],
		"tip": "天门里落下一柄擎天巨剑", "hint": [1]},
	"jianlun": {"name": "回风剑轮", "spell": "sword", "mods": ["boomer", "giant"],
		"tip": "巨剑抡成一面剑轮，去回一路连斩", "hint": [0]},
	"zhoutian": {"name": "周天剑阵", "spell": "sword", "mods": ["orbit", "tri"],
		"tip": "六剑绕身护体六息，散阵时齐射", "hint": [0]},
	"bingyu": {"name": "玄冰狱", "spell": "ice", "mods": ["linger", "sky"],
		"tip": "落地成狱，阵里的敌人当场冻住", "hint": [2]},
	"shenzhen": {"name": "冰魄神针", "spell": "ice", "mods": ["swift", "tri"],
		"tip": "五枚冰针一线穿空，连穿带冻", "hint": [0]},
	"jiuxiao": {"name": "九霄冰陨", "spell": "ice", "mods": ["sky", "tri", "tri"],
		"tip": "九枚玄冰接连砸下，盖住一片", "hint": [0, 3]},
	"hebi": {"name": "剑冰合璧", "spell": "sword", "mods": [], "pair": true,
		"tip": "剑裹玄冰同出，中者即冻即碎", "hint": [0, 2]},
}
const ORDER := ["zhoutian", "tianjian", "jianlun", "wanjian", "shenzhen", "bingyu", "jiuxiao", "hebi"]
## 一上来就带着残谱的（其余的要去大世界找残谱，或者自己悟）
const STARTER_HINTS := ["zhoutian", "tianjian", "shenzhen", "hebi"]


static func has(id: String) -> bool:
	return ARTS.has(id)


static func name_of(id: String) -> String:
	return str(ARTS[id]["name"]) if ARTS.has(id) else ""


## 这道法术（已经算好的 spec）是不是哪道神通。返回 id 或 ""
static func match_spec(spec: Dictionary) -> String:
	var mods: Array = (spec["mods"] as Array).duplicate()
	mods.sort()
	for id: String in ORDER:
		var a: Dictionary = ARTS[id]
		if bool(a.get("pair", false)) or str(a["spell"]) != str(spec["spell"]):
			continue
		var want: Array = a["mods"]
		if mods == want:
			return id
		# 配方里标了 more 的那一条修饰可以多叠（万剑归宗：一化三叠得越多剑越多）：把多出来的那几条拿掉再比，别的修饰照旧多一条都不算
		var more := str(a.get("more", ""))
		if more != "" and mods.size() > want.size():
			var rest := mods.duplicate()
			var extra := mods.size() - want.size()
			while extra > 0 and rest.has(more):
				rest.erase(more)
				extra -= 1
			if extra == 0 and rest == want:
				return id
	return ""


## 一个出手单元是不是「剑冰合璧」：一条双发 + 两道法术（一剑一冰）都不带修饰
static func match_pair(unit: Dictionary) -> bool:
	var gs: Array = unit["groups"]
	if gs.size() != 2 or (unit["twin"] as Array).size() != 1:
		return false
	var seen := {}
	for g: Dictionary in gs:
		if not (g["mods"] as Array).is_empty():
			return false
		seen[str(g["spell"])] = true
	return seen.has("sword") and seen.has("ice")


## 配方摆出来是哪几枚（界面上画残谱 / 已悟的配方用）：修饰在前、法术在后；合璧 = 双 剑 冰
static func pieces(id: String) -> Array:
	var a: Dictionary = ARTS[id]
	if bool(a.get("pair", false)):
		return ["twin", "sword", "ice"]
	var out: Array = (a["mods"] as Array).duplicate()
	out.append(str(a["spell"]))
	return out


## 把一道法术的参数改成神通的（原地改 spec）
static func apply(spec: Dictionary, id: String) -> void:
	spec["art"] = id
	match id:
		"wanjian":
			# 柄数跟着一化三走：两个 15 柄，每多叠一个再添 9 柄，叠到四个 33 柄 = 身后那把伞排满
			# （伞面 250°，33 柄时相邻两柄隔 7.8°，里层的剑格正好一个挨一个；再多就互相穿插了）。每柄的伤害不变。
			# 过了四个不再添剑，照一化三封顶的老规矩每个只加两成半伤害
			var tri := maxi(int(spec.get("tri", WANJIAN_TRI)), WANJIAN_TRI)
			spec["count"] = WANJIAN_BASE + WANJIAN_STEP * (mini(tri, WANJIAN_TRI_MAX) - WANJIAN_TRI)
			spec["dmg"] = 0.3 * pow(1.25, float(maxi(tri - WANJIAN_TRI_MAX, 0)))
			spec["array"] = true          # 先在身后展成剑屏，再一柄柄追出去
			spec["speed"] = float(spec["speed"]) * 1.1
		"tianjian":
			spec["scale"] = float(spec["scale"]) * 1.5
			spec["dmg"] = float(spec["dmg"]) * 1.5
			spec["hit_r"] = float(spec["hit_r"]) * 1.4
			spec["kb"] = float(spec["kb"]) * 1.3
			spec["quake"] = true
		"jianlun":
			spec["rehit"] = 0.26          # 剑轮：同一个目标隔这么久再斩一次
			spec["dwell"] = 0.85          # 到了目标身上先磨一会儿再回来
			spec["dmg"] = float(spec["dmg"]) * 0.42
			spec["speed"] = float(spec["speed"]) * 0.78
			spec["hit_r"] = float(spec["hit_r"]) * 1.25
			spec["wheel"] = true
		"zhoutian":
			spec["count"] = 6
			spec["dmg"] = 0.55
			spec["orbit_dur"] = 6.0
			spec["orbit_dmg"] = 0.36
			spec["orbit_turns"] = 0.9
		"bingyu":
			spec["field_k"] = 1.55
			spec["field_life"] = 4.5
			spec["field_freeze"] = true
			spec["dmg"] = float(spec["dmg"]) * 1.15
		"shenzhen":
			spec["count"] = 5
			spec["scale"] = 0.6
			spec["dmg"] = 0.72
			spec["pierce"] = 2
			spec["hit_r"] = 0.8
			spec["needle"] = true         # 五枚一线排开直穿，不走弧
		"jiuxiao":
			spec["count"] = 9
			spec["scale"] = 1.35
			spec["dmg"] = 0.7
			spec["rain"] = true           # 九枚一枚接一枚落，盖住一片
			spec["hit_r"] = float(spec["hit_r"]) * 1.2
		"hebi":
			spec["companion"] = "ice"     # 剑身上裹两枚玄冰一路旋着走
			spec["dmg"] = 2.7
			spec["chill"] = 0
			spec["shatter_hit"] = true    # 中者即冻即碎
			spec["scale"] = 1.25
			spec["speed"] = 30.0
			spec["hit_r"] = 1.1
