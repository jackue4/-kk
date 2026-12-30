extends RefCounted
## 桌面原图在地图本包。网页制作版按片区拆出独立贴图包，随本张地图持有和归还。
## 跨关卡仅分享字符串索引，不长期持有任何贴图或数据文件。

const PACK := "map_shibuya"
const TABLE := "data/hb_parts.json"
const PARTS := ["map_shibuya_center", "map_shibuya_gardens", "map_shibuya_bay"]
static var _index := {}
static var _users := 0
var _depot: Node
var _holding: Array[String] = []
var _active := false


static func owner(rel: String) -> String:
	return _index.get(rel, PACK)


# PF-182：手机档改取 _s 小图（_tasks/harbor/web_small.py 出的），网页包里只有小图。和 hr / ce / mc / cl 的小图同一套约定。
static var _small := (OS.has_feature("web") or OS.has_feature("mobile")
	or OS.get_cmdline_user_args().has("--web-tier") or OS.get_cmdline_user_args().has("--touch"))


## 这台机器实际该取的文件。自己先查文件在不在的地方也要走这里：手机包里没有大图，查大图名会以为缺图。
static func pick(rel: String) -> String:
	if _small and rel.begins_with("textures/hb_"):
		var small := "%s_s.%s" % [rel.get_basename(), rel.get_extension()]
		if ResourceLoader.exists("res://content/%s/%s" % [PACK, small]):
			return small
	return rel


static func fetch(depot: Node, rel: String, hint: String) -> Resource:
	rel = pick(rel)
	return depot.call("load_res", owner(rel), rel, hint) as Resource


func mount(depot: Node) -> bool:
	if depot == null or str(depot.call("file_path", PACK, TABLE)).is_empty():
		return true
	var payload: PackedByteArray = depot.call("read_bytes", PACK, TABLE)
	var pages: Variant = JSON.parse_string(payload.get_string_from_utf8())
	if not pages is Dictionary or pages.size() != PARTS.size():
		push_error("[harbor] 街区分包目录无效")
		return false
	var routes := {}
	for part: String in PARTS:
		if not pages.get(part) is Array:
			return false
		for file: Variant in pages[part]:
			if not file is String or not file.begins_with("textures/hb_") or routes.has(file):
				push_error("[harbor] 片区贴图条目无效")
				return false
			routes[file] = part
	_depot = depot
	# 一次只组装一个 PCK，把下载缓存与挂载临时内存的峰值错开。
	for part: String in PARTS:
		_holding.append(part)
		var ready := bool(depot.call("ensure", part))
		if not ready:
			ready = bool(await depot.call("wait_ready", part))
		if _depot == null:
			return false
		if not ready:
			push_error("[harbor] 无法挂载街区 " + part)
			unmount()
			return false
	_index = routes
	_users += 1
	_active = true
	return true


func unmount() -> void:
	var depot := _depot
	_depot = null
	if _active:
		_active = false
		_users -= 1
		if _users == 0:
			_index.clear()
	if is_instance_valid(depot):
		for part in _holding:
			depot.call("release", part)
	_holding.clear()
