extends Node3D
## 金芒破邪（2026-12-02；设计 _tasks/inherit/jinmang_poxie/DESIGN.md 第二节）的常驻外形 —— 身份证：背后一面七芒星盘，额前一枚小星，手边浮着两张符。
## 挂在 VoxelHero 下（名 JpBody），本机主角 / 联机木偶同一套：
##   · 背后星盘：1.2 米的七芒星（符纸黄 + 朱砂符文一圈 + 墨线，七个星尖白芒）挂在 upper 背后、立着慢转；点星中（set_paint）转快、鼓亮
##   · 额前星印：0.18 米的小七芒星（发光）挂在 head 前面
##   · 两张黄符（0.4 米，朱砂一竖一横）浮在左右手边、上下飘；出招时 burn() 燃成光（缩没再长回来）
##   · 身上一圈淡金白描边（觉醒描边在的时候让给它）
## 觉醒：set_aw(true) 换日曜（白炽 + 青边）。故意不写 class_name。

const JpFx := preload("res://scripts/inherit/jinmang_poxie/jp_fx.gd")
const DragonBody := preload("res://scripts/heroes/dragon_body.gd")

const NODE_NAME := "JpBody"
const GROUP := "jp26_body"
const DISC_R := 0.7
const OUTLINE_K := 0.5
const LINE_COL := Color(1.0, 0.9, 0.62)
const LINE_COL_AW := Color(0.7, 0.95, 1.0)

var hero: Node3D = null
var aw := false
var _mat: ShaderMaterial = null
var _disc: MeshInstance3D = null
var _brow: MeshInstance3D = null
var _tals: Array = []
var _tal_k: Array = [1.0, 1.0]
var _spin := 0.0
var _paint := false
var _t := 0.0
var _born := 0.0
var _dying := false
var _line_set := -1.0
var _owner_wr: WeakRef = null
var _back := Vector3(0.0, 0.3, 0.2)


static func attach(h: Node3D, aw_on: bool) -> Node3D:
	if h == null or not is_instance_valid(h):
		return null
	var old := of(h)
	if old != null:
		old.call("set_aw", aw_on)
		return old
	var me: Node3D = (load("res://scripts/inherit/jinmang_poxie/jp_body.gd") as GDScript).new()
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
	_mat = JpFx.mat(aw, 0.016)
	var m: Dictionary = DragonBody._metrics(hero)
	var ub: AABB = m["upper"]
	var hb: AABB = m["head"]
	var upper := hero.get("upper") as Node3D
	var head := hero.get("head") as Node3D
	_back = Vector3(0.0, ub.end.y + 0.05, ub.end.z + 0.16)
	_disc = MeshInstance3D.new()
	_disc.name = "JpDisc"
	_disc.mesh = JpFx.star7_mesh()
	_disc.material_override = _mat
	_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(upper if upper != null else hero).add_child(_disc)
	if upper == null:
		_back = Vector3(0.0, 1.45, 0.3)
	_brow = MeshInstance3D.new()
	_brow.name = "JpBrow"
	_brow.mesh = JpFx.star7_mesh()
	_brow.material_override = _mat
	_brow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if head != null:
		head.add_child(_brow)
		_brow.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5).scaled(Vector3.ONE * 0.11), Vector3(0.0, hb.position.y + hb.size.y * 0.66, hb.position.z - 0.03))
	else:
		hero.add_child(_brow)
		_brow.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5).scaled(Vector3.ONE * 0.11), Vector3(0.0, 1.75, -0.32))
	for i in 2:
		var tl := MeshInstance3D.new()
		tl.mesh = JpFx.talisman_mesh()
		tl.material_override = JpFx.shared_mat(aw, "t")
		tl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tl.top_level = true
		add_child(tl)
		_tals.append(tl)
	JpFx.pulse(self, _mat, 0.7, 0.4)
	_find_owner()


func _exit_tree() -> void:
	_set_line(0.0)
	for n: Variant in [_disc, _brow]:
		if n != null and is_instance_valid(n):
			(n as Node).queue_free()


# ---------- 给 kit / look 的接口 ----------

func set_aw(on: bool) -> void:
	if on == aw:
		return
	aw = on
	JpFx.apply_pal(_mat, aw)
	for tl: Variant in _tals:
		if is_instance_valid(tl):
			(tl as MeshInstance3D).material_override = JpFx.shared_mat(aw, "t")
	JpFx.pulse(self, _mat, 0.6, 0.3)
	_line_set = -1.0


## 点星中：星盘转快、额前星鼓亮
func set_paint(on: bool) -> void:
	if on and not _paint:
		JpFx.pulse(self, _mat, 0.5, 0.25)
	_paint = on


## 一张符燃成光（side 0 左 / 1 右；-1 = 两张）
func burn(side := -1) -> void:
	for i in 2:
		if side >= 0 and i != side:
			continue
		_tal_k[i] = 0.0
		var tl := _tals[i] as MeshInstance3D
		if is_instance_valid(tl) and JpFx.ok():
			JpFx.needles(tl.global_position, Vector3.UP, 1, aw, 1.2, 0.25, 0.05, 8)


## 星盘的七个星尖（世界坐标）：星芒从这里出手
func tips() -> Array:
	var out: Array = []
	if not is_instance_valid(_disc) or not _disc.is_inside_tree():
		return out
	for k in 7:
		var a := TAU * float(k) / 7.0 - PI * 0.5
		out.append(_disc.global_transform * Vector3(cos(a), 0.0, sin(a)))
	return out


func detach(fade := 0.25) -> void:
	if _dying:
		return
	_dying = true
	name = NODE_NAME + "_out"
	var tw := create_tween()
	tw.set_parallel(true)
	if is_instance_valid(_disc):
		tw.tween_property(_disc, "scale", Vector3.ONE * 0.02, maxf(fade, 0.05)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_method(func(f: float) -> void: JpFx.set_fade(_mat, f), 1.0, 0.0, maxf(fade, 0.01))
	tw.chain().tween_callback(queue_free)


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
	hero.call("set_outline", k, LINE_COL_AW if aw else LINE_COL)


# ---------- 每帧 ----------

func _process(dt: float) -> void:
	if not is_instance_valid(hero) or not hero.is_inside_tree():
		queue_free()
		return
	_t += dt
	_born = minf(_born + dt * 2.0, 1.0)
	if _awake_line_busy():
		_line_set = -1.0
	else:
		_set_line(0.0 if _dying else OUTLINE_K * _born)
	if _dying:
		return
	_spin += dt * (4.5 if _paint else 0.7)
	var vis: Variant = hero.get_parent()
	var f := Vector3.FORWARD
	if vis is Node3D:
		f = -(vis as Node3D).global_basis.z
		f.y = 0.0
		f = f.normalized() if f.length_squared() > 1e-4 else Vector3.FORWARD
	if is_instance_valid(_disc):
		var pop := maxf(_born, 0.02) * (1.0 + 0.05 * sin(_t * 3.0))
		# 立着贴在背后（法线朝后），绕自己的法线转。位置跟 upper 走、朝向只跟人的朝向：
		# 点星那个前倾的姿势里 upper 往前趴，星盘跟着躺平 = 从身后看成一条线（走查逐帧里点星时星盘没了）
		var up_n := _disc.get_parent() as Node3D
		var sc := up_n.global_basis.get_scale().x if up_n != null else 1.0
		var wp := up_n.global_transform * _back if up_n != null else hero.global_position + _back
		var yb := Basis(Vector3.UP, atan2(-f.x, -f.z))
		_disc.global_transform = Transform3D(yb * Basis(Vector3(0, 0, 1), _spin) * Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3.ONE * DISC_R * pop * sc), wp)
	if is_instance_valid(_brow):
		_brow.scale = Vector3.ONE * 0.11 * (1.25 if _paint else 1.0) * maxf(_born, 0.02)
	# 两张符：左右手边浮着、上下飘、朝着人身外侧
	var side := f.cross(Vector3.UP).normalized()
	for i in _tals.size():
		var tl := _tals[i] as MeshInstance3D
		if not is_instance_valid(tl):
			continue
		_tal_k[i] = minf(float(_tal_k[i]) + dt * 1.8, 1.0)
		var sg := -1.0 if i == 0 else 1.0
		var p := hero.global_position + Vector3.UP * (1.3 + 0.1 * sin(_t * 2.2 + float(i) * 2.0)) + side * sg * 0.75 + f * 0.2
		var b := Basis.looking_at(-side * sg, Vector3.UP).rotated(Vector3.UP, sin(_t * 1.7 + float(i)) * 0.3)
		tl.global_transform = Transform3D(b.scaled(Vector3.ONE * 0.42 * maxf(float(_tal_k[i]) * _born, 0.02)), p)
