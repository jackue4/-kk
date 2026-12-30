extends RefCounted
## NET-01 手机上的实战对比：同一个营地、同一套动作，先自己打一段（solo），等电脑那边的人到身边再打一段（duo）。
## map_route.gd 的 `--mr-net01=<每段秒数>` 调用；再加 `--mr-net01-alone` 只打自己那段、三把武器轮换，抓着色器清单用。`--mr-net01-boss` 打完再去等世界首领，预警和开打各量一次。只按键、只走正常入口，怪和奖励照常规走。


class Fighter extends Node:
	var m: Node
	var pl: Node3D
	var mgr: Object
	var region := 1
	var t := 0.0
	var nx := 0.0
	var ns := 1.5
	var more := 6.0
	var sk := 0
	var most := 0
	var dir: Object      # 世界首领的导演：给了就只打它
	var swap := false      # 三把武器轮着来（抓着色器清单用）
	var _w := 0

	func _process(dt: float) -> void:
		t += dt
		if swap and int(t / 9.0) != _w:
			_w = int(t / 9.0)
			pl.call("set_weapon", ["sword", "fist", "fajue"][_w % 3], false, true)
			ns = t + 0.8
		var near: Node3D = null
		var cnt := 0
		for mb: Variant in (mgr.get("_mobs") as Array):
			if is_instance_valid(mb) and float((mb as Object).get("hp")) > 0.0:
				var q := (mb as Node3D).global_position
				if q.distance_to(pl.global_position) < 30.0:
					cnt += 1
					if near == null or q.distance_squared_to(pl.global_position) < near.global_position.distance_squared_to(pl.global_position):
						near = mb
		most = maxi(most, cnt)
		if dir != null:
			var bv: Variant = dir.get("boss")
			near = bv if is_instance_valid(bv) and float((bv as Object).get("hp")) > 0.0 else null
			more = t + 9.0
		if near != null:
			var d := near.global_position - pl.global_position
			var rig: Node = m.get("cam")
			rig.set("yaw", lerp_angle(float(rig.get("yaw")), atan2(-d.x, -d.z), 0.1))
			if Vector2(d.x, d.z).length() > (4.0 if dir == null else 9.0):
				Input.action_press("move_forward")
			else:
				Input.action_release("move_forward")
		if t > more and cnt < 4:
			more = t + 6.0
			mgr.call("spawn_guards", pl.global_position, region, 6, false, true)
		if t > nx:
			nx = t + 0.32
			if swap and _w % 3 == 2:      # 法诀走按键那条路
				for down: bool in [true, false]:
					var e := InputEventKey.new()
					e.keycode = KEY_J
					e.physical_keycode = KEY_J
					e.pressed = down
					Input.parse_input_event(e)
			else:
				(pl.get("melee") as Object).call("press_attack")
		var kit: Variant = pl.get("kit")
		if t > ns and is_instance_valid(kit):
			ns = t + 1.6
			var cds: Variant = (kit as Object).get("cds")
			if cds is Array:
				(cds as Array).fill(0.0)
			var kk := sk % 4
			(kit as Node).call("press", kk)
			get_tree().create_timer(0.25).timeout.connect(func() -> void:
				if is_instance_valid(kit):
					(kit as Node).call("release", kk))
			sk += 1

	func _exit_tree() -> void:
		Input.action_release("move_forward")


static func _peer(m: Node) -> Node3D:
	var net: Variant = m.get("net")
	if not is_instance_valid(net):
		return null
	for r: Variant in ((net as Object).get("remotes") as Dictionary).values():
		if is_instance_valid(r):
			return r
	return null


static func run(route: Node, m: Node, lv: Node, tree: SceneTree, secs: float) -> void:
	var pl: Node3D = m.get("player")
	var glue: Object = lv.get("_raid_glue")
	var mgr: Object = glue.get("raid") if glue != null else null
	if mgr == null:
		route.call("_emit", "city.net01", {"error": "没有搜打撤管理器"})
		return
	var home: Vector3 = lv.call("spawn_point")
	var best := Vector3.INF
	for c: Dictionary in ((mgr.get("geo") as Object).call("camp_points") as Array):
		var p: Vector3 = c["pos"]
		if p.distance_to(home) < best.distance_to(home) and p.distance_to(home) > 60.0:
			best = p
	pl.global_position = best + Vector3.UP * 0.3
	pl.set("velocity", Vector3.ZERO)
	pl.call("set_weapon", "sword", false, true)
	await route.call("_wait", 3.0)
	var alone := OS.get_cmdline_user_args().has("--mr-net01-alone")
	for part: String in ["solo", "duo"]:
		if part == "duo" and alone:
			break
		if part == "duo":
			route.call("_emit", "city.net01.want_peer", {})
			var end := Time.get_ticks_msec() + 120000
			while Time.get_ticks_msec() < end:
				var r := _peer(m)
				if r != null and r.global_position.distance_to(pl.global_position) < 25.0:
					break
				await tree.process_frame
			await route.call("_wait", 4.0)
		(pl.get("melee") as Object).set("hp", float((pl.get("melee") as Object).get("hp_max")) if (pl.get("melee") as Object).get("hp_max") != null else 100.0)
		var f := Fighter.new()
		f.m = m
		f.pl = pl
		f.mgr = mgr
		f.swap = alone
		f.region = int((mgr.get("geo") as Object).call("region_of", best))
		tree.root.add_child(f)
		mgr.call("spawn_guards", pl.global_position, f.region, 8, true, true)
		var d: Dictionary = await route.call("_sample", secs)
		var o := _peer(m)
		d["mobs"] = f.most
		d["casts"] = f.sk
		d["peer_m"] = snappedf(o.global_position.distance_to(pl.global_position), 0.1) if o != null else -1.0
		route.call("_emit", "city.net01." + part, d)
		await route.call("_shot", "city_net01_" + part)
		if OS.get_cmdline_user_args().has("--mr-cpu"):      # 同一场架再打 10 秒，按脚本文件拆开每帧耗时
			mgr.call("spawn_guards", pl.global_position, f.region, 6, false, true)
			route.call("_emit", "city.net01.%s.cpu" % part, await (load("res://_tasks/sim_test/pf182_cpu.gd") as GDScript).call("run", tree, 10.0))
		f.free()
		await route.call("_wait", 3.0)
	if OS.get_cmdline_user_args().has("--mr-net01-boss"):
		await _boss(route, m, lv, tree, secs, mgr)


static func _boss(route: Node, m: Node, lv: Node, tree: SceneTree, secs: float, mgr: Object) -> void:
	var pl: Node3D = m.get("player")
	var dir: Object = lv.get_node("CityBoss")
	var c: Vector3 = dir.get("center")
	pl.global_position = Vector3(c.x + 9.0, float(lv.call("floor_at", c.x + 9.0, c.z + 26.0, c.y + 4.0)) + 0.3, c.z + 26.0)
	pl.set("velocity", Vector3.ZERO)
	pl.call("set_weapon", "sword", false, true)
	var ev: Object = dir.get("event")
	var end := Time.get_ticks_msec() + 300000
	while Time.get_ticks_msec() < end and int(ev.get("phase")) == 0 and int(dir.get("state")) == 0:
		await route.call("_wait", 0.5)
	if int(ev.get("phase")) == 1:
		var w: Dictionary = await route.call("_sample", minf(float(ev.call("left")) - 2.0, 45.0))
		route.call("_emit", "city.net01.warn", w)
		await route.call("_shot", "city_net01_warn")
	# 站着等会被路过的怪打死，复活点离战场太远，首领就不来。等的时候补血，被带走了就放回去
	var spot := pl.global_position
	var said := -100000
	while Time.get_ticks_msec() < end and not (is_instance_valid(dir.get("boss")) and int(dir.get("state")) > 0):
		var me: Object = pl.get("melee")
		if me.get("hp_max") != null and float(me.get("hp")) > 0.0:
			me.set("hp", float(me.get("hp_max")))
		var off := Vector2(pl.global_position.x - spot.x, pl.global_position.z - spot.z).length()
		if off > 40.0:
			pl.global_position = spot
			pl.set("velocity", Vector3.ZERO)
		if Time.get_ticks_msec() - said > 20000:
			said = Time.get_ticks_msec()
			print("[net01] 等首领：活动 %d 剩 %.0f 秒 · 导演 %d · 气血 %.0f · 离场中 %.0f 米" % [int(ev.get("phase")), float(ev.call("left")), int(dir.get("state")), float(me.get("hp")), off])
		await route.call("_wait", 0.25)
	var f := Fighter.new()
	f.m = m
	f.pl = pl
	f.mgr = mgr
	f.dir = dir
	f.set_meta("boss", true)
	tree.root.add_child(f)
	for i in 2:      # 开场连演出一段，打起来以后一段
		if not is_instance_valid(dir.get("boss")):
			break
		var melee: Object = pl.get("melee")
		if melee.get("hp_max") != null:
			melee.set("hp", float(melee.get("hp_max")))
		var d: Dictionary = await route.call("_sample", secs)
		var bv: Variant = dir.get("boss")
		var o := _peer(m)
		d["boss_hp"] = snappedf(float((bv as Object).get("hp")) / maxf(float((bv as Object).get("max_hp")), 1.0), 0.001) if is_instance_valid(bv) else -1.0
		d["casts"] = f.sk
		d["peer_m"] = snappedf(o.global_position.distance_to(pl.global_position), 0.1) if o != null else -1.0
		route.call("_emit", "city.net01.boss%d" % i, d)
		await route.call("_shot", "city_net01_boss%d" % i)
	f.free()
	await route.call("_wait", 3.0)
