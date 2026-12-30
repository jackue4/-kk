extends ColorRect
## PH-01 手机打开时的背景虚化：铺满整屏、垫在手机底下（同一层 CanvasLayer 62，下面的 HUD 也一起糊）。故意不写 class_name。
## 用户 2026-12-17「打开系统手机的时候，游戏背景虚化一点，让玩家聚焦手机界面」。
## · 电脑档（Forward+）：ph_blur.gdshader 读整屏画面取模糊 mip，糊的程度随 amt 连续变。
## · 手机 / 网页档（gl_compatibility）：规范不许常开读屏（性能开发规范：手机档不读 SCREEN_TEXTURE）。
##   改成另起一台小镜头，跟着主镜头把场景渲到 1/6 大小的子视口，ph_blur_vp.gdshader 放大 + 再糊一层，按 amt 淡入盖住；
##   完全盖住以后主视口不画 3D（root.disable_3d）。
##   PF-182：小图只在打开那一下拍一张，不再跟着镜头每帧重画——淡入那 0.3 秒里整场景要画两遍，开着时弱显卡也一直在画一张看不清的图。
##   --pf182-baseline 走回每帧实时。
##   主视口 3D 的开关和车库共用：车库开着 / 转场中（keep_off）不还原，交给车库自己。

const PerfFlags := preload("res://scripts/perf_flags.gd")
const SH_SCR := preload("res://shaders/phone/ph_blur.gdshader")
const SH_VP := preload("res://shaders/phone/ph_blur_vp.gdshader")
const VP_K := 1.0 / 6.0        # 小视口相对屏幕的大小
const VP_FAR := 400.0          # 糊成这样远处看不清，少画点
const RESHOT_DIST := 60.0      # 开着时人被传走这么远（换图 / 回点）才补拍一张

var target := 0.0          # 0 / 1：手机开着就是 1
var keep_off := false      # 车库开着 / 转场中：主视口 3D 归车库管
var amt := 0.0
var _soft := true
var _mat: ShaderMaterial
var _sv: SubViewport = null
var _cam: Camera3D = null
var _took_3d := false      # 主视口的 3D 是我关的
var _live := false         # PF-182 对照：小图每帧重画
var _aim := 0.0            # 上一帧的 target：从 0 变 1 = 又打开了一次
var _shot_at := Vector3.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	color = Color.WHITE
	_soft = RenderingServer.get_current_rendering_method() != "gl_compatibility"
	_live = PerfFlags.baseline("PF-182", OS.get_cmdline_user_args())
	_mat = ShaderMaterial.new()
	_mat.shader = SH_SCR if _soft else SH_VP
	material = _mat
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(dt: float) -> void:
	var was := amt
	amt = move_toward(amt, target, dt / (0.32 if target > amt else 0.24))
	if amt != was or (amt > 0.0 and not visible):
		_mat.set_shader_parameter("amt", amt * amt * (3.0 - 2.0 * amt))
		visible = amt > 0.001
	if visible:
		var vs := get_viewport_rect().size      # 父节点是 CanvasLayer，锚点铺满不生效：直接按视口摆
		if size != vs or position != Vector2.ZERO:
			position = Vector2.ZERO
			size = vs
	if not _soft:
		_vp_tick(get_viewport_rect().size)


func _exit_tree() -> void:
	_drop_preview()
	if _took_3d and not keep_off:
		get_tree().root.disable_3d = false
	_took_3d = false


# 只停刷新仍会持有渲染目标和上一关的相机环境。收完再断开材质引用，淡出中重开仍复用原图。
func _drop_preview() -> void:
	if not is_instance_valid(_sv):
		return
	_mat.set_shader_parameter("src", null)
	_sv.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_sv.queue_free()
	_sv = null
	_cam = null


## 手机档：小视口跟主镜头；完全盖住时关主视口 3D，一收起就还原
func _vp_tick(vs: Vector2) -> void:
	var root := get_tree().root
	var reopened := target > 0.5 and _aim < 0.5
	_aim = target
	if amt <= 0.001:
		if _sv != null:
			_drop_preview()
		_release(root)
		return
	var main_cam := root.get_camera_3d()
	if main_cam == null:
		return
	# 淡出到一半又打开：主画面已经走动过，也要重拍
	var shoot := _live or reopened or _sv == null
	if _sv == null:
		_sv = SubViewport.new()
		_sv.own_world_3d = false
		_sv.transparent_bg = false
		_sv.msaa_3d = Viewport.MSAA_DISABLED
		_sv.positional_shadow_atlas_size = 0
		_sv.handle_input_locally = false
		_sv.gui_disable_input = true
		_cam = Camera3D.new()
		_sv.add_child(_cam)
		add_child(_sv)
		_mat.set_shader_parameter("src", _sv.get_texture())
	if _sv.world_3d != root.world_3d:
		_sv.world_3d = root.world_3d
		shoot = true
	var want := Vector2i(maxi(int(vs.x * VP_K), 64), maxi(int(vs.y * VP_K), 36))
	if _sv.size != want:
		_sv.size = want
		_mat.set_shader_parameter("px", Vector2(1.0 / float(want.x), 1.0 / float(want.y)))
		shoot = true
	if shoot or main_cam.global_position.distance_squared_to(_shot_at) > RESHOT_DIST * RESHOT_DIST:
		_shoot(main_cam)
	# 完全盖住才关主视口 3D；开始收起（target 掉下来）立刻还原，淡出时底下已经是清楚的画面
	if amt >= 0.999 and target > 0.5:
		if not root.disable_3d and not keep_off:
			root.disable_3d = true
			_took_3d = true
	elif target < 0.5:
		_release(root)


## 小镜头对齐主镜头，拍一张（对照档：一直拍）
func _shoot(main_cam: Camera3D) -> void:
	_shot_at = main_cam.global_position
	_cam.global_transform = main_cam.global_transform
	_cam.fov = main_cam.fov
	_cam.near = main_cam.near
	_cam.far = minf(main_cam.far, VP_FAR)
	_cam.keep_aspect = main_cam.keep_aspect
	_cam.h_offset = main_cam.h_offset
	_cam.v_offset = main_cam.v_offset
	_cam.cull_mask = main_cam.cull_mask
	_cam.attributes = main_cam.attributes
	_cam.environment = main_cam.environment
	_cam.current = true
	if not _live:
		_sv.render_target_update_mode = SubViewport.UPDATE_ONCE
	elif _sv.render_target_update_mode != SubViewport.UPDATE_ALWAYS:
		_sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func _release(root: Window) -> void:
	if not _took_3d:
		return
	_took_3d = false
	if not keep_off and root.disable_3d:
		root.disable_3d = false
