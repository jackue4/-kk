extends Node3D
## 一具被吊着的旧 Boss（2026-12-16）：晶渊巨像 golem / 渊瞳 eye / 烛阴 dragon 的模型和动画只读引用，材质换成褪色瓷 + 金缮（pg_puppet.gdshader）。
## 「被提着走」的感觉全在这里：
##   · 动作一格一格走（动画按 FPS 定格推进，不插值），绷线那一下才突然连起来；
##   · 整个身子挂在弹簧上：往哪儿拽先歪过去、再荡回来；悬空、落地都是被放下来的；
##   · 没线牵着的那截（头、手臂、脖子）自己耷拉着；绷起来 → 猛地抬头；断了 → 整截掉下去不再听话。
## 线（Line）：一头在神的指尖，一头拴在骨头上。SLACK 松（打不到）→ TAUT 绷（亮、变粗、能斩）→ CUT 断。故意不写 class_name。

const Combat := preload("res://scripts/combat.gd")
const SH := preload("res://shaders/puppet_god/pg_puppet.gdshader")
const SH_HULL := preload("res://shaders/puppet_god/pg_hull.gdshader")
const FPS := 11.0

const KINDS := {
	"golem": {"glb": "res://assets/creatures/crystal_golem.glb", "scale": 6.6, "piv": Vector3(0.0, 1.25, 0.0), "low": 8.3, "name": "晶渊巨像", "tint": Color(0.96, 0.86, 1.0), "keep": 0.12, "cells": 5.0,
			"idle": "100100", "droop": {"Bip01 Head": Vector3(0.55, 0, 0.1), "Bip01 Spine": Vector3(0.16, 0, 0)},
			"lines": [["arm_l", "Bip01 L Hand", 0, 1, "左腕的线"], ["arm_r", "Bip01 R Hand", 1, 1, "右腕的线"], ["back", "105", 0, 3, "脊背的线"], ["knee", "Bip01 R Calf", 1, 3, "膝上的线"]],
			"limbs": {"arm_l": ["Bip01 L UpperArm", "Bip01 L Forearm"], "arm_r": ["Bip01 R UpperArm", "Bip01 R Forearm"], "back": ["Bip01 Spine", "Bip01 Head"], "knee": ["Bip01 R Thigh"]}},
	"eye": {"glb": "res://assets/sf_boss/void_eye.glb", "scale": 0.42, "piv": Vector3(0.34, 30.36, -2.0), "low": 6.7, "name": "渊瞳", "tint": Color(0.82, 0.90, 1.0), "keep": 0.30, "cells": 4.0,
			"idle": "100100", "droop": {},
			"lines": [["top", "B", 0, 0, "左晶的线"], ["side", "A", 0, 1, "右晶的线"], ["low", "Eye", 0, 2, "眼后的线"]],
			"limbs": {"top": [], "side": [], "low": []}},
	"dragon": {"glb": "res://assets/tt_boss/fire_dragon.glb", "scale": 7.0, "piv": Vector3(0.0, 1.55, 0.0), "low": 10.5, "name": "烛阴", "tint": Color(1.0, 0.88, 0.84), "keep": 0.28, "cells": 6.0,
			"idle": "100100", "droop": {"Bip01 Neck": Vector3(0.25, 0, 0), "Bip01 Head": Vector3(0.3, 0, 0)},
			"lines": [["head", "Bip01 Head", 1, 0, "龙首的线"], ["wing_l", "Bone062", 1, 1, "左翼的线"], ["wing_r", "Bone052", 1, 2, "右翼的线"], ["tail", "Bone042", 1, 4, "龙尾的线"]],
			"limbs": {"head": ["Bip01 Neck", "Bip01 Neck1", "Bip01 Head"], "wing_l": ["Bone062"], "wing_r": ["Bone052"], "tail": ["Bone040", "Bone041"]}},
}
## 骨头上的挂点再往外挪一点（骨架坐标，模型单位）
const ATT := {"dragon/wing_l": Vector3(95.0, 105.0, 15.0), "dragon/wing_r": Vector3(-95.0, 105.0, 15.0), "dragon/head": Vector3(0.0, 24.0, -10.0), "golem/back": Vector3(0.0, 70.0, 30.0)}

enum L { SLACK, TAUT, CUT }


class Line extends RefCounted:
	var key := ""
	var shown := ""
	var bone := 0
	var off := Vector3.ZERO
	var hand := 0
	var fing := 0
	var st := 0
	var th: RefCounted = null      # pg_threads.Th
	var part: Node3D = null        # bk_part.gd：绷着的时候能打的那一点
	var left := 0.0
	var dur := 1.0
	var hits := 0
	var need := 2
	var last_hit := -9.0
	var cut_t := 0.3               # 从傀儡那头数，斩点在线上的位置（0 = 骨头 1 = 手指）
	var cut_p := Vector3.ZERO
	var regrow := 1.0
	var limb: Array = []
	var dead := 0.0                # 断了之后那截肢体耷拉多少


var kind := "golem"
var cfg := {}
var level: Node = null
var mobile := false
var hands: Array = []              # 两只 pg_hand.gd
var lines: Array = []
var gpos := Vector3.ZERO           # 挂点（身体中心）要去哪
var om := 3.0
var vel := Vector3.ZERO
var yaw := 0.0
var yaw_goal := 0.0
var yaw_rate := 3.0
var tilt := Vector3.ZERO           # 招式另加的歪（欧拉）
var fps := FPS
var limp := 0.0                    # 整个垮掉 0~1
var limp_goal := 0.0
var live := 0.0
var live_goal := 0.0
var burn := 0.0
var mats: Array[ShaderMaterial] = []
var hull: ShaderMaterial
var jerk := 0.0
var size := 8.6
var out := false                   # 线全断了（等重新接）
var sky_hang := false              # 手还没来：线直通天上（登场）

var _m: Node3D
var _sk: Skeleton3D
var _anim: AnimationPlayer
var _meshes: Array = []
var _clips := {}
var _loop := ""
var _cur := ""
var _acc := 0.0
var _t := 0.0
var _trk := Callable()
var _trk_t := 0.0
var _trk_len := 1.0
var _trk_done := Callable()
var _sway := Vector3.ZERO
var _sway_v := Vector3.ZERO
var _base := {}                    # 骨号 → 动画写的原值
var _droop: Array = []             # [骨号, 欧拉]
var _skb := Basis.IDENTITY
var _dirty := true
var _jit := Vector3.ZERO


func _ready() -> void:
	cfg = KINDS[kind]
	top_level = true
	size = float(cfg["scale"])
	_m = Node3D.new()
	add_child(_m)
	var root := (load(str(cfg["glb"])) as PackedScene).instantiate() as Node3D
	_m.add_child(root)
	_meshes = root.find_children("*", "MeshInstance3D", true, false)
	_anim = root.find_children("*", "AnimationPlayer", true, false)[0]
	_sk = root.find_children("*", "Skeleton3D", true, false)[0]
	_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for n: String in _anim.get_animation_list():
		_clips[n.get_slice("_", n.get_slice_count("_") - 1)] = n
	hull = ShaderMaterial.new()
	hull.shader = SH_HULL
	hull.set_shader_parameter("doll", 0.0)
	hull.set_shader_parameter("px", 2.0)
	hull.set_shader_parameter("max_w", 0.12)
	var sun: Variant = level.get("sun") if level != null else null
	var made := {}
	for mi: MeshInstance3D in _meshes:
		for si in mi.mesh.get_surface_count():
			var m0 := mi.mesh.surface_get_material(si) as BaseMaterial3D
			var tex: Texture2D = m0.albedo_texture if m0 != null else null
			var id := tex.get_instance_id() if tex != null else 0
			if not made.has(id):
				var m := ShaderMaterial.new()
				m.shader = SH
				m.set_shader_parameter("tex", tex)
				m.set_shader_parameter("tint", cfg["tint"])
				m.set_shader_parameter("keep", float(cfg["keep"]))
				m.set_shader_parameter("cells", float(cfg["cells"]))
				m.set_shader_parameter("seed", float(made.size()) * 3.7)
				if sun is DirectionalLight3D:
					m.set_shader_parameter("sun_dir", (sun as DirectionalLight3D).global_basis.z)
				if not mobile:
					m.next_pass = hull
				made[id] = m
				mats.append(m)
			mi.set_surface_override_material(si, made[id])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mi.extra_cull_margin = 60.0
	loop("idle")
	_anim.advance(0.0)
	_sk.force_update_all_bone_transforms()
	var rel := _m.global_transform.affine_inverse() * _sk.global_transform
	_skb = rel.basis.orthonormalized()
	hull.set_shader_parameter("unit", size * rel.basis.get_scale().x)
	_place()
	for e: Array in cfg["lines"]:
		var l := Line.new()
		l.key = str(e[0])
		l.bone = _sk.find_bone(str(e[1]))
		l.hand = int(e[2])
		l.fing = int(e[3])
		l.shown = str(e[4])
		var off: Vector3 = ATT.get(kind + "/" + l.key, Vector3.ZERO)
		l.off = _sk.get_bone_global_rest(l.bone).basis.inverse() * off
		for bn: String in (cfg["limbs"] as Dictionary).get(l.key, []):
			l.limb.append(_sk.find_bone(bn))
		lines.append(l)
	for bn: String in cfg["droop"]:
		_droop.append([_sk.find_bone(bn), (cfg["droop"] as Dictionary)[bn]])


# ---------- 动作 ----------

func play(id: String, spd := 1.0, from := 0.0, blend := 0.0) -> void:
	var c := str(cfg["idle"]) if id == "idle" else id
	if not _clips.has(c):
		return
	_loop = ""
	_cur = c
	_anim.play(str(_clips[c]), blend, spd)
	if from > 0.0:
		_anim.seek(from, true)
	_dirty = true


func loop(id: String, spd := 1.0) -> void:
	play(id, spd, 0.0, 0.12)
	_loop = _cur


## 停在某个动画的某一刻
func hold(id: String, at: float) -> void:
	play(id, 0.0)
	_anim.seek(at, true)
	_dirty = true


## 沿着 fn(0~1) 走 dur 秒（招式自己管位置）；走完调 done
func track(fn: Callable, dur: float, done := Callable()) -> void:
	_trk = fn
	_trk_t = 0.0
	_trk_len = maxf(dur, 0.03)
	_trk_done = done


func untrack() -> void:
	_trk = Callable()
	_trk_done = Callable()
	gpos = global_position


func go(p: Vector3, o := 3.0) -> void:
	_trk = Callable()
	_trk_done = Callable()
	gpos = p
	om = o


func snap() -> void:
	global_position = gpos
	yaw = yaw_goal
	vel = Vector3.ZERO


## 线猛地一扯：往上提一下、哆嗦
func yank(k := 1.0, dir := Vector3.UP) -> void:
	jerk = maxf(jerk, k)
	vel += dir * 9.0 * k
	_sway_v += Vector3(randf_range(-1.0, 1.0), randf_range(-0.6, 0.6), randf_range(-1.0, 1.0)) * 1.6 * k


func fwd() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


## 身体中心贴着地时的高度
func low() -> float:
	return float(cfg["low"])


func bone_pt(i: int, off := Vector3.ZERO) -> Vector3:
	var g := _sk.get_bone_global_pose(i)
	return _sk.global_transform * (g.origin + g.basis * off)


func bone_at(nm: String, off := Vector3.ZERO) -> Vector3:
	return bone_pt(maxi(_sk.find_bone(nm), 0), off)


func line(key: String) -> Line:
	for l: Line in lines:
		if l.key == key:
			return l
	return lines[0]


func alive_lines() -> Array:
	return lines.filter(func(l: Line) -> bool: return l.st != L.CUT)


func taut_lines() -> Array:
	return lines.filter(func(l: Line) -> bool: return l.st == L.TAUT)


## 眼 / 龙嘴朝哪
func muzzle() -> Vector3:
	if kind == "dragon":
		return bone_at("Mouth_bone")
	return global_position + aim_dir() * 5.4


func aim_dir() -> Vector3:
	return (global_basis * Vector3.FORWARD).normalized()


# ---------- 每帧 ----------

func _place() -> void:
	var piv: Vector3 = cfg["piv"]
	_m.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * size), -piv * size)


func tick(dt: float, plr: Vector3) -> void:
	_t += dt
	var prev_v := vel
	if _trk.is_valid():
		_trk_t += dt
		var u := clampf(_trk_t / _trk_len, 0.0, 1.0)
		var p0 := global_position
		global_position = _trk.call(u)
		if dt > 1e-5:
			vel = (global_position - p0) / dt
		if u >= 1.0:
			var dn := _trk_done
			untrack()
			vel = vel.limit_length(24.0)
			if dn.is_valid():
				dn.call()
	else:
		var n := clampi(int(ceilf(dt / 0.02)), 1, 6)
		var h := dt / float(n)
		# 欠阻尼：到了还要荡两下
		var bobv := Vector3.UP * sin(_t * 1.7) * (0.5 if limp < 0.5 else 0.0)
		for _i in n:
			vel += ((gpos + bobv - global_position) * om * om - vel * 1.25 * om) * h
			global_position += vel * h
	if global_position.y < low() * (1.0 - 0.35 * limp):
		global_position.y = low() * (1.0 - 0.35 * limp)
		vel.y = maxf(vel.y, 0.0)
	var acc := (vel - prev_v) / maxf(dt, 0.001)
	var la := Basis(Vector3.UP, -yaw) * acc.limit_length(120.0)
	# 摆：加速度把身子往后甩，弹簧拉回来
	_sway_v += (Vector3(-la.z, 0.0, la.x) * 0.020 - _sway * 26.0 - _sway_v * 2.6) * minf(dt, 0.04)
	_sway = (_sway + _sway_v * minf(dt, 0.04)).limit_length(0.55)
	jerk = maxf(jerk - dt * 2.4, 0.0)
	yaw = rotate_toward(yaw, yaw_goal, yaw_rate * dt)
	live = move_toward(live, live_goal, dt * (9.0 if live_goal > live else 3.0))
	limp = move_toward(limp, limp_goal, dt * (3.4 if limp_goal > limp else 1.6))
	# 动画：一格一格
	_acc += dt
	var step := 1.0 / fps
	var moved := _dirty
	if _acc >= step:
		_anim.advance(_acc)
		_acc = 0.0
		moved = true
		_jit = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * (0.012 + 0.07 * jerk)
		if _loop != "" and not _anim.is_playing():
			_anim.play(str(_clips[_loop]), 0.0, 1.0)
	_dirty = false
	basis = Basis(Vector3.UP, yaw) * Basis.from_euler(_sway + tilt + _jit + Vector3(0.10 * limp, 0.0, 0.16 * limp))
	_bones(moved, dt)
	_tick_lines(dt, plr)
	for m: ShaderMaterial in mats:
		m.set_shader_parameter("live", live)
		m.set_shader_parameter("dead", limp)
		m.set_shader_parameter("t", _t)
		m.set_shader_parameter("burn", burn)
	if hull != null:
		hull.set_shader_parameter("burn", burn)


func _bones(moved: bool, dt: float) -> void:
	var todo := {}
	var slack := clampf(1.0 - live, 0.0, 1.0)
	for e: Array in _droop:
		todo[int(e[0])] = (e[1] as Vector3) * (0.55 * slack + 0.9 * limp) - Vector3(0.35, 0.0, 0.0) * live * (1.0 - limp)
	for l: Line in lines:
		l.dead = move_toward(l.dead, 1.0 if l.st == L.CUT else 0.0, dt * (5.0 if l.st == L.CUT else 1.5))
		if l.dead > 0.001 or _base.has(-1):
			for i in l.limb.size():
				var b: int = l.limb[i]
				var sw := sin(_t * 3.1 + float(i) + float(b)) * 0.10
				var d := Vector3(0.45 + sw, 0.0, 0.22 * (1.0 if i % 2 == 0 else -1.0) + sw) * l.dead
				todo[b] = (todo.get(b, Vector3.ZERO) as Vector3) + d
	for b: int in todo:
		if moved or not _base.has(b):
			_base[b] = _sk.get_bone_pose_rotation(b)
	for b: int in todo:
		var e: Vector3 = todo[b]
		var base: Quaternion = _base[b]
		if e.length_squared() < 1e-6:
			_sk.set_bone_pose_rotation(b, base)
			continue
		var pa := _sk.get_bone_parent(b)
		var pb := (_skb * _sk.get_bone_global_pose(pa).basis).orthonormalized() if pa >= 0 else _skb
		var r := pb.inverse() * Basis.from_euler(Vector3(-e.x, e.y, e.z)) * pb      # 模型朝 -Z：低头 = 绕 X 负转
		_sk.set_bone_pose_rotation(b, r.get_rotation_quaternion() * base)


func finger_pt(l: Line) -> Vector3:
	if sky_hang or hands.size() < 2:
		return Vector3(global_position.x, 320.0, global_position.z) + Vector3(float(l.fing) * 3.0 - 4.0, 0.0, float(l.hand) * 5.0 - 2.0)
	return (hands[l.hand] as Node3D).call("tip", l.fing)


func _tick_lines(dt: float, plr: Vector3) -> void:
	var any := false
	for l: Line in lines:
		if l.th == null:
			continue
		var a := finger_pt(l)
		var b := bone_pt(l.bone, l.off)
		l.th.set("a", a)
		l.th.set("b", b)
		if l.st == L.TAUT:
			any = true
			l.left -= dt
			l.th.set("taut", move_toward(float(l.th.get("taut")), 1.0, dt * 14.0))
			l.th.set("heat", 1.0)
			l.th.set("sag", 0.0)
			l.th.set("wob", 0.0)
			# 斩点：线上离主角最近的一点（离傀儡那头近的六成里）—— 人在哪边打都够得着
			var ab := a - b
			var want := clampf((plr - b).dot(ab) / maxf(ab.length_squared(), 1.0), 0.10, 0.62)
			l.cut_t = lerpf(l.cut_t, want, 1.0 - exp(-12.0 * dt))
			l.cut_p = b.lerp(a, l.cut_t)
			if l.left <= 0.0:
				relax(l)
		else:
			l.regrow = minf(l.regrow + dt * 0.9, 1.0)
			l.th.set("taut", move_toward(float(l.th.get("taut")), 0.0, dt * 4.0))
			l.th.set("heat", move_toward(float(l.th.get("heat")), 0.0, dt * 2.5))
			l.th.set("sag", lerpf(float(l.th.get("sag")), 2.6, 1.0 - exp(-3.0 * dt)))
			l.th.set("wob", lerpf(float(l.th.get("wob")), 0.5, 1.0 - exp(-3.0 * dt)))
			l.th.set("grow", l.regrow)
			l.th.set("heat", maxf(float(l.th.get("heat")), 1.0 - l.regrow))
			l.cut_p = b
		if l.part != null and is_instance_valid(l.part):
			l.part.global_position = l.cut_p
	live_goal = 1.0 if any else 0.0


# ---------- 线 ----------

## 接上（从指尖一根根长下来）；delay 每根错开
func string_up(threads: Node, instant := false) -> void:
	var i := 0
	for l: Line in lines:
		if l.th == null:
			l.th = threads.call("make", finger_pt(l), bone_pt(l.bone, l.off), 0.085)
		l.st = L.SLACK
		l.hits = 0
		l.regrow = 1.0 if instant else -0.22 * float(i)
		l.th.set("grow", 1.0 if instant else 0.0)
		l.th.set("taut", 0.0)
		i += 1
	limp_goal = 0.0
	out = false


func tense(l: Line, sec: float) -> bool:
	if l.st == L.CUT or l.th == null:
		return false
	l.st = L.TAUT
	l.left = sec
	l.dur = sec
	l.hits = 0
	l.regrow = 1.0
	l.cut_t = 0.35
	yank(0.5)
	return true


func relax(l: Line) -> void:
	if l.st == L.TAUT:
		l.st = L.SLACK
		l.hits = 0
	if l.part != null and is_instance_valid(l.part):
		l.part.call("set_foe", false)


func relax_all() -> void:
	for l: Line in lines:
		relax(l)


## 断！返回断口的位置
func sever(l: Line, threads: Node) -> Vector3:
	var p := l.cut_p
	if l.th != null:
		threads.call("cut", l.th, 1.0 - l.cut_t)
		l.th = null
	l.st = L.CUT
	if l.part != null and is_instance_valid(l.part):
		l.part.call("set_foe", false)
	_sway_v += Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * 3.0
	jerk = 1.0
	return p


func drop_threads(threads: Node) -> void:
	for l: Line in lines:
		if l.th != null:
			threads.call("fade", l.th, 0.5)
			l.th = null
		if l.part != null and is_instance_valid(l.part):
			l.part.call("set_foe", false)
