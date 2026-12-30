extends SceneTree
## Run using --write-movie at 30 fps. Observer records Sfx pool starts after rendering.
const Sfx := preload("res://scripts/sfx.gd")
var game: Variant
var heard := 0


func _initialize() -> void:
	if not OS.get_cmdline_user_args().has("--bgm") or not str(OS.get_cmdline_user_args()).contains("--profile-tag=aud2"):
		quit(2)
		return
	boot.call_deferred()


func boot() -> void:
	seed(314159)
	RenderingServer.frame_post_draw.connect(trace)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	if OS.get_cmdline_user_args().has("--audition"):
		await (load("res://_tasks/audio26/interactions.gd") as GDScript).new().run(game)
		quit()


func trace() -> void:
	if not is_instance_valid(game) or Sfx._pool.is_empty():
		return
	var size := Sfx._pool.size()
	for i in range(mini(size, Sfx.plays - heard), 0, -1):
		var pl: AudioStreamPlayer = Sfx._pool[posmod(Sfx._next - i, size)]
		if pl.stream != null:
			print("[cue] %d %s %.1f %.2f" % [Engine.get_frames_drawn(), pl.stream.resource_path.get_file().get_basename(), pl.volume_db, pl.pitch_scale])
	heard = Sfx.plays

