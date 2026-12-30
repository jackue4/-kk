extends RefCounted
## NQ-01 新手任务 · 存档（设计 _tasks/newbie/DESIGN.md 第 8、10 节）。
## Profile.data()["quest"] = {"v": 1, "cur": 现在这条任务的 id（"" = 没有 / 毕业了）, "done": [做完的 id], "seen": [看过的教学卡],
##   "life": {只学一次的动作: 1}（开背包、扫描、上车：接任务前就做过的，接到时直接过）, "later": [先放一放的 id], "back": 补做完放一放的那条以后回到哪条, "skip": 整套跳过}
## 第一次读到（没有这个键）：没打过、1 级的新号从 1-1 开始；别的号当作已毕业，什么都不弹。
## 任务不发奖励，这里只影响提示，不碰信用点、装备、等级。联机时跟账号走：服务端存一份同样的内容（Profile.remote_notes()），
## 本机先改、随后送过去；还没收到账号那份时当作关着，收到后 Profile.remote_actions().notes_changed 会响一声。
## 自检 / 演示（命令行带 -- 参数）默认不开；`--new-player` 走正式流程（全新测试档），`--quest=2-3` 从某一条开始。
## 故意不写 class_name：const QStore := preload("res://scripts/quest/qs_store.gd")。

const Profile := preload("res://scripts/raid_profile.gd")
const QD := preload("res://scripts/quest/qs_defs.gd")


static var _remote: Dictionary = {}      # 联机时账号那份换成和本机存档一样的写法
static var _remote_stamp := 0
static var _remote_of := 0


static func _arg_quest() -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--quest="):
			var id := a.get_slice("=", 1)
			return id if not QD.quest(id).is_empty() else ""
	return ""


static func enabled() -> bool:
	if Profile.is_remote():
		return not Profile.remote_notes().is_empty()
	if Profile.test_mode() and not OS.get_cmdline_user_args().has("--new-player") and _arg_quest() == "":
		return false
	return true


static func data() -> Dictionary:
	if not enabled():
		return {"v": 1, "cur": "", "done": [], "seen": [], "life": {}, "later": [], "back": "", "skip": true}
	if Profile.is_remote():
		return _remote_data()
	var d: Dictionary = Profile.data()
	var u: Variant = d.get("quest")
	if u is Dictionary:
		return u
	var st: Dictionary = Profile.stats()
	var fresh := int(st.get("raids", 0)) == 0 and int(d.get("lv", 1)) <= 1 and int(d.get("realm", 0)) == 0
	var q := {"v": 1, "cur": str(QD.QUESTS[0]["id"]) if fresh else "", "done": [], "seen": [], "life": {}, "later": [], "back": "", "skip": not fresh}
	var forced := _arg_quest()
	if forced != "":
		q["cur"] = forced
		q["skip"] = false
	d["quest"] = q
	return q


static func _remote_data() -> Dictionary:
	var actions := Profile.remote_actions()
	if _remote_stamp == actions.notes_stamp() and _remote_of == actions.get_instance_id():
		return _remote
	_remote_stamp = actions.notes_stamp()
	_remote_of = actions.get_instance_id()
	var n: Dictionary = Profile.remote_notes()["newbie"]
	var life_v := {}
	for act: Variant in n.get("life", []):
		life_v[str(act)] = 1
	_remote = {"v": 1, "cur": str(n.get("cur", "")), "done": (n.get("done", []) as Array).duplicate(), "seen": (n.get("seen", []) as Array).duplicate(),
			"life": life_v, "later": (n.get("later", []) as Array).duplicate(), "back": str(n.get("back", "")), "skip": bool(n.get("skip", true))}
	return _remote


static func save() -> void:
	if Profile.is_remote():
		if enabled():
			var u := _remote_data()
			Profile.remote_note("newbie", {"cur": u["cur"], "done": (u["done"] as Array).duplicate(), "seen": (u["seen"] as Array).duplicate(),
					"life": (u["life"] as Dictionary).keys(), "later": (u["later"] as Array).duplicate(), "back": u["back"], "skip": u["skip"]})
		return
	if enabled():
		Profile.save()


static func cur() -> String:
	var id := str(data().get("cur", ""))
	return id if not QD.quest(id).is_empty() else ""      # 任务表改过、旧 id 没了：当作没有


## 还没毕业
static func active() -> bool:
	return cur() != ""


static func chapter() -> int:
	return int(QD.quest(cur()).get("ch", 0))


static func set_cur(id: String) -> void:
	data()["cur"] = id
	save()


static func mark_done(id: String) -> void:
	var l: Array = data()["done"]
	if not l.has(id):
		l.append(id)


static func seen(card: String) -> bool:
	return (data()["seen"] as Array).has(card)


static func mark_seen(card: String) -> void:
	var l: Array = data()["seen"]
	if not l.has(card):
		l.append(card)
		save()


static func life(act: String) -> int:
	return int((data()["life"] as Dictionary).get(act, 0))


static func mark_life(act: String) -> void:
	if life(act) == 0:
		(data()["life"] as Dictionary)[act] = 1
		save()


static func skip_all() -> void:
	var u := data()
	u["cur"] = ""
	u["skip"] = true
	u["later"] = []
	u["back"] = ""
	save()
