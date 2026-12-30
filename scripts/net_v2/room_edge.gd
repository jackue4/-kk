extends CanvasLayer
## 沿用当前环境、海面和远景。只在看向边界时收近雾幕，回头仍能看清城内的路。
## 不接管人物、地图配色或视距。观光与搜撤两条旧提示都由原关卡决定。

const WALL_BAND := preload("res://scripts/net_v2/motion.gd").Wall.BAND
var _id: String
var _data: RefCounted
var _edge: float
var _lo: Vector2
var _hi: Vector2
var _base := Vector3.ZERO
var _last := Vector3.ZERO
var _active: Environment
var _sky: ShaderMaterial
var _haze := Vector4.ZERO
var _hint: Label


static func install(level: Node, id: String) -> void:
	var args := OS.get_cmdline_user_args()
	# 保留东京 113c 的独立实验及原始同包对照，不能让两个控制器争写同一份环境。
	if preload("res://scripts/perf_flags.gd").baseline("PF-168") or (id == "tokyo_tower" and args.has("--pf113c-edge-fog")):
		return
	var edge := new()
	edge.name = "RoomEdge"
	edge._id = id
	edge._data = level.get("data")
	edge._edge = float((level.get_script() as GDScript).get_script_constant_map()["EDGE"])
	edge._lo = edge._data.get("lo")
	edge._hi = edge._data.get("hi")
	# 跟在相机（20）之后读本帧视角，不让玩家上一拍的转向决定这一帧的远景。
	edge.process_priority = 25
	edge.layer = 2
	level.add_child(edge)


func _restore() -> void:
	if _sky != null:
		if _sky.get_shader_parameter("room_edge_haze") == _haze:
			_sky.set_shader_parameter("room_edge_haze", Vector4.ZERO)
		_sky = null
		_haze = Vector4.ZERO
	if _active != null:
		# 仅撤销自己最后改过的值。调色或画质在带内切换时保留新配置。
		# 先放开远端再还原起雾点，避免退回内圈时原起点一度超过当前终点。
		if is_equal_approx(_active.fog_depth_end, _last.y):
			_active.fog_depth_end = _base.y
		if is_equal_approx(_active.fog_depth_begin, _last.x):
			_active.fog_depth_begin = _base.x
		if is_equal_approx(_active.fog_density, _last.z):
			_active.fog_density = _base.z
		_active = null


func _exit_tree() -> void:
	_restore()


func _warning(avatar: Player, delta: Vector2) -> void:
	# 东京的出生点就在减速带里，静止进图不能误报。只提示仍在向外走的轴，沿边和回程立即撤下。
	var v := avatar.velocity
	var warn := not avatar.room_forced and not avatar.dead and (
			delta.x < WALL_BAND and v.x < -0.1 or delta.y < WALL_BAND and v.z < -0.1
			or _hi.x - _lo.x - 2.0 * _edge - delta.x < WALL_BAND and v.x > 0.1
			or _hi.y - _lo.y - 2.0 * _edge - delta.y < WALL_BAND and v.z > 0.1)
	if warn and _hint == null:
		_hint = Label.new()
		_hint.text = "接近边界，向外移动会减速"
		_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_hint.add_theme_font_size_override("font_size", 20)
		_hint.add_theme_constant_override("outline_size", 5)
		_hint.add_theme_color_override("font_outline_color", Color(0.06, 0.08, 0.18, 0.9))
		# 旧金山的正文字体挂在联机外层，内层只负责地形，网页缺省字库没有中文。
		var holder := get_parent().get_parent() if _id == "sfgate" else get_parent()
		var font := holder.get("font") as Font
		if font != null:
			_hint.add_theme_font_override("font", font)
		add_child(_hint)
		# 同步清掉旧偏移，否则只改锚点仍会把文字压到视口左侧。
		_hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		_hint.offset_top = 142.0
		_hint.offset_bottom = 176.0
	if _hint != null:
		_hint.visible = warn


func _process(_dt: float) -> void:
	var level := get_parent()
	var env := level.get("env") as Environment
	var avatar := level.get("player") as Player
	var eye := get_viewport().get_camera_3d()
	if _active != env:
		_restore()
	if env == null or not level.is_processing() or not is_instance_valid(avatar) or eye == null:
		if _hint != null:
			_hint.visible = false
		_restore()
		return
	if _id != "nyc":
		var foot := avatar.global_position
		_warning(avatar, Vector2(foot.x, foot.z) - _lo - Vector2.ONE * _edge)

	var pos := eye.global_position
	var p := Vector2(pos.x, pos.z)
	var view := Vector2(-eye.global_basis.z.x, -eye.global_basis.z.z)
	var low := _lo
	var high := _hi
	# 纽约硬边在旋转的原图坐标里。外接框只用于判断实际地表到哪里结束。
	var band := WALL_BAND
	if _id == "nyc":
		p = _data.call("to_px", pos.x, pos.z)
		view = (_data.call("to_px", pos.x + view.x, pos.z + view.y) as Vector2) - p
		low = Vector2.ZERO
		high = Vector2.ONE * float(_data.get("_n"))
		band = 300.0
	var left := p - low - Vector2.ONE * _edge
	var right := high - p - Vector2.ONE * _edge
	var gap := minf(minf(left.x, right.x), minf(left.y, right.y))
	if gap >= band:
		_restore()
		return

	# 两个外向面独立判断，斜对角取较强的一面。俯视时也要遮挡，只有明确看回城内才放开。
	var k := maxf(maxf(_weight(left.x, -view.x, band), _weight(right.x, view.x, band)),
			maxf(_weight(left.y, -view.y, band), _weight(right.y, view.y, band)))
	if k <= 0.0:
		_restore()
		return
	var now := Vector3(env.fog_depth_begin, env.fog_depth_end, env.fog_density)
	if _active == null:
		_base = now
		_active = env
	else:
		for axis in 3:
			if not is_equal_approx(now[axis], _last[axis]):
				_base[axis] = now[axis]
	# 高空看出去的下界是两图 16 公里宽的海面、东京的 6.4 公里远城，不是可行走的硬边。
	# 以硬边剩余距离收雾会抹掉整片海面。让雾在远层终点前饱和，保留近处城市和浪纹。
	var limit := 1900.0 if _id == "tokyo_tower" else 2400.0
	if _active.sky != null:
		_sky = _active.sky.sky_material as ShaderMaterial
		var color := env.fog_light_color
		# 光照贴图更新昂贵，贴边移动时只在权重跨档后改天空，内部雾仍连续过渡。
		var haze := Vector4(color.r, color.g, color.b, snappedf(k, 0.0625))
		if _sky != null and not _haze.is_equal_approx(haze):
			_sky.set_shader_parameter("room_edge_haze", haze)
			_haze = haze
	var end := 1.0 / lerpf(1.0 / maxf(_base.y, 1.0), 1.0 / minf(limit, maxf(_base.y, 1.0)), k)
	var start := minf(_base.x, end * 0.4)
	_last = Vector3(start, end, lerpf(_base.z, 1.0, k))
	if not is_equal_approx(now.x, _last.x):
		env.fog_depth_begin = _last.x
	if not is_equal_approx(now.y, _last.y):
		env.fog_depth_end = _last.y
	if not is_equal_approx(now.z, _last.z):
		env.fog_density = _last.z


static func _weight(margin: float, facing: float, band: float) -> float:
	return (1.0 - smoothstep(band * 0.25, band, margin)) * smoothstep(-0.85, -0.02, facing)
