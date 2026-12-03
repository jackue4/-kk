extends "res://_tasks/promo/shots/d_common.gd"
## 无界面勘景（不录像）：各区域按地形高差排候选，传过去查实心盒子，打印结果

func run() -> void:
	await boot_raid("mulan", 4, "canghong")
	god = true
	for c: Vector2 in [Vector2(887, 32), Vector2(627, -212), Vector2(733, 251), Vector2(736, -60), Vector2(115, -172), Vector2(-755, 28), Vector2(-653, 35)]:
		await tp(on_ground(c.x, c.y), 0.0, 3.0)
		var best := 1.0e9
		var bq := c
		var line := ""
		for dx in range(-3, 4):
			for dz in range(-3, 4):
				var q := c + Vector2(dx * 12.0, dz * 12.0)
				var f := flat_at(q.x, q.y, 18.0)
				var so := solids_near(q.x, q.y, 20.0)
				if f < 3.0 and so < best:
					best = so
					bq = q
		say("around (%.0f, %.0f): solids at center r20=%.1f r34=%.1f | best nearby (%.0f, %.0f) solid=%.1f flat=%.1f y=%.1f" % [c.x, c.y, solids_near(c.x, c.y, 20.0),
				solids_near(c.x, c.y, 34.0), bq.x, bq.y, best, flat_at(bq.x, bq.y, 18.0), ground(bq.x, bq.y)])
