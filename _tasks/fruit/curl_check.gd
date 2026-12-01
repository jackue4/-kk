extends SceneTree
## 无界面小查（2026-11-30 用户报「飞龙缩成一团卡住」）：喂几种龙头运动给 dragon_serpent，量龙身摊开的程度
##   spread = 龙头到龙尾直线距离 / 龙长（正常游 / 悬停 ≥ 0.5；缩成一团 ≈ 0.1）
## 跑：Godot --headless --path . --script res://_tasks/fruit/curl_check.gd
const DragonBody := preload("res://scripts/heroes/dragon_body.gd")

func _spread(s: Node3D) -> float:
	var pts: PackedVector3Array = s.get("_pts")
	return pts[0].distance_to(pts[pts.size() - 1]) / float(s.get("length_m"))

## 尾巴在不在头「后面」：(尾 − 头) · 方向 < 0 记 1，否则 0（返回最后一帧）
func _behind(s: Node3D, d: Vector3) -> bool:
	var pts: PackedVector3Array = s.get("_pts")
	return (pts[pts.size() - 1] - pts[0]).dot(d) < 0.0

func _run(nm: String, len_m: float, secs: float, head_fn: Callable, facing_fn := Callable(), check_dir := Vector3.ZERO) -> float:
	var s: Node3D = DragonBody.make_serpent(len_m)
	root.add_child(s)
	s.top_level = true
	s.call("reset", head_fn.call(0.0), Vector3.FORWARD)
	var dt := 1.0 / 60.0
	var t := 0.0
	var worst := 9.0
	while t < secs:
		t += dt
		s.call("drive", head_fn.call(t), Vector3.UP, facing_fn.call(t) if facing_fn.is_valid() else Vector3.ZERO)
		s.call("_process", dt)
		worst = minf(worst, _spread(s))
	var fin := _spread(s)
	var bh := ""
	if check_dir != Vector3.ZERO:
		bh = "  tail behind %s" % str(_behind(s, check_dir))
		if not _behind(s, check_dir):
			fin = -1.0
	print("%-28s len %4.1f  %5.1fs  spread end %.2f  worst %.2f  cuts %d%s" % [nm, len_m, secs, fin, worst, int(s.get("untangled")), bh])
	s.queue_free()
	return fin

func _init() -> void:
	await process_frame
	var c := Vector3(0, 5, 0)
	var bad := 0
	# 驭龙悬停：_flight 里 v.y += sin(clock*1.6)*0.55 → 位移振幅 0.34 米
	if _run("ride hover bob", 22.0, 60.0, func(t: float) -> Vector3: return c + Vector3.UP * (0.55 / 1.6) * -cos(t * 1.6)) < 0.5: bad += 1
	# 顶着墙 / 卡住：龙头原地小幅乱抖
	if _run("ride jitter on wall", 22.0, 20.0, func(t: float) -> Vector3: return c + Vector3(sin(t * 37.0) * 0.25, sin(t * 23.0) * 0.2, cos(t * 29.0) * 0.25)) < 0.5: bad += 1
	# 原地小圈（半径 1 米、慢）
	if _run("small circle r1", 22.0, 20.0, func(t: float) -> Vector3: return c + Vector3(cos(t * 2.0), 0, sin(t * 2.0))) < 0.3: bad += 1
	# 飞龙：贴近目标慢慢绕（半径 0.8 米）
	if _run("summon tight orbit", 15.0, 20.0, func(t: float) -> Vector3: return c + Vector3(cos(t * 2.5) * 0.8, 0, sin(t * 2.5) * 0.8)) < 0.3: bad += 1
	# 来回直线（扑咬 / 后坐来回）
	if _run("back-forth 2m", 15.0, 20.0, func(t: float) -> Vector3: return c + Vector3(sin(t * 3.0) * 2.0, 0, 0)) < 0.3: bad += 1
	# 飞龙冲撞那种：直着游 2 秒，突然掉头 160° 以 25 米 / 秒冲回去 1 秒 → 尾巴应在头后面（相对新走向）
	var flip_dir := Vector3(-0.94, 0.0, 0.34).normalized()
	if _run("summon flip-back ram", 15.0, 3.0, func(t: float) -> Vector3:
			return c + (Vector3.FORWARD * 12.0 * t if t < 2.0 else Vector3.FORWARD * 24.0 + flip_dir.rotated(Vector3.UP, 0.0) * 0.0 + (Vector3.FORWARD * -1.0).rotated(Vector3.UP, 0.35) * 25.0 * (t - 2.0)),
			Callable(), (Vector3.FORWARD * -1.0).rotated(Vector3.UP, 0.35)) < 0.3: bad += 1
	# 驭龙后坐：朝前游，龙头朝前往后退 1.8 米再接着往前 → 尾巴仍在后面（相对朝向）
	if _run("ride recoil w/ facing", 22.0, 3.0, func(t: float) -> Vector3:
			var x := 10.0 * t
			if t > 1.5 and t < 1.75: x = 15.0 - (t - 1.5) * 7.2
			elif t >= 1.75: x = 13.2 + (t - 1.75) * 10.0
			return c + Vector3.FORWARD * x,
			func(_t: float) -> Vector3: return Vector3.FORWARD, Vector3.FORWARD) < 0.5: bad += 1
	# 对照：正常直线游
	_run("straight cruise", 22.0, 5.0, func(t: float) -> Vector3: return c + Vector3.FORWARD * 22.0 * t)
	print("[curl] bad=%d" % bad)
	quit(bad)
