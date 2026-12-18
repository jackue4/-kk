extends RefCounted
## SF-02 战损大桥的模型道具库（2026-12-14）：读 `_tasks/sfgate/bake_props.gd` 烘出来的三份文件 ——
##   content/map_sfgate/data/props.json（模型表：每个模型在几何文件里的位置、顶点数、尺寸）、
##   props_geo.bin.gz（几何：float32 的顶点 / 法线 / 图集 UV + int32 索引，一行原生解出来）、
##   props_atlas.bin（图集，WebP 字节，进图时解一次、现生成多级纹理）。
## 模型都已经是「脚底 y = 0、水平居中、车头朝 -z」的静态网格，没有骨骼和动画。
## 用法：`SfModels.mesh("car", tint)` 拿一张带顶点色的网格（同名同色只建一次），关卡里用 SurfaceTool.append_from 按变换合并进大网格，
## 材质用 `SfModels.material()`（整座桥共用一份）。故意不写 class_name：`const SfModels := preload(...)`。

const SfData := preload("res://scripts/sfgate/sf_data.gd")
const SHADER := preload("res://shaders/sfgate/sf_prop.gdshader")

static var _meta := {}
static var _raw := PackedByteArray()
static var _mesh := {}
static var _arr := {}
static var _mat: ShaderMaterial = null
static var _tried := false


## 三份文件都在、读得出来才算有（缺了就退回方块画法，不报错）
static func ready() -> bool:
	if not _tried:
		_tried = true
		var table := SfData.file_path("props.json")
		var geo := SfData.file_path("props_geo.bin.gz")
		if not table.is_empty() and not geo.is_empty() and not SfData.file_path("props_atlas.bin").is_empty():
			var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(table))
			if j is Dictionary and (j as Dictionary).has("models"):
				_raw = FileAccess.get_file_as_bytes(geo).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
				if _raw.size() > 0:
					_meta = (j as Dictionary)["models"]
	return not _meta.is_empty()


static func has(n: String) -> bool:
	return ready() and _meta.has(n)


## 模型的包围盒尺寸（米）：x 宽、y 高、z 长
static func size(n: String) -> Vector3:
	if not has(n):
		return Vector3.ONE
	var s: Array = _meta[n]["size"]
	return Vector3(float(s[0]), float(s[1]), float(s[2]))


static func tris(n: String) -> int:
	return int(_meta[n]["i"]) / 3 if has(n) else 0


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = SHADER
		var im := Image.new()
		if im.load_webp_from_buffer(FileAccess.get_file_as_bytes(SfData.file_path("props_atlas.bin"))) == OK:
			im.generate_mipmaps()
			_mat.set_shader_parameter("atlas", ImageTexture.create_from_image(im))
		_mat.set_shader_parameter("srgb_in", RenderingServer.get_current_rendering_method() != "gl_compatibility")
	return _mat


## 原始数组 [顶点, 法线, UV, 索引]（只解一次）
static func arrays(n: String) -> Array:
	if not _arr.has(n):
		var e: Dictionary = _meta[n]
		var off := int(e["off"])
		var v := int(e["v"])
		var i := int(e["i"])
		var vs := _raw.slice(off, off + v * 12).to_vector3_array()
		var ns := _raw.slice(off + v * 12, off + v * 24).to_vector3_array()
		var uv := _raw.slice(off + v * 24, off + v * 32).to_vector2_array()
		var ix := _raw.slice(off + v * 32, off + v * 32 + i * 4).to_int32_array()
		_arr[n] = [vs, ns, uv, ix]
	return _arr[n]


## 一张带顶点色的网格。tint：rgb 乘到贴图上、a = 保留多少饱和度（见 sf_prop.gdshader）
static func mesh(n: String, tint := Color.WHITE) -> ArrayMesh:
	if not has(n):
		return null
	var key := "%s|%s" % [n, tint.to_html()]
	if not _mesh.has(key):
		var a := arrays(n)
		var cols := PackedColorArray()
		cols.resize((a[0] as PackedVector3Array).size())
		cols.fill(tint)
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = a[0]
		arr[Mesh.ARRAY_NORMAL] = a[1]
		arr[Mesh.ARRAY_TEX_UV] = a[2]
		arr[Mesh.ARRAY_COLOR] = cols
		arr[Mesh.ARRAY_INDEX] = a[3]
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		_mesh[key] = m
	return _mesh[key]


## 关卡的网格合并完以后叫一下：解出来的几何和按颜色缓存的小网格都放掉（材质和图集留着）
static func release() -> void:
	_mesh.clear()
	_arr.clear()
	_raw = PackedByteArray()
	_meta = {}
	_tried = false


static func names() -> PackedStringArray:
	var out: PackedStringArray = []
	if ready():
		for k: String in _meta:
			out.append(k)
	return out
