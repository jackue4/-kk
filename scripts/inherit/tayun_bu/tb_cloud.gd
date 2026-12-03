extends Node3D
## 踏云步（2026-12-02）的一朵云：踏出来的、云梯的、觉醒开场托人的大云。挂在 Vfx.root 下（名 TbCloud），节点原点 = 顶面中心（能站的那一面，平的）。
## 生出来从扁到鼓（0.12 秒），到点散成小云团（最后 0.35 秒抖动渐隐 + 胀一点）。本机放的（solid = true）kit 判「脚下有没有云」时会认；
## 联机远端只是画面（solid = false）。不进地形碰撞，所以别人站不上去、也不会挡路（DESIGN 第十节）。
## 故意不写 class_name。

const TbFx := preload("res://scripts/inherit/tayun_bu/tb_fx.gd")

const NODE_NAME := "TbCloud"
const BORN := 0.12
const FADE := 0.35

var r := 1.1
var life := 4.0
var aw := false
var solid := false
var age := 0.0
var popped := false
var _mi: MeshInstance3D = null
var _mat: ShaderMaterial = null


## 放一朵云：pos = 顶面中心；r = 半径（米）；life = 存在秒数
static func spawn(pos: Vector3, radius: float, secs: float, aw_on: bool, is_solid: bool) -> Node3D:
	if not TbFx.ok():
		return null
	if not is_solid and TbFx.cam_d(pos) < 2.5 + radius * 2.0:
		return null      # 只是画面的云（远端 / 演出）贴着镜头就不放；能站的云照放（玩法要它）
	var me: Node3D = (load("res://scripts/inherit/tayun_bu/tb_cloud.gd") as GDScript).new()
	me.name = NODE_NAME
	me.set("r", radius)
	me.set("life", secs)
	me.set("aw", aw_on)
	me.set("solid", is_solid)
	Vfx.root.add_child(me)
	me.global_position = pos
	return me


func _ready() -> void:
	_mat = TbFx.cloud_mat(aw, 0.04, r)
	_mi = TbFx.mesh_node(TbFx.cloud_mesh(), _mat, self)
	_mi.rotation.y = randf() * TAU
	_mi.scale = Vector3(r * 0.7, r * 0.25, r * 0.7)
	_mat.set_shader_parameter("glow", 0.8)


func _process(dt: float) -> void:
	age += dt
	if age < BORN:
		var u := age / BORN
		var k := 1.0 + 0.18 * sin(u * PI)
		_mi.scale = Vector3(r * lerpf(0.7, 1.0, u) * k, r * lerpf(0.25, 1.0, u), r * lerpf(0.7, 1.0, u) * k)
	else:
		_mi.scale = Vector3.ONE * r
	_mat.set_shader_parameter("glow", maxf(0.8 - age * 3.0, 0.0))
	var left := life - age
	if left < FADE:
		var u2 := clampf(1.0 - left / FADE, 0.0, 1.0)
		TbFx.set_fade(_mat, 1.0 - u2)
		_mi.scale = Vector3(r * (1.0 + 0.25 * u2), r * (1.0 - 0.3 * u2), r * (1.0 + 0.25 * u2))
	if left <= 0.0:
		queue_free()


## 现在能不能站：没散、生出来了一半以上
func standable() -> bool:
	return solid and not popped and age > BORN * 0.5 and age < life - FADE * 0.5


func top_y() -> float:
	return global_position.y


## 脚底 p 在不在云顶面上方（水平半径里）
func under(p: Vector3) -> bool:
	var d := Vector2(p.x - global_position.x, p.z - global_position.z)
	return d.length() <= r * 0.95


## 被打散 / 收掉：炸成小云团，0.2 秒散完
func pop_out(burst := true) -> void:
	if popped:
		return
	popped = true
	solid = false
	if burst:
		TbFx.burst(global_position + Vector3.DOWN * 0.2 * r, aw, 0.8 * r, 6, 0.1)
	life = minf(life, age + 0.2)
	age = maxf(age, life - FADE)
