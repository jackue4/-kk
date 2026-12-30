extends Node3D
## NQ-01 新手任务 · 接头人（凛 / 小满 / 阿岬）。模型用学院里那几位学生（assets/academy/npc/，各 0.2~0.4 MB，大厅已经带着）。
## 站在固定点，走近了转过身看你，头顶写名字；打不着、不挡路、只有自己看得到。远了整个不画。
## 故意不写 class_name：const Npc := preload("res://scripts/quest/qs_npc.gd")。

const VK := preload("res://scripts/vivid/vk.gd")
const SH := preload("res://shaders/hero_skin.gdshader")      # 和主角同一份：学院那份光是按大厅的主光配的，拿到涩谷网页档会过曝成一片白
const DIR := "res://assets/academy/npc/"
const IDLE := "100100"
## 谁用哪个模型：[模型, 头顶多高（米）, 放大多少]（数字同 ac_people.gd 的 TOP）
const LOOK := {"rin": ["glasses", 1.88, 0.91], "komachi": ["bucket", 1.56, 1.06], "misaki": ["cyber", 1.76, 0.96]}
const NEAR := 9.0
const FAR := 90.0

var who := ""
var player: Node3D = null
var base_yaw := 0.0
var _ap: AnimationPlayer = null
var _tag: Label3D = null
var _acc := 0.0
var _yaw := 0.0


func setup(id: String, nm: String, p: Node3D, yaw: float, mobile: bool) -> void:
	who = id
	player = p
	base_yaw = yaw
	_yaw = yaw
	rotation.y = yaw
	var l: Array = LOOK[id]
	var ps: PackedScene = load(DIR + str(l[0]) + ".glb")
	var k := float(l[2])
	if ps != null:
		var body: Node3D = ps.instantiate()
		var mat := ShaderMaterial.new()
		mat.shader = SH
		mat.set_shader_parameter("albedo_tex", load(DIR + "npc.png"))
		for n: Node in body.find_children("*", "", true, false):
			if n is AnimationPlayer:
				_ap = n
			elif n is MeshInstance3D:
				var mi := n as MeshInstance3D
				mi.material_override = mat
				mi.extra_cull_margin = 60.0      # 模型节点上有 0.01 的缩放，这是模型自己的单位（厘米）
				if mobile:
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.scale *= k
		body.rotation.y = PI                     # 模型脸朝 -z，这边的朝向按 +z 算
		add_child(body)
		if _ap != null and _ap.has_animation(IDLE):
			_ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
			_ap.get_animation(IDLE).loop_mode = Animation.LOOP_LINEAR
			_ap.play(IDLE)
			_ap.advance(0.0)
	_tag = Label3D.new()
	_tag.text = nm
	_tag.font = VK.body()
	_tag.font_size = 44
	_tag.pixel_size = 0.0068
	_tag.outline_size = 14
	_tag.outline_modulate = Color(0.05, 0.045, 0.055)
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.position = Vector3(0.0, float(l[1]) * k + 0.34, 0.0)
	add_child(_tag)


func _process(dt: float) -> void:
	if not is_instance_valid(player):
		return
	var to := player.global_position - global_position
	var d := to.length()
	visible = d < FAR
	if not visible:
		return
	var want := atan2(to.x, to.z) if d < NEAR and d > 0.6 else base_yaw
	_yaw = lerp_angle(_yaw, want, 1.0 - exp(-dt * 5.0))
	rotation.y = _yaw
	_acc += dt
	if _ap != null and _acc >= (0.0 if d < 16.0 else 0.066):
		_ap.advance(minf(_acc, 0.2))
		_acc = 0.0
