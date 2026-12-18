extends Node3D
## 涩谷远景地标（CE-01）：
##   · 东京铁塔：真实在涩谷正东约 4 公里。做成「跟着镜头的天际线剪影」：位置 = 镜头 + 正东方向 × D，整体缩成 D / 1500，永远在同一个方位、同一个视角大小
##     （不是世界里的物体，所以循环世界、邻格复制体都不用管；楼挡得住它，雾不影响它，颜色往地平线的雾色拉一点）。数据 / 尺寸参考 `_tasks/worlds/tokyo_tower`（333 米、大展望台 150、特别展望台 250）。
##   · 涩谷 Sky 塔：涩谷 Scramble Square（楼顶 219 米）楼顶竖一道细光柱，全城任何地方抬头都找得到（异环的「一座最高的塔当全城罗盘」）。
## 一张小着色器 shaders/city_ext/ce_far.gdshader（unshaded + fog_disabled）；光柱走分区共用的 ce_surf 材质。故意不写 class_name。

const Geom := preload("res://scripts/city_ext/ce_geom.gd")
const M := preload("res://scripts/city_ext/ce_mesh.gd")
const SH := preload("res://shaders/city_ext/ce_far.gdshader")

const ORANGE := Color(1.0, 0.26, 0.06)
const WHITE := Color(0.97, 0.96, 0.94)
const BEARING := 0.12          # 方位角（弧度，0 = 正东，朝南偏一点）：东京铁塔在涩谷东偏南一点点
const REAL_DIST := 1500.0         # 真实约 4 公里，按 1.5 公里画（视角高约 12°）：照实画只有几十个像素，认不出来

var level: Node3D
var mat: ShaderMaterial
var tower: MeshInstance3D
var _t := 0.0
var dist := 2000.0


func setup(lv: Node3D, kit: RefCounted, d: RefCounted) -> void:
	level = lv
	name = "CeFar"
	mat = ShaderMaterial.new()
	mat.shader = SH
	mat.set_shader_parameter("srgb_in", RenderingServer.get_current_rendering_method() != "gl_compatibility")
	tower = MeshInstance3D.new()
	tower.name = "TokyoTower"
	tower.mesh = _tower_mesh().to_mesh(mat)
	tower.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tower.custom_aabb = AABB(Vector3(-100, -10, -100), Vector3(200, 360, 200))
	add_child(tower)
	_beacon(kit, d)
	_follow()


func _beacon(kit: RefCounted, d: RefCounted) -> void:
	var names: Array = (d.get("meta") as Dictionary).get("named", [])
	var p := Vector2(142.9, 117.4)
	var top := 219.5
	for n: Dictionary in names:
		if str(n.get("name", "")).contains("スクランブルスクエア") and n.get("top") != null:
			p = Vector2(float(n["x"]), float(n["z"]))
			top = float(n["top"])
	var g := M.new()
	var c := Color(0.55, 0.92, 1.0, 0.10)
	g.prism(Vector3(p.x, top, p.y), 8, 1.1, 0.4, 120.0, M.FLAT, c, c, false, true)
	g.prism(Vector3(p.x, top, p.y), 8, 3.0, 2.2, 6.0, M.FLAT, Color(0.30, 0.50, 0.9), Color(0.55, 0.85, 1.0, 0.2), true)
	for i in 12:
		var a0 := TAU * float(i) / 12.0
		var a1 := TAU * float(i + 1) / 12.0
		g.beam(Vector3(p.x + cos(a0) * 7.0, top + 40.0, p.y + sin(a0) * 7.0), Vector3(p.x + cos(a1) * 7.0, top + 40.0, p.y + sin(a1) * 7.0), 0.5, 0.5, M.FLAT, c)
	kit.call("node", self, g, "SkyBeacon", 1.0, false, 2400.0)


func _process(dt: float) -> void:
	_t += dt
	_follow()
	if _t > 0.5:
		_t = 0.0
		_tint()


func _follow() -> void:
	var cam: Camera3D = null
	var rig: Variant = level.get("cam")
	if rig != null:
		cam = (rig as Object).get("cam") as Camera3D
	if cam == null or not is_instance_valid(cam):
		return
	var far := cam.far
	dist = minf(far * 0.86, 2000.0)
	var dir := Vector3(cos(BEARING), 0.0, sin(BEARING))
	var cp := cam.global_position
	var s := dist / REAL_DIST
	tower.global_transform = Transform3D(Basis(Vector3.UP, -BEARING + PI * 0.0).scaled(Vector3.ONE * s), Vector3(cp.x, cp.y * (1.0 - s), cp.z) + dir * dist)      # 高度也按比例缩：飞高了塔尖仍然露在地平线上


func _tint() -> void:
	var cel: Dictionary = level.get("cel")
	if cel.is_empty():
		return
	var hz: Color = cel.get("haze", Color(0.86, 0.68, 0.78))
	var lit: Color = cel.get("lit", Color(1, 1, 1))
	mat.set_shader_parameter("haze_col", Vector3(hz.r, hz.g, hz.b))
	mat.set_shader_parameter("haze", clampf(float(cel.get("haze_k", 0.4)) * 0.2, 0.0, 0.12))
	mat.set_shader_parameter("dim", clampf(maxf(lit.r, maxf(lit.g, lit.b)) * 0.75, 0.35, 0.8))


static func _tower_mesh() -> Geom:
	var g := Geom.new()
	# 四条腿：从 (±40, 0, ±40) 到大展望台下沿 (±22, 130, ±22)，橙白相间分段
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for cn: Vector2 in corners:
		_banded(g, Vector3(cn.x * 40.0, 0.0, cn.y * 40.0), Vector3(cn.x * 22.0, 130.0, cn.y * 22.0), 9.5, 6)
		_banded(g, Vector3(cn.x * 22.0, 150.0, cn.y * 22.0), Vector3(cn.x * 8.0, 245.0, cn.y * 8.0), 7.0, 5)
		# 底部的腿间拱（横梁）
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		g.beam(Vector3(a.x * 38.0, 22.0, a.y * 38.0), Vector3(b.x * 38.0, 22.0, b.y * 38.0), 4.0, 4.0, ORANGE)
		g.beam(Vector3(a.x * 30.0, 70.0, a.y * 30.0), Vector3(b.x * 30.0, 70.0, b.y * 30.0), 4.0, 4.0, WHITE)
		g.beam(Vector3(a.x * 22.0, 130.0, a.y * 22.0), Vector3(b.x * 22.0, 130.0, b.y * 22.0), 4.0, 4.0, ORANGE)
		# 交叉斜撑
		g.beam(Vector3(a.x * 38.0, 22.0, a.y * 38.0), Vector3(b.x * 30.0, 70.0, b.y * 30.0), 2.6, 2.6, ORANGE)
		g.beam(Vector3(b.x * 38.0, 22.0, b.y * 38.0), Vector3(a.x * 30.0, 70.0, a.y * 30.0), 2.6, 2.6, ORANGE)
		g.beam(Vector3(a.x * 30.0, 70.0, a.y * 30.0), Vector3(b.x * 22.0, 130.0, b.y * 22.0), 2.6, 2.6, WHITE)
		g.beam(Vector3(b.x * 30.0, 70.0, b.y * 30.0), Vector3(a.x * 22.0, 130.0, a.y * 22.0), 2.6, 2.6, WHITE)
		g.beam(Vector3(a.x * 15.0, 190.0, a.y * 15.0), Vector3(b.x * 15.0, 190.0, b.y * 15.0), 1.6, 1.6, ORANGE)
		g.beam(Vector3(a.x * 15.0, 190.0, a.y * 15.0), Vector3(b.x * 8.0, 245.0, b.y * 8.0), 1.2, 1.2, WHITE)
	# 大展望台 / 特别展望台
	g.box(Vector3(0, 128.0, 0), Vector3(54.0, 12.0, 54.0), 0.0, ORANGE.darkened(0.15), ORANGE)
	g.box(Vector3(0, 140.0, 0), Vector3(50.0, 7.0, 50.0), 0.0, WHITE.darkened(0.1), WHITE)
	g.box(Vector3(0, 240.0, 0), Vector3(20.0, 8.0, 20.0), 0.0, ORANGE.darkened(0.15), ORANGE)
	g.box(Vector3(0, 248.0, 0), Vector3(15.0, 5.0, 15.0), 0.0, WHITE.darkened(0.1), WHITE)
	# 天线：橙白相间的细杆，顶端一盏红灯
	_banded(g, Vector3(0, 253.0, 0), Vector3(0, 333.0, 0), 6.0, 8)
	g.box(Vector3(0, 331.0, 0), Vector3(3.0, 5.0, 3.0), 0.0, Color(1.0, 0.1, 0.1, 0.1), Color(1.0, 0.1, 0.1, 0.1))
	return g


static func _banded(g: Geom, a: Vector3, b: Vector3, w: float, n: int) -> void:
	for i in n:
		var t0 := float(i) / float(n)
		var t1 := float(i + 1) / float(n)
		var c := ORANGE if i % 2 == 0 else WHITE
		# 越往上越细
		var k := 1.0 - 0.45 * t0
		g.beam(a.lerp(b, t0), a.lerp(b, t1), w * k, w * k, c)
