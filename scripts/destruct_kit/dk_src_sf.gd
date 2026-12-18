extends RefCounted
## DK 数据源适配：旧金山（_tasks/destruct_kit/sf_dk_bake.py 烘的 content/map_sfgate/data/dk.bin.gz）→ DK 的稀疏分块栅格 + 部件表 + 楼表，
## 外加 GPU 那边要的三张纹理（sf_dk.gdshader 用）：
##   dk_tidx：块索引（RG8 = u16，块行 × 块列，值 = 块池里第几块 + 1，0 = 没有楼）
##   dk_atlas：块池拼成的大图（RG8 = u16 部件号；每行 ATLAS_N 块，一块 64 × 64）
##   dk_ptab：部件表（第 2p 像素 RGB = 外墙色、A = 种类；第 2p+1 像素 RG = 楼脚高 u16 ((高 + 64) × 4)、BA = 檐口离楼脚 u16（× 4））
## 楼号 = meta 里的序号 + 1（sf_level 的 i），部件 = 一段同高的楼体（四坡顶的坡面按台阶拆成几个部件）。
## 故意不写 class_name：用 preload 引用。

const Grid := preload("res://scripts/destruct_kit/dk_grid.gd")
const ATLAS_N := 64


## 填 g；wall：楼号 → 外墙色（sf_level 建楼时记的）。返回 {tidx_tex, atlas_tex, ptab_tex, r0, tn, kind, ms}；读不到返回空字典
static func fill(g: Grid, path: String, wall: PackedColorArray) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	if not FileAccess.file_exists(path):
		return {}
	var b := FileAccess.get_file_as_bytes(path).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
	if b.size() < 32:
		return {}
	var x0 := b.decode_s32(0)
	var z0 := b.decode_s32(4)
	var w := b.decode_s32(8)
	var h := b.decode_s32(12)
	var np := b.decode_s32(16) + 1
	var nb := b.decode_s32(20) + 1
	var nt := b.decode_s32(24)
	var o := 32
	g.r_x0 = x0
	g.r_z0 = z0
	g.r_w = w
	g.r_h = h
	g.tiled = true
	var keys := b.slice(o, o + nt * 4).to_int32_array()
	o += nt * 4
	g.r_pool = b.slice(o, o + nt * Grid.RT * Grid.RT * 2)
	o += nt * Grid.RT * Grid.RT * 2
	g.r_tidx.clear()
	for s in nt:
		g.r_tidx[keys[s]] = s
	g.p_base = b.slice(o, o + np * 4).to_float32_array()
	o += np * 4
	g.p_top = b.slice(o, o + np * 4).to_float32_array()
	o += np * 4
	g.p_floor = b.slice(o, o + np * 4).to_float32_array()
	o += np * 4
	g.p_bld = b.slice(o, o + np * 4).to_int32_array()
	o += np * 4
	var p_eave := b.slice(o, o + np * 4).to_float32_array()
	o += np * 4
	var p_kind := b.slice(o, o + np * 4).to_int32_array()
	o += np * 4
	g.p_style = p_kind
	var p_lat := b.slice(o, o + np * 4).to_int32_array()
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
	# 每栋楼的承重格点表（烘焙时数好的；DK 默认第一次判结构时现扫外接框，斜楼 / 大楼一帧好几毫秒）
	# （字典里的 Packed 数组取出来是副本，所以按楼号连续的部件攒成一段再放进去；烘焙时同一栋的部件是连着编号的）
	var q := 1
	while q < np:
		var bl := g.p_bld[q]
		var arr := PackedInt32Array()
		while q < np and g.p_bld[q] == bl:
			if p_lat[q] > 0:
				arr.append(q)
				arr.append(p_lat[q])
			q += 1
		g._bpc[bl] = arr
	# 块索引
	var tw := (w + Grid.RT - 1) / Grid.RT
	var th := (h + Grid.RT - 1) / Grid.RT
	var idx := PackedByteArray()
	idx.resize(tw * th * 2)
	for s in nt:
		var k := keys[s]
		idx.encode_u16((((k >> 16) * tw) + (k & 0xFFFF)) << 1, s + 1)
	var tidx := ImageTexture.create_from_image(Image.create_from_data(tw, th, false, Image.FORMAT_RG8, idx))
	# 块池拼大图：第 s 块在 (s % ATLAS_N, s / ATLAS_N)
	var arows := maxi(1, (nt + ATLAS_N - 1) / ATLAS_N)
	var aw := ATLAS_N * Grid.RT
	var ah := arows * Grid.RT
	var img := Image.create_empty(aw, ah, false, Image.FORMAT_RG8)
	var blk := Grid.RT * Grid.RT * 2
	var rc := Rect2i(0, 0, Grid.RT, Grid.RT)
	for s in nt:
		var one := Image.create_from_data(Grid.RT, Grid.RT, false, Image.FORMAT_RG8, g.r_pool.slice(s * blk, (s + 1) * blk))
		img.blit_rect(one, rc, Vector2i((s % ATLAS_N) * Grid.RT, (s / ATLAS_N) * Grid.RT))
	var atlas := ImageTexture.create_from_image(img)
	# 部件表
	var rows := maxi(1, (np * 2 + 255) / 256)
	var tab := PackedByteArray()
	tab.resize(256 * rows * 4)
	for p in range(1, np):
		var bl := g.p_bld[p]
		var c: Color = wall[bl] if bl < wall.size() else Color(0.92, 0.9, 0.84)
		var base := g.p_base[p] + 2.0
		var qb := clampi(int(round((base + 64.0) * 4.0)), 0, 65535)
		var qe := clampi(int(round((p_eave[p] - base) * 4.0)), 0, 65535)
		var a := p * 8
		tab[a] = clampi(int(round(c.r * 255.0)), 0, 255)
		tab[a + 1] = clampi(int(round(c.g * 255.0)), 0, 255)
		tab[a + 2] = clampi(int(round(c.b * 255.0)), 0, 255)
		tab[a + 3] = p_kind[p] & 0xFF
		tab[a + 4] = qb & 0xFF
		tab[a + 5] = (qb >> 8) & 0xFF
		tab[a + 6] = qe & 0xFF
		tab[a + 7] = (qe >> 8) & 0xFF
	var ptab := ImageTexture.create_from_image(Image.create_from_data(256, rows, false, Image.FORMAT_RGBA8, tab))
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	print("[dk] 旧金山数据源：栅格 %d×%d（x %d z %d）、块 %d、部件 %d、楼 %d、层 %d..%d、%.0f ms" % [w, h, x0, z0, nt, np - 1, nb - 1, g.cy_min, g.cy_max, ms])
	return {"tidx_tex": tidx, "atlas_tex": atlas, "ptab_tex": ptab, "r0": Vector2i(x0, z0), "tn": Vector2i(tw, th), "kind": p_kind, "ms": ms}
