extends Node3D
## 旋风破罡（2026-12-02）的龙卷 / 风带网格。一个节点 = 一根龙卷（外壳漏斗 + 三条螺旋风带 + 可选的墨色人影芯），本机和联机木偶同一套；
## 静态函数是配色、风的材质、网格（螺旋带 / 漏斗 / 圈 / 直带，缓存挂 Vfx.root 的 meta —— 技能脚本这一路不放 static var）。
## 用户 12-02 对这一批的话：「不要用实体建模，都用虚影」—— 龙卷不是一叠方块环，是风带 + 很淡的外壳（xp_wind.gdshader），轮廓压暗边、最外烧亮。
## 大小：常驻小旋风 0.55 米、旋风身 3 米、风柱 6 米、龙卷枪 4.5 米（横着）、九霄巨龙卷 14 米，同一套比例。
## 用法：var w = XpWind.make(高, 底半径, 顶半径, aw, kind)；w.grow(秒) / w.fade(秒)（散完自己删）/ w.set_aw(on)；kind 见 K_*。故意不写 class_name。

const SH := preload("res://assets/inherit/xuanfeng_pogang/xp_wind.gdshader")

const K_MINI := 0      # 常驻小旋风（不扬尘、风带少）
const K_BODY := 1      # 旋风身（里面一根墨色人影芯、底下扬尘）
const K_PILLAR := 2    # 风柱（底下扬尘、碎块被卷上去）
const K_SPEAR := 3     # 龙卷枪（横着，尖朝前）
const K_GIANT := 4     # 九霄巨龙卷

## 两套颜色（DESIGN 第二节）：暗 lo / 本色 mid / 亮 hi / 风线 streak / 墨线 ink
const PAL := {"lo": Color(0.03, 0.20, 0.20), "mid": Color(0.55, 0.95, 0.85), "hi": Color(0.95, 1.0, 1.0), "streak": Color(1.0, 1.0, 1.0), "ink": Color(0.01, 0.06, 0.07)}
const PAL_AW := {"lo": Color(0.08, 0.08, 0.20), "mid": Color(0.55, 0.60, 0.85), "hi": Color(0.90, 0.95, 1.0), "streak": Color(0.75, 0.95, 1.0), "ink": Color(0.02, 0.02, 0.06)}

var height := 3.0
var r_bot := 0.4
var r_top := 1.3
var aw := false
var kind := K_BODY
var spin := 5.0            # 风带绕轴转多快（弧度 / 秒）
var dust := true
var _mats: Array = []      # 这一根自己的材质（散 / 闪按根）
var _bands: Array = []
var _shell: MeshInstance3D = null
var _core: MeshInstance3D = null
var _t := 0.0
var _dust_t := 0.0
var _dying := false


static func pal(on: bool) -> Dictionary:
	return PAL_AW if on else PAL


static func ok() -> bool:
	return Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.is_inside_tree() and Vfx.mute < 1


## 风的材质：shell 0 风带 / 1 外壳；ink_core = 墨色人影芯（深色那套）
static func mat(on: bool, shell := 0.0, body_a := 0.78, flow := 6.0, ink_core := false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH
	apply_pal(m, on, ink_core)
	m.set_shader_parameter("shell", shell)
	m.set_shader_parameter("body_a", body_a)
	m.set_shader_parameter("flow", flow)
	m.set_shader_parameter("seed", randf() * 20.0)
	m.set_shader_parameter("alpha", 1.0)
	m.set_shader_parameter("age", 0.0)
	m.set_shader_parameter("flash", 0.0)
	return m


static func apply_pal(m: ShaderMaterial, on: bool, ink_core := false) -> void:
	if m == null:
		return
	var p := pal(on)
	if ink_core:
		# 墨色人影：本色压成墨、亮边是风色
		m.set_shader_parameter("col_mid", (p["ink"] as Color).lerp(p["lo"], 0.5))
		m.set_shader_parameter("col_lo", p["ink"])
		m.set_shader_parameter("col_hi", p["mid"])
		m.set_shader_parameter("col_ink", p["ink"])
		return
	m.set_shader_parameter("col_hi", p["streak"])
	m.set_shader_parameter("col_mid", p["mid"])
	m.set_shader_parameter("col_lo", p["lo"])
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


## 一条沿锥面往上绕的螺旋风带：turns 圈，从底半径 r0 绕到顶半径 r1，高 h，带宽 w。带子横跨方向在锥面上、垂直于走向（从侧面看是一道道斜的风带）
static func helix(turns: float, r0: float, r1: float, h: float, w: float, phase := 0.0) -> ArrayMesh:
	var key := "xp42_hx_%.2f_%.2f_%.2f_%.2f_%.2f_%.2f" % [turns, r0, r1, h, w, phase]
	var c := _cached(key)
	if c != null:
		return c as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := maxi(int(turns * 22.0), 8)
	var pts: Array = []
	for i in n + 1:
		var t := float(i) / float(n)
		var a := phase + TAU * turns * t
		var r := lerpf(r0, r1, pow(t, 1.25))
		pts.append(Vector3(cos(a) * r, h * t, sin(a) * r))
	var acc := 0.0
	var rows: Array = []
	for i in n + 1:
		var p: Vector3 = pts[i]
		var tg: Vector3 = (pts[mini(i + 1, n)] as Vector3) - (pts[maxi(i - 1, 0)] as Vector3)
		tg = tg.normalized()
		var rd := Vector3(p.x, 0.0, p.z)
		rd = rd.normalized() if rd.length_squared() > 1e-6 else Vector3.RIGHT
		var across := tg.cross(rd).normalized()
		if across.y < 0.0:
			across = -across
		if i > 0:
			acc += p.distance_to(pts[i - 1])
		var t := float(i) / float(n)
		var ww := w * (0.55 + 0.45 * sin(PI * t))
		rows.append([p - across * ww * 0.5, p + across * ww * 0.5, acc, t, rd])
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


## 漏斗外壳：底半径 r0 → 顶半径 r1，高 h；UV.x 绕一圈（米）+ 随高度扭一点（白条纹顺着螺旋走），UV.y / UV2.x = 高度 0 → 1
static func funnel(r0: float, r1: float, h: float) -> ArrayMesh:
	var key := "xp42_fn_%.2f_%.2f_%.2f" % [r0, r1, h]
	var c := _cached(key)
	if c != null:
		return c as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sa := 22
	var sh := 9
	var grid: Array = []
	for j in sh + 1:
		var t := float(j) / float(sh)
		var r := lerpf(r0, r1, pow(t, 1.35)) * (1.0 + 0.06 * sin(t * 9.0))
		var row: Array = []
		for i in sa + 1:
			var a := TAU * float(i) / float(sa)
			var p := Vector3(cos(a) * r, h * t, sin(a) * r)
			var nrm := Vector3(cos(a), (r0 - r1) / maxf(h, 0.01), sin(a)).normalized()
			row.append([p, nrm, Vector2(a * maxf(r, 0.3) + t * h * 0.9, t), t])
		grid.append(row)
	for j in sh:
		for i in sa:
			var q := [grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j][i], grid[j + 1][i + 1], grid[j + 1][i]]
			for v: Array in q:
				st.set_normal(v[1])
				st.set_uv(v[2])
				st.set_uv2(Vector2(float(v[3]), 0.0))
				st.add_vertex(v[0])
	return _store(key, st.commit()) as ArrayMesh


## 平躺的一圈风带（半径 r、带宽 w）：预警圈、破罡小风环（立起来用）
static func ring(r: float, w: float) -> ArrayMesh:
	var key := "xp42_rg_%.2f_%.2f" % [r, w]
	var c := _cached(key)
	if c != null:
		return c as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := clampi(int(r * 10.0), 18, 64)
	for i in n:
		var a0 := TAU * float(i) / float(n)
		var a1 := TAU * float(i + 1) / float(n)
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		var u0 := a0 * r
		var u1 := a1 * r
		var quad := [[d0 * (r - w * 0.5), u0, 0.0], [d1 * (r - w * 0.5), u1, 0.0], [d1 * (r + w * 0.5), u1, 1.0],
				[d0 * (r - w * 0.5), u0, 0.0], [d1 * (r + w * 0.5), u1, 1.0], [d0 * (r + w * 0.5), u0, 1.0]]
		for q: Array in quad:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(float(q[1]), float(q[2])))
			st.set_uv2(Vector2(0.5, 0.0))
			st.add_vertex(q[0])
	return _store(key, st.commit()) as ArrayMesh


## 一条直的风带（沿 -Z 长 len、宽 w，平躺在 XZ 上）：地上的风痕、风刃身后的风丝
static func strip(length: float, w: float) -> ArrayMesh:
	var key := "xp42_st_%.2f_%.2f" % [length, w]
	var c := _cached(key)
	if c != null:
		return c as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := clampi(int(length / 0.8), 2, 40)
	for i in n:
		var t0 := float(i) / float(n)
		var t1 := float(i + 1) / float(n)
		var z0 := -length * t0
		var z1 := -length * t1
		var quad := [[Vector3(-w * 0.5, 0.0, z0), t0, 0.0], [Vector3(-w * 0.5, 0.0, z1), t1, 0.0], [Vector3(w * 0.5, 0.0, z1), t1, 1.0],
				[Vector3(-w * 0.5, 0.0, z0), t0, 0.0], [Vector3(w * 0.5, 0.0, z1), t1, 1.0], [Vector3(w * 0.5, 0.0, z0), t0, 1.0]]
		for q: Array in quad:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(float(q[1]) * length, float(q[2])))
			st.set_uv2(Vector2(float(q[1]), 0.0))
			st.add_vertex(q[0])
	return _store(key, st.commit()) as ArrayMesh


# ---------- 一根龙卷 ----------

## 造一根龙卷（没挂到树上：调用的人 add_child）。h 高、r0 底半径、r1 顶半径
static func make(h: float, r0: float, r1: float, on: bool, k: int) -> Node3D:
	var w: Node3D = (load("res://scripts/inherit/xuanfeng_pogang/xp_wind.gd") as GDScript).new()
	w.set("height", h)
	w.set("r_bot", r0)
	w.set("r_top", r1)
	w.set("aw", on)
	w.set("kind", k)
	w.set("dust", k == K_BODY or k == K_PILLAR or k == K_GIANT)
	w.set("spin", 9.0 if k == K_MINI else (6.0 if k != K_GIANT else 3.2))
	w.name = "XpWind"
	return w


func _ready() -> void:
	var lite := Vfx.lite
	var nb := 2 if kind == K_MINI else (3 if lite or kind != K_GIANT else 4)
	var turns := clampf(height / (0.45 if kind == K_MINI else 1.25), 1.2, 7.0)
	var bw := clampf(height * (0.18 if kind == K_MINI else 0.085), 0.09, 1.5)
	var sm := mat(aw, 1.0, 0.1 if kind != K_MINI else 0.32, 4.0)
	_mats.append(sm)
	_shell = MeshInstance3D.new()
	_shell.mesh = funnel(r_bot * 0.85, r_top * 0.9, height)
	_shell.material_override = sm
	_shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shell)
	for i in nb:
		var bm := mat(aw, 0.0, 0.8, 7.0 if kind != K_GIANT else 9.0)
		_mats.append(bm)
		var mi := MeshInstance3D.new()
		var rk := 1.0 + 0.1 * float(i % 2) - 0.06 * float(i / 2)
		mi.mesh = helix(turns * (1.0 - 0.12 * float(i)), r_bot * rk, r_top * rk * 1.04, height * (1.0 - 0.04 * float(i)), bw, TAU * float(i) / float(nb))
		mi.material_override = bm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_bands.append(mi)
	if kind == K_BODY:
		# 里面一根转着的墨色人影芯（人藏进旋风里）
		var cm := mat(aw, 1.0, 0.55, 3.0, true)
		_mats.append(cm)
		_core = MeshInstance3D.new()
		_core.mesh = funnel(0.28, 0.42, 1.9)
		_core.material_override = cm
		_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_core.position = Vector3(0.0, 0.25, 0.0)
		add_child(_core)
	if kind == K_GIANT:
		for m: ShaderMaterial in _mats:
			m.set_shader_parameter("near_fade", Vector2(3.0, 9.0))


func _process(dt: float) -> void:
	_t += dt
	for i in _bands.size():
		var b := _bands[i] as MeshInstance3D
		b.rotation.y -= dt * spin * (1.0 + 0.18 * float(i))
	if _shell != null:
		_shell.rotation.y -= dt * spin * 0.45
	if _core != null:
		_core.rotation.y -= dt * 11.0
	# 一点点摆（风不是死的）
	if kind != K_SPEAR:
		rotation.x = sin(_t * 1.7) * 0.05
		rotation.z = sin(_t * 1.3 + 1.0) * 0.05
	if dust and not _dying and is_inside_tree():
		_dust_t -= dt
		if _dust_t <= 0.0:
			_dust_t = (0.5 if Vfx.lite else 0.28) * (0.6 if kind == K_GIANT else 1.0)
			var p := global_position
			Vfx.dust(p + Vector3.UP * 0.1, 3 if Vfx.lite else 5, 3.5 if kind != K_GIANT else 7.0, clampf(r_bot, 0.6, 2.0))


func set_aw(on: bool) -> void:
	aw = on
	for m: ShaderMaterial in _mats:
		apply_pal(m, on, _core != null and m == _core.material_override)


## 鼓亮一下（命中 / 结束）
func flash(v := 0.8, dur := 0.25) -> void:
	for m: ShaderMaterial in _mats:
		m.set_shader_parameter("flash", v)
	var tw := create_tween()
	tw.tween_method(func(x: float) -> void:
		for m: ShaderMaterial in _mats:
			m.set_shader_parameter("flash", x), v, 0.0, dur)


## 从地里钻出来：竖直方向从 0.05 长到 1
func grow(dur: float) -> void:
	scale = Vector3(0.6, 0.05, 0.6)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE, maxf(dur, 0.01)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## 散掉（age 0 → 1，往外胀一点、转慢），散完自己删
func fade(dur := 0.4) -> void:
	if _dying:
		return
	_dying = true
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_method(func(x: float) -> void:
		for m: ShaderMaterial in _mats:
			m.set_shader_parameter("age", x), 0.0, 1.0, maxf(dur, 0.01))
	tw.tween_property(self, "scale", scale * Vector3(1.25, 1.08, 1.25), maxf(dur, 0.01))
	tw.tween_property(self, "spin", spin * 0.4, maxf(dur, 0.01))
	tw.chain().tween_callback(queue_free)


func dying() -> bool:
	return _dying


## 预热：风带 / 外壳 / 墨芯三种参数组合各摆一份
static func warm_nodes() -> Array:
	var out: Array = []
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return out
	for spec: Array in [[false, 0.0, false], [true, 1.0, false], [false, 1.0, true]]:
		var mi := MeshInstance3D.new()
		mi.mesh = helix(1.5, 0.3, 0.5, 0.6, 0.12, 0.0) if float(spec[1]) < 0.5 else funnel(0.3, 0.5, 0.6)
		mi.material_override = mat(bool(spec[0]), float(spec[1]), 0.5, 4.0, bool(spec[2]))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.append(mi)
	return out
