extends "res://_tasks/perf/pf62b_entry_selftest.gd"
## PF-126 复用桌面直读的进退场和原断言，增加稳定读数。等待学院预热会改变时序，不能替代原退场回归。
const Census := preload("res://_tasks/perf/pf10e_census.gd")
const TestProfile := preload("res://scripts/raid_profile.gd")

# 只存数字、路径与弱引用。诊断代码拿着原材质或贴图，会让卸载后的调查失去意义。
var _materials := {}
var _textures := {}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not OS.has_feature("editor") or OS.has_feature("web") or DisplayServer.get_name() == "headless" \
			or not args.has("--web-tier") or not args.has("--max-lv") or not args.has("--pf62b-mode=local") \
			or args.has("--keep-profile") or args.has("--xiuxian-desktop") or not TestProfile.test_mode() \
			or TestProfile._path() != TestProfile.TEST_PATH.replace(".json", "_pf126.json"):
		push_error("仅供隔离的本地编辑器窗口，需 --web-tier --max-lv --pf62b-mode=local --profile-tag=pf126")
		quit(1)
		return
	for a: String in args:
		if a.begins_with("--pf62b-mode=") and a != "--pf62b-mode=local":
			quit(1)
			return
	super._initialize()


func _test_city(baked: bool) -> void:
	# 首次揭幕前后台还在建样，不能把预热新增条目全算到进城。
	var stable := 0
	var start := Time.get_ticks_msec()
	while stable < 30:
		await process_frame
		var ui := _main.get("level_ui") as Node
		var fade := ui.get("_fade") as ColorRect
		var p := _main.get("player") as Node
		stable = stable + 1 if p.can_process() and fade.color.a < 0.02 and not bool(_main.get("_switching")) else 0
		if Time.get_ticks_msec() - start > 60000:
			_check(false, "学院预热超时")
			return
	_main.tree_exited.connect(_on_unload, CONNECT_ONE_SHOT)
	_sample_hold("学院")
	await super._test_city(baked)
	# 父方法里还拿着图集局部变量，必须等其返回并让释放队列跑完。
	await create_timer(1.0, true, false, true).timeout
	_sample_hold("回城")


func _check_city_holdings() -> void:
	super._check_city_holdings()
	_sample_hold("涩谷")


func _sample_hold(tag: String) -> void:
	Census.census(tag, _main)
	var keep: Dictionary = _main.get("_keep")
	var paths: Array[String] = []
	for mat: Material in keep.values():
		_materials[mat.get_instance_id()] = weakref(mat)
		for tex: Texture2D in Census._mat_textures(mat):
			if not _textures.has(tex.get_instance_id()):
				_textures[tex.get_instance_id()] = weakref(tex)
				paths.append("%s %dx%d" % [tex.resource_path, tex.get_width(), tex.get_height()])
	print("PF126 KEEP %s 新见贴图 %s" % [tag, JSON.stringify(paths)])


func _on_unload() -> void:
	# 退树信号中节点还活着，下一帧再观察。未释放只证明仍有持有者，不能认定是原字典。
	process_frame.connect(_after_unload, CONNECT_ONE_SHOT)


func _alive(refs: Dictionary) -> int:
	var n := 0
	for item: WeakRef in refs.values():
		if item.get_ref() != null:
			n += 1
	return n


func _after_unload() -> void:
	print("PF126 UNLOAD main_valid=%s 材质存活=%d/%d 贴图存活=%d/%d" % [
			is_instance_valid(_main), _alive(_materials), _materials.size(), _alive(_textures), _textures.size()])
