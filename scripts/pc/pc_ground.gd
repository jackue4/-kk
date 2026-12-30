extends Node
## PF-184：涩谷地面在 Windows 原生客户端（Forward+）上的整理。画面不变。故意不写 class_name。
## 原着色器一份管全城：站前花坛、樱丘坡道、商店街、外城大道的画法都在里面。站在十字路口，这些段一段也走不到，
## GTX 1050 Ti 上照样每帧多花三四毫秒（寄存器按最坏的那支留，同时在算的像素就少）。
## 建好场以后：不再变的开关写成常量（pc_bake.gd），每块地只带自己范围里有的段落；大尺度噪声改查一张随机格点图。
## 之后还会变的参数（时辰、雨、破坏）照旧只写 world.mat_ground，这里每帧画之前抄给拆出来的几份。

const Bake := preload("res://scripts/pc/pc_bake.gd")
const FIXED := ["fitted", "gmap_rgba", "hb_stock", "paint_on", "hb_grain_on", "walk_lane_on",
		"hb_gardens_on", "hb_bloom_on", "hb_center_on", "srgb_in", "half_n", "n_px", "period", "paint_cell", "paint_span", "paint_grid", "paint_w",
		"paint_far", "paint_sz0", "paint_sz1", "paint_sz2", "paint_sz3", "walk_rect", "hb_lod"]
const LIVE: Array[StringName] = [&"spill", &"pave_dim", &"hb_rain", &"hb_beam", &"hb_strength", &"hb_cuts", &"hb_limits"]

var mat: ShaderMaterial
var kin: Array[ShaderMaterial] = []
var _last: Array = []
var _src: Shader
var _whole: Shader
var _tiles := {}


## 载入一开始就让后台线程算随机格点图，返回值交给 start()
static func begin() -> Array:
	return Bake.grid_begin() if Bake.on() else []


## world 的地面都建完、材质参数都给完再调；黑幕盖着的时候做，新着色器要现编
static func start(world: Node, noise: Array) -> void:
	if noise.is_empty():
		return
	var grid := Bake.grid_finish(noise)
	var m := world.get("mat_ground") as ShaderMaterial
	if m == null or m.shader == null or m.shader.resource_path.get_file() != "city_ground.gdshader" or world.has_node(^"PcGround"):
		return
	var me: Node = (load("res://scripts/pc/pc_ground.gd") as GDScript).new()
	me.name = "PcGround"
	me.set("mat", m)
	world.add_child(me)
	me.call("split", grid)


func split(grid: Texture2D) -> void:
	var t0 := Time.get_ticks_usec()
	_src = mat.shader
	mat.set_shader_parameter("noise_grid", grid)
	var code := Bake.text(_src, mat, FIXED)
	if code.is_empty():
		return
	var beds := _beds()
	var t1 := Time.get_ticks_usec()
	var made := {}
	var n := 0
	for ch: Node in get_parent().get_children():
		var mi := ch as MeshInstance3D
		if mi == null or mi.mesh == null or mi.material_override != null or mi.mesh.get_surface_count() != 1 or mi.mesh.surface_get_material(0) != mat:
			continue
		var box := mi.transform * mi.mesh.get_aabb()
		var less := cuts(Rect2(box.position.x, box.position.z, box.size.x, box.size.z).grow(1.0), beds)
		var key := " ".join(less)
		if not made.has(key):
			var one := mat.duplicate() as ShaderMaterial
			one.shader = Bake.build(code, ["GND_PC", "GND_GRID"] + less)
			one.set_shader_parameter("noise_grid", grid)      # 原着色器里没有这一项，duplicate() 不带它
			made[key] = one
			kin.append(one)
		mi.material_override = made[key]
		_tiles[mi] = made[key]
		n += 1
	# 循环世界的邻格几块并成一张大网格，什么都可能有，只省开关
	_whole = Bake.build(code, ["GND_PC", "GND_GRID"])
	mat.shader = _whole
	RenderingServer.frame_pre_draw.connect(_pass_on)
	print("[pc-ground] %d 块地，%d 份着色器，%.0f ms（拼源码 %.0f）" % [n, made.size() + 1, float(Time.get_ticks_usec() - t0) / 1000.0, float(t1 - t0) / 1000.0])
	if OS.get_cmdline_user_args().has("--pc-ground-log"):
		for key: String in made:
			print("[pc-ground] %d 块：%s" % [_tiles.values().count(made[key]), key])


## 量具用：换回原来那份 / 换成整理过的（_tasks/perf/pf184_var.gd 逐像素比）
func use(tidy: bool) -> void:
	for mi: MeshInstance3D in _tiles:
		mi.material_override = _tiles[mi] if tidy else null
	mat.shader = _whole if tidy else _src


func _exit_tree() -> void:
	if RenderingServer.frame_pre_draw.is_connected(_pass_on):
		RenderingServer.frame_pre_draw.disconnect(_pass_on)


func _pass_on() -> void:
	var now: Array = []
	for nm: StringName in LIVE:
		now.append(mat.get_shader_parameter(nm))
	if now == _last:
		return
	for i in LIVE.size():
		if _last.is_empty() or now[i] != _last[i]:
			for m: ShaderMaterial in kin:
				m.set_shader_parameter(LIVE[i], now[i])
	_last = now


## 花坛在哪几个 120 米街区里：hb_gardens 图的头 16 行就是这张表
func _beds() -> Array[Rect2]:
	var out: Array[Rect2] = []
	var tex := mat.get_shader_parameter("hb_gardens") as Texture2D
	if tex == null:
		return out
	var img := tex.get_image()
	if img == null or (img.is_compressed() and img.decompress() != OK):
		return [Rect2(-4096.0, -4096.0, 8192.0, 8192.0)]
	for j in 16:
		for i in 16:
			if img.get_pixel(i, j).r8 > 0:
				out.append(Rect2((float(i) - 8.0) * 120.0, (float(j) - 8.0) * 120.0, 120.0, 120.0))
	return out


## 这块地上肯定没有的段落。范围和 city_ground.gdshader 里的判断对应，改了那边要跟着改
func cuts(r: Rect2, beds: Array[Rect2]) -> Array[String]:
	var out: Array[String] = []
	if not beds.any(func(b: Rect2) -> bool: return b.intersects(r)):
		out.append("GND_NO_GARDEN")
	if not Rect2(50.0, -244.0, 81.0, 238.0).intersects(r):
		out.append("GND_NO_RIDGE")
	var walk: Variant = mat.get_shader_parameter("walk_rect")
	var w: Vector4 = walk if walk is Vector4 else Vector4(86.0, 6.0, 28.0, 56.0)
	if not Rect2(w.x, -w.y - w.w, w.z, w.w).intersects(r):
		out.append("GND_NO_STREET")
	var far := Vector2(maxf(absf(r.position.x), absf(r.end.x)), maxf(absf(r.position.y), absf(r.end.y)))
	if far.length_squared() < 78000.0:
		out.append("GND_NO_BLVD")
	return out
