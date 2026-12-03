extends Node3D
## 逐影飞星（2026-12-02）的一颗飞星：本机（kit 管判定）和联机木偶（puppet，只画）同一个节点，挂 Vfx.root。
## 状态：FLY 直线飞（45 米 / 秒，飞满射程悬停）· FALL 抛上去再落进圈（星落 / 星陨 / 千影步自动抛的）· STUCK 扎在人身上（跟着他走）·
##       GROUND 扎在地上 · HOVER 悬在空中 · DEAD。STUCK / GROUND / HOVER = 「影位」（is_anchor），活 life 秒；影闪 / 千影步 / Z 收回。
## 判定都在 kit（_tick 里按 prev / global_position 这一段扫人）；这里只管走位、样子、到点的事件（ev：kit 读了就清）。
## 样子：0.9 米四角星（zf_fx.star_mesh，墨线 + 刃尖发光）飞行时高速自转 + 身后两根拖尾（星光 + 墨），每飞 5 米一颗星屑；
##       扎住了斜插、刃尖一闪一闪（每 0.6 秒一颗星芒），地上 / 空中的影位脚下一圈影位标记（zf_mark mode 0，看得到）。
## 延时的东西都认 is_instance_valid；不攥别的节点（宿主用 weakref）。故意不写 class_name。

const ZfFx := preload("res://scripts/inherit/zhuying_feixing/zf_fx.gd")
const Proj := preload("res://scripts/spell_projectile.gd")

enum S { FLY, FALL, STUCK, GROUND, HOVER, DEAD }

var aw := false
var puppet := false
var state := S.FLY
var size := 0.9
var vel := Vector3.ZERO
var reach := 28.0
var travelled := 0.0
var prev := Vector3.ZERO          # 上一帧在哪（kit 扫这一段）
var life := 3.0
var age := 0.0
var anchored_us := 0              # 什么时候成了影位（挑「最新」那颗）
var tag := ""                     # e / ae / q / aq / r / ar
var cast_id := 0
var dmg := 0.0
var ev := ""                      # 到点的事件：hover / ground / land / expire / drop（kit 读了清掉）
var hit_ids := {}                 # 这颗已经打过谁（instance id）
var _host: WeakRef = null
var _host_off := Vector3.ZERO
var _f0 := Vector3.ZERO
var _f1 := Vector3.ZERO
var _f2 := Vector3.ZERO
var _ft := 0.0
var _fT := 0.7
var _mesh: MeshInstance3D = null
var _tails: Array = []
var _mark: MeshInstance3D = null
var _spin := 0.0
var _tw := 0.0
var _dust := 0.0
var _tilt := Basis.IDENTITY
var _mark_r := 0.75
var _glow: MeshInstance3D = null    # 影位星芒：扎住以后一直在星上一亮一暗（对面看得到「这颗星会闪人」）


static func make(aw_on: bool, sz := 0.9, as_puppet := false) -> Node3D:
	if not ZfFx.ok():
		return null
	var me: Node3D = (load("res://scripts/inherit/zhuying_feixing/zf_star.gd") as GDScript).new()
	me.set("aw", aw_on)
	me.set("size", sz)
	me.set("puppet", as_puppet)
	Vfx.root.add_child(me)
	return me


func _ready() -> void:
	_mesh = ZfFx.star_node(aw, size)
	add_child(_mesh)
	var p := ZfFx.pal(aw)
	for c: Color in [p["ink"], p["star"]]:
		var t := Vfx.persistent_sprite(c, 2)
		t.visible = false
		_tails.append(t)
	prev = global_position


func _exit_tree() -> void:
	for t: Variant in _tails:
		if is_instance_valid(t):
			(t as Node).queue_free()
	_tails.clear()
	if _mark != null and is_instance_valid(_mark):
		_mark.queue_free()


# ---------- 发射 / 落下 / 扎住 ----------

func launch(from: Vector3, dir: Vector3, speed: float, max_reach: float) -> void:
	global_position = from
	prev = from
	vel = dir.normalized() * speed
	reach = max_reach
	travelled = 0.0
	state = S.FLY


## 抛上去再落到 to（地面）：二次贝塞尔，apex 在中点上方 h 米，T 秒走完
func toss(from: Vector3, to: Vector3, h: float, T: float) -> void:
	global_position = from
	prev = from
	_f0 = from
	_f2 = to
	_f1 = from.lerp(to, 0.5) + Vector3.UP * h
	_ft = 0.0
	_fT = maxf(T, 0.1)
	state = S.FALL


func stick_to(host: Node3D, at: Vector3) -> void:
	_host = weakref(host)
	_host_off = at - Proj.aim_of(host)
	_host_off = _host_off.limit_length(Proj.body_r(host) + 0.35)
	global_position = Proj.aim_of(host) + _host_off
	_anchor(S.STUCK, 3.0)
	_tilt = Basis(Vector3(randf_range(-1, 1), 0.3, randf_range(-1, 1)).normalized(), randf_range(0.5, 1.1))


func set_ground(at: Vector3, life_s := 3.0) -> void:
	global_position = at + Vector3.UP * size * 0.28
	_anchor(S.GROUND, life_s)
	_tilt = Basis(Vector3.RIGHT, -0.55) * Basis(Vector3.UP, randf() * TAU)
	_show_mark(0.75)


func hover(at: Vector3, life_s := 1.5) -> void:
	global_position = at
	_anchor(S.HOVER, life_s)
	_tilt = Basis.IDENTITY
	_show_mark(0.6)


func _anchor(s: int, life_s: float) -> void:
	state = s
	life = life_s
	age = 0.0
	anchored_us = Time.get_ticks_usec()
	vel = Vector3.ZERO
	_tw = 0.15
	for t: Variant in _tails:
		if is_instance_valid(t):
			(t as Node3D).visible = false
	ZfFx.twinkle(global_position, aw, 0.9, 0.2)
	if _glow == null or not is_instance_valid(_glow):
		_glow = ZfFx.mark_node(2, aw, 0.5, self)
		_glow.top_level = true


func _show_mark(r: float) -> void:
	_mark_r = r
	if _mark == null or not is_instance_valid(_mark):
		_mark = ZfFx.mark_node(0, aw, r)
	var fy := ZfFx.floor_at(global_position.x, global_position.z)
	var g := Vector3(global_position.x, fy + 0.06, global_position.z)
	if state == S.HOVER and global_position.y - fy > 6.0:
		g = global_position + Vector3.DOWN * 0.6      # 空中悬着、离地太远：标记跟着星（平躺在星下面）
	_mark.global_position = g


func is_anchor() -> bool:
	return state == S.STUCK or state == S.GROUND or state == S.HOVER


func host() -> Node3D:
	if _host == null:
		return null
	var h: Variant = _host.get_ref()
	if h == null or not is_instance_valid(h) or not (h as Node3D).is_inside_tree():
		return null
	return h as Node3D


func flying() -> bool:
	return state == S.FLY or state == S.FALL


## 影闪 / 星斩之前那一闪（对面看得到）
func flash() -> void:
	ZfFx.pre_flash(global_position, aw)
	_mesh.scale = Vector3.ONE * size * 1.5


## 收回 / 掉了 / 炸成星屑：画一下就删
func pop_out(dust := true) -> void:
	if state == S.DEAD:
		return
	state = S.DEAD
	if dust:
		ZfFx.stardust(global_position, aw, 5)
	queue_free()


# ---------- 每帧 ----------

func _process(dt: float) -> void:
	if state == S.DEAD:
		return
	prev = global_position
	_spin += dt * (26.0 if flying() else 2.0)
	match state:
		S.FLY:
			var step := vel * dt
			global_position += step
			travelled += step.length()
			_orient_fly(vel)
			_dust -= step.length()
			if _dust <= 0.0:
				_dust = 9.0 if Vfx.lite else 5.0
				ZfFx.twinkle(global_position, aw, 0.45, 0.35)
			var fy := ZfFx.floor_at(global_position.x, global_position.z)
			if global_position.y <= fy + 0.05:
				set_ground(Vector3(global_position.x, fy, global_position.z))
				ev = "ground"
			elif travelled >= reach:
				hover(global_position)
				ev = "hover"
		S.FALL:
			_ft += dt
			var u := clampf(_ft / _fT, 0.0, 1.0)
			var q := _f0.lerp(_f1, u).lerp(_f1.lerp(_f2, u), u)
			var v := q - global_position
			global_position = q
			if v.length_squared() > 1e-6:
				_orient_fly(v)
			if u >= 1.0:
				set_ground(_f2)
				ev = "land"
		S.STUCK:
			var h := host()
			if h == null or not Proj.alive(h):
				ev = "drop"
				if puppet:
					pop_out()
				return
			global_position = Proj.aim_of(h) + _host_off
			_tick_anchor(dt)
		S.GROUND, S.HOVER:
			_tick_anchor(dt)
	_mesh.scale = _mesh.scale.lerp(Vector3.ONE * size, minf(1.0, dt * 12.0))


func _orient_fly(v: Vector3) -> void:
	var f := v.normalized()
	var up := Vector3.UP if absf(f.y) < 0.95 else Vector3.RIGHT
	var x := up.cross(f).normalized()
	var y := f.cross(x).normalized()
	# 本地 Z = 飞行方向（星面朝飞行方向：从身后的镜头看是一整颗四角星），绕 Z 高速自转
	global_basis = Basis(x, y, f) * Basis(Vector3(0, 0, 1), _spin)
	for i in _tails.size():
		var t: Variant = _tails[i]
		if not is_instance_valid(t):
			continue
		var tn := t as Node3D
		tn.visible = true
		var ln := clampf(travelled, 0.5, 4.6) if state == S.FLY else 3.2
		Vfx.place_streak(tn, global_position - f * ln * 0.5, f, ln, (0.62 if i == 0 else 0.3) * size / 0.9)


func _tick_anchor(dt: float) -> void:
	age += dt
	global_basis = _tilt * Basis(Vector3(0, 0, 1), _spin)
	_tw -= dt
	if _tw <= 0.0:
		_tw = 0.6
		# 刃尖一闪（影位提示）
		ZfFx.twinkle(global_position + global_basis * Vector3(size * 0.45, 0.0, 0.0), aw, 0.55, 0.22)
	if _mark != null and is_instance_valid(_mark):
		var m := _mark.material_override as ShaderMaterial
		m.set_shader_parameter("spin", _spin * 0.5)
		m.set_shader_parameter("blink", clampf(1.0 - (0.6 - _tw) * 4.0, 0.0, 1.0))
		# 到期前 0.3 秒收成一点（不半透明淡出）
		var sk := clampf((life - age) / 0.3, 0.0, 1.0)
		_mark.scale = Vector3(_mark_r * 2.0 * sk + 0.01, 1.0, _mark_r * 2.0 * sk + 0.01)
	if _glow != null and is_instance_valid(_glow):
		var k := 0.85 + 0.35 * absf(sin(age * 5.0))
		var fade := clampf((life - age) / 0.4, 0.0, 1.0)
		_glow.global_position = global_position + Vector3.UP * 0.15
		_glow.scale = Vector3.ONE * 1.1 * k * fade
	if age >= life:
		ev = "expire"
		if puppet:
			pop_out()
