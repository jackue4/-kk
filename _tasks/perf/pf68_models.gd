extends SceneTree
## 用真实地图依赖取出移动的模型，不调用任何角色、掉落或服务端逻辑。对照共享票、动画、着色器和退场引用。
## --headless --path 游戏源码 -s res://_tasks/perf/pf68_models.gd
const Models := preload("res://scripts/creature_model.gd")
const Warm := preload("res://scripts/warmup.gd")
const City := preload("res://scripts/city/city_dk.gd")
const MAPS := ["map_shibuya", "map_sfgate", "map_tokyo_tower", "map_nyc"]

var _errors := 0
var _packs: Node
var _seen := {}
var _refs := {}


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, msg: String) -> void:
	if not ok:
		_errors += 1
		push_error("PF68 " + msg)


func _run() -> void:
	_packs = root.get_node("Content")
	# 缓存放在调用者提供的测试目录，不修改正式缓存。桌面未挂包时同时核对旧有单独预览入口。
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--pf68-cache="):
			_packs.call("_configure")
			_packs.get("_download").set("disk_cache_root", arg.trim_prefix("--pf68-cache="))
	if not OS.get_cmdline_user_args().has("--content-download") and not OS.has_feature("web"):
		_check(City.SH_QUAD != null and Models.has("crystal_golem"), "本机预览路径")
	for id: String in MAPS:
		_packs.call("ensure", id)
		if not await _packs.call("wait_ready", id):
			printerr("PF68 内容准备失败 ", id, " ", _packs.call("get_failure", id))
			quit(1)
			return
		var desc: Dictionary = _packs.call("get_desc", id)
		for dep: String in desc["deps"]:
			_refs[dep] = int(_refs.get(dep, 0)) + 1
			_check(_packs.call("refcount", dep) == _refs[dep], "共享票 " + dep)
			_models(dep)
		if id == "map_shibuya":
			_check(Warm.city_warmup_paths().size() == 4, "涩谷专属清单")
			for path: String in Warm.city_warmup_paths():
				var shader := Warm.city_shader(path.get_file())
				_check(shader != null and shader.resource_path == path, "预热程序 " + path)
			_check(City.SH_QUAD == Warm.city_shader("city_dk.gdshader"), "破坏材质")
		print("PF68 MAP ", id, " deps=", desc["deps"])
	_check(_seen.size() == 23 and _refs.size() == 7, "实际解析数量")
	for id: String in MAPS:
		var desc: Dictionary = _packs.call("get_desc", id)
		_packs.call("release", id)
		await process_frame
		for dep: String in desc["deps"]:
			_refs[dep] -= 1
			_check(_packs.call("refcount", dep) == _refs[dep], "归还 " + dep)
			if _refs[dep] == 0:
				_check(_packs.call("held_count", dep) == 0, "未清引用 " + dep)
				for key: String in _seen:
					if Models.MODEL_PACK[key] == dep:
						_check((_seen[key] as WeakRef).get_ref() == null, "场景仍被持有 " + key)
	print("PF68 RESULT models=", _seen.size(), " groups=", _refs.size(), " errors=", _errors)
	quit(0 if _errors == 0 else 1)


func _models(dep: String) -> void:
	for key: String in Models.MODEL_PACK:
		if Models.MODEL_PACK[key] != dep:
			continue
		var scene := Models.packed_model(key)
		if scene == null:
			_check(false, "缺场景 " + key)
			continue
		if _seen.has(key):
			_check((_seen[key] as WeakRef).get_ref() == scene, "重复读取 " + key)
			continue
		_seen[key] = weakref(scene)
		var holder := Node3D.new()
		root.add_child(holder)
		var first := Models.place(key, holder)
		var second := Models.place(key, holder)
		_check(not Models._cache.has(key) and scene.has_meta(Models.FIT_KEY), "跨图常驻 " + key)
		_check(not first.is_empty() and first["clips"] == second["clips"] and first["aabb"] == second["aabb"], "装配 " + key)
		for mesh: MeshInstance3D in first.get("meshes", []):
			for i in mesh.mesh.get_surface_count():
				var material := mesh.mesh.surface_get_material(i) as BaseMaterial3D
				if material != null and material.albedo_texture != null:
					_check(material.albedo_texture.resource_path.begins_with("res://content/" + dep + "/"), "贴图错包 " + key)
		holder.free()
