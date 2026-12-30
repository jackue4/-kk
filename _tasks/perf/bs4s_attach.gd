extends SceneTree
## 涩谷房间视图接入那一帧（city_view.activate_view）各步花多少毫秒。电脑上量，手机约 4～5 倍，只看谁占大头。
## Godot --path . --rendering-method gl_compatibility --position -30000,-30000 -s res://_tasks/perf/bs4s_attach.gd -- --web-tier --touch --pf182-mid --pack=@city_room [--parts]

const View := preload("res://scripts/net_v2/city_view.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var depot := root.get_node_or_null("Content")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pack=") and depot != null:
			depot.call("ensure", a.trim_prefix("--pack="))
			await depot.call("wait_ready", a.trim_prefix("--pack="))
	var city: View = View.new()
	city.mobile = true
	root.add_child(city)
	if not await city.prepare_view():
		printerr("ATTACH 涩谷没建好")
		quit(1)
		return
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.make_current()
	await process_frame
	var row := {}
	var at := [Time.get_ticks_usec()]
	var lap := func(nm: String) -> void:
		row[nm] = snappedf((Time.get_ticks_usec() - int(at[0])) / 1000.0, 0.1)
		at[0] = Time.get_ticks_usec()
	city.call("_load_sky")
	lap.call("天空")
	var gd: GDScript = load("res://scripts/city/city_mood.gd")
	lap.call("读氛围脚本")
	var mood: Node = gd.new()
	mood.name = "CityMood"
	city.add_child(mood)
	lap.call("氛围入树")
	if OS.get_cmdline_user_args().has("--parts"):
		var art: GDScript = load("res://scripts/city_harbor/palette.gd")
		var keep: Array = []
		for f: String in ["textures/hb_air.png", "textures/hb_ridge.png"]:
			keep.append(art.call("fetch", depot, f, "Texture2D"))
			lap.call("氛围·取 " + f.get_file())
	if OS.get_cmdline_user_args().has("--parts"):
		mood.set("_room_views", true)
		mood.set("level", city)
		mood.set("_compat", true)
		mood.set("_slice", true)
		mood.set("_base_cel", (city.get("cel") as Dictionary).duplicate(true))
		mood.set("_base_sun", (city.get("sun") as DirectionalLight3D).transform)
		mood.set("_day_nm", "sea")
		mood.call("_resolve")
		lap.call("氛围·各套预设")
		mood.call("_meteor_build")
		lap.call("氛围·流星")
		mood.set("mood", "cycle")
		mood.call("_place_sun")
		lap.call("氛围·太阳")
		mood.call("sun_path", 16.5)
		lap.call("氛围·算太阳")
		mood.call("_trees", 0.17)
		lap.call("氛围·树色")
		mood.call("_petal_set", 14)
		lap.call("氛围·花瓣")
		mood.call("refresh")
		lap.call("氛围·写一遍")
	else:
		mood.call("setup", city, true)
		lap.call("氛围 setup")
	if city.coast_view != null:
		mood.call("coast_ready", city.coast_view)
		lap.call("氛围接海岸")
		city.call("_sun_bias")
	if OS.get_cmdline_user_args().has("--parts"):
		mood.call("_trees", 0.0)
		lap.call("路灯·换树色")
		var lamps: Node = city.lamps_made if is_instance_valid(city.lamps_made) else (load("res://scripts/city/city_lamps.gd") as GDScript).new()
		mood.set("_lamps", lamps)
		lamps.call("setup", city)
		lap.call("路灯·算光斑")
		city.add_child(lamps)
		(load("res://scripts/city/city_lite.gd") as GDScript).call("join_all", city)
		lap.call("路灯·补登材质")
		mood.call("refresh")
		lap.call("路灯·重写氛围")
	else:
		mood.call("lamps_ready")
		lap.call("氛围接路灯")
	city.call("_cel_env")
	lap.call("环境")
	(load("res://scripts/city/city_lite.gd") as GDScript).call("air", city.env)
	lap.call("手机空气")
	city.visible = true
	lap.call("显示")
	await process_frame
	lap.call("下一帧（含第一次画）")
	await process_frame
	lap.call("再下一帧")
	var raid: GDScript = load("res://scripts/net_v2/raid_view.gd")
	lap.call("读搜打撤视图脚本")
	var rv: Node = raid.new()
	lap.call("建搜打撤视图")
	rv.free()
	print("ATTACH ", JSON.stringify(row))
	quit()
