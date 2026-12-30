extends RefCounted
## 一关的大地图底图：说明文件 + 切片贴图。小地图和世界地图共用一份，只读，进图时载好，中途不再碰磁盘。
## 底图离线烘（_tasks/worldmap/bake_sheets.py），放在各关自己的内容包里，经 Content 取。
## 新加一关：在 bake_sheets.py 写一个画法、在 PACKS 里登记一行，别的都不用改。
## 故意不写 class_name：const MapSheet := preload("res://scripts/worldmap/map_sheet.gd")

const VERSION := 1
## 关卡 id → 内容包
const PACKS := {
	"city": "map_shibuya",
	"nyc": "map_nyc",
	"sfgate": "map_sfgate",
	"tokyo_tower": "map_tokyo_tower",
	"brawl": "level_brawl",
}
## 没有 geo.map_id 可问的关卡，按脚本认
const BY_SCRIPT := {
	"res://scripts/city/city_level.gd": "city",
	"res://scripts/net_v2/city_view.gd": "city",
	"res://scripts/nyc/ny_level.gd": "nyc",
	"res://scripts/sfgate/sf_level.gd": "sfgate",
	"res://scripts/net_v2/sfgate_view.gd": "sfgate",
	"res://scripts/tokyo_tower/tt_level.gd": "tokyo_tower",
	"res://scripts/brawl/brawl_level.gd": "brawl",
}

var id := ""
var title := ""
var credit := ""                                       # 地图数据出处，全屏地图上要写
var rect := Rect2(-512.0, -512.0, 1024.0, 1024.0)      # 覆盖的世界范围（米），x = 世界 x，y = 世界 z
var fog := false                                       # 这一关有没有探索
var cell := 32.0
var cols := 32
var rows := 32
var land := PackedByteArray()                          # 一格一位：算不算进完成度
var tiles: Array[Dictionary] = []                      # {tex, rect（世界，米）, src（贴图像素）}
var lines: Array[PackedVector2Array] = []              # 轨道
var places: Array[Dictionary] = []                     # {name, at: Vector2, rank}
var ready := false                                     # false = 这一关没有底图：只有标记和铺底
var why := ""

var _todo: Array = []
var _gut := 0.0
var _mpp := 1.0


## 关卡节点 → 关卡 id；认不出来返回空串（照样能用，只是没有底图）
static func id_of(level: Node, geo: Variant) -> String:
	if geo is Object and is_instance_valid(geo):
		var m: Variant = (geo as Object).get("map_id")
		if m != null and PACKS.has(str(m)):
			return str(m)
	var s: Script = level.get_script() as Script if is_instance_valid(level) else null
	while s != null:      # 联机的关卡有的继承单机那份
		if BY_SCRIPT.has(s.resource_path):
			return str(BY_SCRIPT[s.resource_path])
		s = s.get_base_script()
	return ""


static func pack_of(level_id: String) -> String:
	return str(PACKS.get(level_id, ""))


## 读说明文件。切片一片要几十毫秒，留给 load_tile 一帧一片，进图时不会顿一下
func load_from(content: Node, level_id: String) -> bool:
	id = level_id
	var pack := pack_of(level_id)
	if pack.is_empty() or content == null:
		why = "no_sheet"
		return false
	var path := str(content.call("file_path", pack, "data/wm_%s.json" % level_id))
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if not path.is_empty() else null
	if not raw is Dictionary or int((raw as Dictionary).get("v", 0)) != VERSION:
		why = "bad_meta"
		push_warning("[map] %s 的底图说明读不到或版本不对，重跑 _tasks/worldmap/bake_sheets.py" % level_id)
		return false
	var d: Dictionary = raw
	title = str(d["title"])
	credit = str(d["credit"])
	var mpp := float(d["mpp"])
	var o := Vector2(float(d["x0"]), float(d["z0"]))
	rect = Rect2(o, Vector2(float(d["w"]), float(d["h"])) * mpp)
	fog = bool(d["fog"])
	cell = float(d["cell"])
	cols = int(d["cols"])
	rows = int(d["rows"])
	land = Marshalls.base64_to_raw(str(d["land"]))
	_gut = float(d["gutter"])
	_mpp = mpp
	_todo = (d["tiles"] as Array).duplicate()
	for l: Dictionary in d["lines"]:
		var f: Array = l["p"]
		var p := PackedVector2Array()
		p.resize(f.size() / 2)
		for i in p.size():
			p[i] = Vector2(float(f[i * 2]), float(f[i * 2 + 1]))
		lines.append(p)
	for q: Dictionary in d["places"]:
		places.append({"name": str(q["n"]), "at": Vector2(float(q["x"]), float(q["z"])), "rank": int(q["k"])})
	return true


static var _held: Array = []      # warm 先解好的切片，拿着引用等小地图来取


## 载入页还盖着时把切片先解好，一帧一片。联机房间要等揭了页才建小地图，不先解的话一进图连着顿几帧
static func warm(tree: SceneTree, level_id: String) -> void:
	_held.clear()
	var pack := pack_of(level_id)
	var content := tree.root.get_node_or_null("Content")
	if pack == "" or content == null or not bool(content.call("is_ready", pack)):
		return
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(str(content.call("file_path", pack, "data/wm_%s.json" % level_id))))
	if not raw is Dictionary:
		return
	for t: Dictionary in (raw as Dictionary).get("tiles", []):
		_held.append(content.call("load_res", pack, str(t["f"]), "Texture2D"))
		await tree.process_frame


static func drop_warm() -> void:
	_held.clear()


## 载一片；全载完 ready 变 true。返回 false = 缺片，这一关没有底图
func load_tile(content: Node) -> bool:
	var t: Dictionary = _todo.pop_front()
	var tex := content.call("load_res", pack_of(id), str(t["f"]), "Texture2D") as Texture2D
	var px := Vector2(float(t["w"]), float(t["h"]))
	if tex == null or tex.get_size() != px + Vector2(_gut, _gut) * 2.0:
		why = "bad_tile"
		_todo.clear()
		tiles.clear()
		push_warning("[map] %s 缺底图切片或尺寸不对：%s" % [id, t["f"]])
		return false
	tiles.append({"tex": tex, "rect": Rect2(rect.position + Vector2(float(t["x"]), float(t["y"])) * _mpp, px * _mpp), "src": Rect2(Vector2(_gut, _gut), px)})
	ready = _todo.is_empty()
	return true
