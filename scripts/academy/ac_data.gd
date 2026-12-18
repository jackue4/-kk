extends RefCounted
## 学院大厅的公告和排行榜数据（2026-12-11）：大屏（ac_board.gd）和两个界面（ac_notice_ui / ac_rank_ui）共用。
##   · 公告：assets/academy/notices.json，想改公告直接改那个文件就行（不用动代码）
##   · 排行榜：自己 + 局域网里的同学（在线的实时算，见过的记在 user://ac_rank.json）+ 一批明确标着「学院 NPC」的陪跑
## 战力用的是玩家牌上那个公式（combat_stats.power）；别的同学没有广播装备，按等级光身算。
## 故意不写 class_name：用 preload 引用。

const Profile := preload("res://scripts/raid_profile.gd")
const Prog := preload("res://scripts/progression.gd")
const CS := preload("res://scripts/combat_stats.gd")
const Realm := preload("res://scripts/realm.gd")
const Remote := preload("res://scripts/remote_player.gd")
const NOTICES := "res://assets/academy/notices.json"
const SEEN := "user://ac_rank.json"
const SEEN_MAX := 40
## 陪跑的学院 NPC：名字、等级（改等级就改了他们的战力）
const NPCS := [["学生会长 · 凛", 88], ["剑道部 · 千早", 74], ["风纪委员 · 朔夜", 61], ["机甲社 · 阿格", 52], ["灵植社 · 小满", 43],
		["图书委员 · 未央", 34], ["田径部 · 烈", 25], ["天文社 · 星野", 17], ["轻音部 · 奏", 9], ["转学生 · 铃", 3]]

static var _notes: Array = []
static var _seen: Dictionary = {}
static var _seen_ok := false


static func notices() -> Array:
	if _notes.is_empty():
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(NOTICES))
		if v is Dictionary and (v as Dictionary).get("notices") is Array:
			_notes = (v as Dictionary)["notices"]
	return _notes


static func _power(lv: int) -> float:
	return CS.power(Prog.realm_of(lv), lv, {})


static func _load_seen() -> void:
	if _seen_ok:
		return
	_seen_ok = true
	if Profile.test_mode() or not FileAccess.file_exists(SEEN):
		return
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(SEEN))
	if v is Dictionary:
		for k: String in (v as Dictionary):
			if (v as Dictionary)[k] is float or (v as Dictionary)[k] is int:
				_seen[k] = clampi(int((v as Dictionary)[k]), 1, Prog.MAX_LV)


static func _save_seen() -> void:
	if Profile.test_mode():
		return
	var f := FileAccess.open(SEEN, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_seen))


## 排好序的一列：{no, name, lv, rank（段位几级）, power, pw（写出来的战力）, me, online, npc}
static func ranking(hub: Node) -> Array:
	# 远端不读写局域网同名缓存，榜单和本人标识只认本房匿名号。
	if hub.has_meta("server_room"):
		var snap: Dictionary = hub.get_meta("room_presence", {})
		var ranked := []
		for peer: Dictionary in snap.get("list", []):
			var lv := int(peer.lv)
			var power := float(peer.power)
			ranked.append({"name": str(peer.name) if peer.name else "道友", "lv": lv, "power": power,
				"rank": Remote.realm_tag(Prog.realm_of(lv), lv), "pw": Prog.short_num(power),
				"me": peer.id == snap.self, "online": peer.online, "npc": false})
		ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.power > b.power)
		for i in ranked.size():
			ranked[i]["no"] = i + 1
		return ranked
	_load_seen()
	var rows: Array = []
	var pres: Node = hub.get("presence")
	var my := "我"
	var online := {}
	if pres != null:
		my = str(pres.call("my_name"))
		var peers: Dictionary = pres.get("peers")
		var dirty := false
		for tk: int in peers:
			var p: Dictionary = peers[tk]
			var nm := str(p["name"])
			var lv := clampi(int(p["lv"]), 1, Prog.MAX_LV)
			online[nm] = true
			if nm != my and int(_seen.get(nm, 0)) != lv:
				_seen[nm] = lv
				dirty = true
		if dirty:
			while _seen.size() > SEEN_MAX:
				_seen.erase(_seen.keys()[0])
			_save_seen()
	var mlv := clampi(int(Profile.lv()), 1, Prog.MAX_LV)
	rows.append({"name": my, "lv": mlv, "power": float(hub.call("_power_now")), "me": true, "online": true, "npc": false})
	for nm2: String in _seen:
		if nm2 != my:
			var l2 := int(_seen[nm2])
			rows.append({"name": nm2, "lv": l2, "power": _power(l2), "me": false, "online": online.has(nm2), "npc": false})
	for n: Array in NPCS:
		rows.append({"name": str(n[0]), "lv": int(n[1]), "power": _power(int(n[1])), "me": false, "online": false, "npc": true})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["power"]) > float(b["power"]))
	for i in rows.size():
		var r: Dictionary = rows[i]
		r["no"] = i + 1
		r["rank"] = Remote.realm_tag(Prog.realm_of(int(r["lv"])), int(r["lv"]))
		r["pw"] = Prog.short_num(float(r["power"]))
	return rows
