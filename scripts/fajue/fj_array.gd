extends Node3D
## 法诀 · 伞形剑阵（万剑归宗的亮相，2026-12-01）。
## 用户原话：「触发万剑归宗的时候，飞剑要呈伞形散开在玩家的背后，根据飞剑出现的数量，依次组合在玩家身后」，
## 参考他给的《凡人修仙传》剑阵片段（飞剑一串串汇过来，在人身后拼成一面多层的放射剑盘，盘心是金线法阵）。
## 看过第一版后：「飞剑太大了，也没有入阵的动画」—— 剑缩到和人差不多长（BLADE_K），入阵做成一把伞撑开的过程（见 enter_at）。
## 做法：飞剑出盘口后不是一下子全摆好，而是从正中往两边一对接一对入阵，拼成一把撑开的伞 ——
##   伞骨 = 飞剑（剑柄朝伞心、剑尖朝外；隔一柄短一截 = 里外两层；整面往前拢一点，从侧面看是伞不是一张平片），
##   伞心 = 一圈金线卦盘（来一对亮一卦；拼齐了整盘一鼓、伞骨齐齐往外一撑，再从正中往两边一对对放出去）。
##   入阵 = 撑伞：每一柄先从盘口飞到伞顶那一小把里，再绕着伞心扫到自己的角度上（越靠边的扫得越远），一边扫一边往外伸、从身后贴上伞面，伸过头一点再坐回去。
##   伞心是空的：跟随镜头就在人身后，人和前面的目标都从这个洞里看得见（特效手册第八节：身后的大件别糊在镜头和人之间）。
##   柄数少 → 相邻两柄最多隔 GAP_MAX 度，收成正上方的一小把；柄数多 → 摊满两边各 ARC 度；心法「回响」再放的那一批排到外面一层、错开半格。
##   柄数跟着一化三走（fj_arts.gd：两个 15 柄 / 三个 24 柄 / 四个 33 柄）：33 柄时相邻两柄隔 7.8°，里层的剑格一个挨一个 = 满扇，所以到四个为止。
## 这个节点只管「阵」：伞心在哪、每一柄的位子、什么时候出来 / 放、伞心那圈卦盘。飞剑自己（fj_proj.gd 的 ARRAY 段）来问它。
## 故意不写 class_name：fj_cast.gd / fj_proj.gd 里 preload。

const FjFx := preload("res://scripts/fajue/fj_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")

const BLADE_K := 0.55        # 阵上的剑画多大（寻常飞剑约 3 米长，十五柄摆出来太大；这里约 1.65 米，和人差不多）
const BACK := 1.2            # 伞心在人身后多远（整把伞连剑尖都在人身后）
const LIFT := 0.95           # 伞心比人的中心高多少
const TILT := 0.3            # 伞骨往前拢多少（弧度，约 17°）
const ARC := 125.0           # 伞面往两边各展开多少度（再多，最下面的剑尖就扎进地里了）
const ARC_OUT := 115.0       # 外面那一层骨伸得更远，少展开一点
const GAP_MAX := 26.0        # 相邻两柄最多隔这么开（不然三五柄也摊成一大圈，看不出是伞）
const R_LONG := 1.95         # 长骨：剑身中点离伞心多远（剑柄那头离伞心约 1.3 米，剑尖约 2.95 米）
const R_SHORT := 1.5         # 短骨
const R_LAYER := 0.75        # 回响的那一批再往外这么多
const STEP := 0.05           # 一对一对入阵，隔多久
const ENTER_SPAN := 0.35     # 从头一对到最后一对出来，最多这么久（柄数多了就挨紧一点）
const TRAVEL := 0.34         # 一柄从盘口到坐实要多久
const BEAT := 0.1            # 拼齐了停这一拍再放
const FIRE_STEP := 0.028     # 一对一对放出去，隔多久
const FIRE_SPAN := 0.2       # 从头一对到最后一对放出去，最多这么久
const TURN := 0.16           # 放之前剑尖从朝外拧向目标用多久
const SWEEP0 := 0.12         # 入阵：从自己角度的这么一小截处（= 伞顶那一小把）扫下来
const R0 := 0.5              # 入阵：从位子半径的这么多倍处往外伸
const DEPTH0 := 0.9          # 入阵：从伞面后面这么远的地方贴上来
const POP := 0.16            # 拼齐的那一下伞骨齐齐往外撑多少
const RING_R := 1.3          # 伞心卦盘的半径（最里一圈线约 0.6 米：人的头在洞里）
const RING_A := 0.72         # 卦盘压淡一点（它就在镜头和人之间，实打实的亮线会盖住人）

var ctx: RefCounted
var aim := Vector3.FORWARD
var count := 1
var layer := 0               # 0 = 这一发；1 = 回响再放的（排到外层）
var spell := "sword"

var _flat := Vector3.FORWARD
var _right := Vector3.RIGHT
var _gap := 0.0
var _last := 0               # 最后一对的次序号
var _t := 0.0
var _docked := 0
var _tick_k := -1
var _tick_t := -1.0
var _done := false
var _flare := 0.0
var _ring: MeshInstance3D
var _rmat: ShaderMaterial
var _spin0 := 0.0


func _ready() -> void:
	var f := Vector3(aim.x, 0.0, aim.z)
	_flat = f.normalized() if f.length_squared() > 1e-4 else Vector3.FORWARD
	_right = _flat.cross(Vector3.UP).normalized()
	var n := maxi(count, 1)
	_gap = deg_to_rad(minf((ARC if layer == 0 else ARC_OUT) * 2.0 / float(maxi(n - 1, 1)), GAP_MAX))
	_last = order(0)
	if layer == 0 and FjFx.ok():
		_ring = FjFx.rune(hub(), -_flat, RING_R, spell, {"taiji": 0.0, "open": 0.0, "alpha": 0.0, "line": Color(1.0, 0.92, 0.66)})
		_rmat = _ring.get_meta("mat")
		_rmat.set_shader_parameter("lit_n", 0.0)
		_spin0 = float(_rmat.get_shader_parameter("spin"))


func _exit_tree() -> void:
	if is_instance_valid(_ring):
		_ring.queue_free()


## 伞心：人身后偏上（跟着人走；朝向用出手那一刻的）
func hub() -> Vector3:
	var c: Vector3 = ctx.call("center") if ctx != null else global_position
	return c - _flat * BACK + Vector3.UP * LIFT


## 伞面朝哪（出手方向压平；就位的剑把剑面对着它的反面 = 身后的镜头）
func facing() -> Vector3:
	return _flat


## 第几对出来：正中那柄是 0，往两边一对一对数
func order(idx: int) -> int:
	return int(floor(absf(float(idx) - float(count - 1) * 0.5) + 0.001))


## 这一柄在伞面上的角度（0 = 正上方，正 = 右边）
func angle(idx: int) -> float:
	return (float(idx) - float(count - 1) * 0.5) * _gap + (_gap * 0.5 if layer > 0 else 0.0)


func _rib_at(a: float) -> Vector3:
	return (_right * sin(a) + Vector3.UP * cos(a)) * cos(TILT) + _flat * sin(TILT)


## 这一根伞骨的方向（从伞心往外，也是亮相时剑尖朝哪）
func rib(idx: int) -> Vector3:
	return _rib_at(angle(idx))


func radius(idx: int) -> float:
	return (R_LONG if order(idx) % 2 == 0 else R_SHORT) + R_LAYER * float(layer)


## 这一柄的位子（剑身中点）。拼齐的那一下所有伞骨一起往外一撑再收回来
func slot(idx: int) -> Vector3:
	var pop := POP * sin(clampf((_t - done_t()) / 0.18, 0.0, 1.0) * PI)
	return hub() + rib(idx) * (radius(idx) + pop)


## 入阵路上（u：0 → 1）伞骨扫到哪个方向了：从伞顶那一小把扫到自己的角度上，先快后慢
func enter_rib(idx: int, u: float) -> Vector3:
	var e := 1.0 - pow(1.0 - clampf(u, 0.0, 1.0), 3.0)
	return _rib_at(angle(idx) * lerpf(SWEEP0, 1.0, e))


## 入阵路上这一柄在哪：顺着 enter_rib 一边扫一边往外伸、从伞面后面贴上来；快到的时候伸过头一点，再坐回去
func enter_at(idx: int, u: float) -> Vector3:
	u = clampf(u, 0.0, 1.0)
	var e := 1.0 - pow(1.0 - u, 3.0)
	var r := radius(idx) * (lerpf(R0, 1.0, e) + 0.17 * sin(u * PI) * u)
	return hub() - _flat * DEPTH0 * (1.0 - e) + enter_rib(idx, u) * r


## 柄数再多，入阵 / 出手各占的时间也不变长（十五柄时一对隔 STEP；多了就挨得更紧）：不然三十三柄要拼一秒多，和下一轮的阵叠在一起
func _step() -> float:
	return minf(STEP, ENTER_SPAN / float(maxi(_last, 1)))


func _fire_step() -> float:
	return minf(FIRE_STEP, FIRE_SPAN / float(maxi(_last, 1)))


func emerge_t(k: int) -> float:
	return _step() * float(k)


## 全部到位的时刻
func done_t() -> float:
	return _step() * float(_last) + TRAVEL


func fire_t(k: int) -> float:
	return done_t() + BEAT + _fire_step() * float(k)


## 飞剑坐实了来报一声：亮一卦、响一声（越往外音越高；挨得太紧的并成一声）
func docked(k: int) -> void:
	_docked += 1
	if k != _tick_k and ctx != null and _t - _tick_t >= 0.04:
		_tick_k = k
		_tick_t = _t
		ctx.call("sfx", "sheath", -15.0, 1.1 + 0.56 * float(k) / float(maxi(_last, 1)))


func _process(dt: float) -> void:
	dt = minf(dt, 1.0 / 30.0)
	_t += dt
	if ctx == null or not bool(ctx.call("ok")):
		queue_free()
		return
	if not _done and _t >= done_t():
		_done = true
		_complete()
	var t_end := fire_t(_last) + 0.15
	if _t >= t_end:
		queue_free()
		return
	if is_instance_valid(_ring):
		# 卦盘是「正在拼」的记号：拼的时候在，剑一对对放出去它就跟着淡掉（不留一面亮盘糊在人身上）
		var out := clampf((_t - fire_t(0)) / (t_end - fire_t(0)), 0.0, 1.0)
		_flare = maxf(_flare - dt * 3.0, 0.0)
		_ring.global_transform = Transform3D(FjFx.face_basis(-_flat).scaled(Vector3.ONE * RING_R * 2.0), hub())
		_rmat.set_shader_parameter("open", clampf(_t / 0.3, 0.0, 1.0))
		_rmat.set_shader_parameter("alpha", clampf(_t / 0.12, 0.0, 1.0) * (1.0 - out) * RING_A)
		_rmat.set_shader_parameter("lit_n", 8.0 * float(_docked) / float(maxi(count, 1)))
		_rmat.set_shader_parameter("spin", _spin0 + _t * 1.1)
		_rmat.set_shader_parameter("flare", _flare)


## 拼齐了：伞心一鼓、往前荡开一圈、一声出鞘
func _complete() -> void:
	_flare = 1.0
	if FjFx.ok():
		var col: Color = FjFx.pal(spell)["col"]
		CgFx.ring_warp(hub() + _flat * 0.5, _flat, 2.4 + 0.75 * float(layer), col, 0.36, 0.04)
	ctx.call("sfx", "blade_draw", -9.0, 0.85 if layer == 0 else 1.0)
