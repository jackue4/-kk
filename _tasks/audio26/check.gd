extends SceneTree
## AU-26 · run with --headless -s res://_tasks/audio26/check.gd -- --bgm --profile-tag=au26bank
const Sfx := preload("res://scripts/sfx.gd")
const Director := preload("res://scripts/audio_director.gd")
const Watch := preload("res://scripts/audio_watch.gd")
const Car := preload("res://scripts/vehicle/vh_audio.gd")
const Air := preload("res://scripts/vehicle/va_audio.gd")
var errors := 0


class Area extends Node:
	var _level_id := "city"
	var lv := 1
	var bag: Array = []
	var _boss_near: Node
	var extract_k := 0.0
	var search_k := 0.0
	var search: Node
	var active: Dictionary = {}
	var _orb_fx: Node
	var flying := 0

	func pending() -> int:
		return flying


class TestKit extends Node:
	var cds := [0.0, 0.0, 0.0, 0.0]
	var cds_aw := [0.0, 0.0, 0.0, 0.0]

	func _aw(i: int) -> bool:
		return i == 2


func test_cooldowns(node: Node) -> void:
	var watch := Watch.new()
	node.add_child(watch)
	var first := TestKit.new()
	var other := TestKit.new()
	var actor := {"air": null, "kit": first}
	for t: float in [4.0, 0.15, 0.0]:
		first.cds[2] = t
		first.cds_aw[1] = t
		watch._cooldowns(actor)
	check(watch.stat.ready == 0, "inactive slots silent")
	for t: float in [4.0, 0.15, 0.0]:
		first.cds_aw[2] = t
		watch._cooldowns(actor)
	check(watch.stat.ready == 1, "awake ready")
	for t: float in [4.0, 0.15, 0.0]:
		first.cds[0] = t
		first.cds[1] = t
		watch._cooldowns(actor)
	check(watch.stat.ready == 2, "simultaneous normal ready")
	for t: float in [4.0, 0.15]:
		first.cds[0] = t
		watch._cooldowns(actor)
	actor.kit = other
	watch._cooldowns(actor)
	check(watch.stat.ready == 2, "swap clears cooldowns")
	first.free()
	other.free()
	watch.queue_free()


func test_events(director: Node) -> void:
	var area := Area.new()
	area.search = area
	var actor := {"air": null, "ult": {"active": false}, "dead": false, "mp_busy": false, "melee": {"hp": 40.0}}
	director.set("main", area)
	area.set_meta("boss_hot", true)
	for id: String in ["city", "tokyo_tower"]:
		area._level_id = id
		check(director.call("_want_track", area, null, null, 0.2) == Director.BOSS_TRACK[id], "boss " + id)
	director.set("main", null)
	director.call("_edges", area, actor)
	area.active = {"done": false}
	area.search_k = 0.97
	director.call("_edges", area, actor)
	area.active = {}
	area.search_k = 0.0
	director.call("_edges", area, actor)
	check(not director.get("fired").has("chest"), "cancelled search")
	area.active = {"done": false}
	area.search_k = 0.74
	director.call("_edges", area, actor)
	area.active.done = true
	area.active = {}
	area.search_k = 0.0
	area.extract_k = 0.25
	area._boss_near = area
	actor.melee.hp = 85.0
	actor.ult.active = true
	director.call("_edges", area, actor)
	actor.dead = true
	director.call("_edges", area, actor)
	for key: String in ["chest", "portal", "boss_roar", "heal", "ult", "defeat"]:
		check(director.get("fired").get(key, 0) == 1, key)
	director.call("_on_combat_event", "air_skill", {"idx": 0, "name": "A", "pos": Vector3.ZERO})
	check(not director.get("fired").has("skill_sword"), "kit has its own sound")
	director.call("_on_combat_event", "air_skill", {"idx": 1, "name": "B"})
	check(director.get("fired").get("skill_sword", 0) == 1, "sword edge")
	for cue: String in ["loot_common", "loot_rare", "loot_legend"]:
		Sfx._last.erase(cue)
	area._orb_fx = area
	area.flying = 1
	area.bag.append(1)
	director.call("_edges", area, actor)
	check(Sfx.counts.get("pickup", 0) == 0, "no pickup before orb arrival")
	area.flying = 0
	director.set("_pick_cd", 0.0)
	area.bag.append(2)
	director.call("_edges", area, actor)
	check(Sfx.counts.get("pickup", 0) == 1, "direct pickup fallback")
	area.free()


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		errors += 1
		print("FAIL ", label)


func _run() -> void:
	var world := Node.new()
	root.add_child(world)
	Sfx.root = world
	var director := Director.new()
	world.add_child(director)
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string("res://_tasks/audio26/source.json"))
	check(rows.size() == 406, "inventory")
	var total := 0
	for row: Dictionary in rows:
		var path := "res://" + str(row.p)
		var music_key := path.get_file().get_basename()
		if path.begins_with("res://assets/audio/bgm/") and Director.TRACKS.has(music_key):
			path = "res://content/%s/audio/%s.mp3" % [Director.TRACKS[music_key], music_key]
		var st := load(path) as AudioStream
		if st == null:
			check(false, path)
			continue
		check(absf(st.get_length() - float(row.secs)) < 0.1, path + " duration")
		var pb := st.instantiate_playback()
		pb.start()
		var frames := pb.mix_audio(1.0, 8192)
		var energy := 0.0
		for pair: Vector2 in frames:
			energy += pair.length_squared()
		pb.stop()
		check(energy > 0.0001, path + " decode")
		if path.contains("/audio/sfx/"):
			check(Sfx.has(str(row.name)), path + " event")
			if path.ends_with(".ogg"):
				check(st is AudioStreamOggVorbis and st.loop, path + " loop")
		total += 1
		if total % 32 == 0:
			await process_frame
	print("[AU26] decoded ", total, " errors ", errors)
	for key: String in Director.LOBBY.keys() + Director.TRACKS.keys():
		director.play_track(key)
		if Director.TRACKS.has(key) and director.track != key:
			var loaded := await director._packs.wait_ready(Director.TRACKS[key])
			check(loaded, "pack " + key)
			director.play_track(key)
		check(director.track == key, "track " + key)
		director._tick_music(0.15)
		var player: AudioStreamPlayer = director._pl[director._cur]
		check(player.playing and player.stream.loop and player.playback_type == AudioServer.PLAYBACK_TYPE_STREAM, key)
		await process_frame
	for key: String in ["ui_click", "ui_tab", "ui_back", "ui_confirm"]:
		var button := Button.new()
		button.name = key
		button.text = "确认" if key == "ui_confirm" else ""
		world.add_child(button)
		director._click_cd = 0.0
		button.pressed.emit()
		check(director.fired.has(key), key)
		button.queue_free()
	for tier in [0, 1, 2, 3, 4, 4]:
		Sfx.loot(tier)
	for key: String in ["loot_common", "loot_rare", "loot_legend"]:
		check(Sfx.counts.get(key, 0) == 1, key)
	for id: String in Sfx.FIN_PEAK:
		Sfx.fin(id, float(Sfx.FIN_PEAK[id]))
		var last: AudioStreamPlayer = Sfx._pool[Sfx._next - 1]
		check(last.pitch_scale == 1.0 and last.stream.resource_path.ends_with(id + "_fin.mp3"), id)
		await process_frame
	test_events(director)
	test_cooldowns(world)
	var car := Car.new()
	world.add_child(car)
	for id: String in Car.ENG:
		car.engine(id)
		for band: String in Car.PART:
			car._loop("eng_" + band, 0.1, 1.0, 0.1)
			check(car._p["eng_" + band].playing, id + band)
	for key: String in Car.ONCE:
		car.play(key, -12.0)
		check(car._bank[key] != null, key)
	var air := Air.new()
	world.add_child(air)
	for key: String in ["jet", "sword", "kite", "rotor"]:
		air.engine([key, 0.85, 1.35, -9.0])
		air._loop("eng", 0.2, 1.0, .1)
		check(air._p["eng"].playing, key)
	Sfx.loop("test", "amb_hub_day", -12.0)
	Sfx.loop("test", "amb_nyc", -12.0)
	await create_timer(1.5).timeout
	check(Sfx._loops.active().is_empty(), "loop cleanup")
	print("[AU26] tracks=", director.switches.size(), " finishers=", Sfx.FIN_PEAK.size(), " cars=", Car.ENG.size(), " air=4 buttons=", director.fired, " errors=", errors)
	for pl: AudioStreamPlayer in Sfx._pool:
		pl.stop()
		pl.stream = null
	Sfx._pool.clear()
	Sfx._loops = null
	Sfx.root = null
	Sfx._bank.clear()
	Sfx._genned.clear()
	world.queue_free()
	await process_frame
	await create_timer(0.3).timeout
	quit(0 if errors == 0 else 1)

