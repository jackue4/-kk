extends "res://_tasks/net_shared/export_shared_data.gd"
## 在内存中重导，并用落盘的输入单独回放运行时公式，方便定位数值漂移。

# 账号用例也要以磁盘中的输入重跑，避免只比较导出字节而漏掉运行时公式偏差。
# 同时重跑分圈、混合掉落、锁血及房间时钟，避免只验证账号与普通怪。
const GOLDEN := ["golden/raid.json", "golden/account.json", "golden/damage.json", "golden/speed.json", "golden/monsters.json"]


func _initialize() -> void:
	_check.call_deferred()


func _check() -> void:
	var generated := build_files()
	# 在内存里扰动同一份数据，避免为验证哈希边界改写工作区里的真实源表。
	var sample := {}
	for path: String in VERSIONED_TABLES:
		sample[path] = {"value": 1}
	var original := version_of(sample)
	sample["golden/damage.json"] = {"cases": [2]}
	if version_of(sample) != original:
		errors.append("测试样例改变了运行时版本")
	for path: String in VERSIONED_TABLES:
		sample[path]["value"] = 2
		if version_of(sample) == original:
			errors.append("运行时改值未改变版本：" + path)
		sample[path]["value"] = 1
	var version := "-"
	var tested := 0
	if not generated.is_empty():
		version = generated[VERSION_FILE].get_string_from_utf8().strip_edges()
		if not DirAccess.dir_exists_absolute(OUT):
			errors.append("缺少产物目录：" + OUT)
		else:
			var actual_paths := _paths(OUT)
			for path: String in actual_paths:
				if not generated.has(path):
					errors.append("多余文件：" + path)
			for path: String in generated:
				_compare_file(path, generated[path])

		_check_required(generated)
		open_fixtures()
		for path: String in GOLDEN:
			tested += _replay(path, generated[path])
		close_fixtures()

	for message: String in errors:
		printerr("PF44 ", message)
	print("PF44 replayed=%d" % tested)
	var passed := not generated.is_empty() and errors.is_empty()
	print("PF44 RESULT pass=%s data_version=%s" % ["true" if passed else "false", version])
	quit(0 if passed else 1)


# 自检不能只与同一份导出逻辑比字节。固定现役地图数量、最低来源集合及精英身份，漏区或漏种直接失败。
func _check_required(generated: Dictionary) -> void:
	var sources: Dictionary = JSON.parse_string(generated["sources.json"].get_string_from_utf8())["sha256"]
	for path: String in ["city_ext/ce_zones.gd", "city_raid/city_wild.gd", "city_coast/co_data.gd",
			"weapon_xp/wx.gd", "weapon_xp/wx_skill.gd", "heroes/kit_canghong2.gd", "heroes/kit_canghong3.gd", "economy/econ_rules.gd"]:
		if not sources.has("scripts/" + path):
			errors.append("遗漏共享规则来源：" + path)
	var raid: Dictionary = JSON.parse_string(generated["raid.json"].get_string_from_utf8())["maps"]
	var mobs: Dictionary = JSON.parse_string(generated["monsters.json"].get_string_from_utf8())
	for id: String in ["city", "sfgate"]:
		var count := 13 if id == "city" else 3
		if raid[id]["zones"].size() != count or mobs["maps"][id].size() != count:
			errors.append("现役分区数不符：" + id)
	var kinds: Array = raid["city"]["lairKinds"]
	if kinds.size() != 14 or kinds.slice(0, 2) != ["city_tide", "city_gale"]:
		errors.append("两处巢穴与十二处野外精英编号不符")
	for id: String in ["crab", "tricera", "stego", "dilo", "trex", "yeti"]:
		var key := "field_" + id
		var row: Dictionary = mobs["rows"].get("ex:" + key, {})
		if kinds.count(key) != 2 or not row.get("boss", false) or not row.get("field", false) or row.get("xp_k") != 9 or row.get("respawn") != 240:
			errors.append("野外精英规则不符：" + key)
	var wx: Dictionary = JSON.parse_string(generated["unlocks.json"].get_string_from_utf8()).get("WX", {})
	# JSON 解码的数字是浮点数，逐项按数值核对以免数组元素类型不同误报，不截断小数。
	if wx.get("MAX_LV") != 30 or wx.get("UNLOCK") != [1.0, 5.0, 10.0, 15.0]:
		errors.append("武器等级与开招门槛缺失或变化")


func _paths(dir: String, prefix := "") -> PackedStringArray:
	var files := PackedStringArray()
	for file: String in DirAccess.get_files_at(dir):
		files.append(prefix + file)
	for name: String in DirAccess.get_directories_at(dir):
		files.append_array(_paths(dir.path_join(name), prefix + name + "/"))
	files.sort()
	return files


func _compare_file(path: String, expected: PackedByteArray) -> void:
	var file := OUT.path_join(path)
	if not FileAccess.file_exists(file):
		errors.append("缺少文件：" + path)
		return
	var actual := FileAccess.get_file_as_bytes(file)
	if actual == expected:
		return
	if path.ends_with(".json"):
		var a: Variant = JSON.parse_string(actual.get_string_from_utf8())
		var b: Variant = JSON.parse_string(expected.get_string_from_utf8())
		# 先报实际数据差异，版本变化时仍然能定位具体字段。
		var version_diff := ""
		if a is Dictionary and b is Dictionary:
			version_diff = _difference(a.get("dataVersion"), b.get("dataVersion"), "$.dataVersion")
			a.erase("dataVersion")
			b.erase("dataVersion")
		var diff := _difference(a, b, "$")
		if diff.is_empty():
			diff = version_diff
		if not diff.is_empty():
			errors.append("内容差异 %s %s" % [path, diff])
			return
	# 语义一致也要失败，因为换行或序列化格式会改变交付字节。
	errors.append("规范字节差异 %s $" % path)


func _replay(path: String, generated: PackedByteArray) -> int:
	var file := OUT.path_join(path)
	if not FileAccess.file_exists(file):
		return 0
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
	if not parsed is Dictionary or not parsed.get("cases") is Array:
		errors.append("无法回放 %s $.cases" % path)
		return 0
	var reference: Dictionary = JSON.parse_string(generated.get_string_from_utf8())
	var expected_cases: Array = reference["cases"]
	var cases: Array = parsed["cases"]
	var tested := 0
	for i in mini(cases.size(), expected_cases.size()):
		var item: Variant = cases[i]
		var key := "$.cases[%d]" % i
		if not item is Dictionary or not item.get("input") is Dictionary or not item.get("expected") is Dictionary:
			errors.append("用例结构错误 %s %s" % [path, key])
			continue
		# 只在输入符合当前用例矩阵时执行引擎入口，输出仍直接和落盘期望比较。
		var input_diff := _difference(item["input"], expected_cases[i]["input"], key + ".input")
		if not input_diff.is_empty():
			errors.append("回放输入差异 %s %s" % [path, input_diff])
			continue
		var result: Variant = JSON.parse_string(encode_json(evaluate(path, item["input"])))
		var diff := _difference(item["expected"], result, key + ".expected")
		if not diff.is_empty():
			errors.append("回放差异 %s %s" % [path, diff])
		tested += 1
	return tested


func _difference(actual: Variant, expected: Variant, path: String) -> String:
	if typeof(actual) != typeof(expected):
		return path + " 类型不同"
	if expected is Dictionary:
		var keys: Array = expected.keys()
		keys.sort()
		for key: String in keys:
			var child := "%s.%s" % [path, key]
			if not actual.has(key):
				return child + " 缺失"
			var diff := _difference(actual[key], expected[key], child)
			if not diff.is_empty():
				return diff
		var actual_keys: Array = actual.keys()
		actual_keys.sort()
		for key: String in actual_keys:
			if not expected.has(key):
				return "%s.%s 多余" % [path, key]
		return ""
	if expected is Array:
		for i in mini(expected.size(), actual.size()):
			var diff := _difference(actual[i], expected[i], "%s[%d]" % [path, i])
			if not diff.is_empty():
				return diff
		return "" if actual.size() == expected.size() else "%s 长度 %d ≠ %d" % [path, actual.size(), expected.size()]
	return "" if actual == expected else "%s 实际 %s，期望 %s" % [path, str(actual), str(expected)]
