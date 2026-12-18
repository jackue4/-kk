extends RefCounted
## 落英回风（2026-12-02，凡阶 · 护；设计 _tasks/inherit/luoying_huifeng/DESIGN.md §七）的公共画面：配色、花瓣 / 五瓣花 / 樱枝的件、风线、旋花、
## 倒流的暗角、落英镖的尾巴、落英障、回风斩、风墙。本机（kit）和联机（remote_fx / look）共用，全是静态函数。
## 做法照 _tasks/vfx/传承特效手册.md：花瓣一律「深玫红芯 + 粉瓣 + 墨边」三层（白格子地上浅粉会糊）；风线是嫩绿细带 + 墨边；
## 樱枝 = dragon_body._prism 拼的方块枝干 + dragon_half 着色器（化龙预热里编过）换成树皮配色。
## 新着色器只有 lh_petal.gdshader（MultiMesh 版 + 普通版都进 warm_nodes）；倒流的暗角是程序画的一张小图（不读屏幕、不现算噪声）。
## 网格 / 材质缓存挂在 Vfx.root 的 meta 上（不放 static var）。故意不写 class_name。

const DragonBody := preload("res://scripts/heroes/dragon_body.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")
const Sfx := preload("res://scripts/sfx.gd")
const SH_PETAL := preload("res://scripts/inherit/luoying_huifeng/lh_petal.gdshader")
const SH_HALF := preload("res://shaders/dragon_half.gdshader")
const SH_LINE := preload("res://shaders/dragon_half_outline.gdshader")
const MANGA := preload("res://shaders/manga_frame.gdshader")

## 平时 = 樱粉 + 嫩绿风线；觉醒 = 绯樱夜（深绯 + 墨）
const PAL := {"core": Color(0.35, 0.08, 0.18), "body": Color(1.0, 0.62, 0.78), "hi": Color(1.0, 0.94, 0.96), "wind": Color(0.6, 0.95, 0.72),
	"ink": Color(0.1, 0.02, 0.05), "main": Color(1.0, 0.55, 0.74), "bark_lo": Color(0.1, 0.05, 0.04), "bark_hi": Color(0.36, 0.22, 0.17),
	"bud": Color(1.0, 0.7, 0.85)}
const PAL_AW := {"core": Color(0.18, 0.02, 0.08), "body": Color(0.92, 0.18, 0.42), "hi": Color(1.0, 0.75, 0.85), "wind": Color(0.95, 0.85, 0.9),
	"ink": Color(0.02, 0.0, 0.01), "main": Color(0.92, 0.2, 0.44), "bark_lo": Color(0.03, 0.01, 0.02), "bark_hi": Color(0.18, 0.08, 0.1),
	"bud": Color(1.0, 0.35, 0.5)}


static func pal(aw: bool) -> Dictionary:
	return PAL_AW if aw else PAL


static func ok() -> bool:
	return HeroFx.ok() and Vfx.mute < 1


static func floor_at(x: float, z: float) -> float:
	if not HeroFx.ok():
		return 0.0
	var cam := Vfx.root.get_viewport().get_camera_3d()
	for c: Node in ([cam, cam.get_parent()] if cam != null else []):
		if c == null:
			continue
		var f: Variant = c.get("floor_fn")
		if f is Callable and (f as Callable).is_valid():
			return float((f as Callable).call(x, z))
	return 0.0


static func facing_of(n: Node3D) -> Vector3:
	var p: Node = n
	for i in 7:
		if p == null:
			break
		var v: Variant = p.get("visual")
		if v is Node3D and is_instance_valid(v):
			var f := -(v as Node3D).global_basis.z
			f.y = 0.0
			if f.length_squared() > 1e-5:
				return f.normalized()
		p = p.get_parent()
	if n == null or not is_instance_valid(n):
		return Vector3.FORWARD
	var f2 := -n.global_basis.z
	f2.y = 0.0
	return f2.normalized() if f2.length_squared() > 1e-5 else Vector3.FORWARD


static func _cam() -> Camera3D:
	return Vfx.root.get_viewport().get_camera_3d() if HeroFx.ok() else null


static func _meta(key: String) -> Variant:
	return Vfx.root.get_meta(key) if Vfx.root != null and Vfx.root.has_meta(key) else null


static func _keep(key: String, v: Variant) -> Variant:
	if Vfx.root != null:
		Vfx.root.set_meta(key, v)
	return v


# ---------- 网格 ----------

## 一片花瓣：1 × 1 的方片（本地 XY 平面，UV.y 0 = 瓣尖在 +Y）
static func petal_quad() -> Mesh:
	var m: Variant = _meta("lh10_petal_quad")
	if m != null:
		return m
	var q := QuadMesh.new()
	q.size = Vector2(0.62, 1.0)
	return _keep("lh10_petal_quad", q)


## 五瓣花（单位大小：直径 1，本地 XY 平面，花心在原点）：五张花瓣片绕一圈、根部压在花心，稍微往前翘（像一朵开着的樱花）
static func blossom_mesh() -> ArrayMesh:
	var m: Variant = _meta("lh10_blossom")
	if m != null:
		return m
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 5:
		var a := TAU * float(k) / 5.0
		var d := Vector3(cos(a), sin(a), 0.0)
		var side := Vector3(-sin(a), cos(a), 0.0)
		var root := d * 0.04
		var tip := d * 0.5 + Vector3(0, 0, 0.12)
		var w := 0.17
		var v0 := root - side * w
		var v1 := root + side * w
		var v2 := tip + side * w
		var v3 := tip - side * w
		# UV：x 横、y 0 = 瓣尖（同 QuadMesh 的朝向：上 = 0）
		for tri: Array in [[v0, Vector2(0, 1), v1, Vector2(1, 1), v2, Vector2(1, 0)], [v0, Vector2(0, 1), v2, Vector2(1, 0), v3, Vector2(0, 0)]]:
			for j in 3:
				st.set_uv(tri[j * 2 + 1])
				st.set_normal(Vector3(0, 0, 1))
				st.add_vertex(tri[j * 2])
	return _keep("lh10_blossom", st.commit())


## 樱枝（单位：0.9 米长，根在原点、往 +Y 斜上长）：一根主枝 + 三根分枝；返回 [网格, 花团的位置（本地）]
static func branch_mesh() -> Array:
	var m: Variant = _meta("lh10_branch")
	if m != null:
		return m
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := Vector3(0, 0, 1)
	var pts: Array = []
	var segs: Array = [
		[Vector3(0, 0, 0), Vector3(0.02, 0.45, 0.0), 0.11, 0.08],
		[Vector3(0.02, 0.45, 0.0), Vector3(-0.08, 0.9, 0.02), 0.08, 0.045],
		[Vector3(0.02, 0.32, 0.0), Vector3(0.3, 0.58, 0.04), 0.06, 0.035],
		[Vector3(0.0, 0.6, 0.0), Vector3(-0.32, 0.78, 0.02), 0.055, 0.03],
		[Vector3(0.1, 0.52, 0.0), Vector3(0.22, 0.86, -0.02), 0.045, 0.025],
	]
	for sg: Array in segs:
		DragonBody._prism(st, sg[0], sg[1], sg[2], sg[3], sg[2], sg[3], h, Vector2(0.1, 0.55), Vector2(0.0, 0.0), 0.0)
	pts = [Vector3(-0.08, 0.92, 0.02), Vector3(0.32, 0.6, 0.04), Vector3(-0.34, 0.8, 0.02), Vector3(0.23, 0.88, -0.02), Vector3(0.05, 0.5, 0.06)]
	var out := [st.commit(), pts]
	return _keep("lh10_branch", out)


# ---------- 材质 ----------

static func petal_mat(aw: bool, inst: bool, glow := 1.0) -> ShaderMaterial:
	var key := "lh10_pmat_%d_%d_%d" % [1 if aw else 0, 1 if inst else 0, int(glow * 10.0)]
	var m0: Variant = _meta(key)
	if m0 != null:
		return m0
	var m := new_petal_mat(aw, inst, glow)
	return _keep(key, m)


static func new_petal_mat(aw: bool, inst: bool, glow := 1.0) -> ShaderMaterial:
	var p := pal(aw)
	var m := ShaderMaterial.new()
	m.shader = SH_PETAL
	m.set_shader_parameter("col_core", p["core"])
	m.set_shader_parameter("col_body", p["body"])
	m.set_shader_parameter("col_hi", p["hi"])
	m.set_shader_parameter("col_ink", p["ink"])
	m.set_shader_parameter("alpha", 1.0)
	m.set_shader_parameter("glow", glow)
	m.set_shader_parameter("use_inst", inst)
	return m


static func apply_petal(m: ShaderMaterial, aw: bool) -> void:
	if m == null:
		return
	var p := pal(aw)
	m.set_shader_parameter("col_core", p["core"])
	m.set_shader_parameter("col_body", p["body"])
	m.set_shader_parameter("col_hi", p["hi"])
	m.set_shader_parameter("col_ink", p["ink"])


static func bark_mat(aw: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH_HALF
	var line := ShaderMaterial.new()
	line.shader = SH_LINE
	line.set_shader_parameter("width", 0.018)
	line.set_shader_parameter("fade", 1.0)
	m.next_pass = line
	m.set_shader_parameter("fade", 1.0)
	m.set_shader_parameter("pulse", 0.0)
	apply_bark(m, aw)
	return m


static func apply_bark(m: ShaderMaterial, aw: bool) -> void:
	var p := pal(aw)
	m.set_shader_parameter("col_hi", p["bark_hi"])
	m.set_shader_parameter("col_lo", p["bark_lo"])
	m.set_shader_parameter("col_glow", p["body"])
	m.set_shader_parameter("col_accent", p["wind"])
	m.set_shader_parameter("glow_k", 1.0)
	var line := m.next_pass as ShaderMaterial
	if line != null:
		line.set_shader_parameter("line_color", p["ink"])


static func set_fade(m: ShaderMaterial, v: float) -> void:
	if m == null:
		return
	m.set_shader_parameter("fade", v)
	var line := m.next_pass as ShaderMaterial
	if line != null:
		line.set_shader_parameter("fade", v)


static func blossom_node(aw: bool, size: float, mat: ShaderMaterial = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = blossom_mesh()
	mi.material_override = mat if mat != null else petal_mat(aw, false)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3.ONE * size
	return mi


# ---------- 线 / 花 ----------

## 嫩绿风线一道（墨边 + 风色 + 白芯）
static func wind_line(a: Vector3, b: Vector3, aw: bool, w := 1.0, hold := 0.08) -> void:
	if not ok() or a.distance_to(b) < 0.3:
		return
	var c := _cam()
	if c != null:
		var d := b - a
		var l := d.length()
		var k := 0.0
		while k < 1.0 and (a + d * k).distance_to(c.global_position) < 4.0:
			k += 0.5 / l
		if k >= 0.95:
			return
		a = a + d * k
	var p := pal(aw)
	Vfx._stroke(a, b, p["ink"], 0.34 * w, hold, 0.2)
	Vfx._stroke(a + Vector3.UP * 0.03, b + Vector3.UP * 0.03, p["wind"], 0.17 * w, hold, 0.22)
	Vfx._stroke(a + Vector3.UP * 0.05, b + Vector3.UP * 0.05, Color.WHITE, 0.05 * w, hold * 0.7, 0.14)


## 一把花瓣炸开（落点 / 接回 / 吃下）：cloud 可以给现成的
static func burst(pos: Vector3, aw: bool, n := 14, spd := 6.0, life := 0.9, size := 0.32) -> void:
	if not ok():
		return
	var c := _cloud(aw, n)
	if c == null:
		return
	var m := n if not Vfx.lite else maxi(n / 2, 4)
	for i in m:
		var d := Vector3(randf_range(-1, 1), randf_range(-0.2, 1.0), randf_range(-1, 1)).normalized()
		c.call("emit", pos + d * 0.2, d * spd * randf_range(0.5, 1.0), life * randf_range(0.7, 1.2), size * randf_range(0.8, 1.2), 7.0, 2.2, 2.5)


static func _cloud(aw: bool, n: int) -> Node3D:
	var gs: GDScript = load("res://scripts/inherit/luoying_huifeng/lh_petals.gd")
	return gs.call("make", aw, n, false)


## 旋花（回风斩的起点 / 倒流的终点标记）：一朵 0.6 米的五瓣花平躺慢转 + 六片花瓣绕着转，dur 秒后散掉。返回节点
static func whirl(pos: Vector3, aw: bool, dur: float, size := 0.8) -> Node3D:
	if not ok():
		return null
	var root := Node3D.new()
	Vfx.root.add_child(root)
	root.global_position = pos
	var fl := blossom_node(aw, size)
	root.add_child(fl)
	fl.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	var petals: Array = []
	for k in 6:
		var pm := MeshInstance3D.new()
		pm.mesh = petal_quad()
		pm.material_override = petal_mat(aw, false)
		pm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(pm)
		petals.append(pm)
	var t0 := [0.0]
	var wr: WeakRef = weakref(root)
	var tw := root.create_tween()
	tw.tween_method(func(t: float) -> void:
		var r: Variant = wr.get_ref()
		if r == null or not is_instance_valid(r):
			return
		var a0 := t * 5.0
		(r as Node3D).rotation.y = a0 * 0.4
		for k2 in petals.size():
			var pm2 := petals[k2] as MeshInstance3D
			if not is_instance_valid(pm2):
				continue
			var a := a0 + TAU * float(k2) / 6.0
			var rr := size * 0.9 + 0.12 * sin(t * 6.0 + float(k2))
			pm2.position = Vector3(cos(a) * rr, 0.25 + 0.3 * sin(a * 0.5 + t * 3.0), sin(a) * rr)
			pm2.rotation = Vector3(0.6, -a, 0.4)
			pm2.scale = Vector3.ONE * 0.32 * size / 0.8
		var k3: float = clampf((dur - t) / 0.25, 0.0, 1.0) * clampf(t / 0.12, 0.0, 1.0)
		(r as Node3D).scale = Vector3.ONE * maxf(k3, 0.01), 0.0, dur, dur)
	tw.tween_callback(root.queue_free)
	return root


## 落英镖出手：一扇立着的空间波动
static func dart_cast(pos: Vector3, fwd: Vector3, aw: bool) -> void:
	if not ok():
		return
	var p := pal(aw)
	CgFx.ring_warp(pos + fwd * 1.2, fwd, 1.4, p["body"], 0.3, 0.045)
	burst(pos + fwd * 0.6, aw, 6, 4.0, 0.5, 0.25)
	Sfx.play("inh_luoying_huifeng_sig", -2.0)


## 回风斩：冲出去那一道（风线 + 一串花瓣 + 立着的破空圈）；back = 回程（风线倒卷、花瓣往回飞）
static func slash_line(a: Vector3, b: Vector3, aw: bool, back := false) -> void:
	if not ok():
		return
	var p := pal(aw)
	wind_line(a, b, aw, 1.3 if not back else 1.0)
	var d := b - a
	var l := d.length()
	if l < 0.2:
		return
	var c := _cloud(aw, 24)
	if c != null:
		var n := int(l / (0.9 if Vfx.lite else 0.5))
		for i in n:
			var u := float(i) / float(maxi(n, 1))
			var at := a.lerp(b, u) + Vector3(randf_range(-0.4, 0.4), randf_range(-0.3, 0.5), randf_range(-0.4, 0.4))
			var v := (-d if back else d).normalized() * randf_range(2.0, 5.0) + Vector3.UP * randf_range(0.0, 1.5)
			c.call("emit", at, v, randf_range(0.6, 1.0), randf_range(0.22, 0.34), 8.0, 2.0, 1.5)
	if not back:
		# 前锋推开空气：沿冲刺路线每 3 米一圈立着的波动（贴着镜头的跳过），终点再一圈大的
		var n2 := int(l / (5.0 if Vfx.lite else 3.0))
		for k in range(1, n2 + 1):
			var at2 := a.lerp(b, float(k) / float(n2 + 1))
			var cm := _cam()
			if cm == null or cm.global_position.distance_to(at2) > 4.5:
				CgFx.ring_warp(at2, d.normalized(), 1.3, p["wind"], 0.28, 0.045)
		CgFx.ring_warp(b, d.normalized(), 1.7, p["wind"], 0.3, 0.055)
		Vfx.space_ring(b, 1.1, p["body"], 0.3, 0.04)
	Sfx.play("whoosh_fist" if not back else "swing", -5.0, 1.2 if not back else 0.8)


## 斩中一下：一道斜斩线（墨 + 粉 + 白）+ 一把花瓣
static func cut(pos: Vector3, dir: Vector3, aw: bool, k := 1.0) -> void:
	if not ok():
		return
	var p := pal(aw)
	var side := dir.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 1e-4 else Vector3.RIGHT
	var d := (side + Vector3.UP * 0.6).normalized()
	var l := 3.2 * k
	Vfx._stroke(pos - d * l * 0.5, pos + d * l * 0.5, p["ink"], 0.5 * k, 0.06, 0.18)
	Vfx._stroke(pos - d * l * 0.5, pos + d * l * 0.5, p["body"], 0.26 * k, 0.05, 0.2)
	Vfx._stroke(pos - d * l * 0.5, pos + d * l * 0.5, Color.WHITE, 0.08 * k, 0.06, 0.14)
	burst(pos, aw, 8, 5.0, 0.6, 0.26)


## 落英障 / 落英阵：身周一圈花瓣风暴（花瓣绕着人转 + 平躺的风圈），dur 秒。返回花瓣群（调用方每帧挪中心）
static func storm(c: Vector3, r: float, dur: float, aw: bool) -> Node3D:
	if not ok():
		return null
	var p := pal(aw)
	var cl := _cloud(aw, 90 if not Vfx.lite else 46)
	if cl == null:
		return null
	cl.call("orbit", c, 2.4, r * 0.85)
	var n := 60 if not Vfx.lite else 30
	for i in n:
		var a := TAU * float(i) / float(n)
		var rr := r * randf_range(0.55, 1.0)
		var at := c + Vector3(cos(a) * rr, randf_range(-0.8, 1.6), sin(a) * rr)
		cl.call("emit", at, Vector3.ZERO, dur * randf_range(0.85, 1.05), randf_range(0.26, 0.4), 6.0, 0.4, 0.0)
	var fy := floor_at(c.x, c.z)
	QiFx.wave(Vector3(c.x, fy, c.z) if c.y - fy < 3.0 else c, r * 1.15, p["wind"], 0.45, false, 0.04)
	Sfx.play("elem_petal_cast", -4.0, 0.91)
	return cl


## 倒流的暗角：屏幕四角一圈淡粉的花瓣（一张程序画的小图，TextureRect 拉满屏，淡进淡出；只本机）
static func vignette(dur: float, aw: bool) -> void:
	if not ok() or DisplayServer.get_name() == "headless":
		return
	var key := "lh10_vig_%d" % (1 if aw else 0)
	var tex: Variant = _meta(key)
	if tex == null:
		tex = _keep(key, _vig_tex(aw))
	var layer := CanvasLayer.new()
	layer.layer = 20
	Vfx.root.add_child(layer)
	var r := TextureRect.new()
	r.texture = tex
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.modulate.a = 0.0
	layer.add_child(r)
	var tw := layer.create_tween()
	tw.tween_property(r, "modulate:a", 1.0, minf(0.12, dur * 0.3))
	tw.tween_interval(maxf(dur - 0.25, 0.05))
	tw.tween_property(r, "modulate:a", 0.0, 0.2)
	tw.tween_callback(layer.queue_free)


static func _vig_tex(aw: bool) -> ImageTexture:
	var w := 384
	var h := 216
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var p := pal(aw)
	var body: Color = p["body"]
	var core: Color = p["core"]
	var seed := 7
	var blobs: Array = []
	for i in 22:
		seed = (seed * 1103515245 + 12345) & 0x7fffffff
		var t := float(seed % 1000) / 1000.0
		seed = (seed * 1103515245 + 12345) & 0x7fffffff
		var along := float(seed % 1000) / 1000.0
		# 沿屏幕边框撒花瓣斑点（四角多）
		# 往四角挤（along 压到两头）
		along = along * along if along < 0.5 else 1.0 - (1.0 - along) * (1.0 - along)
		var ex := along * float(w)
		var ey := 0.0 if t < 0.25 else (float(h) if t < 0.5 else along * float(h))
		if t >= 0.5:
			ex = 0.0 if t < 0.75 else float(w)
		blobs.append(Vector3(ex, ey, 9.0 + float(seed % 9)))
	for y in h:
		for x in w:
			var u := float(x) / float(w) - 0.5
			var v := float(y) / float(h) - 0.5
			# 动漫风：没有渐变暗角 —— 只有四角 / 边上一圈硬边的花斑（粉身 + 深玫芯 + 墨边），其余全透明
			var a := 0.0
			var col := body
			for b: Vector3 in blobs:
				var d := Vector2(float(x) - b.x, float(y) - b.y).length()
				if d < b.z:
					if d > b.z * 0.86:
						col = Color(0.1, 0.02, 0.05)
					elif d < b.z * 0.35:
						col = core
					else:
						col = body
					a = 0.7
			img.set_pixel(x, y, Color(col.r, col.g, col.b, a))
	return ImageTexture.create_from_image(img)


## 风墙（觉醒 R）：沿一串点立起一道 2.5 米高的花瓣墙（花瓣往上卷 + 立着的风线）
static func wall(pts: Array, aw: bool, dur := 1.0) -> void:
	if not ok() or pts.size() < 2:
		return
	var p := pal(aw)
	var cl := _cloud(aw, 160 if not Vfx.lite else 80)
	if cl == null:
		return
	var acc := 0.0
	var step := 0.45 if not Vfx.lite else 0.8
	for i in range(1, pts.size()):
		var a: Vector3 = pts[i - 1]
		var b: Vector3 = pts[i]
		var l := a.distance_to(b)
		acc += l
		while acc >= step:
			acc -= step
			var at := a.lerp(b, 1.0 - acc / maxf(l, 0.01))
			for j in 2:
				cl.call("emit", at + Vector3(randf_range(-0.4, 0.4), randf_range(0.0, 0.5), randf_range(-0.4, 0.4)),
						Vector3(randf_range(-0.6, 0.6), randf_range(3.5, 6.5), randf_range(-0.6, 0.6)), dur * randf_range(0.8, 1.1), randf_range(0.38, 0.55), 9.0, 1.2, 0.8)
		# （不用竖着的 Vfx._stroke：针形面片的芯一律泛白，一排就是白色栅栏；墙由往上卷的花瓣 + 大花 + 立着的波动撑起来）
		# 大朵的花沿着墙一朵朵开出来、往上飘、转着淡掉（墙的「花」在这里，不靠细线）
		if i % 3 == 1:
			_wall_bloom(b + Vector3.UP * randf_range(0.5, 2.0), aw, dur)
		if i % 3 == 0:
			wind_line(a + Vector3.UP * 1.2, b + Vector3.UP * 1.2, aw, 0.8, dur * 0.5)
			CgFx.ring_warp(b + Vector3.UP * 1.0, (b - a).normalized(), 1.6, p["body"], 0.35, 0.05)
	Sfx.play("elem_wind_cast", -3.0, 0.93)


static func _wall_bloom(at: Vector3, aw: bool, dur: float) -> void:
	if Vfx.lite and randf() < 0.5:
		return
	var fl := blossom_node(aw, 1.0, petal_mat(aw, false, 2.2))
	Vfx.root.add_child(fl)
	fl.global_position = at
	var c := _cam()
	if c != null:
		fl.look_at(c.global_position, Vector3.UP)
	fl.rotate_object_local(Vector3(0, 0, 1), randf() * TAU)
	fl.scale = Vector3.ONE * 0.15
	var k := randf_range(0.85, 1.25)
	var tw := fl.create_tween()
	tw.set_parallel(true)
	tw.tween_property(fl, "scale", Vector3.ONE * k, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(fl, "global_position", at + Vector3.UP * randf_range(1.0, 1.8), dur).set_ease(Tween.EASE_OUT)
	tw.chain().tween_property(fl, "scale", Vector3.ONE * 0.05, 0.25).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(fl.queue_free)


## 到站：平躺的风浪 + 一圈花瓣炸开 + 小波动
static func arrive(g: Vector3, r: float, aw: bool) -> void:
	if not ok():
		return
	var p := pal(aw)
	QiFx.wave(g, r * 1.25, p["body"], 0.45, false, 0.045)
	Vfx.shockwave(g + Vector3.UP * 0.4, Vector3.UP, p["main"], r * 0.4)
	burst(g + Vector3.UP * 0.8, aw, 18, 7.0, 1.0, 0.34)
	Sfx.play("fist_boom", -8.0, 1.3)


## 吃下 / 觉醒开场：满天花瓣往外卷成一圈再倒卷回来（预告「回」）
static func eat_swirl(c: Vector3, aw: bool, back := true) -> void:
	if not ok():
		return
	var cl := _cloud(aw, 60)
	if cl == null:
		return
	var n := 40 if not Vfx.lite else 22
	for i in n:
		var a := TAU * float(i) / float(n)
		var d := Vector3(cos(a), randf_range(0.0, 0.5), sin(a))
		cl.call("emit", c + d * 0.4, d * randf_range(6.0, 8.0), 1.3, randf_range(0.28, 0.4), 6.0, 2.5, 0.0)
	if back:
		var wr: WeakRef = weakref(cl)
		var tw := Vfx.root.create_tween()
		tw.tween_interval(0.45)
		tw.tween_callback(func() -> void:
			var x: Variant = wr.get_ref()
			if x != null and is_instance_valid(x):
				(x as Node).call("attract", c, 7.0)
				(x as Node).call("wither", 0.45))
	var fy := floor_at(c.x, c.z)
	QiFx.wave(Vector3(c.x, fy, c.z) if c.y - fy < 3.0 else c, 4.0, pal(aw)["body"], 0.5, false, 0.04)
	Sfx.play("elem_petal_cast", -6.0, 0.97)


# ---------- 漫画冲击帧（觉醒 R 终结，只本机）----------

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


# ---------- 预热 ----------

static func warm_nodes() -> Array:
	var out: Array = []
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return out
	for aw: bool in [false, true]:
		out.append(blossom_node(aw, 0.4))
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = petal_quad()
		mm.instance_count = 1
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = petal_mat(aw, true)
		out.append(mmi)
	var br := MeshInstance3D.new()
	br.mesh = branch_mesh()[0]
	br.material_override = bark_mat(false)
	out.append(br)
	return out
