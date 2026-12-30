extends CanvasLayer
## PH-01 手机系统 · 车库选车页（负责人 2026-12-17 参考图二 + 参考视频）。
## 3D：单独一个世界（SubViewport，own_world_3d）—— 中间浅灰、四周渐黑的展台地面，后面一排滚动的 3D 立体大字（正面白、侧面蓝紫），
##     车放在转台上慢慢摆、可以拖着转；换车时旧车往右滑走、新车从左边滑进来，脚下扫过一圈亮。
## 2D：左边「车辆」列表（页签带下拉选类型，卡片 = 渲好的车图 + 类型签 + 极速 + 车名，选中白底粉框，能滚）；
##     右边「性能」（最大车速 / 百公里加速 / 操控，「详情」展开五项能力条）、「涂装」色块、「车牌号」；
##     底部正中：拥有状态 / 价格 + 「返回」「召唤 / 购买」两颗胶囊钮；右上角 ×，旁边是信用点余额。
## 进场：转场圆孔张开后，左右两块和底栏从三边滑进来，卡片依次落位。
## 建场分帧（build_step），转场盖着的时候一帧建一样；全部建好 ready() 才放圆孔开。
## 只有表现：拥有 / 价格 / 买车都在 vh_own.gd，「召唤」交给 ph_ctl.gd 放车。
## 联机（room）：能看能买，召唤不开放。买车发出请求后等账号确认，确认了才放解锁动画，等的时候不能再点。故意不写 class_name。

const S := preload("res://scripts/phone/ph_style.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const Cars := preload("res://scripts/phone/ph_cars.gd")
const Car := preload("res://scripts/vehicle/vh_car.gd")
const Air := preload("res://scripts/vehicle/vh_air.gd")
const Sfx := preload("res://scripts/sfx.gd")
const UiStyle := preload("res://scripts/ui_style.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const FontCache := preload("res://scripts/pf104_font_cache.gd")
const FONT_GROUP := FontCache.REDRAW_GROUP      # 回大厅清字形以后，不是每帧重画的层要跟着重画一次
const SH_FLOOR := preload("res://shaders/phone/ph_floor.gdshader")
const SH_TEXT := preload("res://shaders/phone/ph_text3d.gdshader")
const SH_LOCK := preload("res://shaders/phone/ph_lock.gdshader")
const UNL_T := 2.7               # 解锁动画全长（秒）

const MARQUEE := "AUTO GARAGE  /  DRIVE  /  "
const NO_DRIVE := "联机场景暂时还不能驾驶载具"
const RED := Color("ff5a6b")
const CARD_H := 150.0
const CARD_GAP := 12.0
const FIT_REF := 3.3             # 包围盒对角线这么长的车，镜头放在默认距离

var ctl: Node
var mobile := false
var touch := false
var room := false                # 联机：买车要等账号确认
var drive := true                # 能召唤
var ids: Array = []
var sel := 0                     # 选中的在 ids 里的下标
var cur_id := ""                 # 正在用的车（联机开不了车，空着）
var skins := {}                  # id → 涂装档
var kind_f := ""                 # 类型筛选（"" = 全部）
var built := false
var _step := 0
var _vp: SubViewport
var _view: TextureRect
var _ui: Control
var _list: Control
var _over: Control
var _ft: Font
var _fb: Font
var _cam: Camera3D
var _turn: Node3D
var _car: Node3D
var _old: Node3D
var _floor_mat: ShaderMaterial
var _marquee: Node3D
var _mq_len := 10.0
var _thumbs := {}                # id → SubViewport
var _t := 0.0                    # 界面进场时间（圆孔开始张开时清零）
var _shown := false
var _swap_t := 9.0               # 换车动画
var _spin := 0.0                 # 拖着转的角度
var _spin_v := 0.0
var _drag := {}                  # 正在拖：{"what": "spin"/"list", "x0", "y0", "moved"}
var _scroll := 0.0
var _scroll_to := 0.0
var _detail := 0.0
var _detail_to := 0
var _drop := 0.0                 # 类型下拉展开度
var _drop_to := 0
var _hover := ""
var _press := ""
var _hits := {}                  # 名字 → Rect2（_ui 坐标）
var _cards: Array = []           # 列表里显示的 id（筛过的）
var _closing := false
var _roll_from := {}             # 换车时数字滚动
var _roll_t := 1.0
var u := 1.0
var _fit := 1.0                  # 镜头远近：按这辆车有多大（喵喵 = 1）
var _fit_to := 1.0
var _lock_mat: ShaderMaterial    # 没解锁的车：剪影罩（ph_lock.gdshader）
var _car_top := 1.4              # 转台上这辆车最高点（米）
var _buy := 0.0                  # 购买确认框展开度
var _buy_to := 0
var _wait := {}                  # 联机：正在等账号确认的那一笔 {id 请求号, car 车}，空 = 没在等
var _unl_t := -1.0               # 解锁动画时钟（< 0 = 没在放）
var _unl_id := ""
var _new := {}                   # 这次刚解锁的车：卡片挂 NEW
var _shards: Array = []          # 锁碎开的碎片：[方向, 速度, 长度, 粗细, 颜色]
var _msg := ""
var _msg_t := 0.0
var _coin := UiStyle.icon("lingshi")      # 直接画的图要自己留着引用，不然画完就被放掉，只剩白块
var _lock_ui: Control            # 车顶那把锁，一直在浮，单独一层
var _seen := {}                  # PF-184：各层上次画的时候用到的东西（_repaint）


func _ready() -> void:
	layer = 63
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ft = VK.title()
	_fb = VK.body()
	ids = Cars.ids()
	cur_id = "" if room and not Cars.Own.ride_ready() else Cars.current()
	for id: String in ids:
		skins[id] = Cars.skin_of(id)
	sel = maxi(ids.find(cur_id), 0)
	_filter()
	var actions := Profile.remote_actions()
	if room and actions != null:
		actions.action_confirmed.connect(_confirmed)
		actions.failed.connect(_failed)
		actions.refreshed.connect(_refreshed)


## 分帧建场：转场盖着的时候每帧调一次，返回 true = 建完
func build_step() -> bool:
	if built:
		return true
	match _step:
		0:
			_build_world()
		1:
			_build_marquee()
		2:
			_show_car(str(ids[sel]), false)
			# 盖幕中先画出包含首车的完整场景，保留材质首编与第一张可用图。后续逐张建缩略图时场景还没动画。
			_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		_:
			# 3 起：每帧渲一张车图，渲完建界面（车数跟着 vh_tune.ORDER 走）
			var i := _step - 3
			if i < ids.size():
				_thumb(str(ids[i]))
			else:
				_build_ui()
				# 圆孔可能在本帧张开，须在第一帧动画前恢复连续绘制，不能等界面完全揭开。
				_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
				built = true
	_step += 1
	return built


func is_ready() -> bool:
	return built


## 圆孔开始张开：界面进场动画从这一刻算
func reveal() -> void:
	_shown = true
	_t = 0.0


# ====================================================================
# 3D
# ====================================================================

func _build_world() -> void:
	var vs := get_viewport().get_visible_rect().size
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.size = Vector2i((vs * (0.75 if mobile else 1.0)).round())
	_vp.msaa_3d = Viewport.MSAA_DISABLED if mobile else Viewport.MSAA_4X
	# 转场遮住空展台，主预览等车和布景齐备后再试画，避免每个建场步骤都重画大视口。
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_vp.positional_shadow_atlas_size = 0
	add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.021, 0.026)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.65, 0.74)
	env.ambient_light_energy = 0.62
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var key := DirectionalLight3D.new()
	key.basis = Basis.looking_at(Vector3(0.42, -0.82, -0.4).normalized(), Vector3.UP)
	key.light_energy = 1.15
	key.shadow_enabled = true
	key.shadow_blur = 2.0
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key.directional_shadow_max_distance = 18.0
	_vp.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.basis = Basis.looking_at(Vector3(-0.3, -0.35, 0.9).normalized(), Vector3.UP)
	rim.light_color = Color(0.72, 0.8, 1.0)
	rim.light_energy = 0.45
	_vp.add_child(rim)
	# 地面
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(70.0, 70.0)
	fl.mesh = pm
	_floor_mat = ShaderMaterial.new()
	_floor_mat.shader = SH_FLOOR
	fl.material_override = _floor_mat
	fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vp.add_child(fl)
	_turn = Node3D.new()
	_vp.add_child(_turn)
	_lock_mat = ShaderMaterial.new()
	_lock_mat.shader = SH_LOCK
	_lock_mat.render_priority = 1
	_cam = Camera3D.new()
	_cam.fov = 34.0
	_cam.near = 0.1
	_cam.far = 80.0
	_vp.add_child(_cam)
	_place_cam(0.0)
	_cam.current = true
	_view = TextureRect.new()
	_view.texture = _vp.get_texture()
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view.stretch_mode = TextureRect.STRETCH_SCALE
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_view)


## 镜头：左前方 3/4 角度看车，轻轻呼吸
func _place_cam(t: float) -> void:
	var sw := Vector3(sin(t * 0.37) * 0.18, sin(t * 0.53) * 0.06, cos(t * 0.31) * 0.12)
	var look := Vector3(0.55, 0.5 * _fit, -0.4)
	var eye := look + (Vector3(-4.6, 1.75, 6.1) - Vector3(0.55, 0.5, -0.4)) * _fit + sw
	_cam.transform = Transform3D(Basis.looking_at(look - eye, Vector3.UP), eye)


## 后面一排立体大字：几份首尾相接，一直往左走
func _build_marquee() -> void:
	_marquee = Node3D.new()
	_marquee.position = Vector3(1.0, 0.0, -9.6)
	_marquee.rotation.y = 0.3
	_vp.add_child(_marquee)
	var tm := TextMesh.new()
	tm.text = MARQUEE
	tm.font = _ft
	tm.font_size = 64
	tm.pixel_size = 0.037
	tm.depth = 0.5
	tm.curve_step = 1.5 if not mobile else 3.0
	tm.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	tm.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	var mat := ShaderMaterial.new()
	mat.shader = SH_TEXT
	tm.material = mat
	var ab := tm.get_aabb()
	_mq_len = maxf(ab.size.x, 4.0)
	var n := int(ceil(56.0 / _mq_len)) + 1
	for i in n:
		var mi := MeshInstance3D.new()
		mi.mesh = tm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(-28.0 + _mq_len * float(i), -ab.position.y, 0.0)
		_marquee.add_child(mi)


func _make_car(id: String, shadow: bool) -> Node3D:
	if Cars.is_air(id):
		return Air.model(id, int(skins.get(id, 0)), shadow)     # 飞行器：一件机身，没有轮子
	var c: Node3D = Car.new()
	c.call("build", id, int(skins.get(id, 0)), shadow)
	return c


## 换涂装：车走 set_skin，飞行器改它材质（meta "mat"）的 hue
func _skin_node(c: Node, id: String, k: int) -> void:
	if c.has_method("set_skin"):
		c.call("set_skin", k)
	elif c.has_meta("mat"):
		(c.get_meta("mat") as ShaderMaterial).set_shader_parameter("hue", Cars.hue(id, k))


## 把车放上转台；anim = 换车动画（旧车往右滑走、新车从左滑进来）
func _show_car(id: String, anim: bool) -> void:
	if _car != null and is_instance_valid(_car):
		if anim:
			if _old != null and is_instance_valid(_old):
				# 连点时上一轮退场车型已无动画位，立即隐掉，避免排队删除前与本轮两车叠画。
				_old.hide()
				_old.queue_free()
			_old = _car
		else:
			_car.queue_free()
	_car = _make_car(id, true)
	_turn.add_child(_car)
	if _car.has_method("pose"):
		_car.call("pose", 0.0)
		_car.call("put", &"head", 1.0)
	var bb := _bounds(_car)
	_car_top = bb.end.y
	_set_lock(_car, not Cars.owned(id))
	_lock_mat.set_shader_parameter("cut", -10.0)
	_fit_to = clampf(bb.size.length() / FIT_REF, 0.62, 1.4)
	if OS.get_cmdline_user_args().has("--ph-log"):
		print("[ph-garage] %s 包围盒 %s 对角线 %.2f → 镜头 %.2f" % [id, bb.size, bb.size.length(), _fit_to])
	if not anim:
		_fit = _fit_to
	_swap_t = 0.0 if anim else 9.0
	_roll_t = 0.0 if anim else 1.0


## 给整辆车盖 / 揭剪影罩
func _set_lock(c: Node3D, on: bool) -> void:
	for mi: Node in c.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_overlay = _lock_mat if on else null


## 整辆车的包围盒（车自己的坐标）
static func _bounds(c: Node3D) -> AABB:
	var out := AABB()
	var first := true
	var inv := c.global_transform.affine_inverse()
	for mi: Node in c.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var bx := (inv * m.global_transform) * m.get_aabb()
		out = bx if first else out.merge(bx)
		first = false
	return out


## 列表卡片上的车图：每辆一个小视口，只渲一次
func _thumb(id: String) -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(320, 180)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_DISABLED if mobile else Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.72, 0.8)
	env.ambient_light_energy = 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.basis = Basis.looking_at(Vector3(0.4, -0.8, -0.45).normalized(), Vector3.UP)
	sun.light_energy = 1.1
	vp.add_child(sun)
	var c := _make_car(id, false)
	if c.has_method("pose"):
		c.call("pose", 0.0)
	vp.add_child(c)
	var b: Vector3 = (Cars.of(id)["box"] as Vector3)
	var cam := Camera3D.new()
	cam.fov = 30.0
	var d := maxf(b.y, b.x * 0.8) * 2.9 + 1.6
	var eye := Vector3(-0.62, 0.34, 0.72).normalized() * d
	var look := Vector3(0.0, b.z * 0.42, 0.0)
	cam.transform = Transform3D(Basis.looking_at(look - eye - Vector3(0, 0.0, 0), Vector3.UP), eye + Vector3(0, 0.15, 0))
	vp.add_child(cam)
	cam.current = true
	_thumbs[id] = vp


func _tick3d(dt: float) -> void:
	if _cam == null:
		return
	_fit = lerpf(_fit, _fit_to, 1.0 - exp(-3.5 * dt))
	_place_cam(_t + 3.0)
	if _marquee != null:
		_marquee.position.x -= dt * 1.15
		if _marquee.position.x < 1.0 - _mq_len:
			_marquee.position.x += _mq_len
	# 转台：没在拖就慢慢左右摆，松手后带一点惯性回来
	if _drag.get("what", "") != "spin":
		_spin += _spin_v * dt
		_spin_v *= exp(-3.0 * dt)
		_spin = lerpf(_spin, 0.0, 1.0 - exp(-0.35 * dt)) if absf(_spin_v) < 0.05 else _spin
	_turn.rotation.y = 0.42 + sin(_t * 0.42) * 0.22 + _spin
	# 换车：旧的往右加速滑走，新的从左边减速滑进来
	if _swap_t < 1.0:
		_swap_t += dt / 0.55
		var k := S.out_cubic(_swap_t)
		if _car != null:
			_car.position = Vector3(lerpf(-5.5, 0.0, k), 0.0, lerpf(1.2, 0.0, k))
		if _old != null and is_instance_valid(_old):
			var ko := S.in_cubic(minf(_swap_t * 1.5, 1.0))
			_old.position = Vector3(lerpf(0.0, 7.0, ko), 0.0, lerpf(0.0, -1.5, ko))
			if _swap_t * 1.5 >= 1.0:
				_old.queue_free()
				_old = null
		_floor_mat.set_shader_parameter("pulse", 1.0 - clampf(_swap_t, 0.0, 1.0))
	elif _car != null:
		_car.position = Vector3.ZERO
	if _unl_t >= 0.0:
		_tick_unlock(dt)
	if _car != null and _car.has_method("pose"):
		# 车轮跟着滑进来的速度转一点，停下就停
		var sp := (1.0 - clampf(_swap_t, 0.0, 1.0)) * 9.0 if _swap_t < 1.0 else 0.0
		_car.set("spin_f", float(_car.get("spin_f")) + sp * dt * 2.5)
		_car.set("spin_r", float(_car.get("spin_r")) + sp * dt * 2.5)
		_car.call("pose", dt)


# ====================================================================
# 2D
# ====================================================================

func _build_ui() -> void:
	_ui = Control.new()
	_ui.add_to_group(FONT_GROUP)
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS      # 货币图标缩得很小，不出锯齿
	_ui.mouse_filter = Control.MOUSE_FILTER_STOP
	_ui.draw.connect(_draw_ui)
	_ui.gui_input.connect(_on_input)
	add_child(_ui)
	_lock_ui = Control.new()
	_lock_ui.add_to_group(FONT_GROUP)
	_lock_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lock_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lock_ui.draw.connect(func() -> void: _draw_car_lock(_lock_ui))
	_ui.add_child(_lock_ui)
	_list = Control.new()
	_list.add_to_group(FONT_GROUP)
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_list.clip_contents = true
	_list.draw.connect(_draw_list)
	_ui.add_child(_list)
	_over = Control.new()
	_over.add_to_group(FONT_GROUP)
	_over.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.draw.connect(_draw_over)
	_ui.add_child(_over)


func _filter() -> void:
	_cards.clear()
	for id: String in ids:
		if kind_f == "" or str(Cars.of(id)["group"]) == kind_f:
			_cards.append(id)


func _process(dt: float) -> void:
	dt = minf(dt, 1.0 / 20.0)
	if not built:
		return
	_t += dt
	_tick3d(dt)
	_scroll = lerpf(_scroll, _scroll_to, 1.0 - exp(-14.0 * dt))
	_detail = move_toward(_detail, float(_detail_to), dt * 4.5)
	_drop = move_toward(_drop, float(_drop_to), dt * 6.0)
	_buy = move_toward(_buy, float(_buy_to), dt * 5.0)
	_msg_t = maxf(_msg_t - dt, 0.0)
	_roll_t = minf(_roll_t + dt / 0.4, 1.0)
	_repaint()


## PF-184：左右面板、车辆列表原来每帧重画，GTX 1050 Ti 那台机器上占掉这一页大半的脚本时间。现在用到的东西变了才重画。
## 加新画面时，用到的会变的量要写进下面对应的那一行
func _repaint() -> void:
	var cid := str(ids[sel])
	var own: Array = []
	for id: String in _cards:
		own.append(Cars.owned(id))
	var unl := [_unl_t, _unl_id] if _unl_t >= 0.0 else []
	var all := [_ui.size, _shown, _hover, _press, sel, cur_id, unl]
	if not Cars.owned(cid) or _unl_t >= 0.0 or not _seen.has(_lock_ui):
		_seen[_lock_ui] = 0
		_lock_ui.queue_redraw()
	elif int(_seen[_lock_ui]) == 0:      # 换到有的车：把锁擦掉
		_seen[_lock_ui] = 1
		_lock_ui.queue_redraw()
	var ui := _touch(_ui, [all, minf(_t, 1.0), _drop, _drop_to, kind_f, snappedf(_scroll, 0.01), _cards.size(), _roll_t, _detail, _detail_to, skins,
			Cars.owned(cid), Cars.why_not(cid), Profile.lingshi()])
	_touch(_list, [all, minf(_t, 0.6 + 0.06 * float(_cards.size())), snappedf(_scroll, 0.01), _list.size, _cards, own, _new, _thumbs.size()])
	# _draw_ui 会清空点击区，下拉和确认框的点击区是上层画的时候补进去的，所以跟着一起画
	if ui:
		_seen.erase(_over)
	_touch(_over, [all, _drop, _drop_to, kind_f, _buy, _buy_to, _wait.size(), _msg, minf(_msg_t, 0.34), Cars.why_not(cid), Profile.lingshi()])


func _touch(c: Control, now: Array) -> bool:
	var h := hash(now)
	if _seen.has(c) and int(_seen[c]) == h:
		return false
	_seen[c] = h
	c.queue_redraw()
	return true


func _layout(vs: Vector2) -> Dictionary:
	u = clampf(minf(vs.y / 900.0, vs.x / 1500.0), 0.55, 1.4)
	var m := 40.0 * u
	var y0 := 96.0 * u
	var pw := 300.0 * u
	var L := Rect2(Vector2(m, y0), Vector2(pw, vs.y - y0 - 30.0 * u))
	var R := Rect2(Vector2(vs.x - m - pw, y0), Vector2(pw, vs.y - y0 - 30.0 * u))
	return {"L": L, "R": R, "m": m}


## 三边滑进来的进度
func _in(delay: float, dur := 0.42) -> float:
	return S.out_cubic(S.seg(_t, delay, dur)) if _shown else 0.0


func _draw_ui() -> void:
	_hits.clear()
	var ci := _ui
	var vs := _ui.size
	var lay := _layout(vs)
	var L: Rect2 = lay["L"]
	var R: Rect2 = lay["R"]
	var m: float = lay["m"]
	var d := _cur()
	# 上下压暗，托住两边的面板
	var ga := _in(0.0, 0.3)
	ci.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(vs.x, 0), Vector2(vs.x, vs.y * 0.18), Vector2(0, vs.y * 0.18)]),
		PackedColorArray([Color(0, 0, 0, 0.5 * ga), Color(0, 0, 0, 0.5 * ga), Color(0, 0, 0, 0), Color(0, 0, 0, 0)]))
	ci.draw_polygon(PackedVector2Array([Vector2(0, vs.y * 0.78), Vector2(vs.x, vs.y * 0.78), Vector2(vs.x, vs.y), Vector2(0, vs.y)]),
		PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0.55 * ga), Color(0, 0, 0, 0.55 * ga)]))
	# 左上：标题
	var ta := _in(0.05)
	var tx := m + (1.0 - ta) * -30.0 * u
	S.fill(ci, Rect2(Vector2(tx, 34.0 * u), Vector2(5.0 * u, 30.0 * u)), 2.0, Color(S.PINK, ta))
	var tw := VK.text(ci, _ft, "车库", tx + 16.0 * u, 50.0 * u, int(36.0 * u), Color(1, 1, 1, ta), 0)
	VK.text(ci, _ft, "GARAGE", tx + 26.0 * u + tw, 56.0 * u, int(15.0 * u), Color(1, 1, 1, 0.42 * ta), 0)
	# 右上：×
	var xc := Vector2(vs.x - m - 24.0 * u, 50.0 * u)
	var xa := _in(0.15, 0.3)
	S.dot(ci, xc, 24.0 * u * (1.08 if _hover == "x" else 1.0), Color(0.1, 0.105, 0.12, 0.85 * xa))
	S.ring(ci, xc, 24.0 * u, 1.4, Color(1, 1, 1, 0.2 * xa))
	S.icon(ci, "close", xc, 22.0 * u, Color(1, 1, 1, xa))
	_hits["x"] = Rect2(xc - Vector2(30, 30) * u, Vector2(60, 60) * u)
	# 余额：× 左边一颗深色胶囊
	var ms := VK.fmt_int(Profile.lingshi())
	var mw := VK.text_w(_ft, ms, int(24.0 * u)) + 66.0 * u
	var mr := Rect2(Vector2(xc.x - 40.0 * u - mw, xc.y - 22.0 * u), Vector2(mw, 44.0 * u))
	S.fill(ci, mr, 22.0 * u, Color(0.1, 0.105, 0.12, 0.85 * xa))
	_credit(ci, Vector2(mr.position.x + 25.0 * u, xc.y), 30.0 * u, xa)
	VK.text(ci, _ft, ms, mr.end.x - 18.0 * u, xc.y, int(24.0 * u), Color(1, 1, 1, xa), 2)
	# ---- 左：车辆 ----
	var la := _in(0.0)
	var lx := (1.0 - la) * -(L.end.x + 20.0)
	var LL := Rect2(L.position + Vector2(lx, 0), L.size)
	_head(ci, Rect2(LL.position, Vector2(LL.size.x, 42.0 * u)), "车辆", la)
	# 类型下拉
	var dr := Rect2(Vector2(LL.end.x - 120.0 * u, LL.position.y + 7.0 * u), Vector2(110.0 * u, 28.0 * u))
	S.fill(ci, dr, 14.0 * u, Color(1, 1, 1, (0.16 if _hover == "drop" or _drop_to == 1 else 0.09) * la))
	var dtxt := "全部类型" if kind_f == "" else kind_f
	VK.text(ci, _fb, dtxt, dr.position.x + 12.0 * u, dr.get_center().y, int(15.0 * u), Color(1, 1, 1, 0.9 * la), 0)
	var ac := Vector2(dr.end.x - 15.0 * u, dr.get_center().y)
	var fl := 1.0 - 2.0 * _drop
	S.poly(ci, PackedVector2Array([ac + Vector2(-5, -2.5 * fl) * u, ac + Vector2(5, -2.5 * fl) * u, ac + Vector2(0, 3.5 * fl) * u]), Color(1, 1, 1, 0.85 * la))
	_hits["drop"] = dr
	_list.position = LL.position + Vector2(0, 52.0 * u)
	_list.size = Vector2(LL.size.x, LL.size.y - 52.0 * u)
	_hits["list"] = Rect2(_list.position, _list.size)
	# 滚动条
	var total := float(_cards.size()) * (CARD_H + CARD_GAP) * u
	if total > _list.size.y + 1.0:
		var tr := Rect2(Vector2(LL.end.x - 4.0 * u, _list.position.y), Vector2(3.0 * u, _list.size.y))
		S.fill(ci, tr, 1.5 * u, Color(1, 1, 1, 0.1 * la))
		var hk := _list.size.y / total
		var off := _scroll / maxf(total - _list.size.y, 1.0)
		S.fill(ci, Rect2(tr.position + Vector2(0, (tr.size.y * (1.0 - hk)) * off), Vector2(tr.size.x, tr.size.y * hk)), 1.5 * u, Color(1, 1, 1, 0.55 * la))
	# ---- 右：性能 / 涂装 / 车牌 ----
	var ra := _in(0.06)
	var RR := Rect2(R.position + Vector2((1.0 - ra) * (vs.x - R.position.x + 20.0), 0), R.size)
	var y := RR.position.y
	_head(ci, Rect2(Vector2(RR.position.x, y), Vector2(RR.size.x, 42.0 * u)), "性能", ra, true)
	y += 48.0 * u
	var rk := S.out_cubic(_roll_t)
	var top := lerpf(float(_roll_from.get("top", d["top"])), float(d["top"]), rk)
	var acc := lerpf(float(_roll_from.get("acc", d["acc"])), float(d["acc"]), rk)
	var rows: Array = [["品质", str(d["q_name"])], ["最大车速", "%d km/h" % int(roundf(top))], ["百公里加速", "%.2f 秒" % acc], ["车辆类型", str(d["kind"])]]
	if bool(d["air"]):
		rows = [["品质", str(d["q_name"])], ["极速", "%d km/h" % int(roundf(top))], ["飞行器类型", str(d["kind"])], ["升限", "%d 米" % int(d["ceil"])]]
	for r: Array in rows:
		var rr := Rect2(Vector2(RR.position.x, y), Vector2(RR.size.x, 40.0 * u))
		S.fill(ci, rr, 4.0 * u, Color(0.07, 0.075, 0.09, 0.82 * ra))
		VK.text(ci, _fb, str(r[0]), rr.position.x + 14.0 * u, rr.get_center().y, int(17.0 * u), Color(1, 1, 1, 0.82 * ra), 0)
		if str(r[0]) == "品质":
			_q_chip(ci, Vector2(rr.end.x - 14.0 * u, rr.get_center().y), d, 15.0 * u, ra, 2)
		else:
			VK.text(ci, _ft, str(r[1]), rr.end.x - 14.0 * u, rr.get_center().y, int(20.0 * u), Color(1, 1, 1, ra), 2)
		y += 44.0 * u
	# 详情钮 + 展开的五项能力
	var dbg := Rect2(Vector2(RR.position.x, y - 2.0 * u), Vector2(RR.size.x, 50.0 * u + 150.0 * u * S.io(_detail)))
	S.fill(ci, dbg, 4.0 * u, Color(0.07, 0.075, 0.09, 0.82 * ra))
	var db := Rect2(Vector2(RR.get_center().x - 85.0 * u, y + 7.0 * u), Vector2(170.0 * u, 32.0 * u))
	S.fill(ci, db, 16.0 * u, Color(1, 1, 1, (1.0 if _hover == "detail" else 0.92) * ra), Color(0.86, 0.87, 0.9, ra))
	VK.text(ci, _ft, "收起" if _detail_to == 1 else "详情", db.get_center().x, db.get_center().y, int(18.0 * u), Color(S.INK, ra), 1)
	_hits["detail"] = db
	y += 50.0 * u
	if _detail > 0.01:
		var dk := S.io(_detail)
		var sh: Array = d["show"]
		var nms := ["极速", "加速", "操控", "升限", "续航"] if bool(d["air"]) else ["极速", "加速", "操控", "漂移", "越野"]
		for i in 5:
			var ia := clampf(dk * 5.0 - float(i) * 0.6, 0.0, 1.0) * ra
			var yy := y + 14.0 * u + 28.0 * u * float(i)
			VK.text(ci, _fb, str(nms[i]), RR.position.x + 14.0 * u, yy, int(15.0 * u), Color(1, 1, 1, 0.75 * ia), 0)
			var bx := RR.position.x + 64.0 * u
			var bw := (RR.size.x - 64.0 * u - 16.0 * u) / 10.0
			for q in 10:
				var on := q < int(sh[i])
				S.fill(ci, Rect2(Vector2(bx + bw * float(q), yy - 5.0 * u), Vector2(bw - 3.0 * u, 10.0 * u)), 2.0 * u, Color(S.LIME, ia) if on else Color(1, 1, 1, 0.12 * ia))
		y += 150.0 * u * dk
	y += 12.0 * u
	# 涂装
	_head(ci, Rect2(Vector2(RR.position.x, y), Vector2(RR.size.x, 38.0 * u)), "涂装", ra)
	y += 46.0 * u
	var n := int(d["skins"])
	var sw := (RR.size.x - 10.0 * u * float(n - 1)) / float(n)
	var cid := str(d["id"])
	for k in n:
		var r := Rect2(Vector2(RR.position.x + (sw + 10.0 * u) * float(k), y), Vector2(sw, 56.0 * u))
		var on := int(skins.get(cid, 0)) == k
		S.fill(ci, r, 8.0 * u, Color(0.92, 0.93, 0.95, ra) if on else Color(0.12, 0.125, 0.14, 0.9 * ra))
		var col := Cars.swatch(cid, k)
		S.fill(ci, r.grow(-9.0 * u), 6.0 * u, Color(col.lightened(0.15), ra), Color(col.darkened(0.25), ra))
		if on:
			S.edge(ci, r, 8.0 * u, Color(S.PINK, ra), 3.0 * u)
		elif _hover == "skin%d" % k:
			S.edge(ci, r, 8.0 * u, Color(1, 1, 1, 0.5 * ra), 1.5)
		_hits["skin%d" % k] = r
	y += 68.0 * u
	# 车牌号
	if y + 120.0 * u < RR.end.y:
		_head(ci, Rect2(Vector2(RR.position.x, y), Vector2(RR.size.x, 38.0 * u)), "车牌号", ra)
		y += 46.0 * u
		var pr := Rect2(Vector2(RR.position.x + 30.0 * u, y), Vector2(RR.size.x - 60.0 * u, 70.0 * u))
		S.fill(ci, pr.grow(3.0 * u), 9.0 * u, Color(0.6, 0.62, 0.66, ra))
		S.fill(ci, pr, 7.0 * u, Color(0.97, 0.97, 0.98, ra), Color(0.86, 0.87, 0.9, ra))
		S.edge(ci, pr.grow(-4.0 * u), 5.0 * u, Color(S.INK, 0.8 * ra), 1.5)
		VK.text(ci, _fb, "超能学院 · 涩谷", pr.position.x + 12.0 * u, pr.position.y + 14.0 * u, int(11.0 * u), Color(S.INK, 0.55 * ra), 0)
		VK.text(ci, _ft, _plate(), pr.get_center().x, pr.position.y + 44.0 * u, int(34.0 * u), Color(S.INK, ra), 1)
	# ---- 底部：拥有 / 价格 + 返回 / 使用 ----
	var ba := _in(0.12)
	var cx := (L.end.x + R.position.x) * 0.5
	var by := vs.y - 70.0 * u + (1.0 - ba) * 120.0 * u
	var own := _shown_owned(cid)
	var st_y := by - 50.0 * u
	# 解锁动画里「购买 → 召唤」那一下弹
	var pop := 0.0
	if _unl_t >= 0.0 and cid == _unl_id:
		pop = sin(S.seg(_unl_t, 1.2, 0.32) * PI)
	st_y -= pop * 6.0 * u
	if own:
		var s1 := "当前座驾" if cid == cur_id else "已拥有"
		var sw1 := VK.text_w(_fb, s1, int(18.0 * u))
		_plate_bg(ci, cx - 8.0 * u, st_y, sw1 + 56.0 * u, ba)
		S.dot(ci, Vector2(cx - sw1 * 0.5 - 16.0 * u, st_y), 10.0 * u, Color(S.LIME, ba))
		S.icon(ci, "check", Vector2(cx - sw1 * 0.5 - 16.0 * u, st_y), 13.0 * u, Color(S.INK, ba))
		VK.text(ci, _fb, s1, cx - sw1 * 0.5, st_y, int(18.0 * u), Color(1, 1, 1, 0.92 * ba), 0, 4, Color(0, 0, 0, 0.5 * ba))
	else:
		# 没拥有：锁 + 「未拥有」 + 价格，买不起时后面红字写还差多少
		var ps := VK.fmt_int(int(d["price"]))
		var s0 := "未拥有"
		var fs0 := int(17.0 * u)
		var w0 := VK.text_w(_fb, s0, fs0)
		var pw2 := VK.text_w(_ft, ps, int(26.0 * u))
		var lack := Cars.why_not(cid) if Cars.short(cid) > 0 else ""
		var w3 := VK.text_w(_fb, lack, fs0) + 20.0 * u if lack != "" else 0.0
		var x0 := cx - (20.0 * u + w0 + 30.0 * u + 28.0 * u + pw2 + w3) * 0.5
		_plate_bg(ci, cx, st_y, (cx - x0) * 2.0 + 36.0 * u, ba)
		S.icon(ci, "lock", Vector2(x0 + 8.0 * u, st_y), 17.0 * u, Color(1, 1, 1, 0.7 * ba))
		VK.text(ci, _fb, s0, x0 + 20.0 * u, st_y, fs0, Color(1, 1, 1, 0.7 * ba), 0, 4, Color(0, 0, 0, 0.5 * ba))
		var px := x0 + 20.0 * u + w0 + 30.0 * u
		_credit(ci, Vector2(px + 11.0 * u, st_y), 27.0 * u, ba)
		VK.text(ci, _ft, ps, px + 28.0 * u, st_y, int(26.0 * u), Color(RED if lack != "" else Color.WHITE, ba), 0, 4, Color(0, 0, 0, 0.5 * ba))
		VK.text(ci, _fb, lack, px + 48.0 * u + pw2, st_y, fs0, Color(RED, ba), 0, 4, Color(0, 0, 0, 0.5 * ba))
	# 联机：买之前就写明白现在开不了
	if not drive:
		var nfs := int(17.0 * u)
		var nw := VK.text_w(_fb, NO_DRIVE, nfs) + 40.0 * u
		_plate_bg(ci, cx, by - 94.0 * u, nw, ba)
		VK.text(ci, _fb, NO_DRIVE, cx, by - 94.0 * u, nfs, Color(1, 1, 1, 0.92 * ba), 1)
	var b1 := Rect2(Vector2(cx - 206.0 * u, by - 24.0 * u), Vector2(190.0 * u, 50.0 * u))
	var b2 := Rect2(Vector2(cx + 16.0 * u, by - 24.0 * u), Vector2(190.0 * u, 50.0 * u))
	_pill(ci, b1, "返回", "back", ba, false)
	if own and not drive:
		_pill(ci, b2.grow(pop * 6.0 * u), "暂不能召唤", "use", ba * 0.55, false)
	else:
		_pill(ci, b2.grow(pop * 6.0 * u), "召唤" if own else "购买", "use", ba, true)
	# 左下：拖动旋转
	var ha := _in(0.3) * 0.7
	S.icon(ci, "rotate", Vector2(L.end.x + 34.0 * u, vs.y - 64.0 * u), 26.0 * u, Color(1, 1, 1, ha))
	VK.text(ci, _fb, "拖动旋转", L.end.x + 54.0 * u, vs.y - 64.0 * u, int(15.0 * u), Color(1, 1, 1, ha), 0)


## 最上层：下拉 → 解锁横幅 → 购买确认框 → 提示
func _draw_over() -> void:
	_draw_drop()
	_draw_banner()
	_draw_buy()
	if _msg_t > 0.0:
		var ci := _over
		var vs := _over.size
		var na := clampf(_msg_t * 3.0, 0.0, 1.0)
		var fs := int(17.0 * u)
		var tw := VK.text_w(_fb, _msg, fs) + 40.0 * u
		var nr := Rect2(Vector2((vs.x - tw) * 0.5, vs.y - 236.0 * u), Vector2(tw, 40.0 * u))
		S.fill(ci, nr, 20.0 * u, Color(0.05, 0.05, 0.06, 0.9 * na))
		VK.text(ci, _fb, _msg, nr.get_center().x, nr.get_center().y, fs, Color(1, 1, 1, na), 1)


## 类型下拉列表：单独一个最上层的控件画（要压过车辆列表）
func _draw_drop() -> void:
	if _drop <= 0.01 or not _hits.has("drop"):
		return
	var ci := _over
	var dr: Rect2 = _hits["drop"]
	var dk := S.out_cubic(_drop)
	var opts: Array = [""] + Cars.kinds()
	var oh := 36.0 * u
	var pr := Rect2(Vector2(dr.position.x - 40.0 * u, dr.end.y + 6.0 * u), Vector2(dr.size.x + 40.0 * u, oh * float(opts.size()) * dk + 8.0 * u))
	S.fill(ci, Rect2(pr.position + Vector2(0, 6), pr.size), 10.0 * u, Color(0, 0, 0, 0.35 * dk))
	S.fill(ci, pr, 10.0 * u, Color(0.13, 0.135, 0.155, 0.98 * dk))
	S.edge(ci, pr, 10.0 * u, Color(1, 1, 1, 0.1 * dk), 1.2)
	for i in opts.size():
		var oy := pr.position.y + 4.0 * u + oh * float(i) * dk
		var orr := Rect2(Vector2(pr.position.x + 4.0 * u, oy), Vector2(pr.size.x - 8.0 * u, oh - 2.0 * u))
		var key := "opt%d" % i
		var on := str(opts[i]) == kind_f
		if on or _hover == key:
			S.fill(ci, orr, 7.0 * u, Color(1, 1, 1, (0.12 if on else 0.07) * dk))
		if on:
			S.fill(ci, Rect2(orr.position + Vector2(0, orr.size.y * 0.25), Vector2(3.0 * u, orr.size.y * 0.5)), 1.5, Color(S.PINK, dk))
		VK.text(ci, _fb, "全部类型" if str(opts[i]) == "" else str(opts[i]), orr.position.x + 14.0 * u, orr.get_center().y, int(15.0 * u), Color(1, 1, 1, 0.92 * dk), 0)
		_hits[key] = orr


## 界面上当成「有了」：解锁动画放到「购买 → 召唤」那一下（1.2 秒）之前还算没有
func _shown_owned(id: String) -> bool:
	if _unl_t >= 0.0 and id == _unl_id and _unl_t < 1.2:
		return false
	return Cars.owned(id)


## 车上某个高度在界面上的位置
func _car_screen(h: float) -> Vector2:
	if _cam == null or _car == null or _vp == null:
		return Vector2(-9999, -9999)
	var p := _cam.unproject_position(_car.global_position + Vector3(0.0, h, 0.0))
	return p * (_ui.size / Vector2(_vp.size))


## 车顶上那把锁：锁着时轻轻浮；解锁时抖 → 锁梁弹开 → 碎开 + 两圈光环
func _draw_car_lock(ci: CanvasItem) -> void:
	var id := str(ids[sel])
	var anim := _unl_t >= 0.0 and id == _unl_id
	if Cars.owned(id) and not anim:
		return
	var a := _in(0.25, 0.4) * S.seg(_swap_t, 0.45, 0.4)
	if a <= 0.0:
		return
	var c := _car_screen(_car_top + 0.5)
	var s := 30.0 * u
	if not anim:
		c.y += sin(_t * 2.2) * 4.0 * u
		_lock_glyph(ci, c, s, a, 0.0)
		VK.text(ci, _fb, "未解锁", c.x, c.y + s * 1.75, int(15.0 * u), Color(1, 1, 1, 0.8 * a), 1, 4, Color(0, 0, 0, 0.6 * a))
		return
	var t := _unl_t
	if t < 0.42:
		var sh := S.seg(t, 0.06, 0.3)
		c.x += sin(t * 70.0) * 3.5 * u * sh
		var sc := 1.0 + 0.16 * S.seg(t, 0.26, 0.16)
		_lock_glyph(ci, c, s * sc, a, 6.0 * S.out_back(S.seg(t, 0.26, 0.14), 2.5))
		return
	# 碎开：两圈光环往外扩、一圈细丝往外甩、锁梁往左上飞
	var k := S.out_cubic(S.seg(t, 0.42, 0.55))
	var k2 := S.out_cubic(S.seg(t, 0.52, 0.6))
	if k < 1.0:
		S.ring(ci, c, lerpf(s * 0.8, s * 4.2, k), maxf(4.0 * u * (1.0 - k), 0.5), Color(1, 1, 1, 0.85 * (1.0 - k) * a))
	if k2 < 1.0:
		S.ring(ci, c, lerpf(s * 0.6, s * 3.0, k2), maxf(3.0 * u * (1.0 - k2), 0.5), Color(S.LIME, 0.9 * (1.0 - k2) * a))
	var fk := S.out_cubic(S.seg(t, 0.42, 0.7))
	var fa := (1.0 - S.seg(t, 0.62, 0.45)) * a
	if fa > 0.0:
		for sd: Array in _shards:
			var dir := Vector2.from_angle(float(sd[0]))
			var p0 := c + dir * (s * 0.6 + float(sd[1]) * u * fk)
			var ln := float(sd[2]) * u * (1.0 - fk * 0.6)
			ci.draw_line(p0, p0 - dir * ln, Color(sd[4] as Color, fa), float(sd[3]) * u, true)
		var sp := c + Vector2(-30.0, -70.0) * u * fk
		var u2 := s / 24.0
		S.ring(ci, sp + Vector2(0, -3.0) * u2, 5.0 * u2, 2.4 * u2, Color(1, 1, 1, fa), PI - fk * 1.2, TAU - fk * 1.2)
	if t < 0.62:
		S.dot(ci, c, s * 0.9 * (1.0 - S.seg(t, 0.42, 0.2)), Color(1, 1, 1, 0.5 * a))


## 锁：深色圆底 + 白锁（lift = 锁梁抬起多少，单位同 S.icon 的 24 格）
func _lock_glyph(ci: CanvasItem, c: Vector2, s: float, a: float, lift: float) -> void:
	var u2 := s / 24.0
	S.dot(ci, c + Vector2(0, 3.0 * u), s * 1.05, Color(0, 0, 0, 0.3 * a))
	S.dot(ci, c, s, Color(0.05, 0.055, 0.075, 0.82 * a))
	S.ring(ci, c, s, 1.6, Color(1, 1, 1, 0.3 * a))
	S.ring(ci, c, s * 0.84, 1.0, Color(S.LIME, 0.35 * a), _t * 1.5, _t * 1.5 + PI * 0.6)
	var o := c + Vector2(0, 1.5) * u2
	var col := Color(1, 1, 1, a)
	S.ring(ci, o + Vector2(0, -3.0 - lift) * u2, 5.0 * u2, 2.4 * u2, col, PI, TAU)
	ci.draw_line(o + Vector2(-5.0, -3.0 - lift) * u2, o + Vector2(-5.0, 1.0 - lift) * u2, col, 2.4 * u2, true)
	ci.draw_line(o + Vector2(5.0, -3.0 - lift) * u2, o + Vector2(5.0, 1.0) * u2, col, 2.4 * u2, true)
	S.fill(ci, Rect2(o + Vector2(-8.0, 0.0) * u2, Vector2(16.0, 11.0) * u2), 2.0 * u2, col)
	S.dot(ci, o + Vector2(0, 4.6) * u2, 1.7 * u2, Color(0.05, 0.055, 0.075, a))


## 解锁成功横幅（中间偏上，从左滑进、停一下、往右滑走）
func _draw_banner() -> void:
	if _unl_t < 0.9:
		return
	var ci := _over
	var vs := _over.size
	var lay := _layout(vs)
	var t := _unl_t
	var ki := S.out_cubic(S.seg(t, 0.9, 0.38))
	var ko := S.in_cubic(S.seg(t, UNL_T - 0.38, 0.38))
	var a := ki * (1.0 - ko)
	if a <= 0.0:
		return
	var cx := ((lay["L"] as Rect2).end.x + (lay["R"] as Rect2).position.x) * 0.5
	var bw := 520.0 * u
	var bh := 92.0 * u
	var y := 132.0 * u
	var x := cx - bw * 0.5 + (1.0 - ki) * -90.0 * u + ko * 90.0 * u
	var sl := bh * 0.28
	# 底条（斜切平行四边形）+ 左边黄绿一块
	S.poly(ci, PackedVector2Array([Vector2(x + sl, y), Vector2(x + bw + sl, y), Vector2(x + bw - sl, y + bh), Vector2(x - sl, y + bh)]), Color(0.04, 0.045, 0.06, 0.88 * a))
	S.poly(ci, PackedVector2Array([Vector2(x + sl - 4.0 * u, y), Vector2(x + sl + 14.0 * u, y), Vector2(x - sl + 14.0 * u, y + bh), Vector2(x - sl - 4.0 * u, y + bh)]), Color(S.LIME, a))
	# 下沿一根黄绿细线往右长
	var lk := S.out_cubic(S.seg(t, 1.0, 0.5))
	ci.draw_line(Vector2(x + 20.0 * u - sl, y + bh + 6.0 * u), Vector2(x + 20.0 * u - sl + (bw - 20.0 * u) * lk, y + bh + 6.0 * u), Color(S.LIME, 0.8 * a), 2.0 * u)
	# 一道斜光扫过（只在横幅里）
	var sk := S.seg(t, 1.05, 0.45)
	if sk > 0.0 and sk < 1.0:
		var sx := x + lerpf(0.0, bw, S.io(sk))
		S.poly(ci, PackedVector2Array([Vector2(sx + sl, y), Vector2(sx + sl + 36.0 * u, y), Vector2(sx - sl + 36.0 * u, y + bh), Vector2(sx - sl, y + bh)]), Color(1, 1, 1, 0.18 * sin(sk * PI) * a))
	var d := Cars.of(_unl_id)
	var tx := x + 44.0 * u
	var tw := VK.text(ci, _ft, "解锁成功", tx, y + bh * 0.4, int(40.0 * u), Color(1, 1, 1, a), 0)
	var nk := S.out_back(S.seg(t, 1.15, 0.3), 2.4)
	if nk > 0.0:
		var nr := Rect2(Vector2(tx + tw + 12.0 * u, y + bh * 0.4 - 12.0 * u), Vector2(50.0 * u, 24.0 * u))
		var nc := nr.get_center()
		nr = Rect2(nc - nr.size * 0.5 * nk, nr.size * nk)
		S.fill(ci, nr, 5.0 * u, Color(S.PINK, a))
		VK.text(ci, _ft, "NEW", nc.x, nc.y, maxi(int(17.0 * u * nk), 1), Color(1, 1, 1, a), 1)
	VK.text(ci, _fb, "%s · %s 已入库%s" % [str(d["name"]), str(d["kind"]), "" if not drive else "，可以召唤了"], tx, y + bh * 0.76, int(16.0 * u), Color(1, 1, 1, 0.72 * a), 0)


## 购买确认框（压暗整屏，框从下面弹上来）
func _draw_buy() -> void:
	if _buy <= 0.01:
		return
	var ci := _over
	var vs := _over.size
	var a := S.out_cubic(_buy)
	var k := S.out_back(_buy, 1.6) if _buy_to == 1 else S.out_cubic(_buy)
	ci.draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, 0.55 * a))
	var id := str(ids[sel])
	var d := Cars.of(id)
	var pw := 520.0 * u
	var ph := (330.0 if drive else 370.0) * u
	var pr := Rect2(Vector2((vs.x - pw) * 0.5, (vs.y - ph) * 0.5 + (1.0 - k) * 60.0 * u), Vector2(pw, ph))
	S.fill(ci, Rect2(pr.position + Vector2(0, 8.0 * u), pr.size), 14.0 * u, Color(0, 0, 0, 0.4 * a))
	S.fill(ci, pr, 14.0 * u, Color(0.14, 0.145, 0.165, 0.98 * a), Color(0.09, 0.095, 0.11, 0.98 * a))
	S.edge(ci, pr, 14.0 * u, Color(1, 1, 1, 0.12 * a), 1.2)
	var x := pr.position.x + 28.0 * u
	S.fill(ci, Rect2(Vector2(x, pr.position.y + 24.0 * u), Vector2(4.0 * u, 22.0 * u)), 2.0, Color(S.PINK, a))
	VK.text(ci, _fb, "购买车辆", x + 14.0 * u, pr.position.y + 35.0 * u, int(19.0 * u), Color(1, 1, 1, 0.9 * a), 0)
	# 车图（右上）
	var vp: Variant = _thumbs.get(id)
	if vp is SubViewport:
		var tr := Rect2(Vector2(pr.end.x - 250.0 * u, pr.position.y + 40.0 * u), Vector2(240.0 * u, 135.0 * u))
		ci.draw_texture_rect((vp as SubViewport).get_texture(), tr, false, Color(1, 1, 1, a))
	VK.text(ci, _ft, str(d["name"]), x, pr.position.y + 98.0 * u, int(44.0 * u), Color(1, 1, 1, a), 0)
	var tg := str(d["tag"])
	var tgw := VK.text_w(_fb, tg, int(13.0 * u)) + 14.0 * u
	var tgr := Rect2(Vector2(x, pr.position.y + 130.0 * u), Vector2(tgw, 20.0 * u))
	S.fill(ci, tgr, 4.0 * u, Color(S.LIME, a))
	VK.text(ci, _fb, tg, tgr.get_center().x, tgr.get_center().y, int(13.0 * u), Color(S.INK, a), 1)
	var qx := _q_chip(ci, Vector2(tgr.end.x + 8.0 * u, tgr.get_center().y), d, 13.0 * u, a, 0)
	VK.text(ci, _fb, str(d["kind"]), qx + 10.0 * u, tgr.get_center().y, int(15.0 * u), Color(1, 1, 1, 0.6 * a), 0)
	# 价格
	var yy := pr.position.y + 196.0 * u
	S.fill(ci, Rect2(Vector2(x, yy - 22.0 * u), Vector2(pw - 56.0 * u, 44.0 * u)), 8.0 * u, Color(1, 1, 1, 0.05 * a))
	VK.text(ci, _fb, "价格", x + 14.0 * u, yy, int(16.0 * u), Color(1, 1, 1, 0.6 * a), 0)
	var ps := VK.fmt_int(int(d["price"]))
	var pw2 := VK.text_w(_ft, ps, int(28.0 * u))
	VK.text(ci, _ft, ps, pr.end.x - 42.0 * u, yy, int(28.0 * u), Color(1, 1, 1, a), 2)
	_credit(ci, Vector2(pr.end.x - 42.0 * u - pw2 - 18.0 * u, yy), 30.0 * u, a)
	# 余额；买不了的原因写红字
	var waiting := not _wait.is_empty()
	var why := "" if waiting else Cars.why_not(id)
	var have := "持有 %s 信用点" % VK.fmt_int(Profile.lingshi())
	VK.text(ci, _fb, have, x + 14.0 * u, yy + 36.0 * u, int(14.0 * u), Color(1, 1, 1, 0.55 * a), 0)
	if why != "":
		VK.text(ci, _fb, why, pr.end.x - 42.0 * u, yy + 36.0 * u, int(15.0 * u), Color(RED, a), 2)
	if not drive:
		VK.text(ci, _fb, NO_DRIVE + "，买下后先收在车库里", x + 14.0 * u, yy + 66.0 * u, int(16.0 * u), Color(1, 1, 1, 0.9 * a), 0)
	var b1 := Rect2(Vector2(pr.get_center().x - 196.0 * u, pr.end.y - 70.0 * u), Vector2(180.0 * u, 48.0 * u))
	var b2 := Rect2(Vector2(pr.get_center().x + 16.0 * u, pr.end.y - 70.0 * u), Vector2(180.0 * u, 48.0 * u))
	_pill(ci, b1, "取消", "buy_no", a * (0.45 if waiting else 1.0), false)
	_pill(ci, b2, "购买中" if waiting else "确认购买", "buy_ok", a * (1.0 if why == "" and not waiting else 0.45), true)


## 一行字的深色胶囊底：展台地面很亮，直接压字看不清
func _plate_bg(ci: CanvasItem, cx: float, cy: float, w: float, a: float) -> void:
	S.fill(ci, Rect2(Vector2(cx - w * 0.5, cy - 18.0 * u), Vector2(w, 36.0 * u)), 18.0 * u, Color(0.05, 0.05, 0.06, 0.72 * a))


## 信用点图标：c = 中心，s = 边长
func _credit(ci: CanvasItem, c: Vector2, s: float, a: float) -> void:
	ci.draw_texture_rect(_coin, Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)), false, Color(1, 1, 1, a))


## 品质小签（史诗紫 / 传说橙 / 神话红 / 至臻白金）。align 0 = 从 p 往右画，2 = 往左；返回另一头的 x
func _q_chip(ci: CanvasItem, p: Vector2, d: Dictionary, fs: float, a: float, align: int) -> float:
	var s := str(d.get("q_name", ""))
	if s == "":
		return p.x
	var col: Color = d.get("q_col", Color.WHITE)
	var w := VK.text_w(_fb, s, int(fs)) + fs * 0.9
	var h := fs * 1.5
	var x := p.x - w if align == 2 else p.x
	var r := Rect2(Vector2(x, p.y - h * 0.5), Vector2(w, h))
	S.fill(ci, r, 3.0 * u, Color(col, a), Color(col.darkened(0.18), a))
	VK.text(ci, _fb, s, r.get_center().x, r.get_center().y, int(fs), Color(S.INK if col.get_luminance() > 0.6 else Color.WHITE, a), 1)
	return r.position.x if align == 2 else r.end.x


## 深色页签：左边粉色竖条、右边三颗小点（参考图页签右上角那几颗）
func _head(ci: CanvasItem, r: Rect2, s: String, a: float, dots := false) -> void:
	S.fill(ci, r, 5.0 * u, Color(0.09, 0.095, 0.11, 0.9 * a), Color(0.06, 0.065, 0.075, 0.9 * a))
	S.fill(ci, Rect2(r.position + Vector2(0, 7.0 * u), Vector2(4.0 * u, r.size.y - 14.0 * u)), 2.0, Color(S.PINK, a))
	VK.text(ci, _fb, s, r.position.x + 16.0 * u, r.get_center().y, int(19.0 * u), Color(1, 1, 1, a), 0)
	if dots:
		for i in 3:
			S.dot(ci, Vector2(r.end.x - 14.0 * u - 7.0 * u * float(i), r.position.y + 8.0 * u), 2.0 * u, Color([S.LIME, S.PINK, Color("38c6ff")][i], 0.9 * a))
	ci.draw_line(Vector2(r.position.x + 70.0 * u, r.end.y - 1.0), Vector2(r.end.x - 8.0 * u, r.end.y - 1.0), Color(1, 1, 1, 0.06 * a), 1.0)


## 白色胶囊钮（主钮 = 黄绿）
func _pill(ci: CanvasItem, r: Rect2, s: String, key: String, a: float, main: bool) -> void:
	var hv := _hover == key
	var pr := _press == key
	var rr := r.grow(-2.0 * u) if pr else (r.grow(2.0 * u) if hv else r)
	S.fill(ci, Rect2(rr.position + Vector2(0, 5.0 * u), rr.size), rr.size.y * 0.5, Color(0, 0, 0, 0.3 * a))
	if main:
		S.fill(ci, rr, rr.size.y * 0.5, Color(S.LIME.lightened(0.15), a), Color(S.LIME_D, a))
	else:
		S.fill(ci, rr, rr.size.y * 0.5, Color(0.96, 0.96, 0.97, 0.94 * a), Color(0.82, 0.83, 0.86, 0.94 * a))
	S.fill(ci, Rect2(rr.position + Vector2(rr.size.y * 0.3, 3.0 * u), Vector2(rr.size.x - rr.size.y * 0.6, rr.size.y * 0.34)), rr.size.y * 0.17, Color(1, 1, 1, 0.3 * a))
	VK.text(ci, _ft, s, rr.get_center().x, rr.get_center().y, int(22.0 * u), Color(S.INK, a), 1)
	_hits[key] = r


func _draw_list() -> void:
	var ci := _list
	var w := _list.size.x - 12.0 * u
	var ch := CARD_H * u
	for i in _cards.size():
		var id := str(_cards[i])
		var y := float(i) * (ch + CARD_GAP * u) - _scroll
		if y > _list.size.y or y + ch < 0.0:
			continue
		var k := _in(0.1 + 0.06 * float(i), 0.45)
		var r := Rect2(Vector2((1.0 - k) * -w * 0.6, y), Vector2(w, ch))
		var on := id == str(ids[sel])
		var hv := _hover == "card_" + id
		var a := k
		if on:
			S.fill(ci, r, 10.0 * u, Color(0.98, 0.98, 0.99, a), Color(0.86, 0.87, 0.9, a))
		else:
			S.fill(ci, r, 10.0 * u, Color(0.13, 0.135, 0.155, (0.95 if hv else 0.86) * a), Color(0.07, 0.075, 0.085, 0.9 * a))
			# 左上一块斜切暗角，像参考图卡片底纹
			S.poly(ci, PackedVector2Array([r.position + Vector2(10.0 * u, 0), r.position + Vector2(r.size.x * 0.42, 0), r.position + Vector2(r.size.x * 0.22, r.size.y), r.position + Vector2(0, r.size.y), r.position + Vector2(0, 10.0 * u)]), Color(1, 1, 1, 0.025 * a))
		# 解锁进度：0 = 锁着，1 = 有了（解锁动画里从暗到亮）
		var ok := 1.0 if Cars.owned(id) else 0.0
		if _unl_t >= 0.0 and id == _unl_id:
			ok = S.io(S.seg(_unl_t, 0.45, 0.8))
		var vp: Variant = _thumbs.get(id)
		var tr := Rect2(Vector2(r.position.x + w * 0.16, r.position.y + 6.0 * u), Vector2(w * 0.84, w * 0.84 * 9.0 / 16.0))
		if vp is SubViewport:
			var mc := Color(0.2, 0.23, 0.34).lerp(Color.WHITE, ok)
			ci.draw_texture_rect((vp as SubViewport).get_texture(), tr, false, Color(mc, a))
		if ok < 1.0:
			var lc := tr.get_center()
			var la := (1.0 - S.seg(_unl_t, 0.35, 0.3) if (_unl_t >= 0.0 and id == _unl_id) else 1.0) * a
			S.dot(ci, lc, 19.0 * u, Color(0.04, 0.045, 0.06, 0.7 * la))
			S.ring(ci, lc, 19.0 * u, 1.2, Color(1, 1, 1, 0.25 * la))
			S.icon(ci, "lock", lc, 22.0 * u, Color(1, 1, 1, 0.9 * la))
		# 解锁时卡片上扫过一道斜光
		if _unl_t >= 0.0 and id == _unl_id:
			var sk := S.seg(_unl_t, 0.55, 0.55)
			if sk > 0.0 and sk < 1.0:
				var sx := lerpf(r.position.x - w * 0.3, r.end.x + w * 0.1, S.io(sk))
				var x1 := clampf(sx, r.position.x, r.end.x)
				var x2 := clampf(sx + w * 0.16, r.position.x, r.end.x)
				var x3 := clampf(sx + w * 0.16 - w * 0.12, r.position.x, r.end.x)
				var x4 := clampf(sx - w * 0.12, r.position.x, r.end.x)
				S.poly(ci, PackedVector2Array([Vector2(x1, r.position.y), Vector2(x2, r.position.y), Vector2(x3, r.end.y), Vector2(x4, r.end.y)]), Color(1, 1, 1, 0.22 * a * sin(sk * PI)))
		var d := Cars.of(id)
		var fg := S.INK if on else Color.WHITE
		# 右上：类型签
		var tg := str(d["tag"])
		var tgw := VK.text_w(_fb, tg, int(13.0 * u)) + 16.0 * u
		var tgr := Rect2(Vector2(r.end.x - tgw - 8.0 * u, r.position.y + 8.0 * u), Vector2(tgw, 20.0 * u))
		S.fill(ci, tgr, 4.0 * u, Color(S.LIME, a))
		VK.text(ci, _fb, tg, tgr.get_center().x, tgr.get_center().y, int(13.0 * u), Color(S.INK, a), 1)
		# 品质：标签左边一颗小签 + 卡片左沿一道品质色
		_q_chip(ci, Vector2(tgr.position.x - 6.0 * u, tgr.get_center().y), d, 12.0 * u, a, 2)
		S.fill(ci, Rect2(Vector2(r.position.x, r.position.y + 14.0 * u), Vector2(3.0 * u, r.size.y - 28.0 * u)), 1.5 * u, Color(d["q_col"] as Color, 0.9 * a))
		# 左上：使用中 / NEW（这次刚解锁的）
		if id == cur_id:
			S.dot(ci, r.position + Vector2(16.0 * u, 18.0 * u), 5.0 * u, Color(S.PINK, a))
			VK.text(ci, _fb, "使用中", r.position.x + 26.0 * u, r.position.y + 18.0 * u, int(13.0 * u), Color(S.PINK if on else Color(0.62, 0.79, 1), a), 0)
		elif _new.has(id):
			var nk := S.out_back(S.seg(_unl_t, 1.0, 0.35), 2.2) if (_unl_t >= 0.0 and id == _unl_id) else 1.0
			if nk > 0.0:
				var nr := Rect2(r.position + Vector2(8.0 * u, 8.0 * u), Vector2(42.0 * u, 20.0 * u) * nk)
				S.fill(ci, nr, 4.0 * u, Color(S.PINK, a))
				VK.text(ci, _ft, "NEW", nr.get_center().x, nr.get_center().y, maxi(int(14.0 * u * nk), 1), Color(1, 1, 1, a), 1)
		# 左下：极速（没拥有的写价格）；右下：车名
		if ok >= 1.0:
			VK.text(ci, _fb, "极速", r.position.x + 12.0 * u, r.end.y - 38.0 * u, int(12.0 * u), Color(fg, 0.55 * a), 0)
			VK.text(ci, _ft, "%d km/h" % int(d["top"]), r.position.x + 12.0 * u, r.end.y - 18.0 * u, int(16.0 * u), Color(fg, 0.9 * a), 0)
		else:
			VK.text(ci, _fb, "未拥有", r.position.x + 12.0 * u, r.end.y - 38.0 * u, int(12.0 * u), Color(fg, 0.55 * a * (1.0 - ok)), 0)
			_credit(ci, Vector2(r.position.x + 20.0 * u, r.end.y - 18.0 * u), 19.0 * u, a * (1.0 - ok))
			VK.text(ci, _ft, VK.fmt_int(int(d["price"])), r.position.x + 31.0 * u, r.end.y - 18.0 * u, int(16.0 * u), Color(fg, 0.9 * a * (1.0 - ok)), 0)
		VK.text(ci, _ft, str(d["name"]), r.end.x - 12.0 * u, r.end.y - 22.0 * u, int(26.0 * u), Color(fg, a), 2)
		if on:
			S.edge(ci, r.grow(-1.0), 10.0 * u, Color(S.PINK, a), 3.0 * u)


func _plate() -> String:
	var nm := str(ctl.call("player_name")) if ctl != null and is_instance_valid(ctl) else "同学"
	var h := absi(hash(nm)) % 10000
	return "%s·%04d" % [str(Cars.of(str(ids[sel]))["tag"]).left(1), h]


func _cur() -> Dictionary:
	return Cars.of(str(ids[sel]))


# ====================================================================
# 操作
# ====================================================================

func select(i: int) -> void:
	i = clampi(i, 0, ids.size() - 1)
	if i == sel or _closing:
		return
	if _unl_t >= 0.0:
		_unl_t = -1.0       # 解锁动画放到一半换车：直接收掉
	var old := _cur()
	_roll_from = {"top": old["top"], "acc": old["acc"]}
	sel = i
	_show_car(str(ids[sel]), true)
	_spin_v = 2.2
	Sfx.play("ui_click", -6.0)
	# 选中的卡片滚进视野
	var ci := _cards.find(ids[sel])
	if ci >= 0 and _list != null:
		var y := float(ci) * (CARD_H + CARD_GAP) * u
		if y < _scroll_to:
			_scroll_to = y
		elif y + CARD_H * u > _scroll_to + _list.size.y:
			_scroll_to = y + CARD_H * u - _list.size.y
		_clamp_scroll()


func set_skin(k: int) -> void:
	var id := str(ids[sel])
	if int(skins.get(id, 0)) == k:
		return
	skins[id] = k
	if _car != null:
		_skin_node(_car, id, k)
	if _thumbs.has(id):
		var vp: SubViewport = _thumbs[id]
		for c: Node in vp.get_children():
			if c is Node3D and not (c is Camera3D or c is Light3D or c is WorldEnvironment):
				_skin_node(c, id, k)
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	Sfx.play("ui_equip", -10.0)


## 召唤（没拥有的车 = 弹购买确认框）
func use() -> void:
	if _closing or _unl_t >= 0.0 and _unl_t < 1.6:
		return
	var id := str(ids[sel])
	if not Cars.owned(id):
		_buy_to = 1
		_hover = ""
		Sfx.play("ui_popup", -8.0)
		return
	if not drive:      # 按钮上方一直写着为什么
		Sfx.play("ui_deny", -8.0)
		return
	_closing = true
	Sfx.play("ui_equip", -4.0)
	cur_id = id
	Cars.save(id, skins)
	ctl.call("use_car", id, int(skins.get(id, 0)))


## 确认购买：结算只在 vh_own.buy()。单机当场买到；联机只是把请求发出去，等 _confirmed 才算买到
func confirm_buy() -> void:
	if _buy_to != 1 or not _wait.is_empty():
		return
	var id := str(ids[sel])
	var why := str(ctl.call("buy_car", id)) if ctl != null and is_instance_valid(ctl) else "买不了"
	if why != "":
		_say(why)
		Sfx.play("ui_deny", -8.0)
		return
	if room:
		_wait = {"id": Profile.remote_actions().pending_request_id(), "car": id}
		_msg_t = 0.0
		Sfx.play("ui_click", -6.0)
		return
	_unlock(id)


## 只认自己发出的那一笔，而且账号里真的有了这辆车才放解锁动画
func _confirmed(request_id: String) -> void:
	if _wait.is_empty() or request_id != str(_wait.id):
		return
	var id := str(_wait.car)
	_wait = {}
	if Cars.owned(id):
		_unlock(id)


func _failed(code: String) -> void:
	if _wait.is_empty():
		return
	_wait = {}
	var why := "没买成，请稍后再试"
	match code:
		"COMMIT_UNKNOWN", "LEASE_LOST", "SAVE_UNCONFIRMED", "NOT_READY":
			why = "结果还没确认，再点一次核对账号"
		"INSUFFICIENT_LINGSHI":
			why = "信用点不足"
		"OWNED":
			why = "已经拥有"
		"IN_RAID":
			why = "回主城才能买载具"
		"BUSY", "RATE_LIMITED":
			why = "操作太快，请稍后再试"
	_say(why)
	Sfx.play("ui_deny", -8.0)


## 账号整份更新（断线恢复、主动核对）：不冒充购买成功，只把锁和确认框对齐到最新的拥有情况
func _refreshed() -> void:
	var actions := Profile.remote_actions()
	if not _wait.is_empty() and (actions == null or actions.pending_request_id() != str(_wait.id)):
		_wait = {}
	var id := str(ids[sel])
	if not Cars.owned(id) or _unl_t >= 0.0:
		return
	_buy_to = 0
	if _car != null:
		_set_lock(_car, false)


func _unlock(id: String) -> void:
	_buy_to = 0
	_msg_t = 0.0
	_unl_id = id
	_unl_t = 0.0
	_new[id] = true
	_spin_v = 0.0
	_shards.clear()
	var cols: Array = [S.LIME, Color.WHITE, S.PINK, Color("9fb4ff")]
	for i in 18:
		_shards.append([TAU * float(i) / 18.0 + randf_range(-0.15, 0.15), randf_range(70.0, 150.0), randf_range(10.0, 22.0), randf_range(1.6, 3.2), cols[i % cols.size()]])
	Sfx.play("ui_buy", -6.0)


func _say(s: String) -> void:
	_msg = s
	_msg_t = 2.2


## 解锁动画的 3D 部分：光带从下往上扫、车轻轻一跳、地面扫一圈亮
func _tick_unlock(dt: float) -> void:
	var t0 := _unl_t
	_unl_t += dt
	var t := _unl_t
	if t0 < 0.42 and t >= 0.42:
		Sfx.play("shatter", -12.0)
		_spin_v = 3.2
	if t0 < 1.0 and t >= 1.0:
		Sfx.play("levelup", -9.0)
	if t >= 0.4 and t < 1.5:
		_lock_mat.set_shader_parameter("cut", lerpf(-0.25, _car_top + 0.3, S.io(S.seg(t, 0.4, 1.0))))
	if t0 < 1.5 and t >= 1.5 and _car != null:
		_set_lock(_car, false)
	if t >= 0.42 and t < 1.4:
		_floor_mat.set_shader_parameter("pulse", 1.0 - S.seg(t, 0.42, 0.9))
	if _car != null:
		_car.position.y = sin(S.seg(t, 0.45, 0.5) * PI) * 0.2
	if t >= UNL_T:
		_unl_t = -1.0
		_floor_mat.set_shader_parameter("pulse", 0.0)


func back(to_phone: bool) -> void:
	if _closing:
		return
	_closing = true
	Cars.save(cur_id, skins)
	Sfx.play("ui_page_close", -8.0)
	ctl.call("close_garage", to_phone)


func _clamp_scroll() -> void:
	var total := float(_cards.size()) * (CARD_H + CARD_GAP) * u - CARD_GAP * u
	_scroll_to = clampf(_scroll_to, 0.0, maxf(total - (_list.size.y if _list != null else 0.0), 0.0))


func _hit(p: Vector2) -> String:
	if _buy_to == 1:
		for k: String in ["buy_ok", "buy_no"]:
			if _hits.has(k) and (_hits[k] as Rect2).has_point(p):
				return k
		return "buy_bg"
	if _drop_to == 1:
		for k: String in _hits:
			if k.begins_with("opt") and (_hits[k] as Rect2).has_point(p):
				return k
	for k: String in ["x", "drop", "detail", "back", "use", "skin0", "skin1", "skin2", "skin3"]:
		if _hits.has(k) and (_hits[k] as Rect2).has_point(p):
			return k
	if _hits.has("list") and (_hits["list"] as Rect2).has_point(p):
		var lp := p - (_hits["list"] as Rect2).position
		var ch := CARD_H * u
		var i := int(floor((lp.y + _scroll) / (ch + CARD_GAP * u)))
		var yin := fposmod(lp.y + _scroll, ch + CARD_GAP * u)
		if i >= 0 and i < _cards.size() and yin <= ch and lp.x < _list.size.x - 12.0 * u:
			return "card_" + str(_cards[i])
		return "list"
	return ""


func _on_input(e: InputEvent) -> void:
	if _closing or not _shown or _t < 0.2 or (_unl_t >= 0.0 and _unl_t < 1.6):
		return
	if e is InputEventMouseMotion:
		var mm := e as InputEventMouseMotion
		if _drag.has("what"):
			_drag["moved"] = float(_drag.get("moved", 0.0)) + mm.relative.length()
			if _drag["what"] == "spin":
				_spin += mm.relative.x * 0.008
				_spin_v = mm.relative.x * 0.008 / maxf(get_process_delta_time(), 0.001)
			elif _drag["what"] == "list" and float(_drag["moved"]) > 6.0:
				_scroll_to -= mm.relative.y
				_scroll = _scroll_to
				_clamp_scroll()
		else:
			_hover = _hit(mm.position)
	elif e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if mb.pressed and _hits.has("list") and (_hits["list"] as Rect2).has_point(mb.position):
				_scroll_to += (CARD_H + CARD_GAP) * u * 0.6 * (1.0 if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1.0)
				_clamp_scroll()
			return
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		var h := _hit(mb.position)
		if mb.pressed:
			_press = h
			if _buy_to == 1:
				pass
			elif h == "":
				_drag = {"what": "spin", "moved": 0.0}
			elif h == "list" or h.begins_with("card_"):
				_drag = {"what": "list", "moved": 0.0}
		else:
			var moved := float(_drag.get("moved", 0.0))
			var was := str(_drag.get("what", ""))
			_drag = {}
			if was == "list" and moved > 6.0:
				_press = ""
				return
			if _press == h and h != "":
				tap(h)
			elif _drop_to == 1 and not h.begins_with("opt"):
				_drop_to = 0
			_press = ""


func tap(h: String) -> void:
	if h.begins_with("card_"):
		select(ids.find(h.substr(5)))
	elif h.begins_with("skin"):
		set_skin(int(h.substr(4)))
	elif h.begins_with("opt"):
		var opts: Array = [""] + Cars.kinds()
		kind_f = str(opts[int(h.substr(3))])
		_drop_to = 0
		_filter()
		_scroll_to = 0.0
		_t = minf(_t, 0.1)      # 卡片重新依次落位
		if not _cards.is_empty() and not _cards.has(ids[sel]):
			select(ids.find(_cards[0]))
		Sfx.play("ui_click", -8.0)
	else:
		match h:
			"buy_ok":
				confirm_buy()
			"buy_no", "buy_bg":
				if not _wait.is_empty():      # 请求已经发出去了，收不回来，等结果
					return
				_buy_to = 0
				Sfx.play("ui_back", -10.0)
			"x":
				back(false)
			"back":
				back(true)
			"use":
				use()
			"detail":
				_detail_to = 1 - _detail_to
				Sfx.play("ui_click", -10.0)
			"drop":
				_drop_to = 1 - _drop_to
				Sfx.play("ui_click", -10.0)


func _input(e: InputEvent) -> void:
	if not built or _closing or not _shown:
		return
	if e is InputEventKey and (e as InputEventKey).pressed and not (e as InputEventKey).echo:
		var kc := (e as InputEventKey).physical_keycode
		get_viewport().set_input_as_handled()
		if _unl_t >= 0.0 and _unl_t < 1.6:
			return
		if _buy_to == 1:
			if kc == KEY_ESCAPE:
				tap("buy_no")
			elif kc == KEY_ENTER or kc == KEY_KP_ENTER or kc == KEY_SPACE:
				confirm_buy()
			return
		match kc:
			KEY_ESCAPE:
				back(false)
			KEY_W, KEY_UP:
				_step_sel(-1)
			KEY_S, KEY_DOWN:
				_step_sel(1)
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				use()
			KEY_A, KEY_LEFT:
				_spin_v = -3.0
			KEY_D, KEY_RIGHT:
				_spin_v = 3.0
		get_viewport().set_input_as_handled()
	elif e is InputEventKey:
		get_viewport().set_input_as_handled()


func _step_sel(d: int) -> void:
	var ci := _cards.find(ids[sel])
	if ci < 0 or _cards.is_empty():
		return
	select(ids.find(_cards[clampi(ci + d, 0, _cards.size() - 1)]))
