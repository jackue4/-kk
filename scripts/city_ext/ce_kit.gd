extends RefCounted
## 涩谷分区的公用件（CE-01 第二版）：材质（一个着色器、按发光倍数分几份）、拼装器 → 节点、树 / 屋顶 / 灯笼 / 电线杆这些几个分区都用的小件。
## 故意不写 class_name。

const CityArt := preload("res://scripts/city_harbor/palette.gd")
const M := preload("res://scripts/city_ext/ce_mesh.gd")
const SH := preload("res://shaders/city_ext/ce_surf.gdshader")
const CityLite := preload("res://scripts/city/city_lite.gd")
const CityArea := preload("res://scripts/city/city_area.gd")
const PACK := "map_shibuya"

var distance_mesh := preload("res://scripts/city_harbor/distance_mesh.gd").new()
var mobile := false
var h_fn: Callable             # (x, z) -> 地面高
var bay := false
var festival := false
var _ward_tex := {}
var canopy := false
var broadleaf: Array = []
var court_cars: Array = []
# 离线数组与缺资源时的小白图只有 TextureLayered 这一公共类型。
var _arr: TextureLayered
var _signs: Texture2D
var _mats := {}
var st: SceneTree             # 不空 = 分帧建（进图黑幕里），step() 一帧用满 STEP_MS 就让一帧
var _step_t := 0
var _held := false
var worst_name := ""
var worst_ms := 0.0          # 两次 step 之间最长的一段活（毫秒）

const STEP_MS := 14.0
var slice_ms := STEP_MS       # 房间黑幕盖严时 city_view 会放宽，少让几十帧
const DAY_GLOW := 0.45          # 白天自发光最多这么亮
const NIGHT_GLOW := 1.05        # 夜里至少这么亮


func _init(is_mobile: bool, height: Callable) -> void:
	mobile = is_mobile
	h_fn = height
	_step_t = Time.get_ticks_usec()


## 分帧建：干一段活叫一次（await）；同步建时直接返回
func step(what := "") -> void:
	var ms := float(Time.get_ticks_usec() - _step_t) / 1000.0
	if ms > worst_ms:
		worst_ms = ms
		worst_name = what
	if OS.get_cmdline_user_args().has("--ce-steps") and ms > 30.0:
		print("[ce-step] %s %.0f ms" % [what, ms])
	if st == null:
		_step_t = Time.get_ticks_usec()
	if st != null and ms >= slice_ms:
		await st.process_frame
		_step_t = Time.get_ticks_usec()


## 贴图在地图内容包里（网页按需下载），只经 Content 取。自己也拿一份引用（试玩场景不经过正式入口，没人 ensure），ce_build 离场时 drop_tex 归还
static func _content() -> Node:
	var ml := Engine.get_main_loop() as SceneTree
	return ml.root.get_node_or_null("Content") if ml != null else null


func drop_tex() -> void:
	var content := _content()
	if _held and content != null:
		content.call("release", PACK)
	_held = false


func _tex(rel: String) -> Texture2D:
	var content := _content()
	if content == null or not bool(content.call("is_ready", PACK)):
		return null
	return CityArt.fetch(content, rel, "Texture2D") as Texture2D


## 表面图由导入器预先分层。前 20 层供本区、车站、小件和海岸共用。
func load_tex() -> void:
	var content := _content()
	if content != null:
		_held = true
		if not bool(content.call("ensure", PACK)):
			await content.call("wait_ready", PACK)
	_signs = _tex("textures/hb_bill.webp")
	if bay:
		for prefix:String in ["grain.png","center.png","wards.png","inlay.webp","goods.webp"]:
			var key := "hb_"+prefix.get_basename()
			var t := _tex("textures/hb_"+prefix)
			if t != null:
				_ward_tex[key]=t
			await step("街区铺装和环境光")
		if content != null and bool(content.call("is_ready", PACK)):
			var event_file := str(content.call("file_path",PACK,"data/hb_festival.bin"))
			festival = event_file != "" and FileAccess.file_exists(event_file)
			var retail := CityArt.fetch(content, "textures/hb_parlor.png", "TextureLayered") as TextureLayered
			if retail != null and retail.get_layers() == 24:
				_ward_tex["hb_parlor"] = retail
			var show := CityArt.fetch(content, "textures/hb_channel.png", "TextureLayered") as TextureLayered
			if show != null and show.get_layers() == 48:
				_ward_tex["hb_channel"] = show
		if _ward_tex.size()!=7:
			push_warning("[city-ext] 晴湾街区贴图不全，保留原材质")
			_ward_tex.clear()
	_arr = preload("res://scripts/city_harbor/finish.gd").kit(content)
	if _arr == null:
		var rel := "textures/ce_surf_s.webp" if mobile else "textures/ce_surf.webp"
		if content != null and bool(content.call("is_ready", PACK)):
			_arr = content.call("load_res", PACK, rel, "TextureLayered") as TextureLayered
	if _arr == null:
		# 分区仍可用顶点色兜底，不去拉另一档大图。
		push_warning("[city-ext] 分区贴图没取到，用白图代替")
		var white := Image.create(1, 1, false, Image.FORMAT_RGB8)
		white.fill(Color.WHITE)
		var layers: Array[Image] = []
		layers.resize(20)
		layers.fill(white)
		var fallback := Texture2DArray.new()
		fallback.create_from_images(layers)
		_arr = fallback
	await step("分区材质")


## 发光倍数 glow 一档一份材质
func mat(glow: float) -> ShaderMaterial:
	if not _mats.has(glow):
		var m := ShaderMaterial.new()
		m.shader = CityLite.surf(SH)
		CityLite.join(m)
		preload("res://scripts/city_harbor/finish.gd").dress(m)
		m.set_shader_parameter("surf", _arr)
		m.set_shader_parameter("signs", _signs)
		if not _ward_tex.is_empty() and not is_equal_approx(glow,1.):
			for key: String in _ward_tex:
				m.set_shader_parameter(key,_ward_tex[key])
			m.set_shader_parameter("hb_center_on",1.)
			m.set_shader_parameter("cel_band",.8)
		m.set_shader_parameter("srgb_in", RenderingServer.get_current_rendering_method() != "gl_compatibility")
		_mats[glow] = m
		_lit(glow)
	return _mats[glow]


## 入夜几成（city_mood.gd 按时辰给，12-16）：招牌、灯笼、窗灯白天收着、天黑亮起来。glow 1.0 那份是异象口袋的，自己发光，不分昼夜
var night := 0.0
var lamps := PackedVector3Array()      # 各分区路灯的灯头位置


func set_night(n: float) -> void:
	night = n
	for glow: float in _mats:
		_lit(glow)


func _lit(glow: float) -> void:
	var m: ShaderMaterial = _mats[glow]
	var pocket := is_equal_approx(glow, 1.0)
	CityArea.put(m,"ward_night",night)
	CityArea.put(m, "glow", glow if pocket else lerpf(minf(glow, DAY_GLOW), maxf(glow, NIGHT_GLOW), night))
	# 兼容渲染器没有高光余量，白天浅色石板会顶到纯白：压一档，天黑了不用压
	var dim := RenderingServer.get_current_rendering_method() == "gl_compatibility" and not pocket
	CityArea.put(m, "alb", lerpf(0.84, 1.0, night) if dim else 1.0)


func node(root: Node3D, g: RefCounted, nm: String, glow: float, shadow := true, vis_end := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	var lods := distance_mesh.indices("ext."+nm,g.get("pos"),g.get("idx"))
	mi.mesh = g.call("to_mesh", mat(glow),lods)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow and not mobile else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = vis_end
	root.add_child(mi)
	lamps.append_array(g.get("lamps"))
	return mi


func at(x: float, z: float, lift := 0.0) -> Vector3:
	return Vector3(x, float(h_fn.call(x, z)) + lift, z)


## 街块楼群：按 2 × 2 分块出节点（视锥剔除）
func houses(root: Node3D, lots: Array, theme: String, glow: float, nm: String, c: Vector2) -> void:
	var House: GDScript = load("res://scripts/city_ext/ce_house.gd")
	var gs := {}
	for lot: Dictionary in lots:
		var k := (1 if (float(lot["x0"]) + float(lot["x1"])) * 0.5 > c.x else 0) + (2 if (float(lot["z0"]) + float(lot["z1"])) * 0.5 > c.y else 0)
		if not gs.has(k):
			gs[k] = M.new()
		House.call("build", gs[k], lot, theme, mobile, h_fn if not _ward_tex.is_empty() else Callable(), h_fn)
		await step("楼")
	for k: int in gs:
		node(root, gs[k], "%s%d" % [nm, k], glow)
		await step(nm)


# ---------- 树：分叉的树干 + 十来团大小不一的树冠（平滑法线，两段明暗像一朵云），树冠底离地 4 米以上，不挡人 ----------

const LEAF := [[Color(0.93, 0.56, 0.72), Color(1.0, 0.86, 0.91)], [Color(0.90, 0.64, 0.20), Color(1.0, 0.88, 0.42)], [Color(0.24, 0.46, 0.34), Color(0.46, 0.68, 0.42)]]

## kind：0 樱 / 1 银杏 / 2 松
func tree(g: RefCounted, p: Vector3, kind: int, k: float, dark := 1.0) -> void:
	if canopy and kind!=2:
		# 同一树穴，樱和银杏仍分别选色。松树保留原有分层造型。
		var angle:=fposmod(p.x*.7543+p.z*.4771,TAU)
		broadleaf.append([p.x,p.y,p.z,k*1.17,angle,kind,dark])
		return
	var r := RandomNumberGenerator.new()
	r.seed = int(absf(p.x) * 13.0 + absf(p.z) * 7.0)
	var bark := M.dim(Color(0.46, 0.34, 0.32), dark)
	var top := p + Vector3(r.randf_range(-0.5, 0.5), 4.4 * k, r.randf_range(-0.5, 0.5))
	g.beam(p - Vector3(0, 0.3, 0), top, 0.75 * k, 0.75 * k, M.WOOD, bark)
	var lo := M.dim(LEAF[kind][0], dark)
	var hi := M.dim(LEAF[kind][1], dark)
	var seg := 6 if mobile else 8
	if kind == 2:
		for j in 4:      # 松：一层层扁的云片
			var a := r.randf() * TAU
			var q := p + Vector3(cos(a) * 1.5, 0, sin(a) * 1.5) * k * (1.0 if j < 3 else 0.2) + Vector3(0, (4.4 + float(j) * 1.35) * k, 0)
			g.beam(top - Vector3(0, 1.0, 0), q, 0.3 * k, 0.3 * k, M.FLAT, bark)
			g.blob(q, Vector3(2.6 - float(j) * 0.35, 0.85, 2.3 - float(j) * 0.3) * k, lo, hi, seg, 4, 0.06)
		return
	var n := 7 if mobile else 12
	for j in n:
		var a := TAU * float(j) / float(n) * 2.0 + r.randf() * 0.6
		var ring := 0.0 if j == 0 else (3.1 if float(j) < float(n) * 0.6 else 1.6)
		var q := top + Vector3(cos(a) * ring, 1.6 + (0.4 if ring > 2.0 else 2.0) + r.randf_range(-0.5, 0.7), sin(a) * ring) * k
		if ring > 2.0 and j % 2 == 0:
			g.beam(top - Vector3(0, 0.5, 0), q, 0.28 * k, 0.28 * k, M.FLAT, bark)
		var s := r.randf_range(1.5, 2.1) * k
		g.blob(q, Vector3(s * 1.15, s * 0.82, s * 1.1), lo.lerp(hi, r.randf() * 0.25), hi, seg, 5, 0.07)
	if mobile:
		return
	for j in 46:         # 落花 / 落叶：地上散几十片
		var a := r.randf() * TAU
		var dd := sqrt(r.randf()) * 6.0 * k
		var q := at(p.x + cos(a) * dd, p.z + sin(a) * dd, 0.11)
		var u := Vector3(cos(a * 3.0), 0, sin(a * 3.0)) * 0.16
		var v := Vector3(-u.z, 0, u.x) * 0.7
		g.slab(q - u - v, q + u - v, q + u + v, q - u + v, Vector3.UP, M.FLAT, hi)


## 树池：石沿 + 一圈草
func planter(g: RefCounted, p: Vector3, w: float, c: Color) -> void:
	g.box(p, Vector3(w, 0.5, w), 0.0, M.CONCRETE, c, c, M.GRASS, Color(0.9, 0.95, 0.9))


# ---------- 歇山顶（社殿 / 舞台 / 亭子）：檐口四角起翘、坡面下凹 ----------

func irimoya(g: RefCounted, c: Vector3, hx: float, hz: float, h: float, tile: Color, under: Color, gold: Color, along_x := true) -> void:
	var b := Basis.IDENTITY if along_x else Basis(Vector3.UP, PI * 0.5)
	var rx := hx if along_x else hz
	var rz := hz if along_x else hx
	var wx := rx * 0.72          # 腰线（披檐收到这里，往上是人字坡）
	var wz := rz * 0.42
	var wy := h * 0.50
	# 披檐上一点：t 0 檐口 → 1 腰线；along -1..1 沿这条边；isx = 东西两面
	var pt := func(sg: float, t: float, along: float, isx: bool) -> Vector3:
		var ex := lerpf(rx, wx, t)
		var ez := lerpf(rz, wz, t)
		var y := wy * pow(t, 1.45) + pow(absf(along), 4.0) * 0.14 * h * (1.0 - t)
		return c + b * (Vector3(sg * ex, y, along * ez) if isx else Vector3(along * ex, y, sg * ez))
	var inn := func(p: Vector3) -> Vector3: return Vector3(c.x + (p.x - c.x) * 0.55, c.y - 0.2, c.z + (p.z - c.z) * 0.55)
	for side in 4:
		var sg := 1.0 if side % 2 == 0 else -1.0
		var isx := side < 2
		var n: Vector3 = b * (Vector3(sg, 0, 0) if isx else Vector3(0, 0, sg))
		for i in 6:
			var a0 := float(i) / 3.0 - 1.0
			var a1 := float(i + 1) / 3.0 - 1.0
			for j in 4:
				var t0 := float(j) * 0.25
				var t1 := t0 + 0.25
				g.slab(pt.call(sg, t0, a0, isx), pt.call(sg, t0, a1, isx), pt.call(sg, t1, a1, isx), pt.call(sg, t1, a0, isx), (n + Vector3.UP * 1.2).normalized(), M.KAWARA, tile)
			var p0: Vector3 = pt.call(sg, 0.0, a0, isx)
			var p1: Vector3 = pt.call(sg, 0.0, a1, isx)
			var dn := Vector3(0, -0.45, 0)
			g.slab(p0 + dn, p1 + dn, p1, p0, n, M.FLAT, gold.lerp(under, 0.35))
			g.slab(p0 + dn, p1 + dn, inn.call(p1), inn.call(p0), Vector3.DOWN, M.WOOD, under)
	for s: float in [-1.0, 1.0]:
		for j in 3:
			var t0 := float(j) / 3.0
			var t1 := float(j + 1) / 3.0
			var y0 := lerpf(wy, h, pow(t0, 1.25))
			var y1 := lerpf(wy, h, pow(t1, 1.25))
			var z0 := wz * 1.06 * (1.0 - t0)
			var z1 := wz * 1.06 * (1.0 - t1)
			g.slab(c + b * Vector3(-wx, y0, s * z0), c + b * Vector3(wx, y0, s * z0), c + b * Vector3(wx, y1, s * z1), c + b * Vector3(-wx, y1, s * z1), (b * Vector3(0, 0.9, s)).normalized(), M.KAWARA, tile)
		var gx := s * (wx - 0.7)
		g.slab(c + b * Vector3(gx, wy, -wz), c + b * Vector3(gx, wy, wz), c + b * Vector3(gx, h - 0.1, 0.05), c + b * Vector3(gx, h - 0.1, -0.05), b * Vector3(s, 0, 0), M.FLAT, Color(0.95, 0.92, 0.86))
		for s2: float in [-1.0, 1.0]:
			g.beam(c + b * Vector3(s * wx, wy + 0.1, s2 * wz * 1.06), c + b * Vector3(s * wx, h + 0.1, 0), 0.4, 0.5, M.FLAT, gold)
	g.beam(c + b * Vector3(-wx - 0.5, h + 0.2, 0), c + b * Vector3(wx + 0.5, h + 0.2, 0), 0.9, 0.8, M.FLAT, M.dim(tile, 0.62))
	if rx > 14.0:
		for s: float in [-1.0, 1.0]:      # 千木
			for s2: float in [-1.0, 1.0]:
				# 比金色的山墙封边（宽 0.4）两边各宽 6 厘米，侧面不同面
				g.beam(c + b * Vector3(s * wx, h - 0.6, -s2 * 0.9), c + b * Vector3(s * wx, h + 3.0, s2 * 1.9), 0.52, 0.4, M.FLAT, under, gold)
		for i in 5:                       # 鰹木
			var x := lerpf(-wx * 0.72, wx * 0.72, float(i) / 4.0)
			g.beam(c + b * Vector3(x, h + 0.85, -1.2), c + b * Vector3(x, h + 0.85, 1.2), 0.55, 0.55, M.FLAT, gold)


# ---------- 小件 ----------

func lantern(g: RefCounted, p: Vector3, c: Color, r := 0.34) -> void:
	g.prism(p + Vector3(0, -r * 1.5, 0), 8, r * 0.75, r, r * 0.8, M.FLAT, c, c, false, true)
	g.prism(p + Vector3(0, -r * 0.7, 0), 8, r, r, r * 1.2, M.FLAT, c, c, false, true)
	g.prism(p + Vector3(0, r * 0.5, 0), 8, r, r * 0.7, r * 0.8, M.FLAT, c, Color(0.16, 0.14, 0.18), true, true)


## 两点之间垂着的线；each(g, 点, 第几个, 方向) 在线上挂东西
func swag(g: RefCounted, a: Vector3, b: Vector3, sag: float, n: int, c: Color, each: Callable = Callable()) -> void:
	var prev := a
	for i in range(1, n + 1):
		var t := float(i) / float(n)
		var q := a.lerp(b, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
		g.beam(prev, q, 0.05, 0.05, M.FLAT, c)
		if each.is_valid():
			each.call(g, (prev + q) * 0.5, i, (q - prev).normalized())
		prev = q


func pole(g: RefCounted, p: Vector3, h: float, c: Color) -> void:
	g.prism(p, 6, 0.2, 0.14, h, M.FLAT, M.dim(c, 0.8), c, true, true)
	g.beam(p + Vector3(-1.1, h - 0.8, 0), p + Vector3(1.1, h - 0.8, 0), 0.12, 0.14, M.FLAT, c)
	g.beam(p + Vector3(-0.9, h - 1.7, 0), p + Vector3(0.9, h - 1.7, 0), 0.12, 0.14, M.FLAT, c)
	g.prism(p + Vector3(0.45, h - 3.2, 0), 8, 0.32, 0.32, 1.0, M.FLAT, Color(0.62, 0.64, 0.70), Color(0.72, 0.74, 0.79), true, true)
	for k in 3:
		g.prism(p + Vector3(0, 0.3 + float(k) * 0.5, 0), 6, 0.24, 0.24, 0.25, M.FLAT, Color(0.98, 0.78, 0.16), Color(0.98, 0.78, 0.16), false, true)


func vending(g: RefCounted, p: Vector3, yaw: float, c: Color) -> void:
	var b := Basis(Vector3.UP, yaw)
	g.box(p, Vector3(1.1, 1.95, 0.8), yaw, M.FLAT, c, c)
	g.pane(p + b * Vector3(-0.45, 0.85, 0.432), b.x, 0.9, 0.95, b.z, M.SHOP, Color(1, 1, 1, 0.2), 1.0, 20.0 if c.r > c.b else 21.0)
	g.face(p + b * Vector3(-0.45, 0.2, 0.432), b.x, 0.9, 0.35, b.z, M.FLAT, Color(0.2, 0.22, 0.3))


## 店门口的立牌：木板 + 一张小画，画朝 yaw 那面
func board(g: RefCounted, p: Vector3, yaw: float, i: int) -> void:
	var b := Basis(Vector3.UP, yaw)
	g.box(p, Vector3(0.95, 1.3, 0.12), yaw, M.WOOD, Color(0.70, 0.50, 0.38))
	g.sign_(p + b * Vector3(-0.4, 0.35, 0.095), b.x, 0.8, 0.8, b.z, 2, i, Color(0.99, 0.98, 0.96))


## 长花箱：木箱 + 一排矮花。w 长（顺 x），sink = 坡上往下多埋一截
func flowers(g: RefCounted, p: Vector3, c: Color, seed_: int, w := 4.0, sink := 0.0) -> void:
	var white := Color(0.99, 0.98, 0.96)
	g.box(p - Vector3(0, sink, 0), Vector3(w, 0.42 + sink, 1.0), 0.0, M.WOOD, Color(0.82, 0.62, 0.46), Color(0.92, 0.72, 0.54), M.GRASS, white)
	var n := roundi(w / 0.52) - 1
	for k in n:
		var x := 0.52 * (float(k) - float(n - 1) * 0.5)
		var f: Color = [Color(1.0, 0.56, 0.68), Color(1.0, 0.80, 0.28), white, Color(0.74, 0.60, 0.96)][(k + seed_) % 4]
		g.blob(p + Vector3(x, 0.52, 0.22 * sin(float(k) * 2.2)), Vector3(0.34, 0.26, 0.38), Color(0.34, 0.62, 0.40), Color(0.54, 0.78, 0.46), 6, 4)
		g.blob(p + Vector3(x, 0.74, 0.22 * sin(float(k) * 2.2)), Vector3(0.21, 0.17, 0.21), M.dim(f, 0.9), f.lerp(c, 0.1), 5, 3)


func bench(g: RefCounted, p: Vector3, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	var w := Color(0.82, 0.60, 0.42)
	g.box(p + Vector3(0, 0.42, 0), Vector3(2.0, 0.1, 0.55), yaw, M.WOOD, w)
	g.box(p + b * Vector3(0, 0.62, -0.26), Vector3(2.0, 0.4, 0.08), yaw, M.WOOD, w)
	for s: float in [-0.8, 0.8]:
		g.box(p + b * Vector3(s, 0, 0), Vector3(0.1, 0.45, 0.5), yaw, M.FLAT, Color(0.3, 0.34, 0.42))


## 祭典 / 街边小摊：木柜台 + 四柱 + 条纹棚 + 招牌 + 一排小灯笼（正面 = yaw 后的 +z）
func stall(g: RefCounted, p: Vector3, yaw: float, c: Color, sign_i: int, glow_e: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	var white := Color(0.99, 0.97, 0.93)
	g.box(p + b * Vector3(0, 0, 0.9), Vector3(3.6, 1.05, 0.7), yaw, M.WOOD, Color(0.86, 0.64, 0.44), Color(0.95, 0.76, 0.55))
	g.face(p + b * Vector3(-1.8, 0.1, 1.27), b.x, 3.6, 0.8, b.z, M.FLAT, c)
	g.box(p + b * Vector3(0, 0, -1.0), Vector3(3.6, 2.3, 0.12), yaw, M.FLAT, c.lerp(white, 0.7))
	for sx: float in [-1.75, 1.75]:
		for sz: float in [-1.2, 1.35]:
			g.box(p + b * Vector3(sx, 0, sz), Vector3(0.12, 2.5, 0.12), yaw, M.FLAT, Color(0.92, 0.90, 0.88))
	for k in 6:
		var x0 := -2.1 + 0.7 * float(k)
		var x1 := x0 + 0.7
		var cc: Color = c if k % 2 == 0 else white
		for s: float in [-1.0, 1.0]:
			g.slab(p + b * Vector3(x0, 2.45, 1.75 * s), p + b * Vector3(x1, 2.45, 1.75 * s), p + b * Vector3(x1, 3.25, 0.0), p + b * Vector3(x0, 3.25, 0.0), (b * Vector3(0, 1.7, 0.8 * s)).normalized(), M.FLAT, cc)
		g.face(p + b * Vector3(x0, 2.15, 1.76), b.x, 0.7, 0.31, b.z, M.FLAT, M.dim(cc, 0.94))
	if festival:
		# 晴湾的彩绘招牌在檐口，柜台留出货物的视线。
		g.face(p + b * Vector3(-1.5, 2.255, 1.799), b.x, 3.0, 0.65, b.z, M.FLAT, c)
	else:
		g.sign_(p + b * Vector3(-1.5, 1.5, 1.45), b.x, 3.0, 0.65, b.z, 1, sign_i, Color(1, 1, 1, 1.0 - glow_e * 0.6))
	if not mobile:
		for k in 5:
			lantern(g, p + b * Vector3(-1.6 + 0.8 * float(k), 2.0, 1.9), Color(0.96, 0.34, 0.26, 1.0 - glow_e) if k % 2 == 0 else Color(1.0, 0.95, 0.86, 1.0 - glow_e), 0.2)
