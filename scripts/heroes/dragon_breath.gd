extends Node3D
## 化龙果实的龙焰节点（2026-11-26，特效工作者）。两种用法：
##   1. 龙息（stream = true，DragonFx.breath 建的）：每帧问 mouth_fn() / dir_fn() 嘴在哪、朝哪喷，从嘴里喷出一串离散的火团（焰团 / 焰舌，
##      shaders/dragon_fire.gdshader），火团各自带着出口时的速度飞（边喷边转时整条火流是弯的），到落点（地面 / hit_fn 给的目标）溅开、
##      往上翻卷；落点一直冒余烬针芒、地上烧出焦痕（shaders/dragon_scorch.gdshader，约 1.3 秒淡掉）；沿途时不时一圈热浪扭曲（Vfx.space_ring）；
##      嘴前一线细细的白芯（不是粗光柱）。觉醒（fireballs）火流里还裹着大火球，到落点炸开（发 orb_burst 信号，kit 拿去补炸 / 判伤害）。
##      kit 判伤害读 impact_pos / impact_ground（每帧更新）。dur 到了自己收：不再喷，飞着的火团烧完、焦痕淡掉后节点自己释放。
##   2. 画面驱动（stream = false，DragonFx 别的函数建的）：tick_fn(节点, dt, 已过秒数) -> bool 每帧调（返回 false 就不再调），
##      里面用 puff() / scorch() 放火团 / 焦痕；全都烧完后自己释放。
## 一个节点 = 一个 MultiMesh 的火团 + 一个 MultiMesh 的焦痕（各一次绘制），按镜头远近排序后写进去。手机档（Vfx.lite）火团数量减半。
## 不放 static var（缓存挂 Vfx.root 的 meta）。故意不写 class_name：用 preload 引用。

const FIRE := preload("res://shaders/dragon_fire.gdshader")
const SCORCH := preload("res://shaders/dragon_scorch.gdshader")
const NOISE := preload("res://fx/cine/cine_noise.png")
const NEEDLE := preload("res://shaders/needle_burst.gdshader")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const Proj := preload("res://scripts/spell_projectile.gd")

signal orb_burst(pos: Vector3)      # 觉醒火流里的火球在落点炸开
signal finished                     # 龙息停了（dur 到 / stop()）

const SCORCH_LIFE := 1.3

# ---------- 配置（add_child 之前 set）----------
var pal := {}                   # DragonFx.pal(aw)：core / edge / body / dark（Color）
var aw := false
var stream := false
var mouth_fn := Callable()      # () -> Vector3
var dir_fn := Callable()        # () -> Vector3
var dur := 1.0
var reach := 18.0
var width := 1.6                # 火流到头时多宽（米）
var fireballs := false
var floor_fn := Callable()      # (x, z) -> 地面高度；没给就借镜头的 floor_fn，再没有就按 y = 0
var hit_fn := Callable()        # (from, to) -> Vector3 或 null：kit 给的「这一段上有没有挡着的人」，有就在那儿溅开
var auto_hit := true            # 没给 hit_fn 时自己找：怪 / 木桩 / 别的玩家挡在火流上就在他身上溅开（只管画，不判伤害）
var tick_fn := Callable()       # (节点, dt, t) -> bool
var cap := 110                  # 火团上限（手机档减半）
var scorch_cap := 44            # 2026-11-26 审查：28 → 44（地上的火舌一路每米烧一块）

# ---------- 输出 ----------
var impact_pos := Vector3.ZERO  # 火流这一帧打到哪
var impact_ground := false      # 落点是地面
var impact_target := false      # 落点是人 / 怪（hit_fn 或自己找到的）；两个都 false = 喷到头了，火流在空中散掉
var impact_dist := 0.0
var target_pos := Vector3.ZERO  # 2026-11-26 审查：火流穿过的第一个人（impact_target = true 时有效）—— 火流不再停在他身上：四成在他身上溅开、裹着他烧，六成穿过去落到地上
var target_dist := 0.0
var active := false             # 还在喷
var halt := false               # stop() 过了（画面驱动的 tick_fn 自己看它收手）
var dir := Vector3.FORWARD
var mouth := Vector3.ZERO

var _t := 0.0
var _mm: MultiMeshInstance3D
var _sm: MultiMeshInstance3D
var _fmat: ShaderMaterial
# 火团：位置 / 速度 / 年纪 / 寿命 / 起止大小 / 拉长 / 种子 / 热度 / 阻尼 / 浮力 / 透明度 / 种类（0 火流 1 白芯 2 火球 3 自由）/ 走了多远 / 落点距离
var _p: Array[Vector3] = []
var _v: Array[Vector3] = []
var _age := PackedFloat32Array()
var _life := PackedFloat32Array()
var _s0 := PackedFloat32Array()
var _s1 := PackedFloat32Array()
var _str := PackedFloat32Array()
var _seed := PackedFloat32Array()
var _heat := PackedFloat32Array()
var _drag := PackedFloat32Array()
var _buoy := PackedFloat32Array()
var _a := PackedFloat32Array()
var _kind := PackedInt32Array()
var _went := PackedFloat32Array()
var _stop := PackedFloat32Array()
var _ld: Array[Vector3] = []
var _born := PackedFloat32Array()   # 从这个年纪起按 s0 → s1 长（溅开 / 散掉那一刻重设；火流里飞着的团按走了多远定大小）
var _sk := PackedInt32Array()       # 到 _stop 时怎么收：0 空中散掉 · 1 地上溅开 · 2 人身上溅开
var _wsc := PackedFloat32Array()    # 地上火舌（kind 4）上一次烧焦痕时走到哪
var _hit_node: Node3D = null
var _burn := {}                     # 被火流扫中的人 → [还要烧几秒, 冒火的累计]：身上挂着的余火
# 焦痕
var _sp: Array[Vector3] = []
var _sage := PackedFloat32Array()
var _ssize := PackedFloat32Array()
var _sseed := PackedFloat32Array()
var _sglow := PackedFloat32Array()
var _srot := PackedFloat32Array()

var _emit_acc := 0.0
var _orb_t := 0.0
var _ring_t := 0.0
var _ember_t := 0.0
var _scorch_t := 0.0
var _splash_t := 0.0
var _tick_on := true
var _core: MeshInstance3D
var _core2: MeshInstance3D
var _light: OmniLight3D
var _stopped_sig := false


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	if pal.is_empty():
		pal = default_pal(aw)
	if _compat():
		# 2026-11-26 复审：兼容渲染器（网页 / 手机）里墨边那一色压得太黑，火流远端成了一团黑蓝色 —— 往焰身色提一半
		pal = pal.duplicate()
		pal["dark"] = (pal["dark"] as Color).lerp(pal["body"], 0.45)
	if stream:
		cap = maxi(cap, 170 if aw else 140)      # 火流 + 火球 + 一路贴地的火舌和窜起来的火，110 团会顶掉还没烧完的
	if Vfx.lite:
		cap = maxi(cap / 2, 24)
		scorch_cap = maxi(scorch_cap / 2, 10)
	_fmat = _fire_mat_cached(pal)
	_mm = MultiMeshInstance3D.new()
	_mm.multimesh = _make_mm(_quad(), cap)
	_mm.material_override = _fmat
	_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mm.custom_aabb = AABB(Vector3(-5000.0, -500.0, -5000.0), Vector3(10000.0, 1500.0, 10000.0))
	_mm.top_level = true
	add_child(_mm)
	_mm.global_transform = Transform3D.IDENTITY
	if stream:
		active = true
		_core = Vfx.persistent_sprite(pal["core"], 2)
		_core2 = Vfx.persistent_sprite(pal["body"], 2)
		_core.visible = false
		_core2.visible = false
		if Vfx.lights:
			_light = OmniLight3D.new()
			_light.light_color = pal["edge"]
			_light.light_energy = 0.0
			_light.omni_range = 7.0 + width * 1.5
			_light.shadow_enabled = false
			add_child(_light)
		_update_aim()
		Vfx.space_ring(mouth + dir * 0.6, width * 0.9, pal["edge"], 0.35, 0.06)


func _exit_tree() -> void:
	for s: MeshInstance3D in [_core, _core2]:
		if is_instance_valid(s):
			s.queue_free()


static func _compat() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


static func default_pal(a: bool) -> Dictionary:
	if a:
		return {"core": Color(1.0, 0.97, 0.84), "edge": Color(1.0, 0.76, 0.2), "body": Color(0.93, 0.16, 0.05), "dark": Color(0.2, 0.015, 0.02)}
	return {"core": Color(0.94, 1.0, 1.0), "edge": Color(0.36, 0.93, 1.0), "body": Color(0.05, 0.36, 1.0), "dark": Color(0.01, 0.04, 0.18)}


static func _quad() -> QuadMesh:
	if Vfx.root != null and Vfx.root.has_meta("dfx_quad"):
		return Vfx.root.get_meta("dfx_quad")
	var q := QuadMesh.new()
	if Vfx.root != null:
		Vfx.root.set_meta("dfx_quad", q)
	return q


static func _plane() -> PlaneMesh:
	if Vfx.root != null and Vfx.root.has_meta("dfx_plane"):
		return Vfx.root.get_meta("dfx_plane")
	var q := PlaneMesh.new()
	q.size = Vector2.ONE
	if Vfx.root != null:
		Vfx.root.set_meta("dfx_plane", q)
	return q


static func _make_mm(mesh: Mesh, n: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = n
	mm.visible_instance_count = 0
	return mm


static func fire_mat(p: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = FIRE
	m.set_shader_parameter("noise_tex", NOISE)
	m.set_shader_parameter("col_core", p["core"])
	m.set_shader_parameter("col_edge", p["edge"])
	m.set_shader_parameter("col_body", p["body"])
	m.set_shader_parameter("col_dark", p["dark"])
	m.set_shader_parameter("alpha", 1.0)
	if _compat():
		m.set_shader_parameter("ink", 0.5)
	return m


## 同一套配色的火团材质共用一份（挂 Vfx.root 的 meta；原来每个特效都新建一个 ShaderMaterial）
static func _fire_mat_cached(p: Dictionary) -> ShaderMaterial:
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return fire_mat(p)
	var key := "dfx_fmat_" + str(hash([p.get("core"), p.get("edge"), p.get("body"), p.get("dark")]))
	if Vfx.root.has_meta(key):
		return Vfx.root.get_meta(key)
	var m := fire_mat(p)
	Vfx.root.set_meta(key, m)
	return m


static func scorch_mat(p: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SCORCH
	m.set_shader_parameter("noise_tex", NOISE)
	m.set_shader_parameter("col_glow", (p["core"] as Color).lerp(p["edge"], 0.5))
	m.set_shader_parameter("col_hot", p["body"])
	m.set_shader_parameter("col_char", Color(0.05, 0.045, 0.06).lerp(p["dark"], 0.35))
	m.set_shader_parameter("alpha", 1.0)
	return m


## 按调色板放一把针芒（CgFx.needles 的配色版：它只认青 / 赤两套）
static func needles_p(pos: Vector3, axis: Vector3, kind: int, p: Dictionary, reach := 3.0, dur := 0.34, width := 0.07, n := 16) -> void:
	if Vfx.root == null or not Vfx.root.is_inside_tree() or Vfx.mute >= 1:
		return
	if Vfx.lite:
		n = maxi(n * 2 / 3, 6)
	var m := ShaderMaterial.new()
	m.shader = NEEDLE
	m.set_shader_parameter("col_hot", p["core"])
	m.set_shader_parameter("col_body", p["edge"])
	m.set_shader_parameter("col_dark", p["dark"])
	m.set_shader_parameter("reach", reach)
	m.set_shader_parameter("width", width)
	m.set_shader_parameter("age", 0.0)
	m.set_shader_parameter("alpha", 1.0)
	var mi := MeshInstance3D.new()
	mi.mesh = CgFx.needle_mesh(kind, n)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = reach + 1.0
	Vfx.root.add_child(mi)
	var y := axis.normalized() if axis.length_squared() > 1e-6 else Vector3.UP
	var ref := Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var x := ref.cross(y).normalized()
	mi.global_transform = Transform3D(Basis(x, y, x.cross(y)).rotated(y, randf() * TAU), pos)
	var tw := mi.create_tween()
	tw.tween_property(m, "shader_parameter/age", 1.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(mi.queue_free)


# ---------- 对外 ----------

## 放一团火：p 起点、v 速度（米 / 秒），life 秒，大小从 s0 长到 s1（米），heat 1 白芯 … 0 冷焰，
## stretch 沿速度拉长的倍数，drag 阻尼（每秒），buoy 往上的浮力（米 / 秒²），a 透明度
func puff(p: Vector3, v: Vector3, life: float, s0: float, s1: float, heat := 0.6, stretch := 1.0, drag := 0.0, buoy := 0.0, a := 1.0) -> void:
	_add(p, v, life, s0, s1, heat, stretch, drag, buoy, a, 3, 1e9)


## 地上烧一块焦痕：size 米，glow 余烬多亮（0 ~ 1）
func scorch(p: Vector3, size: float, glow := 1.0) -> void:
	if _sm == null:
		_sm = MultiMeshInstance3D.new()
		_sm.multimesh = _make_mm(_plane(), scorch_cap)
		_sm.material_override = scorch_mat(pal)
		_sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_sm.custom_aabb = AABB(Vector3(-5000.0, -500.0, -5000.0), Vector3(10000.0, 1500.0, 10000.0))
		_sm.top_level = true
		add_child(_sm)
		_sm.global_transform = Transform3D.IDENTITY
	if _sp.size() >= scorch_cap:
		# 满了：顶掉最老的
		var oldest := 0
		for i in _sage.size():
			if _sage[i] > _sage[oldest]:
				oldest = i
		_s_remove(oldest)
	_sp.append(p + Vector3.UP * 0.06)
	_sage.append(0.0)
	_ssize.append(size)
	_sseed.append(randf())
	_sglow.append(glow)
	_srot.append(randf() * TAU)


## 提前收（kit 被打断时调）
func stop() -> void:
	halt = true
	if active:
		active = false
		_signal_done()


func alive_puffs() -> int:
	return _p.size()


# ---------- 内部 ----------

func _add(p: Vector3, v: Vector3, life: float, s0: float, s1: float, heat: float, stretch: float, drag: float, buoy: float, a: float, kind: int, stop_d: float) -> void:
	if _p.size() >= cap:
		# 满了：顶掉最老的那团（按年纪比例）
		var oldest := 0
		var best := -1.0
		for i in _p.size():
			if _age[i] / _life[i] > best:
				best = _age[i] / _life[i]
				oldest = i
		_remove(oldest)
	_p.append(p)
	_v.append(v)
	_age.append(0.0)
	_life.append(maxf(life, 0.05))
	_s0.append(s0)
	_s1.append(s1)
	_str.append(stretch)
	_seed.append(randf())
	_heat.append(heat)
	_drag.append(drag)
	_buoy.append(buoy)
	_a.append(a)
	_kind.append(kind)
	_went.append(0.0)
	_stop.append(absf(stop_d))
	_ld.append(v.normalized() if v.length_squared() > 1e-4 else Vector3.UP)
	_born.append(0.0)
	_sk.append(0 if stop_d < 0.0 else 1)
	_wsc.append(0.0)


func _remove(i: int) -> void:
	var last := _p.size() - 1
	if i != last:
		_p[i] = _p[last]; _v[i] = _v[last]; _age[i] = _age[last]; _life[i] = _life[last]
		_s0[i] = _s0[last]; _s1[i] = _s1[last]; _str[i] = _str[last]; _seed[i] = _seed[last]
		_heat[i] = _heat[last]; _drag[i] = _drag[last]; _buoy[i] = _buoy[last]; _a[i] = _a[last]
		_kind[i] = _kind[last]; _went[i] = _went[last]; _stop[i] = _stop[last]; _ld[i] = _ld[last]
		_born[i] = _born[last]; _sk[i] = _sk[last]; _wsc[i] = _wsc[last]
	_p.resize(last); _v.resize(last); _age.resize(last); _life.resize(last)
	_s0.resize(last); _s1.resize(last); _str.resize(last); _seed.resize(last)
	_heat.resize(last); _drag.resize(last); _buoy.resize(last); _a.resize(last)
	_kind.resize(last); _went.resize(last); _stop.resize(last); _ld.resize(last)
	_born.resize(last); _sk.resize(last); _wsc.resize(last)


func _s_remove(i: int) -> void:
	var last := _sp.size() - 1
	if i != last:
		_sp[i] = _sp[last]; _sage[i] = _sage[last]; _ssize[i] = _ssize[last]
		_sseed[i] = _sseed[last]; _sglow[i] = _sglow[last]; _srot[i] = _srot[last]
	_sp.resize(last); _sage.resize(last); _ssize.resize(last)
	_sseed.resize(last); _sglow.resize(last); _srot.resize(last)


func _floor(x: float, z: float) -> float:
	if floor_fn.is_valid():
		return float(floor_fn.call(x, z))
	# 2026-11-26 审查：floor_fn 挂在镜头架（CameraRig）上，不在 Camera3D 本身 —— 原来这里一直拿不到，火流从没「落地」过（试剑台里直接钻进地板）
	var cam := get_viewport().get_camera_3d()
	for c: Node in ([cam, cam.get_parent()] if cam != null else []):
		if c == null:
			continue
		var f: Variant = c.get("floor_fn")
		if f is Callable and (f as Callable).is_valid():
			return float((f as Callable).call(x, z))
	return 0.0


func _update_aim() -> void:
	if not mouth_fn.is_valid() or not dir_fn.is_valid():
		active = false
		return
	var m: Variant = mouth_fn.call()
	var d: Variant = dir_fn.call()
	if not (m is Vector3) or not (d is Vector3):
		active = false
		return
	mouth = m
	if (d as Vector3).length_squared() > 1e-6:
		dir = (d as Vector3).normalized()
	# 沿着喷的方向走一遍：先碰到地面就在地面上溅开
	impact_ground = false
	impact_dist = reach
	var step := 0.75
	var n := int(ceil(reach / step))
	for i in n:
		var s := minf(float(i + 1) * step, reach)
		var q := mouth + dir * s
		var fy := _floor(q.x, q.z)
		if q.y <= fy + 0.05:
			# 在上一格和这一格之间二分一下
			var lo := float(i) * step
			var hi := s
			for k in 5:
				var mid := (lo + hi) * 0.5
				var mq := mouth + dir * mid
				if mq.y <= _floor(mq.x, mq.z) + 0.05:
					hi = mid
				else:
					lo = mid
			impact_dist = hi
			impact_ground = true
			break
	var end := mouth + dir * impact_dist
	impact_target = false
	_hit_node = null
	var c: Variant = null
	if hit_fn.is_valid():
		c = hit_fn.call(mouth, end)
	elif auto_hit:
		c = _find_hit(mouth, end)
	if c is Vector3:
		# 2026-11-26 审查：火流不再截断在第一个人身上（从身后看整条火流就缩成人跟前的一团）—— 记下他的位置，火流照样落到地上
		target_dist = maxf(mouth.distance_to(c), 0.5)
		target_pos = c
		impact_target = true
		if _hit_node != null and is_instance_valid(_hit_node):
			if not _burn.has(_hit_node):
				_burn[_hit_node] = [0.8, 0.0]
			else:
				(_burn[_hit_node] as Array)[0] = 0.8
	impact_pos = end


## 火流这一段上挡着的第一个（怪 / 木桩 / 玩家；嘴边 1.6 米内的算放火的人自己）；_hit_node 记下是谁（身上挂余火用）
func _find_hit(a: Vector3, b: Vector3) -> Variant:
	var seg := b - a
	var l := seg.length()
	if l < 0.1:
		return null
	var d := seg / l
	var best := l
	var hit: Variant = null
	var cands: Array = []
	cands.append_array(Proj.targets(get_tree()))
	cands.append_array(get_tree().get_nodes_in_group("player"))
	for e: Variant in cands:
		var n := e as Node3D
		if n == null or not is_instance_valid(n):
			continue
		var ec: Vector3 = Proj.aim_of(n) if n.has_method("center") or n is EnemyDummy else n.global_position + Vector3.UP
		if ec.distance_to(a) < 1.6:
			continue
		var t := (ec - a).dot(d)
		if t < 0.0 or t > best:
			continue
		var r := width * 0.45 + 0.6 + Proj.body_r(n)
		if (a + d * t).distance_to(ec) > r:
			continue
		best = t
		hit = a + d * maxf(t - 0.4, 0.3)
		_hit_node = n
	return hit


func _signal_done() -> void:
	if _stopped_sig:
		return
	_stopped_sig = true
	finished.emit()


func _process(dt: float) -> void:
	dt = minf(dt, 1.0 / 20.0)
	_t += dt
	if stream and active:
		if _t >= dur:
			active = false
			_signal_done()
		else:
			_stream_step(dt)
	if stream:
		_core_step(dt)
	if _tick_on and tick_fn.is_valid():
		var r: Variant = tick_fn.call(self, dt, _t)
		if not bool(r):
			_tick_on = false
	elif _tick_on:
		_tick_on = false
	_burn_step(dt)
	_sim(dt)
	_draw()
	if not active and not _tick_on and _p.is_empty() and _sp.is_empty() and _burn.is_empty():
		queue_free()


func _stream_step(dt: float) -> void:
	_update_aim()
	if not active:
		_signal_done()
		return
	var lite := Vfx.lite
	var travel := 0.34 * clampf(reach / 18.0, 0.8, 1.35)
	var speed := reach / travel
	var w := width * (1.25 if lite else 1.0)       # 手机档火团少一半：每团大一点，火流别断成一截一截
	# 发射：火流的团、夹着的白芯、觉醒的火球
	var rate := (52.0 if not lite else 24.0) * (1.2 if aw else 1.0)
	_emit_acc += dt * rate
	var side := dir.cross(Vector3.UP)
	if side.length_squared() < 1e-4:
		side = Vector3.RIGHT
	side = side.normalized()
	var upv := side.cross(dir).normalized()
	# 落点距离（负数 = 喷到头、没打到东西：到那儿火团就在空中散掉，不溅开）
	var sd := impact_dist if impact_ground else -impact_dist
	while _emit_acc >= 1.0:
		_emit_acc -= 1.0
		var jit := (side * randf_range(-1.0, 1.0) + upv * randf_range(-1.0, 1.0)) * 0.09
		var v := (dir + jit).normalized() * speed * randf_range(0.86, 1.08)
		var p0 := mouth + dir * randf_range(0.15, 0.6)
		# 大小按走了多远算（_draw）：嘴边细、越远越开 —— s1 这里只存一个随机倍率
		_add(p0, v, travel * 1.25 + 0.42, 0.0, randf_range(0.85, 1.15), randf_range(0.45, 0.85), 1.55, 0.6, 2.0, 1.0, 0, sd)
		if impact_target and target_dist < impact_dist and randf() < 0.2:
			# 两成在人身上溅开、裹着他烧；八成穿过去落到地上（复审：三成时人跟前还是堆成一团）
			var li := _p.size() - 1
			_stop[li] = target_dist
			_sk[li] = 2
		if randf() < 0.6:
			# 白芯：小、热、走在中间、烧得快
			_add(mouth + dir * 0.3, dir * speed * 1.05, travel * 0.7, 0.0, 1.0, 1.0, 1.9, 0.0, 0.0, 1.0, 1, sd)
	if fireballs:
		_orb_t -= dt
		if _orb_t <= 0.0:
			_orb_t = 0.26 if not lite else 0.4
			_add(mouth + dir * 0.5, dir * speed * 0.78, travel * 1.6 + 0.4, 0.0, 1.0, 1.0, 1.1, 0.0, 0.0, 1.0, 2, sd)
	# 落点：往上翻卷的焰舌 + 余烬针芒 + 焦痕（喷到头没打到东西的不放）
	var ip := impact_pos
	var real := impact_ground
	_splash_t -= dt
	if real and _splash_t <= 0.0:
		_splash_t = 0.07 if not lite else 0.13
		var sp := (Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * 0.4 + Vector3.UP).normalized()
		_add(ip + Vector3(randf_range(-0.4, 0.4), 0.1, randf_range(-0.4, 0.4)) * w, sp * randf_range(4.0, 7.0), randf_range(0.45, 0.65),
				w * 0.5, w * randf_range(1.1, 1.5), 0.85, 1.6, 1.5, 6.0, 1.0, 3, 1e9)
	_ember_t -= dt
	if (real or impact_target) and _ember_t <= 0.0:
		_ember_t = 0.14 if not lite else 0.26
		var ep := ip if real else target_pos
		needles_p(ep + Vector3.UP * 0.2, (Vector3.UP * 0.8 - dir * 0.4).normalized(), 0, pal, w * 1.7, 0.42, 0.06, 10)
	if impact_ground:
		_scorch_t -= dt
		if _scorch_t <= 0.0:
			_scorch_t = 0.075 if not lite else 0.13
			var fy := _floor(ip.x, ip.z)
			var g := Vector3(ip.x, fy if fy > -1e8 else ip.y, ip.z) + Vector3(randf_range(-0.5, 0.5), 0.0, randf_range(-0.5, 0.5)) * w
			scorch(g, w * randf_range(1.3, 2.1), 1.0)
	# 沿途的热浪扭曲：只放在火流穿过人之后的那半段（嘴边那段本来就一团火，再扭就糊了）。
	# 2026-11-26 复审：0.15 秒一圈、0.045 的强度，一大片地砖都是彩虹色的边（aura_warp 的分色）—— 0.3 秒一圈、0.022
	_ring_t -= dt
	if _ring_t <= 0.0:
		_ring_t = 0.3 if not lite else 0.45
		var u0 := 0.5
		if impact_target and target_dist < impact_dist:
			u0 = clampf(target_dist / maxf(impact_dist, 0.1) + 0.08, 0.5, 0.9)
		var u := randf_range(u0, 1.0)
		Vfx.space_ring(mouth + dir * impact_dist * u, w * lerpf(0.9, 1.3, u), pal["edge"], 0.38, 0.022)
	# 屏幕那一层的扭曲（量级 0.01，见 air_melee 的 WARP_BASE）
	var wk := 0.012 if aw else 0.01
	if Vfx.warp_k < wk:
		Vfx.warp_pos = mouth + dir * minf(6.0, impact_dist * 0.6)
		Vfx.warp_k = wk
	if _light != null:
		_light.global_position = (ip if real else mouth + dir * impact_dist * 0.6) + Vector3.UP * 0.8 - dir * 0.5
		_light.light_energy = (2.4 if aw else 1.8) * randf_range(0.8, 1.15)


## 火流里飞着的团（kind 0 / 1 / 2）现在多大：按走了多远（嘴边细、越远越开），s1 是这一团的随机倍率
func _flight_size(i: int) -> float:
	var w := width * (1.25 if Vfx.lite else 1.0)
	var u := clampf(_went[i] / maxf(reach, 1.0), 0.0, 1.0)
	match _kind[i]:
		0:
			return w * (0.15 + 1.55 * pow(u, 0.85)) * _s1[i]      # 复审 2.05 → 1.55：落点那一截别胀成一堵墙、把后面贴地烧过去的火线挡掉
		1:
			return w * (0.08 + 0.45 * u)
		2:
			return w * (0.45 + 1.3 * u)
	return lerpf(_s0[i], _s1[i], 1.0)


## 被扫中的人身上挂着的余火：0.8 秒（每次又被扫到就续上），每秒 6 ~ 8 团贴着他往上冒
func _burn_step(dt: float) -> void:
	if _burn.is_empty():
		return
	var rate := 7.0 if not Vfx.lite else 4.0
	for n: Variant in _burn.keys():
		var e: Array = _burn[n]
		e[0] = float(e[0]) - dt
		if float(e[0]) <= 0.0 or not is_instance_valid(n):
			_burn.erase(n)
			continue
		e[1] = float(e[1]) + dt * rate
		var nd := n as Node3D
		var ec: Vector3 = Proj.aim_of(nd) if nd.has_method("center") or nd is EnemyDummy else nd.global_position + Vector3.UP
		var br := Proj.body_r(nd)
		while float(e[1]) >= 1.0:
			e[1] = float(e[1]) - 1.0
			var o := Vector3(randf_range(-1.0, 1.0), randf_range(-0.9, 0.6), randf_range(-1.0, 1.0)) * (br + 0.15)
			_add(ec + o, Vector3.UP * randf_range(1.6, 2.6) + o * 0.8, randf_range(0.34, 0.48), 0.2, randf_range(0.5, 0.7),
					randf_range(0.55, 0.85), 1.5, 1.2, 3.0, 0.9, 3, 1e9)


## 嘴前那一线白芯：喷的时候亮、收了淡掉
func _core_step(dt: float) -> void:
	if _core == null:
		return
	var on := 1.0 if active else 0.0
	var m: ShaderMaterial = _core.material_override
	var m2: ShaderMaterial = _core2.material_override
	var a := float(m.get_shader_parameter("alpha"))
	a = move_toward(a, on, dt * (8.0 if active else 5.0))
	if active:
		var l := minf(impact_dist * 0.55, 9.0)
		var fl := randf_range(0.85, 1.1)
		Vfx.place_streak(_core, mouth + dir * (l * 0.5 + 0.2), dir, l * fl, width * 0.09)
		Vfx.place_streak(_core2, mouth + dir * (l * 0.45 + 0.2), dir, l * 0.95 * fl, width * 0.22)
		_core.visible = true
		_core2.visible = true
	m.set_shader_parameter("alpha", a)
	m2.set_shader_parameter("alpha", a * 0.7)
	if not active and a <= 0.0:
		_core.visible = false
		_core2.visible = false
	if _light != null and not active:
		_light.light_energy = move_toward(_light.light_energy, 0.0, dt * 8.0)


func _sim(dt: float) -> void:
	var i := 0
	while i < _p.size():
		_age[i] += dt
		if _age[i] >= _life[i]:
			_remove(i)
			continue
		var v := _v[i]
		if _drag[i] > 0.0:
			v *= maxf(0.0, 1.0 - _drag[i] * dt)
		v.y += _buoy[i] * dt
		var step := v * dt
		_p[i] += step
		_v[i] = v
		if v.length_squared() > 0.04:
			_ld[i] = _ld[i].lerp(v.normalized(), minf(1.0, dt * 14.0)).normalized()
		var k := _kind[i]
		if k <= 2:
			_went[i] += step.length()
			if _went[i] >= _stop[i]:
				match _sk[i]:
					0:
						_fizzle(i)
					2:
						_splash(i, false)
					_:
						_splash(i, true)
		elif k == 4:
			# 地上的火舌：贴着地面往前舔，每走一米多烧一块焦痕
			_went[i] += step.length()
			var fy := _floor(_p[i].x, _p[i].z)
			if fy > -1e8:
				_p[i].y = lerpf(_p[i].y, fy + 0.28 + 0.5 * (_age[i] / _life[i]), minf(1.0, dt * 12.0))
				if _went[i] - _wsc[i] >= 1.1:
					_wsc[i] = _went[i]
					var g := Vector3(_p[i].x, fy, _p[i].z)
					if not _scorch_near(g, 0.85):
						scorch(g, width * randf_range(0.9, 1.3), 0.85)
						# 2026-11-26 复审：烧到一块新地方就从地里窜起一舌立着的火 —— 从身后的镜头看，火流落地之后
						# 是一路往远处立着烧过去的一道火线（贴地的火舌在透视里太扁，看不出来有多长）
						# 越远窜得越高、越大（透视里远处的火要大一号才读得出火线一路烧到了头）
						var fu := clampf(mouth.distance_to(g) / maxf(reach, 1.0), 0.0, 1.0)
						# 近处的矮（别挡住后面那一路），远处的高一点、大一点
						_add(g + Vector3.UP * 0.2, Vector3.UP * randf_range(1.6, 2.6) * lerpf(0.8, 1.6, fu) + _v[i] * 0.1, randf_range(0.45, 0.62),
								width * 0.3, width * randf_range(0.6, 0.85) * lerpf(0.75, 1.6, fu), randf_range(0.65, 0.9), 1.7, 1.6, 2.5, 1.0, 3, 1e9)
		i += 1
	var j := 0
	while j < _sp.size():
		_sage[j] += dt / SCORCH_LIFE
		if _sage[j] >= 1.0:
			_s_remove(j)
			continue
		j += 1


func _scorch_near(p: Vector3, r: float) -> bool:
	var r2 := r * r
	for q in _sp:
		if Vector2(q.x - p.x, q.z - p.z).length_squared() < r2:
			return true
	return false


## 一团火从火流里出来（溅开 / 散掉）那一刻：大小从现在的样子接着长（不跳）
func _rebirth(i: int, grow: float) -> void:
	var cur := _flight_size(i)
	_s0[i] = cur
	_s1[i] = cur * grow
	_born[i] = _age[i]


## 喷到头没打到东西：火团在空中慢下来、往上卷着散掉
func _fizzle(i: int) -> void:
	var k := _kind[i]
	_rebirth(i, 1.25)
	_v[i] = _v[i] * 0.22 + Vector3(randf_range(-1.0, 1.0), randf_range(0.5, 2.0), randf_range(-1.0, 1.0)) * 1.5
	_kind[i] = 3
	_drag[i] = 2.2
	_buoy[i] = 5.0
	_life[i] = minf(_life[i], _age[i] + (0.5 if k == 2 else 0.32))


## 火团到落点：ground = 落在地上（顺着地面摊开、往上翻，一部分变成贴地往前舔的火舌）；否则 = 打在人身上（裹着人往两边、往后绕过去）
func _splash(i: int, ground := true) -> void:
	var k := _kind[i]
	var v := _v[i]
	var sp := v.length()
	var nrm := Vector3.UP if ground else -dir
	var tang := v - nrm * v.dot(nrm)
	var rnd := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))
	rnd -= nrm * rnd.dot(nrm)
	var out := tang * (0.6 if ground else 0.22) + rnd * sp * 0.16 + nrm * randf_range(1.2, 3.2)      # 落地的顺着喷的方向往前铺开（复审：压低，别在落点堆成一根火柱、把后面那一路挡掉）
	if not ground:
		# 打在人身上：火流裹着人往两边、往后绕过去（接着往前走、不在人跟前堆成一团把人盖住）
		out = v * 0.4 + rnd.normalized() * sp * 0.14 + Vector3.UP * randf_range(1.0, 3.0)
	_v[i] = out
	_kind[i] = 3
	_drag[i] = 2.6 if ground else 1.8
	_buoy[i] = 3.0 if ground else 5.0
	if ground:
		_rebirth(i, 1.12)
		_s1[i] = maxf(_s1[i], width * 1.0)
	else:
		_rebirth(i, 0.95)
		_a[i] = 0.8
	_life[i] = maxf(_life[i], _age[i] + 0.45)
	if ground and k == 0 and randf() < (0.62 if Vfx.lite else 0.8):
		# 贴地往前舔的火舌（扇形铺开），一路烧焦痕。2026-11-26 复审：落地后剩下的那段射程（至少 4 米）全靠它们铺满 ——
		# 火流穿过人、落地之后贴着地面一路烧到射程尽头，焚天那 28 米从身后的镜头看得出是一整道
		var fl := Vector3(dir.x, 0.0, dir.z)
		fl = fl.normalized() if fl.length_squared() > 1e-4 else Vector3.FORWARD
		var sd := fl.cross(Vector3.UP).normalized()
		var at := _p[i] + Vector3.UP * 0.25
		var run := maxf(reach - impact_dist, 4.0) * randf_range(0.55, 1.05)
		var v0 := clampf(run / 0.45, 10.0, 34.0)
		var spread := lerpf(4.0, 2.2, clampf(run / 12.0, 0.0, 1.0))
		_add(at, fl * v0 + sd * randf_range(-spread, spread) + Vector3.UP * 0.4, randf_range(0.55, 0.75),
				width * 0.55, width * randf_range(1.15, 1.5) * (1.15 if aw else 1.0), randf_range(0.55, 0.9), 1.9, 1.2, 0.0, 1.0, 4, 1e9)
	if k == 2:
		# 火球炸开
		_life[i] = _age[i] + 0.5
		var at := _p[i]
		var bk := 1.0 if ground else 0.6
		for n in (7 if not Vfx.lite else 4):
			var a := TAU * float(n) / 7.0 + randf() * 0.5
			var d := (Vector3(cos(a), 0.0, sin(a)) * 0.9 + nrm * 0.7).normalized()
			_add(at, d * randf_range(6.0, 10.0), randf_range(0.45, 0.6), width * 0.6 * bk, width * 1.5 * bk, 0.9, 1.5, 3.0, 4.0, 1.0 if ground else 0.8, 3, 1e9)
		needles_p(at, nrm, 0, pal, width * 2.6, 0.4, 0.09, 18)
		Vfx.space_ring(at, width * 1.6, pal["edge"], 0.4, 0.07)
		if ground:
			scorch(Vector3(at.x, impact_pos.y, at.z), width * 2.6, 1.0)
		orb_burst.emit(at)


func _draw() -> void:
	var mm := _mm.multimesh
	var n := _p.size()
	var cam := get_viewport().get_camera_3d()
	var order: Array = range(n)
	if cam != null and n >= 8:      # 少的时候不排（省一次 sort_custom）
		var cp := cam.global_position
		var dist := PackedFloat32Array()
		dist.resize(n)
		for i in n:
			dist[i] = _p[i].distance_squared_to(cp)
		order.sort_custom(func(a: int, b: int) -> bool: return dist[a] > dist[b])
	for k in n:
		var i: int = order[k]
		var f := _age[i] / _life[i]
		var s := 0.0
		if _kind[i] <= 2:
			s = _flight_size(i)
		else:
			var fb := clampf((_age[i] - _born[i]) / maxf(_life[i] - _born[i], 0.01), 0.0, 1.0)
			var grow := 1.0 - (1.0 - minf(fb * 1.6, 1.0)) * (1.0 - minf(fb * 1.6, 1.0))
			s = lerpf(_s0[i], _s1[i], grow)
		var sp := _v[i].length()
		var l := s * (1.0 + minf(sp * 0.03, 1.5)) * _str[i]
		var d := _ld[i]
		mm.set_instance_transform(k, Transform3D(Basis(d * l, Vector3(0.0, s, 0.0), Vector3(0.0, 0.0, 1.0)), _p[i]))
		mm.set_instance_custom_data(k, Color(f, _seed[i], _heat[i], _a[i]))
	mm.visible_instance_count = n
	if _sm != null:
		var smm := _sm.multimesh
		var sn := _sp.size()
		for i in sn:
			var sz := _ssize[i] * (0.75 + 0.25 * minf(_sage[i] * 8.0, 1.0))
			var b := Basis(Vector3.UP, _srot[i]).scaled(Vector3(sz, 1.0, sz))
			smm.set_instance_transform(i, Transform3D(b, _sp[i]))
			smm.set_instance_custom_data(i, Color(_sage[i], _sseed[i], _sglow[i], 1.0))
		smm.visible_instance_count = sn
