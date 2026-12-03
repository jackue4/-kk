extends Node3D
## 万仙斗法场（2026-12-03）：大世界乱斗关卡。入口 = 主城青龙擂外悬着的黑洞（brawl_gate.gd），穿过去空间跳跃到这里。
## 用户：「基于抽卡的场景的背景，地面可以是纯平面，不要水，做一个大世界乱斗场景，场景入口放在斗法台，用一个黑洞示意，玩家穿越黑洞来到斗法台
##        给我做一个大世界战斗的关卡，玩家进去后，可以自由格斗，场景中有30-40个真人级别的ai，所有ai都有不同的传承技能，等级段位也不同，
##        有在空战作战的，有在地上作战的，所有ai都在战斗，有独立作战，有群体战斗的，模拟一个大乱斗的场景 …… 让玩家进入游戏能被当前的场面震撼住
##        关卡里面所有的ai战斗演出都要流畅，丝滑，整个场景要抗的住百人同屏，场景中除了真人ai互相斗法外，还需要有随机出现的大批量野生生物，
##        模拟大世界杀怪升级，合理利用对象池等技术，保证场景丝滑，性能稳定」
## 组成：
##   · 天穹 = 启灵星界的 draw_sky（跟着镜头走的大球）；地面 = 一整片纯平的深青石（shaders/brawl_ground：石板 + 场心法阵），远处用深度雾融进地平线
##   · brawl_director.gd：30~40 个 AI 修士（每个一枚传承、境界各不相同；空中 / 地上；单挑 / 群战 / 猎妖），招式是真人实录回放（brawl_clips.res）
##   · brawl_mobs.gd：野兽对象池（成群游荡、谁打死给谁修为）
##   · 出生点身后一个黑洞 = 回主城；主角倒下 = 3 秒后原地再起（不送回主城，乱斗不停）
## 接 main.gd 的关卡契约：exit_requested / spawn_point / spawn_yaw / prewarm / stats_text / raid（null）；
## 另外 main 认三个可选钩子：sky_arrive_h（跳跃到达的高度）、player_died（倒下由关卡自己处理）、on_player_kill（这里自己用）。
## 这一关的「心得」只在这一局里记（不写存档、不动成长曲线）。

signal exit_requested

const Director := preload("res://scripts/brawl/brawl_director.gd")
const Mobs := preload("res://scripts/brawl/brawl_mobs.gd")
const Gate := preload("res://scripts/brawl/brawl_gate.gd")
const InsightFx := preload("res://scripts/insight_fx.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")
const Look := preload("res://scripts/look.gd")
const UiStyle := preload("res://scripts/ui_style.gd")
const SH_SKY := preload("res://shaders/draw_sky.gdshader")
const SH_GROUND := preload("res://shaders/brawl_ground.gdshader")
const NOISE := preload("res://fx/cine/cine_noise.png")
const STAR_PATH := "res://assets/inherit/draw3d/stars.png"

const SPAWN := Vector3(0.0, 0.05, 62.0)
const BOUND := 330.0
const HOR := Color(0.72, 0.73, 0.9)
const HOR_NIGHT := Color(0.13, 0.14, 0.3)
const NIGHT := 0.42              # 天色比启灵的待机暗一些（修士的光才跳得出来），比演出时亮
const N_FIGHTERS := 36
const N_FIGHTERS_MOBILE := 30
const N_MOBS := 64
const N_MOBS_MOBILE := 40

var player: Player
var cam: CameraRig
var font: Font
var mobile := false
var net: Node = null
var raid: Node = null            # 没有搜打撤管理器（main 看它是不是 null）
var director: Director
var mobs: Mobs
var insight: Node
var env: Environment
var moon: DirectionalLight3D
var worst_frame_ms := 0.0
var kills_fighter := 0
var kills_mob := 0
var insight_total := 0.0
var insight_shown := 0.0
var deaths := 0

var _sky: MeshInstance3D
var _sky_mat: ShaderMaterial
var _ground_mat: ShaderMaterial
var _floor: StaticBody3D
var _gate: Node3D
var _t := 0.0
var _old_far := 4000.0
var _old_dof := Vector2(260.0, 500.0)
var _old_dof_on := true
var _old_dof_amt := 0.1
var _dof: CameraAttributesPractical = null
var dof_on := true               # 自检对照开关
var _reviving := false
var _ui: CanvasLayer
var _title: Label
var _sub: Label
var _mine: Label
var _feed: VBoxContainer
var _toast: Label
var _toast_t := 0.0
var _ui_t := 0.0
var _tick: Node


class _Tick extends Node:
	var cb: Callable
	func _process(dt: float) -> void:
		if cb.is_valid():
			cb.call(dt)


func spawn_point() -> Vector3:
	return SPAWN


func spawn_yaw() -> float:
	return 0.0


## 空间跳跃到了：放在出生点上空这么高（不像大图那样从 170 米高处看地貌：这里一睁眼就该在乱战的高度上）
func sky_arrive_h() -> float:
	return 26.0


func _ready() -> void:
	_build_env()
	_build_sky()
	_build_ground()
	_old_far = cam.cam.far
	cam.cam.far = 900.0 if mobile else 1300.0
	var attr := cam.cam.attributes as CameraAttributesPractical
	if attr != null:
		_old_dof = Vector2(attr.dof_blur_far_distance, attr.dof_blur_far_transition)
		_old_dof_on = attr.dof_blur_far_enabled
		_old_dof_amt = attr.dof_blur_amount
		# 2026-12-03 第二轮（用户：「整个场景远处可以虚化一点，让场景更有氛围，聚焦眼前的战斗」）：
		# 景深跟着镜头到主角的距离走（_late 里每帧对焦），主角身边二十来米清楚、再往外慢慢糊；
		# 网页 / 手机那套渲染器（兼容）没有景深，靠下面收近的深度雾做「远处虚化」
		attr.dof_blur_far_enabled = not mobile
		attr.dof_blur_amount = 0.06
		_dof = attr
	cam.floor_fn = _cam_floor
	cam.occl_fn = Callable()
	player.bound = BOUND
	player.ground_ref = 0.0
	# 野兽 / 修士
	mobs = Mobs.new()
	mobs.name = "Mobs"
	mobs.set("level", self)
	mobs.set("player", player)
	mobs.set("mobile", mobile)
	add_child(mobs)
	director = Director.new()
	director.name = "Director"
	director.set("level", self)
	director.set("player", player)
	director.set("cam", cam)
	director.set("mobs", mobs)
	director.set("mobile", mobile)
	add_child(director)
	mobs.set("director", director)
	director.connect("feed", _on_feed)
	# 修士 / 野兽在 prewarm 里分帧建（这时主角还在空间隧道里，隧道画面不卡）
	# 心得光点（和大世界同一套：怪倒下冒光、飞到身上、头顶飘「心得 +N」）
	insight = InsightFx.new()
	insight.name = "Insight"
	insight.set("mgr", self)
	insight.set("player", player)
	insight.set("mobile", mobile)
	add_child(insight)
	# 回主城的黑洞：出生点身后
	_gate = Gate.new()
	_gate.set("r", 6.0)
	_gate.set("title", "归途")
	_gate.set("sub", "穿过黑洞 · 回主城")
	_gate.set("font", font)
	_gate.set("player", player)
	_gate.set("col_a", Color(0.42, 0.62, 1.0))
	_gate.set("on_enter", func() -> void: exit_requested.emit())
	_gate.set("armed", false)
	add_child(_gate)
	_gate.global_position = SPAWN + Vector3(0.0, 7.2, 30.0)
	_build_ui()
	# 天穹跟着镜头：要在镜头（process_priority 20）挪完之后
	_tick = _Tick.new()
	(_tick as _Tick).cb = _late
	_tick.process_priority = 30
	add_child(_tick)
	get_tree().create_timer(5.0).timeout.connect(func() -> void:
		if is_instance_valid(_gate):
			_gate.set("armed", true))


func _exit_tree() -> void:
	cam.floor_fn = Callable()
	cam.occl_fn = Callable()
	cam.cam.far = _old_far
	var attr := cam.cam.attributes as CameraAttributesPractical
	if attr != null:
		attr.dof_blur_far_enabled = _old_dof_on
		attr.dof_blur_far_distance = _old_dof.x
		attr.dof_blur_far_transition = _old_dof.y
		attr.dof_blur_amount = _old_dof_amt
	player.ground_ref = 0.0
	player.bound = Player.BOUND
	if insight != null and is_instance_valid(insight):
		insight.call("clear")


# ====================================================================
# 场景
# ====================================================================

func _hor() -> Color:
	return HOR.lerp(HOR_NIGHT, NIGHT)


func _build_env() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.02, 0.05)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.68, 0.98)
	env.ambient_light_energy = 0.62
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.tonemap_white = 3.0
	env.glow_enabled = not mobile
	env.glow_intensity = 0.5
	env.glow_strength = 1.0
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 0.9
	env.glow_hdr_luminance_cap = 3.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	# 深度雾：近处的修士不蒙雾，百米开外慢慢融进地平线（雾色 = 星界的地平线色，地面在天地相接处看不出边）
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = _hor()
	env.fog_light_energy = 1.0
	env.fog_density = 1.0
	# 2026-12-03 第二轮：只让场景最外面的远景（一百多米外的地平线一带）融进雾里，场上打架的人不蒙雾；
	# 网页 / 手机没有景深，最外圈靠这层雾。第一版从 40~50 米就开始蒙（用户嫌虚化太严重）
	env.fog_depth_begin = 120.0 if mobile else 150.0
	env.fog_depth_end = 520.0 if mobile else 650.0
	env.fog_depth_curve = 1.4
	env.fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.06
	Look.apply(env)
	we.environment = env
	add_child(we)
	# 月光：斜着从左后方打过来（主角面朝场心时脸是亮的），带影子（只在桌面档、只照近处）
	moon = DirectionalLight3D.new()
	moon.basis = Basis.looking_at(Vector3(0.45, -0.62, -0.64).normalized(), Vector3.UP)
	moon.light_color = Color(0.8, 0.85, 1.0)
	moon.light_energy = 1.05
	var compat := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	moon.shadow_enabled = not mobile and not compat
	moon.shadow_blur = 1.4
	moon.shadow_opacity = 0.8
	moon.shadow_bias = 0.06
	moon.shadow_normal_bias = 1.4
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	moon.directional_shadow_max_distance = 70.0
	moon.directional_shadow_fade_start = 0.75
	add_child(moon)
	# 场心那边一点暖的补光（法阵的光往上返）
	var fill := DirectionalLight3D.new()
	fill.basis = Basis.looking_at(Vector3(-0.3, -0.35, 1.0).normalized(), Vector3.UP)
	fill.light_color = Color(0.72, 0.62, 1.0)
	fill.light_energy = 0.3
	add_child(fill)
	if mobile:
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED


func _build_sky() -> void:
	var sm := SphereMesh.new()
	sm.radius = 860.0 if not mobile else 820.0
	sm.height = sm.radius * 2.0
	sm.radial_segments = 32
	sm.rings = 16
	_sky = MeshInstance3D.new()
	_sky.mesh = sm
	_sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sky.extra_cull_margin = 4000.0
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = SH_SKY
	_sky_mat.set_shader_parameter("star_tex", load(STAR_PATH))
	_sky_mat.set_shader_parameter("noise_tex", NOISE)
	# 银河斜着横过斗法场上空（从出生点看过去在场心偏右的天上）
	var ma := Vector3(-0.762, 0.105, -0.639).normalized()
	var mn := ma.cross(Vector3(0.452, 0.616, -0.645).normalized()).normalized()
	_sky_mat.set_shader_parameter("mw_n", mn)
	_sky_mat.set_shader_parameter("mw_a", ma)
	_sky_mat.set_shader_parameter("mw_b", mn.cross(ma).normalized())
	_sky_mat.set_shader_parameter("mw_k", 1.15)
	_sky_mat.set_shader_parameter("neb_dir", Vector3(0.72, 0.42, -0.55).normalized())
	var hc := _hor()
	_sky_mat.set_shader_parameter("hor_col", Vector3(hc.r, hc.g, hc.b))
	_sky_mat.set_shader_parameter("night", NIGHT)
	_sky.material_override = _sky_mat
	add_child(_sky)


func _build_ground() -> void:
	var pm := PlaneMesh.new()
	pm.size = Vector2(2400.0, 2400.0)
	var gi := MeshInstance3D.new()
	gi.name = "Ground"
	gi.mesh = pm
	_ground_mat = ShaderMaterial.new()
	_ground_mat.shader = SH_GROUND
	_ground_mat.set_shader_parameter("noise_tex", NOISE)
	gi.material_override = _ground_mat
	gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(gi)
	_floor = StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	_floor.add_child(cs)
	add_child(_floor)


func _cam_floor(_x: float, _z: float) -> float:
	return 0.0


# ====================================================================
# 每帧
# ====================================================================

func _process(dt: float) -> void:
	_t += dt
	worst_frame_ms = maxf(worst_frame_ms, dt * 1000.0) if _t > 3.0 else 0.0
	_sky_mat.set_shader_parameter("t", _t)
	_ground_mat.set_shader_parameter("t", _t)
	_toast_t -= dt
	_toast.modulate.a = clampf(_toast_t / 0.4, 0.0, 1.0)
	_ui_t -= dt
	if _ui_t <= 0.0:
		_ui_t = 0.5
		_refresh_ui()
	for c: Node in _feed.get_children():
		var lb := c as Label
		var life := float(lb.get_meta("t", 0.0)) - dt
		lb.set_meta("t", life)
		lb.modulate.a = clampf(life / 0.6, 0.0, 1.0)
		if life <= 0.0:
			lb.queue_free()


func _late(_dt: float) -> void:
	if _sky != null and cam != null:
		_sky.global_position = cam.cam.global_position
	if _dof != null and cam != null and player != null:
		# 只糊场景最外面的远景（用户 12-03：「远景虚化的太严重了，我让你虚化的是场景最外面的远景」）：
		# 修士都在离主角一百来米以内，景深从 150 米外才开始、再过 150 米到最糊 —— 场上的人都是清楚的，只有天边的地平线 / 远处剪影糊
		_dof.dof_blur_far_enabled = dof_on and not mobile
		_dof.dof_blur_far_distance = cam.cam.global_position.distance_to(player.global_position) + 150.0
		_dof.dof_blur_far_transition = 150.0


## 载入（main 在空间隧道里 await 它）：分帧建修士和野兽池；再把特效材质在镜头前各摆一个，等几帧让着色器编完再撤
func prewarm() -> float:
	var t0 := Time.get_ticks_msec()
	var budget := 30000 if OS.has_feature("web") else 14000
	director.slice_us = budget
	mobs.slice_us = budget
	await director.setup(N_FIGHTERS_MOBILE if mobile else N_FIGHTERS)
	await mobs.setup(N_MOBS_MOBILE if mobile else N_MOBS)
	print("[brawl] 建场：修士 %d 个 %.0f ms · 野兽池 %.0f ms（分帧，每帧 ≤ %d ms）" % [director.fighters.size(), director.build_ms,
			mobs.build_ms, budget / 1000])
	var t := float(Time.get_ticks_msec() - t0) / 1000.0
	var holder := Node3D.new()
	add_child(holder)
	var c3 := cam.cam
	var fwd := -c3.global_basis.z
	HeroFx.warm(holder, c3.global_position + fwd * 6.0, c3.global_basis.x)
	for i in 4:
		await get_tree().process_frame
		t += get_process_delta_time()
	holder.queue_free()
	return t


func stats_text() -> String:
	return "万仙斗法场：修士 %d（在场 %d）· 野兽 %d / %d · 特效 %d（省 %d）· 最长帧 %.1f ms" % [
			(director.get("fighters") as Array).size(), int(director.call("alive_count")),
			int(mobs.call("alive_count")), int(mobs.get("cap")),
			int((director.get("stat") as Dictionary).get("fx", 0)), int((director.get("stat") as Dictionary).get("fx_skip", 0)),
			worst_frame_ms]


# ====================================================================
# 主角：击杀、心得、倒下
# ====================================================================

func on_player_kill(kind: String, who: Node3D) -> void:
	if who == null or not is_instance_valid(who):
		return
	var at: Vector3 = who.call("center") if who.has_method("center") else who.global_position + Vector3.UP
	if kind == "fighter":
		kills_fighter += 1
		var amt := 40.0 + 12.0 * float(who.get("realm_idx") if who.get("realm_idx") != null else 0)
		insight_total += amt
		insight.call("launch", at, amt, 2)
		say("击败 %s" % str(who.get("display_name") if who.get("display_name") != null else "修士"), Color(1.0, 0.84, 0.45))
	else:
		kills_mob += 1
		insight_total += 6.0
		insight.call("launch", at, 6.0, 0)


## insight_fx 的光点飞到身上时回调
func insight_arrived(v: float) -> void:
	insight_shown += v


## main._on_player_dead 交过来的：乱斗不停，3 秒后原地再起（不送回主城）
func player_died() -> void:
	if _reviving:
		return
	_reviving = true
	deaths += 1
	say("你被击倒了 · 片刻后原地再起", Color(1.0, 0.5, 0.42))
	await get_tree().create_timer(2.8, true, false, true).timeout
	if not is_inside_tree() or player == null:
		return
	player.force_ground()
	player.revive()
	var p := player.global_position
	p.y = 0.05
	var flat := Vector2(p.x, p.z)
	if flat.length() > BOUND - 10.0:
		flat = flat.normalized() * (BOUND - 10.0)
	player.global_position = Vector3(flat.x, 0.05, flat.y)
	player.velocity = Vector3.ZERO
	Vfx.reappear(player.center(), Realm.line_color(player.realm))
	_reviving = false


# ====================================================================
# 界面：顶上一行名字 + 在场人数，左边击杀播报，主角自己的战绩
# ====================================================================

func _label(size: int, col: Color) -> Label:
	var lb := Label.new()
	lb.add_theme_font_size_override("font_size", size)
	lb.add_theme_color_override("font_color", col)
	lb.add_theme_color_override("font_outline_color", Color(0.04, 0.03, 0.08, 0.9))
	lb.add_theme_constant_override("outline_size", 6)
	lb.add_theme_font_override("font", font if font != null else UiStyle.kai())
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lb


func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 4
	add_child(_ui)
	var top := VBoxContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	top.offset_top = 10.0
	top.grow_horizontal = Control.GROW_DIRECTION_BOTH
	top.alignment = BoxContainer.ALIGNMENT_BEGIN
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 0)
	_ui.add_child(top)
	_title = _label(30 if mobile else 26, Color(1.0, 0.92, 0.74))
	_title.text = "万仙斗法场"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(_title)
	_sub = _label(19 if mobile else 16, Color(0.82, 0.86, 1.0, 0.92))
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(_sub)
	_mine = _label(19 if mobile else 16, Color(0.7, 0.93, 1.0, 0.95))
	_mine.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(_mine)
	_feed = VBoxContainer.new()
	_feed.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	_feed.offset_left = 18.0
	_feed.offset_top = -140.0
	_feed.custom_minimum_size = Vector2(360.0, 0.0)
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feed.add_theme_constant_override("separation", 2)
	_ui.add_child(_feed)
	_toast = _label(28 if mobile else 24, Color(1.0, 0.86, 0.62))
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_toast.offset_top = -170.0
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.modulate.a = 0.0
	_ui.add_child(_toast)
	_refresh_ui()


func _refresh_ui() -> void:
	if director == null:
		return
	_sub.text = "在场修士 %d · 妖兽 %d" % [int(director.call("alive_count")), int(mobs.call("alive_count"))]
	if kills_fighter + kills_mob > 0:
		_mine.text = "你：击败修士 %d · 斩妖 %d · 心得 %d" % [kills_fighter, kills_mob, int(round(insight_shown))]
	else:
		_mine.text = ""


func _on_feed(text: String, col: Color) -> void:
	var lb := _label(18 if mobile else 15, col)
	lb.text = text
	lb.set_meta("t", 5.0)
	_feed.add_child(lb)
	while _feed.get_child_count() > (4 if mobile else 6):
		var old := _feed.get_child(0)
		_feed.remove_child(old)
		old.queue_free()


func say(text: String, col := Color(1.0, 0.86, 0.62)) -> void:
	_toast.text = text
	_toast.add_theme_color_override("font_color", col)
	_toast_t = 2.6
