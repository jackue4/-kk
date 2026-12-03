extends Node3D
## 上古传承「琉璃护体」的常驻外形（2026-12-02；设计 DESIGN.md 第二节）—— 吃下去那一刻左臂长出一面晶盾。
## 挂在 VoxelHero 下（名 LhShield），本机主角（kit 的 on_fruit_begin）和联机木偶（look_liuli_huti.attach_half）同一套：
##   · 晶盾：左前臂一面 0.8 × 1.1 米的六边形切面晶盾（银框 + 四色棱彩边 + 盾心菱形晶核），挂 fore_l，盾面朝小臂外侧；
##     长出来 = 一块块切面弹出来（逐片 0.04 秒错开）；raise(k)：M1 / 护体时盾举到身前（绕小臂转一点、放大一点）
##   · 晶甲：双肩 + 胸前三片尖晶（0.3 米，棱彩尖）
##   · 身边两片小镜（0.35 米）慢转：「还能放几面镜」的读数（set_minis(n)：放出去一面、身边就少一片）
##   · 金身（set_shell(on)）：全身罩上八块大切面晶壳（肩 / 胸 / 背 / 小臂 / 大腿），硬边实心，人从缝里看得见
##   · 身上一圈浅蓝白描边（VoxelHero.set_outline；觉醒描边在的时候让给它）
## 觉醒：set_aw(true) 换墨琉璃（烟晶黑 + 更饱和的棱彩）。只管画；释放时把描边还回去。故意不写 class_name。

const LhFx := preload("res://scripts/inherit/liuli_huti/lh_fx.gd")
const DragonBody := preload("res://scripts/heroes/dragon_body.gd")

const NODE_NAME := "LhShield"
const GROUP := "lh17_shield"
const SHIELD_K := 1.3          # 盾放大（6 米外读得出：约 1.0 × 1.4 米）
const OUTLINE_K := 0.5
const LINE_COL := Color(0.72, 0.9, 1.0)
const LINE_COL_AW := Color(0.62, 0.5, 0.95)

var hero: Node3D = null
var aw := false
var minis := 2
var _ms: Array = []
var _shield: Node3D = null
var _pivot: Node3D = null
var _armor: Array = []
var _mini_nodes: Array = []
var _shell: Array = []
var _shell_on := false
var _raise := 0.0
var _raise_want := 0.0
var _t := 0.0
var _born := 0.0
var _dying := false
var _line_set := -1.0
var _owner_wr: WeakRef = null


static func attach(h: Node3D, aw_on: bool) -> Node3D:
	if h == null or not is_instance_valid(h):
		return null
	var old := of(h)
	if old != null:
		old.call("set_aw", aw_on)
		return old
	var me: Node3D = (load("res://scripts/inherit/liuli_huti/lh_shield.gd") as GDScript).new()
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


static func near(pos: Vector3, within: float) -> Node3D:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return null
	var best: Node3D = null
	var bd := within
	for n: Node in Vfx.root.get_tree().get_nodes_in_group(GROUP):
		if not (n is Node3D) or not is_instance_valid(n) or bool(n.get("_dying")):
			continue
		var d := ((n as Node3D).global_position + Vector3.UP * 1.0).distance_to(pos)
		if d < bd:
			bd = d
			best = n as Node3D
	return best


func _ready() -> void:
	add_to_group(GROUP)
	_ms = LhFx.mats(aw, 0.016)
	_build_shield()
	_build_armor()
	_build_minis()
	LhFx.pulse(self, _ms, 0.8, 0.45)
	_find_owner()


func _exit_tree() -> void:
	_set_line(0.0)
	if is_instance_valid(_pivot):
		_pivot.queue_free()
	for a: Variant in _armor:
		if is_instance_valid(a):
			(a as Node).queue_free()
	for s: Variant in _shell:
		if is_instance_valid(s):
			(s as Node).queue_free()


func _build_shield() -> void:
	var joint := hero.get("fore_l") as Node3D
	_pivot = Node3D.new()
	_pivot.name = "LhShieldPivot"
	if joint == null:
		joint = hero
		_pivot.position = Vector3(-0.5, 0.9, -0.2)
	else:
		_pivot.position = Vector3(-0.06, -0.12, -0.08)
	joint.add_child(_pivot)
	_shield = LhFx.build(LhFx.shield_mesh(), _ms, _pivot)
	# 盾不跟小臂的转角（那样从身后看多半是侧着的一条）：每帧按人的朝向摆 —— 跟着小臂走，放下时盾面朝左后（镜头里是一整面六边形），举起来朝前
	_shield.top_level = true
	_pivot.scale = Vector3.ONE * 0.05
	var tw := _pivot.create_tween()
	tw.tween_property(_pivot, "scale", Vector3.ONE * SHIELD_K, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## 晶甲：两肩 + 胸前三根尖晶（挂 upper）
func _build_armor() -> void:
	var up := hero.get("upper") as Node3D
	if up == null:
		return
	var m: Dictionary = DragonBody._metrics(hero)
	var ub: AABB = m["upper"]
	var top := ub.position.y + ub.size.y
	var specs := [[Vector3(ub.position.x - 0.02, top - 0.02, 0.0), Vector3(-0.9, 0.55, 0.0), 0.42],
		[Vector3(ub.end.x + 0.02, top - 0.02, 0.0), Vector3(0.9, 0.55, 0.0), 0.42],
		[Vector3(0.0, top * 0.6, ub.position.z - 0.02), Vector3(0.0, 0.35, -1.0), 0.3]]
	var k := 0
	for sp: Array in specs:
		var n := LhFx.build(LhFx.shard_mesh(), _ms, up)
		n.position = sp[0]
		var d: Vector3 = (sp[1] as Vector3).normalized()
		n.basis = Basis(Quaternion(Vector3.UP, d)).scaled(Vector3.ONE * float(sp[2]))
		var s0 := n.scale
		n.scale = s0 * 0.05
		var tw := n.create_tween()
		tw.tween_interval(0.06 * float(k))
		tw.tween_property(n, "scale", s0, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_armor.append(n)
		k += 1


func _build_minis() -> void:
	for i in 4:
		var n := LhFx.build(LhFx.mini_mesh(), _ms, self, Vector3.ONE * 1.15)
		n.top_level = true
		n.visible = i < minis
		_mini_nodes.append(n)


## 金身晶壳：肩 / 胸 / 背 / 小臂 / 大腿八块大切面（挂在各关节上，跟着动）
func set_shell(on: bool) -> void:
	if on == _shell_on:
		return
	_shell_on = on
	if not on:
		for s: Variant in _shell:
			if is_instance_valid(s):
				var sn := s as Node3D
				var tw := sn.create_tween()
				tw.tween_property(sn, "scale", sn.scale * 1.3, 0.12)
				tw.tween_callback(sn.queue_free)
		_shell.clear()
		return
	var up := hero.get("upper") as Node3D
	var specs: Array = []
	if up != null:
		specs.append([up, Vector3(0.0, 0.2, -0.2), Vector3(0, 0.4, -1), 0.95])
		specs.append([up, Vector3(0.0, 0.2, 0.22), Vector3(0, 0.4, 1), 0.95])
		specs.append([up, Vector3(-0.3, 0.38, 0.0), Vector3(-1, 0.6, 0), 0.8])
		specs.append([up, Vector3(0.3, 0.38, 0.0), Vector3(1, 0.6, 0), 0.8])
	for jn: String in ["fore_l", "fore_r", "shin_l", "shin_r"]:
		var j := hero.get(jn) as Node3D
		if j != null:
			specs.append([j, Vector3(0.0, -0.1, -0.08), Vector3(0, -0.4, -1), 0.7])
	var k := 0
	for sp: Array in specs:
		var n := LhFx.build(LhFx.shard_mesh(), _ms, sp[0] as Node3D)
		n.position = sp[1]
		var d: Vector3 = (sp[2] as Vector3).normalized()
		var s0 := Vector3(1.4, 1.0, 1.4) * float(sp[3])
		n.basis = Basis(Quaternion(Vector3.UP, d)).scaled(s0)
		n.scale = s0 * 0.05
		var tw2 := n.create_tween()
		tw2.tween_interval(0.025 * float(k))
		tw2.tween_property(n, "scale", s0, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_shell.append(n)
		k += 1
	LhFx.pulse(self, _ms, 0.6, 0.3)


# ---------- 给 kit / look 的接口 ----------

func set_aw(on: bool) -> void:
	if on == aw:
		return
	aw = on
	LhFx.apply_mats(_ms, aw)
	LhFx.pulse(self, _ms, 0.7, 0.35)
	_line_set = -1.0


func set_minis(n: int) -> void:
	minis = clampi(n, 0, 4)


## 盾举到身前（M1 / 护体），停手自己放下
func raise(k := 1.0) -> void:
	_raise_want = clampf(k, 0.0, 1.0)


func flash(k := 1.0) -> void:
	LhFx.pulse(self, _ms, 0.6 * k, 0.18)


## 盾心在哪（世界）：棱光弹 / 光束从这里出
func core_pos() -> Vector3:
	if is_instance_valid(_shield) and _shield.is_inside_tree():
		return _shield.global_position
	return hero.global_position + Vector3.UP * 1.1 if is_instance_valid(hero) else global_position


func detach(fade := 0.25) -> void:
	if _dying:
		return
	_dying = true
	name = NODE_NAME + "_out"
	if LhFx.ok():
		LhFx.shatter(core_pos(), 1.4, aw)
	var tw := create_tween()
	tw.tween_method(func(f: float) -> void: LhFx.fade_all(_ms, f), 1.0, 0.0, maxf(fade, 0.01))
	tw.tween_callback(queue_free)


# ---------- 描边（觉醒描边在的时候让给它）----------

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
	_born = minf(_born + dt * 2.4, 1.0)
	if _awake_line_busy():
		_line_set = -1.0
	else:
		_set_line(0.0 if _dying else OUTLINE_K * _born)
	# 盾：举起 = 绕小臂转到身前、放大一点；放下慢慢回
	_raise = move_toward(_raise, _raise_want, dt * (10.0 if _raise_want > _raise else 3.0))
	_raise_want = maxf(_raise_want - dt * 2.0, 0.0)
	if is_instance_valid(_shield) and is_instance_valid(_pivot) and _pivot.is_inside_tree():
		var hf := -hero.global_basis.z
		hf.y = 0.0
		hf = hf.normalized() if hf.length_squared() > 1e-4 else Vector3.FORWARD
		var left := Vector3.UP.cross(hf).normalized()
		var face := (-hf * 0.75 + left * 0.66).normalized().lerp(hf, _raise).normalized()
		var p := _pivot.global_position + left * 0.16 * (1.0 - _raise) + hf * 0.25 * _raise
		var k := _pivot.scale.x * (1.0 + 0.12 * _raise)
		_shield.global_transform = Transform3D(Basis.looking_at(-face, Vector3.UP).rotated(face, 0.12 * _raise).scaled(Vector3.ONE * maxf(k, 0.01)), p)
	# 小镜：身边两片（觉醒四片）慢转，放出去几面就少几片
	var c := hero.global_position + Vector3.UP * 1.15
	var shown := 0
	for i in _mini_nodes.size():
		var mn := _mini_nodes[i] as Node3D
		if not is_instance_valid(mn):
			continue
		var on := i < minis and not _dying
		mn.visible = on
		if not on:
			continue
		var a := _t * 1.1 + TAU * float(i) / float(maxi(minis, 1))
		var p := c + Vector3(cos(a) * 1.05, 0.18 * sin(_t * 2.0 + float(i)), sin(a) * 1.05) * maxf(_born, 0.05)
		mn.global_transform = Transform3D(Basis(Vector3.UP, -a + PI * 0.5).scaled(Vector3.ONE * 1.15 * maxf(_born, 0.05)), p)
		shown += 1
