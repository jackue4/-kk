extends SceneTree
## SCN-13：找「把辉光炸成白圆斑」的坏像素。在后处理之前直接读 HDR 画面，数 NaN / Inf / 超亮的像素，记下屏幕位置、深度和世界坐标。
##   -s res://_tasks/ow_audit/hdr/hdr_scan.gd -- --max-lv --profile-tag=hdr --hour=22 [--rain] [--fly=速度:x,y,z;…] [--orbit=x,z,半径,高,张数] [--take=名,x,y,z,tx,ty,tz,fov]
##   --dive=x,z,半径,离地高,张数（朝正下方）  --rand=x,z,半径,离地高,张数（四面八方）  --cap=每组最多几秒  --off=ssr,ssao（关环境效果对照）
##   --lim=N 单通道超过 N 也算（默认 24）；--who 对每处坏像素挨个藏节点，查是谁画的；--shot 存第一张坏图
## 末行 [hdr] RESULT frames=… bad_frames=… bad_px=…，有坏像素退出码 1

const OUT := "res://_shots/preview/"
const CS := """#version 450
layout(local_size_x = 8, local_size_y = 8) in;
layout(rgba16f, set = 0, binding = 0) uniform readonly image2D img;
layout(set = 0, binding = 1) uniform sampler2D dep;
layout(std430, set = 0, binding = 2) buffer Out { uint n; uint hot; uint warm; uint pad; uint big[8]; vec4 e[512]; } o;
layout(push_constant) uniform P { ivec2 size; float lim; float warm; } p;
bool broken(float v) { return (floatBitsToUint(v) & 0x7f800000u) == 0x7f800000u; }
void main() {
	ivec2 c = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(c, p.size))) { return; }
	vec4 v = imageLoad(img, c);
	bool b = broken(v.r) || broken(v.g) || broken(v.b);
	float m = max(v.r, max(v.g, v.b));
	bool neg = min(v.r, min(v.g, v.b)) < -0.05;
	if (!b && m > p.warm) { atomicAdd(o.warm, 1u); }
	if (!b && m > 1.5) {
		vec3 r = imageLoad(img, min(c + ivec2(1, 0), p.size - 1)).rgb, d = imageLoad(img, min(c + ivec2(0, 1), p.size - 1)).rgb, q = imageLoad(img, min(c + ivec2(1, 1), p.size - 1)).rgb;
		float lo = min(min(m, max(r.r, max(r.g, r.b))), min(max(d.r, max(d.g, d.b)), max(q.r, max(q.g, q.b))));
		float st[8] = float[](1.5, 2.0, 3.0, 4.0, 5.0, 6.0, 8.0, 12.0);
		for (int i = 0; i < 8; i++) { if (lo > st[i]) { atomicAdd(o.big[i], 1u); } }
	}
	if (b || m > p.lim || neg) {
		if (!b) { atomicAdd(o.hot, 1u); }
		uint k = atomicAdd(o.n, 1u);
		if (k < 512u) { o.e[k] = vec4(vec2(c), texelFetch(dep, c, 0).r, b ? -1.0 : (neg ? -2.0 : m)); }
	}
}
"""

class Probe extends CompositorEffect:
	var rd: RenderingDevice
	var shader: RID
	var pipe: RID
	var buf: RID
	var smp: RID
	var lim := 24.0
	var warm := 1.0
	var on := false
	var src := ""
	var lock := Mutex.new()
	var last := {}
	var serial := 0

	func _init() -> void:
		effect_callback_type = CompositorEffect.EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
		access_resolved_color = true
		access_resolved_depth = true

	func _ready_gpu() -> void:
		rd = RenderingServer.get_rendering_device()
		var s := RDShaderSource.new()
		s.source_compute = src
		var sp := rd.shader_compile_spirv_from_source(s)
		if sp.compile_error_compute != "":
			push_error(sp.compile_error_compute)
			return
		shader = rd.shader_create_from_spirv(sp)
		pipe = rd.compute_pipeline_create(shader)
		buf = rd.storage_buffer_create(48 + 512 * 16)
		smp = rd.sampler_create(RDSamplerState.new())

	func _render_callback(_t: int, data: RenderData) -> void:
		if not on:
			return
		if rd == null:
			_ready_gpu()
		var sb := data.get_render_scene_buffers() as RenderSceneBuffersRD
		var size := sb.get_internal_size()
		if size.x < 8 or not shader.is_valid():
			return
		rd.buffer_update(buf, 0, 48, PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]).to_byte_array())
		var a := RDUniform.new()
		a.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
		a.binding = 0
		a.add_id(sb.get_color_layer(0))
		var b := RDUniform.new()
		b.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
		b.binding = 1
		b.add_id(smp)
		b.add_id(sb.get_depth_layer(0))
		var c := RDUniform.new()
		c.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		c.binding = 2
		c.add_id(buf)
		var st := UniformSetCacheRD.get_cache(shader, 0, [a, b, c])
		var pc := PackedInt32Array([size.x, size.y]).to_byte_array()
		pc.append_array(PackedFloat32Array([lim, warm]).to_byte_array())
		var cl := rd.compute_list_begin()
		rd.compute_list_bind_compute_pipeline(cl, pipe)
		rd.compute_list_bind_uniform_set(cl, st, 0)
		rd.compute_list_set_push_constant(cl, pc, 16)
		rd.compute_list_dispatch(cl, (size.x + 7) / 8, (size.y + 7) / 8, 1)
		rd.compute_list_end()
		var by := rd.buffer_get_data(buf)
		var sd := data.get_render_scene_data()
		var tr := sd.get_cam_transform()
		var n := by.decode_u32(0)
		var rows: Array = []
		for i in mini(n, 512):
			var f := 48 + i * 16
			var x := by.decode_float(f)
			var y := by.decode_float(f + 4)
			var d := by.decode_float(f + 8)
			# 反向深度：1 = 近裁面，0 = 无穷远。视线用投影矩阵的 x / y 缩放还原
			var pj := sd.get_cam_projection()
			var zn := pj.get_z_near()
			var zf := pj.get_z_far()
			var far := zn * zf / maxf(d * (zf - zn) + zn, 1e-9)
			var v := Vector3(((x + 0.5) / size.x * 2.0 - 1.0) / absf(pj.x.x), ((y + 0.5) / size.y * 2.0 - 1.0) / absf(pj.y.y), -1.0) * far
			rows.append([Vector2(x, y), by.decode_float(f + 12), tr * v, d])
		var big := PackedInt64Array()
		for i in 8:
			big.append(by.decode_u32(16 + i * 4))
		lock.lock()
		last = {"big": big, "n": n, "hot": by.decode_u32(4), "warm": by.decode_u32(8), "rows": rows, "size": size, "cam": tr}
		serial += 1
		lock.unlock()

var m: Node
var fx := Probe.new()
var frames := 0
var bad_frames := 0
var bad_px := 0
var warm_sum := 0
var seen := {}
var asked := 0
var big_sum := PackedInt64Array([0, 0, 0, 0, 0, 0, 0, 0])


func _arg(k: String, d: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % k):
			return a.substr(k.length() + 3)
	return d


func _initialize() -> void:
	_run.call_deferred()


func _secs(t: float) -> void:
	var e := Time.get_ticks_msec() + int(t * 1000.0)
	while Time.get_ticks_msec() < e:
		await process_frame


func _until(ok: Callable, limit: float) -> bool:
	var e := Time.get_ticks_msec() + int(limit * 1000.0)
	var good := 0
	while Time.get_ticks_msec() < e:
		await process_frame
		good = good + 1 if ok.call() else 0
		if good > 20:
			return true
	return false


func _faded_in() -> bool:
	var ui: Variant = m.get("level_ui")
	var fade: ColorRect = (ui as Node).get("_fade") if ui != null else null
	return fade != null and fade.color.a < 0.02


func _run() -> void:
	m = (load(str(ProjectSettings.get_setting("application/run/main_scene"))) as PackedScene).instantiate()
	root.add_child(m)
	if not await _until(func() -> bool: return m.get("player") != null and m.get("hub") != null and not bool(m.get("_switching")) and m.get("level") == null and _faded_in(), 200.0):
		_fail("hub not ready")
		return
	if not bool(m.call("enter_from_gate", "city")):
		_fail("map refused")
		return
	if not await _until(func() -> bool: return not bool(m.get("_switching")) and m.get("level") != null and _faded_in(), 420.0):
		_fail("map not ready")
		return
	print("[hdr] in, ", RenderingServer.get_current_rendering_method(), " msaa ", root.msaa_3d, " ms ", Time.get_ticks_msec())
	await _secs(2.0)
	var lv: Node = m.get("level")
	var player: Node3D = m.get("player")
	var rig: Node = m.get("cam")
	var cam: Camera3D = rig.get("cam")
	for n: Node in [player, rig]:
		n.set_process(false)
		n.set_physics_process(false)
	rig.set("capture_mouse", false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	player.visible = false
	cam.top_level = true
	cam.fov = float(_arg("fov", "70"))
	fx.src = CS
	fx.lim = float(_arg("lim", "24"))
	var comp := cam.compositor if cam.compositor != null else Compositor.new()
	var list := comp.compositor_effects.duplicate()
	list.append(fx)
	comp.compositor_effects = list
	cam.compositor = comp
	for h: String in _arg("hour", "22").split(","):
		_hour(lv, float(h))
		await _secs(1.5)
		for c: Node in root.find_children("*", "CanvasLayer", true, false):
			(c as CanvasLayer).visible = false
		fx.warm = float((lv.get("env") as Environment).glow_hdr_threshold)
		for k: String in _arg("off", "").split(",", false):
			(lv.get("env") as Environment).set(k + "_enabled", false)
		for a: String in OS.get_cmdline_user_args():
			if a.begins_with("--take="):
				await _take(lv, player, cam, a.trim_prefix("--take=").split(","), h)
			elif a.begins_with("--orbit="):
				await _orbit(lv, player, cam, a.trim_prefix("--orbit=").split_floats(","), h)
			elif a.begins_with("--dive="):
				await _rand(lv, player, cam, a.trim_prefix("--dive=").split_floats(","), h, true)
			elif a.begins_with("--rand="):
				await _rand(lv, player, cam, a.trim_prefix("--rand=").split_floats(","), h, false)
			elif a.begins_with("--fly="):
				await _fly(lv, player, cam, a.trim_prefix("--fly="), h)
	print("[hdr] 成片亮度超过 1.5 / 2 / 3 / 4 / 5 / 6 / 8 / 12 的像素（每帧平均）：", Array(big_sum).map(func(v: int) -> String: return "%.1f" % (float(v) / maxi(frames, 1))))
	print("[hdr] RESULT frames=%d bad_frames=%d bad_px=%d warm_avg=%d" % [frames, bad_frames, bad_px, warm_sum / maxi(frames, 1)])
	await create_timer(0.3).timeout
	if OS.get_cmdline_user_args().has("--hard-exit") or true:
		OS.kill(OS.get_process_id())


func _put(lv: Node, player: Node3D, cam: Camera3D, eye: Vector3, at: Vector3, restart := false) -> void:
	player.set("velocity", Vector3.ZERO)
	player.global_position = Vector3(eye.x, minf(eye.y - 1.6, 190.0), eye.z)
	if restart:
		lv.set("_last", Vector3(INF, 0, 0))
		lv.set("_last_phys", Vector2(INF, 0))
	cam.global_position = eye
	cam.look_at(at)


## 这一帧（及其深度）查一遍；返回坏像素行
func _probe() -> Array:
	fx.on = true
	var cam: Camera3D = (m.get("cam") as Node).get("cam")
	var r := {}
	for i in 30:      # 渲染线程分开跑，拿到的可能是前一两帧：等到这个机位的那一帧
		await process_frame
		fx.lock.lock()
		r = fx.last.duplicate()
		fx.lock.unlock()
		if not r.is_empty() and (r["cam"] as Transform3D).is_equal_approx(cam.global_transform):
			break
	frames += 1
	warm_sum += int(r.get("warm", 0))
	var bg: PackedInt64Array = r.get("big", PackedInt64Array())
	for i in bg.size():
		big_sum[i] += bg[i]
	if int(r.get("n", 0)) > 0:
		bad_frames += 1
		bad_px += int(r["n"])
	return r.get("rows", [])


func _report(cam: Camera3D, rows: Array, tag: String) -> void:
	for q: Array in rows.slice(0, 40):
		var w: Vector3 = q[2]
		var key := "%d,%d,%d" % [roundi(w.x / 3.0), roundi(w.y / 3.0), roundi(w.z / 3.0)] if w.length() < 9000.0 else "far %d,%d" % [roundi((q[0] as Vector2).x / 40.0), roundi((q[0] as Vector2).y / 40.0)]
		if seen.has(key):
			seen[key] += 1
			continue
		seen[key] = 1
		if seen.size() > 60:
			continue
		print("[hdr] BAD %s px %s val %s world %s dist %.0f cam %s dir %s" % [tag, q[0], "NaN/Inf" if q[1] == -1.0 else ("neg" if q[1] == -2.0 else "%.1f" % q[1]), w.snappedf(0.1), w.distance_to(cam.global_position), cam.global_position.snappedf(0.01), (-cam.global_basis.z).snappedf(0.0001)])


func _take(lv: Node, player: Node3D, cam: Camera3D, f: PackedStringArray, h: String) -> void:
	_put(lv, player, cam, Vector3(float(f[1]), float(f[2]), float(f[3])), Vector3(float(f[4]), float(f[5]), float(f[6])), true)
	cam.fov = float(f[7])
	await _secs(1.6)
	var rows: Array = []
	for i in 12:
		rows.append_array(await _probe())
	print("[hdr] take %s h%s bad %d warm %d" % [f[0], h, rows.size(), int(fx.last.get("warm", 0))])
	_report(cam, rows, f[0])
	if not rows.is_empty() and OS.get_cmdline_user_args().has("--who"):
		await _who(cam, rows)
	fx.on = false
	if OS.get_cmdline_user_args().has("--shot"):
		await _shot("hdr%s_%s_%s" % [_arg("tag", ""), f[0], h])


func _orbit(lv: Node, player: Node3D, cam: Camera3D, f: PackedFloat64Array, h: String) -> void:
	var c := Vector3(f[0], 0.0, f[1])
	_put(lv, player, cam, c + Vector3(f[2], f[3], 0), c + Vector3(0, 6, 0), true)
	await _secs(1.6)
	for i in int(f[4]):
		var a := TAU * i / f[4]
		_put(lv, player, cam, c + Vector3(cos(a) * f[2], f[3] * (1.0 + 0.25 * sin(a * 3.0)), sin(a) * f[2]), c + Vector3(0, 6, 0))
		_report(cam, await _probe(), "orbit%s" % h)
	fx.on = false


## 随机机位：中心 x,z、半径、离地高、张数。dive = 朝正下方看（正对镜头的那一点在画面里），否则四面八方
func _rand(lv: Node, player: Node3D, cam: Camera3D, f: PackedFloat64Array, h: String, dive: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(_arg("seed", "7"))
	var g: Callable = func(x: float, z: float) -> float: return float(lv.call("ground_y", x, z)) if lv.has_method("ground_y") else 0.0
	_put(lv, player, cam, Vector3(f[0], float(g.call(f[0], f[1])) + f[3], f[1]), Vector3(f[0] + 1.0, 0, f[1]), true)
	await _secs(2.0)
	var b0 := bad_frames
	var f0 := frames
	var shot := false
	var stop := Time.get_ticks_msec() + int(float(_arg("cap", "50")) * 1000.0)
	for i in int(f[4]):
		if Time.get_ticks_msec() > stop:
			break
		var x := f[0] + rng.randf_range(-f[2], f[2])
		var z := f[1] + rng.randf_range(-f[2], f[2])
		var eye := Vector3(x, float(g.call(x, z)) + f[3] * rng.randf_range(0.4, 1.6), z)
		var yaw := rng.randf() * TAU
		var pit := rng.randf_range(-1.55, -1.05) if dive else rng.randf_range(-1.2, 0.25)
		var from := cam.global_transform
		_put(lv, player, cam, eye, eye + Vector3(cos(yaw) * cos(pit), sin(pit), sin(yaw) * cos(pit)) * 40.0)
		var rows := await _probe()
		_report(cam, rows, ("dive%s" if dive else "rand%s") % h)
		if not rows.is_empty() and OS.get_cmdline_user_args().has("--who") and asked < 8:
			asked += 1
			await _who(cam, rows, Transform3D() if OS.get_cmdline_user_args().has("--still") else from)
		if not rows.is_empty() and not shot and OS.get_cmdline_user_args().has("--shot"):
			shot = true
			fx.on = false
			await _shot("hdr%s_%s_%s" % [_arg("tag", ""), "dive" if dive else "rand", h])
	fx.on = false
	print("[hdr] %s h%s 机位 %d 个，有坏像素 %d 个" % ["dive" if dive else "rand", h, frames - f0, bad_frames - b0])


func _fly(lv: Node, player: Node3D, cam: Camera3D, line: String, h: String) -> void:
	var step := float(line.get_slice(":", 0)) / 30.0
	var pts: Array[Vector3] = []
	for w: String in line.get_slice(":", 1).split(";"):
		var c := w.split_floats(",")
		pts.append(Vector3(c[0], c[1], c[2]))
	_put(lv, player, cam, pts[0], pts[1], true)
	await _secs(2.0)
	var shot := false
	for i in pts.size() - 1:
		var d := pts[i].distance_to(pts[i + 1])
		var n := int(d / step)
		for k in n:
			var p := pts[i].lerp(pts[i + 1], float(k) / n)
			var aim := (pts[i + 1] - pts[i]).normalized()
			var yaw := sin(frames * 0.021) * 0.9
			aim = aim.rotated(Vector3.UP, yaw) + Vector3.DOWN * (0.18 + 0.16 * sin(frames * 0.013))
			_put(lv, player, cam, p, p + aim * 50.0)
			var rows := await _probe()
			_report(cam, rows, "fly%s" % h)
			if not rows.is_empty() and not shot and OS.get_cmdline_user_args().has("--shot"):
				shot = true
				fx.on = false
				await _shot("hdr%s_fly_%s" % [_arg("tag", ""), h])
	fx.on = false


## 镜头不动：先逐项关环境效果和灯，再对所有几何节点二分，看关掉谁坏像素就没了
func _who(cam: Camera3D, rows: Array, from: Transform3D = Transform3D()) -> void:
	paused = true
	var px: Vector2 = rows[0][0]
	var here := cam.global_transform
	var hit: Callable = func() -> bool:
		if from != Transform3D():
			cam.global_transform = from
			await _probe()
			cam.global_transform = here
		for q: Array in await _probe():
			if (q[0] as Vector2).distance_to(px) < 3.0:
				return true
		return false
	if not await hit.call():
		print("[hdr] who: 重放时坏像素没再出现")
		paused = false
		return
	var env: Environment = (m.get("level") as Node).get("env")
	var line := PackedStringArray()
	for k: String in ["ssr_enabled", "ssao_enabled", "fog_enabled", "volumetric_fog_enabled", "sdfgi_enabled", "ssil_enabled"]:
		if bool(env.get(k)):
			env.set(k, false)
			if not await hit.call():
				line.append(k)
			env.set(k, true)
	var was: float = env.ambient_light_energy
	env.ambient_light_energy = 0.0
	if not await hit.call():
		line.append("ambient")
	env.ambient_light_energy = was
	for n: Node in root.find_children("*", "Light3D", true, false):
		var l := n as Light3D
		if l.is_visible_in_tree():
			l.visible = false
			if not await hit.call():
				line.append(str(l.get_path()))
			l.visible = true
	var ms := root.msaa_3d
	root.msaa_3d = Viewport.MSAA_DISABLED
	if not await hit.call():
		line.append("msaa")
	root.msaa_3d = ms
	var set: Array = []
	for n: Node in root.find_children("*", "GeometryInstance3D", true, false):
		if (n as GeometryInstance3D).is_visible_in_tree():
			set.append(n)
	var total := set.size()
	while set.size() > 1:
		var half := set.slice(0, set.size() / 2)
		for g: GeometryInstance3D in half:
			g.layers = 0
		var still: bool = await hit.call()
		for g: GeometryInstance3D in half:
			g.layers = 1
		set = set.slice(set.size() / 2) if still else half
	var one: GeometryInstance3D = set[0]
	one.layers = 0
	var sure := not bool(await hit.call())
	one.layers = 1
	print("[hdr] who: 关掉就没的 [%s]，节点 %d 个里 %s %s %s 世界 %s" % [", ".join(line), total, "是" if sure else "不在节点里，最后剩", one.get_path(), _mats(one), (rows[0][2] as Vector3).snappedf(0.1)])
	paused = false


func _mats(g: GeometryInstance3D) -> String:
	var out := PackedStringArray()
	if g.material_override is ShaderMaterial:
		out.append(str((g.material_override as ShaderMaterial).shader.resource_path))
	var mesh: Mesh = (g as MeshInstance3D).mesh if g is MeshInstance3D else ((g as MultiMeshInstance3D).multimesh.mesh if g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null else null)
	for i in (mesh.get_surface_count() if mesh != null else 0):
		var mt: Material = (g as MeshInstance3D).get_active_material(i) if g is MeshInstance3D else mesh.surface_get_material(i)
		if mt is ShaderMaterial and (mt as ShaderMaterial).shader != null:
			out.append(str((mt as ShaderMaterial).shader.resource_path))
	return ", ".join(out)


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var im := root.get_texture().get_image()
	im.convert(Image.FORMAT_RGB8)
	im.save_jpg(ProjectSettings.globalize_path(OUT + name + ".jpg"), 0.93)


func _hour(lv: Node, h: float) -> void:
	(lv.get("_mood") as Node).call("gm_hour", absf(h))
	if h < 0.0:
		(lv.get("_mood") as Node).call("apply", "rain")


func _fail(why: String) -> void:
	push_error("[hdr] " + why)
	OS.kill(OS.get_process_id())
