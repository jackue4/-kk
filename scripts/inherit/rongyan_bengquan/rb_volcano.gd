extends Node3D
## 觉醒终结「火山降世」的火山（只管画；判伤在 kit，时刻和这里的常量一致）。本机 kit 和联机 remote_fx 同一个节点、同一条时间线：
##   0 ~ WARN        预警：地上一圈 10 米的红光（rb_lava shape 3）越来越亮 + 一阵阵从地里窜出来的火苗
##   WARN ~ ERUPT    拱起：一座熔岩虚影的火山（rb_fx.cone_mesh + rb_ghost：暗边亮轮廓、山身上熔岩脉往上流，半透明）从地底升起来 ——
##                   一圈窜起来的火舌、平躺的大波（12-02 用户：「不要用实体建模，都用虚影」→ 原来的实心岩块堆不要了）
##   ERUPT           喷发：火山口冲起 30 米的熔岩柱（细高的几条焰舌）、熔岩弹沿抛物线往外落（落点由 kit 给，给不了就自己挑）、
##                   立着 / 平躺的大空间波动、空间裂纹（桌面档）、冲击环、针芒；山坡上往下淌几道熔岩
##   COLLAPSE ~ END  塌：火山往下沉、抖动淡掉，扬起一圈尘浪
## 不放 static var；岩块网格 / 材质借 rb_fx 的缓存。故意不写 class_name。

const RbFx := preload("res://scripts/inherit/rongyan_bengquan/rb_fx.gd")
const RbRock := preload("res://scripts/inherit/rongyan_bengquan/rb_rock.gd")
const RbPool := preload("res://scripts/inherit/rongyan_bengquan/rb_pool.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const DragonFx := preload("res://scripts/heroes/dragon_fx.gd")
const Breath := preload("res://scripts/heroes/dragon_breath.gd")

const WARN := 1.1
const ERUPT := 1.55
const COLLAPSE := 2.7
const END := 3.5
const H := 11.0                 # 火山多高（米）
const BASE_R := 6.5             # 山脚半径
const WARN_R := 10.0

var g := Vector3.ZERO           # 火山中心（地面）
var aw := true
var bombs: Array = []           # 熔岩弹落点（kit 给；空 = 自己挑）

var _t := 0.0
var _cone: MeshInstance3D = null
var _mat: ShaderMaterial = null
var _phase := 0
var _rise := 0.0


static func make(center: Vector3, aw_on: bool, bomb_pts: Array = []) -> Node3D:
	if not RbFx.ok():
		return null
	var me: Node3D = (load("res://scripts/inherit/rongyan_bengquan/rb_volcano.gd") as GDScript).new()
	me.set("g", center)
	me.set("aw", aw_on)
	me.set("bombs", bomb_pts)
	Vfx.root.add_child(me)
	return me


func _ready() -> void:
	top_level = true
	global_position = g
	RbFx.warn(g, WARN_R, WARN, aw)
	_build_cone()
	_rumble_driver()


func _build_cone() -> void:
	_mat = RbFx.ghost_mat(aw, 9.0, Vector2(0.0, -1.0), 0.34)
	_cone = MeshInstance3D.new()
	_cone.mesh = RbFx.cone_mesh()
	_cone.material_override = _mat
	_cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cone.extra_cull_margin = H
	add_child(_cone)
	_cone.scale = Vector3(BASE_R, H, BASE_R)
	_cone.position = Vector3(0.0, -H - 1.0, 0.0)
	_cone.visible = false


## 预警期间：缝里一阵阵冒火 / 尘；拱起后：山坡上淌熔岩；喷发：火柱
func _rumble_driver() -> void:
	var wr: WeakRef = weakref(self)
	var lite := Vfx.lite
	var st := {"acc": 0.0, "col": 0.0}
	var tick := func(nd: Variant, dt: float, t: float) -> bool:
		var me: Variant = wr.get_ref()
		if me == null or not is_instance_valid(me):
			return false
		var v := me as Node3D
		var c: Vector3 = v.get("g")
		if t < WARN:
			st["acc"] = float(st["acc"]) + dt * (26.0 if not lite else 12.0) * (0.4 + t / WARN)
			while float(st["acc"]) >= 1.0:
				st["acc"] = float(st["acc"]) - 1.0
				var a := randf() * TAU
				var p := c + Vector3(cos(a), 0.0, sin(a)) * WARN_R * sqrt(randf()) * 0.95
				nd.puff(p + Vector3.UP * 0.2, Vector3(0.0, randf_range(2.0, 5.0), 0.0), randf_range(0.4, 0.6), 0.3, randf_range(0.8, 1.4),
						randf_range(0.3, 0.9), 1.6, 1.0, 1.0, 0.9)
			return true
		if t < ERUPT:
			return true
		if t < ERUPT + 1.0:
			# 火柱：细高的几条焰舌往上窜 30 米
			var top := c + Vector3.UP * (H - 0.6)
			st["col"] = float(st["col"]) + dt * (120.0 if not lite else 55.0)
			while float(st["col"]) >= 1.0:
				st["col"] = float(st["col"]) - 1.0
				var o := Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)) * 1.4
				var k := 1.0 - (t - ERUPT)
				nd.puff(top + o, Vector3(o.x * 1.6, randf_range(34.0, 46.0) * (0.55 + 0.45 * k), o.z * 1.6), randf_range(0.55, 0.75), 1.4,
						randf_range(3.0, 4.6), randf_range(0.6, 1.0), 2.6, 1.6, -6.0, 1.0)
				# 山坡上往下淌
				if randf() < 0.18:
					var a := randf() * TAU
					var d := Vector3(cos(a), 0.0, sin(a))
					nd.puff(top + d * 1.6, d * randf_range(5.0, 8.0) + Vector3.DOWN * 3.0, randf_range(0.7, 0.9), 0.7, 1.4, 0.9, 1.8, 0.5, -10.0, 1.0)
			return true
		return t < COLLAPSE + 0.3
	RbFx.driver(aw, tick, 150)


func _process(dt: float) -> void:
	_t += dt
	if _phase == 0 and _t >= WARN:
		_phase = 1
		_rise_fx()
	if _phase == 1:
		_rise = minf((_t - WARN) / (ERUPT - WARN), 1.0)
		var e := 1.0 - pow(1.0 - _rise, 3.0)
		_cone.position = Vector3(0.0, lerpf(-H - 1.0, 0.0, e) + sin(_t * 60.0) * 0.06, 0.0)
		RbFx.set_ghost(_mat, "flash", 0.6 * (1.0 - _rise))
		if _t >= ERUPT:
			_phase = 2
			_erupt_fx()
	if _phase == 2:
		_cone.position = Vector3(randf_range(-0.08, 0.08), sin(_t * 47.0) * 0.07, randf_range(-0.08, 0.08)) if _t < ERUPT + 0.6 else Vector3.ZERO
		RbFx.set_ghost(_mat, "flash", maxf(0.0, 0.9 - (_t - ERUPT) * 2.0))
		if _t >= COLLAPSE:
			_phase = 3
			_collapse_fx()
	if _phase == 3:
		var k := clampf((_t - COLLAPSE) / (END - COLLAPSE), 0.0, 1.0)
		_cone.position = Vector3(0.0, -k * k * H * 0.5, 0.0)
		RbFx.set_ghost(_mat, "alpha", 1.0 - k)
		if _t >= END:
			queue_free()


func _rise_fx() -> void:
	_cone.visible = true
	var p := RbFx.pal(aw)
	QiFx.wave(g + Vector3.UP * 0.3, 16.0, p["main"], 0.7, false, 0.09)
	RbFx.stone_ring(g, BASE_R + 1.0, aw, 16, 1.0, 2.4, 0.5)
	RbFx.later(0.15, RbFx.stone_ring.bind(g, BASE_R + 3.5, aw, 18, 1.1, 2.0, 0.4))
	RbFx.rocks(g, Vector3.UP, 26, 9.0, 1.8, aw)
	DragonFx._rocks(g, Vector3.UP, 16, 6.0, 1.6, true)
	Vfx.shockwave(g + Vector3.UP * 0.5, Vector3.UP, p["main"], 2.2)


func _erupt_fx() -> void:
	var p := RbFx.pal(aw)
	var fp := RbFx.fire(aw)
	var top := g + Vector3.UP * H
	Vfx.dun_slam(top, p["main"], 2.0)
	Vfx.shockwave(top, Vector3.UP, p["main"], 3.0)
	Vfx.sonic_boom(top, Vector3.UP, p["main"], 1.0, 2)
	QiFx.wave(g + Vector3.UP * 0.3, 22.0, p["main"], 0.9, false, 0.12, 0.0, 0.7)
	QiFx.wave(top, 14.0, p["main"], 0.8, false, 0.1, 0.1, 0.7)
	if RbFx.cam_d(top) > 6.0:
		CgFx.ring_warp(top + Vector3.UP * 2.0, Vector3.UP, 13.0, p["main"], 0.6, 0.1)
	RbFx.tear(top + Vector3.UP * 1.5, Vector3.UP, 3.0, 12.0, 0.6, aw)
	if not Vfx.lite:
		Vfx.space_crack(top + Vector3.UP * 4.0, p["main"], 3.4, 6, 0.6, 0.45)
		RbFx.tear(top + Vector3.UP * 5.0, Vector3.UP, 2.0, 8.0, 0.5, aw, 0.8)
	Breath.needles_p(top, Vector3.UP, 3, fp, 22.0, 0.6, 0.18, 30)
	Breath.needles_p(g + Vector3.UP * 0.3, Vector3.UP, 2, fp, 16.0, 0.5, 0.14, 32)
	DragonFx._ground_ring(g, p["hot"], 2.0, 22.0, 0.6)
	DragonFx._ground_ring(g, p["ink"], 1.5, 16.0, 0.7, 0.08)
	RbFx.rocks(top, Vector3.UP, 30, 14.0, 2.0, aw)
	if Vfx.lights:
		Vfx.flash_light(top + Vector3.UP * 3.0, p["main"], 5.0, 34.0, 0.7)
	# 熔岩弹：沿抛物线往外落（0.9 秒）
	var pts: Array = bombs.duplicate()
	if pts.is_empty():
		for i in 6:
			var a := TAU * float(i) / 6.0 + randf() * 0.5
			pts.append(g + Vector3(cos(a), 0.0, sin(a)) * randf_range(9.0, 16.0))
	for q: Variant in pts:
		var to := q as Vector3
		to.y = RbFx.floor_at(to)
		var T := 0.9
		var gv := 30.0
		var from := top + Vector3.UP * 1.0
		var v := (to - from) / T
		v.y = (to.y - from.y + 0.5 * gv * T * T) / T
		var rk := RbRock.make(1, from, v, aw, 1.3)
		if rk != null:
			rk.set("self_drive", true)
			rk.set("vel", v)
			rk.set("grav", gv)
			rk.set("max_t", T + 0.4)
			rk.set("boom_r", 2.4)
		# 落点留一滩（只画：终结放完传承就收了，这几滩不再参与机制）
		RbFx.later(T, RbPool.make_pool.bind(to, 2.4, 4.0, aw))


func _collapse_fx() -> void:
	var p := RbFx.pal(aw)
	DragonFx._rocks(g, Vector3.UP, 20, 7.0, 2.0, true)
	RbFx.rocks(g + Vector3.UP * 2.0, Vector3.UP, 18, 6.0, 1.6, aw)
	QiFx.wave(g + Vector3.UP * 0.3, 12.0, p["main"], 0.6, false, 0.06)
