extends RefCounted
## 记录真实播放器和内容票。只在主控取完场景首窗后观察，不能帮游戏请求乐曲或推进淡入。
const Director := preload("res://scripts/audio_director.gd")


static func run(main: Node, lv: Node, tree: SceneTree) -> Dictionary:
	var d := main.get_node_or_null("AudioDirector") as Director
	if d == null or not d.enabled or not d._bgm_stream or d._packs == null:
		return {"valid": false, "reason": "需要启用流式背景音乐"}
	var first := [d.track, d._pending]
	var start := Time.get_ticks_msec()
	var peak := 0
	var silent := 0
	var valid := true
	var active := 0
	# 进图完毕也可能正在等弱网音乐。记录等待期间旧曲是否仍在播放，以及切图后有没有多留一份票。
	while true:
		active = 0
		for i in d._pl.size():
			var p := d._pl[i]
			if p.playing:
				active += 1
				valid = valid and p.playback_type == AudioServer.PLAYBACK_TYPE_STREAM and p.stream is AudioStreamMP3 and (p.stream as AudioStreamMP3).loop
		peak = maxi(peak, active)
		if active == 0:
			silent += 1
		if (d._pending.is_empty() and active == 1 and d._pl[d._cur].volume_db > -30.0) or Time.get_ticks_msec() - start > 5500:
			break
		await tree.process_frame
		if not is_instance_valid(d) or d.get_tree() != tree or main.get("level") != lv:
			return {"valid": false, "reason": "场景已切换"}
	var refs := {}
	var failed := []
	for key: String in Director.TRACKS:
		var pack: String = Director.TRACKS[key]
		var n := d._packs.refcount(pack)
		if n > 0:
			refs[key] = n
		if not d._packs.get_failure(pack).is_empty():
			failed.append(key)
		valid = valid and n == d._playing.count(key) + int(d._pending == key)
	var fallback := lv != null and OS.get_cmdline_user_args().has("--mr-pf163-fallback")
	var in_hub := Director.LOBBY.has(d.track)
	if fallback:
		valid = valid and in_hub and (not d._pending.is_empty() or not failed.is_empty())
	else:
		valid = valid and in_hub == (lv == null) and d._pending.is_empty()
	valid = valid and active == 1 and peak <= 2 and silent == 0 and d._playing[d._cur] == d.track
	return {"valid": valid, "first": first, "track": d.track, "peak": peak, "silent": silent,
			"refs": refs, "failed": failed, "pending": d._pending, "switches": d.switches.slice(-8),
			"position": d._pl[d._cur].get_playback_position(), "wait_ms": Time.get_ticks_msec() - start}
