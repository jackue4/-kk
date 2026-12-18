extends Node
## 阴影排查探针（12-18）：进涩谷（scripts/city/city_test.tscn），等建好后打印日光 / 阴影 / 三渲二 / 画质档的实际状态。
##   Godot --path . res://_tasks/shadow_probe/probe.tscn -- --max-lv --city-no-raid [--probe-wait=秒]
## 故意不写 class_name。

const Quality := preload("res://scripts/quality.gd")

var _t := 0.0
var _wait := 35.0
var _done := false
var _watch := false


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--probe-wait="):
			_wait = float(a.get_slice("=", 1))
	process_mode = Node.PROCESS_MODE_ALWAYS
	if get_tree().current_scene == self:
		# 自己是当前场景，换场景会被释放：另起一个看门的节点挂在根上，再换进涩谷
		var w: Node = (load("res://_tasks/shadow_probe/probe.gd") as GDScript).new()
		w.name = "ShadowProbeWatch"
		w.set("_watch", true)
		(func() -> void:
			get_tree().root.add_child(w)
			get_tree().change_scene_to_file("res://scripts/city/city_test.tscn")).call_deferred()
		set_process(false)


func _process(dt: float) -> void:
	_t += dt
	if _done or _t < _wait:
		return
	_done = true
	_dump()
	var tag := "probe"
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.get_slice("=", 1)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_jpg(ProjectSettings.globalize_path("res://_shots/preview/sp_%s.jpg" % tag), 0.9)
	get_tree().quit()


func _dump() -> void:
	var root := get_tree().root
	print("[probe] 渲染器 ", RenderingServer.get_current_rendering_method(), " 画质档 ", Quality.current(), " / ", Quality.effective(), " items ", Quality._items)
	print("[probe] root.disable_3d ", root.disable_3d, " 当前场景 ", get_tree().current_scene.name if get_tree().current_scene else "null")
	var mood := root.find_child("CityMood", true, false)
	if mood:
		print("[probe] 钟点 ", mood.get("hour"), " 主光几成 light_k ", mood.get("light_k"), " mood ", mood.get("mood"))
	var lv := root.find_child("City", true, false)
	if lv and lv.get("cel") is Dictionary:
		print("[probe] 关卡 cel 表 ", lv.get("cel"))
	var cel := root.find_child("CelMode", true, false)
	print("[probe] CelMode ", cel != null, " 档位 ", cel.get("level") if cel else "-")
	var cam := root.get_viewport().get_camera_3d()
	if cam:
		print("[probe] 相机 ", cam.get_path(), " 位置 ", cam.global_position.snappedf(0.1), " far ", cam.far, " cull_mask ", cam.cull_mask)
	var n := 0
	for l: Node in root.find_children("*", "DirectionalLight3D", true, false):
		var d := l as DirectionalLight3D
		n += 1
		print("[probe] 平行光 ", d.get_path(), " 可见 ", d.is_visible_in_tree(), " 能量 ", d.light_energy, " 阴影 ", d.shadow_enabled, " 模式 ", d.directional_shadow_mode,
			" 距离 ", d.directional_shadow_max_distance, " 不透明 ", d.shadow_opacity, " 层 ", d.layers, " cull ", d.light_cull_mask, " 只画天空 ", d.sky_mode, " 视口 ", d.get_viewport().name)
	print("[probe] 平行光共 ", n)
	# 投影的几何：按顶层父节点分组数 on / off
	var on := {}
	var off := {}
	for g: Node in root.find_children("*", "GeometryInstance3D", true, false):
		var gi := g as GeometryInstance3D
		if not gi.is_visible_in_tree():
			continue
		var top := _group(gi)
		if gi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			off[top] = int(off.get(top, 0)) + 1
		else:
			on[top] = int(on.get(top, 0)) + 1
	print("[probe] 投影 on ", on)
	print("[probe] 投影 off ", off)


func _group(n: Node) -> String:
	var p := n
	var path := []
	while p != null and p != get_tree().root:
		path.push_front(p.name)
		p = p.get_parent()
	return "/".join(path.slice(0, mini(3, path.size())))
