extends SceneTree
## 万仙乱斗：片段库里有没有非有限数（NaN / INF）。godot --headless --path . --script res://_tasks/brawl/clip_nan.gd

func _fin3(v: Vector3) -> bool:
	return is_finite(v.x) and is_finite(v.y) and is_finite(v.z)


func _init() -> void:
	var r: Resource = load("res://scripts/brawl/brawl_clips.res")
	var bad := 0
	var big := 0
	for c: Dictionary in r.get_meta("clips"):
		var tag := "%s/%s" % [c["id"], c["act"]]
		var P: PackedVector3Array = c["p"]
		var V: PackedVector3Array = c["v"]
		var Y: PackedFloat32Array = c["y"]
		var nb := 0
		var vmax := 0.0
		for i in P.size():
			if not _fin3(P[i]) or not _fin3(V[i]) or not is_finite(Y[i]):
				nb += 1
			else:
				vmax = maxf(vmax, V[i].length())
		for e: Array in c["fx"]:
			if not _fin3(e[2]) or not _fin3(e[3]) or not is_finite(float(e[4])):
				nb += 1
		for h: Array in c["hits"]:
			if not _fin3(h[2]) or not is_finite(float(h[1])):
				nb += 1
		if nb > 0:
			bad += 1
			print("[nan] %s 非有限 %d 处" % [tag, nb])
		if vmax > 150.0:
			big += 1
			print("[nan] %s 速度最大 %.0f" % [tag, vmax])
	print("[nan] 有问题的片段 %d · 速度过大 %d" % [bad, big])
	quit()
