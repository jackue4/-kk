extends RefCounted
## 画面开销审计（2026-12-11 PK-01）：**任何关卡**都能用。同一个进程里把画面上的东西一项项关掉、和「都开着」来回对照，
## 量每一项占多少 GPU / 渲染 CPU（跨进程比帧率不可信：机器上常有别的窗口在跑）。
## 用法：`await PkAudit.run(关卡节点, "标签")`；涩谷 `-- --pk-audit`、命令行见 _tasks/perf_kit/DESIGN.md。
## 项：投影（开关 / 级联数）、辉光、调色、天空、3D 缩放、界面，关卡下每一组节点（按名字前缀归并），每一种材质着色器（换成纯色）。
## 故意不写 class_name：用 preload 引用。

const SETTLE := 8          # 切换以后先跑几帧不计
const FRAMES := 26         # 每次量几帧
const REPS := 3            # 来回几趟

const FLAT := "shader_type spatial;\nrender_mode unshaded;\nvoid fragment() { ALBEDO = vec3(0.5); }\n"


static func _walk(n: Node, out: Array) -> void:
	out.append(n)
	for c: Node in n.get_children():
		_walk(c, out)


static func _measure(tree: SceneTree, rid: RID, n: int) -> Array:
	for _i in SETTLE:
		await tree.process_frame
	var g := PackedFloat32Array()
	var c := PackedFloat32Array()
	var f := PackedFloat32Array()
	var last := Time.get_ticks_usec()
	for _i in n:
		await tree.process_frame
		var now := Time.get_ticks_usec()
		f.append(float(now - last) / 1000.0)
		last = now
		g.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		c.append(RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu())
	g.sort()
	c.sort()
	f.sort()
	return [g[g.size() / 2], c[c.size() / 2], f[f.size() / 2]]


static func _info() -> String:
	return "绘制调用 %d · 图元 %dk · 物体 %d" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)]


## 节点名归组：去掉末尾的数字 / 坐标（T_c_1_2 → T，Mirror_-1_0 → Mirror）
static func _group_of(nm: String) -> String:
	var o := ""
	for ch in nm:
		if ch >= "0" and ch <= "9" or ch == "@" or ch == "-" or ch == "_":
			break
		o += ch
	return o if o != "" else nm


static func run(lv: Node, tag: String, frames := FRAMES, reps := REPS) -> Dictionary:
	var tree := lv.get_tree()
	var vp := lv.get_viewport()
	var rid := vp.get_viewport_rid()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	# 计时不能绕过兼容包的帧率上限。
	preload("res://scripts/quality.gd").measure_unlimited()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	await tree.create_timer(1.0).timeout
	var all: Array = []
	_walk(tree.root, all)
	var items: Array = []        # [名字, 关, 开]
	# 投影
	var suns: Array = []
	var we: WorldEnvironment = null
	for n: Node in all:
		if n is DirectionalLight3D and (n as Node3D).is_visible_in_tree() and (n as DirectionalLight3D).shadow_enabled:
			suns.append(n)
		elif n is WorldEnvironment and lv.is_ancestor_of(n):
			we = n
	if not suns.is_empty():
		items.append(["投影 关", func() -> void:
			for s: DirectionalLight3D in suns: s.shadow_enabled = false, func() -> void:
			for s: DirectionalLight3D in suns: s.shadow_enabled = true])
		var md: Array = []
		for s: DirectionalLight3D in suns:
			md.append(s.directional_shadow_mode)
		for e: Array in [["投影 只 1 级联", DirectionalLight3D.SHADOW_ORTHOGONAL], ["投影 2 级联", DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS]]:
			var mode: int = e[1]
			items.append([e[0], func() -> void:
				for s: DirectionalLight3D in suns: s.directional_shadow_mode = mode as DirectionalLight3D.ShadowMode, func() -> void:
				for i in suns.size(): (suns[i] as DirectionalLight3D).directional_shadow_mode = md[i]])
		items.append(["平行光 整个关", func() -> void:
			for s: DirectionalLight3D in suns: s.visible = false, func() -> void:
			for s: DirectionalLight3D in suns: s.visible = true])
	if we != null and we.environment != null:
		var env := we.environment
		if env.glow_enabled:
			items.append(["辉光 关", func() -> void: env.glow_enabled = false, func() -> void: env.glow_enabled = true])
		if env.adjustment_enabled:
			items.append(["调色 关", func() -> void: env.adjustment_enabled = false, func() -> void: env.adjustment_enabled = true])
		if env.glow_enabled and env.adjustment_enabled:
			items.append(["辉光 + 调色 关", func() -> void:
				env.glow_enabled = false
				env.adjustment_enabled = false, func() -> void:
				env.glow_enabled = true
				env.adjustment_enabled = true])
		if env.background_mode == Environment.BG_SKY:
			items.append(["天空 纯色", func() -> void: env.background_mode = Environment.BG_COLOR, func() -> void: env.background_mode = Environment.BG_SKY])
	var s0 := vp.scaling_3d_scale
	for k: float in [0.75, 0.5]:
		items.append(["3D 缩放 ×%.2f（现 %.2f）" % [k, s0], func() -> void: vp.scaling_3d_scale = s0 * k, func() -> void: vp.scaling_3d_scale = s0])
	# 界面
	var cls: Array = []
	for n: Node in all:
		if n is CanvasLayer and (n as CanvasLayer).visible:
			cls.append(n)
	items.append(["界面 全藏（%d 层）" % cls.size(), func() -> void:
		for c: CanvasLayer in cls: c.visible = false, func() -> void:
		for c: CanvasLayer in cls: c.visible = true])
	# 关卡下面的节点：往下找到「孩子有好几个可画节点」的那一层，按名字归组
	var groups := {}
	_collect_groups(lv, groups, "", 0)
	for gk: String in groups:
		var arr: Array = groups[gk]
		items.append(["节点 %s（%d 个）" % [gk, arr.size()], func() -> void:
			for x: Node3D in arr:
				if is_instance_valid(x): x.visible = false, func() -> void:
			for x: Node3D in arr:
				if is_instance_valid(x): x.visible = true])
	# 主场景里关卡以外的 3D
	var others: Array = []
	for c: Node in lv.get_parent().get_children():
		if c != lv and c is Node3D and (c as Node3D).visible and not (c is Camera3D):
			others.append(c)
	for o: Node3D in others:
		items.append(["关卡外 %s" % o.name, func() -> void: o.visible = false, func() -> void: o.visible = true])
	# 材质：同一着色器文件的材质换成纯色（保留几何，只看上色花多少）
	var mats := {}
	for n: Node in all:
		if not (n is GeometryInstance3D) or not (n as Node3D).is_visible_in_tree():
			continue
		var ms: Array = [(n as GeometryInstance3D).material_override]
		var mesh: Mesh = null
		if n is MeshInstance3D:
			mesh = (n as MeshInstance3D).mesh
		elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh != null:
			mesh = (n as MultiMeshInstance3D).multimesh.mesh
		if mesh != null:
			for si in mesh.get_surface_count():
				ms.append(mesh.surface_get_material(si))
		for mt: Variant in ms:
			if mt is ShaderMaterial and (mt as ShaderMaterial).shader != null:
				var sh := (mt as ShaderMaterial).shader
				var key := sh.resource_path.get_file() if sh.resource_path != "" else "内联 %d" % (hash(sh.code) & 0xFFFF)
				if not mats.has(key):
					mats[key] = {}
				(mats[key] as Dictionary)[mt] = sh
	var flat := Shader.new()
	flat.code = FLAT
	for key: String in mats:
		var md2: Dictionary = mats[key]
		items.append(["材质 %s → 纯色（%d 份）" % [key, md2.size()], func() -> void:
			for mt: ShaderMaterial in md2: mt.shader = flat, func() -> void:
			for mt: ShaderMaterial in md2: mt.shader = md2[mt]])
	if OS.get_cmdline_user_args().has("--pk-cpu"):
		items = _script_items(tree)
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--pk-only="):
			var pick := a.get_slice("=", 1)
			items = items.filter(func(it: Array) -> bool: return String(it[0]).contains(pick))
	var base: Array = await _measure(tree, rid, frames * 2)
	print("[pk-audit] %s · %s · %s · 3D 缩放 %.2f · 底子 GPU %.2f ms · 渲染 CPU %.2f ms · 帧 %.2f ms · %s" % [tag, RenderingServer.get_current_rendering_method(),
		str(vp.get_visible_rect().size), s0, base[0], base[1], base[2], _info()])
	var rows: Array = []
	for it: Array in items:
		var don := 0.0
		var dcpu := 0.0
		var dfr := 0.0
		var info := ""
		for r in reps:
			var a0: Array = await _measure(tree, rid, frames)
			(it[1] as Callable).call()
			var b0: Array = await _measure(tree, rid, frames)
			if r == 0:
				info = _info()
			(it[2] as Callable).call()
			don += float(a0[0]) - float(b0[0])
			dcpu += float(a0[1]) - float(b0[1])
			dfr += float(a0[2]) - float(b0[2])
		rows.append([don / reps, dcpu / reps, dfr / reps, it[0], info])
	var by := 2 if OS.get_cmdline_user_args().has("--pk-cpu") else 0
	rows.sort_custom(func(x: Array, y: Array) -> bool: return float(x[by]) > float(y[by]))
	for r: Array in rows.slice(0, 60):
		print("[pk-audit]   省 GPU %6.2f ms · 渲染CPU %5.2f · 帧 %6.2f | %s | %s" % [r[0], r[1], r[2], r[3], r[4]])
	print("[pk-audit] END")
	# 探针结束后恢复玩家选择，避免同页回大厅仍处于测试帧率。
	preload("res://scripts/quality.gd").apply_frames()
	return {"base": base, "rows": rows}


## `--pk-cpu`：每个脚本的每帧处理（_process / _physics_process）逐个停掉，量帧时间少多少
static func _script_items(tree: SceneTree) -> Array:
	var all: Array = []
	_walk(tree.root, all)
	var by := {}
	for n: Node in all:
		var sc: Variant = n.get_script()
		var key := String((sc as Script).resource_path) if sc is Script else ""
		if sc is Script and key == "":
			key = "内嵌类 %s（父 %s）" % [n.name, n.get_parent().name if n.get_parent() != null else "-"]
		if key == "":
			key = "引擎 " + n.get_class()
		if not (n.is_processing() or n.is_physics_processing()) and key.begins_with("引擎"):
			continue
		if not (n.is_processing() or n.is_physics_processing()):
			continue
		if not by.has(key):
			by[key] = []
		(by[key] as Array).append([n, n.is_processing(), n.is_physics_processing()])
	var items: Array = []
	for key: String in by:
		var arr: Array = by[key]
		items.append(["%s ×%d" % [key.replace("res://scripts/", ""), arr.size()], func() -> void:
			for e: Array in arr:
				if is_instance_valid(e[0]):
					(e[0] as Node).set_process(false)
					(e[0] as Node).set_physics_process(false), func() -> void:
			for e: Array in arr:
				if is_instance_valid(e[0]):
					(e[0] as Node).set_process(e[1])
					(e[0] as Node).set_physics_process(e[2])])
	print("[pk-audit] 有每帧处理的节点：", by.keys().size(), " 种")
	return items


static func _drawables(n: Node) -> int:
	var k := 1 if n is GeometryInstance3D else 0
	for c: Node in n.get_children():
		k += _drawables(c)
	return k


static func _collect_groups(n: Node, out: Dictionary, prefix: String, depth: int) -> void:
	for c: Node in n.get_children():
		if not (c is Node3D) or not (c as Node3D).visible or c is Light3D or c is Camera3D:
			if not (c is Node3D) and depth < 3:
				_collect_groups(c, out, prefix, depth + 1)
			continue
		var dr := _drawables(c)
		if dr == 0:
			continue
		var gname := prefix + _group_of(String(c.name))
		if not out.has(gname):
			out[gname] = []
		(out[gname] as Array).append(c)
		if c.get_child_count() > 1 and depth < 2:
			_collect_groups(c, out, gname + "/", depth + 1)


## 谁在每帧重画界面：数 n 帧里每个 CanvasItem 发了几次 draw（网页上每重画一次，里头每个多边形都要新建一套顶点缓冲，显卡进程很吃这个）
static func draws(tree: SceneTree, n := 120) -> void:
	var cnt := {}
	var all: Array = []
	_walk(tree.root, all)
	var hooks: Array = []
	for x: Node in all:
		if x is CanvasItem:
			var ci := x as CanvasItem
			var cb := func() -> void: cnt[ci] = int(cnt.get(ci, 0)) + 1
			ci.draw.connect(cb)
			hooks.append([ci, cb])
	for _i in n:
		await tree.process_frame
	var rows: Array = []
	for h: Array in hooks:
		if not is_instance_valid(h[0]):
			continue
		var c := h[0] as CanvasItem
		c.draw.disconnect(h[1])
		if int(cnt.get(c, 0)) > 0:
			var sc := c.get_script() as Script
			rows.append([int(cnt[c]), sc.resource_path if sc != null and sc.resource_path != "" else ("内嵌类 " + _props(sc) if sc != null else c.get_class()), str(c.get_path()).right(90)])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) > int(b[0]))
	print("[pk-draws] %d 帧里重画过的界面元件 %d 个" % [n, rows.size()])
	for r: Array in rows.slice(0, 40):
		print("[pk-draws] %4d 次  %s  %s" % r)
	print("[pk-draws] END")


## 内嵌类没有路径，报它头几个变量名好认
static func _props(sc: Script) -> String:
	var out: PackedStringArray = []
	for p: Dictionary in sc.get_script_property_list():
		if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE != 0 and out.size() < 5:
			out.append(str(p["name"]))
	return "{" + ", ".join(out) + "}"


## 绘制调用花在哪：界面每个元件、3D 每组节点各藏一次，看少了几次绘制调用（只数数、不计时，别的程序抢显卡也不影响）
static func calls(lv: Node) -> void:
	var tree := lv.get_tree()
	var items: Array = []           # [名字, [节点…]]
	var all: Array = []
	_walk(tree.root, all)
	for x: Node in all:
		if x is CanvasItem and (x as CanvasItem).is_visible_in_tree():
			items.append(["界面 %s %s" % [_kind(x), str(x.get_path()).right(70)], [x]])
	var groups := {}
	for x: Node in all:
		if x is GeometryInstance3D and (x as Node3D).is_visible_in_tree():
			var par := x.get_parent()
			var k := "3D %s/%s" % [_group_of(str(par.name)) if str(par.name)[0] != "@" else _kind(par), _group_of(str(x.name)) if str(x.name)[0] != "@" else _kind(x)]
			if not groups.has(k):
				groups[k] = []
			(groups[k] as Array).append(x)
	for k: String in groups:
		items.append([k, groups[k]])
	var rows: Array = []
	var base := await _calls(tree)
	for it: Array in items:
		var hid: Array = []
		for n: Node in it[1]:
			if is_instance_valid(n) and bool(n.get("visible")):
				n.set("visible", false)
				hid.append(n)
		if hid.is_empty():
			continue
		var c := await _calls(tree)
		for n: Node in hid:
			if is_instance_valid(n):
				n.set("visible", true)
		var b2 := await _calls(tree)
		rows.append([(base + b2) / 2 - c, it[0], (it[1] as Array).size()])
		base = b2
	rows.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) > int(b[0]))
	print("[pk-calls] 一共 %d 次绘制调用" % base)
	for r: Array in rows.slice(0, 70):
		if int(r[0]) > 0:
			print("[pk-calls] %4d  %s（%d 个）" % r)
	print("[pk-calls] END")


static func _calls(tree: SceneTree) -> int:
	for _i in 4:
		await tree.process_frame
	return RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)


static func _kind(n: Node) -> String:
	var sc := n.get_script() as Script
	if sc == null:
		return n.get_class()
	return sc.resource_path.get_file() if sc.resource_path != "" else "内嵌类 " + _props(sc)


## 大块对照（网页上用：那里量不到显卡时间，只能看帧间隔）：几个大块轮流关，来回很多趟，报每块省多少毫秒 / 少多少次绘制调用
static func blocks(lv: Node, reps := 5, frames := 14) -> void:
	var tree := lv.get_tree()
	var vp := lv.get_viewport()
	var sun: Array = lv.find_children("*", "DirectionalLight3D", true, false)
	var layers: Array = tree.root.find_children("*", "CanvasLayer", true, false).filter(func(x: Node) -> bool: return (x as CanvasLayer).visible)
	var groups := {}
	var all: Array = []
	_walk(lv, all)
	for x: Node in all:
		if x is GeometryInstance3D and (x as Node3D).is_visible_in_tree():
			var k := _group_of(str(x.name))
			if str(x.get_parent().name).begins_with("Mirror"):
				k = "Mirror"
			if k == "" or k == "@":
				k = "别的"
			if not groups.has(k):
				groups[k] = []
			(groups[k] as Array).append(x)
	var items: Array = [["（什么都没关）", func(_on: bool) -> void: pass],
		["界面全藏", func(on: bool) -> void:
			for c: CanvasLayer in layers:
				if is_instance_valid(c):
					c.visible = not on],
		["投影关", func(on: bool) -> void:
			for d: DirectionalLight3D in sun:
				d.shadow_enabled = not on],
		["3D 缩放 0.5", func(on: bool) -> void: vp.scaling_3d_scale = 0.5 if on else 1.0],
		["3D 全关", func(on: bool) -> void: vp.disable_3d = on]]
	for k: String in groups:
		var arr: Array = groups[k]
		if arr.size() < 5:
			continue
		items.append(["3D " + k + "（%d 个）" % arr.size(), func(on: bool) -> void:
			for n: Node in arr:
				if is_instance_valid(n):
					(n as Node3D).visible = not on])
	var acc := {}
	for rep in reps:
		for it: Array in items:
			var fn: Callable = it[1]
			fn.call(true)
			var a := await _avg(tree, frames)
			fn.call(false)
			var b := await _avg(tree, frames)
			var e: Array = acc.get(it[0], [PackedFloat32Array(), 0, 0.0])
			var d: PackedFloat32Array = e[0]
			d.append(b.x - a.x)
			acc[it[0]] = [d, int(b.y - a.y), b.x]
	var rows: Array = []
	for k2: String in acc:
		var d2: PackedFloat32Array = acc[k2][0]
		d2.sort()
		rows.append([d2[d2.size() / 2], k2, acc[k2][1], acc[k2][2]])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
	for r: Array in rows:
		if float(r[0]) > 0.15 or int(r[2]) > 3 or str(r[1]).begins_with("（"):
			print("[pk-blocks] 省 %5.2f ms · 绘制调用 -%d · %s（底子 %.1f ms）" % [r[0], r[2], r[1], r[3]])
	print("[pk-blocks] END")


static func _avg(tree: SceneTree, n: int) -> Vector2:
	for _i in 5:
		await tree.process_frame
	var t0 := Time.get_ticks_usec()
	for _i in n:
		await tree.process_frame
	return Vector2(float(Time.get_ticks_usec() - t0) / 1000.0 / float(n), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))


## 技能特效那一摊此刻画了多少（Vfx.root 下面）：几个可见的网格 / 粒子、多少进了投影、按着色器归类。into 累加（多取几帧看平均）
static func fx_sample(into: Dictionary) -> void:
	var st: Array = [Vfx.root]
	into["n"] = int(into.get("n", 0)) + 1
	into["roots"] = int(into.get("roots", 0)) + Vfx.root.get_child_count()
	while not st.is_empty():
		var n: Node = st.pop_back()
		if n is Node3D and not (n as Node3D).visible:
			continue
		for c: Node in n.get_children():
			st.append(c)
		if not (n is GeometryInstance3D):
			continue
		var gi := n as GeometryInstance3D
		var surf := 1
		var mat: Material = gi.material_override
		if gi is MeshInstance3D and (gi as MeshInstance3D).mesh != null:
			surf = maxi(1, (gi as MeshInstance3D).mesh.get_surface_count())
			if mat == null:
				mat = (gi as MeshInstance3D).get_active_material(0)
		var nm := gi.get_class()
		if mat is ShaderMaterial and (mat as ShaderMaterial).shader != null:
			nm += " " + (mat as ShaderMaterial).shader.resource_path.get_file()
		elif mat is BaseMaterial3D:
			nm += " std" + ("·受光" if (mat as BaseMaterial3D).shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED else "") + ("·透明" if (mat as BaseMaterial3D).transparency != 0 else "·不透明")
		elif mat != null:
			nm += " " + mat.get_class()
		if gi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			nm += " 【投影】"
			into["cast"] = int(into.get("cast", 0)) + surf
		if gi.material_overlay != null:
			surf *= 2
			nm += " +overlay"
		into["draws"] = int(into.get("draws", 0)) + surf
		var g: Dictionary = into.get("g", {})
		g[nm] = int(g.get(nm, 0)) + surf
		into["g"] = g


static func fx_print(into: Dictionary) -> void:
	var n := maxf(1.0, float(into.get("n", 1)))
	print("[pk-fx] 平均：特效根 %.0f 个 · 网格 %.0f · 进投影 %.0f" % [float(into.get("roots", 0)) / n, float(into.get("draws", 0)) / n, float(into.get("cast", 0)) / n])
	var g: Dictionary = into.get("g", {})
	var ks: Array = g.keys()
	ks.sort_custom(func(a: String, b: String) -> bool: return int(g[a]) > int(g[b]))
	for k: String in ks.slice(0, 24):
		print("[pk-fx] %6.1f  %s" % [float(g[k]) / n, k])
