extends RefCounted
## 清单与手写声明共用包名和依赖规则，因为下载路径和缓存键也来自这份清单。

const Pack := preload("res://scripts/content/content_pack.gd")
const FILE := "content_manifest.json"
const MAX_BYTES := 2 * 1024 * 1024
const MAX_PCK_BYTES := 16 * 1024 * 1024
# 表现片各有独立内容版本。清单缺片或拼入旧版时，必须在发起下载前拒绝，允许下次重读清单。
const SHIBUYA_GROUP := ["map_shibuya", "map_shibuya_ext", "map_shibuya_life", "map_shibuya_hero",
	"map_shibuya_kit", "map_shibuya_bay", "map_shibuya_port"]
# 带外置数据的分片和它必须有的一份文件，其余分片只有 PCK。
const SHIBUYA_DATA := {"map_shibuya_life": "data/life.bin", "map_shibuya_hero": "data/walk.bin", "map_shibuya_bay": "data/hb_city.bin"}


static func parse(bytes: PackedByteArray) -> Dictionary:
	var json := JSON.new()
	if json.parse(bytes.get_string_from_utf8()) != OK or not json.data is Dictionary:
		return {"error": "内容清单不是合法的 JSON 对象"}
	var raw: Dictionary = json.data
	var root: Variant = raw.get("root", "content/")
	if raw.get("format") != 1 or not raw.get("packs") is Dictionary or not root is String or root.is_empty():
		return {"error": "内容清单格式、根地址或包列表无效"}
	var packs: Dictionary = {}
	# PF-182：只有测量时带这个参数才放行超限的包，用来测拆包前的基准。正常运行始终按上限拦。
	var pck_limit: int = 512 * 1024 * 1024 if OS.get_cmdline_user_args().has("--pf182-big-pack") else MAX_PCK_BYTES
	var entries: Dictionary = raw["packs"]
	for id: String in entries:
		if not Pack.name_ok(id) or not entries[id] is Dictionary or entries[id].get("id") != id:
			return {"error": "清单里的包名无效：%s" % id}
		var entry: Dictionary = entries[id]
		var normalized: Dictionary = Pack.normalize(entry, id)
		if not normalized["ok"]:
			return {"error": "；".join(normalized["errors"])}
		var desc: Dictionary = normalized["desc"]
		var version: String = desc["version"]
		if not _hex(version, 16) or not entry.get("files") is Array:
			return {"error": "清单里的版本或文件列表无效：%s" % id}
		var files: Dictionary = {}
		var required := PackedStringArray()
		var has_pck: bool = false
		var has_data: bool = false
		for value: Variant in entry["files"]:
			if not value is Dictionary:
				return {"error": "清单里的文件条目无效：%s" % id}
			var spec: Dictionary = value
			var rel: String = str(spec.get("path", ""))
			var pck: bool = rel == id + ".pck"
			var size: Variant = spec.get("bytes")
			var sha: Variant = spec.get("sha256")
			var mode: Variant = spec.get("load")
			if (not spec.get("path") is String or files.has(rel) or not file_path_ok(rel, pck)
					or not _size_ok(size) or not sha is String or not _hex(sha, 64)
					or mode not in ["required", "stream"]
					or (pck and (mode != "required" or size <= 0 or size > pck_limit))):
				return {"error": "清单里的文件路径、大小、哈希或加载模式无效：%s/%s" % [id, rel]}
			# 保留加载方式，网页只为进场必需的数据文件准备可 seek 路径。
			files[rel] = {"path": rel, "bytes": int(size), "sha256": sha, "pck": pck, "load": mode}
			if mode == "required":
				required.append(rel)
			has_pck = has_pck or pck
			has_data = has_data or not pck
		var kind: String = "mixed" if has_pck and has_data else ("pck" if has_pck else "data")
		if files.is_empty() or desc["kind"] != kind:
			return {"error": "清单里的包类型与文件列表不符：%s" % id}
		# 旧 PF-61 清单没有这个字段，挂载后可用 PCK 内原声明补足。
		if not entry.has("warmup"):
			desc.erase("warmup")
		desc["files"] = files
		desc["required"] = required
		packs[id] = desc

	# 核心自身也可能丢失，不能以它存在为前提，否则会错把孤立表现片当作有效站点。
	if raw.has("shibuya_versions") or packs.keys().any(func(pid: String) -> bool: return pid in SHIBUYA_GROUP):
		var versions: Variant = raw.get("shibuya_versions")
		if not versions is Dictionary or versions.size() != SHIBUYA_GROUP.size():
			return {"error": "涩谷分片版本表不完整"}
		for pid: String in SHIBUYA_GROUP:
			var part: Dictionary = packs.get(pid, {})
			if part.is_empty() or versions.get(pid) != part["version"]:
				return {"error": "涩谷缺少分片或版本不一致：%s" % pid}
			if pid == "map_shibuya":
				continue
			var data := str(SHIBUYA_DATA.get(pid, ""))
			if (not part["deps"].is_empty() or part["kind"] != ("pck" if data.is_empty() else "mixed")
					or (not data.is_empty() and not part["required"].has(data))):
				return {"error": "涩谷分片类型、依赖或必取文件不符：%s" % pid}

	# 先查完整依赖图，因为两个并行准备任务互相等待时不能再用同一调用栈查环。
	var marks: Dictionary = {}
	for id: String in packs:
		var reason: String = _check_deps(id, packs, marks)
		if not reason.is_empty():
			return {"error": reason}
	return {"root": root, "packs": packs}


static func _check_deps(id: String, packs: Dictionary, marks: Dictionary) -> String:
	var mark: int = marks.get(id, 0)
	if mark == 2:
		return ""
	if mark == 1:
		return "内容包依赖成环：%s" % id
	marks[id] = 1
	for dep: String in packs[id]["deps"]:
		if not packs.has(dep):
			return "内容包 %s 缺少依赖 %s" % [id, dep]
		var reason: String = _check_deps(dep, packs, marks)
		if not reason.is_empty():
			return reason
	marks[id] = 2
	return ""


## 下载键与 file_path 共用路径校验，避免版本缓存和本地调试对同一相对路径有不同解释。
static func file_path_ok(rel: String, pck: bool) -> bool:
	if pck:
		return true
	if not rel.begins_with("data/") or not Pack.rel_ok(rel):
		return false
	# 同一个键还用于 Windows 文件，拒绝会改变路径解释或形成别名的字符和段。
	for segment: String in rel.split("/"):
		if segment.is_empty() or segment.ends_with(".") or segment != segment.strip_edges():
			return false
		for character: String in segment:
			if character.unicode_at(0) < 32 or character in '<>:"|?*':
				return false
		var stem: String = segment.get_slice(".", 0).to_upper()
		if stem in ["CON", "PRN", "AUX", "NUL"] or (
				stem.length() == 4 and stem.left(3) in ["COM", "LPT"] and stem.right(1) in "123456789"):
			return false
	return true


static func _size_ok(size: Variant) -> bool:
	return (size is int or size is float) and size >= 0 and size <= 0x7fffffff and size == floor(size)


static func _hex(value: String, length: int) -> bool:
	if value.length() != length:
		return false
	for character: String in value:
		if not character in "0123456789abcdef":
			return false
	return true


static func http_url(url: String) -> bool:
	return url.begins_with("http://") or url.begins_with("https://")


static func native_root(manifest: String, root: String) -> String:
	if http_url(root) or (not http_url(manifest) and root.is_absolute_path()):
		return root
	if not http_url(manifest):
		return manifest.get_base_dir().path_join(root).simplify_path()
	# URL 不能整体用 simplify_path，否则相对路径可能改变主机名。
	var host_start: int = manifest.find("://") + 3
	var path_start: int = manifest.find("/", host_start)
	var origin: String = manifest if path_start < 0 else manifest.left(path_start)
	var url_path: String = "/" if path_start < 0 else manifest.substr(path_start).get_slice("?", 0).get_slice("#", 0)
	if root.begins_with("//"):
		return manifest.get_slice(":", 0) + ":" + root
	if root.begins_with("/"):
		return origin + root.simplify_path()
	return origin + url_path.get_base_dir().path_join(root).simplify_path()


static func encoded_key(key: String) -> String:
	var encoded := PackedStringArray()
	for segment: String in key.split("/"):
		encoded.append(segment.uri_encode())
	return "/".join(encoded)
