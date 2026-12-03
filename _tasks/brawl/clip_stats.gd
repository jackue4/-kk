extends SceneTree
## 万仙乱斗：片段库统计（每种动作的时长 / 命中次数 / 单位合计 / 有画面的条数）。
## godot --headless --path . --script res://_tasks/brawl/clip_stats.gd

func _init() -> void:
	var r: Resource = load("res://scripts/brawl/brawl_clips.res")
	var acc := {}
	for c: Dictionary in r.get_meta("clips"):
		var a := str(c["act"])
		if not acc.has(a):
			acc[a] = {"n": 0, "dur": 0.0, "hits": 0, "units": 0.0, "fx": 0, "zero": 0, "kb": 0.0}
		var s: Dictionary = acc[a]
		s["n"] = int(s["n"]) + 1
		s["dur"] = float(s["dur"]) + float(c["dur"])
		var hs: Array = c["hits"]
		s["hits"] = int(s["hits"]) + hs.size()
		if hs.is_empty():
			s["zero"] = int(s["zero"]) + 1
		for h: Array in hs:
			s["units"] = float(s["units"]) + float(h[1])
			s["kb"] = float(s["kb"]) + float(h[3])
		s["fx"] = int(s["fx"]) + (c["fx"] as Array).size()
	for a: String in acc.keys():
		var s: Dictionary = acc[a]
		var n := float(s["n"])
		print("[stats] %-6s 条 %2d · 平均时长 %.2fs · 平均命中 %.1f 下 · 平均单位合计 %.2f · 每下 %.2f · 平均击退 %.1f · 没命中 %d 条 · 画面 %.1f 个" % [
				a, int(n), float(s["dur"]) / n, float(s["hits"]) / n, float(s["units"]) / n,
				float(s["units"]) / maxf(float(s["hits"]), 1.0), float(s["kb"]) / maxf(float(s["hits"]), 1.0), int(s["zero"]), float(s["fx"]) / n])
	quit()
