extends Node
## 【测试】元气弹 · 涩谷的首次使用预热（PF-58 第 4 轮，仅开发面板挂接时跑，不进导出包）。
## 网页实测首次蓄力 / 首次引爆各卡约 1 s：Web 上着色器第一次画出来才编译（每个约 1 s），脚本第一次 load 也要编译。
## 面板在涩谷挂上时（进图黑幕刚淡出前后）调 warm(level)：
##   1. 预读元气弹、涩谷适配、性能页的脚本；
##   2. 在镜头前几米处摆一份能量球（核心 / 外壳 / 光晕 / 球内雷电 / 光环 / 聚光粒子）和一组爆炸特效
##      （白热闪核、冲击壳、冲击环、光柱、外壳、星芒、贴地光斑、外溢光束、火球粒子），缩到很小画 FRAMES 帧，然后全部释放。
## 用的是和正式出招同一套材质构造函数，编出来的着色器变体一样。

const FRAMES := 4
const SCRIPTS := [
	"res://_tasks/test_skill/yuanqidan.gd", "res://_tasks/test_skill/yqd_orb.gd",
	"res://_tasks/test_skill/yqd_city_skill.gd", "res://_tasks/test_skill/yqd_city_orb.gd", "res://_tasks/test_skill/yqd_city_blast.gd",
	"res://_tasks/bigmap/map_perf_sampler.gd", "res://_tasks/bigmap/map_perf_view.gd",
]

var _level: Node
var _ctrl: Node
var _orb: Node3D
var _parts: Array[Node3D] = []
var _left := FRAMES
## 读数：预热花了多少毫秒（脚本预读 + 建样本），画样本的几帧不算
var build_ms := 0.0


static func warm(level: Node) -> void:
	if level.get_node_or_null("YqdCityWarm") != null:
		return
	var node: Node = (load("res://_tasks/test_skill/yqd_city_warm.gd") as GDScript).new()
	node.name = "YqdCityWarm"
	node.set("_level", level)
	level.add_child(node)


func _ready() -> void:
	var t0 := Time.get_ticks_usec()
	for path: String in SCRIPTS:
		load(path)
	var skill := load("res://_tasks/test_skill/yqd_city_skill.gd") as GDScript
	var params: Dictionary = skill.call("defaults")
	# 控制器只拿来调它的特效构造函数；不 press，不锁角色
	_ctrl = skill.call("create", _level, params)
	_orb = (load("res://_tasks/test_skill/yqd_orb.gd") as GDScript).new()
	_level.add_child(_orb)
	_orb.call("begin", _ctrl, _level, params)
	var group: Node3D = _ctrl.call("_make_blast_group")
	for child: Node in group.get_children():
		if child is Node3D and not (child is OmniLight3D):
			(child as Node3D).show()
	_parts.append(group)
	var fire: Node3D = _ctrl.call("_make_fire")
	_parts.append(fire)
	(fire as CPUParticles3D).emitting = true
	build_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	_place()


## 摆到镜头正前方 6 m、缩得很小：要在视锥里才会真正提交绘制、触发编译
func _place() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var at := camera.global_position - camera.global_basis.z * 6.0
	if is_instance_valid(_orb):
		_orb.call("set_charge", 0.0, at)
	for node: Node3D in _parts:
		if is_instance_valid(node):
			node.global_position = at
			node.scale = Vector3.ONE * 0.05


func _process(_dt: float) -> void:
	_place()
	_left -= 1
	if _left > 0:
		return
	if is_instance_valid(_orb):
		_orb.queue_free()
	for node: Node3D in _parts:
		if is_instance_valid(node):
			node.queue_free()
	if is_instance_valid(_ctrl):
		_ctrl.queue_free()
	print("[yqd-city] 首次使用预热完成：脚本预读 + 建样本 %.1f ms，样本画 %d 帧后释放" % [build_ms, FRAMES])
	queue_free()
