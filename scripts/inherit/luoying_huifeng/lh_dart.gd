extends Node3D
## 落英回风（2026-12-02）的一片花瓣刃（落英镖 / 千英回旋）：一朵 0.6 米的五瓣花竖着高速转 + 身后一串小花瓣（lh_petals 尾巴），挂 Vfx.root。
## 本机（kit 每帧扫人、到点换段）和联机木偶（puppet：照同一条路飞完自己删）同一个节点。
## 路：OUT 从出手点飞到远点（先快后慢）→ BACK 拐个弯飞回 home（kit 每帧把 home 设成人的手；木偶 = 出手点），先慢后快 ·
##     ORBIT 绕着 home 转（千英回旋的三圈）· SEEK 飞向一个人（到了接 BACK）。到点的事件放在 ev 里（kit 读了清掉）。
## 判定在 kit（按 prev / global_position 这一段扫）；这里只管走位和样子。故意不写 class_name。

const LhFx := preload("res://scripts/inherit/luoying_huifeng/lh_fx.gd")
const Proj := preload("res://scripts/spell_projectile.gd")

enum M { OUT, BACK, ORBIT, SEEK, DONE }

var aw := false
var puppet := false
var mode := M.OUT
var home := Vector3.ZERO
var prev := Vector3.ZERO
var ev := ""
var cast_id := 0
var hit_out := {}
var hit_back := {}
var hit_orbit := {}
var _a := Vector3.ZERO
var _b := Vector3.ZERO
var _ctl := Vector3.ZERO
var _t := 0.0
var _T := 0.4
var _seek: WeakRef = null
var _oa := 0.0
var _or := 2.4
var _ow := 0.0
var _mesh: MeshInstance3D = null
var _tail: Node3D = null
var _em := 0.0
var _spin := 0.0


static func make(aw_on: bool, as_puppet := false) -> Node3D:
	if not LhFx.ok():
		return null
	var me: Node3D = (load("res://scripts/inherit/luoying_huifeng/lh_dart.gd") as GDScript).new()
	me.set("aw", aw_on)
	me.set("puppet", as_puppet)
	Vfx.root.add_child(me)
	return me


func _ready() -> void:
	_mesh = LhFx.blossom_node(aw, 0.85, LhFx.petal_mat(aw, false, 1.6))
	add_child(_mesh)
	_tail = load("res://scripts/inherit/luoying_huifeng/lh_petals.gd").call("make", aw, 26 if not Vfx.lite else 14, false)
	prev = global_position


func _exit_tree() -> void:
	# 尾巴留着自己落完（不是 persistent：花瓣没了自己删）
	pass


func go_out(from: Vector3, to: Vector3, T: float) -> void:
	global_position = from
	prev = from
	_a = from
	_b = to
	_t = 0.0
	_T = T
	mode = M.OUT


## 飞回 home：从现在的位置出发，拐个小弯（控制点偏到一侧 0.5 米：回程基本是朝人飞的直线 = 破法「别站在你和刃中间」）
func go_back(T: float, bend := 0.5) -> void:
	_a = global_position
	var d := home - _a
	var side := d.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 1e-4 else Vector3.RIGHT
	_ctl = _a.lerp(home, 0.35) + side * bend * (1.0 if randf() < 0.5 else -1.0)
	_t = 0.0
	_T = T
	mode = M.BACK


func go_orbit(a0: float, r: float, w: float, T: float) -> void:
	_oa = a0
	_or = r
	_ow = w
	_t = 0.0
	_T = T
	mode = M.ORBIT


func go_seek(target: Node3D, T: float) -> void:
	_seek = weakref(target)
	_a = global_position
	_t = 0.0
	_T = T
	mode = M.SEEK


func seek_target() -> Node3D:
	var s: Variant = _seek.get_ref() if _seek != null else null
	return s as Node3D if s != null and is_instance_valid(s) else null


func finish() -> void:
	if mode == M.DONE:
		return
	mode = M.DONE
	LhFx.burst(global_position, aw, 6, 3.0, 0.5, 0.24)
	queue_free()


func _process(dt: float) -> void:
	if mode == M.DONE:
		return
	prev = global_position
	_t += dt
	var u := clampf(_t / maxf(_T, 0.01), 0.0, 1.0)
	match mode:
		M.OUT:
			var e := 1.0 - (1.0 - u) * (1.0 - u)
			global_position = _a.lerp(_b, e)
			if u >= 1.0:
				ev = "turn"
				if puppet:
					go_back(0.5)
		M.BACK:
			var e2 := u * u
			global_position = _a.lerp(_ctl, e2).lerp(_ctl.lerp(home, e2), e2)
			if u >= 1.0 or global_position.distance_to(home) < 0.4:
				ev = "home"
				if puppet:
					finish()
					return
		M.ORBIT:
			_oa += _ow * dt
			global_position = home + Vector3(cos(_oa) * _or, 0.25 * sin(_oa * 2.0), sin(_oa) * _or)
			if u >= 1.0:
				ev = "orbit_done"
		M.SEEK:
			var s := seek_target()
			var to := Proj.aim_of(s) if s != null and Proj.alive(s) else _a + (global_position - _a).normalized() * 6.0
			var e3 := u * (2.0 - u)
			global_position = _a.lerp(to, e3)
			if u >= 1.0:
				ev = "seek_done"
	# 样子：花面朝前进方向、高速转；身后一串小花瓣
	var v := global_position - prev
	_spin += dt * (22.0 if mode != M.ORBIT else 14.0)
	if v.length_squared() > 1e-6:
		var f := v.normalized()
		var up := Vector3.UP if absf(f.y) < 0.95 else Vector3.RIGHT
		var x := up.cross(f).normalized()
		_mesh.global_basis = Basis(x, f.cross(x), f).rotated(f, _spin) * Basis.from_scale(Vector3.ONE * 0.85)
	_em -= dt
	if _em <= 0.0 and _tail != null and is_instance_valid(_tail):
		_em = 0.05 if Vfx.lite else 0.03
		_tail.call("emit", global_position + Vector3(randf_range(-0.15, 0.15), randf_range(-0.15, 0.15), randf_range(-0.15, 0.15)),
				-v.normalized() * 1.5 + Vector3(randf_range(-0.6, 0.6), randf_range(-0.2, 0.6), randf_range(-0.6, 0.6)), randf_range(0.45, 0.7), randf_range(0.24, 0.34), 8.0, 2.0, 1.2)
