extends RefCounted
## 内容包声明 `content/<包名>/pack.json` 的解析与校验（PF-62a）。
## 只放静态函数，由 content.gd（自动加载 Content）preload 使用；故意不写 class_name。
## 规则来源：性能开发规范 §3.10 第 2、8～10 条，资源分包方案 3.1、3.2、4.1 节。
##
## 为什么校验放在运行时也做一遍：PF-61 的检查脚本要到提交 / 打包时才跑，开发时第一次 ensure 就报错，
## 违规的依赖关系能在写功能的当下被发现，不用等到打包才返工。

const ROOT := "res://content"
const PACK_FILE := "pack.json"

## 包名前缀。依赖方向（规范 §3.10 第 9 条）：
## map_* / level_* → 只能依赖 common_*、mob_*；mob_* → 只能依赖 common_*；
## common_* → 只能依赖 common_*（方案没写，PF-62a 补：公共包之间可以分层，但不能反向依赖玩法包）。
## 玩法包（map_ / level_）之间不互相依赖。
const PREFIXES: Array[String] = ["map_", "level_", "mob_", "common_"]
const ALLOWED_DEPS := {
	"map_": ["common_", "mob_"],
	"level_": ["common_", "mob_"],
	"mob_": ["common_"],
	"common_": ["common_"],
}

## 固定子目录（规范 §3.10 第 8 条）。导出脚本（PF-61）按目录分类处理：data/ 原样外置，其余打进该包的 pck。
const SUBDIRS: Array[String] = ["scenes", "models", "textures", "materials", "audio", "shaders", "data"]

## kind 取值，与内容清单 content_manifest.json（方案 4.1 节）一致：data = 只有原始数据，pck = 只有导入资源，mixed = 两者都有。
## 可以不填，PF-61 打包时按实际目录推断并写进清单。
const KINDS: Array[String] = ["data", "pck", "mixed"]

## pack.json 里认得的字段。files / bytes / sha256 属于打包产物，由 PF-61 写进 content_manifest.json，
## 不回写 pack.json（避免手写的声明文件每次打包都变）；这里认得但忽略，写了也不报错。
const KNOWN_KEYS: Array[String] = [
	"id", "version", "kind", "deps", "required", "warmup", "owner", "map_version", "note",
	"files", "bytes", "sha256",
]


## 包名是否合法：带已知前缀、前缀后非空、只用小写字母 / 数字 / 下划线。
static func name_ok(id: String) -> bool:
	if prefix_of(id).is_empty():
		return false
	if id.length() <= prefix_of(id).length():
		return false
	for i: int in id.length():
		var ch := id.unicode_at(i)
		var ok := (ch >= 97 and ch <= 122) or (ch >= 48 and ch <= 57) or ch == 95  # a-z 0-9 _
		if not ok:
			return false
	return true


## 返回包名前缀（含下划线），不认识返回空串。
static func prefix_of(id: String) -> String:
	for p: String in PREFIXES:
		if id.begins_with(p):
			return p
	return ""


## 按前缀规则判断 owner 能不能依赖 dep（不检查 dep 是否存在，存在性在 ensure 时查）。
static func dep_allowed(owner_id: String, dep: String) -> bool:
	var po := prefix_of(owner_id)
	var pd := prefix_of(dep)
	if po.is_empty() or pd.is_empty() or owner_id == dep:
		return false
	var allowed: Array = ALLOWED_DEPS.get(po, [])
	return allowed.has(pd)


## 包内相对路径是否合法：非空、不以 / 开头、不含 ..、不带协议头、不用反斜杠。
static func rel_ok(rel: String) -> bool:
	if rel.is_empty() or rel.begins_with("/") or rel.contains("\\") or rel.contains("://"):
		return false
	for seg: String in rel.split("/"):
		if seg == ".." or seg == ".":
			return false
	return true


## 相对路径是否落在固定子目录里（或就是 pack.json 本身）。
static func in_subdir(rel: String) -> bool:
	if rel == PACK_FILE:
		return true
	var first := rel.get_slice("/", 0)
	return rel.contains("/") and SUBDIRS.has(first)


static func pack_dir(id: String) -> String:
	return ROOT.path_join(id)


static func pack_json_path(id: String) -> String:
	return pack_dir(id).path_join(PACK_FILE)


## 读并解析 res://content/<id>/pack.json。
## 返回 {"ok": bool, "desc": Dictionary（规范化后的声明）, "errors": PackedStringArray, "warnings": PackedStringArray}。
static func load_desc(id: String) -> Dictionary:
	var p := pack_json_path(id)
	if not FileAccess.file_exists(p):
		return _result({}, PackedStringArray(["内容包 %s 不存在：找不到 %s" % [id, p]]), PackedStringArray())
	var text := FileAccess.get_file_as_string(p)
	if text.is_empty():
		return _result({}, PackedStringArray(["内容包 %s 的 pack.json 读不出来或为空（%s）" % [id, error_string(FileAccess.get_open_error())]]), PackedStringArray())
	return parse_text(text, id)


## 解析 pack.json 文本。dir_id 是所在目录名（= 包名），id 字段必须与它相同。
static func parse_text(text: String, dir_id: String) -> Dictionary:
	var j := JSON.new()
	if j.parse(text) != OK:
		return _result({}, PackedStringArray(["内容包 %s 的 pack.json 不是合法 JSON：第 %d 行 %s" % [dir_id, j.get_error_line(), j.get_error_message()]]), PackedStringArray())
	var data: Variant = j.data
	if not (data is Dictionary):
		return _result({}, PackedStringArray(["内容包 %s 的 pack.json 顶层必须是对象" % dir_id]), PackedStringArray())
	return normalize(data as Dictionary, dir_id)


## 把原始字典规范化成声明，并做全部静态校验（字段类型、包名、依赖方向、路径）。
## 自检脚本也直接用它构造临时声明（不需要真建违规目录）。dir_id 为空表示不核对目录名。
static func normalize(raw: Dictionary, dir_id: String) -> Dictionary:
	var errors := PackedStringArray()
	var warnings := PackedStringArray()
	var desc := {}

	var id_v: Variant = raw.get("id", null)
	var id := ""
	if id_v is String:
		id = id_v
	else:
		errors.append("pack.json 缺少字符串字段 id（目录 %s）" % dir_id)
	if not id.is_empty():
		if not dir_id.is_empty() and id != dir_id:
			errors.append("pack.json 的 id「%s」必须等于目录名「%s」" % [id, dir_id])
		if not name_ok(id):
			errors.append("包名「%s」不合法：要用 map_ / level_ / mob_ / common_ 前缀，且只用小写字母、数字、下划线" % id)
	var tag := id if not id.is_empty() else dir_id
	desc["id"] = id

	desc["version"] = _opt_string(raw, "version", "dev", tag, errors)
	var kind := _opt_string(raw, "kind", "", tag, errors)
	if not kind.is_empty() and not KINDS.has(kind):
		errors.append("内容包 %s 的 kind「%s」不认识，只能是 data / pck / mixed（或不填，由 PF-61 推断）" % [tag, kind])
	desc["kind"] = kind
	desc["owner"] = _opt_string(raw, "owner", "", tag, errors)
	desc["note"] = _opt_string(raw, "note", "", tag, errors)
	# map_version：地图包和服务端地图包同一次烘焙的版本号（PF-56）。JSON 里写成数字也接受，统一转成字符串。
	var mv: Variant = raw.get("map_version", "")
	desc["map_version"] = str(mv) if (mv is String or mv is float or mv is int) else ""
	if not (mv is String or mv is float or mv is int):
		errors.append("内容包 %s 的 map_version 必须是字符串或数字" % tag)

	var deps := _opt_strings(raw, "deps", tag, errors)
	var seen := {}
	for d: String in deps:
		if seen.has(d):
			warnings.append("内容包 %s 的 deps 里 %s 重复" % [tag, d])
			continue
		seen[d] = true
		if d == id:
			errors.append("内容包 %s 不能依赖自己" % tag)
		elif not name_ok(d):
			errors.append("内容包 %s 的依赖「%s」包名不合法" % [tag, d])
		elif not id.is_empty() and name_ok(id) and not dep_allowed(id, d):
			errors.append("依赖违规：%s 不能依赖 %s（map_* / level_* 只能依赖 common_* 和 mob_*，mob_* 只能依赖 common_*，common_* 只能依赖 common_*，玩法包之间不互相依赖）" % [tag, d])
	var dep_list := PackedStringArray()
	for d: String in seen.keys():
		dep_list.append(d)
	desc["deps"] = dep_list

	# required：进场前必须到齐的文件或通配（相对本目录），PF-62 下载段用；warmup：本包专属、需要预热的着色器 / 材质。
	for key: String in ["required", "warmup"]:
		var list := _opt_strings(raw, key, tag, errors)
		for r: String in list:
			if not rel_ok(r):
				errors.append("内容包 %s 的 %s 路径「%s」不合法：要相对本包目录，不能含 .. 或以 / 开头" % [tag, key, r])
			elif not in_subdir(r):
				errors.append("内容包 %s 的 %s 路径「%s」不在固定子目录（%s）里" % [tag, key, r, ", ".join(SUBDIRS)])
		desc[key] = list

	for k: Variant in raw.keys():
		if not KNOWN_KEYS.has(str(k)):
			warnings.append("内容包 %s 的 pack.json 有不认识的字段「%s」（拼写错了？）" % [tag, str(k)])

	return _result(desc, errors, warnings)


static func _result(desc: Dictionary, errors: PackedStringArray, warnings: PackedStringArray) -> Dictionary:
	return {"ok": errors.is_empty(), "desc": desc, "errors": errors, "warnings": warnings}


static func _opt_string(raw: Dictionary, key: String, def: String, tag: String, errors: PackedStringArray) -> String:
	if not raw.has(key):
		return def
	var v: Variant = raw[key]
	if v is String:
		return v
	errors.append("内容包 %s 的 %s 必须是字符串" % [tag, key])
	return def


static func _opt_strings(raw: Dictionary, key: String, tag: String, errors: PackedStringArray) -> PackedStringArray:
	var out := PackedStringArray()
	if not raw.has(key):
		return out
	var v: Variant = raw[key]
	if not (v is Array):
		errors.append("内容包 %s 的 %s 必须是字符串数组" % [tag, key])
		return out
	for e: Variant in v:
		if e is String:
			out.append(e)
		else:
			errors.append("内容包 %s 的 %s 里有非字符串项" % [tag, key])
	return out
