extends SceneTree
## PF-115：主控用 --headless --script res://_tasks/perf/pf115_quality_pk.gd 运行。
## 只替换内存中的选档输入，避免触碰玩家存档。通过节点属性检查，无需画面或帧时采样。

const Quality := preload("res://scripts/quality.gd")
const MemTier := preload("res://scripts/mem_tier.gd")
const Perf := preload("res://scripts/perf_kit/pk_level.gd")


class Host extends Node:
	var touch: Node
	var height := 900.0

	# 向与主场景相同的入口提交模拟高度，避免无窗口时系统固定返回同一个尺寸。
	func _fit_3d_scale() -> void:
		Quality.set_scale_base(get_viewport(), float(get_meta("debug_quality_scale", 720.0 / height)))


class Level extends Node:
	var sun := DirectionalLight3D.new()
	var world: Node
	var cut := false

	func _init() -> void:
		add_child(sun)
		sun.directional_shadow_max_distance = 317.0
		sun.shadow_enabled = true

	# 未声明距离的地图即使有爆破接口，也不能被识别成涩谷。
	func dx_city_blast() -> void:
		pass

	func reduce_map(on: bool) -> void:
		cut = on


class City extends Level:
	var quality_shadow_m := Vector2(80, 380)


# 模拟房间视图只转出日光的结构，防止把内层地图的声明误判为缺失。
class RoomView extends Node:
	var sun: DirectionalLight3D


class Bridge extends Level:
	var quality_shadow_m := Vector2(160, 480)


var host := Host.new()
var level := City.new()
var env := Environment.new()
var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("PF115 " + label)


func _values(label: String, scale: float, distance: float) -> void:
	var actual := root.scaling_3d_scale
	var meters := level.sun.directional_shadow_max_distance
	_expect("%s 分辨率 %f 应为 %f" % [label, actual, scale], is_equal_approx(actual, scale))
	_expect("%s 阴影 %f 应为 %f" % [label, meters, distance], is_equal_approx(meters, distance))


func _choose(id: String, target: String = "") -> void:
	# 固定自动档的设备映射，令同一套用例能在无渲染、兼容和桌面环境复跑。
	Quality._id = id
	Quality._items.clear()
	Quality._preset = Quality.PRESETS[target if id == "auto" else id]
	Quality.apply_selection(host, level)


func _item(key: String, item: Variant) -> void:
	Quality._items[key] = item
	Quality._apply_item(host, level, key, item)


func _shadow_owners() -> void:
	var wrapper := RoomView.new()
	var inner := Bridge.new()
	host.add_child(wrapper)
	wrapper.add_child(inner)
	wrapper.sun = inner.sun
	# 首次读时拒绝旁支地图的声明，只有真正持有该日光的包装层能用内层的距离。
	var sibling := RoomView.new()
	host.add_child(sibling)
	_expect("不借用邻关声明", Quality._shadow_range(sibling, inner.sun) == Vector2.ONE * 317.0)
	sibling.free()
	for idx: int in [1, 2, 3, 4]:
		Quality._set_shadow(host, wrapper, idx)
		var expected := float([160, 160, 320, 480][idx - 1])
		_expect("包装层投影档 %d" % idx, is_equal_approx(inner.sun.directional_shadow_max_distance, expected))
	# 外层已经声明时仍服从外层，即使内层也提供了距离。
	inner.reparent(level)
	_expect("外层优先", Quality._shadow_range(level, inner.sun) == level.quality_shadow_m)
	inner.free()
	wrapper.free()


# 同步推进正式判档和回升防抖所读的时间，不等待真机刷新，也不手改判档窗口或阈值。
func _feed(pk: Perf, ms: float, frames: int) -> void:
	for i in frames:
		pk._t += ms * 0.001
		pk._govern(ms)


func _late_dk() -> void:
	# 使用实装的稳帧和联机绑定方法。未入树的 DK 不建网格或启动模拟，确保不需要房间、数据包或窗口。
	var view := preload("res://scripts/net_v2/city_view.gd").new()
	host.add_child(view)
	view.dk_city = preload("res://scripts/city/city_dk.gd").new()
	var first := preload("res://scripts/destruct_kit/dk_world.gd").new()
	var second := preload("res://scripts/destruct_kit/dk_world.gd").new()
	var pk := Perf.attach(view, {"tier": 2, "dk": null}) as Perf
	_choose("high")
	# 先让慢帧窗口差一帧满，再插入长卡；旧窗口和随后一秒的慢帧都不能引起降档。
	_feed(pk, 25.0, 39)
	_feed(pk, 150.0, 1)
	_feed(pk, 25.0, 40)
	_expect("长卡清窗并隔离一秒", pk.lv == 0 and pk._n == 0 and pk.stats.down == 0)
	# 33.4 毫秒让每 30 帧稳稳跨过一秒，避免浮点累加使锁帧判断多等一帧。
	_feed(pk, 33.4, 30 * 5)
	_expect("锁帧确认前只收两档特效", not pk._capped and pk.lv == 2)
	_feed(pk, 33.4, 30)
	# PF-151：锁帧不能证明满档也稳，保留两档历史，确认之后每五个稳窗才松一档。
	_expect("第六窗确认并保留历史", pk._capped and pk.lv == 2 and is_equal_approx(pk.fx_k, 0.4))
	_feed(pk, 33.4, 30 * 5)
	_expect("锁帧先回升一档", pk._capped and pk.lv == 1 and is_equal_approx(pk.fx_k, 0.65))
	_feed(pk, 33.4, 30 * 5)
	_expect("锁帧逐步回满", pk._capped and pk.lv == 0 and is_equal_approx(pk.fx_k, 1.0))
	# 后续独立核首击恢复，先稳定超过六秒，避免该段人为掉帧触发回升失败的加倍等待。
	_feed(pk, 33.4, 30 * 6)
	_expect("持续锁帧不再收紧", pk._capped and pk.lv == 0)
	_feed(pk, 25.0, 40)
	_expect("解除锁帧后首击前自动收紧", not pk._capped and pk.lv == 1)
	view.dk_city.dk = first
	view._room_bind_dk()
	_expect("首击沿用第一档", view.dk == first and pk.opts.dk == first and is_equal_approx(first.load_k, 0.65))
	_expect("保留软预算和执行顺序", first.soft_us == 8000 and first.process_priority == 50)
	_feed(pk, 25.0, 40)
	_expect("已接入节点随档", pk.lv == 2 and is_equal_approx(first.load_k, 0.4))
	# 首击实例必须跟随自然回升，随后再压到第二档，保留原来的换实例和退出检查。
	_feed(pk, 16.0, 63 * 5)
	_expect("首击节点逐级回升", pk.lv == 1 and is_equal_approx(first.load_k, 0.65))
	_feed(pk, 16.0, 63 * 5)
	_expect("首击节点恢复全量", pk.lv == 0 and is_equal_approx(first.load_k, 1.0))
	_feed(pk, 25.0, 80)
	# 故意先释放旧实例，防止重绑代码需要读取旧实例的属性。
	first.free()
	view.dk_city.dk = second
	view._room_bind_dk()
	_expect("新节点续用第二档", view.dk == second and pk.opts.dk == second and is_equal_approx(second.load_k, 0.4))
	pk._go(1, "只恢复最新实例")
	_expect("新节点回升", is_equal_approx(second.load_k, 0.65))
	pk.free()
	_expect("稳帧退出还原", is_equal_approx(second.load_k, 1.0) and second.soft_us == 0)
	view._room_bind_dk()
	_expect("无稳帧仍绑定", view.dk == second and is_equal_approx(second.load_k, 1.0))
	view.dk_city.free()
	second.free()
	view.free()


func _run() -> void:
	Quality.baseline = false
	Quality._id = ""
	Quality._preset = {}
	Quality._items.clear()
	MemTier.decided = true
	MemTier.low_mem = false
	root.add_child(host)
	host.add_child(level)
	var cam := Camera3D.new()
	host.add_child(cam)
	cam.environment = env
	cam.make_current()
	env.glow_enabled = true
	level.sun.directional_shadow_max_distance = 380.0
	host._fit_3d_scale()
	Quality.apply(level, host)
	var pk := Perf.attach(level, {"sun": level.sun, "env": env, "steps": [["邻格", level.reduce_map]]}) as Perf
	if pk == null:
		push_error("PF115 需要开启稳帧")
		quit(1)
		return
	_values("未选档初值", 0.8, 380.0)
	pk._go(4, "未选档")
	_values("未选档收缩", 0.8 * 0.85, 209.0)
	_expect("邻格收缩", level.cut)
	_choose("high")
	_values("固定档接管", 0.8, 230.0)
	_expect("固定档还原邻格", not level.cut)
	_choose("auto", "high")
	_values("切回自动", 0.8 * 0.85, 230.0 * 0.55)
	_expect("自动恢复邻格", level.cut)
	host.height = 1440.0
	root.size_changed.emit()
	root.size_changed.emit()
	_values("连续调整窗口", 0.5 * 0.85, 230.0 * 0.55)
	_item("scale", 0.9)
	_item("shadow", 2)
	root.size_changed.emit()
	Quality.apply(level, host)
	_values("改单项后补档", 0.9 * 0.85, 44.0)
	pk._go(0, "回升")
	_values("回升用新基准", 0.9, 80.0)
	# 用合成帧间隔验证自动收放分支，不依赖测试机实际刷新率。
	for i in 120:
		pk._govern(25.0)
	_values("连续慢帧", 0.9 * 0.85, 44.0)
	for i in 1100:
		pk._govern(16.0)
	_values("稳定后逐级回升", 0.9, 80.0)

	# 切桌面自动档后主场景断开自适应，不能把已降的结果再乘一次。
	_choose("auto", "ultra")
	pk._go(99, "全收")
	root.size_changed.emit()
	root.size_changed.emit()
	_values("桌面窗口", 0.55, 209.0)
	_item("shadow", 0)
	_item("glow", false)
	pk._go(0, "全放")
	_expect("回升保留关闭的投影和辉光", not level.sun.shadow_enabled and not env.glow_enabled)
	_choose("mid")
	pk._go(99, "固定档")
	_values("固定档只收特效", 0.5, 80.0)
	_expect("固定档保留投影、辉光、邻格", level.sun.shadow_enabled and env.glow_enabled and not level.cut)
	_expect("固定档两级预算", pk.lv == 2 and is_equal_approx(pk.fx_k, 0.4))
	pk._go(0, "固定档回升")
	_choose("low")
	_item("scale", 0.0)
	root.size_changed.emit()
	_values("低档随档比例", 0.67, 80.0)

	MemTier.low_mem = true
	_choose("high")
	pk._go(99, "低内存固定档")
	_values("低内存固定档", 0.5, 230.0)
	_expect("固定高档也不能重开辉光", not env.glow_enabled)
	pk._go(0, "低内存固定档回升")
	_expect("低内存优先选低档", Quality.auto_target() == "low")
	_choose("auto", Quality.auto_target())
	_item("glow", true)
	pk._go(99, "低内存降档")
	_values("低内存自动", 0.67 * 0.55, 44.0)
	pk._go(0, "低内存回升")
	_values("低内存回升", 0.67, 80.0)
	_expect("低内存守卫", not env.glow_enabled and Quality._shadow_atlas(host, 4096) == 1024 and MemTier.dpr_cap_default() == 1.5)
	pk._go(3, "离场前")
	pk.free()
	_values("离场清系数", 0.67, 80.0)
	_expect("离场不残留", root.get_meta("q_scale_k") == 1.0 and level.sun.get_meta("q_shadow_k") == 1.0)

	# 模拟首次补档前已降档的另一张地图，原始距离要跨多次单项修改保留。
	var other := Level.new()
	host.add_child(other)
	var next := Perf.attach(other, {"sun": other.sun}) as Perf
	next._go(3, "重进")
	Quality.apply(other, host)
	Quality._set_shadow(host, other, 4)
	_expect("未声明地图沿用原距离", is_equal_approx(other.sun.directional_shadow_max_distance, 317.0 * 0.55))
	next.free()
	_expect("重进回升", is_equal_approx(other.sun.directional_shadow_max_distance, 317.0) and is_equal_approx(root.scaling_3d_scale, 0.67))
	_shadow_owners()
	_late_dk()
	print("PF115 RESULT checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)
