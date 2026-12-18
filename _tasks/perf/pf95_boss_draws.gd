extends SceneTree
## PF-95 Boss 战绘制归因探针（窗口跑，不能 headless；主控跑）。自检代码只放 _tasks/，不进导出包。
## 走正常流程进涩谷打 Boss（借 city_boot 的 --city-web-perf 自动流程），Boss 进入 FIGHT 后每 0.5 s 抽样一次：
## 遍历场景里所有可见、在视锥内的 GeometryInstance3D（含 GPU 粒子），按「最近的带脚本祖先的脚本文件名」归类，
## 记表面数（≈ 可见趟绘制次数）、投影的表面数（阴影趟候选）、实例数；同时记引擎的绘制次数 / 三角形数。
## 用法（在 游戏源码/ 下）：
##   godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 -s res://_tasks/perf/pf95_boss_draws.gd -- --max-lv --web-tier --touch --city-web-perf --cwp-secs=2 --cwp-settle=0.5
## 输出：PF95 CAT 行（按平均表面数排序）、PF95 ENGINE 行，末行 PF95 RESULT。

const MAIN_SCENE := "res://scenes/main.tscn"
var _done_flag := false
var _acc := {}
var _samples := 0
var _eng_draw: Array[float] = []
var _eng_prims: Array[float] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		_done("pass=false reason=headless")
		return
	if change_scene_to_file(MAIN_SCENE) != OK:
		_done("pass=false reason=scene")
		return
	var dir: Node = null
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 600_000:
		await process_frame
		var m := current_scene
		if m == null or not is_instance_valid(m):
			continue
		var lv: Node = m.get("level")
		if lv == null or not is_instance_valid(lv):
			continue
		dir = lv.get_node_or_null("CityBoss")
		if dir != null and int(dir.get("state")) == 2:
			break
	if dir == null or int(dir.get("state")) != 2:
		_done("pass=false reason=no_fight")
		return
	await create_timer(2.0, true, false, true).timeout
	var t1 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t1 < 20_000 and is_instance_valid(dir) and int(dir.get("state")) == 2:
		_sample()
		await create_timer(0.5, true, false, true).timeout
	if _samples == 0:
		_done("pass=false reason=no_samples")
		return
	var rows: Array = []
	for k: String in _acc:
		var r: Dictionary = _acc[k]
		rows.append([k, float(r["surf"]) / _samples, float(r["shadow"]) / _samples, float(r["inst"]) / _samples, float(r["max_surf"])])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1]) + float(a[2]) > float(b[1]) + float(b[2]))
	for r: Array in rows.slice(0, 30):
		print("PF95 CAT %-48s surf_avg=%6.1f shadow_avg=%6.1f inst_avg=%6.1f surf_max=%d" % [r[0], r[1], r[2], r[3], int(r[4])])
	print("PF95 ENGINE samples=%d draws_avg=%.1f draws_max=%.0f prims_avg=%.0f" % [_samples, _avg(_eng_draw), _eng_draw.max(), _avg(_eng_prims)])
	_done("pass=true samples=%d" % _samples)


func _sample() -> void:
	var cam := root.get_camera_3d()
	if cam == null:
		return
	_samples += 1
	_eng_draw.append(float(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	_eng_prims.append(float(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
	var planes := cam.get_frustum()
	var seen := {}
	var stack: Array[Node] = [current_scene]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		var gi := n as GeometryInstance3D
		if gi == null or not gi.is_visible_in_tree():
			continue
		var box := gi.global_transform * gi.get_aabb()
		var dist := box.get_center().distance_to(cam.global_position)
		if (gi.visibility_range_begin > 0.0 and dist < gi.visibility_range_begin) or (gi.visibility_range_end > 0.0 and dist >= gi.visibility_range_end):
			continue
		var surf := 1
		var mi := gi as MeshInstance3D
		if mi != null:
			if mi.mesh == null:
				continue
			surf = mi.mesh.get_surface_count()
		var mmi := gi as MultiMeshInstance3D
		if mmi != null:
			if mmi.multimesh == null or mmi.multimesh.mesh == null or mmi.multimesh.visible_instance_count == 0:
				continue
			surf = mmi.multimesh.mesh.get_surface_count()
		var inside := _in_frustum(box, planes)
		var key := _key(gi)
		if not _acc.has(key):
			_acc[key] = {"surf": 0, "shadow": 0, "inst": 0, "max_surf": 0}
		if not seen.has(key):
			seen[key] = 0
		var r: Dictionary = _acc[key]
		if inside:
			r["surf"] = int(r["surf"]) + surf
			r["inst"] = int(r["inst"]) + 1
			seen[key] = int(seen[key]) + surf
		if gi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and dist < 120.0:
			r["shadow"] = int(r["shadow"]) + surf
	for k: String in seen:
		var r: Dictionary = _acc[k]
		r["max_surf"] = maxi(int(r["max_surf"]), int(seen[k]))


## 归类：最近的带脚本的祖先（含自己）的脚本文件名 + 节点类；城市楼格 / 地面按名字前缀单列
func _key(gi: GeometryInstance3D) -> String:
	var nm := String(gi.name)
	var n: Node = gi
	while n != null:
		var sc := n.get_script() as Script
		if sc != null and sc.resource_path != "":
			var base := sc.resource_path.get_file().get_basename()
			if base.begins_with("city_world") or base == "city_props":
				if nm.begins_with("T"):
					return base + ":bldg_tile"
				if nm.begins_with("G"):
					return base + ":ground"
				if nm.begins_with("F"):
					return base + ":far_group"
			return base + ":" + gi.get_class()
		n = n.get_parent()
	return "noscript:" + gi.get_class()


static func _in_frustum(box: AABB, planes: Array[Plane]) -> bool:
	for p: Plane in planes:
		# Godot 的视锥平面法线朝外：包围盒最靠里的角都在平面外侧就剔除
		var inner := box.position
		if p.normal.x < 0.0:
			inner.x += box.size.x
		if p.normal.y < 0.0:
			inner.y += box.size.y
		if p.normal.z < 0.0:
			inner.z += box.size.z
		if p.is_point_over(inner):
			return false
	return true


static func _avg(a: Array[float]) -> float:
	if a.is_empty():
		return 0.0
	var s := 0.0
	for x: float in a:
		s += x
	return s / a.size()


func _done(msg: String) -> void:
	if _done_flag:
		return
	_done_flag = true
	print("PF95 RESULT " + msg)
	quit()
