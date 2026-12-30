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
## 招牌、楼面、店内陈列都走地图包。96 层招牌按烘焙 UV 取样，街店与普通楼共用橱窗图册。
## 故意不写 class_name。

const CentreIndex := preload("res://scripts/city_harbor/distance_mesh.gd")
const CityArt := preload("res://scripts/city_harbor/palette.gd")
const McData := preload("res://scripts/city_machi/mc_data.gd")
const SH := preload("res://shaders/city_hero/hr_bldg.gdshader")
const SH_DK := preload("res://shaders/city_hero/hr_bldg_dk.gdshader")
const CityLite := preload("res://scripts/city/city_lite.gd")
const PACK := "map_shibuya"
const WALK_MAPS := ["walk_shop", "walk_sign", "walk_poster"]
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
var mat_solid: ShaderMaterial    # 实墙和玻璃，不带镂空判断（PF-184，只有 Windows 原生端有）
var _all: Array[ShaderMaterial] = []      # 参数要一起改的几份材质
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
	# PF-182：联机房黑幕盖严时一帧多干一点，少让几帧
	var room: int = preload("res://scripts/city/city_baked.gd").slice_us(lv)
	await _make_mats(tree if sliced and room > 0 else null)
	pre.clear()
	if not is_instance_valid(lv) or not lv.is_inside_tree():
		return false
	var cap := maxi(2000 if mobile else 4000, room)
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
		# 星灯街按原有格号、楼号离线分块，合入完好楼，继承拆楼与复原路径。
		var covers: Dictionary = world.get_meta(&"hb_furniture", {})
		var walk := McData.new()
		var extra := {}
		var content := lv.get_node_or_null("/root/Content")
		var path := str(content.call("file_path", PACK, "data/walk.bin")) if content != null else ""
		if not path.is_empty() and walk.open(path):
			for part: Dictionary in walk.head.get("cells", []):
				extra[str(part["k"])] = part
		# 仅在晴湾低档，合并相邻同材质的完好格。保留每个顶点上的 DK 楼号和层号。
		var centre := CentreIndex.new()
		if mobile:
			centre.open(lv,"hb_spans.bin")
		var combine := mobile and centre.has_prefix("hero_")
		var grouped := {}
		for c: Variant in hr.head.get("cells", []):
			if not c is Dictionary:
				continue
			var e: Dictionary = c
			var k := str(e.get("k", ""))
			var tl := _tables(str(e.get("lo", "")))
			var td := _tables(str(e.get("d", "")), hd) if hd != null else []
			if covers.has(k+"l"):
				_move_covers(tl,covers[k+"l"])
			if covers.has(k+"d"):
				_move_covers(td,covers[k+"d"])
			if extra.has(k):
				var row: Dictionary = extra[k]
				for lod: String in ["lo", "d"]:
					var target: Array = td if lod == "d" else tl
					if target.is_empty():
						continue
					var addition := _tables(str(row.get(lod, "")), walk)
					if not addition.is_empty():
						_append(target, addition)
			if not td.is_empty():
				stats["tris_d"] += _tris(td)
				_add_split(td, "H%s_d" % k, 0.0, D_FAR if not tl.is_empty() else 0.0)
			if not tl.is_empty():
				stats["tris_l"] += _tris(tl)
				if combine:
					var group := "c%d_%d" % [clampi(int(k.get_slice("_",0).substr(1)),-1,1),clampi(int(k.get_slice("_",1)),-1,1)]
					if not grouped.has(group):
						grouped[group] = tl
					else:
						_append(grouped[group],tl)
				else:
					_add_split(tl, "H%s_l" % k, D_FAR if not td.is_empty() else 0.0, 0.0)
			stats["cells"] = int(stats.get("cells", 0)) + 1
			if sliced and tree != null and Time.get_ticks_usec() - ts > cap:
				await tree.process_frame
				ts = Time.get_ticks_usec()
				if not is_instance_valid(lv) or not lv.is_inside_tree():
					return false
		for group: String in grouped:
			if sliced and tree!=null and meshes.size()%2==0:
				await tree.process_frame
				if not is_instance_valid(lv) or not lv.is_inside_tree():
					centre.close()
					return false
				ts=Time.get_ticks_usec()
			var t: Array = grouped[group]
			var ranges := centre.indices("hero_"+group,t[0],t[5])
			_add_mi(_mesh(t,ranges),"H%s_l" % group,0.0,0.0)
			if sliced and tree != null and Time.get_ticks_usec()-ts > cap:
				await tree.process_frame
				ts = Time.get_ticks_usec()
				if not is_instance_valid(lv) or not lv.is_inside_tree():
					centre.close()
					return false
		centre.close()
		stats["spans"] = centre.applied
		stats["cut"] = centre.saved
		stats["blds"] = (hr.head.get("blds", []) as Array).size()
		walk.close()
		if not extra.is_empty():
			print("[street] market cells ", extra.size())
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

## tree 非空时拼第二遍着色器和抄参数名单各让一帧，它们一步要十几到几十毫秒
func _make_mats(tree: SceneTree = null) -> void:
	_src = world.get("mat_bldg") as ShaderMaterial
	var bdata: Variant = world.get("_bdata_tex")
	var center: Variant = (world.get("mat_bldg") as ShaderMaterial).get_shader_parameter("hb_center")
	var srgb := RenderingServer.get_current_rendering_method() != "gl_compatibility"
	var tt := Time.get_ticks_usec()
	var trim := _tex(["textures/hb_metal.png"], "TextureLayered") as TextureLayered
	var sign := _tex(["textures/hb_neon.png"], "TextureLayered") as TextureLayered
	var shop := _tex(["textures/hb_parlor.png"], "TextureLayered") as TextureLayered
	var maps := {}
	for key: String in WALK_MAPS:
		var tex := _tex(["textures/hb_" + key + ".webp"], "Texture2D") as Texture2D
		if tex != null:
			maps[key] = tex
	stats["tex_ms"] = float(Time.get_ticks_usec() - tt) / 1000.0
	stats["trim"] = "%d²×%d" % [trim.get_width(), trim.get_layers()] if trim != null else "缺（纯色）"
	for j in 3:
		stats["sign" if j == 0 else "sign%d" % (j+1)] = "%d×%d×32" % [sign.get_width(),sign.get_height()] if sign != null and sign.get_layers() >= (j+1)*32 else "缺"
	stats["shop"] = "%d×%d×%d" % [shop.get_width(), shop.get_height(), shop.get_layers()] if shop != null else "缺（通用店面）"
	mat = ShaderMaterial.new()
	mat.shader = CityLite.pick(SH)
	mat_dk = ShaderMaterial.new()
	mat_dk.shader = CityLite.pick(SH_DK)
	_all = [mat, mat_dk]
	if hd_split():
		mat_solid = ShaderMaterial.new()
		mat_solid.shader = load("res://shaders/city_hero/hr_bldg_solid.gdshader") as Shader
		_all.append(mat_solid)
	# 手机档的实墙不带 discard，栏杆和招牌挂在 next_pass 里再画一遍。挨打后换成 mat_dk，那份自己带镂空，不用第二遍
	if tree != null:
		await tree.process_frame
	var holes := CityLite.cut_of(mat.shader)
	if holes != null:
		var mat_cut := ShaderMaterial.new()
		mat_cut.shader = holes
		mat.next_pass = mat_cut
		_all.append(mat_cut)
	for m: ShaderMaterial in _all:
		CityLite.join(m)
		preload("res://scripts/city_harbor/finish.gd").dress(m)
		for key: String in maps:
			m.set_shader_parameter(key, maps[key])
		m.set_shader_parameter("walk_on", maps.size() == WALK_MAPS.size())
		var echo: Variant = _src.get_shader_parameter("hb_echo")
		if echo != null:
			m.set_shader_parameter("hb_echo",echo)
			m.set_shader_parameter("hb_echo_m",.5)
		if center != null:
			m.set_shader_parameter("hb_center",center)
			m.set_shader_parameter("hb_center_on",1.0)
		if bdata != null:
			m.set_shader_parameter("bdata", bdata)
		m.set_shader_parameter("srgb_in", srgb)
		if trim != null:
			m.set_shader_parameter("hr_trim", trim)
		m.set_shader_parameter("trim_on", 1.0 if trim != null else 0.0)
		if sign != null:
			m.set_shader_parameter("neon", sign)
		m.set_shader_parameter("sign_on", 1.0 if sign != null and sign.get_layers() == 96 else 0.0)
		if shop != null:
			m.set_shader_parameter("shop_tex", shop)
		m.set_shader_parameter("shop_on", shop != null)
		m.set_shader_parameter("refl_k", refl_base if refl_on else 0.0)
	# 和城里的楼同名的参数（氛围 / 亮窗 / 受光分档）
	if tree != null:
		await tree.process_frame
	if is_instance_valid(_src) and _src.shader != null:
		var theirs := {}
		for u: Dictionary in _src.shader.get_shader_uniform_list():
			theirs[str(u["name"])] = true
		for u: Dictionary in SH.get_shader_uniform_list():
			var n := str(u["name"])
			if theirs.has(n) and not SYNC_SKIP.has(n):
				_sync_names.append(n)
	_sync()


## 单线程每帧只预取一张，桌面异步并行。保留引用到材质接手。
func _prefetch(tree: SceneTree) -> Array:
	var out: Array = []
	var files: Array = []
	for file: String in ["hb_metal", "hb_neon", "hb_parlor"]:
		files.append([["textures/" + file + ".png"], "TextureLayered"])
	for key: String in WALK_MAPS:
		files.append([["textures/hb_" + key + ".webp"], "Texture2D"])
	if OS.has_feature("web") or not OS.has_feature("threads"):
		for pair: Array in files:
			var pic := _tex(pair[0], pair[1])
			if pic != null:
				out.append(pic)
				await tree.process_frame
				if not is_instance_valid(level) or not level.is_inside_tree():
					return out
		return out
	var want: Array = []
	for pair: Array in files:
		for name: String in pair[0]:
			var rel := CityArt.pick(name)
			var p := "res://content/%s/%s" % [CityArt.owner(rel), rel]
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
	for name: String in rels:
		# 手机包里只有 _s 小图。照大图名查会当成缺图，招牌、墙面、店面全退成纯色
		var rel := CityArt.pick(name)
		var p := "res://content/%s/%s" % [CityArt.owner(rel), rel]
		if not ResourceLoader.exists(p):
			continue
		var r: Resource = null
		if content != null and bool(content.call("is_ready", PACK)):
			r = CityArt.fetch(content, rel, hint) as Resource
		if r == null:
			r = load(p)
		if r != null:
			return r
	return null


## 只在首次截断和复原时重新绑定，避免等待下一次半秒调色。
func bind_cut_height(limits: Texture2D) -> void:
	for m: ShaderMaterial in _all:
		if m:
			m.set_shader_parameter("hb_limits",limits)
			m.set_shader_parameter("hb_cuts",limits!=null)


## 城里的楼材质被氛围改了参数：抄过来
func _sync() -> void:
	if _src == null:
		return
	for n: String in _sync_names:
		var v: Variant = _src.get_shader_parameter(n)
		if (v != null or n == "hb_limits") and v != mat.get_shader_parameter(n):
			for m: ShaderMaterial in _all:
				m.set_shader_parameter(n, v)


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


## 仅对随路缘图复核过的铸铁盖定位。检查合批版本、区间与首尾坐标。
static func _move_covers(t: Array, mark: Array) -> void:
	if t.is_empty() or mark.size() != 2:
		return
	var pos: PackedVector3Array = t[0]
	if pos.size() != int(mark[0]):
		return
	for run: Array in mark[1]:
		var first := int(run[0])
		var end := first + int(run[1])
		if first < 0 or end > pos.size() or first >= end:
			continue
		var from := Vector2(float(run[2]),float(run[3]))
		var a := pos[first]
		var b := pos[end-1]
		if Vector2(a.x,a.z).distance_to(from) > .39 or Vector2(b.x,b.z).distance_to(from) > .39:
			continue
		var shift := Vector3(float(run[4]),float(run[5]),float(run[6]))
		for i in range(first,end):
			pos[i] += shift
	t[0] = pos


static func _mesh(t: Array, distances: Dictionary = {}) -> ArrayMesh:
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = t[0]
	a[Mesh.ARRAY_NORMAL] = t[1]
	a[Mesh.ARRAY_TEX_UV] = t[2]
	a[Mesh.ARRAY_TEX_UV2] = t[3]
	a[Mesh.ARRAY_COLOR] = t[4]      # 别用 CUSTOM0：网页档的 8 位自定义通道只读得出红色
	a[Mesh.ARRAY_INDEX] = t[5]
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], distances)
	return m


## PF-184：带 discard 的着色器，影子和深度那两遍每个像素都要跑贴图才知道画不画。要镂空的只有栏杆（15 层）和招牌（100～105 层），
## 原生端把它们拆成另一块网格，实墙用不带 discard 的那份。GTX 1050 Ti 上省 1.8～2 毫秒，画面不变
func hd_split() -> bool:
	return not mobile and not OS.has_feature("web") and bool((load("res://scripts/pc/pc_bake.gd") as GDScript).call("on"))


func _add_split(t: Array, nm: String, begin: float, end: float) -> void:
	if mat_solid == null:
		_add_mi(_mesh(t), nm, begin, end)
		return
	var layer: PackedVector2Array = t[3]
	var from: PackedInt32Array = t[5]
	var solid := PackedInt32Array()
	var remap := {}
	var part: Array = [PackedVector3Array(), PackedVector3Array(), PackedVector2Array(), PackedVector2Array(), PackedColorArray(), PackedInt32Array()]
	var run := 0      # 连着的实墙整段抄，不逐个塞
	for i in range(0, from.size(), 3):
		var l := int(layer[from[i]].y + 0.5)
		if l != 15 and (l < 100 or l > 105):
			continue
		if i > run:
			solid.append_array(from.slice(run, i))
		run = i + 3
		for j in range(i, i + 3):
			var v := from[j]
			if not remap.has(v):
				remap[v] = remap.size()
				for c in 5:
					part[c].append(t[c][v])
			part[5].append(remap[v])
	if run > 0:
		solid.append_array(from.slice(run))
	if not remap.is_empty():
		_add_mi(_mesh(part), nm + "_cut", begin, end)
	if run == 0 or not solid.is_empty():
		_add_mi(_mesh([t[0], t[1], t[2], t[3], t[4], solid if run > 0 else from]), nm, begin, end)
		meshes[-1].material_override = mat_solid
		# 远近换档按包围盒中心量距离：镂空那块也用整格的盒子，两块才在同一处换
		if not remap.is_empty():
			meshes[-2].custom_aabb = meshes[-1].mesh.get_aabb()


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
		for m: ShaderMaterial in _all:
			m.set_shader_parameter("refl_k", rk)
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
