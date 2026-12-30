extends SceneTree
## 用房间预警驱动实桥。只测直接入战会漏过分帧半成品和中途离场的释放问题。

const View := preload("res://scripts/net_v2/sf_terrain_view.gd")
const Deck := preload("res://scripts/sf_boss/se_deck.gd")
const Bridge := preload("res://scripts/sfgate/sf_bridge.gd")
const Pack := preload("res://scripts/content/level_pack.gd")
# 取自 loop18/sf18-base.log 的旧版实桥，避免两条新路径像素一起出错却互相印证。
const ORIGINAL_SHA := "f1941a7d75373f68ca213000bde58f7df59c67aea87864a39284f2babad14368"

var _version := ""
var _bad := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		_bad += 1
		printerr("PF113b DECK FAIL ", reason)


func _phase(view: View, tick: int, phase: String) -> void:
	view.receive({"recoveryId": 1, "tick": tick, "sf": {
		"revision": tick, "armed": phase == "OPEN", "changes": [], "dead": [], "hidden": [], "round": 1,
		"timeline": {"tick": tick, "mapVersion": _version, "phase": phase}}})


func _replay(scene: Node3D, steps: int, cancel: bool) -> void:
	var data: RefCounted = scene.get("data")
	var widths: PackedFloat32Array = data.get("bhx").duplicate()
	var view := View.new()
	scene.add_child(view)
	view.setup(scene, _version)
	view.reset(1)
	_phase(view, 1, "WARN")
	var deck := view._deck
	if deck == null or not deck.ready_ok:
		_check(false, "预警没有启动建桥")
		view.free()
		return
	var count := deck.ns * Deck.NU
	var times: Array[int] = []
	var prep_us := 0
	for i in steps:
		var start := Time.get_ticks_usec()
		view._process(1.0 / 60.0)
		times.append(Time.get_ticks_usec() - start)
		prep_us += times[-1]
		_check(deck._built == i + 1 and deck._map == null, "预警跳步或提前上传")
	_check(not deck.armed and data.get("bhx") == widths, "预警提前换盒")
	if deck._map_pixels == null:
		_check(false, "没有分帧生成块号图")
		view.free()
		return
	if cancel:
		# 只保留弱引用，确认弃局时不必等末步上传才能归还临时图。
		var pending: WeakRef = weakref(deck._map_pixels)
		view.free()
		_check(pending.get_ref() == null, "离场后临时图仍被持有")
		return
	# 无头驱动不能依赖显存回读，保留正在填充的原图，检查开战补齐时没有漏画或换图。
	var pixels := deck._map_pixels
	var tail_us := 0
	if steps == count:
		var start := Time.get_ticks_usec()
		view._process(1.0 / 60.0)
		tail_us = Time.get_ticks_usec() - start
		_check(deck._built == -1 and not deck.armed and deck._map != null and not view.is_processing(), "末步未正确停调度")
		_check(data.get("bhx") == widths, "末步提前换盒")
	var arm_start := Time.get_ticks_usec()
	_phase(view, 2, "OPEN")
	var arm_us := Time.get_ticks_usec() - arm_start
	_check(deck.armed and deck._built == -1 and deck._map != null and deck._map_pixels == null, "开战未完成贴图交接")
	_check(deck.cells.size() == count and not deck._swap.is_empty() and data.get("bhx").size() > widths.size(), "开战未完成换桥")
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(pixels.get_data())
	var digest := ctx.finish().hex_encode()
	_check(digest == ORIGINAL_SHA, "块号图与旧版不一致")
	times.sort()
	print("PF113b DECK steps=", steps, " p95_us=", times[ceili(steps * 0.95) - 1], " prep_us=", prep_us,
			" tail_us=", tail_us, " total_us=", prep_us + tail_us, " arm_us=", arm_us, " sha=", digest)
	var texture := deck._map
	_phase(view, 3, "COOL")
	_check(not deck.armed and data.get("bhx").slice(0, widths.size()) == widths, "战后旧盒未还原")
	_phase(view, 4, "OPEN")
	_check(deck.armed and deck._map == texture and deck._map_pixels == null, "复战重建块号图")
	_phase(view, 5, "COOL")
	view.free()


func _run() -> void:
	var content := root.get_node("Content")
	content.call("ensure", "map_sfgate")
	if not await content.call("wait_ready", "map_sfgate"):
		quit(1)
		return
	_version = str(content.call("get_desc", "map_sfgate").map_version)
	# 沿用 sf_terrain_check 的联机视图搭法，避免单机导演同步推进建桥。
	var scene := Node3D.new()
	root.add_child(scene)
	scene.set_script(load("res://scripts/sfgate/sf_level.gd"))
	scene.set_process(false)
	scene.set_physics_process(false)
	var data := Pack.prepare(content, "map_sfgate")
	scene.set("data", data)
	var bridge := Bridge.new()
	scene.add_child(bridge)
	scene.set("bridge", bridge)
	bridge.mobile = true
	bridge.build(data)
	_replay(scene, 1, true)
	_replay(scene, 95, false)
	_replay(scene, 41, false)
	scene.free()
	content.call("release", "map_sfgate")
	print("PF113b DECK ", _version, " errors=", _bad)
	quit(0 if _bad == 0 else 1)
