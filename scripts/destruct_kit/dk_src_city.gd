extends RefCounted
## DK 数据源适配：涩谷（scripts/city/city_data.gd）→ DK 的占地栅格 + 部件表。涩谷一栋楼 = 一个部件，只收核心区能拆的楼。
## 故意不写 class_name：用 preload 引用。

const Grid := preload("res://scripts/destruct_kit/dk_grid.gd")


# 联机在关卡加载期间先按行复制已校验的楼号图，只扫描越过核心边界的非核心楼。
# 避免第一发爆点同步扫遍 1152² 格。此处不接管碰撞、不换材质，退出加载立即停止。
static func prepare_room(d: Object, half_m: int, view: Node) -> PackedByteArray:
	var half: int = d.get("half")
	var n: int = d.get("n")
	var bid: PackedByteArray = d.get("bid")
	var core: PackedByteArray = d.get("b_core")
	var box: PackedInt32Array = d.get("b_box")
	var x0 := half - half_m
	var width := 2 * half_m
	var pixels := PackedByteArray()
	if x0 < 0 or x0 + width > n or bid.size() != 2 * n * n:
		return pixels
	var tree := view.get_tree()
	var deadline := Time.get_ticks_usec() + 1800
	for j in width:
		var start := ((j + x0) * n + x0) * 2
		pixels.append_array(bid.slice(start, start + 2 * width))
		if j % 192 == 191 or Time.get_ticks_usec() >= deadline:
			await tree.process_frame
			if not is_instance_valid(view) or not view.is_inside_tree() or view.is_queued_for_deletion():
				return PackedByteArray()
			deadline = Time.get_ticks_usec() + 1800
	for b in range(1, core.size()):
		if core[b] != 0:
			continue
		var left := maxi(0, box[b * 4] - x0)
		var right := mini(width, box[b * 4 + 2] - x0 + 1)
		if left >= right:
			continue
		for j in range(maxi(0, box[b * 4 + 1] - x0), mini(width, box[b * 4 + 3] - x0 + 1)):
			for i in range(left, right):
				var at := (j * width + i) * 2
				if pixels.decode_u16(at) == b:
					pixels.encode_u16(at, 0)
			if Time.get_ticks_usec() >= deadline:
				await tree.process_frame
				if not is_instance_valid(view) or not view.is_inside_tree() or view.is_queued_for_deletion():
					return PackedByteArray()
				deadline = Time.get_ticks_usec() + 1800
	return pixels


## 填 g 的栅格 / 部件表 / 楼表。half_m = 管多大（世界 ±half_m 米）
static func fill(g: Grid, d: Object, half_m: int, prepared := PackedByteArray()) -> void:
	var t0 := Time.get_ticks_msec()
	var n: int = d.get("n")
	var half: int = d.get("half")
	var bid: PackedByteArray = d.get("bid")
	var core: PackedByteArray = d.get("b_core")
	var count: int = d.get("count")
	g.r_x0 = -half_m
	g.r_z0 = -half_m
	g.r_w = half_m * 2
	g.r_h = half_m * 2
	# 只有联机提供预备表，其余入口保持原有逐格过滤。
	if prepared.size() == g.r_w * g.r_h * 2:
		g.raster = prepared
	else:
		g.raster.resize(g.r_w * g.r_h * 2)
		for j in g.r_h:
			var pj := j + g.r_z0 + half
			if pj < 0 or pj >= n:
				continue
			var row := pj * n
			var o := j * g.r_w
			for i in g.r_w:
				var pi := i + g.r_x0 + half
				if pi < 0 or pi >= n:
					continue
				var b := bid.decode_u16((row + pi) * 2)
				if b > 0 and b < count and core[b] == 1:
					g.raster.encode_u16((o + i) << 1, b)
	g.p_base = (d.get("b_base") as PackedFloat32Array).duplicate()
	g.p_top = (d.get("b_top") as PackedFloat32Array).duplicate()
	g.p_floor = (d.get("b_floor") as PackedFloat32Array).duplicate()
	g.p_bld.resize(count)
	for b in count:
		g.p_bld[b] = b
	g.b_top = g.p_top.duplicate()
	var box: PackedInt32Array = d.get("b_box")
	g.b_rect.resize(count * 4)
	for b in count:
		g.b_rect[b * 4] = box[b * 4] - half
		g.b_rect[b * 4 + 1] = box[b * 4 + 1] - half
		g.b_rect[b * 4 + 2] = box[b * 4 + 2] - half
		g.b_rect[b * 4 + 3] = box[b * 4 + 3] - half
	var mx := 0.0
	for b in count:
		if core[b] == 1:
			mx = maxf(mx, g.p_top[b])
	g.cy_min = -2
	g.cy_max = int(ceil(mx / Grid.CS)) + 1
	g.setup()
	print("[dk] 涩谷数据源：栅格 %d×%d、楼 %d、%d ms" % [g.r_w, g.r_h, count, Time.get_ticks_msec() - t0])
