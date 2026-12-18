extends SceneTree
## PF-97 界面绘制归因探针（窗口跑，不能 headless；主控跑）。自检代码只放 _tasks/，不进导出包。
## 开主城（可选 --pf97-city 进涩谷）→ 稳定后量总绘制次数 → 逐个 CanvasLayer 隐藏量差值 → 占比最大的前 4 层再逐个子控件隐藏量差值。
## 用法（在 游戏源码/ 下）：
##   godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 -s res://_tasks/perf/pf97_ui_draws.gd -- --web-tier --touch --max-lv
## 输出：PF97 BASE / PF97 LAYER / PF97 CTRL 行，末行 PF97 RESULT。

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
		if not bool(m.get("_switching")) and m.get("level") == null and player != null and player.process_mode == Node.PROCESS_MODE_INHERIT 				and fade is ColorRect and (fade as ColorRect).color.a < 0.02:
			break
	if m == null:
		_done("pass=false reason=no_hub")
		return
	await _settle(6.0)
	var base := await _measure()
	print("PF97 BASE %s" % JSON.stringify(base))
	var layers: Array = []
	var stack: Array[Node] = [m]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if n is CanvasLayer and (n as CanvasLayer).visible:
			var cl := n as CanvasLayer
			cl.visible = false
			await process_frame
			await process_frame
			var r := await _measure()
			cl.visible = true
			await process_frame
			layers.append({"node": cl, "path": str(m.get_path_to(cl)), "draws": int(float(base["total_draws"]) - float(r["total_draws"]))})
	layers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["draws"]) > int(b["draws"]))
	for l: Dictionary in layers:
		print("PF97 LAYER %-50s draws=%d layer=%d" % [l["path"], l["draws"], (l["node"] as CanvasLayer).layer])
	var top := 0
	for l: Dictionary in layers:
		if top >= 4 or int(l["draws"]) <= 2:
			break
		top += 1
		var rows: Array = []
		await _walk(l["node"] as Node, base, rows, 0)
		rows.sort_custom(func(a: Array, b: Array) -> bool: return int(a[1]) > int(b[1]))
		for r: Array in rows.slice(0, 45):
			print("PF97 CTRL %-70s draws=%d depth=%d class=%s" % [r[0], r[1], r[2], r[3]])
	_done("pass=true total=%d" % int(base["total_draws"]))


## 逐个子 CanvasItem 隐藏量差值；差值 ≥ 6 的再往下拆一层（最多 3 层）
func _walk(n: Node, base: Dictionary, rows: Array, depth: int) -> void:
	for c: Node in n.get_children():
		var ci := c as CanvasItem
		if ci == null or not ci.visible:
			continue
		ci.visible = false
		await process_frame
		await process_frame
		var r := await _measure()
		ci.visible = true
		await process_frame
		var d := int(float(base["total_draws"]) - float(r["total_draws"]))
		if d <= 0:
			continue
		var scr := ci.get_script() as Script
		var own := ci.get_class() + ("(" + scr.resource_path.get_file() + ")" if scr != null else "") + " kids=%d" % ci.get_child_count()
		if ci is Label:
			own += " text=" + (ci as Label).text.left(12)
		rows.append([str(current_scene.get_path_to(ci)), d, depth, own])
		if d >= 4 and depth < 4:
			await _walk(ci, base, rows, depth + 1)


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
	print("PF97 RESULT " + msg)
	quit()
