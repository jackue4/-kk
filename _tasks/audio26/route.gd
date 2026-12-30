extends SceneTree
## Run with -- --bgm --profile-tag=au26route. Only the isolated test profile may enter this route.
const Ui := preload("res://scripts/inherit/inherit_ui.gd")
const Sfx := preload("res://scripts/sfx.gd")
var game: Variant
var director: Variant
var failed := 0


func _initialize() -> void:
	if not OS.get_cmdline_user_args().has("--profile-tag=au26route"):
		quit(2)
		return
	_run.call_deferred()


func verify(ok: bool, msg: String) -> void:
	print("[route] ", "PASS " if ok else "FAIL ", msg)
	if not ok:
		failed += 1


func music(name: String) -> void:
	await create_timer(0.65, true, false, true).timeout
	verify(director.track == name and director._pl[director._cur].playing, name + " -> " + str(director.track))


func _run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await create_timer(2.0).timeout
	director = game.get_node("AudioDirector")
	var sun: Variant = game.hub.daynight
	sun.fixed_hour = 12.0
	sun.apply_now()
	await music("hub")
	sun.fixed_hour = 23.0
	sun.apply_now()
	await music("hub_night")
	var draw := Ui.open(game)
	await music("gacha")
	draw.call("close")
	await music("hub_night")
	var book := Ui.open(game, true, "codex")
	await music("gacha")
	book.call("close")
	sun.fixed_hour = 11.0
	sun.apply_now()
	await music("hub")
	game.swords.summon()
	await create_timer(0.42).timeout
	verify(Sfx.counts.get("sword_array", 0) > 0, "sword_array")
	game.swords.dismiss_all()
	await game._enter_level("brawl")
	await music("duel")
	verify(Sfx.counts.get("brawl_gather", 0) == 1, "brawl_gather")
	await game._return_to_hall()
	# Return resets the campus clock to the current time.
	var night := float(game.hub.daynight.night)
	await music("hub_night" if night > 0.6 else "hub")
	print("[route] switches ", director.switches)
	print("[route] events ", Sfx.counts)
	print("[route] done failures=", failed)
	quit(1 if failed else 0)

