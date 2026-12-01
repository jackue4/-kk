extends Node
## 化龙果实觉醒终结技「神龙降世」的镜头（2026-11-26，结构照苍鸿「一线天」的 cg_ult_cine.gd）。
## 蓄势：压黑边、低机位近景看人擎爪，画面压暗只留金色 → 化龙腾空那一下一张黑白冲击帧（集中线对着龙头）→
## 切到盘旋圈外的高处大远景，镜头跟着神龙盘两圈往上窜、到顶回头 → 俯冲时视线跟着龙头压向落点 →
## 砸地那一下再一张反白冲击帧 + 竖排题字「神龙降世」→ 混回跟随机位。
## 只有放招的人自己看得到；普通技能不走这个（平时出招不切镜头、不闪屏）。`--no-awk-cine` 一并关掉（kit 那边看 AwakenCine.enabled）。
## 时间点由 kit_dragon.gd 给：建出来 = 开始蓄势；take_off(serp, coil_c, top) = 化龙腾空；dive(ground) = 开始俯冲；split() = 砸地。
## 机位都过一遍「别进墙 / 进地」的检查（_fit：物理射线 + 关卡实心盒子 + 地面），大远景挑最空的一侧（_pick_side）。
## 故意不写 class_name。

const Combat := preload("res://scripts/combat.gd")
const Sfx := preload("res://scripts/sfx.gd")
const UiStyle := preload("res://scripts/ink_style.gd")
const SHADER := preload("res://shaders/manga_frame.gdshader")
const AwakenCine := preload("res://scripts/awaken_cine.gd")

const BAR := 0.09
const CUT_FRAME := 0.12       # 腾空的那张冲击帧停多久
const SPLIT_FRAME := 0.16     # 砸地的那张（反白 + 题字）
const HOLD := 0.42            # 2026-11-26 审查：冲击帧之后彩色停一下 —— 坑、火莲、石环往外翻（不然大俯冲的收尾只剩一张黑白帧）
const RELEASE := 0.75
const CHARGE_MAX := 1.4       # 等不到 take_off() 就自己收
const HOLD_MAX := 3.6         # 盘旋 + 俯冲最长等多久

static var played := 0        # 自检用
static var frames := 0        # 自检用：最近一回漫画帧画了几帧
static var dbg: Array = []    # 自检用：每段机位 [段, 机位收了几成（1 = 没收；0 = 这一拍没接管）]

var player: Player
var kit: Node                 # kit_dragon（读不读都行，留着给自检）
var target_pos := Vector3.ZERO      # 落点（地面）
var title := "神龙降世"
var col := Color(1.0, 0.72, 0.25)

var _phase := 0               # 0 蓄势 · 1 腾空冲击帧 · 2 大远景跟龙 · 3 砸地冲击帧 · 4 彩色停一下看坑 · 5 放开
var _ui_hidden: Array = []    # 演出期间藏起来的关卡里会抢画面的大东西：[节点, 原来 visible]
var _ui_shared: Array = []    # 界面（AwakenCine.ui_hide 藏的，按计数还）
var _pt := 0.0
var _fwd := Vector3.FORWARD
var _right := Vector3.RIGHT
var _serp: Node3D = null
var _coil_c := Vector3.ZERO
var _top := Vector3.ZERO
var _diving := false
var _dive_t := 0.0
var _side := Vector3.RIGHT    # 大远景在盘旋圈的哪一侧（水平单位向量）
var _eye_s := Vector3.ZERO
var _look_s := Vector3.ZERO
var _s_init := false
var _rel_eye := Vector3.ZERO
var _rel_look := Vector3.ZERO
var _layer: CanvasLayer
var _rect: ColorRect
var _mat: ShaderMaterial
var _lab: Label
var _bar := 0.0
var _n := 0
var _focus := Vector2(0.5, 0.5)


func _ready() -> void:
	process_priority = 20
	_fwd = player.air._fwd()
	_right = _fwd.cross(Vector3.UP).normalized()
	_side = _right
	_layer = CanvasLayer.new()
	_layer.layer = 30
	add_child(_layer)
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("sil", 0.0)
	_rect = ColorRect.new()
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.material = _mat
	_layer.add_child(_rect)
	_lab = Label.new()
	_lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lab.visible = false
	_lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lab.add_theme_font_override("font", UiStyle.brush())
	_layer.add_child(_lab)
	played += 1
	dbg.clear()
	_ui_hide()
	_apply()


func _exit_tree() -> void:
	_ui_restore()
	if is_instance_valid(player) and player.cam != null:
		player.cam.cine_k = 0.0


## 演出期间：技能栏 / 头像牌 / 准星（hud）、触屏按钮和摇杆（touch）藏掉 —— 不然整段终结技都被它们盖着，漫画冲击帧还会把它们读进去画成白圈；
## 试剑台的择境门（宇宙之门，紫色方块 + 星空）也藏掉：低机位的反打正对着它，紫色和金赤冲突
func _ui_hide() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	# 界面（hud / 触屏 / 择境界面 / 大厅底部「一键服丹」）走 AwakenCine 那套（觉醒演出也藏；按计数还，两段演出叠着也不会提前露出来）
	_ui_shared = AwakenCine.ui_hide(get_tree())
	var pt: Variant = scene.get("hall_portal")
	if pt is Node and is_instance_valid(pt) and AwakenCine.hide_node(pt as Node):
		_ui_hidden.append(pt)
	# 试剑台：高空那一串速度环（白色空心圈，仰拍盘旋时满天都是）和出生点的白圆台（低机位看过去是一大团白）
	var hall: Variant = scene.get("_hall_root")
	if hall is Node3D and is_instance_valid(hall):
		for c: Node in (hall as Node).find_children("*", "MeshInstance3D", true, false):
			var mi := c as MeshInstance3D
			if mi == null or not mi.visible:
				continue
			var hoop := mi.mesh is TorusMesh and mi.global_position.y > 15.0
			var pad := mi.mesh is CylinderMesh and mi.position.length() < 0.5 and (mi.mesh as CylinderMesh).height < 0.2 				and (mi.mesh as CylinderMesh).top_radius > 2.0
			if (hoop or pad) and AwakenCine.hide_node(mi):
				_ui_hidden.append(mi)


func _ui_restore() -> void:
	AwakenCine.ui_restore(_ui_shared)
	for n: Variant in _ui_hidden:
		if is_instance_valid(n):
			AwakenCine.show_node(n as Node)
	_ui_hidden.clear()


## 化龙腾空：serp = 整条神龙（dragon_serpent.gd）、coil_c = 盘旋圈的圆心（底）、top = 盘到顶的位置
func take_off(serp: Node3D, coil_c: Vector3, top: Vector3) -> void:
	if _phase != 0:
		return
	_serp = serp
	_coil_c = coil_c
	_top = top
	_side = _pick_side()
	_phase = 1
	_pt = 0.0
	Combat.hitstop(CUT_FRAME, 0.0)
	player.cam.add_trauma(0.35)


## 到顶回头、开始俯冲：ground = 落点
func dive(ground: Vector3) -> void:
	target_pos = ground
	_diving = true
	_dive_t = 0.0


## 砸地
func split() -> void:
	if _phase >= 3:
		return
	_phase = 3
	_pt = 0.0
	Combat.hitstop(SPLIT_FRAME, 0.0)
	Sfx.play("punch_heavy", -1.0, 0.55)


func _alive() -> bool:
	if not is_instance_valid(player) or player.dead or player.ult.active:
		return false
	var fr: Node = player.fruit
	if fr != null and bool(fr.get("full_dragon")):
		return true      # 整个人化成神龙了：贴着地面俯冲时 st 也许不是 AIR，照样演
	return player.st == Player.St.AIR or _phase >= 3


func _process(dt: float) -> void:
	if not _alive():
		_finish()
		return
	_pt += dt
	if _diving:
		_dive_t += dt
	var a = player.air
	match _phase:
		0:
			if _pt >= CHARGE_MAX or (_pt > 0.15 and a.state != a.A.ATTACK):
				_finish()
				return
		1:
			if _pt >= CUT_FRAME:
				_phase = 2
				_pt = 0.0
				_s_init = false
		2:
			if _pt >= HOLD_MAX:
				_rel_eye = _eye_s
				_rel_look = _look_s
				_phase = 5
				_pt = 0.0
		3:
			if _pt >= SPLIT_FRAME:
				_phase = 4
				_pt = 0.0
				player.cam.add_trauma(0.5)
		4:
			if _pt >= HOLD:
				_phase = 5
				_pt = 0.0
		5:
			if _pt >= RELEASE * 0.45 and not (_ui_hidden.is_empty() and _ui_shared.is_empty()):
				_ui_restore()
			if _pt >= RELEASE:
				_finish()
				return
	_apply()


func _finish() -> void:
	frames = _n
	queue_free()


static func _ease(u: float) -> float:
	u = clampf(u, 0.0, 1.0)
	return 1.0 - (1.0 - u) * (1.0 - u)


static func _xf(eye: Vector3, look: Vector3, roll: float) -> Transform3D:
	var f := look - eye
	if f.length_squared() < 1e-4:
		f = Vector3.FORWARD
	var up := Vector3.UP if absf(f.normalized().dot(Vector3.UP)) < 0.97 else Vector3.BACK
	return Transform3D(Basis.looking_at(f, up) * Basis(Vector3.BACK, roll), eye)


## 从 c 往机位看过去，第一处挡住的东西在几成的地方（1 = 一路没挡）：物理射线（试剑台 / 主城的方块）+ 关卡自己的实心盒子
func _clear(c: Vector3, eye: Vector3) -> float:
	var k := 1.0
	var vp := get_viewport()
	var w: World3D = vp.find_world_3d() if vp != null else null
	if w != null and w.direct_space_state != null:
		var q := PhysicsRayQueryParameters3D.create(c, eye)
		q.collide_with_areas = false
		q.exclude = [player.get_rid()]
		var hit := w.direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			k = clampf(c.distance_to(hit["position"]) / maxf(c.distance_to(eye), 0.01), 0.0, 1.0)
	var sh: Vector3 = player.solid_hit(c, eye, 0.5, 0.5, 0.0)
	if sh != Vector3.INF:
		k = minf(k, clampf(c.distance_to(sh) / maxf(c.distance_to(eye), 0.01), 0.0, 1.0))
	return k


## 机位别进墙 / 进地：挡着就往 c 那边收；收到三成以下这一拍不接管镜头（INF）
func _fit(c: Vector3, eye: Vector3) -> Vector3:
	var k := _clear(c, eye)
	if k < 0.3:
		return Vector3.INF
	var e := c + (eye - c) * (1.0 if k >= 0.999 else k * 0.86)
	var fy := -1e9
	if player.cam.floor_fn.is_valid():
		fy = float(player.cam.floor_fn.call(e.x, e.z))
	e.y = maxf(e.y, fy + 0.5)
	return e


## 大远景摆在盘旋圈的哪一侧：右 / 左 / 右后 / 左后 / 正后，挑一路最空的
func _pick_side() -> Vector3:
	var c := _coil_c + Vector3.UP * 5.0
	var best := _right
	var best_k := -1.0
	for s: Vector3 in [_right, -_right, (_right - _fwd).normalized(), (-_right - _fwd).normalized(), -_fwd]:
		var k := _clear(c, c + s * 20.0 + Vector3.UP * 4.0)
		if k > best_k + 0.05:
			best_k = k
			best = s
	return best


func _head() -> Vector3:
	if _serp != null and is_instance_valid(_serp) and _serp.has_method("head_xf"):
		return (_serp.call("head_xf") as Transform3D).origin
	return player.center()


func _apply() -> void:
	var cam := player.cam
	var c := player.center()
	var vs := get_viewport().get_visible_rect().size
	var ddt := get_process_delta_time()
	var eye := Vector3.ZERO
	var look := c
	var fov := 40.0
	var roll := 0.0
	var k := 0.0
	var inv := 0.0
	var lines := 0.0
	var dim := 0.0
	var ck := 1.0
	var show_title := false
	var fit_c := c
	var smooth := false
	var focus_w := Vector3.INF
	match _phase:
		0:
			# 蓄势：人前侧的低机位往上看（擎天的那只爪顶在画面上半），慢慢推近；画面压暗、只留金色
			var u := _ease(_pt / 0.45)
			eye = c + _fwd * lerpf(4.8, 4.0, u) + _right * lerpf(2.6, 2.1, u) + Vector3.UP * lerpf(-0.3, -0.55, u)
			look = c + Vector3.UP * lerpf(0.45, 0.75, u) - _right * 0.15
			fov = lerpf(48.0, 41.0, u)
			roll = lerpf(0.0, 0.08, u)
			dim = clampf(_pt / 0.18, 0.0, 1.0) * 0.85
			_bar = move_toward(_bar, BAR, ddt / 0.12 * BAR)
		1:
			# 化龙腾空：侧面稍低，神龙冲天而起；集中线对着龙头
			var h := _head()
			eye = _coil_c + _side * 11.0 + _fwd * 2.0 + Vector3.UP * 1.2
			look = (_coil_c + h) * 0.5 + Vector3.UP * 1.5
			fit_c = _coil_c + Vector3.UP * 1.5
			fov = 64.0
			roll = -0.1
			k = 1.0
			lines = 0.95
			focus_w = h
			_n += 1
		2:
			# 盘旋圈外的高处大远景：看神龙一圈圈往上盘（视线在圈心和龙头之间，跟着往上抬）；俯冲时视线压向落点
			var h2 := _head()
			var up_k := clampf((h2.y - _coil_c.y) / maxf(_top.y - _coil_c.y, 1.0), 0.0, 1.0)
			if not _diving:
				# 盘旋圈外低处往上仰拍：龙一圈圈往天上窜，镜头跟着仰起来。2026-11-26 审查：13 ~ 15 米 / 视野 66 ~ 74 太远太广，
				# 龙小、埋在环里 —— 收到 11 ~ 12.5 米、视野 50 ~ 57，视线八成跟着龙头（头在画面上三分之一），龙往上窜时机位反倒压低、往上仰
				# 2026-11-26 复审：龙往上窜、机位还压在低处，后半段龙缩成天上一小条 —— 机位跟着龙头抬（龙头高度的六成），
				# 视线落在盘旋圈中轴上龙头那个高度（龙身一圈都在那个高度附近），视野随高度收窄：镜头到龙的距离不变，龙身一直占画面一半以上
				var hy := h2.y - _coil_c.y
				eye = _coil_c + _side * lerpf(11.0, 12.0, up_k) - _fwd * 2.0 + Vector3.UP * (2.0 + hy * 0.6)
				look = (_coil_c + Vector3.UP * hy * 0.85).lerp(h2, 0.45) + Vector3.UP * 0.4
				fov = lerpf(54.0, 44.0, up_k)
				fit_c = _coil_c + Vector3.UP * (2.0 + hy * 0.5)
			else:
				# 俯冲：机位在落点和龙头连线的侧面，龙头压下来、落点在画面下方
				var mid := (_top + target_pos) * 0.5
				var dd := Vector3(target_pos.x - _top.x, 0.0, target_pos.z - _top.z)
				var sd := _side
				if dd.length_squared() > 1.0:
					sd = dd.normalized().cross(Vector3.UP).normalized()
					if sd.dot(_side) < 0.0:
						sd = -sd
				# 2026-11-26 复审：原来一回头机位就落到落点旁的地上，仰拍十几米外到顶的龙 —— 龙缩成天上一小条。
				# 现在开头机位还在龙头侧面（离龙头 ~10 米、略高），跟着龙头一路压下来，落到落点侧面时正好看它砸进地里
				var dv := clampf(_dive_t / 0.5, 0.0, 1.0)
				dv = dv * dv * (3.0 - 2.0 * dv)
				var e_top := h2 + sd * 10.0 - dd.normalized() * 2.5 + Vector3.UP * 1.5
				var e_gnd := target_pos + sd * 12.5 + Vector3.UP * 3.2 - dd.normalized() * 3.5
				eye = e_top.lerp(e_gnd, dv)
				look = h2.lerp(target_pos + Vector3.UP * 1.0, dv * 0.55)
				fov = lerpf(52.0, 72.0, dv)
				roll = 0.04
				fit_c = mid.lerp(h2, 1.0 - dv)
			smooth = true
			dim = 0.22
			_bar = move_toward(_bar, BAR * 0.8, ddt / 0.2 * BAR)
		3:
			# 砸地：落点侧面偏高的全景，反白冲击帧 + 题字
			eye = target_pos + _side * 13.0 + Vector3.UP * 6.0 - _fwd * 4.0
			look = target_pos + Vector3.UP * 1.2
			fit_c = target_pos + Vector3.UP * 2.0
			fov = 70.0
			roll = -0.07
			k = 1.0
			inv = 1.0
			lines = 1.0
			show_title = true
			focus_w = target_pos + Vector3.UP * 0.8
			_n += 1
			_rel_eye = Vector3.INF
		4:
			# 彩色停一下：同一机位、稍高，慢慢往外退 —— 坑、火莲、石环、焰舌往外翻（冲击帧的顿帧已经过了）
			var u5 := _ease(_pt / HOLD)
			var e0 := target_pos + _side * 12.0 + Vector3.UP * 6.5 - _fwd * 3.6
			eye = e0 + (e0 - target_pos).normalized() * 1.6 * u5
			look = target_pos + Vector3.UP * lerpf(1.2, 1.8, u5)
			fit_c = target_pos + Vector3.UP * 2.0
			fov = lerpf(66.0, 70.0, u5)
			roll = lerpf(-0.05, -0.02, u5)
			show_title = true
			_rel_eye = Vector3.INF
		5:
			# 放开：机位慢慢往后上方退一点、视野回到平时，同时混回跟随机位
			var u4 := _ease(_pt / RELEASE)
			if _rel_eye == Vector3.INF or _rel_eye == Vector3.ZERO:
				var e1 := target_pos + _side * 12.0 + Vector3.UP * 6.5 - _fwd * 3.6
				_rel_eye = e1 + (e1 - target_pos).normalized() * 1.6
				_rel_look = target_pos + Vector3.UP * 1.8
			eye = _rel_eye + (_rel_eye - target_pos).normalized() * 2.0 * u4
			look = _rel_look
			fit_c = target_pos + Vector3.UP * 2.0
			fov = lerpf(70.0, cam.BASE_FOV, u4)
			ck = clampf(1.0 - u4, 0.0, 1.0)
			_bar = move_toward(_bar, 0.0, ddt / 0.3 * BAR)
			show_title = _pt < 0.25
	var fit := _fit(fit_c, eye)
	dbg.append([_phase, 0.0 if fit == Vector3.INF else 1.0])
	if dbg.size() > 400:
		dbg.pop_front()
	if fit == Vector3.INF:
		cam.cine_k = 0.0
	else:
		if smooth:
			if not _s_init:
				_s_init = true
				_eye_s = fit
				_look_s = look
			else:
				var a := 1.0 - exp(-ddt * 7.0)
				_eye_s = _eye_s.lerp(fit, a)
				_look_s = _look_s.lerp(look, 1.0 - exp(-ddt * 10.0))
			fit = _eye_s
			look = _look_s
			_rel_eye = _eye_s
			_rel_look = _look_s
		cam.cine_xf = _xf(fit, look, roll)
		cam.cine_fov = fov
		cam.cine_k = ck
	if focus_w != Vector3.INF and fit != Vector3.INF:
		# 集中线的焦点：那个点在这一机位下落在屏幕哪（下一帧镜头才到位，按要摆的机位自己投）
		var xf := _xf(fit, look, roll)
		var lp := xf.affine_inverse() * focus_w
		if lp.z < -0.1:
			var t := tan(deg_to_rad(fov) * 0.5)
			var asp := vs.x / maxf(vs.y, 1.0)
			_focus = Vector2(clampf(0.5 + lp.x / (-lp.z * t * asp) * 0.5, 0.15, 0.85), clampf(0.5 - lp.y / (-lp.z * t) * 0.5, 0.15, 0.85))
	_mat.set_shader_parameter("k", k)
	_mat.set_shader_parameter("invert", inv)
	_mat.set_shader_parameter("lines", lines)
	_mat.set_shader_parameter("seed", 11.0 + float(_phase))
	_mat.set_shader_parameter("center", _focus if k > 0.0 else Vector2(0.5, 0.52))
	_mat.set_shader_parameter("aspect", vs.x / maxf(vs.y, 1.0))
	_mat.set_shader_parameter("bars", _bar)
	_mat.set_shader_parameter("dim", dim)
	# 蓄势那段压暗往深暖褐上带（金色留着，试剑台残留的别的颜色沉下去）
	_mat.set_shader_parameter("dim_tint", Color(col.r, col.g * 0.75, col.b * 0.35) if _phase != 0 else Color(0.95, 0.58, 0.26))
	_rect.visible = k > 0.001 or _bar > 0.001 or dim > 0.001
	_title_show(show_title, vs, inv > 0.5, k)


## 题字：竖着写（同觉醒演出 / 一线天），触屏时挪到左侧
func _title_show(on: bool, vs: Vector2, inverted: bool, k: float) -> void:
	if not on or title == "":
		_lab.visible = false
		return
	var n := title.length()
	var fs := int(vs.y * minf(0.2, 0.74 / float(n)))
	if not _lab.visible:
		_lab.text = "\n".join(title.split(""))
		_lab.add_theme_font_size_override("font_size", fs)
		_lab.add_theme_constant_override("line_spacing", -int(float(fs) * 0.16))
		_lab.add_theme_constant_override("outline_size", maxi(int(float(fs) * 0.16), 6))
		_lab.size = Vector2(float(fs) * 1.6, vs.y)
		_lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_lab.visible = true
	# 触屏的按钮 / 摇杆演出期间都藏了（_ui_hide），题字和桌面一样放右侧
	_lab.position = Vector2(vs.x * 0.78 - float(fs) * 0.8, 0.0)
	var ink := Color(0.04, 0.04, 0.05)
	var a := 1.0
	if _phase == 5:
		a = clampf(1.0 - _pt / 0.25, 0.0, 1.0)
	var fg := Color.WHITE if inverted else ink
	var bg := ink if inverted else Color.WHITE
	if k < 0.5:
		fg = Color.WHITE.lerp(col, 0.6)
		bg = ink
	_lab.add_theme_color_override("font_color", Color(fg, a))
	_lab.add_theme_color_override("font_outline_color", Color(bg, a))
