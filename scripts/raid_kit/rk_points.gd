extends RefCounted
## 搜打撤静态点表读取（2026-12-15，PF-56h）：出生、撤离、巢穴、搜点、刷怪点由离线导出好（_tasks/net_shared/map_points_export.gd），
## 随地图内容包分发（content/<包>/data/points.json），服务端读同一份。关卡建好几何对象后、第一次问点位之前调 prime(geo)：
## 校验通过就把还原结果写进 rk_geo 的进程缓存，之后 rk_geo / city_geo / sf_raid_geo / tokyo_geo 全走缓存，不再扫全图。
## 启用开关只有一个：包声明 pack.json 的 required 里有 data/points.json。没列就是还没启用，安静地照旧扫描。
## 启用后读不到或校验不过，整表不用、退回扫描并告警（告警写明是哪张图、什么对不上），不拿半张表和扫描结果混着用。
## 点位必须与扫描逐点相同，改了地图、选点规则或分圈表都要重导：python _tasks/net_shared/map_points.py --godot <Godot>。
## 故意不写 class_name：用 preload 引用。

const RkGeo := preload("res://scripts/raid_kit/rk_geo.gd")
const ExMobs := preload("res://scripts/ex/ex_mobs.gd")

const FILE := "points.json"
## 地图 → 内容包。纽约没有搜打撤，不在表里
const PACKS := {"city": "map_shibuya", "sfgate": "map_sfgate", "tokyo_tower": "map_tokyo_tower"}
## rk_geo 缓存键的后半段 → 点表字段
const KEYS := {"spawn": "spawns", "gate": "gates", "lair": "lairs", "site": "sites", "camp": "camps"}
## 这些启动开关下照旧扫描：--points-scan 对照用；--sf-raid-test 要查桥面编排过程里记的 placed / missed；--sf-no-models 换了桥上的布景，空地不同
const SCAN_FLAGS := ["--points-scan", "--sf-raid-test", "--sf-no-models"]

static var scan_only := false      # 自检用：强制走扫描
static var last := ""              # 上一次 prime 的结果：table / cache / scan / off（没启用）


## 把这张图的点表放进 rk_geo 的缓存。返回 false = 没用点表，调用方照旧问 geo，由它现扫
static func prime(geo: RefCounted) -> bool:
	var id := str(geo.get("map_id"))
	last = "off"
	if not PACKS.has(id):
		return false
	for k: String in KEYS:
		if RkGeo._pts_cache.has(id + "|" + k):
			last = "cache"      # 同一进程重进，或已经有人扫过：不覆盖，免得两种来源混用
			return true
	if not enabled(id):
		return false
	last = "scan"
	if scan_only:
		return false
	for f: String in SCAN_FLAGS:
		if OS.get_cmdline_user_args().has(f):
			return false
	var path := data_path(id, FILE)
	# 规范行哈希要逐点拼字符串。正式包已由内容清单的 SHA-256 验过整份文件，只在调试包里重算
	var res: Dictionary = {"error": "内容包里没有点表"} if path.is_empty() else decode(FileAccess.get_file_as_string(path), geo, OS.is_debug_build())
	if res.has("error"):
		push_warning("[raid-kit] 地图 %s 的静态点表不可用，退回运行时扫描：%s" % [id, res["error"]])
		return false
	var pts: Dictionary = res["points"]
	for k: String in KEYS:
		RkGeo._pts_cache[id + "|" + k] = pts[KEYS[k]]
	last = "table"
	return true


static func _content() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null("Content") if tree != null else null


## 内容包声明。网页的数据包没有 pack.json，取清单里的；独立测试场景可能没 ensure 过，取工程里的
static func _pack_desc(id: String) -> Dictionary:
	var content := _content()
	var desc: Dictionary = content.call("get_desc", PACKS[id]) if content != null else {}
	var path := "res://content/%s/pack.json" % PACKS[id]
	if desc.is_empty() and FileAccess.file_exists(path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary:
			desc = parsed
	return desc


static func enabled(id: String) -> bool:
	return PackedStringArray(_pack_desc(id).get("required", [])).has("data/" + FILE)


## 内容包 data/ 里的文件。没有返回空串
static func data_path(id: String, rel: String) -> String:
	var content := _content()
	return str(content.call("file_path", PACKS[id], "data/" + rel)) if content != null else ""


## 分圈表、种子、范围、巢穴位置等都在关卡表里，改了就得重导
static func spec_hash(geo: RefCounted) -> String:
	return var_to_str(geo.get("spec")).sha256_text().substr(0, 16)


static func tier_name(level: Object) -> String:
	return "mobile" if level.get("mobile") == true else "desktop"


## 点表正文 → {"points": {spawns, gates, lairs, sites, camps}}（和 rk_geo 各函数算出来的结构、类型、数值完全一样），不合格返回 {"error": 原因}
static func decode(text: String, geo: RefCounted, deep: bool) -> Dictionary:
	var id := str(geo.get("map_id"))
	var js := JSON.new()
	if js.parse(text) != OK or not js.data is Dictionary:
		return {"error": "不是合法的 JSON 对象"}
	var j: Dictionary = js.data
	# 涩谷沿用 PF-56e 已经嵌进服务端的第 1 版格式，其余图用第 2 版（多了段落名、巢穴场地和数据来源）
	var schema := 1 if id == "city" else 2
	if int(j.get("schema", 0)) != schema or str(j.get("mapId", "")) != id or str(j.get("packageId", "")) != str(PACKS[id]):
		return {"error": "格式版本或地图身份不符"}
	if int(j.get("mapHash", -1)) != hash(id) or int(j.get("seed", -1)) != int(geo.call("seed_")):
		return {"error": "地图散列或种子不符"}
	if not j.get("counts") is Dictionary:
		return {"error": "缺少点数登记"}
	for key: String in KEYS.values():
		if not j.get(key) is Array or int((j["counts"] as Dictionary).get(key, -1)) != (j[key] as Array).size():
			return {"error": key + " 缺失或点数与登记不符"}
	var why := _stale_v1(j) if schema == 1 else _stale_v2(j, geo, id)
	if not why.is_empty():
		return {"error": why}
	var spawns: Array = []
	for a: Array in j["spawns"]:
		spawns.append(_v3(a))
	var gates: Array = []
	for g: Dictionary in j["gates"]:
		gates.append({"name": str(g["name"]), "pos": _v3(g["pos"]), "id": str(g["id"])})
	var lairs: Array = []
	for l: Dictionary in j["lairs"]:
		var lid := str(l["id"])
		var lp := _v3(l["pos"])
		var ar: Array = l["arena"]
		var yr: Array = l["yr"]
		# 野外精英标记与名字、重生时间同属怪物定义，跟扫描路径同源还原，避免读表时丢字段或信任点表自报的身份。
		lairs.append({"lid": int(l["lid"]), "id": lid, "key2": "", "name": ExMobs.boss_name(lid), "title": str(l["title"]),
				"pos": lp, "pos2": lp, "arena": Rect2(float(ar[0]), float(ar[1]), float(ar[2]), float(ar[3])), "yr": Vector2(float(yr[0]), float(yr[1])),
				"ri": int(l["ri"]), "respawn": ExMobs.boss_respawn(lid), "layer": "surface",
				"field": bool(ExMobs.def(lid).get("field", false))})
	var sites: Array = []
	for s: Dictionary in j["sites"]:
		var sp := _v3(s["pos"])
		var ri := int(geo.call("region_of", sp))
		# 深度是双精度，文件里 9 位小数还原不到末位：按同一个公式重算，文件里的值用来发现分圈规则改过没重导
		var depth := float(geo.call("depth_of", ri, sp))
		if ri != int(s["ri"]) or absf(depth - float(s["depth"])) > 1.0e-6:
			return {"error": "搜点等级与当前分圈规则不符，点表要重导"}
		var so := {"kind": str(s["kind"]), "ri": ri, "pos": sp, "depth": depth}
		if s.has("title"):
			so["title"] = str(s["title"])
		sites.append(so)
	var camps: Array = []
	for c: Dictionary in j["camps"]:
		var kinds: Array = []
		for kind: Variant in c["kinds"]:
			kinds.append(str(kind))
		var co := {"id": str(c["id"]), "pos": _v3(c["pos"]), "kinds": kinds, "n": int(c["n"]), "elite": bool(c["elite"]), "r": float(c["r"]),
				"layer": "surface"}
		if c.has("title"):
			co["title"] = str(c["title"])
		if bool(c.get("roof", false)):
			co["roof"] = true
		camps.append(co)
	if camps.is_empty() or spawns.is_empty() or gates.is_empty():
		return {"error": "刷怪点、出生点或撤离阵为空"}
	var pts := {"spawns": spawns, "gates": gates, "lairs": lairs, "sites": sites, "camps": camps}
	if deep and points_hash(canonical_lines(pts, id, schema, int(j["seed"]), str(j.get("tier", "")))) != str(j.get("pointsHash", "")):
		return {"error": "点表正文与 pointsHash 不符"}
	return {"points": pts}


static func _v3(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


## 第 1 版（涩谷）按 mapVersion 认版本。本地声明和网页清单都带 map_version；旧清单没有这一项就不比，正式包的文件本来就同批
static func _stale_v1(j: Dictionary) -> String:
	var want := str(_pack_desc("city").get("map_version", ""))
	if want.is_empty() or want == str(j.get("mapVersion", "")):
		return ""
	return "点表是 mapVersion %s 的，内容包现在是 %s，点表要重导" % [str(j.get("mapVersion", "")), want]


## 第 2 版按关卡表和烘焙数据认版本：长度随时查（不读正文），编辑器里再比 SHA-256，重烘焙后没重导能当场发现
static func _stale_v2(j: Dictionary, geo: RefCounted, id: String) -> String:
	var tier := str(j.get("tier", ""))
	if tier != "any" and tier != tier_name(geo.get("level")):
		return "点表只适用于画质档 %s" % tier
	if str(j.get("specHash", "")) != spec_hash(geo):
		return "关卡表改过，点表要重导"
	if not j.get("sources") is Dictionary or (j["sources"] as Dictionary).is_empty():
		return "缺少数据来源"
	for rel: String in j["sources"]:
		var src: Dictionary = j["sources"][rel]
		var path := data_path(id, rel)
		var f: FileAccess = null if path.is_empty() else FileAccess.open(path, FileAccess.READ)
		if f == null or not _same_file(f, path, src):
			return "地图数据 %s 换过，点表要重导" % rel
	return ""


## 换行符不算换过：东京的 meta.json 导表时是 CRLF，入库后是 LF，照原样比每次都会退回运行时扫描
static func _same_file(f: FileAccess, path: String, src: Dictionary) -> bool:
	var deep := OS.has_feature("editor")
	if f.get_length() == int(src["bytes"]):
		return not deep or FileAccess.get_sha256(path) == str(src["sha256"])
	if not path.ends_with(".json"):
		return false
	var text := f.get_as_text()
	if text.contains("\r"):
		return false
	text = text.replace("\n", "\r\n")
	return text.to_utf8_buffer().size() == int(src["bytes"]) and (not deep or text.sha256_text() == str(src["sha256"]))


# ---------- 规范行（顺序 = 点表下标；服务端 maps/point_table.ts 用同一格式重算）----------

## 浮点统一 9 位小数，-0 归一
static func num(v: float) -> String:
	var s := "%.9f" % v
	return "0.000000000" if s == "-0.000000000" else s


static func _vl(p: Vector3) -> String:
	return "%s|%s|%s" % [num(p.x), num(p.y), num(p.z)]


static func canonical_lines(pts: Dictionary, id: String, schema: int, sd: int, tier: String) -> PackedStringArray:
	var v2 := schema == 2
	var out := PackedStringArray()
	if v2:
		out.append("points|2|%s|%d|%d|%s" % [id, hash(id), sd, tier])
	else:
		out.append("map|%s|%d" % [id, hash(id)])
	for c: Dictionary in pts["camps"]:
		var line := "camp|%s|%s|%s|%d|%s|%s|%s" % [str(c["id"]), _vl(c["pos"]), ",".join(PackedStringArray(c["kinds"] as Array)), int(c["n"]),
				"1" if bool(c["elite"]) else "0", num(float(c["r"])), "1" if bool(c.get("roof", false)) else "0"]
		if v2:
			line += "|" + str(c.get("title", ""))
		out.append(line)
	for s: Dictionary in pts["sites"]:
		var line := "site|%s|%d|%s|%s" % [str(s["kind"]), int(s["ri"]), _vl(s["pos"]), num(float(s["depth"]))]
		if v2:
			line += "|" + str(s.get("title", ""))
		out.append(line)
	for l: Dictionary in pts["lairs"]:
		var line := "lair|%d|%s|%s|%d" % [int(l["lid"]), str(l["id"]), _vl(l["pos"]), int(l["ri"])]
		if v2:
			var ar: Rect2 = l["arena"]
			var yr: Vector2 = l["yr"]
			line += "|%s|%s|%s|%s|%s|%s|%s" % [str(l["title"]), num(ar.position.x), num(ar.position.y), num(ar.size.x), num(ar.size.y), num(yr.x), num(yr.y)]
		out.append(line)
	for p: Vector3 in pts["spawns"]:
		out.append("spawn|" + _vl(p))
	for g: Dictionary in pts["gates"]:
		out.append("gate|%s|%s|%s" % [str(g["id"]), str(g["name"]), _vl(g["pos"])])
	return out


static func points_hash(lines: PackedStringArray) -> String:
	return ("\n".join(lines) + "\n").sha256_text().substr(0, 16)
