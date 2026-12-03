extends Node3D
## 天羽剑诀（2026-12-02）一根飞行中的剑翎（只管画）：翎身（tj_fx.feather_mesh，dragon_half + 墨线）+ 身后三层拖尾（墨靛衬底 / 紫藤 / 白芯，Vfx 的针形面片）。
## 本机：kit_tianyu_jianjue 每帧 place(p, dir) 驱动（判定在 kit），打中 / 扎地 / 飞满 finish()；
## 远端 / 纯画面：fly(p, dir, speed, range, home) 自己飞（略追踪：朝 home 拐），撞地 / 飞满射程自己 finish。
## 挂 Vfx.root（top_level 世界坐标），进 TjFx.GROUP。延时回调先 is_instance_valid。故意不写 class_name。

const TjFx := preload("res://scripts/inherit/tianyu_jianjue/tj_fx.gd")

## kind：0 翎（M1 / E）· 2 重翎（Z）· 3 贯日长翎（觉醒 Z / 蓄射）· 4 落翎（R / 终结的竖直拖尾）· 5 巨翎（R 中心）
const TRAIL := [5.5, 5.5, 10.0, 14.0, 4.5, 7.0]
const WIDTH := [0.17, 0.17, 0.28, 0.32, 0.16, 0.36]

var kind := 0
var aw := false
var length := 1.1
var remote := false

var _mesh: MeshInstance3D = null
var _ink: MeshInstance3D = null
var _glow: MeshInstance3D = null
var _core: MeshInstance3D = null
var _p := Vector3.ZERO
var _dir := Vector3.FORWARD
var _travel := 0.0
var _has := false
var _self := false
var _speed := 50.0
var _left := 0.0
var _home_wr: WeakRef = null
var _turn := 0.0
var _done := false
var _spin := 0.0


static func make(k: int, a: bool, len_m: float, is_remote := false) -> Node3D:
	if not TjFx.ok():
		return null
	var me: Node3D = (load("res://scripts/inherit/tianyu_jianjue/tj_dart.gd") as GDScript).new()
	me.set("kind", k)
	me.set("aw", a)
	me.set("length", len_m)
	me.set("remote", is_remote)
	me.add_to_group(TjFx.GROUP)
	Vfx.root.add_child(me)
	return me


func _ready() -> void:
	top_level = true
	_mesh = MeshInstance3D.new()
	_mesh.mesh = TjFx.feather_mesh()
	_mesh.material_override = TjFx.shared_mat(aw)
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)
	var p := TjFx.pal(aw)
	var line: Color = p["line"]
	_ink = _streak(Color(line.r, line.g, line.b, 0.85), 0)
	_glow = _streak(p["mid"], 1)
	if not (Vfx.lite and kind == 0):
		_core = _streak(Color.WHITE, 2)
	_spin = randf() * TAU


func _streak(c: Color, prio: int) -> MeshInstance3D:
	var s := Vfx.persistent_sprite(c, 2)
	var m := s.material_override as ShaderMaterial
	if m != null:
		m.render_priority = prio
	s.visible = false
	return s


func _exit_tree() -> void:
	for s: Variant in [_ink, _glow, _core]:
		if s != null and is_instance_valid(s):
			(s as Node).queue_free()


# ---------- 对外 ----------

## 本机驱动：摆到 p、朝 dir（翎尖朝前）
func place(p: Vector3, dir: Vector3) -> void:
	if _done:
		return
	if _has:
		_travel += p.distance_to(_p)
	_has = true
	_p = p
	if dir.length_squared() > 1e-6:
		_dir = dir.normalized()
	_draw()


## 自己飞：从 p 沿 dir、speed 米每秒、飞 rng 米；home = 追的人（转向 turn 弧度 / 秒）
func fly(p: Vector3, dir: Vector3, speed: float, rng: float, home: Node3D = null, turn := 0.0) -> void:
	_self = true
	_speed = speed
	_left = rng
	_home_wr = weakref(home) if home != null else null
	_turn = turn
	place(p, dir)


## 收：拖尾 0.12 秒收短、翎淡掉（打中 / 扎进地里的那一下由 kit / TjFx 另画）
func finish(keep_mesh := false) -> void:
	if _done:
		return
	_done = true
	if not keep_mesh and is_instance_valid(_mesh):
		_mesh.visible = false
	var t0 := _travel
	var tw := create_tween()
	tw.tween_method(func(k: float) -> void:
		_travel = t0 * k
		_draw(), 1.0, 0.0, 0.12)
	tw.tween_callback(queue_free)


func pos() -> Vector3:
	return _p


# ---------- 每帧 ----------

func _draw() -> void:
	var lk := length
	_mesh.global_transform = Transform3D(TjFx.dir_basis(_dir, Vector3.UP.rotated(_dir, _spin) if absf(_dir.y) < 0.95 else Vector3.RIGHT)
			.scaled(Vector3(1.0 + lk * 0.25, 1.0 + lk * 0.25, lk)), _p + _dir * lk * 0.15)
	var tl := minf(_travel, float(TRAIL[kind]))
	var w := float(WIDTH[kind])
	var vis := visible and tl > 0.25
	for pair: Array in [[_ink, 1.9, 1.0], [_glow, 1.0, 0.96], [_core, 0.34, 0.9]]:
		var s: Variant = pair[0]
		if s == null or not is_instance_valid(s):
			continue
		var sm := s as MeshInstance3D
		sm.visible = vis
		if vis:
			var L := tl * float(pair[2])
			Vfx.place_streak(sm, _p - _dir * (L * 0.5 + 0.1), _dir, L, w * float(pair[1]))


func _process(dt: float) -> void:
	if _done or not _self:
		return
	# 略追踪：朝 home 拐（远端画觉醒千翎）
	var h: Node3D = _home_wr.get_ref() as Node3D if _home_wr != null else null
	if h != null and is_instance_valid(h) and _turn > 0.0:
		var hp := h.global_position + Vector3.UP * 1.1
		var want := (hp - _p).normalized()
		var ang := _dir.angle_to(want)
		if ang > 1e-3 and ang < 1.6:
			var ax := _dir.cross(want)
			if ax.length_squared() > 1e-8:
				_dir = _dir.rotated(ax.normalized(), minf(ang, _turn * dt)).normalized()
	var step := _speed * dt
	var np := _p + _dir * step
	_left -= step
	var gy := TjFx.floor_at(np)
	if np.y <= gy + 0.05:
		np.y = gy + 0.05
		place(np, _dir)
		TjFx.thunk(np, _dir, aw)
		finish(false)
		return
	place(np, _dir)
	if _left <= 0.0:
		finish(false)
