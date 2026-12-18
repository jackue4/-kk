extends RefCounted
## 超能飞行 · 起飞蹬地 / 落地砸地的画面（2026-12-14 FL-02）。用户原话：「第一次起飞，跟落地时的效果很差，手感不好，
## 没有那种力量的冲击感，重点优化一下起飞时跟落地时的手感」。手感（下蹲蓄力、爆发上冲、三点落地、顿帧、镜头）在 fl_impact.gd，这里只管画。
## 全是静态函数：本机主角（fl_impact.gd）和别人的角色（remote_player.gd）都直接调，只看位置和段位，不碰镜头、不出声。
## 画什么：
##   · takeoff 蹬地：脚下一圈贴地冲击环往外推 + 一圈立起来的尘浪 + 地裂和翻起的石块 + 往上崩的碎石 + 几根往上的速度线
##   · slam    砸地：两圈冲击环（一快一慢）+ 一高一矮两圈尘浪 + 坑（能破坏地形的关卡里是真坑，够段位才挖）+ 贴地放射线 + 碎石 + 火星
##   · land    自己掉下来落地：按触地速度从「脚边一小圈土」到「一圈尘浪 + 地裂」
## 冲击环 / 尘浪 = 一圈带子 + shaders/flight/fl_shock.gdshader（硬色阶、alpha 硬切，同燃烧罩的画法）；别的都是 Vfx 里现成的。
## 颜色跟段位的燃烧配色走（fl_tune.gd 的 PALS）：觉醒者是白气，往上橙 → 金 → 蓝 → 紫 → 白金；尘浪是土色掺一点焰色。
## 故意不写 class_name：用 preload 引用。

const T := preload("res://scripts/flight/fl_tune.gd")
const SH := preload("res://shaders/flight/fl_shock.gdshader")
const NOISE := preload("res://fx/cine/cine_noise.png")
const SEG := 40
const ROCK: Array = [Color(0.42, 0.43, 0.47), Color(0.32, 0.33, 0.37), Color(0.55, 0.55, 0.58), Color(0.25, 0.26, 0.3)]
const DUST: Array = [Color(1.0, 0.98, 0.93), Color(0.9, 0.86, 0.78), Color(0.7, 0.66, 0.6), Color(0.3, 0.27, 0.26)]

static var _wall: ArrayMesh
static var _disc: ArrayMesh
static var _cube: BoxMesh
static var _rock_mats: Array = []
static var count := 0          # 自检看：一共放过几圈冲击环 / 尘浪


## 一圈带子。flat = false：立着的墙（根在 y = 0 半径 1，梢在 y = 1 半径 1.3，往外翻）；flat = true：贴地的环（根在外沿半径 1，梢在里面半径 0.45）
static func _mesh(flat: bool) -> ArrayMesh:
	if flat and _disc != null:
		return _disc
	if not flat and _wall != null:
		return _wall
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in SEG:
		var u0 := float(i) / float(SEG)
		var u1 := float(i + 1) / float(SEG)
		var d0 := Vector3(cos(u0 * TAU), 0.0, sin(u0 * TAU))
		var d1 := Vector3(cos(u1 * TAU), 0.0, sin(u1 * TAU))
		var r0 := d0
		var r1 := d1
		var t0 := d0 * 0.45
		var t1 := d1 * 0.45
		if not flat:
			t0 = d0 * 1.3 + Vector3.UP
			t1 = d1 * 1.3 + Vector3.UP
		st.set_uv(Vector2(u0, 0.0))
		st.add_vertex(r0)
		st.set_uv(Vector2(u0, 1.0))
		st.add_vertex(t0)
		st.set_uv(Vector2(u1, 1.0))
		st.add_vertex(t1)
		st.set_uv(Vector2(u0, 0.0))
		st.add_vertex(r0)
		st.set_uv(Vector2(u1, 1.0))
		st.add_vertex(t1)
		st.set_uv(Vector2(u1, 0.0))
		st.add_vertex(r1)
	var m := st.commit()
	if flat:
		_disc = m
	else:
		_wall = m
	return m


## 放一圈：从半径 r0 推到 r1（立着的墙另从高 h0 长到 h1），dur 秒里从整圈实心碎到没有。pal = [白芯, 焰色, 焰身, 墨边]
static func wave(pos: Vector3, pal: Array, flat: bool, r0: float, r1: float, h0: float, h1: float, dur: float, delay := 0.0, jag := 0.6) -> void:
	if Vfx.mute >= 1 or Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return
	var m := ShaderMaterial.new()
	m.shader = SH
	m.set_shader_parameter("noise_tex", NOISE)
	m.set_shader_parameter("col_core", pal[0])
	m.set_shader_parameter("col_flame", pal[1])
	m.set_shader_parameter("col_body", pal[2])
	m.set_shader_parameter("col_ink", pal[3])
	m.set_shader_parameter("jag", jag)
	m.set_shader_parameter("seed", randf())
	m.set_shader_parameter("fade", 0.0)
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh(flat)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = delay <= 0.0
	Vfx.root.add_child(mi)
	mi.global_position = pos
	mi.rotation.y = randf() * TAU
	mi.scale = Vector3(r0, h0, r0)
	count += 1
	var tw := mi.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
		tw.tween_callback(mi.show)
	tw.tween_property(mi, "scale", Vector3(r1, h1, r1), dur).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(m, "shader_parameter/fade", 1.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(mi.queue_free)


## 土色掺 k 成这一档的焰色（尘浪用）
static func _dusty(pal: Array, k: float) -> Array:
	var out: Array = []
	for i in 4:
		out.append((DUST[i] as Color).lerp(pal[i] as Color, k))
	return out


## 贴地往四周射出去的一圈冲击线
static func _rays(g: Vector3, n: int, col: Color, length: float, travel: float) -> void:
	var a0 := randf() * TAU
	for i in n:
		var a := a0 + TAU * float(i) / float(n) + randf_range(-0.12, 0.12)
		var d := Vector3(cos(a), 0.0, sin(a))
		Vfx._ray(g + d * 0.45 + Vector3(0.0, 0.06, 0.0), d, col, length * randf_range(0.8, 1.2), 0.07, travel, 0.22)


## 起飞蹬地。pos = 脚下；grounded = false 是半空里起飞（跳起来再按飞：脚下一圈气环；离地 under 米不到 4 米时气浪还会拍到地上掀一圈土）
static func takeoff(pos: Vector3, tier: int, grounded: bool, under := 99.0) -> void:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return
	var pw := T.punch(tier)
	var pal := T.pal(tier)
	var col: Color = pal[2]
	var edge := Color.WHITE.lerp(col, 0.3)
	var lite := Vfx.lite
	if not grounded:
		wave(pos, pal, true, 0.5 * pw, 1.8 + 1.2 * pw, 1.0, 1.0, 0.28)
		Vfx.launch_ring(pos + Vector3(0.0, 0.3, 0.0), Vector3.UP, col, 0.6 + 0.6 * pw)
		if under < 4.0:
			var gk := 1.0 - under / 4.0
			var gp := pos + Vector3(0.0, 0.08 - under, 0.0)
			wave(gp, pal, true, 0.6, (2.2 + 1.4 * pw) * (0.6 + 0.4 * gk), 1.0, 1.0, 0.34, 0.04)
			wave(gp, _dusty(pal, 0.2), false, 0.6, (1.6 + 1.2 * pw) * (0.6 + 0.4 * gk), 0.4, (0.9 + 0.7 * pw) * gk + 0.3, 0.42, 0.04, 0.78)
			Vfx.dust(gp, 6 if lite else 10, 4.0 + 2.0 * pw, 1.0)
		return
	var g := pos + Vector3(0.0, 0.08, 0.0)
	wave(g, pal, true, 1.0 * pw, 3.0 + 1.8 * pw, 1.0, 1.0, 0.34)
	wave(g, _dusty(pal, 0.3), false, 0.8 * pw, 1.9 + 1.3 * pw, 0.55, 1.2 + 0.9 * pw, 0.44, 0.0, 0.72)
	_break(pos, 0.5 + 0.3 * pw, 1.0, 3.5 if lite else 5.5)
	Vfx.debris(pos + Vector3(0.0, 0.25, 0.0), Vector3.UP, ROCK, int((6.0 if lite else 12.0) * pw), 6.0 + 3.0 * pw, 1.2 + 0.3 * pw)
	_rays(g, 5 if lite else 8, edge, 0.6 * pw, 1.6 * pw)
	# 往上的速度线：人是从这儿蹿上去的
	for i in (3 if lite else 5):
		var off := Vector3(randf_range(-0.5, 0.5), randf_range(0.3, 1.2), randf_range(-0.5, 0.5))
		Vfx._ray(pos + off, Vector3.UP, edge, randf_range(0.9, 1.6) * pw, 0.06, randf_range(1.6, 2.6) * pw, 0.24)
	Vfx.flash_light(g + Vector3(0.0, 0.6, 0.0), col, 1.0 + 0.6 * pw, 7.0, 0.2)


## 俯冲砸地。pos = 落点；power ≈ 0.6（最低段位矮矮地砸一下）~ 2（神格者从高空砸下来）
static func slam(pos: Vector3, tier: int, power: float) -> void:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return
	var pal := T.pal(tier)
	var col: Color = pal[2]
	var edge := Color.WHITE.lerp(col, 0.3)
	var lite := Vfx.lite
	var g := pos + Vector3(0.0, 0.08, 0.0)
	wave(g, pal, true, 1.4 * power, 1.5 + 5.0 * power, 1.0, 1.0, 0.38)
	wave(g + Vector3(0.0, 0.03, 0.0), pal, true, 0.8 * power, 1.0 + 3.2 * power, 1.0, 1.0, 0.5, 0.07)
	wave(g, _dusty(pal, 0.35), false, 1.0 * power, 1.2 + 3.2 * power, 0.7, 1.5 + 1.5 * power, 0.58, 0.0, 0.75)
	if not lite:
		wave(g, _dusty(pal, 0.1), false, 1.6 * power, 1.5 + 5.2 * power, 0.4, 0.6 + 0.55 * power, 0.72, 0.05, 0.85)
	_crater(pos, clampf(0.5 + 0.45 * power, 0.6, 1.5), tier >= T.RAM_TIER)
	_rays(g, 8 if lite else 12, edge, 0.9 * power, 2.4 * power)
	Vfx._burst_lines(pos + Vector3.UP * 0.9, 5 if lite else 8, edge, 0.7 * power, 0.06, 1.5 * power, 0.2)
	Vfx.line_sparks(g + Vector3(0.0, 0.1, 0.0), Vector3.UP, pal[1], 8 if lite else 14, 9.0 * power, 60.0, 0.4)
	if tier >= 3 and not lite:
		Vfx.space_ring(pos + Vector3.UP * 0.8, 3.0 + 1.6 * power, col, 0.45, 0.04)      # 高段位：落点的空气再荡一圈
	Vfx.flash_light(g + Vector3(0.0, 0.8, 0.0), col, 1.6 * power, 9.0, 0.24)


## 坑：翻起来的碎石 + 地裂。real = 能破坏地形的关卡里挖一个真坑（挖成了就不再贴假的地裂）；低段位不挖真坑，只留地裂
static func _crater(pos: Vector3, power: float, real: bool) -> void:
	var lite := Vfx.lite
	# 碎石从人身边一圈往外崩（不从正中间喷：人蹲在那儿，会被糊住）
	var a0 := randf() * TAU
	var n := 4 if lite else 7
	for i in n:
		var a := a0 + TAU * float(i) / float(n)
		var o := Vector3(cos(a), 0.0, sin(a)) * (1.3 + 0.5 * power)
		Vfx.debris(pos + o + Vector3(0.0, 0.2, 0.0), o.normalized() + Vector3.UP * 1.5, ROCK, 3 + int(3.0 * power), 7.0 * power, 1.5)
	if real and Vfx.quake(pos, 2.4 + 1.8 * power):
		Vfx.dust(pos, int((8.0 if lite else 14.0) * power), 6.0 * power, 1.5)
	else:
		_break(pos, power, 1.7, 5.0 if lite else 7.0)


## 地裂 + 一圈翻起来的石块。和 Vfx.ground_break 一个样子，差在：正中间 inner 米以内不放石块（人站 / 蹲在那儿，原来那套半人高的石头正好把人挡住），
## 石块小一号，共用一个方块网格和四个材质。停 hold 秒后石块沉回地里、裂纹淡掉
static func _break(pos: Vector3, power: float, inner: float, hold: float) -> void:
	var host := Node3D.new()
	Vfx.root.add_child(host)
	host.global_position = pos
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rays := 7 + int(2.0 * power)
	var a0 := randf() * TAU
	for i in rays:
		var ang := a0 + TAU * float(i) / float(rays) + randf_range(-0.25, 0.25)
		Vfx._crack(st, Vector3.ZERO, ang, randf_range(2.6, 4.8) * power, 0.2 * power, 2)
	for i in 10:
		var a := TAU * float(i) / 10.0
		var b := TAU * float(i + 1) / 10.0
		st.add_vertex(Vector3.ZERO)
		st.add_vertex(Vector3(cos(b), 0.0, sin(b)) * randf_range(0.5, 0.9) * power)
		st.add_vertex(Vector3(cos(a), 0.0, sin(a)) * randf_range(0.5, 0.9) * power)
	var cm := StandardMaterial3D.new()
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cm.cull_mode = BaseMaterial3D.CULL_DISABLED
	cm.albedo_color = Color(0.03, 0.03, 0.05, 0.92)
	var cracks := MeshInstance3D.new()
	cracks.mesh = st.commit()
	cracks.material_override = cm
	cracks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cracks.position.y = 0.035
	host.add_child(cracks)
	cracks.scale = Vector3(0.2, 1.0, 0.2)
	var ct := cracks.create_tween()
	ct.tween_property(cracks, "scale", Vector3.ONE, 0.09).set_ease(Tween.EASE_OUT)
	ct.tween_interval(hold)
	ct.tween_property(cm, "albedo_color:a", 0.0, 1.2)
	if _cube == null:
		_cube = BoxMesh.new()
		_cube.size = Vector3.ONE
		for c: Color in [Color(0.5, 0.46, 0.41), Color(0.4, 0.37, 0.34), Color(0.6, 0.56, 0.5), Color(0.33, 0.31, 0.3)]:
			_rock_mats.append(MeshLib.std_mat(c, 0.95))
	var n := (6 if Vfx.lite else 10) + int(4.0 * power)
	for i in n:
		var ring := float(i) / float(n)
		var ang := randf() * TAU
		var rad := inner + (0.15 + 2.3 * ring + randf_range(-0.2, 0.2)) * power
		var sz := minf(lerpf(0.62, 0.26, ring) * randf_range(0.7, 1.2) * power, 0.8)
		var full := Vector3(sz * randf_range(0.8, 1.4), sz * randf_range(0.5, 0.9), sz * randf_range(0.8, 1.3))
		var mi := MeshInstance3D.new()
		mi.mesh = _cube
		mi.material_override = _rock_mats[randi() % _rock_mats.size()]
		host.add_child(mi)
		var out := Vector3(cos(ang), 0.0, sin(ang))
		var rest := out * rad + Vector3(0.0, full.y * randf_range(0.05, 0.3), 0.0)
		mi.rotation = Vector3(randf_range(-0.7, 0.7), randf() * TAU, randf_range(-0.7, 0.7))
		mi.position = out * rad * 0.7 + Vector3(0.0, -full.y, 0.0)
		mi.scale = full * 0.3
		var tw := mi.create_tween()
		tw.set_parallel(true)
		tw.tween_property(mi, "position", rest + Vector3(0.0, full.y * 0.6, 0.0), 0.12).set_ease(Tween.EASE_OUT)
		tw.tween_property(mi, "scale", full, 0.1)
		tw.chain().tween_property(mi, "position", rest, 0.14).set_ease(Tween.EASE_IN)
		tw.chain().tween_interval(hold + randf_range(-0.6, 0.6))
		tw.chain().tween_property(mi, "position", rest - Vector3(0.0, full.y * 1.8, 0.0), 0.9).set_ease(Tween.EASE_IN)
	Vfx.dust(pos, int((10.0 if Vfx.lite else 18.0) * power), 6.5 * power, 1.5)
	Vfx.root.get_tree().create_timer(hold + 3.0).timeout.connect(host.queue_free)


## 自己掉下来落地（低空按落 / 蓝耗尽脱力）。k 0 ~ 1 = 摔得多重
static func land(pos: Vector3, tier: int, k: float) -> void:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return
	var pal := T.pal(tier)
	var g := pos + Vector3(0.0, 0.08, 0.0)
	Vfx.step_ring(pos, pal[2])
	Vfx.dust(pos, int(6.0 + 12.0 * k), 3.0 + 3.5 * k, 0.8 + 0.5 * k)
	if k > 0.3:
		wave(g, _dusty(pal, 0.15), false, 0.6, 1.4 + 1.8 * k, 0.4, 0.5 + 1.0 * k, 0.4, 0.0, 0.8)
		wave(g, pal, true, 0.6, 1.8 + 2.4 * k, 1.0, 1.0, 0.3)
	if k > 0.7:
		_break(pos, 0.45 + 0.3 * k, 1.1, 4.0)
		_rays(g, 6, Color.WHITE.lerp(pal[2] as Color, 0.3), 0.5, 1.4)
