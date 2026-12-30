extends Node3D
## CU-01 雨夜：雨丝（shaders/city_up/cu_rain.gdshader）+ 脚下的雨点溅开（cu_splash.gdshader），各一张 MultiMesh、各一个绘制。
## 雨多大由 city_mood 按时辰混出来的 rain 值给（set_k），0 = 整个藏起来、不画。负责人 12-17 定：雨夜不做任何反射。
## 手机档少画：雨丝 1100 根、溅点 120 个；桌面 3200 / 360。故意不写 class_name。

const SH_RAIN := preload("res://shaders/city_up/cu_rain.gdshader")
const SH_SPLASH := preload("res://shaders/city_up/cu_splash.gdshader")

var level: Node3D
var k := 0.0
var _rain: MultiMeshInstance3D
var _splash: MultiMeshInstance3D
var _rain_mat: ShaderMaterial
var _splash_mat: ShaderMaterial
var _tg := 0.0
var _cover := preload("res://scripts/city_harbor/rain_grid.gd").new()
var _where := Vector3.INF


func setup(lv: Node3D) -> void:
	level = lv
	var mobile := bool(lv.get("mobile"))
	_rain_mat = ShaderMaterial.new()
	_rain_mat.shader = SH_RAIN
	_splash_mat = ShaderMaterial.new()
	_splash_mat.shader = SH_SPLASH
	_cover.setup(_rain_mat,_splash_mat,mobile)
	_rain = _mm("Rain", 1100 if mobile else 3200, _rain_mat)
	_splash = _mm("Splash", 120 if mobile else 360, _splash_mat)
	if bool(lv.get("mobile")):
		_rain_mat.set_shader_parameter("box", Vector3(30.0, 22.0, 30.0))
	set_k(0.0)


func _mm(nm: String, n: int, mat: ShaderMaterial) -> MultiMeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	q.center_offset = Vector3(0.0, 0.0, 0.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = q
	mm.instance_count = n
	mm.custom_aabb = AABB(Vector3(-1.0e5, -1.0e4, -1.0e5), Vector3(2.0e5, 2.0e4, 2.0e5))
	var mi := MultiMeshInstance3D.new()
	mi.name = nm
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 16384.0
	add_child(mi)
	return mi


var _rain_was := false


## 雨多大 0~1
func set_k(v: float) -> void:
	k = clampf(v, 0.0, 1.0)
	if _rain == null:
		return
	var on := k > 0.01
	_rain.visible = on
	if not on:
		_splash.visible = false      # 打开由 _process 按镜头离地高度定（别每次刷雨量都把它强行打开）
	elif not _rain_was:
		_tg = 0.0
		_cover.restart()
	_rain_was = on
	_rain_mat.set_shader_parameter("amount", k)
	_splash_mat.set_shader_parameter("amount", k)


func _process(dt: float) -> void:
	if k <= 0.01 or level == null:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var p := cam.global_position
	var w: Object = level.get("world")
	if w == null:
		return
	_cover.update(w,p,dt)
	_tg -= dt
	if _tg > 0.0 and p.distance_squared_to(_where)<16.0:
		return
	_tg = 0.25
	_where=p
	var gy := float(w.call("floor_at", p.x, p.z, p.y + 0.5))
	# 飞高后，地面的水圈小到不足一个像素。
	_splash.visible = p.y - gy < 30.0
