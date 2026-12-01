extends Node
## 拾取光圈（2026-11-30，用户：「拾取物品的时候，物品变成一个小光圈，飞到玩家体内，拾取物离玩家很近的时候，要稍微飞到旁边一点的位置然后再飞到玩家体内」）。
## raid_manager.pick_up 拿到东西的那一刻，地上的模型缩没，原地起一个品阶色的小光圈（细线圈 + 十字星芒的芯 + 一道针形拖尾）：
##   1 让开：先往上、往一侧飘出去（离人近的飘得更开——不然光圈贴着身子一下就没了，看不出「飞进去」），减速停一停；
##   2 归体：再加速追进主角胸口（目标每帧跟着人走），越近越小；
##   3 到了：胸口一圈细线环收光 + 一声轻响，回调 on_arrive(item)（界面顶上那条「获得」提示在这一刻才弹，和光圈对上）。
## 只用 Vfx 现成的特效面片着色器（进图预热里有），一个 _process 推完，不起 Tween。故意不写 class_name：用 preload 引用。

const Sfx := preload("res://scripts/sfx.gd")
const NEAR := 3.4              # 离胸口这么近算「很近」：先往旁边让开一大步
const HARD_T := 1.6            # 兜底：飞这么久还没到就直接算到
const SPIRIT := Color(0.55, 0.95, 1.0)      # 凡品用的灵气青

var player: Node3D
var on_arrive := Callable()    # func(item: Dictionary)
var _orbs: Array = []
var n_arrived := 0             # 自检用
var max_side := 0.0            # 自检用：近处起飞的光圈最远让开了多少米（水平，离起点）


func _chest() -> Vector3:
	if player != null and is_instance_valid(player):
		return (player.call("center") as Vector3) if player.has_method("center") else player.global_position + Vector3.UP
	return Vector3.ZERO


## from = 物品原来的位置；col = 品阶色；tier 0..4（越高光圈越大、越亮）
func launch(from: Vector3, col: Color, item: Dictionary, tier := 0) -> void:
	var chest := _chest()
	var to := chest - from
	var flat := Vector3(to.x, 0.0, to.z)
	var d := to.length()
	var fdir := flat.normalized() if flat.length_squared() > 1e-4 else Vector3.FORWARD
	var side := fdir.cross(Vector3.UP).normalized()
	# 往镜头看得见的那一侧让：选离镜头更近的一边（不然光圈让到人背后去，被身子挡住）
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var sgn := 1.0 if randf() < 0.5 else -1.0
	if cam != null:
		sgn = 1.0 if (from + side - cam.global_position).length() < (from - side - cam.global_position).length() else -1.0
	var near := d < NEAR
	var way: Vector3
	if near:
		way = from + side * sgn * (1.7 + 0.15 * float(tier)) + Vector3.UP * 1.1 - fdir * 0.5
	else:
		way = from + side * sgn * 0.7 + Vector3.UP * (1.3 + minf(d * 0.04, 0.8)) + fdir * minf(d * 0.15, 1.5)
	# 凡品（灰白）在亮草地 / 天空上几乎看不见：低品阶改用灵气的青色，高品阶照品阶色
	if tier <= 0:
		col = SPIRIT
	var sz := 0.72 + 0.08 * float(tier)
	var ring := Vfx.marker_sprite(col.lerp(Color.WHITE, 0.1), 1, 0.05)
	var ring2 := Vfx.marker_sprite(col, 1, 0.05)
	var core := Vfx.marker_sprite(Color.WHITE.lerp(col, 0.4), 0, 0.05)
	var tail := Vfx.persistent_sprite(col, 2)
	for mi: MeshInstance3D in [ring, ring2, core, tail]:
		mi.global_position = from
		(mi.material_override as ShaderMaterial).set_shader_parameter("intensity", 2.4)
	(ring2.material_override as ShaderMaterial).set_shader_parameter("alpha", 0.55)
	var t1 := 0.3 if near else 0.24
	var t2 := 0.26 + minf(d * 0.012, 0.22)
	_orbs.append({"ring": ring, "ring2": ring2, "core": core, "tail": tail, "p0": from, "way": way, "t": 0.0, "t1": t1, "t2": t2,
			"pos": from, "prev": from, "item": item, "col": col, "sz": sz, "tier": tier, "near": near})
	# 起飞：原地一小圈光（物品「化」成光圈）
	var r0 := Vfx.marker_sprite(Color.WHITE.lerp(col, 0.4), 1, 0.25)
	r0.global_position = from
	Vfx._fade(r0, Vector3.ONE * 1.1, 0.22)
	Sfx.play("swing", -16.0, 1.9)


func pending() -> int:
	return _orbs.size()


func _free(o: Dictionary) -> void:
	for k: String in ["ring", "ring2", "core", "tail"]:
		var mi: Variant = o[k]
		if mi != null and is_instance_valid(mi):
			(mi as Node).queue_free()


func _exit_tree() -> void:
	for o: Dictionary in _orbs:
		_free(o)
	_orbs.clear()


func _process(dt: float) -> void:
	if _orbs.is_empty():
		return
	var chest := _chest()
	var i := _orbs.size() - 1
	while i >= 0:
		var o: Dictionary = _orbs[i]
		var t: float = float(o["t"]) + dt
		o["t"] = t
		var t1: float = o["t1"]
		var t2: float = o["t2"]
		var p0: Vector3 = o["p0"]
		var way: Vector3 = o["way"]
		var sz: float = o["sz"]
		var pos: Vector3
		var s := sz
		var pulse := 1.0 + 0.12 * sin(t * 34.0)
		if t < t1:
			# 让开：减速飘到一旁（先快后慢），光圈从无到有张开
			var u := t / t1
			var e := 1.0 - (1.0 - u) * (1.0 - u)
			pos = p0.lerp(way, e) + Vector3.UP * sin(u * PI) * 0.25
			s = sz * (0.35 + 0.75 * e)
		else:
			# 归体：顺着让开时的去势拐回来，越来越快地扎进胸口，越近越小
			var u2 := clampf((t - t1) / t2, 0.0, 1.0)
			var e2 := u2 * u2 * u2
			var ctrl := way + (way - p0).normalized() * 0.9 + Vector3.UP * 0.4
			var a := way.lerp(ctrl, e2)
			var b := ctrl.lerp(chest, e2)
			pos = a.lerp(b, e2)
			s = sz * lerpf(1.1, 0.35, e2)
			if bool(o["near"]):
				max_side = maxf(max_side, Vector2(way.x - p0.x, way.z - p0.z).length())
			if u2 >= 1.0 or t > HARD_T:
				_arrive(o, chest)
				_orbs.remove_at(i)
				i -= 1
				continue
		var prev: Vector3 = o["prev"]
		o["prev"] = pos
		o["pos"] = pos
		var ring: MeshInstance3D = o["ring"]
		var core: MeshInstance3D = o["core"]
		var tail: MeshInstance3D = o["tail"]
		if is_instance_valid(ring):
			ring.global_position = pos
			ring.scale = Vector3.ONE * s * pulse
		var ring2: MeshInstance3D = o["ring2"]
		if is_instance_valid(ring2):
			# 外面一圈淡的，和里圈反着脉动：光圈像在「呼吸」
			ring2.global_position = pos
			ring2.scale = Vector3.ONE * s * (1.45 - 0.12 * sin(t * 34.0))
		if is_instance_valid(core):
			core.global_position = pos
			core.scale = Vector3.ONE * s * 1.5
		if is_instance_valid(tail):
			var v := (pos - prev) / maxf(dt, 1e-3)
			var sp := v.length()
			tail.visible = sp > 0.5
			if sp > 0.5:
				Vfx.place_streak(tail, pos - v.normalized() * clampf(sp * 0.05, 0.15, 1.1), v / sp, clampf(sp * 0.1, 0.35, 2.2), s * 0.6)
		i -= 1


func _arrive(o: Dictionary, chest: Vector3) -> void:
	var col: Color = o["col"]
	var tier: int = o["tier"]
	_free(o)
	if tier <= 0:
		col = SPIRIT
	n_arrived += 1
	if Vfx.mute < 1:
		# 胸口一圈细线环收光：先一下撑开再淡掉；高品阶再加一颗星芒
		var r := Vfx.marker_sprite(Color.WHITE.lerp(col, 0.35), 1, 0.3)
		r.global_position = chest
		(r.material_override as ShaderMaterial).set_shader_parameter("intensity", 2.2)
		Vfx._fade(r, Vector3.ONE * (1.7 + 0.15 * float(tier)), 0.3)
		var c2 := Vfx.marker_sprite(Color.WHITE.lerp(col, 0.5), 0, 0.9 + 0.1 * float(tier))
		c2.global_position = chest
		Vfx._fade(c2, Vector3.ONE * 0.1, 0.22)
		if tier >= 2:
			Vfx.glint(chest, col, 0.7 + 0.1 * float(tier))
	Sfx.play("perfect", -13.0, 1.45 + 0.08 * float(tier))
	if on_arrive.is_valid():
		on_arrive.call(o["item"])
