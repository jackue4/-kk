extends Node3D
## 上古传承「琉璃护体」的琉璃镜（2026-12-02；设计 DESIGN.md 第三节）—— 本机和对手机器上是同一个节点（对手那边由 remote_fx 的 FX_PANE 建）。
## 立着的六边形镜（宽 w、高 h、厚 0.15），镜心离地 h/2；法线 normal 水平。只画、不建碰撞（镜子不挡人、不挡近战）：
##   · 挡远程（只护主人）：kit 在 hurt_hook 里用 seg_hit(攻击方 → 我) 判这一下穿没穿过自己的镜子
##   · 折射：kit 的棱光弹 / 光束 seg_hit(弹的这一帧 a → b) 穿过 = 分光
## 长出来：从地里升起（0.3 秒，过冲一点回弹）+ 落地一圈晶刺 / 平躺波动；到时 / 被顶掉：碎成彩色晶块（不是闪电裂开）。
## ghost = 布镜时的虚影（抖动半透、不进组、不算数）。故意不写 class_name。

const LhFx := preload("res://scripts/inherit/liuli_huti/lh_fx.gd")

const GROUP := "lh17_pane"

var pid := 0                  # 编号（主人那边从 1 往上数；远端按编号认）
var owner_key := ""           # 谁的镜（本机 = 主角实例号；远端 = "r" + 编号，FX_PANE_END 按位置 + 编号找）
var aw := false
var life := 6.0
var w := 3.0
var h := 3.5
var normal := Vector3.FORWARD
var base := Vector3.ZERO      # 镜底中心（地面）
var ghost := false
var cage := false
var tilt := 0.0               # 镜穹上圈：镜面往里倾（弧度，绕镜子自己的横轴）
var _ms: Array = []
var _body: Node3D = null
var _t := 0.0
var _dead := false


## 立一面镜：base = 镜底中心（地面），normal = 镜面朝向（水平）
static func spawn(base_p: Vector3, n: Vector3, life_s: float, aw_on: bool, id: int, key: String, cage_on := false, ghost_on := false, tilt_r := 0.0) -> Node3D:
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return null
	var me: Node3D = (load("res://scripts/inherit/liuli_huti/lh_pane.gd") as GDScript).new()
	me.set("pid", id)
	me.set("owner_key", key)
	me.set("aw", aw_on)
	me.set("life", life_s)
	me.set("cage", cage_on)
	me.set("ghost", ghost_on)
	me.set("tilt", tilt_r)
	if cage_on:
		me.set("w", 4.2)
		me.set("h", 3.6)
	var nn := Vector3(n.x, 0.0, n.z)
	me.set("normal", nn.normalized() if nn.length_squared() > 1e-4 else Vector3.FORWARD)
	me.set("base", base_p)
	Vfx.root.add_child(me)
	return me


func _ready() -> void:
	if not ghost:
		add_to_group(GROUP)
		add_to_group(LhFx.GROUP)
	_ms = LhFx.mats(aw, 0.02)
	var parts: Array = LhFx.cage_pane_mesh() if cage else LhFx.pane_mesh()
	_body = LhFx.build(parts, _ms, self)
	global_transform = Transform3D(Basis.looking_at(-normal, Vector3.UP).rotated(Vector3.UP.cross(normal).normalized(), -tilt) if absf(tilt) > 1e-3 else Basis.looking_at(-normal, Vector3.UP), base)
	_body.position = Vector3(0.0, h * 0.5, 0.0)
	if ghost:
		LhFx.fade_all(_ms, 0.6)
		return
	# 从地里升起：先压扁在地下，0.3 秒长出来、过冲一点回弹
	_body.scale = Vector3(1.0, 0.05, 1.0)
	_body.position = Vector3(0.0, 0.1, 0.0)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_body, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_body, "position", Vector3(0.0, h * 0.5, 0.0), 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	LhFx.pulse(self, _ms, 0.7, 0.4)


## 镜心（世界）
func center() -> Vector3:
	if is_inside_tree():
		return global_transform * Vector3(0.0, h * 0.5, 0.0)
	return base + Vector3.UP * h * 0.5


func right() -> Vector3:
	return global_basis.x.normalized() if is_inside_tree() else Vector3.UP.cross(normal).normalized()


func up_axis() -> Vector3:
	return global_basis.y.normalized() if is_inside_tree() else Vector3.UP


func plane_n() -> Vector3:
	return global_basis.z.normalized() if is_inside_tree() else normal


## 线段 a → b 穿没穿过这面镜（六边形按外接矩形再收一点算）：穿过返回交点，没穿过返回 INF
func seg_hit(a: Vector3, b: Vector3, margin := 0.0) -> Vector3:
	if _dead or ghost:
		return Vector3.INF
	var c := center()
	var n := plane_n()
	var da := (a - c).dot(n)
	var db := (b - c).dot(n)
	if (da > 0.0) == (db > 0.0) or absf(da - db) < 1e-5:
		return Vector3.INF
	var t := da / (da - db)
	var x := a.lerp(b, t)
	var rel := x - c
	var u := absf(rel.dot(right()))
	var v := absf(rel.dot(up_axis()))
	if u > w * 0.5 + margin or v > h * 0.5 + margin:
		return Vector3.INF
	# 六边形：尖朝上下 —— 靠上下两头时横向收窄
	if v > h * 0.25 and u > (w * 0.5 + margin) * (1.0 - (v - h * 0.25) / (h * 0.25 + 0.01)) + 0.15:
		return Vector3.INF
	return x


## 挡下一箭 / 光穿过时：镜面上一圈彩光波纹 + 鼓亮一下
func ripple(p: Vector3) -> void:
	if _dead:
		return
	LhFx.ripple(p, normal, aw)
	LhFx.pulse(self, _ms, 0.6, 0.25)


func set_aw(on: bool) -> void:
	aw = on
	LhFx.apply_mats(_ms, aw)


## 虚影跟着布镜：挪到 base、朝 normal
func place(base_p: Vector3, n: Vector3) -> void:
	base = base_p
	var nn := Vector3(n.x, 0.0, n.z)
	normal = nn.normalized() if nn.length_squared() > 1e-4 else normal
	global_transform = Transform3D(Basis.looking_at(-normal, Vector3.UP), base)


## 碎掉（到时 / 被顶掉 / 镜穹塌）：彩色晶块炸开、抖动淡掉
func shatter() -> void:
	if _dead:
		return
	_dead = true
	remove_from_group(GROUP)
	LhFx.shatter(center(), 2.2 if not cage else 2.6, aw, base + Vector3.UP * 0.2)
	var tw := create_tween()
	tw.tween_method(func(f: float) -> void: LhFx.fade_all(_ms, f), 1.0, 0.0, 0.25)
	tw.tween_callback(queue_free)


var _cam_fade := 1.0


func _process(dt: float) -> void:
	if ghost or _dead:
		return
	_t += dt
	if _t >= life:
		shatter()
		return
	# 贴着镜头的镜子抖动淡到三成（手册：贴着镜头的不放 —— 3.5 米宽的镜子挡在镜头前会糊满半屏）
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		var d := cam.global_position.distance_to(center())
		var want := clampf((d - 4.0) / 7.0, 0.35, 1.0)
		if absf(want - _cam_fade) > 0.02:
			_cam_fade = move_toward(_cam_fade, want, dt * 4.0)
			LhFx.fade_all(_ms, _cam_fade)


## 找一面镜：本机按编号 + 主人；远端按编号 + 位置
static func find(key: String, id: int) -> Node3D:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return null
	for n: Node in Vfx.root.get_tree().get_nodes_in_group(GROUP):
		if is_instance_valid(n) and int(n.get("pid")) == id and str(n.get("owner_key")) == key:
			return n as Node3D
	return null


static func find_near(p: Vector3, id: int, within := 4.0) -> Node3D:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return null
	var best: Node3D = null
	var bd := within
	for n: Node in Vfx.root.get_tree().get_nodes_in_group(GROUP):
		if not is_instance_valid(n) or (id > 0 and int(n.get("pid")) != id):
			continue
		var d := (n as Node3D).call("center").distance_to(p) as float
		if d < bd:
			bd = d
			best = n as Node3D
	return best
