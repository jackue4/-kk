extends Node3D
## 飞瀑凝霜（2026-12-02）的常驻外形（身份证）。挂在 VoxelHero 下（名 FnBody），本机和联机木偶同一套：
##   · 腰间水环：0.9 米半径的一圈流水（fn_water 带子：碧青本体 + 白沫边 + 墨线），略斜、沿环流动，不停往下滴方块水珠
##   · 双肩霜晶：两簇冰晶（每簇三根，最长 0.38 米，fn_ice：尖端发白、根部冰川蓝 + 墨线），挂在 upper 关节的两肩
##   · 身上一圈淡碧青描边（VoxelHero.set_outline；觉醒描边在的时候让给它）
##   · 冲浪（形态，第 17 位）：脚下一块浪板形的水团 + 身后一小道卷起的浪 + 两侧一路溅起的方块水块（按宿主实际的移动方向，远端木偶也对）
## 觉醒：水环冻成冰环（慢转、冒寒气）、霜晶长大到 ×1.4、转寒冰色。故意不写 class_name。

const FnFx := preload("res://scripts/inherit/feipu_ningshuang/fn_fx.gd")
const FnSpray := preload("res://scripts/inherit/feipu_ningshuang/fn_spray.gd")
const FjFx := preload("res://scripts/fajue/fj_fx.gd")      # 肩上的霜晶 = 法诀的冰刺阵（12-02 用户：冰复用法诀的）
const FjMesh := preload("res://scripts/fajue/fj_mesh.gd")

const NODE_NAME := "FnBody"
const RING_R := 0.9
const OUTLINE_K := 0.45

var hero: Node3D = null
var aw := false
var surf := false
var _ring: MeshInstance3D = null
var _ring_m: ShaderMaterial = null
var _ice_m: ShaderMaterial = null
var _crys: Array = []
var _board: Node3D = null
var _board_m: ShaderMaterial = null
var _wave: Node3D = null
var _wave_m: ShaderMaterial = null
var _wave_t := 0.0
var _wave_h := 2.0
## 浪头 / 冲浪板现在长到多大（0 → 1）。2026-12-03 修：原来每帧从节点变换里读回 scale.x 当「现在多大」，
## 可浪头写进去的是 (cur × 1.35, …) —— 读回来就是 cur × 1.35，每帧放大 17%（收的时候也放大 24%），
## 几秒长到 10^18 米糊满屏、永远不消失（万仙斗法场 / 空中冲浪撞到；NaN 警告也是它溢出来的）。大小只记在这里，不从变换里读
var _wave_k := 0.0
var _board_k := 0.0
var _wake := 0.0
var _crest := 0.0
var _t := 0.0
var _born := 0.0
var _drip := 0.0
var _spray := 0.0
var _last := Vector3.INF
var _vel := Vector3.ZERO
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
	var me: Node3D = (load("res://scripts/inherit/feipu_ningshuang/fn_body.gd") as GDScript).new()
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
	_ring_m = FnFx.water_mat(false, 0.0, 0.86, 4.0)
	_ice_m = FnFx.ice_mat(true, true, 0.9)
	_ring = FnFx._mi(FnFx.ring(RING_R, 0.36), _ring_m)
	_ring.name = "FnWaistRing"
	add_child(_ring)
	_ring.top_level = true
	var cm := FjFx.ice_mat()
	var up := hero.get("upper") as Node3D
	var arm_r := hero.get("arm_r") as Node3D
	var sh := arm_r.position if arm_r != null else Vector3(0.24, 0.26, 0.0)
	for side: float in [1.0, -1.0]:
		var cl := Node3D.new()
		cl.name = "FnCrystal"
		if up != null:
			up.add_child(cl)
		else:
			add_child(cl)
		# 大头的皮肤从身后看会把肩膀挡住：霜晶往外斜着长，尖要伸出头的剪影
		cl.position = Vector3(maxf(absf(sh.x) * 1.4, 0.36) * side, sh.y + 0.12, sh.z + 0.06)
		var sp := FnFx._mi(FjMesh.spike_cluster(4, 1 if side > 0.0 else 2), cm)
		cl.add_child(sp)
		sp.scale = Vector3(0.36, 0.6, 0.36)
		sp.rotation = Vector3(-0.2, 0.0, -side * 0.55)
		cl.scale = Vector3.ONE * 0.05
		_crys.append(cl)
	set_aw(aw)
	_find_owner()


func _exit_tree() -> void:
	_set_line(0.0)
	for c: Variant in _crys:
		if is_instance_valid(c):
			(c as Node).queue_free()
	_crys.clear()


func set_aw(on: bool) -> void:
	aw = on
	FnFx.apply_water(_ring_m, on)
	FnFx.apply_ice(_ice_m, on)
	_ring.material_override = _ice_m if on else _ring_m
	if _board_m != null:
		FnFx.apply_water(_board_m, on)
	_line_set = -1.0


func _waist() -> Vector3:
	if not is_instance_valid(hero):
		return global_position
	var hy := hero.global_basis.y.length()
	var up := hero.get("upper") as Node3D
	if up != null:
		return up.global_position - Vector3.UP * 0.12 * hy
	return hero.global_position + Vector3.UP * 0.85 * hy


func _process(dt: float) -> void:
	if not is_instance_valid(hero) or not hero.is_inside_tree():
		queue_free()
		return
	_t += dt
	_born = minf(_born + dt / 0.4, 1.0)
	var vis := hero.is_visible_in_tree()
	var hy := hero.global_basis.y.length()
	var c := _waist()
	_ring.visible = vis
	var tilt := Basis(Vector3.RIGHT, 0.12 * sin(_t * 0.9)).rotated(Vector3.FORWARD, 0.1 * sin(_t * 1.3))
	_ring.global_transform = Transform3D((tilt * Basis(Vector3.UP, -_t * (0.6 if aw else 1.8))).scaled(Vector3.ONE * hy * _born), c)
	var ck := (1.4 if aw else 1.0) * _born
	for cl: Variant in _crys:
		if is_instance_valid(cl):
			(cl as Node3D).scale = (cl as Node3D).scale.lerp(Vector3.ONE * ck, minf(1.0, dt * 6.0))
	# 滴水（觉醒冰环不滴，冒寒气）
	_drip -= dt
	if vis and _drip <= 0.0 and not _dying:
		_drip = (0.6 if Vfx.lite else 0.32)
		var p := FnFx.pal(aw)
		var a := randf() * TAU
		var at := c + Vector3(cos(a), 0.0, sin(a)) * RING_R * hy
		if aw:
			Vfx.debris(at, Vector3.UP, [p["frost"], p["hi"]], 2, 0.6, 0.4)
		else:
			FnSpray.burst(at, Vector3.DOWN, 2, 1.0, 0.25, 0.13, false)
	# 实际的移动方向（远端木偶没有 velocity：按位置差算）
	var gp := hero.global_position
	if _last != Vector3.INF and dt > 0.0:
		_vel = _vel.lerp((gp - _last) / dt, minf(1.0, dt * 10.0))
		if not _vel.is_finite():
			_vel = Vector3.ZERO      # 2026-12-03 兜底：位置瞬移（复活 / 传送）+ 极小 dt 时别让速度变成非有限数
	_last = gp
	_tick_surf(dt, vis)
	_tick_line()


# ---------- 冲浪（第 17 位）----------

func set_surf(on: bool) -> void:
	surf = on
	if on and _board == null:
		_board = Node3D.new()
		_board.name = "FnBoard"
		add_child(_board)
		_board.top_level = true
		_board_m = FnFx.water_mat(aw, 0.0, 0.9, 8.0)
		var plank := FnFx._mi(FnFx.strip(2.0, 0.85), _board_m)
		plank.position = Vector3(0.0, 0.0, 1.0)
		_board.add_child(plank)
		var crest := FnFx._mi(FnFx.curl(1.6, 0.9), FnFx.water_mat(aw, 0.0, 0.8, 6.0))
		crest.position = Vector3(0.0, -0.1, 0.9)      # 身后卷起的浪（往前卷：人骑在浪前面）
		_board.add_child(crest)
		_board.scale = Vector3.ONE * 0.1
		_board_k = 0.1


func surfing() -> bool:
	return surf


## 踏浪 / 怒涛的大浪头：身后一道 h 米高、往前卷的浪，secs 秒（0 = 收掉）
func show_wave(secs: float, h: float, on: bool) -> void:
	_wave_t = secs
	if secs <= 0.0:
		return
	_wave_h = maxf(h, 1.0)
	if _wave == null:
		_wave = Node3D.new()
		_wave.name = "FnWave"
		add_child(_wave)
		_wave.top_level = true
		_wave_m = FnFx.water_mat(on, 0.0, 0.85, 7.0)
		var cu := FnFx._mi(FnFx.curl(3.0, 1.0), _wave_m)
		cu.name = "Curl"
		_wave.add_child(cu)
		_wave.scale = Vector3.ONE * 0.1
		_wave_k = 0.1
	FnFx.apply_water(_wave_m, on)


func wave_on() -> bool:
	return _wave != null and _wave_t > 0.0


func _tick_wave(dt: float, vis: bool, f: Vector3, x: Vector3) -> void:
	if _wave == null:
		return
	_wave_t = maxf(_wave_t - dt, 0.0)
	var k := 1.0 if _wave_t > 0.0 and vis else 0.0
	# （12-03 兜底：万仙斗法场撞到过浪头变换成了非有限数 —— 根子是下面原来从变换读回大小的放大回路，已改成 _wave_k；兜底留着）
	if not (_wave.transform.origin.is_finite() and _wave.transform.basis.x.is_finite() and _wave.transform.basis.y.is_finite() and _wave.transform.basis.z.is_finite()):
		_wave.transform = Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3.ZERO)
		_wave_k = 0.001
	if not is_finite(_wave_k):
		_wave_k = 0.001
	_wave_k = clampf(lerpf(_wave_k, maxf(k, 0.001), minf(1.0, dt * (8.0 if k > 0.0 else 5.0))), 0.001, 1.0)
	var cur := _wave_k
	_wave.visible = cur > 0.02
	# 浪头在人前下方（人骑在浪背上）：放在身后会挡在镜头和人之间（手册：身后的大件糊屏 / 挡人）
	var feet := hero.global_position - Vector3.UP * 0.35
	if not feet.is_finite() or not is_finite(_wave_h):
		return
	# 低低的一道浪涌（踏浪 0.9 米 / 怒涛 1.6 米高、4 米宽）：冲浪镜头压得低，高浪头会把前面全挡住
	var sc := Vector3(cur * 1.35, cur * _wave_h * 0.45, cur * _wave_h * 0.5)
	_wave.global_transform = Transform3D(Basis(x, Vector3.UP, -f) * Basis.from_scale(sc), feet + f * 1.3)
	# 浪尖上一直往前甩白水珠（浪头是「活」的）
	if _wave_t > 0.0 and vis:
		_crest -= dt
		if _crest <= 0.0:
			_crest = 0.16 if Vfx.lite else 0.08
			var top := feet + f * 1.1 + Vector3.UP * _wave_h * 0.42
			FnSpray.burst(top + x * randf_range(-1.2, 1.2), (f + Vector3.UP * 0.9).normalized(), 4, 6.0, 0.45, 0.3, aw, feet.y)


func _tick_surf(dt: float, vis: bool) -> void:
	if _wave != null:
		var hv0 := Vector3(_vel.x, 0.0, _vel.z)
		var f0 := hv0.normalized() if hv0.length() > 0.8 else -hero.global_basis.z
		f0.y = 0.0
		f0 = f0.normalized() if f0.length_squared() > 1e-4 else Vector3.FORWARD
		_tick_wave(dt, vis, f0, Vector3.UP.cross(-f0).normalized())
	if _board == null:
		return
	var k := 1.0 if surf and vis else 0.0
	if not is_finite(_board_k):
		_board_k = 0.001
	_board_k = clampf(lerpf(_board_k, maxf(k, 0.001), minf(1.0, dt * 10.0)), 0.001, 1.0)      # 同 _wave_k：不从变换读回
	_board.visible = _board_k > 0.02
	if not _board.visible:
		return
	var hv := Vector3(_vel.x, 0.0, _vel.z)
	var f := hv.normalized() if hv.length() > 0.8 else -hero.global_basis.z
	f.y = 0.0
	f = f.normalized() if f.length_squared() > 1e-4 else Vector3.FORWARD
	var x := Vector3.UP.cross(-f).normalized()
	var feet := hero.global_position + Vector3.UP * 0.05
	if not feet.is_finite():
		return
	_board.global_transform = Transform3D(Basis(x, Vector3.UP, -f).scaled(Vector3.ONE * _board_k), feet)
	if not surf:
		return
	# 船尾那种 V 字白浪：两条泡沫带子往后斜着拖
	_wake -= dt
	if _wake <= 0.0 and hv.length() > 3.0:
		_wake = 0.2 if Vfx.lite else 0.11
		var wl := clampf(hv.length() * 0.16, 1.4, 3.2)
		for sd2: float in [-1.0, 1.0]:
			var back := (-f).rotated(Vector3.UP, sd2 * 0.42)
			FnFx.foam_streak(feet + Vector3.UP * 0.03 + x * sd2 * 0.35 - f * 0.6, back, wl, 0.42, aw)
	_spray -= dt
	if _spray <= 0.0 and hv.length() > 2.0:
		_spray = 0.2 if Vfx.lite else 0.1
		for sd: float in [-1.0, 1.0]:
			FnSpray.burst(feet + x * sd * 0.6 - f * 0.3, (x * sd + Vector3.UP * 1.3 - f * 0.4).normalized(), 5, 5.0, 0.35, 0.22, aw, feet.y - 0.5)


# ---------- 描边（照 zp_body：觉醒描边在的时候让给它）----------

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
	hero.call("set_outline", k, FnFx.pal(aw)["mid"])


func _tick_line() -> void:
	if _awake_line_busy():
		_line_set = -1.0
		return
	_set_line(0.0 if _dying else OUTLINE_K * _born)


func detach(fade := 0.3) -> void:
	if _dying:
		return
	_dying = true
	name = NODE_NAME + "_out"
	_set_line(0.0)
	surf = false
	for c: Variant in _crys:
		if is_instance_valid(c):
			(c as Node).queue_free()
	_crys.clear()
	if fade <= 0.0:
		queue_free()
		return
	FnFx.splash(hero.global_position, 1.6, aw, 0.6)
	var tw := create_tween()
	tw.tween_property(_ring, "scale", Vector3.ONE * 1.6, fade)
	tw.parallel().tween_method(func(x: float) -> void:
		_ring_m.set_shader_parameter("age", x)
		_ice_m.set_shader_parameter("age", x), 0.0, 1.0, fade)
	tw.tween_callback(queue_free)


func parts_n() -> int:
	var n := 0
	for c: Variant in _crys:
		if is_instance_valid(c):
			n += 1
	return n + (1 if _ring != null and is_instance_valid(_ring) else 0)
