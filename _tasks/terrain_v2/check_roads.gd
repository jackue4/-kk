extends SceneTree
## 2026-12-02 地形重构：路网自检。沿每段路的中线每 2 米取一次 height()（人实际踩的高度），
## 数相邻两点高差 > 2.25 米的地方（走不上去的坎）和泡在水里的点（< 0.5 米）。
## 用法：Godot --headless --path . -s res://_tasks/terrain_v2/check_roads.gd
const BW := preload("res://scripts/block_world.gd")


func _init() -> void:
	var w = BW.new()
	var steps := 0
	var wet := 0
	var total := 0
	var worst := 0.0
	var worst_at := Vector2.ZERO
	var bad: Array = []
	for i in w._rs_a.size():
		var a: Vector2 = w._rs_a[i]
		var d: Vector2 = w._rs_d[i]
		var n := maxi(1, int(d.length() / 2.0))
		var prev := INF
		for k in n + 1:
			var p := a + d * (float(k) / float(n))
			var h: float = w.height(p.x, p.y)
			total += 1
			if h < 0.5:
				wet += 1
				if bad.size() < 12:
					bad.append("泡水 (%.0f, %.0f) h=%.1f" % [p.x, p.y, h])
			if prev != INF:
				var dh := absf(h - prev)
				if dh > 2.25:
					steps += 1
					if bad.size() < 12:
						bad.append("坎 (%.0f, %.0f) 高差 %.1f" % [p.x, p.y, dh])
				if dh > worst:
					worst = dh
					worst_at = p
			prev = h
	print("[roads] 线段 %d 取样 %d：高差 > 2.25 米 %d 处，泡水 %d 处，最大高差 %.2f 米 @ (%.0f, %.0f)" % [w._rs_a.size(), total, steps, wet, worst, worst_at.x, worst_at.y])
	for b: String in bad:
		print("  ", b)
	w.free()
	quit(0)
