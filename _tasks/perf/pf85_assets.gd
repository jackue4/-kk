extends SceneTree
## PF-85 资源清单。按导入资源时长估算网页双声道浮点采样成本，和页面实测的 top20 对照。

const Director := preload("res://scripts/audio_director.gd")
const Packs := preload("res://scripts/content/content.gd")
const DIRS := ["res://assets/audio/sfx", "res://assets/audio/sfx/fajue", "res://assets/audio/inherit", "res://assets/audio/bgm"]


func _initialize() -> void:
	var rate := 48000
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--rate="):
			rate = int(arg.trim_prefix("--rate="))
	if rate <= 0:
		print("PF85 RESULT 资源清单失败：采样率必须大于 0")
		quit(2)
		return
	# Web 驱动按浏览器混音率解码成两声道，源文件的采样率和声道不能直接用于预算。
	var rows: Array[Dictionary] = []
	var missing: Array[String] = []
	var total := 0
	for dir: String in DIRS:
		for name: String in DirAccess.get_files_at(dir):
			if name.get_extension() not in ["mp3", "wav", "ogg"]:
				continue
			var path := dir.path_join(name)
			var stream := load(path) as AudioStream if ResourceLoader.exists(path) else null
			if stream == null:
				missing.append(path)
				continue
			var seconds := stream.get_length()
			var bytes := int(rate * seconds) * 2 * 4
			rows.append({"path": path, "seconds": seconds, "bytes": bytes})
			total += bytes
	# 按播放器的实际清单逐包读取。只统计时长，不同时持有六首曲目的压缩资源。
	var packs := Packs.new()
	root.add_child(packs)
	for key: String in Director.TRACKS:
		var pack: String = Director.TRACKS[key]
		var rel := "audio/%s.mp3" % key
		var path := packs.path(pack, rel)
		packs.ensure(pack)
		if not await packs.wait_ready(pack):
			missing.append(path)
			continue
		var stream := packs.load_res(pack, rel) as AudioStreamMP3
		if stream == null:
			missing.append(path)
		else:
			var seconds := stream.get_length()
			var bytes := int(rate * seconds) * 2 * 4
			rows.append({"path": path, "seconds": seconds, "bytes": bytes})
			total += bytes
		packs.release(pack)
	packs.free()
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.bytes == b.bytes:
			return String(a.path) < String(b.path)
		return int(a.bytes) > int(b.bytes))
	print("PF85 ASSETS ", JSON.stringify(rows))
	# 末行保留统一结果标志，便于主控脚本收集排行与无法读取的条目。
	var effects := rows.filter(func(row: Dictionary) -> bool:
		return not String(row.path).begins_with("res://assets/audio/bgm/") and not String(row.path).begins_with("res://content/common_bgm_"))
	var summary := {"count": rows.size(), "rate": rate, "estimated_bytes": total,
			"missing": missing, "top20_sfx": effects.slice(0, 20)}
	print("PF85 RESULT ", JSON.stringify(summary))
	quit(0 if missing.is_empty() and not rows.is_empty() else 1)
