extends SceneTree
## Web 的布局使用小数位置，相切圆角恰好落在同一像素的两侧，需同时测轮廓和三角化。

const Soft := preload("res://scripts/vivid/vk_soft.gd")


func _initialize() -> void:
	var failures := 0
	var invalid := 0
	var total := 0
	for dims: Vector2 in [Vector2(254.0, 51.8778), Vector2(51.8778, 254.0), Vector2(51.8778, 51.8778), Vector2(11.5, 11.5)]:
		for skew: float in [0.0, 0.125, -0.16]:
			for i in 256:
				var origin := Vector2(697.9373, 829.9544) + Vector2(0.17, 0.21) * i
				# 覆盖分辨率缩放后不同的尾数，固定尺寸只能测出重合，未必出现反向交叉。
				var rect := Rect2(origin, dims + Vector2.ONE * (float(i) / 107.0))
				var pts := Soft.rr_base(rect, 999.0, skew, rect.end.y)
				var tri := Geometry2D.triangulate_polygon(pts)
				total += 1
				if tri.size() != (pts.size() - 2) * 3:
					invalid += 1
				var distinct := true
				for j in pts.size():
					if pts[j].distance_squared_to(pts[j - 1]) < 0.000001:
						distinct = false
				if not distinct:
					failures += 1
	# 四边仍有直线时不得随意删点，普通矩形的坐标、顺序和斜切保持一致。
	var normal := Soft.rr_base(Rect2(1.0, 2.0, 94.0, 32.0), 8.0, 0.0, 34.0)
	if normal.size() != 28 or normal[0] != Vector2(1, 10) or normal[7] != Vector2(87, 2):
		failures += 1
	print("PF130 cases=", total + 1, " overlaps=", failures, " invalid=", invalid)
	quit(1 if failures or invalid else 0)
