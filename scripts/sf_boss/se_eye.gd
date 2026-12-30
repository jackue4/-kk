extends "res://scripts/boss_kit/bk_boss.gd"
## SF-BOSS 旧金山 Boss「渊瞳」的身体（设计 _tasks/sf_boss/DESIGN.md）。boss_kit 的基类是给站在地上的巨像写的，这里把身体那层换成一只悬着的眼：
## · 模型自己载（content/map_sfgate/models/sf_boss/void_eye.glb：资源库 100232「虚空魔眼」），放大 SCALE 倍；本体原点 = 眼心（不是脚底）；
## · 悬浮：往 f_goal 飞（限速 / 加速度），或照 fly_track() 给的轨迹走；身子绕眼心俯仰 / 侧倾，眼球再单独转一点盯着人；
## · 七块碎晶（A~G）各自能离体：sh_free(键) 之后它的世界位置 / 朝向由招式每帧给（sh[k].p / .q / .sc），sh_home(键) 自己飞回晶框；
##   离体的碎晶仍然可打（跟着走的部位），打碎了就没了，转阶段长回来；
## · 眼睛：open_goal 睁 / 闭、rage_goal 金 → 红、glow_goal 晶框里往眼心流的光；身后一圈大眼形的虚影（halo）撑场面。
## 招式、阶段、演出在 se_boss.gd（继承这个）。故意不写 class_name。

const GLB := "models/sf_boss/void_eye.glb"
const SH_BODY := preload("res://shaders/sf_boss/sf_eye_body.gdshader")
const Fx := preload("res://scripts/sf_boss/se_fx.gd")
const SCALE := 0.7
const PIV := Vector3(0.34, 30.36, -2.0)         # 眼心（模型米，没放大）
const SHARD_HP := 0.025                          # 每块碎晶自己的血 = 总血 × 这个

const A_IDLE := "100100"
const A_ATK := "100105"        # 0~2.2 眼往后收、碎晶张开（蓄力）→ 2.9~4.4 往前一挺（发射）→ 5.17
const A_DIE := "100106"
const A_HURT := "100107"
const A_CLAMP := "110308"      # 碎晶 1 秒里合拢护住眼
const A_SPREAD := "110309"     # 碎晶往外张
const A_BULGE := "110310"      # 眼鼓出来

## 碎晶：键 → [驱动骨, 待机时的中心（模型米）, 半径（世界米，碰撞 / 可打）, 立起来多高]
const SHARDS := {
	"A": ["A", Vector3(30.1, 31.6, 0.03), 3.6, 7.6],
	"B": ["B", Vector3(-30.3, 30.0, 4.9), 4.2, 9.4],
	"C": ["C", Vector3(-22.2, 15.7, -0.6), 2.7, 4.8],
	"D": ["D", Vector3(22.3, 15.3, 4.9), 4.4, 6.8],
	"E": ["E", Vector3(19.2, 3.7, 4.2), 2.0, 2.4],
	"F": ["F", Vector3(8.3, 4.5, 0.4), 4.0, 9.0],
	"G": ["G", Vector3(-12.2, 4.5, 0.8), 3.4, 7.5],
}
const KEYS: Array[String] = ["B", "A", "F", "D", "G", "C", "E"]        # 大的排前面：钉地当掩体先用它们

# ---------- 悬浮 ----------
var f_goal := Vector3.ZERO
var f_vel := Vector3.ZERO
var f_max := 22.0
var f_acc := 20.0
var f_bob := 1.0                # 自己上下飘的幅度
var face_tgt := true            # 身子朝着目标（false = 招式自己写 _yaw_goal）
var pitch_goal := 0.0           # 招式另加的俯仰（+ 抬头）
var roll_goal := 0.0
var follow_pitch := 0.55        # 身子跟着目标低头 / 抬头的比例（剩下的由眼球补）
var _pitch := 0.0
var _roll := 0.0
var grow := 1.0                 # 整只眼的大小（登场从裂口深处出来时从小长到 1）
var _trk := Callable()
var _trk_t := 0.0
var _trk_len := 1.0
var _trk_ease := 1
var _trk_done := Callable()

# ---------- 眼 ----------
var look_pt := Vector3.INF      # 眼球盯哪（INF = 目标）
var look_k := 1.0
var open_goal := 1.0
var rage_goal := 0.0
var glow_goal := 0.0
var dim_goal := 0.0             # 身体压成剪影
var halo_goal := 0.0            # 虚影在不在
var halo_open := 0.35
var _open := 1.0
var _rage := 0.0
var _glow := 0.0
var _dimk := 0.0
var _halo_k := 0.0
var _halo_o := 0.35
var _ly := 0.0
var _lp := 0.0
var _melt := 0.0
var mats: Array[ShaderMaterial] = []
var _halo: MeshInstance3D
var _halo_m: ShaderMaterial
var _sock: MeshInstance3D            # 晶框里的眼窝（虚空 + 眼睑）
var _sock_m: ShaderMaterial
const EYE_K := 1.3                   # 眼珠放大：远处也看得清它在盯谁

# ---------- 碎晶 ----------
var sh := {}                    # 键 → {i 骨号, c 中心（骨局部）, b0 待机朝向下骨骼的基, free, p, q, sc, hk 回家进度, hp0, hq0, broken}
var _eye_i := -1
var _wrote := {}                # 骨号 → [动画写的, 我写的]


func _ready() -> void:
	BkFx.setup(self, fx_palette, mobile)      # 基类里还有几处用它（没覆盖到的）
	# 挂在导演下：本体还没露面 / 已经碎掉的时候特效照样要画
	Fx.setup(director if director != null else self, mobile)
	_m = Node3D.new()
	_m.name = "Model"
	add_child(_m)
	# 渊瞳只在本图登场，沿用关卡已取得的内容包引用，避免首包重复携带模型。
	var content := get_tree().root.get_node("Content")
	var ps := content.call("load_res", "map_sfgate", GLB) as PackedScene
	if ps == null:
		push_error("se_eye: 没有模型 " + GLB)
		return
	var root := ps.instantiate() as Node3D
	_m.add_child(root)
	_meshes = root.find_children("*", "MeshInstance3D", true, false)
	_anim = root.find_children("*", "AnimationPlayer", true, false)[0]
	_sk = root.find_children("*", "Skeleton3D", true, false)[0]
	s = 20.0                    # 基类里「× s」的地方用的身体尺度（米），和模型放大倍数无关
	height = 34.0
	_m.set_meta("base_y", 0.0)
	_m.set_meta("box_y", 0.0)
	_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for n: String in _anim.get_animation_list():
		_clips[n.get_slice("_", n.get_slice_count("_") - 1)] = n
	_anim.play(str(_clips[A_IDLE]), 0.0)
	_anim.advance(0.0)
	_sk.force_update_all_bone_transforms()
	_pose_model()
	_make_mats()
	wreck = BkWreck.new()
	wreck.name = "Wreck"
	wreck.set("level", level)
	wreck.set("mobile", mobile)
	add_child(wreck)
	_eye_i = _sk.find_bone("Eye")
	var rot := _m.global_transform.affine_inverse() * _sk.global_transform      # 骨架 → 模型米
	for k: String in SHARDS:
		var d: Array = SHARDS[k]
		var i := _sk.find_bone(str(d[0]))
		var g := rot * _sk.get_bone_global_pose(i)
		sh[k] = {"i": i, "c": g.affine_inverse() * (d[1] as Vector3), "g0": g, "free": false, "p": Vector3.ZERO, "q": Quaternion.IDENTITY, "sc": 1.0,
				"hk": 1.0, "hp0": Vector3.ZERO, "hq0": Quaternion.IDENTITY, "hs": 1.0, "broken": false, "box": -1}
	_build()
	_mk_halo()
	visible = false
	set_physics_process(false)


func _make_mats() -> void:
	var tex: Texture2D = null
	for mi: MeshInstance3D in _meshes:
		mi.extra_cull_margin = 400.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if mobile else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for si in mi.mesh.get_surface_count():
			var m0 := mi.mesh.surface_get_material(si) as BaseMaterial3D
			if m0 != null and m0.albedo_texture != null:
				tex = m0.albedo_texture
			var m := ShaderMaterial.new()
			m.shader = SH_BODY
			m.set_shader_parameter("part", mini(si, 2))
			m.set_shader_parameter("tex", tex)
			mi.set_surface_override_material(si, m)
			mats.append(m)
	_ov = mats[0]               # 基类每帧往 _ov 写 flash
	var sun: Variant = level.get("sun") if level != null else null
	if sun is DirectionalLight3D:
		_mp("sun_dir", (sun as DirectionalLight3D).global_basis.z)


func _mp(k: String, v: Variant) -> void:
	for m: ShaderMaterial in mats:
		m.set_shader_parameter(k, v)


func _mk_halo() -> void:
	_halo_m = Fx.halo_mat()
	_halo = MeshInstance3D.new()
	_halo.mesh = Fx.Nv.quad2()
	_halo.material_override = _halo_m
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_halo.extra_cull_margin = 200.0
	_halo.top_level = true
	_halo.visible = false
	add_child(_halo)
	_sock_m = Fx.mat(Fx.SH_IRIS, {"bill": true, "socket": true, "open": 1.0})
	_sock_m.render_priority = -3
	_sock = MeshInstance3D.new()
	_sock.mesh = Fx.Nv.quad2()
	_sock.material_override = _sock_m
	_sock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sock.extra_cull_margin = 60.0
	_sock.scale = Vector3.ONE * 8.6
	add_child(_sock)


func _build() -> void:
	add_part("core", 0.36, 1.15, 0.0, "渊瞳")
	add_part("frame_l", 0.4, 0.75)
	add_part("frame_r", 0.4, 0.75)
	for k: String in KEYS:
		var p := add_part("sh_" + k, float((SHARDS[k] as Array)[2]) / 20.0, 0.8, SHARD_HP, "护瞳晶")
		p.chips = [Color(0.62, 0.55, 1.0), Color(0.9, 0.85, 1.0), Color(0.45, 0.30, 0.85), Color(0.8, 0.5, 1.0)]


# ====================================================================
# 挂点
# ====================================================================

func eye() -> Vector3:
	return global_position


## 眼珠前面那一点（炮口）
func muzzle() -> Vector3:
	return global_position + gaze_dir() * 9.5


## 眼睛正看着的方向
func gaze_dir() -> Vector3:
	return (_m.global_basis.orthonormalized() * Basis(Vector3.UP, _ly) * Basis(Vector3.RIGHT, _lp) * Vector3.FORWARD).normalized()


func pt(key: String) -> Vector3:
	match key:
		"core":
			return global_position + gaze_dir() * 4.5
		"body":
			return global_position
		"frame_l":
			return _m.global_transform * (PIV + Vector3(-17.0, -3.0, 2.0))
		"frame_r":
			return _m.global_transform * (PIV + Vector3(17.0, -3.0, 2.0))
	if key.begins_with("sh_"):
		return sh_pos(key.substr(3))
	return global_position


func aim_point() -> Vector3:
	return global_position


# ====================================================================
# 碎晶
# ====================================================================

func sh_alive(k: String) -> bool:
	return not bool(sh[k]["broken"])


func sh_list(n := 99, only_home := true) -> Array[String]:
	var out: Array[String] = []
	for k: String in KEYS:
		if out.size() < n and sh_alive(k) and not (only_home and bool(sh[k]["free"])):
			out.append(k)
	return out


## 现在在哪（世界坐标）
func sh_pos(k: String) -> Vector3:
	var d: Dictionary = sh[k]
	if bool(d["free"]):
		return d["p"]
	if float(d["hk"]) < 1.0:
		return (d["hp0"] as Vector3).lerp(_home_p(k), _hke(d))
	return _home_p(k)


func _hke(d: Dictionary) -> float:
	var u := float(d["hk"])
	return u * u * (3.0 - 2.0 * u)


func _home_p(k: String) -> Vector3:
	var d: Dictionary = sh[k]
	var gp: Transform3D = _sk.global_transform * _anim_pose(int(d["i"]))
	return gp * (d["c"] as Vector3)


## 动画这一帧给这根骨头的全局姿势（不算我叠上去的）
func _anim_pose(i: int) -> Transform3D:
	if _wrote.has(i):
		return (_wrote[i] as Array)[0]
	return _sk.get_bone_global_pose(i)


## 在家时的朝向 = 身体的朝向
func _home_q() -> Quaternion:
	return _m.global_basis.orthonormalized().get_rotation_quaternion()


## 离体：从现在的位置接过来，之后招式每帧写 sh[k].p / .q / .sc
func sh_free(k: String) -> void:
	var d: Dictionary = sh[k]
	if bool(d["free"]):
		return
	d["p"] = sh_pos(k)
	d["q"] = _home_q()
	d["sc"] = 1.0
	d["free"] = true


func sh_home(k: String, sec := 0.9) -> void:
	var d: Dictionary = sh[k]
	_unbox(k)
	if not bool(d["free"]):
		return
	d["free"] = false
	d["hp0"] = d["p"]
	d["hq0"] = d["q"]
	d["hk"] = 0.0
	d["hs"] = 1.0 / maxf(sec, 0.05)


func sh_home_all(sec := 0.9) -> void:
	for k: String in SHARDS:
		sh_home(k, sec)


## 碎晶钉在地上：登记一个实心盒子（走路挡得住）
func sh_box(k: String, floor_y: float) -> void:
	_unbox(k)
	var data: Object = level.get("data")
	if data == null or not data.has_method("add_box"):
		return
	var p: Vector3 = sh[k]["p"]
	var r := float((SHARDS[k] as Array)[2]) * 0.72
	sh[k]["box"] = int(data.call("add_box", Vector2(p.x, p.z), Vector2(r, r), 0.0, floor_y - 0.5, floor_y + 1.45))      # 只拦人：再高镜头会被它顶到主角脸上；挡不挡光另算（se_boss._blocked）


func _unbox(k: String) -> void:
	var b := int(sh[k]["box"])
	if b >= 0:
		(level.get("data") as Object).call("kill_box", b)
		sh[k]["box"] = -1


## 长回来（转阶段）
func sh_regrow() -> void:
	for k: String in SHARDS:
		var d: Dictionary = sh[k]
		var p: BkPart = parts["sh_" + k]
		if bool(d["broken"]):
			d["broken"] = false
			d["free"] = false
			d["hp0"] = _home_p(k) + Vector3.UP * 4.0
			d["hq0"] = _home_q()
			d["hk"] = 0.0
			d["hs"] = 1.2
		p.broken = false
		p.own_hp = p.own_max
		p.set_foe(true)


func _tick_shards(dt: float) -> void:
	var inv := _sk.global_transform.affine_inverse()
	for k: String in SHARDS:
		var d: Dictionary = sh[k]
		var i := int(d["i"])
		if float(d["hk"]) < 1.0 and not bool(d["free"]):
			d["hk"] = minf(float(d["hk"]) + float(d["hs"]) * dt, 1.0)
		var off := bool(d["free"]) or bool(d["broken"]) or float(d["hk"]) < 1.0
		if not off:
			continue
		var p: Vector3
		var q: Quaternion
		var sc := 1.0
		if bool(d["broken"]):
			p = global_position
			q = _home_q()
			sc = 0.001
		elif bool(d["free"]):
			p = d["p"]
			q = d["q"]
			sc = float(d["sc"])
		else:
			p = sh_pos(k)
			q = (d["hq0"] as Quaternion).slerp(_home_q(), _hke(d))
		# 世界里的骨骼姿势 = 移到 p · 转 q · 放大 · 挪到「中心在原点」· 待机时的骨骼（模型米）
		var g0: Transform3D = d["g0"]
		var c0: Vector3 = (SHARDS[k] as Array)[1]
		var w := Transform3D(Basis(q).scaled(Vector3.ONE * SCALE * sc), p) * Transform3D(Basis.IDENTITY, -c0) * g0
		_set_bone(i, inv * w)


## 覆盖一根骨头的全局姿势，记住动画原来写的（这段动画没有它的关键帧时，下一帧读回来的是我写的，不能当原值）
func _set_bone(i: int, g: Transform3D) -> void:
	_sk.set_bone_global_pose(i, g)
	_wrote[i] = [(_wrote[i] as Array)[0] if _wrote.has(i) else _sk.get_bone_global_rest(i), g]


func _tick_anim(dt: float) -> void:
	super(dt)
	# 动画刚写完：把我要改的骨头的原值收下来
	for k: String in SHARDS:
		_wrote[int(sh[k]["i"])] = [_sk.get_bone_global_pose(int(sh[k]["i"])), Transform3D.IDENTITY]


# ====================================================================
# 悬浮
# ====================================================================

func fly_to(p: Vector3, spd := -1.0, acc := -1.0) -> void:
	_trk = Callable()
	f_goal = p
	if spd > 0.0:
		f_max = spd
	if acc > 0.0:
		f_acc = acc


## 照轨迹飞：fn(u 0~1) → 眼心的世界位置，dur 秒（ease：0 匀速 · 1 缓入缓出 · 2 缓出 · 3 缓入）
func fly_track(fn: Callable, dur: float, ease := 1, done := Callable()) -> void:
	_trk = fn
	_trk_t = 0.0
	_trk_len = maxf(dur, 0.05)
	_trk_ease = ease
	_trk_done = done


static func _ease(u: float, kind: int) -> float:
	match kind:
		1:
			return u * u * (3.0 - 2.0 * u)
		2:
			return 1.0 - (1.0 - u) * (1.0 - u)
		3:
			return u * u * u
	return u


func _pose_model() -> void:
	var b := Basis(Vector3.RIGHT, _pitch) * Basis(Vector3.BACK, _roll)
	_m.transform = Transform3D(b.scaled(Vector3.ONE * SCALE * grow), -(b * (PIV * SCALE * grow)))


func _tick_body(dt: float) -> void:
	var prev := global_position
	if _trk.is_valid():
		_trk_t += dt
		var u := clampf(_trk_t / _trk_len, 0.0, 1.0)
		global_position = _trk.call(_ease(u, _trk_ease))
		if dt > 1e-5:
			f_vel = (global_position - prev) / dt
		if u >= 1.0:
			var done := _trk_done
			_trk = Callable()
			_trk_done = Callable()
			f_goal = global_position
			f_vel = f_vel.limit_length(f_max)
			if done.is_valid():
				done.call()
	else:
		var goal := f_goal + Vector3.UP * sin(_t * 1.1) * 1.1 * f_bob
		if puppet and net_pos.is_finite():
			goal.x = net_pos.x
			goal.z = net_pos.z
		var to := goal - global_position
		var dist := to.length()
		var want := Vector3.ZERO
		if dist > 0.05:
			want = to / dist * minf(f_max, sqrt(2.0 * f_acc * dist))
		f_vel = f_vel.move_toward(want, (f_acc if f_vel.length() < f_max + 2.0 else 90.0) * dt)
		global_position += f_vel * dt
	# 朝向：身子跟一部分，眼球补剩下的
	var lp := look_pt if look_pt.is_finite() else tgt_center()
	var to2 := lp - global_position
	if face_tgt and state != S.DYING:
		_yaw_goal = atan2(-to2.x, -to2.z)
	_yaw = rotate_toward(_yaw, _yaw_goal, minf(_turn, absf(angle_difference(_yaw, _yaw_goal)) * 5.0 + 0.1) * dt)
	rotation.y = _yaw
	var el := atan2(to2.y, Vector2(to2.x, to2.z).length())
	_pitch = lerp_angle(_pitch, clampf(el * follow_pitch, -0.7, 0.7) + pitch_goal, 1.0 - exp(-3.5 * dt))
	var side := f_vel.dot(_fwd().cross(Vector3.UP))
	_roll = lerpf(_roll, clampf(-side * 0.008, -0.22, 0.22) + roll_goal, 1.0 - exp(-3.0 * dt))
	_pose_model()
	_tick_eye(dt, to2)
	_tick_shards(dt)


func _tick_eye(dt: float, to: Vector3) -> void:
	var l := _m.global_basis.orthonormalized().inverse() * to
	var wy := clampf(atan2(-l.x, -l.z), -0.6, 0.6) * look_k
	var wp := clampf(atan2(l.y, Vector2(l.x, l.z).length()), -0.6, 0.6) * look_k
	# 眼珠转得快、一跳一跳的（先盯住，再慢慢跟）
	var f := 1.0 - exp(-9.0 * dt)
	_ly = lerpf(_ly, wy, f)
	_lp = lerpf(_lp, wp, f)
	if _eye_i >= 0:
		var g := _sk.get_bone_global_pose(_eye_i)
		var rs := (_sk.global_basis.orthonormalized().inverse() * _m.global_basis.orthonormalized())
		var r := rs * (Basis(Vector3.UP, _ly) * Basis(Vector3.RIGHT, _lp)) * rs.inverse()
		# 只转朝向；动画每帧都写这根骨头，不用还原
		_sk.set_bone_global_pose(_eye_i, Transform3D(r * g.basis.scaled(Vector3.ONE * EYE_K), g.origin))
	_open = move_toward(_open, open_goal, dt * 5.0)
	_rage = move_toward(_rage, rage_goal, dt * 3.0)
	_glow = lerpf(_glow, glow_goal, 1.0 - exp(-6.0 * dt))
	_dimk = move_toward(_dimk, dim_goal, dt * 1.5)
	_mp("t", _t)
	_mp("eye_w", global_position)
	_mp("glow", _glow)
	_mp("lid", 1.0 - _open)
	_mp("rage", _rage)
	_mp("dim", _dimk)
	_mp("flash", _flash)
	_mp("melt", _melt)
	_mp("eye_up", _m.global_basis.y.normalized())
	_mp("eye_rt", _m.global_basis.x.normalized())
	_sock.visible = _melt < 0.5 and _m.visible
	_sock_m.set_shader_parameter("open", _open)
	_sock_m.set_shader_parameter("rage", _rage)
	_sock_m.set_shader_parameter("t", _t)
	# 身后的虚影
	_halo_k = move_toward(_halo_k, halo_goal if visible else 0.0, dt * 0.8)
	_halo_o = lerpf(_halo_o, halo_open, 1.0 - exp(-3.0 * dt))
	_halo.visible = _halo_k > 0.01
	if _halo.visible:
		var c3 := get_viewport().get_camera_3d()
		var away := _flat(global_position - c3.global_position) if c3 != null else -_fwd()
		_halo.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * (56.0 + 10.0 * _halo_o)), global_position + away * 26.0)
		_halo_m.set_shader_parameter("k", _halo_k)
		_halo_m.set_shader_parameter("open", _halo_o + 0.03 * sin(_t * 1.3))
		_halo_m.set_shader_parameter("rage", _rage)
		_halo_m.set_shader_parameter("t", _t)


func _place_parts() -> void:
	for k: String in parts:
		(parts[k] as BkPart).global_position = pt(k)


## 主角别钻进眼球里（晶框、碎晶之间可以穿）
func _physics_process(_dt: float) -> void:
	if player == null or not alive() or state == S.RISE:
		return
	var v := player.center() - global_position
	var d := v.length()
	if d < 8.0:
		var n := v / d if d > 0.05 else Vector3.UP
		player.global_position += n * (8.0 - d)
		var vin := player.velocity.dot(n)
		if vin < 0.0:
			player.velocity -= n * vin


func shift_world(off: Vector3) -> void:
	super(off)
	f_goal += off


func _exit_tree() -> void:
	for n in _live_fx:            # 半路退场时它直接被删：还挂在外面、每帧回调它的特效一起收掉
		if is_instance_valid(n):
			(n as Node).queue_free()
	_live_fx.clear()
	if level == null or not is_instance_valid(level):
		return
	for k: String in sh:
		_unbox(k)
