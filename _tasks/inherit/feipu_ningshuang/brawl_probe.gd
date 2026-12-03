extends SceneTree
## 飞瀑凝霜：万仙斗法场里「特效变得巨大、把整个场景遮住」的探针（2026-12-03）。
## 跑法（隐藏窗口）：python -I _tasks/trailer/run_hidden.py . _shots/fn_brawl_probe --resolution 1280x720 -- --brawl-test --bt-secs=40
##   外加 Godot 参数 -s res://_tasks/inherit/feipu_ningshuang/brawl_probe.gd（run_hidden 的 --script 位置见下面 README 行）
## 做法：照常进主场景（--brawl-test 会走进斗法场），每 0.2 秒扫一遍整棵树里用飞瀑着色器（fn_water / fn_ice / fn_drop）的网格，
## 世界包围盒任一边 > BIG 米或变换不是有限数就打印一行 [fnprobe] BIG（节点路径、各级缩放、包围盒、离镜头多远）并截一张图。
## 故意不写 class_name。

const VfxS := preload("res://scripts/vfx.gd")
const BIG := 25.0             # 飞瀑着色器的网格超过这么大就报
const HUGE := 30.0            # 任何特效 / 修士身上挂的网格超过这么大就报（不管什么着色器）
const SHADERS := ["fn_water.gdshader", "fn_ice.gdshader", "fn_drop.gdshader"]

var _t := 0.0
var _seen := {}
var _max := 0.0
var _scans := 0
var _shots := 0
var _t0 := 0.0


func _initialize() -> void:
	_t0 = Time.get_ticks_msec() * 0.001
	print("[fnprobe] 开始")
	change_scene_to_file.call_deferred("res://scenes/main.tscn")


func _process(dt: float) -> bool:
	_t += dt
	if _t < 0.2:
		return false
	_t = 0.0
	_scans += 1
	if root != null:
		var vfx: Variant = VfxS.root
		if vfx is Node and is_instance_valid(vfx):
			_scan(vfx as Node, true)
			_check_float(vfx as Node)
		for f in get_nodes_in_group("remote_players"):
			_scan(f, true)
		_scan(root, false)
	if _scans % 50 == 0:
		print("[fnprobe] %.0f 秒 · 扫了 %d 次 · 见过最大的飞瀑网格 %.1f 米 · 报过 %d 个 · 浮空的飞瀑贴地特效 %d 个（见过贴地特效 %d 个）" % [Time.get_ticks_msec() * 0.001 - _t0, _scans, _max, _seen.size(), _float_n, _float_seen.size()])
	return false


func _is_fn(mi: MeshInstance3D) -> bool:
	var mats: Array = [mi.material_override]
	if mi.mesh != null:
		for i in mi.mesh.get_surface_count():
			mats.append(mi.get_active_material(i))
	for m: Variant in mats:
		if m is ShaderMaterial and (m as ShaderMaterial).shader != null:
			var p := (m as ShaderMaterial).shader.resource_path
			for s: String in SHADERS:
				if p.ends_with(s):
					return true
	return false


func _chain(n: Node) -> String:
	var out: Array = []
	var c: Node = n
	for i in 7:
		if c == null:
			break
		var sc := ""
		if c is Node3D:
			var s := (c as Node3D).scale
			sc = "(%.2f,%.2f,%.2f)%s" % [s.x, s.y, s.z, " top" if (c as Node3D).top_level else ""]
		var scr: Variant = c.get_script()
		var sn := (scr as Script).resource_path.get_file() if scr is Script else ""
		out.append("%s%s%s" % [c.name, ("[" + sn + "]") if sn != "" else "", sc])
		c = c.get_parent()
	return " <- ".join(out)


func _shader_of(mi: MeshInstance3D) -> String:
	var m: Variant = mi.material_override
	if m == null and mi.mesh != null and mi.mesh.get_surface_count() > 0:
		m = mi.get_active_material(0)
	if m is ShaderMaterial and (m as ShaderMaterial).shader != null:
		return (m as ShaderMaterial).shader.resource_path.get_file()
	return str(m.get_class()) if m != null else "无材质"


func _scan(n: Node, any: bool) -> void:
	for ch in n.get_children():
		if any and ch is MeshInstance3D and (ch as MeshInstance3D).is_visible_in_tree() and not _is_fn(ch as MeshInstance3D):
			var mi2 := ch as MeshInstance3D
			var gt2 := mi2.global_transform
			var ok2 := gt2.origin.is_finite() and gt2.basis.x.is_finite() and gt2.basis.y.is_finite() and gt2.basis.z.is_finite()
			var big2 := 0.0
			if ok2:
				var w2 := gt2 * mi2.get_aabb()
				big2 = maxf(w2.size.x, maxf(w2.size.y, w2.size.z))
			if (not ok2 or big2 > HUGE) and not _seen.has(mi2.get_instance_id()):
				_seen[mi2.get_instance_id()] = true
				print("[fnprobe] HUGE（非飞瀑）%s · 着色器 %s · 有限 %s · 最长 %.1f 米 · %s" % [mi2.name, _shader_of(mi2), str(ok2), big2, _chain(mi2)])
				if _shots < 6:
					_shots += 1
					_shot.call_deferred(_shots)
		if ch is MeshInstance3D and (ch as MeshInstance3D).is_visible_in_tree() and _is_fn(ch as MeshInstance3D):
			var mi := ch as MeshInstance3D
			var gt := mi.global_transform
			var ab := mi.get_aabb()
			var ok := gt.origin.is_finite() and gt.basis.x.is_finite() and gt.basis.y.is_finite() and gt.basis.z.is_finite()
			var big := 0.0
			var wab := AABB()
			if ok:
				wab = gt * ab
				big = maxf(wab.size.x, maxf(wab.size.y, wab.size.z))
				_max = maxf(_max, big)
			if not ok or big > BIG:
				var id := mi.get_instance_id()
				if not _seen.has(id):
					_seen[id] = true
					var cam := root.get_viewport().get_camera_3d()
					var cd := cam.global_position.distance_to(gt.origin) if cam != null and ok else -1.0
					print("[fnprobe] BIG %s · 有限 %s · 世界包围盒 %s（最长 %.1f 米）· 本地包围盒 %s · 离镜头 %.1f 米 · %s" % [
							mi.name, str(ok), str(wab), big, str(ab), cd, _chain(mi)])
					if _shots < 4:
						_shots += 1
						_shot.call_deferred(_shots)
		_scan(ch, any)


## 飞瀑贴地的特效（瀑布 / 水帘 / 冰河纪 / 水道 / 落地浪花 / 预警圈）有没有浮在半空：holder 离地 > 2 米就记一笔
const GROUND_FX := ["FnFall", "FnCurtain", "FnFlood", "FnLane", "FnWarn", "FnImpact", "FnCrown", "FnRing"]
var _float_n := 0
var _float_seen := {}


func _check_float(n: Node) -> void:
	for ch in n.get_children():
		if ch is Node3D and not _float_seen.has(ch.get_instance_id()):
			var nm := str(ch.name)
			for g: String in GROUND_FX:
				if nm.begins_with(g):
					_float_seen[ch.get_instance_id()] = true
					var y := (ch as Node3D).global_position.y
					var top := 12.0 if nm.begins_with("FnFall") else (10.0 if nm.begins_with("FnCurtain") else 0.0)
					var base := y - top
					if base > 2.0:
						_float_n += 1
						var cam := root.get_viewport().get_camera_3d()
						var cd := cam.global_position.distance_to((ch as Node3D).global_position - Vector3.UP * top * 0.5) if cam != null else -1.0
						if _float_n <= 25:
							print("[fnprobe] FLOAT %s 底在离地 %.1f 米（镜头离它 %.1f 米）" % [nm, base, cd])
					break


func _shot(k: int) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	if img != null:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
		img.save_jpg(ProjectSettings.globalize_path("res://_shots/preview/fn_brawl_probe_%d.jpg" % k), 0.85)
