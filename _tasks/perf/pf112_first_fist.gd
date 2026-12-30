extends SceneTree
## N-32 只量正式本机首段刺拳的姿势与声音。主场景、玩家和空战控制器不进树，
## 避免连房、登录、收发输入或触发战斗。只有独立音频容器进树，以便确实经过音效加载与播放。
const SRC := "res://scripts/"
const REGISTRY := SRC + "inherit/inherit_registry.gd"


func _initialize() -> void:
	_measure.call_deferred()


func _snapshot(poses: Variant, sound: Variant) -> Dictionary:
	# 不遍历目录或主动加载传承。只观察生产缓存，避免测量自己把首拳变成复放。
	return {"seq": poses._seqs.has("zy1"), "packs": poses._packs_all.size(),
		"registry": ResourceLoader.has_cached(REGISTRY), "bank": sound._bank.size(),
		"since_ms": int(sound.call("since", "whoosh_fist")), "swing": sound._bank.has("whoosh_fist"), "plays": int(sound.counts.get("whoosh_fist", 0))}


func _measure() -> void:
	# 首次载入主脚本与进场后的动作要分开计时。预载的技能脚本本来就不是首次出拳才读。
	var start := Time.get_ticks_usec()
	var entry := load(SRC + "main.gd") as GDScript
	var load_us := Time.get_ticks_usec() - start
	if entry == null:
		quit(2)
		return
	var poses: Variant = load(SRC + "combat_poses.gd") as GDScript
	var sound: Variant = load(SRC + "sfx.gd") as GDScript
	var player_script: Variant = load(SRC + "player.gd") as GDScript
	var sync_script: Variant = load(SRC + "net_v2/sync.gd") as GDScript
	var defs: Variant = load(SRC + "hero_defs.gd") as GDScript
	var m: Node3D = entry.new()
	var actor: CharacterBody3D = player_script.new()
	var air: Node = (load(SRC + "air_melee.gd") as GDScript).new()
	var body: Node3D = (load(SRC + "voxel_hero.gd") as GDScript).new()
	var rig: RefCounted = (load(SRC + "fighter_rig.gd") as GDScript).new(body, Node3D.new(), 1.0, 0.0, 1.0)
	m.add_child(actor)
	actor.add_child(air)
	actor.add_child(body)
	m.set("player", actor)
	actor.set("air", air)
	actor.set("st", player_script.St.AIR)
	air.set("player", actor)
	air.set("rig", rig)
	air.call("apply_hero", defs.HEROES["yujian"])
	var audio := Node.new()
	root.add_child(audio)
	sound.root = audio
	var args := OS.get_cmdline_user_args()
	print("PF112 FIRST entry_load_us=", load_us, " kit_cached=", ResourceLoader.has_cached(SRC + "heroes/kit_zhenyue.gd"),
		" desktop_audio=", not sound.web_lazy, " initial=", _snapshot(poses, sound))
	# 两个开关只作独立进程的归因对照，保留预先消耗的全部时间，不能计作首拳优化。
	if args.has("--pf112-bank"):
		start = Time.get_ticks_usec()
		sound.call("ensure")
		print("PF112 FIRST ensure_us=", Time.get_ticks_usec() - start)
	if args.has("--pf112-packs"):
		start = Time.get_ticks_usec()
		var packs: Array = poses.call("_all_packs")
		print("PF112 FIRST packs_us=", Time.get_ticks_usec() - start, " packs=", packs.size())
	var ok := not bool(poses._seqs.has("zy1"))
	for attempt in [1, 2]:
		# 冷载长帧可能在下一次更新就把场景计时器扣完，声音按真实毫秒去重。
		# 使用正式的 since 等待超过 30 ms，保留两次都必须真正播放的断言。
		while int(sound.call("since", "whoosh_fist")) < 50:
			await process_frame
		await process_frame
		var before := _snapshot(poses, sound)
		var count := int(rig.get("play_n"))
		start = Time.get_ticks_usec()
		var row: Dictionary = m.call("_room_pose", "zy1")
		var pose_end := Time.get_ticks_usec()
		m.call("_room_attack_fx", sync_script.ATTACK_FIST, Vector3.ZERO, Vector3.FORWARD, 0.0)
		var audio_end := Time.get_ticks_usec()
		await process_frame
		var frame_us := Time.get_ticks_usec() - start
		var after := _snapshot(poses, sound)
		ok = ok and row.get("seq") == "zy1" and rig.get("last_name") == "zy1" and int(rig.get("play_n")) == count + 1
		ok = ok and after.seq and after.plays == before.plays + 1 and after.swing
		print("PF112 FIRST n=", attempt, " pose_us=", pose_end - start, " audio_us=", audio_end - pose_end,
			" sync_us=", audio_end - start, " frame_us=", frame_us, " before=", before, " after=", after)
	# 第二次采样结束后才观察本夹具的播放实例。直接 stop 只安排混音线程淡出，两帧内未必已释放。
	var pending := _audio_refs(audio)
	var wait_start := Time.get_ticks_msec()
	while _live_audio(pending) > 0 and Time.get_ticks_msec() - wait_start < 5000:
		await process_frame
	var left := _live_audio(pending)
	print("PF112 FIRST cleanup tracked=", pending.size(), " pending=", left, " wait_ms=", Time.get_ticks_msec() - wait_start)
	if left > 0:
		# 混音线程未推进时也必须结束自检并报错，不能用强制停播伪装自然回收成功。
		push_error("PF112 FIRST 等待播放自然结束超时，尚存 %d 个播放实例" % left)
		ok = false
	for child: Node in audio.get_children():
		if child is AudioStreamPlayer:
			(child as AudioStreamPlayer).stream = null
	sound.root = null
	audio.free()
	m.free()
	await process_frame
	await process_frame
	print("PF112 FIRST ok=", ok)
	quit(0 if ok else 1)


# 用弱引用同时覆盖播放器和混音线程的持有期，不碰音效库、共享资源缓存或其他音频节点。
# 取引用与计数都在同步函数中完成，避免协程跨帧保留本应释放的临时强引用。
func _audio_refs(audio: Node) -> Array[WeakRef]:
	var refs: Array[WeakRef] = []
	for child: Node in audio.get_children():
		if child is AudioStreamPlayer and child.has_stream_playback():
			refs.append(weakref(child.get_stream_playback()))
	return refs


func _live_audio(refs: Array[WeakRef]) -> int:
	var count := 0
	for item: WeakRef in refs:
		if item.get_ref() != null:
			count += 1
	return count
