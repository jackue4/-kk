extends Node3D
## 玄铁奔雷拳的雷（2026-12-02）。借法诀「雷」的着色器（shaders/fj_bolt.gdshader：墨边 + 本色 + 白芯三层硬边带子、blend_mix、
## 亮度封顶 —— 白格子地 / 亮天上靠墨边读形状；法诀已经在包里、主城预热过），换成本传承的电青 / 赤雷配色。
## 形状 = 两端固定的中点位移折线（照 fj_bolt.jag），画成朝镜头的带子；寿命里会「抖」两下（换一个形状，像真的雷在闪）。
##   strike(a, b, w, life, aw, opts)  一道雷：opts.lead = 先导从 a 往 b「长」出来的秒数（0 = 一下全亮）· branches 分叉数 · rough 折得多狠 ·
##                                    halo 外面加一层宽而淡的辉 · glow 主击那一下鼓亮 · flick 抖几下
##   arc(a, b, w, life, aw)           小电弧（拳上窜的、地上爬的），闪一下就没
## 只管画（本机 / 远端同一个函数）。用真实时间推进；节点自己到点释放。故意不写 class_name。

const SHADER := preload("res://shaders/fj_bolt.gdshader")

const PAL := {"core": Color(0.92, 1.0, 1.0), "glow": Color(0.25, 0.92, 1.0), "dark": Color(0.02, 0.08, 0.16)}
const PAL_AW := {"core": Color(1.0, 0.92, 0.82), "glow": Color(1.0, 0.3, 0.14), "dark": Color(0.16, 0.01, 0.0)}

var a := Vector3.ZERO
var b := Vector3.ZERO
var width := 0.5
var life := 0.32
var lead := 0.0
var rough := 0.14
var levels := 4
var branches := 0
var halo := false
var glow_k := 0.0
var flick := 2
var aw := false

var _t := 0.0
var _mi: MeshInstance3D
var _im: ImmediateMesh
var _mat: ShaderMaterial
var _paths: Array = []
var _flick_at: Array = []
var _rng := RandomNumberGenerator.new()


static func ok() -> bool:
	return Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.is_inside_tree() and Vfx.mute < 1


static func strike(from: Vector3, to: Vector3, w: float, dur: float, aw_on: bool, opts := {}) -> Node3D:
	if not ok() or from.distance_to(to) < 0.08:
		return null
	var n: Node3D = (load("res://scripts/inherit/xuantie_benleiquan/xb_bolt.gd") as GDScript).new()
	n.set("a", from)
	n.set("b", to)
	n.set("width", w)
	n.set("life", dur)
	n.set("aw", aw_on)
	n.set("lead", float(opts.get("lead", 0.0)))
	n.set("rough", float(opts.get("rough", 0.14)))
	n.set("levels", int(opts.get("levels", 4)))
	n.set("branches", int(opts.get("branches", 0)) if not Vfx.lite else mini(int(opts.get("branches", 0)), 1))
	n.set("halo", bool(opts.get("halo", false)))
	n.set("glow_k", float(opts.get("glow", 0.0)))
	n.set("flick", int(opts.get("flick", 2)))
	Vfx.root.add_child(n)
	return n


static func arc(from: Vector3, to: Vector3, w: float, dur: float, aw_on: bool) -> Node3D:
	return strike(from, to, w, dur, aw_on, {"rough": 0.24, "levels": 3, "flick": 1})


## 两端固定的中点位移折线（同 fj_bolt.jag）
static func jag(p0: Vector3, p1: Vector3, rgh: float, lv: int, rng: RandomNumberGenerator) -> PackedVector3Array:
	var pts := PackedVector3Array([p0, p1])
	var amp := p0.distance_to(p1) * rgh
	var d := (p1 - p0).normalized()
	var u := d.cross(Vector3.UP)
	if u.length_squared() < 1e-4:
		u = d.cross(Vector3.RIGHT)
	u = u.normalized()
	var v := d.cross(u).normalized()
	for _l in lv:
		var np := PackedVector3Array()
		for i in pts.size() - 1:
			np.append(pts[i])
			var m := (pts[i] + pts[i + 1]) * 0.5
			np.append(m + (u * rng.randf_range(-1.0, 1.0) + v * rng.randf_range(-0.6, 0.6)) * amp)
		np.append(pts[pts.size() - 1])
		pts = np
		amp *= 0.52
	return pts


func _ready() -> void:
	top_level = true
	global_position = (a + b) * 0.5
	_rng.randomize()
	_im = ImmediateMesh.new()
	_mi = MeshInstance3D.new()
	_mi.mesh = _im
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi.extra_cull_margin = maxf(16.0, a.distance_to(b))
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.render_priority = 4
	var p: Dictionary = PAL_AW if aw else PAL
	_mat.set_shader_parameter("col_core", p["core"])
	_mat.set_shader_parameter("col_glow", p["glow"])
	_mat.set_shader_parameter("col_dark", p["dark"])
	_mat.set_shader_parameter("alpha", 1.0)
	_mat.set_shader_parameter("glow", glow_k)
	_mat.set_shader_parameter("reveal", 0.0 if lead > 0.0 else 1.0)
	_mi.material_override = _mat
	add_child(_mi)
	for i in flick:
		_flick_at.append(lead + (life - lead) * (0.3 + 0.35 * float(i)))
	_shape()


func _shape() -> void:
	_paths.clear()
	var main := jag(a, b, rough, levels, _rng)
	if halo:
		_paths.append([main, width * 3.2, 0.0, 1.0, 1.0, true])
	_paths.append([main, width, 0.0, 1.0, 1.0, false])
	for i in branches:
		var k := _rng.randi_range(int(main.size() * 0.2), int(main.size() * 0.75))
		var from := main[k]
		var u0 := float(k) / float(maxi(main.size() - 1, 1))
		var d := (b - a).normalized()
		var side := d.cross(Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0))).normalized()
		var reach := a.distance_to(b) * _rng.randf_range(0.18, 0.32)
		var to := from + (side * 0.8 + d * 0.6).normalized() * reach
		_paths.append([jag(from, to, 0.2, 3, _rng), width * 0.45, u0, u0 + 0.3, 0.8, false])
	_rebuild()


func _rebuild() -> void:
	_im.clear_surfaces()
	var cam := get_viewport().get_camera_3d()
	var cpos := cam.global_position if cam != null else (a + b) * 0.5 + Vector3(0.0, 0.0, 10.0)
	for pw: Array in _paths:
		var pts: PackedVector3Array = pw[0]
		var w: float = pw[1]
		var u0: float = pw[2]
		var u1: float = pw[3]
		var fade: float = pw[4]
		var hl: bool = pw[5]
		var n := pts.size()
		if n < 2:
			continue
		var cum := PackedFloat32Array()
		cum.resize(n)
		cum[0] = 0.0
		for i in range(1, n):
			cum[i] = cum[i - 1] + pts[i].distance_to(pts[i - 1])
		var total := maxf(cum[n - 1], 0.001)
		_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in n:
			var p := pts[i]
			var tg := pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]
			var side := tg.cross(cpos - p)
			if side.length_squared() < 1e-8:
				side = Vector3.RIGHT
			var t := cum[i] / total
			var ww := w * (1.0 - 0.35 * t * (1.0 if fade < 1.0 else 0.4))
			side = side.normalized() * ww * 0.5
			var ca := Color(0.0 if hl else 1.0, 1, 1, fade * (1.0 - smoothstep(0.7, 1.0, t) * (1.0 if fade < 1.0 else 0.0)))
			var uu := lerpf(u0, u1, t)
			_im.surface_set_color(ca)
			_im.surface_set_uv(Vector2(uu, 0.0))
			_im.surface_add_vertex(to_local(p + side))
			_im.surface_set_color(ca)
			_im.surface_set_uv(Vector2(uu, 1.0))
			_im.surface_add_vertex(to_local(p - side))
		_im.surface_end()


func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	_t += dt
	if lead > 0.0 and _t < lead:
		_mat.set_shader_parameter("reveal", clampf(_t / lead, 0.0, 1.0))
		return
	_mat.set_shader_parameter("reveal", 1.0)
	if not _flick_at.is_empty() and _t >= float(_flick_at[0]):
		_flick_at.pop_front()
		_shape()
	var k := clampf((_t - lead) / maxf(life - lead, 0.01), 0.0, 1.0)
	_mat.set_shader_parameter("glow", glow_k * (1.0 - k))
	_mat.set_shader_parameter("alpha", 1.0 - smoothstep(0.55, 1.0, k))
	if _t >= life:
		queue_free()
