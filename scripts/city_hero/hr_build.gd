extends Node3D
## HR 涩谷十字路口精品街区 · 画面（_tasks/city_hero/DESIGN.md §5）。hr_patch.gd 已经把原来那几栋楼从格子网格里挖掉，这里换上精品网格。
## - 网格：hero.bin 里每栋楼两套（d = 电脑近处精细、lo = 远处 / 手机），顶点就是世界坐标，挂原点不转不缩（DK 要求）；
##   UV2 = (楼号, 层号)，所以 DK 拆楼（dk_hide）、看穿（cl_wall）、塌楼下落副本都照常按楼号走。
## - 分档：手机 / 网页 / --web-tier 只建 lo；电脑 d（0~420 米）+ lo（420 米以外）。第二期起 hero.bin 头里有 cells：
##   烘焙时已按 128 米格子并好（视锥剔除 + 绘制数少），l 在 hero.bin、d 在 hero_d.bin（网页 / 手机不读）；没有 cells 的老数据照旧每栋一块。
## - 材质：平时 hr_bldg、DK 变体 hr_bldg_dk，全片共用一份；每块都登记进 DK（city_dk.add_extra_intact，首领打完复原时一起重新接上）。
## - 氛围：每 0.5 秒从 world.mat_bldg 抄同名参数（时段、亮窗、招牌亮度、受光分档），同 cu_sites._sync_tower_mat。
## - 电脑玻璃反射：只在非手机档且 Forward+ 时，路口放一个 ReflectionProbe（拍一次，昼夜换档时重拍），只照精品楼（reflection_mask），
##   地面 / 人 / 特效都不吃；着色器只在玻璃像素降粗糙度、给一点高光（细腻、不油腻）。`--city-hero-refl=off` 关掉反射。
## 贴图（hr_trim / hr_sign / hr_sign2 / hr_sign3 / hr_shop，手机用 _s 小号）从内容包取，缺了就走着色器里的兜底（纯色 / 第一页 / 通用店面），不影响进图。
## 故意不写 class_name。

const McData := preload("res://scripts/city_machi/mc_data.gd")
const SH := preload("res://shaders/city_hero/hr_bldg.gdshader")
const SH_DK := preload("res://shaders/city_hero/hr_bldg_dk.gdshader")
const PACK := "map_shibuya"
const D_FAR := 420.0             # 电脑档：精细网格画到这么远，再远换 lo
const MARGIN := 20.0             # 远近切换的回差
const HERO_BIT := 1 << 16        # 第 17 层：精品楼（反射探针只照这一层）
const CAP_BIT := 1 << 17         # 第 18 层：反射探针抓拍的东西（城里的楼、地面、大屏、精品楼；人、特效、描边全屏片不在里面）
const REFL_K := 2.0              # 玻璃反射强度（着色器里再按菲涅尔、玻璃遮罩压）；`--city-hero-refl-k=` 调（对比 / 调参用）
const PROBE_GAP := 20.0          # 反射重拍最少隔多少秒
const PROBE_WAIT := 1.0          # 氛围（city_mood）建好后再等多少秒放探针（让环境光先到这个时辰）
const SYNC_SKIP: Array[String] = ["bdata", "srgb_in"]

var level: Node3D
var world: Node3D
var hr: McData
var mobile := false
var mat: ShaderMaterial          # 平时
var mat_dk: ShaderMaterial       # DK 变体（挨打的那块换上）
var meshes: Array[MeshInstance3D] = []
var probe: ReflectionProbe = null
var refl_on := false
var refl_base := REFL_K
var stats := {"blds": 0, "tris_d": 0, "tris_l": 0, "meshes": 0, "build_ms": 0.0, "trim": "", "sign": "", "probe_shots": 0}

var _src: ShaderMaterial = null
var _sync_names: Array[String] = []
var _t := 0.0
var _tp := 0.0
var _probe_key := Vector4(-9.0, -9.0, -9.0, -9.0)
var _probe_age := 0.0
var _probe_flip := 1.0
var _shot_frames := 0             # 重拍后量几帧的帧时（stats.probe_ms = 重拍那几帧里最长的一帧）
var _shot_t0 := 0
var _probe_wait := -1.0           # > 0：等氛围建好后再过这么多秒放反射探针


func _init() -> void:
	name = "HeroBlock"


## lv = city_level（world / data / dk_city / mobile 已经有了）。sliced = 分帧建（await-able）
func setup(lv: Node3D, sliced := false) -> bool:
	var t0 := Time.get_ticks_usec()
	level = lv
	world = lv.get("world")
	var data: Object = lv.get("data")
	if world == null or data == null or not data.has_meta("hero"):
		return false
	hr = data.get_meta("hero") as McData
	if hr == null:
		return false
	mobile = bool(lv.get("mobile"))
	refl_on = not mobile and RenderingServer.get_current_rendering_method() == "forward_plus" \
		and not OS.get_cmdline_user_args().has("--city-hero-refl=off")
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--city-hero-refl-k="):
			refl_base = maxf(float(a.get_slice("=", 1)), 0.0)
	var tree := lv.get_tree()
	var pre: Array = []
	if sliced and tree != null:
		pre = await _prefetch(tree)
		if not is_instance_valid(lv) or not lv.is_inside_tree():
			return false
	_make_mats()
	pre.clear()
	var cap := 2000 if mobile else 4000
	var ts := Time.get_ticks_usec()
	if hr.head.has("cells"):
		# 第二期起：烘焙时已经按 128 米格子并好（hero.bin 放 l，hero_d.bin 放 d）。手机 / 网页每格一块 l；
		# 电脑每格 d（0~420 米）+ l（420 米以外），同一套格子，远近切换不会漏
		var hd: McData = null
		if not mobile:
			hd = McData.new()
			var dp := str(data.get("package_dir")) + str(hr.head.get("d_file", "hero_d.bin"))
			if not FileAccess.file_exists(dp) or not hd.open(dp):
				push_warning("[city-hero] %s 读不出来，电脑档也只用远景网格" % dp)
				hd = null
		for c: Variant in hr.head.get("cells", []):
			if not c is Dictionary:
				continue
			var e: Dictionary = c
			var k := str(e.get("k", ""))
			var tl := _tables(str(e.get("lo", "")))
			var td := _tables(str(e.get("d", "")), hd) if hd != null else []
			if not td.is_empty():
				stats["tris_d"] += _tris(td)
				_add_mi(_mesh(td), "H%s_d" % k, 0.0, D_FAR if not tl.is_empty() else 0.0)
			if not tl.is_empty():
				stats["tris_l"] += _tris(tl)
				_add_mi(_mesh(tl), "H%s_l" % k, D_FAR if not td.is_empty() else 0.0, 0.0)
			stats["cells"] = int(stats.get("cells", 0)) + 1
			if sliced and tree != null and Time.get_ticks_usec() - ts > cap:
				await tree.process_frame
				ts = Time.get_ticks_usec()
				if not is_instance_valid(lv) or not lv.is_inside_tree():
					return false
		stats["blds"] = (hr.head.get("blds", []) as Array).size()
		if hd != null:
			hd.close()
	else:
		# 手机档：所有 lo 并成一块
		var acc: Array = [PackedVector3Array(), PackedVector3Array(), PackedVector2Array(), PackedVector2Array(), PackedColorArray(), PackedInt32Array()]
		for b: Variant in hr.head.get("blds", []):
			if not b is Dictionary:
				continue
			var e: Dictionary = b
			var bid := int(e.get("bid", 0))
			var pd := str(e.get("d", ""))
			var pl := str(e.get("lo", ""))
			if mobile:
				var tl := _tables(pl if not pl.is_empty() else pd)
				if not tl.is_empty():
					_append(acc, tl)
					stats["tris_l"] += _tris(tl)
					stats["blds"] += 1
			else:
				var td := _tables(pd)
				var tl2 := _tables(pl) if pl != pd else []
				if td.is_empty() and tl2.is_empty():
					continue
				stats["blds"] += 1
				if not td.is_empty():
					stats["tris_d"] += _tris(td)
					_add_mi(_mesh(td), "H%d_d" % bid, 0.0, D_FAR if not tl2.is_empty() else 0.0)
				if not tl2.is_empty():
					stats["tris_l"] += _tris(tl2)
					_add_mi(_mesh(tl2), "H%d_l" % bid, D_FAR if not td.is_empty() else 0.0, 0.0)
			if sliced and tree != null and Time.get_ticks_usec() - ts > cap:
				await tree.process_frame
				ts = Time.get_ticks_usec()
				if not is_instance_valid(lv) or not lv.is_inside_tree():
					return false
		if mobile and not (acc[0] as PackedVector3Array).is_empty():
			_add_mi(_mesh(acc), "HeroL", 0.0, 0.0)
	hr.close()
	# 先建好再挂进 world：cl_wall 扫 world 时一次看到全部网格
	world.add_child(self)
	_register_dk()
	# 反射探针等氛围（city_mood，_connect_play_area 里才建）把这个时辰的环境光灌好再放：这里就放的话探针抄到的是建城时的默认环境光，
	# 夜里精品楼整片发白，要等 PROBE_GAP 秒后重拍才对（集成审查 hrvn / hrvnr 对比图）
	_probe_wait = PROBE_WAIT if refl_on else -1.0
	stats["meshes"] = meshes.size()
	stats["build_ms"] = float(Time.get_ticks_usec() - t0) / 1000.0
	if OS.get_cmdline_user_args().has("--hr-test") and ResourceLoader.exists("res://_tasks/city_hero/rt_test.gd"):
		var tn := (load("res://_tasks/city_hero/rt_test.gd") as GDScript).new() as Node      # 自检（_tasks，不进导出包）
		tn.set("hero", self)
		add_child(tn)
	print("[city-hero] 精品楼 %d 栋（%d 格）：%s %d 块网格、精细 %d / 远景 %d 三角、贴图 %s / %s / %s / %s、店面 %s、反射 %s、共 %.1f ms（取贴图 %.1f ms）" % [int(stats["blds"]),
		int(stats.get("cells", 0)), "手机档" if mobile else "电脑档", meshes.size(), int(stats["tris_d"]), int(stats["tris_l"]), stats["trim"], stats["sign"], stats.get("sign2", ""),
		stats.get("sign3", ""), stats.get("shop", ""),
		"开" if refl_on else "关", float(stats["build_ms"]), float(stats["tex_ms"])])
	return true


# ---------- 材质 ----------

func _make_mats() -> void:
	_src = world.get("mat_bldg") as ShaderMaterial
	var bdata: Variant = world.get("_bdata_tex")
	var srgb := RenderingServer.get_current_rendering_method() != "gl_compatibility"
	var tt := Time.get_ticks_usec()
	var trim := _tex(_trim_rels(), "TextureLayered") as TextureLayered
	var sign := _tex(_sign_rels(), "Texture2D") as Texture2D
	var sign2 := _tex(_sign2_rels(), "Texture2D") as Texture2D       # 招牌第二页（没有 = 着色器退回第一页同一格）
	var sign3 := _tex(_sign3_rels(), "Texture2D") as Texture2D       # 招牌第三页（第三轮；没有 = 着色器换第一页同类的格）
	var shop := _tex(_shop_rels(), "TextureLayered") as TextureLayered   # 店面按店种的室内贴图数组（第三轮；没有 = 退回 hr_trim 第 10 层）
	stats["tex_ms"] = float(Time.get_ticks_usec() - tt) / 1000.0
	stats["trim"] = "%d²×%d" % [trim.get_width(), trim.get_layers()] if trim != null else "缺（纯色）"
	stats["sign"] = "%d²" % sign.get_width() if sign != null else "缺（纯色）"
	stats["sign2"] = "%d²" % sign2.get_width() if sign2 != null else "缺（用第一页）"
	stats["sign3"] = "%d²" % sign3.get_width() if sign3 != null else "缺（用第一页）"
	stats["shop"] = "%d²×%d" % [shop.get_width(), shop.get_layers()] if shop != null else "缺（通用店面）"
	mat = ShaderMaterial.new()
	mat.shader = SH
	mat_dk = ShaderMaterial.new()
	mat_dk.shader = SH_DK
	for m: ShaderMaterial in [mat, mat_dk]:
		if bdata != null:
			m.set_shader_parameter("bdata", bdata)
		m.set_shader_parameter("srgb_in", srgb)
		if trim != null:
			m.set_shader_parameter("hr_trim", trim)
		m.set_shader_parameter("trim_on", 1.0 if trim != null else 0.0)
		if sign != null:
			m.set_shader_parameter("hr_sign", sign)
		m.set_shader_parameter("sign_on", 1.0 if sign != null else 0.0)
		if sign2 != null:
			m.set_shader_parameter("sign2_tex", sign2)
		m.set_shader_parameter("sign2_on", sign2 != null)
		if sign3 != null:
			m.set_shader_parameter("sign3_tex", sign3)
		m.set_shader_parameter("sign3_on", sign3 != null)
		if shop != null:
			m.set_shader_parameter("shop_tex", shop)
		m.set_shader_parameter("shop_on", shop != null)
		m.set_shader_parameter("refl_k", refl_base if refl_on else 0.0)
	# 和城里的楼同名的参数（氛围 / 亮窗 / 受光分档）
	if _src != null and _src.shader != null:
		var theirs := {}
		for u: Dictionary in _src.shader.get_shader_uniform_list():
			theirs[str(u["name"])] = true
		for u: Dictionary in SH.get_shader_uniform_list():
			var n := str(u["name"])
			if theirs.has(n) and not SYNC_SKIP.has(n):
				_sync_names.append(n)
	_sync()


func _trim_rels() -> Array:
	return ["textures/hr_trim_s.png"] if mobile else ["textures/hr_trim.png", "textures/hr_trim_s.png"]


func _sign_rels() -> Array:
	return ["textures/hr_sign_s.png"] if mobile else ["textures/hr_sign.png", "textures/hr_sign_s.png"]


func _sign2_rels() -> Array:
	return ["textures/hr_sign2_s.png"] if mobile else ["textures/hr_sign2.png", "textures/hr_sign2_s.png"]


func _sign3_rels() -> Array:
	return ["textures/hr_sign3_s.png"] if mobile else ["textures/hr_sign3.png", "textures/hr_sign3_s.png"]


func _shop_rels() -> Array:
	return ["textures/hr_shop_s.png"] if mobile else ["textures/hr_shop.png", "textures/hr_shop_s.png"]


## 电脑上两张大图（4096² 的 Basis 转码要几百毫秒）先在后台线程载，载完放进资源缓存，_make_mats 再取就是现成的；
## 网页没有线程，照旧同步取（手机档是 _s 小号）。返回载好的资源（拿着它们，别让缓存放掉）
func _prefetch(tree: SceneTree) -> Array:
	var out: Array = []
	if OS.has_feature("web") or not OS.has_feature("threads"):
		return out
	var want: Array = []
	for pair: Array in [[_trim_rels(), "TextureLayered"], [_sign_rels(), "Texture2D"], [_sign2_rels(), "Texture2D"], [_sign3_rels(), "Texture2D"],
			[_shop_rels(), "TextureLayered"]]:
		for rel: String in pair[0]:
			var p := "res://content/%s/%s" % [PACK, rel]
			if ResourceLoader.exists(p):
				if ResourceLoader.load_threaded_request(p, str(pair[1])) == OK:
					want.append(p)
				break
	var t0 := Time.get_ticks_msec()
	while not want.is_empty() and Time.get_ticks_msec() - t0 < 8000:
		var left: Array = []
		for p: String in want:
			var st := ResourceLoader.load_threaded_get_status(p)
			if st == ResourceLoader.THREAD_LOAD_LOADED:
				out.append(ResourceLoader.load_threaded_get(p))
			elif st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				left.append(p)
		want = left
		if not want.is_empty():
			await tree.process_frame
	return out


func _tex(rels: Array, hint: String) -> Resource:
	var content: Node = level.get_node_or_null("/root/Content")
	for rel: String in rels:
		var p := "res://content/%s/%s" % [PACK, rel]
		if not ResourceLoader.exists(p):
			continue
		var r: Resource = null
		if content != null and bool(content.call("is_ready", PACK)):
			r = content.call("load_res", PACK, rel, hint) as Resource
		if r == null:
			r = load(p)
		if r != null:
			return r
	return null


## 城里的楼材质被氛围改了参数：抄过来
func _sync() -> void:
	if _src == null:
		return
	for n: String in _sync_names:
		var v: Variant = _src.get_shader_parameter(n)
		if v != null and v != mat.get_shader_parameter(n):
			mat.set_shader_parameter(n, v)
			mat_dk.set_shader_parameter(n, v)


# ---------- 网格 ----------

## 一块网格的六张表：位置 法线 UV UV2 颜色 索引；对不上返回空
func _tables(pre: String, src: McData = null) -> Array:
	var hb: McData = hr if src == null else src
	if pre.is_empty() or not hb.has_block(pre + ".pos"):
		return []
	var pos := hb.block(pre + ".pos").to_vector3_array()
	var n := pos.size()
	if n == 0:
		return []
	var nrm := hb.block(pre + ".nrm").to_vector3_array()
	var uv := hb.block(pre + ".uv").to_vector2_array()
	var uv2 := hb.block(pre + ".uv2").to_vector2_array()
	var col := _cols(hb.block(pre + ".col"))
	var idx := hb.block(pre + ".idx").to_int32_array()
	if nrm.size() != n or uv.size() != n or uv2.size() != n or col.size() != n:
		push_warning("[city-hero] %s 的顶点表长度对不上，跳过" % pre)
		return []
	if idx.is_empty():
		idx.resize(n)
		for i in n:
			idx[i] = i
	return [pos, nrm, uv, uv2, col, idx]


## u8×4 颜色 → PackedColorArray：借 Image 整块转浮点（不逐顶点 Color8）
static func _cols(b: PackedByteArray) -> PackedColorArray:
	var n := b.size() / 4
	if n == 0:
		return PackedColorArray()
	var w := mini(n, 4096)
	var h := int(ceil(float(n) / float(w)))
	var raw := b.duplicate()
	raw.resize(w * h * 4)
	var img := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, raw)
	img.convert(Image.FORMAT_RGBAF)
	var c := img.get_data().to_color_array()
	c.resize(n)
	return c


static func _tris(t: Array) -> int:
	return (t[5] as PackedInt32Array).size() / 3


static func _append(acc: Array, t: Array) -> void:
	var off := (acc[0] as PackedVector3Array).size()
	var idx: PackedInt32Array = t[5]
	if off > 0:
		idx = idx.duplicate()
		for i in idx.size():
			idx[i] += off
	# Packed 数组从 Array 里取出来是副本：拼完写回去
	var p0: PackedVector3Array = acc[0]
	var p1: PackedVector3Array = acc[1]
	var p2: PackedVector2Array = acc[2]
	var p3: PackedVector2Array = acc[3]
	var p4: PackedColorArray = acc[4]
	var p5: PackedInt32Array = acc[5]
	p0.append_array(t[0])
	p1.append_array(t[1])
	p2.append_array(t[2])
	p3.append_array(t[3])
	p4.append_array(t[4])
	p5.append_array(idx)
	acc[0] = p0
	acc[1] = p1
	acc[2] = p2
	acc[3] = p3
	acc[4] = p4
	acc[5] = p5


static func _mesh(t: Array) -> ArrayMesh:
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = t[0]
	a[Mesh.ARRAY_NORMAL] = t[1]
	a[Mesh.ARRAY_TEX_UV] = t[2]
	a[Mesh.ARRAY_TEX_UV2] = t[3]
	a[Mesh.ARRAY_COLOR] = t[4]      # 别用 CUSTOM0：网页档的 8 位自定义通道只读得出红色
	a[Mesh.ARRAY_INDEX] = t[5]
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


## begin / end = 可见距离（0 = 不限）
func _add_mi(m: ArrayMesh, nm: String, begin: float, end: float) -> void:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = m
	mi.material_override = mat
	mi.layers = 1 | HERO_BIT | CAP_BIT
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON      # 城里核心格子也投影：换上的楼不能少影子
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	if begin > 0.0:
		mi.visibility_range_begin = begin
		mi.visibility_range_begin_margin = MARGIN
	if end > 0.0:
		mi.visibility_range_end = end
		mi.visibility_range_end_margin = MARGIN
	add_child(mi)
	meshes.append(mi)


func _register_dk() -> void:
	var dc: Object = level.get("dk_city")
	for mi: MeshInstance3D in meshes:
		if dc != null and dc.has_method("add_extra_intact"):
			dc.call("add_extra_intact", mi, mat_dk)
		elif level.get("dk") != null:
			(level.get("dk") as Object).call("add_intact", mi, mat_dk)


# ---------- 电脑档玻璃反射 ----------

func _make_probe() -> void:
	var pb: Array = hr.head.get("probe", [])
	var c := Vector3(0.0, 45.0, 0.0)
	var s := Vector3(360.0, 140.0, 360.0)
	if pb.size() >= 6:
		c = Vector3(float(pb[0]), float(pb[1]), float(pb[2]))
		s = Vector3(float(pb[3]), float(pb[4]), float(pb[5]))
	_tag_capture(world)
	probe = ReflectionProbe.new()
	probe.name = "HeroProbe"
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.position = c
	probe.size = s
	probe.box_projection = true
	probe.interior = false
	probe.max_distance = 900.0
	probe.intensity = 1.0
	probe.blend_distance = 8.0
	probe.enable_shadows = false
	# 环境光：AMBIENT_ENVIRONMENT 会拿探针拍到的天 / 楼当环境光（精品楼暗部发蓝紫、和城里对不上）；
	# AMBIENT_COLOR 抄关卡环境光实测对不上：转线性后精品楼背光面整片发黑（第三轮 LOOK 对比 lk1 / lk1r：32 号西立面 46 / 255），
	# 不转白天又比城里亮、夜里发白。第三轮改 DISABLED：探针只管反射、不管环境光，精品楼暗部就是关卡环境光，
	# 白天 / 夜里都和 --city-hero-refl=off 一致（lk3a / lk3n 对 lk1r / lk2nr）。_probe_ambient 留着无害（DISABLED 下不用这个色）
	probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	_probe_ambient()
	probe.cull_mask = CAP_BIT
	probe.reflection_mask = HERO_BIT                             # 只有精品楼吃反射：地面、人、特效都不吃
	probe.mesh_lod_threshold = 4.0
	add_child(probe)
	stats["probe_shots"] = 1
	stats["probe_ms"] = 0.0
	_shot_frames = 4
	_shot_t0 = Time.get_ticks_usec()


## 关卡环境光（city_level_env._cel_env 设的暗部色）抄给探针；返回差了多少
func _probe_ambient() -> float:
	var env: Variant = level.get("env")
	if probe == null or not env is Environment:
		return 0.0
	var e := env as Environment
	var c := _amb_color(e)
	var dif := absf(c.r - probe.ambient_color.r) + absf(c.g - probe.ambient_color.g) + absf(c.b - probe.ambient_color.b) \
		+ absf(e.ambient_light_energy - probe.ambient_color_energy)
	if dif > 0.0001:
		probe.ambient_color = c
		probe.ambient_color_energy = e.ambient_light_energy
	return dif


## 探针的环境光要给线性色：引擎对环境（Environment）的 ambient_light_color 做 sRGB → 线性，对探针的 ambient_color 不做，
## 原样抄过去暗部会亮一截（夜里精品楼整片发白，集成审查 hrvn / hrvnr 对比图）
static func _amb_color(e: Environment) -> Color:
	return e.ambient_light_color.srgb_to_linear()


## 城里的楼格、地面、摆件多挂一位抓拍层（主镜头照旧全画，只给探针挑东西用）
func _tag_capture(n: Node) -> void:
	for ch: Node in n.get_children():
		if ch == self:
			continue
		if ch is GeometryInstance3D:
			(ch as GeometryInstance3D).layers |= CAP_BIT
		if ch.get_child_count() > 0:
			_tag_capture(ch)


## 昼夜换档（亮窗比例 / 玻璃色变了）就重拍一次，最少隔 PROBE_GAP 秒；挪一下位置让引擎重拍
func _probe_tick() -> void:
	if probe == null or _src == null:
		return
	var gf: Variant = _src.get_shader_parameter("m_glass_flat")
	var lw: Variant = _src.get_shader_parameter("m_lit_win")
	var g4: Vector4 = gf if gf is Vector4 else Vector4.ZERO
	var key := Vector4(g4.x, g4.y, g4.z, float(lw) if lw != null else 0.0)
	var rain := 0.0
	var up: Variant = level.get("up")
	if up != null and (up as Object).get("rain") != null:
		rain = float(((up as Object).get("rain") as Object).get("k"))
	var rk := refl_base * lerpf(1.0, 0.5, clampf(rain, 0.0, 1.0))      # 雨夜玻璃反射照常但更弱
	if not is_equal_approx(float(mat.get_shader_parameter("refl_k")), rk):
		mat.set_shader_parameter("refl_k", rk)
		mat_dk.set_shader_parameter("refl_k", rk)
	if _probe_key.x < -1.0:
		_probe_key = key
		return
	if _probe_age <= PROBE_GAP:
		return
	var env: Variant = level.get("env")
	var amb_far := false
	if env is Environment:
		var c := _amb_color(env as Environment)
		amb_far = absf(c.r - probe.ambient_color.r) + absf(c.g - probe.ambient_color.g) + absf(c.b - probe.ambient_color.b) > 0.03
	if (key - _probe_key).length() > 0.06 or amb_far:
		_probe_key = key
		_probe_age = 0.0
		if _probe_ambient() < 0.0001:
			_probe_flip = -_probe_flip
			probe.position.y += 0.01 * _probe_flip      # 环境光没变：挪一下位置让引擎重拍
		stats["probe_shots"] = int(stats["probe_shots"]) + 1
		_shot_frames = 4
		_shot_t0 = Time.get_ticks_usec()


func _process(dt: float) -> void:
	_t -= dt
	if _t <= 0.0:
		_t = 0.5
		_sync()
	if probe == null and _probe_wait > 0.0 and level != null and level.get("_mood") != null:
		_probe_wait -= dt
		if _probe_wait <= 0.0:
			_make_probe()
	if probe != null:
		if _shot_frames > 0:
			var now := Time.get_ticks_usec()
			stats["probe_ms"] = maxf(float(stats.get("probe_ms", 0.0)), float(now - _shot_t0) / 1000.0)
			_shot_t0 = now
			_shot_frames -= 1
			if _shot_frames == 0 and int(stats["probe_shots"]) == 1:
				print("[city-hero] 反射探针首拍：前后几帧最长 %.1f ms" % float(stats["probe_ms"]))
		_probe_age += dt
		_tp -= dt
		if _tp <= 0.0:
			_tp = 3.0
			_probe_tick()
