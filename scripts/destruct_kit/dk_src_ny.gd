extends RefCounted
## DK 数据源适配：纽约（_tasks/nyc/bake.py 的 dk_write 出的 content/map_nyc/data/dk.bin.gz）→ DK 的占地栅格 + 部件表 + 楼表，
## 外加 GPU 那边要的两张纹理：部件栅格（RG8 = u16 部件号，直接用存盘的字节）、部件表（ny_dk.gdshader 读样式 / 楼脚高 / 楼高）。
## 一个「部件」= 一块同高的屋顶矩形区（普通楼一栋一个，四栋地标按收分一层一个），楼号 / 部件号都是 DK 自己的连续编号（1 起）。
## 故意不写 class_name：用 preload 引用。

const Grid := preload("res://scripts/destruct_kit/dk_grid.gd")


## 填 g；返回 {part_tex, ptab_tex, r0: Vector2i, rsz: Vector2i, parts, blds, ms}；读不到返回空字典
static func fill(g: Grid, path: String) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	if not FileAccess.file_exists(path):
		return {}
	var b := FileAccess.get_file_as_bytes(path).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
	if b.size() < 24:
		return {}
	var x0 := b.decode_s32(0)
	var z0 := b.decode_s32(4)
	var w := b.decode_s32(8)
	var h := b.decode_s32(12)
	var np := b.decode_s32(16) + 1
	var nb := b.decode_s32(20) + 1
	var o := 24
	g.r_x0 = x0
	g.r_z0 = z0
	g.r_w = w
	g.r_h = h
	g.raster = b.slice(o, o + w * h * 2)
	o += w * h * 2
	g.p_base = b.slice(o, o + np * 4).to_float32_array()
	o += np * 4
	g.p_top = b.slice(o, o + np * 4).to_float32_array()
	o += np * 4
	g.p_floor = b.slice(o, o + np * 4).to_float32_array()
	o += np * 4
	g.p_style = b.slice(o, o + np * 4).to_int32_array()
	o += np * 4
	g.p_bld = b.slice(o, o + np * 4).to_int32_array()
	o += np * 4
	g.b_rect = b.slice(o, o + nb * 16).to_int32_array()
	o += nb * 16
	g.b_top = b.slice(o, o + nb * 4).to_float32_array()
	var lo := 1.0e9
	var hi := -1.0e9
	for i in range(1, np):
		lo = minf(lo, g.p_base[i])
		hi = maxf(hi, g.p_top[i])
	g.cy_min = int(floor(lo / Grid.CS))
	g.cy_max = int(ceil(hi / Grid.CS))
	g.setup()
	# 部件表纹理：第 2p 像素 R = 样式、BA = 楼脚高 u16（(高 + 64) × 4；楼脚 = 烘焙的 r_base，比 DK 的 p_base 高 2 米）；第 2p+1 像素 RG = 楼高 u16（× 4）
	var rows := maxi(1, (np * 2 + 255) / 256)
	var tab := PackedByteArray()
	tab.resize(256 * rows * 4)
	for p in np:
		var base := g.p_base[p] + 2.0
		var qb := clampi(int(round((base + 64.0) * 4.0)), 0, 65535)
		var qh := clampi(int(round((g.p_top[p] - base) * 4.0)), 0, 65535)
		var a := p * 8
		tab[a] = g.p_style[p] & 0xFF
		tab[a + 2] = qb & 0xFF
		tab[a + 3] = (qb >> 8) & 0xFF
		tab[a + 4] = qh & 0xFF
		tab[a + 5] = (qh >> 8) & 0xFF
		tab[a + 6] = g.p_bld[p] & 0xFF
		tab[a + 7] = (g.p_bld[p] >> 8) & 0xFF
	var ptab := ImageTexture.create_from_image(Image.create_from_data(256, rows, false, Image.FORMAT_RGBA8, tab))
	var ptex := ImageTexture.create_from_image(Image.create_from_data(w, h, false, Image.FORMAT_RG8, g.raster))
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	print("[dk] 纽约数据源：栅格 %d×%d（x %d z %d）、部件 %d、楼 %d、层 %d..%d、%.0f ms" % [w, h, x0, z0, np - 1, nb - 1, g.cy_min, g.cy_max, ms])
	return {"part_tex": ptex, "ptab_tex": ptab, "r0": Vector2i(x0, z0), "rsz": Vector2i(w, h), "parts": np - 1, "blds": nb - 1, "ms": ms}
