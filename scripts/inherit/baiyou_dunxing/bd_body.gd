extends Node3D
## 白幽遁形（2026-12-02）的常驻外形（身份证；手册第一条）。挂在 VoxelHero 下（名 BdBody），本机和联机木偶同一套。第二版（用户：动漫风）兜帽 / 雾缕 / 雾灵是赛璐璐烟（bd_toon + 墨线），鬼火是三档硬边：
##   · 雾兜帽：头上一顶压扁的雾球拼的兜帽（深紫墨边 + 月白轮廓），比头大一圈
##   · 磷青面纱：眼睛那一横一道 0.34 米发光的磷青带 + 两点更亮的鬼火 —— 6 米外看得到「两点鬼火」
##   · 雾缕：从两肩和后颈垂下三条雾缕（每条 6 颗雾球一节一节往后飘，0.9 米；隐身 / 觉醒拉长到 1.5 米）
##   · 雾灵：两团 0.35 米的雾绕身慢转（雾球 + 磷青芯）
##   · 形态（set_form = 隐身中）：脚下每走 1.2 米冒一团淡雾（世界里，不跟着人淡掉：对手顺着雾能找到你）
## 觉醒：set_aw(true) → 兜帽 / 雾缕转黑紫、鬼火转紫。部件都是 top_level（每帧按头 / 肩摆位），带 meta bd_part（雾影拷贝时跳过雾缕 / 雾灵）。
## 故意不写 class_name。

const BdFx := preload("res://scripts/inherit/baiyou_dunxing/bd_fx.gd")

const NODE_NAME := "BdBody"
const SEG := 6
const STREAM_LEN := 0.9
const STREAM_LONG := 1.5
const WISP_R := 0.85
const STEP_GAP := 1.2
const LINE_K := 0.55
const LINE_COL := Color(0.4, 1.0, 0.88)          # 磷青描边（6 米外读得出「这人身上一圈鬼火」）
const LINE_COL_AW := Color(0.75, 0.45, 1.0)

var hero: Node3D = null
var aw := false
var form := false
var _mist: ShaderMaterial = null      # 兜帽 / 雾缕 / 雾灵
var _glow: ShaderMaterial = null      # 面纱 / 鬼火 / 雾灵芯
var _hood: Array = []
var _veil: Array = []
var _streams: Array = []              # 每条：Array[MeshInstance3D]
var _spts: Array = []                 # 每条每节的位置（世界）
var _wisps: Array = []                # [雾, 芯]
var _tips: Array = []                 # 雾缕梢上的磷青鬼火（只有尖端发光：手册第一条）
var _t := 0.0
var _born := 0.0
var _len := STREAM_LEN
var _dying := false
var _last_step := Vector3.INF
var steps := 0                        # 冒过几团脚下雾（自检）


static func attach(h: Node3D, aw_on: bool) -> Node3D:
	if h == null or not is_instance_valid(h):
		return null
	var old := of(h)
	if old != null:
		old.call("set_aw", aw_on)
		return old
	var me: Node3D = (load("res://scripts/inherit/baiyou_dunxing/bd_body.gd") as GDScript).new()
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


func _part(m: Material, keep_in_decoy := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = BdFx.sphere()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not keep_in_decoy:
		mi.set_meta("bd_part", true)
	add_child(mi)
	mi.top_level = true
	return mi


func _ready() -> void:
	# 第二版（用户：动漫风）：兜帽 / 雾缕 / 雾灵都是赛璐璐平涂 + 墨线（深一档的配色），不再是半透明的雾纱
	_mist = BdFx.toon_mat(aw, true, 0.022)
	_mist.set_shader_parameter("unit", 1.0)
	BdFx.set_param(_mist, "near_fade", Vector2(0.5, 1.4))
	_glow = BdFx.mat(aw, 2)
	_glow.set_shader_parameter("near_fade", Vector2(0.4, 1.2))
	# 兜帽：顶 + 后 + 两侧垂边（雾影拷贝也带上：假身戴着同一顶兜帽）
	for k in 4:
		_hood.append(_part(_mist, true))
	# 面纱一横 + 两点鬼火
	for k in 3:
		_veil.append(_part(_glow, true))
	for s in 3:
		var arr: Array = []
		var pts: Array = []
		for k in SEG:
			arr.append(_part(_mist))
			pts.append(Vector3.INF)
		_streams.append(arr)
		_spts.append(pts)
	for k in 2:
		_wisps.append([_part(_mist), _part(_glow)])
	for k in 3:
		_tips.append(_part(_glow))
	_len = STREAM_LONG if aw else STREAM_LEN


func set_aw(on: bool) -> void:
	aw = on
	BdFx.toon_pal(_mist, on, true)
	BdFx.apply_pal(_glow, on)
	_flash(0.9)


## 形态（隐身中）：雾缕拉长、脚下冒雾
func set_form(on: bool) -> void:
	if form == on:
		return
	form = on
	_flash(0.6)
	_last_step = Vector3.INF


func _flash(v: float) -> void:
	if _mist == null:
		return
	_mist.set_shader_parameter("flash", v)
	var tw := create_tween()
	tw.tween_method(func(x: float) -> void:
		if _mist != null:
			_mist.set_shader_parameter("flash", x), v, 0.0, 0.35)


## 吃下 / 觉醒开场：兜帽一甩、雾缕往外荡开再收回
func burst() -> void:
	for s in _spts.size():
		var pts: Array = _spts[s]
		for k in pts.size():
			if pts[k] != Vector3.INF:
				pts[k] = (pts[k] as Vector3) + Vector3(randf_range(-1.0, 1.0), 0.6, randf_range(-1.0, 1.0)) * 0.25 * float(k)
	_flash(1.0)


func _head() -> Node3D:
	return hero.get("head") as Node3D if hero != null else null


func _process(dt: float) -> void:
	if not is_instance_valid(hero) or not hero.is_inside_tree():
		queue_free()
		return
	_t += dt
	_born = minf(_born + dt / 0.4, 1.0)
	var hy := hero.global_basis.y.length()
	var fwd := BdFx.facing_of(hero)
	var side := fwd.cross(Vector3.UP).normalized() if fwd.length_squared() > 0.01 else Vector3.RIGHT
	var h := _head()
	var hc := h.global_position if h != null and is_instance_valid(h) else hero.global_position + Vector3.UP * 1.62 * hy
	var hb := Basis(side, Vector3.UP, -fwd)      # 头的朝向（只按偏航）
	var k := _born * hy
	# ---- 兜帽：顶（略往后）、后脑、两侧垂边。不按头发放大（皮肤模型的大头发整个罩住 = 一个黑团子，试过被否）：罩在后脑、从背后看是一圈雾的兜帽沿 ----
	var kh := 1.15
	var hood_spec := [
		[Vector3(0.0, 0.34, 0.1), Vector3(0.92, 0.6, 0.94)],
		[Vector3(0.0, 0.1, 0.32), Vector3(0.84, 0.86, 0.5)],
		[Vector3(-0.38, -0.02, 0.08), Vector3(0.24, 0.78, 0.66)],
		[Vector3(0.38, -0.02, 0.08), Vector3(0.24, 0.78, 0.66)],
	]
	for i in _hood.size():
		var mi := _hood[i] as MeshInstance3D
		var sp: Array = hood_spec[i]
		mi.global_transform = Transform3D(hb * Basis.from_scale((sp[1] as Vector3) * kh * maxf(k, 0.001)), hc + hb * (sp[0] as Vector3) * kh * hy)
	# ---- 面纱：眼睛那一横 + 两点鬼火 ----
	var eye := hc + hb * Vector3(0.0, 0.03, -0.27) * hy
	var fl := 0.85 + 0.15 * sin(_t * 9.0) * sin(_t * 3.7)
	(_veil[0] as MeshInstance3D).global_transform = Transform3D(hb * Basis.from_scale(Vector3(0.44, 0.08, 0.07) * maxf(k, 0.001)), eye)
	for s in 2:
		var sx := -1.0 if s == 0 else 1.0
		(_veil[1 + s] as MeshInstance3D).global_transform = Transform3D(hb * Basis.from_scale(Vector3.ONE * 0.14 * fl * maxf(k, 0.001)), eye + side * 0.12 * sx * hy - fwd * 0.01)
	# ---- 雾缕：两肩 + 后颈，一节一节往后、往下飘 ----
	var want_len := STREAM_LONG if (aw or form) else STREAM_LEN
	_len = move_toward(_len, want_len, dt * 1.5)
	var roots := [hc - Vector3.UP * 0.38 * hy + side * 0.24 * hy + fwd * 0.02,
		hc - Vector3.UP * 0.38 * hy - side * 0.24 * hy + fwd * 0.02,
		hc - Vector3.UP * 0.22 * hy - fwd * 0.2 * hy]
	var seg_l := _len / float(SEG) * hy
	for s in _streams.size():
		var arr: Array = _streams[s]
		var pts: Array = _spts[s]
		var prev: Vector3 = roots[s]
		for i in SEG:
			var sway := Vector3(sin(_t * 2.1 + float(i) * 0.7 + float(s) * 2.0), 0.0, cos(_t * 1.7 + float(i) * 0.5 + float(s))) * 0.06 * float(i)
			var rest: Vector3 = prev - fwd * seg_l * 0.75 + Vector3.DOWN * seg_l * 0.65 + sway
			var cur: Vector3 = pts[i]
			if cur == Vector3.INF or cur.distance_to(rest) > 4.0:
				cur = rest
			cur = cur.lerp(rest, 1.0 - exp(-dt * (16.0 - float(i) * 1.6)))
			# 保持节长：离上一节太远就拽回来
			var dd := cur - prev
			if dd.length() > seg_l * 1.3:
				cur = prev + dd.normalized() * seg_l * 1.3
			pts[i] = cur
			var w := lerpf(0.32, 0.06, pow(float(i) / float(SEG - 1), 0.8)) * (1.15 if form else 1.0)
			var mi := arr[i] as MeshInstance3D
			var ax := (cur - prev)
			var b := Basis.IDENTITY
			if ax.length_squared() > 1e-5:
				var y := ax.normalized()
				var x := y.cross(Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
				b = Basis(x, y, x.cross(y))
			mi.global_transform = Transform3D(b * Basis.from_scale(Vector3(w, seg_l * 1.9, w * 0.6) * maxf(_born, 0.001)), (cur + prev) * 0.5)
			prev = cur
		var tip := _tips[s] as MeshInstance3D
		tip.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * (0.15 if (aw or form) else 0.12) * fl * maxf(_born, 0.001)), prev)
	# ---- 雾灵：两团绕身慢转 ----
	var waist := hero.global_position + Vector3.UP * 1.05 * hy
	for i in _wisps.size():
		var a := _t * 1.3 + PI * float(i)
		var p := waist + (side * cos(a) + fwd * sin(a)) * WISP_R * hy + Vector3.UP * (0.25 * sin(_t * 1.9 + float(i) * 2.0))
		var pair: Array = _wisps[i]
		(pair[0] as MeshInstance3D).global_transform = Transform3D(Basis(Vector3.UP, a) * Basis.from_scale(Vector3(0.6, 0.5, 0.6) * maxf(k, 0.001)), p)
		(pair[1] as MeshInstance3D).global_transform = Transform3D(Basis.from_scale(Vector3.ONE * 0.26 * fl * maxf(k, 0.001)), p)
	# ---- 形态：脚下的雾 ----
	if form and not _dying and (hero.is_visible_in_tree() or _remote_ghost()):
		var feet := hero.global_position
		if _last_step == Vector3.INF:
			_last_step = feet
		elif feet.distance_to(_last_step) >= STEP_GAP:
			_last_step = feet
			steps += 1
			BdFx.foot_puff(feet, aw)
	_tick_line(dt)


## 远端木偶隐身到看不见时 hero 不在可见树里 —— 脚下的雾照样冒（对手顺着雾找人）
func _remote_ghost() -> bool:
	var p: Node = hero.get_parent()
	for i in 4:
		if p == null:
			return false
		if p.has_method("stealthed"):
			return true
		p = p.get_parent()
	return false


func detach(fade := 0.3) -> void:
	if _dying:
		return
	_dying = true
	name = NODE_NAME + "_out"
	if fade <= 0.0:
		queue_free()
		return
	burst()
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_method(func(x: float) -> void: BdFx.set_dis(_mist, x), 0.0, 1.0, fade)
	tw.tween_property(_glow, "shader_parameter/alpha", 0.0, fade)
	tw.chain().tween_callback(queue_free)


func parts_n() -> int:
	return _hood.size() + _veil.size() + _streams.size() * SEG + _wisps.size() * 2 + _tips.size()


# ---------- 全身描边（照朱砂 zp_body / 佛掌 fz_body：觉醒描边在的时候让给它）----------

var _owner_wr: WeakRef = null
var _line_set := -1.0
var _line_pulse := 0.0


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


## 描边亮一下（出手 / 现形那一下）
func pulse_line(v := 1.0) -> void:
	_line_pulse = maxf(_line_pulse, v)


func _tick_line(dt: float) -> void:
	if _owner_wr == null:
		_find_owner()
	_line_pulse = maxf(_line_pulse - dt * 2.5, 0.0)
	if _awake_line_busy():
		_line_set = -1.0
		return
	_set_line(0.0 if _dying else (LINE_K + _line_pulse * 0.8) * minf(_born, 1.0))


func _exit_tree() -> void:
	_line_set = -1.0
	_set_line(0.0)
