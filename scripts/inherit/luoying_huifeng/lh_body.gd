extends Node3D
## 落英回风（2026-12-02）的常驻外形（身份证；手册第一条：看不出开了传承 = 打回）。挂在 VoxelHero 下（名 LhBody），本机和联机木偶同一套：
##   · 背后斜插一枝樱枝（0.9 米，方块枝干 + 墨线，5 朵 0.28 米的五瓣花，花芯发光）—— 手机 6 米外读得出
##   · 腰间一圈落英慢转（12 片 0.24 米的花瓣，两层高度错开），快速移动时往后飘
##   · 落英轨迹：身后 3 秒走过的路上，每 1.5 米留一小簇慢慢飘落的花瓣（MultiMesh，最多 40 片），越老越淡；
##     轨迹的起点（3 秒前的位置）一直有一团旋花（0.6 米、慢转）= 倒流会落在那儿（对手看得到「他会回到哪」）
##   · 身上一圈淡粉描边（VoxelHero.set_outline；觉醒描边在的时候让给它）
## 位置历史是外形自己记的（本机 / 木偶都按自己看到的位置），所以联机木偶身后的轨迹、终点旋花、倒流的花河不用传位置。
## 觉醒：set_aw(true) → 绯樱夜（深色枝 + 亮红花）。轨迹开关 set_trail（联机第 17 位）。故意不写 class_name。

const LhFx := preload("res://scripts/inherit/luoying_huifeng/lh_fx.gd")

const NODE_NAME := "LhBody"
const RING_N := 12
const RING_R := 0.86
const OUTLINE_K := 0.55
const BRANCH_K := 1.4         # 2026-12-02 打磨：樱枝放大一圈（0.9 → 1.26 米），手机 6 米外读得出背后一枝花
const GHOST_GAP := 0.9        # 倒流时每倒退这么远留一个残影
const SAMPLE := 0.05
const KEEP := 5.6
const TRAIL_GAP := 1.5

var hero: Node3D = null
var aw := false
var trail_on := true
var _bark: ShaderMaterial = null
var _branch: MeshInstance3D = null
var _flowers: Array = []
var _ring: MultiMeshInstance3D = null
var _rmm: MultiMesh = null
var _cloud: Node3D = null
var _end: Node3D = null
var _end_fl: MeshInstance3D = null
var _end_pt: Array = []
var _hist: Array = []          # [时刻, 位置]（最新的在最后）
var _ht := 0.0
var _t := 0.0
var _born := 0.0
var _dying := false
var _moved := 0.0
var _last := Vector3.INF
var _line_set := -1.0
var _line_col := Color(1.0, 0.55, 0.74)
var _owner_wr: WeakRef = null
var _vel := Vector3.ZERO
var _rw_t := 0.0              # 倒流中（rewind_fx 设）：身后一路留残影
var _rw_last := Vector3.INF


static func attach(h: Node3D, aw_on: bool) -> Node3D:
	if h == null or not is_instance_valid(h):
		return null
	var old := of(h)
	if old != null:
		old.call("set_aw", aw_on)
		return old
	var me: Node3D = (load("res://scripts/inherit/luoying_huifeng/lh_body.gd") as GDScript).new()
	me.name = NODE_NAME
	me.set("hero", h)
	me.set("aw", aw_on)
	h.add_child(me)
	return me


static func of(h: Node3D) -> Node3D:
	if h == null or not is_instance_valid(h):
		return null
	var n := h.get_node_or_null(NODE_NAME)
	if n is Node3D and is_instance_valid(n) and not bool(n.get("_dying")):
		return n as Node3D
	return null


func _ready() -> void:
	_bark = LhFx.bark_mat(aw)
	var bm: Array = LhFx.branch_mesh()
	_branch = MeshInstance3D.new()
	_branch.name = "LhBranch"
	_branch.mesh = bm[0]
	_branch.material_override = _bark
	_branch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_branch)
	_branch.top_level = true
	var pts: Array = bm[1]
	for i in pts.size():
		var fl := LhFx.blossom_node(aw, 0.36 if i < 4 else 0.28, LhFx.petal_mat(aw, false, 2.0))
		_branch.add_child(fl)
		fl.position = pts[i]
		fl.rotation = Vector3(randf_range(-0.5, 0.5), randf_range(-0.8, 0.8), randf() * TAU)
		_flowers.append(fl)
	_rmm = MultiMesh.new()
	_rmm.transform_format = MultiMesh.TRANSFORM_3D
	_rmm.use_colors = true
	_rmm.mesh = LhFx.petal_quad()
	_rmm.instance_count = RING_N
	_ring = MultiMeshInstance3D.new()
	_ring.name = "LhRing"
	_ring.multimesh = _rmm
	_ring.material_override = LhFx.petal_mat(aw, true)
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.extra_cull_margin = 3.0
	add_child(_ring)
	_ring.top_level = true
	_ring.global_transform = Transform3D.IDENTITY
	_cloud = load("res://scripts/inherit/luoying_huifeng/lh_petals.gd").call("make", aw, 40, true)
	_make_end()
	_line_col = (LhFx.pal(aw)["main"] as Color)
	_find_owner()


func _exit_tree() -> void:
	_set_line(0.0)
	if _cloud != null and is_instance_valid(_cloud):
		_cloud.queue_free()
	if _end != null and is_instance_valid(_end):
		_end.queue_free()


## 终点旋花：一朵 0.6 米的五瓣花平躺慢转 + 六片花瓣绕着
func _make_end() -> void:
	_end = Node3D.new()
	_end.name = "LhTrailEnd"
	Vfx.root.add_child(_end)
	_end_fl = LhFx.blossom_node(aw, 0.85, LhFx.petal_mat(aw, false, 2.0))
	_end.add_child(_end_fl)
	for k in 6:
		var pm := MeshInstance3D.new()
		pm.mesh = LhFx.petal_quad()
		pm.material_override = LhFx.petal_mat(aw, false)
		pm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_end.add_child(pm)
		_end_pt.append(pm)
	_end.visible = false


func _hy() -> float:
	return hero.global_basis.y.length() if is_instance_valid(hero) else 1.0


func _waist() -> Vector3:
	if not is_instance_valid(hero):
		return global_position
	var up := hero.get("upper") as Node3D
	if up != null:
		return up.global_position + Vector3.UP * 0.02 * _hy()
	return hero.global_position + Vector3.UP * 0.95 * _hy()


func set_aw(on: bool) -> void:
	var was := aw
	aw = on
	LhFx.apply_bark(_bark, on)
	for fl: Variant in _flowers:
		if is_instance_valid(fl):
			LhFx.apply_petal((fl as MeshInstance3D).material_override as ShaderMaterial, on)
	_ring.material_override = LhFx.petal_mat(on, true)
	if _cloud != null and is_instance_valid(_cloud):
		var mi := _cloud.get_child(0) as MultiMeshInstance3D
		if mi != null:
			mi.material_override = LhFx.petal_mat(on, true)
	if _end_fl != null and is_instance_valid(_end_fl):
		LhFx.apply_petal(_end_fl.material_override as ShaderMaterial, on)
	for pm: Variant in _end_pt:
		if is_instance_valid(pm):
			(pm as MeshInstance3D).material_override = LhFx.petal_mat(on, false)
	_line_col = (LhFx.pal(on)["main"] as Color)
	_line_set = -1.0
	if was != on:
		LhFx.burst(_waist(), on, 12, 5.0, 0.8, 0.3)


func set_trail(on: bool) -> void:
	trail_on = on
	if not on and _end != null and is_instance_valid(_end):
		_end.visible = false


## secs 秒前在哪（位置历史；不够长就给最老的）
func pos_ago(secs: float) -> Vector3:
	if _hist.is_empty():
		return hero.global_position if is_instance_valid(hero) else global_position
	var t := _ht - secs
	for i in range(_hist.size() - 1, -1, -1):
		if float(_hist[i][0]) <= t:
			return _hist[i][1]
	return _hist[0][1]


## 近 secs 秒的路（从现在往回排）
func path_back(secs: float) -> Array:
	var out: Array = []
	var t := _ht - secs
	for i in range(_hist.size() - 1, -1, -1):
		out.append(_hist[i][1])
		if float(_hist[i][0]) <= t:
			break
	return out


func end_marker_pos() -> Vector3:
	return _end.global_position if _end != null and is_instance_valid(_end) and _end.visible else Vector3.INF


## 倒流的画面（本机 / 远端同一个）：轨迹上的花瓣被吸回来 + 沿近 secs 秒的路卷起一条花河、往终点流
func rewind_fx(secs: float) -> void:
	_rw_t = 0.5 if secs <= 3.5 else 0.85
	_rw_last = Vector3.INF
	var path := path_back(secs)
	if _cloud != null and is_instance_valid(_cloud):
		_cloud.call("attract", pos_ago(secs) + Vector3.UP * 0.8, 5.0)
		_cloud.call("wither", 0.6)
	var cl: Node3D = load("res://scripts/inherit/luoying_huifeng/lh_petals.gd").call("make", aw, 120 if not Vfx.lite else 60, false)
	if cl == null or path.size() < 2:
		return
	var acc := 0.0
	var step := 0.55 if not Vfx.lite else 1.0
	for i in range(1, path.size()):
		var a: Vector3 = path[i - 1]
		var b: Vector3 = path[i]
		var l := a.distance_to(b)
		acc += l
		while acc >= step:
			acc -= step
			var at := a.lerp(b, 1.0 - acc / maxf(l, 0.01)) + Vector3(randf_range(-0.5, 0.5), randf_range(0.3, 1.4), randf_range(-0.5, 0.5))
			var d := (b - a).normalized() if l > 0.01 else Vector3.UP
			cl.call("emit", at, d * randf_range(4.0, 7.0) + Vector3.UP * randf_range(0.5, 1.5), randf_range(0.5, 0.8), randf_range(0.28, 0.4), 10.0, 1.5, 0.0)
	cl.call("attract", pos_ago(secs) + Vector3.UP * 0.9, 2.5)


func wall_fx(secs: float) -> void:
	var path := path_back(secs)
	LhFx.wall(path, aw, 1.0)


# ---------- 每帧 ----------

func _process(dt: float) -> void:
	if not is_instance_valid(hero) or not hero.is_inside_tree():
		queue_free()
		return
	_t += dt
	_born = minf(_born + dt / 0.45, 1.0)
	var vis := hero.is_visible_in_tree()
	var hy := _hy()
	var hp := hero.global_position
	if _last != Vector3.INF:
		_vel = _vel.lerp((hp - _last) / maxf(dt, 1e-3), minf(1.0, dt * 8.0))
	# 位置历史
	_ht += dt
	if _hist.is_empty() or _ht - float(_hist.back()[0]) >= SAMPLE:
		_hist.append([_ht, hp])
		while _hist.size() > 2 and _ht - float(_hist[0][0]) > KEEP:
			_hist.pop_front()
	var fwd := LhFx.facing_of(hero)
	var side := fwd.cross(Vector3.UP).normalized() if fwd.length_squared() > 0.01 else Vector3.RIGHT
	# 樱枝：后背斜插（往右肩上方伸出），稍微随身体晃
	var up := hero.get("upper") as Node3D
	var back := (up.global_position if up != null else hp + Vector3.UP * 1.0 * hy) - fwd * 0.26 * hy + Vector3.UP * 0.1 * hy
	var axis := (Vector3.UP * 0.85 + side * 0.4 - fwd * 0.25).normalized()
	var bx := side.cross(axis).normalized() if absf(side.dot(axis)) < 0.95 else fwd
	var bz := axis.cross(bx).normalized()
	var sway := sin(_t * 2.2) * 0.05
	var bb := Basis(bz, axis, -bx).rotated(fwd, sway)
	_branch.global_transform = Transform3D(bb * Basis.from_scale(Vector3.ONE * hy * _born * BRANCH_K), back)
	_branch.visible = vis
	# 腰间落英：两层、慢转；跑起来往后飘
	var c := _waist()
	var hv := Vector3(_vel.x, 0.0, _vel.z)
	var drift := -hv.limit_length(12.0) * 0.035
	for i in RING_N:
		var layer := i % 2
		var a := _t * (1.1 if layer == 0 else -0.8) + TAU * float(i) / float(RING_N)
		var o := (side * cos(a) + fwd * sin(a)) * RING_R * hy * (1.0 if layer == 0 else 0.86)
		o.y = (0.12 if layer == 0 else -0.14) * hy + sin(_t * 2.0 + float(i)) * 0.04
		var p := c + o + drift * (0.5 + 0.5 * float(layer))
		var out := o.normalized()
		var b := Basis(Vector3.UP.cross(out).normalized(), Vector3.UP, out).rotated(out, a * 0.7) * Basis(Vector3(1, 0, 0), 0.8)
		_rmm.set_instance_transform(i, Transform3D(b * Basis.from_scale(Vector3.ONE * 0.34 * hy * _born), p))
		_rmm.set_instance_color(i, Color(1, 1, 1, 1.0 if vis else 0.0))
	# 落英轨迹：每走 1.5 米留一小簇
	if _last != Vector3.INF:
		_moved += hp.distance_to(_last)
	_last = hp
	if trail_on and _moved >= TRAIL_GAP and _cloud != null and is_instance_valid(_cloud):
		_moved = 0.0
		for k in (2 if not Vfx.lite else 1):
			_cloud.call("emit", c + Vector3(randf_range(-0.3, 0.3), randf_range(-0.2, 0.3), randf_range(-0.3, 0.3)),
					Vector3(randf_range(-0.4, 0.4), randf_range(0.0, 0.4), randf_range(-0.4, 0.4)), 3.0, randf_range(0.26, 0.34), 3.0, 1.0, 0.35)
	_tick_end(dt, vis)
	_tick_rw_ghosts(dt, vis)
	_tick_line()


## 倒流中：每倒退 GHOST_GAP 米留一个樱粉残影（从深到浅一路淡掉 = 「时间往回流」）+ 每隔一个残影一圈倒着收的小波动
func _tick_rw_ghosts(dt: float, vis: bool) -> void:
	if _rw_t <= 0.0:
		return
	_rw_t -= dt
	var hp := hero.global_position
	if _rw_last == Vector3.INF:
		_rw_last = hp
		return
	if hp.distance_to(_rw_last) < GHOST_GAP * (1.8 if Vfx.lite else 1.0) or not vis:
		return
	_rw_last = hp
	var p := LhFx.pal(aw)
	var g: Node3D = Vfx._ghost_node(hero, (p["body"] as Color).lerp(p["core"] as Color, 0.35), 0.55, hp)
	var mat: StandardMaterial3D = g.get_meta("mat")
	var tw := g.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.45).set_ease(Tween.EASE_IN)
	tw.tween_callback(g.queue_free)
	LhFx.burst(hp + Vector3.UP * 0.9 * _hy(), aw, 4, 1.5, 0.5, 0.26)


func _tick_end(_dt: float, vis: bool) -> void:
	if _end == null or not is_instance_valid(_end):
		return
	_end.visible = trail_on and vis and _born > 0.5
	if not _end.visible:
		return
	var p := pos_ago(3.0)
	var fy := LhFx.floor_at(p.x, p.z)
	var at := p + Vector3.UP * 0.9 * _hy()
	if at.y - fy < 1.2:
		at.y = fy + 0.9
	_end.global_position = _end.global_position.lerp(at, 0.35) if _end.global_position.distance_to(at) < 6.0 else at
	# 花立着、朝镜头（平躺的从低机位看只剩一条线），自己在花面里慢转；六片花瓣绕着它竖着转一圈
	var cam := LhFx._cam()
	var to_cam := (cam.global_position - _end.global_position) if cam != null else Vector3.BACK
	to_cam.y = 0.0
	var yaw := atan2(to_cam.x, to_cam.z) if to_cam.length_squared() > 0.01 else 0.0
	_end.rotation = Vector3(0.0, yaw, 0.0)
	_end_fl.rotation = Vector3(0.0, 0.0, _t * 1.6)
	for k in _end_pt.size():
		var pm := _end_pt[k] as MeshInstance3D
		var a := _t * 3.0 + TAU * float(k) / 6.0
		pm.position = Vector3(cos(a) * 0.72, sin(a) * 0.72, 0.1 * sin(a * 2.0 + _t))
		pm.rotation = Vector3(0.0, 0.3, a - PI * 0.5)
		pm.scale = Vector3.ONE * 0.38


# ---------- 描边（照 zp_body / fz_body：觉醒描边在的时候让给它）----------

func _find_owner() -> void:
	var n: Node = hero
	for i in 6:
		if n == null:
			break
		if n.get("_awake_fx") != null or n.has_method("awaken_fx"):
			_owner_wr = weakref(n)
			return
		var air: Variant = n.get("air")
		if air is Node and ((air as Node).get("_awake_fx") != null or n is Player):
			_owner_wr = weakref(air)
			return
		n = n.get_parent()


func _awake_line_busy() -> bool:
	var o: Variant = _owner_wr.get_ref() if _owner_wr != null else null
	if o == null or not is_instance_valid(o):
		return false
	var af: Variant = (o as Object).get("_awake_fx")
	if af is Node and is_instance_valid(af) and (af as Node).has_method("strength"):
		return float((af as Node).call("strength")) > 0.001
	return false


func _set_line(k: float) -> void:
	if not is_instance_valid(hero) or not hero.has_method("set_outline"):
		return
	if absf(k - _line_set) < 0.01:
		return
	_line_set = k
	hero.call("set_outline", k, _line_col)


func _tick_line() -> void:
	if _awake_line_busy():
		_line_set = -1.0
		return
	_set_line(0.0 if _dying else OUTLINE_K * _born)


# ---------- 摘掉 ----------

func detach(fade := 0.3) -> void:
	if _dying:
		return
	_dying = true
	name = NODE_NAME + "_out"
	_set_line(0.0)
	LhFx.burst(_waist(), aw, 14, 5.0, 0.9, 0.3)
	if fade <= 0.0:
		queue_free()
		return
	var tw := create_tween()
	tw.tween_method(func(x: float) -> void:
		LhFx.set_fade(_bark, x)
		if is_instance_valid(_branch):
			_branch.scale = Vector3.ONE * maxf(x, 0.01)
		if is_instance_valid(_ring):
			_ring.visible = x > 0.3, 1.0, 0.0, fade)
	tw.tween_callback(queue_free)


func parts_ok() -> bool:
	return is_instance_valid(_branch) and _flowers.size() == 5 and is_instance_valid(_ring) and _cloud != null and is_instance_valid(_cloud) and _end != null and is_instance_valid(_end)


func trail_count() -> int:
	return int(_cloud.call("count")) if _cloud != null and is_instance_valid(_cloud) else 0
