extends RefCounted
## PF-56h 静态点表：导出（map_points_export.gd）和自检（map_points_selftest.gd）共用。
## 保留原始确定性扫描，旧金山仅对玩家边界外无法交互的搜点做导出校正。涩谷沿用 PF-56e 的 shibuya_points_lib.gd 和它导出的第 1 版点表。
## 关卡脚本一律运行时 load：`--script` 启动时自动加载还没就位，提前 preload 会编译失败。故意不写 class_name。

const Points := preload("res://scripts/raid_kit/rk_points.gd")
const RkGeo := preload("res://scripts/raid_kit/rk_geo.gd")
const Shibuya := preload("res://_tasks/net_shared/shibuya_points_lib.gd")

const GENERATOR := "res://_tasks/net_shared/map_points_export.gd"
const GEOMETRY := "res://_tasks/net_shared/map_points/geometry_versions.json"
## 地图 → 关卡脚本、几何脚本、影响点位的烘焙数据（有哪个记哪个）。scene 是真实进图场景，只给自检用：
## 旧金山的搜打撤由 main._enter_level 挂，必须走 sf_raid_play；东京由关卡自己挂。
## 地图合并后导出到正式内容包，避免服务端与客户端读取两份不同的点表。
## tier = 两档点位不同时默认按哪一档出表。旧金山的战损布景按画质档摆放，2026-12-15 主控定以手机档为准（待定文档 H-17）；
## 没写的图两档必须相同，不同就失败，等人定
const MAPS := {
	"city": {"level": "city_level.gd", "scene": "res://scripts/city/city_test.tscn"},
	"sfgate": {"level": "sf_level.gd", "script": "res://scripts/sfgate/sf_level.gd", "geo": "res://scripts/sf_raid/sf_raid_geo.gd",
		"scene": "res://scripts/sf_raid/sf_raid_play.tscn", "tier": "mobile",
		"sources": ["meta.json", "core_h.bin.gz", "mid_h.bin.gz", "far_h.bin.gz", "collision.bin.gz", "props.json"]},
	"tokyo_tower": {"level": "tt_level.gd", "script": "res://scripts/tokyo_tower/tt_level.gd", "geo": "res://scripts/tokyo_raid/tokyo_geo.gd",
		"scene": "res://scripts/tokyo_tower/tokyo_tower_test.tscn", "data": "res://scripts/tokyo_tower/tt_data.gd",
		"sources": ["meta.json", "core_h.bin.gz", "far_h.bin.gz", "coll.bin.gz"]},
}


static func arg(name: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
	return ""


## 两档不同时按哪一档出表：命令行 --tier 优先，其次是该图的默认值，空串 = 不许不同
static func default_tier(id: String) -> String:
	var forced := arg("tier")
	return forced if not forced.is_empty() else str((MAPS[id] as Dictionary).get("tier", ""))


static func out_path(id: String) -> String:
	return "res://content/%s/data/%s" % [Points.PACKS[id], Points.FILE]


## 离线建一份完好关卡的查询环境。返回 {"geo", "level"}，失败返回空字典。用完 free(level)
static func offline_geo(tree: SceneTree, id: String, mobile: bool) -> Dictionary:
	if id == "city":
		return await Shibuya.offline_geo(tree)
	var e: Dictionary = MAPS[id]
	var level: Node3D = (load(str(e["script"])) as GDScript).new()
	level.set("mobile", mobile)
	if id == "sfgate":
		# 桥面点要问桥体碰撞和战损布景的占位表，整关搭出来才和运行时同源；没有主角和相机，main 才会挂的搜打撤不会出现
		tree.root.add_child(level)
		var br: Variant = level.get("bridge")
		if not br is Node3D or not (br as Node3D).get("wreck") is Node3D:
			level.free()
			return {}
	else:
		# 东京只读烘好的地形、碰撞和塔位（同 tt_level._build_level 开头），不进场景树，免得把首领导演也建出来
		var data: RefCounted = (load(str(e["data"])) as GDScript).new()
		if not bool(data.call("load_all")):
			level.free()
			return {}
		level.set("data", data)
		var tw: Dictionary = (data.get("meta") as Dictionary)["tower"]
		level.set("tower_pos", Vector3(float(tw["x"]), float(tw["y0"]), float(tw["z"])))
	return {"geo": (load(str(e["geo"])) as GDScript).new(level), "level": level}


## 按运行时的先后取点：出生点（rk_glue）→ 撤离阵、巢穴（raid_manager._setup_pois）→ 搜点（raid_search）→ 刷怪点（raid_camps）。
## 顺序不能换：旧金山桥面的搜点和刷怪点共用一张占位表，后算的会让开先算的
static func collect(geo: RefCounted) -> Dictionary:
	var out := {}
	for pair: Array in [["spawns", "spawn_points"], ["gates", "gates"], ["lairs", "lairs"], ["sites", "search_points"], ["camps", "camp_points"]]:
		out[pair[0]] = geo.call(str(pair[1]))
	return out


## 只在离线出表时将不可交互的点投到玩家最近边界。营地由怪物占用，不能跟着玩家边界缩进或重排。
## 保留原扫描结果给自检，另复制搜点列；若不能同时满足原圈、收益和空地规则，拒绝出表。
static func sf_export(raw: Dictionary, geo: RefCounted, level: Node) -> Dictionary:
	var search := load("res://scripts/raid_search.gd") as GDScript
	if search == null or not search.can_instantiate():
		return {"error": "无法读取搜点交互范围"}
	var kinds: Dictionary = search.get_script_constant_map()["KINDS"]
	var constants := (level.get_script() as GDScript).get_script_constant_map()
	var edge := Vector2.ONE * float(constants["EDGE"])
	var data: Object = level.get("data")
	var lo: Vector2 = data.get("lo")
	var hi: Vector2 = data.get("hi")
	lo += edge
	hi -= edge
	var gap := float((geo.get("spec") as Dictionary)["site_gap"])
	var sites: Array = (raw["sites"] as Array).duplicate(true)
	var changed: Array[int] = []
	for i in sites.size():
		var row: Dictionary = sites[i]
		var p: Vector3 = row["pos"]
		var xz := Vector2(p.x, p.z)
		var q := xz.clamp(lo, hi)
		# raid_search.step 用严格小于；仅在最近合法横向距离也够不到时才移动，保持可交互原点不变。
		var radius := float(kinds[row["kind"]]["r"])
		if xz.distance_to(q) < radius:
			continue
		var open: Vector2 = geo.call("open_at", q.x, q.y)
		if not open.is_finite() or open.y < RkGeo.SITE_CLEAR:
			return {"error": "旧金山搜点 %d 最近边界不满足陆地、坡度或净空规则" % i}
		var at := Vector3(q.x, open.x, q.y)
		var ri := int(row["ri"])
		if not bool(geo.call("site_cell", at)) or geo.call("tier_of", p) != geo.call("tier_of", at) or int(geo.call("region_of", at)) != ri or float(geo.call("depth_of", ri, at)) != float(row["depth"]):
			return {"error": "旧金山搜点 %d 纠偏会改变分圈或收益" % i}
		# open_at 负责四向坡度和障碍；再用关卡当前脚面与顶板排除悬空或无法站立的位置。
		if absf(float(level.call("floor_at", at.x, at.z, at.y)) - at.y) > 0.001 or float(level.call("_sc", at.x, at.z, at.y)) < at.y + 2.1:
			return {"error": "旧金山搜点 %d 最近边界不能站立" % i}
		for j in sites.size():
			if i == j:
				continue
			var other: Vector3 = sites[j]["pos"]
			if q.distance_to(Vector2(other.x, other.z)) < gap:
				return {"error": "旧金山搜点 %d 纠偏后离 %d 过近" % [i, j]}
		row["pos"] = at
		changed.append(i)
		print("PF56H sfgate site.%03d %s %s -> %s EDGE外 %.3f 米 交互半径 %.3f" % [i, row["kind"], p, at, xz.distance_to(q), radius])
	var result := raw.duplicate()
	result["sites"] = sites
	return {"raw": result, "changed": changed}


## 清掉进程缓存现扫一遍。返回 {"geo", "level", "raw"}，失败为空
static func scan(tree: SceneTree, id: String, mobile: bool) -> Dictionary:
	RkGeo._pts_cache.clear()
	var env: Dictionary = await offline_geo(tree, id, mobile)
	if not env.is_empty():
		env["raw"] = collect(env["geo"])
	RkGeo._pts_cache.clear()
	return env


## 严格比较：类型、键、长度、顺序、每个浮点都要相等。相同返回空串，不同返回第一处
static func diff(a: Variant, b: Variant, at := "") -> String:
	if typeof(a) != typeof(b):
		return "%s 类型不同：%s / %s" % [at, type_string(typeof(a)), type_string(typeof(b))]
	if a is Array:
		for i in mini((a as Array).size(), (b as Array).size()):
			var d := diff(a[i], b[i], "%s[%d]" % [at, i])
			if not d.is_empty():
				return d
		if (a as Array).size() != (b as Array).size():
			return "%s 数量不同：%d / %d" % [at, (a as Array).size(), (b as Array).size()]
		return ""
	if a is Dictionary:
		for k: Variant in a:
			if not (b as Dictionary).has(k):
				return "%s 少了字段 %s" % [at, str(k)]
			var d := diff(a[k], b[k], "%s.%s" % [at, str(k)])
			if not d.is_empty():
				return d
		for k: Variant in b:
			if not (a as Dictionary).has(k):
				return "%s 多了字段 %s" % [at, str(k)]
		return ""
	return "" if a == b else "%s 值不同：%s / %s" % [at, var_to_str(a), var_to_str(b)]


## 五类各报第一处差异和不同的条数，供判断差异范围
static func diff_all(a: Dictionary, b: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for k: String in ["spawns", "gates", "lairs", "sites", "camps"]:
		var first := diff(a[k], b[k], k)
		if first.is_empty():
			continue
		var la: Array = a[k]
		var lb: Array = b[k]
		var n := absi(la.size() - lb.size())
		for i in mini(la.size(), lb.size()):
			if not diff(la[i], lb[i]).is_empty():
				n += 1
		out.append("%s 共 %d 条不同，首处 %s" % [k, n, first])
	return out


static func counts(raw: Dictionary) -> String:
	var out := PackedStringArray()
	for k: String in raw:
		out.append("%s=%d" % [k, (raw[k] as Array).size()])
	return " ".join(out)


static func _vec(p: Vector3) -> String:
	return "[%s,%s,%s]" % [Points.num(p.x), Points.num(p.y), Points.num(p.z)]


static func _title(e: Dictionary) -> String:
	return ",\"title\":" + JSON.stringify(str(e["title"])) if e.has("title") else ""


## 第 2 版点表正文：头部元数据 + 每点一行，UTF-8 无 BOM、LF（同涩谷点表）
static func encode(raw: Dictionary, geo: RefCounted, id: String, tier: String, geometry_version: String) -> String:
	var kinds := {}
	for s: Dictionary in raw["sites"]:
		kinds[str(s["kind"])] = int(kinds.get(str(s["kind"]), 0)) + 1
	var names: Array = kinds.keys()
	names.sort()
	var pairs := PackedStringArray()
	for k: String in names:
		pairs.append("%s:%d" % [JSON.stringify(k), int(kinds[k])])
	var roofs := 0
	for c: Dictionary in raw["camps"]:
		if bool(c.get("roof", false)):
			roofs += 1
	var src := PackedStringArray()
	for rel: String in (MAPS[id] as Dictionary)["sources"]:
		var path := Points.data_path(id, rel)
		if not path.is_empty():
			src.append("    %s: {\"bytes\":%d,\"sha256\":%s}" % [JSON.stringify(rel), FileAccess.get_file_as_bytes(path).size(),
					JSON.stringify(FileAccess.get_sha256(path))])
	var sd := int(geo.call("seed_"))
	var t := "{\n  \"schema\": 2,\n"
	t += "  \"mapId\": %s,\n  \"packageId\": %s,\n" % [JSON.stringify(id), JSON.stringify(str(Points.PACKS[id]))]
	t += "  \"geometryVersion\": %s,\n  \"wrap\": 0,\n" % JSON.stringify(geometry_version)
	t += "  \"seed\": %d,\n  \"mapHash\": %d,\n" % [sd, hash(id)]
	t += "  \"tier\": %s,\n  \"specHash\": %s,\n" % [JSON.stringify(tier), JSON.stringify(Points.spec_hash(geo))]
	t += "  \"generator\": %s,\n" % JSON.stringify(GENERATOR)
	t += "  \"sources\": {\n%s\n  },\n" % ",\n".join(src)
	t += "  \"counts\": {\"camps\":%d,\"roofCamps\":%d,\"sites\":%d,\"lairs\":%d,\"spawns\":%d,\"gates\":%d,\"siteKinds\":{%s}},\n" % [
			(raw["camps"] as Array).size(), roofs, (raw["sites"] as Array).size(), (raw["lairs"] as Array).size(),
			(raw["spawns"] as Array).size(), (raw["gates"] as Array).size(), ",".join(pairs)]
	t += "  \"pointsHash\": %s,\n" % JSON.stringify(Points.points_hash(Points.canonical_lines(raw, id, 2, sd, tier)))
	var rows := PackedStringArray()
	for c: Dictionary in raw["camps"]:
		rows.append("{\"id\":%s,\"pos\":%s,\"kinds\":%s,\"n\":%d,\"elite\":%s,\"r\":%s,\"roof\":%s%s}" % [JSON.stringify(str(c["id"])),
				_vec(c["pos"]), JSON.stringify(c["kinds"]), int(c["n"]), JSON.stringify(bool(c["elite"])), Points.num(float(c["r"])),
				JSON.stringify(bool(c.get("roof", false))), _title(c)])
	t += _rows("camps", rows) + ",\n"
	rows = PackedStringArray()
	for s: Dictionary in raw["sites"]:
		rows.append("{\"kind\":%s,\"ri\":%d,\"pos\":%s,\"depth\":%s%s}" % [JSON.stringify(str(s["kind"])), int(s["ri"]), _vec(s["pos"]),
				Points.num(float(s["depth"])), _title(s)])
	t += _rows("sites", rows) + ",\n"
	rows = PackedStringArray()
	for l: Dictionary in raw["lairs"]:
		var ar: Rect2 = l["arena"]
		var yr: Vector2 = l["yr"]
		rows.append("{\"lid\":%d,\"id\":%s,\"pos\":%s,\"ri\":%d,\"title\":%s,\"arena\":[%s,%s,%s,%s],\"yr\":[%s,%s]}" % [int(l["lid"]),
				JSON.stringify(str(l["id"])), _vec(l["pos"]), int(l["ri"]), JSON.stringify(str(l["title"])), Points.num(ar.position.x),
				Points.num(ar.position.y), Points.num(ar.size.x), Points.num(ar.size.y), Points.num(yr.x), Points.num(yr.y)])
	t += _rows("lairs", rows) + ",\n"
	rows = PackedStringArray()
	for p: Vector3 in raw["spawns"]:
		rows.append(_vec(p))
	t += _rows("spawns", rows) + ",\n"
	rows = PackedStringArray()
	for g: Dictionary in raw["gates"]:
		rows.append("{\"id\":%s,\"name\":%s,\"pos\":%s}" % [JSON.stringify(str(g["id"])), JSON.stringify(str(g["name"])), _vec(g["pos"])])
	t += _rows("gates", rows) + "\n"
	return t + "}\n"


static func _rows(key: String, rows: PackedStringArray) -> String:
	if rows.is_empty():
		return "  %s: []" % JSON.stringify(key)
	return "  %s: [\n    %s\n  ]" % [JSON.stringify(key), ",\n    ".join(rows)]
