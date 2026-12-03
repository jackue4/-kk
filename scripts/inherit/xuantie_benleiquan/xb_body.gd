extends Node3D
## 玄铁奔雷拳的常驻外形（身份证；手册第一条：6 米外一眼看出开了传承）。挂在 VoxelHero 下（名 XbBody），本机主角（kit 的 on_fruit_begin）
## 和联机木偶（look_xuantie_benleiquan.attach_half）同一套。用户 12-02「不要用实体建模，都用虚影」→ 身上不挂实心件：
##   · 玄铁拳甲虚影：双拳各罩一只 0.55 米的方块铁拳（借 rb_ghost 的虚影着色器，玄铁枪灰 + 电青脉、轮廓烧亮、墨色暗边），拳面顺着小臂朝外
##   · 雷纹（雷劲槽）：背后悬一道 1 米高的「⚡」雷纹，五截，雷劲每 20 点亮一截（从下往上）；没亮的是暗玄铁色 + 墨边，亮的是电青 + 白芯。
##     跟随镜头在人身后 —— 从身后看正好对着它：对手也看得见你攒到几成、满没满
##   · 满雷（第 17 位，远端一样）：整道雷纹一闪一闪、雷纹往两只拳头跳电、拳上每 0.12 秒窜一道电弧、脚下每一步冒一圈电火花
##   · 跑起来（> 8 米/秒，正在攒劲）脚后拖一串电火花；平时拳上每 0.4 秒窜一小道电弧
##   · 身上一圈电青描边（VoxelHero.set_outline，觉醒描边在的时候让给它）
## 觉醒：set_aw(true) → 拳甲 / 雷纹 / 电换赤雷。只管画；释放时自己把描边还回去。故意不写 class_name。

const XbFx := preload("res://scripts/inherit/xuantie_benleiquan/xb_fx.gd")
const XbBolt := preload("res://scripts/inherit/xuantie_benleiquan/xb_bolt.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")

const NODE_NAME := "XbBody"
const FIST_SIZE := 0.68
const FIST_BODY_A := 0.55       # 拳甲虚影多实（越大越实；0.3 在白格子地上几乎看不见）
const OUTLINE_K := 0.5
const GLYPH_K := 1.2            # 雷纹放大（1 = 1.1 米高）
const GLYPH_UP := 0.62          # 脖子往上多少（米）
const GLYPH_BACK := 0.62        # 往身后多少（米）
## 雷纹的折线（背后的局部 xy，米；从上往下），五截：三道长斜 + 两道短横
const GLYPH := [Vector3(0.17, 0.58, 0.0), Vector3(-0.09, 0.24, 0.0), Vector3(0.11, 0.2, 0.0), Vector3(-0.13, -0.14, 0.0), Vector3(0.07, -0.17, 0.0), Vector3(-0.19, -0.5, 0.0)]

var hero: Node3D = null
var aw := false
var level := 0.0           # 雷劲 0~1（本机 kit 每帧给；远端不同步，只看 full）
var full := false
var _t := 0.0
var _born := 0.0
var _dying := false
var _fade := 1.0
var _flare := 0.0
var _fists: Array = []      # [MeshInstance3D, ShaderMaterial] × 2
var _glyph: Node3D = null
var _segs: Array = []       # [body MeshInstance3D, core MeshInstance3D] × 5
var _mat_off: StandardMaterial3D
var _mat_on: StandardMaterial3D
var _mat_hot: StandardMaterial3D     # 满雷一闪那一下（更亮的电青，不是白：白格子地上白的就看不见了）
var _mat_core: StandardMaterial3D
var _arc_t := 0.0
var _step_t := 0.0
var _jump_t := 0.0
var _last := Vector3.INF
var _spd := 0.0
var _line_set := -1.0
var _owner_wr: WeakRef = null
var lit_n := 0              # 自检：亮了几截
var arcs_n := 0             # 自检：拳上窜过几道
var steps_n := 0            # 自检：满雷 / 跑动冒过几次脚下电火花


static func attach(h: Node3D, aw_on: bool) -> Node3D:
	if h == null or not is_instance_valid(h):
		return null
	var old := of(h)
	if old != null:
		old.call("set_aw", aw_on)
		return old
	var me: Node3D = (load("res://scripts/inherit/xuantie_benleiquan/xb_body.gd") as GDScript).new()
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
	_build_fists()
	_build_glyph()
	_find_owner()
	_apply_pal()


func _exit_tree() -> void:
	_set_line(0.0)
	for f: Array in _fists:
		if is_instance_valid(f[0]):
			(f[0] as Node).queue_free()
	if _glyph != null and is_instance_valid(_glyph):
		_glyph.queue_free()


# ---------- 拳甲虚影 ----------

func _build_fists() -> void:
	for i in 2:
		var m := XbFx.ghost_mat(aw, FIST_SIZE, FIST_BODY_A)
		var mi := MeshInstance3D.new()
		mi.name = "XbFist%d" % i
		mi.mesh = XbFx.gauntlet_mesh()
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		mi.top_level = true
		mi.visible = false
		_fists.append([mi, m])


func hand_pos(right := true) -> Vector3:
	if not is_instance_valid(hero):
		return global_position
	var j := hero.get("hand_r" if right else "hand_l") as Node3D
	if j == null:
		return hero.global_position + Vector3.UP * 1.0
	return j.global_transform * Vector3(0, -0.07, 0)


func _fore_pos(right: bool) -> Vector3:
	var fj := hero.get("fore_r" if right else "fore_l") as Node3D
	return fj.global_position if fj != null else hand_pos(right) + Vector3.UP * 0.3


func _tick_fists() -> void:
	var hy := hero.global_basis.y.length()
	var vis := not _dying and hero.is_visible_in_tree()
	var grow := minf(_born * 3.0, 1.0)
	for i in _fists.size():
		var mi: MeshInstance3D = _fists[i][0]
		if not is_instance_valid(mi):
			continue
		mi.visible = vis
		if not vis:
			continue
		var right := i == 0
		var hp := hand_pos(right)
		var ax := hp - _fore_pos(right)
		ax = ax.normalized() if ax.length_squared() > 1e-5 else Vector3.DOWN
		var up := Vector3.UP if absf(ax.dot(Vector3.UP)) < 0.9 else Vector3.FORWARD
		var b := Basis.looking_at(ax, up)
		var s := FIST_SIZE * hy * grow * (1.0 + 0.35 * _flare)
		mi.global_transform = Transform3D(b.scaled(Vector3.ONE * s), hp + ax * 0.06 * hy)
		var m: ShaderMaterial = _fists[i][1]
		XbFx.set_ghost(m, "flash", clampf(0.15 + _flare * 0.8 + (0.25 + 0.25 * sin(_t * 18.0) if full else 0.0), 0.0, 1.0))
		XbFx.set_ghost(m, "alpha", _fade)


# ---------- 雷纹（雷劲槽）----------

func _seg_mesh(a: Vector3, b: Vector3, w: float, depth: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var d := b - a
	var L := d.length()
	var x := d / maxf(L, 1e-4)
	var y := Vector3(0, 0, 1).cross(x).normalized()
	var z := Vector3(0, 0, 1)
	var c := (a + b) * 0.5
	var bs := Basis(x, y, z)
	var h := Vector3(L * 0.5 + w * 0.35, w * 0.5, depth * 0.5)
	var corners := [Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z),
		Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z)]
	var faces := [[4, 5, 6, 7, Vector3(0, 0, 1)], [1, 0, 3, 2, Vector3(0, 0, -1)], [5, 1, 2, 6, Vector3(1, 0, 0)], [0, 4, 7, 3, Vector3(-1, 0, 0)],
		[7, 6, 2, 3, Vector3(0, 1, 0)], [0, 1, 5, 4, Vector3(0, -1, 0)]]
	for f: Array in faces:
		var n: Vector3 = bs * (f[4] as Vector3)
		for idx: int in [0, 1, 2, 0, 2, 3]:
			st.set_normal(n)
			st.add_vertex(c + bs * (corners[int(f[idx])] as Vector3))
	return st.commit()


func _build_glyph() -> void:
	_mat_off = StandardMaterial3D.new()
	_mat_off.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_off.disable_fog = true
	_mat_on = _mat_off.duplicate()
	_mat_hot = _mat_off.duplicate()
	_mat_core = _mat_off.duplicate()
	var line := HeroFx.outline_mat(Color(0.02, 0.02, 0.04), 0.95, 0.028)
	_mat_off.next_pass = line
	_mat_on.next_pass = line
	_mat_hot.next_pass = line
	# 悬在后脑勺上方、身后（跟随镜头在人身后偏上：大头的皮肤模型会把贴在背上的东西挡住 —— 挂高一点、往后一点，从身后正好露在头发外面）
	_glyph = Node3D.new()
	_glyph.name = "XbGlyph"
	add_child(_glyph)
	_glyph.top_level = true
	_glyph.scale = Vector3.ZERO
	# 从下往上第 k 截先亮：GLYPH 是从上往下排的，所以倒着建
	for k in 5:
		var i := 4 - k
		var a: Vector3 = GLYPH[i]
		var b: Vector3 = GLYPH[i + 1]
		var body := MeshInstance3D.new()
		body.mesh = _seg_mesh(a, b, 0.13 if (i % 2 == 0) else 0.11, 0.05)
		body.material_override = _mat_off
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_glyph.add_child(body)
		var core := MeshInstance3D.new()
		core.mesh = _seg_mesh(a + Vector3(0, 0, 0.032), b + Vector3(0, 0, 0.032), 0.045, 0.01)
		core.material_override = _mat_core
		core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		core.visible = false
		_glyph.add_child(core)
		_segs.append([body, core])


## 第 k 截（0 = 最下面）中点的世界坐标
func seg_pos(k: int) -> Vector3:
	if _segs.is_empty() or k < 0 or k >= _segs.size():
		return global_position
	var i := 4 - k
	var a: Vector3 = GLYPH[i]
	var b: Vector3 = GLYPH[i + 1]
	return _glyph.global_transform * ((a + b) * 0.5)


func glyph_top() -> Vector3:
	return _glyph.global_transform * (GLYPH[0] as Vector3) if _glyph != null else global_position


func _apply_pal() -> void:
	var p := XbFx.pal(aw)
	_mat_off.albedo_color = (p["lo"] as Color).lerp(p["hi"] as Color, 0.45)
	_mat_on.albedo_color = p["glow"]
	_mat_hot.albedo_color = (p["glow"] as Color).lerp(p["accent"] as Color, 0.35)
	_mat_core.albedo_color = p["accent"]
	for f: Array in _fists:
		XbFx.set_ghost_pal(f[1] as ShaderMaterial, aw)


func _facing() -> Vector3:
	var v := hero.get_parent() as Node3D
	var f := -(v.global_basis.z if v != null else hero.global_basis.z)
	f.y = 0.0
	return f.normalized() if f.length_squared() > 1e-4 else Vector3.FORWARD


func _tick_glyph() -> void:
	if _glyph == null or not is_instance_valid(_glyph):
		return
	var hy := hero.global_basis.y.length()
	var s := minf(_born * 2.5, 1.0) * _fade * (1.0 + 0.15 * _flare) * GLYPH_K * hy
	var f := _facing()
	var neck := hero.get("head") as Node3D
	var np := neck.global_position if neck != null else hero.global_position + Vector3.UP * 1.3 * hy
	var at := np + Vector3.UP * GLYPH_UP * hy - f * GLYPH_BACK * hy + Vector3.UP * sin(_t * 2.2) * 0.04
	var bs := Basis.looking_at(f, Vector3.UP)      # −Z 朝前 = 雷纹的 +Z（白芯那面）朝身后（镜头那边）
	bs = bs * Basis(Vector3.RIGHT, -0.18) * Basis(Vector3.BACK, sin(_t * 1.3) * 0.05)
	_glyph.global_transform = Transform3D(bs.scaled(Vector3.ONE * maxf(s, 0.001)), at)
	_glyph.visible = not _dying and s > 0.01 and hero.is_visible_in_tree()
	var n := 5 if full else clampi(int(floor(level * 5.0 + 0.15)), 0, 4)
	lit_n = n
	var flick := full and fmod(_t, 0.16) < 0.06
	for k in _segs.size():
		var on := k < n
		var body: MeshInstance3D = _segs[k][0]
		var core: MeshInstance3D = _segs[k][1]
		body.material_override = _mat_off if not on else (_mat_hot if flick else _mat_on)
		core.visible = on


# ---------- 电弧 / 脚下火花 ----------

func _tick_sparks(dt: float) -> void:
	if _dying or not hero.is_visible_in_tree() or not XbFx.ok():
		return
	var hy := hero.global_basis.y.length()
	_arc_t -= dt
	if _arc_t <= 0.0:
		_arc_t = (0.12 if full else 0.4) * (1.6 if Vfx.lite else 1.0)
		var right := randf() < 0.5
		var hp := hand_pos(right)
		var o := Vector3(randf_range(-1, 1), randf_range(-0.4, 1.0), randf_range(-1, 1)).normalized()
		XbBolt.arc(hp, hp + o * (0.7 if full else 0.45) * hy, 0.11 if full else 0.07, 0.12, aw)
		arcs_n += 1
	if full:
		_jump_t -= dt
		if _jump_t <= 0.0:
			_jump_t = 0.32 if not Vfx.lite else 0.55
			XbBolt.arc(seg_pos(randi() % 5), hand_pos(randf() < 0.5), 0.12, 0.14, aw)
	# 脚下：满雷每一步一圈电火花；跑起来（正在攒劲）脚后拖电火花
	var fast := _spd > 8.0
	if full or fast:
		_step_t -= dt
		if _step_t <= 0.0:
			_step_t = (0.16 if fast else 0.3) * (1.5 if Vfx.lite else 1.0)
			steps_n += 1
			var fl := hero.get("foot_l" if steps_n % 2 == 0 else "foot_r") as Node3D
			var fp := fl.global_position if fl != null else hero.global_position
			var back := (_last - hero.global_position) if _last != Vector3.INF else Vector3.ZERO
			var bd := back.normalized() if back.length_squared() > 1e-5 else Vector3.UP
			XbBolt.arc(fp, fp + (bd * 0.8 + Vector3(randf_range(-0.4, 0.4), 0.3, randf_range(-0.4, 0.4))) * hy, 0.1, 0.14, aw)
			if full:
				XbFx.spark_burst(fp, 0.6 * hy, 3, aw, 0.08, 0.2)


# ---------- 对外 ----------

func set_aw(on: bool) -> void:
	if aw == on:
		return
	aw = on
	_apply_pal()


func set_level(k: float) -> void:
	level = clampf(k, 0.0, 1.0)


func set_full(on: bool) -> void:
	if on and not full:
		_flare = 1.0
		if XbFx.ok() and hero != null and is_instance_valid(hero):
			XbFx.spark_burst(glyph_top(), 1.2, 5, aw, 0.14, 0.4)
	full = on


func flare(v := 1.0) -> void:
	_flare = maxf(_flare, v)


## 摘掉：拳甲 / 雷纹胀一下淡掉
func detach(fade := 0.3) -> void:
	if _dying:
		return
	_dying = true
	name = NODE_NAME + "_x"
	_set_line(0.0)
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
	hero.call("set_outline", k, (XbFx.pal(aw)["glow"] as Color))


func _tick_line() -> void:
	if _awake_line_busy():
		_line_set = -1.0
		return
	_set_line(0.0 if _dying else OUTLINE_K * minf(_born * 2.0, 1.0))


# ---------- 每帧 ----------

func _process(dt: float) -> void:
	if not is_instance_valid(hero) or not hero.is_inside_tree():
		queue_free()
		return
	_t += dt
	_born += dt
	_flare = maxf(_flare - dt * 3.0, 0.0)
	var hp := hero.global_position
	if _last != Vector3.INF and dt > 0.0:
		_spd = lerpf(_spd, hp.distance_to(_last) / dt, 1.0 - exp(-10.0 * dt))
	_tick_fists()
	_tick_glyph()
	_tick_sparks(dt)
	_last = hp
	_tick_line()
