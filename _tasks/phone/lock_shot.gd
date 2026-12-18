extends Node
## 只看车库：剪影 / 解锁动画截图（不进大世界，几秒出图）。
## run_hidden.py . _shots/ph_l --resolution 1600x900 res://_tasks/phone/lock_shot.tscn
const Garage := preload("res://scripts/phone/ph_garage.gd")
const Cars := preload("res://scripts/phone/ph_cars.gd")

func _ready() -> void:
	_run.call_deferred()

func _snap(nm: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://_shots/phl_%s.png" % nm)
	img.resize(img.get_width() * 1280 / img.get_width(), img.get_height() * 1280 / img.get_width())
	img.save_jpg("res://_shots/preview/phl_%s.jpg" % nm, 0.85)
	print("[phl] snap ", nm)

func _run() -> void:
	var g: CanvasLayer = Garage.new()
	add_child(g)
	while not bool(g.call("build_step")):
		await get_tree().process_frame
	g.call("reveal")
	for i in 60:
		await get_tree().process_frame
	var ids: Array = g.get("ids")
	g.call("select", ids.find("wild"))
	for i in 50:
		await get_tree().process_frame
	await _snap("wild_locked")
	g.call("select", ids.find("pump"))
	for i in 50:
		await get_tree().process_frame
	await _snap("pump_locked")
	g.call("tap", "drop")
	for i in 20:
		await get_tree().process_frame
	await _snap("drop8")
	var opts: Array = [""] + Cars.kinds()
	g.call("tap", "opt%d" % opts.find("飞行器"))
	for i in 40:
		await get_tree().process_frame
	g.call("select", ids.find("jet"))
	for i in 50:
		await get_tree().process_frame
	await _snap("air_jet")
	g.call("tap", "detail")
	g.call("select", ids.find("kite"))
	for i in 50:
		await get_tree().process_frame
	await _snap("air_kite")
	print("[phl] done")
	get_tree().quit()
