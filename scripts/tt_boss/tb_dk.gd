extends Node3D
## TB-01 东京铁塔 Boss 场 × DK 通用场景破坏的接线（2026-12-14）。tt_level._ready 最后建它（load()，建不起来关卡照旧、只是楼拆不了）。
## 能拆的只有 Boss 场外面那圈 22 栋「环形楼」（data.meta.boss.ring：轴对齐的整数矩形，烘焙楼号 444..465），一栋 = DK 的一个部件 = 一栋楼，
## DK 楼号 = 圈里的序号 + 1。别的楼、铁塔、高架都不归 DK 管（碰撞 / 画面照旧）。
## · 栅格：直接从 ring 的矩形填（1 米一格），不用烘焙。DK 的楼脚比广场地面低 1 米（底层楼板埋在地里：进楼不用上台阶、不和地面抢深度）。
## · 画：完整楼网格（Buildings / Details 里盖到这圈楼的那几块）挨打以后换 shaders/tt_boss/tb_bldg_dk（DK_HIDE），
##   体素四边形用 shaders/tt_boss/tb_dk（DK_QUAD）—— 和平时的楼同一段上色代码（shaders/tokyo_tower/tt_bldg.gdshaderinc），窗格对得上。
##   霓虹牌没有体素：楼一塌（哪怕只塌上半截）它身上的牌子整栋不画（tt_neon 的 tb_gone）。
## · 碰撞：tt_level 的 _sh / _sc / _sa 在 dk.touched 的列转到这里的 solid_h / solid_ceil / solid_at（楼体按体素答，别的照烘焙数据）。
## · DK 没有「复原」：reset() = 把楼网格的材质换回去、整个 DkWorld 删掉重建一个新的（栅格 / 纹理是现成的，只重建 DK 自己的池子）。
## 给 Boss 用的接口都在 tt_level 上转了一层：dx_city_blast / dx_city_trench / dk_ring / dk_flatten / dk_reset / dk_ember，信号 dk_collapsed / dk_settled。
## DK-03（2026-12-14）全城楼都能拆：assets/tokyo_tower/dk_city.bin.gz（_tasks/destruct_kit/tt_dk_bake.py 从楼网格里读出来的占地）在的话，
## 核心区 1 公里里 360 栋楼也进同一个 DkWorld：DK 楼号 1..22 仍是环形楼（Boss 的接口 / 信号只管这 22 栋），23 起是城里的楼（ring 之外的 city 表）。
## 栅格 / 查楼号的纹理改成 u16（RG8），整个核心区 1024×1024。寺社（歇山顶）、森 JP 塔（收分）、铁塔、首都高不归 DK。没这个文件 = 只有环形楼（老样子）
## 故意不写 class_name：用 preload / load 引用。

const DkGrid := preload("res://scripts/destruct_kit/dk_grid.gd")
const DkWorld := preload("res://scripts/destruct_kit/dk_world.gd")
const DkLevel := preload("res://scripts/destruct_kit/dk_level.gd")
const Destruct := preload("res://scripts/destruct.gd")
const TtData := preload("res://scripts/tokyo_tower/tt_data.gd")
const SH_QUAD := preload("res://shaders/tt_boss/tb_dk.gdshader")
const SH_BLDG_DK := preload("res://shaders/tt_boss/tb_bldg_dk.gdshader")

const SINK := 1.0                # DK 的楼脚比烘焙的楼脚（= 广场地面）低这么多
const PAD := 4.0                 # 楼身上挂的细节件（雨棚 / 阳台）最多伸出占地这么远
const ALIVE_K := 0.5             # 剩下的高度不到原来的一半 = 这栋算没了
const DUST := Color(0.50, 0.45, 0.60)      # 烟是不受光的：夜景里用紫灰，别亮成一团白
## 同时带下落动画的最多几栋（电脑 / 手机 / 网页）。套件默认 3 / 2 / 1 是按纽约的摩天楼定的；这圈楼都不大（最高 36 米），
## Boss 转阶段一口气推倒一整圈，放宽一些，不然大半圈是「直接没了 + 一圈烟」。超出的那些照旧直接没
const FALLS := [12, 4, 2]
## 墙的固有色（同 tt_bldg.gdshaderinc 的 PAL）：碎块颜色用
const PAL := [Color(0.17, 0.21, 0.38), Color(0.25, 0.18, 0.40), Color(0.32, 0.34, 0.44), Color(0.62, 0.60, 0.68), Color(0.50, 0.42, 0.44),
	Color(0.47, 0.47, 0.55), Color(0.66, 0.64, 0.70), Color(0.56, 0.48, 0.48), Color(0.62, 0.50, 0.58), Color(0.74, 0.72, 0.78), Color(0.42, 0.44, 0.58)]

var level: Node3D                # tt_level
var data: TtData
var dk: DkWorld = null
var g: DkGrid = null
var ring: Array = []             # 每栋 {"i", "bid", "x0", "z0", "x1", "z1", "base", "top", "style"}（米，都是整数值）
var city: Array = []             # DK-03 城里的楼：同样的字段（"i" = DK 楼号 - 1，接着环形楼往后排；x1 / z1 不含）+ "lat" 承重格点数。占地按栅格，不是矩形
var _city_ras := PackedByteArray()       # 烘好的全城栅格（u16，城里的楼；环形楼的格子运行时再填）
var _city_dil := PackedByteArray()       # 涨 2 格的（四边形着色器用）
var _city_r := Vector4i.ZERO             # 栅格 x0, z0, 宽, 高
var mat_dk: ShaderMaterial       # 完整楼网格的 DK 变体
var stats := {"build_ms": 0.0, "attach_ms": 0.0, "resets": 0, "reset_ms": 0.0, "reset_max_ms": 0.0, "collapses": 0, "flattens": 0, "meshes": 0}

var _rx0 := 0
var _rz0 := 0
var _rw := 0
var _rh := 0
var _raster := PackedByteArray()         # u16（小端）DK 部件号，同 DkGrid.raster
var _ras_tex: ImageTexture               # 给四边形着色器的：往外涨 2 格
var _tab_tex: ImageTexture
var _lut_tex: ImageTexture
var _gone := PackedByteArray()           # 256 × 16：烘焙楼号 → 霓虹牌藏不藏
var _gone_img: Image
var _gone_tex: ImageTexture
var _intact: Array = []                  # [[MeshInstance3D, 平时的材质]]
var _cut := PackedFloat32Array()         # 圈里第 i 栋塌到多高了（没塌 = 很大）。DK 自己的 b_cut 晚一帧才改，这里开塌那一刻就改
var _flat := {}                          # 等着整栋推倒的：DK 楼号 → 还要等几帧（先等楼脚那一炸做完）
var _ember := Vector3(1.0, 0.42, 0.10)
var _ember_k := 0.0
var _quad_base := {}                     # 四边形着色器的固定参数（每次重建 DkWorld 都用它）


func _init() -> void:
	name = "TbDk"


## 建：lv = tt_level（要有 data / mobile、节点 Buildings / Details / Neon）。这圈楼的数据不对就不建，返回 false
func build(lv: Node3D) -> bool:
	var t0 := Time.get_ticks_usec()
	level = lv
	data = lv.get("data") as TtData
	if data == null:
		return false
	var bo: Dictionary = data.meta.get("boss", {})
	var rr: Array = bo.get("ring", [])
	if rr.is_empty() or rr.size() > 60:
		push_warning("[tb-dk] meta.boss.ring 没有 / 太多（%d）：楼不能拆" % rr.size())
		return false
	for i in rr.size():
		var s: Dictionary = rr[i]
		ring.append({"i": i, "bid": int(s["bid"]), "x0": roundf(float(s["x0"])), "z0": roundf(float(s["z0"])), "x1": roundf(float(s["x1"])), "z1": roundf(float(s["z1"])),
			"base": roundf(float(s["base"])), "top": roundf(float(s["top"])), "style": 4})
	_cut.resize(ring.size())
	_cut.fill(1.0e6)
	if not OS.get_cmdline_user_args().has("--tt-dk-ring"):
		_load_city()
	_find_meshes()
	_make_raster()
	_make_textures()
	if not _make_mats():
		return false
	_attach()
	Destruct.attach(level)
	stats["build_ms"] = float(Time.get_ticks_usec() - t0) / 1000.0
	print("[tb-dk] 东京铁塔接上 DK：环形楼 %d 栋 + 城里 %d 栋、栅格 %d×%d（x %d z %d）、完整楼网格 %d 块、共 %.0f ms（其中 DK 世界 %.0f ms）" % [
		ring.size(), city.size(), _rw, _rh, _rx0, _rz0, _intact.size(), float(stats["build_ms"]), float(stats["attach_ms"])])
	return true


func _exit_tree() -> void:
	# 关卡退场：Destruct 回到「只叠表现」。子节点先于关卡自己收到这个通知
	if level != null:
		Destruct.detach(level)


# ---------- 数据 ----------

## DK-03 全城楼的占地（tt_dk_bake.py）。只从 map_tokyo_tower 内容包读；读不到 / 环形楼数对不上 = 只拆环形楼
func _load_city() -> void:
	var city_path := TtData.file_path("dk_city.bin.gz")
	if city_path.is_empty() or not FileAccess.file_exists(city_path):
		return
	var mesh_path := TtData.file_path("bldg_mesh.bin.gz")
	# 下载缓存的修改时间没有意义，只在工程内的开发文件上比新旧
	if mesh_path.begins_with("res://") and FileAccess.file_exists(mesh_path) and FileAccess.get_modified_time(mesh_path) > FileAccess.get_modified_time(city_path):
		push_warning("[tb-dk] 楼网格比 dk_city.bin.gz 新：重跑 python -I _tasks/destruct_kit/tt_dk_bake.py，不然拆的形状和看到的楼对不上")
	var raw := FileAccess.get_file_as_bytes(city_path).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
	if raw.size() < 32 or raw.decode_s32(0) != 0x334B4454:
		push_warning("[tb-dk] dk_city.bin.gz 读不了：只拆环形楼")
		return
	var w := raw.decode_s32(12)
	var h := raw.decode_s32(16)
	var n := raw.decode_s32(20)
	if raw.decode_s32(24) != ring.size() or raw.size() != 32 + w * h * 4 + n * 36:
		push_warning("[tb-dk] dk_city.bin.gz 和 meta 的环形楼对不上（%d / %d）：只拆环形楼" % [raw.decode_s32(24), ring.size()])
		return
	_city_r = Vector4i(raw.decode_s32(4), raw.decode_s32(8), w, h)
	var o := 32
	_city_ras = raw.slice(o, o + w * h * 2)
	o += w * h * 2
	_city_dil = raw.slice(o, o + w * h * 2)
	o += w * h * 2
	# 版本 2：寺社 / 收分楼一栋切成几档（连着的、烘焙楼号相同的几条 = 同一栋），"b" = 这栋楼的 DK 楼号（第一档的部件号）
	var head := -1
	for k in n:
		var a := o + k * 36
		var base := floorf(raw.decode_float(a))
		var bid := raw.decode_s32(a + 12)
		if k == 0 or bid != int((city[k - 1] as Dictionary)["bid"]):
			head = ring.size() + k + 1
		# 和环形楼同一个约定："base" = 底层楼板的顶（DK 楼脚 = base - SINK）。样式不截（11 = 寺社，着色器认得）
		city.append({"i": ring.size() + k, "b": head, "bid": bid, "base": base + SINK, "top": raw.decode_float(a + 4), "style": raw.decode_s32(a + 8),
			"lat": raw.decode_s32(a + 16), "x0": float(raw.decode_s32(a + 20)), "z0": float(raw.decode_s32(a + 24)),
			"x1": float(raw.decode_s32(a + 28) + 1), "z1": float(raw.decode_s32(a + 32) + 1)})
	stats["city_parts"] = n


## 盖到这圈楼的完整楼网格（Buildings / Details 里 256 米一块的那些），顺手从墙的顶点里读出每栋的墙样式
func _find_meshes() -> void:
	for nm: String in ["Buildings", "Details"]:
		var root := level.get_node_or_null(nm)
		if root == null:
			continue
		for c: Node in root.get_children():
			var mi := c as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			var ab := mi.get_aabb()
			var mine: Array = []
			for e: Dictionary in ring:
				if ab.position.x <= float(e["x1"]) + PAD and ab.end.x >= float(e["x0"]) - PAD and ab.position.z <= float(e["z1"]) + PAD and ab.end.z >= float(e["z0"]) - PAD:
					mine.append(e)
			var in_city := not city.is_empty() and ab.position.x < float(_city_r.x + _city_r.z) + PAD and ab.end.x > float(_city_r.x) - PAD \
				and ab.position.z < float(_city_r.y + _city_r.w) + PAD and ab.end.z > float(_city_r.y) - PAD
			if mine.is_empty() and not in_city:
				continue
			_intact.append([mi, mi.material_override])
			if nm == "Buildings":
				_read_styles(mi.mesh, mine)
	stats["meshes"] = _intact.size()


## 墙的顶点 UV2.x = 样式 + 256 × 楼号（种类 0）。一栋楼试 11 种样式，每种一次原生的数组查找（不逐顶点循环）
func _read_styles(mesh: Mesh, es: Array) -> void:
	var arr := mesh.surface_get_arrays(0)
	var uv2: Variant = arr[Mesh.ARRAY_TEX_UV2]
	if not (uv2 is PackedVector2Array):
		return
	var f := (uv2 as PackedVector2Array).to_byte_array().to_float32_array()
	for e: Dictionary in es:
		for sty: int in [6, 4, 3, 0, 7, 2, 1, 5, 8, 9, 10]:
			var at := f.find(float(int(e["bid"]) * 256 + sty))
			while at >= 0 and (at & 1) == 1:
				at = f.find(float(int(e["bid"]) * 256 + sty), at + 1)
			if at >= 0:
				e["style"] = sty
				break


## 占地栅格（1 米一格，u16 部件号）：这圈楼的外接框四周各留 8 米、对齐到 8 米
func _make_raster() -> void:
	if not city.is_empty():
		# DK-03：全城栅格（烘好的），环形楼的矩形再填进去
		_rx0 = _city_r.x
		_rz0 = _city_r.y
		_rw = _city_r.z
		_rh = _city_r.w
		_raster = _city_ras.duplicate()
		_fill_ring(_raster, 0)
		return
	var lo := Vector2(1.0e9, 1.0e9)
	var hi := Vector2(-1.0e9, -1.0e9)
	for e: Dictionary in ring:
		lo = lo.min(Vector2(float(e["x0"]), float(e["z0"])))
		hi = hi.max(Vector2(float(e["x1"]), float(e["z1"])))
	_rx0 = int(floor((lo.x - 8.0) / 8.0)) * 8
	_rz0 = int(floor((lo.y - 8.0) / 8.0)) * 8
	_rw = int(ceil((hi.x + 8.0) / 8.0)) * 8 - _rx0
	_rh = int(ceil((hi.y + 8.0) / 8.0)) * 8 - _rz0
	_raster.resize(_rw * _rh * 2)
	_raster.fill(0)
	_fill_ring(_raster, 0)


## 环形楼的矩形填进 u16 栅格（grow = 往外涨几格；涨出来的只填空格，城里的楼不盖）
func _fill_ring(ras: PackedByteArray, grow: int) -> void:
	for e: Dictionary in ring:
		var p := int(e["i"]) + 1
		for z in range(maxi(int(e["z0"]) - grow, _rz0), mini(int(e["z1"]) + grow, _rz0 + _rh)):
			var row := (z - _rz0) * _rw
			for x in range(maxi(int(e["x0"]) - grow, _rx0), mini(int(e["x1"]) + grow, _rx0 + _rw)):
				var at := (row + x - _rx0) * 2
				var inside := x >= int(e["x0"]) and x < int(e["x1"]) and z >= int(e["z0"]) and z < int(e["z1"])
				if inside or ras.decode_u16(at) == 0:
					ras.encode_u16(at, p)


func _make_textures() -> void:
	# 四边形着色器查「这个面是哪栋楼的」：u16（RG8），往外涨 2 格（面的边角正好落在占地边线上也查得到；涨出来的只占空格）
	var ras := PackedByteArray()
	if not city.is_empty():
		ras = _city_dil.duplicate()
	else:
		ras.resize(_rw * _rh * 2)
		ras.fill(0)
	_fill_ring(ras, 2)
	_ras_tex = ImageTexture.create_from_image(Image.create_from_data(_rw, _rh, false, Image.FORMAT_RG8, ras))
	# 每栋的表（第 b 列）：(x0, z0, 宽, 深) / (楼脚高, 楼高, 墙样式, 烘焙楼号)
	var tw := maxi(64, ring.size() + city.size() + 1)
	var tab := PackedFloat32Array()
	tab.resize(tw * 2 * 4)
	# 烘焙楼号 → (DK 楼号, 楼顶高) / 占地：完整楼网格的 DK 变体在顶点着色器里查
	var lut := PackedFloat32Array()
	lut.resize(256 * 32 * 4)
	for e: Dictionary in ring + city:
		var b := int(e["i"]) + 1
		var a := b * 4
		tab[a] = float(e["x0"])
		tab[a + 1] = float(e["z0"])
		tab[a + 2] = float(e["x1"]) - float(e["x0"])
		tab[a + 3] = float(e["z1"]) - float(e["z0"])
		a += tw * 4
		tab[a] = float(e["base"])
		tab[a + 1] = float(e["top"]) - float(e["base"])
		tab[a + 2] = float(e["style"])
		tab[a + 3] = float(e["bid"])
		var bid := int(e["bid"])
		if bid < 0 or bid >= 4096:
			continue
		var l := (((bid >> 8) * 2) * 256 + (bid & 255)) * 4
		# 切了档的楼：完整楼网格按整栋认（楼号 = 第一档）、顶 = 最高那档
		lut[l] = float(int(e.get("b", b)))
		lut[l + 1] = maxf(lut[l + 1], float(e["top"]))
		l += 256 * 4
		lut[l] = float(e["x0"])
		lut[l + 1] = float(e["z0"])
		lut[l + 2] = float(e["x1"])
		lut[l + 3] = float(e["z1"])
	_tab_tex = ImageTexture.create_from_image(Image.create_from_data(tw, 2, false, Image.FORMAT_RGBAF, tab.to_byte_array()))
	_lut_tex = ImageTexture.create_from_image(Image.create_from_data(256, 32, false, Image.FORMAT_RGBAF, lut.to_byte_array()))
	_gone.resize(256 * 16)
	_gone.fill(0)
	_gone_img = Image.create_from_data(256, 16, false, Image.FORMAT_R8, _gone)
	_gone_tex = ImageTexture.create_from_image(_gone_img)


func _make_mats() -> bool:
	if _intact.is_empty():
		push_warning("[tb-dk] 没找到盖着环形楼的楼网格：楼不能拆")
		return false
	var base := (_intact[0] as Array)[1] as ShaderMaterial
	if base == null:
		return false
	# DK 变体 = 平时那份材质的参数原样带过来、换个着色器
	mat_dk = base.duplicate() as ShaderMaterial
	mat_dk.shader = SH_BLDG_DK
	mat_dk.set_shader_parameter("tb_lut", _lut_tex)
	_quad_base = {"tb_ras": _ras_tex, "tb_tab": _tab_tex, "tb_r0": Vector2i(_rx0, _rz0), "tb_rsz": Vector2i(_rw, _rh)}
	for u: String in ["glow_tex", "wall_glow", "win_k", "lit_k", "srgb_in"]:
		var v: Variant = base.get_shader_parameter(u)
		if v != null:
			_quad_base[u] = v
	# 霓虹牌：开「塌了就不画」
	var neon := level.get_node_or_null("Neon")
	if neon != null and neon.get_child_count() > 0:
		var nm := (neon.get_child(0) as MeshInstance3D).material_override as ShaderMaterial
		if nm != null:
			nm.set_shader_parameter("tb_gone", _gone_tex)
			nm.set_shader_parameter("tb_on", true)
	return true


func _new_grid() -> DkGrid:
	var ng := DkGrid.new()
	var n := ring.size() + city.size() + 1
	ng.r_x0 = _rx0
	ng.r_z0 = _rz0
	ng.r_w = _rw
	ng.r_h = _rh
	ng.raster = _raster
	ng.p_base.resize(n)
	ng.p_top.resize(n)
	ng.p_floor.resize(n)
	ng.p_style.resize(n)
	ng.p_bld.resize(n)
	ng.b_rect.resize(n * 4)
	ng.b_top.resize(n)
	var lo := 1.0e9
	var hi := -1.0e9
	for e: Dictionary in ring + city:
		var p := int(e["i"]) + 1
		var bl := int(e.get("b", p))
		var sty := int(e["style"])
		ng.p_base[p] = float(e["base"]) - SINK
		ng.p_top[p] = float(e["top"])
		# 楼板隔多高一层（体素 1 米一格，取整数）：公寓的层高 3 米，一层一板的话净高只剩 2 米、人进不去 → 两层一板；别的 4 米
		ng.p_floor[p] = 6.0 if sty >= 6 and sty <= 8 else 4.0
		ng.p_style[p] = sty
		ng.p_bld[p] = bl
		ng.b_rect[bl * 4] = int(e["x0"])
		ng.b_rect[bl * 4 + 1] = int(e["z0"])
		ng.b_rect[bl * 4 + 2] = int(e["x1"]) - 1
		ng.b_rect[bl * 4 + 3] = int(e["z1"]) - 1
		ng.b_top[bl] = maxf(ng.b_top[bl], float(e["top"]))
		lo = minf(lo, ng.p_base[p])
		hi = maxf(hi, ng.p_top[p])
	ng.cy_min = int(floor(lo / DkGrid.CS))
	ng.cy_max = int(ceil(hi / DkGrid.CS))
	ng.setup()
	# 城里的楼：每档的承重格点数烘焙时数好了（DK 默认第一次判结构时现扫外接框，大楼一帧好几毫秒）
	for e: Dictionary in city:
		var p := int(e["i"]) + 1
		var bl := int(e["b"])
		var arr: PackedInt32Array = ng._bpc.get(bl, PackedInt32Array())
		arr.append(p)
		arr.append(int(e["lat"]))
		ng._bpc[bl] = arr
	return ng


## 建一个新的 DkWorld（第一次 / 每次 reset）
func _attach() -> void:
	var t0 := Time.get_ticks_usec()
	g = _new_grid()
	var ints: Array = []
	for e: Array in _intact:
		ints.append(e[0])
	var qp := _quad_base.duplicate()
	qp["ember"] = _ember
	qp["ember_k"] = _ember_k
	var gf := func(x: float, z: float) -> float: return data.height(x, z)
	dk = DkLevel.attach(self, {
		"grid": g, "quad_shader": SH_QUAD, "quad_params": qp, "intact": ints, "intact_mat": mat_dk, "mobile": bool(level.get("mobile")),
		"floor": func(x: float, z: float, y: float) -> float: return float(level.call("floor_at", x, z, y)),
		"solid": func(p: Vector3) -> bool: return bool(level.call("solid_at", p)),
		"ground": gf, "color": _color, "dust": DUST,
		"show": {"shake": true, "wave": true, "chain": true, "ground": gf}}) as DkWorld
	dk.max_falls = maxi(dk.max_falls, int(FALLS[clampi(dk.tier, 0, 2)]))
	dk.collapse_begin.connect(_on_begin)
	dk.collapse_end.connect(_on_end)
	level.set("dk", dk)
	# 关卡挂了稳帧套件（scripts/perf_kit/pk_level.gd）的话让它盯着新的这个（它建的时候记的是老的）
	var pk := level.get_node_or_null("PkLevel")
	if pk != null:
		var po: Variant = pk.get("opts")
		if po is Dictionary:
			(po as Dictionary)["dk"] = dk
		var su := int(pk.get("soft_us"))
		if su > 0:
			dk.soft_us = su
			dk.process_priority = 50
	stats["attach_ms"] = float(Time.get_ticks_usec() - t0) / 1000.0


## 碎块颜色：一半外墙色（玻璃幕墙出玻璃片）、一半混凝土 / 室内
func _color(part: int) -> Color:
	var st := g.p_style[part] if part > 0 and part < g.p_style.size() else 4
	return DkLevel.chip_color(PAL[clampi(st, 0, 10)], st <= 2)


# ---------- 破坏入口（tt_level 的 dx_city_blast / dx_city_trench 转进来） ----------

func blast(pos: Vector3, r: float, power: float, dir: Vector3, opts: Dictionary) -> bool:
	return DkLevel.blast(dk, pos, r, power, dir, opts)


## 沿线犁一道。返回这条线碰没碰到还立着的环形楼（DK 的 trench 自己不答）
func trench(from: Vector3, to: Vector3, width: float, power: float) -> bool:
	if dk == null:
		return false
	var hit := false
	var d := to - from
	var ln := minf(d.length(), 60.0)
	var n := maxi(int(ceil(ln / 1.5)), 1)
	var r := clampf(width * 0.5, 1.2, 4.0)
	for i in n + 1:
		var q := from + d.normalized() * (ln * float(i) / float(n)) if ln > 0.01 else from
		for o: Vector2 in [Vector2.ZERO, Vector2(r, 0.0), Vector2(-r, 0.0), Vector2(0.0, r), Vector2(0.0, -r)]:
			var p := g.part_at(q.x + o.x * 0.7, q.z + o.y * 0.7)
			if p > 0 and p <= ring.size() and q.y + r > g.p_base[p] and q.y - r < minf(g.p_top[p], g.b_cut[p]):
				hit = true
				break
		if hit:
			break
	DkLevel.trench(dk, from, to, width, power)
	return hit


## 着色器预热（关卡 prewarm 里调）：四边形 / 碎块 / 烟 / 完整楼的 DK 变体各在镜头前摆一帧
func warm(at: Vector3) -> void:
	if dk != null:
		dk.warm(at)


# ---------- 给 Boss 的接口 ----------

## 这圈楼现在的样子：[{"i", "bid", "x0", "z0", "x1", "z1", "base", "top", "style", "cut" 现在的顶高, "alive" 还立着（剩一半以上）}]
func ring_info() -> Array:
	var out: Array = []
	for e: Dictionary in ring:
		var d := e.duplicate()
		var i := int(e["i"])
		d["cut"] = clampf(_cut[i], float(e["base"]), float(e["top"]))
		d["alive"] = _alive(i)
		out.append(d)
	return out


func _alive(i: int) -> bool:
	var e: Dictionary = ring[i]
	var h := float(e["top"]) - float(e["base"])
	return minf(_cut[i], float(e["top"])) - float(e["base"]) >= h * ALIVE_K


## 第 i 栋整栋推倒（从楼脚断）。dir = 往哪边倒（水平方向；零 = 随便）。走 DK 平时的坍塌：下落动画 / 烟 / 碎块 / 震镜头都是它的，
## 同时在塌的太多（FALLS：电脑 12 栋 / 手机 4 / 网页 2）或者离镜头太远时 DK 自己改成直接没了 + 一圈烟。一帧只开塌一栋，多栋会排队
func flatten(i: int, dir: Vector3) -> void:
	if dk == null or i < 0 or i >= ring.size():
		return
	var e: Dictionary = ring[i]
	var b := i + 1
	var base := float(e["base"])
	if _cut[i] <= base + 0.01 or _flat.has(b):
		return
	stats["flattens"] = int(stats["flattens"]) + 1
	var d2 := Vector2(dir.x, dir.z)
	if d2.length() > 0.01:
		# DK 按「这一层打掉的承重偏在哪边」定往哪边倒：先在倒向那一侧的楼脚炸一下
		d2 = d2.normalized()
		var hx := (float(e["x1"]) - float(e["x0"])) * 0.5
		var hz := (float(e["z1"]) - float(e["z0"])) * 0.5
		var k := minf(hx / maxf(absf(d2.x), 0.001), hz / maxf(absf(d2.y), 0.001))
		var at := Vector3((float(e["x0"]) + float(e["x1"])) * 0.5 + d2.x * maxf(k - 2.5, 0.0), base + 2.5, (float(e["z0"]) + float(e["z1"])) * 0.5 + d2.y * maxf(k - 2.5, 0.0))
		dk.blast(at, 4.5, 1.2, Vector3(d2.x, 0.0, d2.y), false)
	_flat[b] = 1


func _process(_dt: float) -> void:
	if _flat.is_empty() or dk == null:
		return
	# 楼脚那一炸可能被 DK 排到后面几帧（一帧里炸得太多）：等它做完再推，倒的方向才对；最多等 8 帧
	for b: int in _flat.keys():
		var w := int(_flat[b])
		if dk.blasts_pending() > 0 and w < 8:
			_flat[b] = w + 1
			continue
		_flat.erase(b)
		var base := float((ring[b - 1] as Dictionary)["base"])
		# DK 没有「指定楼现在塌」的接口：直接往它等着塌的那张表里记一笔（断口 = 楼脚），下一帧起它照平时的流程做
		dk._col_pend[b] = minf(float(dk._col_pend.get(b, 1.0e9)), base)


## 全部复原（Boss 重打）：楼网格的材质换回去、霓虹牌亮回来、DkWorld 整个换新的。没打坏过东西时什么都不做
func reset() -> void:
	if dk != null and g.col_dmg.is_empty() and dk.blasts_pending() == 0 and dk.collapses_pending() == 0 and _flat.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	_flat.clear()
	for e: Array in _intact:
		var mi := e[0] as MeshInstance3D
		if is_instance_valid(mi):
			mi.material_override = e[1]
	var load_k := 1.0
	if dk != null:
		load_k = dk.load_k
		dk.set_process(false)
		remove_child(dk)
		dk.queue_free()
		dk = null
	_cut.fill(1.0e6)
	_gone.fill(0)
	_gone_img.set_data(256, 16, false, Image.FORMAT_R8, _gone)
	_gone_tex.update(_gone_img)
	_attach()
	dk.load_k = load_k
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	stats["resets"] = int(stats["resets"]) + 1
	stats["reset_ms"] = ms
	stats["reset_max_ms"] = maxf(float(stats["reset_max_ms"]), ms)


## 断面 / 室内的余烬色（col = 屏幕上看到的颜色，k = 亮度，0 = 关）。已经画着的四边形、正在往下掉的那段、以后新出的都改
func set_ember(col: Color, k: float) -> void:
	_ember = Vector3(col.r, col.g, col.b)
	_ember_k = k
	if dk == null:
		return
	dk.quad_params["ember"] = _ember
	dk.quad_params["ember_k"] = k
	for n: Node in dk.find_children("*", "MultiMeshInstance3D", true, false):
		var m := (n as MultiMeshInstance3D).material_override as ShaderMaterial
		if m != null and m.shader == SH_QUAD:
			m.set_shader_parameter("ember", _ember)
			m.set_shader_parameter("ember_k", k)


func _on_begin(b: int, cut: float, _anim: bool) -> void:
	var i := b - 1
	if i < 0 or i >= ring.size() + city.size():
		return
	var e: Dictionary = ring[i] if i < ring.size() else city[i - ring.size()]
	stats["collapses"] = int(stats["collapses"]) + 1
	# 楼身上的霓虹牌：塌了（哪怕只塌上半截）整栋的牌子都不画
	var bid := int(e["bid"])
	if bid >= 0 and bid < _gone.size() and _gone[bid] == 0:
		_gone[bid] = 255
		_gone_img.set_data(256, 16, false, Image.FORMAT_R8, _gone)
		_gone_tex.update(_gone_img)
	if i >= ring.size():
		return
	_cut[i] = minf(_cut[i], cut)
	level.emit_signal("dk_collapsed", i, _centre(e, cut), cut, _alive(i))


func _on_end(b: int, cut: float) -> void:
	var i := b - 1
	if i < 0 or i >= ring.size():
		return
	level.emit_signal("dk_settled", i, _centre(ring[i], cut), cut)


## 占地中心、断口那么高（整栋没了 = 地面）
func _centre(e: Dictionary, cut: float) -> Vector3:
	return Vector3((float(e["x0"]) + float(e["x1"])) * 0.5, maxf(cut, float(e["base"])), (float(e["z0"]) + float(e["z1"])) * 0.5)


# ---------- 碰撞（tt_level 在 dk.touched 的列才转进来） ----------

## 屋顶上的机房 / 水箱（烘焙碰撞里比楼顶高出来的那截）：没有体素，楼顶那一块还没挨过打、楼没塌时才算数。没有 = -INF
func _roof_extra(x: float, z: float, p: int) -> float:
	var top := g.p_top[p]
	if g.b_cut[g.p_bld[p]] < top - 0.01:
		return -INF
	var st := data.solid_top(x, z)
	if st <= top + 0.05:
		return -INF
	if g.chunk_ops.has(DkGrid.key(int(floor(x / DkGrid.CS)), int(floor((top - 0.5) / DkGrid.CS)), int(floor(z / DkGrid.CS)))):
		return -INF
	return st


## 底面低于 below 的实心里最高的顶（同 TtData.solid_h）：环形楼的占地里按体素答
func solid_h(x: float, z: float, below: float) -> float:
	var t := g.top_below(x, z, below)
	if is_nan(t):
		return data.solid_h(x, z, below)
	var p := g.part_at(x, z)
	if below > g.p_top[p]:
		t = maxf(t, _roof_extra(x, z, p))
	return t


## 底面不低于 y 的最低实心底（头顶的天花板，同 TtData.solid_ceil）：打穿的楼里头顶的楼板也算
func solid_ceil(x: float, z: float, y: float) -> float:
	var c := data.solid_ceil(x, z, y)
	var t := g.bottom_above(x, z, y)
	return c if is_nan(t) else minf(c, t)


func solid_at(p: Vector3) -> bool:
	var v := g.vox_at(int(floor(p.x)), int(floor(p.y)), int(floor(p.z)))
	if v < 0:
		return data.solid_at(p)
	if v == 1 or p.y < data.terrain(p.x, p.z):
		return true
	var part := g.part_at(p.x, p.z)
	return p.y >= g.p_top[part] and p.y <= _roof_extra(p.x, p.z, part)
