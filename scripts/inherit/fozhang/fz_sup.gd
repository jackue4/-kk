extends Node3D
## 金刚佛掌 R「金刚法相 · 神识压制」（第三版，2026-12-01）被压住的人身上的画面（只画，不判任何东西）：
##   头顶一枚青铜卍印一下下往下压（公告板、隔着人也看得见）· 脚下一圈暗金的阵纹慢慢转 · 身上一层暗金的光（有 set_glow 的才有）
##   本机自己被压（on_self）：再加屏幕四角压一圈暗金（径向渐变贴图，不全屏闪、不用新着色器）+ 一下下心跳似的空间扭曲（Vfx.warp）+
##   左上玩家牌下面一行「神识压制 2.0」倒数。
## 机制不在这里：野怪 / 木桩的压制记在 Combat.sup_set（meta），真人记在 air_melee.sup_t。故意不写 class_name。

const FzFx := preload("res://scripts/inherit/fozhang/fz_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const META := "fz_sup_node"
const GOLD := Color(0.62, 0.44, 0.16)
const BEAT := 0.75              # 心跳的间隔（秒）

var target: Node3D = null
var dur := 2.0
var aw := false
var is_self := false

var _wr: WeakRef = null
var _t := 0.0
var _mark: MeshInstance3D = null
var _mmat: StandardMaterial3D = null
var _ring: MeshInstance3D = null
var _rmat: ShaderMaterial = null
var _ui: CanvasLayer = null
var _vig: TextureRect = null
var _lbl: Label = null
var _glow_on := false
var _out := 0.0                 # 收尾淡出进度（0 = 还在压）


## 野怪 / 联机木偶 / 木桩：挂（已经挂着就续时）
static func attach(e: Node3D, sec: float, aw_on := false) -> Node3D:
	return _get_or_make(e, sec, aw_on, false)


## 本机自己被压（air_melee.suppress 调）
static func on_self(p: Node3D, sec: float) -> Node3D:
	return _get_or_make(p, sec, false, true)


static func _get_or_make(e: Node3D, sec: float, aw_on: bool, self_view: bool) -> Node3D:
	if e == null or not is_instance_valid(e) or not FzFx.ok():
		return null
	if e.has_meta(META):
		var wr: Variant = e.get_meta(META)
		var n: Variant = (wr as WeakRef).get_ref() if wr is WeakRef else null
		if n != null and is_instance_valid(n) and float((n as Node).get("_out")) <= 0.0:
			(n as Node).call("extend", sec)
			return n as Node3D
	var me: Node3D = (load("res://scripts/inherit/fozhang/fz_sup.gd") as GDScript).new()
	me.set("target", e)
	me.set("dur", sec)
	me.set("aw", aw_on)
	me.set("is_self", self_view)
	Vfx.root.add_child(me)
	e.set_meta(META, weakref(me))
	return me


func extend(sec: float) -> void:
	dur = maxf(dur - _t, sec) + _t
	_press(1.0)


func _ready() -> void:
	_wr = weakref(target)
	var p := FzFx.pal(aw)
	var c := _center()
	global_position = c
	# 头顶的卍：方块条拼的，公告板、不测深度
	_mark = MeshInstance3D.new()
	_mark.mesh = _swastika()
	_mmat = StandardMaterial3D.new()
	_mmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mmat.vertex_color_use_as_albedo = true
	_mmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_mmat.no_depth_test = true
	_mmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mmat.disable_fog = true
	_mmat.render_priority = 2
	_mmat.albedo_color = Color((p["hi"] as Color).lerp(GOLD, 0.4), 0.0)
	_mark.material_override = _mmat
	_mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mark)
	_mark.top_level = true
	# 脚下一圈暗金阵纹（曼荼罗那张贴花，小一号、压暗）
	_rmat = FzFx.fx_mat(1, aw, 0.0)
	_rmat.set_shader_parameter("reveal", 0.0)
	_rmat.set_shader_parameter("fill", 0.2)
	_rmat.set_shader_parameter("col", GOLD)
	_rmat.render_priority = -2
	_ring = FzFx.ground_decal(_ground(c), 1.9, _rmat, 0.08)
	_ring.reparent(self)
	_ring.top_level = true
	# 压下来那一下：头顶往下一圈空间波动 + 脚下一圈震纹
	CgFx.ring_warp(c + Vector3.UP * 1.6, Vector3.DOWN, 1.6, p["fx"], 0.3, 0.05)
	QiFx.wave(_ground(c) + Vector3.UP * 0.2, 2.4, GOLD, 0.4, true, 0.03)
	_glow(true)
	if is_self:
		_build_ui()
	_press(1.0)


func _center() -> Vector3:
	var t: Variant = _wr.get_ref() if _wr != null else null
	if t != null and is_instance_valid(t) and (t as Node3D).is_inside_tree():
		return Proj.aim_of(t as Node3D)
	return global_position


func _ground(c: Vector3) -> Vector3:
	var gy := FzFx.floor_at(c)
	return Vector3(c.x, gy, c.z) if c.y - gy < 4.0 else c - Vector3.UP * 1.0


func _body_r() -> float:
	var t: Variant = _wr.get_ref() if _wr != null else null
	return Proj.body_r(t as Node3D) if t != null and is_instance_valid(t) else 0.5


## 一下「压」：卍从高处砸下来一截
var _press_k := 0.0


func _press(v: float) -> void:
	_press_k = maxf(_press_k, v)


func _glow(on: bool) -> void:
	if is_self:
		return      # 本机主角的 set_glow 技能蓄力在用：自己只画屏幕四角
	var t: Variant = _wr.get_ref() if _wr != null else null
	if t == null or not is_instance_valid(t):
		return
	var h: Variant = (t as Object).get("hero")
	if h is Object and is_instance_valid(h) and (h as Object).has_method("set_glow"):
		(h as Object).call("set_glow", 0.28 if on else 0.0, GOLD)
		_glow_on = on


func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 4
	add_child(_ui)
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([Color(GOLD, 0.0), Color(GOLD.darkened(0.3), 0.0), Color(GOLD.darkened(0.55), 0.62)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.08, 1.08)
	gt.width = 128
	gt.height = 128
	_vig = TextureRect.new()
	_vig.texture = gt
	_vig.stretch_mode = TextureRect.STRETCH_SCALE
	_vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vig.modulate.a = 0.0
	_ui.add_child(_vig)
	_lbl = Label.new()
	_lbl.position = Vector2(22.0, 124.0)      # 左上玩家牌下面
	_lbl.add_theme_font_size_override("font_size", 24)
	_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.5))
	_lbl.add_theme_color_override("font_outline_color", Color(0.16, 0.08, 0.02, 0.95))
	_lbl.add_theme_constant_override("outline_size", 8)
	_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_lbl)


func left() -> float:
	return maxf(dur - _t, 0.0)


func _process(dt: float) -> void:
	_t += dt
	var t: Variant = _wr.get_ref() if _wr != null else null
	var gone := t == null or not is_instance_valid(t) or not (t as Node3D).is_inside_tree() or not Proj.alive(t as Node3D)
	if is_self and not gone:
		var air: Variant = (t as Object).get("air")
		if air is Object and is_instance_valid(air):
			var st := float((air as Object).get("sup_t"))
			dur = _t + st      # 机制那边说了算（死了 / 被清掉 = 0）
	if (_t >= dur or gone) and _out <= 0.0:
		_out = 0.001
		_glow(false)
	if _out > 0.0:
		_out += dt / 0.35
		if _out >= 1.0:
			queue_free()
			return
	var fade := 1.0 - clampf(_out, 0.0, 1.0)
	var fin := clampf(_t / 0.18, 0.0, 1.0) * fade
	var c := _center() if not gone else global_position
	global_position = c
	# 卍：头顶，每 BEAT 秒往下压一截再弹回（「往下压」读得出来）
	var beat := fmod(_t, BEAT) / BEAT
	if beat < dt / BEAT * 1.5 and _t > 0.2:
		_press(0.6)
	_press_k = maxf(_press_k - dt * 4.0, 0.0)
	var top := c + Vector3.UP * (1.3 + minf(_body_r(), 2.0) * 0.7)
	var drop := 0.9 * _press_k * _press_k
	_mark.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * (1.9 + 0.5 * _press_k) * maxf(fin, 0.05)), top + Vector3.UP * (1.2 - drop))
	_mmat.albedo_color.a = 0.95 * fin
	# 阵纹
	_ring.global_position = _ground(c) + Vector3.UP * 0.08
	_rmat.set_shader_parameter("reveal", clampf(_t / 0.35, 0.0, 1.0))
	_rmat.set_shader_parameter("alpha", (0.5 + 0.25 * _press_k) * fin)
	_rmat.set_shader_parameter("spin", -_t * 0.5)
	if is_self and _ui != null:
		_vig.modulate.a = (0.75 + 0.25 * _press_k) * fin
		_lbl.text = "神识压制 %.1f" % left()
		_lbl.modulate.a = fin
		if _press_k > 0.05 and fade > 0.5:
			FzFx.warp(c, 0.035 * _press_k)      # 心跳式的一下空间扭曲（很轻，以人为心）


func _exit_tree() -> void:
	if _glow_on:
		_glow(false)
	var t: Variant = _wr.get_ref() if _wr != null else null
	if t != null and is_instance_valid(t) and (t as Object).has_meta(META):
		var wr: Variant = (t as Object).get_meta(META)
		if wr is WeakRef and (wr as WeakRef).get_ref() == self:
			(t as Object).remove_meta(META)


## 卍（同 kit_fozhang._mark_node 的方块条，缓存在 HeroFx）
static func _swastika() -> Mesh:
	var m := HeroFx._cached("fz_mark")
	if m != null:
		return m
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := 0.1
	var l := 0.32
	var h := 0.19
	var tint := Color.WHITE
	HeroFx.add_box(st, Vector3.ZERO, Vector3(w, l * 2.0 + w, w), Basis.IDENTITY, tint)
	HeroFx.add_box(st, Vector3.ZERO, Vector3(l * 2.0 + w, w, w), Basis.IDENTITY, tint)
	HeroFx.add_box(st, Vector3(-h * 0.5, l, 0.0), Vector3(h + w, w, w), Basis.IDENTITY, tint)
	HeroFx.add_box(st, Vector3(-l, -h * 0.5, 0.0), Vector3(w, h + w, w), Basis.IDENTITY, tint)
	HeroFx.add_box(st, Vector3(h * 0.5, -l, 0.0), Vector3(h + w, w, w), Basis.IDENTITY, tint)
	HeroFx.add_box(st, Vector3(l, h * 0.5, 0.0), Vector3(w, h + w, w), Basis.IDENTITY, tint)
	return HeroFx._keep("fz_mark", st.commit())
