extends SceneTree
## PF-155：主控在工程或模拟副本运行。传 -- --pf155-bake=独立目录 离线生成三张手机图，
## 不传参数时核对两档的实际导入资源。只在自检里读取层图，不给正式取图添加回读。

const ROOT := "res://content/map_shibuya/textures/"
# 横格、竖格、原图单层宽高。每一格单独缩，避免把上一层的边缘混入下一层。
const ARRAYS := {
	"ce_surf": Vector4i(5, 4, 512, 512),
	"mc_surf": Vector4i(7, 4, 512, 512),
	"cl_ground": Vector4i(3, 2, 768, 768),
	"cl_front": Vector4i(4, 4, 1024, 512),
}
const FLAT := ["ce_signs", "mc_sign", "mc_goods", "mc_leaf", "mc_petal", "co_leaf", "co_rock", "co_signs",
	"cl_folk", "cl_tags", "cl_rides", "cl_minis"]
# 工程副本按需验像素。无窗口只复核各层原始编码，不能把结果当成手机的实际显存。
var pixels := OS.get_cmdline_user_args().has("--pf155-pixels")
var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, why: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error("PF155 " + why)
	return ok


func _bake(folder: String) -> void:
	if not _check(not folder.is_empty() and folder.is_absolute_path(), "输出应为独立目录的绝对路径"):
		return
	if not _check(DirAccess.make_dir_recursive_absolute(folder) == OK, "无法创建输出目录"):
		return
	for stem: String in ARRAYS:
		# 店面已经有单独制作的小图，必须保留透明边，不能从 PC 大图再次缩放。
		if stem == "cl_front":
			continue
		var shape: Vector4i = ARRAYS[stem]
		var cell := Vector2i(shape.z, shape.w)
		var grid := Vector2i(shape.x, shape.y)
		var src := Image.load_from_file(ProjectSettings.globalize_path(ROOT + stem + ".webp"))
		if not _check(src != null and src.get_size() == cell * grid, stem + " 源图尺寸"):
			continue
		src.convert(Image.FORMAT_RGB8)
		var size := cell / 2
		var out := Image.create(grid.x * size.x, grid.y * size.y, false, Image.FORMAT_RGB8)
		for row in grid.y:
			for col in grid.x:
				var index := Vector2i(col, row)
				var tile := src.get_region(Rect2i(index * cell, cell))
				tile.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS if stem == "cl_ground" else Image.INTERPOLATE_BILINEAR)
				out.blit_rect(tile, Rect2i(Vector2i.ZERO, size), index * size)
		var path := folder.path_join(stem + "_s.webp")
		# 这里只准备导入源，后续 Basis 才是运行时压缩，不能再引入一次有损编码。
		if _check(out.save_webp(path, false) == OK, path):
			var decoded := Image.load_from_file(path)
			if decoded != null:
				decoded.convert(Image.FORMAT_RGB8)
			_check(decoded != null and decoded.get_data() == out.get_data(), stem + " 无损回读")
			print("PF155 BAKE ", path, " ", out.get_size(), " sha256=", FileAccess.get_sha256(path))


# 4.7.2 的无窗口渲染器不提供数组读回。GSTL 每层和 GST2 共用同一个 load_image_from_file，
# 因此只给该层的完整原始记录添加 GST2 文件头，用引擎自身转码，禁止从源图重编码代替验收。
func _headless_layer(f: FileAccess, array: TextureLayered) -> Image:
	var start := f.get_position()
	var record := f.get_buffer(20)
	if record.size() != 20 or record.decode_u32(0) != 3:
		return null
	var w := record.decode_u16(4)
	var h := record.decode_u16(6)
	var size := record.decode_u32(16)
	if w != array.get_width() or h != array.get_height() or size == 0 or start + 20 + size > f.get_length():
		return null
	var dir := "user://pf155_verify"
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir)) != OK:
		return null
	var path := dir.path_join("layer_%d_%d.ctex" % [OS.get_process_id(), Time.get_ticks_usec()])
	var out := FileAccess.open(path, FileAccess.WRITE)
	if out == null:
		return null
	out.store_buffer("GST2".to_ascii_buffer())
	for value: int in [1, w, h, 1 << 23, 0xffffffff, 0, 0, 0]:
		out.store_32(value)
	out.store_buffer(record)
	out.store_buffer(f.get_buffer(size))
	out.close()
	var single := CompressedTexture2D.new()
	var status := single.load(path)
	var removed := DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if status != OK or removed != OK or single.get_format() != array.get_format():
		return null
	var im := single.get_image()
	if im == null or im.get_size() != Vector2i(w, h) or im.get_mipmap_count() != record.decode_u32(8):
		return null
	return im


# 逐层对照相同坐标。叶片按着色器 0.42，桥景按 0.5，透明像素不计入可见颜色误差。
# 这些误差是样本记录，不代替固定相机的边缘观感验收。
func _pixels(path: String, texture: Resource, cols := 1) -> void:
	var src := Image.load_from_file(ProjectSettings.globalize_path(path))
	if not _check(src != null, path + " 缺少导入源"):
		return
	var threshold := 0.42 if path.ends_with("_leaf.webp") else 0.5
	var array := texture as TextureLayered
	var records: FileAccess
	if array != null and DisplayServer.get_name() == "headless":
		records = FileAccess.open((array as CompressedTexture2DArray).get_load_path(), FileAccess.READ)
		if not _check(records != null and records.get_buffer(4).get_string_from_ascii() == "GSTL"
				and records.get_32() == 1 and records.get_32() == array.get_layers() and records.get_32() == 0,
				path + " 数组文件头异常"):
			return
		records.seek(36)
	var n := 0
	var visible := 0
	var error := 0.0
	var alpha_error := 0.0
	var alpha_changed := 0
	var transparent := 0
	var preserved := 0
	var bytes := 0
	var format := -1
	for layer in (array.get_layers() if array != null else 1):
		var im: Image
		if records != null:
			im = _headless_layer(records, array)
		elif array != null:
			im = array.get_layer_data(layer)
		else:
			im = (texture as Texture2D).get_image()
		if not _check(im != null and not im.is_empty(), path + " 无法回读"):
			return
		format = im.get_format()
		bytes += im.get_data_size()
		if im.is_compressed() and not _check(im.decompress() == OK, path + " 不支持此格式的 CPU 解压"):
			return
		var size := im.get_size()
		var offset := Vector2i(layer % cols, layer / cols) * size
		for y in range(0, size.y, maxi(1, size.y / 64)):
			for x in range(0, size.x, maxi(1, size.x / 64)):
				var a := src.get_pixel(offset.x + x, offset.y + y)
				var b := im.get_pixel(x, y)
				n += 1
				alpha_error += absf(a.a - b.a)
				if (a.a < threshold) != (b.a < threshold):
					alpha_changed += 1
				if a.a < threshold:
					transparent += 1
					if b.a < threshold:
						preserved += 1
				else:
					visible += 1
					error += (absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)) / 3.0
	if records != null:
		_check(records.get_position() == records.get_length(), path + " 数组层记录不完整")
		records.close()
	_check(transparent == 0 or preserved > 0, path + " 透明区域全部丢失")
	print("PF155 PIXELS ", path, " format=", format, " bytes=", bytes, " sampled=", n,
			" rgb_mae=", error / maxi(visible, 1), " alpha_mae=", alpha_error / n,
			" alpha_changes=", alpha_changed, " transparent=", transparent)


func _array(path: String, shape: Vector4i) -> void:
	var t0 := Time.get_ticks_usec()
	var array := ResourceLoader.load(path, "TextureLayered") as TextureLayered
	var elapsed := Time.get_ticks_usec() - t0
	if not _check(array is CompressedTexture2DArray, path + " 不是导入数组"):
		return
	_check(array.get_width() == shape.z and array.get_height() == shape.w
			and array.get_layers() == shape.x * shape.y and array.has_mipmaps(), path + " 层数、宽高或多级纹理")
	if pixels:
		_pixels(path, array, shape.x)
	print("PF155 ARRAY ", path, " layers=", array.get_layers(), " size=", array.get_width(), "x", array.get_height(),
			" format=", array.get_format(), " mip=", array.has_mipmaps(), " load_us=", elapsed)


func _flat(path: String) -> void:
	var t0 := Time.get_ticks_usec()
	var tex := ResourceLoader.load(path, "Texture2D") as CompressedTexture2D
	var elapsed := Time.get_ticks_usec() - t0
	if not _check(tex != null, path + " 导入纹理缺失"):
		return
	# 4.7.2 的 CompressedTexture2D 没有覆盖 has_mipmaps，默认总报 false。
	# 直接核对 GST2 头和首个图像记录，避免用导入参数伪证实际导出层数。
	var f := FileAccess.open(tex.get_load_path(), FileAccess.READ)
	if not _check(f != null and f.get_buffer(4).get_string_from_ascii() == "GST2" and f.get_32() == 1, path + " 纹理头异常"):
		return
	# 只给原尺寸商品图保留有损 WebP，各级在导入时生成，防止扩城包超过 16 MiB。
	f.seek(36)
	var compression := f.get_32()
	_check(compression == (2 if path.ends_with("/mc_goods.webp") else 3), path + " 纹理编码不符")
	f.seek(44)
	var mip := f.get_32()
	f.close()
	_check(mip == int(floor(log(maxi(tex.get_width(), tex.get_height())) / log(2.0))), path + " 多级纹理数量异常")
	if pixels:
		_pixels(path, tex)
	print("PF155 FLAT ", path, " size=", tex.get_size(), " mip=", mip, " format=", tex.get_format(), " load_us=", elapsed)


func _run() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--pf155-bake="):
			_bake(arg.trim_prefix("--pf155-bake="))
			print("PF155 BAKE RESULT checks=%d failures=%d" % [checks, failures])
			quit(0 if failures == 0 else 1)
			return
	_array(ROOT + "cu_skin.png", Vector4i(8, 1, 512, 512))
	for stem: String in ARRAYS:
		var shape: Vector4i = ARRAYS[stem]
		_array(ROOT + stem + ".webp", shape)
		_array(ROOT + stem + "_s.webp", Vector4i(shape.x, shape.y, shape.z / 2, shape.w / 2))
	for stem: String in FLAT:
		_flat(ROOT + stem + ".webp")
	_flat("res://content/map_sfgate/textures/props_atlas.webp")
	print("PF155 RESULT checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)
