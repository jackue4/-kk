extends RefCounted
## PF-184 Windows 原生客户端的战斗场面，由 map_route.gd 的 `--mr-pf184fight[=self,boss,all]` 在涩谷里调用（缺省全部）。单机。
##   self  主角把每把武器的四招各放两遍，再觉醒。第 1 遍是开机后头一次，专查首次放招的卡顿
##   boss  涩谷首领真开打：登场演出、单人对打、百人在场、百人放技能
##   all   首领 + 百人放技能 + 首领级连环大破坏，三样叠在一起
##   far   带着主角往四个方向一直飞到地图边再飞回来，查远处现建、现读的卡顿。--pf184-far=2400 飞多远，--pf184-speed=160 每秒多少米
## 人群和拆楼用 pf182_room.gd 的同一套，前后可比。主角每帧补满血，免得倒下把首领送走；只在测试存档里跑。
## 参数：--pf184-n=100 人数，--pf184-secs=10 每段秒数；--pf184-cpu 每段量完再按节点拆 4 秒脚本耗时（另出一行，不混进帧时）

const Room := preload("res://_tasks/sim_test/pf182_room.gd")
const Ui := preload("res://_tasks/perf/pf184_ui.gd")
const Mats := preload("res://_tasks/perf/pf184_mats.gd")
const PARTS: Array[String] = ["self", "boss", "all", "every", "ghost", "far"]


static func run(route: Node, m: Node, lv: Node, tree: SceneTree) -> void:
	var want: Array[String] = Ui._list("--mr-pf184fight", PARTS)
	var secs := Room._num("--pf184-secs=", 10.0)
	var n := int(Room._num("--pf184-n=", 100.0))
	var rec := Ui.Rec.new()
	tree.root.add_child(rec)
	RenderingServer.viewport_set_measure_render_time(tree.root.get_viewport_rid(), true)
	var mats := Mats.attach(tree)
	(load("res://_tasks/perf/pf184_pipe.gd") as GDScript).call("attach", tree)
	var keep := Keep.new()
	keep.p = m.get("player")
	tree.root.add_child(keep)
	if want.has("look"):
		await (load("res://_tasks/perf/pf184_look2.gd") as GDScript).call("run", route, m, lv, tree)
	if want.has("ghost"):
		await _ghost(route, m, lv, tree)
	if want.has("far"):
		await _far(route, m, lv, tree, rec)
	if want.has("every"):
		await _every(route, m, tree, rec)
	if want.has("self"):
		await _self(route, m, tree, rec)
	if want.has("boss") or want.has("all"):
		await _boss(route, m, lv, tree, rec, want, secs, n)
	keep.free()
	if mats != null:
		mats.call("dump")
		mats.queue_free()
	rec.queue_free()


## 飞到地图边：人和镜头一起走，跟着人刷的东西（楼群、草、怪、搜索点）都会动
class Tow extends Node:
	var p: Node3D
	var from := Vector3.ZERO
	var dir := Vector3.ZERO
	var far := 2400.0
	var speed := 160.0
	var gone := 0.0

	func _physics_process(dt: float) -> void:
		gone += speed * dt
		var d := gone if gone < far else 2.0 * far - gone
		p.global_position = from + dir * maxf(d, 0.0)
		p.set("velocity", Vector3.ZERO)


static func _far(route: Node, m: Node, lv: Node, tree: SceneTree, rec: Ui.Rec) -> void:
	var p: Node3D = m.get("player")
	var home := p.global_position
	print("PF184FAR 世界一圈 %s 米" % str(lv.call("period")))
	for leg: Array in [["东", Vector3.RIGHT], ["北", Vector3.FORWARD], ["西", Vector3.LEFT], ["南", Vector3.BACK]]:
		var tow := Tow.new()
		tow.p = p
		tow.from = home + Vector3.UP * 70.0
		tow.dir = leg[1]
		tow.far = Room._num("--pf184-far=", 2400.0)
		tow.speed = Room._num("--pf184-speed=", 160.0)
		rec.start("起步")
		tree.root.add_child(tow)
		await Ui._wait(tree, 1.0)
		while tow.gone < 2.0 * tow.far:
			rec.stage = "%s%d" % [leg[0], int(tow.gone / 400.0) * 400]
			await tree.process_frame
		_done(route, rec, "far." + str(leg[0]), {"at": str(p.global_position.round())})
		tow.free()
		p.global_position = home
		await Ui._wait(tree, 1.0)


## 主角一直有血、招随时能放
class Keep extends Node:
	var p: Node
	var charge := false

	func _process(_dt: float) -> void:
		if not is_instance_valid(p):
			return
		var mel: Object = p.get("melee")
		mel.set("hp", 100.0)      # player_melee.gd 的 HP_MAX
		var kit: Variant = p.get("kit")
		if charge and is_instance_valid(kit):
			for key: String in ["cds", "cds_aw"]:
				var a: Variant = (kit as Object).get(key)
				if a is Array:
					(a as Array).fill(0.0)


## 把全部传承 / 英雄 / 法诀的画面号挨个在主角跟前放一遍（别人放招走的就是这个口）。配 --pf184-mats 普查材质，不带就是查头一次放招的卡顿
static func _every(route: Node, m: Node, tree: SceneTree, rec: Ui.Rec) -> void:
	var fx: GDScript = load("res://scripts/hero_fx.gd")
	var p := m.get("player") as Node3D
	var kinds: Array[int] = []
	for k: Array in fx.call("_all_kits"):
		for i in range(int(k[0]), int(k[1]) + 1):
			kinds.append(i)
	rec.start("every")
	var worst: Array = []
	for kind in kinds:
		var dir := -p.global_basis.z
		rec.stage = "画面 %d" % kind
		var t0 := Time.get_ticks_usec()
		fx.call("play", kind, p.global_position + dir * 9.0 + Vector3.UP * 1.2, dir, 0.0, Color(0.5, 0.8, 1.0))
		worst.append([float(Time.get_ticks_usec() - t0) * 0.001, kind])
		for _i in 3:
			await tree.process_frame
	worst.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	_done(route, rec, "fight.every", {"kinds": kinds.size(), "slow": worst.slice(0, 40)})


## 花影 / 雾影的身体拷贝：同一瞬间照抄骨架（左）和现烘网格（右）各一份，排成一排截图比，顺便记各花多久
static func _ghost(route: Node, m: Node, lv: Node, tree: SceneTree) -> void:
	var fd: GDScript = load("res://scripts/inherit/feihua_dunying/fd_fx.gd")
	var bd: GDScript = load("res://scripts/inherit/baiyou_dunxing/bd_fx.gd")
	var p := m.get("player") as Node3D
	var src := p.get("hero") as Node3D
	(p.get("melee") as Object).call("press_attack")
	await Ui._wait(tree, 0.12)
	var side := p.global_basis.x.normalized()
	var ms := {}
	var i := 0
	for bake: bool in [false, true]:
		Vfx.ghost_skin = not bake
		for who: String in ["fd", "bd", "bd_mist"]:
			var t0 := Time.get_ticks_usec()
			var g: Node3D
			if who == "fd":
				g = fd.call("mesh_copy", src, fd.call("shade_mat", false, 0))
			else:
				g = (bd.call("ghost_copy", src, false, who == "bd", who == "bd") as Array)[0]
			ms[who + ("_bake" if bake else "")] = snappedf(float(Time.get_ticks_usec() - t0) * 0.001, 0.01)
			g.global_position += side * (1.4 * float(i) - 3.5) - p.global_basis.z * 3.0
			i += 1
	Vfx.ghost_skin = true
	var eye := Camera3D.new()
	lv.add_child(eye)
	eye.fov = 50.0
	eye.global_position = p.global_position - p.global_basis.z * 10.0 + Vector3.UP * 1.6
	eye.look_at(p.global_position - p.global_basis.z * 3.0 + Vector3.UP * 0.9)
	eye.make_current()
	await Ui._wait(tree, 0.5)
	route.call("_emit", "fight.ghost", ms)
	await route.call("_shot", "pf184_ghost")
	eye.queue_free()
	(m.get("cam").get("cam") as Camera3D).make_current()


static func _done(route: Node, rec: Ui.Rec, seg: String, extra := {}) -> void:
	rec.stop()
	var d := Ui._report(rec.rows)
	d["why"] = rec.why
	d.merge(extra)
	route.call("_emit", seg, d)


static func _self(route: Node, m: Node, tree: SceneTree, rec: Ui.Rec) -> void:
	var p: Node = m.get("player")
	for w: String in ["fist", "sword", "fajue"]:
		for turn: int in [1, 2]:
			rec.start("换武器")
			var ok := bool(p.call("set_weapon", w, false, true))
			await Ui._wait(tree, 0.8)
			var kit: Variant = p.get("kit")
			if w == "fajue":
				for i: int in 4:
					rec.stage = "法诀%d" % (i + 1)
					p.call("fajue_attack")
					await Ui._wait(tree, 1.2)
			elif is_instance_valid(kit):
				rec.stage = "普攻"
				for i: int in 5:
					(p.get("melee") as Object).call("press_attack")
					await Ui._wait(tree, 0.35)
				for i: int in 4:
					rec.stage = "技能%d" % (i + 1)
					var cds: Variant = (kit as Object).get("cds")
					if cds is Array:
						(cds as Array).fill(0.0)
					(kit as Node).call("press", i)
					await Ui._wait(tree, 1.6)
					(kit as Node).call("release", i)
					await Ui._wait(tree, 2.4)
			_done(route, rec, "self.%s%d" % [w, turn], {"ok": ok})
			await Ui._wait(tree, 1.0)
	p.call("set_weapon", "fist", true, true)
	await Ui._wait(tree, 1.0)
	for turn: int in [1, 2]:
		var air: Object = p.get("air")
		rec.start("觉醒")
		air.set("awaken", 100.0)
		var ok := bool(air.call("press_awaken"))
		await Ui._wait(tree, 4.0)
		var kit: Variant = p.get("kit")
		if is_instance_valid(kit):
			for i: int in 4:
				rec.stage = "觉醒技%d" % (i + 1)
				var cds: Variant = (kit as Object).get("cds_aw")
				if cds is Array:
					(cds as Array).fill(0.0)
				(kit as Node).call("press", i)
				await Ui._wait(tree, 1.6)
				(kit as Node).call("release", i)
				await Ui._wait(tree, 2.4)
		_done(route, rec, "self.awaken%d" % turn, {"ok": ok})
		air.call("end_awaken")
		await Ui._wait(tree, 3.0)


static func _boss(route: Node, m: Node, lv: Node, tree: SceneTree, rec: Ui.Rec, want: Array[String], secs: float, n: int) -> void:
	var dir := lv.get_node_or_null("CityBoss")
	if dir == null:
		route.call("_emit", "fight.error", {"reason": "没有首领导演"})
		return
	rec.start("登场")
	dir.call("start")
	var limit := Time.get_ticks_msec() + 20000
	while int(dir.get("state")) == 1 and Time.get_ticks_msec() < limit:
		await tree.process_frame
	_done(route, rec, "fight.intro")
	if want.has("boss"):
		rec.start("单人对打")
		await Ui._wait(tree, secs * 1.5)
		_done(route, rec, "fight.solo", _probe(route))
		await _cpu(route, tree, m, lv, "fight.solo")
		await route.call("_shot", "pf184_fight_solo")
	await Room.warm_far(lv)
	var eye := Room._camera(m, lv)
	var crowd := Room.Crowd.new()
	var follow := func() -> void:
		var giant: Variant = dir.get("boss")
		if not is_instance_valid(giant) or not is_instance_valid(crowd) or not is_instance_valid(eye):
			return
		var foot := (giant as Node3D).global_position
		var away: Vector3 = lv.call("spawn_point") - foot
		away.y = 0.0
		away = away.normalized() if away.length() > 1.0 else Vector3.BACK
		crowd.center = foot + away * 24.0
		eye.global_position = crowd.center + away * 26.0 + Vector3.UP * 9.0
		eye.look_at(foot + Vector3.UP * 14.0, Vector3.UP)
	lv.add_child(crowd)
	follow.call()
	tree.process_frame.connect(follow)
	for i in n:
		crowd.add_one(i)
		await tree.process_frame
	await Ui._wait(tree, 1.0)
	if want.has("boss"):
		for period: float in [0.0, 1.6]:
			crowd.period = period
			rec.start("百人放技能" if period > 0.0 else "百人在场")
			await Ui._wait(tree, secs)
			_done(route, rec, "fight.cast" if period > 0.0 else "fight.crowd", _probe(route).merged({"casts": crowd.casts, "kinds": crowd.kinds(), "boss": is_instance_valid(dir.get("boss"))}))
			await _cpu(route, tree, m, lv, "fight.cast" if period > 0.0 else "fight.crowd")
			await route.call("_shot", "pf184_fight_cast" if period > 0.0 else "pf184_fight_crowd")
	if want.has("all"):
		crowd.period = 1.6
		var dk: Variant = lv.get("dk")
		if is_instance_valid(dk):
			var blast := Room.Blast.new()
			blast.mega = true
			blast.solo = lv
			blast.setup(dk as Node, crowd.center, n)
			lv.add_child(blast)
			(dk as Node).call("reset_stats")
			for i in 2:
				await tree.process_frame
			rec.start("全都叠上")
			await Ui._wait(tree, secs * 1.5)
			_done(route, rec, "fight.all", _probe(route).merged({"casts": crowd.casts, "kinds": crowd.kinds(), "hits": blast.hits, "falls": blast.falls, "dk": _dk_stats(dk as Node), "boss": is_instance_valid(dir.get("boss"))}))
			await route.call("_shot", "pf184_fight_all")
			blast.free()
		else:
			route.call("_emit", "fight.error", {"reason": "破坏系统没接上"})
	tree.process_frame.disconnect(follow)
	crowd.free()
	eye.queue_free()
	(m.get("cam").get("cam") as Camera3D).make_current()
	dir.call("_retreat", "test")
	await Ui._wait(tree, 1.0)


static func _cpu(route: Node, tree: SceneTree, m: Node, lv: Node, seg: String) -> void:
	if OS.get_cmdline_user_args().has("--pf184-cpu"):
		route.call("_emit", seg + ".cpu", await (load("res://_tasks/sim_test/pf182_cpu.gd") as GDScript).call("run", tree, 4.0))
	if OS.get_cmdline_user_args().has("--mr-pf184readers"):
		route.call("_emit", seg + ".readers", {"rows": (load("res://_tasks/perf/pf184_tris.gd") as GDScript).call("readers", tree)})
	if OS.get_cmdline_user_args().has("--pf184-tris"):
		route.call("_emit", seg + ".tris", (load("res://_tasks/perf/pf184_tris.gd") as GDScript).call("run", tree))
	if OS.get_cmdline_user_args().has("--pf184-passes"):
		route.call("_emit", seg + ".passes", await (load("res://_tasks/perf/pf184_tris.gd") as GDScript).call("passes", tree))
	if OS.get_cmdline_user_args().has("--pf184-inner"):
		route.call("_emit", seg + ".inner", await (load("res://_tasks/perf/pf184_inner.gd") as GDScript).call("run", tree, lv, m))


# 这一段末尾的绘制量，和帧时一起看
static func _probe(route: Node) -> Dictionary:
	var rid := route.get_viewport().get_viewport_rid()
	var split: Array = []
	for kind: int in [RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW]:
		split.append([RenderingServer.viewport_get_render_info(rid, kind, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
				RenderingServer.viewport_get_render_info(rid, kind, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)])
	return {"draw_split": split, "scale3d": snappedf(route.get_viewport().scaling_3d_scale, 0.01)}


static func _dk_stats(dk: Node) -> Dictionary:
	var out := {}
	var st: Dictionary = dk.get("stats")
	for k: String in ["blasts", "meshed", "collapses", "sync_max_us", "sched_max_us", "flush_max_us", "fall_max_us", "colf_max_us", "all_us", "all_max_us", "frames"]:
		out[k] = st.get(k, 0)
	out["backlog"] = dk.call("backlog")
	return out
