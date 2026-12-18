extends "res://_tasks/test_skill/yqd_orb.gd"
## 【测试】元气弹 · 涩谷版能量球（PF-58）。蓄力、飞行和特效共用基类，碰撞和破坏沿用城市队列：
## - 两种引爆方式（params.detonate）：
##   impact 碰撞引爆：原版 7 点深度交叉判定，楼体和地形都算，贴地大爆炸用例用它；
##   pierce 穿楼后引爆：楼体不再有提前引爆资格，只有地形会撞停（地形先撞到仍按碰撞引爆），
##          沿原射线穿楼并按段产生真实破坏，飞到射程终点只爆一次。
## - 破坏走城市入口 city_world.blast + PF-53 的统一分帧队列（经 yqd_city_blast.gd 拆子爆点、分批提交），
##   不走 Destruct.blast（它的 R_MAX 8 m 钳制会让试招范围缩水）。
## - 涩谷地面目前不可挖：贴地爆炸只打楼和街面道具，地面改动见《涩谷地面爆破方案》，评审后再接。

const CityBlast := preload("res://_tasks/test_skill/yqd_city_blast.gd")
const CITY_COLORS := [Color(0.42, 0.42, 0.44), Color(0.56, 0.55, 0.52), Color(0.33, 0.33, 0.35), Color(0.62, 0.6, 0.56)]

var _blaster: Node
var _pierce := false
var _target := false      # 目标点模式：沿途直接破坏，到准星落点爆炸一次


func begin(ctrl: Node, level: Node, params: Dictionary) -> void:
	super(ctrl, level, params)
	# 直接建球的测试也可能省略这个参数，仍沿用面板的撞击引爆默认值。
	var mode_id := str(params.get("detonate", "impact"))
	_target = mode_id == "target"
	# 目标点和穿楼两种模式下，楼体都没有提前引爆资格（只有地形能撞停）
	_pierce = mode_id == "pierce" or _target
	_blaster = CityBlast.ensure(level)
	stats["city"] = _blaster.call("begin_cast", params)


## 穿楼模式按镜头朝向平行出手：原版方向是「球心 → 准星落点」，球在头顶 10 m 以上，准星落在近处楼面时会一头扎向地面
## 被地形撞停。镜头俯仰在 ±10° 以内时压成水平，方便沿街平射穿楼；夹具给了固定瞄点（aim_target）时不改。
func launch(dir: Vector3, charged: float) -> void:
	var aimed := dir
	var fixed: Variant = _ctrl.get("aim_target") if is_instance_valid(_ctrl) else null
	var has_fixed := fixed is Vector3 and (fixed as Vector3).is_finite()
	if _target:
		# 选择目标点模式时，方向沿用「球心 → 准星落点」，飞到落点就爆，沿途楼体按球体积直接破坏
		var goal: Vector3 = fixed if has_fixed else _crosshair_point()
		if goal.is_finite():
			range_override = clampf(global_position.distance_to(goal), 1.0, float(_params["range"]))
			var to_goal := goal - global_position
			if to_goal.length_squared() > 1.0:
				aimed = to_goal.normalized()   # 方向指向地面落点（原 dir 可能指向楼面）
		super(aimed, charged)
		return
	if _pierce and not has_fixed:
		var rig: Variant = _level.get("cam")
		var camera: Camera3D = (rig as Node).get("cam") as Camera3D if rig is Node else null
		if camera != null:
			aimed = -camera.global_basis.z
			if absf(aimed.y) < 0.18:
				aimed.y = 0.0
			aimed = aimed.normalized() if aimed.length_squared() > 1e-4 else dir
	super(aimed, charged)


## 准星（屏幕中心射线）碰到的第一处地形，300 m 内没碰到返回 INF（走射程终点）。
## 2026-12-10 用户反馈「撞到建筑就爆炸」：原先楼也算准星落点，球飞到楼面就到点爆炸；改成只认地形，楼一律沿途挖穿。
func _crosshair_point() -> Vector3:
	var rig: Variant = _level.get("cam")
	var camera: Camera3D = (rig as Node).get("cam") as Camera3D if rig is Node else null
	if camera == null:
		return Vector3.INF
	var from := camera.global_position
	var fwd := -camera.global_basis.z
	var d := maxf((global_position - from).dot(fwd), 0.0) + 1.5
	while d < 300.0:
		var p := from + fwd * d
		if p.y < float(_world.call("height", p.x, p.z)):
			return p
		d += 1.5
	return Vector3.INF


## 穿楼模式下楼体不算实心，只有地形能把球撞停
func _point_solid(p: Vector3) -> bool:
	if _pierce:
		return p.y < float(_world.call("height", p.x, p.z)) - 0.05
	return super(p)


## 途中破坏：按段交给城市破坏队列（只在碰到可拆楼时提交），地形不挖，只出一点尘
func _path_cut(a: Vector3, b: Vector3) -> void:
	_ticks += 1
	var rad := radius * float(_params.get("path_k", 1.0))
	if not bool(_params.get("path_destroy", true)) or rad < 0.3:
		return
	stats["path_cuts"] = int(stats["path_cuts"]) + 1
	_blaster.call("path", a, b, rad, power_of_blast(), _dir)
	# 2026-12-10 用户要求：球体碰到地面就不再穿行，直接在当前位置爆炸（楼体照旧沿途破坏）
	if bool(_params.get("ground_detonate", true)) and _touches_ground(a, b, rad):
		var top := float(_world.call("height", b.x, b.z))
		explode(Vector3(b.x, maxf(b.y, top + 0.5), b.z))
		return
	if _touches_ground(a, b, rad):
		var mid := (a + b) * 0.5
		Vfx.dust(Vector3(mid.x, float(_world.call("height", mid.x, mid.z)) + 0.2, mid.z), 4 if Vfx.lite else 8, 3.0 + rad, 1.0 + rad * 0.3)


func explode(at: Vector3) -> void:
	if mode == M.DONE:
		return
	var started := Time.get_ticks_usec()
	mode = M.DONE
	get_tree().call_group("map_perf_sampler", "mark", "引爆")
	var blast := lerpf(BLAST_MIN, float(_params["blast_max"]), _k)
	var power := power_of_blast()
	# 只把爆炸排进提交器，规划和提交都在后面几帧分批做；当帧只放特效和伤害
	_blaster.call("explode", at, blast, power, _dir)
	var ground := _ground_top(at, minf(blast, 64.0))
	var near_ground := at.y - blast <= ground
	stats["ground"] = ground
	var geom_us := Time.get_ticks_usec() - started
	var hurt_from := Time.get_ticks_usec()
	var hurt := _hurt_characters(at, blast)
	var fx_from := Time.get_ticks_usec()
	stats["hurt_ms"] = float(fx_from - hurt_from) / 1000.0
	_effects(at, blast, ground, near_ground)
	stats["geom_ms"] = float(geom_us) / 1000.0
	stats["fx_ms"] = float(Time.get_ticks_usec() - fx_from) / 1000.0
	stats["blast_radius"] = blast
	stats["hurt"] = hurt
	stats["at"] = at
	stats["travel"] = _travel
	stats["blast_ms"] = float(Time.get_ticks_usec() - started) / 1000.0
	_finish()


## 取消 / 飞行中止：不爆炸，但已经挖过的楼要补一次承重判断（体积破坏事件收尾）
func fizzle() -> void:
	if mode != M.DONE and is_instance_valid(_blaster):
		_blaster.call("cancel_cast")
	super()


func _ground_colors(_at: Vector3) -> Array:
	return CITY_COLORS
