extends "res://scripts/heroes/sn_art.gd"
## 拳（日曜）的命中流光（2026-12-15，负责人：「被命中的玩家，敌人，boss身上加入一点流光的命中特效，这样表现会更好」）。
## 挨打的身上：几条光带绕着身子往上窜 + 几道细光顺着拳劲穿过去 + 一点碎火星；跟着挨打的人走，按体型放大（Boss 的部位也一样）。
## 光带用 sn_whip.gdshader（弯曲在显卡里算，脚本每帧只推一个 k）。
##   hit(目标, 圈心, 半径, 拳劲方向, 配色, 多重)；配色 0 = 金、1 = 热视线的红、2 = 寒气的冰蓝、3 = 觉醒的金 + 蓝
## 谁能放、多久放一次由 kit_zhenyue._flow 管；这里只管场上最多几份。只画不判。故意不写 class_name。

const Fx := preload("res://scripts/heroes/sn_fx.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const ICE := {"c_core": Color(0.96, 1.0, 1.0), "c_hot": Color(0.66, 0.94, 1.0), "c_body": Color(0.16, 0.6, 1.0), "c_deep": Color(0.05, 0.18, 0.75), "c_dark": Color(0.02, 0.04, 0.25)}
const MAX := 12               # 场上最多几份（手机 5）：再多就不放了

static var _n := 0

var who: Node3D = null
var _off := Vector3.ZERO      # 圈心和目标瞄准点差多少
var _rib: Array = []          # [网格, 材质, 出生, 活多久]


static func hit(e: Node3D, c: Vector3, r: float, d: Vector3, pal: int, k: float) -> void:
	if not HeroFx.ok() or _n >= (5 if Vfx.lite else MAX):
		return
	var n: Node3D = (load("res://scripts/heroes/sn_hit.gd") as GDScript).new()
	n.call("_set_fwd", d)
	n.set("ground", c.y)
	Vfx.root.add_child(n)
	n.call("_begin", e, c, r, d.normalized() if d.length_squared() > 1e-6 else Vector3.FORWARD, pal, k)


func _enter_tree() -> void:
	_n += 1


func _exit_tree() -> void:
	_n -= 1


func _begin(e: Node3D, c: Vector3, r: float, d: Vector3, pal: int, k: float) -> void:
	life = 1.2
	global_position = c
	if e != null and is_instance_valid(e):
		who = e
		_off = c - Proj.aim_of(e)
	var heavy := k >= 0.9
	var big := r > 2.2      # Boss：带子不跟着一起变粗（会成一根根灯管），改成多几条、弯得厉害些
	var w := 0.17 * minf(sqrt(r / 0.7), 1.3) * lerpf(0.8, 1.35, clampf(k, 0.0, 1.5) / 1.5)
	var main: Dictionary = Fx.RAY_RED if pal == 1 else (ICE if pal == 2 else Fx.RAY_GOLD)
	# 绕着身子往上窜的光带
	var wrap := ((2 if heavy else 1) if Vfx.lite else (3 if heavy else 2)) + ((1 if Vfx.lite else 2) if big else 0)
	for i in wrap:
		var cold := pal == 3 and i % 2 == 1
		var tilt := Vector3(randf_range(-0.35, 0.35), 1.0, randf_range(-0.35, 0.35)).normalized()
		var h := r * randf_range(2.0, 2.8)
		_ribbon(tilt, -tilt * h * 0.55, ICE if cold else main, {"bl": h, "wid": w * randf_range(0.8, 1.3), "r0": r * 1.15, "r1": r * randf_range(0.8, 1.25), "amp": r * 0.22,
				"turns": randf_range(0.9, 1.5) * (1.0 if randf() < 0.5 else -1.0), "curl": (0.13 if big else 0.06) * r, "drift": r * 0.9}, 0.03 * float(i), randf_range(0.38, 0.52))
	# 顺着拳劲穿过去的细光
	var thru := (1 if not heavy else 3) if Vfx.lite else (2 if not heavy else 5)
	for i in thru:
		var dd := (d + Vector3(randf_range(-0.3, 0.3), randf_range(-0.15, 0.35), randf_range(-0.3, 0.3)) * (1.0 if heavy else 0.6)).normalized()
		var ln := r * randf_range(2.2, 4.2) * lerpf(0.8, 1.3, clampf(k, 0.0, 1.5) / 1.5)
		_ribbon(dd, -dd * ln * 0.45, ICE if (pal == 3 and i % 3 == 2) else main, {"bl": ln, "wid": w * randf_range(0.45, 0.8), "r0": r * randf_range(0.2, 0.9), "r1": r * randf_range(0.5, 1.4), "amp": r * randf_range(0.0, 0.4),
				"turns": randf_range(-0.22, 0.22), "curl": (0.16 if big else 0.1) * r, "drift": ln * randf_range(0.8, 1.6)}, randf() * 0.05, randf_range(0.26, 0.4))
	var bp: Dictionary = HEAT if pal == 1 else (FROST if pal == 2 else SUN)
	if heavy:
		_puff({"pos": c - d * r * 0.6, "s0": r * 0.8, "s1": r * 3.2, "grow": 0.05, "hold": 0.02, "fade": 0.16, "star": 1.0, "soft": 6.0, "pal": bp, "a": 0.8, "prio": 3})
	_embers(c, {"n": 18 if heavy else 8, "life": 0.45, "shot": true, "dir": d + Vector3.UP * 0.4, "spread": 55.0, "v0": 2.5, "v1": 9.0, "g": -4.0, "r": r * 0.8, "size": 0.42, "pal": bp})


## 一条光带：z = 走向，at = 离圈心多远起头
func _ribbon(z: Vector3, at: Vector3, cols: Dictionary, p: Dictionary, wait: float, sec: float) -> void:
	var m: ShaderMaterial = Fx._nv_mat(Fx.WHIP_SH, cols)
	m.render_priority = 3
	m.set_shader_parameter("phase", randf() * TAU)
	m.set_shader_parameter("warm", 0.25)
	for key: String in p:
		m.set_shader_parameter(key, p[key])
	var mi := _mi(Fx._strip_mesh(), m, 40.0)
	mi.visible = false
	var ax := _perp(z)
	mi.global_transform = Transform3D(Basis(ax[0], ax[1], z), global_position + at)
	_rib.append([mi, m, t + wait, sec])


func _step(_dt: float) -> void:
	if who != null:
		if is_instance_valid(who) and who.is_inside_tree():
			var to := Proj.aim_of(who) + _off
			if to.distance_to(global_position) < 12.0:
				global_position = to      # 光带是子节点，跟着一起走
		else:
			who = null
	var i := 0
	while i < _rib.size():
		var b: Array = _rib[i]
		var k := (t - float(b[2])) / float(b[3])
		var mi: MeshInstance3D = b[0]
		if k >= 1.0:
			mi.queue_free()
			_rib.remove_at(i)
			continue
		(b[1] as ShaderMaterial).set_shader_parameter("k", maxf(k, 0.0))
		mi.visible = k >= 0.0
		i += 1


func _idle() -> bool:
	return _rib.is_empty()


## 别人打的：画面号只带了位置，找最近的那个人 / 怪贴上去（挨打的可能就是我自己）
static func remote(c: Vector3, v: Vector3, roll: float) -> void:
	if Vfx.root == null or not Vfx.root.is_inside_tree():
		return
	var best: Node3D = null
	var bd := 3.0
	var all: Array = Proj.targets(Vfx.root.get_tree()).duplicate()
	all.append_array(Vfx.root.get_tree().get_nodes_in_group("player"))
	for n: Variant in all:
		if n is Node3D and is_instance_valid(n) and (n is EnemyDummy or (n as Node3D).has_method("center")):
			var q := Proj.aim_of(n).distance_to(c)
			if q < bd:
				bd = q
				best = n
	hit(best, c, clampf(v.length(), 0.3, 8.0), v, clampi(int(roll / 100.0), 0, 3), clampf(fmod(absf(roll), 100.0) / 60.0, 0.2, 1.5))
