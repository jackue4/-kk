extends RefCounted
## PF-182 涩谷优化前后共用的压力场景，由 map_route.gd 的 `--mr-pf182[=ui,fly,crowd,cast,blast]` 调用，缺省全跑。
## 全部只在本机表现层进行，不向房间发送任何战损、技能或位置。跑完就结束本轮，不和常规机位混算。
##   ui     手机、背包、法诀页各打开两次，分开记首次和再次打开后 1.5 秒内的帧间隔
##   fly    独立镜头贴着楼顶按 120、240 米每秒绕城飞，查高速移动时的可见切换和补建卡顿
##   boss   等涩谷 Boss 开打后原地看它打（不在缺省里，本机服要带 --boss-roll=0）。它之后的几段会和 Boss 战叠在一起
##   crowd  镜头前 100 个真实木偶走动，不放技能
##   cast   同一群人每人约 1.6 秒放一次技能特效
##   blast  100 个虚拟玩家各约 1.8 秒炸一次楼，另每 2.5 秒塌一栋，走联机同一套破坏入口
## 参数：--pf182-n=100 人数，--pf182-secs=8 每段秒数

const PARTS: Array[String] = ["ui", "fly", "crowd", "cast", "blast"]
const SEED := 20261222


static func _num(prefix: String, dflt: float) -> float:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return float(a.trim_prefix(prefix))
	return dflt


# 加了 --mr-cpu 就在这一段后面再测几秒，按脚本文件拆开耗时。接管逐个调用会改变节奏，所以不和正式读数混在一段。
static func _split(route: Node, tree: SceneTree, seg: String, secs: float) -> void:
	if OS.get_cmdline_user_args().has("--mr-cpu"):
		route.call("_emit", seg + ".cpu", await (load("res://_tasks/sim_test/pf182_cpu.gd") as GDScript).call("run", tree, secs))


static func run(route: Node, m: Node, lv: Node, tree: SceneTree) -> Dictionary:
	var want: Array[String] = PARTS.duplicate()
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--mr-pf182="):
			want.assign(Array(a.trim_prefix("--mr-pf182=").split(",", false)))
	var secs := _num("--pf182-secs=", 8.0)
	var n := int(_num("--pf182-n=", 100.0))
	var done: Array[String] = []
	var errors: Array[String] = []
	var guard := Guard.new()
	guard.process_mode = Node.PROCESS_MODE_ALWAYS
	tree.root.add_child(guard)
	var sp: Vector3 = lv.call("spawn_point")
	var yaw: float = lv.call("spawn_yaw")
	if want.has("ui"):
		await _ui(route, m, tree)
		done.append("ui")
	if want.has("boss"):
		var until := Time.get_ticks_msec() + 150000
		while Time.get_ticks_msec() < until and not (is_instance_valid(lv.get("_giant_view")) and (lv.get("_giant_view") as Node3D).visible):
			await tree.process_frame
		if is_instance_valid(lv.get("_giant_view")):
			await route.call("_wait", 9.0)      # 过了登场演出
			route.call("_emit", "city.pf182.boss", await route.call("_sample", secs * 2.0))
			await route.call("_shot", "city_pf182_boss")
			await _split(route, tree, "city.pf182.boss", 6.0)
			done.append("boss")
		else:
			errors.append("Boss 没来")
	# siege：Boss 战里再站满人、人人放招。上面的 boss 那段只有自己一个人，不能当成百人读数
	if want.has("siege"):
		await _siege(route, m, lv, tree, secs, n, done, errors)
	var eye := _camera(m, lv)
	if want.has("fly"):
		for speed: float in [120.0, 240.0]:
			var flight := Flight.new()
			flight.eye = eye
			flight.speed = speed
			flight.height = sp.y + 60.0
			lv.add_child(flight)
			for i in 2:
				await tree.process_frame      # 换机位那一帧不算
			var d: Dictionary = await route.call("_sample", secs)
			d["speed"] = speed
			d["travel_m"] = snappedf(flight.travel, 1.0)
			route.call("_emit", "city.pf182.fly%d" % int(speed), d)
			flight.free()
		done.append("fly")
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var center := sp + forward * 26.0
	eye.global_position = sp - forward * 6.0 + Vector3.UP * 13.0
	eye.look_at(center, Vector3.UP)
	if want.has("crowd") or want.has("cast"):
		if m.get("_server_room") != true:
			await warm_far(lv)
		var crowd := Crowd.new()
		crowd.center = center
		lv.add_child(crowd)
		# 每帧建一个，和正式联机的出场限额一致，避免把集中创建算进稳态。
		for i in n:
			crowd.add_one(i)
			await tree.process_frame
		await route.call("_wait", 1.0)
		# `--mr-spike=<秒>`：人到齐后一直按脚本计时，单次调用超过 40 毫秒的记在 spikes 里，抓偶发长帧用
		var spike := _num("--mr-spike=", 0.0)
		if spike > 0.0:
			route.call("_emit", "city.pf182.spike.cpu", await (load("res://_tasks/sim_test/pf182_cpu.gd") as GDScript).call("run", tree, spike))
		for a: String in OS.get_cmdline_user_args():
			if a.begins_with("--pf182-qab="):
				await _qab(route, m, lv, crowd, a.trim_prefix("--pf182-qab="), done)
		if want.has("crowd"):
			var d: Dictionary = await route.call("_sample", secs)
			d["people"] = n
			route.call("_emit", "city.pf182.crowd", d)
			await route.call("_shot", "city_pf182_crowd")
			await _split(route, tree, "city.pf182.crowd", 6.0)
			done.append("crowd")
		if want.has("cast"):
			crowd.period = 1.6
			var d: Dictionary = await route.call("_sample", secs)
			d["people"] = n
			d["casts"] = crowd.casts
			route.call("_emit", "city.pf182.cast", d)
			await route.call("_shot", "city_pf182_cast")
			await _split(route, tree, "city.pf182.cast", 6.0)
			done.append("cast")
		crowd.free()
		await route.call("_wait", 1.0)
	if want.has("blast") or want.has("mega"):
		# 第一发打中楼时要现接破坏系统的话，那一下顿多久单独记（正式规则里就是玩家的第一击）
		var late := lv.get("dk_city") == null and lv.has_method("_room_prepare_dk")
		var t0 := Time.get_ticks_usec()
		if late:
			lv.call("_room_prepare_dk")
			if lv.has_method("_room_bind_dk"):
				lv.call("_room_bind_dk")
		print("[perf] 第一击接破坏系统：%s，%.1f ms" % ["现接" if late else "黑幕里接好了", (Time.get_ticks_usec() - t0) / 1000.0])
		await route.call("_wait", 1.0)
		var dk: Variant = lv.get("dk")
		if dk == null or not is_instance_valid(dk):
			errors.append("破坏系统没接上")
		else:
			# mega 要单独点名：首领级的连环大爆炸，一轮六发、同时塌四栋；blast 是百人各轰各的
			for part: String in ["blast", "mega"]:
				if want.has(part):
					await _ruin(route, tree, lv, dk as Node, center, n, secs, part, done, errors)
	eye.queue_free()
	(m.get("cam").get("cam") as Camera3D).make_current()
	var held := {"paused_frames": guard.paused, "slowest": guard.slowest}
	guard.free()
	return {"valid": errors.is_empty() and done.size() >= want.size(), "done": done, "errors": errors, "guard": held}


static func _ruin(route: Node, tree: SceneTree, lv: Node, dk: Node, center: Vector3, n: int, secs: float, part: String,
		done: Array[String], errors: Array[String]) -> void:
	var blast := Blast.new()
	blast.mega = part == "mega"
	if lv.has_method("dx_city_blast") and not bool(dk.get("room_authority")):
		blast.solo = lv
	blast.setup(dk, center, n)
	dk.call("reset_stats")
	lv.add_child(blast)
	# 挑目标楼那一帧是压测自己的开销，不算进读数。第一轮爆炸在 0.3 秒以后
	for i in 2:
		await tree.process_frame
	var d: Dictionary = await route.call("_sample", secs)
	var st: Dictionary = dk.get("stats")
	d["tries"] = blast.tries
	d["hits"] = blast.hits
	d["falls"] = blast.falls
	d["targets"] = blast.targets
	d["backlog"] = dk.call("backlog")
	d["dk"] = {"blasts": st.get("blasts", 0), "meshed": st.get("meshed", 0), "collapses": st.get("collapses", 0),
		"sync_max_us": st.get("sync_max_us", 0), "sched_max_us": st.get("sched_max_us", 0), "flush_max_us": st.get("flush_max_us", 0),
		"all_us": st.get("all_us", 0), "all_max_us": st.get("all_max_us", 0), "all_over": st.get("all_over", 0),
		"frames": st.get("frames", 0), "colf_max_us": st.get("colf_max_us", 0), "fall_max_us": st.get("fall_max_us", 0)}
	if dk.has_method("draw_counts"):
		d["dk_draws"] = dk.call("draw_counts")
	route.call("_emit", "city.pf182." + part, d)
	await route.call("_shot", "city_pf182_" + part)
	await _split(route, tree, "city.pf182." + part, 6.0)
	route.call("_emit", "city.pf182.%s.air" % part, left_out(tree.root))      # 炸出来的洞、碎块和瓦砾也要跟着昼夜变
	blast.free()
	if blast_failed(d):
		errors.append("没有一次命中楼体")
	done.append(part)


# 同一局里轮流切换画质项，量每项花多少显卡，免得每项重开一局、温度还不一样。组之间用 ; 隔开，一组里几项用 + 连：
#   s=0.67 3D 分辨率、sh=26 日影照多远、sun=0 关日影、atlas=2048 阴影图、hud=0 收界面、people=0 收人群、fps=30 限帧、
#   eng=30 用引擎自己的限帧（和 fps=30 对照）、glow=1 泛光、sky=0 天空换纯色、msaa=1 抗锯齿、dpr=2 画布倍率、only2d=1 不画 3D、wait=5 改完多等几秒（关日影要重编着色器）、
#   code=文件名 地面换成站点目录 gnd/<文件名>.txt 里的着色器。改着色器不用重新打包
#   code=文件名@片段 换源码里带这个片段的材质，后面还能接 ?参数（只换这个参数为真的）或 !参数（只换不为真的），例如 code=elev@hb_enamel?elev、
#   hide=着色器文件名 收起用这种着色器的、flat=着色器文件名 换成纯色（和原样比就是着色本身的钱，和收起比就是填充的钱）。每组都从开测时的样子改起；配 --gpu 看显卡耗时，配 --pk-lv=0 不让稳帧器插手

static func _qab(route: Node, m: Node, lv: Node, crowd: Node3D, list: String, done: Array[String],
		seg := "city.pf182.qab.") -> void:
	var vp := m.get_viewport()
	var q: GDScript = load("res://scripts/quality.gd")
	var sun: DirectionalLight3D = q.call("sun_of", lv)
	if sun == null:
		for n: Node in lv.find_children("*", "DirectionalLight3D", true, false):
			if (n as DirectionalLight3D).is_visible_in_tree():
				sun = n as DirectionalLight3D
				break
	var env: Environment = q.call("_env", m)
	var was := [vp.scaling_3d_scale, sun.directional_shadow_max_distance if sun != null else 0.0, sun != null and sun.shadow_enabled, vp.msaa_3d, env != null and env.glow_enabled]
	# 量的是每帧要多久，默认的限 30 帧先放开
	q.call("measure_unlimited")
	var dpr: Variant = JavaScriptBridge.eval("window.__dprCap") if OS.has_feature("web") else 0
	var huds: Array[CanvasLayer] = []
	for n: Node in m.get_tree().root.find_children("*", "CanvasLayer", true, false):
		if (n as CanvasLayer).visible:
			huds.append(n as CanvasLayer)
	var kinds := {}
	for n: Node in lv.find_children("*", "GeometryInstance3D", true, false):
		if (n as Node3D).is_visible_in_tree():
			kinds.get_or_add(_paint(n as GeometryInstance3D), []).append(n)
	print("[perf] QAB 地图里有 ", ", ".join(kinds.keys().map(func(k: String) -> String: return "%s×%d" % [k, (kinds[k] as Array).size()])))
	var heavy: Array = kinds.keys().map(func(k: String) -> Array: return [k, (kinds[k] as Array).reduce(func(s: int, g: Node) -> int: return s + _tris(g), 0)])
	heavy.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	print("[perf] QAB 三角面 ", ", ".join(heavy.slice(0, 24).map(func(e: Array) -> String: return "%s %d" % [e[0], e[1]])))
	for one in list.split(";", false):
		var hid: Array = []
		var plain: Array = []
		var swapped: Array = []
		var tried: Array = []
		var hold := 1.5
		for item in one.split("+", false):
			var v := item.get_slice("=", 1)
			match item.get_slice("=", 0):
				"s": vp.scaling_3d_scale = float(v)
				"sh": sun.directional_shadow_max_distance = float(v)
				"sun": sun.shadow_enabled = v == "1"
				"atlas": RenderingServer.directional_shadow_atlas_set_size(int(v), true)
				"msaa": vp.msaa_3d = int(v) as Viewport.MSAA
				"glow": env.glow_enabled = v == "1"
				"sky": env.background_mode = Environment.BG_SKY if v == "1" else Environment.BG_COLOR
				"fps": (q.get("_frame") as RefCounted).call("apply_cap", int(v), false)
				"eng":
					q.call("measure_unlimited")
					Engine.max_fps = int(v)
				"people":
					if crowd != null:
						crowd.visible = v == "1"
				"dpr": JavaScriptBridge.eval("window.__dprCap=%s" % v)
				"hud":
					for h in huds:
						h.visible = v == "1"
				"wait": hold = float(v)
				"code": _swap_code(kinds, v, swapped)
				"gd":
					# gd=名字@参数：从站点的 gnd/ 现取一段测试代码来跑，换做法不用重新打包。要有 on(m, lv, arg) 和 off(m, lv, kept)
					var job := _fetch_code(v.get_slice("@", 0))
					if job != null:
						tried.append([job, await job.call("on", m, lv, v.get_slice("@", 1) if v.contains("@") else "")])
				"only2d": vp.disable_3d = v == "1"
				"hide", "flat":
					var flat := StandardMaterial3D.new()
					flat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					flat.albedo_color = Color(0.5, 0.5, 0.55)
					for up: GeometryInstance3D in kinds.get(v, []):
						if is_instance_valid(up) and up.visible:
							if item.begins_with("hide"):
								up.visible = false
								hid.append(up)
							else:
								plain.append([up, up.material_override])
								up.material_override = flat
		await route.call("_wait", hold)
		var d: Dictionary = await route.call("_sample", 4.0)
		d["set"] = one
		route.call("_emit", seg + one, d)
		for e: Array in tried:
			await (e[0] as GDScript).call("off", m, lv, e[1])
		for up: Node3D in hid:
			if is_instance_valid(up):
				up.visible = true
		for e: Array in swapped:
			(e[0] as ShaderMaterial).shader = e[1]
		for e: Array in plain:
			if is_instance_valid(e[0]):
				(e[0] as GeometryInstance3D).material_override = e[1]
		vp.disable_3d = false
		vp.scaling_3d_scale = was[0]
		vp.msaa_3d = was[3]
		q.call("measure_unlimited")
		if one.contains("dpr="):
			JavaScriptBridge.eval("window.__dprCap=%s" % dpr)
		if crowd != null:
			crowd.visible = true
		if sun != null:
			sun.directional_shadow_max_distance = was[1]
			sun.shadow_enabled = was[2]
		if env != null:
			env.glow_enabled = was[4]
			if one.contains("sky="):
				env.background_mode = Environment.BG_SKY
		if one.contains("atlas="):
			RenderingServer.directional_shadow_atlas_set_size(1024, true)
		if one.contains("hud="):
			for h in huds:
				if is_instance_valid(h):
					h.visible = true
	done.append("qab")


static func _fetch(name: String) -> String:
	if not OS.has_feature("web"):
		return FileAccess.get_file_as_string("res://../artifacts/gnd/%s.txt" % name)
	return str(JavaScriptBridge.eval("(function(){var r=new XMLHttpRequest();r.open('GET','gnd/%s.txt?'+Date.now(),false);r.send();return r.status==200?r.responseText:''})()" % name, true))


static func _fetch_code(name: String) -> GDScript:
	var code := GDScript.new()
	code.source_code = _fetch(name)
	if code.source_code == "" or code.reload() != OK:
		push_error("QAB 测试代码没取到或编不过：" + name)
		return null
	return code


static func _swap_code(kinds: Dictionary, what: String, swapped: Array) -> void:
	var name := what.get_slice("@", 0)
	var mark := what.get_slice("@", 1) if what.contains("@") else ""
	var need := mark.get_slice("?", 1) if mark.contains("?") else ""
	var skip := mark.get_slice("!", 1) if mark.contains("!") else ""
	mark = mark.get_slice("?", 0).get_slice("!", 0)
	var sh := Shader.new()
	sh.code = _fetch(name)
	if not sh.code.contains("void fragment()"):
		push_error("QAB 没取到着色器：" + name)
		return
	var seen := {}
	var n := 0
	for kind: String in kinds:
		if mark == "" and kind != "city_ground":
			continue
		for up: Variant in kinds[kind]:
			if not is_instance_valid(up):
				continue
			var mats: Array = [(up as GeometryInstance3D).material_override]
			if up is MeshInstance3D and (up as MeshInstance3D).get_surface_override_material_count() > 0:
				mats.append((up as MeshInstance3D).get_active_material(0))
			elif up is MultiMeshInstance3D and (up as MultiMeshInstance3D).multimesh != null and (up as MultiMeshInstance3D).multimesh.mesh != null:
				mats.append((up as MultiMeshInstance3D).multimesh.mesh.surface_get_material(0))
			for mat: Variant in mats:
				var sm := mat as ShaderMaterial
				if sm == null or sm.shader == null or seen.has(sm):
					continue
				seen[sm] = true
				if (mark != "" and not sm.shader.code.contains(mark)) or (need != "" and sm.get_shader_parameter(need) != true) or (skip != "" and sm.get_shader_parameter(skip) == true):
					continue
				swapped.append([sm, sm.shader])
				sm.shader = sh
				n += 1
	print("[perf] QAB 换着色器 %s：%d 个材质" % [what, n])


static func _tris(g: Node) -> int:
	var mesh: Mesh = (g as MeshInstance3D).mesh if g is MeshInstance3D else null
	var times := 1
	if g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null:
		var mm := (g as MultiMeshInstance3D).multimesh
		mesh = mm.mesh
		times = mm.instance_count if mm.visible_instance_count < 0 else mm.visible_instance_count
	var sum := 0
	if mesh is ArrayMesh:
		for i in mesh.get_surface_count():
			var idx := (mesh as ArrayMesh).surface_get_array_index_len(i)
			sum += (idx if idx > 0 else (mesh as ArrayMesh).surface_get_array_len(i)) / 3
	elif mesh != null:
		sum = mesh.get_faces().size() / 3
	return sum * times


static func _paint(g: GeometryInstance3D) -> String:
	var mat: Material = g.material_override
	if mat == null and g is MeshInstance3D and (g as MeshInstance3D).mesh != null and (g as MeshInstance3D).mesh.get_surface_count() > 0:
		mat = (g as MeshInstance3D).get_active_material(0)
	elif mat == null and g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null:
		var mesh := (g as MultiMeshInstance3D).multimesh.mesh
		mat = mesh.surface_get_material(0) if mesh != null and mesh.get_surface_count() > 0 else null
	if mat is ShaderMaterial and (mat as ShaderMaterial).shader != null:
		var sh := (mat as ShaderMaterial).shader
		var file := str(sh.get_meta("lite_of", sh.resource_path)).get_file()
		if file != "":
			return file.get_basename()
	# 源码是现拼的、没有路径，按节点名认
	return ("std:" if mat is BaseMaterial3D else ("无:" if mat == null else "拼:")) + str(g.get_parent().name).rstrip("0123456789") + "/" + str(g.name).lstrip("@").rstrip("0123456789@")


static func blast_failed(d: Dictionary) -> bool:
	return int(d.get("hits", 0)) == 0


static func _siege(route: Node, m: Node, lv: Node, tree: SceneTree, secs: float, n: int, done: Array[String], errors: Array[String]) -> void:
	var giant := lv.get("_giant_view") as Node3D if is_instance_valid(lv.get("_giant_view")) else null
	if giant == null or not giant.visible:
		errors.append("百人打 Boss：Boss 不在场")
		return
	var eye := _camera(m, lv)
	var crowd := Crowd.new()
	# 站在人群后面抬头看 Boss，人、招式和 Boss 都在画面里。Boss 会走，人群和机位都跟着它
	var follow := func() -> void:
		if not is_instance_valid(giant) or not is_instance_valid(crowd) or not is_instance_valid(eye):
			return
		var foot := giant.global_position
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
	await route.call("_wait", 1.0)
	# `--pf182-siege-gd=名字@参数`：从站点的 gnd/ 取一段测试代码来逐项量开销，量完不再测正式读数
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--pf182-siege-gd="):
			var v := a.trim_prefix("--pf182-siege-gd=")
			var job := _fetch_code(v.get_slice("@", 0))
			if job == null:
				errors.append("取不到 " + v)
			else:
				await job.call("on", m, lv, v.get_slice("@", 1) if v.contains("@") else "")
				crowd.free()
				eye.queue_free()
				tree.process_frame.disconnect(follow)
				(m.get("cam").get("cam") as Camera3D).make_current()
				done.append("siege")
			return
	for period: float in [0.0, 1.6]:
		crowd.period = period
		var tag := "city.pf182.siege" + ("" if period == 0.0 else ".cast")
		var d: Dictionary = await route.call("_sample", secs)
		d["people"] = n
		d["casts"] = crowd.casts
		d["boss"] = is_instance_valid(giant) and giant.visible
		if not bool(d["boss"]):
			errors.append(tag + "：测到一半 Boss 走了")
		route.call("_emit", tag, d)
		route.call("_emit", tag + ".gd=hold", {"seg_only": true})      # 电脑那边见到 gd=hold 就截一张手机屏
		await route.call("_wait", 3.0)
		await _split(route, tree, tag, 6.0)
	tree.process_frame.disconnect(follow)
	crowd.free()
	eye.queue_free()
	(m.get("cam").get("cam") as Camera3D).make_current()
	await route.call("_wait", 1.0)
	done.append("siege")


static func _camera(m: Node, lv: Node) -> Camera3D:
	var src: Camera3D = m.get("cam").get("cam")
	var eye := Camera3D.new()
	eye.fov = src.fov
	eye.near = src.near
	eye.far = src.far
	eye.environment = src.environment
	eye.attributes = src.attributes
	eye.cull_mask = src.cull_mask
	lv.add_child(eye)
	eye.global_transform = src.global_transform
	eye.make_current()
	return eye


## 按键和手机入口都走正式打开流程。节点数变化用来证明界面真的开了，没有变化的记为没打开。
static func _ui(route: Node, m: Node, tree: SceneTree) -> void:
	var phone: Node = m.get_node_or_null("Phone")
	var openers := {
		"phone": [func() -> void: phone.call("open_phone"), func() -> void: phone.call("close_phone")],
		"bag": [_tap.bind(KEY_B), _tap.bind(KEY_B)],
		"fajue": [_tap.bind(KEY_L), _tap.bind(KEY_L)],
	}
	if phone == null:
		openers.erase("phone")
	for id: String in openers:
		for turn in 2:
			var before := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
			var start := Time.get_ticks_usec()
			(openers[id][0] as Callable).call()
			var sync_ms := float(Time.get_ticks_usec() - start) / 1000.0
			var d: Dictionary = await route.call("_sample", 1.5)
			d["call_ms"] = snappedf(sync_ms, 0.1)
			d["nodes_added"] = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)) - before
			route.call("_emit", "city.pf182.ui.%s%d" % [id, turn + 1], d)
			if turn == 1:
				await _split(route, tree, "city.pf182.ui." + id, 3.0)
				if OS.get_cmdline_user_args().has("--pf182-who"):
					print("PF182WHO == ", id)
					await (load("res://_tasks/perf/pf182_canvas_who.gd") as GDScript).call("run", tree, tree.root)
			(openers[id][1] as Callable).call()
			await route.call("_wait", 0.8)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await tree.process_frame


static func _tap(key: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = key
		e.keycode = key
		e.pressed = down
		Input.parse_input_event(e)


# 解锁卡、阵亡页等会暂停整棵树，暂停期间量到的是空转。掀掉并记数，同时记最慢的时间倍率。
class Guard extends Node:
	var paused := 0
	var slowest := 1.0

	func _process(_dt: float) -> void:
		slowest = minf(slowest, Engine.time_scale)
		if get_tree().paused:
			paused += 1
			get_tree().paused = false


class Flight extends Node:
	var eye: Camera3D
	var speed := 120.0
	var height := 60.0
	var travel := 0.0
	var _a := 0.0

	func _process(dt: float) -> void:
		# 八字路线横穿全城，按弧长推进，慢机掉帧时仍是同样的米每秒。
		var step := speed * dt
		travel += step
		while step > 0.0:
			var slope := Vector2(420.0 * cos(_a), 420.0 * cos(2.0 * _a)).length()
			var part := minf(step, 4.0)
			_a += part / maxf(slope, 60.0)
			step -= part
		var at := Vector3(420.0 * sin(_a), height, 210.0 * sin(2.0 * _a))
		var ahead := Vector3(420.0 * cos(_a), 0.0, 420.0 * cos(2.0 * _a))
		eye.global_position = at
		eye.look_at(at + ahead.normalized() * 10.0 + Vector3.DOWN * 2.0, Vector3.UP)


## PF-184：真房间在黑幕里就把远处合批小人烘好了，单机没有这一步。不先烘，百人会全用完整模型，量到的脚本比真房间多一大截
static func warm_far(lv: Node) -> void:
	var path := "res://scripts/net_v2/crowd_far.gd"
	if ResourceLoader.exists(path):
		await (load(path) as GDScript).call("warm", lv)


class Crowd extends Node3D:
	const Remote := preload("res://scripts/remote_player.gd")
	const Fx := preload("res://scripts/vfx.gd")
	const Nova := preload("res://scripts/nova_fx/nv.gd")
	# 用 load：优化前的源码快照里没有这个文件，同一份测试两边都要能跑
	var _far_script: GDScript = load("res://scripts/net_v2/crowd_far.gd") if ResourceLoader.exists("res://scripts/net_v2/crowd_far.gd") else null
	var _far: Node3D
	var center := Vector3.ZERO
	var period := 0.0
	var casts := 0
	var _peers: Array[Node3D] = []
	var _next := PackedFloat32Array()
	var _t := 0.0
	var _rng := RandomNumberGenerator.new()

	func _init() -> void:
		_rng.seed = SEED

	# 真房间里近处留几个完整模型，其余走合批低模，这里照同样的规则摆
	func add_one(i: int) -> void:
		if _far_script != null and _far_script.call("enabled") and i >= int(_far_script.call("keep")):
			if _far == null:
				_far = _far_script.new()
				add_child(_far)
			if _far.call("ready_now"):
				_peers.append(_far.call("add", _at(i), 0.0, true))
				_next.append(_rng.randf_range(0.0, 1.6))
				return
		var peer := Remote.new()
		peer.room_mirror = true
		add_child(peer)
		peer.global_position = _at(i)
		peer.reset_physics_interpolation()
		_peers.append(peer)
		_next.append(_rng.randf_range(0.0, 1.6))

	# [完整模型, 合批小人]，和读数一起记，免得两轮的人不是同一种画法
	func kinds() -> Array:
		var far := 0
		for peer in _peers:
			far += int(_far != null and peer.get_parent() == _far)
		return [_peers.size() - far, far]

	func _at(i: int) -> Vector3:
		var r := 4.0 + 2.1 * sqrt(float(i)) * 1.6
		var a := i * 2.399963 + _t * 3.0 / r
		return center + Vector3(cos(a) * r, 0.0, sin(a) * r)

	func _process(dt: float) -> void:
		_t += dt
		for i in _peers.size():
			var peer := _peers[i]
			var to := _at(i)
			var fake := _far != null and peer.get_parent() == _far
			if fake:
				peer.set("to", to)
			else:
				var shift := to - peer.global_position
				peer.global_position = to
				if shift.length_squared() > 0.000001:
					peer.rotation.y = atan2(-shift.x, -shift.z)
				peer.call("room_stride", dt, shift.length())
			if period <= 0.0:
				continue
			_next[i] -= dt
			if _next[i] > 0.0:
				continue
			_next[i] = period * _rng.randf_range(0.7, 1.3)
			casts += 1
			var yaw: float = peer.get("yaw") if fake else peer.rotation.y
			if fake:
				_far.call("play", peer, yaw, "zy1")
			_cast(i, to + Vector3.UP, Vector3(-sin(yaw), 0.0, -cos(yaw)))
		if _far != null:
			_far.call("advance", center, 0.0, false)

	func _cast(i: int, at: Vector3, dir: Vector3) -> void:
		var hit := at + dir * 5.0
		var tint := Color.from_hsv(fmod(i * 0.137, 1.0), 0.6, 1.0)
		match (i + casts) % 4:
			0:
				Fx.impact(hit, dir, tint, 2, 1.4)
			1:
				Fx.fire_explode(hit, dir, true)
			2:
				Fx.lightning(hit + Vector3.UP * 14.0, hit, tint)
				Fx.ribbon_burst(at, dir, tint, 6, 12.0)
			3:
				if not Nova.ok():
					Nova.setup(get_parent(), Fx.lite)
				Nova.explosion(hit, 4.0)


class Blast extends Node:
	var dk: Node
	# PF-184：单机关卡。room_cut 只认联机权威，带种子的爆炸也不判结构，单机照原来的调法一栋都不会塌，量到的比真玩轻。
	# 设了它就走玩家打楼的正式入口（街具、结构、塌楼、瓦砾堆全算上）；手机联机那条不受影响
	var solo: Node = null
	var g: Object
	var tries := 0
	var hits := 0
	var falls := 0
	var targets := 0
	var mega := false
	var _wait := 0.3
	var _turn := 0
	var _bld := PackedInt32Array()
	var _next := PackedFloat32Array()
	var _rng := RandomNumberGenerator.new()
	var _fall_in := 2.5
	var _last_part := 0
	var _seed := 1

	func setup(world: Node, center: Vector3, n: int) -> void:
		dk = world
		g = dk.get("g")
		_rng.seed = SEED
		# 只有核心楼能拆，随机撒点大多落空。先按楼表挑出真能拆的，近处三成、全城七成，与 dk_bench 同一分布。
		var rects: PackedInt32Array = g.get("b_rect")
		var near := PackedInt32Array()
		var all := PackedInt32Array()
		for b in range(1, rects.size() / 4):
			var mid := Vector3((rects[b * 4] + rects[b * 4 + 2]) * 0.5, center.y, (rects[b * 4 + 1] + rects[b * 4 + 3]) * 0.5)
			if _spot(rects, b) == Vector2.INF:
				continue
			all.append(b)
			if mid.distance_to(center) < 130.0:
				near.append(b)
		targets = all.size()
		for i in n:
			var pool := near if i < n * 3 / 10 and not near.is_empty() else all
			if pool.is_empty():
				return
			_bld.append(pool[_rng.randi() % pool.size()])
			_next.append(_rng.randf_range(0.0, 1.8))

	func _spot(rects: PackedInt32Array, b: int) -> Vector2:
		for _k in 8:
			var x := _rng.randf_range(rects[b * 4], rects[b * 4 + 2])
			var z := _rng.randf_range(rects[b * 4 + 1], rects[b * 4 + 3])
			if int(g.call("part_at", x, z)) > 0:
				return Vector2(x, z)
		return Vector2.INF

	# 照首领砸地那一招的真实半径（一发 16 米加一圈五发 9 米），隔一轮换成单次破坏的上限 18 米；每轮另外拦腰切塌四栋
	func _volley() -> void:
		var b := _bld[_turn * 7 % _bld.size()]
		var at := _spot(g.get("b_rect"), b)
		if at != Vector2.INF:
			var part := int(g.call("part_at", at.x, at.y))
			var low: float = g.get("p_base")[part]
			var c := Vector3(at.x, low + minf((float(g.get("p_top")[part]) - low) * 0.5, 14.0), at.y)
			if _turn % 2 == 1:
				_boom(c, 18.0, 3.0)
			else:
				_boom(c, 16.0, 4.0)
				for i in 5:
					var a := TAU * float(i) / 5.0
					_boom(c + Vector3(sin(a), 0.3, cos(a)) * 17.0, 9.0, 2.5)
		for i in 4:
			var spot := _spot(g.get("b_rect"), _bld[(_turn * 7 + 3 + i * 11) % _bld.size()])
			var pt := int(g.call("part_at", spot.x, spot.y)) if spot != Vector2.INF else 0
			if pt > 0 and float(g.get("p_top")[pt]) - float(g.get("p_base")[pt]) > 12.0:
				_cut(int(g.get("p_bld")[pt]), float(g.get("p_base")[pt]) + 6.0)
		_turn += 1

	func _cut(b: int, cut: float) -> void:
		if solo == null:
			dk.call("room_cut", b, cut, [])
			falls += 1
		elif bool(dk.call("queue_cut", b, cut)):
			falls += 1

	func _boom(at: Vector3, r: float, power: float) -> void:
		tries += 1
		_seed += 1
		if solo != null:
			hits += int(bool(solo.call("dx_city_blast", at, r, power, Vector3.ZERO, {})))
		elif dk.call("blast", at, r, power, Vector3.ZERO, false, _seed, _seed):
			hits += 1

	func _process(dt: float) -> void:
		if mega:
			_wait -= dt
			if _wait <= 0.0 and not _bld.is_empty():
				_wait = 1.5
				_volley()
			return
		for i in _bld.size():
			_next[i] -= dt
			if _next[i] > 0.0:
				continue
			_next[i] = 1.8 * _rng.randf_range(0.66, 1.33)
			_fire(_bld[i])
		_fall_in -= dt
		if _fall_in <= 0.0 and _last_part > 0:
			_fall_in = 2.5
			var base: float = g.get("p_base")[_last_part]
			if float(g.get("p_top")[_last_part]) - base > 12.0:
				_cut(int(g.get("p_bld")[_last_part]), base + 6.0)

	func _fire(b: int) -> void:
		var at := _spot(g.get("b_rect"), b)
		if at == Vector2.INF:
			return
		var part := int(g.call("part_at", at.x, at.y))
		var low: float = g.get("p_base")[part] + 2.0
		var high := maxf(minf(g.get("p_top")[part], low + 70.0), low + 0.5)
		tries += 1
		_seed += 1
		# 联机入口要求给出服务端种子，这里用固定序列代替，保证前后两版炸的是同一批点。
		var c := Vector3(at.x, _rng.randf_range(low, high), at.y)
		var r := _rng.randf_range(3.0, 8.0)
		if solo != null:
			hits += int(bool(solo.call("dx_city_blast", c, r, 1.0, Vector3.ZERO, {})))
		elif dk.call("blast", c, r, 1.0, Vector3.ZERO, false, _seed, _seed):
			hits += 1
		_last_part = part


## 场上带自算环境光的材质有没有漏登记的（漏了就停在默认的白天光里）
static func left_out(root: Node) -> Dictionary:
	var want: Variant = (load("res://scripts/city/city_lite.gd") as GDScript).get("_air")
	var seen := {}
	var lost := {}
	var todo: Array[Node] = [root]
	while not todo.is_empty():
		var n: Node = todo.pop_back()
		todo.append_array(n.get_children(true))
		if not (n is GeometryInstance3D):
			continue
		var mats: Array = [(n as GeometryInstance3D).material_override]
		var mesh: Mesh = (n as MeshInstance3D).mesh if n is MeshInstance3D else null
		if n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh != null:
			mesh = (n as MultiMeshInstance3D).multimesh.mesh
		for i in (mesh.get_surface_count() if mesh != null else 0):
			mats.append(mesh.surface_get_material(i))
		for m: Variant in mats:
			var sm := m as ShaderMaterial
			if sm == null or seen.has(sm) or sm.shader == null or not sm.shader.code.contains("hb_air.gdshaderinc"):
				continue
			seen[sm] = true
			if sm.get_shader_parameter("air") != want:
				lost[n.get_path()] = true
	print("PAIR 自算环境光的材质 ", seen.size(), " 个，漏登记 ", lost.keys())
	return {"mats": seen.size(), "lost": lost.keys().map(func(k: NodePath) -> String: return str(k))}
