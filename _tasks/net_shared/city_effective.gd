extends SceneTree
## 只给离线同源导出和对照使用。基底没有海岸、街区与墙线的最终碰撞，绝不能拿去开放房间。
## Godot --headless --path 游戏源码 --script res://_tasks/net_shared/city_effective.gd -- --city-effective=绝对路径.bin

const CityData := preload("res://scripts/city/city_data.gd")
const CityLevel := preload("res://scripts/city/city_level.gd")
const CityWorld := preload("res://scripts/city/city_world.gd")
const CityGeo := preload("res://scripts/city_raid/city_geo.gd")
const Effective := preload("res://scripts/city/city_effective.gd")
const CoData := preload("res://scripts/city_coast/co_data.gd")
const McData := preload("res://scripts/city_machi/mc_data.gd")
const DATA := "res://content/map_shibuya/data/"
const FILES := ["bldg.bin", "grid_layers.bin", "ground_dig.bin", "mesh.bin.gz", "meta.json",
		"meta_props_compact.json", "coast.bin", "machi.bin", "hero.bin", "cu_sites.bin"]
const SCRIPTS := ["city/city_effective", "city/city_data", "city/city_level", "city/city_world", "city/city_world_scene",
		"city_ext/ce_zones", "city_ext/ce_patch", "city_coast/co_data", "city_machi/mc_data",
		"city_machi/mc_patch", "city_hero/hr_patch", "city_raid/city_geo", "city_raid/city_wild", "city_up/cu_skin", "city_up/cu_sites"]


static func _inputs() -> Dictionary:
	# 烘焙数据未变而补丁逻辑已换时，离线快照同样作废。仅作来源证明，不直接给美术文件定玩法版本。
	var sources := {}
	# 同一 Git 对象在 Windows 和 Linux 检出时换行不同，只有文本按 LF 计来源。
	for item: String in FILES:
		sources[item] = _text_sha(DATA + item) if item.ends_with(".json") else FileAccess.get_sha256(DATA + item)
	for script: String in SCRIPTS:
		var path := "scripts/" + script + ".gd"
		sources[path] = _text_sha("res://" + path)
	sources["_tasks/net_shared/city_effective.gd"] = _text_sha("res://_tasks/net_shared/city_effective.gd")
	return sources


static func _text_sha(path: String) -> String:
	return FileAccess.get_file_as_string(path).replace("\r\n", "\n").sha256_text()


static func _sha(raw: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(raw)
	return ctx.finish().hex_encode()


static func _buildings(d: CityData) -> PackedByteArray:
	# 保留 0 号空行和所有旧楼号。被切楼只清占地，重排会让旧楼的 DK 编号指向别处。
	var out := PackedByteArray()
	out.resize(4 + d.count * 25)
	out.encode_u32(0, d.count)
	for i in d.count:
		var k := 4 + i * 25
		out.encode_float(k, d.b_base[i])
		out.encode_float(k + 4, d.b_top[i])
		out.encode_float(k + 8, d.b_floor[i])
		out[k + 12] = d.b_core[i]
		for j in 4:
			out.encode_u16(k + 13 + j * 2, d.b_box[i * 4 + j])
		out.encode_u32(k + 21, d.b_area[i])
	return out


static func _layers(d: CityData) -> Array[PackedByteArray]:
	# 保留地类和离楼距离的同一份 RGBA。Python 再按实际用途裁出通道，避免图像格式转换取错 B。
	var elevated := PackedFloat32Array()
	for row: Array in d.props().get("elevated", []):
		elevated.append_array(PackedFloat32Array(row))
	return [d.terr, d.bid, d.ground, _buildings(d), elevated.to_byte_array()]


static func _stamp(d: CityData) -> Array:
	var hashes := []
	for layer: PackedByteArray in _layers(d):
		hashes.append(_sha(layer))
	return hashes


static func _index(source: RefCounted) -> Dictionary:
	# CO、MC 和 CU 的实心盒不写入楼号层，必须另验索引，不能以楼表没变推断它们没生效。
	var solids: PackedFloat32Array = source.get("_s")
	var starts: PackedInt32Array = source.get("_cs")
	var ids: PackedInt32Array = source.get("_ci")
	return {"solids": _sha(solids.to_byte_array()), "cell_start": _sha(starts.to_byte_array()),
			"cell_idx": _sha(ids.to_byte_array())}


static func offline_geo(tree: SceneTree, audit: Dictionary = {}) -> Dictionary:
	# 离线和联机调用同一套顺序。正式扫点无需离线分层诊断，只有显式提供审计表时才抓摘要。
	var d := CityData.new()
	if not await d.load_all(null, tree, false) or d.package_dir != DATA:
		return {}
	var trace := Callable()
	if not audit.is_empty():
		audit["compact"] = d.pf89b_compact_meta
		audit["base"] = _stamp(d)
		trace = func(stage: String, current: CityData) -> void: audit[stage] = _stamp(current)
	var result := await Effective.apply(d, tree, trace)
	if result.is_empty():
		return {}
	var co: CoData = result["coast"]
	var mc: McData = result["machi"]
	audit["ceRemoved"] = d.meta["ce"]["removed"]
	audit["added"] = d.meta["ce"]["new_ids"]
	audit["mcKill"] = mc.head["kill"]
	var trim: Dictionary = d.get_meta("hero_trim")
	audit["trim"] = [trim["cut"], trim["skip"], trim["gb"]]
	# 原世界先铺完地面再停止循环。保留实际高架与静态查询，离线不创建相机、玩家或战损房间。
	var lv := CityLevel.new()
	lv.data = d
	lv.coast = co
	lv.machi = mc
	var w := CityWorld.new()
	lv.world = w
	lv.add_child(w)
	w.d = d
	w.machi = mc
	w.coast = co
	d.period = 0.0
	w.cut.resize(d.count)
	w.cut.fill(1.0e6)
	w._rb_reset(true)
	w._build_elevated()
	# 由真实 make_spec → _load_up 挂 CU，和刷点、后续 cu_sites.setup 共用一套场地表。
	# CityLevel.ground/floor_at 在未就绪时返回出生点占位高度；扫描前必须已能查真实世界。
	lv._load_ready = true
	var geo := CityGeo.new(lv)
	if w.up_sites == null:
		lv.free()
		return {}
	audit["boundary"] = [d.period, co.city, co.half, co.limit]
	audit["indexes"] = {"coast.bin": _index(co), "machi.bin": _index(mc), "cu_sites.bin": _index(w.up_sites)}
	return {"level": lv, "geo": geo}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].begins_with("--city-effective="):
		printerr("需要指定独立导出文件 --city-effective=绝对路径.bin")
		quit(1)
		return
	var path := args[0].trim_prefix("--city-effective=").replace("\\", "/").simplify_path()
	if not path.is_absolute_path() or not path.ends_with(".bin") or FileAccess.file_exists(path) \
			or path.contains("://") or ProjectSettings.localize_path(path).begins_with("res://"):
		printerr("导出必须使用工程外未占用的绝对路径")
		quit(1)
		return
	var audit := {"schema": 1, "order": ["base", "CE", "CO", "MC", "HR", "world", "CU"], "sources": _inputs()}
	var env := await offline_geo(self, audit)
	if env.is_empty() or audit["sources"] != _inputs():
		printerr("涩谷离线几何加载失败或导出期间输入变化")
		quit(1)
		return
	var lv: CityLevel = env["level"]
	var body := _layers(lv.data)
	# 城外空地不仅看 CU 实心盒，刷点前还要排除道路、铁轨与树丛。复用同一次确定性扫描，
	# 避免另写一套路径取整规则，也不用把美术实例表塞进服务端。
	var geo: CityGeo = env["geo"]
	geo.wild._mark()
	var occupied := geo.wild._occ
	body.append(occupied)
	audit["occupied"] = _sha(occupied)
	lv.free()
	var header := JSON.stringify(audit, "", true, true).to_utf8_buffer()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		printerr("不能创建涩谷离线文件 ", path)
		quit(1)
		return
	f.store_buffer("CEF2".to_ascii_buffer())
	f.store_32(header.size())
	f.store_buffer(header)
	for layer: PackedByteArray in body:
		f.store_32(layer.size())
		f.store_buffer(layer)
	f.flush()
	var ok := f.get_error() == OK
	f.close()
	print("SV10 written=", ok, " ce_removed=", audit["ceRemoved"], " added=", (audit["added"] as Array).size(), " trim=", audit["trim"])
	quit(0 if ok else 1)
