extends SceneTree
# 只替代图形节点和关卡地面；操作入队、延迟挖洞、格心判定和冷却走实际脚本。
const City := preload("res://scripts/city/city_dk.gd")
const World := preload("res://scripts/destruct_kit/dk_world.gd")
const Grid := preload("res://scripts/destruct_kit/dk_grid.gd")
const Wreck := preload("res://scripts/boss_kit/bk_wreck.gd")
const Dx := preload("res://scripts/destruct.gd")
var failed := false


class FloorStub extends Node3D:
	var calls := 0
	var net: Node

	func floor_at(_x: float, _z: float, _y := 0.0) -> float:
		return 8.0

	func ground(_x: float, _z: float) -> float:
		return 0.0

	func dx_city_blast(_p: Vector3, _r: float, _power: float, _dir: Vector3, _opts: Dictionary) -> bool:
		calls += 1
		return true


class ProbeWorld extends World:
	func _ready() -> void:
		set_process(false)
		for i in BUCKETS:
			_buckets.append([])


func check(ok: bool, why: String) -> void:
	if not ok:
		failed = true
		push_error(why)


func _initialize() -> void:
	_run.call_deferred()


func grid() -> Grid:
	var g := Grid.new()
	g.r_w = 8
	g.r_h = 8
	g.raster.resize(128)
	for i in 64:
		g.raster.encode_u16(2 * i, 1)
	g.p_base = PackedFloat32Array([0, 0])
	g.p_top = PackedFloat32Array([0, 8])
	g.p_floor = PackedFloat32Array([0, 3])
	g.p_bld = PackedInt32Array([0, 1])
	g.p_style = PackedInt32Array([0, 0])
	g.b_top = PackedFloat32Array([0, 8])
	g.b_rect = PackedInt32Array([0, 0, 0, 0, 0, 0, 7, 7])
	g.setup()
	return g


func _replay(delayed: bool) -> PackedInt64Array:
	var city := City.new()
	var w := ProbeWorld.new()
	w.g = grid()
	root.add_child(w)
	city.dk = w
	w.blast_budget_us = 0 if delayed else 1000000
	var c := Vector3(7, 7, 7)
	check(city.begin_replay(7, 0, 0), "基线绑定失败")
	check(not city.begin_replay(8, 0, 0), "重复基线替换种子")
	check(city.replay_blast(1, 45, c, 2, 1, Vector3.ZERO, true), "第一炸失败")
	check(not city.replay_blast(1, 45, c, 2, 1, Vector3.ZERO, true), "重放重复")
	check(not city.replay_blast(4, 44, c, 2, 1, Vector3.ZERO, true), "旧步抢占序号")
	check(not city.replay_blast(4, 45, c, NAN, 1, Vector3.ZERO, true), "非法半径")
	check(not city.replay_blast(4, 45, Vector3(576, 0, 0), 2, 1, Vector3.ZERO, true), "越界爆点")
	w.blast_budget_us = 1000000
	check(city.replay_blast(4, 45, c, 2, 1, Vector3.ZERO, true), "比例和截断占号后不能重放")
	if delayed:
		check(w.blasts_pending() == 2, "新帧插队")
		w._drain_blasts()
	check(w.g.op_s == PackedInt32Array([334074643, 74338374]), "与服务端种子不符")
	var key := Grid.key(0, 0, 0)
	var gone := (1 << 47) | (1 << 59) | (1 << 62) | (1 << 63)
	check(int(w.g.lat.get(key, -1)) == ~gone, "格心边界或高 32 位丢失")
	check(w.g.integrity(1, 0) == 0.9375, "重复损失承重")
	check(Grid._replay_span(c, 1.99, 0, 0, 0) == 1 << 63, "厘米阈值错误")
	var result := w.g.ensure(key)
	check(result.size() == 48 and int(w.g.applied[key]) == 2, "补挖操作未生效")
	w.free()
	city.free()
	return result


func _run() -> void:
	check(City.replay_seed(0xffffffff, 0xffffffff) == 749603421, "最大序号不一致")
	var direct := _replay(false)
	check(direct == _replay(true), "延迟重放洞形不一致")
	var lv := FloorStub.new()
	root.add_child(lv)
	Vfx.root = lv
	Dx.attach(lv)
	var opts := {"quiet": true}
	check(Dx.blast(Vector3.ZERO, 2, 1, Vector3.ZERO, opts), "本地爆点未触发")
	paused = true
	await process_frame
	await process_frame
	check(Dx._clock.micros() == 0, "暂停仍推进合并窗口")
	paused = false
	Dx._clock._physics_process(0.2)
	Dx.blast(Vector3.ZERO, 2, 1, Vector3.ZERO, opts)
	check(lv.calls == 1, "合并窗口边界错误")
	Dx._clock._physics_process(0.05)
	Dx.blast(Vector3.ZERO, 2, 1, Vector3.ZERO, opts)
	check(lv.calls == 2, "本地合并未过期")
	var w := Wreck.new()
	w.level = lv
	lv.add_child(w)
	check(w.set_simulation_tick(100), "时钟初始化失败")
	check(w.hit(Vector3.ZERO, 2, 1, Vector3.ZERO), "首次拆楼失败")
	w._physics_process(10.0)
	check(w.set_simulation_tick(113) and not w.set_simulation_tick(112), "回退时钟")
	check(not w.hit(Vector3.ZERO, 2, 1, Vector3.ZERO), "冷却提前结束")
	check(w.set_simulation_tick(114) and w.hit(Vector3.ZERO, 2, 1, Vector3.ZERO), "第十四步不能拆楼")
	Dx.detach(lv)
	Vfx.root = null
	lv.free()
	print("PF53B ", "FAIL" if failed else "PASS", " seeds=334074643,74338374 remaining=60/64 cooldown=14")
	quit(1 if failed else 0)
