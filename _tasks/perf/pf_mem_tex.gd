extends SceneTree
## 主控 2026-12-10 内存归因：主城 / 涩谷的贴图显存是谁占的。
## 窗口运行（在 游戏源码/ 下）：
##   godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 -s res://_tasks/perf/pf_mem_tex.gd -- --max-lv --web-tier [--memtex-city] [--memtex-wait=12]
## 走场景树收集所有用到的 Texture2D（材质贴图、着色器参数、精灵、界面、天空、粒子），按 RID 去重，
## 按 宽×高×4×(有 mip 时 4/3) 估算显存（压缩格式按此估会偏大，属上限），按资源目录归类。
## 树上找不到的（只被脚本常量 / 缓存持有的）由「引擎报的贴图显存 − 树上合计」体现。
## 末行：PFMEM RESULT …

const CITY_SCENE := "res://scripts/city/city_test.tscn"
const MAIN_SCENE := "res://scenes/main.tscn"

var _args := OS.get_cmdline_user_args()
var _seen := {}          # rid_id → true
var _items: Array = []   # [bytes, path, w, h, kind, owner]


func _initialize() -> void:
	_run.call_deferred()


func _arg(prefix: String, def: String) -> String:
	for a: String in _args:
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return def


func _run() -> void:
	var city := _args.has("--memtex-city")
	var wait := float(_arg("--memtex-wait=", "12"))
	var watchdog := Time.get_ticks_msec() + 300_000
	if DisplayServer.get_name() == "headless" or change_scene_to_file(CITY_SCENE if city else MAIN_SCENE) != OK:
		_done("reason=window_or_scene")
		return
	if city:
		while Time.get_ticks_msec() < watchdog:
			await process_frame
			if is_instance_valid(current_scene) and not bool(current_scene.get("_switching")):
				var lv := current_scene.get("level") as Node
				if is_instance_valid(lv) and lv.get("world") != null and bool(lv.get("_load_ready")):
					break
	await create_timer(wait, true, false, true).timeout
	_walk(root)
	var tree_n := _items.size()
	_scan_cached("res://")
	print("PFMEM CACHED_SCAN extra_textures=%d" % (_items.size() - tree_n))
	var rep_tex := int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED))
	var rep_buf := int(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED))
	var rep_vid := int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
	var static_mem := int(OS.get_static_memory_usage())
	_items.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) > int(b[0]))
	var total := 0
	var groups := {}
	for it: Array in _items:
		total += int(it[0])
		var g := _group(String(it[1]), String(it[4]))
		groups[g] = int(groups.get(g, 0)) + int(it[0])
	print("PFMEM SETUP scene=%s mobile=%s renderer=%s textures=%d nodes=%d" % [
		"city" if city else "hub", str(_args.has("--web-tier") or _args.has("--touch")),
		RenderingServer.get_current_rendering_method(), _items.size(), get_node_count()])
	var gk := groups.keys()
	gk.sort_custom(func(a: Variant, b: Variant) -> bool: return int(groups[a]) > int(groups[b]))
	for k: Variant in gk.slice(0, 30):
		print("PFMEM GROUP %7.2f MB  %s" % [float(groups[k]) / 1048576.0, String(k)])
	for it: Array in _items.slice(0, 40):
		print("PFMEM TOP %6.2f MB %5dx%-5d %-10s %s  ← %s" % [float(it[0]) / 1048576.0, it[2], it[3], it[4], it[1], it[5]])
	_done("tree_est_mb=%.1f engine_tex_mb=%.1f engine_buf_mb=%.1f engine_video_mb=%.1f static_mb=%.1f untracked_mb=%.1f textures=%d" % [
		total / 1048576.0, rep_tex / 1048576.0, rep_buf / 1048576.0, rep_vid / 1048576.0, static_mem / 1048576.0,
		(rep_tex - total) / 1048576.0, _items.size()])


func _group(path: String, kind: String) -> String:
	if path.is_empty():
		return "(运行时生成) " + kind
	var p := path.trim_prefix("res://")
	var parts := p.split("/")
	if parts.size() >= 3:
		return parts[0] + "/" + parts[1] + "/" + parts[2].get_basename() if parts.size() == 3 else parts[0] + "/" + parts[1] + "/" + parts[2]
	return p.get_base_dir()


func _add(t: Texture, owner: Node, kind: String) -> void:
	if t == null:
		return
	var rid := t.get_rid()
	if not rid.is_valid():
		return
	var key := rid.get_id()
	if _seen.has(key):
		return
	_seen[key] = true
	var w := 0
	var h := 0
	var mip := false
	var layers := 1
	if t is Texture2D:
		w = (t as Texture2D).get_width()
		h = (t as Texture2D).get_height()
		if t is ImageTexture or t is CompressedTexture2D:
			mip = (t as Texture2D).has_mipmaps()
	elif t is Texture3D:
		w = (t as Texture3D).get_width()
		h = (t as Texture3D).get_height()
		layers = (t as Texture3D).get_depth()
	elif t is TextureLayered:
		w = (t as TextureLayered).get_width()
		h = (t as TextureLayered).get_height()
		layers = (t as TextureLayered).get_layers()
	var bytes := float(w) * float(h) * 4.0 * float(layers) * (4.0 / 3.0 if mip else 1.0)
	var path := t.resource_path
	var cls := t.get_class()
	if t is ViewportTexture:
		cls = "Viewport"
	_items.append([int(bytes), path, w, h, cls, str(owner.get_path()).right(60) if owner != null else ""])


func _mat(m: Material, owner: Node) -> void:
	if m == null:
		return
	if m is BaseMaterial3D:
		var bm := m as BaseMaterial3D
		for i in BaseMaterial3D.TEXTURE_MAX:
			_add(bm.get_texture(i), owner, "mat")
	elif m is ShaderMaterial:
		var sm := m as ShaderMaterial
		if sm.shader != null:
			for u: Dictionary in sm.shader.get_shader_uniform_list():
				var v: Variant = sm.get_shader_parameter(String(u["name"]))
				if v is Texture:
					_add(v as Texture, owner, "shader")
	elif m is CanvasItemMaterial:
		pass
	if m.next_pass != null:
		_mat(m.next_pass, owner)


func _walk(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		_mat(mi.material_override, n)
		_mat(mi.material_overlay, n)
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				_mat(mi.get_surface_override_material(s), n)
				_mat(mi.mesh.surface_get_material(s), n)
	elif n is MultiMeshInstance3D:
		var mm := n as MultiMeshInstance3D
		_mat(mm.material_override, n)
		if mm.multimesh != null and mm.multimesh.mesh != null:
			for s in mm.multimesh.mesh.get_surface_count():
				_mat(mm.multimesh.mesh.surface_get_material(s), n)
	elif n is GeometryInstance3D:
		_mat((n as GeometryInstance3D).material_override, n)
	if n is SpriteBase3D:
		if n is Sprite3D:
			_add((n as Sprite3D).texture, n, "sprite3d")
	if n is Sprite2D:
		_add((n as Sprite2D).texture, n, "sprite2d")
	if n is TextureRect:
		_add((n as TextureRect).texture, n, "ui")
	if n is NinePatchRect:
		_add((n as NinePatchRect).texture, n, "ui")
	if n is TextureButton:
		var tb := n as TextureButton
		_add(tb.texture_normal, n, "ui")
		_add(tb.texture_pressed, n, "ui")
		_add(tb.texture_hover, n, "ui")
	if n is CanvasItem:
		_mat((n as CanvasItem).material, n)
	if n is GPUParticles3D:
		var gp := n as GPUParticles3D
		_mat(gp.process_material, n)
		for i in gp.draw_passes:
			var dm := gp.get_draw_pass_mesh(i)
			if dm != null:
				for s in dm.get_surface_count():
					_mat(dm.surface_get_material(s), n)
	if n is WorldEnvironment:
		var env := (n as WorldEnvironment).environment
		if env != null and env.sky != null:
			_mat(env.sky.sky_material, n)
	if n is SubViewport:
		_add((n as SubViewport).get_texture(), n, "viewport")
	for c in n.get_children():
		_walk(c)


func _scan_cached(dir: String) -> void:
	# 树上没挂、但被脚本常量 / 缓存持有的贴图：逐个文件查 ResourceLoader 缓存（不触发加载）
	var d := DirAccess.open(dir)
	if d == null:
		return
	d.list_dir_begin()
	var f := d.get_next()
	while f != "":
		if f.begins_with(".") or f == "_shots" or f == "artifacts":
			f = d.get_next()
			continue
		var p := dir.path_join(f)
		if d.current_is_dir():
			_scan_cached(p)
		elif f.ends_with(".import"):
			var src := p.trim_suffix(".import")
			if ResourceLoader.has_cached(src):
				var r: Resource = ResourceLoader.get_cached_ref(src)
				if r is Texture:
					_add(r as Texture, null, "cached")
		f = d.get_next()
	d.list_dir_end()


func _done(msg: String) -> void:
	print("PFMEM RESULT ", msg)
	quit(0)
