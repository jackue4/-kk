extends RefCounted
## PF-184：改前改后对画面。同一批机位、同一批钟点各拍一张，存无损图，交给 artifacts/pcwin-1226/same.py 逐像素比。
## 用法：map_route.gd 加 `--mr-pf184look=<存图目录>`（配 --mr-fixed-spot）。--city-rain=on 时夜里那一轮是雨夜。
## 会自己动的（行人、车、怪、主角、界面）先藏掉拍一张 *_still，再连它们一起拍一张给人看

const HOURS := [14.0, 18.2, 22.0]
## 名字、x、z、离地、朝向度、俯仰度
const POSES := [
	["cross", 0, 14, 1.8, 0, -14], ["walk", 100, -10, 1.7, 0, -8], ["street", 100, -20, 1.7, 180, -25], ["blvd", 372, -300, 2.0, 20, -10],
	["blvd2", -300, 200, 2, 130, -12], ["ridge", 90, -150, 2, 10, -10], ["bed", -60, 60, 3, 45, -20], ["high", 40, 60, 45, 30, -30],
	["top", 0, 0, 260, 0, -80], ["far", 500, 420, 2, 60, -8], ["sea", -300, 500, 60, 160, -6], ["hero", 20, -40, 12, 200, 8],
]


static func run(route: Node, m: Node, lv: Node, tree: SceneTree, dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var root := tree.root
	var mood: Node = lv.get("_mood")
	var eye := Camera3D.new()
	var src := root.get_camera_3d()
	eye.fov = src.fov
	eye.near = src.near
	eye.far = src.far
	eye.environment = src.environment
	eye.attributes = src.attributes
	eye.cull_mask = src.cull_mask
	lv.add_child(eye)
	eye.make_current()
	var n := 0
	for h: float in HOURS:
		mood.call("gm_hour", h)
		for p: Array in POSES:
			var y: float = lv.call("ground", p[1], p[2])
			eye.global_transform = Transform3D(Basis.from_euler(Vector3(deg_to_rad(p[5]), deg_to_rad(p[4]), 0.0)), Vector3(p[1], y + float(p[3]), p[2]))
			# 远近细节、流式楼体按镜头挪，给它几十帧跟上
			for i in 40:
				await RenderingServer.frame_post_draw
			var hid: Array = []
			for c: Node in root.find_children("*", "CanvasLayer", true, false):
				if (c as CanvasLayer).visible:
					hid.append(c)
			var tag := "%s/%02d_%s" % [dir, int(h), p[0]]
			_vis(hid, false)
			tree.paused = true
			await _snap(root, tag + ".png")
			var movers: Array = []
			for one: Variant in [m.get("player"), lv.get_node_or_null("CityLife"), lv.get("_mob_root")]:
				if one is Node3D and (one as Node3D).visible:
					movers.append(one)
			for g: Node in tree.get_nodes_in_group("enemies") + tree.get_nodes_in_group("mobs") + tree.get_nodes_in_group("air_foes"):
				if g is Node3D and (g as Node3D).visible:
					movers.append(g)
			_vis(movers, false)
			await _snap(root, tag + "_still.png")
			_vis(movers, true)
			_vis(hid, true)
			tree.paused = false
			n += 1
	mood.call("gm_hour", HOURS[0])
	src.make_current()
	eye.queue_free()
	route.call("_emit", "city.look", {"n": n, "dir": dir})


static func _vis(a: Array, on: bool) -> void:
	for one: Variant in a:
		if is_instance_valid(one):
			(one as Node).set("visible", on)


static func _snap(root: Window, path: String) -> void:
	for i in 3:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
