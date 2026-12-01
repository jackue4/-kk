extends "res://scripts/xiu_map_selftest.gd"
## 2026-11-27：新图点小地图 = 神识一扫（不再开大地图），按住半秒 = 大地图。跑法：
## Godot --headless --path . -s res://_tasks/decouple/t_maps/maps_run.gd -- --qa-maps=desert|lab --qa-probe=tap_probe

func _run() -> void:
	await wait(1.5)
	player = m.get("player")
	cam = m.get("cam")
	keep = true
	if await enter(3):
		await wait(1.0)
		var mm: Control = (mgr.get("hud") as Object).get("minimap")
		var ss: Node = mgr.get("shenshi")
		var n0 := int(ss.scans)
		mm.call("_press", 1)
		await frames(3)
		mm.call("_release", 1)
		await frames(3)
		check("点小地图 → 神识一扫", int(ss.scans) == n0 + 1 and not bool(level.call("big_map_open")),
				"扫了 %d 次，大地图开着 %s" % [int(ss.scans) - n0, level.call("big_map_open")])
		var n1 := int(ss.scans)
		mm.call("_press", 1)
		await wait(0.7)
		mm.call("_release", 1)
		await frames(3)
		check("按住小地图 → 大地图", bool(level.call("big_map_open")) and int(ss.scans) == n1,
				"大地图开着 %s，多扫了 %d 次" % [level.call("big_map_open"), int(ss.scans) - n1])
		level.call("close_big_map")
		await frames(3)
		ss.set("cd_left", 0.0)      # 跳过神识冷却
		var n2 := int(ss.scans)
		mm.call("_press", 1)
		await frames(3)
		mm.call("_release", 1)
		await frames(3)
		check("关掉大地图后再点 → 神识", int(ss.scans) == n2 + 1 and not bool(level.call("big_map_open")), "扫了 %d 次" % (int(ss.scans) - n2))
	say("总计 失败 %d 项（通过 %d 项）" % [fails, passes])
	get_tree().quit(0 if fails == 0 else 1)
