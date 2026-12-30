extends SceneTree
## 只拦在本地票据的准备阶段。就绪后走实际清单、MP3、播放与退场，不改全局 Content 或玩家数据。
const Packs := preload("res://scripts/content/content.gd")
const Director := preload("res://scripts/audio_director.gd")
var errors := []
var peak := 0
var checks := 0


class Delayed extends Packs:
	var waiting: Array[Ticket] = []
	var jobs := 0

	func _prepare_local(ticket: Ticket, _ancestors: PackedStringArray) -> void:
		waiting.append(ticket)
		jobs += 1

	func finish(fail := false) -> void:
		var ticket: Ticket = waiting.pop_front()
		if not _current(ticket):
			return
		if fail:
			# 模拟下载器已耗尽重试。沿用正式失败回滚，不向引擎提交人为的错误日志。
			_failures[ticket.id] = "测试断网"
			ticket.phase = Stage.FAILED
			_end_ticket(ticket, "测试断网")
		else:
			super._prepare_local(ticket, PackedStringArray())


class Host extends Node:
	var _level_id := "city"
	var _key := "draw"
	var hub: Node


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, tag: String) -> void:
	checks += 1
	if not ok:
		errors.append(tag)


func _expect(d: Director, k: String) -> void:
	var count := 0
	for i in 2:
		var p := d._pl[i]
		if p.playing:
			count += 1
			_check(p.stream is AudioStreamMP3 and (p.stream as AudioStreamMP3).loop and p.playback_type == AudioServer.PLAYBACK_TYPE_STREAM, k + " 循环")
			_check(d._playing.count(d._playing[i]) == 1, k + " 叠音")
	peak = maxi(peak, count)
	_check(count > 0 and count <= 2 and d.track == k and d._playing[d._cur] == k and d._pl[d._cur].playing, k + " 播放")
	for key: String in Director.TRACKS:
		var pack: String = Director.TRACKS[key]
		_check(d._packs.refcount(pack) == d._playing.count(key) + int(d._pending == key), k + " 引用 " + key)
		_check(d._packs.held_count(pack) == d._playing.count(key), k + " 资源 " + key)


func _run() -> void:
	var h := Host.new()
	root.add_child(h)
	var d := Director.new()
	root.add_child(d)
	d.main = h
	d.set_process(false)
	d.enabled = true
	var c := Delayed.new()
	root.add_child(c)
	d._packs = c
	# 直入场景时先有大厅兜底。多次轮询只取一张票，不得改播放记录。
	for i in 30:
		d.play_track("explore")
		d._tick_music(0.1)
	_expect(d, "hub")
	_check(c.jobs == 1 and d.switches.size() == 1, "直入重复")
	c.finish()
	d.play_track("explore")
	_expect(d, "explore")
	d._tick_music(3.0)
	d.play_track("battle")
	c.finish(true)
	d.play_track("battle")
	for i in 20:
		d._time += 0.1
		d.play_track("battle")
	_expect(d, "explore")
	_check(c.jobs == 2 and d._pending.is_empty(), "失败重试过密")
	d._time += 16.0
	d.play_track("battle")
	c.finish()
	d.play_track("battle")
	_expect(d, "battle")
	var jobs := c.jobs
	d.play_track("explore")
	_expect(d, "explore")
	_check(c.jobs == jobs, "交叉期重复取票")
	d._tick_music(3.0)
	d.play_track("hub_night")
	d._tick_music(3.0)
	_expect(d, "hub_night")
	# 抽卡关闭、重开同一曲。旧票晚到时新票尚未完成，不能借旧结果开播。
	h.add_to_group("inherit_ui")
	d.play_track(d._want_track(null, null, null, 0.1))
	h.remove_from_group("inherit_ui")
	d.play_track("hub_night")
	d.play_track("gacha")
	c.finish()
	d.play_track("gacha")
	_expect(d, "hub_night")
	c.finish()
	d.play_track("gacha")
	_expect(d, "gacha")
	d._tick_music(3.0)
	# 涩谷首领曲就绪但尚未轮询就换图，不能迟到抢播。复用正式导演选择两张图和乱斗的音乐。
	h.set_meta("boss_hot", true)
	d.play_track(d._want_track(h, null, null, 0.1))
	c.finish()
	h._level_id = "tokyo_tower"
	d.play_track(d._want_track(h, null, null, 0.1))
	_expect(d, "gacha")
	c.finish()
	d.play_track("boss_dragon")
	_expect(d, "boss_dragon")
	for key: String in ["boss_city", "duel", "battle", "explore"]:
		d._tick_music(3.0)
		d.play_track(key)
		c.finish()
		d.play_track(key)
		_expect(d, key)
	d.play_track("hub")
	d._tick_music(3.0)
	_expect(d, "hub")
	_check(c._tasks.is_empty(), "回厅残留")
	d.play_track("explore")
	c.finish()
	d.play_track("explore")
	d.play_track("duel")
	var summary := {"jobs": c.jobs, "switches": d.switches, "peak": peak}
	d.free()
	c.finish()
	_check(c._tasks.is_empty() and c.waiting.is_empty(), "销毁后残留")
	c.free()
	h.free()
	# 这里在同一帧连播并销毁了所有曲目。给音频线程消费停止命令的机会，再查实际资源缓存。
	await create_timer(0.4).timeout
	for key: String in Director.TRACKS:
		var path := "res://content/%s/audio/%s.mp3" % [Director.TRACKS[key], key]
		_check(not ResourceLoader.has_cached(path), "销毁后仍缓存 " + key)
	summary["checks"] = checks
	summary["valid"] = errors.is_empty()
	summary["errors"] = errors
	print("PF163 ", JSON.stringify(summary))
	quit(0 if errors.is_empty() else 1)
