extends Node3D
## 沧海明珠的常驻外形（身份证；6 米外一眼看出开了传承）。挂在 VoxelHero 下（名 CmBody），本机主角（kit 的 on_fruit_begin）
## 和联机木偶（look_canghai_mingzhu.attach_half）同一套。用户 12-02「不要用实体建模，都用虚影」→ 身上没有实心件：
##   · 明珠：一颗 0.5 米的珍珠（cm_pearl 三道硬色阶光泽 + 墨线）腰高绕身慢转（半径 1 米），外面一圈细水环；涨潮珍珠白、落潮转深海蓝（潮相第二个读法）
##   · 潮环：脚下（空战中身下 1 米）一圈 3 米的动漫水环（飞瀑的 fn_water：实心海蓝 + 白速度线 + 墨边）+ 一圈锯齿白浪尖 ——
##     涨潮环往外鼓、浪尖往外翻、往外流；落潮环往里收、浪尖压低、往里转（转得快、颜色压深）；潮转前 0.3 秒整圈一闪（提示潮转窗口）
##   · 身上一串串往上冒的小水泡（cm_pearl 水泡壁，0.15~0.3 米），每秒 2~3 个
##   · 身上一圈海蓝描边（VoxelHero.set_outline，觉醒描边在的时候让给它）
## 本机 kit 每帧 set_tide(相, 这一相已过秒数)；远端按 FX_TIDE 校正、自己按 3 秒走。觉醒 set_aw → 夜海色。故意不写 class_name。

const CmFx := preload("res://scripts/inherit/canghai_mingzhu/cm_fx.gd")
const FnFx := preload("res://scripts/inherit/feipu_ningshuang/fn_fx.gd")

const NODE_NAME := "CmBody"
const TIDE_T := 3.0
const ORB_R := 1.0
const ORB_SIZE := 0.5
const RING_R := 1.5             # 潮环半径（米）
const OUTLINE_K := 0.45

var hero: Node3D = null
var aw := false
var tide := 0                   # 0 涨 · 1 落
var tide_t := 0.0               # 这一相已过多久
var orb_hidden := 0.0           # 明珠扔出去了：这么久不画（秒）
var _t := 0.0
var _born := 0.0
var _dying := false
var _fade := 1.0
var _flare := 0.0
var _orb: MeshInstance3D = null
var _orb_m: ShaderMaterial = null
var _orb_ring: MeshInstance3D = null
var _ring_root: Node3D = null
var _ring: MeshInstance3D = null
var _ring_m: ShaderMaterial = null
var _crest: MeshInstance3D = null
var _crest_m: ShaderMaterial = null
var _bub_m: ShaderMaterial = null
var _bub_t := 0.0
var _k_out := 1.0               # 潮环鼓 / 收（平滑）
var _line_set := -1.0
var _owner_wr: WeakRef = null
var bubbles_n := 0              # 自检


static func attach(h: Node3D, aw_on: bool) -> Node3D:
	if h == null or not is_instance_valid(h):
		return null
	var old := of(h)
	if old != null:
		old.call("set_aw", aw_on)
		return old
	var me: Node3D = (load("res://scripts/inherit/canghai_mingzhu/cm_body.gd") as GDScript).new()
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
	_orb_m = CmFx.pearl_mat(aw, 0, 0.0)
	_orb = CmFx._mi(CmFx.sphere(), _orb_m)
	add_child(_orb)
	_orb.top_level = true
	var wm := CmFx.water_mat(aw, 0.0, 6.0)
	_orb_ring = CmFx._mi(FnFx.ring(0.48, 0.07), wm)
	add_child(_orb_ring)
	_orb_ring.top_level = true
	_ring_root = Node3D.new()
	add_child(_ring_root)
	_ring_root.top_level = true
	_ring_m = CmFx.water_mat(aw, 0.0, 3.0)
	_ring_m.set_shader_parameter("lines", 5.0)
	_ring = CmFx._mi(FnFx.ring(RING_R, 0.36), _ring_m)
	_ring_root.add_child(_ring)
	_crest_m = CmFx.water_mat(aw, 0.0, 4.0, true)
	_crest_m.set_shader_parameter("jag", 0.0)
	_crest = CmFx._mi(FnFx.crown(RING_R, 0.55, 14, 3), _crest_m)
	_ring_root.add_child(_crest)
	_bub_m = CmFx.pearl_mat(aw, 1, 0.0)
	_find_owner()


func _exit_tree() -> void:
	_set_line(0.0)


func set_aw(on: bool) -> void:
	if aw == on:
		return
	aw = on
	CmFx.set_pearl_pal(_orb_m, on)
	CmFx.set_pearl_pal(_bub_m, on)
	CmFx.set_water_pal(_ring_m, on)
	CmFx.set_water_pal(_crest_m, on)
	CmFx.set_water_pal(_orb_ring.material_override as ShaderMaterial, on)
	_line_set = -1.0


func set_tide(phase: int, t_in: float) -> void:
	if phase != tide:
		_flare = 1.0
	tide = phase
	tide_t = t_in


func flare(v := 1.0) -> void:
	_flare = maxf(_flare, v)


func hide_orb(sec: float) -> void:
	orb_hidden = maxf(orb_hidden, sec)


func orb_pos() -> Vector3:
	return _orb.global_position if _orb != null else global_position


func detach(fade := 0.3) -> void:
	if _dying:
		return
	_dying = true
	name = NODE_NAME + "_x"
	_set_line(0.0)
	if CmFx.ok() and is_instance_valid(hero):
		var c := hero.global_position + Vector3.UP * 1.0
		var g := CmFx.ground(c)
		CmFx.foam_ring(g if c.y - g.y < 3.0 else c - Vector3.UP, 1.0, 3.0, 0.35, aw)
	var tw := create_tween()
	tw.tween_property(self, "_fade", 0.0, maxf(fade, 0.05))
	tw.tween_callback(queue_free)


func _facing() -> Vector3:
	var v := hero.get_parent() as Node3D
	var f := -(v.global_basis.z if v != null else hero.global_basis.z)
	f.y = 0.0
	return f.normalized() if f.length_squared() > 1e-4 else Vector3.FORWARD


func _tick_orb(dt: float) -> void:
	var hy := hero.global_basis.y.length()
	var vis := not _dying and hero.is_visible_in_tree() and orb_hidden <= 0.0
	orb_hidden = maxf(orb_hidden - dt, 0.0)
	var grow := minf(_born * 2.0, 1.0) * _fade
	var c := hero.global_position + Vector3.UP * 1.0 * hy
	var a := _t * 1.2
	# 斜着的一圈：朝人前方压低、身后抬高（从身后看两边都露得出来）
	var f := _facing()
	var side := f.cross(Vector3.UP).normalized()
	var o := (side * cos(a) + f * sin(a)) * ORB_R * hy
	var at := c + o + Vector3.UP * (-0.25 * sin(a)) * hy
	_orb.visible = vis and grow > 0.02
	_orb_ring.visible = _orb.visible
	_orb.global_position = at
	_orb.scale = Vector3.ONE * ORB_SIZE * hy * grow * (1.0 + 0.3 * _flare)
	_orb_m.set_shader_parameter("tint", lerpf(float(_orb_m.get_shader_parameter("tint")), 0.75 if tide == 1 else 0.0, 1.0 - exp(-5.0 * dt)))
	_orb_m.set_shader_parameter("flash", _flare * 0.8)
	_orb_ring.global_transform = Transform3D(Basis(Vector3.RIGHT, 1.2 + 0.3 * sin(_t)).rotated(Vector3.UP, _t * 2.0).scaled(Vector3.ONE * hy * grow * (1.0 + 0.3 * _flare)), at)


func _tick_ring(dt: float) -> void:
	var hy := hero.global_basis.y.length()
	var vis := not _dying and hero.is_visible_in_tree()
	var grow := minf(_born * 2.0, 1.0) * _fade
	var p := hero.global_position
	var g := CmFx.ground(p)
	var at := g + Vector3.UP * 0.07 if p.y - g.y < 2.2 else p - Vector3.UP * 0.9 * hy
	_ring_root.visible = vis and grow > 0.02
	var out_t := 1.18 if tide == 0 else 0.72
	_k_out = lerpf(_k_out, out_t, 1.0 - exp(-4.0 * dt))
	var warn := tide_t > TIDE_T - 0.3
	var blink := 1.0 + (0.12 * sin(_t * 40.0) if warn else 0.0)
	_ring_root.global_transform = Transform3D(Basis(Vector3.UP, _t * (0.4 if tide == 0 else -1.6)).scaled(Vector3(_k_out, 1.0, _k_out) * hy * grow * blink), at)
	# 涨：浪尖高、往外流；落：浪尖压低、往里转（水流反过来）
	_crest.scale = Vector3(1.0, lerpf(_crest.scale.y, 1.0 if tide == 0 else 0.3, 1.0 - exp(-6.0 * dt)), 1.0)
	_ring_m.set_shader_parameter("flow", 3.0 if tide == 0 else -6.0)
	_ring_m.set_shader_parameter("flash", (0.6 if warn and fmod(_t, 0.12) < 0.06 else 0.0) + _flare * 0.5)
	_crest_m.set_shader_parameter("flash", 0.5 if warn and fmod(_t, 0.12) < 0.06 else 0.0)


func _tick_bubbles(dt: float) -> void:
	if _dying or not hero.is_visible_in_tree() or not CmFx.ok():
		return
	_bub_t -= dt
	if _bub_t > 0.0:
		return
	_bub_t = randf_range(0.3, 0.45) * (1.6 if Vfx.lite else 1.0)
	var hy := hero.global_basis.y.length()
	var s := randf_range(0.15, 0.3) * hy
	var mi := CmFx._mi(CmFx.sphere(), _bub_m)
	Vfx.root.add_child(mi)
	var o := Vector3(randf_range(-0.5, 0.5), randf_range(0.2, 1.2), randf_range(-0.5, 0.5)) * hy
	mi.global_position = hero.global_position + o
	mi.scale = Vector3.ONE * s * 0.4
	bubbles_n += 1
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * s, 0.2)
	tw.tween_property(mi, "global_position", mi.global_position + Vector3(randf_range(-0.2, 0.2), 1.6, randf_range(-0.2, 0.2)) * hy, 1.1).set_ease(Tween.EASE_IN)
	tw.chain().tween_property(mi, "scale", Vector3.ONE * s * 1.3, 0.08)
	tw.chain().tween_callback(mi.queue_free)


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
	hero.call("set_outline", k, (CmFx.pal(aw)["main"] as Color))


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
	tide_t += dt
	if tide_t >= TIDE_T:
		# 远端没收到校正就自己翻（本机 kit 每帧会 set_tide 盖掉）
		tide_t -= TIDE_T
		tide = 1 - tide
		_flare = 1.0
	_tick_orb(dt)
	_tick_ring(dt)
	_tick_bubbles(dt)
	_tick_line()
