extends SceneTree
## PF-94 主城绘制归因探针（窗口跑，不能 headless；主控跑）。自检代码只放 _tasks/，不进导出包。
## 开主城 → 等进场稳定 → 在两个朝向各量一次：
##   1. 整体读数：可见趟 / 阴影趟绘制次数、三角形数（视口 render_info，取 12 帧中位数）。
##   2. 逐组隐藏：把主城（hub）和 main 下的每个 3D 子节点依次藏起来，量少了多少绘制 / 三角形，再恢复。
##      占比最大的前 5 组再往下拆一层（同法）。
## 用法（在 游戏源码/ 下）：
##   godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 -s res://_tasks/perf/pf94_hub_draws.gd -- --web-tier --touch --max-lv
## 输出：PF94 BASE / PF94 GROUP / PF94 SUB 行，末行 PF94 RESULT。

const MAIN_SCENE := "res://scenes/main.tscn"
var _done_flag := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		_done("pass=false reason=headless")
		return
	if change_scene_to_file(MAIN_SCENE) != OK:
		_done("pass=false reason=scene")
		return
	var m: Node = null
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 300_000:
		await process_frame
		m = current_scene
		if m == null or not is_instance_valid(m) or m.get("hub") == null:
			continue
		var fade: Variant = (m.get("level_ui") as Node).get("_fade") if m.get("level_ui") != null else null
		var player: Node = m.get("player")
		if not bool(m.get("_switching")) and m.get("level") == null and player != null and player.process_mode == Node.PROCESS_MODE_INHERIT \
				and fade is ColorRect and (fade as ColorRect).color.a < 0.02:
			break
	if m == null or m.get("hub") == null:
		_done("pass=false reason=no_hub")
		return
	await _settle(6.0)
	var hub: Node = m.get("hub")
	var cam: Node = m.get("cam")
	var views := [["spawn", -1.0], ["back", PI]]
	for v: Array in views:
		var tag: String = v[0]
		if float(v[1]) >= 0.0 and cam != null and cam.has_method("snap"):
			var yaw := float(cam.get("yaw")) if cam.get("yaw") != null else 0.0
			cam.call("snap", yaw + float(v[1]), -0.2, 7.0)
			await _settle(1.5)
		var base := await _measure()
		print("PF94 BASE %s %s" % [tag, JSON.stringify(base)])
		var groups: Array = []
		for parent: Node in [hub, m]:
			for c: Node in parent.get_children():
				if c == hub or not (c is Node3D) or not (c as Node3D).visible:
					continue
				var d := await _delta(c as Node3D, base)
				d["name"] = ("hub/" if parent == hub else "main/") + String(c.name)
				d["node"] = c
				groups.append(d)
		groups.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["prims"]) + 2000 * int(a["draws"]) > int(b["prims"]) + 2000 * int(b["draws"]))
		for g: Dictionary in groups:
			if int(g["draws"]) <= 0 and int(g["prims"]) <= 0:
				continue
			print("PF94 GROUP %s %-40s draws=%d (vis %d / sh %d) prims=%d nodes=%d" % [tag, g["name"], g["draws"], g["vis"], g["sh"], g["prims"], _count3d(g["node"])])
		var top := 0
		for g: Dictionary in groups:
			if top >= 5:
				break
			top += 1
			var node: Node = g["node"]
			var subs: Array = []
			for c: Node in node.get_children():
				if not (c is Node3D) or not (c as Node3D).visible:
					continue
				var d := await _delta(c as Node3D, base)
				d["name"] = String(g["name"]) + "/" + String(c.name)
				subs.append(d)
			subs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["prims"]) + 2000 * int(a["draws"]) > int(b["prims"]) + 2000 * int(b["draws"]))
			var shown := 0
			for s: Dictionary in subs:
				if shown >= 8 or (int(s["draws"]) <= 0 and int(s["prims"]) <= 0):
					break
				shown += 1
				print("PF94 SUB %s %-52s draws=%d (vis %d / sh %d) prims=%d" % [tag, s["name"], s["draws"], s["vis"], s["sh"], s["prims"]])
	_done("pass=true")


func _measure() -> Dictionary:
	var vp := root
	var vis: Array[float] = []
	var sh: Array[float] = []
	var pr: Array[float] = []
	var fr: Array[float] = []
	for i in 12:
		await process_frame
		vis.append(float(vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)))
		sh.append(float(vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)))
		pr.append(float(vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
				+ vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)))
		fr.append(float(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	return {"vis": _med(vis), "sh": _med(sh), "prims": _med(pr), "total_draws": _med(fr)}


func _delta(n: Node3D, base: Dictionary) -> Dictionary:
	n.visible = false
	await process_frame
	await process_frame
	var r := await _measure()
	n.visible = true
	await process_frame
	var dv := int(float(base["vis"]) - float(r["vis"]))
	var ds := int(float(base["sh"]) - float(r["sh"]))
	return {"vis": dv, "sh": ds, "draws": dv + ds, "prims": int(float(base["prims"]) - float(r["prims"]))}


func _count3d(n: Node) -> int:
	var k := 0
	var stack: Array[Node] = [n]
	while not stack.is_empty():
		var x: Node = stack.pop_back()
		if x is GeometryInstance3D:
			k += 1
		stack.append_array(x.get_children())
	return k


static func _med(a: Array[float]) -> float:
	var b := a.duplicate()
	b.sort()
	return b[b.size() / 2] if not b.is_empty() else 0.0


func _settle(sec: float) -> void:
	await create_timer(sec, true, false, true).timeout
	await process_frame
	await process_frame


func _done(msg: String) -> void:
	if _done_flag:
		return
	_done_flag = true
	print("PF94 RESULT " + msg)
	quit()
