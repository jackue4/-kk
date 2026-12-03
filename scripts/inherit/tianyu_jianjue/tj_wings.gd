extends Node3D
## 天羽剑诀（2026-12-02；设计 _tasks/inherit/tianyu_jianjue/DESIGN.md 第二节）的常驻外形 —— 身份证：吃下去那一刻背上就长出一对剑翎翅膀。
## 挂在 VoxelHero 下（名 TjWings），本机主角（kit_tianyu_jianjue.on_fruit_begin）和联机木偶（look_tianyu_jianjue.attach_half）同一套：
##   · 剑翎双翼：每边一根墨靛翼骨（肩 → 腕）+ 6 根剑翎沿翼骨排开（最长 1.1 米），收着时斜贴背上（翼展约 1.8 米），悬停 / 放招时展开（约 3.4 米，觉醒 4 米）。
##     翎就是弹药：set_ammo(n) —— 用掉的那根缩没（短的先没，长的留到最后），回一根从翼骨上「长」出来（0.05 → 1 弹一下）。对手看得见你还剩几根。
##   · 腰间一把金镡短剑（0.7 米、剑身银白 + 墨线）+ 紫穗（随动作甩）；draw_sword(true) = 拔到右手（R / 终结的起手），false = 收回腰间
##   · 身上一圈淡紫描边（VoxelHero.set_outline；觉醒描边在的时候让给它）
## 觉醒：set_aw(true) 换朱羽配色。只管画；释放时把描边还回去、把挂在关节上的件一起摘掉。故意不写 class_name。

const TjFx := preload("res://scripts/inherit/tianyu_jianjue/tj_fx.gd")
const DragonBody := preload("res://scripts/heroes/dragon_body.gd")

const NODE_NAME := "TjWings"
const GROUP := "tj0_wings"
const N_SIDE := 6
const AMMO_MAX := 12
const OUTLINE_K := 0.5
const LINE_COL := Color(0.62, 0.48, 0.95)
const LINE_COL_AW := Color(1.0, 0.4, 0.28)
## 每根翎：翼骨上的位置（0 肩 → 1 腕）/ 长度 / 展开时的角度（翼面内，从水平往外量，度）/ 收拢时的方向（翼本地：X 外、Y 上、Z 后）
const U := [1.0, 0.86, 0.7, 0.52, 0.34, 0.16]
const LEN := [1.1, 1.06, 0.98, 0.88, 0.76, 0.62]
const ANG := [18.0, -2.0, -22.0, -42.0, -60.0, -78.0]
## 收拢 = 斜贴在背上、往上张成一个 V（从身后的镜头看是一对竖起来的翼，不挡腿）：翼面往后倒 0.55，翎从竖直往外摆
const FOLD_ANG := [60.0, 48.0, 36.0, 24.0, 12.0, 0.0]
const FOLD_OUT := 0.62
const FOLD_BACK := 0.55
const WRIST_OPEN := Vector3(0.6, 0.3, 0.1)
const WRIST_FOLD := Vector3(0.42, 0.46, 0.26)

var hero: Node3D = null
var aw := false
var _mat: ShaderMaterial = null
var _smat: ShaderMaterial = null
var _pivots: Array = []        # [左, 右] 翼根节点（挂在 upper 上）
var _arms: Array = []          # 每边翼骨（两截）
var _feathers: Array = []      # 12 根：k = 2 × i + side（i 0 最长）
var _vis: Array = []           # 每根现在的显示量（0~1，动画）
var _want: Array = []          # 每根该不该显示
var _ammo := AMMO_MAX
var _open := 0.0
var _open_want := 0.0
var _span := 1.0
var _pose_k := 0.0             # 临时姿势（-0.35 = 收成一线、> 1 = 猛张）
var _pose_t := 0.0
var _flap := 0.0               # 扇一下（衰减）
var _beat := false             # 悬停时一直扇
var _beat_ph := 0.0
var _next_flap := 0.0
var _sword: MeshInstance3D = null
var _tassel: MeshInstance3D = null
var _drawn := false
var _t := 0.0
var _born := 0.0
var _dying := false
var _line_set := -1.0
var _owner_wr: WeakRef = null
var _hand_len := 0.09
var _hip := Vector3(-0.24, 0.04, 0.08)
var _back := Vector3.ZERO


static func attach(h: Node3D, aw_on: bool) -> Node3D:
	if h == null or not is_instance_valid(h):
		return null
	var old := of(h)
	if old != null:
		old.call("set_aw", aw_on)
		return old
	var me: Node3D = (load("res://scripts/inherit/tianyu_jianjue/tj_wings.gd") as GDScript).new()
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
	add_to_group(GROUP)
	_mat = TjFx.mat(aw, 0.016)
	_smat = TjFx.mat(aw, 0.012, 2.4)
	var upper := hero.get("upper") as Node3D
	var m: Dictionary = DragonBody._metrics(hero)
	var ub: AABB = m["upper"]
	_hand_len = float(m["hand"])
	_back = Vector3(0.0, ub.end.y - 0.05, ub.end.z + 0.03)
	_hip = Vector3(-ub.size.x * 0.5 - 0.02, ub.position.y + 0.03, 0.06)
	var host: Node3D = upper if upper != null else hero
	if upper == null:
		_back = Vector3(0.0, 1.35, 0.18)
		_hip = Vector3(-0.26, 0.9, 0.06)
	for side in 2:
		var sx := -1.0 if side == 0 else 1.0
		var pv := Node3D.new()
		pv.name = "TjWing%d" % side
		host.add_child(pv)
		pv.position = _back + Vector3(sx * 0.1, 0.0, 0.0)
		_pivots.append(pv)
		var arm := MeshInstance3D.new()
		arm.mesh = _arm_mesh()
		arm.material_override = _mat
		arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pv.add_child(arm)
		_arms.append(arm)
	for k in AMMO_MAX:
		var side2 := k % 2
		var f := MeshInstance3D.new()
		f.mesh = TjFx.feather_mesh()
		f.material_override = _mat
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(_pivots[side2] as Node3D).add_child(f)
		_feathers.append(f)
		_vis.append(0.0)
		_want.append(true)
	# 腰间短剑 + 紫穗
	_sword = MeshInstance3D.new()
	_sword.name = "TjSword"
	_sword.mesh = TjFx.sword_mesh()
	_sword.material_override = _smat
	_sword.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(_sword)
	_tassel = MeshInstance3D.new()
	_tassel.mesh = TjFx.tassel_mesh()
	_tassel.material_override = _smat
	_tassel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sword.add_child(_tassel)
	_tassel.position = Vector3(0.0, 0.05, 0.0)
	_sheath()
	TjFx.pulse(self, _mat, 0.8, 0.45)
	_find_owner()


func _exit_tree() -> void:
	_set_line(0.0)
	for n: Variant in _pivots + [_sword]:
		if n != null and is_instance_valid(n):
			(n as Node).queue_free()


## 翼骨：沿 -Z 一节单位长（缩放到肩 → 腕的长度），墨靛 + 腕上一道淡金箍
func _arm_mesh() -> ArrayMesh:
	return TjFx._cached("wing_arm", func() -> ArrayMesh:
		var st := DragonBody._begin()
		TjFx._p(st, Vector3(0, 0, 0.04), Vector3(0, 0, -0.85), 0.1, 0.075, 0.08, 0.06, Vector3.UP, Vector2(0.05, 0.25), Vector2(0.0, 0.05))
		TjFx._p(st, Vector3(0, 0, -0.82), Vector3(0, 0, -0.95), 0.11, 0.1, 0.09, 0.085, Vector3.UP, Vector2(0.7, 0.85), Vector2(0.0, 0.1), 1.0)
		TjFx._p(st, Vector3(0, 0, -0.93), Vector3(0, 0, -1.05), 0.08, 0.02, 0.07, 0.02, Vector3.UP, Vector2(0.85, 1.0), Vector2(0.4, 1.0))
		return st.commit())


# ---------- 给 kit / look 的接口 ----------

func set_aw(on: bool) -> void:
	if on == aw:
		return
	aw = on
	TjFx.apply_pal(_mat, aw)
	TjFx.apply_pal(_smat, aw, 2.4)
	TjFx.pulse(self, _mat, 0.7, 0.35)
	_line_set = -1.0


## 翼上还剩几根（0~12）：短的先没，长的留到最后
func set_ammo(n: int) -> void:
	n = clampi(n, 0, AMMO_MAX)
	if n == _ammo:
		return
	var grew := n > _ammo
	_ammo = n
	for k in AMMO_MAX:
		_want[k] = k < n
	if grew:
		TjFx.pulse(self, _mat, 0.35, 0.2)


func ammo() -> int:
	return _ammo


## 展开量：0 收、1 展开（悬停）、span = 觉醒天翼再放大
func set_open(k: float, span := 1.0) -> void:
	_open_want = clampf(k, 0.0, 1.0)
	_span = span


## 悬停中一直扇
func set_beat(on: bool) -> void:
	_beat = on


## 扇一下
func flap(k := 1.0) -> void:
	_flap = maxf(_flap, k)


## 临时姿势：kind "line"（翼收成一线：Z 瞄准）· "flare"（往后收再猛张：E）· "spread"（全张：R / 终结）
func pose_fx(kind: String, dur: float) -> void:
	match kind:
		"line":
			_pose_k = -0.4
		"flare":
			_pose_k = 1.35
		"spread":
			_pose_k = 1.2
	_pose_t = maxf(dur, 0.05)
	TjFx.pulse(self, _mat, 0.5, 0.25)


## 拔剑到右手（true）/ 收回腰间（false）
func draw_sword(on: bool) -> void:
	if on == _drawn or not is_instance_valid(_sword):
		return
	_drawn = on
	var hand := hero.get("hand_r") as Node3D
	if on and hand != null:
		_sword.reparent(hand, false)
		_sword.transform = Transform3D(Basis.IDENTITY, Vector3(0.0, -_hand_len * 0.4, 0.0))
		TjFx.pulse(self, _smat, 0.8, 0.3)
	else:
		var upper := hero.get("upper") as Node3D
		_sword.reparent(upper if upper != null else hero, false)
		_sheath()


func _sheath() -> void:
	if is_instance_valid(_sword):
		# 剑尖朝下偏后、略往外斜
		_sword.transform = Transform3D(Basis.from_euler(Vector3(-0.55, 0.0, -0.28)), _hip)


## 翼尖（世界坐标）：side 0 左 / 1 右 —— 翎从这里出手
func tip_pos(side: int) -> Vector3:
	var k := clampi(side, 0, 1)
	if k < _feathers.size():
		var f := _feathers[k] as MeshInstance3D
		if is_instance_valid(f) and f.is_inside_tree():
			return f.global_transform * Vector3(0, 0, -0.85)
	return hero.global_position + Vector3.UP * 1.3 if is_instance_valid(hero) else global_position


func detach(fade := 0.25) -> void:
	if _dying:
		return
	_dying = true
	name = NODE_NAME + "_out"
	# 散成羽片飘落
	if TjFx.ok() and is_instance_valid(hero) and hero.is_inside_tree():
		TjFx.feather_chips(hero.global_position + Vector3.UP * 1.4, 6 if not Vfx.lite else 3, aw, 2.2)
	var tw := create_tween()
	tw.tween_method(func(f: float) -> void:
		TjFx.set_fade(_mat, f)
		TjFx.set_fade(_smat, f), 1.0, 0.0, maxf(fade, 0.01))
	tw.tween_callback(queue_free)


# ---------- 描边（照 yl_body：觉醒描边在的时候让给它）----------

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
	hero.call("set_outline", k, LINE_COL_AW if aw else LINE_COL)


# ---------- 每帧 ----------

func _process(dt: float) -> void:
	if not is_instance_valid(hero) or not hero.is_inside_tree():
		queue_free()
		return
	_t += dt
	_born = minf(_born + dt * 2.2, 1.0)
	if _awake_line_busy():
		_line_set = -1.0
	else:
		_set_line(0.0 if _dying else OUTLINE_K * _born)
	_pose_t = maxf(_pose_t - dt, 0.0)
	var want := _open_want
	if _pose_t > 0.0:
		want = _pose_k
	_open = lerpf(_open, want, 1.0 - exp(-(14.0 if _pose_t > 0.0 else 7.0) * dt))
	_flap = maxf(_flap - dt * 3.0, 0.0)
	if _beat:
		_beat_ph += dt * 6.5
		# 悬停扇翼：每扇一下脚下一小圈平躺波动 + 两片羽片（本机 / 远端都画）
		if _beat_ph >= _next_flap:
			_next_flap = _beat_ph + TAU
			TjFx.flap(hero.global_position + Vector3.UP * 1.2, aw)
	var flap_a := sin(_t * 26.0) * 0.45 * _flap + (sin(_beat_ph) * 0.32 if _beat else 0.0) + sin(_t * 1.6) * 0.04
	var o := clampf(_open, -0.4, 1.4)
	var ok := clampf(o, 0.0, 1.0)
	var span := lerpf(1.0, _span, ok)
	var wrist := WRIST_FOLD.lerp(WRIST_OPEN, ok) * span
	if o < 0.0:
		wrist = WRIST_FOLD.lerp(Vector3(0.12, 0.2, 0.55), -o / 0.4)
	elif o > 1.0:
		wrist = WRIST_OPEN * span + Vector3(0.0, 0.12, -0.12) * (o - 1.0) / 0.4
	for side in 2:
		var sx := -1.0 if side == 0 else 1.0
		var pv := _pivots[side] as Node3D
		if not is_instance_valid(pv):
			continue
		# 扇：整只翼绕背后的轴（Z）上下摆
		pv.transform = Transform3D(Basis(Vector3(0, 0, 1), -sx * flap_a * (0.4 + 0.6 * ok)), _back + Vector3(sx * 0.1, 0.0, 0.0))
		var arm := _arms[side] as MeshInstance3D
		var w := Vector3(wrist.x * sx, wrist.y, wrist.z)
		var al := w.length()
		if is_instance_valid(arm) and al > 0.01:
			arm.transform = Transform3D(TjFx.dir_basis(w / al, Vector3(0, 0, 1)).scaled(Vector3(1.0, 1.0, al)), Vector3.ZERO)
			arm.scale = arm.scale * maxf(_born, 0.05)
		for i in N_SIDE:
			var k := 2 * i + side
			var f := _feathers[k] as MeshInstance3D
			if not is_instance_valid(f):
				continue
			_vis[k] = move_toward(float(_vis[k]), 1.0 if bool(_want[k]) else 0.0, dt * (5.0 if bool(_want[k]) else 9.0))
			var v := float(_vis[k]) * maxf(_born, 0.0)
			# 长出来带一点回弹：v 在 0.6~1 之间多鼓 10%
			var pop := v * (1.0 + 0.12 * sin(clampf(v, 0.0, 1.0) * PI))
			f.visible = v > 0.02
			if not f.visible:
				continue
			var a := deg_to_rad(float(ANG[i]))
			var d_open := Vector3(sx * cos(a), sin(a), 0.12)
			var fa := deg_to_rad(float(FOLD_ANG[i]))
			var d_fold := Vector3(sx * cos(fa) * FOLD_OUT, sin(fa), FOLD_BACK)
			var dd := d_fold.lerp(d_open, ok)
			if o < 0.0:
				dd = d_fold.lerp(Vector3(sx * 0.05, -0.25, 1.0), -o / 0.4)
			elif o > 1.0:
				dd = d_open.rotated(Vector3(0, 0, 1), sx * 0.25 * (o - 1.0) / 0.4)
			dd = dd.normalized()
			var anchor := w * float(U[i])
			var L := float(LEN[i]) * span * pop
			f.transform = Transform3D(TjFx.dir_basis(dd, Vector3(0, 0, 1)).scaled(Vector3(1.15 * pop, 1.15 * pop, L)), anchor)
	# 腰间的剑穗跟着身子晃
	if is_instance_valid(_tassel):
		_tassel.rotation = Vector3(sin(_t * 3.1) * 0.25 + _flap * 0.4, 0.0, sin(_t * 2.3) * 0.2)
