extends RefCounted
## 「牵丝之神」的特效和声音小工具：全部走 NovaFx（nv.gd）的组合技 + 自己的几条合成音。只画不判。故意不写 class_name。

const Nv := preload("res://scripts/nova_fx/nv.gd")
const Sfx := preload("res://scripts/sfx.gd")
const SH_MARK := preload("res://shaders/puppet_god/pg_mark.gdshader")
const SH_CITY := preload("res://shaders/puppet_god/pg_city.gdshader")

## 丝线金 → 玫瑰 → 紫；神亲自动手时换成绯红金
const PAL_SILK := {
	"c_core": Color(1.0, 1.0, 0.92), "c_hot": Color(1.0, 0.90, 0.52), "c_body": Color(1.0, 0.66, 0.20),
	"c_deep": Color(0.84, 0.24, 0.34), "c_dark": Color(0.24, 0.05, 0.26), "band": 0.6,
}
const PAL_GOD := {
	"c_core": Color(1.0, 0.99, 0.94), "c_hot": Color(1.0, 0.80, 0.56), "c_body": Color(1.0, 0.30, 0.30),
	"c_deep": Color(0.68, 0.05, 0.28), "c_dark": Color(0.16, 0.01, 0.16), "band": 0.6,
}
const PAL_ICE := {
	"c_core": Color(1.0, 1.0, 1.0), "c_hot": Color(0.86, 0.90, 1.0), "c_body": Color(0.58, 0.52, 1.0),
	"c_deep": Color(0.42, 0.18, 0.78), "c_dark": Color(0.08, 0.03, 0.24), "band": 0.55,
}

static var _st := {}
static var _pool: Array = []
static var _next := 0
static var counts := {}


# ---------- 声音 ----------

static func snd(name: String, db := 0.0, pitch := 1.0) -> AudioStreamPlayer:
	if not Nv.ok():
		return null
	if not _st.has(name):
		_st[name] = load("res://assets/puppet_god/%s.wav" % name)
	while _pool.size() > 0 and not is_instance_valid(_pool[0]):
		_pool.clear()
	if _pool.is_empty():
		for i in 10:
			var p := AudioStreamPlayer.new()
			Nv.root.add_child(p)
			_pool.append(p)
	_next = (_next + 1) % _pool.size()
	var pl: AudioStreamPlayer = _pool[_next]
	pl.stream = _st[name]
	pl.volume_db = db
	pl.pitch_scale = maxf(pitch, 0.05)
	pl.play()
	counts[name] = int(counts.get(name, 0)) + 1
	return pl


static func reset() -> void:
	_pool.clear()


# ---------- 斩线 ----------

static func mark() -> MeshInstance3D:
	var m := ShaderMaterial.new()
	m.shader = SH_MARK
	m.render_priority = 8
	var mi := MeshInstance3D.new()
	mi.mesh = Nv.quad2()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 30.0
	mi.top_level = true
	mi.visible = false
	return mi


## 砍在绷着的线上、还没断：一声拨弦 + 一撮火星
static func pluck(p: Vector3, n: int) -> void:
	snd("pg_tense", -7.0, 1.35 + 0.18 * float(n))
	Nv.flare(p, 2.2, 0.16, {"rays": 0.4, "spikes": 1.2, "spike_n": 4.0, "streak": 1.0, "ring": 0.3, "power": 0.6})
	Nv.sparks(p, 10, 16.0, 0.35, Vector3.ZERO, 2.0, 0.35, -8.0)


## 断了
static func snap(p: Vector3, dir: Vector3, big := 1.0) -> void:
	snd("pg_snap", 0.0 + 2.0 * (big - 1.0), randf_range(0.94, 1.06))
	Sfx.play("clash", -6.0, 1.5)
	Nv.flare(p, 5.5 * big, 0.3, {"rays": 0.8, "spikes": 1.4, "spike_n": 4.0, "streak": 1.4, "ring": 1.0, "core_r": 0.10, "power": 0.8})
	var side := dir.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 0.01 else Vector3.RIGHT
	var b := Basis(side, dir.normalized(), side.cross(dir.normalized()))
	Nv.slash(p, b, 6.5 * big, 2.5, 0.07, 0.28, 0.16)
	# 崩开的细丝：顺着线往两头弹
	for i in Nv.cnt(22):
		var s := 1.0 if i % 2 == 0 else -1.0
		var v := dir.normalized() * s * randf_range(14.0, 42.0) * big + Nv.rand_dir() * 9.0
		Nv.emit(Nv.SPARK, p, v, randf_range(0.35, 0.8), randf_range(0.25, 0.5), 0.06, 1.0, 1.8, -16.0, 2.0)
	Nv.glints(p, 2.5 * big, 6, 1.6, 0.5)
	Nv.embers(p, 2.0, 8, 0.35, 2.5, 1.4)


# ---------- 重击 ----------

## 砸在台面上
## 瓷粉的烟：库里的烟是墨色焦烟，按调色板的暗色反推一个染色，让它变成浅藕色
static func pale() -> Color:
	# 两档渲染器里颜色一个在线性、一个在显示色里相乘，系数不一样
	return Color(3.4, 10.0, 3.1) if RenderingServer.get_current_rendering_method() == "gl_compatibility" else Color(11.0, 28.0, 8.0)


static func slam(p: Vector3, r: float, k := 1.0) -> void:
	Nv.flare(p + Vector3.UP * r * 0.2, r * 1.1, 0.22, {"rays": 1.0, "spikes": 0.6, "streak": 0.8, "core_r": 0.08, "power": 0.55 * k})
	Nv.ring(p, r * 0.35, r * 2.0, 0.55, r * 0.7)
	Nv.light(p, r * 2.2, 0.6)
	Nv.sparks(p + Vector3.UP, int(26.0 * k), r * 4.2, clampf(r * 0.07, 0.3, 0.8), Vector3.UP, 1.2, 0.8, -26.0)
	Nv.shards(p, int(12.0 * k), r * 2.6, clampf(r * 0.10, 0.4, 1.1), 1.2, Color(0.95, 0.86, 1.0))
	for i in Nv.cnt(int(9.0 * k)):
		var a := TAU * float(i) / 9.0 + randf()
		var d := Vector3(cos(a), 0.25, sin(a))
		Nv.emit(Nv.SMOKE, p + d * r * 0.5, d * r * randf_range(1.6, 2.6), randf_range(0.7, 1.1), r * 0.35, r * randf_range(0.6, 0.9), 0.0, 2.4, 1.0, 0.0, randf_range(-0.5, 0.5), pale())
	Sfx.play("slam", 2.0, 0.7)
	Sfx.play("quake", -4.0, 0.9)


## 一道往外推的贴地环（跳起来躲）
static func shock(p: Vector3, r0: float, v: float, h: float, life: float) -> Node3D:
	return Nv.wave(p, r0, v, h, life, {"vis": 1.5, "kick": false, "heat": 0.85})


## 一把羽状的丝：从 p 往外四散的细光丝（不是实心尖刺）
static func burst(p: Vector3, r: float, n := 26) -> void:
	for i in Nv.cnt(n):
		var d := Nv.rand_dir()
		Nv.emit(Nv.SPARK, p + d * r * 0.2, d * r * randf_range(1.6, 3.6), randf_range(0.5, 1.1), r * 0.06, 0.04, 1.0, 1.6, 0.0, 2.4)
	for i in Nv.cnt(int(n * 0.4)):
		var d := Nv.rand_dir()
		Nv.emit(Nv.EMBER, p + d * r * 0.4, d * r * 0.5, randf_range(0.9, 1.8), 0.5, 0.2, 1.0, 0.6, 1.5)


## 碎瓷片：往外崩、翻着掉
static func porcelain(p: Vector3, n: int, spd: float, size := 0.9) -> void:
	Nv.shards(p, n, spd, size, 1.0, Color(1.0, 0.93, 0.96))
	Nv.shards(p, n / 3, spd * 1.2, size * 0.6, 1.2, Color(1.0, 0.78, 0.30))


## 化成光飘走（范围 ext 的一团）
static func dust(p: Vector3, ext: float, n: int, rise := 6.0, tint := Color(1.0, 0.92, 0.70)) -> void:
	for i in Nv.cnt(n):
		var o := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * ext
		Nv.emit(Nv.EMBER if i % 3 > 0 else Nv.STAR, p + o, Vector3(o.x * 0.15, rise * randf_range(0.5, 1.5), o.z * 0.15), randf_range(1.0, 2.4), randf_range(0.3, 0.8), 0.15, 1.0, 0.4, 1.0, 0.0, 0.0, tint)


# ---------- 吊着的楼（弹指飞楼 / 大招） ----------

static func building(size: Vector3, sd: float) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = BoxMesh.new()
	mm.instance_count = 3
	var tf := [Transform3D(Basis.IDENTITY.scaled(size), Vector3.ZERO),
			Transform3D(Basis.IDENTITY.scaled(Vector3(size.x * 0.64, size.y * 0.3, size.z * 0.64)), Vector3(0, -size.y * 0.65, 0)),
			Transform3D(Basis.IDENTITY.scaled(Vector3(size.x * 1.08, size.y * 0.035, size.z * 1.08)), Vector3(0, size.y * 0.5, 0))]
	for i in 3:
		mm.set_instance_transform(i, tf[i])
		mm.set_instance_color(i, [Color(0.98, 0.92, 0.95), Color(0.93, 0.84, 0.92), Color(1.0, 0.80, 0.40)][i])
		mm.set_instance_custom_data(i, Color(sd + float(i) * 0.3, 0.45, 0.0, 0.0))
	var m := ShaderMaterial.new()
	m.shader = SH_CITY
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = m
	mi.extra_cull_margin = 20.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.top_level = true
	return mi
