extends SceneTree
## 直接从本次客户端数据取样，地图作者重烘后不必维护一套写死的楼号和坐标。
## 旧金山已完成重导。只读取内容包里的固定盒，防止动态战损布景被当作完整桥面基线。
const Sf := preload("res://scripts/sfgate/sf_data.gd")
const Ny := preload("res://scripts/nyc/ny_data.gd")
const Tokyo := preload("res://scripts/tokyo_tower/tt_data.gd")
const City := preload("res://scripts/city/city_data.gd")


func _initialize() -> void:
	_run.call_deferred()


func _point(id: String, d: Object, x: float, z: float, y: float) -> void:
	var p := Vector3(x, y, z)
	var h: float = d.height(p.x, p.z)
	var floor_y := maxf(h, d.solid_h(p.x, p.z, maxf(h, p.y) + 1.6))
	var ceiling: float = d.solid_ceil(p.x, p.z, p.y)
	print("PF57 ", JSON.stringify([id, p.x, p.z, p.y, h, floor_y,
			null if is_inf(ceiling) else ceiling, d.solid_at(p)], "", true, true))


func _run() -> void:
	var content := root.get_node("Content")
	for pack in [City.PACK, Ny.PACK, Sf.PACK, Tokyo.PACK]:
		content.ensure(pack)
		if not await content.wait_ready(pack):
			quit(1)
			return
		if pack == City.PACK:
			var c := City.new()
			if not await c.load_all():
				quit(1)
				return
			# 客户端近景地表比服务端移动网格更密，只对照最近镜像和跨缝，地表沿用 PF-57a 的采样证据。
			for f in [-2.75, -0.5, 0.5, 0.99, 3.25]:
				var x: float = f * c.period
				print("PF57 ", JSON.stringify(["city", x, c.wrap1(x)]))
		elif pack == Sf.PACK:
			var d := Sf.new()
			if not d.load_all():
				quit(1)
				return
			# 楼群抽样，桥面和桥墩逐盒核对。坡段两端都取，避免只测中点漏掉坡向反转。
			# 建桥会追加战损布景，先完成与固定表的逐项对照。动态障碍另交同房实图检查。
			var stride := maxi(1, d.box_count() / 40)
			for i in d.box_count():
				if d.bdk[i] > 0 and i % stride != 0:
					continue
				var slope := d.by1a[i] != d.by1b[i]
				for u: float in ([-0.75, 0.75] if slope else [0.0]):
					var x := d.bx[i] + u * d.bhx[i] * d.bc[i]
					var z := d.bz[i] + u * d.bhx[i] * d.bs[i]
					var top := lerpf(d.by1a[i], d.by1b[i], 0.5 + 0.5 * u)
					for y: float in [d.by0[i] - 2.0, (d.by0[i] + top) * 0.5, top + 0.05]:
						_point("sfgate", d, x, z, y)
			for i in 33:
				var x := lerpf(-500.0, 500.0, i / 32.0)
				_point("sfgate", d, x, 0.0, d.height(x, 0.0) + 0.05)
			# 桥上出生跟随桥面中线插值，不能拿分段碰撞盒顶当成完全相同的曲线。
			const Level := preload("res://scripts/sfgate/sf_level.gd")
			var level := Level.new()
			level.data = d
			level.bridge = Level.SfBridge.new()
			level.add_child(level.bridge)
			level.bridge.call("build", d)
			level._pick_spawn()
			var spawn: Vector3 = level.spawn_point()
			print("PF57_SPAWN ", JSON.stringify(["sfgate", spawn.x, spawn.y, spawn.z], "", true, true))
			level.free()
		elif pack == Ny.PACK:
			var d := Ny.new()
			if not d.load_all():
				quit(1)
				return
			for i in range(0, d.box_count(), maxi(1, d.box_count() / 32)):
				var k := i * 6
				var x := (d.bxd[k] + d.bxd[k + 2]) / 2.0
				var z := (d.bxd[k + 1] + d.bxd[k + 3]) / 2.0
				_point("nyc", d, x, z, d.bxd[k + 4] - 2.5)
				_point("nyc", d, x, z, (d.bxd[k + 4] + d.bxd[k + 5]) / 2.0)
			for i in 10:
				var p := d.from_px(Vector2(31.0, lerpf(31.0, d._n - 31.0, i / 9.0)))
				_point("nyc", d, p.x, p.y, d.height(p.x, p.y) + 0.05)
		else:
			var d := Tokyo.new()
			if not d.load_all():
				quit(1)
				return
			for iz in range(-5, 6):
				for ix in range(-5, 6):
					var x := ix * (d.HALF - 20.0) / 5.0
					var z := iz * (d.HALF - 20.0) / 5.0
					_point("tokyo_tower", d, x, z, d.height(x, z) + 0.05)
			# 取真实架空板上、下及板内，避免规则恰好只在空地上通过。
			var count := 0
			for j in range(0, d.c_n - 1, 3):
				for i in range(0, d.c_n - 1, 3):
					var x := i - d.HALF + 0.5
					var z := j - d.HALF + 0.5
					var slab := d.slab_at(x, z)
					if is_finite(slab.x):
						for y in [slab.x - 3.0, (slab.x + slab.y) * 0.5, slab.y + 0.5]:
							_point("tokyo_tower", d, x, z, y)
						count += 1
						break
				if count >= 12:
					break
		content.release(pack)
	print("PF57_DONE")
	quit(0)
