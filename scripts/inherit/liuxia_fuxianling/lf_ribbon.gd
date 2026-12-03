extends MeshInstance3D
## 流霞缚仙绫（2026-12-02）的绫带：一条按控制点每帧重画的带子（ImmediateMesh），永远把正面转给镜头（从身后看不会只剩一条线）。
## 本机和联机共用。用法：
##   · 当画笔用：draw(pts, width) —— 常驻飞天绫（lf_body）、缚的绫圈（lf_mark）每帧自己给点
##   · 当一次性的招式画面用（静态函数，自己动、自己散、自己删）：
##       lash(from, dir, len, sway, aw)     绫鞭：S 形一节一节甩出去 → 尖端停一下 → 从根往尖收
##       rope(a_node/pos, to, speed, aw)    缚仙索：直射出去（每 4 米一圈立着的空间波动）；pull(...) = 绷直拽人
##       whirl(center_node, r, dur, aw)     流霞旋：两条绫甩成一圈（平躺 + 一点上下起伏）
##       trail(node, aw, width, dur)        飞天绫舞：跟着人一路拖出一条宽绫（4 米）
##       hang(center, h, r, n, aw, dur)     天女散花：九条从天上垂下来的绫
## 宽度按「手册」：主体 0.5~1.2 米，别做细线（手机上是噪点）。名字 "LfRibbon"。故意不写 class_name。

const SH := preload("res://assets/inherit/liuxia_fuxianling/lf_ribbon.gdshader")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")

## 两套颜色（DESIGN 第二节）：暗 lo / 本色 mid / 亮 hi / 边光 edge / 墨线 ink
const PAL := {"lo": Color(0.36, 0.12, 0.5), "mid": Color(0.78, 0.42, 0.92), "hi": Color(1.0, 0.86, 0.95), "edge": Color(1.0, 0.66, 0.58), "ink": Color(0.08, 0.01, 0.10)}
const PAL_AW := {"lo": Color(0.45, 0.05, 0.2), "mid": Color(1.0, 0.38, 0.62), "hi": Color(1.0, 0.92, 0.8), "edge": Color(1.0, 0.78, 0.45), "ink": Color(0.10, 0.0, 0.04)}

var mode := ""
var aw := false
var t := 0.0
var dur := 0.5
var width := 0.8
var p0 := Vector3.ZERO
var p1 := Vector3.ZERO
var dir := Vector3.FORWARD
var length := 10.0
var sway := 0.0
var speed := 60.0
var a_wr: WeakRef = null       # 根跟着谁（人 / 手）
var b_wr: WeakRef = null       # 尖跟着谁（被拽的人）
var n := 9
var radius := 4.5
var height := 9.0
var hit := false               # rope：中了（停一下再收）还是空了（慢慢收）
var _mat: ShaderMaterial = null
var _im: ImmediateMesh = null
var _trail: PackedVector3Array = PackedVector3Array()


static func pal(on: bool) -> Dictionary:
	return PAL_AW if on else PAL


static func ok() -> bool:
	return Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.is_inside_tree() and Vfx.mute < 1


static func make_mat(on: bool, flow := 2.5) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH
	apply_pal(m, on)
	m.set_shader_parameter("flow", flow)
	m.set_shader_parameter("seed", randf() * 20.0)
	m.set_shader_parameter("age", 0.0)
	m.set_shader_parameter("glow", 0.0)
	return m


static func apply_pal(m: ShaderMaterial, on: bool) -> void:
	if m == null:
		return
	var p := pal(on)
	m.set_shader_parameter("col_hi", p["hi"])
	m.set_shader_parameter("col_mid", p["mid"])
	m.set_shader_parameter("col_lo", p["lo"])
	m.set_shader_parameter("col_edge", p["edge"])
	m.set_shader_parameter("col_ink", p["ink"])


## 一条新绫带（没挂树：调用的人 add_child）
static func make(on: bool, w := 0.8) -> MeshInstance3D:
	var me: MeshInstance3D = (load("res://scripts/inherit/liuxia_fuxianling/lf_ribbon.gd") as GDScript).new()
	me.name = "LfRibbon"
	me.set("aw", on)
	me.set("width", w)
	return me


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_im = ImmediateMesh.new()
	mesh = _im
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _mat == null:
		_mat = make_mat(aw)
	material_override = _mat
	extra_cull_margin = 16.0


func set_aw(on: bool) -> void:
	aw = on
	apply_pal(_mat, on)


func set_glow(g: float) -> void:
	if _mat != null:
		_mat.set_shader_parameter("glow", g)


func set_age(a: float) -> void:
	if _mat != null:
		_mat.set_shader_parameter("age", a)


## 按控制点画一条带子（世界坐标）。widths 空 = 统一 w、尖上收细；closed = 首尾接上（绫圈）
func draw(pts: PackedVector3Array, w: float, widths: PackedFloat32Array = PackedFloat32Array(), closed := false) -> void:
	if _im == null:
		return
	_im.clear_surfaces()
	var cnt := pts.size()
	if cnt < 2:
		return
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var cp := cam.global_position if cam != null else pts[0] + Vector3(0, 3, 8)
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var acc := 0.0
	var prev_l := Vector3.ZERO
	var prev_r := Vector3.ZERO
	var prev_u := 0.0
	var prev_t := 0.0
	var last_x := Vector3.RIGHT
	var total := cnt if closed else cnt - 1
	for i in cnt + (1 if closed else 0):
		var idx := i % cnt
		var p := pts[idx]
		var tg: Vector3
		if closed:
			tg = pts[(idx + 1) % cnt] - pts[(idx - 1 + cnt) % cnt]
		else:
			tg = pts[mini(idx + 1, cnt - 1)] - pts[maxi(idx - 1, 0)]
		tg = tg.normalized() if tg.length_squared() > 1e-8 else Vector3.FORWARD
		var to_cam := (cp - p).normalized()
		var x := tg.cross(to_cam)
		if x.length_squared() < 1e-6:
			x = last_x
		x = x.normalized()
		if x.dot(last_x) < 0.0 and i > 0:
			x = -x
		last_x = x
		var tt := float(i) / float(maxi(total, 1))
		var ww := w * (widths[idx] if widths.size() == cnt else (1.0 - 0.55 * tt * tt))
		var l := p - x * ww * 0.5
		var r := p + x * ww * 0.5
		if i > 0:
			acc += p.distance_to(pts[(idx - 1 + cnt) % cnt])
			var u := acc
			var quad := [[prev_l, prev_u, 0.0, prev_t], [l, u, 0.0, tt], [r, u, 1.0, tt], [prev_l, prev_u, 0.0, prev_t], [r, u, 1.0, tt], [prev_r, prev_u, 1.0, prev_t]]
			for q: Array in quad:
				_im.surface_set_normal(to_cam)
				_im.surface_set_uv(Vector2(float(q[1]), float(q[2])))
				_im.surface_set_uv2(Vector2(0.5 if closed else float(q[3]), 0.0))
				_im.surface_add_vertex(q[0])
		prev_l = l
		prev_r = r
		prev_u = acc
		prev_t = tt
	_im.surface_end()


# ---------- 一次性招式画面 ----------

static func _spawn(m: String, on: bool, w: float) -> MeshInstance3D:
	if not ok():
		return null
	var r := make(on, w)
	r.set("mode", m)
	Vfx.root.add_child(r)
	return r


static func _node_pos(wr: WeakRef, fallback: Vector3) -> Vector3:
	var nd: Variant = wr.get_ref() if wr != null else null
	if nd == null or not is_instance_valid(nd):
		return fallback
	var n3 := nd as Node3D
	if n3.has_method("hand_pos"):
		return n3.call("hand_pos")
	if n3.has_method("aim_point"):
		return n3.call("aim_point")
	if n3.has_method("center"):
		return n3.call("center")
	return n3.global_position + Vector3.UP * 1.1


## 绫鞭：从 from 沿 dir 甩 len 米的 S 形（sway = 往哪边摆 −1 / 0 / 1）
static func lash(from: Vector3, d: Vector3, len: float, sw: float, on: bool, root: Node3D = null) -> MeshInstance3D:
	var r := _spawn("lash", on, 0.95)
	if r == null:
		return null
	r.set("p0", from)
	r.set("dir", d.normalized())
	r.set("length", len)
	r.set("sway", sw)
	r.set("dur", 0.42)
	if root != null:
		r.set("a_wr", weakref(root))
	return r


## 缚仙索：从 a（人）射向 to，speed 米 / 秒；hit = 中了（停一下再收），否则空了慢慢收
static func rope(a: Node3D, from: Vector3, to: Vector3, spd: float, on: bool, is_hit: bool) -> MeshInstance3D:
	var r := _spawn("rope", on, 1.0)
	if r == null:
		return null
	r.set("p0", from)
	r.set("p1", to)
	r.set("speed", spd)
	r.set("hit", is_hit)
	r.set("dur", from.distance_to(to) / maxf(spd, 1.0) + (0.25 if is_hit else 0.45))
	if a != null:
		r.set("a_wr", weakref(a))
	return r


## 拽：一条绷直发亮的绫从 b（被拽的人）连到 a（人），secs 秒
static func pull(a: Node3D, b: Node3D, from: Vector3, to: Vector3, secs: float, on: bool) -> MeshInstance3D:
	var r := _spawn("pull", on, 1.0)
	if r == null:
		return null
	r.set("p0", from)
	r.set("p1", to)
	r.set("dur", secs)
	if a != null:
		r.set("a_wr", weakref(a))
	if b != null:
		r.set("b_wr", weakref(b))
	r.call("set_glow", 1.0)
	return r


## 流霞旋：两条绫绕 center 甩成半径 rr 的一圈，secs 秒（返回两条）
static func whirl(center: Node3D, pos: Vector3, rr: float, secs: float, on: bool) -> Array:
	var out: Array = []
	for k in 2:
		var r := _spawn("whirl", on, 0.9)
		if r == null:
			continue
		r.set("p0", pos)
		r.set("radius", rr)
		r.set("dur", secs)
		r.set("sway", float(k) * PI)
		if center != null:
			r.set("a_wr", weakref(center))
		out.append(r)
	return out


## 飞天绫舞：跟着 who 一路拖出一条宽绫（宽 w），secs 秒后从根往尖剥落
static func trail(who: Node3D, from: Vector3, w: float, secs: float, on: bool) -> MeshInstance3D:
	var r := _spawn("trail", on, w)
	if r == null:
		return null
	r.set("p0", from)
	r.set("dur", secs)
	if who != null:
		r.set("a_wr", weakref(who))
	r.call("set_glow", 1.0)
	return r


## 天女散花：n 条从 center 上方 h 米、半径 rr 的一圈天上垂下来的绫，secs 秒后一起往圈心收
static func hang(center: Vector3, h: float, rr: float, cnt: int, secs: float, on: bool) -> Array:
	var out: Array = []
	for k in cnt:
		var r := _spawn("hang", on, 1.0)
		if r == null:
			continue
		r.set("p0", center)
		r.set("height", h)
		r.set("radius", rr)
		r.set("sway", TAU * float(k) / float(cnt))
		r.set("dur", secs)
		out.append(r)
	return out


func _process(dt: float) -> void:
	if mode == "":
		return
	t += dt
	var u := clampf(t / maxf(dur, 0.01), 0.0, 1.0)
	var pts := PackedVector3Array()
	match mode:
		"lash":
			var root := _node_pos(a_wr, p0) if a_wr != null else p0
			# 伸出去 0.12 秒、停 0.08、从根往尖收（age）
			var ext := clampf(t / 0.12, 0.0, 1.0)
			ext = 1.0 - (1.0 - ext) * (1.0 - ext)
			var side := dir.cross(Vector3.UP)
			side = side.normalized() if side.length_squared() > 1e-4 else Vector3.RIGHT
			var seg := 14
			for i in seg + 1:
				var s := float(i) / float(seg) * length * ext
				var k := s / maxf(length, 0.1)
				var off := side * (sin(k * PI * 1.6 + 0.3) * 1.1 * (1.0 - k * 0.5) + sway * 1.8 * k) + Vector3.UP * sin(k * PI) * 0.6
				pts.append(root + dir * s + off * ext)
			set_age(clampf((t - 0.2) / 0.22, 0.0, 1.0))
		"rope":
			var root2 := _node_pos(a_wr, p0) if a_wr != null else p0
			var d := p1 - p0
			var reach := minf(t * speed, d.length())
			var back := 0.0
			var t_hit := d.length() / maxf(speed, 1.0)
			if t > t_hit + (0.12 if hit else 0.0):
				back = clampf((t - t_hit - (0.12 if hit else 0.0)) / (0.13 if hit else 0.4), 0.0, 1.0)
			var tip := root2 + (p1 - root2).normalized() * reach * (1.0 - back)
			var seg2 := 10
			var sd := (p1 - root2).cross(Vector3.UP).normalized() if (p1 - root2).cross(Vector3.UP).length_squared() > 1e-4 else Vector3.RIGHT
			for i in seg2 + 1:
				var k2 := float(i) / float(seg2)
				pts.append(root2.lerp(tip, k2) + sd * sin(k2 * PI * 2.0 + t * 20.0) * 0.25 * (1.0 - k2) * (1.0 - back))
		"pull":
			var a := _node_pos(a_wr, p1)
			var b := _node_pos(b_wr, p0)
			for i in 9:
				var k3 := float(i) / 8.0
				pts.append(b.lerp(a, k3))
			set_age(clampf((u - 0.75) / 0.25, 0.0, 1.0))
		"whirl":
			var c := _node_pos(a_wr, p0) - Vector3.UP * 0.3
			var spin := t * 9.0 + sway
			var arc := 3.4
			var rr := radius * clampf(t / 0.12, 0.2, 1.0)
			for i in 13:
				var k4 := float(i) / 12.0
				var ang := spin - arc * k4
				pts.append(c + Vector3(cos(ang), 0.25 * sin(ang * 2.0 + t * 5.0), sin(ang)) * rr)
			set_age(clampf((u - 0.8) / 0.2, 0.0, 1.0))
		"trail":
			var who := _node_pos(a_wr, p0)
			if _trail.is_empty() or _trail[_trail.size() - 1].distance_to(who) > 0.6:
				if t < dur * 0.55:
					_trail.append(who - Vector3.UP * 0.4)
			pts = _trail.duplicate()
			pts.reverse()
			if not pts.is_empty() and t < dur * 0.55:
				pts.insert(0, who - Vector3.UP * 0.4)
			set_age(clampf((u - 0.55) / 0.45, 0.0, 1.0))
		"hang":
			var top := p0 + Vector3.UP * height
			var a0 := sway + t * 0.6
			var gather := clampf((u - 0.78) / 0.22, 0.0, 1.0)
			var rr2 := radius * (1.0 - gather * 0.85)
			var drop := clampf(t / 0.35, 0.0, 1.0)
			for i in 11:
				var k5 := float(i) / 10.0
				var hh := height * (1.0 - k5 * drop * 0.95)
				var rk := lerpf(radius * 0.35, rr2, k5)
				pts.append(Vector3(p0.x, top.y, p0.z) + Vector3(cos(a0 + k5 * 0.8) * rk, hh - height, sin(a0 + k5 * 0.8) * rk))
			set_glow(gather)
	draw(pts, width)
	if t >= dur + 0.05:
		queue_free()
