extends SceneTree
## DK-02 旧金山稀疏栅格的微基准（headless，不进关卡）：
##   D:/ugc-ai/tools/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://_tasks/destruct_kit/sf_dk_micro.gd
## 量三件：所有楼的列信息现建（_col，每列 10×10 格查栅格）、part_at 随机查 20 万次、最大 20 栋楼的截断（set_cut，坍塌第二步，必须一帧做完）

const Grid := preload("res://scripts/destruct_kit/dk_grid.gd")
const ContentPack := preload("res://scripts/content/content_pack.gd")
const Src := preload("res://scripts/destruct_kit/dk_src_sf.gd")


func _init() -> void:
	var g := Grid.new()
	var src := Src.fill(g, ContentPack.pack_dir("map_sfgate").path_join("data/dk.bin.gz"), PackedColorArray())
	if src.is_empty():
		print("[sf-micro] 读不到 dk.bin.gz")
		quit()
		return
	var nb := g.b_top.size()
	# 0. 烘好的承重格点表 vs 现扫（_bparts 清掉缓存重算），逐栋比
	var bad := 0
	var t_bp := 0
	var t_bp_max := 0
	for b in range(1, nb):
		var baked: PackedInt32Array = g._bpc.get(b, PackedInt32Array())
		g._bpc.erase(b)
		var tq := Time.get_ticks_usec()
		var fresh := g._bparts(b)
		var dq := Time.get_ticks_usec() - tq
		t_bp += dq
		t_bp_max = maxi(t_bp_max, dq)
		var da := {}
		var db := {}
		for i in range(0, baked.size(), 2):
			da[baked[i]] = baked[i + 1]
		for i in range(0, fresh.size(), 2):
			db[fresh[i]] = fresh[i + 1]
		if da != db:
			bad += 1
			if bad <= 3:
				print("[sf-micro] 楼 %d 烘 %s 现扫 %s" % [b, baked, fresh])
	print("[sf-micro] 承重格点表 烘的 vs 现扫 不一致 %d 栋（共 %d）· 现扫全部 %.1f ms、最慢一栋 %.2f ms" % [bad, nb - 1, float(t_bp) / 1000.0, float(t_bp_max) / 1000.0])
	# 1. 列信息
	var t0 := Time.get_ticks_usec()
	var ncol := 0
	for b in range(1, nb):
		for cx in range(int(floor(float(g.b_rect[b * 4]) / Grid.CS)), int(floor(float(g.b_rect[b * 4 + 2]) / Grid.CS)) + 1):
			for cz in range(int(floor(float(g.b_rect[b * 4 + 1]) / Grid.CS)), int(floor(float(g.b_rect[b * 4 + 3]) / Grid.CS)) + 1):
				if not g.cols.has(g.colk(cx, cz)):
					g._col(cx, cz)
					ncol += 1
	var t_col := Time.get_ticks_usec() - t0
	# 2. part_at
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var xs := PackedFloat32Array()
	var zs := PackedFloat32Array()
	for i in 200000:
		var b := rng.randi_range(1, nb - 1)
		xs.append(rng.randf_range(float(g.b_rect[b * 4]) - 4.0, float(g.b_rect[b * 4 + 2]) + 4.0))
		zs.append(rng.randf_range(float(g.b_rect[b * 4 + 1]) - 4.0, float(g.b_rect[b * 4 + 3]) + 4.0))
	t0 = Time.get_ticks_usec()
	var hit := 0
	for i in 200000:
		if g.part_at(xs[i], zs[i]) > 0:
			hit += 1
	var t_pa := Time.get_ticks_usec() - t0
	# 3. 截断：最大 20 栋（按外接框面积），列信息清空后现建（最坏情况）
	var order: Array = []
	for b in range(1, nb):
		order.append([(g.b_rect[b * 4 + 2] - g.b_rect[b * 4]) * (g.b_rect[b * 4 + 3] - g.b_rect[b * 4 + 1]), b])
	order.sort()
	order.reverse()
	g.cols.clear()
	var worst := 0
	var sum := 0
	var prep_sum := 0
	for i in 20:
		var b: int = order[i][1]
		var base := g.b_top[b] * 0.5
		var tp := Time.get_ticks_usec()
		while not g.prep_cols(b, 1500):
			pass
		prep_sum += Time.get_ticks_usec() - tp
		var t1 := Time.get_ticks_usec()
		g.set_cut(b, base)
		var dt := Time.get_ticks_usec() - t1
		worst = maxi(worst, dt)
		sum += dt
	print("[sf-micro] 列信息现建 %d 列 %.1f ms（每列 %.1f µs）· part_at 20 万次 %.1f ms（每次 %.2f µs，命中 %d）· 最大 20 栋截断（先分帧建好列信息 均 %.1f ms）均 %.2f / 最大 %.2f ms" % [
		ncol, float(t_col) / 1000.0, float(t_col) / float(maxi(ncol, 1)), float(t_pa) / 1000.0, float(t_pa) / 200000.0, hit, float(prep_sum) / 20000.0, float(sum) / 20000.0, float(worst) / 1000.0])
	quit()
