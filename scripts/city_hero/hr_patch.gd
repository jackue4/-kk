extends RefCounted
## HR 涩谷十字路口精品街区 · 数据补丁（_tasks/city_hero/DESIGN.md §5）：数据包载入、樱丘补丁之后，世界搭建之前，在内存里改 CityData。
## 只换画面；玩法数据只动一处（第 4 条：占地栅格贴着看得见的墙收进去），底高 / 顶高、能拆不改。做四件事：
##   1. 核心格子网格里把 hero.bin 头里 kill_bids 那几栋楼的顶点区间（pieces）切掉，后面 pieces 的起点跟着往前挪；
##   2. 摆点表里删掉这些楼的 boards / roof 行（大屏、屋顶小件），追加头里新的 boards 行（大屏照旧走 city_props，塌楼 / 复原现成）；
##   3. 读好的 McData 挂在 CityData 的 meta「hero」上，世界建好以后 hr_build.gd 拿它建精品楼网格；
##   4. 碰撞跟墙（第三轮，负责人 2026-12-17 同意「可以，服务端以后补」）：墙比占地退进 ≥ 0.5 米的格子从楼号栅格里清零、地面离楼距离跟着改（_trim）。
## hero.bin 是 MCH1 容器（scripts/city_machi/mc_data.gd 直接读），_tasks/city_hero/bake_hero.py 烘。
## `-- --city-hero=off` 整个关掉（对比截图、出问题回退）；`--city-hero-file=<名>` 换一份数据（自检用）。没有 hero.bin = 原样，不报错。
## 故意不写 class_name。

const McData := preload("res://scripts/city_machi/mc_data.gd")
const FILE := "hero.bin"
const META := "hero"
const SLICE_US := 3000           # 分帧时每帧最多花这么多（切格子）


static func enabled() -> bool:
	return not OS.get_cmdline_user_args().has("--city-hero=off")


static func file_name() -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--city-hero-file="):
			return a.get_slice("=", 1)
	return FILE


## 返回读好的 McData（没有数据 / 关掉 = null）。tree 不空就分帧（await-able，同 McPatch.apply）
static func apply(d: Object, tree: SceneTree = null) -> McData:
	if not enabled():
		return null
	var t0 := Time.get_ticks_usec()
	var dir: String = d.get("package_dir")
	var path := dir + file_name()
	if not FileAccess.file_exists(path):
		print("[city-hero] 没有 %s：十字路口照原来的楼" % file_name())
		return null
	var hr := McData.new()
	if not hr.open(path):
		push_warning("[city-hero] %s 读不出来，十字路口照原来的楼" % path)
		return null
	var kill := {}
	for k: Variant in hr.head.get("kill_bids", []):
		kill[int(k)] = true
	var rep := {"tiles": 0, "verts": 0, "slow": 0, "boards_old": 0, "roof_old": 0, "boards_new": 0}
	# 1. 核心格子：按 pieces 区间切（PackedArray 切片拼接，不逐顶点循环）
	var ts := Time.get_ticks_usec()
	for t: Dictionary in d.get("tiles"):
		if not bool(t["core"]) or kill.is_empty():
			continue
		var n := _cut_tile(t, kill)
		if n > 0:
			rep["tiles"] += 1
			rep["verts"] += n
		elif n < 0:
			rep["slow"] += 1
			rep["verts"] += -n
		if tree != null and Time.get_ticks_usec() - ts > SLICE_US:
			await tree.process_frame
			ts = Time.get_ticks_usec()
	# 2. 摆点表：删旧楼的大屏 / 屋顶小件，加新的大屏行
	var meta: Variant = d.get("meta")
	var pr: Variant = (meta as Dictionary).get("props") if meta is Dictionary else null
	if pr is Dictionary:
		for k: String in ["boards", "roof"]:
			if not (pr as Dictionary).has(k):
				continue
			var keep: Array = []
			for row: Array in pr[k]:
				if not kill.has(int(row[0])):
					keep.append(row)
			rep[k + "_old"] = (pr[k] as Array).size() - keep.size()
			pr[k] = keep
		var add: Array = hr.head.get("boards", [])
		if not add.is_empty():
			if not (pr as Dictionary).has("boards"):
				pr["boards"] = []
			for row: Variant in add:
				if row is Array and (row as Array).size() >= 10:
					(pr["boards"] as Array).append(row)
					rep["boards_new"] += 1
	# 3. 碰撞跟墙（第三轮）：墙比占地退进 ≥ 0.5 米的格子从楼号栅格里挖掉（碰撞 / DK / 镜头遮挡 / 刷点扫描都跟着看得见的墙）
	var tr := _trim(d, hr)
	rep["trim"] = tr
	d.set_meta(META, hr)
	if not tr.is_empty():
		d.set_meta(META + "_trim", tr)
	if not tr.is_empty():
		print("[city-hero] 碰撞跟墙：挖 %d 格（对不上跳过 %d）、地面离楼距离改 %d 格" % [int(tr.get("cut", 0)), int(tr.get("skip", 0)), int(tr.get("gb", 0))])
	print("[city-hero] 补丁：挖楼 %d 栋（%d 格、%d 顶点，逐三角 %d 格）、旧大屏 %d / 屋顶件 %d 删掉、新大屏 %d、%.1f ms" % [kill.size(), int(rep["tiles"]),
		int(rep["verts"]), int(rep["slow"]), int(rep["boards_old"]), int(rep["roof_old"]), int(rep["boards_new"]), float(Time.get_ticks_usec() - t0) / 1000.0])
	return hr


## hero.bin 的 trim 块（_tasks/city_hero/bake_hero.py trim_pixels / trim_ground，DESIGN「第三轮」）：
##   trim.px = i32 × 2（栅格下标 j·2048+i, 楼号）：那格现在还是这栋楼才清零（别的补丁改过就不动）；
##   trim.gb = i32 × 2（栅格下标, 原值 << 8 | 新值）：地面 B 通道（离楼距离 × 31.8）原值对得上才改（同 ce_patch._fix_clear 的用途）。
## `--city-hero-trim=off` 不挖（对比碰撞用）。返回 {cut, skip, gb}；没有 trim 块 = 空
static func _trim(d: Object, hr: McData) -> Dictionary:
	var tr: Variant = hr.head.get("trim")
	if not tr is Dictionary or not hr.has_block("trim.px") or OS.get_cmdline_user_args().has("--city-hero-trim=off"):
		return {}
	var n := int(d.get("n"))
	if n != int((tr as Dictionary).get("grid", 2048)):
		push_warning("[city-hero] 栅格 %d 和 hero.bin 的 trim（%d）对不上，碰撞照原占地" % [n, int((tr as Dictionary).get("grid", 2048))])
		return {}
	var bid: PackedByteArray = d.get("bid")         # 4.x 的 Packed 数组按引用传：原地改的就是 CityData 里那份
	var px := hr.block("trim.px").to_int32_array()
	var out := {"cut": 0, "skip": 0, "gb": 0, "samples": []}
	var seen := {}
	for i in range(0, px.size() - 1, 2):
		var k := px[i]
		if k < 0 or k >= n * n:
			out["skip"] += 1
			continue
		if bid.decode_u16(k * 2) == px[i + 1]:
			bid.encode_u16(k * 2, 0)
			out["cut"] += 1
			if not seen.has(px[i + 1]) and (out["samples"] as Array).size() < 12:     # 自检（rt_test 1b）用：每栋取一格
				seen[px[i + 1]] = true
				(out["samples"] as Array).append(Vector3i(k % n, k / n, px[i + 1]))
		else:
			out["skip"] += 1
	if int(d.get("ground_stride")) == 4 and hr.has_block("trim.gb"):
		var gr: PackedByteArray = d.get("ground")
		if gr.size() == n * n * 4:
			var gb := hr.block("trim.gb").to_int32_array()
			for i in range(0, gb.size() - 1, 2):
				var o := gb[i] * 4 + 2
				if o >= 2 and o < gr.size() and int(gr[o]) == (gb[i + 1] >> 8) & 255:
					gr[o] = gb[i + 1] & 255
					out["gb"] += 1
	return out


## 一格里切掉这些楼的顶点区间。返回切掉的顶点数（pieces 不对的格子退回逐三角过滤，返回负数）
static func _cut_tile(t: Dictionary, kill: Dictionary) -> int:
	var pcs: PackedInt32Array = t["pieces"]
	var pos: PackedVector3Array = t["pos"]
	var hit := false
	var total := 0
	for i in range(0, pcs.size(), 4):
		total += pcs[i + 3]
		if kill.has(pcs[i + 1]):
			hit = true
	if not hit:
		return 0
	if total != pos.size():
		return -_cut_slow(t, kill)
	# pieces 按起点排好（烘焙时顺序写），保险起见排一遍：[起, 数, 序号]
	var order: Array = []
	for i in range(0, pcs.size(), 4):
		order.append([pcs[i + 2], pcs[i + 3], i])
	order.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]))
	var nrm: PackedVector3Array = t["nrm"]
	var uv2: PackedVector2Array = t["uv2"]
	var np := PackedVector3Array()
	var nn := PackedVector3Array()
	var nu := PackedVector2Array()
	var npc := PackedInt32Array()
	var cut := 0
	var at := 0
	for o: Array in order:
		var s := int(o[0])
		var c := int(o[1])
		var i := int(o[2])
		if s != at:      # 有缝 / 重叠：数据和 pieces 对不上，退回逐三角
			return -_cut_slow(t, kill)
		at = s + c
		if kill.has(pcs[i + 1]):
			cut += c
			continue
		npc.append_array(PackedInt32Array([pcs[i], pcs[i + 1], np.size(), c]))
		np.append_array(pos.slice(s, s + c))
		nn.append_array(nrm.slice(s, s + c))
		nu.append_array(uv2.slice(s, s + c))
	t["pos"] = np
	t["nrm"] = nn
	t["uv2"] = nu
	t["pieces"] = npc
	return cut


## 兜底：按 UV2.x 逐三角丢（同 mc_patch），pieces 跟着重算不了，清空
static func _cut_slow(t: Dictionary, kill: Dictionary) -> int:
	var pos: PackedVector3Array = t["pos"]
	var nrm: PackedVector3Array = t["nrm"]
	var uv: PackedVector2Array = t["uv2"]
	var np := PackedVector3Array()
	var nn := PackedVector3Array()
	var nu := PackedVector2Array()
	var cut := 0
	for i in range(0, pos.size() - 2, 3):
		if kill.has(int(uv[i].x + 0.5)):
			cut += 3
			continue
		for k in 3:
			np.append(pos[i + k])
			nn.append(nrm[i + k])
			nu.append(uv[i + k])
	t["pos"] = np
	t["nrm"] = nn
	t["uv2"] = nu
	t["pieces"] = PackedInt32Array()
	push_warning("[city-hero] 格子 %d,%d 的 pieces 和顶点对不上，逐三角过滤" % [int(t["tx"]), int(t["tz"])])
	return cut
