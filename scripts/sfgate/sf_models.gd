extends RefCounted
## SF-02 战损大桥的模型道具库（2026-12-14）：读 `_tasks/sfgate/bake_props.gd` 烘出来的三份文件 ——
##   content/map_sfgate/data/props.json（模型表：每个模型在几何文件里的位置、顶点数、尺寸）、
##   props_geo.bin.gz（几何：float32 的顶点 / 法线 / 图集 UV + int32 索引，一行原生解出来）、
##   textures/props_atlas.webp（PF-155：随包导入多级纹理，进图不再解 WebP 并逐级缩放）。
## 模型都已经是「脚底 y = 0、水平居中、车头朝 -z」的静态网格，没有骨骼和动画。
## 用法：`SfModels.mesh("car", tint)` 拿一张带顶点色的网格（同名同色只建一次），关卡里用 SurfaceTool.append_from 按变换合并进大网格，
## 材质用 `SfModels.material()`（整座桥共用一份）。故意不写 class_name：`const SfModels := preload(...)`。

const SfData := preload("res://scripts/sfgate/sf_data.gd")
const SHADER := preload("res://shaders/sfgate/sf_prop.gdshader")

static var _meta := {}
static var _raw := PackedByteArray()
static var _mesh := {}
static var _arr := {}
# 整图合并后网格与遮罩会继续持有材质。库只记弱引用，防止最后一个场景销毁后仍钉住图集。
static var _material_ref: WeakRef
static var _mat: ShaderMaterial:
	get:
		return _material_ref.get_ref() as ShaderMaterial if _material_ref != null else null
static var _tried := false


const ATLAS := "textures/props_atlas.webp"


# 准备模型表时只查导入路径。离线画廊可以走本地逻辑路径，真实图集留到首批材质时加载。
static func _content() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null("Content") if tree != null else null


static func _has_atlas() -> bool:
	var content := _content()
	return content != null and ResourceLoader.exists(str(content.call("path", SfData.PACK, ATLAS)), "Texture2D")


## 三份文件都在、读得出来才算有（缺了就退回方块画法，不报错）
static func ready() -> bool:
	if not _tried:
		_tried = true
		var table := SfData.file_path("props.json")
		var geo := SfData.file_path("props_geo.bin.gz")
		if not table.is_empty() and not geo.is_empty() and _has_atlas():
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


# 模型的道具号写进 UV2，按源模型顶点数分组，避免合并后被迫用 32 位索引。
static func vertex_count(n: String) -> int:
	return int(_meta[n]["v"]) if has(n) else 0


static func tris(n: String) -> int:
	return int(_meta[n]["i"]) / 3 if has(n) else 0


static func material() -> ShaderMaterial:
	var mat := _mat
	if mat == null:
		mat = ShaderMaterial.new()
		_material_ref = weakref(mat)
		mat.shader = SHADER
		# 图集与其他桥景纹理共享内容包生命周期，不能在每次复建时再上传一份 RGBA 副本。
		var content := _content()
		var atlas: Texture2D
		if content != null and bool(content.call("is_ready", SfData.PACK)):
			atlas = content.call("load_res", SfData.PACK, ATLAS, "Texture2D") as Texture2D
		elif OS.has_feature("editor") and _has_atlas():
			# 单独运行烘焙画廊时没有进图票，只从本地内容目录读已经导入的纹理。
			atlas = ResourceLoader.load(str(content.call("path", SfData.PACK, ATLAS)), "Texture2D") as Texture2D
		mat.set_shader_parameter("atlas", atlas)
		mat.set_shader_parameter("srgb_in", RenderingServer.get_current_rendering_method() != "gl_compatibility")
	return mat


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


# 分帧合并只给当前块备源网格，断线清缓存后也能逐个重建，避免隐式超出提交配额。
static func cached(n: String, tint: Color) -> bool:
	return _mesh.has("%s|%s" % [n, tint.to_html()])


# 最后一次合并后立即放掉临时网格，不与后续块的上传缓冲叠加。
static func drop_source(key: String) -> void:
	_mesh.erase(key)


static func drop_arrays() -> void:
	_arr.clear()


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


## 合并结束只卸下源几何，场景仍能复用正在绘制的材质。取消或换代时主动断开查找，旧网格仍持有自己的遮罩。
static func release(drop_material := false) -> void:
	# 分帧路径由关卡持有已绑定遮罩的材质，静态缓存不能把旧房间的死亡图带到下次进图。
	if drop_material:
		_material_ref = null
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
