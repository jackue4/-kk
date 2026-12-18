extends SceneTree
## PF-55j 方案 F 诊断探针（窗口跑，主控执行；_tasks/ 不进导出包）。
## 网页签名 len=90438 / 90461（自发光、单面、受光、无顶点色的 StandardMaterial3D）开机编过、进涩谷又编一遍。
## 第二轮结论：进涩谷那份是晶石巨像（creature_model.gd _prepare：最近点 + mipmap、乘法叠加），开机那份是另一个功能组合
## （贴图过滤是采样器状态、不进 GLSL，加法 / 乘法叠加只差一个运算符，所以两份 GLSL 签名一样，但 MaterialKey 不同、各编各的）。
## 本探针用来坐实这一点：开机预热期间每 10 帧扫一遍场景树，找出所有「GLSL 和巨像同一签名」的 StandardMaterial3D
## （自发光开、不是双面、逐像素受光、不用顶点色、除自发光外没有别的 feature），打印各自的完整组合和节点路径；
## 最后摆一个 crystal_golem 打印它的组合。
## 输出：
##   PF55J TWIN key=<组合> n=<个数> 例=<帧 节点路径 | 资源路径> …    开机里 GLSL 同签名的各个组合
##   PF55J GOLEM key=<组合> surfaces=<n>
##   PF55J RESULT pass=<bool> twins=<组合数> golem_key_in_hall=<bool> [timeout]
## 判定：golem_key_in_hall=false 且 twins>0 → 开机那份是 GLSL 相同的另一个组合，常驻 / 复用材质救不了，只有引擎按源码复用程序才能省。
## 「组合」按引擎 material.h 的 MaterialKey 取属性（4.7.2 的 BaseMaterial3D 没绑 get_shader_rid()，按属性比）；不存在的属性取 null。
## 总时限 120 s，任何分支最后都 quit()。
##
## 用法（游戏源码/ 下）：
##   godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 -s res://_tasks/perf/pf55j_std_key_probe.gd -- --touch
## 故意不写 class_name。

const MAIN_SCENE := "res://scenes/main.tscn"
const WARMUP := "res://scripts/warmup.gd"
const Models := preload("res://scripts/creature_model.gd")
const GOLEM := "crystal_golem"
const LIMIT_MS := 120_000
const GOLEM_RESERVE_MS := 15_000
const KEY_PROPS: Array[String] = ["transparency", "shading_mode", "diffuse_mode", "specular_mode", "blend_mode", "cull_mode",
	"depth_draw_mode", "depth_test", "texture_filter", "detail_uv_layer", "detail_blend_mode", "roughness_texture_channel",
	"emission_operator", "distance_fade_mode", "alpha_antialiasing_mode", "billboard_mode", "heightmap_deep_parallax",
	"grow", "proximity_fade_enabled", "stencil_mode", "stencil_flags", "stencil_compare", "stencil_reference"]

var _t0 := 0
var _twins := {}       # 组合 → {n, ex: PackedStringArray}
var _seen := {}        # 材质 instance_id
var _frame := 0
var _finished := false


func _initialize() -> void:
	_t0 = Time.get_ticks_msec()
	_watchdog.call_deferred()
	_run.call_deferred()


func _watchdog() -> void:
	await create_timer(float(LIMIT_MS) / 1000.0 + 5.0).timeout
	if not _finished:
		_finish(false, "reason=watchdog_timeout")


func _left() -> int:
	return LIMIT_MS - (Time.get_ticks_msec() - _t0)


static func key_of(m: BaseMaterial3D) -> String:
	var parts := PackedStringArray()
	parts.append("orm=%s" % (m is ORMMaterial3D))
	for p: String in KEY_PROPS:
		parts.append("%s=%s" % [p, str(m.get(p))])
	var feats := PackedStringArray()
	for i in BaseMaterial3D.FEATURE_MAX:
		if m.get_feature(i as BaseMaterial3D.Feature):
			feats.append(str(i))
	parts.append("features=" + ",".join(feats))
	var flags := PackedStringArray()
	for i in BaseMaterial3D.FLAG_MAX:
		if m.get_flag(i as BaseMaterial3D.Flags):
			flags.append(str(i))
	parts.append("flags=" + ",".join(flags))
	return " ".join(parts)


## GLSL 和巨像那份同签名：自发光开、只开了自发光这一个 feature、不是双面、逐像素受光、不用顶点色、不透明
static func glsl_twin(m: BaseMaterial3D) -> bool:
	if not m.get_feature(BaseMaterial3D.FEATURE_EMISSION):
		return false
	for i in BaseMaterial3D.FEATURE_MAX:
		if i != BaseMaterial3D.FEATURE_EMISSION and m.get_feature(i as BaseMaterial3D.Feature):
			return false
	return m.cull_mode != BaseMaterial3D.CULL_DISABLED and m.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL \
			and not m.vertex_color_use_as_albedo and m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED \
			and m.billboard_mode == BaseMaterial3D.BILLBOARD_DISABLED


func _run() -> void:
	if change_scene_to_file(MAIN_SCENE) != OK:
		_finish(false, "reason=scene")
		return
	var warm_gd: GDScript = load(WARMUP)
	var done_at := -1
	var timed_out := false
	while true:
		if _left() <= GOLEM_RESERVE_MS:
			timed_out = true
			break
		await process_frame
		if _finished:
			return
		_frame += 1
		if _frame % 10 == 0:
			_scan(root)
		if done_at < 0 and bool(warm_gd.get("done")):
			done_at = Time.get_ticks_msec()
		if done_at > 0 and Time.get_ticks_msec() - done_at > 2000:
			break
	_scan(root)
	for k: String in _twins:
		var v: Dictionary = _twins[k]
		print("PF55J TWIN key=%s n=%d 例=%s" % [k, int(v["n"]), " ; ".join(PackedStringArray((v["ex"] as Array).slice(0, 5)))])
	# 巨像
	var holder := Node3D.new()
	var host: Node = current_scene if is_instance_valid(current_scene) else root
	host.add_child(holder)
	var placed := Models.place(GOLEM, holder, false)
	var golem_keys := {}
	var meshes: Array = placed.get("meshes", [])
	for item: Variant in meshes:
		var mi := item as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var bm := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if bm != null:
				golem_keys[key_of(bm)] = true
	for k: String in golem_keys:
		print("PF55J GOLEM key=%s twin=%s" % [k, _twins.has(k)])
	var in_hall := false
	for k: String in golem_keys:
		in_hall = in_hall or _twins.has(k)
	holder.queue_free()
	_finish(not golem_keys.is_empty(), "twins=%d golem_key_in_hall=%s%s" % [_twins.size(), in_hall, " timeout" if timed_out else ""])


func _scan(n: Node) -> void:
	if n is GeometryInstance3D:
		var gi := n as GeometryInstance3D
		_check(gi.material_override, gi)
		_check(gi.material_overlay, gi)
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh != null:
				for s in mi.mesh.get_surface_count():
					_check(mi.get_surface_override_material(s), mi)
					_check(mi.mesh.surface_get_material(s), mi)
	for c in n.get_children():
		_scan(c)


func _check(m: Material, owner_node: Node) -> void:
	if m == null or not (m is BaseMaterial3D):
		return
	var id := m.get_instance_id()
	if _seen.has(id):
		return
	_seen[id] = true
	var bm := m as BaseMaterial3D
	if not glsl_twin(bm):
		return
	var k := key_of(bm)
	if not _twins.has(k):
		_twins[k] = {"n": 0, "ex": []}
	var v: Dictionary = _twins[k]
	v["n"] = int(v["n"]) + 1
	(v["ex"] as Array).append("帧%d %s | %s" % [_frame, owner_node.get_path(), m.resource_path])


func _finish(ok: bool, note: String) -> void:
	if _finished:
		return
	_finished = true
	print("PF55J RESULT pass=%s %s" % [ok, note])
	quit(0 if ok else 1)
