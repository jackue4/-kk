extends Node3D
## 学院夜空的流星（2026-12-14 用户：「到了晚上，天上有流星划过，流星的表现要精致一点，拖尾要浪漫」）。
## 天黑透了（daynight.night > 0.55）才下：隔 4~10 秒一颗，四分之一的机会是一阵 2~4 颗差不多平行的流星雨。
## 出在镜头前方 ±40° 的天上 900 米外，斜着往下划；尾巴由白转青 / 粉 / 金，里面一闪一闪的星屑；燃尽前头亮一下，熄了以后尾巴再留一会儿慢慢散。
## 一颗一个网格（一条带子，样子全在 ac_meteor.gdshader），同时最多 6 颗（手机 3 颗），不在天上就不画、不跑。
## 故意不写 class_name：用 preload 引用。

const SfxLib := preload("res://scripts/sfx.gd")
const SH := preload("res://shaders/academy/ac_meteor.gdshader")
const MAXN := 6
const DIST := 900.0
## 尾巴配色：[c1, c2]
const PALS: Array = [[Color("8fe3ff"), Color("b06bff")], [Color("ffb3e0"), Color("8a7dff")], [Color("ffe7a3"), Color("ff7fb8")], [Color("a6fff0"), Color("5fa8ff")]]

var daynight: Node                 # ac_daynight.gd
var hub: Node = null               # ac_hall.gd（单独看图时是空的）
var mobile := false
var frozen := false                # 看图：不动
var launched := 0                  # 一共下了几颗（自检数）
var _ms: Array = []                # 每颗：{mi, mat, start, dir, v, life, age, L}
var _free: Array = []
var _next := 3.0
var _queue: Array = []             # 流星雨里还没出来的：[还要等几秒, 参数]
var _rng := RandomNumberGenerator.new()
var _mesh: ArrayMesh


func _ready() -> void:
	_rng.randomize()
	_mesh = _strip(32 if mobile else 56)
	for i in (3 if mobile else MAXN):
		var mi := MeshInstance3D.new()
		mi.mesh = _mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-5000, -5000, -5000), Vector3(10000, 10000, 10000))   # 顶点全在着色器里搬，别让引擎剔掉
		var m := ShaderMaterial.new()
		m.shader = SH
		mi.material_override = m
		mi.visible = false
		add_child(mi)
		_free.append({"mi": mi, "mat": m})


## 一条带子：头那一小截（u < 0）是光晕，尾巴的顶点往头那边挤（头细节多）
func _strip(n: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var us: Array[float] = [-0.06, -0.03, 0.0]
	for i in range(1, n + 1):
		us.append(pow(float(i) / float(n), 1.7))
	for i in us.size() - 1:
		var q: Array[Vector2] = [Vector2(us[i], -1.0), Vector2(us[i], 1.0), Vector2(us[i + 1], -1.0), Vector2(us[i + 1], 1.0)]
		for k: int in [0, 2, 1, 1, 2, 3]:
			st.set_uv(q[k])
			st.add_vertex(Vector3.ZERO)
	return st.commit()


func _night() -> float:
	if daynight == null:
		return 1.0
	return smoothstep(0.55, 0.85, float(daynight.get("night"))) * (1.0 - float(daynight.get("space_k")))


func _cam() -> Camera3D:
	return get_viewport().get_camera_3d()


func _process(dt: float) -> void:
	if frozen:
		return
	var nk := _night()
	var on := nk > 0.01 and (hub == null or (bool(hub.get("active")) and str(hub.get("area")) == "town"))
	if on:
		_next -= dt
		if _next <= 0.0:
			_next = _rng.randf_range(4.0, 10.0)
			_spawn_wave()
	for k in range(_queue.size() - 1, -1, -1):
		var q: Array = _queue[k]
		q[0] = float(q[0]) - dt
		if float(q[0]) <= 0.0:
			_queue.remove_at(k)
			if on:
				_launch(q[1])
	for k in range(_ms.size() - 1, -1, -1):
		var m: Dictionary = _ms[k]
		m["age"] = float(m["age"]) + dt
		if not _push(m, nk):
			(m["mi"] as MeshInstance3D).visible = false
			_ms.remove_at(k)
			_free.append(m)


## 一次：一颗，或者一阵流星雨（同一个方向来、错开一点）
func _spawn_wave() -> void:
	var cam := _cam()
	if cam == null:
		return
	var p := _pick(cam)
	var n := 1 if _rng.randf() > 0.25 else _rng.randi_range(2, 4)
	_launch(p)
	for i in range(1, n):
		var q := p.duplicate()
		q["start"] = (p["start"] as Vector3) + (p["side"] as Vector3) * _rng.randf_range(-160.0, 160.0) + Vector3.UP * _rng.randf_range(-60.0, 60.0)
		q["pal"] = _rng.randi() % PALS.size()
		q["v"] = float(p["v"]) * _rng.randf_range(0.85, 1.15)
		_queue.append([_rng.randf_range(0.25, 0.9) * float(i), q])


func _pick(cam: Camera3D) -> Dictionary:
	var fw := -cam.global_basis.z
	var az := atan2(fw.x, fw.z) + _rng.randf_range(-0.7, 0.7)
	var el := _rng.randf_range(0.20, 0.52)      # 仰角 11°~30°：站着平视就看得到
	var out := Vector3(sin(az) * cos(el), sin(el), cos(az) * cos(el))
	var side := Vector3(cos(az), 0.0, -sin(az))
	var sx := -1.0 if _rng.randf() < 0.5 else 1.0
	var d := (side * sx * _rng.randf_range(0.75, 1.0) + Vector3.DOWN * _rng.randf_range(0.3, 0.55) - out * 0.1).normalized()
	return {"start": cam.global_position + out * DIST, "dir": d, "side": side, "v": _rng.randf_range(260.0, 380.0),
			"life": _rng.randf_range(1.3, 2.3), "L": _rng.randf_range(300.0, 480.0), "w": _rng.randf_range(3.2, 4.4), "pal": _rng.randi() % PALS.size()}


func _launch(p: Dictionary) -> void:
	if _free.is_empty():
		return
	var m: Dictionary = _free.pop_back()
	m.merge(p, true)
	m["age"] = 0.0
	var mat: ShaderMaterial = m["mat"]
	var pal: Array = PALS[int(p["pal"])]
	mat.set_shader_parameter("dir", p["dir"])
	mat.set_shader_parameter("width", p["w"])
	mat.set_shader_parameter("c1", pal[0])
	mat.set_shader_parameter("c2", pal[1])
	mat.set_shader_parameter("seed", _rng.randf_range(0.0, 50.0))
	(m["mi"] as MeshInstance3D).visible = true
	_ms.append(m)
	launched += 1
	if launched % 4 == 1:
		SfxLib.play("hub_meteor", -20.0, randf_range(0.9, 1.1))
	_push(m, _night())


## 推一帧：false = 散完了
func _push(m: Dictionary, nk: float) -> bool:
	var age := float(m["age"])
	var life := float(m["life"])
	const LINGER := 0.9
	if age > life + LINGER:
		return false
	var v := float(m["v"])
	var fly := minf(age, life)
	var travel := v * fly
	var head: Vector3 = (m["start"] as Vector3) + (m["dir"] as Vector3) * travel
	# 熄了以后尾巴往头那边缩一点、慢慢散
	var after := maxf(age - life, 0.0) / LINGER
	var L := minf(float(m["L"]), travel) * (1.0 - after * 0.35)
	var hk := smoothstep(0.0, 0.18, age) * (1.0 + 1.6 * exp(-pow((age - life * 0.92) / (life * 0.07), 2.0)))
	if age > life:
		hk *= maxf(0.0, 1.0 - (age - life) / 0.12)
	var mat: ShaderMaterial = m["mat"]
	mat.set_shader_parameter("head", head)
	mat.set_shader_parameter("len", maxf(L, 1.0))
	mat.set_shader_parameter("travel", travel)
	mat.set_shader_parameter("head_k", hk)
	mat.set_shader_parameter("bright", nk * (1.0 - after * after) * smoothstep(0.0, 0.12, age))
	return true


## 看图用：在镜头前摆几颗、定住
func demo(cam: Camera3D) -> void:
	frozen = true
	_rng.seed = 7
	for i in 3:
		var p := _pick(cam)
		p["pal"] = i % PALS.size()
		_launch(p)
		var m: Dictionary = _ms[_ms.size() - 1]
		m["age"] = float(p["life"]) * (0.55 + 0.2 * float(i))
		_push(m, 1.0)
