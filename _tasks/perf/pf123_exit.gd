extends SceneTree
## PF-123：在大厅真实后台协程挂起后卸载主场景。除退出码外还需核对日志中没有 Lambda capture 和已释放参数错误。
const Warm := preload("res://scripts/warmup.gd")
const FIST := "res://scripts/heroes/kit_zhenyue.gd"
const KEY := "hero_fx:pf123_exit"
var _errors := 0
var _stages: Array[Dictionary] = []


class Host extends Node3D:
	var level: Node3D
	var level_ui: Node
	var _switching := false
	var _keep := {}


class Avatar extends Player:
	func _ready() -> void:
		# 只隔离角色初始化，让后台任务照常走真实的等待、停手和建样逻辑。
		set_process(false)
		set_physics_process(false)
		set_process_unhandled_input(false)
		hero_id = "yujian"


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		_errors += 1
		push_error("PF123 EXIT " + reason)


func _trace(event: Dictionary) -> void:
	if event["env"] == "hall-bg":
		_stages.append(event)


func _run() -> void:
	Warm.pf82_hook = _trace
	for mode: String in ["waiting", "unload", "avatar", "viewport", "holder", "vfx"]:
		await _case(mode)
	# 用一个真实、短小的分帧任务验证正常提交与两帧回收，防止通过永久禁止后台工作来消除退场报错。
	var owner := Node3D.new()
	root.add_child(owner)
	var lights := Node3D.new()
	owner.add_child(lights)
	var samples: Array[WeakRef] = []
	var step := func() -> int:
		var sample := Node3D.new()
		owner.add_child(sample)
		samples.append(weakref(sample))
		return 0
	var done := await Warm._hero_sliced(self, [owner], lights, step, func() -> void: pass, func() -> int: return 1)
	await process_frame
	_check(not done.aborted and done.batches == 1 and samples.size() == 1 and samples[0].get_ref() == null, "正常分帧未提交或未回收")
	owner.free()
	Warm.pf82_hook = Callable()
	print("PF123 EXIT errors=", _errors, " cases=6 normal_batches=", done.batches)
	quit(0 if _errors == 0 else 1)


func _case(mode: String) -> void:
	_stages.clear()
	var host := Host.new()
	root.add_child(host)
	current_scene = host
	var avatar := Avatar.new()
	host.add_child(avatar)
	var effects := Node3D.new()
	host.add_child(effects)
	Vfx.root = effects
	host._switching = mode == "waiting"
	var refs: Array[WeakRef] = [weakref(host), weakref(avatar), weakref(effects)]
	Warm._hero_idle_warm(host, avatar, {FIST: true}, KEY)
	await process_frame
	await process_frame
	if mode != "waiting":
		var view := host.get_node_or_null("WarmBg")
		var holder := host.get_node_or_null("WarmBgSamples")
		_check(view != null and holder != null and not _stages.is_empty(), "未真实启动 " + mode)
		if view != null and holder != null:
			refs.append(weakref(view))
			refs.append(weakref(holder))
	# 区分根随场景删除和仅有单项消失。后者必须主动回收其余离屏节点。
	match mode:
		"waiting", "unload":
			unload_current_scene()
		"avatar":
			avatar.free()
		"viewport":
			host.get_node("WarmBg").free()
		"holder":
			host.get_node("WarmBgSamples").queue_free()
		"vfx":
			effects.free()
	for _i in 4:
		await process_frame
	_check(Warm.hero_bg_stats.get("aborted", false) and not Warm._envs.has(KEY), "中止未完成或缓存误记 " + mode)
	if mode != "waiting":
		_check(not _stages.is_empty() and _stages.back()["step"] == "后台中止", "退出统计缺失 " + mode)
	if is_instance_valid(host):
		_check(not host.has_node("WarmBg") and not host.has_node("WarmBgSamples"), "场景仍在时样本未回收 " + mode)
		unload_current_scene()
	Vfx.root = null
	await process_frame
	await process_frame
	for ref: WeakRef in refs:
		_check(ref.get_ref() == null, "节点仍被持有 " + mode)
	print("PF123 EXIT case=", mode, " stages=", _stages.size(), " refs=", refs.size())
