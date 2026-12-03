extends Node3D
## 金芒破邪（2026-12-02）一道飞行中的星芒（只管画）：星芒针（jp_fx.needle_mesh，白芒针尖 + 淡金针身 + 墨尾）+ 身后三层拖尾（墨 / 淡金 / 白芯）。
## 本机：kit 每帧 place(p, dir) 驱动（判定在 kit），打中 / 落地 finish()；远端 / 纯画面：fly(p, dir, speed, range, home, turn) 自己飞、追（拐弯），落地 / 飞满自己收。
## 追踪时拖尾是弯的：记最近几个点、拖尾按最近的那段方向摆。挂 Vfx.root（top_level），进 JpFx.GROUP。故意不写 class_name。

const JpFx := preload("res://scripts/inherit/jinmang_poxie/jp_fx.gd")

const TRAIL := 4.5
const WIDTH := 0.15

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
var _hist: Array = []          # 最近的几个位置（拖尾跟着弯）
var _self := false
var _speed := 32.0
var _left := 0.0
var _home_wr: WeakRef = null
var _turn := 0.0
var _done := false
var _seek := {}

## 追丢（本机判定 kit._tick_darts 和远端画面这里同一条）：被追的人一下子挪开 —— 急闪 / 瞬身 / 突进
## （挪动量按 0.15 秒衰减累加，超过 5.5 米；跑 / 飞到不了）—— 或者跑到星芒身后 70° 以外，这道星芒就不追了、直飞，打空钉地
const LOSE_CONE := 1.22
const LOSE_JUMP := 5.5
const LOSE_TAU := 0.15


## sk：每道星芒自己的一个字典（记上一帧目标位置和累计挪动）；ang = 星芒朝向和「该去的方向」的夹角。返回 true = 追丢
static func lost(sk: Dictionary, aim: Vector3, ang: float, cdt: float) -> bool:
	if sk.has("hs"):
		sk["acc"] = float(sk.get("acc", 0.0)) * exp(-cdt / LOSE_TAU) + aim.distance_to(sk["hs"] as Vector3)
	sk["hs"] = aim
	return float(sk.get("acc", 0.0)) > LOSE_JUMP or ang > LOSE_CONE


static func make(a: bool, len_m: float, is_remote := false) -> Node3D:
	if not JpFx.ok():
		return null
	var me: Node3D = (load("res://scripts/inherit/jinmang_poxie/jp_dart.gd") as GDScript).new()
	me.set("aw", a)
	me.set("length", len_m)
	me.set("remote", is_remote)
	me.add_to_group(JpFx.GROUP)
	Vfx.root.add_child(me)
	return me


func _ready() -> void:
	top_level = true
	_mesh = MeshInstance3D.new()
	_mesh.mesh = JpFx.needle_mesh()
	_mesh.material_override = JpFx.shared_mat(aw, "n")
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)
	var p := JpFx.pal(aw)
	var line: Color = p["line"]
	_ink = _streak(Color(line.r, line.g, line.b, 0.85), 0)
	_glow = _streak(p["mid"], 1)
	_core = _streak(Color.WHITE, 2)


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


func place(p: Vector3, dir: Vector3) -> void:
	if _done:
		return
	if _has:
		_travel += p.distance_to(_p)
	_has = true
	_p = p
	if dir.length_squared() > 1e-6:
		_dir = dir.normalized()
	_hist.push_front(p)
	if _hist.size() > 6:
		_hist.pop_back()
	_draw()


func fly(p: Vector3, dir: Vector3, speed: float, rng: float, home: Node3D = null, turn := 0.0) -> void:
	_self = true
	_speed = speed
	_left = rng
	_home_wr = weakref(home) if home != null else null
	_turn = turn
	place(p, dir)


func finish() -> void:
	if _done:
		return
	_done = true
	if is_instance_valid(_mesh):
		_mesh.visible = false
	var t0 := _travel
	var tw := create_tween()
	tw.tween_method(func(k: float) -> void:
		_travel = t0 * k
		_draw(), 1.0, 0.0, 0.12)
	tw.tween_callback(queue_free)


func _draw() -> void:
	_mesh.global_transform = Transform3D(JpFx.dir_basis(_dir).scaled(Vector3(1.3, 1.3, length)), _p + _dir * length * 0.4)
	var tl := minf(_travel, TRAIL)
	var vis := visible and tl > 0.25
	# 拖尾方向：最近那段（追踪时弯着走）
	var tdir := _dir
	if _hist.size() >= 4:
		var v: Vector3 = _p - (_hist[3] as Vector3)
		if v.length_squared() > 0.01:
			tdir = v.normalized()
	for pair: Array in [[_ink, 1.9, 1.0], [_glow, 1.0, 0.95], [_core, 0.35, 0.88]]:
		var s: Variant = pair[0]
		if s == null or not is_instance_valid(s):
			continue
		var sm := s as MeshInstance3D
		sm.visible = vis
		if vis:
			var L := tl * float(pair[2])
			Vfx.place_streak(sm, _p - tdir * (L * 0.5 + 0.05), tdir, L, WIDTH * float(pair[1]))


func _process(dt: float) -> void:
	if _done or not _self:
		return
	var h: Node3D = _home_wr.get_ref() as Node3D if _home_wr != null else null
	if h != null and is_instance_valid(h) and _turn > 0.0:
		var aim := h.global_position + Vector3.UP * 1.1
		var want := (aim - _p).normalized()
		var ang := _dir.angle_to(want)
		if lost(_seek, aim, ang, dt):
			_home_wr = null
			JpFx.lose_spark(_p, _dir, aw)
		elif ang > 1e-3:
			var ax := _dir.cross(want)
			if ax.length_squared() > 1e-8:
				_dir = _dir.rotated(ax.normalized(), minf(ang, _turn * dt)).normalized()
	var step := _speed * dt
	var np := _p + _dir * step
	_left -= step
	var gy := JpFx.floor_at(np)
	if np.y <= gy + 0.05 or _left <= 0.0:
		np.y = maxf(np.y, gy + 0.05)
		place(np, _dir)
		finish()
		return
	place(np, _dir)
