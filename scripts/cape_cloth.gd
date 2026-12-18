extends MeshInstance3D
## 披风的布料模拟（voxel_hero.gd 每帧调 tick）。不是摆动画：一张 6×9 的质点网格在世界空间里算，
##   · 最上面一排钉在肩后，跟着上半身走；其余质点受重力、空气阻力和风（迎风的面被推开，所以飞起来整幅向后扬、带抖动）
##   · 相邻质点之间有定长约束（横、竖、两条对角），每个质点到肩上的钉点再加一道「拉不长」的限制，冲刺 / 被打飞也不会扯成面条
##   · 和身体碰撞：贴不进后背、盖不过臀，踢腿会把它顶起来（大腿、小腿各一个胶囊），站在地上时不穿地
##   · 主角走、跑是真实的惯性拖尾；飞得很快时超出的那部分速度换算成迎面风（否则一帧几米的位移会把布料甩飞）；瞬移直接整幅搬过去
## 远处和超出模拟名额的披风保留最后姿态、只随肩平移，近处把求解预算留给看得清的摆动。
## 网格保留外层和里衬（法线相反、颜色发暗），拓扑固定，所以摆动时仅更新顶点缓冲；颜色和镶边在 cape_cloth.gdshader 里画。
## 故意不写 class_name：用 preload 引用。

const SHADER := preload("res://shaders/cape_cloth.gdshader")
const LINE_SHADER := preload("res://shaders/cape_outline.gdshader")
const Quality := preload("res://scripts/quality.gd")

const COLS := 6
const ROWS := 9
const N := COLS * ROWS
## 静止形状（上半身关节的本地空间，米）：从肩后垂到脚踝，上窄下宽
const TOP_Y := 0.43
const LEN := 1.12
const TOP_HALF := 0.38
const BOT_HALF := 0.47
const BACK_Z := 0.178
const BODY_Z := 0.165         # 后背的碰撞面
const LEG_R := 0.135          # 腿的胶囊半径
const GRAVITY := 9.8
const DRAG := 1.25            # 空气对布面的推力系数
const FOLLOW_SPD := 7.0       # 这个速度以内是真实惯性；超出的部分换成迎面风
const WIND_MAX := 30.0
const ITER := 3
# 桌面从 20 米开始降频，沿用原 45 米求解范围；lite 与远程木偶的 12 / 30 米档对齐。
const DESKTOP_NEAR_SQ := 20.0 * 20.0
const DESKTOP_MID_SQ := 45.0 * 45.0
const LITE_NEAR_SQ := 12.0 * 12.0
const LITE_MID_SQ := 30.0 * 30.0
const DESKTOP_CAP := 16
const LITE_CAP := 8
const LOD_REFRESH_MS := 300
const THAW_MOVE_LIMIT := 0.35
const PIN := Vector3(0.0, TOP_Y, BACK_Z)
const MAX_SIM_DT := 1.0 / 30.0
const BOUNDS_HEADROOM := 0.25
const OUTLINE_MARGIN := 0.5

class LodBudget:
	var members := {}
	var ranked: Array = []
	var frame := -1
	var refresh_at := 0
	var camera_id := -1
	var lite := false
	var limit: int = 0   # 名额变动时刷新排名，避免沿用旧档位的披风名单。


# 按视口分预算，避免场景里的展示木偶占用主镜头的名额。
static var _budgets := {}
static var _next_phase := 0

var upper: Node3D             # 上半身（钉点跟着它）
var lower: Node3D             # 下半身（臀部碰撞）
var legs: Array = []          # [[大腿, 小腿, 脚], [大腿, 小腿, 脚]]
var root: Node3D              # 角色根（脚底高度）
var grounded := true          # 站在地上（要不要挡地面）
var wind := Vector3(0.5, 0.0, 0.25)   # 环境风

var _rest := PackedVector3Array()     # 静止形状（upper 本地）
var _pos := PackedVector3Array()
var _prev := PackedVector3Array()
var _nrm := PackedVector3Array()
var _ca := PackedInt32Array()
var _cb := PackedInt32Array()
var _cl0 := PackedFloat32Array()      # 约束原长（未缩放）
var _cl := PackedFloat32Array()
var _tether0 := PackedFloat32Array()
var _tether := PackedFloat32Array()
var _ok := false
var _scale := 1.0
var _last := Vector3.ZERO
var _t := 0.0
var _lite_phase := 0
var _lite_last_frame := -1
var _lite_dt := 0.0
var _mid_phase := 0
var _mid_due := -1
var _mid_dt := 0.0
var _frozen := false
var _thawing := false
var _last_tick_frame := -1
var _local_player := false
var _admitted := false
var _rank_distance_sq := 0.0
var _budget: LodBudget
var _viewport_id := 0
var _mat: ShaderMaterial
var _line: ShaderMaterial     # 描边那一遍（set_outline 开着时挂在 _mat.next_pass 上）
var _amesh := ArrayMesh.new()
var _verts := PackedVector3Array()
var _norms := PackedVector3Array()
var _cols := PackedColorArray()
var _uvs := PackedVector2Array()
var _idx := PackedInt32Array()
var _normal_bytes := PackedByteArray()
var _normal_offset := 0
var _normal_stride := 0
var _vertex_bounds := AABB()


func _init() -> void:
	# 保留近档的奇偶相位，并错开中档首次求解，避免一群披风同帧醒来。
	_lite_phase = _next_phase % 2
	_mid_phase = _next_phase
	_next_phase = (_next_phase + 1) % 4
	top_level = true
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	material_override = _mat
	mesh = _amesh
	_rest.resize(N)
	_pos.resize(N)
	_prev.resize(N)
	_nrm.resize(N)
	_tether0.resize(N)
	_tether.resize(N)
	_verts.resize(N * 2)
	_norms.resize(N * 2)
	_cols.resize(N * 2)
	_uvs.resize(N * 2)
	for j in ROWS:
		var v := float(j) / float(ROWS - 1)
		var half := lerpf(TOP_HALF, BOT_HALF, v)
		for i in COLS:
			var u := float(i) / float(COLS - 1) * 2.0 - 1.0
			var k := j * COLS + i
			# 肩上那一段略微包住肩头，往下离身体远一点
			_rest[k] = Vector3(u * half, TOP_Y - LEN * v, BACK_Z - 0.05 * u * u * (1.0 - v) + 0.035 * v)
			_nrm[k] = Vector3.BACK
			_uvs[k] = Vector2(u * 0.5 + 0.5, v)
			_uvs[N + k] = _uvs[k]
			_cols[k] = Color.WHITE
			_cols[N + k] = Color(0.55, 0.55, 0.58)
	for k in N:
		_tether0[k] = _rest[k].distance_to(_rest[k % COLS]) * 1.03
	# 约束：竖、横（钉住的第一排之间不用）、两条对角；a 总在 b 的上面 / 左边，所以只有 a 可能是钉点
	for j in ROWS:
		for i in COLS:
			var k := j * COLS + i
			if j < ROWS - 1:
				_link(k, k + COLS)
			if i < COLS - 1 and j > 0:
				_link(k, k + 1)
			if i < COLS - 1 and j < ROWS - 1:
				_link(k, k + COLS + 1)
				_link(k + 1, k + COLS)
	_cl.resize(_cl0.size())
	# 三角形：外面一层顺时针（从背后看），里衬反过来
	for j in ROWS - 1:
		for i in COLS - 1:
			var a := j * COLS + i
			var b := a + 1
			var c := a + COLS + 1
			var d := a + COLS
			_idx.append_array(PackedInt32Array([a, b, c, a, c, d, N + a, N + c, N + b, N + a, N + d, N + c]))


func _enter_tree() -> void:
	# 本机 Player 在创建方块人之前已进 player 组，沿祖先查一次就能给主角保留名额。
	var parent := get_parent()
	while parent != null and not parent.is_in_group("player"):
		parent = parent.get_parent()
	_local_player = parent != null
	# 黑场里可能一帧都没有 tick，主角保留位在登记时就生效。
	_admitted = _local_player
	_viewport_id = get_viewport().get_instance_id()
	if not _budgets.has(_viewport_id):
		_budgets[_viewport_id] = LodBudget.new()
	_budget = _budgets[_viewport_id]
	_budget.members[get_instance_id()] = self
	if _local_player:
		# 切场创建主角时，下次扫描立刻腾出主角名额。
		_budget.refresh_at = 0
	_prime_surface()


func _prime_surface() -> void:
	if not is_instance_valid(upper) or not upper.is_inside_tree():
		return
	var xf := upper.global_transform
	var sc := xf.basis.get_scale().y
	if sc < 0.05:
		return
	# 进树就提交与游玩相同的曲面，黑场定住角色时也能画到。保留原求解法线和首次结算条件。
	var motion_normals := _nrm.duplicate()
	_settle(xf, sc)
	_rebuild(xf * PIN)
	_nrm = motion_normals
	_ok = false
	# 预热批次可能先建角色再挪到镜头前，首次求解前让网格跟着父节点定位。
	top_level = false


func _ready() -> void:
	# 平时由方块人驱动。只有上游手动降频的冻结披风才需要逐帧跟肩。
	set_process(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DISABLED and _local_player and top_level and _normal_stride != 0 \
		and is_instance_valid(upper) and upper.is_inside_tree():
		# 进图时先停主角处理，再搬到出生点。保留最后的网格，让它随角色一起移动和转向。
		global_position = upper.global_transform * PIN
		top_level = false


func _exit_tree() -> void:
	# 退树时同步回收，重进同一视口时重新参与排序。
	_budget.members.erase(get_instance_id())
	if _budget.members.is_empty():
		_budgets.erase(_viewport_id)
	_budget = null
	_admitted = false
	_reset_motion()


func _process(_dt: float) -> void:
	# 斗法场可能隔帧调用 tick，间隔内只读取钉点来移网格，避免远处披风掉队。
	if _frozen and _last_tick_frame != Engine.get_process_frames() and is_visible_in_tree() \
		and is_instance_valid(upper) and upper.is_inside_tree():
		global_position = upper.global_transform * PIN


func _refresh_budget(camera: Camera3D, frame: int) -> void:
	var budget := _budget
	if budget.frame == frame:
		return
	budget.frame = frame
	var now := Time.get_ticks_msec()
	var camera_id := camera.get_instance_id() if camera != null else 0
	var limit: int = int(Quality.value("cape_cap", LITE_CAP if Vfx.lite else DESKTOP_CAP))
	if now < budget.refresh_at and budget.camera_id == camera_id and budget.lite == Vfx.lite and budget.limit == limit:
		return
	budget.refresh_at = now + LOD_REFRESH_MS
	budget.camera_id = camera_id
	budget.lite = Vfx.lite
	budget.limit = limit
	var far_sq := LITE_MID_SQ if Vfx.lite else DESKTOP_MID_SQ
	var camera_pos := camera.global_position if camera != null else Vector3.ZERO
	for id: int in budget.members:
		var cape: Variant = budget.members[id]
		if cape._local_player:
			# 主角的入树保留位也计入上限，切镜头或短暂隐藏时仍从预算扣除。
			limit -= 1
			continue
		cape._admitted = false
		if not cape.can_process() or not cape.is_visible_in_tree():
			continue
		var joint: Node3D = cape.upper
		if not is_instance_valid(joint) or not joint.is_inside_tree():
			continue
		var xf := joint.global_transform
		if xf.basis.get_scale().y < 0.05:
			continue
		cape._rank_distance_sq = camera_pos.distance_squared_to(xf * PIN) if camera != null else 0.0
		if cape._rank_distance_sq < far_sq:
			budget.ranked.append(cape)
	budget.ranked.sort_custom(_cape_nearer)
	for i in clampi(limit, 0, budget.ranked.size()):
		budget.ranked[i]._admitted = true
	budget.ranked.clear()


static func _cape_nearer(a: Variant, b: Variant) -> bool:
	# 同距时次序固定，避免静止镜头下轮流抢占末位。
	if a._rank_distance_sq == b._rank_distance_sq:
		return a.get_instance_id() < b.get_instance_id()
	return a._rank_distance_sq < b._rank_distance_sq


func _link(a: int, b: int) -> void:
	_ca.append(a)
	_cb.append(b)
	_cl0.append(_rest[a].distance_to(_rest[b]))


func set_colors(cape: Color, trim: Color) -> void:
	_mat.set_shader_parameter("cape_col", cape)
	_mat.set_shader_parameter("trim_col", trim)


func set_flash(v: float) -> void:
	_mat.set_shader_parameter("flash", v)


func set_glow(v: float, color: Color) -> void:
	_mat.set_shader_parameter("glow", v)
	_mat.set_shader_parameter("glow_color", color)


## 描边（和方块人的 set_outline 一起开关）：披风四周一道 color 色的亮线，见 cape_outline.gdshader。
## width / whiten / flicker 默认是觉醒描边的样子；PvP 锁定描边（voxel_hero.gd 的 set_lock_outline）给的是略粗、不泛白、不闪
func set_outline(k: float, color: Color, width := 0.026, whiten := 0.25, flicker := 1.0) -> void:
	if k <= 0.001:
		_mat.next_pass = null
		return
	if _line == null:
		_line = ShaderMaterial.new()
		_line.shader = LINE_SHADER
	_line.set_shader_parameter("power", k)
	_line.set_shader_parameter("line_color", color)
	_line.set_shader_parameter("width", width)
	_line.set_shader_parameter("whiten", whiten)
	_line.set_shader_parameter("flicker", flicker)
	if _mat.next_pass != _line:
		_mat.next_pass = _line


## 首次出现或活跃时缩放变化，按新体型重建静止形状与约束。
func _settle(xf: Transform3D, sc: float) -> void:
	_set_scale(sc)
	for k in N:
		_pos[k] = xf * _rest[k]
		_prev[k] = _pos[k]
	_ok = true


func _set_scale(sc: float) -> void:
	# 单独更新约束尺寸，冻结期间换体型时仍能从可见姿态恢复。
	_scale = sc
	for c in _cl0.size():
		_cl[c] = _cl0[c] * sc
	for k in N:
		_tether[k] = _tether0[k] * sc


func _reset_motion() -> void:
	# 隐藏或退树后丢弃旧的补步时间，避免回来时补算整段空档。
	_ok = false
	_frozen = false
	_thawing = false
	_lite_dt = 0.0
	_mid_dt = 0.0
	_mid_due = -1
	if is_processing():
		set_process(false)


func tick(dt: float) -> void:
	if not is_inside_tree() or not is_instance_valid(upper) or not upper.is_inside_tree():
		_reset_motion()
		return
	if not is_visible_in_tree():
		_reset_motion()
		return
	var xf := upper.global_transform
	var sc := xf.basis.get_scale().y
	if sc < 0.05:
		_reset_motion()
		return
	var anchor := xf * PIN
	if not top_level:
		# 质点和顶点偏移按世界坐标求解，开始驱动时恢复原有的世界轴。
		top_level = true
		global_transform = Transform3D(Basis.IDENTITY, anchor)
	var frame := Engine.get_process_frames()
	_last_tick_frame = frame
	var middle := false
	if not _local_player:
		var camera := get_viewport().get_camera_3d()
		_refresh_budget(camera, frame)
		var d2 := camera.global_position.distance_squared_to(anchor) if camera != null else 0.0
		if not _admitted or d2 >= (LITE_MID_SQ if Vfx.lite else DESKTOP_MID_SQ):
			_freeze(xf, sc, anchor)
			return
		middle = d2 >= (LITE_NEAR_SQ if Vfx.lite else DESKTOP_NEAR_SQ)
	var resumed := _frozen
	if resumed:
		_thaw(sc, anchor)
	if middle:
		_tick_middle(dt, xf, sc, anchor, frame, resumed)
	else:
		_mid_dt = 0.0
		_mid_due = -1
		_tick_near(dt, xf, sc, anchor, resumed)


func _freeze(xf: Transform3D, sc: float, anchor: Vector3) -> void:
	if not _frozen:
		_frozen = true
		_thawing = false
		_lite_dt = 0.0
		_mid_dt = 0.0
		_mid_due = -1
		if not _ok:
			# 首次就在远处的披风需要有一张曲面，建好一次后便可平移。
			_settle(xf, sc)
			_rebuild(anchor)
		if root != null and not root.is_processing():
			set_process(true)
	# 保留已提交的顶点、法线和描边，只移动网格到肩后。
	global_position = anchor


func _thaw(sc: float, anchor: Vector3) -> void:
	_frozen = false
	_thawing = true
	set_process(false)
	if absf(sc - _scale) > 0.01 * _scale:
		_set_scale(sc)
	# 用已显示的局部顶点在当前钉点重建世界位置，清掉冻结前的速度和根位移。
	for k in N:
		_pos[k] = anchor + _verts[k]
		_prev[k] = _pos[k]
	_last = anchor


func _tick_near(dt: float, xf: Transform3D, sc: float, anchor: Vector3, resumed := false) -> void:
	var settle := not _ok or absf(sc - _scale) > 0.01 * _scale
	var step := minf(dt, MAX_SIM_DT)
	# 近档为隔帧时沿用上游错帧和 dt 规则，避免同一相位重复跳过。
	if _quality_steps().x == 2:
		var frame := Engine.get_process_frames()
		var consecutive := frame <= _lite_last_frame + 1
		_lite_last_frame = frame
		_lite_phase ^= 1
		# 延续近档原有隔帧规则，上游已跳帧时直接跟上新姿势。
		if consecutive and _lite_phase != 0 and not settle and not resumed:
			_lite_dt += step
			global_position = anchor
			return
		if not settle:
			step += _lite_dt
	_lite_dt = 0.0
	if settle:
		_settle(xf, sc)
		_last = anchor
	_advance(step, xf, anchor)


## 只替换求解间隔，距离分档和冻结恢复保持原样。
static func _quality_steps() -> Vector2i:
	return Vector2i(Quality.value("cape_steps", Vector2i(2, 4) if Vfx.lite else Vector2i(1, 2)))


func _tick_middle(dt: float, xf: Transform3D, sc: float, anchor: Vector3, frame: int, resumed: bool) -> void:
	_lite_dt = 0.0
	var every: int = _quality_steps().y
	# 切高档到每帧时不用再等到旧周期到期。
	if _mid_due < 0 or every == 1:
		_mid_due = frame + posmod(_mid_phase - frame, every)
	# 用到期帧，避免和斗法场上游的固定相位互相错过。夹到 1/30 秒，防止低帧率时补步穿模。
	_mid_dt = minf(_mid_dt + dt, MAX_SIM_DT)
	var settle := not _ok or absf(sc - _scale) > 0.01 * _scale
	if frame < _mid_due and not settle and not resumed:
		global_position = anchor
		return
	var step := _mid_dt
	_mid_dt = 0.0
	_mid_due = frame + every
	if settle:
		_settle(xf, sc)
		_last = anchor
	_advance(step, xf, anchor)


func _advance(dt: float, xf: Transform3D, anchor: Vector3) -> void:
	_simulate(dt, xf, anchor)
	if _thawing:
		_thawing = false
		for k in N:
			var displayed := anchor + _verts[k]
			var delta := _pos[k] - displayed
			if delta.length_squared() > THAW_MOVE_LIMIT * THAW_MOVE_LIMIT:
				# 冻结时角色可能已经转身，限制恢复时的逐点修正以免整幅甩动。
				_pos[k] = displayed + delta.limit_length(THAW_MOVE_LIMIT)
				_prev[k] = _pos[k]
				_thawing = true
	_last = anchor
	_rebuild(anchor)

func _simulate(dt: float, xf: Transform3D, anchor: Vector3) -> void:
	if dt < 1e-5:
		return
	_t += dt
	# 根运动：瞬移整幅搬走；太快的部分换成迎面风
	var delta := anchor - _last
	var dl := delta.length()
	var shift := Vector3.ZERO
	var w := wind * (0.6 + 0.4 * sin(_t * 0.7))
	if dl > 2.5:
		shift = delta
	else:
		var sp := dl / dt
		if sp > FOLLOW_SPD:
			var f := 1.0 - FOLLOW_SPD / sp
			shift = delta * f
			w -= (delta / dt) * f
	w = w.limit_length(WIND_MAX)
	var wl := w.length()
	var keep := exp(-1.6 * dt)
	var g := Vector3(0.0, -GRAVITY * _scale * dt * dt, 0.0)
	var k2 := DRAG * dt * dt
	for k in range(COLS, N):
		var p := _pos[k] + shift
		var v := (p - _prev[k] - shift) * keep
		var n := _nrm[k]
		var rel := w - v / dt
		var push := n * (n.dot(rel) * 0.9) + rel * 0.12
		if wl > 2.0:
			push += n * (sin(_t * 13.0 + float(k) * 1.31) * wl * 0.16)
		_prev[k] = p
		_pos[k] = p + v + g + push * k2
	for i in COLS:
		_pos[i] = xf * _rest[i]
		_prev[i] = _pos[i]
	# 身体碰撞要用的东西
	var inv_u := xf.affine_inverse()
	var has_low := lower != null and lower.is_inside_tree()
	var inv_l := lower.global_transform.affine_inverse() if has_low else Transform3D.IDENTITY
	var xf_l := lower.global_transform if has_low else Transform3D.IDENTITY
	var segs: Array = []
	for leg: Array in legs:
		var a: Vector3 = (leg[0] as Node3D).global_position
		var b: Vector3 = (leg[1] as Node3D).global_position
		var c: Vector3 = (leg[2] as Node3D).global_position
		segs.append([a, b])
		segs.append([b, c])
	var leg_r := LEG_R * _scale
	var floor_y := root.global_position.y + 0.03 if grounded and root != null else -1.0e9
	var cn := _ca.size()
	for it in ITER:
		for c in cn:
			var a := _ca[c]
			var b := _cb[c]
			var d := _pos[b] - _pos[a]
			var l := d.length()
			if l < 1e-6:
				continue
			var corr := d * ((l - _cl[c]) / l)
			if a < COLS:
				_pos[b] -= corr
			else:
				_pos[a] += corr * 0.5
				_pos[b] -= corr * 0.5
		for k in range(COLS, N):
			var p := _pos[k]
			# 拉不长：到自己那一列钉点的距离有上限
			var d := p - _pos[k % COLS]
			var l := d.length()
			if l > _tether[k]:
				p = _pos[k % COLS] + d * (_tether[k] / l)
			# 后背
			var q := inv_u * p
			if q.z < BODY_Z and q.y > -0.12 and q.y < 0.5 and absf(q.x) < 0.37:
				q.z = BODY_Z
				p = xf * q
			elif has_low:
				# 臀
				q = inv_l * p
				if q.z < BODY_Z and q.y > -0.3 and q.y < 0.14 and absf(q.x) < 0.4:
					q.z = BODY_Z
					p = xf_l * q
			# 腿
			if k >= COLS * 3:
				for s: Array in segs:
					var cp := Geometry3D.get_closest_point_to_segment(p, s[0], s[1])
					var e := p - cp
					var el := e.length()
					if el < leg_r and el > 1e-5:
						p = cp + e * (leg_r / el)
			if p.y < floor_y:
				p.y = floor_y
			_pos[k] = p


## 按质点位置更新正反两面，节点放在肩后的钉点，顶点相对于该钉点以保留原有渲染坐标。
func _rebuild(origin: Vector3) -> void:
	global_transform = Transform3D(Basis.IDENTITY, origin)
	for j in ROWS:
		for i in COLS:
			var k := j * COLS + i
			var du := _pos[k + (1 if i < COLS - 1 else 0)] - _pos[k - (1 if i > 0 else 0)]
			var dv := _pos[k + (COLS if j < ROWS - 1 else 0)] - _pos[k - (COLS if j > 0 else 0)]
			var n := dv.cross(du)
			n = n.normalized() if n.length_squared() > 1e-10 else Vector3.BACK
			_nrm[k] = n
			var p := _pos[k] - origin
			_verts[k] = p
			_verts[N + k] = p
			_norms[k] = n
			_norms[N + k] = -n
	_submit_surface()
	if _mat.next_pass != null:
		# 描边跟着已提交的形状更新中心，和衣片在同一帧换形。
		_line.set_shader_parameter("center", (_verts[0] + _verts[COLS - 1] + _verts[N - COLS] + _verts[N - 1]) * 0.25)


func _submit_surface() -> void:
	if _normal_stride == 0:
		_create_surface()
		return

	var bounds := _vertex_bounds
	for k in N:
		var p := _verts[k]
		# 碰撞可能把质点推出系绳范围，只在顶点越界时扩 AABB 并留余量，避免频繁刷新剔除数据。
		if not bounds.has_point(p):
			bounds = bounds.expand(p).grow(BOUNDS_HEADROOM)
		_normal_bytes.encode_u32(k * _normal_stride, _oct_word(_norms[k].octahedron_encode()))
		_normal_bytes.encode_u32((N + k) * _normal_stride, _oct_word(_norms[N + k].octahedron_encode()))
	if bounds != _vertex_bounds:
		_vertex_bounds = bounds
		custom_aabb = bounds.grow(OUTLINE_MARGIN)

	var data := _verts.to_byte_array()
	if data.size() != _normal_offset:
		# 双精度引擎的 Vector3 更宽，渲染器的位置流仍然是三个 float32。
		data.resize(_normal_offset)
		for i in N * 2:
			var p := _verts[i]
			var offset := i * 12
			data.encode_float(offset, p.x)
			data.encode_float(offset + 4, p.y)
			data.encode_float(offset + 8, p.z)
	data.append_array(_normal_bytes)
	# 两段在同一个顶点缓冲区内连续，合成一次提交，省去重建曲面和 Mesh 的 changed 信号。
	RenderingServer.mesh_surface_update_vertex_region(_amesh.get_rid(), 0, 0, data)


func _create_surface() -> void:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = _verts
	arr[Mesh.ARRAY_NORMAL] = _norms
	arr[Mesh.ARRAY_COLOR] = _cols
	arr[Mesh.ARRAY_TEX_UV] = _uvs
	arr[Mesh.ARRAY_INDEX] = _idx
	# Godot 4.7 的渲染服务器把无属性压缩的位置写成 float32，法线仍是八面体编码并与切线交错。
	_amesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE)
	var format := _amesh.surface_get_format(0)
	var count := N * 2
	_normal_offset = RenderingServer.mesh_surface_get_format_offset(format, count, Mesh.ARRAY_NORMAL)
	_normal_stride = RenderingServer.mesh_surface_get_format_normal_tangent_stride(format, count)
	_normal_bytes.resize(count * _normal_stride)
	# 引擎即使没收到切线数组也会生成切线。披风着色器只用法线，保留首次曲面的切线即可，并避免从显卡读回。
	var tangent_offset := RenderingServer.mesh_surface_get_format_offset(format, count, Mesh.ARRAY_TANGENT) - _normal_offset
	for i in count:
		var n := _norms[i]
		var tangent := Vector3(n.z, -n.x, n.y).cross(n.normalized()).normalized()
		var oct := tangent.octahedron_encode() if tangent != Vector3.ZERO else Vector3.RIGHT.octahedron_encode()
		oct.y = maxf(oct.y, 1.0 / 32767.0) * 0.5 + 0.5
		var word := _oct_word(oct)
		# 引擎保留这组位用于识别压缩格式，因此避开该编码。
		_normal_bytes.encode_u32(i * _normal_stride + tangent_offset, 0xffffffff if word == 0xffff0000 else word)

	# 曲面已持有颜色、UV 和索引，释放建面用的脚本数组以免每件披风多留一份静态数据。
	_cols.clear()
	_uvs.clear()
	_idx.clear()
	_vertex_bounds = _amesh.get_aabb().grow(BOUNDS_HEADROOM)
	custom_aabb = _vertex_bounds.grow(OUTLINE_MARGIN)


static func _oct_word(oct: Vector2) -> int:
	# 先用向量分量精度乘法，再截断为两个无符号 16 位分量，匹配引擎建面时的量化。
	var scaled := oct * 65535.0
	return clampi(int(scaled.x), 0, 65535) | (clampi(int(scaled.y), 0, 65535) << 16)
