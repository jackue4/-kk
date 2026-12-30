extends "res://_tasks/weapon_skin/sheet.gd"
## 只含特效的真机压测（没有城市、怪和联机，不能当整局帧率）。网页包里跑完把结果发回开包的本机服务。
## 每段先放掉 0.4 秒再量 2.6 秒。满载 = 同屏名额全占满（手机 5 刀 + 9 道剑气 + 2 个命中，见 ws_stage.gd），实战到不了这么密。

const HeroFx := preload("res://scripts/hero_fx.gd")

var _ms: Array[float] = []
var _on := false
var _last := 0
var _rows: Array = []


func _ready() -> void:
	Vfx.lite = not OS.get_cmdline_user_args().has("--full")
	world = Node3D.new()
	add_child(world)
	Vfx.root = world
	cam = Camera3D.new()
	cam.fov = 60.0
	world.add_child(cam)
	cam.current = true
	_scene(false)
	_last = Time.get_ticks_usec()
	_go.call_deferred()


func _process(_dt: float) -> void:
	var now := Time.get_ticks_usec()
	if _on:
		_ms.append(float(now - _last) / 1000.0)
	_last = now


func _phase(tag: String, step: Callable, sec := 2.6) -> void:
	var first := 0.0
	var script := 0.0
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 400:
		var a := Time.get_ticks_usec()
		step.call()
		script = maxf(script, float(Time.get_ticks_usec() - a) / 1000.0)
		await get_tree().process_frame
		first = maxf(first, float(Time.get_ticks_usec() - a) / 1000.0)
	_ms.clear()
	_on = true
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		step.call()
		await get_tree().process_frame
	_on = false
	var s := _ms.duplicate()
	s.sort()
	var sum := 0.0
	for v in s:
		sum += v
	var n := s.size()
	var row := {"段": tag, "帧率": snappedf(1000.0 * n / sum, 0.1), "平均": snappedf(sum / n, 0.01), "p95": snappedf(s[int(n * 0.95)], 0.1), "p99": snappedf(s[int(n * 0.99)], 0.1), "最长": snappedf(s[n - 1], 0.1), "首次最长": snappedf(first, 0.1), "其中脚本": snappedf(script, 0.1), "绘制": int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))}
	_rows.append(row)
	print("[bench] ", JSON.stringify(row))


func _fill(k: int) -> void:
	var f := Vector3.FORWARD
	for i in 24:
		var x := (float(i % 8) - 3.5) * 0.7
		var at := Vector3(x, 1.2 + 0.1 * (i % 3), -1.0 - 0.4 * (i % 5))
		if i < 8:
			Stage.cut(at, f, Vector3(1, 0.4, 0).normalized(), 2.6, i % 4, k, true)
		elif i < 20:
			Stage.fly(at, f, Vector3(0.8, 0.5, 0).normalized(), 1.9, k, true, 30.0 + i, 46.0, 1.5)
		else:
			Stage.burst(at + f * 3.0, f, Vector3(0.8, 0.5, 0).normalized(), 1.8, k, true)


func _go() -> void:
	await get_tree().create_timer(1.0).timeout
	var none := func() -> void: pass
	await _phase("空场", none)
	# 走游戏入场预热同一套样本和摆法，看它有没有把第一次用的编译卡顿吃掉
	var holder := Node3D.new()
	world.add_child(holder)
	var side := cam.global_basis.x
	var spot := cam.global_position - cam.global_basis.z * 5.0
	var wi := 0
	for list: Callable in [Stage.warm_nodes, Charge.warm_nodes, Charge.warm_nodes.bind([Charge.Kind.FIST])]:
		var ns: Array = list.call()
		wi = HeroFx._warm_place(ns, holder, spot, side, wi)
	await _phase("预热", none, 1.0)
	holder.queue_free()
	var clock := {"t": 0, "n": 0}
	var solo := func() -> void:
		if Time.get_ticks_msec() - int(clock.t) > 260:
			clock.t = Time.get_ticks_msec()
			clock.n += 1
			Stage.cut(Vector3(0, 1.2, -1.3), Vector3.FORWARD, Vector3(1, 0.4, 0).normalized(), 2.6, int(clock.n) % 4, int(clock.n) % 8, true)
			Stage.fly(Vector3(0, 1.2, -1.6), Vector3.FORWARD, Vector3(0.8, 0.5, 0).normalized(), 1.9, int(clock.n) % 8, true, 62.0, 46.0, 1.5)
	await _phase("一个人连招", solo, 4.0)
	for k in 8:
		await _phase("满载 " + str(WS.ORDER[k]), _fill.bind(k), 2.0)
	var s := Stage.stage()
	_clear(s)
	var who := Node3D.new()
	world.add_child(who)
	for k in 3:
		var hold := {"fx": null, "t": Time.get_ticks_msec()}
		var charge := func() -> void:
			hold.fx = Charge.step(hold.fx, who, k, true, clampf(float(Time.get_ticks_msec() - int(hold.t)) / 700.0, 0.0, 1.0), false)
		await _phase("蓄力 " + ["拳", "剑", "觉醒剑"][k], charge, 2.0)
		Charge.drop(hold.fx)
	await _phase("空场收尾", none, 1.5)
	var size := get_viewport().get_visible_rect().size
	var info := {"显卡": RenderingServer.get_video_adapter_name(), "渲染": RenderingServer.get_current_rendering_method(), "窗口": str(DisplayServer.window_get_size()), "画布": str(size), "手机档": Vfx.lite, "刷新": DisplayServer.screen_get_refresh_rate(), "行": _rows}
	var text := JSON.stringify(info)
	print("[bench] 完 ", text)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("fetch('/report',{method:'POST',body:%s})" % JSON.stringify(text))
	else:
		get_tree().quit()
