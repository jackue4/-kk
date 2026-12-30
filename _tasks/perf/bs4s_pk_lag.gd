extends SceneTree
## 稳帧：手机上显卡每帧都慢一点时要自己收画面。godot --headless --path . -s res://_tasks/perf/bs4s_pk_lag.gd
## 只喂帧间隔，不看画面。
const Perf := preload("res://scripts/perf_kit/pk_level.gd")
const Quality := preload("res://scripts/quality.gd")

var bad := 0


func _initialize() -> void:
	_run.call_deferred()


func _case(label: String, tier: int, ms: float, busy: float, secs: float, want: Callable, calm := false, from := 0, miss := 0) -> void:
	var host := Node3D.new()
	root.add_child(host)
	var sun := DirectionalLight3D.new()
	host.add_child(sun)
	var pk := Perf.new()
	pk.opts = {"tier": tier, "sun": sun}
	host.add_child(pk)
	pk.set_process(false)
	pk._calm = calm
	pk._t = 100.0
	pk._go(from, "测试")
	var k := 0
	var left := secs * 1000.0
	while left > 0.0:
		pk._busy = busy
		# miss：每隔这么多帧漏一次屏幕刷新（120 Hz 屏上是 25 毫秒）
		k += 1
		var one := 25.0 if miss > 0 and k % miss == 0 else ms
		pk._govern(one)
		pk._t += one * 0.001
		left -= one
	var names: Array = []
	for i: int in pk._stack:
		names.append(pk._steps[i][0])
	var good: bool = want.call(pk.lv, names)
	if not good:
		bad += 1
	print(("过  " if good else "错  "), label, " → 第 ", pk.lv, " 档 ", names)
	host.free()


func _run() -> void:
	await process_frame
	Quality._id = "auto"
	var none := func(lv: int, _n: Array) -> bool: return lv == 0
	_case("手机 19.5 毫秒，头一秒只收一档", 2, 19.5, 11.0, 1.1, func(lv: int, _n: Array) -> bool: return lv == 1)
	_case("手机 19.5 毫秒、显卡慢，第二秒收到分辨率", 2, 19.5, 11.0, 2.1, func(_lv: int, n: Array) -> bool: return n.has("3D 分辨率 ×0.85") and not n.has("3D 分辨率 ×0.7"))
	_case("手机 17.8 毫秒，一秒只收一档", 2, 17.8, 10.0, 1.1, func(lv: int, _n: Array) -> bool: return lv == 1)
	_case("手机 16.7 毫秒不动", 2, 16.7, 10.0, 10.0, none)
	_case("手机 17.2 毫秒（一秒掉一两帧）不动", 2, 17.2, 10.0, 10.0, none)
	_case("手机 19.5 毫秒但主线程占满，不走这条", 2, 19.5, 18.5, 3.0, none)
	_case("电脑 19.5 毫秒不动", 0, 19.5, 11.0, 5.0, none)
	_case("弱机按 30 帧算，19.5 毫秒不动", 2, 19.5, 11.0, 5.0, none, true)
	_case("手机稳 60、每秒漏一次刷新，收过的要放回来", 2, 16.67, 8.0, 34.0, none, false, 6, 60)
	_case("手机稳 60、每秒漏两次刷新，也放得回来", 2, 16.67, 8.0, 34.0, none, false, 6, 30)
	_case("手机每秒漏四次，说明还吃力，不放", 2, 16.67, 8.0, 34.0, func(lv: int, _n: Array) -> bool: return lv == 6, false, 6, 15)
	_case("电脑每秒漏一次，照旧规矩不放", 0, 16.67, 8.0, 20.0, func(lv: int, _n: Array) -> bool: return lv == 6, false, 6, 60)
	print("BS4S PK ", "通过" if bad == 0 else "没过 %d 项" % bad)
	quit(0 if bad == 0 else 1)
