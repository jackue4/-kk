extends SceneTree
## 手机「大家一起放技能」在电脑上的压测和对图（黑鲨 4S 一轮，2026-12-25）。空场地、固定步长，每帧放几次完全一样，前后能直接比。
## python -I -X utf8 _tasks/trailer/run_hidden.py . <前缀> --rendering-method gl_compatibility --resolution 1276x589 --fixed-fps 60 --disable-vsync
##   -s res://_tasks/perf/bs4s_fx.gd -- --web-tier --touch --mode=stress|kind|first|shot [--mix=room|crowd] [--n=100] [--period=1.6] [--sec=12] [--out=目录] [--tag=a]
##   开关：--bs-fx-batch 强制合批，--bs-no-fx-batch 强制不合批，--pf182-baseline 整套旧画法
## stress：n 个人各隔 period 秒放一招，报脚本毫秒 / 建节点 / 绘制次数 / 最长帧。kind：每一招单独放 40 次。first：每一招冷启动第一次。shot：逐招定时截图。

const HeroFx := preload("res://scripts/hero_fx.gd")
const Nova := preload("res://scripts/nova_fx/nv.gd")
const Riyao := preload("res://scripts/heroes/kit_zhenyue.gd")
const GOLD := Riyao.GOLD
const BLUE := Color(0.45, 0.85, 1.0)

# 特效按 "player" 组里那个人的 center() 分自己 / 别人、近 / 远
class Me extends Node3D:
	func center() -> Vector3:
		return global_position


var _stage: Node3D
var _cam: Camera3D
var _made := 0
var _t0 := 0
var _script := 0
var _draw0 := 0
var _drawn := 0
var _rng := RandomNumberGenerator.new()
var _qi := 0


func _initialize() -> void:
	_run.call_deferred()


func _arg(k: String, or_else: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + k + "="):
			return a.get_slice("=", 1)
	return or_else


func _setup() -> void:
	var phone := _arg("pc", "") == ""
	Vfx.lite = phone
	Vfx.lights = not phone
	_stage = Node3D.new()
	_stage.name = "Stage"
	root.add_child(_stage)
	current_scene = _stage
	Vfx.root = _stage
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("6f93b8")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("9fb0c4")
	env.environment = e
	_stage.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, 30.0, 0.0)
	_stage.add_child(sun)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(300.0, 300.0)
	floor_mi.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color("5b6168")
	floor_mi.material_override = fm
	_stage.add_child(floor_mi)
	var me := Me.new()
	me.name = "Me"
	me.add_to_group("player")
	_stage.add_child(me)
	me.global_position = Vector3(0.0, 1.0, 0.0)
	_cam = Camera3D.new()
	_cam.far = 700.0
	_cam.fov = 70.0
	_stage.add_child(_cam)
	_cam.make_current()
	_cam.look_at_from_position(Vector3(0.0, 4.0, 8.0), Vector3(0.0, 1.5, -6.0))
	Engine.max_fps = 0
	node_added.connect(func(n: Node) -> void:
		_made += 1
		if _arg("names", "") != "" and n is GeometryInstance3D:
			_name_of.call_deferred(n))
	process_frame.connect(func() -> void: _t0 = Time.get_ticks_usec())
	RenderingServer.frame_pre_draw.connect(func() -> void:
		_draw0 = Time.get_ticks_usec()
		_script = _draw0 - _t0)
	RenderingServer.frame_post_draw.connect(func() -> void: _drawn = Time.get_ticks_usec() - _draw0)


func _draws() -> int:
	return int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))


# 房间里真能放出来的招，参数照 main.gd 的 _room_peer_sight。far = 落点离人几米
const ROOM := ["m1", "m1", "m1", "m1aw", "punch", "punch", "strike", "flurry", "clap", "boom", "sun", "qi", "qi", "qiaw", "qiend", "shield", "drop", "rift", "sea", "gate"]
const CROWD := ["impact", "fire", "bolt", "nova"]


func _room(what: String, c: Vector3, flat: Vector3, mine := false) -> void:
	var d := flat
	var go := func(kind: int, pos: Vector3, dir: Vector3, roll: float, col: Color) -> void:
		if mine:
			HeroFx.play(kind, pos, dir, roll, col)
		else:
			HeroFx.remote(kind, pos, dir, roll, col)
	match what:
		"m1":
			_qi += 1
			go.call(51, c, d, float(1 + _qi % 4 + 100 + 1000 * 22), BLUE)
		"m1aw":
			_qi += 1
			go.call(51, c, d, float(1 + _qi % 4 + 10 + 100 + 1000 * 22), BLUE)
		"punch":
			go.call(10, c + d * 1.5, d, 100.0, GOLD)
		"strike":
			go.call(13, c + d * 1.3, d, 0.0, GOLD)
		"flurry":
			go.call(14, c, d, 0.0, GOLD)
		"clap":
			go.call(16, c + d * 0.75 + Vector3.UP * 0.25, d, 0.2, GOLD)
		"boom":
			go.call(17, c, d, 16.0, GOLD)
		"sun":
			go.call(19, c, d * 14.0 - Vector3.UP * 0.95, 24.0, GOLD)
		"qi", "qiaw":
			_qi += 1
			var turn: float = [0.3, 2.75, -0.55, 3.6, 1.2, 2.1, -0.2, 3.3][_qi % 8]
			go.call(54, c + d * 1.6, d, roundf(turn * 100.0) + 1000.0 + (10000.0 if what == "qiaw" else 0.0) + (100000.0 if _qi % 4 == 0 else 0.0), BLUE)
		"qiend":
			go.call(55, c + d * 1.6, d, 0.0, BLUE)
		"shield":
			go.call(56, c - Vector3.UP * 0.95, Vector3.UP, 0.0, BLUE)
		"drop", "rift":
			var p := c + d * 12.0
			go.call(57, Vector3(p.x, 0.0, p.z), Vector3.UP, 1.0 if what == "rift" else 0.0, BLUE)
		"sea":
			go.call(53, c - Vector3.UP * 0.95, d, 72.0 + 16000.0, BLUE)
		"gate":
			go.call(58, c, d, 0.95, BLUE)
		"impact":
			Vfx.impact(c + d * 5.0, d, Color.from_hsv(_rng.randf(), 0.6, 1.0), 2, 1.4)
		"fire":
			Vfx.fire_explode(c + d * 5.0, d, true)
		"bolt":
			var tint := Color.from_hsv(_rng.randf(), 0.6, 1.0)
			Vfx.lightning(c + d * 5.0 + Vector3.UP * 14.0, c + d * 5.0, tint)
			Vfx.ribbon_burst(c, d, tint, 6, 12.0)
		"nova":
			if not Nova.ok():
				Nova.setup(_stage, Vfx.lite)
			Nova.explosion(c + d * 5.0, 4.0)


var _names := {}

# 新冒出来的面片用的哪个着色器（找「热过了还在现编」的是谁）
func _name_of(n: Variant) -> void:
	if not is_instance_valid(n):
		return
	var g := n as GeometryInstance3D
	var m: Material = g.material_override
	var mi := g as MeshInstance3D
	if m == null and mi != null and mi.mesh != null and mi.mesh.get_surface_count() > 0:
		m = mi.get_active_material(0)
	var sm := m as ShaderMaterial
	_names["%s:%s" % [g.get_class(), (sm.shader.resource_path.get_file() if sm.shader.resource_path != "" else "合批") if sm != null and sm.shader != null else (m.get_class() if m != null else "网格自带")]] = true


func _pct(a: PackedFloat32Array, k: float) -> float:
	var s := a.duplicate()
	s.sort()
	return s[clampi(int(float(s.size()) * k), 0, s.size() - 1)] if not s.is_empty() else 0.0


func _avg(a: PackedFloat32Array) -> float:
	var s := 0.0
	for v in a:
		s += v
	return s / maxf(float(a.size()), 1.0)


func _idle(n: int) -> void:
	for i in n:
		await process_frame


# 放之前把每一招都放一遍，着色器和贴图都到位，量的只是平时的花销
func _warm(list: Array) -> void:
	for k in 2:
		for w: String in list:
			_room(w, Vector3(0.0, 1.0, -8.0), Vector3.FORWARD)
			await _idle(12)
	await _idle(420)


# 屏上的面片都是谁画的：按着色器和优先级数
var _seen := {}

func _census(n: Node) -> void:
	# 飞剑群里各种状态的剑各有几柄
	var st: Variant = n.get("_st")
	if st is PackedByteArray:
		for v: int in (st as PackedByteArray):
			var sk := "飞剑 状态 %d" % v
			_seen[sk] = int(_seen.get(sk, 0)) + 1
	var g := n as GeometryInstance3D
	if g != null and g.is_visible_in_tree():
		var m := g.material_override as ShaderMaterial
		var key := g.get_class()
		if m != null and m.shader != null:
			key = "%s prio %d" % [m.shader.resource_path.get_file() if m.shader.resource_path != "" else "合批", m.render_priority]
		var up := n.get_parent()
		if g is CPUParticles3D or key.begins_with("vfx_sprite"):
			var ow: Script = up.get_script() if up != null else null
			key += " 在 " + (ow.resource_path.get_file() if ow != null else str(up.name) if up != null else "?")
			if g is CPUParticles3D:
				key += " %s 寿命 %.2f 球 %.1f 形 %d" % ["一次" if (g as CPUParticles3D).one_shot else "常开", (g as CPUParticles3D).lifetime, (g as CPUParticles3D).emission_sphere_radius, (g as CPUParticles3D).emission_shape]
			else:
				key += " mode %s" % m.get_shader_parameter("mode")
		_seen[key] = int(_seen.get(key, 0)) + 1
	for c: Node in n.get_children(true):
		_census(c)


func _stress() -> void:
	var list: Array = CROWD if _arg("mix", "room") == "crowd" else ROOM
	if _arg("cold", "") == "":
		await _warm(list)
	var n := int(_arg("n", "100"))
	var period := float(_arg("period", "1.6"))
	var secs := float(_arg("sec", "12"))
	_rng.seed = 20261225
	seed(20261225)
	var spot: Array[Vector3] = []
	var next := PackedFloat32Array()
	for i in n:
		var a := TAU * float(i) * 0.618
		var r := 6.0 + 50.0 * sqrt(float(i) / float(n))
		spot.append(Vector3(cos(a) * r, 0.95, sin(a) * r - 24.0))
		next.append(_rng.randf() * period)
	var script := PackedFloat32Array()
	var cast_ms := PackedFloat32Array()
	var draw_ms := PackedFloat32Array()
	var draws := PackedFloat32Array()
	var live := PackedFloat32Array()
	var frame := PackedFloat32Array()
	var casts := 0
	var made0 := _made
	var wall := Time.get_ticks_usec()
	for f in int(secs * 60.0):
		await process_frame
		var t := Time.get_ticks_usec()
		if f > 60:
			frame.append(float(t - wall) / 1000.0)
			script.append(float(_script) / 1000.0)
			draw_ms.append(float(_drawn) / 1000.0)
			draws.append(float(_draws()))
			live.append(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		elif f == 60:
			made0 = _made
			casts = 0
		wall = t
		for i in n:
			next[i] -= 1.0 / 60.0
			if next[i] <= 0.0:
				next[i] = period * _rng.randf_range(0.7, 1.3)
				var yaw := _rng.randf() * TAU
				_room(str(list[(i * 7 + casts) % list.size()]), spot[i], Vector3(sin(yaw), 0.0, cos(yaw)))
				casts += 1
		if f > 60:
			cast_ms.append(float(Time.get_ticks_usec() - t) / 1000.0)
		if f > 60 and f % 60 == 30 and _arg("census", "") != "":
			_census(root)
	var fb := load("res://scripts/nova_fx/fx_batch.gd") as GDScript
	print("STRESS 合批累计写 %d 格，减层 %d 次，挤掉没播完的 %d 格" % [int(fb.get("puts")), int(fb.get("leaned")), int(fb.get("lost"))])
	# 哪个池子不够大：逐池报满过几次
	if _arg("pools", "") != "":
		for nm: String in ["fx_blade", "fx_piece", "fx_ember"]:
			var ps: Variant = (load("res://scripts/nova_fx/%s.gd" % nm) as GDScript).get("_pools")
			for k: Variant in ((ps as Dictionary).keys() if ps is Dictionary else range((ps as Array).size())):
				if is_instance_valid(ps[k]):
					print("POOL %s %s 共 %d 格，挤掉 %d" % [nm, k, int(ps[k].get("cap")), int(ps[k].get("cut"))])
	for k: String in _seen:
		print("CENSUS %6.1f  %s" % [float(_seen[k]) / (secs - 1.0), k])
	print("STRESS %s n=%d 放 %d 次 | 脚本 均 %.2f p95 %.2f 最长 %.2f ms（其中开招 均 %.2f p95 %.2f 最长 %.2f）| 提交 均 %.2f p95 %.2f ms | 绘制 均 %.0f p95 %.0f 最多 %.0f | 建节点 %.0f 个/秒 | 场上节点 均 %.0f | 整帧 p95 %.2f p99 %.2f 最长 %.2f ms | %s" % [
			_arg("mix", "room"), n, casts, _avg(script), _pct(script, 0.95), _pct(script, 1.0), _avg(cast_ms), _pct(cast_ms, 0.95), _pct(cast_ms, 1.0),
			_avg(draw_ms), _pct(draw_ms, 0.95), _avg(draws), _pct(draws, 0.95), _pct(draws, 1.0), float(_made - made0) / (secs - 1.0), _avg(live),
			_pct(frame, 0.95), _pct(frame, 0.99), _pct(frame, 1.0), " ".join(OS.get_cmdline_user_args())])


# 每一招单独：近处放 40 次，隔 6 帧一次。报一次放招的主线程微秒、建几个节点、同屏绘制次数、放完以后每帧推着走的脚本微秒
func _kind() -> void:
	var list: Array = []
	for w: String in ROOM + CROWD:
		if not list.has(w):
			list.append(w)
	if _arg("list", "") != "":
		list = Array(_arg("list", "").split(","))
	await _warm(list)
	for w: String in list:
		var us := PackedFloat32Array()
		var made := 0
		var draws := PackedFloat32Array()
		var run := PackedFloat32Array()
		for i in 40:
			var a := TAU * float(i) * 0.618
			var c := Vector3(cos(a) * 14.0, 0.95, sin(a) * 14.0 - 22.0)
			await process_frame
			var m0 := _made
			var t := Time.get_ticks_usec()
			_room(w, c, Vector3.FORWARD.rotated(Vector3.UP, a))
			us.append(float(Time.get_ticks_usec() - t))
			for k in 5:
				await process_frame
				draws.append(float(_draws()))
				run.append(float(_script))
			made += _made - m0
		print("KIND %-7s 放一次 均 %5.0f 中 %5.0f 最长 %6.0f us | 建节点 %4.1f 个 | 绘制 均 %4.0f 最多 %4.0f | 每帧脚本 均 %5.0f 最长 %6.0f us" % [w, _avg(us), _pct(us, 0.5), _pct(us, 1.0),
				float(made) / 40.0, _avg(draws), _pct(draws, 1.0), _avg(run), _pct(run, 1.0)])
		await _idle(420)


# 冷启动第一次：没预热直接放。整帧里包着现场编着色器的停顿
# --prewarm=1：先照 warmup.gd 进图时的做法热一遍（两套武器的样本 + 通用特效 + 合批的池子），再量「热过以后第一次放」
func _prewarm() -> void:
	var at := Vector3(0.0, 1.5, 0.0)
	var holder := Node3D.new()
	_stage.add_child(holder)
	var t0 := Time.get_ticks_msec()
	HeroFx.warm(holder, at, Vector3.RIGHT, {"res://scripts/heroes/kit_zhenyue.gd": true, "res://scripts/heroes/kit_canghong3.gd": true})
	await _idle(3)
	var t1 := Time.get_ticks_msec()
	for tier in 3:
		Vfx.impact(at, Vector3.FORWARD, BLUE, tier)
	Vfx.fire_explode(at, Vector3.FORWARD, true)
	Vfx.lightning(at + Vector3.UP * 3.0, at, BLUE)
	Vfx.ribbon_burst(at, Vector3.FORWARD, BLUE, 6, 8.0)
	Vfx.space_ring(at, 1.0, BLUE)
	Vfx.debris(at, Vector3.FORWARD, [Color(0.42, 0.43, 0.47)], 6)      # 拍掌第一次会带出碎石尘土，进图时也热过（warmup.gd 特效第二批）
	Vfx.dust(at, 6)
	await _idle(3)
	var t2 := Time.get_ticks_msec()
	if bool((load("res://scripts/nova_fx/fx_batch.gd") as GDScript).call("on")) and _arg("nopool", "") == "":
		Nova.setup(_stage, true)
		Nova.explosion(at, 0.6)
		await _idle(3)
		for pools: String in ["fx_blade", "fx_ember", "fx_piece"]:
			(load("res://scripts/nova_fx/%s.gd" % pools) as GDScript).call("warm", at)
			await _idle(3)
	print("FIRST 预热：武器样本 %d ms，通用 %d ms，池子 %d ms" % [t1 - t0, t2 - t1, Time.get_ticks_msec() - t2])
	holder.queue_free()
	await _idle(300)


func _first() -> void:
	await _idle(60)
	if _arg("prewarm", "") != "":
		await _prewarm()
	var list: Array = CROWD + ["punch", "strike", "flurry", "clap", "boom", "sun", "m1", "m1aw", "qi", "qiaw", "qiend", "shield", "drop", "rift", "sea", "gate"]
	for w: String in list:
		var worst := 0.0
		var most := 0.0
		var m0 := _made
		var t := Time.get_ticks_usec()
		_room(w, Vector3(0.0, 0.95, -8.0), Vector3.FORWARD)
		var cast := float(Time.get_ticks_usec() - t) / 1000.0
		for k in 60:
			await process_frame
			var now := Time.get_ticks_usec()
			worst = maxf(worst, float(now - t) / 1000.0)
			most = maxf(most, float(_script) / 1000.0)
			t = now
		print("FIRST %-7s 开招 %.1f ms，一秒里最长一帧 %.1f ms（脚本最长 %.1f），建节点 %d 个" % [w, cast, worst, most, _made - m0])
		if _arg("names", "") != "":
			print("FIRST   用到：", ", ".join(PackedStringArray(_names.keys())))
			print("FIRST   片子的池：", (load("res://scripts/nova_fx/fx_piece.gd") as GDScript).get("_pools").keys())
			_names.clear()
		await _idle(60)


func _shot() -> void:
	var out := _arg("out", "user://")
	var tag := _arg("tag", "a")
	var list := Array(_arg("list", "impact,fire,bolt,nova,punch,m1,m1aw,qi,qiend,strike,clap,boom,drop,rift,gate").split(","))
	if _arg("cold", "") == "":
		await _warm(list)
	for w: String in list:
		_qi = 1
		seed(7)
		_rng.seed = 7
		var c := Vector3(-1.0, 0.95, -4.0)
		if w in ["drop", "rift", "boom"]:
			c = Vector3(-6.0, 0.95, -6.0)
		var d := Vector3(0.8, 0.0, -0.6) if w in ["qi", "qiaw", "gate", "strike", "punch"] else Vector3(1.0, 0.0, -0.25).normalized()
		_room(w, c, d, true)
		var at := 0
		for fs: String in _arg("frames", "4,9,16,28,44").split(","):
			var f := int(fs)
			while at < f:
				await process_frame
				at += 1
			await RenderingServer.frame_post_draw
			at += 1
			root.get_texture().get_image().save_jpg("%s/%s_%02d_%s.jpg" % [out, w, f, tag], 0.9)
		await _idle(260)
	print("SHOT 完成")


func _run() -> void:
	_setup()
	await _idle(10)
	print("合批 ", (load("res://scripts/nova_fx/fx_batch.gd") as GDScript).call("on"), " 渲染 ", RenderingServer.get_current_rendering_method(), " ", RenderingServer.get_video_adapter_name())
	match _arg("mode", "stress"):
		"kind":
			await _kind()
		"first":
			await _first()
		"shot":
			await _shot()
		_:
			await _stress()
	quit()
