extends RefCounted
## 飞瀑凝霜（2026-12-02）的画面：本机和联机共用同一套静态函数（远端 remote_fx 照调）。设计 _tasks/inherit/feipu_ningshuang/DESIGN.md 第七节。
##   配色 / 材质（fn_water.gdshader 水、fn_ice.gdshader 冰霜）/ 网格（带子、圈、圆盘、圆筒、冰刺、浪头，缓存挂 Vfx.root 的 meta）
##   warn       预警圈（半径 = 判定半径）       waterfall  瀑布从 12 米砸下来（落地一圈水花 + 方块水块溅开）
##   frost_fan  凝霜刺：扇面里一片冰刺拱起再碎   splash     水花（落地 / 浪头拍下）
##   curtain    冰瀑天垂的水帘（落下 0.5 秒，之后 fn_wall 接着冻成冰墙）   flood  冰河纪：水漫开 → 冻住 → 炸碎
##   shatter    冰碎成块                        manga      终结的漫画冲击帧（只本机）
## 用户 12-02：「不要用实体建模，都用虚影」—— 水 / 冰都是着色器面片 + 轮廓暗边，没有实心石块。故意不写 class_name。

const SH_WATER := preload("res://assets/inherit/feipu_ningshuang/fn_water.gdshader")
const SH_ICE := preload("res://assets/inherit/feipu_ningshuang/fn_ice.gdshader")
const QiFx := preload("res://scripts/qi_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const MANGA := preload("res://shaders/manga_frame.gdshader")
const FnSpray := preload("res://scripts/inherit/feipu_ningshuang/fn_spray.gd")
const FjFx := preload("res://scripts/fajue/fj_fx.gd")      # 12-02 用户：冰块的特效复用法诀里现成的（冰刺阵 / 冰壳 / 霜 / 冰片）

## 两套颜色（12-02 动漫版，照用户给的鬼灭「水之呼吸」参考图：饱和正蓝 + 白）：深蓝 lo / 正蓝 mid / 浅青 light / 白 hi / 笔触 ink；冰：霜 frost / 冰 ice / 冰暗部 deep
## 觉醒「寒冰」：水冻得发白 —— 本色换成冰青、暗部换成靛蓝（一眼看得出水「冻了」）
const PAL := {"lo": Color(0.02, 0.14, 0.45), "mid": Color(0.08, 0.45, 0.95), "light": Color(0.45, 0.82, 1.0), "hi": Color(0.95, 0.99, 1.0), "ink": Color(0.01, 0.07, 0.30),
		"frost": Color(0.92, 0.97, 1.0), "ice": Color(0.5, 0.82, 1.0), "deep": Color(0.04, 0.2, 0.55)}
const PAL_AW := {"lo": Color(0.08, 0.12, 0.45), "mid": Color(0.42, 0.72, 1.0), "light": Color(0.78, 0.94, 1.0), "hi": Color(1.0, 1.0, 1.0), "ink": Color(0.06, 0.06, 0.32),
		"frost": Color(1.0, 1.0, 1.0), "ice": Color(0.62, 0.86, 1.0), "deep": Color(0.08, 0.14, 0.5)}


static func ok() -> bool:
	return Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.is_inside_tree() and Vfx.mute < 1


static func pal(aw: bool) -> Dictionary:
	return PAL_AW if aw else PAL


static func main(aw: bool) -> Color:
	return pal(aw)["mid"]


static func floor_at(x: float, z: float) -> float:
	if not ok():
		return 0.0
	var cam := Vfx.root.get_viewport().get_camera_3d()
	for c: Node in ([cam, cam.get_parent()] if cam != null else []):
		if c == null:
			continue
		var f: Variant = c.get("floor_fn")
		if f is Callable and (f as Callable).is_valid():
			return float((f as Callable).call(x, z))
	return 0.0


static func _cam_d(p: Vector3) -> float:
	var cam := Vfx.root.get_viewport().get_camera_3d()
	return cam.global_position.distance_to(p) if cam != null else 99.0


# ---------- 材质 ----------

static func water_mat(aw: bool, shell := 0.0, body_a := 0.8, flow := 3.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH_WATER
	apply_water(m, aw)
	m.set_shader_parameter("shell", shell)
	m.set_shader_parameter("body_a", body_a)
	m.set_shader_parameter("flow", flow)
	m.set_shader_parameter("seed", randf() * 20.0)
	m.set_shader_parameter("alpha", 1.0)
	m.set_shader_parameter("age", 0.0)
	return m


static func apply_water(m: ShaderMaterial, aw: bool) -> void:
	var p := pal(aw)
	m.set_shader_parameter("col_light", p["light"])
	m.set_shader_parameter("col_hi", p["hi"])
	m.set_shader_parameter("col_mid", p["mid"])
	m.set_shader_parameter("col_lo", p["lo"])
	m.set_shader_parameter("col_ink", p["ink"])


static func ice_mat(aw: bool, flat := false, body_a := 0.85, unit := 1.0, tint := 0.45) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH_ICE
	apply_ice(m, aw)
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("flat_mode", 1.0 if flat else 0.0)
	m.set_shader_parameter("body_a", body_a)
	m.set_shader_parameter("seed", randf() * 30.0)
	m.set_shader_parameter("scale_m", unit)
	m.set_shader_parameter("crack", 0.3)
	m.set_shader_parameter("alpha", 1.0)
	m.set_shader_parameter("age", 0.0)
	return m


static func apply_ice(m: ShaderMaterial, aw: bool) -> void:
	var p := pal(aw)
	m.set_shader_parameter("col_frost", p["frost"])
	m.set_shader_parameter("col_ice", p["ice"])
	m.set_shader_parameter("col_deep", p["deep"])
	m.set_shader_parameter("col_ink", p["ink"])


# ---------- 网格（缓存挂 Vfx.root 的 meta）----------

## meta 的键只能是标识符（不能带小数点 / 负号）
static func _mkey(key: String) -> StringName:
	return StringName(key.replace(".", "p").replace("-", "m"))


static func _cached(key: String) -> Mesh:
	key = _mkey(key)
	if Vfx.root != null and Vfx.root.has_meta(key):
		return Vfx.root.get_meta(key)
	return null


static func _store(key: String, m: Mesh) -> Mesh:
	key = _mkey(key)
	if Vfx.root != null:
		Vfx.root.set_meta(key, m)
	return m


## 平躺的带子：沿 -Z 长 length、宽 w（UV.x = 米，UV.y 横跨，UV2.x 沿长 0 → 1）
static func strip(length: float, w: float) -> ArrayMesh:
	var key := "fn29_st_%.2f_%.2f" % [length, w]
	var c := _cached(key)
	if c != null:
		return c as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := clampi(int(length / 0.75), 2, 40)
	for i in n:
		var t0 := float(i) / float(n)
		var t1 := float(i + 1) / float(n)
		var quad := [[Vector3(-w * 0.5, 0.0, -length * t0), t0, 0.0], [Vector3(-w * 0.5, 0.0, -length * t1), t1, 0.0], [Vector3(w * 0.5, 0.0, -length * t1), t1, 1.0],
				[Vector3(-w * 0.5, 0.0, -length * t0), t0, 0.0], [Vector3(w * 0.5, 0.0, -length * t1), t1, 1.0], [Vector3(w * 0.5, 0.0, -length * t0), t0, 1.0]]
		for q: Array in quad:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(float(q[1]) * length, float(q[2])))
			st.set_uv2(Vector2(float(q[1]), 0.0))
			st.add_vertex(q[0])
	return _store(key, st.commit()) as ArrayMesh


## 平躺的一圈带子（半径 r、宽 w）
static func ring(r: float, w: float) -> ArrayMesh:
	var key := "fn29_rg_%.2f_%.2f" % [r, w]
	var c := _cached(key)
	if c != null:
		return c as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := clampi(int(r * 10.0), 16, 64)
	for i in n:
		var a0 := TAU * float(i) / float(n)
		var a1 := TAU * float(i + 1) / float(n)
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		var quad := [[d0 * (r - w * 0.5), a0 * r, 0.0], [d1 * (r - w * 0.5), a1 * r, 0.0], [d1 * (r + w * 0.5), a1 * r, 1.0],
				[d0 * (r - w * 0.5), a0 * r, 0.0], [d1 * (r + w * 0.5), a1 * r, 1.0], [d0 * (r + w * 0.5), a0 * r, 1.0]]
		for q: Array in quad:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(float(q[1]), float(q[2])))
			st.set_uv2(Vector2(0.5, 0.0))
			st.add_vertex(q[0])
	return _store(key, st.commit()) as ArrayMesh


## 平躺的圆盘（半径 1）：UV.y 从圆心 0.5 → 边上 1（着色器的 e = |v − 0.5| × 2 = 离圆心多远，只在边上画白沫 / 墨线）
static func disk() -> ArrayMesh:
	var key := "fn29_dk"
	var c := _cached(key)
	if c != null:
		return c as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 40
	var rings := 4
	for j in rings:
		var r0 := float(j) / float(rings)
		var r1 := float(j + 1) / float(rings)
		for i in n:
			var a0 := TAU * float(i) / float(n)
			var a1 := TAU * float(i + 1) / float(n)
			var pts := [[a0, r0], [a1, r0], [a1, r1], [a0, r0], [a1, r1], [a0, r1]]
			for q: Array in pts:
				var a := float(q[0])
				var r := float(q[1])
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(a * 3.0 + r * 4.0, 0.5 + 0.5 * r))
				st.set_uv2(Vector2(0.5, 0.0))
				st.add_vertex(Vector3(cos(a) * r, 0.0, sin(a) * r))
	return _store(key, st.commit()) as ArrayMesh


## 圆筒（瀑布）：半径 r、从 y = 0 往下长 h；UV.x = 离顶多远（米，水往下流 = flow 正）、UV.y 绕一圈 0 → 1、UV2.x 高度 0 → 1
static func column(r: float, h: float) -> ArrayMesh:
	var key := "fn29_col_%.2f_%.2f" % [r, h]
	var c := _cached(key)
	if c != null:
		return c as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sa := 18
	var sh := 8
	for j in sh:
		var t0 := float(j) / float(sh)
		var t1 := float(j + 1) / float(sh)
		for i in sa:
			var a0 := TAU * float(i) / float(sa)
			var a1 := TAU * float(i + 1) / float(sa)
			var pts := [[a0, t0], [a1, t0], [a1, t1], [a0, t0], [a1, t1], [a0, t1]]
			for q: Array in pts:
				var a := float(q[0])
				var t := float(q[1])
				var rr := r * (1.0 + 0.25 * t * t)      # 往下散开一点
				st.set_normal(Vector3(cos(a), 0.0, sin(a)))
				st.set_uv(Vector2(t * h, a / TAU))
				st.set_uv2(Vector2(t, 0.0))
				st.add_vertex(Vector3(cos(a) * rr, -h * t, sin(a) * rr))
	return _store(key, st.commit()) as ArrayMesh


## 瀑布的一股水（往下拧的宽带子）：从 y = 0 往下长 h，绕 turns 圈，半径 r0（顶）→ r1（底），带宽 w。
## UV.x = 沿带子离顶多远（米：水往下流 = flow 正）、UV.y 横跨、UV2.x 沿带子 0 → 1；法线朝外（视角光打出圆柱的明暗色阶）
static func twist(turns: float, r0: float, r1: float, h: float, w: float, phase: float) -> ArrayMesh:
	var key := "fn29_tw_%.2f_%.2f_%.2f_%.2f_%.2f_%.2f" % [turns, r0, r1, h, w, phase]
	var c := _cached(key)
	if c != null:
		return c as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := maxi(int(turns * 24.0) + 12, 16)
	var rows: Array = []
	var acc := 0.0
	var prev := Vector3.ZERO
	for i in n + 1:
		var t := float(i) / float(n)
		var a := phase + TAU * turns * t
		var r := lerpf(r0, r1, t * t)
		var p := Vector3(cos(a) * r, -h * t, sin(a) * r)
		if i > 0:
			acc += p.distance_to(prev)
		prev = p
		var rd := Vector3(cos(a), 0.0, sin(a))
		var tg := Vector3(-sin(a) * r * TAU * turns, -h, cos(a) * r * TAU * turns).normalized()
		var across := tg.cross(rd).normalized()
		rows.append([p - across * w * 0.5, p + across * w * 0.5, acc, t, rd])
	for i in n:
		var a0: Array = rows[i]
		var a1: Array = rows[i + 1]
		var quad := [[a0[0], 0.0, a0], [a1[0], 0.0, a1], [a1[1], 1.0, a1], [a0[0], 0.0, a0], [a1[1], 1.0, a1], [a0[1], 1.0, a0]]
		for q: Array in quad:
			var row: Array = q[2]
			st.set_normal(row[4])
			st.set_uv(Vector2(float(row[2]), float(q[1])))
			st.set_uv2(Vector2(float(row[3]), 0.0))
			st.add_vertex(q[0])
	return _store(key, st.commit()) as ArrayMesh


## 水花冠：一圈往外斜着窜起来的锯齿浪尖（半径 r、高 h、n 个尖），底在 y = 0。白浪花材质（foam 1）用
static func crown(r: float, h: float, n: int, sd: int) -> ArrayMesh:
	var key := "fn29_cr_%.2f_%.2f_%d_%d" % [r, h, n, sd]
	var c := _cached(key)
	if c != null:
		return c as ArrayMesh
	var rng := RandomNumberGenerator.new()
	rng.seed = sd
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		var a0 := TAU * (float(i) + rng.randf_range(-0.2, 0.2)) / float(n)
		var a1 := a0 + TAU / float(n) * rng.randf_range(0.9, 1.4)
		var am := (a0 + a1) * 0.5 + rng.randf_range(-0.15, 0.15)
		var hh := h * rng.randf_range(0.45, 1.15)
		var lean := rng.randf_range(1.15, 1.5)
		var b0 := Vector3(cos(a0), 0.0, sin(a0)) * r
		var b1 := Vector3(cos(a1), 0.0, sin(a1)) * r
		var mid := Vector3(cos(am), 0.0, sin(am))
		var tip := mid * r * lean + Vector3.UP * hh
		# 浪尖中间再鼓出一节（不是一根干巴巴的三角）
		var knee := mid * r * (1.0 + (lean - 1.0) * 0.45) + Vector3.UP * hh * 0.5 + Vector3(-sin(am), 0.0, cos(am)) * r * 0.08
		var nrm := (mid + Vector3.UP * 0.4).normalized()
		var tris := [[b0, 0.0, -0.5], [b1, 0.0, 0.5], [knee, 0.5, 0.15], [b0, 0.0, -0.5], [knee, 0.5, 0.15], [tip, 1.0, 0.0]]
		for q: Array in tris:
			var p: Vector3 = q[0]
			st.set_normal(nrm)
			st.set_uv(Vector2(am * r + float(q[2]), 0.5))
			st.set_uv2(Vector2(0.06 + 0.9 * float(q[1]), 0.0))
			st.add_vertex(p)
	return _store(key, st.commit()) as ArrayMesh


## 一根冰刺（四棱锥，底在 y = 0、尖在 y = h）
static func spike(h: float, w: float) -> ArrayMesh:
	var key := "fn29_sp_%.2f_%.2f" % [h, w]
	var c := _cached(key)
	if c != null:
		return c as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base := [Vector3(w, 0, 0), Vector3(0, 0, w), Vector3(-w, 0, 0), Vector3(0, 0, -w)]
	var tip := Vector3(w * 0.15, h, -w * 0.1)
	for i in 4:
		var a: Vector3 = base[i]
		var b: Vector3 = base[(i + 1) % 4]
		var n := (b - a).cross(tip - a).normalized()
		for v: Vector3 in [a, tip, b]:
			st.set_normal(-n)
			st.set_uv(Vector2(v.x + v.z, v.y))
			st.add_vertex(v)
	return _store(key, st.commit()) as ArrayMesh


## 浪头：一片往前卷的弧（宽 w 横着、高 h）。本地 -Z = 前；UV.x 沿宽（米），UV.y 沿弧 0（底）→ 1（浪尖）
static func curl(w: float, h: float) -> ArrayMesh:
	var key := "fn29_cu_%.2f_%.2f" % [w, h]
	var c := _cached(key)
	if c != null:
		return c as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := 10
	var ny := 8
	var prof: Array = []
	for j in ny + 1:
		var t := float(j) / float(ny)
		var a := t * PI * 0.85
		# 从后下方升起、在前上方卷过来
		prof.append(Vector3(0.0, sin(a) * h, h * 0.55 - (1.0 - cos(a)) * h * 0.6))
	for i in nx:
		for j in ny:
			var x0 := lerpf(-w * 0.5, w * 0.5, float(i) / float(nx))
			var x1 := lerpf(-w * 0.5, w * 0.5, float(i + 1) / float(nx))
			var p0: Vector3 = prof[j]
			var p1: Vector3 = prof[j + 1]
			var e0 := 1.0 - pow(absf(float(i) / float(nx) * 2.0 - 1.0), 3.0)
			var e1 := 1.0 - pow(absf(float(i + 1) / float(nx) * 2.0 - 1.0), 3.0)
			var quad := [[x0, p0, e0, float(j) / float(ny)], [x1, p0, e1, float(j) / float(ny)], [x1, p1, e1, float(j + 1) / float(ny)],
					[x0, p0, e0, float(j) / float(ny)], [x1, p1, e1, float(j + 1) / float(ny)], [x0, p1, e0, float(j + 1) / float(ny)]]
			for q: Array in quad:
				var pp: Vector3 = q[1]
				st.set_normal(Vector3(0.0, 0.3, -1.0).normalized())
				st.set_uv(Vector2(float(q[0]) + w * 0.5, float(q[3]) * 0.5 + 0.25))
				st.set_uv2(Vector2(0.5, 0.0))
				st.add_vertex(Vector3(float(q[0]), pp.y * float(q[2]), pp.z))
	return _store(key, st.commit()) as ArrayMesh


static func _mi(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


# ---------- 预警 / 瀑布 / 水花 ----------

## 地上一圈预警（半径 r = 判定半径）：外圈水带不动 + 内圈往里收 + 往里收的平躺波动
static func warn(g: Vector3, r: float, dur: float, aw: bool) -> Node3D:
	if not ok():
		return null
	var holder := Node3D.new()
	holder.name = "FnWarn"
	Vfx.root.add_child(holder)
	holder.global_position = g + Vector3.UP * 0.07
	var m := water_mat(aw, 0.0, 0.85, 4.0)
	var outer := _mi(ring(r, 0.34), m)
	holder.add_child(outer)
	var m2 := water_mat(aw, 0.0, 0.6, -4.0)
	var inner := _mi(ring(r, 0.24), m2)
	holder.add_child(inner)
	var tw := holder.create_tween()
	tw.set_parallel(true)
	tw.tween_property(inner, "scale", Vector3(0.12, 1.0, 0.12), maxf(dur, 0.05)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_method(func(x: float) -> void:
		m.set_shader_parameter("age", x)
		m2.set_shader_parameter("age", x), 0.0, 1.0, 0.2)
	tw.chain().tween_callback(holder.queue_free)
	QiFx.wave(g + Vector3.UP * 0.1, r * 1.1, main(aw), dur, true, 0.04)
	return holder


## 瀑布（动漫版）：从 g 上方 12 米拧着砸下来的一股实心水（三股宽带子拧成一根柱 + 里面一根实心芯，顺着带子的白色速度线往下流），
## fall 秒落到地面：一圈锯齿白浪花冠窜起来 + 漫天白水珠 + 地上一圈白浪往外推；之后水柱收细、一块块剥落
static func waterfall(g: Vector3, r: float, fall: float, aw: bool) -> void:
	if not ok():
		return
	var h := 12.0
	var top := g + Vector3.UP * h
	var holder := Node3D.new()
	holder.name = "FnFall"
	Vfx.root.add_child(holder)
	holder.global_position = top
	var mats: Array = []
	var core_m := water_mat(aw, 1.0, 1.0, 9.0)
	core_m.set_shader_parameter("lines", 9.0)
	mats.append(core_m)
	var core := _mi(column(r * 0.45, h), core_m)
	holder.add_child(core)
	var spin := Node3D.new()
	holder.add_child(spin)
	var n := 3
	for i in n:
		var m := water_mat(aw, 0.0, 1.0, 11.0 + 2.0 * float(i))
		m.set_shader_parameter("lines", 5.0)
		m.set_shader_parameter("jag", 0.35)
		mats.append(m)
		var band := _mi(twist(0.85, r * 0.42, r * 0.78, h, r * 1.25, TAU * float(i) / float(n)), m)
		spin.add_child(band)
	holder.scale = Vector3(1.0, 0.02, 1.0)
	var tw := holder.create_tween()
	tw.tween_property(holder, "scale", Vector3.ONE, maxf(fall, 0.05)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		impact(g, r, aw))
	tw.tween_interval(0.12)
	tw.tween_property(holder, "scale", Vector3(0.3, 1.0, 0.3), 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_method(func(x: float) -> void:
		for m2: ShaderMaterial in mats:
			m2.set_shader_parameter("age", x), 0.0, 1.0, 0.4)
	tw.tween_callback(holder.queue_free)
	var tw2 := spin.create_tween()
	tw2.tween_property(spin, "rotation:y", -2.6, maxf(fall, 0.05) + 0.65)
	# 落下来的一路：水柱头上（顶端）甩出来的水珠
	FnSpray.burst(top, Vector3.UP, 14, 5.0, 0.9, 0.32, aw)


## 瀑布落地那一下（动漫版）：两圈锯齿白浪花冠（一大一小、错开一拍）+ 往上 / 往外炸开的白水珠 + 地上一圈白浪往外推 + 平躺的空间波动
static func impact(g: Vector3, r: float, aw: bool) -> void:
	if not ok():
		return
	foam_crown(g, r, r * 1.15, aw, 0.0, 17)
	foam_crown(g, r * 0.6, r * 1.7, aw, 0.06, 11)
	# 漫天的白水珠：一把往上窜的（拉成竖条）+ 一把往四周甩的 + 一把慢慢飘的小碎点
	FnSpray.burst(g + Vector3.UP * 0.6, Vector3.UP, 56, 14.0, 0.7, 0.5, aw, g.y)
	FnSpray.burst(g + Vector3.UP * 0.4, Vector3.UP, 30, 9.0, 1.7, 0.38, aw, g.y)
	FnSpray.burst(g + Vector3.UP * 2.5, Vector3.UP, 24, 4.0, 1.8, 0.22, aw, g.y)
	foam_ring(g, r * 0.5, r * 1.55, 0.38, aw)
	QiFx.wave(g + Vector3.UP * 0.1, r * 1.6, main(aw), 0.45, false, 0.05)


## 一圈锯齿白浪花冠：从地里窜起来（0.07 秒）→ 往外胀、一块块剥落（0.4 秒）
static func foam_crown(g: Vector3, r: float, h: float, aw: bool, delay := 0.0, n := 14) -> void:
	if not ok():
		return
	var m := water_mat(aw, 0.0, 1.0, 4.0)
	m.set_shader_parameter("foam", 1.0)
	m.set_shader_parameter("jag", 0.0)
	var mi := _mi(crown(maxf(r, 0.3), maxf(h, 0.3), n, randi() % 6), m)
	Vfx.root.add_child(mi)
	mi.global_transform = Transform3D(Basis(Vector3.UP, randf() * TAU), g + Vector3.UP * 0.02)
	mi.scale = Vector3(0.8, 0.02, 0.8)
	var tw := mi.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_property(mi, "scale", Vector3.ONE, 0.07).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(1.35, 1.15, 1.35), 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "shader_parameter/age", 1.0, 0.42).set_delay(0.06)
	tw.chain().tween_callback(mi.queue_free)


## 地上一圈白浪往外推（r0 → r1，dur 秒，边推边剥落）
static func foam_ring(g: Vector3, r0: float, r1: float, dur: float, aw: bool) -> void:
	if not ok():
		return
	var m := water_mat(aw, 0.0, 1.0, 5.0)
	m.set_shader_parameter("foam", 1.0)
	var mi := _mi(ring(1.0, 0.34), m)
	Vfx.root.add_child(mi)
	mi.global_position = g + Vector3.UP * 0.06
	mi.scale = Vector3(r0, 1.0, r0)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(r1, 1.0, r1), dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "shader_parameter/age", 1.0, dur * 0.8).set_delay(dur * 0.3)
	tw.chain().tween_callback(mi.queue_free)


## 冲浪的尾浪：一条白泡沫带子（从 pos 往 dir 拖 len 米），0.7 秒里一块块剥落。两侧各一条 = 船尾那种 V 字白浪
static func foam_streak(pos: Vector3, dir: Vector3, len: float, w: float, aw: bool) -> void:
	if not ok():
		return
	var f := Vector3(dir.x, 0.0, dir.z)
	if f.length_squared() < 1e-4:
		return
	f = f.normalized()
	var m := water_mat(aw, 0.0, 1.0, 3.0)
	m.set_shader_parameter("foam", 1.0)
	m.set_shader_parameter("jag", 1.4)
	var mi := _mi(strip(len, w), m)
	Vfx.root.add_child(mi)
	var x := Vector3.UP.cross(-f).normalized()
	mi.global_transform = Transform3D(Basis(x, Vector3.UP, -f), pos)
	mi.scale = Vector3(0.5, 1.0, 0.4)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(1.4, 1.0, 1.0), 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "shader_parameter/age", 1.0, 0.55).set_delay(0.15)
	tw.chain().tween_callback(mi.queue_free)


## 冰瀑天垂的蓄势（前摇，PvP 读招）：脚下一圈白浪花 + 身后一股水往天上窜（一把往上的白水珠 + 一股往上拧的水）+ 往里收的平躺波动
static func raise_fx(pos: Vector3, back: Vector3, aw: bool) -> void:
	if not ok():
		return
	var g := Vector3(pos.x, floor_at(pos.x, pos.z), pos.z)
	var low := pos.y - g.y < 3.0
	var base := (g if low else pos - Vector3.UP) - back * 1.2
	foam_crown(base, 1.0, 1.6, aw, 0.0, 9)
	FnSpray.burst(base + Vector3.UP * 0.5, Vector3.UP, 36, 16.0, 0.25, 0.42, aw)
	var holder := Node3D.new()
	holder.name = "FnRaise"
	Vfx.root.add_child(holder)
	holder.global_position = base + Vector3.UP * 7.0
	var m := water_mat(aw, 0.0, 1.0, -12.0)
	m.set_shader_parameter("lines", 5.0)
	var band := _mi(twist(1.2, 0.5, 0.25, 7.0, 0.9, 0.0), m)
	holder.add_child(band)
	holder.scale = Vector3(1.0, 0.05, 1.0)
	holder.position.y -= 0.0
	var tw := holder.create_tween()
	tw.tween_property(holder, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "shader_parameter/age", 1.0, 0.3)
	tw.tween_callback(holder.queue_free)
	QiFx.wave((g if low else pos) + Vector3.UP * 0.1, 3.5, main(aw), 0.3, true, 0.05)


## 水花（动漫版）：一圈锯齿浪花冠 + 一把白水珠 + 地上一圈白浪 + 平躺的空间波动（k = 大小档）
static func splash(g: Vector3, r: float, aw: bool, k := 1.0) -> void:
	if not ok():
		return
	foam_crown(g, r * 0.7, r * 0.75 * k, aw, 0.0, 12)
	FnSpray.burst(g + Vector3.UP * 0.4, Vector3.UP, int(28.0 * k), 9.0 * k, 0.9, 0.36, aw, g.y)
	foam_ring(g, r * 0.4, r * 1.3, 0.34, aw)
	QiFx.wave(g + Vector3.UP * 0.1, r * 1.5, main(aw), 0.4, false, 0.04 * k)


# ---------- 冰 ----------

## 凝霜刺（12-02 用户：冰块的特效复用法诀里现成的）：扇面里几簇法诀的冰刺阵（FjFx.spikes：切面晶体 + 墨线）从地里顶出来，
## 地上一路法诀的霜（FjFx.frost），0.45 秒后冰刺碎成冰片（FjFx.spikes_break）
static func frost_fan(pos: Vector3, dir: Vector3, reach: float, half: float, aw: bool) -> void:
	if not ok():
		return
	var f := Vector3(dir.x, 0.0, dir.z)
	f = f.normalized() if f.length_squared() > 1e-4 else Vector3.FORWARD
	var g := Vector3(pos.x, floor_at(pos.x, pos.z), pos.z)
	var grounded := pos.y - g.y < 4.0
	if not grounded:
		g = pos - Vector3.UP * 1.0
	var n := 4 if Vfx.lite else 7
	for i in n:
		var u := (float(i) + randf_range(0.2, 0.8)) / float(n)
		var dist := lerpf(1.8, reach, u)
		var a := deg_to_rad(randf_range(-half, half) * (0.4 + 0.6 * u))
		var at := g + f.rotated(Vector3.UP, a) * dist
		if grounded:
			at.y = floor_at(at.x, at.z)
		if _cam_d(at) < 3.5:
			continue
		var delay := dist / 30.0
		var rad := lerpf(0.8, 1.35, u) * (1.15 if aw else 1.0)
		var tw := Vfx.root.create_tween()
		tw.tween_interval(delay)
		tw.tween_callback(func() -> void:
			if not ok():
				return
			var sp := FjFx.spikes(at, rad, 7)
			var tw2 := sp.create_tween()
			tw2.tween_interval(0.45)
			tw2.tween_callback(func() -> void: FjFx.spikes_break(sp)))
	if grounded:
		FjFx.frost(g + f * reach * 0.35, reach * 0.32, 0.6)
		FjFx.frost(g + f * reach * 0.75, reach * 0.3, 0.6)
	QiFx.wave(g + Vector3.UP * 0.1 + f * reach * 0.5, reach * 0.6, pal(aw)["ice"], 0.35, false, 0.04)


## 冰碎成块（法诀的冰片 FjFx.fragments）+ 一圈朝镜头的小空间波动
static func shatter(pos: Vector3, r: float, aw: bool, k := 1.0) -> void:
	if not ok():
		return
	FjFx.fragments(pos, "ice", int((5 if Vfx.lite else 9) * k), 8.0 * k, 0.42, Vector3.UP * 0.3, 0.5)
	if k >= 0.9:
		Vfx.space_ring(pos, r * 1.4, pal(aw)["ice"], 0.35, 0.04)


## 冰瀑天垂的水帘：中心 c（地面）、朝向 f（帘面法线）、宽 w、从 h 米高垂下，fall 秒落地
static func curtain(c: Vector3, f: Vector3, w: float, h: float, fall: float, aw: bool) -> void:
	if not ok():
		return
	var fn := Vector3(f.x, 0.0, f.z).normalized()
	var x := Vector3.UP.cross(fn).normalized()
	var holder := Node3D.new()
	holder.name = "FnCurtain"
	Vfx.root.add_child(holder)
	# 帘子 = 一条立着的带子：strip 沿 -Z 长 → 转成沿 -Y 往下垂
	var m := water_mat(aw, 0.0, 0.7, 10.0)
	var sheet := _mi(strip(h, w), m)
	holder.add_child(sheet)
	sheet.transform = Transform3D(Basis(x, -fn, Vector3.UP).orthonormalized(), Vector3.ZERO)
	holder.global_position = c + Vector3.UP * h
	holder.scale = Vector3(1.0, 1.0, 1.0)
	sheet.scale = Vector3(1.0, 1.0, 0.03)
	var tw := holder.create_tween()
	tw.tween_property(sheet, "scale", Vector3.ONE, maxf(fall, 0.05)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		var n := 3 if Vfx.lite else 5
		for i in n:
			splash(c + x * lerpf(-w * 0.45, w * 0.45, float(i) / float(n - 1)), 1.4, aw, 0.6))
	tw.tween_property(m, "shader_parameter/age", 1.0, 0.25)
	tw.tween_callback(holder.queue_free)


## 冰河纪：c（地面）身周 r 米的水漫开（rise 秒）→ 冻成冰面（hold 秒）→ 炸碎。返回圆盘节点
static func flood(c: Vector3, r: float, rise: float, hold: float, aw: bool) -> void:
	if not ok():
		return
	var holder := Node3D.new()
	holder.name = "FnFlood"
	Vfx.root.add_child(holder)
	holder.global_position = c + Vector3.UP * 0.06
	var mw := water_mat(aw, 0.0, 0.62, 2.0)
	var water := _mi(disk(), mw)
	holder.add_child(water)
	water.scale = Vector3(0.3, 1.0, 0.3)
	var mi_ice := ice_mat(aw, true, 0.9, 1.0, 0.8)
	var ice := _mi(disk(), mi_ice)
	ice.position = Vector3.UP * 0.02
	ice.visible = false
	holder.add_child(ice)
	ice.scale = Vector3(r, 1.0, r)
	var tw := holder.create_tween()
	tw.tween_property(water, "scale", Vector3(r, 1.0, r), maxf(rise, 0.05)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var cl: Array = []
	tw.tween_callback(func() -> void:
		water.visible = false
		ice.visible = true
		mi_ice.set_shader_parameter("crack", 1.0)
		# 冻住：法诀的霜铺满 + 一圈圈冰刺阵顶出来（复用法诀的冰）
		FjFx.frost(c, r * 0.78, hold + 0.2)
		var n := 5 if Vfx.lite else 9
		for i in n:
			var a := TAU * float(i) / float(n) + randf() * 0.3
			var at := c + Vector3(cos(a), 0.0, sin(a)) * r * randf_range(0.35, 0.85)
			at.y = floor_at(at.x, at.z)
			cl.append(FjFx.spikes(at, randf_range(1.0, 1.6), 8))
		QiFx.wave(c + Vector3.UP * 0.1, r * 1.1, pal(aw)["ice"], 0.4, true, 0.05))
	tw.tween_interval(maxf(hold, 0.05))
	tw.tween_callback(func() -> void:
		for sp: Variant in cl:
			if is_instance_valid(sp):
				FjFx.spikes_break(sp as MeshInstance3D)
		var n2 := 4 if Vfx.lite else 7
		for i in n2:
			var a2 := TAU * float(i) / float(n2)
			shatter(c + Vector3(cos(a2), 0.6, sin(a2)) * r * randf_range(0.3, 0.8), 1.5, aw, 1.0))
	tw.tween_property(mi_ice, "shader_parameter/age", 1.0, 0.35)
	tw.tween_callback(holder.queue_free)
	QiFx.wave(c + Vector3.UP * 0.1, r * 1.2, main(aw), rise, false, 0.05)


## 吃下 / 觉醒开场：脚下一圈水漫开、又结一圈霜
static func eat_burst(pos: Vector3, aw: bool) -> void:
	if not ok():
		return
	var g := Vector3(pos.x, floor_at(pos.x, pos.z), pos.z)
	var base := g if pos.y - g.y < 2.5 else pos - Vector3.UP * 1.0
	splash(base, 2.4, aw, 1.0)
	var m := ice_mat(aw, true, 0.85)
	var rg := _mi(ring(3.2, 0.5), m)
	Vfx.root.add_child(rg)
	rg.global_position = base + Vector3.UP * 0.06
	rg.scale = Vector3(0.3, 1.0, 0.3)
	var tw := rg.create_tween()
	tw.tween_interval(0.2)
	tw.tween_property(rg, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "shader_parameter/age", 1.0, 0.35)
	tw.tween_callback(rg.queue_free)
	CgFx.ring_warp(pos, Vector3.UP, 2.4, main(aw), 0.4, 0.05)


static func manga(center_world: Vector3, dur := 0.18) -> void:
	if not ok() or DisplayServer.get_name() == "headless":
		return
	var vp := Vfx.root.get_viewport()
	var cam := vp.get_camera_3d()
	var vs := vp.get_visible_rect().size
	var layer := CanvasLayer.new()
	layer.layer = 30
	Vfx.root.add_child(layer)
	var m := ShaderMaterial.new()
	m.shader = MANGA
	m.set_shader_parameter("k", 1.0)
	m.set_shader_parameter("invert", 1.0)
	m.set_shader_parameter("lines", 1.0)
	m.set_shader_parameter("seed", randf() * 50.0)
	m.set_shader_parameter("aspect", vs.x / maxf(vs.y, 1.0))
	m.set_shader_parameter("bars", 0.0)
	m.set_shader_parameter("dim", 0.0)
	m.set_shader_parameter("sil", 0.0)
	var cp := Vector2(0.5, 0.55)
	if cam != null and not cam.is_position_behind(center_world):
		cp = (cam.unproject_position(center_world) / vs).clamp(Vector2(0.15, 0.15), Vector2(0.85, 0.85))
	m.set_shader_parameter("center", cp)
	var rect := ColorRect.new()
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = m
	layer.add_child(rect)
	var tw := layer.create_tween()
	tw.tween_interval(dur)
	tw.tween_property(m, "shader_parameter/k", 0.0, 0.08)
	tw.tween_callback(layer.queue_free)


## 预热：水（带子 / 外壳）、冰（贴地 / 立体）各摆一份
static func warm_nodes() -> Array:
	var out: Array = []
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return out
	out.append(_mi(strip(1.0, 0.5), water_mat(false, 0.0)))
	out.append(_mi(column(0.3, 0.6), water_mat(true, 1.0)))
	out.append(_mi(strip(1.0, 0.5), ice_mat(false, true)))
	out.append(_mi(spike(0.6, 0.2), ice_mat(true, false)))
	var fm := water_mat(false, 0.0)
	fm.set_shader_parameter("foam", 1.0)
	out.append(_mi(crown(0.4, 0.4, 6, 1), fm))
	out.append_array(FjFx.warm_nodes())
	var sp: Variant = FnSpray.burst(Vector3.ZERO, Vector3.UP, 4, 0.1, 0.1, 0.05, false)
	if sp is Node3D:
		(sp as Node3D).get_parent().remove_child(sp)
		out.append(sp)
	return out
