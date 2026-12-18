extends Node
## 元气弹共用的蓄力、角色动作和镜头。关卡提供能量球和默认参数，沿用自身命中与破坏接口。

const Orb := preload("res://_tasks/test_skill/yqd_orb.gd")
const Sfx := preload("res://scripts/sfx.gd")

enum S { IDLE, CHARGE, THROW }
const THROW_SWING := 0.14      # 双手从头顶甩到身前
const THROW_HOLD := 0.42       # 身前定住到这时，之后收回
const THROW_END := 0.66        # 之后交还角色
const AIM_REACH := 300.0
const HEAD_BASE_H := 10.0      # 蓄力起始球心在角色头顶上方 10 米
const HEAD_MIN_GAP := 5.0      # 球底与角色头顶始终保持至少 5 米净距
# 手臂角度（上臂绕 x 转：0 垂下、1.45 平举、π 笔直向上；z 是向外张开）
const ARM_UP := Vector3(2.9, 0.0, 0.22)
const ARM_FORWARD := Vector3(1.2, 0.0, 0.1)
const ARM_REST := Vector3(0.15, 0.0, 0.2)

var params: Dictionary
var state := S.IDLE
var last_blocked := ""
## 读数：自检和面板看
var casts := 0
var last_orb: Node3D
## 最近一个球的读数（球释放后仍可读）
var last_stats := {}
## 由关卡适配传入能量球脚本，避免控制器调用不属于当前关卡的几何。
var orb_script: GDScript = null
## 固定瞄点（压力夹具用）：有限值时出手方向取「球心 → 该点」，不读准星，保证每轮路线一致。
var aim_target := Vector3.INF
## 性能采样器所在的组（map_perf_sampler.gd）；没开采样时 call_group 无接收者，开销可忽略。
const PERF_GROUP := "map_perf_sampler"

var _level: Node
var _player: Player
var _orb: Node3D
var _cd := 0.0
var _cd_total := 1.0
var _charge := 0.0
var _anchor_y := 0.0
# 镜头拉远：基准距离（含玩家滚轮调的）+ 技能额外拉出的距离
var _cam_on := false
var _cam_base := 0.0
var _cam_set := 0.0
var _cam_extra := 0.0
var _cam_goal := 0.0
var _cam_back_at := 0
var _t := 0.0
var _locked := false
var _proc_was := true
var _cross_layer: CanvasLayer
var _cross: Control
var _flash: ColorRect
var _flash_tw: Tween
var _blast_fx: Array[Node3D] = []
var _fire: Array[CPUParticles3D] = []
var _fire_at := 0
var _blast_at := 0


static func create(level: Node, values: Dictionary, ball_script: GDScript) -> Node:
	var skill: Node = (load("res://_tasks/test_skill/yuanqidan.gd") as GDScript).new()
	# 保留面板原参数字典，改滑条后的数值在下一次施放读取。
	skill.set("orb_script", ball_script)
	skill.set("params", values)
	skill.set("_level", level)
	skill.set("_player", level.get("player"))
	level.add_child(skill)
	return skill


func _ready() -> void:
	set_process(false)
	_cross_layer = CanvasLayer.new()
	_cross_layer.layer = 21
	_flash = ColorRect.new()
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(0.75, 0.92, 1.0, 0.0)
	_flash.hide()
	_cross_layer.add_child(_flash)
	_cross = Cross.new()
	_cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cross.hide()
	_cross_layer.add_child(_cross)
	add_child(_cross_layer)


class Cross extends Control:
	func _process(_dt: float) -> void:
		position = get_viewport_rect().size * 0.5

	func _draw() -> void:
		for d: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
			draw_line(d * 8.0, d * 18.0, Color(0.02, 0.03, 0.06, 0.85), 5.0)
			draw_line(d * 9.0, d * 17.0, Color(0.7, 0.92, 1.0), 2.0)
		draw_circle(Vector2.ZERO, 2.5, Color(0.7, 0.92, 1.0))


# ---------- 按钮接口 ----------

func press() -> bool:
	if state != S.IDLE:
		return false
	last_blocked = blocked_reason()
	if last_blocked != "":
		return false
	state = S.CHARGE
	_charge = 0.0
	_lock()
	_orb = orb_script.new()
	_level.add_child(_orb)
	_orb.call("begin", self, _level, params)
	last_stats = _orb.get("stats")
	_anchor_y = 0.0
	var r0: float = float(_orb.call("radius_for", 0.0))
	_orb.call("set_charge", 0.0, _anchor(r0), _player.global_position)
	_anchor_y = _orb.global_position.y
	last_orb = _orb
	_cross.show()
	Sfx.play("fist_charge", -4.0)
	_cam_begin()
	set_process(true)
	get_tree().call_group(PERF_GROUP, "mark", "蓄力")
	return true


func release() -> bool:
	if state != S.CHARGE:
		return false
	var dir := _aim_dir(_orb.global_position)
	if aim_target.is_finite() and aim_target.distance_to(_orb.global_position) > 1.0:
		dir = (aim_target - _orb.global_position).normalized()
	get_tree().call_group(PERF_GROUP, "mark", "出手")
	_orb.call("launch", dir, _charge)
	state = S.THROW
	_t = 0.0
	_cd_total = maxf(float(params["cooldown"]), 0.01)
	_cd = float(params["cooldown"])
	casts += 1
	_cross.hide()
	_player.face_now(atan2(-dir.x, -dir.z))
	Sfx.play("swing_heavy", 2.0, 0.7)
	Sfx.play("warp", 0.0, 0.6)
	return true


## 取消：蓄力中的球收掉，飞行中的球在原地散掉不爆炸，角色交还
func cancel() -> void:
	if is_instance_valid(_orb):
		_orb.call("fizzle")
	_orb = null
	_unlock()
	_cross.hide()
	state = S.IDLE
	_charge = 0.0
	_cam_goal = 0.0
	_cam_back_at = 0


func busy() -> bool:
	return state != S.IDLE or is_instance_valid(_orb)


func cooldown_left() -> float:
	return _cd


func cooldown_ratio() -> float:
	return clampf(_cd / _cd_total, 0.0, 1.0)


func is_charging() -> bool:
	return state == S.CHARGE


func charge_ratio() -> float:
	return _charge


func status_text() -> String:
	if state == S.CHARGE:
		return "蓄力 %d%%" % int(_charge * 100.0)
	if _cd > 0.0:
		return "冷却 %.1fs" % _cd
	return ""


## 现在为什么放不了；"" = 可以
func blocked_reason() -> String:
	if not is_instance_valid(_player):
		return "没有角色"
	if _player.dead or _player.is_downed():
		return "角色倒地"
	if _cd > 0.0:
		return "冷却中"
	if _player.dun_active:
		return "遁光中无法蓄力"      # 化作光剑时看不见双手，其余状态（地面、飞行、空战）都能放
	if _player.process_mode == Node.PROCESS_MODE_DISABLED or get_tree().paused:
		return "面板或界面打开中"
	return ""


# ---------- 角色锁定 ----------

## 停掉主角自己的 _process：移动、动画、出招都不再更新，手臂由这里摆。
## 不碰 process_mode：调试面板开合时会保存并还原它，两边都改会互相覆盖。
func _lock() -> void:
	if _locked:
		return
	_locked = true
	_proc_was = _player.is_processing()
	_player.set_process(false)
	_player.velocity = Vector3.ZERO


func _unlock() -> void:
	if not _locked:
		return
	_locked = false
	if is_instance_valid(_player):
		_player.set_process(_proc_was)


func _exit_tree() -> void:
	# 退图时主角还要继续用，一定要把它放开；镜头距离也要还原
	_unlock()
	if _cam_on and is_instance_valid(_player) and is_instance_valid(_player.cam):
		_player.cam.zoom = _cam_base


# ---------- 每帧 ----------

func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_cd = maxf(_cd - dt, 0.0)
	match state:
		S.CHARGE:
			_tick_charge(dt)
		S.THROW:
			_tick_throw(dt)
		S.IDLE:
			if _cd <= 0.0 and not _cam_on:
				set_process(false)
	_cam_apply(dt)


func _tick_charge(dt: float) -> void:
	if blocked_reason() not in ["", "冷却中"] or not is_instance_valid(_orb):
		cancel()      # 开了面板、倒地、切图：不能把角色一直锁着
		return
	_charge = minf(_charge + dt / maxf(float(params["charge_time"]), 0.1), 1.0)
	_player.velocity = Vector3.ZERO
	_player.face_now(_player.cam.yaw)      # 角色面朝镜头方向，转视角就是在调出手方向
	_arms(ARM_UP, 0.12, 16.0, dt)
	var pulse := (_charge * _charge) * 0.14
	_player.cam.add_trauma(pulse * dt)
	var next_r: float = float(_orb.call("radius_for", _charge))
	_orb.call("set_charge", _charge, _anchor(next_r, dt), _player.global_position)
	_cam_goal = float(params.get("cam_pull", 0.0)) * (1.0 - pow(1.0 - _charge, 2.0))
	_prewarm_fx()


func _tick_throw(dt: float) -> void:
	_t += dt
	_player.velocity = Vector3.ZERO
	if _t < THROW_HOLD:
		_arms(ARM_FORWARD, 0.1, 30.0 if _t < THROW_SWING else 12.0, dt)
	else:
		_arms(ARM_REST, 0.18, 14.0, dt)
	if _t >= THROW_END:
		_unlock()
		state = S.IDLE


## 手臂往目标角度靠。主角的 _process 停着，没有别的东西改这些关节。
func _arms(target: Vector3, fore: float, rate: float, dt: float) -> void:
	var hero: Node = _player.hero
	if hero == null:
		return
	var k := 1.0 - exp(-rate * dt)
	var arm_l: Node3D = hero.get("arm_l")
	var arm_r: Node3D = hero.get("arm_r")
	arm_l.rotation = arm_l.rotation.lerp(Vector3(target.x, 0.0, -target.z), k)
	arm_r.rotation = arm_r.rotation.lerp(Vector3(target.x, 0.0, target.z), k)
	(hero.get("fore_l") as Node3D).rotation.x = lerpf((hero.get("fore_l") as Node3D).rotation.x, fore, k)
	(hero.get("fore_r") as Node3D).rotation.x = lerpf((hero.get("fore_r") as Node3D).rotation.x, fore, k)


## 角色头顶高度：优先取头骨节点上方，保底脚底 + 2 米
func _head_y() -> float:
	var y := _player.global_position.y + 2.0
	var hero: Node = _player.hero
	if hero != null:
		var head: Node3D = hero.get("head")
		if is_instance_valid(head):
			y = maxf(y, head.global_position.y + 0.45)
	return y


## 球心：起手在头顶上方 10 米，球蓄力从小到大；当球中心距头顶减去半径小于 5 米时，
## 平滑往上升起，始终保持球底距头顶至少 5 米净距。
func _anchor(orb_radius: float, dt := 0.0) -> Vector3:
	var head_y := _head_y()
	var min_center := head_y + orb_radius + HEAD_MIN_GAP
	var want := maxf(head_y + HEAD_BASE_H, min_center)
	if dt <= 0.0:
		_anchor_y = want
	else:
		_anchor_y = maxf(lerpf(_anchor_y, want, 1.0 - exp(-5.0 * dt)), min_center)
	return Vector3(_player.global_position.x, _anchor_y, _player.global_position.z)


## 准星指的地方：屏幕中心射线碰到的第一处地形或房屋，没碰到就取很远的一点。
## 球会穿过去，所以这里只用来定方向；直接复用关卡的实心查询，瞄准和能量球判定使用同一场景。
func _aim_dir(origin: Vector3) -> Vector3:
	var camera: Camera3D = _level.get("cam").get("cam")
	var from := camera.global_position
	var fwd := -camera.global_basis.z
	var target := from + fwd * AIM_REACH
	var d := maxf((origin - from).dot(fwd), 0.0) + 1.5      # 镜头和角色之间的不算
	while d < AIM_REACH:
		var p := from + fwd * d
		if bool(_level.call("solid_at", p)):
			target = p
			break
		d += 1.5
	var dir := target - origin
	return fwd if dir.length() < 3.0 else dir.normalized()


# ---------- 镜头拉远 ----------

func _cam_begin() -> void:
	var cam: CameraRig = _player.cam
	if not is_instance_valid(cam):
		return
	if not _cam_on:
		_cam_base = cam.zoom
		_cam_set = cam.zoom
		_cam_extra = 0.0
	_cam_on = true
	_cam_back_at = 0


## 镜头多拉出的距离平滑跟着目标走；滚轮自己调的距离算进基准，不被覆盖
func _cam_apply(dt: float) -> void:
	if not _cam_on or not is_instance_valid(_player) or not is_instance_valid(_player.cam):
		_cam_on = false
		return
	var cam: CameraRig = _player.cam
	_cam_base += cam.zoom - _cam_set
	if _cam_back_at > 0 and Time.get_ticks_msec() >= _cam_back_at:
		_cam_goal = 0.0
	_cam_extra = lerpf(_cam_extra, _cam_goal, 1.0 - exp(-2.2 * dt))
	if _cam_goal <= 0.0 and _cam_extra < 0.05 and state == S.IDLE:
		cam.zoom = _cam_base
		_cam_on = false
		return
	_cam_set = _cam_base + _cam_extra
	cam.zoom = _cam_set


# ---------- 球回调 / 爆炸特效 ----------

func orb_done(orb: Node3D) -> void:
	if _orb == orb:
		_orb = null
	_cam_back_at = Time.get_ticks_msec() + 900      # 看完爆炸再把镜头收回来


## 爆炸的场面：白热核心、蓝色能量冲击壳、贴地冲击环、冲天光柱、外层气浪壳、爆心星芒光效、贴地照亮光斑、
## 雷束冲出冲击壳后才淡出，让白闪、雷电和冲击波依次可见。整组复用蓄力时准备好的节点。
func blast_fx(at: Vector3, radius: float, ground: float, near_ground: bool, power: float) -> void:
	if _blast_fx.size() < 4:
		_blast_fx.append(_make_blast_group())
	_blast_at = (_blast_at + 1) % _blast_fx.size()
	var group := _blast_fx[_blast_at]
	for old: Variant in group.get_meta("tweens", []):
		(old as Tween).kill()
	var tweens := []
	group.set_meta("tweens", tweens)
	group.global_position = at
	var parts := group.get_children()
	# 0 白热闪核：紧凑高亮、迅速收暗，透出外层能量冲击壳；1 蓝色能量冲击壳（贴合实际爆炸半径）；4 外层气浪壳
	tweens.append(_grow(parts[0], Vector3.ONE * radius * 0.10, Vector3.ONE * radius * 0.48, 0.12, 0.20, 1.8 * power))
	tweens.append(_grow(parts[1], Vector3.ONE * radius * 0.22, Vector3.ONE * radius * 1.05, 0.40, 0.70, 1.65 * power))
	tweens.append(_grow(parts[4], Vector3.ONE * radius * 0.30, Vector3.ONE * radius * 1.35, 0.65, 0.88, 0.95 * power))
	# 2 贴地冲击环：贴合坑缘向外扩散
	var ring := parts[2] as MeshInstance3D
	var floor_y := maxf(ground, at.y - radius)
	ring.global_position = Vector3(at.x, floor_y + 0.3, at.z)
	if near_ground:
		tweens.append(_grow(ring, Vector3(radius * 0.25, 1.0, radius * 0.25), Vector3(radius * 1.35, 1.0, radius * 1.35), 0.60, 0.80, 0.9 * power, true))
	else:
		ring.hide()
	# 3 冲天光柱：从爆心升起，越往上越淡
	var column := parts[3] as MeshInstance3D
	var height := radius * 2.8
	column.global_position = Vector3(at.x, floor_y + height * 0.5, at.z)
	if near_ground:
		tweens.append(_grow(column, Vector3(radius * 0.18, height * 0.3, radius * 0.18), Vector3(radius * 0.48, height, radius * 0.48), 0.44, 0.82, 1.8 * power))
	else:
		column.hide()
	# 5 爆心面向镜头的爆炸星芒光效（多层不等长放射光芒 + 十字/斜向耀斑）
	var flare := parts[5] as MeshInstance3D
	flare.global_position = at
	tweens.append(_grow(flare, Vector3.ONE * radius * 0.45, Vector3.ONE * radius * 2.35, 0.13, 0.33, 2.35 * power))
	# 6 贴地爆炸照亮光斑与四射外溢光纹（Web / 手机无动态光时也能照亮地表）
	var g_glow := parts[6] as MeshInstance3D
	g_glow.global_position = Vector3(at.x, floor_y + 0.18, at.z)
	if near_ground:
		tweens.append(_grow(g_glow, Vector3.ONE * radius * 0.45, Vector3.ONE * radius * 2.55, 0.44, 0.75, 2.0 * power))
	else:
		g_glow.hide()
	# 7 分叉雷束比白闪多停留一拍，从爆心向外撑开，衬出后续冲击壳。
	var bolts := parts[7] as MeshInstance3D
	bolts.rotation.y = randf() * TAU
	var bolt_scale := minf(radius, 64.0)
	var reach := lerpf(0.8, 1.55, clampf(power, 0.0, 1.0))
	tweens.append(_grow(bolts, Vector3.ONE * bolt_scale * 0.25, Vector3.ONE * bolt_scale * reach, 0.23, 0.68, power, true))
	# 8 桌面档动态点光源（池化复用，不现建节点）
	if parts.size() > 8 and parts[8] is OmniLight3D:
		var lamp := parts[8] as OmniLight3D
		if Vfx.lights:
			lamp.global_position = at + Vector3.UP * minf(radius * 0.25, 4.0)
			lamp.omni_range = clampf(radius * 3.5, 18.0, 260.0)
			lamp.light_energy = 12.0 * power
			lamp.show()
			var ltw := lamp.create_tween()
			ltw.tween_property(lamp, "light_energy", 0.0, 0.58).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			ltw.tween_callback(lamp.hide)
			tweens.append(ltw)
		else:
			lamp.hide()
	_screen_flash(at, radius, power)
	_fireball(at, radius, lite_k())


## 爆炸瞬间的柔和屏幕闪光（按距离衰减，上限压低避免全屏糊白）
func _screen_flash(at: Vector3, radius: float, power: float) -> void:
	if not is_instance_valid(_flash) or not is_instance_valid(_level):
		return
	var cam_rig: Variant = _level.get("cam")
	if cam_rig == null:
		return
	var camera: Camera3D = cam_rig.get("cam")
	if not is_instance_valid(camera):
		return
	var away := camera.global_position.distance_to(at)
	var near_k := clampf(1.0 - away / (radius * 6.0 + 45.0), 0.0, 1.0)
	var peak := clampf((0.08 + 0.14 * near_k) * clampf(power, 0.4, 1.1), 0.0, 0.22)
	if peak <= 0.02:
		return
	if _flash_tw != null and _flash_tw.is_valid():
		_flash_tw.kill()
	_flash.color = Color(0.75, 0.92, 1.0, 0.0)
	_flash.show()
	_flash_tw = _flash.create_tween()
	_flash_tw.tween_property(_flash, "color:a", peak, 0.03).set_ease(Tween.EASE_OUT)
	_flash_tw.tween_property(_flash, "color:a", 0.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_flash_tw.tween_callback(_flash.hide)


## 蓄力的头几帧把爆炸要用的节点和材质建好（每帧只建一样），爆炸那一帧不再现建
func _prewarm_fx() -> void:
	if _blast_fx.size() < 4:
		_blast_fx.append(_make_blast_group())
	elif _fire.size() < 2:
		_fire.append(_make_fire())


func lite_k() -> float:
	return 0.5 if Vfx.lite else 1.0


func _grow(part: Node3D, from_scale: Vector3, to_scale: Vector3, grow_s: float, fade_s: float, bright: float, flat := false) -> Tween:
	var mat := (part as MeshInstance3D).material_override
	part.scale = from_scale
	part.show()
	var flat_end := Color(0.4, 0.7, 1.0, 0.0)
	if flat:
		var flat_mat := mat as StandardMaterial3D
		# 雷束用顶点色区分蓝边白芯，淡出只改透明度，免得白芯先被染蓝。
		var tint := Color(0.7, 0.9, 1.0)
		if flat_mat.vertex_color_use_as_albedo:
			tint = Color.WHITE
			flat_end = Color(Color.WHITE, 0.0)
		flat_mat.albedo_color = Color(tint, clampf(bright, 0.0, 1.0))
	else:
		(mat as ShaderMaterial).set_shader_parameter("intensity", bright)
	var tween := part.create_tween().set_parallel(true)
	tween.tween_property(part, "scale", to_scale, grow_s).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if flat:
		tween.tween_property(mat, "albedo_color", flat_end, fade_s).set_ease(Tween.EASE_IN)
	else:
		tween.tween_property(mat, "shader_parameter/intensity", 0.0, fade_s).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(part.hide)
	return tween


func _make_blast_group() -> Node3D:
	var group := Node3D.new()
	group.name = "BlastFx%d" % _blast_fx.size()
	_level.add_child(group)
	var edge := Color(0.36, 0.72, 1.0)
	# 下标：0 核心 1 冲击壳 2 冲击环 3 光柱 4 外壳 5 爆心星芒光效 6 贴地照亮光斑 7 分叉雷束 [8 动态点光]
	for i in 8:
		var part := MeshInstance3D.new()
		match i:
			0:
				part.mesh = _sphere_mesh()
				part.material_override = Orb.energy(Color.WHITE, edge.lerp(Color.WHITE, 0.45), 2.0, 0.65, 2.6, 1.5, 0.0)
			1:
				part.mesh = _sphere_mesh()
				part.material_override = Orb.energy(edge.lerp(Color.WHITE, 0.5), edge, 2.1, 0.02, 2.6, 1.6, 0.0)
			2:
				var torus := TorusMesh.new()
				torus.inner_radius = 0.84
				torus.outer_radius = 1.0
				torus.rings = 48
				torus.ring_segments = 8
				part.mesh = torus
				var mat := StandardMaterial3D.new()
				mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
				mat.cull_mode = BaseMaterial3D.CULL_DISABLED
				part.material_override = mat
			3:
				var cyl := CylinderMesh.new()
				cyl.top_radius = 1.0
				cyl.bottom_radius = 0.55
				cyl.height = 1.0
				cyl.radial_segments = 24
				cyl.rings = 4
				cyl.cap_top = false
				cyl.cap_bottom = false
				part.mesh = cyl
				# 贴图纵坐标是从上往下渐隐，翻个面让亮的一头在地上
				part.rotation.x = PI
				part.material_override = Orb.energy(Color.WHITE, edge, 2.2, 1.0, 2.0, 0.0, 1.0)
			4:
				part.mesh = _sphere_mesh()
				part.material_override = Orb.energy(edge, Color(0.2, 0.45, 0.95), 1.2, 0.0, 3.0, 0.8, 0.0)
			5:
				part.mesh = _quad_mesh()
				part.material_override = Orb.energy(Color.WHITE, edge.lerp(Color.WHITE, 0.25), 2.9, 0.0, 2.0, 1.4, 0.0, 1.0)
			6:
				part.mesh = _quad_mesh()
				part.rotation.x = -PI * 0.5
				part.material_override = Orb.energy(Color.WHITE, edge.lerp(Color.WHITE, 0.3), 2.0, 0.0, 2.0, 0.0, 0.0, 2.0)
			_:
				part.mesh = Orb.bolt_mesh(true)
				# 各爆点独立淡出时只需独占材质，网格仍在整关共享。
				part.material_override = Orb.bolt_material().duplicate() as StandardMaterial3D
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.hide()
		group.add_child(part)
	if Vfx.lights:
		var lamp := OmniLight3D.new()
		lamp.light_color = edge.lerp(Color.WHITE, 0.45)
		lamp.omni_attenuation = 1.2
		lamp.shadow_enabled = false
		lamp.hide()
		group.add_child(lamp)
	return group


static var _sphere_shared: SphereMesh
static var _quad_shared: QuadMesh

func _sphere_mesh() -> SphereMesh:
	if _sphere_shared == null:
		_sphere_shared = SphereMesh.new()
		_sphere_shared.radius = 1.0
		_sphere_shared.height = 2.0
		_sphere_shared.radial_segments = 32
		_sphere_shared.rings = 16
	return _sphere_shared


func _quad_mesh() -> QuadMesh:
	if _quad_shared == null:
		_quad_shared = QuadMesh.new()
		_quad_shared.size = Vector2(2.0, 2.0)
	return _quad_shared


## 火球：一团向外、向上翻涌的亮粒子，渐变从白到蓝再淡出。粒子节点两个轮流用。
func _fireball(at: Vector3, radius: float, lite: float) -> void:
	if _fire.size() < 2:
		_fire.append(_make_fire())
	_fire_at = (_fire_at + 1) % _fire.size()
	var fire := _fire[_fire_at]
	fire.amount = int(clampf(radius * 4.0, 24.0, 90.0) * lite)
	fire.lifetime = 0.9 + radius * 0.03
	fire.emission_sphere_radius = radius * 0.3
	fire.initial_velocity_min = radius * 0.5
	fire.initial_velocity_max = radius * 1.5
	fire.scale_amount_min = radius * 0.12
	fire.scale_amount_max = radius * 0.3
	fire.global_position = at
	fire.restart()
	fire.emitting = true


func _make_fire() -> CPUParticles3D:
	var node := CPUParticles3D.new()
	node.amount = 32 if Vfx.lite else 64
	node.one_shot = true
	node.explosiveness = 0.92
	node.emitting = false
	node.local_coords = false
	node.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	node.direction = Vector3.UP
	node.spread = 75.0
	node.gravity = Vector3(0.0, -3.0, 0.0)
	node.damping_min = 2.0
	node.damping_max = 3.5
	node.scale_amount_curve = Vfx.shrink_curve()
	node.color_ramp = _fire_ramp()
	node.mesh = _fire_mesh()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_level.add_child(node)
	return node


static var _fire_mesh_shared: SphereMesh
static var _fire_ramp_shared: Gradient

func _fire_mesh() -> SphereMesh:
	if _fire_mesh_shared == null:
		_fire_mesh_shared = SphereMesh.new()
		_fire_mesh_shared.radius = 0.5
		_fire_mesh_shared.height = 1.0
		_fire_mesh_shared.radial_segments = 8
		_fire_mesh_shared.rings = 4
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.vertex_color_use_as_albedo = true
		_fire_mesh_shared.material = mat
	return _fire_mesh_shared


func _fire_ramp() -> Gradient:
	if _fire_ramp_shared == null:
		_fire_ramp_shared = Gradient.new()
		_fire_ramp_shared.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
		_fire_ramp_shared.colors = PackedColorArray([Color(1, 1, 1, 0.95), Color(0.55, 0.82, 1.0, 0.6), Color(0.2, 0.4, 0.9, 0.0)])
	return _fire_ramp_shared
