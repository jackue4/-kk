extends Node3D
## 超能学院大厅的「贴上去的东西」（2026-12-11）：六座传送门的光面 + 吸进去的碎片 + 门前的光、全部招牌（一张图集一次绘制）、路灯的光斑。
## 挂在 ac_campus.gd 底下；夜里亮多少由 campus.set_night → night_mats 统一推。

# 共享参数解析结果，避免各入口在组合对照时选到不同路径。
const PerfFlags := preload("res://scripts/perf_flags.gd")
const DIR := "res://assets/academy/"
const SH_PORTAL := preload("res://shaders/academy/ac_portal.gdshader")
const SH_SIGN := preload("res://shaders/academy/ac_sign.gdshader")
const SH_GLOW := preload("res://shaders/academy/ac_glow.gdshader")
const SH_MOTES := preload("res://shaders/academy/ac_motes.gdshader")

var campus: Node3D
var mobile := false
var portals: Array[ShaderMaterial] = []
var portal_nodes: Array[MeshInstance3D] = []
var _motes: Array[MultiMeshInstance3D] = []
var _omnis: Array[OmniLight3D] = []
var _near: Array[float] = []
var _near_to: Array[float] = []
var _lock: Array[float] = []
var _lock_to: Array[float] = []
var _burst: Array[float] = []
var _sign_mat: ShaderMaterial
var _rects: Dictionary = {}
var _aw := 1.0
var _ah := 1.0


# PF-109a：同包对照要保留原来的逐处解码开销，不能在脚本预载时就把两套图都传到显存。
# 总开关与单项对照需共用PF-109a 的取值。
static var pf109a_baseline := PerfFlags.baseline("PF-109a")


static func portal_texture() -> Texture2D:
	# 门面和转场都用线性采样，公告也只画原图。共用同一路径的资源缓存，不另建带 mip 的副本。
	return _load_atlas("portal.webp", false)


static func _load_atlas(file: String, baseline_mips: bool) -> Texture2D:
	var path := DIR + file
	if not pf109a_baseline:
		return load(path) as Texture2D

	# 仅对照组读取原始字节，招牌的各向异性过滤需要完整的 mip 链。
	path += ".bin"
	var im := Image.new()
	if im.load_webp_from_buffer(FileAccess.get_file_as_bytes(path)) != OK:
		push_error("[学院] 贴图读不出来：" + path)
		im = Image.create(4, 4, false, Image.FORMAT_RGBA8)
	if baseline_mips:
		im.generate_mipmaps()
	return ImageTexture.create_from_image(im)


func setup(c: Node3D, is_mobile: bool) -> void:
	campus = c
	mobile = is_mobile
	_build_portals()
	_build_signs()
	_build_lamps()


# ====================================================================
#  传送门
# ====================================================================
func _build_portals() -> void:
	var tex := portal_texture()
	var gd: Dictionary = campus.data["gate"]
	var ri := float(gd["ri"])
	var cy := float(gd["c"])
	var quad := QuadMesh.new()
	quad.size = Vector2(ri, ri) * 2.0
	var dia := _diamond()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in campus.gates.size():
		var d: Dictionary = campus.gates[i]
		var n: Node3D = campus.gate_nodes[i]
		var m := ShaderMaterial.new()
		m.shader = SH_PORTAL
		m.set_shader_parameter("pic", tex)
		m.set_shader_parameter("rect", Vector4(float(i % 3) / 3.0, floorf(float(i) / 3.0) / 2.0, 1.0 / 3.0, 0.5))
		m.set_shader_parameter("noise_tex", campus.noise_tex())
		var c1 := Color(str(d["col"]))
		var c2 := Color(str(d["col2"]))
		m.set_shader_parameter("col", Vector3(c1.r, c1.g, c1.b))
		m.set_shader_parameter("col2", Vector3(c2.r, c2.g, c2.b))
		var q := MeshInstance3D.new()
		q.name = "Portal"
		q.mesh = quad
		q.material_override = m
		q.position = Vector3(0.0, cy, -0.05)
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(q)
		portals.append(m)
		portal_nodes.append(q)
		campus.night_mats.append(m)
		for k: Array in [_near, _near_to, _lock, _lock_to, _burst]:
			k.append(0.0)
		# 吸进门里的碎片
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = dia
		mm.instance_count = 10 if mobile else 18
		for k in mm.instance_count:
			mm.set_instance_transform(k, Transform3D.IDENTITY)
			mm.set_instance_color(k, c1 if k % 3 == 0 else (c2 if k % 3 == 1 else Color.WHITE))
			mm.set_instance_custom_data(k, Color(rng.randf(), rng.randf() * TAU, ri * rng.randf_range(0.35, 0.92), rng.randf_range(0.10, 0.22)))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		var mmat := ShaderMaterial.new()
		mmat.shader = SH_MOTES
		mi.material_override = mmat
		mi.position = Vector3(0.0, cy, 0.2)
		mi.custom_aabb = AABB(Vector3(-7, -7, -1), Vector3(14, 14, 10))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(mi)
		_motes.append(mi)
		if not mobile:
			var o := OmniLight3D.new()
			o.light_color = c1.lerp(Color.WHITE, 0.15)
			o.omni_range = 15.0
			o.omni_attenuation = 1.2
			o.light_energy = 0.0
			o.light_specular = 0.0
			o.shadow_enabled = false
			o.position = Vector3(0.0, 4.2, 3.2)
			n.add_child(o)
			_omnis.append(o)


func _diamond() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var up := Vector3(0, 1.5, 0)
	var dn := Vector3(0, -1.5, 0)
	var r: Array[Vector3] = [Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(0, 0, -1)]
	for i in 4:
		var a := r[i]
		var b := r[(i + 1) % 4]
		var sh := 1.0 if i % 2 == 0 else 0.82
		for p: Vector3 in [a, up, b, b, dn, a]:
			st.set_color(Color(sh, sh, sh))
			st.add_vertex(p)
	return st.commit()


func set_gate(i: int, near: float, lock: float) -> void:
	_near_to[i] = near
	_lock_to[i] = lock


## 有人进了这座门：火环往里一收（不闪屏）
func burst(i: int) -> void:
	_burst[i] = 1.0


func _process(dt: float) -> void:
	if campus == null or not is_visible_in_tree():
		return
	for i in portals.size():
		var n0 := _near[i]
		var l0 := _lock[i]
		var b0 := _burst[i]
		_near[i] = move_toward(n0, _near_to[i], dt * 2.0)
		_lock[i] = move_toward(l0, _lock_to[i], dt * 2.0)
		_burst[i] = move_toward(b0, 0.0, dt * 0.9)
		if n0 != _near[i]:
			portals[i].set_shader_parameter("near_k", _near[i])
		if l0 != _lock[i]:
			portals[i].set_shader_parameter("lock_k", _lock[i])
			_motes[i].visible = _lock[i] < 0.5
		if b0 != _burst[i]:
			portals[i].set_shader_parameter("burst", sin(_burst[i] * PI) if _burst[i] > 0.0 else 0.0)
	for i in _omnis.size():
		_omnis[i].light_energy = (0.25 + 1.5 * float(campus.night)) * (0.35 if _lock[i] > 0.5 else 1.0)
		_omnis[i].visible = float(campus.night) > 0.05


# ====================================================================
#  招牌
# ====================================================================
func _build_signs() -> void:
	var js: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "signs.json"))
	_rects = js["r"]
	_aw = float(js["w"])
	_ah = float(js["h"])
	_sign_mat = ShaderMaterial.new()
	_sign_mat.shader = SH_SIGN
	_sign_mat.set_shader_parameter("atlas", _load_atlas("signs.webp", true))
	campus.night_mats.append(_sign_mat)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var info: Dictionary = campus.info
	# 六块门牌：嵌在环顶，前后都能看
	var gd: Dictionary = campus.data["gate"]
	for d: Dictionary in campus.gates:
		var yaw := float(d["yaw"])
		var b := Basis(Vector3.UP, yaw)
		var o := Vector3(float(d["x"]), float(gd["c"]) + float(gd["ro"]) + 0.35, float(d["z"]))
		var nm := "gate_" + str(d["id"])
		_quad(st, nm, Transform3D(b * Basis(Vector3.RIGHT, 0.10), o + b * Vector3(0, 0, 1.45)), 2.55, 1.0)
		_quad(st, nm, Transform3D(b * Basis(Vector3.UP, PI), o + b * Vector3(0, 0, -1.25)), 2.55, 1.0)
	# 主楼
	_both(st, "logo", _v(info["logo"]), 0.0, 0.0, 5.6, 1.0)
	_quad(st, "crest", Transform3D(Basis.IDENTITY, _v(info["emblem"]) + Vector3(0, -0.35, 0.05)), 3.0, 0.0)
	var nz := float(campus.data["nz"])      # 主楼那一整块往北推了多少（layout.NZ）
	for sx: float in [-1.0, 1.0]:
		_quad(st, "banner_navy", Transform3D(Basis.IDENTITY, Vector3(sx * 12.0, 13.2, -63.1 + nz)), 8.8, 0.0)
		_quad(st, "banner_blue" if sx < 0.0 else "banner_pink", Transform3D(Basis.IDENTITY, Vector3(sx * 20.0, 13.2, -63.1 + nz)), 8.8, 0.0)
	for w: Dictionary in info["banners"]:
		var yw := float(w["yaw"])
		var bw := Basis(Vector3.UP, yw)
		for e: float in [-1.0, 1.0]:
			_quad(st, "banner_navy", Transform3D(bw, Vector3(float(w["x"]), float(w["y"]), float(w["z"])) + bw * Vector3(e * 8.4, 0.2, float(w["off"]))), 7.0, 0.0)
	# 迎宾图腾
	var ti := 0
	for t: Array in info["totems"]:
		var nm := "banner_blue" if ti == 0 else "banner_pink"
		for f: float in [1.0, -1.0]:
			_quad(st, nm, Transform3D(Basis(Vector3.UP, 0.0 if f > 0.0 else PI), Vector3(float(t[0]) - 0.2, float(t[1]) + 5.4, float(t[2]) + f * 0.42)), 7.6, 1.0)
		ti += 1
	# 两栋大屏楼
	for r: Dictionary in info["roof_signs"]:
		_both(st, "roof_w" if float(r["side"]) < 0.0 else "roof_e", _v(r["pos"]), float(r["yaw"]), 0.12, 4.2, 1.0)
	for r: Dictionary in info["blades"]:
		var by := Basis(Vector3.UP, float(r["yaw"]))
		var nm := "blade_w" if float(r["side"]) < 0.0 else "blade_e"
		for e: float in [1.0, -1.0]:
			_quad(st, nm, Transform3D(by * Basis(Vector3.UP, e * PI * 0.5), _v(r["pos"]) + by * Vector3(e * 0.33, 0, 0)), 7.4, 1.0)
	for side: String in ["notice", "rank"]:
		var sc: Dictionary = info["screens"][side]
		var bs := Basis(Vector3.UP, float(sc["yaw"]))
		var p := _v(sc["pos"])
		_quad(st, "door_w" if side == "notice" else "door_e", Transform3D(bs, Vector3(p.x, 4.72, p.z) + bs * Vector3(0, 0, -0.30)), 1.25, 1.0)
	var tn := 0
	for t: Array in info["terminals"]:
		_both(st, "lb_notice" if tn == 0 else "lb_rank", Vector3(float(t[0]), 2.75, float(t[1])), float(t[2]), 0.03, 1.0, 1.0)
		tn += 1
	# 校门、擂台大屏
	_both(st, "gate_plate", _v(info["school_gate"]) + Vector3(0, -0.1, 0), 0.0, 0.95, 2.3, 0.0)
	for a: Dictionary in info["arena_screens"]:
		var ab := Basis(Vector3.UP, float(a["yaw"]))
		_quad(st, "arena_w" if float(a["side"]) < 0.0 else "arena_e", Transform3D(ab, _v(a["pos"]) + ab * Vector3(0, 0, 0.1)), 8.0, 1.0)
	var mi := MeshInstance3D.new()
	mi.name = "Signs"
	mi.mesh = st.commit()
	mi.material_override = _sign_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	# 飞艇上的字幕跟着飞艇走
	var s2 := SurfaceTool.new()
	s2.begin(Mesh.PRIMITIVE_TRIANGLES)
	for e: float in [1.0, -1.0]:
		_quad(s2, "blimp", Transform3D(Basis(Vector3.UP, 0.0 if e > 0.0 else PI), Vector3(0.2, -0.2, e * 2.86)), 3.1, 1.0)
	var bm := MeshInstance3D.new()
	bm.mesh = s2.commit()
	bm.material_override = _sign_mat
	bm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	campus.blimp.add_child(bm)


static func _v(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


## 正反两面都贴一张（反面的字也是正的）
func _both(st: SurfaceTool, nm: String, pos: Vector3, yaw: float, off: float, h: float, glow: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	_quad(st, nm, Transform3D(b, pos + b * Vector3(0, 0, off)), h, glow)
	_quad(st, nm, Transform3D(b * Basis(Vector3.UP, PI), pos - b * Vector3(0, 0, off)), h, glow)


## 一块招牌：高 h 米（宽按图集里的比例），朝 xf 的 +z
func _quad(st: SurfaceTool, nm: String, xf: Transform3D, h: float, glow: float) -> void:
	var r: Array = _rects[nm]
	var w := h * float(r[2]) / float(r[3])
	var u0 := (float(r[0]) + 0.5) / _aw
	var u1 := (float(r[0]) + float(r[2]) - 0.5) / _aw
	var v0 := (float(r[1]) + 0.5) / _ah
	var v1 := (float(r[1]) + float(r[3]) - 0.5) / _ah
	var p: Array[Vector3] = [Vector3(-w, h, 0) * 0.5, Vector3(w, h, 0) * 0.5, Vector3(w, -h, 0) * 0.5, Vector3(-w, -h, 0) * 0.5]
	var uv: Array[Vector2] = [Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1)]
	for k: int in [0, 1, 2, 0, 2, 3]:
		st.set_normal(xf.basis * Vector3(0, 0, 1))
		st.set_uv(uv[k])
		st.set_uv2(Vector2(glow, 0.0))
		st.add_vertex(xf * p[k])


# ====================================================================
#  路灯的光斑（夜里）
# ====================================================================
func _build_lamps() -> void:
	var ls: Array = campus.info["lamps"]
	var pm := PlaneMesh.new()
	pm.size = Vector2(2, 2)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = pm
	mm.instance_count = ls.size() + campus.gates.size()
	var i := 0
	for l: Array in ls:
		var y := float(l[1])
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(4.6, 1.0, 4.6)), Vector3(float(l[0]), y + 0.125 + 0.015 * float(i % 3), float(l[2]))))
		mm.set_instance_color(i, Color(0.30, 0.25, 0.13))
		i += 1
	for k in campus.gates.size():
		var d: Dictionary = campus.gates[k]
		var c := Color(str(d["col"]))
		var yaw := float(d["yaw"])
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(1, 1, 1)) * Basis.from_scale(Vector3(6.5, 1.0, 7.5)), Vector3(float(d["x"]) + sin(yaw) * 10.5, 0.17, float(d["z"]) + cos(yaw) * 10.5)))
		mm.set_instance_color(i, Color(c.r * 0.22, c.g * 0.22, c.b * 0.22))
		i += 1
	var mi := MultiMeshInstance3D.new()
	mi.name = "LampPools"
	mi.multimesh = mm
	var m := ShaderMaterial.new()
	m.shader = SH_GLOW
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	campus.night_mats.append(m)
