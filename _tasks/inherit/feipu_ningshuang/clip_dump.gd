extends SceneTree
## 飞瀑凝霜：把万仙斗法场片段库（scripts/brawl/brawl_clips.res）里飞瀑的画面号（1870~1881）逐条打出来，查有没有离谱的位置 / 方向 / 尺寸。
## godot --headless --path . --script res://_tasks/inherit/feipu_ningshuang/clip_dump.gd

const NAMES := {0: "EAT", 1: "END", 2: "FALL", 3: "LANE", 4: "FROST", 5: "WET", 6: "WALL", 7: "FLOOD", 8: "CURTAIN", 9: "WAVE", 10: "SPLASH", 11: "RAISE"}


func _init() -> void:
	var r: Resource = load("res://scripts/brawl/brawl_clips.res")
	var n := 0
	var worst := {}
	for c: Dictionary in r.get_meta("clips"):
		var inh := str(c.get("inh", c.get("id", "")))
		for e: Array in c["fx"]:
			var k := int(e[1])
			if k < 1870 or k > 1881:
				continue
			n += 1
			var pos: Vector3 = e[2]
			var dir: Vector3 = e[3]
			var roll := float(e[4])
			var kn: String = NAMES.get(k - 1870, str(k))
			var bad := not pos.is_finite() or not dir.is_finite() or pos.length() > 40.0 or dir.length() > 40.0
			var key := kn
			var mag := maxf(pos.length(), dir.length())
			if not worst.has(key) or mag > float(worst[key]):
				worst[key] = mag
			if bad or n <= 400:
				print("[fnclip] %s %-7s t=%.2f 相对位置 %s 方向 %s（%.1f 米）roll %.1f %s" % [str(c.get("act", "")), kn, float(e[0]), str(pos.snappedf(0.1)), str(dir.snappedf(0.1)), dir.length(), roll, "← 离谱" if bad else ""])
	print("[fnclip] 共 %d 条飞瀑画面；各类最大 位置 / 方向长度：%s" % [n, str(worst)])
	quit()
