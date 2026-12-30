extends SceneTree
## PF-182：邻块变了只重排一个方向（dk_mesher.gd 的 patch），结果要和整块重排（mesh）逐字相同。
## 随机造一堆体素块，反复改动邻块、隐藏或显示邻块，每次两种做法对一遍，连同记下的分段位置。
## 跑法：Godot --headless --path . -s res://_tasks/perf/pf182_patch_same.gd

const Grid := preload("res://scripts/destruct_kit/dk_grid.gd")
const Mesher := preload("res://scripts/destruct_kit/dk_mesher.gd")


class Loose extends Grid:
	# 没有体素化过的邻块一律当空地，不读地图
	func _col(_x: int, _z: int) -> Array:
		return [PackedInt32Array()]


func _initialize() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 182
	Grid.init_tables()
	var g := Loose.new()
	var shown := {}
	var keys: Array[int] = []
	for x in range(3, 7):
		for y in range(1, 4):
			for z in range(3, 7):
				var k := Grid.key(x, y, z)
				keys.append(k)
				g.mat[k] = _chunk(rng)
				shown[k] = true
	var held := {}
	var ends := {}
	for k in keys:
		held[k] = Mesher.mesh(g, k, shown)
		ends[k] = Mesher.cuts
	var tried := 0
	var bad := 0
	for turn in 6000:
		var k := keys[rng.randi_range(0, keys.size() - 1)]
		var axes := 0
		# 一到三个方向上的邻块变了：改内容，或者隐藏 / 重新显示
		for axis in 3:
			if rng.randf() < 0.45:
				continue
			axes |= 1 << axis
			for side: int in [-1, 1]:
				if rng.randf() < 0.3:
					continue
				var n := Grid.key(Grid.kx(k) + (side if axis == 0 else 0), Grid.ky(k) + (side if axis == 1 else 0), Grid.kz(k) + (side if axis == 2 else 0))
				if not g.mat.has(n):
					continue
				if rng.randf() < 0.3:
					if shown.has(n):
						shown.erase(n)
					else:
						shown[n] = true
				else:
					g.mat[n] = _chunk(rng)
				# 被改的邻块自己、和它周围的块都不再是最新的，用到时整块重排
				for d: Vector3i in [Vector3i.ZERO, Vector3i.LEFT, Vector3i.RIGHT, Vector3i.UP, Vector3i.DOWN, Vector3i.FORWARD, Vector3i.BACK]:
					var m := Grid.key(Grid.kx(n) + d.x, Grid.ky(n) + d.y, Grid.kz(n) + d.z)
					if m != k:
						held.erase(m)
		if axes == 0 or not held.has(k):
			held[k] = Mesher.mesh(g, k, shown)
			ends[k] = Mesher.cuts
			continue
		var fast := Mesher.patch(g, k, shown, held[k], ends[k], axes)
		var fast_ends := Mesher.cuts
		var full := Mesher.mesh(g, k, shown)
		tried += 1
		if fast != full or fast_ends != Mesher.cuts:
			bad += 1
		held[k] = full
		ends[k] = Mesher.cuts
	print("PF182PATCH 对了 %d 次，不一致 %d" % [tried, bad])
	quit(1 if bad > 0 or tried < 500 else 0)


func _chunk(rng: RandomNumberGenerator) -> PackedInt64Array:
	var a := PackedInt64Array()
	a.resize(8 * Grid.LW)
	var mode := rng.randi_range(0, 3)
	for i in a.size():
		var w := (rng.randi() << 32) | rng.randi()
		# 稀、密、整层都来一点
		a[i] = w if mode == 0 else w & ((rng.randi() << 32) | rng.randi()) if mode == 1 else w | ((rng.randi() << 32) | rng.randi()) if mode == 2 else (-1 if rng.randf() < 0.5 else 0)
	return a
