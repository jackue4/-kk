extends Node
## 振刀演出（2026-12-18 负责人（定住时长后来改成一瞬间，见 HOLD）：「成功弹反后镜头没有表现 —— 要有振刀那种镜头卡顿感；镜头迅速拉近、要有过渡；
## 特效照图一（紫色爆闪）；屏幕一瞬间老旧灰白电视（图二）；成功振刀时动作停留 0.7 秒，然后恢复」）。
## 弹反成功（sg_volley._parry）和地面踩点格挡（sg_body._hit）调 play()：
## · 定住 HOLD 秒：Combat.hitstop —— Boss、飞来的东西、主角出招、Nv 特效全停（留一丝丝流速，不是死帧）；镜头、这里的演出照走（真实时间）；
## · 镜头顿挫（2026-12-22 负责人：「成功弹反后镜头没有表现，要类似振刀的镜头卡顿感」）：机位、跟随、视角方向都不变，
##   只在原来的画面上叠一下 —— 接刀那一帧整个画面被磕偏一截、歪一点、收一点视野，定住时一格一格地来回跳（一秒 JOLT_FPS 格，不插值），
##   放开时反弹过头再收住；放开 BEAT 秒后再咬住 HOLD2 秒（定 → 放 → 顿 → 放）。整段约 0.45 秒。连着弹的后几下轻一点。
##   12-18 做过推近 / 越肩特写，当天负责人就不要了：不推近、不换机位、不长时停；
## · 老电视：开头 TV_ON 秒整屏转高反差黑白 + 扫描线 + 颗粒 + 横带错位（sg_tv.gdshader），TV_OFF 秒里信号恢复成彩色；HUD 在上面一层不受影响；
## · 紫色爆闪：亮核 + 横向长镜头光 + 一圈细放射光丝 + 橙色火星 + 一道细冲击环（sg_zhen.gdshader，真实时间走）。
## 一串里连着弹：每一下都重新定住 HOLD 秒，爆闪 / 黑白在新的接刀点再来一次（黑白轻一点）。
## 不写 class_name；挂在 sg_volley 下。

const Combat := preload("res://scripts/combat.gd")
const Nv := preload("res://scripts/nova_fx/nv.gd")
const Sfx := preload("res://scripts/sfx.gd")
const SH_TV := preload("res://shaders/sword_god/sg_tv.gdshader")
const SH_BURST := preload("res://shaders/sword_god/sg_zhen.gdshader")

const HOLD := 0.15                 # 动作停留（真实时间，秒）。12-18 先照「停留 0.7 秒」做，同日负责人：「时停有点长了，一瞬间就够了」
const FREEZE := 0.025              # 定住时战斗对象的流速（0 = 死帧）
const TAIL := 0.35                 # 放开后爆闪余晖再留多久
const TV_ON := 0.10                # 黑白电视满强度多久
const TV_OFF := 0.12               # 恢复彩色用时
const JOLT := 0.034                # 顿挫：画面磕偏多少（× 镜头到接刀点的距离，约占画面高的 2.5%）
const JOLT_ROLL := 0.030           # 歪多少（弧度）
const JOLT_FOV := 4.5              # 收多少视野（度）
const JOLT_FPS := 24.0             # 定住时一秒跳几格
const JOLT_STEPS: Array[float] = [1.0, -0.60, 0.72, -0.38, 0.46, -0.24, 0.28, -0.14]
const JOLT_OUT := 0.30             # 放开后多久收干净
const BEAT := 0.045                # 放开后过这么久再咬一下
const HOLD2 := 0.05                # 第二下定多久
const LINES := 44                  # 放射光丝条数（手机档减半）
const SPARKS := 22                 # 火星（手机档减半）

var t := -1.0                      # 这一次演出过了多久（真实时间）；< 0 = 没在演
var n_play := 0                    # 演了几次（自检看）
var tv_peak := 0.0                 # 黑白最浓到多少（自检看）
var _pl: Player = null
var _at := Vector3.ZERO            # 接刀点
var _tv_k := 1.0                   # 这一次黑白的强度（连着弹的后几下轻一点）
var _after: Callable = Callable()
var _released := false
var _last_us := 0
var _tv_layer: CanvasLayer = null
var _tv_rect: ColorRect = null
var _tv_mat: ShaderMaterial = null
var _burst: MeshInstance3D = null
var _burst_mat: ShaderMaterial = null
var _seed_t := 0.0
var jolt_peak := 0.0               # 顿挫最大偏了多少米（自检看）
var _jolt_k := 1.0                 # 这一次顿挫的强度
var _jolt_dir := Vector2.RIGHT     # 往画面哪边磕（一下左一下右）
var _jolt_sz := 0.3                # 磕偏多少米
var _jolt_cam: Camera3D = null     # 正叠着偏移的镜头（收尾要还回去）
var _base_rot := Vector3.ZERO
var _base_fov := 70.0
var _put_rot := Vector3.INF        # 上一帧写进去的（镜头脚本这一帧没重写 = 它停着，别在自己上面越叠越多）
var _put_fov := -1.0
var _beat := false                 # 第二下咬过了没有
var _play_us := -9000000           # 上一次弹反的时刻
var _warm_n := 2


func _ready() -> void:
	process_priority = 60                                   # 排在镜头脚本（20）后面：它摆好机位，这里再叠顿挫
	_tv_mat = ShaderMaterial.new()
	_tv_mat.shader = SH_TV
	_tv_mat.set_shader_parameter("lite", 1.0 if Nv.lite else 0.0)
	_tv_layer = CanvasLayer.new()
	_tv_layer.layer = 2                                     # 后处理（1）之上、HUD（10）之下
	add_child(_tv_layer)
	_tv_rect = ColorRect.new()
	_tv_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tv_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tv_rect.material = _tv_mat
	_tv_rect.visible = true                                 # 预热：开场先画两帧（amt = 0，画面不变），着色器在这里编译，不留到第一次弹反卡一下
	_tv_layer.add_child(_tv_rect)
	_burst_mat = ShaderMaterial.new()
	_burst_mat.shader = SH_BURST
	_burst_mat.render_priority = 40
	_burst_mat.set_shader_parameter("hold", HOLD)
	_burst = MeshInstance3D.new()
	_burst.mesh = _mesh()
	_burst.material_override = _burst_mat
	_burst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_burst.custom_aabb = AABB(Vector3.ONE * -50.0, Vector3.ONE * 100.0)
	_burst.top_level = true
	_burst.visible = false
	add_child(_burst)


func _exit_tree() -> void:
	_after = Callable()                                     # 关卡在拆：收尾不再调
	_unjolt()
	_flush_after()


func active() -> bool:
	return t >= 0.0


## 振刀：pl 主角；at 接刀点（世界）；d 主角 → 对手的方向；perfect 完美的更亮；after 定住结束那一刻调（地面格挡接慢放用）
func play(pl: Player, at: Vector3, d: Vector3, perfect: bool, after := Callable()) -> void:
	if pl == null or pl.dead:
		if after.is_valid():
			after.call()
		return
	var again := active() and not _released
	_after = after                                          # 一串里接着弹：上一下的收尾（「PARRY!」字等）作废，放开时只出最新这一下的
	_pl = pl
	_at = at
	n_play += 1
	t = 0.0
	_released = false
	_last_us = Time.get_ticks_usec()
	_tv_k = 0.55 if again else 1.0
	Combat.hitstop(HOLD, FREEZE)
	_beat = false
	_jolt_k = (1.0 if perfect else 0.8) * (0.7 if _last_us - _play_us < 1400000 else 1.0)
	_play_us = _last_us
	# 爆闪：摆在接刀点，往镜头那边提一点（不被主角挡住）
	var vc := get_viewport().get_camera_3d()
	var p := at
	if vc != null:
		p += (vc.global_position - at).normalized() * 0.4
		_jolt_sz = JOLT * clampf(vc.global_position.distance_to(at), 3.0, 14.0)
		# 顺着刀被磕开的方向：来招方向投到画面上，正对着来的看不出左右，就一下左一下右
		var b := vc.global_transform.basis
		var sd := Vector2(-d.dot(b.x), -d.dot(b.y)) + Vector2(0.55 if n_play % 2 == 0 else -0.55, -0.25)
		_jolt_dir = sd.normalized() if sd.length() > 0.05 else Vector2.RIGHT
	_burst.global_position = p
	_burst.visible = true
	_burst_mat.set_shader_parameter("t", 0.0)
	_burst_mat.set_shader_parameter("k", 1.0 if perfect else 0.78)
	_burst_mat.set_shader_parameter("sz", 1.15 if perfect else 0.95)
	_tv_rect.visible = true
	Sfx.play("thud", -3.0, 0.62)
	Sfx.play("perfect", -6.0 if perfect else -9.0, 0.82)


func _process(_delta: float) -> void:
	if _warm_n > 0:
		_warm_n -= 1
		if _warm_n == 0 and t < 0.0:
			_tv_rect.visible = false
	if t < 0.0:
		return
	var us := Time.get_ticks_usec()
	var rdt := clampf(float(us - _last_us) * 1e-6, 0.0, 0.05)
	_last_us = us
	if Combat.fixed_dt > 0.0:
		rdt = Combat.fixed_dt
	t += rdt
	# 跟着顿帧放：顿帧每帧最多扣 1/30 秒，掉帧的手机上它比 0.7 秒真实时间长，要等它真放开了再收尾；
	# 被别的东西提前解了（闪现打断等）也跟着放；兜底 HOLD 的两倍
	if not _released and ((t > 0.06 and not Combat.frozen()) or t >= HOLD * 2.0 or _pl == null or not is_instance_valid(_pl) or _pl.dead):
		_release()
	if _released and not _beat and t - _rel_t >= BEAT:
		_beat = true
		if _pl != null and is_instance_valid(_pl) and not _pl.dead:
			Combat.hitstop(HOLD2, FREEZE)
	_tick_jolt()
	_tick_tv(rdt)
	_burst_mat.set_shader_parameter("t", t)
	if _released and t >= _rel_t + TAIL and t >= HOLD + 0.35:
		t = -1.0
		_burst.visible = false
		_tv_rect.visible = false
		_unjolt()
		_flush_after()


## 顿挫此刻的量（-1 ~ 1）：定住时一格一格跳，放开时往反方向弹过头再收住
func _jolt_v() -> float:
	if not _released:
		return JOLT_STEPS[mini(int(t * JOLT_FPS), JOLT_STEPS.size() - 1)]
	var x := t - _rel_t
	if x >= JOLT_OUT:
		return 0.0
	return -0.75 * exp(-x * 11.0) * cos(x * 34.0) * (1.0 - smoothstep(JOLT_OUT * 0.6, JOLT_OUT, x))


## 叠在镜头脚本这一帧摆好的画面上（h / v_offset 只有这里用；rotation、fov 它每帧都重写）
func _tick_jolt() -> void:
	var vc := get_viewport().get_camera_3d()
	if vc != _jolt_cam:
		_unjolt()
	if vc == null:
		return
	if _jolt_cam == null or not vc.rotation.is_equal_approx(_put_rot):
		_base_rot = vc.rotation
	if _jolt_cam == null or not is_equal_approx(vc.fov, _put_fov):
		_base_fov = vc.fov
	_jolt_cam = vc
	var v := _jolt_v() * _jolt_k
	var off := _jolt_dir * v * _jolt_sz
	jolt_peak = maxf(jolt_peak, off.length())
	vc.h_offset = off.x
	vc.v_offset = off.y
	vc.rotation = _base_rot + Vector3(0.0, 0.0, JOLT_ROLL * v * signf(_jolt_dir.x + 0.001))
	# 视野：定住时一直收着，放开弹回去
	var fk := 1.0 if not _released else maxf(1.0 - (t - _rel_t) / 0.10, 0.0)
	vc.fov = clampf(_base_fov - JOLT_FOV * _jolt_k * fk * (0.8 + 0.2 * absf(_jolt_v())), 20.0, 130.0)
	_put_rot = vc.rotation
	_put_fov = vc.fov


func _unjolt() -> void:
	if _jolt_cam != null and is_instance_valid(_jolt_cam):
		_jolt_cam.h_offset = 0.0
		_jolt_cam.v_offset = 0.0
		if _jolt_cam.rotation.is_equal_approx(_put_rot):
			_jolt_cam.rotation = _base_rot
		if is_equal_approx(_jolt_cam.fov, _put_fov):
			_jolt_cam.fov = _base_fov
	_jolt_cam = null


var _rel_t := 0.0


## 定住结束：接刀点一圈空间波动
func _release() -> void:
	_released = true
	_rel_t = t
	Nv.ring(_at, 0.4, 5.5, 0.3, 1.2)
	Sfx.play("swing_heavy", -4.0, 0.9)
	if _after.is_valid():
		var f := _after
		_after = Callable()
		f.call()


func _tick_tv(rdt: float) -> void:
	var a := 0.0
	if t < TV_ON + TV_OFF:
		a = smoothstep(0.0, 0.03, t) * (1.0 - smoothstep(TV_ON, TV_ON + TV_OFF, t)) * _tv_k
	_tv_rect.visible = a > 0.005
	if not _tv_rect.visible:
		return
	tv_peak = maxf(tv_peak, a)
	_seed_t += rdt
	var flick := 1.0
	if _seed_t > 1.0 / 24.0:                                # 一秒跳 24 格：颗粒、错位一格一格变
		_seed_t = 0.0
		_tv_mat.set_shader_parameter("seed", randf())
		flick = randf_range(0.86, 1.0)
	_tv_mat.set_shader_parameter("amt", a * flick)
	_tv_mat.set_shader_parameter("tear", 0.35 + 0.65 * smoothstep(TV_ON - 0.05, TV_ON + TV_OFF, t))
	_tv_mat.set_shader_parameter("roll", fmod(t * 1.6, 1.3) - 0.15)


func _flush_after() -> void:
	if _after.is_valid():
		var f := _after
		_after = Callable()
		f.call()


## 爆闪网格：一个个四边形，参数塞在顶点里（见 sg_zhen.gdshader 开头）
func _mesh() -> ArrayMesh:
	# 普通 Array（引用）：lambda 里往 Packed*Array 里加东西加的是它自己那份拷贝
	var vs: Array[Vector3] = []
	var uv: Array[Vector2] = []
	var uv2: Array[Vector2] = []
	var idx: Array[int] = []
	var quad := func(kind: int, ang: float, len: float, spd: float, wid: float) -> void:
		var k0 := vs.size()
		for c: Vector2 in [Vector2(0, -1), Vector2(1, -1), Vector2(1, 1), Vector2(0, 1)]:
			vs.append(Vector3(c.x, c.y, float(kind)))
			uv.append(Vector2(ang, len))
			uv2.append(Vector2(spd, wid))
		idx.append_array([k0, k0 + 1, k0 + 2, k0, k0 + 2, k0 + 3])
	var rng := RandomNumberGenerator.new()
	rng.seed = 7741
	quad.call(4, 0.0, 2.6, 0.0, 0.0)                       # 冲击环（先画，压在最底下）
	var lines: int = int(LINES * 0.5) if Nv.lite else LINES
	for i in lines:
		var a := TAU * (float(i) + rng.randf_range(-0.35, 0.35)) / float(lines)
		var far := rng.randf() < 0.3
		quad.call(2, a, rng.randf_range(0.5, 1.3) * (1.6 if far else 1.0), rng.randf_range(1.2, 2.4) * (1.9 if far else 1.0), rng.randf_range(0.8, 1.8))
	var sparks: int = int(SPARKS * 0.5) if Nv.lite else SPARKS
	for i in sparks:
		quad.call(3, rng.randf_range(0.0, TAU), 0.16, rng.randf_range(5.0, 11.0), rng.randf_range(0.9, 1.6))
	quad.call(1, 0.0, 6.5, 0.0, 0.32)                      # 宽的紫色横光（淡）
	quad.call(1, 0.0, 5.0, 0.0, 0.06)                      # 细的亮横光
	quad.call(1, PI * 0.5, 1.1, 0.0, 0.035)                # 短竖光
	quad.call(0, 0.0, 0.0, 0.0, 0.0)                       # 亮核
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array(vs)
	arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array(uv)
	arr[Mesh.ARRAY_TEX_UV2] = PackedVector2Array(uv2)
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array(idx)
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am
