extends SceneTree
## PF-182 远处低模假人的检查。假人不需要烘焙文件，进图黑幕里现烘，这里只核对烘得对不对、花多久。
## 用法（要真窗口，headless 不画也不编着色器）：
##   godot --path . --rendering-method gl_compatibility -s res://_tasks/perf/pf182_crowd_bake.gd -- [--out=D:/目录] [--pc]
## 不带 --pc 按手机档（约一千五百面、不投影），带上按桌面档。日志里没有 SHADER ERROR、结尾 errors=0 才算过。
##   bake    录一整份骨骼表的总耗时、最长一件、面数和顶点数
##   look    左边完整模型、右边假人，待机 / 跑步 / 出拳 / 出剑各存一张图，两边姿势和颜色应当一致
##   scale   20 / 50 / 100 个假人时，每帧脚本耗时和绘制次数。绘制次数不应随人数变
##   same    39 个真人走正式的 room_actors，开和关各跑一遍，名牌的位置、显隐、文字必须逐帧相同

const Remote := preload("res://scripts/remote_player.gd")
const Actors := preload("res://scripts/net_v2/room_actors.gd")
const CrowdFar := preload("res://scripts/net_v2/crowd_far.gd")
const Sync := preload("res://scripts/net_v2/sync.gd")

var _errors := 0
var _out := "user://"


func _initialize() -> void:
	_run()


func _check(ok: bool, text: String) -> void:
	if not ok:
		_errors += 1
		print("[pf182] 不通过：", text)


func _run() -> void:
	Vfx.lite = not OS.get_cmdline_user_args().has("--pc")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	var world := Node3D.new()
	root.add_child(world)
	var sky := WorldEnvironment.new()
	sky.environment = Environment.new()
	sky.environment.background_mode = Environment.BG_COLOR
	sky.environment.background_color = Color("6f87a8")
	sky.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.environment.ambient_light_color = Color("aab4c8")
	world.add_child(sky)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45.0, 30.0, 0.0)
	world.add_child(sun)
	var eye := Camera3D.new()
	world.add_child(eye)
	eye.position = Vector3(0.0, 1.3, 4.2)
	eye.make_current()
	await process_frame
	_check(CrowdFar.enabled(), "假人被启动参数关掉了")
	var bake := CrowdFar.bank()
	var parts := 0
	while bake.state == 0:
		bake.step(world)
		parts += 1
		if parts % 8 == 0:
			await process_frame
	print("[pf182] bake state=%d why=%s parts=%d usec=%d longest=%d tris=%d verts=%d rows=%d surfaces=%d" % [bake.state, bake.why, parts,
			bake.usec, bake.longest, bake.tris, bake.verts, bake.rows, bake.mats.size()])
	_check(bake.state == 1, "没烘成：" + bake.why)
	if bake.state == 1:
		await _look(world)
		await _scale(world, eye)
		await _same(world)
	print("[pf182] crowd errors=%d out=%s" % [_errors, ProjectSettings.globalize_path(_out)])
	quit(1 if _errors else 0)


func _look(world: Node3D) -> void:
	var full := Remote.new()
	full.room_mirror = true
	world.add_child(full)
	full.global_position = Vector3(-0.9, 0.0, 0.0)
	full.rotation.y = PI
	var crowd := CrowdFar.new()
	world.add_child(crowd)
	_check(crowd.ready_now(), "烘好后应当立刻能用")
	var fake := crowd.add(Vector3(0.9, 0.0, 0.0), PI, false)
	for shot: Array in [["idle", 40], ["run", 40], ["zy1", 9], ["cgs1", 14]]:
		var pose: String = shot[0]
		if pose == "zy1" or pose == "cgs1":
			full.rig.w_up_target = 1.0
			full.rig.w_leg_target = 1.0
			full.rig.play(pose)
			crowd.play(fake, PI, pose)
		var past := 0.0
		for i in 240:
			await process_frame
			var dt := root.get_process_delta_time()
			past += dt
			# 原地踏步：喂给步幅但不挪位置，假人那边直接指定动作
			full.room_stride(dt, 6.0 * dt if pose == "run" else 0.0)
			if pose == "run" and fake.clip != "run":
				crowd._switch(fake, "run", 0.16)
				crowd.seat(fake)
			crowd._now = crowd._clock()
			if crowd._dirty:
				crowd._dirty = false
				crowd._mm.buffer = crowd._buf
			for m in crowd._bake.mats:
				m.set_shader_parameter("cf_now", crowd._now)
			crowd._bound()
			if past >= float(shot[1]) / 60.0:
				break
		await RenderingServer.frame_post_draw
		var path := _out.path_join("pf182_crowd_%s.png" % pose)
		_check(root.get_texture().get_image().save_png(path) == OK, "存图失败 " + path)
	full.queue_free()
	crowd.queue_free()
	await process_frame


func _scale(world: Node3D, eye: Camera3D) -> void:
	eye.position = Vector3(0.0, 14.0, 34.0)
	eye.look_at(Vector3.ZERO, Vector3.UP)
	var draws: Array[int] = []
	for n: int in [20, 50, 100]:
		var crowd := CrowdFar.new()
		world.add_child(crowd)
		crowd.ready_now()
		for i in n:
			crowd.add(_spot(i, 0.0), 0.0, true)
		var spent := 0
		var clock := 0.0
		for i in 120:
			await process_frame
			clock += root.get_process_delta_time()
			for j in n:
				crowd.people[j].to = _spot(j, clock)
			var began := Time.get_ticks_usec()
			crowd.advance(Vector3.ZERO, 0.0, false)
			spent += Time.get_ticks_usec() - began
		await RenderingServer.frame_post_draw
		draws.append(int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
		print("[pf182] scale people=%d script_us=%.1f draws=%d" % [n, spent / 120.0, draws[-1]])
		if n == 100:
			root.get_texture().get_image().save_png(_out.path_join("pf182_crowd_100.png"))
		crowd.queue_free()
		await process_frame
	_check(draws[0] == draws[2], "绘制次数随人数变了")


func _spot(i: int, t: float) -> Vector3:
	var r := 4.0 + 3.0 * sqrt(float(i))
	var a := float(i) * 2.399963 + t * 3.0 / r
	return Vector3(cos(a) * r, 0.0, sin(a) * r)


# 同一份位置喂给两套，逐帧比名牌。中途让一个人倒下再起来、让一个人离场。
func _same(world: Node3D) -> void:
	var sync := Sync.new()
	sync.round_id = 1
	sync.self_id = 0
	var sides: Array = []
	for on: bool in [true, false]:
		var actors := Actors.new()
		actors._crowd_on = on
		actors._keep = 5
		world.add_child(actors)
		var list: Array = []
		var seats := {}
		var tags := {}
		for id in range(1, Sync.PLAYERS):
			list.append({"id": "p%d" % id, "name": "甲"})
			seats["p%d" % id] = id
			var tag := Label3D.new()
			world.add_child(tag)
			tags[id] = tag
			sync._birth[id] = 1
		actors.presence({"list": list, "entities": seats})
		sides.append([actors, tags])
	var targets := {}
	var clock := 0.0
	var differ := 0
	var peak := 0
	for i in 420:
		await process_frame
		clock += root.get_process_delta_time()
		if i == 200:
			sync._dead[7] = 1
		elif i == 260:
			sync._dead[7] = 0
		elif i == 300:
			for side: Array in sides:
				side[0].retire(9, side[1][9])
				side[1].erase(9)
			targets.erase(9)
			sync._birth[9] = 0
		if i % 3 == 0:
			for id: int in sides[0][1]:
				targets[id] = _spot(id, clock) + Vector3.UP * 2.0
			for side: Array in sides:
				side[0].heartbeat()
		for side: Array in sides:
			side[0].advance(root.get_process_delta_time(), side[1], targets, sync, Vector3(sin(clock) * 12.0, 0.0, 0.0), 0.0)
		for id: int in sides[0][1]:
			var one: Label3D = sides[0][1][id]
			var two: Label3D = sides[1][1][id]
			if one.global_position != two.global_position or one.visible != two.visible or one.text != two.text:
				differ += 1
		peak = maxi(peak, sides[0][0]._far.size())
	var on_side: Actors = sides[0][0]
	var full := 0
	for id: int in on_side._nodes:
		if not on_side._far.has(id):
			full += 1
	print("[pf182] same differ=%d fakes=%d peak=%d full=%d nodes=%d/%d" % [differ, on_side._far.size(), peak, full,
			on_side._nodes.size(), sides[1][0]._nodes.size()])
	_check(differ == 0, "名牌数据不一致")
	_check(on_side._nodes.size() == sides[1][0]._nodes.size(), "人数不一致")
	_check(full <= 6, "近处的完整模型超过名额")
	_check(on_side._far.size() == on_side._crowd.people.size(), "假人登记对不上")
	for side: Array in sides:
		side[0].queue_free()
