extends StaticBody3D
## 上古传承「镇岳山印」的山峰（2026-12-02；设计 DESIGN.md 第三节）—— 本机和对手机器上是同一个节点（对手那边由 remote_fx 的 FX_PEAK 建）。
## 实心地形：StaticBody3D（碰撞层 1，跟地形一层）+ 圆柱碰撞（半径 2.4、高 = 山高）—— 两边各自本机都撞得到、挡得住视线（air_melee._seen 的射线）、站得上去。
## 只改各自本机的碰撞 / 画面，不远程改谁的位置（被拱起来的那一下往上飞走的是命中包）。
##   拱起：先在地下（压在地面以下）→ 0.35 秒升上来（过冲回弹）→ 0.15 秒后才开碰撞（顶飞的人先出去，不会卡进山里）
##   topple(dir)：绕底边往 dir 倒下（0.4 秒，碰撞立刻关），砸地之后碎掉
##   grow(h)：万仞 —— 长高；shake()：山震一下
##   到时 / end()：沉回地下 + 碎石
##   有人卡在山体里（被摆进来 / 拱起没顶出去）：抬到山顶（_physics_process），不让物理把人挤进地里
## 贴着镜头的山抖动淡到四成（手册：贴着镜头的不放）。故意不写 class_name。

const SyFx := preload("res://scripts/inherit/zhenyue_shanyin/sy_fx.gd")

const GROUP := "zs41_peak"
const RADIUS := 2.4          # 碰撞半径（米）
const WIDTH_K := 5.2         # 网格底宽 1.2 × 5.2 ≈ 6.2 米

var pid := 0
var owner_key := ""
var aw := false
var life := 6.0
var height := 5.0
var base := Vector3.ZERO
var mini := false
var _ms: Array = []
var _body: Node3D = null
var _shape: CollisionShape3D = null
var _t := 0.0
var _dead := false
var _toppled := false
var _cam_fade := 1.0


static func spawn(base_p: Vector3, h: float, life_s: float, aw_on: bool, id: int, key: String, small := false) -> Node3D:
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return null
	var me: Node3D = (load("res://scripts/inherit/zhenyue_shanyin/sy_peak.gd") as GDScript).new()
	me.set("pid", id)
	me.set("owner_key", key)
	me.set("aw", aw_on)
	me.set("life", life_s)
	me.set("height", h)
	me.set("base", base_p)
	me.set("mini", small)
	Vfx.root.add_child(me)
	return me


func _ready() -> void:
	add_to_group(GROUP)
	add_to_group(SyFx.GROUP)
	collision_layer = 1
	collision_mask = 0
	global_position = base
	rotation.y = randf() * TAU
	_ms = [SyFx.mat(aw, "rock", 0.03), SyFx.mat(aw, "seal", 0.03)]
	var wk := WIDTH_K * (0.55 if mini else 1.0)
	_body = SyFx.build(SyFx.peak_mesh(), _ms, self, Vector3(wk, height, wk))
	_shape = CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = RADIUS * (0.55 if mini else 1.0)
	cyl.height = height
	_shape.shape = cyl
	_shape.position = Vector3(0.0, height * 0.5, 0.0)
	_shape.disabled = true
	add_child(_shape)
	# 拱起：从地下升上来、过冲回弹；0.5 秒后开碰撞
	_body.position = Vector3(0.0, -height * 0.9, 0.0)
	var tw := create_tween()
	tw.tween_property(_body, "position", Vector3(0.0, 0.25, 0.0), 0.28).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tw.tween_property(_body, "position", Vector3.ZERO, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.1)
	tw.tween_callback(func() -> void:
		if not _toppled and not _dead and is_instance_valid(_shape):
			_shape.disabled = false)
	SyFx.quake(base, RADIUS * (0.8 if mini else 1.6), aw, not mini)
	SyFx.pulse(self, _ms, 0.5, 0.3)


func center() -> Vector3:
	return base + Vector3.UP * height * 0.5


func top() -> Vector3:
	return base + Vector3.UP * height


func solid() -> bool:
	return is_instance_valid(_shape) and not _shape.disabled


## 山震一下：抖一抖 + 山脚一圈震地
func shake() -> void:
	if _dead or _toppled or not is_instance_valid(_body):
		return
	var tw := create_tween()
	for i in 4:
		tw.tween_property(_body, "position", Vector3(randf_range(-0.15, 0.15), 0.08 * float(4 - i), randf_range(-0.15, 0.15)), 0.04)
	tw.tween_property(_body, "position", Vector3.ZERO, 0.05)
	SyFx.quake(base, 4.0, aw, true)


## 万仞：长到 h 米
func grow(h: float) -> void:
	if _dead or _toppled or h <= height:
		return
	height = h
	var wk := WIDTH_K * (0.55 if mini else 1.0)
	var tw := create_tween()
	tw.tween_property(_body, "scale", Vector3(wk, h, wk), 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if is_instance_valid(_shape):
		(_shape.shape as CylinderShape3D).height = h
		_shape.position = Vector3(0.0, h * 0.5, 0.0)
	SyFx.quake(base, 3.0, aw, true)


## 往 dir 倒下（绕底边转 90°，0.4 秒），落地砸一下、碎掉。返回倒下砸到的地面点
func topple(dir: Vector3) -> Vector3:
	var d := Vector3(dir.x, 0.0, dir.z)
	d = d.normalized() if d.length_squared() > 1e-4 else Vector3.FORWARD
	var land := base + d * (height * 0.85)
	if _dead or _toppled:
		return land
	_toppled = true
	remove_from_group(GROUP)
	if is_instance_valid(_shape):
		_shape.disabled = true
	var axis := Vector3.UP.cross(d).normalized()
	var start := global_transform
	var tw := create_tween()
	tw.tween_method(func(a: float) -> void:
		if not is_instance_valid(self):
			return
		var b := start.basis.rotated(axis, a)
		var pivot := base + d * RADIUS * 0.6
		var o := pivot + (start.origin - pivot).rotated(axis, a)
		global_transform = Transform3D(b, o), 0.0, PI * 0.5, 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		SyFx.slam(land, 2.6, aw)
		_crumble(0.25))
	return land


## 到时：沉回地下 + 碎石
func end() -> void:
	if _dead:
		return
	if is_instance_valid(_shape):
		_shape.disabled = true
	remove_from_group(GROUP)
	SyFx.quake(base, RADIUS * 1.2, aw, false)
	if is_instance_valid(_body):
		var tw := create_tween()
		tw.tween_property(_body, "position", Vector3(0.0, -height * 0.9, 0.0), 0.35).set_ease(Tween.EASE_IN)
	_crumble(0.35)


func _crumble(delay: float) -> void:
	_dead = true
	var tw := create_tween()
	tw.tween_interval(delay)
	tw.tween_method(func(f: float) -> void:
		for m: Variant in _ms:
			SyFx.set_fade(m as ShaderMaterial, f), 1.0, 0.0, 0.2)
	tw.tween_callback(queue_free)


## 有人卡在山体里（被瞬移 / 复位直接摆进来、或拱起时没被顶出去）：抬到山顶上站着。
## 不管的话物理会把人往下挤进地里（脚底在山底下面、来回抖），空战里算「落地」出了空战（2026-12-03 双开实测查出来的）。
## 只管本机的真人（Player）：木偶的位置由网络定，各自本机自己抬。查询用比山体小一圈的圆柱，贴着山壁 / 站在山顶的不算。
var _uq: PhysicsShapeQueryParameters3D = null


func _physics_process(_dt: float) -> void:
	if _dead or not solid() or not is_inside_tree():
		return
	if _uq == null:
		_uq = PhysicsShapeQueryParameters3D.new()
		_uq.shape = CylinderShape3D.new()
		_uq.collide_with_areas = false
		_uq.collision_mask = 0xFFFFFFFF
		_uq.exclude = [get_rid()]
	var cs := _uq.shape as CylinderShape3D
	cs.radius = maxf(RADIUS * (0.55 if mini else 1.0) - 0.35, 0.3)
	cs.height = maxf(height - 0.5, 0.5)
	_uq.transform = Transform3D(Basis.IDENTITY, base + Vector3.UP * (height * 0.5 - 0.1))
	for h: Dictionary in get_world_3d().direct_space_state.intersect_shape(_uq, 4):
		var b: Variant = h.get("collider")
		if b is Player and is_instance_valid(b):
			var pl := b as Player
			pl.global_position.y = base.y + height + 0.05
			pl.velocity.y = maxf(pl.velocity.y, 0.0)


func _process(dt: float) -> void:
	if _dead:
		return
	_t += dt
	if _t >= life and not _toppled:
		end()
		return
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		var d := cam.global_position.distance_to(center())
		var want := clampf((d - 3.5) / 4.0, 0.4, 1.0)
		if absf(want - _cam_fade) > 0.02:
			_cam_fade = move_toward(_cam_fade, want, dt * 4.0)
			for m: Variant in _ms:
				SyFx.set_fade(m as ShaderMaterial, _cam_fade)


static func find_near(p: Vector3, id: int, within := 4.0) -> Node3D:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return null
	var best: Node3D = null
	var bd := within
	for n: Node in Vfx.root.get_tree().get_nodes_in_group(GROUP):
		if not is_instance_valid(n) or (id > 0 and int(n.get("pid")) != id):
			continue
		var d := Vector2((n as Node3D).global_position.x - p.x, (n as Node3D).global_position.z - p.z).length()
		if d < bd:
			bd = d
			best = n as Node3D
	return best
