extends Node3D
## 白枭驭风的常驻外形（身份证；6 米外一眼看出开了传承）。挂在 VoxelHero 下（名 ByBody），本机主角（kit 的 on_fruit_begin）
## 和联机木偶（look_baixiao_yufeng.attach_half）同一套。用户 12-02「不要用实体建模，都用虚影」→ 不挂实心方块翼：
##   · 枭翼：每边五片长羽（blade_wave 动漫羽：白刃线 → 雪白羽身 → 棕褐暗部 + 墨边，羽身上的碎丝顺着羽毛飞 = 风从羽间穿过），
##     羽根顺着肩 → 肘 → 腕排开（手臂就是翼骨）：放下手是收着的披羽、张开手臂就是一对翼（翼展约 3 米）；锁猎 / 俯冲时翼完全张开
##   · 耳羽：头顶两撮竖起的短羽（大头的皮肤模型从身后看也露得出来）
##   · 琥珀眼：脸前两颗琥珀菱形（墨边），锁猎 / 俯冲时睁圆
##   · 势：翼尖两道细白风痕（Trail3D），势 ≥ 0.6 或俯冲时拖出来
##   · 身上一圈琥珀描边（VoxelHero.set_outline，觉醒描边在的时候让给它）
## 觉醒：set_aw(true) → 夜枭配色（夜蓝灰 + 月银风）。只管画；释放时自己把描边还回去。故意不写 class_name。

const ByFx := preload("res://scripts/inherit/baixiao_yufeng/by_fx.gd")

const NODE_NAME := "ByBody"
const FEATHERS := 5
const WING_K := 1.2              # 主羽长（米）
const TUFT_K := 0.42
const OUTLINE_K := 0.45

var hero: Node3D = null
var aw := false
var form := false               # 锁猎 / 俯冲（第 17 位）：翼完全张开、眼睁圆、拖风痕
var shi := 0.0                  # 势 0~1（本机 kit 每帧给；远端按 form）
var _t := 0.0
var _born := 0.0
var _dying := false
var _fade := 1.0
var _flare := 0.0
var _open := 0.0                # 翼张开多少（平滑）
var _wings: Array = []          # [[MeshInstance3D × 5], ...] 右 / 左
var _mats: Array = []
var _tufts: Array = []
var _eyes: Array = []
var _trails: Array = []
var _tips := [Vector3.ZERO, Vector3.ZERO]
var _line_set := -1.0
var _owner_wr: WeakRef = null
var feathers_n := 0             # 自检


static func attach(h: Node3D, aw_on: bool) -> Node3D:
	if h == null or not is_instance_valid(h):
		return null
	var old := of(h)
	if old != null:
		old.call("set_aw", aw_on)
		return old
	var me: Node3D = (load("res://scripts/inherit/baixiao_yufeng/by_body.gd") as GDScript).new()
	me.name = NODE_NAME
	me.set("hero", h)
	me.set("aw", aw_on)
	h.add_child(me)
	return me


static func of(h: Node3D) -> Node3D:
	if h == null or not is_instance_valid(h):
		return null
	var n := h.get_node_or_null(NODE_NAME)
	if n is Node3D and is_instance_valid(n) and not bool(n.get("_dying")):
		return n as Node3D
	return null


func _ready() -> void:
	for side in 2:
		var arr: Array = []
		for k in FEATHERS:
			arr.append(_feather_node(1.6 if k < 2 else 2.4))
		_wings.append(arr)
	for i in 2:
		_tufts.append(_feather_node(1.0))
	_build_eyes()
	_find_owner()


func _feather_node(flow: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = ByFx.feather_mesh()
	var m := ByFx.feather_mat(aw, flow, 0.9)
	m.set_shader_parameter("age", 0.0)
	_mats.append(m)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.top_level = true
	mi.visible = false
	feathers_n += 1
	return mi


func _build_eyes() -> void:
	var p := ByFx.pal(aw)
	for i in 2:
		for layer in 2:
			var mi := MeshInstance3D.new()
			var q := QuadMesh.new()
			q.size = Vector2(0.2, 0.2) if layer == 0 else Vector2(0.13, 0.13)
			mi.mesh = q
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			m.disable_fog = true
			m.render_priority = 2 + layer
			m.albedo_color = p["ink"] if layer == 0 else p["accent"]
			mi.material_override = m
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			mi.top_level = true
			_eyes.append(mi)


func _exit_tree() -> void:
	_set_line(0.0)
	for t: Variant in _trails:
		if is_instance_valid(t):
			(t as Node).queue_free()
	_trails.clear()


# ---------- 每帧摆翼 ----------

func _j(n: String) -> Node3D:
	return hero.get(n) as Node3D


func _facing() -> Vector3:
	var v := hero.get_parent() as Node3D
	var f := -(v.global_basis.z if v != null else hero.global_basis.z)
	f.y = 0.0
	return f.normalized() if f.length_squared() > 1e-4 else Vector3.FORWARD


func _tick_wings(dt: float) -> void:
	var hy := hero.global_basis.y.length()
	var vis := not _dying and hero.is_visible_in_tree()
	var grow := minf(_born * 2.2, 1.0) * _fade
	_open = lerpf(_open, 1.0 if form else 0.0, 1.0 - exp(-8.0 * dt))
	var f := _facing()
	var right := f.cross(Vector3.UP).normalized()
	for side in 2:
		var r := side == 0
		var sgn := 1.0 if r else -1.0
		var arm := _j("arm_r" if r else "arm_l")
		var hand := _j("hand_r" if r else "hand_l")
		var sh := arm.global_position if arm != null else hero.global_position + Vector3.UP * 1.2 * hy
		var hp := hand.global_position if hand != null else sh + Vector3.DOWN * 0.6 * hy
		var a := hp - sh
		var la := maxf(a.length(), 0.2 * hy)
		a = a / la
		# 平时也往外张一点（收着的翼从身后看得见），锁猎 / 俯冲时完全张开
		var out := right * sgn
		var spread := 0.35 + 0.65 * _open
		a = (a + out * spread * 0.8).normalized()
		# 手臂垂着的时候（站着 / 平飞），翼别跟着手往下耷拉 —— 收成往外、往后、略往上翘的一对披羽（从身后看是一对白翼）
		var rest_dir := (out * 0.8 + Vector3.UP * 0.3 - f * 0.5).normalized()
		var rest_k := clampf((-a.y - 0.15) / 0.55, 0.0, 1.0) * (1.0 - _open)
		a = a.slerp(rest_dir, rest_k * 0.85)
		la = maxf(la, 0.45 * hy)
		var back := (-f * 0.75 + Vector3.DOWN * 0.65).normalized()
		back = (back - a * back.dot(a)).normalized() if absf(back.dot(a)) < 0.97 else -f
		var nrm := a.cross(back).normalized()
		var arr: Array = _wings[side]
		for k in FEATHERS:
			var mi: MeshInstance3D = arr[k]
			mi.visible = vis and grow > 0.02
			if not mi.visible:
				continue
			var u := float(k) / float(FEATHERS - 1)
			var root := sh.lerp(sh + a * la, 1.0 - u * 0.85) + Vector3.UP * 0.04 * hy
			var dir := a.slerp(back, clampf(u * (0.55 + 0.35 * (1.0 - _open)) + 0.12, 0.0, 1.0))
			# 一点点抖（风吹）
			dir = (dir + nrm * sin(_t * 7.0 + float(k) * 1.3 + float(side)) * 0.04).normalized()
			var L := WING_K * hy * lerpf(1.0, 0.62, u) * grow * (1.0 + 0.15 * _flare) * (1.0 + 0.12 * _open)
			mi.global_transform = Transform3D(ByFx.feather_basis(dir, nrm * sgn, L), root)
			if k == 0:
				_tips[side] = root + dir * L
	# 耳羽：头顶往上、往外斜
	var head := _j("head")
	var hp2 := head.global_position if head != null else hero.global_position + Vector3.UP * 1.4 * hy
	var top := hp2 + Vector3.UP * 0.55 * hy
	for i in _tufts.size():
		var mi2: MeshInstance3D = _tufts[i]
		mi2.visible = vis and grow > 0.02
		var sg := 1.0 if i == 0 else -1.0
		var d2 := (Vector3.UP * 0.85 + right * sg * 0.45 - f * 0.15).normalized()
		mi2.global_transform = Transform3D(ByFx.feather_basis(d2, f, TUFT_K * hy * grow), top + right * sg * 0.18 * hy)
	# 琥珀眼：脸前（锁猎 / 俯冲时睁圆）
	var eye_c := hp2 + Vector3.UP * 0.32 * hy + f * 0.42 * hy
	for i in _eyes.size():
		var me: MeshInstance3D = _eyes[i]
		me.visible = vis and grow > 0.02
		var sg2 := 1.0 if i < 2 else -1.0
		me.global_position = eye_c + right * sg2 * 0.16 * hy + f * (0.01 if i % 2 == 1 else 0.0)
		var sq := lerpf(0.45, 1.0, _open)
		me.scale = Vector3(1.0, sq, 1.0) * grow
		me.rotation = Vector3(0.0, 0.0, PI * 0.25)


func _tick_trails() -> void:
	var want := (form or shi >= 0.6) and not _dying and hero.is_visible_in_tree()
	if want and _trails.is_empty() and ByFx.ok():
		var p := ByFx.pal(aw)
		for side in 2:
			var tr := Trail3D.new()
			tr.width = 0.14
			tr.lifetime = 0.35
			tr.min_px = 2.0
			tr.smooth = 1
			tr.taper = 1.4
			var wr: WeakRef = weakref(self)
			var sd := side
			tr.point_fn = func() -> Vector3:
				var me: Variant = wr.get_ref()
				if me == null or not is_instance_valid(me):
					return Vector3.ZERO
				return ((me as Node).get("_tips") as Array)[sd]
			tr.emitting = true
			tr.material_override = MeshLib.trail_material(Color.WHITE, p["glow"], 0, 1.2)
			Vfx.root.add_child(tr)
			_trails.append(tr)
	elif not want and not _trails.is_empty():
		for t: Variant in _trails:
			if is_instance_valid(t):
				(t as Node).set("emitting", false)
				var tw := (t as Node).create_tween()
				tw.tween_interval(0.4)
				tw.tween_callback((t as Node).queue_free)
		_trails.clear()


# ---------- 对外 ----------

func set_aw(on: bool) -> void:
	if aw == on:
		return
	aw = on
	for m: Variant in _mats:
		ByFx.set_feather_pal(m as ShaderMaterial, on)
	var p := ByFx.pal(on)
	for i in _eyes.size():
		((_eyes[i] as MeshInstance3D).material_override as StandardMaterial3D).albedo_color = p["ink"] if i % 2 == 0 else p["accent"]
	_line_set = -1.0


func set_form(on: bool) -> void:
	if on and not form:
		_flare = 1.0
	form = on


func set_shi(k: float) -> void:
	shi = clampf(k, 0.0, 1.0)


func flare(v := 1.0) -> void:
	_flare = maxf(_flare, v)


func tip(right := true) -> Vector3:
	return _tips[0 if right else 1]


func detach(fade := 0.3) -> void:
	if _dying:
		return
	_dying = true
	name = NODE_NAME + "_x"
	_set_line(0.0)
	if ByFx.ok() and is_instance_valid(hero):
		ByFx.feathers(hero.global_position + Vector3.UP * 1.2, 8, 1.8, aw, 0.45, 0.6)
	var tw := create_tween()
	tw.tween_property(self, "_fade", 0.0, maxf(fade, 0.05))
	tw.tween_callback(queue_free)


# ---------- 描边 ----------

func _find_owner() -> void:
	var n: Node = hero
	for i in 6:
		if n == null:
			break
		if n.get("_awake_fx") != null or n.has_method("awaken_fx"):
			_owner_wr = weakref(n)
			return
		var air: Variant = n.get("air")
		if air is Node and ((air as Node).get("_awake_fx") != null or n is Player):
			_owner_wr = weakref(air)
			return
		n = n.get_parent()


func _awake_line_busy() -> bool:
	var o: Variant = _owner_wr.get_ref() if _owner_wr != null else null
	if o == null or not is_instance_valid(o):
		return false
	var af: Variant = (o as Object).get("_awake_fx")
	if af is Node and is_instance_valid(af) and (af as Node).has_method("strength"):
		return float((af as Node).call("strength")) > 0.001
	return false


func _set_line(k: float) -> void:
	if not is_instance_valid(hero) or not hero.has_method("set_outline"):
		return
	if absf(k - _line_set) < 0.01:
		return
	_line_set = k
	hero.call("set_outline", k, (ByFx.pal(aw)["accent"] as Color))


func _tick_line() -> void:
	if _awake_line_busy():
		_line_set = -1.0
		return
	_set_line(0.0 if _dying else OUTLINE_K * minf(_born * 2.0, 1.0))


func _process(dt: float) -> void:
	if not is_instance_valid(hero) or not hero.is_inside_tree():
		queue_free()
		return
	_t += dt
	_born += dt
	_flare = maxf(_flare - dt * 3.0, 0.0)
	_tick_wings(dt)
	_tick_trails()
	_tick_line()
