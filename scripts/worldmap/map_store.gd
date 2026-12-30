extends RefCounted
## 地图进度的存取：每关去过哪些格、哪些已经演过、自己插的点。只影响显示，不产生收益。
## 单机存本机 user://worldmap.json。联机跟账号走：服务端按账号各存一份，本机这份只当缓存（按账号编号分开），
##   进图时先用缓存画，服务端那份到了再合并；存的时候只送变过的那几段。
## backend 可以换成一个有同名两个函数的对象（自检用）：
##   fetch(who: String, level: String) -> Dictionary、put(who: String, level: String, data: Dictionary) -> void
## 注意：内容是客户端报的，服务端只核对格式和大小。不能拿它换收益（docs/08_协作约定 第十节）。
## 故意不写 class_name：const MapStore := preload("res://scripts/worldmap/map_store.gd")

const Profile := preload("res://scripts/raid_profile.gd")
const PATH := "user://worldmap.json"
const TEST_PATH := "user://worldmap_selftest.json"
const VERSION := 1

static var backend: Object = null
static var account := ""
static var path_override := ""
static var _all := {}
static var _from := ""
# 联机：服务端那份现在是什么样，送的时候拿它比出变过的部分
const ONLINE := ["city", "nyc", "sfgate", "tokyo_tower"]
const CHUNK := 720
static var _server := {}
static var _of := 0
static var _news := {}


static func path() -> String:
	if path_override != "":
		return path_override
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--profile-tag="):
			return TEST_PATH.replace(".json", "_%s.json" % a.trim_prefix("--profile-tag=").validate_filename())
	return TEST_PATH if Profile.test_mode() else PATH


## 谁的进度。客户端现在拿不到账号编号（服务端没有下发），先都记在本机名下；以后有了编号，进图前设 account 就会分开存
static func who() -> String:
	if online():
		return "u:" + str(Profile.remote_notes().get("who", ""))
	return "u:" + account if account != "" else "local"


static func fetch(level: String) -> Dictionary:
	if backend != null:
		return backend.call("fetch", who(), level)
	if online() and level in ONLINE:
		_listen()
		Profile.remote_actions().request_map(level)
		if Profile.remote_notes().is_empty():
			return {}      # 还不知道是谁的号，不能先拿别人的缓存画
	var all := _open()
	var mine: Variant = (all["who"] as Dictionary).get(who())
	var d: Variant = (mine as Dictionary).get(level) if mine is Dictionary else null
	return (d as Dictionary).duplicate(true) if d is Dictionary else {}


static func put(level: String, data: Dictionary) -> void:
	if backend != null:
		backend.call("put", who(), level, data)
		return
	if online():
		if level in ONLINE:
			_upload(level, data)
		if Profile.remote_notes().is_empty():
			return
	var all := _open()
	var w := who()
	var people: Dictionary = all["who"]
	if not people.get(w) is Dictionary:
		people[w] = {}
	(people[w] as Dictionary)[level] = data
	# 先写旁边再换名：写到一半断电、关页面，旧的那份还在
	var tmp := path() + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("[map] 探索进度写不了：%s" % error_string(FileAccess.get_open_error()))
		return
	f.store_string(JSON.stringify(all))
	f.close()
	var e := DirAccess.rename_absolute(tmp, path())
	if e != OK:
		push_warning("[map] 探索进度换名失败：%s" % error_string(e))


static func _open() -> Dictionary:
	var p := path()
	if _from == p and not _all.is_empty():
		return _all
	_from = p
	_all = {}
	if FileAccess.file_exists(p):
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
		if raw is Dictionary and int((raw as Dictionary).get("v", 0)) == VERSION and (raw as Dictionary).get("who") is Dictionary:
			_all = raw
		else:
			# 坏档不直接盖掉，挪开留一份
			push_warning("[map] 探索进度读不懂，已另存为 .bad，从头记")
			DirAccess.rename_absolute(p, p + ".bad")
	if _all.is_empty():
		_all = {"v": VERSION, "who": {}}
	return _all


## 自检用：丢掉内存里的那份，下次重新读盘
static func forget() -> void:
	_all = {}
	_from = ""


# ---------- 联机 ----------

static func online() -> bool:
	return Profile.is_remote() and Profile.remote_actions() != null and Profile.remote_actions().field_mode


static func _listen() -> void:
	var actions := Profile.remote_actions()
	if _of == actions.get_instance_id():
		return
	_of = actions.get_instance_id()
	_server.clear()
	_news.clear()
	actions.map_received.connect(_on_map)


static func _on_map(level: String, data: Dictionary) -> void:
	_server[level] = data
	_news[level] = data


## 服务端那份到了没有。只给一次；null = 没有新的，空字典 = 服务端还没记过这张图
static func take_news(level: String) -> Variant:
	if not _news.has(level):
		return null
	var d: Dictionary = _news[level]
	_news.erase(level)
	return d


## 把和服务端不一样的那几段送过去。还没收到服务端那份时先不送，收到后探索会再存一次
static func _upload(level: String, data: Dictionary) -> void:
	_listen()
	if not _server.has(level):
		return
	var base: Dictionary = _server[level]
	var grid := {}
	var same := true
	for k: String in ["cols", "rows", "x0", "z0", "cell"]:
		grid[k] = data[k]
		same = same and base.has(k) and is_equal_approx(float(base[k]), float(data[k]))
	var seen := Marshalls.base64_to_raw(str(data["seen"]))
	var shown := Marshalls.base64_to_raw(str(data["shown"]))
	var old_seen := Marshalls.base64_to_raw(str(base["seen"])) if same else PackedByteArray()
	var old_shown := Marshalls.base64_to_raw(str(base["shown"])) if same else PackedByteArray()
	if old_seen.size() != seen.size() or old_shown.size() != shown.size():
		old_seen = PackedByteArray()
		old_seen.resize(seen.size())
		old_shown = old_seen.duplicate()
	var actions := Profile.remote_actions()
	for at in range(0, seen.size(), CHUNK):
		var to := mini(at + CHUNK, seen.size())
		var a := seen.slice(at, to)
		var b := shown.slice(at, to)
		if a != old_seen.slice(at, to) or b != old_shown.slice(at, to):
			actions.send_note("map:%s:%d" % [level, at], {"k": "map", "level": level, "grid": grid, "at": at,
					"seen": Marshalls.raw_to_base64(a), "shown": Marshalls.raw_to_base64(b)})
	if data["pins"] != base.get("pins", []):
		actions.send_note("map:%s:pins" % level, {"k": "map", "level": level, "grid": grid, "at": 0, "seen": "", "shown": "", "pins": data["pins"]})
	_server[level] = data.duplicate(true)
