extends Node
## 撤离演出（2026-12-14）。用户：「撤离的时候改一下撤退的表现，参考视频中的效果，屏幕有个闪烁的动效，场景消融然后撤退，1:1 还原」。
## 参考视频（撤离读条满之后约 5 秒）逐帧量出来的时间线，秒，从读条满那一刻算：
##   0     ~ T_GONE      拍一帧场景留给结算页（界面已藏）
##   T_GONE              人和界面一下子没了，镜头原地不动；撤离光柱还在
##   T_GONE ~ T_DIS0     屏幕信号干扰式地闪：RGB 错开、整屏偏紫 / 偏绿、亮度忽明忽暗（不闪白），一阵一阵的
##   T_DIS0 ~ T_DIS1     场景由远及近碎成方块消掉（天空 / 远景先没，最后是镜头跟前的地面和墙），锋面上是彩虹像素格碎块，横带撕裂
##   T_DIS1 ~ T_DOT      全黑之后虚空里慢慢显出紫灰云团
##   T_DOT  ~ T_END      虚空里亮起一粒白点
##   T_END               发 done：raid_manager 接着弹结算页（结算页自己的菱形转场盖上来，底下的虚空面片一直留到 release）
## 两层：消融是贴镜头的全屏面片（shaders/extract_dissolve.gdshader，读深度，两档渲染器都能用）；闪烁是一层全屏 ColorRect（shaders/extract_glitch.gdshader，读整屏）。
## 按真实时间走（不受慢动作影响）。故意不写 class_name：用 preload 引用（raid_manager.gd）。

signal done

const DISSOLVE := preload("res://shaders/extract_dissolve.gdshader")
const GLITCH := preload("res://shaders/extract_glitch.gdshader")
const Sfx := preload("res://scripts/sfx.gd")

const T_GONE := 0.12
const T_DIS0 := 2.0
const T_DIS1 := 3.6
const T_DOT := 4.3
const T_END := 5.3
const FRONT_FAR := 900.0      # 消融锋面起点（米）：天空在着色器里按 600 米算，所以天空 / 远景先没
const NEAR_K := 0.6           # 锋面终点 = 镜头到主角的距离 × 这个（跟前的地面撑到最后一下才没，同视频）
const TINTS := [Vector3(0.76, 0.78, 1.34), Vector3(0.86, 1.22, 0.92), Vector3(1.14, 0.84, 1.24), Vector3(1.0, 1.0, 1.0)]

## 自检 / 结算页读
var shot: Image               # 人和界面藏好、人还在时拍的一帧（结算页蓝块里用）；headless 下为 null
var t := -1.0                 # < 0 = 还在拍
var finished := false
var gone := false
var released := false

var _player: Node3D
var _rig: Node3D
var _cam: Camera3D
var _pl_mode := Node.PROCESS_MODE_INHERIT
var _rig_mode := Node.PROCESS_MODE_INHERIT
var _quad: MeshInstance3D
var _dmat: ShaderMaterial
var _layer: CanvasLayer
var _gmat: ShaderMaterial
var _hidden: Array = []
var _last_us := 0
var _rng := RandomNumberGenerator.new()
var _burst_at := 0.0          # 下一阵闪的时刻
var _burst_end := -1.0
var _burst_amt := 0.0
var _burst_tint := Vector3.ONE
var _seed_t := 0.0
var _sfx_dis := false
var _sfx_dot := false
var _near := 4.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 20261214


## 开演。player：主角；rig：镜头架（演出期间冻住）；cam：主镜头（消融面片挂在它前面）
func play(player: Node3D, rig: Node3D, cam: Camera3D) -> void:
	_player = player
	_rig = rig
	_cam = cam
	if is_instance_valid(cam) and is_instance_valid(player):
		_near = clampf(cam.global_position.distance_to(player.global_position + Vector3(0.0, 1.0, 0.0)) * NEAR_K, 1.5, 20.0)
	# 界面层先藏（同结算页的做法；结算页弹出来之前 give_back_layers 还回去）
	for n: Node in get_tree().root.find_children("*", "CanvasLayer", true, false):
		var cl := n as CanvasLayer
		if cl == null or not cl.visible:
			continue
		cl.visible = false
		_hidden.append(cl)
	# 镜头冻住：不跟手、不回正、不震
	if is_instance_valid(_rig):
		_rig_mode = _rig.process_mode
		_rig.process_mode = Node.PROCESS_MODE_DISABLED
	_build()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	if not is_inside_tree():
		return
	var vp := get_viewport()
	if DisplayServer.get_name() != "headless" and vp != null:
		var img := vp.get_texture().get_image()
		if img != null and not img.is_empty():
			shot = img
	t = 0.0
	_last_us = Time.get_ticks_usec()
	_burst_at = T_GONE + 0.05


## 结算页弹出之前把藏掉的界面层还回去（结算页自己会在同一帧再藏一遍、关掉时还原，不会闪一下）
func give_back_layers() -> void:
	for cl: Variant in _hidden:
		if is_instance_valid(cl):
			(cl as CanvasLayer).visible = true
	_hidden.clear()


## 结算页关了、要回主城之前：人 / 镜头还原，面片拆掉
func release() -> void:
	if released:
		return
	released = true
	give_back_layers()
	if is_instance_valid(_player):
		_player.visible = true
		_player.process_mode = _pl_mode
	if is_instance_valid(_rig):
		_rig.process_mode = _rig_mode
	if is_instance_valid(_quad):
		_quad.queue_free()
	if is_instance_valid(_layer):
		_layer.queue_free()
	queue_free()


func _exit_tree() -> void:
	# 关卡被整个拆掉（房间散了等）也别把主角留成隐身 / 冻住
	if not released:
		released = true
		give_back_layers()
		if is_instance_valid(_player):
			_player.visible = true
			_player.process_mode = _pl_mode
		if is_instance_valid(_rig):
			_rig.process_mode = _rig_mode
		if is_instance_valid(_quad):
			_quad.queue_free()


func _build() -> void:
	if is_instance_valid(_cam):
		_quad = MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(2.0, 2.0)
		_quad.mesh = qm
		_dmat = ShaderMaterial.new()
		_dmat.shader = DISSOLVE
		_dmat.render_priority = Material.RENDER_PRIORITY_MAX      # 半透明里最后画：消掉的地方连特效一起盖住
		_quad.material_override = _dmat
		_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_quad.extra_cull_margin = 16384.0
		_quad.position = Vector3(0.0, 0.0, -1.0)
		_quad.process_mode = Node.PROCESS_MODE_ALWAYS
		_dmat.set_shader_parameter("front", 1000000.0)
		_cam.add_child(_quad)
	_layer = CanvasLayer.new()
	_layer.layer = 45             # 结算页是 50：结算页出来时它会被一起藏掉
	_layer.visible = false
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gmat = ShaderMaterial.new()
	_gmat.shader = GLITCH
	r.material = _gmat
	_layer.add_child(r)
	add_child(_layer)


func _process(_dt: float) -> void:
	if t < 0.0 or released:
		return
	var now := Time.get_ticks_usec()
	var dt := clampf(float(now - _last_us) / 1000000.0, 0.0, 0.1)
	_last_us = now
	t += dt
	if not gone and t >= T_GONE:
		gone = true
		if is_instance_valid(_player):
			_pl_mode = _player.process_mode
			_player.visible = false
			_player.process_mode = Node.PROCESS_MODE_DISABLED
		Sfx.play("extract_glitch", -3.0)
		_burst_end = t + 0.14         # 人没了的那一下先来一阵狠的
		_burst_amt = 1.0
		_burst_tint = TINTS[0]
	_tick_glitch(dt)
	_tick_dissolve()
	if not finished and t >= T_END:
		finished = true
		if is_instance_valid(_layer):
			_layer.visible = false
		done.emit()


## 闪烁：底子上一直有一点点色散 + 亮度轻抖，隔 0.15~0.4 秒来一阵狠的（偏色 + 大错位）；消融期间加横带撕裂；消完收掉
func _tick_glitch(dt: float) -> void:
	if not gone:
		return
	var amt := 0.0
	var tear := 0.0
	var bright := 1.0
	var tint := Vector3.ONE
	var env := 0.0                # 整体强度：人没了起、消完收
	if t < T_DIS1:
		env = 1.0
	else:
		env = clampf(1.0 - (t - T_DIS1) / 0.3, 0.0, 1.0)
	if env <= 0.0:
		_layer.visible = false
		return
	if t >= _burst_at and t > _burst_end:
		_burst_end = t + _rng.randf_range(0.06, 0.15)
		_burst_at = _burst_end + _rng.randf_range(0.12, 0.38)
		_burst_amt = _rng.randf_range(0.45, 1.0)
		_burst_tint = TINTS[_rng.randi() % TINTS.size()]
	var dis := t >= T_DIS0
	_seed_t -= dt
	if t <= _burst_end:
		amt = _burst_amt
		tint = _burst_tint
		bright = _rng.randf_range(0.82, 1.2)
		tear = _burst_amt * (1.0 if dis else 0.55)
	else:
		amt = 0.3 if not dis else 0.4
		bright = 1.0 + _rng.randf_range(-0.06, 0.06)
		tear = 0.25 if dis else 0.0
	if _seed_t <= 0.0:
		_seed_t = 1.0 / 15.0
		_gmat.set_shader_parameter("seed", _rng.randf())
	_gmat.set_shader_parameter("amt", amt * env)
	_gmat.set_shader_parameter("tear", tear * env)
	_gmat.set_shader_parameter("bright", lerpf(1.0, bright, env))
	_gmat.set_shader_parameter("tint", Vector3.ONE.lerp(tint, env))
	_layer.visible = true


func _tick_dissolve() -> void:
	if _dmat == null:
		return
	_dmat.set_shader_parameter("tm", t)
	if t < T_DIS0:
		_dmat.set_shader_parameter("front", 1000000.0)
		return
	if not _sfx_dis:
		_sfx_dis = true
		Sfx.play("extract_dissolve", -2.0)
	var u := clampf((t - T_DIS0) / (T_DIS1 - T_DIS0), 0.0, 1.0)
	# 锋面按对数距离匀速往镜头推（远处一大片没得快，跟前最后没）；最后一下推到镜头后面，保证消干净
	var front := FRONT_FAR * pow(_near / FRONT_FAR, 1.0 - pow(1.0 - u, 1.6))
	if u >= 1.0:
		front = 0.01
	_dmat.set_shader_parameter("front", front)
	_dmat.set_shader_parameter("void_k", clampf((t - T_DIS1) / (T_DOT - T_DIS1), 0.0, 1.0))
	var dk := clampf((t - T_DOT) / 0.25, 0.0, 1.0)
	_dmat.set_shader_parameter("dot_k", dk)
	if dk > 0.0 and not _sfx_dot:
		_sfx_dot = true
		Sfx.play("ascend", -6.0, 1.2)


## 自检 / 调试：直接拨到某个时刻
func seek(at: float) -> void:
	if t < 0.0:
		return
	t = at
