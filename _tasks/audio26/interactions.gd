extends RefCounted
## Real pages and loot components, staged on the training platform, local test profile only.
const UI := preload("res://scripts/inherit/inherit_ui.gd")
const LoPage := preload("res://scripts/loadout/lo_page.gd")
const Orb := preload("res://scripts/loot_orb.gd")
const Drop := preload("res://scripts/raid_pickup.gd")
const Data := preload("res://scripts/raid_data.gd")
var tree: SceneTree


func wait(sec: float) -> void:
	await tree.create_timer(sec, true, false, true).timeout


func mark(label: String) -> void:
	print("[shotcue] ", Engine.get_frames_drawn(), " ", label)


func run(game: Variant) -> void:
	tree = game.get_tree()
	tree.root.gui_disable_input = true
	game.cam.capture_mouse = false
	game.hub.daynight.fixed_hour = 11.0
	game.hub.daynight.apply_now()
	await wait(1.7)
	mark("open")
	var ui: Variant = LoPage.new()
	game.level_ui.add_child(ui)
	await wait(0.85)
	for to: String in ["gear", "stash"]:
		mark("tab")
		ui.go(to)
		await wait(0.7)
	mark("back")
	ui.close()
	await wait(0.55)
	mark("gacha")
	var draw: Variant = UI.open(game)
	await wait(1.45)
	mark("go")
	# Keep the visual roulette repeatable. The local test profile still uses the normal draw path.
	draw.page._rng.seed = 42
	draw.page.go(1)
	for i in 225:
		await wait(0.1)
		if not draw.page.busy():
			break
	mark("end " + str(draw.page.state()))
	if draw.page.state() != "result":
		push_error("Reveal did not reach result")
		tree.quit(3)
		return
	await wait(0.65)
	draw.close()
	await wait(0.55)
	await game._goto_test_hall()
	await wait(0.8)
	var pl: Player = game.player
	var forward: Vector3 = game.cam.flat_forward()
	var right := forward.cross(Vector3.UP)
	var origin := pl.global_position + forward * 2.6
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var orb := Orb.new()
	orb.player = pl
	game.add_child(orb)
	var drops: Array = []
	for i in 3:
		var tier := i * 2
		var pk := Drop.new()
		pk.item = Data.make_gear(tier, rng)
		pk.position = origin
		game._hall_root.add_child(pk)
		pk.launch_to(origin + Vector3.UP, origin + (i - 1.0) * right * 1.9, 0.5 + i * .07, 1.0 + .28 * i)
		drops.append(pk)
	mark("drop")
	await wait(1.52)
	for i in 3:
		var pk: Variant = drops[i]
		mark("orb " + str(i * 2))
		orb.launch(pk.global_position + Vector3.UP * 0.7, Data.TIER_COLORS[i*2], pk.item, i*2)
		pk.queue_free()
		await wait(0.91)
	await wait(1.15)
	mark("arrivals " + str(orb.n_arrived))

