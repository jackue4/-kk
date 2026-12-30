extends RefCounted
## 拾取卡的合并：同样的并成一张写 ×N（2026-12-29 用户定）。单机 / 局域网（raid_manager.gd）和连服务端（net_v2/raid_bag.gd）共用这一份。
## 哪些算同样的和仓库叠格一条规则（Profile.stack_key，装备每件独一份、不并）。

const Profile := preload("res://scripts/raid_profile.gd")


## entries = [[来源, 箱子里第几件（单件是 -1）, 物品], ...]，近的在前。
## 返回 [{key, item, n, worth, parts}, ...]：worth = 这一叠一共值多少，parts = 里面每件的 [来源, 箱子里第几件]；按每叠最近的那件排
static func group(entries: Array) -> Array:
	var out: Array = []
	var at := {}
	for e: Array in entries:
		var it: Dictionary = e[2]
		var key := Profile.stack_key(it)
		if not at.has(key):
			at[key] = out.size()
			out.append({"key": key, "item": it, "n": 0, "worth": 0, "parts": []})
		var st: Dictionary = out[int(at[key])]
		st["n"] = int(st["n"]) + maxi(int(it.get("n", 1)), 1)
		st["worth"] = int(st["worth"]) + int(it.get("value", 0))
		(st["parts"] as Array).append([e[0], int(e[1])])
	return out
