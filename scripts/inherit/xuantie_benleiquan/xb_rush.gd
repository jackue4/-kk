extends Node3D
## 奔雷冲锋的拖尾（2026-12-02）：跟着冲锋的人（本机 = 主角；远端 = 发 FX_RUSH 那个人的木偶）跑，只管画 ——
##   每 0.04 秒一小段：速度线（白芯电青、长度按速度）+ 贴地时脚下两侧甩碎石 + 拳前一小道电弧（XbFx.rush_step）
##   每 5 米（手机 9 米）：一圈立着的破空 + 气浪弧 + 两侧尘浪（XbFx.rush_ring）
##   身后一条贴着人拖的电青丝带（Trail3D，MeshLib.trail_material，白芯 → 本色）
## stop() 收尾（撞停 / 冲完）；跟的人没了、或超过 max_t 秒自己收。远端的登记在 Vfx.root 的 meta "xb3_rush"（weakref），FX_RUSH_END 按位置找最近的那条。
## 故意不写 class_name。

const XbFx := preload("res://scripts/inherit/xuantie_benleiquan/xb_fx.gd")

var aw := false
var max_t := 3.6
var brace := false             # 远端的蹲身蓄力：不拖尾，每 0.12 秒往拳上收几道电（收到 FX_RUSH 就停）
var _who: WeakRef = null
var _t := 0.0
var _acc := 0.0
var _went := 0.0
var _ring_at := 2.5
var _last := Vector3.INF
var _dir := Vector3.FORWARD
var _spd := 0.0
var _trail: Node3D = null
var _fist: MeshInstance3D = null
var _fm: ShaderMaterial = null
const FIST_SIZE := 1.8
var _dead := false
var rings_n := 0


static func make(who: Node3D, aw_on: bool, secs: float, brace_on := false) -> Node3D:
	if not XbFx.ok() or who == null or not is_instance_valid(who):
		return null
	var me: Node3D = (load("res://scripts/inherit/xuantie_benleiquan/xb_rush.gd") as GDScript).new()
	me.set("aw", aw_on)
	me.set("max_t", secs)
	me.set("brace", brace_on)
	me.set("_who", weakref(who))
	Vfx.root.add_child(me)
	return me


static func remember(n: Node3D) -> void:
	if n == null or Vfx.root == null:
		return
	var arr: Array = Vfx.root.get_meta("xb3_rush") if Vfx.root.has_meta("xb3_rush") else []
	var keep: Array = []
	for wr: Variant in arr:
		var o: Variant = (wr as WeakRef).get_ref() if wr is WeakRef else null
		if o != null and is_instance_valid(o):
			keep.append(wr)
	keep.append(weakref(n))
	Vfx.root.set_meta("xb3_rush", keep)


static func nearest(p: Vector3, r: float) -> Node3D:
	if Vfx.root == null or not Vfx.root.has_meta("xb3_rush"):
		return null
	var best: Node3D = null
	var bd := r
	for wr: Variant in (Vfx.root.get_meta("xb3_rush") as Array):
		var o: Variant = (wr as WeakRef).get_ref() if wr is WeakRef else null
		if o == null or not is_instance_valid(o) or bool((o as Node).get("_dead")):
			continue
		var d := (o as Node3D).global_position.distance_to(p)
		if d < bd:
			bd = d
			best = o as Node3D
	return best


func _who_node() -> Node3D:
	var o: Variant = _who.get_ref() if _who != null else null
	if o != null and is_instance_valid(o) and o is Node3D:
		return o as Node3D
	return null


func _center(n: Node3D) -> Vector3:
	if n.has_method("center"):
		return n.call("center")
	return n.global_position + Vector3.UP * 1.0


func _ready() -> void:
	top_level = true
	var n := _who_node()
	if n != null:
		global_position = _center(n)
		_last = global_position
	if brace:
		return
	var p := XbFx.pal(aw)
	# 细、短（0.16 秒 ≈ 身后 5 米）：跟随镜头就在身后，粗而长的丝带会从人一直拖到镜头前，糊成一根青光柱
	var tr := Trail3D.new()
	tr.width = 0.3
	tr.lifetime = 0.16
	tr.min_px = 2.0
	tr.smooth = 1
	tr.taper = 1.3
	var wr: WeakRef = weakref(self)
	tr.point_fn = func() -> Vector3:
		var me: Variant = wr.get_ref()
		return (me as Node3D).global_position if me != null and is_instance_valid(me) else Vector3.ZERO
	tr.emitting = true
	tr.material_override = MeshLib.trail_material(p["accent"], p["glow"], 0, 1.25)
	Vfx.root.add_child(tr)
	_trail = tr
	# 前锋：一只 1.8 米的玄铁拳虚影顶在冲锋的人前面（同化龙召龙冲锋「一条龙压过来」的分量；跟随镜头在身后，拳要大过人身才露得出来）
	_fm = XbFx.ghost_mat(aw, FIST_SIZE, 0.45)
	_fist = MeshInstance3D.new()
	_fist.mesh = XbFx.gauntlet_mesh()
	_fist.material_override = _fm
	_fist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fist.extra_cull_margin = 3.0
	add_child(_fist)
	_fist.top_level = true
	_fist.scale = Vector3.ONE * 0.2


func stop() -> void:
	if _dead:
		return
	_dead = true
	if _fist != null and is_instance_valid(_fist):
		# 拳影往前一冲、胀开淡掉（停下的那一下）
		var fx := _fist
		fx.reparent(Vfx.root)
		var m := _fm
		var tw0 := fx.create_tween()
		tw0.set_parallel(true)
		tw0.tween_property(fx, "global_position", fx.global_position + _dir * 2.0, 0.22).set_ease(Tween.EASE_OUT)
		tw0.tween_property(fx, "scale", fx.scale * 1.3, 0.22)
		tw0.tween_method(func(v: float) -> void: XbFx.set_ghost(m, "alpha", v), 1.0, 0.0, 0.22)
		tw0.chain().tween_callback(fx.queue_free)
		_fist = null
	if _trail != null and is_instance_valid(_trail):
		_trail.set("emitting", false)
		var tw := _trail.create_tween()
		tw.tween_interval(0.4)
		tw.tween_callback(_trail.queue_free)
	queue_free()


func _exit_tree() -> void:
	if not _dead and _trail != null and is_instance_valid(_trail):
		_trail.queue_free()


func _process(dt: float) -> void:
	if _dead:
		return
	_t += dt
	var n := _who_node()
	if n == null or _t > max_t:
		stop()
		return
	var c := _center(n)
	global_position = c
	if brace:
		_acc += dt
		if _acc >= 0.12:
			_acc = 0.0
			XbFx.brace(c, XbFx._flat(-(n.get("visual") as Node3D).global_basis.z if n.get("visual") is Node3D else Vector3.FORWARD), minf(_t / 1.2, 1.0), aw)
		return
	if _last != Vector3.INF and dt > 0.0:
		var step := c - _last
		var L := step.length()
		if L > 1e-3:
			_dir = step / L
		_spd = lerpf(_spd, L / dt, 1.0 - exp(-12.0 * dt))
		_went += L
	_last = c
	if _fist != null and is_instance_valid(_fist):
		var fd := _dir if _spd > 3.0 else _dir
		var up := Vector3.UP if absf(fd.dot(Vector3.UP)) < 0.95 else Vector3.BACK
		var grow := minf(_t / 0.12, 1.0)
		_fist.global_transform = Transform3D(Basis.looking_at(fd, up).scaled(Vector3.ONE * FIST_SIZE * grow * (1.0 + 0.04 * sin(_t * 30.0))), c + fd * 1.7 + Vector3.UP * 0.1)
		XbFx.set_ghost(_fm, "flash", 0.35 + 0.25 * sin(_t * 22.0))
	var g := XbFx.ground(c)
	var lo := c.y - g.y < 2.8
	_acc += dt
	if _acc >= 0.04:
		_acc = 0.0
		if _spd > 4.0:
			XbFx.rush_step(c, _dir, _spd, lo, aw)
	if _went >= _ring_at:
		_ring_at = _went + (5.0 if not Vfx.lite else 9.0)
		rings_n += 1
		XbFx.rush_ring(c, _dir, lo, aw)
