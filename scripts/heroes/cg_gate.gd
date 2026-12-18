extends Node3D
## 苍鸿（剑）觉醒终结「一剑开天门」的画面 —— 第四版（2026-12-14 晚，_tasks/sword_skills/DESIGN.md）。
## 负责人看完第三版又给了第三段参考视频，原话：
## 「大招的这个特效表现，美术风格还是很丑，你重构一下，不要复用现有的美术表现，让整个风格看起来更高级，没有这种一块一块的表现，
##   看起来整体不协调，根据你自己的想法，重新调整一下，想办法 1：1 还原视频中的这个表现，不要被项目中已有的特效限制你的发挥」。
## 所以这一版的画面全部重画，一样现成的特效图形都不用了（平涂的火刃 / 墨笔、齿轮环、斩线、空间裂纹、碎块都去掉；只留不带图形的空间波动和灯光）：
##   shaders/cg_gate_silk.gdshader    丝绸一样的光流：落点那一大蓬、喷上天的那根柱子、顺着那一线冲出去的光带、蓄力时绕着人飘的墨气
##   shaders/cg_gate_blade.gdshader   光凝成的巨剑（和上面同一种画法）
##   shaders/cg_gate_glow.gdshader    一团柔光 / 一线光 / 十字星
##   shaders/cg_gate_arc.gdshader     一道弧光 / 一圈光环（第五版加）
##   shaders/cg_gate_ground.gdshader  地上的赤光、血管一样的裂纹、顺着地面的一线白光、落点的细环
##   shaders/cg_gate_dim.gdshader     套在镜头上的那层色（蓄的时候是透着场景的紫，砸下去以后是一片赤）
##   火星：CPUParticles3D + 一张径向渐变的小圆点（两档渲染器都能用）
## 第五版（当夜）：负责人看完第四版说「这次对味了」，又给了两段参考视频，原话：
## 「处于蓄力状态的时候，才播放截图中的这种喷射效果，前半段蓄力你参考视频一的表现，有一种阶段性的蓄力感，特效从剑中喷射，镜头也有震动，
##   整体手感要强，然后有个二段喷射的表现，最后大招的破坏，你参考视频二结尾的表现，要有甩下去的感觉，然后劈开一切，
##   结尾的特效表现一定要帅，有力量感，1：1 还原视频的效果」。
## 所以第四版砸下去才绽的那一大蓬光挪到了蓄力里（从剑上喷出来），节奏改成：
##   T_S1     蓄力第一段：剑上一颗十字星一闪，人身上一圈火焰一样的光炸开
##   T_S2     第二段：几道品红的月牙绕着那颗星旋开，星更大，墨气从脚下往上飘
##   T_IGN    第三段：点燃 —— 水墨帧一闪，横着一道长光，剑上蹿起两道焰，一线白光通到天上
##   T_JET    一段喷射：一大蓬光从剑上绽开，开到头收成细细的两道
##   T_JET2   二段喷射：又一下水墨帧，更大更野的一蓬（外面带蓝紫的丝），碎石被掀上天；四十二米的巨剑在这一蓬里凝出来
##   T_FORMED 那一蓬收拢到剑身上：整柄凝成，四下一静，剑尖一点星
##   T_BEAT   整柄烧成白热，往后一引  →  T_CHOP ~ T_HIT 甩下去（先慢后快，整柄越甩越宽，扫出一面扇形的光）
##   T_HIT    劈开：光带顺着那一线冲出去，那一线从近到远接连掀起来，地上劈开一道赤亮的口子；落点一圈带芒的冲击环和十字星，火花碎石迎面炸开
##   第六版结尾：T_BEAT 长光波冲上天、举住 → T_CHOP 甩下去 → T_HIT 劈到底 → T_GATHER 一静、光往落点收 → T_BURST 地爆天星（火柱 + 光环）→ 天放回来
## 每一段的震动 / 水墨帧 / 屏幕波动在镜头脚本（cg_cine3.gd）里按同一组时刻给。
## 这里只画：判定、镜头、顿帧、屏幕层效果在技能脚本（kit_canghong3.gd）和镜头脚本（cg_cine3.gd）里按同一组时刻做。
## 别人机器上建同一个（local = false：不给别人的世界蒙色）、自己走钟。故意不写 class_name。

const SILK_SH := preload("res://shaders/cg_gate_silk.gdshader")
const BLADE_SH := preload("res://shaders/cg_gate_blade.gdshader")
const GLOW_SH := preload("res://shaders/cg_gate_glow.gdshader")
const ARC_SH := preload("res://shaders/cg_gate_arc.gdshader")
const GROUND_SH := preload("res://shaders/cg_gate_ground.gdshader")
const DIM_SH := preload("res://shaders/cg_gate_dim.gdshader")
const FAN_SH := preload("res://shaders/cg_gate_fan.gdshader")
const WAVE_SH := preload("res://shaders/cg_gate_wave.gdshader")
const LONG_SH := preload("res://shaders/cg_gate_long.gdshader")        # 第十二版：甩下去的通天长剑光
const PILLAR_SH := preload("res://shaders/cg_gate_pillar.gdshader")    # 　　　　　地爆天星的分层光柱
const HALO_SH := preload("res://shaders/cg_gate_halo.gdshader")        # 　　　　　套在光柱外面的光圈
const STAR_SH := preload("res://shaders/cg_gate_star.gdshader")        # 　　　　　四周的星星、光珠、短划
const Plume := preload("res://scripts/nova_fx/nv_plume.gd")
const Ruin := preload("res://scripts/heroes/cg_ruin.gd")      # 第七版：地被劈开 / 炸翻的样子
const HeroFx := preload("res://scripts/hero_fx.gd")
const Sfx := preload("res://scripts/sfx.gd")

const T_FORM := 0.1           # 起手：蒙色
const T_S1 := 0.2             # 蓄力第一段：剑上一颗星一闪、一圈光炸开
const T_S2 := 0.58            # 第二段：几道月牙绕着旋、星更大
const T_IGN := 0.98           # 第三段：点燃 —— 水墨帧一闪、剑上蹿起两道焰、一线白光通天
const T_JET := 1.36           # 一段喷射：一大蓬光从剑上绽开
const T_JET2 := 2.16          # 二段喷射：水墨帧一闪，更大的一蓬；巨剑在这一蓬里凝出来
const T_FORMED := 2.8         # 那一蓬收拢成剑：整柄凝成，四下一静
# 第六版（2026-12-14 夜，负责人：「结尾的时候是一个很长的光波劈下去，有个张弛的感觉，然后地爆天星，一个很猛的光波喷射出来，现在结尾的光波软绵绵的」）：
# 张（T_BEAT：剑上的光一下子冲上天，成一道很长很细的光波，绷着举住）→ 弛（T_CHOP：甩下去，越甩越宽）→ T_HIT 拍到地上、劈开一道口子
# → 静（T_GATHER：光往落点收）→ T_BURST 地爆天星
const T_BEAT := 3.0           # 烧白、往后一引；那道长光波冲上天
const T_CHOP := 3.22          # 甩下去（第十二版提前一点：长剑光倒下来的那几帧要看得清）
const T_HIT := 3.54           # = 英雄表 cg_tm 的 hit
const T_GATHER := T_HIT + 0.36  # 劈完一静：光往落点收
const T_BURST := T_HIT + 0.76   # 地爆天星：落点的火柱冲上天
const PILLAR_HOLD := 1.15     # 火柱立多久
const T_CLEAR := T_BURST + 1.15 # 蒙着的那层色开始退
const T_END := T_BURST + 2.3
# 第十二版（2026-12-15，负责人：「觉醒大招最后落下的剑，不够长，按照图一来还原」）：四十二米的巨剑在 T_BEAT 那一下化成一道两百多米的剑光，
# 从手里一个点往外越来越宽、梢上永远在画面外面
const LONG_LEN := 240.0       # 剑光多长（只是画面：判定还是 REACH 那一线）
const LONG_W := 190.0         # 画它的那张面片多宽
const FAN_R := 130.0          # 扫出来的扇形光多大
const LEN := 42.0             # 巨剑多长
const WID := 18.0             # 画巨剑的那张面片多宽
const REACH := 42.0           # 劈到身前多远（人在高处放的时候剑尖落得近一点，见 _far）
const AOE_AT := 22.0          # 大范围那一圈的圆心在身前多远
const AOE_R := 15.0           # 那一圈多大
const LINE_W := 9.0           # 那一线两边各多宽
const AFTER_N := 6            # 之后接连蹿几束细光
const AFTER_GAP := 0.07
const TH0 := -0.08            # 凝成时剑身的角度（从正上方往前量，弧度；负 = 往后仰）
const TH_BACK := -0.36        # 引到头

const WHITE := Color(1.0, 1.0, 1.0)
const PINK := Color(1.0, 0.62, 0.76)
const RED := Color(1.0, 0.05, 0.15)
const MAG := Color(1.0, 0.2, 0.9)
# 套在镜头上的那层色：蓄（近黑的暗紫）→ 喷着的时候地平线透红 → 砸下去的那一下（赤）
const DARK_TOP := Color(0.035, 0.012, 0.12)
const DARK_LOW := Color(0.1, 0.02, 0.19)
const JET_TOP := Color(0.1, 0.0, 0.1)
const JET_LOW := Color(0.3, 0.02, 0.14)
const RED_TOP := Color(0.66, 0.0, 0.09)
const RED_LOW := Color(0.98, 0.07, 0.22)

var c := Vector3.ZERO        # 放招的人在哪
var fwd := Vector3.FORWARD   # 朝哪劈（水平）
var ground := 0.0            # 劈到的地面多高
var local := false           # true = 这是我自己放的：给世界蒙色
var floor_fn := Callable()   # 技能脚本给：func(p: Vector3) -> 这一点的地面多高（翻起来的石板贴地用；没有就全按 ground）
var t := 0.0

var _side := Vector3.RIGHT
var _sync := -1              # 哪一帧技能脚本给过时钟（那一帧自己不走）
var _th1 := 1.6              # 劈到底的角度（按人离地多高算：剑尖正好扎进地里）
var _far := REACH            # 剑尖落在身前多远
var _h0 := Vector3.ZERO      # 剑首：凝成时
var _h1 := Vector3.ZERO      # 剑首：劈到底
var _blade: MeshInstance3D
var _bmat: ShaderMaterial
var _long: MeshInstance3D    # 劈下去的那道通天长剑光（T_BEAT 起接替巨剑）
var _lmat: ShaderMaterial
var _smat: ShaderMaterial    # 光柱四周的星星
var _fan: MeshInstance3D
var _fmat: ShaderMaterial
var _dim: MeshInstance3D
var _dmat: ShaderMaterial
var _tele: MeshInstance3D    # 地上：蓄力时的一线光 + 落点的细环 + 喷出去那一下荡开的一圈
var _tmat: ShaderMaterial
var _tele_r := 1.0
var _gnd: MeshInstance3D     # 地上：落点的赤光和裂纹
var _gmat: ShaderMaterial
var _silks: Array = []
var _glows: Array = []
var _parts: Array = []       # 火星：[节点, 到哪一刻停止往外放]
var _did := {}
var _rift_a := 0.0           # 地上那道口子：从哪劈到哪（地面面片上的位置）
var _rift_b := 0.0
var _after := 0
var _ab_t := -1.0            # 被打断的时刻（< 0 = 没有）
var _ruin: Node3D            # 被劈开 / 炸翻的地（cg_ruin.gd；挂在特效根下，自己收尾）
var _dusk := 0.0             # 天现在被压暗了几成

static var _q: QuadMesh = null
static var _gq: ArrayMesh = null
static var _eq: QuadMesh = null
static var _rk: SphereMesh = null


static func make(at: Vector3, dir: Vector3, floor_y: float, mine := false) -> Node3D:
	var n: Node3D = (load("res://scripts/heroes/cg_gate.gd") as GDScript).new()
	n.set("c", at)
	var f := Vector3(dir.x, 0.0, dir.z)
	n.set("fwd", f.normalized() if f.length_squared() > 1e-6 else Vector3.FORWARD)
	n.set("ground", floor_y)
	n.set("local", mine)
	return n


## 剑尖落在身前多远（技能脚本判定用；和 _ready 里算的是同一个数）
static func far_of(at: Vector3, floor_y: float) -> float:
	var hy := maxf(at.y + 0.9, floor_y + 1.2)
	var th := acos(clampf((floor_y - 0.6 - hy) / LEN, -1.0, 1.0))
	return LEN * sin(th) + 1.6


static func _quad() -> QuadMesh:
	if _q == null:
		_q = QuadMesh.new()
		_q.size = Vector2.ONE
	return _q


## 地上那张面片：平铺，UV × 2 − 1 就是面片上的位置（x、z 各 −1 ~ 1）
static func _ground_quad() -> ArrayMesh:
	if _gq == null:
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)])
		arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
		arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
		_gq = ArrayMesh.new()
		_gq.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return _gq


## 火星用的小圆点（径向渐变，叠亮）
static func _ember_quad() -> QuadMesh:
	if _eq == null:
		var g := Gradient.new()
		g.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
		g.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
		g.add_point(0.3, Color(1.0, 1.0, 1.0, 0.5))
		var tex := GradientTexture2D.new()
		tex.gradient = g
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		tex.width = 32
		tex.height = 32
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
		m.vertex_color_use_as_albedo = true
		m.albedo_texture = tex
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.disable_receive_shadows = true
		_eq = QuadMesh.new()
		_eq.size = Vector2(0.5, 0.5)
		_eq.material = m
	return _eq


## 碎石：几个面的小石块，暗色、不受光（只当剪影）
static func _rock_mesh() -> SphereMesh:
	if _rk == null:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.vertex_color_use_as_albedo = true
		m.albedo_color = Color(0.075, 0.02, 0.09)
		m.disable_receive_shadows = true
		_rk = SphereMesh.new()
		_rk.radius = 0.5
		_rk.height = 0.72
		_rk.radial_segments = 5
		_rk.rings = 2
		_rk.material = m
	return _rk


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_side = fwd.cross(Vector3.UP).normalized()
	_h0 = c + Vector3.UP * 2.3 + fwd * 0.3
	_h1 = Vector3(c.x, maxf(c.y + 0.9, ground + 1.2), c.z) + fwd * 1.6
	_th1 = acos(clampf((ground - 0.6 - _h1.y) / LEN, -1.0, 1.0))
	_far = LEN * sin(_th1) + 1.6
	if local:
		_build_dim()
	_build_fan()
	_build_blade()


## 技能脚本每帧给招式时钟
func set_t(v: float) -> void:
	t = maxf(t, v)
	_sync = Engine.get_process_frames()


## 巨剑这一刻的剑首和剑尖方向
func blade_xf(at: float) -> Array:
	var th := TH0
	var h := _h0 + Vector3.UP * 0.12 * sin(at * 9.0)
	if at >= T_CHOP:
		var e := clampf((at - T_CHOP) / (T_HIT - T_CHOP), 0.0, 1.0)
		# 甩下去：先慢后快，越到底越猛（负责人：「要有甩下去的感觉」）
		th = lerpf(TH_BACK, _th1, pow(e, 2.3))
		h = (_h0 + Vector3.UP * 0.7 - fwd * 0.5).lerp(_h1, pow(e, 1.8))
		if at > T_HIT:
			# 砸到底：往里再啃一点、弹回来
			var b := clampf((at - T_HIT) / 0.2, 0.0, 1.0)
			th = _th1 + 0.03 * sin(b * PI) * (1.0 - b)
	elif at >= T_BEAT:
		var e2 := clampf((at - T_BEAT) / (T_CHOP - T_BEAT), 0.0, 1.0)
		var k := 1.0 - (1.0 - e2) * (1.0 - e2)
		th = lerpf(TH0, TH_BACK, k)
		h = _h0 + (Vector3.UP * 0.7 - fwd * 0.5) * k
	return [h, (Vector3.UP * cos(th) + fwd * sin(th)).normalized()]


func _build_dim() -> void:
	_dmat = ShaderMaterial.new()
	_dmat.shader = DIM_SH
	_dmat.render_priority = -30       # 最先画：之后的巨剑 / 光流都不受它影响
	_dmat.set_shader_parameter("k", 0.0)
	_dmat.set_shader_parameter("lit_k", 0.0)
	_dmat.set_shader_parameter("glow_dir", fwd)
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 20
	sm.rings = 10
	_dim = MeshInstance3D.new()
	_dim.mesh = sm
	_dim.material_override = _dmat
	_dim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dim.extra_cull_margin = 4000.0
	_dim.visible = false
	add_child(_dim)


func _build_blade() -> void:
	_bmat = ShaderMaterial.new()
	_bmat.shader = BLADE_SH
	_bmat.render_priority = -2
	_bmat.set_shader_parameter("seed", randf())
	_bmat.set_shader_parameter("form", 0.0)
	_bmat.set_shader_parameter("heat", 0.0)
	_bmat.set_shader_parameter("fade", 0.0)
	_bmat.set_shader_parameter("jet", 0.0)
	_blade = MeshInstance3D.new()
	_blade.mesh = _quad()
	_blade.material_override = _bmat
	_blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_blade.extra_cull_margin = LEN
	_blade.visible = false
	add_child(_blade)
	_lmat = ShaderMaterial.new()
	_lmat.shader = LONG_SH
	_lmat.render_priority = -1
	_lmat.set_shader_parameter("seed", randf())
	_lmat.set_shader_parameter("len", LONG_LEN)
	_lmat.set_shader_parameter("rise", 0.0)
	_long = MeshInstance3D.new()
	_long.mesh = _quad()
	_long.material_override = _lmat
	_long.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_long.extra_cull_margin = LONG_LEN
	_long.visible = false
	add_child(_long)


## 劈落时剑身扫出来的扇形光（shaders/cg_gate_fan.gdshader）：挥剑那个平面里的一段圆环，原点跟着剑首走
func _build_fan() -> void:
	_fmat = ShaderMaterial.new()
	_fmat.shader = FAN_SH
	_fmat.render_priority = -3
	_fmat.set_shader_parameter("head", 0.0)
	_fmat.set_shader_parameter("fade", 0.0)
	_fmat.set_shader_parameter("span", 0.8)
	_fmat.set_shader_parameter("col_core", WHITE)
	_fmat.set_shader_parameter("col_body", Color(1.0, 0.45, 0.62))
	_fmat.set_shader_parameter("col_deep", Color(0.85, 0.02, 0.14))
	var seg := 56
	var vs := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in seg + 1:
		var f := float(i) / float(seg)
		var th := lerpf(TH_BACK, _th1, f)
		var d := Vector3(sin(th), cos(th), 0.0)
		vs.append(d * 4.0)
		uv.append(Vector2(f, 0.0))
		vs.append(d * FAN_R)
		uv.append(Vector2(f, 1.0))
	for i in seg:
		var a := i * 2
		idx.append_array(PackedInt32Array([a, a + 1, a + 2, a + 1, a + 3, a + 2]))
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_fan = MeshInstance3D.new()
	_fan.mesh = am
	_fan.material_override = _fmat
	_fan.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fan.extra_cull_margin = 200.0
	_fan.visible = false
	add_child(_fan)


static func _smooth(u: float) -> float:
	u = clampf(u, 0.0, 1.0)
	return u * u * (3.0 - 2.0 * u)


func _ok() -> bool:
	return HeroFx.ok() and Vfx.mute < 1


# ---------- 三种画件：光流 / 柔光 / 地面 ----------

## 一片光流（shaders/cg_gate_silk.gdshader）。o：
##   base 根在哪、dir 往哪长、len / wid 面片多长多宽、t0 哪一刻出、open 绽开用多久、rise 从根长到梢用多久（0 = 一出来就是整片）、
##   hold 停多久、fade 散多久、narrow 散的时候收拢到原来的几成宽（1 = 不收）、prio 画的先后、p = 着色器参数
func _silk(o: Dictionary) -> void:
	var m := ShaderMaterial.new()
	match str(o.get("sh", "")):
		"wave":
			m.shader = WAVE_SH
		"pillar":
			m.shader = PILLAR_SH
			m.set_shader_parameter("len", float(o["len"]))
			m.set_shader_parameter("wid", float(o["wid"]))
		_:
			m.shader = SILK_SH
	m.render_priority = int(o.get("prio", 0))
	m.set_shader_parameter("seed", randf())
	m.set_shader_parameter("open", 0.0)
	m.set_shader_parameter("rise", 0.0)
	m.set_shader_parameter("fade", 0.0)
	var p: Dictionary = o.get("p", {})
	# 2026-12-15 负责人：「三角形像刺一样的爆炸特效太丑」—— 画成尖刺的那种用法（梢宽 0、根宽 ≥ 0.6）改走羽状光流（参数同名，调用点不用动）
	if m.shader == WAVE_SH and Plume.is_spike(p):
		m.shader = Plume.SH
	for key: String in p:
		m.set_shader_parameter(key, p[key])
	var mi := MeshInstance3D.new()
	mi.mesh = _quad()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = float(o["len"])
	mi.visible = false
	add_child(mi)
	var dir: Vector3 = o["dir"]
	_silks.append({"mi": mi, "m": m, "b": o["base"], "d": dir.normalized(), "l": float(o["len"]), "w": float(o["wid"]),
			"t0": float(o["t0"]), "o": maxf(float(o.get("open", 0.01)), 0.01), "r": float(o.get("rise", 0.0)), "h": float(o.get("hold", 0.0)),
			"f": maxf(float(o.get("fade", 0.3)), 0.01), "n": float(o.get("narrow", 1.0)), "sp": float(p.get("spread", 1.0)), "ov": float(o.get("over", 0.0))})


## 面片的长轴沿 d、宽的那一面尽量朝着镜头
static func _face(mi: MeshInstance3D, base: Vector3, d: Vector3, length: float, width: float, cam_pos: Vector3) -> void:
	var mid := base + d * length * 0.5
	var x := d.cross(cam_pos - mid)
	x = x.normalized() if x.length_squared() > 1e-6 else d.cross(Vector3.RIGHT).normalized()
	mi.global_transform = Transform3D(Basis(x * width, d * length, x.cross(d)), mid)


func _silks_tick(cam_pos: Vector3) -> void:
	var i := 0
	while i < _silks.size():
		var s: Dictionary = _silks[i]
		var u := t - float(s["t0"])
		if u < 0.0:
			i += 1
			continue
		var mi: MeshInstance3D = s["mi"]
		var op := 1.0 - pow(1.0 - clampf(u / float(s["o"]), 0.0, 1.0), 2.6)
		if float(s["ov"]) > 0.0:
			op *= 1.0 + float(s["ov"]) * (1.0 - clampf(u / (float(s["o"]) * 5.0), 0.0, 1.0))
		var rs := 1.0 if float(s["r"]) <= 0.0 else clampf(u / float(s["r"]), 0.0, 1.0)
		var fd := clampf((u - maxf(float(s["o"]), float(s["r"])) - float(s["h"])) / float(s["f"]), 0.0, 1.0)
		if _ab_t >= 0.0:
			fd = maxf(fd, clampf((t - _ab_t) / 0.25, 0.0, 1.0))
		if fd >= 1.0:
			mi.queue_free()
			_silks.remove_at(i)
			continue
		var m: ShaderMaterial = s["m"]
		m.set_shader_parameter("open", op)
		m.set_shader_parameter("rise", rs)
		m.set_shader_parameter("fade", fd)
		if float(s["n"]) < 1.0:
			m.set_shader_parameter("spread", float(s["sp"]) * lerpf(1.0, float(s["n"]), _smooth(fd * 1.3)))
		var base: Vector3 = s["b"]
		var d: Vector3 = s["d"]
		_face(mi, base, d, float(s["l"]), float(s["w"]), cam_pos)
		mi.visible = true
		i += 1


## 一团柔光 / 十字星（shaders/cg_gate_glow.gdshader，自己正对镜头）。o：pos、s0 → s1 直径、t0、grow、hold、fade、c_in / c_out、soft、rays、wave、star、a、
##   back = 往镜头的反方向退多远（垫在人身后的光：不然人有一半泡在光里看不见）
## 一线光：o 里给两头（beam_a / beam_b）和宽 wid
## 一道弧光 / 一圈光环（sh = "arc"，shaders/cg_gate_arc.gdshader）：p = 着色器参数（arc / radius / thick），spin = [从哪转到哪]（圈），
##   basis = 自己摆朝向（平躺 / 斜着的环；不给就正对镜头）
func _glow(o: Dictionary) -> void:
	var m := ShaderMaterial.new()
	match str(o.get("sh", "")):
		"arc":
			m.shader = ARC_SH
		"halo":
			m.shader = HALO_SH
		_:
			m.shader = GLOW_SH
	m.render_priority = int(o.get("prio", 1))
	m.set_shader_parameter("seed", randf())
	m.set_shader_parameter("beam", 1.0 if o.has("beam_a") else 0.0)
	m.set_shader_parameter("bill", 0.0 if (o.has("beam_a") or o.has("basis")) else 1.0)
	m.set_shader_parameter("alpha", 0.0)
	m.set_shader_parameter("soft", float(o.get("soft", 2.0)))
	m.set_shader_parameter("rays", float(o.get("rays", 0.0)))
	m.set_shader_parameter("wave", float(o.get("wave", 0.0)))
	m.set_shader_parameter("star", float(o.get("star", 0.0)))
	m.set_shader_parameter("c_in", o.get("c_in", WHITE))
	m.set_shader_parameter("c_out", o.get("c_out", RED))
	var p: Dictionary = o.get("p", {})
	for key: String in p:
		m.set_shader_parameter(key, p[key])
	var mi := MeshInstance3D.new()
	mi.mesh = _quad()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 120.0
	mi.visible = false
	add_child(mi)
	var e: Dictionary = o.duplicate()
	e["mi"] = mi
	e["m"] = m
	_glows.append(e)


func _glows_tick(cam_pos: Vector3) -> void:
	var i := 0
	while i < _glows.size():
		var g: Dictionary = _glows[i]
		var u := t - float(g["t0"])
		if u < 0.0:
			i += 1
			continue
		var mi: MeshInstance3D = g["mi"]
		var grow := maxf(float(g.get("grow", 0.1)), 0.01)
		var hold := float(g.get("hold", 0.0))
		var fdur := maxf(float(g.get("fade", 0.2)), 0.01)
		var fd := clampf((u - grow - hold) / fdur, 0.0, 1.0)
		if _ab_t >= 0.0:
			fd = maxf(fd, clampf((t - _ab_t) / 0.25, 0.0, 1.0))
		if fd >= 1.0:
			mi.queue_free()
			_glows.remove_at(i)
			continue
		var k := 1.0 - pow(1.0 - clampf(u / grow, 0.0, 1.0), 2.0)
		if g.has("ein"):
			k = pow(clampf(u / grow, 0.0, 1.0), 2.4)      # 越来越快（往里收的那几样）
		var m: ShaderMaterial = g["m"]
		m.set_shader_parameter("alpha", float(g.get("a", 1.0)) * clampf(u / 0.05, 0.0, 1.0) * (1.0 - fd))
		if g.has("spin"):
			var sp: Array = g["spin"]
			var su := 1.0 - pow(1.0 - clampf(u / (grow + hold + fdur), 0.0, 1.0), 2.0)
			m.set_shader_parameter("spin", lerpf(float(sp[0]), float(sp[1]), su))
		if g.has("beam_a"):
			var a: Vector3 = g["beam_a"]
			var b: Vector3 = g["beam_b"]
			_face(mi, a, (b - a).normalized(), a.distance_to(b), float(g.get("wid", 2.0)) * lerpf(0.3, 1.0, k), cam_pos)
		else:
			var pos: Vector3 = g["pos"]
			var back := float(g.get("back", 0.0))
			if back > 0.0:
				pos -= (cam_pos - pos).normalized() * back
			var sz := lerpf(float(g.get("s0", 1.0)), float(g.get("s1", 1.0)), k)
			if g.has("basis"):
				var bs: Basis = g["basis"]
				mi.global_transform = Transform3D(Basis(bs.x * sz, bs.y * sz, bs.z), pos)
			else:
				mi.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3(sz, sz, 1.0)), pos)
		mi.visible = true
		i += 1


## 地上的一张（shaders/cg_gate_ground.gdshader）：圆心 at，半径 r 米；x 轴朝劈的方向
func _ground(at: Vector3, r: float) -> MeshInstance3D:
	var m := ShaderMaterial.new()
	m.shader = GROUND_SH
	m.render_priority = -8
	m.set_shader_parameter("seed", randf())
	m.set_shader_parameter("alpha", 0.0)
	var mi := MeshInstance3D.new()
	mi.mesh = _ground_quad()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = r
	add_child(mi)
	mi.global_transform = Transform3D(Basis(fwd * r, Vector3.UP, _side * r), at)
	return mi


## 一把火星。o：n 几粒、life、shot = 一下子全放出来、dir / spread / v0 ~ v1 往哪飞多快、ring > 0 = 从这么大的球面上往正中收、
##   box = 在这么大的盒子里出、g 重力（往上是正）、size、until = 到哪一刻不再放
func _embers(at: Vector3, o: Dictionary) -> void:
	var lite := Vfx.lite
	var ps := CPUParticles3D.new()
	ps.mesh = _ember_quad()
	ps.amount = maxi(int(float(o.get("n", 40)) * (0.5 if lite else 1.0)), 4)
	ps.lifetime = float(o.get("life", 0.8))
	ps.one_shot = bool(o.get("shot", false))
	ps.explosiveness = 0.92 if ps.one_shot else 0.0
	ps.local_coords = false
	ps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var dir: Vector3 = o.get("dir", Vector3.UP)
	ps.direction = dir
	ps.spread = float(o.get("spread", 30.0))
	ps.initial_velocity_min = float(o.get("v0", 4.0))
	ps.initial_velocity_max = float(o.get("v1", 9.0))
	ps.gravity = Vector3(0.0, float(o.get("g", 3.0)), 0.0)
	ps.damping_min = 0.5
	ps.damping_max = 1.5
	var size := float(o.get("size", 1.0))
	ps.scale_amount_min = 0.35 * size
	ps.scale_amount_max = 1.1 * size
	if float(o.get("ring", 0.0)) > 0.0:
		ps.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE_SURFACE
		ps.emission_sphere_radius = float(o["ring"])
		ps.radial_accel_min = -float(o.get("pull", 30.0))
		ps.radial_accel_max = -float(o.get("pull", 30.0)) * 0.7
		ps.gravity = Vector3.ZERO
	elif o.has("box"):
		var ext: Vector3 = o["box"]
		ps.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		ps.emission_box_extents = ext
	else:
		ps.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		ps.emission_sphere_radius = float(o.get("r", 0.6))
	var ramp := Gradient.new()
	if bool(o.get("rock", false)):
		# 碎石：暗色的剪影（视频一二段喷射 / 结尾那些被掀上天的石头），不发光，落到最后淡没
		ps.mesh = _rock_mesh()
		ps.scale_amount_min = 0.5 * size
		ps.scale_amount_max = 2.4 * size
		ramp.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
		ramp.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
		ramp.add_point(0.75, Color(1.0, 1.0, 1.0, 1.0))
	else:
		ramp.set_color(0, Color(1.0, 0.98, 0.9, 1.0))
		ramp.set_color(1, Color(0.9, 0.05, 0.1, 0.0))
		ramp.add_point(0.3, Color(1.0, 0.7, 0.28, 1.0))
		ramp.add_point(0.7, Color(1.0, 0.25, 0.2, 0.7))
	ps.color_ramp = ramp
	ps.position = at
	ps.emitting = true
	add_child(ps)
	_parts.append([ps, float(o.get("until", t + 0.05))])


func _once(key: String, at: float) -> bool:
	if t < at or _did.has(key):
		return false
	_did[key] = true
	return true


## 人手里那柄剑大概在哪（蓄力那几段的光都从这儿出）
func _sword() -> Vector3:
	return c + Vector3.UP * 1.25 + fwd * 0.35


func _process(dt: float) -> void:
	if Engine.get_process_frames() - _sync > 1:      # 技能脚本这一帧 / 上一帧给过招式时钟：不自己走（谁先谁后处理都不会多走一帧）
		t += dt
	var cam := get_viewport().get_camera_3d()
	var cam_pos := cam.global_position if cam != null else c - fwd * 12.0 + Vector3.UP * 4.0
	var ab := 1.0 if _ab_t < 0.0 else clampf(1.0 - (t - _ab_t) / 0.3, 0.0, 1.0)
	# 套在镜头上的那层色：蓄的时候压成近黑的暗紫（喷着的时候地平线透红），砸下去的那一下翻成赤、随即落回暗紫衬着火柱，最后退掉
	if _dim != null:
		var dk := _smooth((t - T_FORM) / 0.3) * (1.0 - _smooth((t - T_CLEAR) / 0.7)) * ab
		var jk := _smooth((t - T_JET) / 0.15) * (1.0 - _smooth((t - T_FORMED) / 0.25))
		var e := maxf(_smooth((t - T_HIT) / 0.05) * (1.0 - _smooth((t - T_HIT - 0.12) / 0.2)),
				0.9 * _smooth((t - T_BURST) / 0.04) * (1.0 - _smooth((t - T_BURST - 0.1) / 0.3)))
		_dim.visible = dk > 0.002
		_dusk = dk
		_dmat.set_shader_parameter("k", dk)
		_dmat.set_shader_parameter("col_top", DARK_TOP.lerp(JET_TOP, jk).lerp(RED_TOP, e))
		_dmat.set_shader_parameter("col_low", DARK_LOW.lerp(JET_LOW, jk).lerp(RED_LOW, e))
		_dmat.set_shader_parameter("a_top", lerpf(0.92, 0.94, e))
		_dmat.set_shader_parameter("a_low", lerpf(0.87, 0.9, e))
		# 近景里人身上少蒙一些（剑上的光照着）
		var lk := 0.0
		if cam != null and not cam.is_position_behind(c):
			var vs := get_viewport().get_visible_rect().size
			var sp := cam.unproject_position(c + Vector3.UP * 0.4)
			var dist := maxf(cam.global_position.distance_to(c), 1.0)
			var lr := 4.2 / (dist * tan(deg_to_rad(cam.fov) * 0.5))
			_dmat.set_shader_parameter("lit_uv", Vector2(sp.x / maxf(vs.x, 1.0), sp.y / maxf(vs.y, 1.0)))
			_dmat.set_shader_parameter("lit_r", clampf(lr, 0.05, 0.6))
			_dmat.set_shader_parameter("aspect", vs.x / maxf(vs.y, 1.0))
			lk = 0.78 * (1.0 - _smooth((t - T_CHOP) / 0.1)) * _smooth((lr - 0.12) / 0.3)
		_dmat.set_shader_parameter("lit_k", lk)
		_dim.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 60.0), cam_pos)
	if is_instance_valid(_ruin):
		_ruin.call("set_dusk", _dusk)
	if _once("form", T_FORM):
		_form_fx()
	if _did.has("form") and _ab_t < 0.0 and _ok():
		if _once("s1", T_S1):
			_stage1_fx()
		if _once("s2", T_S2):
			_stage2_fx()
		if _once("ign", T_IGN):
			_ignite_fx()
		if _once("jet", T_JET):
			_jet_fx()
		if _once("jet2", T_JET2):
			_jet2_fx()
		if _once("formed", T_FORMED):
			_formed_fx()
	# 地上的一线光和落点的细环：蓄的时候慢慢亮起来，砸下去以后收掉；每喷一次从脚下荡开一圈白
	if _tele != null:
		var tk := _smooth((t - T_FORM) / 0.5) * (1.0 - _smooth((t - T_HIT) / 0.15)) * ab
		_tele.visible = tk > 0.002
		_tmat.set_shader_parameter("alpha", tk)
		_tmat.set_shader_parameter("line_k", 0.35 + 0.65 * _smooth((t - T_FORM) / (T_JET - T_FORM)))
		var wu := (t - (T_JET if t < T_JET2 else T_JET2)) / 0.55
		_tmat.set_shader_parameter("wave_r", clampf(wu, 0.0, 1.0) * (26.0 if t < T_JET2 else 36.0) / _tele_r)
		_tmat.set_shader_parameter("wave_k", (1.0 - _smooth(wu)) if wu >= 0.0 else 0.0)
	if t >= T_JET2:
		var xf := blade_xf(t)
		var h: Vector3 = xf[0]
		var d: Vector3 = xf[1]
		# 二段喷射里从剑首往剑尖凝：一开始冲得猛，越往上越慢
		var form := 1.0 - pow(1.0 - clampf((t - T_JET2 - 0.08) / (T_FORMED - T_JET2 - 0.08), 0.0, 1.0), 2.0)
		# 喷着的劲：凝的时候最大，凝成以后留一多半（光焰贴着剑身流），劈的时候收掉
		var jet := lerpf(1.0, 0.7, _smooth((t - T_FORMED + 0.1) / 0.2)) * (1.0 - _smooth((t - T_CHOP) / 0.05))
		var heat := 0.0
		if t >= T_BEAT:
			heat = _smooth((t - T_BEAT) / 0.06)
		if t >= T_HIT:
			heat = lerpf(1.0, 0.4, _smooth((t - T_HIT - 0.05) / 0.3))
		# 往后一引的那一下巨剑化进长剑光里（不然光里头包着一柄看得见剑尖的短剑）
		var fade := _smooth((t - T_BEAT - 0.03) / 0.12)
		if _ab_t >= 0.0:
			fade = maxf(fade, 1.0 - ab)
		_blade.visible = fade < 1.0
		_bmat.set_shader_parameter("form", form)
		_bmat.set_shader_parameter("heat", heat)
		_bmat.set_shader_parameter("fade", fade)
		_bmat.set_shader_parameter("jet", jet)
		_face(_blade, h, d, LEN, WID, cam_pos)
		# 通天长剑光：T_BEAT 一下子冲上天，举着的时候越绷越细（张）；甩下去的时候张到最宽（弛），拍到地上停一瞬再一条条散掉
		var wk := clampf((t - T_BEAT) / 0.1, 0.0, 1.0)
		var wf := _smooth((t - T_HIT - 0.06) / 0.24)
		if _ab_t >= 0.0:
			wf = maxf(wf, 1.0 - ab)
		_long.visible = wk > 0.0 and wf < 1.0
		if _long.visible:
			var tight := _smooth((t - T_BEAT - 0.08) / (T_CHOP - T_BEAT - 0.08))
			var sw2 := _smooth((t - T_CHOP) / (T_HIT - T_CHOP) * 1.5)
			_lmat.set_shader_parameter("rise", wk)
			_lmat.set_shader_parameter("fade", wf)
			_lmat.set_shader_parameter("open", lerpf(lerpf(0.6, 0.42, tight), 1.0, sw2))
			_lmat.set_shader_parameter("heat", lerpf(1.0, 0.0, sw2))
			# 砍的那一侧是面片的哪一侧（刃口画在那一侧）
			var ld := fwd * d.dot(Vector3.UP) - Vector3.UP * d.dot(fwd)
			_lmat.set_shader_parameter("lead", 1.0 if d.cross(cam_pos - h).dot(ld) >= 0.0 else -1.0)
			_face(_long, h + d * 0.4, d, LONG_LEN, LONG_W, cam_pos)
		if t >= T_CHOP and _ab_t < 0.0:
			# 扇形光：亮的那一头贴着剑身，砸到底之后整面淡掉
			var th_now := atan2(d.dot(fwd), d.dot(Vector3.UP))
			var fk := 1.0 if t < T_HIT else clampf(1.0 - (t - T_HIT) / 0.26, 0.0, 1.0)
			_fan.visible = fk > 0.0
			_fan.global_transform = Transform3D(Basis(fwd, Vector3.UP, fwd.cross(Vector3.UP).normalized()), h)
			_fmat.set_shader_parameter("head", clampf((th_now - TH_BACK) / (_th1 - TH_BACK), 0.0, 1.0))
			_fmat.set_shader_parameter("fade", fk)
		else:
			_fan.visible = false
		if _ab_t < 0.0:
			if _once("beat", T_BEAT):
				_beat_fx(h, d)
			if _once("chop", T_CHOP):
				_chop_fx()
			if _once("hit", T_HIT):
				_impact_fx()
			if _once("gather", T_GATHER):
				_gather_fx()
			if _once("burst", T_BURST):
				_burst_fx()
	# 落点地上的赤光、裂纹和那一道劈开的口子
	if _gnd != null:
		var u := t - T_HIT
		var u2 := t - T_BURST
		var gk := _smooth(u / 0.05) * (1.0 - _smooth((t - T_BURST - PILLAR_HOLD) / 0.7)) * ab
		_gnd.visible = gk > 0.002
		_gmat.set_shader_parameter("alpha", gk)
		_gmat.set_shader_parameter("crack", 1.0 - pow(1.0 - clampf(u / 0.45, 0.0, 1.0), 2.0))
		# 地上荡开的那一圈：劈到底一次，地爆天星再一次；中间静的时候地上的赤光暗下去
		_gmat.set_shader_parameter("wave_r", clampf((u2 if u2 >= 0.0 else u) / 0.45, 0.0, 1.0) * 0.92)
		_gmat.set_shader_parameter("wave_k", 1.0 - _smooth((u2 if u2 >= 0.0 else u) / 0.45))
		_gmat.set_shader_parameter("glow", 1.0 - 0.65 * _smooth((u - 0.18) / 0.2) * (1.0 - _smooth(u2 / 0.05)))
		# 口子从脚下一路劈到剑尖外面，劈开的时候最宽、之后慢慢合细
		_gmat.set_shader_parameter("line_b", lerpf(_rift_a, _rift_b, _smooth(u / 0.24)))
		_gmat.set_shader_parameter("line_w", lerpf(4.5, 2.0, _smooth((u - 0.3) / 0.8)))
	if _did.has("burst") and _ab_t < 0.0 and _after < AFTER_N:
		var due2 := int((t - T_BURST - 0.02) / AFTER_GAP) + 1
		while _after < mini(due2, AFTER_N):
			_after_fx(_after)
			_after += 1
	_silks_tick(cam_pos)
	_glows_tick(cam_pos)
	if _smat != null:
		_smat.set_shader_parameter("now", t)
		_smat.set_shader_parameter("out_k", 1.0 - ab)
	for pr: Array in _parts:
		var ps: CPUParticles3D = pr[0]
		if is_instance_valid(ps) and ps.emitting and not ps.one_shot and (t >= float(pr[1]) or _ab_t >= 0.0):
			ps.emitting = false
	if t >= T_END or (_ab_t >= 0.0 and t - _ab_t > 0.6):
		queue_free()


## 起手：人身后一团红光（一段一段涨上去，一直垫到劈下去）、火星往剑上收；地上一线光和落点的细环
func _form_fx() -> void:
	if not _ok():
		return
	var g0 := Vector3(c.x, ground + 0.12, c.z)
	_glow({"pos": c + Vector3.UP * 1.2, "s0": 2.5, "s1": 11.0, "t0": T_FORM, "grow": T_JET - T_FORM, "hold": T_CHOP - T_JET, "fade": 0.15,
			"c_in": Color(1.0, 0.72, 0.8), "c_out": RED, "soft": 1.9, "rays": 0.7, "a": 0.6, "back": 2.2, "prio": -6})
	_embers(_sword(), {"n": 80, "life": 0.7, "ring": 8.0, "pull": 30.0, "v0": 0.0, "v1": 1.5, "size": 0.9, "until": T_JET - 0.1})
	# 地上：一线光（脚下 → 剑尖落的地方）+ 那一大片边上的细环
	_tele_r = _far + 8.0
	_tele = _ground(g0, _tele_r)
	_tmat = _tele.material_override as ShaderMaterial
	_tmat.set_shader_parameter("glow", 0.0)
	_tmat.set_shader_parameter("line_a", -1.5 / _tele_r)
	_tmat.set_shader_parameter("line_b", _far / _tele_r)
	_tmat.set_shader_parameter("ring_k", 0.75)
	_tmat.set_shader_parameter("ring_c", Vector2(minf(AOE_AT, _far * 0.55) / _tele_r, 0.0))
	_tmat.set_shader_parameter("ring_r", AOE_R / _tele_r)
	Sfx.play("sword_gate_gather", 2.0)


## 一圈火焰一样的光从人身上炸开（蓄力每一段各一下，一下比一下大）
func _burst(size: float, a: float) -> void:
	_glow({"pos": c + Vector3.UP * 1.2, "s0": size * 0.3, "s1": size, "t0": t, "grow": 0.24, "hold": 0.04, "fade": 0.3,
			"c_in": PINK, "c_out": RED, "soft": 0.9, "rays": 0.5, "wave": 1.0, "a": a, "back": 1.6, "prio": -5})


## 蓄力第一段：剑上一颗十字星一闪，人身上一圈光炸开
func _stage1_fx() -> void:
	var at := _sword()
	_glow({"pos": at, "s0": 2.0, "s1": 11.0, "t0": t, "grow": 0.08, "hold": 0.1, "fade": 0.3, "star": 1.0, "c_in": WHITE, "c_out": MAG, "soft": 7.0, "a": 1.0, "prio": 3})
	_burst(8.0, 0.55)
	Vfx.space_ring(at, 3.0, RED, 0.35, 0.07)
	Vfx.flash_light(at, PINK, 2.0, 14.0, 0.25)
	Sfx.play("blade_draw", -3.0, 0.7)


## 第二段：几道月牙绕着那颗星旋开，星更大；墨气从脚下绕着人往上飘
func _stage2_fx() -> void:
	var at := _sword()
	var lite := Vfx.lite
	for i in (2 if lite else 3):
		var s0 := randf()
		_glow({"sh": "arc", "pos": at, "s0": 3.0, "s1": 10.0 + 3.5 * float(i), "t0": t + 0.04 * float(i), "grow": 0.34, "hold": 0.0, "fade": 0.28, "spin": [s0, s0 + 1.1],
				"c_in": WHITE, "c_out": (Color(0.62, 0.3, 1.0) if i == 1 else MAG), "a": 0.95, "prio": 2, "p": {"arc": 0.42, "radius": 0.72, "thick": 0.34}})
	_glow({"pos": at, "s0": 3.0, "s1": 17.0, "t0": t, "grow": 0.08, "hold": 0.16, "fade": 0.3, "star": 1.0, "c_in": WHITE, "c_out": MAG, "soft": 7.0, "a": 1.0, "prio": 3})
	_burst(11.0, 0.6)
	var n_ink := 3 if lite else 5
	for i in n_ink:
		var a := TAU * (float(i) + randf_range(-0.2, 0.2)) / float(n_ink)
		var radial := fwd * cos(a) + _side * sin(a)
		var lean := (Vector3.UP + radial * randf_range(-0.25, 0.4) + radial.cross(Vector3.UP) * randf_range(-0.3, 0.3)).normalized()
		_silk({"base": c + radial * randf_range(1.4, 3.6) - Vector3.UP * 1.2, "dir": lean, "len": randf_range(8.0, 15.0), "wid": randf_range(1.8, 3.2),
				"t0": t + 0.4 * float(i) / float(n_ink), "open": 0.3, "rise": 0.4, "hold": 0.25, "fade": 0.4, "prio": -4,
				"p": {"tone": 1.0, "base_w": 0.2, "spread": 0.5, "curve": 0.8, "flow": 1.5, "alpha": 0.92}})
	Vfx.space_ring(at, 4.6, RED, 0.4, 0.09)
	Vfx.flash_light(at, PINK, 3.0, 18.0, 0.3)
	Sfx.play("blade_draw", -1.0, 0.82)
	Sfx.play("swing_heavy", -6.0, 0.9)


## 第三段：点燃 —— 横着一道长长的光、剑上蹿起两道焰、一线白光通到天上（水墨帧和震动在镜头脚本里）
func _ignite_fx() -> void:
	var at := _sword()
	var hold := T_JET - T_IGN
	_glow({"pos": at, "s0": 6.0, "s1": 32.0, "t0": t, "grow": 0.1, "hold": hold - 0.1, "fade": 0.25, "star": 1.0, "c_in": WHITE, "c_out": RED, "soft": 7.0, "a": 1.0, "prio": 3})
	for k: float in [-1.0, 1.0]:
		_silk({"base": at - Vector3.UP * 0.9 + _side * 0.5 * k - fwd * 0.9, "dir": (Vector3.UP + _side * 0.12 * k).normalized(), "len": 13.0, "wid": 5.5, "t0": t, "open": 0.1, "rise": 0.16,
				"hold": hold - 0.2, "fade": 0.3, "prio": -3, "p": {"base_w": 0.2, "spread": 0.35, "curve": 0.9, "flow": 3.2, "tip": 0.45}})
	_glow({"beam_a": at, "beam_b": at + Vector3.UP * 90.0, "wid": 3.2, "t0": t, "grow": 0.12, "hold": hold - 0.1, "fade": 0.14,
			"c_in": WHITE, "c_out": Color(1.0, 0.3, 0.5), "a": 0.95, "prio": -5})
	_burst(15.0, 0.66)
	_embers(at, {"n": 40, "life": 0.7, "shot": true, "dir": Vector3.UP, "spread": 40.0, "v0": 8.0, "v1": 24.0, "g": 3.0, "size": 1.1})
	Vfx.space_ring(at, 6.5, RED, 0.45, 0.11)
	Vfx.flash_light(at, PINK, 4.0, 24.0, 0.35)
	Sfx.play("thunder", -3.0, 1.25)
	Sfx.play("blade_draw", 1.0, 0.6)


## 一段喷射：一大蓬光从剑上绽开（赤的身子、两道白热的带、品红和紫的丝），开到头收成细细的两道
func _jet_fx() -> void:
	var lite := Vfx.lite
	var root := c - Vector3.UP * 1.0
	_silk({"base": root, "dir": Vector3.UP, "len": 62.0, "wid": 144.0, "t0": T_JET, "open": 0.22, "hold": 0.2, "fade": 0.5, "narrow": 0.16,
			"prio": -3, "p": {"base_w": 0.008, "spread": 1.0, "curve": 0.62, "flow": 1.9}})
	if not lite:
		_silk({"base": root, "dir": Vector3.UP, "len": 72.0, "wid": 170.0, "t0": T_JET + 0.05, "open": 0.3, "hold": 0.12, "fade": 0.5, "narrow": 0.2,
				"prio": -4, "p": {"base_w": 0.006, "spread": 1.0, "curve": 0.56, "flow": 1.3, "alpha": 0.85}})
	_glow({"pos": root + Vector3.UP * 1.5, "s0": 5.0, "s1": 34.0, "t0": T_JET, "grow": 0.2, "hold": 0.1, "fade": 0.45, "c_in": WHITE, "c_out": PINK, "soft": 1.7, "rays": 1.0,
			"a": 1.0, "prio": 2})
	_embers(root + Vector3.UP, {"n": 80, "life": 1.0, "shot": true, "dir": Vector3.UP, "spread": 34.0, "v0": 16.0, "v1": 44.0, "g": 2.0, "size": 1.4})
	Vfx.space_ring(root + Vector3.UP * 3.0, 12.0, RED, 0.55, 0.12)
	Vfx.flash_light(root + Vector3.UP * 4.0, PINK, 4.5, 44.0, 0.4)
	Sfx.play("thunder", 1.0, 1.0)
	Sfx.play("cut_burst", -1.0, 0.75)


## 二段喷射：更大、更野的一蓬（外面带蓝紫的丝），碎石被掀上天；巨剑在这一蓬里从剑首往剑尖凝出来，这一蓬最后收拢到剑身上
func _jet2_fx() -> void:
	var lite := Vfx.lite
	var root := c - Vector3.UP * 1.0
	var blue := Color(0.22, 0.26, 1.0)
	_silk({"base": root, "dir": Vector3.UP, "len": 84.0, "wid": 230.0, "t0": T_JET2, "open": 0.2, "hold": 0.16, "fade": 0.5, "narrow": 0.1,
			"prio": -3, "p": {"base_w": 0.01, "spread": 1.0, "curve": 0.5, "flow": 2.8, "c_vio": blue, "c_mag": Color(0.85, 0.28, 1.0)}})
	if not lite:
		_silk({"base": root, "dir": Vector3.UP, "len": 96.0, "wid": 250.0, "t0": T_JET2 + 0.04, "open": 0.28, "hold": 0.1, "fade": 0.5, "narrow": 0.14,
				"prio": -4, "p": {"base_w": 0.008, "spread": 1.0, "curve": 0.44, "flow": 2.0, "alpha": 0.8, "c_vio": blue}})
	_glow({"pos": root + Vector3.UP * 1.5, "s0": 8.0, "s1": 40.0, "t0": T_JET2, "grow": 0.2, "hold": 0.1, "fade": 0.4, "c_in": WHITE, "c_out": MAG, "soft": 2.0, "rays": 1.0,
			"wave": 0.5, "a": 0.85, "prio": 2})
	_glow({"pos": root + Vector3.UP * 1.5, "s0": 10.0, "s1": 46.0, "t0": T_JET2, "grow": 0.1, "hold": 0.3, "fade": 0.3, "star": 1.0, "c_in": WHITE, "c_out": RED, "soft": 7.0,
			"a": 1.0, "prio": 3})
	_embers(root, {"rock": true, "n": 20, "life": 1.5, "shot": true, "dir": Vector3.UP, "spread": 46.0, "v0": 14.0, "v1": 40.0, "g": -14.0, "r": 4.0, "size": 0.6})
	_embers(root + Vector3.UP, {"n": 120, "life": 1.1, "shot": true, "dir": Vector3.UP, "spread": 50.0, "v0": 18.0, "v1": 56.0, "g": 1.0, "r": 2.0, "size": 1.6})
	# 凝的时候、举着的时候：火星顺着剑身往天上飞
	_embers(_h0 + Vector3.UP * LEN * 0.42, {"n": 60, "life": 0.7, "box": Vector3(2.6, LEN * 0.4, 2.6), "dir": Vector3.UP, "spread": 8.0, "v0": 14.0, "v1": 28.0, "g": 2.0,
			"size": 1.5, "until": T_CHOP})
	Vfx.space_ring(root + Vector3.UP * 3.0, 17.0, RED, 0.6, 0.15)
	Vfx.space_ring(_h0 + Vector3.UP * 22.0, 14.0, RED, 0.6, 0.1)
	Vfx.flash_light(root + Vector3.UP * 5.0, PINK, 6.0, 60.0, 0.45)
	Sfx.play("thunder", 3.0, 0.85)
	Sfx.play("slam", 0.0, 0.8)
	Sfx.play("shatter", -2.0, 0.7)


## 凝成：四下一静，剑尖上一点星
func _formed_fx() -> void:
	_glow({"pos": _h0 + Vector3.UP * LEN * 0.97, "s0": 3.0, "s1": 16.0, "t0": t, "grow": 0.08, "hold": 0.06, "fade": 0.22, "star": 1.0, "c_in": WHITE, "c_out": RED, "soft": 7.0,
			"a": 1.0, "prio": 3})
	Vfx.space_ring(_h0 + Vector3.UP * LEN * 0.5, 11.0, RED, 0.4, 0.08)
	Sfx.play("blade_draw", 0.0, 1.1)


## 往后一引的那一下：一线天光顺着剑身落到剑格、剑格上一团白光
func _beat_fx(h: Vector3, d: Vector3) -> void:
	if not _ok():
		return
	var guard := h + d * LEN * 0.12
	_glow({"beam_a": guard, "beam_b": h + d * (LEN + 50.0), "wid": 7.0, "t0": t, "grow": 0.04, "hold": 0.03, "fade": 0.16,
			"c_in": WHITE, "c_out": PINK, "a": 1.0, "prio": 2})
	_glow({"pos": guard, "s0": 5.0, "s1": 26.0, "t0": t, "grow": 0.1, "hold": 0.02, "fade": 0.2, "c_in": WHITE, "c_out": PINK, "soft": 1.6, "rays": 1.0, "a": 0.9, "prio": 2})
	Vfx.space_ring(h + d * LEN * 0.4, 11.0, RED, 0.4, 0.09)
	Sfx.play("blade_draw", 1.0, 0.75)
	Sfx.play("thunder", -5.0, 1.2)


func _chop_fx() -> void:
	if not _ok():
		return
	Vfx.space_ring(c + Vector3.UP * 14.0 + fwd * 8.0, 15.0, RED, 0.35, 0.1)
	Sfx.play("swing_heavy", 3.0, 0.5)


## 一片猛的光（shaders/cg_gate_wave.gdshader）：参数和 _silk 一样（p 里是那张着色器的 w0 / w1 / curve / flow / jag / white / tip），
## 另有 over = 冲出来的那一下比正常再宽几成、随即收回（炸出来的劲）
func _wavefx(o: Dictionary) -> void:
	o["sh"] = "wave"
	_silk(o)


func _ctr() -> Vector3:
	return Vector3(c.x, ground, c.z) + fwd * minf(AOE_AT, _far * 0.55)


## 劈到底的那一下（第六版，照负责人给的视频二结尾那几帧）：那道长光波拍在地上、顺着那一线冲出去，地上一排尖刺跟着蹿起来，劈开一道赤亮的口子；
## 这一下很短 —— 劈完四下一静（_gather_fx），真正的大场面在后面的地爆天星（_burst_fx）
func _impact_fx() -> void:
	if not _ok():
		return
	var lite := Vfx.lite
	var g0 := Vector3(c.x, ground, c.z)
	var at := minf(AOE_AT, _far * 0.55)
	var ctr := g0 + fwd * at
	# 地被劈开：那一线两边的石板往两侧翻起来（挂在特效根下，自己收尾）
	if get_parent() != null:
		_ruin = Ruin.make(g0, fwd, _far, floor_fn, c)
		get_parent().add_child(_ruin)
		_ruin.call("set_dusk", _dusk)
		_ruin.call("cleave")
	_wavefx({"base": g0 + fwd * 0.5 + Vector3.UP * 0.6, "dir": fwd, "len": _far + 30.0, "wid": 30.0, "t0": T_HIT, "open": 0.04, "rise": 0.09, "hold": 0.05, "fade": 0.22,
			"prio": -1, "p": {"w0": 0.25, "w1": 0.9, "curve": 0.8, "flow": 9.0, "jag": 0.3, "white": 0.3, "tip": 0.7}})
	var n_line := 5 if lite else 9
	for i in n_line:
		var f := (float(i) + 0.5) / float(n_line)
		var p := g0 + fwd * (_far + 8.0) * f + _side * randf_range(-1.5, 1.5)
		var hgt := randf_range(16.0, 30.0) * (1.2 - 0.5 * absf(f - 0.5))
		var lean := (Vector3.UP + fwd * randf_range(0.15, 0.5) + _side * randf_range(-0.25, 0.25)).normalized()
		_wavefx({"base": p - Vector3.UP * 0.5, "dir": lean, "len": hgt, "wid": hgt * 0.5, "t0": T_HIT + 0.02 * float(i), "open": 0.03, "over": 0.5, "rise": 0.06, "hold": 0.05,
				"fade": 0.26, "prio": 0, "p": {"w0": 0.8, "w1": 0.0, "curve": 0.8, "flow": 8.0, "jag": 0.45}})
	_glow({"sh": "arc", "pos": ctr + Vector3.UP * 2.0, "s0": 6.0, "s1": 50.0, "t0": T_HIT, "grow": 0.24, "hold": 0.0, "fade": 0.2, "c_in": WHITE, "c_out": PINK, "a": 1.0, "prio": 2,
			"p": {"arc": 1.0, "radius": 0.86, "thick": 0.07}})
	_glow({"pos": g0 + fwd * 3.0 + Vector3.UP * 1.5, "s0": 8.0, "s1": 40.0, "t0": T_HIT, "grow": 0.1, "hold": 0.04, "fade": 0.22, "c_in": WHITE, "c_out": PINK, "soft": 1.8, "rays": 1.0,
			"star": 1.0, "a": 1.0, "prio": 2})
	# 地上：赤光、裂纹、那一道口子
	var gr := AOE_R * 3.0
	_gnd = _ground(ctr + Vector3.UP * 0.14, gr)
	_gmat = _gnd.material_override as ShaderMaterial
	_rift_a = -(at + 1.0) / gr
	_rift_b = minf((_far - at + 6.0) / gr, 0.95)
	_gmat.set_shader_parameter("glow", 1.0)
	_gmat.set_shader_parameter("line_k", 1.0)
	_gmat.set_shader_parameter("line_a", _rift_a)
	_gmat.set_shader_parameter("line_b", _rift_a)
	_gmat.set_shader_parameter("jag", 0.05)
	_gmat.set_shader_parameter("line_w", 4.5)
	_gmat.set_shader_parameter("c_fire", Color(1.0, 0.16, 0.2))
	_embers(g0 + fwd * at * 0.5 + Vector3.UP * 0.5, {"n": 130, "life": 0.9, "shot": true, "dir": (Vector3.UP + fwd * 0.6).normalized(), "spread": 70.0, "v0": 16.0, "v1": 52.0, "g": -10.0,
			"r": 5.0, "size": 1.8})
	_embers(g0 + fwd * at * 0.5, {"rock": true, "n": 16, "life": 1.1, "shot": true, "dir": Vector3.UP, "spread": 50.0, "v0": 12.0, "v1": 34.0, "g": -18.0, "r": 6.0, "size": 0.6})
	Vfx.space_ring(ctr + Vector3.UP * 3.0, 20.0, RED, 0.7, 0.14)
	Vfx.flash_light(ctr + Vector3.UP * 5.0, RED, 5.0, 56.0, 0.3)
	Sfx.play("sword_gate_cut", 4.0)


## 劈完四下一静，光往落点收（视频二 7.42 ~ 7.53 秒）：光环从外往里缩、落点一颗十字星越收越亮、一线白光贴着地横过去，火星往落点吸
func _gather_fx() -> void:
	if not _ok():
		return
	var ctr := _ctr()
	var dur := T_BURST - t
	for i in 2:
		var d0 := 0.14 * float(i)
		_glow({"sh": "arc", "pos": ctr + Vector3.UP * 1.6, "s0": 86.0 - 30.0 * float(i), "s1": 5.0, "t0": t + d0, "grow": dur - d0, "hold": 0.0, "fade": 0.04, "ein": true,
				"c_in": WHITE, "c_out": PINK, "a": 0.9, "prio": 2, "p": {"arc": 1.0, "radius": 0.88, "thick": 0.045}})
	_glow({"pos": ctr + Vector3.UP * 1.6, "s0": 3.0, "s1": 40.0, "t0": t, "grow": dur, "hold": 0.0, "fade": 0.06, "ein": true, "star": 1.0, "c_in": WHITE, "c_out": PINK, "soft": 6.0,
			"a": 1.0, "prio": 3})
	_glow({"pos": ctr + Vector3.UP * 1.6, "s0": 2.0, "s1": 13.0, "t0": t, "grow": dur, "hold": 0.0, "fade": 0.06, "c_in": WHITE, "c_out": RED, "soft": 2.2, "wave": 0.6, "a": 1.0, "prio": 2})
	_glow({"beam_a": ctr - _side * 110.0 + Vector3.UP * 1.2, "beam_b": ctr + _side * 110.0 + Vector3.UP * 1.2, "wid": 3.0, "t0": t + 0.12, "grow": dur - 0.12, "hold": 0.0, "fade": 0.1,
			"c_in": WHITE, "c_out": PINK, "a": 1.0, "prio": 2})
	_embers(ctr + Vector3.UP * 2.0, {"n": 80, "life": dur, "shot": true, "ring": 28.0, "pull": 330.0, "size": 1.5})
	Vfx.space_ring(ctr + Vector3.UP * 2.0, 9.0, RED, 0.5, 0.08)
	Sfx.play("blade_draw", -2.0, 1.5)


## 地爆天星（视频二结尾 7.88 秒以后）：落点一根上细下粗的火柱猛地冲上天 —— 外面一层赤、里面一层白热，根上一圈尖刺朝四面八方炸开，
## 地上两圈冲击环贴地荡出去，碎石火星掀上天；火柱立住之后外面套两圈斜着转的光环，四下一颗颗十字星闪
func _burst_fx() -> void:
	if not _ok():
		return
	var lite := Vfx.lite
	var ctr := _ctr()
	var hold := PILLAR_HOLD
	# 地炸翻：四周的地一圈圈往外翻、大块掀上天
	if is_instance_valid(_ruin):
		_ruin.call("erupt", ctr, true)
	# 炸开的那一瞬：一大蓬丝一样的光先泼出去，随即收拢进火柱
	_silk({"base": ctr - Vector3.UP * 0.6, "dir": Vector3.UP, "len": 60.0, "wid": 150.0, "t0": t, "open": 0.07, "hold": 0.02, "fade": 0.36, "narrow": 0.2,
			"prio": 0, "p": {"base_w": 0.01, "spread": 1.0, "curve": 0.45, "flow": 4.5, "tip": 0.5, "white": 0.2}})
	# 分层的光柱（第十二版，照负责人给的图二）：外面一层带褶子的纱、里面一层亮的、正中几股拧着往上走的白热光，都在这一张里
	_silk({"sh": "pillar", "base": ctr - Vector3.UP * 0.8, "dir": Vector3.UP, "len": 120.0, "wid": 104.0, "t0": t, "open": 0.05, "over": 0.5, "rise": 0.1, "hold": hold, "fade": 0.6,
			"prio": 1})
	# 根上一圈尖刺
	var n_sp := 6 if lite else 11
	for i in n_sp:
		var a := TAU * (float(i) + randf() * 0.6) / float(n_sp)
		var rad := fwd * cos(a) + _side * sin(a)
		var el := randf_range(0.45, 1.05)
		var ln := randf_range(22.0, 42.0)
		_wavefx({"base": ctr + rad * randf_range(2.0, 7.0) - Vector3.UP * 0.5, "dir": rad * cos(el) + Vector3.UP * sin(el), "len": ln, "wid": ln * 0.4, "t0": t + randf() * 0.05,
				"open": 0.03, "over": 0.6, "rise": 0.07, "hold": 0.08, "fade": 0.3, "prio": 1, "p": {"w0": 0.8, "w1": 0.0, "curve": 0.75, "flow": 9.0, "jag": 0.5}})
	# 贴地荡出去的冲击环 + 正对镜头的一团带芒的光
	var flat := Basis(fwd, _side, Vector3.UP)
	for i in 2:
		_glow({"sh": "arc", "pos": ctr + Vector3.UP * (0.6 + 0.5 * float(i)), "s0": 10.0, "s1": 160.0 - 55.0 * float(i), "t0": t + 0.07 * float(i), "grow": 0.42, "hold": 0.0, "fade": 0.25,
				"basis": flat, "c_in": WHITE, "c_out": PINK, "a": 1.0, "prio": 2, "p": {"arc": 1.0, "radius": 0.9, "thick": 0.06}})
	_glow({"pos": ctr + Vector3.UP * 3.0, "s0": 14.0, "s1": 74.0, "t0": t, "grow": 0.12, "hold": 0.03, "fade": 0.3, "c_in": WHITE, "c_out": PINK, "soft": 1.6, "rays": 1.0, "star": 1.0,
			"a": 1.0, "prio": 2})
	_glow({"pos": ctr + Vector3.UP * 2.0, "s0": 12.0, "s1": 34.0, "t0": t + 0.2, "grow": 0.3, "hold": hold - 0.4, "fade": 0.5, "c_in": WHITE, "c_out": RED, "soft": 1.6, "rays": 0.8,
			"a": 0.85, "prio": 0})
	_halos_fx(ctr, hold)
	_stars_fx(ctr, hold)
	_embers(ctr + Vector3.UP * 0.5, {"n": 220, "life": 1.4, "shot": true, "dir": Vector3.UP, "spread": 60.0, "v0": 20.0, "v1": 70.0, "g": -9.0, "r": 5.0, "size": 1.3})
	_embers(ctr, {"rock": true, "n": 30, "life": 1.6, "shot": true, "dir": Vector3.UP, "spread": 48.0, "v0": 16.0, "v1": 48.0, "g": -16.0, "r": 7.0, "size": 0.75})
	_embers(ctr + Vector3.UP * 12.0, {"n": 60, "life": 1.2, "box": Vector3(18.0, 12.0, 18.0), "dir": Vector3.UP, "spread": 30.0, "v0": 1.0, "v1": 5.0, "g": 2.0, "size": 0.7,
			"until": t + hold})
	Vfx.space_ring(ctr + Vector3.UP * 4.0, 34.0, RED, 0.9, 0.2)
	Vfx.flash_light(ctr + Vector3.UP * 6.0, RED, 7.0, 80.0, 0.5)
	Sfx.play("slam", 1.0, 0.7)
	Sfx.play("thunder", -3.0, 0.85)


## 光柱外面套着的光圈（第十二版，照图二）：一大一小一低，斜着、转着，后半圈被柱子挡住 —— 每一圈拆成前后两半，一半画在柱子前、一半画在柱子后
func _halos_fx(ctr: Vector3, hold: float) -> void:
	# [多高, 直径, 往哪边斜, 前后斜, 占一圈几成, 粗细, 转多少圈, 晚多久]
	var rings: Array = [[18.0, 56.0, 0.07, 0.0, 0.9, 0.026, 0.5, 0.1], [7.5, 48.0, -0.2, 0.0, 0.6, 0.022, 0.8, 0.18], [30.0, 34.0, -0.1, 0.0, 0.74, 0.03, -0.6, 0.26]]
	for i in (2 if Vfx.lite else 3):
		var rg: Array = rings[i]
		var up := Vector3.UP.rotated(fwd, float(rg[2])).rotated(_side, float(rg[3]))
		var bx := _side.cross(up).normalized()
		var bs := Basis(bx, up.cross(bx).normalized(), up)
		var s0 := randf()
		var sd := randf()
		for cut: float in [1.0, -1.0]:
			_glow({"sh": "halo", "pos": ctr + Vector3.UP * float(rg[0]), "s0": float(rg[1]) * 0.25, "s1": float(rg[1]), "t0": t + float(rg[7]), "grow": 0.35, "hold": hold - 0.45, "fade": 0.5,
					"spin": [s0, s0 + float(rg[6])], "basis": bs, "c_in": WHITE, "c_out": PINK, "a": 1.0, "prio": 2 if cut > 0.0 else 0,
					"p": {"arc": float(rg[4]), "radius": 0.86, "thick": float(rg[5]), "cut": cut, "seed": sd}})


## 光柱四周的星星（第十二版，照图二）：横芒很长的十字星、底下垂着一串光珠；空处几小组短划。一张 MultiMesh，陆续亮起来、各亮各的
func _stars_fx(ctr: Vector3, hold: float) -> void:
	var n := 18 if Vfx.lite else 34
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = _quad()
	mm.instance_count = n
	for i in n:
		# 左右两边轮着放，中间柱子那一条让开
		var sg := 1.0 if i % 2 == 0 else -1.0
		var kind := 0.0 if i % 5 < 2 else (1.0 if i % 5 == 4 else 2.0)
		var far := randf()
		var p := ctr + _side * sg * lerpf(11.0, 40.0, far) + fwd * randf_range(-9.0, 12.0) + Vector3.UP * lerpf(4.0, 36.0, randf())
		var size := randf_range(6.0, 11.0)
		if kind == 1.0:
			size = randf_range(3.0, 4.6)
		elif kind == 2.0:
			size = randf_range(2.4, 4.6)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, p))
		mm.set_instance_color(i, Color(size * 0.1, 0.0, 0.0, 1.0))
		mm.set_instance_custom_data(i, Color(t + 0.08 + randf() * hold * 0.6, randf_range(0.6, 1.1), kind, randf()))
	_smat = ShaderMaterial.new()
	_smat.shader = STAR_SH
	_smat.render_priority = 3
	_smat.set_shader_parameter("now", t)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _smat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(ctr - Vector3(60.0, 20.0, 60.0), Vector3(120.0, 80.0, 120.0))
	add_child(mmi)


## 之后接连往上蹿的第 i 根尖刺：那一大片里随便一处
func _after_fx(i: int) -> void:
	if not _ok():
		return
	var ctr := _ctr()
	var a := randf() * TAU
	var r := (0.45 + 0.55 * sqrt(randf())) * (AOE_R - 1.0)
	var p := ctr + (fwd * cos(a) * 1.25 + _side * sin(a)) * r
	var hgt := randf_range(26.0, 40.0)
	_wavefx({"base": p - Vector3.UP * 0.4, "dir": (Vector3.UP + (p - ctr) * 0.03).normalized(), "len": hgt, "wid": hgt * 0.3, "t0": t, "open": 0.03, "over": 0.5, "rise": 0.07, "hold": 0.08,
			"fade": 0.3, "prio": 1, "p": {"w0": 0.7, "w1": 0.0, "curve": 0.7, "flow": 8.0, "jag": 0.45}})
	_glow({"pos": p + Vector3.UP * 0.6, "s0": 2.0, "s1": 11.0, "t0": t, "grow": 0.1, "hold": 0.02, "fade": 0.22, "c_in": WHITE, "c_out": PINK, "soft": 1.6, "rays": 1.0, "a": 0.9, "prio": 2})
	if i % 2 == 0:
		Vfx.space_ring(p + Vector3.UP * 1.5, 4.5, RED, 0.4, 0.07)
		_embers(p + Vector3.UP * 0.4, {"n": 24, "life": 0.8, "shot": true, "dir": Vector3.UP, "spread": 50.0, "v0": 8.0, "v1": 22.0, "g": -5.0, "size": 1.2})
	Sfx.play("cut_burst", -5.0, randf_range(0.8, 1.0))


## 提前收掉（放招的人被打断 / 死了）：巨剑当场散掉，天放回来
func abort() -> void:
	if _ab_t < 0.0:
		_ab_t = t


## 载入时预热：每张着色器各摆一张小面片，火星的材质也摆一张（第一次放别卡那一下）
static func warm_nodes() -> Array:
	var out: Array = []
	for sh: Shader in [SILK_SH, BLADE_SH, GLOW_SH, ARC_SH, GROUND_SH, DIM_SH, FAN_SH, WAVE_SH, Plume.SH, LONG_SH, PILLAR_SH, HALO_SH]:
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2.ONE
		mi.mesh = q
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("k", 0.0)
		m.set_shader_parameter("head", 1.0)
		m.set_shader_parameter("form", 1.0)
		m.set_shader_parameter("glow", 1.0)
		m.set_shader_parameter("star", 1.0)
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.append(mi)
	# 星星那张是 MultiMesh（实例颜色 / 自定义数据），着色器变体不一样：照真的摆一个
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = _quad()
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D.IDENTITY)
	mm.set_instance_color(0, Color(0.1, 0.0, 0.0, 1.0))
	mm.set_instance_custom_data(0, Color(-0.5, 1.0, 0.0, 0.5))
	var sm := ShaderMaterial.new()
	sm.shader = STAR_SH
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = sm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.append(mmi)
	for q2: Mesh in [_ember_quad(), _rock_mesh()]:
		var em := MeshInstance3D.new()
		em.mesh = q2
		em.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.append(em)
	out.append_array(Ruin.warm_nodes())
	return out
