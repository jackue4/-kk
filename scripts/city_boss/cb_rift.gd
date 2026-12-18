extends Node3D
## 涩谷 Boss 登场的天裂（2026-12-15，照负责人给的参考图二：四角星形的撕裂口 + 蓝白电边）。负责人：「裂缝打开的时候要有张力」。
## 张力是这么攒出来的（begin() 起算，秒）：
##   0.00 空间先裂出一片细纹 → 横着撕开一道缝，一截一截地扯（扯不动、猛地一下、又卡住，四下）
##   T_STRAIN 撑开一点：上下两边之间还连着一根根丝，绷得发抖，四周的光往里吸；丝一根根崩断
##   T_HOLD 往回一缩，电光全暗，静半拍
##   T_SNAP 整个弹开：冲过头一成多再弹回来，一圈空间波动、碎茬迎面飞出来、镜头一震
## 之后一直开着（呼吸、打电），打完 close()。charge(秒) = 中心攒出热光（要打激光了）。
## 钉在场景里：建的人给好位置和朝向，之后这里和外面都不许再挪 / 转它（挪了就像挂在 Boss 或镜头上）。
## 只管看的。挂在 BkFx / Nv 的特效根下都行；用战斗时间走。故意不写 class_name。

const CbFx := preload("res://scripts/city_boss/cb_fx.gd")
const Nv := preload("res://scripts/nova_fx/nv.gd")
const Combat := preload("res://scripts/combat.gd")
const SH := preload("res://shaders/city_boss/cb_rift.gdshader")

const ASP := 0.90
const T_STRAIN := 0.95
const T_HOLD := 1.66
const T_SNAP := 1.82
## 横着撕的进度：[秒, 撕到哪]。中间几乎不动的那几段 = 扯不动
const TEAR := [[0.0, 0.0], [0.10, 0.16], [0.28, 0.18], [0.34, 0.40], [0.54, 0.43], [0.60, 0.72], [0.82, 0.76], [0.89, 1.0], [99.0, 1.0]]
const JERK := [0.02, 0.30, 0.56, 0.84]       # 猛地一下的那几个时刻

signal jerked(i: int)            # 又扯开一截（镜头 / 声音）
signal snapped                   # 弹开了

var half := 70.0                 # 半宽（米）
var drive := -1.0                # >= 0：时刻由导演每帧给（跟登场的其它节点卡在一起，长帧时也不走散）
var bias := 0.0                  # 往镜头方向挪几米画（压在楼前面：是「眼前的空间」裂了，不是楼后面的天裂了）

var _m: ShaderMaterial = null
var _t := 0.0
var _live := false
var _ji := 0
var _snap := false
var _shut := -1.0
var _power := 1.0
var _heart := 0.0
var _heart_to := 0.0
var _heart_v := 1.0
var _suck := 0.0
var _open := 0.0


func setup(half_w: float, bias_m: float, is_lite: bool) -> void:
	half = half_w
	bias = bias_m
	_m = CbFx.mat(SH, {"asp": ASP, "bias": bias, "lite": is_lite, "seed": randf() * 10.0, "tear": 0.0, "open": 0.0})
	_m.render_priority = -4
	var mi := Nv.mesh_node(Nv.quad2(), _m, self, half)
	mi.scale = Vector3(half, half * ASP, 1.0)
	# 按远近排在烟 / 光柱后面
	mi.sorting_offset = -30.0
	set_process(false)
	visible = false


func begin() -> void:
	_t = 0.0
	_live = true
	visible = true
	set_process(true)


## 直接到开好的样子（联机中途加入）
func skip() -> void:
	begin()
	_t = T_SNAP + 1.2
	_ji = JERK.size()
	_snap = true


## 中心攒热光：sec 秒亮满；to = 0 收掉
func charge(sec: float, to := 1.0) -> void:
	_heart_to = to
	_heart_v = 1.0 / maxf(sec, 0.01)


## 收掉：先往回一缩、再合成一根线、闪一下没了
func close() -> void:
	if _shut < 0.0:
		_shut = 0.0


func center() -> Vector3:
	return global_position


static func _key(t: float) -> float:
	for i in range(1, TEAR.size()):
		var b: Array = TEAR[i]
		if t <= float(b[0]):
			var a: Array = TEAR[i - 1]
			var u := clampf((t - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.001), 0.0, 1.0)
			return lerpf(float(a[1]), float(b[1]), u * u * (3.0 - 2.0 * u))
	return 1.0


func _process(dt: float) -> void:
	if not _live:
		return
	var cdt: float = Combat.cdt(dt)
	_t = drive if drive >= 0.0 else _t + cdt
	var t := _t
	while _ji < JERK.size() and t >= float(JERK[_ji]):
		_jerk(_ji)
		_ji += 1
	var tear := _key(t)
	var crack := smoothstep(0.0, 0.5, t) * (0.45 + 0.55 * smoothstep(0.5, T_SNAP, t)) * (1.0 - smoothstep(T_SNAP, T_SNAP + 0.35, t))
	var strain := smoothstep(T_STRAIN, T_STRAIN + 0.3, t) * (1.0 - smoothstep(T_SNAP, T_SNAP + 0.16, t))
	var brk := clampf((t - T_STRAIN - 0.30) / (T_SNAP - T_STRAIN - 0.30), 0.0, 1.0) if t < T_SNAP else 1.0
	var open := 0.0
	if t < T_STRAIN:
		# 扯着的时候也微微张着，一抖一抖
		open = 0.05 * smoothstep(0.0, 0.3, t) * (1.0 + 0.25 * sin(t * 70.0))
	elif t < T_HOLD:
		var u := (t - T_STRAIN) / (T_HOLD - T_STRAIN)
		open = lerpf(0.05, 0.50, 1.0 - (1.0 - u) * (1.0 - u)) * (1.0 + 0.06 * sin(t * 83.0) * u)
	elif t < T_SNAP:
		open = lerpf(0.50, 0.22, smoothstep(0.0, 1.0, (t - T_HOLD) / (T_SNAP - T_HOLD)))
	else:
		# 弹开：欠阻尼弹簧，冲过头再回来
		var s := t - T_SNAP
		open = 1.0 - 0.80 * exp(-s * 6.2) * cos(s * 17.0)
		open *= 1.0 + 0.018 * sin(t * 1.7) + 0.010 * sin(t * 4.3)
	if t >= T_SNAP and not _snap:
		_snap = true
		_burst()
	_power = move_toward(_power, 1.0, cdt * 3.2)
	var pw := _power
	if t >= T_HOLD and t < T_SNAP:
		pw = lerpf(1.0, 0.25, smoothstep(0.0, 0.6, (t - T_HOLD) / (T_SNAP - T_HOLD)))      # 静半拍：电光全暗下去
	_heart = move_toward(_heart, _heart_to, _heart_v * cdt)
	if _shut >= 0.0:
		_shut += cdt
		var c := _shut
		# 先鼓一下再猛地合上，最后横着收成一点
		open *= (1.0 + 0.10 * sin(minf(c / 0.25, 1.0) * PI)) * (1.0 - smoothstep(0.22, 0.62, c))
		tear *= 1.0 - smoothstep(0.55, 0.95, c)
		pw += 1.4 * exp(-absf(c - 0.6) * 14.0)
		if c > 1.0:
			queue_free()
			return
	_open = open
	# 往里吸：撑着的时候四周的光丝往缝里去
	if t > 0.1 and t < T_HOLD:
		_suck += cdt * (14.0 if CbFx.lite else 40.0) * (0.4 + t)
		while _suck >= 1.0:
			_suck -= 1.0
			var a := randf() * TAU
			var rr := half * randf_range(0.7, 1.3)
			var off := global_basis.x * cos(a) * rr + global_basis.y * sin(a) * rr * 0.7 + global_basis.z * randf_range(2.0, 16.0)
			var tgt := global_basis.x * cos(a) * half * tear * 0.5
			var lf := randf_range(0.35, 0.6)
			Nv.emit(Nv.SPARK, global_position + off, (tgt - off) / lf * 0.95, lf, half * 0.018, half * 0.006, 1.0, 0.0, 0.0, 2.2, 0.0, CbFx.ICE_T if randf() < 0.6 else CbFx.VIO_T)
	_m.set_shader_parameter("bias", bias)
	_m.set_shader_parameter("t", t)
	_m.set_shader_parameter("crack", crack)
	_m.set_shader_parameter("tear", tear)
	_m.set_shader_parameter("open", maxf(open, 0.0))
	_m.set_shader_parameter("strain", strain)
	_m.set_shader_parameter("snap", brk)
	_m.set_shader_parameter("power", pw)
	_m.set_shader_parameter("heart", _heart)


func _jerk(i: int) -> void:
	_power = 1.9
	var tip := _key(_t + 0.07) * half * 0.86
	for s in [-1.0, 1.0]:
		var p: Vector3 = global_position + global_basis.x * float(s) * tip + global_basis.z * 2.0
		Nv.sparks(p, 8, half * 0.7, half * 0.016, global_basis.x * float(s), 0.7, 0.5, -20.0, CbFx.ICE_T)
		Nv.emit(Nv.STAR, p, Vector3.ZERO, 0.28, half * 0.16, half * 0.10, 1.0, 0.0, 0.0, 0.0, 0.0, CbFx.ICE)
	jerked.emit(i)


func _burst() -> void:
	_power = 2.3
	var z := global_basis.z
	# 碎茬：迎面飞出来的暗色碎片 + 蓝白火星
	for i in Nv.cnt(46):
		var a := randf() * TAU
		var d := global_basis.x * cos(a) * 1.25 + global_basis.y * sin(a) * 0.8
		var p := global_position + d * half * randf_range(0.08, 0.5)
		Nv.emit(Nv.SHARD, p, (d * randf_range(0.5, 1.2) + z * randf_range(0.3, 1.5)) * half * randf_range(0.6, 1.3), randf_range(0.8, 1.6), half * randf_range(0.015, 0.06), half * 0.02,
				1.0, 0.7, -16.0, 0.0, randf_range(-8.0, 8.0), CbFx.VIO_T if randf() < 0.6 else CbFx.ICE_T)
	for i in Nv.cnt(60):
		var a2 := randf() * TAU
		var d2 := (global_basis.x * cos(a2) * 1.4 + global_basis.y * sin(a2) * 0.8 + z * randf_range(0.0, 0.8)).normalized()
		Nv.emit(Nv.SPARK, global_position + d2 * half * 0.12, d2 * half * randf_range(1.6, 4.0), randf_range(0.3, 0.75), half * 0.028, half * 0.006, 1.0, 1.6, -8.0, 1.8, 0.0, CbFx.ICE_T)
	Nv.flare(global_position + z * 3.0, half * 0.95, 0.24, {"rays": 1.3, "spikes": 0.9, "spike_n": 9.0, "streak": 1.8, "ring": 0.6, "core_r": 0.025, "power": 0.45, "pal": CbFx.PAL_COLD})
	snapped.emit()
