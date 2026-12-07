extends Node3D
## 剑武器的斩击刀光（2026-12-04，用户：「娜露梅_斩击重建核对版 这里面应该有个刀刃的攻击拖尾特效……应用在我们的剑武器上」）。
## 素材出处：H:\游戏资源\miniw_assets\碧蓝游戏特效\娜露梅_斩击重建核对版.zip 的 addons/narmaya_source（六段主刀光 4100~4150）。
## 只拷了要用的两个弧刃网格（032 / 039）、七张贴图，数据精简成 fx/narmaya/slashes.json（_tasks/sword_dao/make_assets.py 生成）。
## 播放逻辑照搬原包 source_effect.gd（MOVE 位移 / 旋转 / 尺寸衰减、EMMV 发射器、子特效延迟），改动：
##   · 数据 / 网格 / 贴图全局只读一次（原包每个实例都 parse 6MB 的 JSON）；
##   · tint：按剑的品质 / 觉醒给刀光重新上色（原色是蓝紫 / 绯红两套，tint_k=0 就是原色）；
##   · 跟着顿帧（Combat.time_scale）定格；放完自己删掉。
## 原包没做的 esp04 历史拖尾 / esp62 绯红附加层这里同样跳过。
## 故意不写 class_name：用 preload 引用。

const Combat := preload("res://scripts/combat.gd")
const SHADER := preload("res://shaders/narmaya_slash.gdshader")
const DATA_PATH := "res://fx/narmaya/slashes.json"
## 六段：蓝紫 第一段 / 斜切 / 二连击，绯红 第一段 / 斜切 / 连斩
const IDS: Array[String] = ["4100", "4110", "4120", "4130", "4140", "4150"]

static var _defs: Dictionary = {}
## 网格 / 贴图的缓存挂在 Vfx.root 的 meta 上（不放 static var：退出时资源会释放不掉）
static func _cache() -> Dictionary:
	if Vfx.root != null and is_instance_valid(Vfx.root):
		if not Vfx.root.has_meta("narmaya_cache"):
			Vfx.root.set_meta("narmaya_cache", {})
		return Vfx.root.get_meta("narmaya_cache")
	return {}

var effect_id := "4100"
var playback_speed := 1.0
var duration := 0.9
var tint := Color.WHITE
var tint_k := 0.0
var alpha_k := 1.0

var _space: Node3D
var _tracks: Array[Dictionary] = []
var _elapsed := 0.0
var _lead := 0.0               # 原包前面有一段等角色起手的空白（约 0.25 秒）：跳过，刀光在命中那一刻就出
var _rng := RandomNumberGenerator.new()


## 按一剑的挥向摆刀光：center = 胸口，fwd = 面朝，swing = 剑往哪挥（和 fwd 垂直），r = 想要的半径（米）。
## 原包的刀光是绕角色竖轴横扫的一圈（半径约 1.6 米、胸口高 0.9）：这里把它的竖轴转到挥剑平面的法线上
static func place(parent: Node, center: Vector3, fwd: Vector3, swing: Vector3, r: float, id: String, col: Color, col_k: float, speed := 1.0) -> Node3D:
	var f := fwd.normalized() if fwd.length_squared() > 1e-6 else Vector3.FORWARD
	var sw := (swing - f * swing.dot(f))
	sw = sw.normalized() if sw.length_squared() > 1e-6 else f.cross(Vector3.UP).normalized()
	var n := sw.cross(f).normalized()
	var z := -f
	var x := n.cross(z).normalized()
	var s := r / 1.6
	var xf := Transform3D(Basis(x, n, z), center - n * 0.9 * s)
	return spawn(parent, xf, id, s, col, col_k, speed)


## 定到开出来之后 t 秒（小样 / 自检用）
func seek_rel(t: float) -> void:
	_seek(_lead + t)


## 在 parent 下放一段刀光。xf = 刀光的坐标系（原包是角色空间：Y 上、Z 前，胸口高 0.9 米），s = 缩放
static func spawn(parent: Node, xf: Transform3D, id: String, s: float, col: Color, col_k: float, speed := 1.0) -> Node3D:
	if parent == null or not _load_defs():
		return null
	var n: Node3D = (load("res://scripts/narmaya_slash.gd") as GDScript).new()
	n.effect_id = id
	n.tint = col
	n.tint_k = col_k
	n.playback_speed = speed
	parent.add_child(n)
	n.global_transform = xf
	n.scale = Vector3.ONE * s
	n._play()
	return n


static func _load_defs() -> bool:
	if _defs.is_empty():
		var txt := FileAccess.get_file_as_string(DATA_PATH)
		var d: Variant = JSON.parse_string(txt)
		if d is Dictionary:
			_defs = d
	return not _defs.is_empty()


static func _res(path: String) -> Resource:
	if path.is_empty():
		return null
	var c := _cache()
	if not c.has(path):
		c[path] = load(path)
	return c[path]


static func _mesh(path: String) -> Mesh:
	var key := "mesh:" + path
	var c := _cache()
	if c.has(key):
		return c[key]
	var m: Mesh = null
	var ps := _res(path) as PackedScene
	if ps != null:
		var r := ps.instantiate()
		var found := r.find_children("*", "MeshInstance3D", true, false)
		if not found.is_empty():
			m = (found[0] as MeshInstance3D).mesh
		r.free()
	c[key] = m
	return m


## 第一次用之前预热：读数据、网格、贴图（载入页里调一下，免得第一刀卡）
static func warm() -> void:
	if not _load_defs():
		return
	for id: String in _defs:
		for r: Dictionary in _defs[id]:
			if int(r["esp"]) == 0:
				_mesh(str(r["mesh"]))
				_res(str(r["tex"]))
				_res(str(r["mask"]))


static func _v(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


static func _c(a: Array) -> Color:
	return Color(float(a[0]), float(a[1]), float(a[2]), float(a[3]))


func _rv(a: Array) -> Vector3:
	var v := _v(a)
	return Vector3(_rng.randf_range(-absf(v.x), absf(v.x)), _rng.randf_range(-absf(v.y), absf(v.y)), _rng.randf_range(-absf(v.z), absf(v.z)))


static func _basis(deg: Vector3) -> Basis:
	var a := deg * (PI / 180.0)
	return Basis(Vector3.BACK, a.z) * Basis(Vector3.UP, a.y) * Basis(Vector3.RIGHT, a.x)


func _play() -> void:
	_space = Node3D.new()
	_space.scale = Vector3(1.0, 1.0, -1.0)
	add_child(_space)
	_rng.seed = effect_id.hash()
	_expand(effect_id, -1, 0.0, 0)
	_lead = 99.0
	for t: Dictionary in _tracks:
		if t["node"] != null:
			_lead = minf(_lead, float(t["start"]))
	if _lead > 90.0:
		_lead = 0.0
	_seek(_lead)


func _expand(id: String, parent_track: int, start: float, depth: int) -> void:
	if depth > 6 or not _defs.has(id):
		return
	for r: Dictionary in _defs[id]:
		var esp := int(r["esp"])
		var mv: Dictionary = r["move"]
		var ex := Transform3D.IDENTITY
		var ec := Color.WHITE
		if r.has("em"):
			var em: Dictionary = r["em"]
			var er := _v(em["rotation"]) + _rv(em["random_rotation"])
			var ep := _v(em["position"]) + _rv(em["random_position"])
			var es := Vector3(float(em["size"][1]), float(em["size"][0]), float(em.get("depth_size", 1.0)))
			ex = Transform3D(_basis(er) * Basis.from_scale(es), ep)
			ec = _c(em["color"])
		var idx := _tracks.size()
		var t := {"r": r, "parent": parent_track, "start": start + float(r["delay"]) / 60.0,
			"pos": _v(mv["position"]) + _rv(mv["random_position"]),
			"vel": _v(mv["velocity"]) + _rv(mv["random_velocity"]),
			"rot": _v(mv["rotation"]) + _rv(mv["random_rotation"]),
			"spin": _v(mv["rotation_speed"]) + _rv(mv["random_rotation_speed"]),
			"em": ex, "ec": ec, "world": Transform3D.IDENTITY, "col": Color.WHITE, "on": false, "node": null}
		_tracks.append(t)
		if esp == 2:
			var ch := str(r.get("child", ""))
			if ch != "":
				_expand(ch, idx, float(t["start"]), depth + 1)
			continue
		var mesh := _mesh(str(r["mesh"]))
		if mesh == null:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("color_texture", _res(str(r["tex"])))
		var mask := str(r["mask"])
		m.set_shader_parameter("use_mask", mask != "")
		if mask != "":
			m.set_shader_parameter("mask_texture", _res(mask))
		m.set_shader_parameter("brightness", float(r["bright"]))
		var uv: Array = r["uv"]
		m.set_shader_parameter("uv_scale", Vector2(float(uv[0]), float(uv[1])))
		m.set_shader_parameter("uv_velocity", Vector2(float(uv[2]), float(uv[3])) / 6000.0)
		m.set_shader_parameter("uv_offset", Vector2(float(uv[4]), float(uv[5])))
		var mu: Array = r["muv"]
		m.set_shader_parameter("mask_scale", Vector2(float(mu[0]), float(mu[1])))
		m.set_shader_parameter("mask_velocity", Vector2(float(mu[2]), float(mu[3])) / 6000.0)
		m.set_shader_parameter("mask_offset", Vector2(float(mu[4]), float(mu[5])))
		m.set_shader_parameter("tint", tint)
		m.set_shader_parameter("tint_k", tint_k)
		mi.material_override = m
		mi.visible = false
		_space.add_child(mi)
		_tracks[idx]["node"] = mi


static func _series(f: float, n: float) -> float:
	if is_equal_approx(f, 1.0):
		return n
	return (1.0 - pow(maxf(f, 0.00001), n)) / (1.0 - f)


func _seek(time: float) -> void:
	_elapsed = maxf(time, 0.0)
	for i in _tracks.size():
		var t: Dictionary = _tracks[i]
		var r: Dictionary = t["r"]
		var mv: Dictionary = r["move"]
		var frame := (_elapsed - float(t["start"])) * 60.0
		var age := maxf(0.0, frame)
		var p := int(t["parent"])
		var pw := Transform3D.IDENTITY
		var pc := Color.WHITE
		var pa := true
		if p >= 0:
			pw = _tracks[p]["world"]
			pc = _tracks[p]["col"]
			pa = bool(_tracks[p]["on"])
		var pos: Vector3 = t["pos"] + t["vel"] * _series(float(mv["speed_decay"]), age) + _v(mv["acceleration"]) * age * age * 0.5
		var rot: Vector3 = t["rot"] + t["spin"] * _series(float(mv["rotation_decay"]), age) * float(mv["rotation_decay"])
		var s: Array = mv["size_normal_raw"]
		var h := float(mv["size"][0]) + float(s[1]) * _series(float(s[3]), age) * float(s[3])
		var w := float(mv["size"][1]) + float(s[0]) * _series(float(s[2]), age) * float(s[2])
		var dz := float(mv.get("depth_size", 1.0)) + float(s[7]) * _series(float(s[8]), age) * float(s[8])
		var us := float(mv.get("uniform_size", 1.0)) + float(s[4]) * _series(float(s[5]), age) * float(s[5])
		var world: Transform3D = pw * t["em"] * Transform3D(_basis(rot) * Basis.from_scale(Vector3(w, h, dz) * us), pos)
		var col := _c(mv["color"])
		var fa := maxf(0.0, age - float(mv["color_start"]))
		var dc: Array = mv["color_normal_raw"]
		col *= Color(pow(maxf(float(dc[0]), 0.00001), fa), pow(maxf(float(dc[1]), 0.00001), fa),
			pow(maxf(float(dc[2]), 0.00001), fa), pow(maxf(float(dc[3]), 0.00001), fa))
		col *= pc
		col *= t["ec"]
		var on := frame >= 0.0 and pa and col.a > 0.001
		if int(r["life"]) > 0:
			on = on and age < float(r["life"])
		t["world"] = world
		t["col"] = col
		t["on"] = on
		var mi: MeshInstance3D = t["node"]
		if mi == null:
			continue
		mi.visible = on
		if on:
			mi.transform = world
			var m := mi.material_override as ShaderMaterial
			var c2 := col
			c2.a *= alpha_k
			m.set_shader_parameter("particle_color", c2)
			m.set_shader_parameter("effect_frame", age)


func _process(dt: float) -> void:
	_seek(_elapsed + dt * playback_speed * Combat.time_scale())
	if _elapsed - _lead >= duration:
		queue_free()
