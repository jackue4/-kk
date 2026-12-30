extends "res://scripts/boss_kit/bk_boss.gd"
## TB-01 东京铁塔 Boss「烛阴」的身体（设计 _tasks/tt_boss/DESIGN.md）。boss_kit 的基类是给「站在地上的巨像」写的，这里把身体那一层换成会飞的龙：
## · 模型自己载（content/map_tokyo_tower/models/tt_boss/fire_dragon.glb，不在 assets/creatures 里），放大 SCALE 倍，换成自己的三渲二材质（shaders/tt_boss/tb_dragon.gdshader）；
## · 飞行：本体原点（= 模型脚下那一点）往 f_goal 飞（限速 f_max、加速度 f_acc，到点刹得住），或者照 fly_track() 给的轨迹走；
##   朝向三种（朝目标 / 朝飞行方向 / 招式自己定），俯仰 / 侧倾按速度和转弯自动算，绕身体中心转；
## · 骨骼程序层：动画（6 段，全是整身的）推进之后，再给脖子 / 头 / 下颌 / 两翼 / 尾巴叠一层旋转 —— 张嘴、盯人、展翼 / 收翼、甩尾；
## · 部位：龙首 / 炉心 / 龙躯 / 两翼（各有自己的血）/ 龙尾。
## 招式、阶段、演出在 tb_boss.gd（继承这个）。故意不写 class_name。

const GLB := "models/tt_boss/fire_dragon.glb"
const SH_BODY := preload("res://shaders/tt_boss/tb_dragon.gdshader")
const SH_HULL := preload("res://shaders/tt_boss/tb_hull.gdshader")
const SCALE := 10.0
const MODEL_H := 3.24                           # 悬停姿势的身高（模型单位）
const PIVOT := Vector3(0.0, 1.5, -0.1)          # 俯仰 / 侧倾绕的点（模型单位：悬停时的身体中心）
const WING_HP := 0.05                           # 每只翼自己的血 = 总血 × 这个

# 动画编号
const A_HOVER := "100100"
const A_FLY := "100101"
const A_HURT := "100107"
const A_HOP := "100109"
const A_LAND := "100130"       # 0.7 人立 → 1.42 落地 → 地面站姿（2.8~4.25 低头）→ 5.67 起飞
const A_ACT := "110056"        # 0.58 人立 → 1.17 砸下 → 1.75~2.33 低头前探 → 2.92~3.5 头横扫 → 4.67 回悬停

# ---------- 飞行 ----------
var f_goal := Vector3.ZERO
var f_vel := Vector3.ZERO
var f_max := 26.0
var f_acc := 30.0
var f_face := 0                 # 0 朝目标 · 1 朝飞行方向 · 2 朝 _yaw_goal（招式自己定）
var f_auto := true              # 俯仰 / 侧倾自动算
var f_pitch := 0.0
var f_roll := 0.0
var f_pitch_goal := 0.0
var f_roll_goal := 0.0
var f_min_alt := 0.0            # 原点最低离地多高
var f_ceil_y := INF             # 限高：原点最高到这个世界高度（INF = 不限；演出 / 踞塔时本体自己放开）
var _ceil := INF                # 轨迹上实际生效的上限：开限高那一刻人还在上面，就从当时的高度按 CEIL_SINK 降下来，不瞬移
const CEIL_BAND := 10.0         # 轨迹离上限这么近就开始往下压（软顶：压成一道平缓的弧，不是一刀切平）
const CEIL_SINK := 26.0
const F_BRAKE := 110.0          # 急刹（米 / 秒²）：速度超过 f_max 的那一截按这个减
var auto_anim := true           # 悬停 / 前飞的动画按速度自动切（出招时招式自己播）
var landed := false             # 落在地上了（地面站姿）
var pose_lock := false          # 自检摆姿势：动画不自动切
var _trk := Callable()          # 轨迹：(u 0~1) -> Vector3
var _trk_t := 0.0
var _trk_len := 1.0
var _trk_done := Callable()
var _trk_ease := 0              # 0 匀速 · 1 缓入缓出 · 2 缓出 · 3 缓入
var f_turn_min := 6.5           # f_face == 1（朝飞行方向）时转身至少这么快（弧度 / 秒）：身子跟得上轨迹，不会横着 / 倒着飞
var _trk_dir := Vector3.ZERO    # 轨迹上往前 0.16 秒那一点减现在的位置（身子先于位置转过去）
var _yaw_rate := 0.0            # 这一帧转身多快（尾巴 / 脖子的随动读它）

# ---------- 骨骼程序层（都是目标值，每帧缓过去）----------
var jaw_goal := 0.0             # 0 闭 → 1 张到头
var look_goal := 0.0            # 0 不管 → 1 头颈盯着 look_pt
var look_pt := Vector3.ZERO
var look_player := true         # look_pt 每帧取目标的位置
var neck_yaw_add := 0.0         # 招式另加的脖子偏转（弧度；吐息横扫）
var neck_pitch_add := 0.0
var wing_lift_goal := 0.0       # + 两翼上扬（弧度）
var wing_sweep_goal := 0.0      # + 两翼后掠
var tail_yaw_goal := 0.0        # 整条尾巴甩到一边
var tail_wave := 1.0            # 尾巴自己摆的幅度
var _jaw := 0.0
var _look := 0.0
var _look_yaw := 0.0
var _look_pitch := 0.0
var _wing_lift := 0.0
var _wing_sweep := 0.0
var _tail_yaw := 0.0
var _bi := {}                   # 名字 → 骨骼编号
var _bx := {}                   # 骨骼编号 → 这一帧叠加的旋转（骨架空间）
var _bx_piv := {}               # 骨骼编号 → 绕哪一点转（骨架空间；没有 = 绕骨骼自己）
var _bx_order: Array[int] = []
var _bx_bq := {}                # 动画写的原值
var _bx_bp := {}
var _bx_wq := {}                # 我上一帧写进去的
var _bx_wp := {}
var _skb := Basis.IDENTITY      # 骨架空间 → 模型空间（只有朝向）
var _skb_inv := Basis.IDENTITY

# ---------- 材质 ----------
var body_mat: ShaderMaterial
var hull_mat: ShaderMaterial
var heat_goal := 0.0
var thr_goal := 0.0             # 喉火 0 → 1
var _heat := 0.0
var _thr := 0.0
var burn := 0.0                 # 击败：0 → 1 烧尽


# ====================================================================
# 搭建
# ====================================================================

func _ready() -> void:
	BkFx.setup(self, fx_palette, mobile)
	_m = Node3D.new()
	_m.name = "Model"
	add_child(_m)
	# 烛阴只在本图登场，沿用关卡已取得的内容包引用，避免首包重复携带模型。
	var content := get_tree().root.get_node("Content")
	var ps := content.call("load_res", "map_tokyo_tower", GLB) as PackedScene
	if ps == null:
		push_error("tb_dragon: 没有模型 " + GLB)
		return
	var root := ps.instantiate() as Node3D
	_m.add_child(root)
	_meshes = root.find_children("*", "MeshInstance3D", true, false)
	var players: Array = root.find_children("*", "AnimationPlayer", true, false)
	_anim = players[0] if not players.is_empty() else null
	_sk = (root.find_children("*", "Skeleton3D", true, false)[0]) as Skeleton3D
	s = SCALE
	height = MODEL_H * s
	_m.scale = Vector3.ONE * s
	_m.set_meta("base_y", 0.0)
	_m.set_meta("box_y", 0.0)
	if _anim != null:
		_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		for n: String in _anim.get_animation_list():
			_clips[n.get_slice("_", n.get_slice_count("_") - 1)] = n
		_anim.play(str(_clips[A_HOVER]), 0.0)
		_anim.advance(0.0)
	_sk.force_update_all_bone_transforms()
	_skb = (_m.global_transform.affine_inverse() * _sk.global_transform).basis.orthonormalized()
	_skb_inv = _skb.inverse()
	_make_mats()
	_ov = body_mat          # 基类每帧往 _ov 写 flash：龙身材质自己有这个参数
	wreck = BkWreck.new()
	wreck.name = "Wreck"
	wreck.set("level", level)
	wreck.set("mobile", mobile)
	add_child(wreck)
	for nm: String in ["Bip01 Neck", "Bip01 Neck1", "Bip01 Neck2", "Bip01 Head", "Mouth_bone", "Bone052", "Bone062", "Bone040", "Bone041", "Bone042", "Bone043"]:
		var i := _sk.find_bone(nm)
		if i < 0:
			push_warning("tb_dragon: 没有骨骼 " + nm)
			continue
		_bi[nm] = i
		_bx_order.append(i)
	_bx_order.sort()
	_build()
	visible = false
	set_physics_process(false)


func _make_mats() -> void:
	var tex: Texture2D = null
	for mi: MeshInstance3D in _meshes:
		if mi.mesh == null:
			continue
		for si in mi.mesh.get_surface_count():
			var m0 := mi.mesh.surface_get_material(si) as BaseMaterial3D
			if m0 != null and m0.albedo_texture != null:
				tex = m0.albedo_texture
	body_mat = ShaderMaterial.new()
	body_mat.shader = SH_BODY
	body_mat.set_shader_parameter("tex", tex)
	body_mat.set_shader_parameter("rim_col", col_main)
	hit_tone = Color(0.35, 0.85, 1.0)      # 红甲金件：裂纹用冷青才分得出来
	body_mat.set_shader_parameter("bh_col", hit_tone)
	if not mobile:
		hull_mat = ShaderMaterial.new()
		hull_mat.shader = SH_HULL
		hull_mat.set_shader_parameter("tex", tex)
		body_mat.next_pass = hull_mat
	for mi: MeshInstance3D in _meshes:
		mi.material_override = body_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if mobile else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mi.extra_cull_margin = height * 2.0
	var sun: Variant = level.get("sun") if level != null else null
	if sun is DirectionalLight3D:
		body_mat.set_shader_parameter("sun_dir", (sun as DirectionalLight3D).global_basis.z)


func _build() -> void:
	_off("throat", "Bip01 Head", Vector3.ZERO)
	_off("head", "Bip01 Head", Vector3(0.0, 12.0, -30.0))
	_off("mouth", "Mouth_bone", Vector3(0.0, 4.0, 0.0))
	_off("jaw_hinge", "Bip01 Head", Vector3(0.0, -10.0, 0.0))
	_off("chest", "105", Vector3.ZERO)
	_off("core", "105", Vector3(0.0, -8.0, -28.0))
	_off("body", "Bip01 Spine", Vector3(0.0, 12.0, 24.0))
	_off("wing_l", "Bone062", Vector3(95.0, 105.0, 15.0))
	_off("wing_r", "Bone052", Vector3(-95.0, 105.0, 15.0))
	_off("wtip_l", "Bone062", Vector3(165.0, 185.0, 30.0))
	_off("wtip_r", "Bone052", Vector3(-165.0, 185.0, 30.0))
	_off("tail", "Bone042", Vector3(0.0, 0.0, 20.0))
	_off("tail_tip", "Bone043", Vector3(0.0, 0.0, 40.0))
	_off("hand_l", "Bip01 L Hand", Vector3.ZERO)
	_off("hand_r", "Bip01 R Hand", Vector3.ZERO)
	_off("foot_l", "Bip01 L Foot", Vector3.ZERO)
	_off("foot_r", "Bip01 R Foot", Vector3.ZERO)
	add_part("head", 0.42, 1.25, 0.0, "龙首")
	add_part("core", 0.34, 1.0, 0.0, "炉心")
	add_part("body", 0.6, 0.8)
	add_part("wing_l", 0.55, 1.1, WING_HP, "金翎翼")
	add_part("wing_r", 0.55, 1.1, WING_HP, "金翎翼")
	add_part("tail", 0.36, 0.9, 0.0, "龙尾")


## 骨骼挂点在骨架空间里的位置（厘米）
func spt(key: String) -> Vector3:
	var o: Array = _offs[key]
	var pose := _sk.get_bone_global_pose(int(o[0]))
	return pose.origin + pose.basis * (o[1] as Vector3)


func mouth_pos() -> Vector3:
	return pt("mouth")


## 嘴朝哪（从头骨到嘴尖）
func mouth_dir() -> Vector3:
	var d := pt("mouth") - pt("throat")
	return d.normalized() if d.length_squared() > 1e-6 else _fwd()


## 身体中心（飞行姿态绕的那一点）
func body_center() -> Vector3:
	return global_position + Vector3.UP * PIVOT.y * s


## 朝向（带俯仰）：龙头指的方向
func nose() -> Vector3:
	return (global_basis * Basis(Vector3.RIGHT, f_pitch) * Vector3.FORWARD).normalized()


# ====================================================================
# 飞行
# ====================================================================

func fly_to(p: Vector3, spd := -1.0, acc := -1.0) -> void:
	_trk = Callable()
	f_goal = p
	if spd > 0.0:
		f_max = spd
	if acc > 0.0:
		f_acc = acc


## 照轨迹飞：fn(u) -> 原点的世界位置，dur 秒走完（ease：0 匀速 · 1 缓入缓出 · 2 缓出 · 3 缓入 · 4 两头略缓），走完调 done
func fly_track(fn: Callable, dur: float, ease := 1, done := Callable()) -> void:
	_trk = fn
	_trk_t = 0.0
	_trk_len = maxf(dur, 0.05)
	_trk_ease = ease
	_trk_done = done


## 沿一串点飞（Catmull-Rom 样条穿过每个点，按弧长走：速度只由 ease 决定，点疏点密不影响），dur 秒走完
func fly_path(pts: Array[Vector3], dur: float, ease := 1, done := Callable()) -> void:
	var n := pts.size()
	if n < 2:
		return
	var samp: Array[Vector3] = []
	var acc: Array[float] = []
	var per := 14
	var tot := 0.0
	for i in n - 1:
		var a := pts[maxi(i - 1, 0)]
		var b := pts[i]
		var c := pts[i + 1]
		var d := pts[mini(i + 2, n - 1)]
		for j in per:
			var t := float(j) / float(per)
			var q := 0.5 * ((2.0 * b) + (c - a) * t + (2.0 * a - 5.0 * b + 4.0 * c - d) * t * t + (3.0 * b - a - 3.0 * c + d) * t * t * t)
			if not samp.is_empty():
				tot += samp[samp.size() - 1].distance_to(q)
			samp.append(q)
			acc.append(tot)
	tot += samp[samp.size() - 1].distance_to(pts[n - 1])
	samp.append(pts[n - 1])
	acc.append(tot)
	fly_track(func(u: float) -> Vector3:
		var want := u * tot
		var lo := 0
		var hi := acc.size() - 1
		while hi - lo > 1:
			var mid := (lo + hi) >> 1
			if acc[mid] <= want:
				lo = mid
			else:
				hi = mid
		var seg := acc[hi] - acc[lo]
		return samp[lo].lerp(samp[hi], clampf((want - acc[lo]) / seg, 0.0, 1.0) if seg > 1e-4 else 0.0), dur, ease, done)


func fly_stop() -> void:
	_trk = Callable()
	_trk_done = Callable()
	f_goal = global_position
	f_vel = Vector3.ZERO


func on_track() -> bool:
	return _trk.is_valid()


func at_goal(tol := 3.0) -> bool:
	return not _trk.is_valid() and global_position.distance_to(_goal()) < tol


## 往哪飞（限高时目标点压到上限以下：人在上限之上就照平常的飞法自己降下来）
func _goal() -> Vector3:
	return Vector3(f_goal.x, minf(f_goal.y, f_ceil_y - CEIL_BAND), f_goal.z)      # 上限底下留出软顶那一段：只有轨迹的弧顶进得去


## 轨迹上的点过软顶：离上限 CEIL_BAND 以内开始压，越往上压得越狠，永远到不了上限
func _soft_top(p: Vector3) -> Vector3:
	if not is_finite(_ceil):
		return p
	var y0 := _ceil - CEIL_BAND
	if p.y > y0:
		p.y = y0 + CEIL_BAND * (1.0 - exp(-(p.y - y0) / CEIL_BAND))
	return p


## 贴地 / 悬停高度：原点离地 h 的那一点
func over(x: float, z: float, h: float) -> Vector3:
	return Vector3(x, _gy(x, z) + h, z)


static func _ease(u: float, kind: int) -> float:
	match kind:
		1:
			return u * u * (3.0 - 2.0 * u)
		2:
			return 1.0 - (1.0 - u) * (1.0 - u)
		3:
			return u * u
		4:
			return lerpf(u, u * u * (3.0 - 2.0 * u), 0.7)      # 两头软一点、中间差不多匀速
	return u


func _tick_body(dt: float) -> void:
	var prev := global_position
	if puppet and net_pos.is_finite() and state != S.RISE and state != S.DYING and state != S.DEAD and not _trk.is_valid():
		var kf := 1.0 - exp(-7.0 * dt)
		global_position.x += (net_pos.x - global_position.x) * kf
		global_position.z += (net_pos.z - global_position.z) * kf
	var capped := is_finite(f_ceil_y)
	if not capped:
		_ceil = INF
	if _trk.is_valid():
		if capped:
			_ceil = maxf(f_ceil_y, (_ceil - CEIL_SINK * dt) if is_finite(_ceil) else (prev.y + CEIL_BAND))
		_trk_t += dt
		var u := clampf(_trk_t / _trk_len, 0.0, 1.0)
		global_position = _soft_top(_trk.call(_ease(u, _trk_ease)))
		if capped and prev.y <= f_ceil_y:
			global_position.y = minf(global_position.y, f_ceil_y)       # 本来就在上限以下的，无论如何不让冒上去
		_trk_dir = Vector3.ZERO
		if u < 1.0:
			var u2 := clampf((_trk_t + 0.16) / _trk_len, 0.0, 1.0)
			_trk_dir = _soft_top(_trk.call(_ease(u2, _trk_ease))) - global_position
		if u >= 1.0:
			var done := _trk_done
			_trk = Callable()
			_trk_done = Callable()
			f_goal = global_position
			if done.is_valid():
				done.call()
	else:
		var to := _goal() - global_position
		var dist := to.length()
		var want := Vector3.ZERO
		if dist > 0.05:
			want = to / dist * minf(f_max, sqrt(2.0 * f_acc * dist))
		# 招式轨迹甩出来的余速（冲撞招收尾时每秒六七十到一百米）单靠 f_acc 刹不住：一阶悬停的 f_acc 只有 14，
		# 会顺着惯性往外、往上再滑出去一百多米（2026-12-15 负责人：打着打着会飞很高）。超过限速的那一截用急刹
		var rate := f_acc
		if f_vel.length() > f_max + 2.0:
			rate = maxf(f_acc, F_BRAKE)
		elif f_vel.dot(to) < 0.0:
			rate = maxf(f_acc, 40.0)          # 正背着目标飞：也刹快一点
		f_vel = f_vel.move_toward(want, rate * dt)
		if capped and f_vel.y > 0.0:
			# 限高：越接近上限越不让往上冲；已经在上限以上就先把上冲收掉（目标点压在上限以下，会自己降回来）
			var room := f_ceil_y - global_position.y
			if room > 0.0:
				f_vel.y = minf(f_vel.y, room * 3.0)
			else:
				f_vel.y = move_toward(f_vel.y, 0.0, 90.0 * dt)
		global_position += f_vel * dt
		if capped:
			_ceil = maxf(f_ceil_y, global_position.y + CEIL_BAND)       # 接下来要是走轨迹，从现在这个高度接着往下压
	var g := _gy(global_position.x, global_position.z)
	if global_position.y < g + f_min_alt:
		global_position.y = g + f_min_alt
	if dt > 1e-5:
		var v := (global_position - prev) / dt
		f_vel = v if _trk.is_valid() else f_vel.lerp(v, 0.5)
	hover = global_position.y - g
	# 朝向
	var hv := Vector2(f_vel.x, f_vel.z)
	match f_face:
		0:
			_face_player(false)
		1:
			# 照轨迹飞：朝轨迹前面一点的方向（先转头再过弯）；自由飞：朝速度方向
			var lead := _trk_dir if _trk.is_valid() and _trk_dir.length_squared() > 0.04 else f_vel
			if Vector2(lead.x, lead.z).length() > (0.3 if _trk.is_valid() else 2.0):
				_yaw_goal = atan2(-lead.x, -lead.z)
	var y0 := _yaw
	if f_face == 1:
		# 差得多转得快、快对上了慢下来（不是匀速硬拧）
		var gap_a := absf(angle_difference(_yaw, _yaw_goal))
		_yaw = rotate_toward(_yaw, _yaw_goal, minf(maxf(_turn, f_turn_min), gap_a * 9.0 + 0.25) * dt)
	else:
		_yaw = rotate_toward(_yaw, _yaw_goal, _turn * dt)
	rotation.y = _yaw
	var yaw_rate := angle_difference(y0, _yaw) / maxf(dt, 1e-4)
	_yaw_rate = lerpf(_yaw_rate, yaw_rate, 1.0 - exp(-10.0 * dt))
	# 姿态：朝飞行方向时按爬升 / 俯冲角抬头低头；悬停时往前飞低一点头、往后退抬一点；转弯 / 横移时侧倾
	if f_auto:
		var fw := _fwd()
		var fs := f_vel.dot(fw)
		var side := f_vel.dot(fw.cross(Vector3.UP))
		if f_face == 1 and f_vel.length() > 6.0:
			var cv := _trk_dir / 0.16 if _trk.is_valid() and _trk_dir.length_squared() > 0.04 else f_vel
			f_pitch_goal = clampf(atan2(cv.y, maxf(Vector2(cv.x, cv.z).length(), 0.01)) * 0.92, -1.3, 1.1)
			f_roll_goal = clampf(_yaw_rate * 0.55 - side * 0.012, -1.05, 1.05)
		else:
			f_pitch_goal = clampf(-fs * 0.006 + f_vel.y * 0.004, -0.3, 0.3)
			f_roll_goal = clampf(_yaw_rate * 0.45 - side * 0.012, -0.75, 0.75)
	f_pitch = lerpf(f_pitch, f_pitch_goal, 1.0 - exp(-(6.5 if _trk.is_valid() else 4.5) * dt))
	f_roll = lerpf(f_roll, f_roll_goal, 1.0 - exp(-(5.5 if _trk.is_valid() else 4.0) * dt))
	var b := Basis(Vector3.RIGHT, f_pitch) * Basis(Vector3.BACK, f_roll)
	var piv := PIVOT * s
	_m.transform = Transform3D(b.scaled(Vector3.ONE * s), piv - b * piv)
	# 悬停 / 前飞的动画按速度切
	if pose_lock:
		pass
	elif auto_anim and not landed and (state == S.IDLE or state == S.MOVE or state == S.ATTACK or state == S.ULT):
		var sp := f_vel.length()
		if _loop != A_FLY and sp > 14.0:
			_loop_play(A_FLY, 1.15, 0.3)
		elif _loop != A_HOVER and sp < 9.0:
			_loop_play(A_HOVER, 1.0, 0.35)
	elif state == S.IDLE and not auto_anim:
		auto_anim = true
	_tick_wreck(dt)
	_tick_mats(dt)
	var off := Vector2(global_position.x - home.x, global_position.z - home.z)
	if off.length() > roam:
		off = off.normalized() * roam
		global_position.x = home.x + off.x
		global_position.z = home.z + off.y


## 身子 / 翼尖 / 尾巴 / 爪子扫进楼里就拆（基类那套是按「站在地上的巨像」写的，这里按身体上的几个点查）
func _tick_wreck(dt: float) -> void:
	_wreck_t -= dt
	if _wreck_t > 0.0 or wreck == null or state == S.DORMANT or state == S.DEAD:
		return
	_wreck_t = 0.1
	var bc := body_center()
	for k: String in ["head", "body", "tail", "wtip_l", "wtip_r", "hand_l", "hand_r"]:
		var p := pt(k)
		if bool(wreck.call("inside", p)):
			wreck.call("hit", p, 7.0, 2.6, _flat(p - bc) if k != "body" else _fwd(), k != "body", false)


func _tick_mats(dt: float) -> void:
	if body_mat == null:
		return
	_heat = move_toward(_heat, heat_goal, dt * 0.5)
	_thr = move_toward(_thr, thr_goal, dt * (1.6 if thr_goal > _thr else 2.5))
	body_mat.set_shader_parameter("heat", _heat)
	body_mat.set_shader_parameter("t", _t)
	body_mat.set_shader_parameter("thr_k", _thr)
	if _thr > 0.001:
		body_mat.set_shader_parameter("thr_a", spt("chest"))
		body_mat.set_shader_parameter("thr_b", spt("mouth"))
	body_mat.set_shader_parameter("burn", burn)
	if hull_mat != null:
		hull_mat.set_shader_parameter("burn", burn)


# ====================================================================
# 骨骼程序层
# ====================================================================

func _tick_anim(dt: float) -> void:
	super(dt)
	if _sk == null or _bx_order.is_empty():
		return
	_pose_extra(dt)
	_apply_bones()


## 模型空间里绕 axis 转 ang → 骨架空间的旋转
func _mrot(axis: Vector3, ang: float) -> Basis:
	return _skb_inv * Basis(axis, ang) * _skb


func _pose_extra(dt: float) -> void:
	_bx.clear()
	_bx_piv.clear()
	var k4 := 1.0 - exp(-6.0 * dt)
	_jaw = lerpf(_jaw, jaw_goal, 1.0 - exp(-12.0 * dt))
	_look = lerpf(_look, look_goal, k4)
	_wing_lift = lerpf(_wing_lift, wing_lift_goal, k4)
	var fast := clampf((f_vel.length() - 30.0) / 50.0, 0.0, 1.0) if f_face == 1 and not landed else 0.0
	_wing_sweep = lerpf(_wing_sweep, maxf(wing_sweep_goal, fast * 0.4), k4)
	# 朝飞行方向飞的时候：尾巴甩在弯的外侧（滞后），脖子往弯里探
	var lag := clampf(-_yaw_rate * 0.6, -1.0, 1.0) if f_face == 1 and not landed else 0.0
	_tail_yaw = lerpf(_tail_yaw, tail_yaw_goal + lag, 1.0 - exp(-9.0 * dt))
	# 头颈：盯着 look_pt（按模型自己的朝向算偏多少），再加招式给的
	var yaw := 0.0
	var pitch := 0.0
	if _look > 0.01:
		if look_player and tgt() != null:
			look_pt = tgt_center()
		var d := _m.global_basis.orthonormalized().inverse() * (look_pt - pt("throat"))
		if d.length_squared() > 1.0:
			yaw = clampf(atan2(-d.x, -d.z), -1.2, 1.2)
			pitch = clampf(atan2(d.y, Vector2(d.x, d.z).length()), -0.95, 0.85)
	_look_yaw = lerpf(_look_yaw, yaw * _look, k4)
	_look_pitch = lerpf(_look_pitch, pitch * _look, k4)
	var ny := _look_yaw + neck_yaw_add - lag * 0.45 * (1.0 - _look)
	var np := _look_pitch + neck_pitch_add
	if absf(ny) > 0.002 or absf(np) > 0.002:
		var ws: Array[float] = [0.18, 0.24, 0.26, 0.32]
		var names: Array[String] = ["Bip01 Neck", "Bip01 Neck1", "Bip01 Neck2", "Bip01 Head"]
		for i in 4:
			if _bi.has(names[i]):
				_bx[_bi[names[i]]] = _mrot(Vector3.UP, ny * ws[i]) * _mrot(Vector3.RIGHT, np * ws[i])
	# 两翼
	if absf(_wing_lift) > 0.002 or absf(_wing_sweep) > 0.002:
		if _bi.has("Bone062"):
			_bx[_bi["Bone062"]] = _mrot(Vector3.UP, -_wing_sweep) * _mrot(Vector3.BACK, _wing_lift)
		if _bi.has("Bone052"):
			_bx[_bi["Bone052"]] = _mrot(Vector3.UP, _wing_sweep) * _mrot(Vector3.BACK, -_wing_lift)
	# 尾巴：自己慢慢摆 + 招式甩
	var tn: Array[String] = ["Bone040", "Bone041", "Bone042", "Bone043"]
	for i in 4:
		if not _bi.has(tn[i]):
			continue
		var a := _tail_yaw * 0.25 + tail_wave * 0.09 * sin(_t * 1.7 - float(i) * 0.9)
		var up := tail_wave * 0.05 * sin(_t * 1.1 - float(i) * 0.7)
		if absf(a) > 0.001 or absf(up) > 0.001:
			_bx[_bi[tn[i]]] = _mrot(Vector3.UP, a) * _mrot(Vector3.RIGHT, up)


func _apply_bones() -> void:
	# 下颌要在头颈转完之后再算（轴跟着头）：按骨骼编号从小到大，头在下颌前面
	for i: int in _bx_order:
		var cq := _sk.get_bone_pose_rotation(i)
		var cp := _sk.get_bone_pose_position(i)
		if not (_bx_wq.has(i) and cq.is_equal_approx(_bx_wq[i]) and cp.is_equal_approx(_bx_wp[i])):
			_bx_bq[i] = cq         # 动画这一帧写了新值（没写的话读回来的是我上一帧写的，沿用记着的原值）
			_bx_bp[i] = cp
		var bq: Quaternion = _bx_bq[i]
		var bp: Vector3 = _bx_bp[i]
		var q := bq
		var p := bp
		var r: Basis = _bx.get(i, Basis.IDENTITY)
		var is_jaw: bool = int(_bi.get("Mouth_bone", -1)) == i
		if is_jaw and _jaw > 0.002:
			# 下颌：绕头骨下面的铰点、沿头的横轴往下开
			var hg := _sk.get_bone_global_pose(int(_bi["Bip01 Head"]))
			var hr := _sk.get_bone_global_rest(int(_bi["Bip01 Head"]))
			var axis := (hg.basis.orthonormalized() * hr.basis.orthonormalized().inverse() * (_skb_inv * Vector3.RIGHT)).normalized()
			r = Basis(axis, -_jaw * 0.62)
			_bx_piv[i] = spt("jaw_hinge")
		if not r.is_equal_approx(Basis.IDENTITY):
			var par := _sk.get_bone_parent(i)
			var pg := _sk.get_bone_global_pose(par) if par >= 0 else Transform3D.IDENTITY
			var g := pg * Transform3D(Basis(bq), bp)
			var piv: Vector3 = _bx_piv.get(i, g.origin)
			var g2 := Transform3D(r * g.basis, piv + r * (g.origin - piv))
			var l := pg.affine_inverse() * g2
			q = l.basis.orthonormalized().get_rotation_quaternion()
			p = l.origin
		_sk.set_bone_pose_rotation(i, q)
		_sk.set_bone_pose_position(i, p)
		_bx_wq[i] = q
		_bx_wp[i] = p


# ====================================================================
# 基类里按「地上的巨像」写的几处：换成龙的
# ====================================================================

func rise(at: Vector3) -> void:
	home = Vector3(at.x, 0.0, at.z)
	global_position = at
	f_goal = at
	f_vel = Vector3.ZERO
	visible = true
	set_physics_process(true)
	state = S.RISE
	_state_t = 0.0
	_rise_k = 1.0
	phase = 0
	ult_done = false
	_face_player(true)
	_loop_play(A_HOVER, 1.0, 0.0)


func finish_rise() -> void:
	_rise_k = 1.0
	fly_stop()


func _tick_rise(_dt: float) -> void:
	pass


func _tick_plant(_g: float, _dt: float) -> void:
	pass


func aim_point() -> Vector3:
	if state == S.DOWN:
		return pt("core")
	return pt("body").lerp(pt("core"), 0.4)
