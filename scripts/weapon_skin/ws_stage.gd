extends Node3D
## 剑光外观的画面：全场的刀光、剑气、命中炸开都由这一个节点画（挂在 Vfx.root 下，第一次用时建）。
##   cut    普攻的一刀：照 score.gd 的节拍扫过去
##   fly    E 的一道剑气：匀速直线，位置和 cg_wave.gd 的判定点一致。这里只画，不判
##   burst  剑气打中的那一下
## 网格节点循环用，同时画几道有上限；满了返回 false，由调用方退回原来的合批刀光。
## 电脑档多一层碎屑，全场合在一个 MultiMesh 里。故意不写 class_name。

const WS := preload("res://scripts/weapon_skin/ws.gd")
const Score := preload("res://fx/sword_light/score.gd")
const Rail := preload("res://fx/sword_light/rails.gd")
const Facets := preload("res://fx/sword_light/facets.gd")
const Dust := preload("res://fx/sword_light/stardust.gd")
const Paths := preload("res://fx/sword_flight/paths.gd")
const Ribbon := preload("res://fx/sword_flight/ribbon.gd")
const SWING := preload("res://fx/sword_light/swing.gdshader")
const EDGE := preload("res://fx/sword_flight/edge.gdshader")
const WAKE := preload("res://fx/sword_flight/wake.gdshader")
const BURST := preload("res://fx/sword_flight/burst.gdshader")

## [电脑, 手机]：总数，其中别人的最多几个
const CUTS := [[14, 8], [5, 2]]
const FLIES := [[20, 12], [9, 4]]
const BURSTS := [[8, 4], [2, 1]]
const FADE := 0.16                # 飞到头以后淡掉
const REF := 2.4                  # 刀光网格的参考半径（米）
const MOTES := [10, 9, 8, 18, 9, 9, 9, 6]      # 各套一道剑气飞过去掉几粒碎屑
const EMBERS := [11, 9, 9, 20, 9, 8, 7, 4]

class Slot:
	var a: MeshInstance3D
	var b: MeshInstance3D
	var ma: ShaderMaterial
	var mb: ShaderMaterial
	var kind := 0
	var own := false
	var style := 0
	var t := 0.0
	var life := 1.0
	var id := 0
	var hard := false
	var seed := 0
	var xf := Transform3D.IDENTITY
	var from := Vector3.ZERO
	var dir := Vector3.FORWARD
	var side := Vector3.RIGHT
	var norm := Vector3.UP
	var tilt := 0.0
	var r := 1.0
	var speed := 0.0
	var reach := 1.0
	var grow := 1.0
	var energy := 1.0

static var _meshes := {}
var live: Array[Slot] = []
var peak := 0
var refused := 0
var _free: Array = [[], [], []]
var _count := [[0, 0], [0, 0], [0, 0]]
var _dust: Dust
var _serial := 0


static func stage() -> Node3D:
	var root := Vfx.root
	if root == null or not is_instance_valid(root) or not root.is_inside_tree():
		return null
	var n: Variant = root.get_meta("ws_stage") if root.has_meta("ws_stage") else null
	if is_instance_valid(n) and (n as Node).get_parent() == root:
		return n
	var s: Node3D = (load("res://scripts/weapon_skin/ws_stage.gd") as GDScript).new()
	s.name = "WeaponSkinStage"
	root.add_child(s)
	root.set_meta("ws_stage", s)
	return s


static func cut(center: Vector3, fwd: Vector3, swing: Vector3, radius: float, id: int, skin: int, own: bool, energy := 1.0) -> bool:
	var s := stage()
	return s != null and (Vfx.mute >= 1 or bool(s.call("_cut", center, fwd, swing, radius, id, skin, own, energy)))


static func fly(from: Vector3, dir: Vector3, swing: Vector3, radius: float, skin: int, own: bool, speed: float, reach: float, grow := 1.0, energy := 1.0) -> bool:
	var s := stage()
	return s != null and (Vfx.mute >= 1 or bool(s.call("_fly", from, dir, swing, radius, skin, own, speed, reach, grow, energy)))


static func burst(pos: Vector3, dir: Vector3, swing: Vector3, radius: float, skin: int, own: bool) -> bool:
	var s := stage()
	return s != null and (Vfx.mute >= 1 or bool(s.call("_burst", pos, dir, swing, radius, skin, own)))


func _init() -> void:
	top_level = true
	process_priority = 5


func _ready() -> void:
	global_transform = Transform3D.IDENTITY
	_dust = Dust.new()
	# 碎屑写的是世界坐标，包围盒跟着地图走，不按盒子剔除
	_dust.custom_aabb = AABB(Vector3.ONE * -20000.0, Vector3.ONE * 40000.0)
	add_child(_dust)
	set_process(false)


static func _mesh(id: int, hard: bool) -> ArrayMesh:
	var key: int = 100 + id if hard else int(Score.GESTURES[id])
	if not _meshes.has(key):
		_meshes[key] = Rail.bake(_track(id, hard), hard)
	return _meshes[key]


static func _track(id: int, hard: bool) -> Array:
	return Facets.SHAPES[id] if hard else Rail.CURVES[Score.GESTURES[id]]


## 这一刀的手势在网格平面里往哪个方向扫（弧度）：从起手扫到最重的那一帧
static func _heading(id: int, hard: bool) -> float:
	var track := _track(id, hard)
	var a := Rail.point(track, 0.12, hard, false)
	var b := Rail.point(track, 0.62, hard, false)
	return atan2(b.y - a.y, b.x - a.x)


func _take(kind: int, own: bool) -> Slot:
	var caps: Array = [CUTS, FLIES, BURSTS][kind][1 if Vfx.lite else 0]
	var n: Array = _count[kind]
	if int(n[0]) >= int(caps[0]) or (not own and int(n[1]) >= int(caps[1])):
		refused += 1
		return null
	var pool: Array = _free[kind]
	var s: Slot = pool.pop_back() if not pool.is_empty() else _make(kind)
	s.own = own
	s.t = 0.0
	_serial += 1
	s.seed = _serial
	n[0] += 1
	if not own:
		n[1] += 1
	live.append(s)
	peak = maxi(peak, live.size())
	set_process(true)
	return s


func _make(kind: int) -> Slot:
	var s := Slot.new()
	s.kind = kind
	s.ma = ShaderMaterial.new()
	s.ma.shader = [SWING, EDGE, BURST][kind]
	s.ma.render_priority = [4, 6, 8][kind]
	s.a = _node(s.ma)
	if kind == 1:
		s.mb = ShaderMaterial.new()
		s.mb.shader = WAKE
		s.mb.render_priority = 3
		s.b = _node(s.mb)
	return s


func _node(m: ShaderMaterial) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.custom_aabb = AABB(Vector3.ONE * -5.0, Vector3.ONE * 10.0)
	mi.visible = false
	add_child(mi)
	return mi


func _drop(i: int) -> void:
	var s := live[i]
	live.remove_at(i)
	s.a.visible = false
	if s.b != null:
		s.b.visible = false
	_count[s.kind][0] -= 1
	if not s.own:
		_count[s.kind][1] -= 1
	(_free[s.kind] as Array).append(s)


## 面朝镜头的程度：刀光在人身前绕一圈，网格的 +Z 朝镜头那边，再往出招方向的背面带一点
func _cut(center: Vector3, fwd: Vector3, swing: Vector3, radius: float, id: int, skin: int, own: bool, energy: float) -> bool:
	var s := _take(0, own)
	if s == null:
		return false
	var cam := get_viewport().get_camera_3d()
	var z := -fwd
	if cam != null and cam.global_position.distance_squared_to(center) > 0.04:
		var to := (cam.global_position - center).normalized()
		z = to if to.dot(z) < 0.1 else to * 0.75 + z * 0.25
	z = z.normalized() if z.length_squared() > 1e-6 else Vector3.BACK
	var sw := swing - z * swing.dot(z)
	if sw.length_squared() < 0.04:
		sw = Vector3.UP - z * z.y
	if sw.length_squared() < 1e-4:
		sw = Vector3.RIGHT - z * z.x
	sw = sw.normalized()
	var p := z.cross(sw)
	s.style = WS.style(skin)
	s.hard = s.style == 6
	s.id = id
	var a := _heading(id, s.hard)
	var k := radius / REF
	s.xf = Transform3D(Basis((sw * cos(a) - p * sin(a)) * k, (sw * sin(a) + p * cos(a)) * k, z * k * 0.62), center)
	s.life = (Score.life_of(id) - 0.2) / 30.0
	s.energy = energy
	s.a.mesh = _mesh(id, s.hard)
	s.a.global_transform = s.xf
	s.ma.set_shader_parameter(&"style", s.style)
	s.ma.set_shader_parameter(&"gesture", int(Score.GESTURES[id]))
	s.ma.set_shader_parameter(&"seed", 1.79 + float(id) * 0.716 + float(s.seed % 7) * 0.31)
	s.ma.set_shader_parameter(&"power", energy)
	_draw_cut(s)
	return true


func _draw_cut(s: Slot) -> void:
	var age := s.t * 30.0
	var beat := Score.state(s.id, age, s.hard)
	if s.style == 7:
		beat.x = minf(1.0, beat.x + 0.019 * beat.w + smoothstep(0.04, 0.77, beat.y) * (0.086 if s.id < 2 else 0.048))
	s.a.visible = beat.z > 0.00001
	s.ma.set_shader_parameter(&"age", age)
	s.ma.set_shader_parameter(&"beat", beat)
	if not Vfx.lite:
		_embers(s, beat, age)


func _fly(from: Vector3, dir: Vector3, swing: Vector3, radius: float, skin: int, own: bool, speed: float, reach: float, grow: float, energy: float) -> bool:
	var s := _take(1, own)
	if s == null:
		return false
	s.style = WS.style(skin)
	s.from = from
	s.dir = dir
	s.side = (swing - dir * swing.dot(dir)).normalized()
	s.norm = (-s.dir).cross(s.side)
	# 刀面躺在去向和刀路那个平面里，从正后方看只剩一条线：绕刀路抬起来一截给镜头看
	s.tilt = 0.55
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		var to := (cam.global_position - from).normalized()
		var e := to.dot(s.norm)
		s.tilt = lerpf(0.62, 0.0, clampf(absf(e) / 0.7, 0.0, 1.0)) * (1.0 if e * to.dot(-s.dir) >= 0.0 else -1.0)
	s.r = radius * float(Paths.BODY[s.style])
	s.speed = speed
	s.reach = maxf(reach, 1.0)
	s.life = s.reach / speed + FADE
	s.grow = grow
	s.energy = energy
	s.a.mesh = Ribbon.get_sheet(s.style, 0, Vfx.lite)
	s.b.mesh = Ribbon.get_sheet(s.style, 1, Vfx.lite)
	for m: ShaderMaterial in [s.ma, s.mb]:
		_paint(m, s.style, 0.827 + float(s.seed % 11) * 0.87)
	_draw_fly(s)
	return true


func _paint(m: ShaderMaterial, style: int, seed_v: float) -> void:
	var c: Color = Paths.COLOR[style]
	var e: Color = Paths.EDGE[style]
	var l: Color = Paths.LOW[style]
	m.set_shader_parameter(&"style", style)
	m.set_shader_parameter(&"pigment", Vector3(c.r, c.g, c.b))
	m.set_shader_parameter(&"accent", Vector3(e.r, e.g, e.b))
	m.set_shader_parameter(&"base_tone", Vector3(l.r, l.g, l.b))
	m.set_shader_parameter(&"detail", 0.23 if Vfx.lite else 1.0)
	m.set_shader_parameter(&"seed", seed_v)


func _draw_fly(s: Slot) -> void:
	var dist := minf(s.speed * s.t, s.reach)
	var p := dist / s.reach
	var out := clampf((s.t - s.reach / s.speed) / FADE, 0.0, 1.0)
	var r := s.r * (0.45 + 0.55 * smoothstep(0.0, 0.07, s.t)) * lerpf(1.0, s.grow, p)
	var nose := s.from + s.dir * dist
	var body := Basis(-s.dir, s.side, s.norm)
	var roll := Paths.turn(s.style, p) * 0.5
	s.a.global_transform = Transform3D((body * Basis(Vector3.UP, s.tilt) * Basis(Vector3.RIGHT, roll)).scaled_local(Vector3.ONE * r), nose)
	s.a.visible = true
	s.ma.set_shader_parameter(&"age", s.t)
	s.ma.set_shader_parameter(&"phase", p)
	s.ma.set_shader_parameter(&"fade", out)
	s.ma.set_shader_parameter(&"energy", s.energy * (1.0 - smoothstep(0.6, 1.0, out)))
	var tail := minf(dist, minf(7.5, r * 2.6))
	s.b.visible = dist > 0.8
	if s.b.visible:
		s.b.global_transform = Transform3D(body.scaled_local(Vector3.ONE * r), nose)
		s.mb.set_shader_parameter(&"age", s.t)
		s.mb.set_shader_parameter(&"phase", p)
		s.mb.set_shader_parameter(&"tail_len", tail / r)
		s.mb.set_shader_parameter(&"tail_phase", tail / s.reach)
		s.mb.set_shader_parameter(&"fade", out)
		s.mb.set_shader_parameter(&"energy", s.energy * (0.62 if Vfx.lite else 0.85))
	_trail_dust(s, nose, r, p, 1.0 - out)


func _burst(pos: Vector3, dir: Vector3, swing: Vector3, radius: float, skin: int, own: bool) -> bool:
	var s := _take(2, own)
	if s == null:
		return false
	s.style = WS.style(skin)
	s.from = pos
	s.dir = dir
	s.r = radius
	s.life = 0.6
	var x := -dir
	var y := (swing - x * swing.dot(x)).normalized()
	s.side = y
	s.norm = x.cross(y)
	s.a.mesh = Ribbon.get_sheet(s.style, 2, Vfx.lite)
	s.a.global_transform = Transform3D(Basis(x, y, s.norm).scaled_local(Vector3.ONE * radius), pos)
	_paint(s.ma, s.style, 0.827 + float(s.seed % 11) * 0.87)
	s.ma.set_shader_parameter(&"energy", 1.0)
	s.ma.set_shader_parameter(&"phase", 1.0)
	_draw_burst(s)
	return true


func _draw_burst(s: Slot) -> void:
	s.a.visible = true
	s.ma.set_shader_parameter(&"age", s.t)
	var hit := 1.0 - smoothstep(0.018, 0.119, s.t)
	var after := 1.0 - smoothstep(0.02, 0.27, s.t)
	if after > 0.0:
		var c: Color = Paths.COLOR[s.style]
		var e: Color = Paths.EDGE[s.style]
		_spark(0, s.from, Vector2.ONE * 1.5 * s.r, c, 0.4 * after)
		_spark(2, s.from, Vector2(0.4, 0.62) * s.r, e, 1.3 * hit, 0.5)


func _process(dt: float) -> void:
	_dust.begin(1.0)
	for i in range(live.size() - 1, -1, -1):
		var s := live[i]
		s.t += dt
		if s.t >= s.life:
			_drop(i)
			continue
		match s.kind:
			0:
				_draw_cut(s)
			1:
				_draw_fly(s)
			2:
				_draw_burst(s)
	_dust.finish()
	if live.is_empty():
		set_process(false)


# ---------------------------------------------------------------- 碎屑

func _spark(k: int, p: Vector3, extent: Vector2, c: Color, gain: float, rot := 0.0) -> void:
	if _dust.used < Dust.CAPACITY - 1:
		_dust.spark(k, p, extent, c, gain, rot)


## 甩出去的火星：从刀口上掉下来，照原特效的走法，数目少一截
func _embers(s: Slot, beat: Vector4, age: float) -> void:
	var n: int = EMBERS[s.style]
	var track := _track(s.id, s.hard)
	var flame := s.style == 3
	var c: Color = Paths.EDGE[s.style] if s.style != 3 else Color(1.0, 0.34, 0.05)
	var k0 := s.xf.basis.x.length()
	var span := float(Score.life_of(s.id))
	var cam := get_viewport().get_camera_3d()
	for k in n:
		var j := k + s.seed * 31
		var life := (age - 0.12 - Dust.rnd(j, 3) * (0.6 if flame else 4.5)) / (0.6 * span + Dust.rnd(j, 1) * 3.0)
		if life <= 0.0 or life > 1.0:
			continue
		var u := clampf(0.17 + Dust.rnd(j, 4) * 0.71, 0.0, beat.x)
		var a := Rail.point(track, u, s.hard, false)
		var b := Rail.point(track, u, s.hard, true)
		var out := (a - b).normalized()
		var at := a.lerp(b, Dust.rnd(j, 6)) + (Vector3(Dust.rnd(j, 0) - 0.45, Dust.rnd(j, 5) - 0.34, Dust.rnd(j, 2) - 0.5) + out * 0.5) * life * 0.6
		var e := sin(life * PI) * beat.z * (0.5 + Dust.rnd(j, 8) * 0.9)
		var sz := (0.014 + 0.024 * Dust.rnd(j, 9)) * k0
		var w := s.xf * at
		var rot := 0.0
		if cam != null:
			var v := (s.xf.basis * out) * cam.global_basis
			rot = atan2(v.y, v.x)
		_spark(3, w, Vector2(sz * 1.5, sz * 0.6), c, e * 1.7, rot)
		if k % 3 == 0:
			_spark(0, w, Vector2.ONE * sz * 3.0, c, e * 0.3)


## 剑气的刃尖光晕，电脑档再沿路掉碎屑
func _trail_dust(s: Slot, nose: Vector3, r: float, p: float, gain: float) -> void:
	var c: Color = Paths.COLOR[s.style]
	var e: Color = Paths.EDGE[s.style]
	_spark(0, nose, Vector2(0.94, 1.13) * r, c, 0.3 * gain)
	if Vfx.lite:
		return
	_spark(2, nose, Vector2(0.115, 0.188) * r, e, 0.7 * gain, 0.177)
	var n: int = MOTES[s.style]
	var total := s.reach / s.speed
	for i in n:
		var j := i + s.seed * 53
		var born := total * 0.8 * (float(i) + Dust.rnd(j, 0)) / float(n)
		var q := (s.t - born) / (0.2 + 0.22 * Dust.rnd(j, 7))
		if q <= 0.0 or q >= 1.0:
			continue
		var y := (Dust.rnd(j, 3) - 0.5) * 1.8
		var z := Dust.rnd(j, 2) - 0.5
		var back := (1.0 - sqrt(maxf(0.0, 1.0 - y * y))) * 0.8
		var at := s.from + s.dir * (s.speed * born + 2.0 * q - back * r) + (s.side * y * (1.0 + 0.35 * q) + s.norm * z * (0.5 + 0.6 * q)) * r - Vector3.UP * q * q * 0.25 * r
		var light := sin(q * PI) * (0.6 + Dust.rnd(j, 4))
		var sz := r * (0.012 + 0.022 * Dust.rnd(j, 5))
		_spark(3, at, Vector2(sz * 1.6, sz * 0.7), c.lerp(e, Dust.rnd(j, 8)), light * 1.4, Dust.rnd(j, 9) * TAU)
		if i % 3 == 0:
			_spark(2, at, Vector2.ONE * r * 0.055, e, light * 0.6, 0.2)


# ---------------------------------------------------------------- 预热

## 四个着色器各摆一个样子，交给入场预热画一遍
static func warm_nodes() -> Array:
	var out: Array = []
	if stage() == null:
		return out
	var s := WS.style(WS.own_index())
	var list := [[SWING, _mesh(0, s == 6)], [EDGE, Ribbon.get_sheet(s, 0, Vfx.lite)], [WAKE, Ribbon.get_sheet(s, 1, Vfx.lite)], [BURST, Ribbon.get_sheet(s, 2, Vfx.lite)]]
	for row: Array in list:
		var m := ShaderMaterial.new()
		m.shader = row[0]
		m.set_shader_parameter(&"style", s)
		m.set_shader_parameter(&"beat", Vector4(0.8, 0.1, 1.0, 1.0))
		m.set_shader_parameter(&"age", 0.06)
		m.set_shader_parameter(&"phase", 0.4)
		var mi := MeshInstance3D.new()
		mi.mesh = row[1]
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.append(mi)
	var d := Dust.new()
	d.begin(1.0)
	d.spark(0, Vector3.ZERO, Vector2.ONE * 0.3, Color.WHITE, 0.2)
	d.finish()
	out.append(d)
	# 其余几刀的网格顺手烘好，第一套连招不再现算
	for id in 9:
		_mesh(id, s == 6)
	return out
