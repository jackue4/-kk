extends SceneTree
## 特效根中途换过以后，合批的池子还看不看得见（斗法场 brawl_level._swap_fx_root：进场换成自己的根，回城把整关藏起来、停掉处理，再换回来）。
## python -I -X utf8 _tasks/trailer/run_hidden.py . <前缀> --rendering-method gl_compatibility --resolution 640x360 --fixed-fps 60 --disable-vsync
##   -s res://_tasks/perf/bs4s_fxroot.gd -- --web-tier --touch --bs-fx-batch [--dir=换一处读三个池子脚本，拿旧版对照]
## 每一步各放一把三类特效，报池子挂在哪、看不看得见、这一帧多画了几次。全部合格最后一行是 ROOT 通过。

const HeroFx := preload("res://scripts/hero_fx.gd")
const Batch := preload("res://scripts/nova_fx/fx_batch.gd")
const BLUE := Color(0.45, 0.85, 1.0)

var _bad := 0
var _hub: Node3D
var _brawl: Node3D
var _tools: Array[GDScript] = []


func _initialize() -> void:
	_run.call_deferred()


func _pools() -> Array:
	var out: Array = []
	for g: GDScript in _tools:
		var had: Variant = g.get("_pools")
		out.append_array((had as Dictionary).values() if had is Dictionary else had as Array)
	return out.filter(func(p: Variant) -> bool: return is_instance_valid(p) and not (p as Node).is_queued_for_deletion())


func _draws() -> int:
	return int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))


func _step(what: String, want: Node3D) -> void:
	for i in 90:
		await process_frame
	await RenderingServer.frame_post_draw
	var idle := _draws()
	var at := Vector3(0.0, 1.5, 0.0)
	var t0 := Time.get_ticks_usec()
	for g: GDScript in _tools:
		g.call("warm", at)
	var us := Time.get_ticks_usec() - t0
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var all := _pools()
	var lost := 0
	for p: Node3D in all:
		if p.get_parent() != want or not p.is_visible_in_tree():
			lost += 1
	var more := _draws() - idle
	var ok := not all.is_empty() and lost == 0 and more >= all.size() - 1
	if not ok:
		_bad += 1
	print("ROOT %s：池子 %d 个，看不见或挂错根的 %d 个，多画 %d 次，放一把 %.1f ms → %s" % [what, all.size(), lost, more, float(us) / 1000.0, "合格" if ok else "不合格"])


func _run() -> void:
	var dir := "res://scripts/nova_fx"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dir="):
			dir = a.get_slice("=", 1)
	for n: String in ["fx_blade", "fx_ember", "fx_piece"]:
		_tools.append(load("%s/%s.gd" % [dir, n]) as GDScript)
	Vfx.lite = true
	Vfx.lights = false
	var stage := Node3D.new()
	root.add_child(stage)
	current_scene = stage
	_hub = Node3D.new()
	stage.add_child(_hub)
	_brawl = Node3D.new()
	stage.add_child(_brawl)
	var arena := Node3D.new()
	_brawl.add_child(arena)
	var cam := Camera3D.new()
	stage.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 2.0, 5.0), Vector3(0.0, 1.5, 0.0))
	cam.make_current()
	print("ROOT 合批 ", Batch.on())
	# 一开始就在斗法场里放：池子先建在它的根下
	Vfx.root = arena
	await _step("斗法场里", arena)
	# 手里还占着一柄飞剑就回城，回来以后才去还
	var held := int(_tools[0].call("sword_take", [Color.WHITE, BLUE, BLUE]))
	Vfx.root = _hub
	_brawl.visible = false
	_brawl.process_mode = Node.PROCESS_MODE_DISABLED
	await _step("回到主城", _hub)
	_tools[0].call("sword_pose", held, Vector3.UP, Vector3.UP, 1.0, 0.1, 0.0, 0.0)
	_tools[0].call("sword_drop", held, 0.2)
	var pool: Variant = (_tools[0].get("_pools") as Dictionary).get("sword")
	print("ROOT 旧根的飞剑还回来以后，新池子占着 %d 柄" % int((pool as Node).get("_held")))
	_brawl.visible = true
	_brawl.process_mode = Node.PROCESS_MODE_INHERIT
	Vfx.root = arena
	await _step("再进斗法场", arena)
	Vfx.root = _hub
	_brawl.queue_free()
	await _step("那一关拆掉", _hub)
	print("ROOT 通过" if _bad == 0 else "ROOT 没通过：%d 步" % _bad)
	quit()
