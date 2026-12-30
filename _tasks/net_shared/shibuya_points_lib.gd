extends RefCounted
## PF-56e 涩谷离线点表：导出（shibuya_points_export.gd）和一致性自检（shibuya_points_selftest.gd）共用。
## 点位和碰撞共用完整加载顺序，避免忽略樱丘、城外地形和新城桥下的实心盒。

const CityGeo := preload("res://scripts/city_raid/city_geo.gd")
const CityData := preload("res://scripts/city/city_data.gd")
const Effective := preload("res://_tasks/net_shared/city_effective.gd")

const SCHEMA := 1
const PACK := "map_shibuya"
const PACK_JSON := "res://content/map_shibuya/pack.json"
# 与 PF-44 的 out/ 分开放：PF-44 自检把 out/ 里多出的文件判为失败。按 mapVersion 命名，换版即换文件。
const OUT_DIR := "res://_tasks/net_shared/map_points/city"
const GENERATOR := "res://_tasks/net_shared/shibuya_points_export.gd"


## 保留真实关卡对象和数据文件，城外刷点还要读取道路、铁轨与树丛实例。
static func offline_geo(tree: SceneTree) -> Dictionary:
	return await Effective.offline_geo(tree)


## 现有涩谷包的 mapVersion（PF-56a 写进 pack.json，服务端 MAP_SHIBUYA 同值）
static func map_version() -> String:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PACK_JSON))
	if not parsed is Dictionary:
		return ""
	return str((parsed as Dictionary).get("map_version", ""))


static func out_path(version: String) -> String:
	return OUT_DIR.path_join(version + ".json")


## 按客户端运行时调用的同一组接口取点：刷怪点 camp_points、搜点 search_points（含宝舱）、巢穴 lairs、出生候选 spawn_points、撤离阵 gates
static func collect(geo: RefCounted) -> Dictionary:
	return {"camps": geo.call("camp_points"), "sites": geo.call("search_points"), "lairs": geo.call("lairs"),
			"spawns": geo.call("spawn_points"), "gates": geo.call("gates"), "mapId": str(geo.get("map_id")),
			"seed": int(geo.call("seed_")), "wrap": int(((geo.get("level") as Node3D).get("data") as CityData).period)}


## 浮点统一 9 位小数（同 PF-44），-0 归一；服务端按 toFixed(9) 复现哈希
static func num(v: float) -> String:
	var s := "%.9f" % v
	return "0.000000000" if s == "-0.000000000" else s


static func _vec(p: Vector3) -> String:
	return "[%s,%s,%s]" % [num(p.x), num(p.y), num(p.z)]


static func _vline(p: Vector3) -> String:
	return "%s|%s|%s" % [num(p.x), num(p.y), num(p.z)]


static func _b(v: bool) -> String:
	return "1" if v else "0"


## 点表哈希的规范行：服务端 shibuya_points.ts 用同一格式重算（顺序即点表下标）
static func canonical_lines(raw: Dictionary, map_hash: int) -> PackedStringArray:
	var out := PackedStringArray()
	out.append("map|%s|%d" % [str(raw["mapId"]), map_hash])
	for c: Dictionary in raw["camps"]:
		var kinds := PackedStringArray()
		for k: Variant in c["kinds"]:
			kinds.append(str(k))
		out.append("camp|%s|%s|%s|%d|%s|%s|%s" % [str(c["id"]), _vline(c["pos"]), ",".join(kinds), int(c["n"]),
				_b(bool(c["elite"])), num(float(c["r"])), _b(bool(c.get("roof", false)))])
	for s: Dictionary in raw["sites"]:
		out.append("site|%s|%d|%s|%s" % [str(s["kind"]), int(s["ri"]), _vline(s["pos"]), num(float(s["depth"]))])
	for l: Dictionary in raw["lairs"]:
		out.append("lair|%d|%s|%s|%d" % [int(l["lid"]), str(l["id"]), _vline(l["pos"]), int(l["ri"])])
	for p: Vector3 in raw["spawns"]:
		out.append("spawn|%s" % _vline(p))
	for g: Dictionary in raw["gates"]:
		out.append("gate|%s|%s|%s" % [str(g["id"]), str(g["name"]), _vline(g["pos"])])
	return out


static func points_hash(lines: PackedStringArray) -> String:
	var text := ""
	for line: String in lines:
		text += line + "\n"
	return text.sha256_text().substr(0, 16)


## 非地面层或缺字段直接报错：服务端只认 surface 单层
static func problems(raw: Dictionary) -> PackedStringArray:
	var bad := PackedStringArray()
	for key: String in ["camps", "sites", "lairs", "spawns", "gates"]:
		if not raw.get(key) is Array:
			bad.append("缺少 " + key)
	if not bad.is_empty():
		return bad
	for c: Dictionary in raw["camps"]:
		if str(c.get("layer", "surface")) != "surface":
			bad.append("刷怪点不在地面层：" + str(c.get("id")))
	for l: Dictionary in raw["lairs"]:
		if str(l.get("layer", "surface")) != "surface":
			bad.append("巢穴不在地面层：" + str(l.get("id")))
	return bad


## 文件正文：头部元数据 + 每点一行（差异定位到行即定位到点）。UTF-8 无 BOM、LF
static func encode(raw: Dictionary, version: String) -> String:
	var map_id := str(raw["mapId"])
	var map_hash: int = hash(map_id)      # 同 raid_camps.use_points 的 hash(map_id)，服务端 CampTable.mapHash 用它复现散布
	var lines := canonical_lines(raw, map_hash)
	var kinds := {}
	for s: Dictionary in raw["sites"]:
		kinds[str(s["kind"])] = int(kinds.get(str(s["kind"]), 0)) + 1
	var kind_keys: Array = kinds.keys()
	kind_keys.sort()
	var kind_pairs := PackedStringArray()
	for k: String in kind_keys:
		kind_pairs.append("%s:%d" % [JSON.stringify(k), int(kinds[k])])
	var roofs := 0
	for c: Dictionary in raw["camps"]:
		if bool(c.get("roof", false)):
			roofs += 1
	var t := "{\n"
	t += "  \"schema\": %d,\n" % SCHEMA
	t += "  \"mapId\": %s,\n" % JSON.stringify(map_id)
	t += "  \"packageId\": %s,\n" % JSON.stringify(PACK)
	t += "  \"mapVersion\": %s,\n" % JSON.stringify(version)
	t += "  \"wrap\": %d,\n" % int(raw["wrap"])
	t += "  \"edge\": %s,\n" % num(2010.0 if int(raw["wrap"]) == 0 else CityGeo.EDGE)
	t += "  \"seed\": %d,\n" % int(raw["seed"])
	t += "  \"mapHash\": %d,\n" % map_hash
	t += "  \"generator\": %s,\n" % JSON.stringify(GENERATOR)
	t += "  \"counts\": {\"camps\":%d,\"roofCamps\":%d,\"sites\":%d,\"lairs\":%d,\"spawns\":%d,\"gates\":%d,\"siteKinds\":{%s}},\n" % [
			(raw["camps"] as Array).size(), roofs, (raw["sites"] as Array).size(), (raw["lairs"] as Array).size(),
			(raw["spawns"] as Array).size(), (raw["gates"] as Array).size(), ",".join(kind_pairs)]
	t += "  \"pointsHash\": %s,\n" % JSON.stringify(points_hash(lines))
	var rows := PackedStringArray()
	for c: Dictionary in raw["camps"]:
		var ks := PackedStringArray()
		for k: Variant in c["kinds"]:
			ks.append(JSON.stringify(str(k)))
		rows.append("{\"id\":%s,\"pos\":%s,\"kinds\":[%s],\"n\":%d,\"elite\":%s,\"r\":%s,\"roof\":%s%s}" % [JSON.stringify(str(c["id"])),
				_vec(c["pos"]), ",".join(ks), int(c["n"]), JSON.stringify(bool(c["elite"])), num(float(c["r"])),
				JSON.stringify(bool(c.get("roof", false))), _title(c)])
	t += _array("camps", rows) + ",\n"
	rows = PackedStringArray()
	for s: Dictionary in raw["sites"]:
		rows.append("{\"kind\":%s,\"ri\":%d,\"pos\":%s,\"depth\":%s%s}" % [JSON.stringify(str(s["kind"])), int(s["ri"]), _vec(s["pos"]),
				num(float(s["depth"])), _title(s)])
	t += _array("sites", rows) + ",\n"
	rows = PackedStringArray()
	for l: Dictionary in raw["lairs"]:
		# 城外巢穴不再为空，必须保留实测活动区域和高度，运行时才能无损恢复。
		var ar: Rect2 = l["arena"]
		var yr: Vector2 = l["yr"]
		rows.append("{\"lid\":%d,\"id\":%s,\"pos\":%s,\"ri\":%d,\"title\":%s,\"arena\":[%s,%s,%s,%s],\"yr\":[%s,%s]}" % [int(l["lid"]),
				JSON.stringify(str(l["id"])), _vec(l["pos"]), int(l["ri"]), JSON.stringify(str(l["title"])), num(ar.position.x),
				num(ar.position.y), num(ar.size.x), num(ar.size.y), num(yr.x), num(yr.y)])
	t += _array("lairs", rows) + ",\n"
	rows = PackedStringArray()
	for p: Vector3 in raw["spawns"]:
		rows.append(_vec(p))
	t += _array("spawns", rows) + ",\n"
	rows = PackedStringArray()
	for g: Dictionary in raw["gates"]:
		rows.append("{\"id\":%s,\"name\":%s,\"pos\":%s}" % [JSON.stringify(str(g["id"])), JSON.stringify(str(g["name"])), _vec(g["pos"])])
	t += _array("gates", rows) + "\n"
	# 正本和内容包保持同一换行，规范行摘要仍按 LF 算。
	return (t + "}\n").replace("\n", "\r\n")


# 城外营地和搜点可带地名，缺失时保留旧城原有字段集合。
static func _title(e: Dictionary) -> String:
	return ",\"title\":" + JSON.stringify(str(e["title"])) if e.has("title") else ""


static func _array(key: String, rows: PackedStringArray) -> String:
	if rows.is_empty():
		return "  %s: []" % JSON.stringify(key)
	return "  %s: [\n    %s\n  ]" % [JSON.stringify(key), ",\n    ".join(rows)]


## 两份正文逐行比，返回首个差异（相同返回空串）
static func first_diff(a: String, b: String) -> String:
	var la := a.replace("\r\n", "\n").split("\n")
	var lb := b.replace("\r\n", "\n").split("\n")
	for i in mini(la.size(), lb.size()):
		if la[i] != lb[i]:
			return "第 %d 行\n  期望 %s\n  实际 %s" % [i + 1, la[i].left(240), lb[i].left(240)]
	if la.size() != lb.size():
		return "行数不同：期望 %d，实际 %d" % [la.size(), lb.size()]
	return ""
