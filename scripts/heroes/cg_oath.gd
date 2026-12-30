extends Node3D
## 苍鸿（剑）觉醒 R「一剑开天门」的画面 —— 2026-12-28 换成 fx/crimson_oath（绯誓），原来的 cg_gate.gd 整套下线。
## 特效本体照原样搬（fx/crimson_oath/CrimsonOath.tscn，三段：点燃 → 甩下去 → 落点炸开），这里只做三件事：
##   1. 把招式时钟换算成特效时钟（fx_t）：判定时刻 T_HIT / T_BURST 和服务端 canghong_hits.ts 的 GATE 是一对，一个都没动，
##      特效按比例放快，剑落地和火柱冲天正好踩在判定上；
##   2. 摆位置和大小：火柱立在判定的那一大圈正中（AOE_AT / AOE_R），人站得高时剑也不脱手；
##   3. 声音、手机减量、被打断时收掉、首放预热。
## 判定、镜头、顿帧在 kit_canghong3.gd 和 cg_cine3.gd。别人机器上建同一个、自己走钟。故意不写 class_name。

const OATH := preload("res://fx/crimson_oath/CrimsonOath.tscn")
const Spray := preload("res://fx/crimson_oath/spray.gd")
const Sfx := preload("res://scripts/sfx.gd")
const DIM := preload("res://shaders/cg_gate_dim.gdshader")      # 套在镜头上的那层暗色：晴天的亮天空会把剑光冲淡

# 招式时钟（秒）。前面几拍对着特效里剑身三次收紧，镜头和震动照这几个时刻走
const T_S1 := 0.2             # 剑亮起来
const T_IGN := 0.72           # 第一次收紧、点燃
const T_JET := 1.36           # 第二次收紧，火焰展开一大片
const T_JET2 := 2.16          # 第三次收紧，最大的一片
const T_FORMED := 2.8         # 火焰收回剑身
const T_BEAT := 3.0           # 举住
const T_CHOP := 3.22          # 甩下去
const T_HIT := 3.54           # 劈到底（和服务端一致）
const T_BURST := T_HIT + 0.76 # 落点的火柱冲上天（和服务端一致）
const T_AGAIN := T_BURST + 1.29 / 1.2     # 火柱里再炸一次
const AFTER_N := 6
const AFTER_GAP := 0.07
const REACH := 42.0           # 劈到身前多远（判定用）
const AOE_AT := 22.0          # 那一大圈的圆心离人多远
const AOE_R := 15.0

# 特效自己的时刻：剑触地 4.23，火柱 5.02
const FX_HIT := 4.23
const FX_BURST := 5.02
const FX_TAIL := 1.2          # 火柱起来以后放快多少
const SCALE := 1.4            # 原件火柱高 21 米，放到 30 米，和判定那一大圈相称
const FADE := 0.22            # 被打断以后多久收干净
# 四下压暗：只有放招的人自己看得到。压到这么实，场景还看得见
const DIM_TOP := 0.8
const DIM_LOW := 0.66
const DARK_TOP := Color(0.03, 0.012, 0.05)
const DARK_LOW := Color(0.2, 0.012, 0.05)

var c := Vector3.ZERO         # 放招那一刻人的中心
var fwd := Vector3.FORWARD
var ground := 0.0
var local := false            # 自己放的才点灯
var t := 0.0
var _sync := -1               # 哪一帧技能脚本给过招式时钟（那一帧自己不走）
var _ab_t := -1.0
var _cue := 0
var _fx: Node3D
var _dim: MeshInstance3D
var _dmat: ShaderMaterial


static func make(at: Vector3, dir: Vector3, floor_y: float, mine := false) -> Node3D:
	var n: Node3D = (load("res://scripts/heroes/cg_oath.gd") as GDScript).new()
	n.set("c", at)
	var f := Vector3(dir.x, 0.0, dir.z)
	n.set("fwd", f.normalized() if f.length_squared() > 1e-6 else Vector3.FORWARD)
	n.set("ground", floor_y)
	n.set("local", mine)
	return n


## 剑尖落在身前多远（判定用，和服务端 gateReach 同一个式子）
static func far_of(at: Vector3, floor_y: float) -> float:
	var hy := maxf(at.y + 0.9, floor_y + 1.2)
	var th := acos(clampf((floor_y - 0.6 - hy) / REACH, -1.0, 1.0))
	return REACH * sin(th) + 1.6


## 招式时钟 → 特效时钟
static func fx_t(v: float) -> float:
	if v <= T_HIT:
		return v * FX_HIT / T_HIT
	if v <= T_BURST:
		return lerpf(FX_HIT, FX_BURST, (v - T_HIT) / (T_BURST - T_HIT))
	return FX_BURST + (v - T_BURST) * FX_TAIL


func _ready() -> void:
	top_level = true
	_fx = OATH.instantiate()
	_fx.set("autoplay", false)
	_fx.set("impact_frames", false)      # 不要黑白闪
	_fx.set("detail", 0.4 if Vfx.lite else (1.0 if local else 0.6))
	_fx.set("light_strength", 1.0 if local and Vfx.lights else 0.0)
	_fx.set("hilt_height", maxf(c.y + 0.9 - ground, 1.2) / SCALE)
	_fx.set("reach", minf(AOE_AT, far_of(c, ground) * 0.55) / SCALE)
	global_transform = Transform3D(Basis.looking_at(fwd, Vector3.UP).scaled(Vector3.ONE * SCALE), Vector3(c.x, ground, c.z))
	add_child(_fx)
	if local:
		_dmat = ShaderMaterial.new()
		_dmat.shader = DIM
		_dmat.render_priority = -30
		_dmat.set_shader_parameter("col_top", DARK_TOP)
		_dmat.set_shader_parameter("col_low", DARK_LOW)
		_dmat.set_shader_parameter("a_top", DIM_TOP)
		_dmat.set_shader_parameter("a_low", DIM_LOW)
		_dmat.set_shader_parameter("glow_dir", fwd)
		_dmat.set_shader_parameter("lit_r", 0.24)
		_dim = _dim_node(_dmat)
		add_child(_dim)
	_draw_at()


## 技能脚本每帧给招式时钟
func set_t(v: float) -> void:
	t = maxf(t, v)
	_sync = Engine.get_process_frames()


## 提前收掉（放招的人被打断 / 死了）
func abort() -> void:
	if _ab_t < 0.0:
		_ab_t = 0.0


func _process(dt: float) -> void:
	if Engine.get_process_frames() - _sync > 1:
		t += dt
	if _ab_t >= 0.0:
		_ab_t += dt
		if _ab_t >= FADE:
			queue_free()
			return
		_fx.set("energy", 1.0 - _ab_t / FADE)
	elif fx_t(t) >= float(_fx.get("duration")):
		queue_free()
		return
	_draw_at()
	if _ab_t < 0.0:
		_sound()


func _draw_at() -> void:
	_fx.call("sample_at", fx_t(t))
	if _dim == null:
		return
	var k := smoothstep(0.1, 0.5, t) * (1.0 - smoothstep(T_BURST + 0.9, T_BURST + 1.8, t))
	if _ab_t >= 0.0:
		k *= maxf(1.0 - _ab_t / FADE, 0.0)
	var cam := get_viewport().get_camera_3d()
	_dim.visible = k > 0.002 and cam != null
	if not _dim.visible:
		return
	var eye := cam.global_position
	_dim.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 60.0), eye)
	_dmat.set_shader_parameter("k", k)
	# 人身上少压一些，剑光照着
	var size := get_viewport().get_visible_rect().size
	var seen := not cam.is_position_behind(c)
	_dmat.set_shader_parameter("lit_k", 0.75 if seen else 0.0)
	if seen:
		_dmat.set_shader_parameter("lit_uv", cam.unproject_position(c) / size)
		_dmat.set_shader_parameter("aspect", size.x / maxf(size.y, 1.0))


static func _dim_node(m: ShaderMaterial) -> MeshInstance3D:
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 20
	ball.rings = 10
	var n := MeshInstance3D.new()
	n.mesh = ball
	n.material_override = m
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.extra_cull_margin = 4000.0
	return n


func _sound() -> void:
	var at: float = [T_S1, T_IGN, T_JET, T_JET2, T_BEAT, T_CHOP, T_HIT, T_BURST, T_AGAIN, INF][_cue]
	if t < at:
		return
	var ctr := Vector3(c.x, ground, c.z) + fwd * minf(AOE_AT, far_of(c, ground) * 0.55)
	match _cue:
		0:
			Sfx.play("sword_gate_gather", 2.0)
			Sfx.play("blade_draw", -3.0, 0.7)
		1:
			Sfx.play("thunder", -3.0, 1.25)
			Sfx.play("blade_draw", 1.0, 0.6)
		2:
			Sfx.play("thunder", 1.0, 1.0)
			Sfx.play("cut_burst", -1.0, 0.75)
		3:
			Sfx.play("thunder", 3.0, 0.85)
			Sfx.play("slam", 0.0, 0.8)
		4:
			Sfx.play("blade_draw", 1.0, 0.75)
		5:
			Sfx.play("swing_heavy", 3.0, 0.5)
		6:
			Sfx.play("sword_gate_cut", 4.0)
			Vfx.space_ring(ctr + Vector3.UP * 3.0, 20.0, Color(1.0, 0.07, 0.24), 0.7, 0.14)
		7:
			Sfx.play("slam", 1.0, 0.7)
			Sfx.play("thunder", -3.0, 0.85)
			Vfx.space_ring(ctr + Vector3.UP * 4.0, 34.0, Color(1.0, 0.07, 0.24), 0.9, 0.2)
		8:
			Sfx.play("slam", -3.0, 0.85)
			Sfx.play("cut_burst", -3.0, 0.8)
	_cue += 1


# ---------- 首放预热 ----------

const FLAT := ["bands", "blade", "bloom", "breakers", "combustion", "eclipse", "fissure", "flare", "halo", "haze",
		"pillar", "pressure", "ripple", "seals", "sweep", "wings", "brush"]
const MANY := ["crown", "jets", "spark", "stone", "torrent", "updraft"]


static func warm_nodes() -> Array:
	return warm_group(-1)


## 每张着色器各摆一张小面片。分三批，黑场里一次全建，解锁后空闲帧一批一批来
static func warm_group(group: int) -> Array:
	var out: Array = []
	var quad := QuadMesh.new()
	var all: Array = FLAT + MANY
	var step := ceili(float(all.size()) / 3.0)
	var first := 0 if group < 0 else mini(group * step, all.size())
	var end := all.size() if group < 0 else mini(first + step, all.size())
	for i in range(first, end):
		var m := ShaderMaterial.new()
		m.shader = load("res://fx/crimson_oath/shaders/%s.gdshader" % all[i])
		var node: GeometryInstance3D
		if i < FLAT.size():
			var mi := MeshInstance3D.new()
			mi.mesh = quad
			node = mi
		else:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = Spray._rock() if all[i] == "stone" else quad
			mm.instance_count = 1
			mm.set_instance_transform(0, Transform3D.IDENTITY)
			mm.set_instance_custom_data(0, Color(0.5, 0.5, 0.5, 0.5))
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			node = mmi
		node.material_override = m
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.append(node)
	if first == 0:
		var dm := ShaderMaterial.new()
		dm.shader = DIM
		dm.set_shader_parameter("k", 0.0)
		out.append(_dim_node(dm))
	return out
