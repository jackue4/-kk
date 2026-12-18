extends Node
## 拾取光圈（2026-11-30，用户：「拾取物品的时候，物品变成一个小光圈，飞到玩家体内，拾取物离玩家很近的时候，要稍微飞到旁边一点的位置然后再飞到玩家体内」）。
## raid_manager.pick_up 拿到东西的那一刻，地上的模型缩没，原地起一个品阶色的小光圈（细线圈 + 十字星芒的芯 + 一道针形拖尾）：
##   1 让开：先往上、往一侧飘出去（离人近的飘得更开——不然光圈贴着身子一下就没了，看不出「飞进去」），减速停一停；
##   2 归体：再加速追进主角胸口（目标每帧跟着人走），越近越小；
##   3 到了：胸口一圈细线环收光 + 一声轻响，回调 on_arrive(item)（界面顶上那条「获得」提示在这一刻才弹，和光圈对上）。
## 2026-12-14 画面重做（负责人：「掉落物拾取后也有个光效，这个也要同步优化一下」）：飞的路线、时序、回调都没动，只换画的东西 ——
##   原来是 vfx_sprite 的几张线条面片（两道线圈 + 十字星 + 一根沿速度拉直的针形拖尾）；现在和掉落物的光柱 / 法阵圈（loot_beam.gd）
##   一套画法、一套四档颜色：光团（shaders/loot_orb.gdshader：近白的芯 + 流动的内光 + 绕芯转的细轨道环 + 细星芒）、
##   顺着弧线弯的丝带拖尾（shaders/loot_trail.gdshader，每帧按最近 0.26 秒飞过的点重搭）、
##   起飞那一下一道细环撑开、入体那一下一道细环往胸口收（同一个着色器的 mode 1；往镜头拉近半米，不被身子挡住）。
## 一个 _process 推完；起飞 / 入体的收光各起一个 Tween 推进度。两个着色器在 warmup.gd 的 EX_SHADERS 里预热。故意不写 class_name：用 preload 引用。

const Sfx := preload("res://scripts/sfx.gd")
const LootBeam := preload("res://scripts/loot_beam.gd")
const TRAIL_LIFE := 0.26       # 拖尾留多久（秒）：光团这么久之前飞过的地方还亮着
const NEAR := 3.4              # 离胸口这么近算「很近」：先往旁边让开一大步
const HARD_T := 1.6            # 兜底：飞这么久还没到就直接算到
const SPIRIT := Color(0.55, 0.95, 1.0)      # 凡品用的灵气青

var player: Node3D
var on_arrive := Callable()    # func(item: Dictionary)
var _orbs: Array = []
var n_arrived := 0             # 自检用
var max_side := 0.0            # 自检用：近处起飞的光圈最远让开了多少米（水平，离起点）
var _burst_ms := -1000          # 上一道入体收光是什么时候放的（一把吸进来好几件时不叠着放）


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
	var seed_v := randf() * 6.0
	var orb := LootBeam.billboard(LootBeam.mat(LootBeam.SHADER_ORB, col, {"mode": 0.0, "k": 0.0, "seed": seed_v,
			"rings": 2.0 if tier >= 3 else 1.0, "power": 0.95 + 0.04 * float(tier)}), from, 0.05)
	var tmesh := ImmediateMesh.new()
	var trail := MeshInstance3D.new()
	trail.mesh = tmesh
	trail.material_override = LootBeam.mat(LootBeam.SHADER_TRAIL, col, {"seed": seed_v})
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trail.set_meta("shenshi_ghost", true)
	trail.top_level = true
	Vfx.root.add_child(trail)
	trail.global_transform = Transform3D.IDENTITY      # 丝带的顶点直接是世界坐标
	var t1 := 0.3 if near else 0.24
	var t2 := 0.26 + minf(d * 0.012, 0.22)
	_orbs.append({"orb": orb, "trail": trail, "mesh": tmesh, "pts": [], "p0": from, "way": way, "t": 0.0, "t1": t1, "t2": t2,
			"pos": from, "prev": from, "item": item, "col": col, "sz": sz, "tier": tier, "near": near})
	# 起飞：原地一道细环撑开（物品「化」成光）
	LootBeam.burst(from, col, 1.15 + 0.1 * float(tier), 0.26, false, 0.0, seed_v)
	Sfx.play("swing", -16.0, 1.9)


## 拖尾丝带：按最近 TRAIL_LIFE 秒飞过的点（新的在前）搭一条正对镜头的带子，UV.x = 这个点多旧（0 头 → 1 尾）
func _ribbon(o: Dictionary, t: float, width: float) -> void:
	var im: ImmediateMesh = o["mesh"]
	im.clear_surfaces()
	var pts: Array = o["pts"]
	var n := pts.size()
	if n < 2:
		return
	var cam := get_viewport().get_camera_3d()
	var cp := cam.global_position if cam != null else (pts[0][0] as Vector3) + Vector3(0.0, 2.0, 6.0)
	var side := Vector3.ZERO
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in n:
		var p: Vector3 = pts[i][0]
		var dir: Vector3 = (pts[maxi(i - 1, 0)][0] as Vector3) - (pts[mini(i + 1, n - 1)][0] as Vector3)
		var sd := dir.cross(cp - p)
		if sd.length_squared() > 1e-8:
			side = sd.normalized() * width * 0.5
		elif side == Vector3.ZERO:
			side = Vector3.UP * width * 0.5
		var u := clampf((t - float(pts[i][1])) / TRAIL_LIFE, 0.0, 1.0)
		im.surface_set_uv(Vector2(u, 0.0))
		im.surface_add_vertex(p + side)
		im.surface_set_uv(Vector2(u, 1.0))
		im.surface_add_vertex(p - side)
	im.surface_end()


func pending() -> int:
	return _orbs.size()


func _free(o: Dictionary) -> void:
	for k: String in ["orb", "trail"]:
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
		var pulse := 1.0 + 0.06 * sin(t * 22.0)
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
		o["prev"] = pos
		o["pos"] = pos
		var orb: MeshInstance3D = o["orb"]
		if is_instance_valid(orb):
			orb.global_position = pos
			orb.scale = Vector3.ONE * s * 2.3 * pulse      # 面片直径：轨道环在一半半径处，外面是光晕的尾巴
			(orb.material_override as ShaderMaterial).set_shader_parameter("k", clampf(t / (t1 * 0.8), 0.0, 1.0))
		# 拖尾：记下这一帧的位置，丢掉太旧的，重搭丝带
		var pts: Array = o["pts"]
		pts.push_front([pos, t])
		while pts.size() > 1 and t - float(pts[pts.size() - 1][1]) > TRAIL_LIFE:
			pts.pop_back()
		if is_instance_valid(o["trail"]):
			_ribbon(o, t, s * 0.95)
		i -= 1


func _arrive(o: Dictionary, chest: Vector3) -> void:
	var col: Color = o["col"]
	var tier: int = o["tier"]
	_free(o)
	if tier <= 0:
		col = SPIRIT
	n_arrived += 1
	var now := Time.get_ticks_msec()
	if Vfx.mute < 1 and now - _burst_ms >= 110:
		# 胸口一道细环往里收、拖着细丝，中间一团柔光亮一下（往镜头拉近半米：不被身子挡住）；品阶高的环大一点。
		# 0.11 秒内接连到的只放一道：储物袋炸出来一把吸进身体时，好几道叠在胸口会糊成一圈白
		_burst_ms = now
		LootBeam.burst(chest, col, 1.75 + 0.13 * float(tier), 0.34, true, 0.55, randf() * 6.0)
	Sfx.loot(tier, -11.0)
	if on_arrive.is_valid():
		on_arrive.call(o["item"])
