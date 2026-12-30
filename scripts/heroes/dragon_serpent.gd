extends Node3D
## 整条神龙（化龙果实，2026-11-26）：ShenLong 网格（_tasks/fruit/bake_dragon.gd 预处理成脊线坐标）+ dragon_bend 着色器沿脊线弯。
## 用法（都是世界坐标）：
##   var d = DragonBody.make_serpent(12.0); parent.add_child(d); d.reset(head, fwd)
##   每帧 d.drive(head_pos)   → 身子沿头走过的轨迹按弧长跟随（蛇形），头停着时也有轻微游动
##   d.head_xf()              → 嘴的位置 + 朝向（-basis.z = 嘴朝的方向，basis.y = 头顶）
##   d.body_point(s)          → s = 0 头 … 1 尾 的脊线点（命中判定 / 特效挂点）
##   d.set_look(aw, ghost)    → aw 觉醒金赤；ghost 0 实体（带墨线描边、投影）… 1 半透明灵体
##   d.fade(to, dur)          → 渐显 / 渐隐（到 0 自己 queue_free，除非 free_at_zero = false）
## 节点自己挂在哪都行（Vfx.root / player.visual 下都可以）：轨迹存世界坐标，写给着色器前换成网格节点的本地坐标。
## 开销：实体 = 本体 1 + 描边 1 次绘制（+ 投影的阴影图 1 次 / 级联），灵体 = 深度底 1 + 半透明 1；鞍显示时各再多一套。

const N := 24                        # 脊线节数（着色器 SPN 同）
const MESH := preload("res://assets/fruit/shenlong_bend.res")
const MESH_SADDLE := preload("res://assets/fruit/shenlong_bend_saddle.res")
const SH_SOLID := preload("res://shaders/dragon_bend.gdshader")
const SH_LINE := preload("res://shaders/dragon_bend_outline.gdshader")
const SH_GHOST := preload("res://shaders/dragon_bend_ghost.gdshader")
const SH_DEPTH := preload("res://shaders/dragon_bend_depth.gdshader")
const TEX := preload("res://assets/fruit/shenlong_male2.png")
const TEX_E := preload("res://assets/fruit/shenlong_male2_L.png")
## 嘴在脊线坐标里的位置（bake_dragon 量的：头尖 s = 0、略低于中轴）：往后 2.5%、往下一点
const MOUTH_S := 0.012
const MOUTH_UP := -0.02
## 头部截面大约的上沿（量出来 0.147 是冠毛尖）：给 head_top() 用
const HEAD_UP := 0.06

## 配色：平时 = 模型本色（苍白蓝 + 金），灵体苍青；觉醒 = 金赤
const SPIRIT := Color(0.14, 0.5, 1.0)
const SPIRIT_RIM := Color(0.66, 0.95, 1.0)
const SPIRIT_AW := Color(1.0, 0.5, 0.1)
const SPIRIT_AW_RIM := Color(1.0, 0.88, 0.5)
const LINE := Color(0.035, 0.06, 0.15)
const LINE_AW := Color(0.2, 0.03, 0.02)

var length_m := 10.0:
	set(v):
		length_m = maxf(v, 0.5)
		for m in _all_mats():
			m.set_shader_parameter("body_len", length_m)
## 游动幅度（0 = 只跟轨迹，1 = 默认）；冲刺时可以调低让身子更直
var swim := 1.0
## 转弯时往弯里侧倾（0~1）
var bank := 1.0

var _mi: MeshInstance3D
var _mi_saddle: MeshInstance3D
var _solid: ShaderMaterial
var _line: ShaderMaterial
var _ghost_d: ShaderMaterial
var _ghost_c: ShaderMaterial
var _aw := false
var _ghost := 0.0
var _alpha := 1.0
var _tw: Tween

var _trail := PackedVector3Array()   # 头走过的点（[0] = 现在的头），世界坐标
var _head_up := Vector3.UP
var _pts := PackedVector3Array()     # 脊线 N 点（世界）
var _ups := PackedVector3Array()
var _loc_p := PackedVector3Array()
var _loc_u := PackedVector3Array()
var _ready_trail := false
var _auto := true                    # 没人 reset / drive 过：跟着节点自己的位置摆（预热、陈列用）
var _driven := false
var _t := 0.0
var _speed := 0.0
var _last_head := Vector3.ZERO
var _wave := 0.0
var _u0_prev := Vector3.UP
var _facing := false              # 2026-11-27 二期：drive_facing 在轨迹最前面插了一个「头」（下一次 drive 先把它拿掉）
## 自检用：全部龙身里出现过的最小「摊开度」（头尾直线距离 / 全长，≥ 8 米长的、被 drive 驱动的才算），和那条龙挂在谁下面
static var curl_min := 9.0
static var curl_who := ""
static var curl_by := {}              # 标签 → 最小摊开度（< 0.3 的才记）
static var cut_by := {}               # 标签 → 剪圈次数
## 剪圈（_untangle）开着没有；剪过几次（自检看）
var untangle := true
var untangled := 0
var _base := PackedVector3Array()     # 这一帧叠游动之前的脊线（剪圈那一下从它混过去）
var _snap_from := PackedVector3Array()
var _snap_k := 1.0
var _mdir := Vector3.ZERO             # 龙头最近几帧的位移（指数平均，不看轨迹：剪过圈的轨迹不再代表走向）
var _drv_prev := Vector3.INF


# 正式龙会在两种外观间切换，保留四张材质。预热的两条龙各只画一种，避免构造另一对后直接释放。
enum WarmLook { BOTH, SOLID, GHOST }


func _init(warm_look := WarmLook.BOTH) -> void:
	_pts.resize(N)
	_ups.resize(N)
	_loc_p.resize(N)
	_loc_u.resize(N)
	if warm_look != WarmLook.GHOST:
		_solid = ShaderMaterial.new()
		_solid.shader = SH_SOLID
		_solid.set_shader_parameter("tex_albedo", TEX)
		_solid.set_shader_parameter("tex_emis", TEX_E)
		_line = ShaderMaterial.new()
		_line.shader = SH_LINE
		_solid.next_pass = _line
	if warm_look != WarmLook.SOLID:
		_ghost_d = ShaderMaterial.new()
		_ghost_d.shader = SH_DEPTH
		_ghost_c = ShaderMaterial.new()
		_ghost_c.shader = SH_GHOST
		_ghost_c.set_shader_parameter("tex_albedo", TEX)
		_ghost_c.set_shader_parameter("tex_emis", TEX_E)
		_ghost_c.render_priority = 1
		_ghost_d.next_pass = _ghost_c
	if warm_look == WarmLook.GHOST:
		_ghost = 0.35
	_mi = MeshInstance3D.new()
	_mi.name = "DragonMesh"
	_mi.mesh = MESH
	# 网格顶点是脊线坐标，照搬网格的那些通用效果（Vfx.body_ghost 残影、神识描边）画出来是一坨：让它们跳过（残影用 afterimage()）
	_mi.set_meta("shenshi_ghost", true)
	add_child(_mi)
	for m in _all_mats():
		m.set_shader_parameter("body_len", length_m)
		m.set_shader_parameter("alpha", 1.0)
	_apply_look()


func _ready() -> void:
	process_priority = 60          # 在技能脚本（喂头位置）之后
	if not _ready_trail:
		_reset_at(global_position, -global_transform.basis.z)


func _all_mats() -> Array[ShaderMaterial]:
	# 预热也走正式的长度、透明度设置，不能把空缺的另一对传给参数循环。
	if _solid == null:
		return [_ghost_d, _ghost_c]
	if _ghost_d == null:
		return [_solid, _line]
	return [_solid, _line, _ghost_d, _ghost_c]


## 身体沿 -fwd 拉直排开（头在 head_pos）
func reset(head_pos: Vector3, fwd: Vector3) -> void:
	_auto = false
	_reset_at(head_pos, fwd)


func _reset_at(head_pos: Vector3, fwd: Vector3) -> void:
	var f := fwd.normalized() if fwd.length_squared() > 1e-6 else Vector3.FORWARD
	_facing = false
	_mdir = Vector3.ZERO
	_drv_prev = Vector3.INF
	_trail.clear()
	_trail.append(head_pos)
	_trail.append(head_pos - f * length_m * 1.2)
	_last_head = head_pos
	_speed = 0.0
	_ready_trail = true
	_rebuild()
	if is_inside_tree():
		_push()


## 每帧喂头的位置（世界）。up = 头顶大致朝哪（默认世界上方；俯冲 / 盘旋时脚本可以给侧倾）
## facing（可不给）= 龙头这会儿朝哪：给了的话，龙头朝前、身子往后退（后坐 / 回缩）时龙身被往后推，而不是甩过身来（_untangle）
func drive(head_pos: Vector3, up := Vector3.UP, facing := Vector3.ZERO) -> void:
	_auto = false
	if _facing:
		_facing = false
		if _trail.size() >= 2:
			_trail.remove_at(0)
	if not _ready_trail:
		_reset_at(head_pos, -global_transform.basis.z if is_inside_tree() else Vector3.FORWARD)
	_head_up = up.normalized() if up.length_squared() > 1e-6 else Vector3.UP
	if _drv_prev != Vector3.INF:
		var mv := head_pos - _drv_prev
		_mdir = _mdir * 0.7 + (mv if mv.length_squared() < 25.0 else Vector3.ZERO)      # 一帧挪 5 米以上 = 被瞬移，不算
	_drv_prev = head_pos
	var seg := length_m / float(N - 1)
	# 轨迹：头离上一个记下的点够远了就记一个新点，否则只挪最前那个
	if _trail.size() >= 2 and _trail[0].distance_to(_trail[1]) < seg * 0.35:
		_trail[0] = head_pos
	else:
		_trail.insert(0, head_pos)
	_trail[0] = head_pos
	if untangle:
		_untangle(seg, facing)
	# 剪掉超出全长的尾巴（留一节余量）
	var acc := 0.0
	for i in range(1, _trail.size()):
		acc += _trail[i].distance_to(_trail[i - 1])
		if acc > length_m + seg * 2.0 and i + 1 < _trail.size():
			_trail.resize(i + 1)
			break
	_driven = true
	_rebuild()



## 2026-11-30 用户报「飞龙缩成一团、卡住」：龙头原地打小圈 / 来回抖 / 掉头顺着自己身子往回冲时，轨迹在一小块地方层层叠起来，
## 龙身沿轨迹按弧长排开 → 整条龙折进一个球里（_tasks/fruit/curl_check.gd 量过：抖 20 秒头尾只剩全长的 0~8%；飞龙冲撞掉头那下 0.06）。
## 现在的头离更早的某个轨迹点很近（1.2 节以内），而中间那段轨迹绕了远路（弧长 > 直线 ×3 + 1.5 节）：
##   · 绕了一圈回来（那个点往后的老轨迹和头的走向相反）/ 往回退一小截（后坐、回缩，弧长不到 3 节）→ 剪掉中间那圈，身子接着圈之前的来路摆
##   · 掉头顺着身子往回冲一大截 → 老轨迹从那个点起整段丢掉，身子顺着新走的这段拉直到头后面（龙一下甩过身来，不再头尾叠在一起）
## 剪的那一下龙身不跳：0.2 秒从剪之前的样子混过去
func _untangle(seg: float, facing := Vector3.ZERO) -> void:
	var n := _trail.size()
	if n < 4:
		return
	var h := _trail[0]
	var r := seg * 1.2
	var arc := h.distance_to(_trail[1])
	var k_first := -1
	var k_last := -1
	for k in range(2, n):
		arc += _trail[k].distance_to(_trail[k - 1])
		if arc > length_m * 1.6:
			break
		var d := h.distance_to(_trail[k])
		if d < r and arc > d * 3.0 + seg * 1.5:
			if k_first < 0:
				k_first = k
			k_last = k
	if k_first < 2:
		return
	# 头的走向（最近几帧的位移）和老轨迹在那一点往尾巴去的方向
	var m := _mdir
	var kk := k_last
	var tail_dir := _trail[mini(kk + 1, n - 1)] - _trail[maxi(kk - 1, 0)]
	# 顺着身子往回冲（走向和老轨迹往尾巴去的方向一致、走得够快够直）才甩身；龙头朝前在往后退（给了 facing）/ 原地抖 → 剪圈
	var back := facing.length_squared() > 1e-6 and m.dot(facing) < 0.0
	var retrace := not back and m.normalized().dot(tail_dir.normalized()) > 0.3 and m.length() >= 0.3
	if not retrace:
		for i in k_last - 1:
			_trail.remove_at(1)
	else:
		_trail.resize(k_first)
	untangled += 1
	var ctag := str(get_meta("curl_tag")) if has_meta("curl_tag") else (str(get_parent().get_script().resource_path.get_file()) if get_parent() != null and get_parent().get_script() != null else "?")
	cut_by[ctag] = int(cut_by.get(ctag, 0)) + 1
	if _snap_k >= 1.0 or _snap_from.size() != N:
		_snap_from = PackedVector3Array(_base)
	_snap_k = 0.0


## 2026-11-27 化龙二期（工作者 A）：头朝 fwd 地驱动（化龙时跟在人身边的小龙魂）：头放在 head_pos，脖子沿 -fwd 接出去 neck × 全长，
## 脖子往后的身子照旧沿走过的轨迹跟随（人动 = 龙身顺着来路拖一下）；停着不动时身子沿 -fwd 排开、照常游动。和 drive() 换着用没问题
## relax（0 … 1，每次调用往「沿 -fwd 拉直、尾巴略垂」的姿势收多少）：停着不动时身子慢慢摆回头后面（不然从高处俯冲下来的那条竖着的轨迹一直留着）
func drive_facing(head_pos: Vector3, fwd: Vector3, up := Vector3.UP, neck := 0.16, relax := 0.0) -> void:
	var f := fwd.normalized() if fwd.length_squared() > 1e-6 else head_dir()
	drive(head_pos - f * length_m * neck, up, f)      # drive 先把上一回插的头拿掉
	if relax > 0.0 and _trail.size() >= 2:
		var acc := 0.0
		var prev := _trail[0]
		for i in range(1, _trail.size()):
			acc += _trail[i].distance_to(prev)
			prev = _trail[i]
			_trail[i] = _trail[i].lerp(_trail[0] - f * acc + Vector3.DOWN * acc * 0.12, relax)
	_trail.insert(0, head_pos)
	_facing = true
	_rebuild()

func _process(dt: float) -> void:
	_t += dt
	if not _ready_trail:
		return
	if _auto and _trail[0].distance_squared_to(global_position) > 1e-6:
		_reset_at(global_position, -global_transform.basis.z)
	var head := _trail[0]
	var sp := head.distance_to(_last_head) / maxf(dt, 1e-4)
	_last_head = head
	_speed = lerpf(_speed, sp, 1.0 - exp(-dt * 6.0))
	_wave += dt * (2.3 + minf(_speed, 30.0) * 0.12)
	if _snap_k < 1.0:
		_snap_k = minf(_snap_k + dt / 0.2, 1.0)
	if not _driven:
		_rebuild()
	elif length_m >= 8.0 and visible and _alpha > 0.3:
		var sp_k := _pts[0].distance_to(_pts[N - 1]) / length_m
		if sp_k < curl_min or sp_k < 0.3:
			var par := get_parent()
			var tag := str(get_meta("curl_tag")) if has_meta("curl_tag") else ""
			if tag == "":
				var scr: Script = par.get_script() if par != null else null
				tag = (scr.resource_path.get_file() if scr != null else str(par.name) if par != null else "?") + (" " + str(par.call("state_name")) + "/" + str(par.get("act")) if par != null and par.has_method("state_name") else "")
			if sp_k < curl_min:
				curl_min = sp_k
				curl_who = tag
			curl_by[tag] = minf(float(curl_by.get(tag, 9.0)), snappedf(sp_k, 0.01))
	_driven = false
	_push()


## 按弧长沿轨迹取 N 点，再叠游动、算每节的上方向
func _rebuild() -> void:
	if _trail.is_empty():
		return
	var seg := length_m / float(N - 1)
	var ti := 0
	var carry := 0.0          # 当前轨迹段上已经走过的距离
	_pts[0] = _trail[0]
	for k in range(1, N):
		var need := seg
		var p := _pts[k - 1]
		while true:
			if ti + 1 >= _trail.size():
				# 轨迹不够长：沿最后一段的方向接着往后排
				var d := Vector3.BACK
				if _trail.size() >= 2:
					d = (_trail[_trail.size() - 1] - _trail[_trail.size() - 2])
				elif k >= 2:
					d = _pts[k - 1] - _pts[k - 2]
				d = d.normalized() if d.length_squared() > 1e-8 else Vector3.BACK
				p += d * need
				break
			var a := _trail[ti]
			var b := _trail[ti + 1]
			var L := a.distance_to(b)
			var left := L - carry
			if left >= need:
				carry += need
				p = a.lerp(b, carry / maxf(L, 1e-6))
				break
			need -= left
			ti += 1
			carry = 0.0
			p = b
		_pts[k] = p
	# 剪圈之后的 0.2 秒：从剪之前的身形混过去（头那一点不动）
	if _snap_k < 1.0 and _snap_from.size() == N:
		var w := _snap_k * _snap_k * (3.0 - 2.0 * _snap_k)
		for k in range(1, N):
			_pts[k] = _snap_from[k].lerp(_pts[k], w)
	_base = PackedVector3Array(_pts)
	# 抹圆急弯（轨迹拐死角时截面会折穿）：两遍拉普拉斯平滑，头那一点不动
	for it in 2:
		var prev := _pts[0]
		for k in range(1, N - 1):
			var cur := _pts[k]
			_pts[k] = cur * 0.5 + (prev + _pts[k + 1]) * 0.25
			prev = cur
	# 游动：从头往尾传的横向 + 纵向波，头不动（s 小的地方包络为 0）；停着时更明显
	var idle := 1.0 - clampf(_speed / 10.0, 0.0, 1.0)
	var amp_s := length_m * (0.016 + 0.034 * idle) * swim
	var amp_u := length_m * (0.012 + 0.016 * idle) * swim
	var tangents: Array[Vector3] = []
	tangents.resize(N)
	for k in N:
		var a := _pts[maxi(k - 1, 0)]
		var b := _pts[mini(k + 1, N - 1)]
		var d := b - a
		tangents[k] = d.normalized() if d.length_squared() > 1e-8 else Vector3.BACK
	# 上方向：头取给定的 up，往后平行移过去，同时向「世界上方 + 转弯内倾」靠
	# 头的上方向：给定的 up 投到截面上；头竖直（俯冲 / 冲天）时 up 投影退化，接着用上一帧头的上方向（不然脖子处会拧一圈）
	var t0 := tangents[0]
	var u := _head_up - t0 * _head_up.dot(t0)
	var keep := _u0_prev - t0 * _u0_prev.dot(t0)
	if u.length_squared() < 0.09 and keep.length_squared() > 1e-4:
		u = keep.normalized().slerp(u.normalized(), clampf(u.length_squared() / 0.09, 0.0, 1.0)) if u.length_squared() > 1e-6 else keep
	if u.length_squared() < 1e-4:
		u = t0.cross(Vector3.RIGHT)
	u = u.normalized()
	for k in N:
		var t := tangents[k]
		var tr := (u - t * u.dot(t))
		tr = tr.normalized() if tr.length_squared() > 1e-6 else u
		var want := _head_up - t * _head_up.dot(t)
		if want.length_squared() > 0.04:
			want = want.normalized()
			# 转弯内倾：只看横向的那部分曲率（往侧面拐才侧倾；上下起伏 / 翻过山包不倾，不然上方向会被掰反）
			if bank > 0.0 and k > 0 and k < N - 1:
				var cv := tangents[k + 1] - tangents[k - 1]
				var side := t.cross(want).normalized()
				var cs := cv.dot(side) / (2.0 * seg)      # 带符号的 1/半径
				if absf(cs) > 1e-3:
					var lean := clampf(atan(cs * 3.5), -0.85, 0.85) * bank
					want = (want * cos(lean) + side * sin(lean)).normalized()
			tr = tr.slerp(want, 0.3) if tr.dot(want) > -0.95 else (tr + want * 0.6).normalized()
		u = tr.normalized()
		_ups[k] = u
	_u0_prev = _ups[0]
	if amp_s > 0.0:
		for k in range(1, N):
			var s := float(k) / float(N - 1)
			var env := smoothstep(0.0, 0.3, s) * (0.7 + 0.3 * s)
			var side := tangents[k].cross(_ups[k]).normalized()
			var ph := _wave - s * TAU * 1.35
			_pts[k] += side * sin(ph) * amp_s * env + _ups[k] * sin(ph * 0.83 + 1.3) * amp_u * env


## 把脊线写给材质（换成网格节点的本地坐标）+ 更新包围盒
func _push() -> void:
	if not is_inside_tree():
		return
	var inv := _mi.global_transform.affine_inverse()
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for k in N:
		var p: Vector3 = inv * _pts[k]
		_loc_p[k] = p
		_loc_u[k] = (inv.basis * _ups[k]).normalized()
		lo = lo.min(p)
		hi = hi.max(p)
	var r := length_m * 0.28 / maxf(_mi.global_transform.basis.get_scale().x, 1e-3)
	_mi.custom_aabb = AABB(lo - Vector3.ONE * r, hi - lo + Vector3.ONE * r * 2.0)
	var mats: Array = [_ghost_d, _ghost_c] if _ghost > 0.001 else [_solid, _line]
	for m: ShaderMaterial in mats:
		m.set_shader_parameter("sp_pos", _loc_p)
		m.set_shader_parameter("sp_up", _loc_u)
	if _mi_saddle != null:
		_mi_saddle.custom_aabb = _mi.custom_aabb


## 脊线上 s 处（0 头 … 1 尾）的点，世界坐标
func body_point(s: float) -> Vector3:
	var f := clampf(s, 0.0, 1.0) * float(N - 1)
	var i := mini(int(f), N - 2)
	var t := f - float(i)
	var p0 := _pts[maxi(i - 1, 0)]
	var p1 := _pts[i]
	var p2 := _pts[i + 1]
	var p3 := _pts[mini(i + 2, N - 1)]
	if i == 0:
		p0 = p1 * 2.0 - p2
	if i + 2 > N - 1:
		p3 = p2 * 2.0 - p1
	return 0.5 * (2.0 * p1 + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t * t * t)


## 头朝的方向（世界，单位向量）
func head_dir() -> Vector3:
	var d := _pts[0] - body_point(0.06)
	return d.normalized() if d.length_squared() > 1e-8 else -global_transform.basis.z


## 嘴的位置 + 朝向：origin = 嘴，-basis.z = 嘴朝的方向，basis.y = 头顶
func head_xf() -> Transform3D:
	var f := head_dir()
	var u := _ups[0] - f * _ups[0].dot(f)
	u = u.normalized() if u.length_squared() > 1e-6 else Vector3.UP
	var o := body_point(MOUTH_S) + u * MOUTH_UP * length_m
	var x := u.cross(-f).normalized()       # basis.x = y × z（z = -f）
	return Transform3D(Basis(x, u, -f), o)


## 头顶（冠毛上方一点）：飘字 / 光环挂点
func head_top() -> Vector3:
	return _pts[0] + _ups[0] * HEAD_UP * length_m - head_dir() * length_m * 0.04


func set_look(aw: bool, ghost := 0.0) -> void:
	_aw = aw
	_ghost = clampf(ghost, 0.0, 1.0)
	_apply_look()
	_push()


func _apply_look() -> void:
	var g := _ghost > 0.001
	_mi.material_override = _ghost_d if g else _solid
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if g or Vfx.lite else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var a := 1.0 if _aw else 0.0
	# 仅给实际创建的材质写入同一套配色，固定灵体不再先按实体初始化一遍。
	if _solid != null:
		_solid.set_shader_parameter("aw", a)
		_solid.set_shader_parameter("rim_col", SPIRIT_AW if _aw else SPIRIT)
		_solid.set_shader_parameter("rim_k", 0.9 if _aw else 0.55)
		_solid.set_shader_parameter("emis_k", 1.6 if _aw else 2.0)      # 2026-11-26 复审：2.4 把金身刷平（流光 / 碎闪在着色器里另加）
		_line.set_shader_parameter("line_color", LINE_AW if _aw else LINE)
	if _ghost_c != null:
		_ghost_c.set_shader_parameter("aw", a)
		_ghost_c.set_shader_parameter("ghost", _ghost)
		_ghost_c.set_shader_parameter("spirit", SPIRIT_AW if _aw else SPIRIT)
		_ghost_c.set_shader_parameter("rim_col", SPIRIT_AW_RIM if _aw else SPIRIT_RIM)
		_ghost_c.set_shader_parameter("glow", 1.9 if _aw else 1.6)
	if _mi_saddle != null:
		_mi_saddle.material_override = _mi.material_override
		_mi_saddle.cast_shadow = _mi.cast_shadow


## 金鞍（默认不显示：玩家是变成龙，不是骑龙）
func set_saddle(on: bool) -> void:
	if on == (_mi_saddle != null):
		return
	if on:
		_mi_saddle = MeshInstance3D.new()
		_mi_saddle.name = "DragonSaddle"
		_mi_saddle.mesh = MESH_SADDLE
		_mi_saddle.set_meta("shenshi_ghost", true)
		add_child(_mi_saddle)
		_apply_look()
		_push()
	else:
		_mi_saddle.queue_free()
		_mi_saddle = null


## 受击 / 出场的一下闪白（实体才有）
func flash(v := 1.0, dur := 0.18) -> void:
	_solid.set_shader_parameter("flash", v)
	var tw := create_tween()
	tw.tween_method(func(x: float) -> void: _solid.set_shader_parameter("flash", x), v, 0.0, dur)


## 离镜头多近开始淡掉（米，a 全透明 … b 不透明）：着色器默认实体 1.5 ~ 3.5、灵体 3 ~ 6；身边游的小龙魂给小一点
func set_near_fade(a: float, b: float) -> void:
	for m in _all_mats():
		m.set_shader_parameter("near_fade", Vector2(a, b))


## 整体透明度（0~1，直接设）
func set_alpha(a: float) -> void:
	_alpha = clampf(a, 0.0, 1.0)
	for m in _all_mats():
		m.set_shader_parameter("alpha", _alpha)
	visible = _alpha > 0.002


## 渐显 / 渐隐；到 0 且 free_at_zero 时自己 queue_free
func fade(to: float, dur: float, free_at_zero := true) -> void:
	if _tw != null and _tw.is_valid():
		_tw.kill()
	if dur <= 0.0:
		set_alpha(to)
		if to <= 0.0 and free_at_zero:
			queue_free()
		return
	visible = true
	_tw = create_tween()
	_tw.tween_method(set_alpha, _alpha, clampf(to, 0.0, 1.0), dur)
	if to <= 0.0 and free_at_zero:
		_tw.tween_callback(queue_free)


func alpha() -> float:
	return _alpha


func is_ghost() -> bool:
	return _ghost > 0.001


## 残影：按现在的身形冻住一份半透明灵体（1 次绘制），dur 秒淡掉后自己删。col 不给 = 按配色（平时苍青 / 觉醒金）。
## 挂在 Vfx.root 下（没有就挂父节点下）。Vfx.body_ghost 对神龙不适用（网格顶点是脊线坐标），用这个
func afterimage(col := Color(0, 0, 0, 0), alpha_k := 0.55, dur := 0.32) -> Node3D:
	if not is_inside_tree() or not _ready_trail:
		return null
	var host: Node = Vfx.root if Vfx.root != null and is_instance_valid(Vfx.root) else get_parent()
	if host == null:
		return null
	var c := col if col.a > 0.0 else (SPIRIT_AW if _aw else SPIRIT)
	var m := ShaderMaterial.new()
	m.shader = SH_GHOST
	m.set_shader_parameter("tex_albedo", TEX)
	m.set_shader_parameter("tex_emis", TEX_E)
	m.set_shader_parameter("aw", 1.0 if _aw else 0.0)
	m.set_shader_parameter("ghost", 0.85)
	m.set_shader_parameter("spirit", Color(c.r, c.g, c.b))
	m.set_shader_parameter("rim_col", (SPIRIT_AW_RIM if _aw else SPIRIT_RIM))
	m.set_shader_parameter("glow", 1.8)
	m.set_shader_parameter("body_len", length_m)
	m.set_shader_parameter("flutter", 0.0)
	m.set_shader_parameter("alpha", alpha_k)
	var pts := PackedVector3Array(_pts)
	var ups := PackedVector3Array(_ups)
	m.set_shader_parameter("sp_pos", pts)
	m.set_shader_parameter("sp_up", ups)
	var mi := MeshInstance3D.new()
	mi.name = "DragonAfterimage"
	mi.mesh = MESH
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("shenshi_ghost", true)
	host.add_child(mi)
	mi.global_transform = Transform3D.IDENTITY       # 脊线点直接是世界坐标
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for p in pts:
		lo = lo.min(p)
		hi = hi.max(p)
	var r := length_m * 0.28
	mi.custom_aabb = AABB(lo - Vector3.ONE * r, hi - lo + Vector3.ONE * r * 2.0)
	var tw := mi.create_tween()
	tw.tween_method(func(x: float) -> void: m.set_shader_parameter("alpha", x), alpha_k, 0.0, dur).set_ease(Tween.EASE_IN)
	tw.tween_callback(mi.queue_free)
	return mi


## 给残影 / 剪影用：现在显示的那个网格节点
func mesh_node() -> MeshInstance3D:
	return _mi
