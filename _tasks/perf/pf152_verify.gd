extends SceneTree
## PF-152：主控用 --headless --script res://_tasks/perf/pf152_verify.gd 运行，可加 -- --pk-off 对照。
## 用正式地图检查单机挂载；另用已就绪空节点还原房间换脚本的时序，不加载房间协议和战斗。

const Level := preload("res://scripts/sfgate/sf_level.gd")
const Perf := preload("res://scripts/perf_kit/pk_level.gd")
const World := preload("res://scripts/destruct_kit/dk_world.gd")
const Quality := preload("res://scripts/quality.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")
const PACK := "map_sfgate"

var off := OS.get_cmdline_user_args().has("--pk-off")
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("PF152 " + label)


func _single() -> void:
	# 这里必须实际触发 _ready，避免只验证手动 attach_perf 而漏掉正式单机入口。
	var level := Level.new()
	level.mobile = true
	root.add_child(level)
	var pk := level.get_node_or_null("PkLevel") as Perf
	var pool := level.dk as World
	_check("实际建场和楼池", is_instance_valid(pool) and is_instance_valid(level.sun)
			and is_instance_valid(level.bridge) and level.tri_count > 0)
	_check("单机开关", (pk == null) == off)
	if pk != null and is_instance_valid(pool):
		_check("单机不重复挂载", level.attach_perf() == pk and pk.opts.dk == pool)
		_check("联动日光与环境", pk.opts.sun == level.sun and pk.opts.env == level.env)
		_check("预算和回调", pk.soft_us == 8000 and pool.soft_us == 8000 and pool.process_priority == 50
				and HeroFx.gate == pk._gate and RenderingServer.frame_post_draw.is_connected(pk._post))
		for i in 40:
			pk._t += 0.025
			pk._govern(25.0)
		_check("单机慢帧降档", pk.lv == 1 and is_equal_approx(pool.load_k, 0.65))
		pk._go(3, "退场检查")
		_check("使用本关基准", is_equal_approx(level.sun.directional_shadow_max_distance, 88.0)
				and is_equal_approx(root.scaling_3d_scale, 0.68))
	elif off and is_instance_valid(pool):
		_check("关闭时不接管", level.attach_perf() == null and pool.soft_us == 0 and not HeroFx.gate.is_valid())
	print("PF152 SINGLE tris=", level.tri_count, " dk=", is_instance_valid(pool), " pk=", is_instance_valid(pk))
	level.free()
	_check("退出无旧回调", not HeroFx.gate.is_valid() and not is_instance_valid(pk) and not is_instance_valid(pool)
			and is_equal_approx(root.scaling_3d_scale, 0.8))


func _late_world(level: Level) -> World:
	# 用正式 DK 脚本的预算字段，但首击时序测试不需要重复建栅格。先入树再挂脚本，整段同步完成。
	var node := Node3D.new()
	level.add_child(node)
	node.set_script(World)
	var pool := node as World
	pool.process_priority = 7
	return pool


func _late() -> void:
	# 房间的关卡根和地形节点分开，面板只从关卡根找 PkLevel。
	var view := Node3D.new()
	root.add_child(view)
	var terrain := Node3D.new()
	view.add_child(terrain)
	terrain.set_script(Level)
	var level := terrain as Level
	level.mobile = true
	level.sun = DirectionalLight3D.new()
	level.add_child(level.sun)
	level.env = Environment.new()
	var pk := level.attach_perf(view) as Perf
	_check("只挂在视图根一次", pk != null and view.get_node_or_null("PkLevel") == pk
			and level.attach_perf(view) == pk and not level.has_node("PkLevel"))
	if pk == null:
		view.free()
		return
	# 固定档只收两档特效和碎块，首击应直接继承第二档。
	Quality._id = "high"
	pk._go(99, "手选保护")
	_check("空池仍可收档", pk.lv == 2 and pk.opts.dk == null and is_equal_approx(root.scaling_3d_scale, 0.8))
	var first := _late_world(level)
	level.dk = first
	_check("首击接续", pk.opts.dk == first and is_equal_approx(first.load_k, 0.4)
			and first.soft_us == 8000 and first.frame_t0 > 0 and first.process_priority == 50)
	_check("重连不丢栈", level.attach_perf(view) == pk and pk.lv == 2)
	# 按房间换代实际顺序先移出旧池再赋空；两步中间也不能再往旧池写预算。
	level.remove_child(first)
	_check("换代立即解绑", pk.opts.dk == null and first.soft_us == 0 and first.process_priority == 7
			and first.frame_t0 == 0 and is_equal_approx(first.load_k, 1.0))
	level.dk = null
	first.free()
	var second := _late_world(level)
	level.dk = second
	pk._go(1, "换代后回升")
	_check("新池跟档", pk.opts.dk == second and is_equal_approx(second.load_k, 0.65))
	var third := _late_world(level)
	level.dk = third
	_check("直接替换也复原旧池", second.soft_us == 0 and second.process_priority == 7
			and is_equal_approx(second.load_k, 1.0) and is_equal_approx(third.load_k, 0.65))
	# 先退稳帧再退视图，检查节点仍活着时的原值，避免随树释放掩盖解绑遗漏。
	view.remove_child(pk)
	_check("退出撤回预算和信号", level._perf == null and pk.opts.dk == null and third.soft_us == 0
			and is_equal_approx(third.load_k, 1.0) and third.process_priority == 7 and not HeroFx.gate.is_valid()
			and not RenderingServer.frame_post_draw.is_connected(pk._post))
	pk.free()
	view.free()
	Quality._id = ""


func _run() -> void:
	Quality.baseline = false
	Quality._id = ""
	Quality._items.clear()
	Quality._preset = {}
	Quality.set_scale_base(root, 0.8)
	var content := root.get_node("Content")
	content.call("ensure", PACK)
	if not await content.call("wait_ready", PACK):
		push_error("PF152 旧金山包不可用")
		quit(1)
		return
	_single()
	content.call("release", PACK)
	if not off:
		for i in 2:
			_late()
	print("PF152 RESULT off=%s checks=%d failures=%d" % [off, checks, failures])
	quit(0 if failures == 0 else 1)
