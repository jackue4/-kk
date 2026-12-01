extends Node3D
## 金刚佛掌 · 觉醒终结「如来神掌」（2026-11-30，工作者 B；设计 _tasks/inherit/fozhang/DESIGN.md，笔记 _tasks/inherit/fozhang/worker_b.md）。
## 整段演出一个节点（挂在 Vfx.root 下），约 2.6 秒：
##   0.0  目标上空的云往四周拨开、云洞里落下一道很淡的光柱；地上铺开巨大的掌影 + 9 米预警圈（1.0 秒，能跑出去）
##   0.0~0.7  赤金金刚法相（miniw「红火金刚」，约 20 米高、半透明 + 边缘光）从云里降下来、身子前倾，抡起一只手
##   0.75 法相手上现出一只方块搭的巨掌，跟着手往下拍，越拍越大、慢慢放平
##   1.0  落掌：9 米圈 3.0、破防、砸进地里（launch down）；五指形大坑（掌心一个爆点 + 五道指沟）、冲击波、碎石；
##        放招的人自己：一张反白漫画冲击帧 + 竖排题字「如来神掌」、顿帧、镜头震（不全屏闪白）
##   1.6~2.5 法相从脚往头烧掉、往上飘散；巨掌往上散；云收、光柱淡掉 → 发 finished
## 接口：
##   play(kit, target_pos, aw_col) -> Node      本机放招：伤害全走 kit.hit_area（kit_inherit._hit_one → 熟练倍率），坑走 kit.blast / kit.trench
##   remote_play(target_pos, fwd, aw_col) -> Node  别人机器上：同样的画面，不判伤害、不挖坑（坑由 destruct.gd 自己联机同步）、不切镜头
##   warm_nodes() -> Array                        预热：法相 / 掌影 / 云 / 光柱 / 巨掌各一份材质（hero_fx.warm 那种写法，调用方摆到镜头前）
## kit 那边要做的（工作者 A）：锁定目标 → play()；await 返回节点的 finished（或 tree_exited）→ finish_all()；
##   同时 HeroFx.send(player, <号段 130~159 里的一个>, target_pos, fwd, 0.0)，remote_fx 里调 remote_play(pos, dir, col)。
## 2026-11-30 晚第二版（用户打回第一版后，DESIGN.md「第二版」）：落掌前加压迫 ——
##   天色一暗（以落点为心一个 70 米的压暗罩子，只压远景 / 天空，近处的人和法相不暗）、地上的掌影越压越大越深、
##   落点一圈圈往里收的空间波动越来越密、屏幕扭曲越来越强；落地那一下全场一圈空间波动往外推（平躺 45 米 + 立着的一圈 + 再一拍）。
## 故意不写 class_name：用 preload 引用。

signal finished

const Combat := preload("res://scripts/combat.gd")
const Sfx := preload("res://scripts/sfx.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const AwakenCine := preload("res://scripts/awaken_cine.gd")
const UiStyle := preload("res://scripts/ink_style.gd")
const MANGA := preload("res://shaders/manga_frame.gdshader")
const MODEL := preload("res://assets/inherit/fozhang/rulai.glb")
const SH_BODY := preload("res://shaders/rulai_faxiang.gdshader")
const SH_MARK := preload("res://shaders/rulai_mark.gdshader")
const SH_CLOUD := preload("res://shaders/rulai_cloud.gdshader")
const MASK := preload("res://assets/inherit/fozhang/palm_mask.png")
const NOISE := preload("res://assets/inherit/dslv_noise_cpu.png")
const FzFx := preload("res://scripts/inherit/fozhang/fz_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const DIM_R := 46.0           # 压暗罩子的半径（以落点为心：只压到这么远以外的东西 —— 天空、远景、场边的建筑）
const DIM_A := 0.62           # 最暗的时候（罩子里面的人和法相不暗，只压天空 / 远景）

const R := 9.0                # 落掌半径（米）
const DMG := 3.0              # 招式单位
const T_HIT := 1.0            # 落掌时刻（= 地上掌影预警的时长）
const T_END := 2.6
const HEIGHT := 20.0          # 法相多高
const MODEL_H := 2.07         # 红火金刚原模型多高（头顶的尖）
const HOVER := 2.5            # 法相脚底离地多高（踩在一团祥云上，不站地上）
const DROP := 18.0            # 从云里降下来多少
const LEAN := 0.3             # 前倾（弧度）
const SKY_H := 21.0           # 云层高度（法相肩头那一层：它从云里压下来，云往四周拨开）
const ANIM := "130040"        # 抡臂砸地（原 0.25 秒抡到头顶、0.38 秒砸到底、0.85 秒起收、1.25 秒收完）
const ARM_BONE := "Bip01 L Forearm"     # 砸下来的那只手（转换出来的 L / R 是反的，按动画实测认的这一根）
const HAND_BONE := "Bone002"            # 它下面的拳头
const ROCK: Array = [Color(0.5, 0.45, 0.4), Color(0.38, 0.34, 0.32), Color(0.62, 0.56, 0.48), Color(0.3, 0.27, 0.27)]
const SHADE := Color(0.55, 0.14, 0.04)

# 掌形（掌的局部平面，米：x 向右、z 指向指尖；和 _tasks/inherit/fozhang/make_palm_mask.py 一致，改一处要改两处）
const PALM := [0.0, -3.0, 8.0, 6.6]                 # 中心 x, z, 宽, 长
const FINGERS := [[-2.95, 5.4, 1.66], [-0.98, 6.2, 1.76], [0.98, 5.7, 1.72], [2.9, 4.5, 1.56]]   # x, 长, 宽（从 z = F0 往指尖）
const F0 := 0.4
const THUMB := [-3.6, -3.4, -0.62, 0.78, 5.2, 2.1]  # 根 x, z, 方向 x, z, 长, 宽
const MASK_EXT := 9.6         # 遮罩图覆盖 [-EXT, EXT]

const BAR := 0.09
const FRAME := 0.16           # 冲击帧（真实时间）
const HOLD := 0.45
const RELEASE := 0.7

static var played := 0        # 自检：放过几次（本机 + 远端）
static var last := {}         # 自检：最近一次 {hits, impact_t, finished, remote, frames}

var kit: Node = null
var remote := false
var g := Vector3.ZERO         # 落点（地面）
var fwd := Vector3.FORWARD    # 放招的人 → 落点（水平）
var col := Color(1.0, 0.7, 0.28)
var hits := -1

var _t := 0.0                 # 战斗时钟（顿帧时停）
var _gen := -1
var _hit := false
var _done := false
var _pb := Basis.IDENTITY     # 掌的朝向：x 右、y 上、z = 指尖（朝放招的人）
var _body: Node3D = null
var _ap: AnimationPlayer = null
var _sk: Skeleton3D = null
var _arm := -1
var _mats: Array = []
var _root0 := Vector3.ZERO    # 法相落定后的根位置
var _mark: MeshInstance3D = null
var _mark_mat: ShaderMaterial = null
var _clouds: Array = []       # [节点, 角度, 半径起, 半径止]
var _cloud_mat: ShaderMaterial = null
var _shaft: MeshInstance3D = null
var _shaft_mat: ShaderMaterial = null
var _palm: MeshInstance3D = null
var _palm_from := Transform3D.IDENTITY
# 镜头 / 漫画帧（只有本机放招的人）
var _cine := false
var _cam: Node = null
var _c0 := Vector3.ZERO
var _side := Vector3.RIGHT
var _rt := 0.0                # 落掌后的真实时间
var _layer: CanvasLayer = null
var _rect: ColorRect = null
var _mm: ShaderMaterial = null
var _lab: Label = null
var _ui: Array = []
var _bar := 0.0
var _frames := 0
var _fov0 := 70.0             # 平时的视野（放开时回到它）
var _dim: MeshInstance3D = null
var _dim_mat: ShaderMaterial = null
var _pull_t := 0.0            # 下一拍往里收的空间波动


# ---------- 入口 ----------

## 本机放招。kit = 传承 kit（kit_inherit.gd 的子类，要有 player / hit_area / units / blast / trench / floor_y）；
## target_pos = 锁定的落点（敌人位置或面前的点，落在它正下方的地面上）；aw_col = 觉醒配色（赤金）
static func play(kit_: Node, target_pos: Vector3, aw_col: Color) -> Node:
	if not HeroFx.ok():
		return null
	var n: Node3D = (load("res://scripts/inherit/fozhang/rulai_palm.gd") as GDScript).new()
	n.set("kit", kit_)
	n.set("col", aw_col)
	var pl: Node = kit_.get("player") if is_instance_valid(kit_) else null
	var f := Vector3.ZERO
	if pl != null and is_instance_valid(pl):
		f = target_pos - (pl as Node3D).global_position
		f.y = 0.0
		if f.length_squared() < 0.25 and pl.get("air") != null:
			f = pl.get("air").call("_fwd")
	n.set("fwd", _flat(f))
	var gy := _ground(target_pos, pl)
	n.set("g", Vector3(target_pos.x, gy, target_pos.z))
	var gv: Variant = kit_.get("_gen") if is_instance_valid(kit_) else null
	if gv != null:
		n.set("_gen", int(gv))
	Vfx.root.add_child(n)
	return n


## 别人机器上的同一段画面（不判伤害、不挖坑、不切镜头）。fwd = 放招的人朝落点的方向（HeroFx.send 的 dir）
static func remote_play(target_pos: Vector3, fwd_: Vector3, aw_col: Color) -> Node:
	if not HeroFx.ok():
		return null
	var n: Node3D = (load("res://scripts/inherit/fozhang/rulai_palm.gd") as GDScript).new()
	n.set("remote", true)
	n.set("col", aw_col)
	n.set("fwd", _flat(fwd_))
	n.set("g", Vector3(target_pos.x, _ground(target_pos, null), target_pos.z))
	Vfx.root.add_child(n)
	return n


static func _flat(v: Vector3) -> Vector3:
	var f := Vector3(v.x, 0.0, v.z)
	return f.normalized() if f.length_squared() > 1e-5 else Vector3.FORWARD


## 地面高度：放招的人的镜头 floor_fn（kit.floor_y 同一个），没有就当前镜头的；都没有 = 原高度
static func _ground(p: Vector3, pl: Node) -> float:
	var fn: Callable = Callable()
	if pl != null and is_instance_valid(pl):
		var cam: Variant = pl.get("cam")
		if cam != null and is_instance_valid(cam) and cam.get("floor_fn") is Callable:
			fn = cam.get("floor_fn")
	if not fn.is_valid() and Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.is_inside_tree():
		var c := Vfx.root.get_viewport().get_camera_3d()
		for nd: Node in ([c, c.get_parent()] if c != null else []):
			if nd != null and nd.get("floor_fn") is Callable:
				fn = nd.get("floor_fn")
				break
	if fn.is_valid():
		var y := float(fn.call(p.x, p.z))
		if is_finite(y) and absf(y - p.y) < 60.0:
			return y
	return p.y


func _fy(p: Vector3) -> float:
	var pl: Node = kit.get("player") if is_instance_valid(kit) else null
	var y := _ground(p, pl)
	return y if absf(y - g.y) < 8.0 else g.y


# ---------- 搭场 ----------

func _ready() -> void:
	played += 1
	last = {"hits": -1, "impact_t": -1.0, "finished": false, "remote": remote, "frames": 0}
	global_position = g
	var right := Vector3.UP.cross(-fwd).normalized()      # 指尖朝放招的人（-fwd）
	_pb = Basis(right, Vector3.UP, -fwd)
	_side = fwd.cross(Vector3.UP).normalized()
	_build_clouds()
	_build_body()
	_build_mark()
	_build_dim()
	Sfx.play("ult", -4.0, 0.7)
	Sfx.play("quake", -8.0, 0.6)
	if not remote:
		_cine_begin()


## 法相：红火金刚整只换成赤金半透明材质（每个表面一份：两张贴图）
func _build_body() -> void:
	_body = MODEL.instantiate() as Node3D
	add_child(_body)
	_mats = _apply_body_mats(_body, col)
	var aps := _body.find_children("*", "AnimationPlayer", true, false)
	if not aps.is_empty():
		_ap = aps[0] as AnimationPlayer
		_ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		_ap.play(ANIM)
		_ap.seek(0.38, true)
	var sks := _body.find_children("*", "Skeleton3D", true, false)
	if not sks.is_empty():
		_sk = sks[0] as Skeleton3D
		_arm = _sk.find_bone(HAND_BONE)
		if _arm < 0:
			_arm = _sk.find_bone(ARM_BONE)
	var s := HEIGHT / MODEL_H
	# 根落在哪：让砸到底那一刻（动画 0.38 秒）的手正好在落点上方
	var bas := Basis.looking_at(-fwd, Vector3.UP) * Basis(Vector3.RIGHT, -LEAN)      # 模型脸朝 -Z：转成面朝放招的人，再往前倾
	var hand := Vector3(0.0, 0.0, -0.64)
	if _sk != null and _arm >= 0:
		hand = _sk.get_bone_global_pose(_arm).origin * 1.0
		hand = _sk.transform * hand      # 骨架在模型里的位置（缩放 0.01 那层在骨架上面）
		hand = _model_local(hand)
	var off := bas * (hand * s)
	off.y = 0.0
	_root0 = Vector3(-off.x, HOVER, -off.z)
	_body.transform = Transform3D(bas.scaled(Vector3.ONE * s), _root0 + Vector3.UP * DROP)
	if _ap != null:
		_ap.seek(0.0, true)


## 骨架坐标 → 模型根坐标（中间那几层节点的缩放 / 旋转）
func _model_local(p: Vector3) -> Vector3:
	if _sk == null:
		return p
	var xf := Transform3D.IDENTITY
	var n: Node = _sk.get_parent()
	while n != null and n != _body:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf * p


static func _apply_body_mats(root: Node, c: Color) -> Array:
	var out: Array = []
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s)
			var m := ShaderMaterial.new()
			m.shader = SH_BODY
			if src is BaseMaterial3D and (src as BaseMaterial3D).albedo_texture != null:
				m.set_shader_parameter("tex", (src as BaseMaterial3D).albedo_texture)
			m.set_shader_parameter("noise", NOISE)
			m.set_shader_parameter("lit", Color(c.r, c.g * 0.88, c.b * 0.6))
			m.set_shader_parameter("dark", SHADE)
			m.set_shader_parameter("rim_col", Color(1.0, 0.86, 0.5))
			m.set_shader_parameter("alpha", 0.0)
			# 2026-11-30 复审：原来 0.72 半透、无墨边 = 天上一尊琥珀色玻璃人（手册 §八）。照 R 法相（fz_faxiang）的配法：近乎实心 + 墨边 + 假方向光 + 一点经文
			m.set_shader_parameter("ink", 1.0)
			m.set_shader_parameter("ink_col", Color(0.16, 0.02, 0.0))
			m.set_shader_parameter("shade_k", 0.75)
			m.set_shader_parameter("sutra", 0.3)
			m.set_shader_parameter("rim_k", 0.35)
			mi.set_surface_override_material(s, m)
			out.append(m)
	return out


## 地上的掌影：贴着地形铺一张 17×17 的网格（新图里地面高低不平，平的一片会插进坡里 / 悬空）
func _build_mark() -> void:
	_mark_mat = ShaderMaterial.new()
	_mark_mat.shader = SH_MARK
	_mark_mat.set_shader_parameter("mask", MASK)
	_mark_mat.set_shader_parameter("edge_col", Color(1.0, col.g * 0.62, col.b * 0.4))      # 赤金偏红：沙地 / 金色地面上也读得出
	_mark_mat.set_shader_parameter("shade", Color(0.16, 0.04, 0.02))
	_mark_mat.render_priority = 1
	_mark = MeshInstance3D.new()
	_mark.mesh = _drape_mesh()
	_mark.material_override = _mark_mat
	_mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mark)
	_mark.transform = Transform3D(_pb, Vector3.ZERO)


func _drape_mesh() -> ArrayMesh:
	const N := 16
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hs: Array = []
	for j in N + 1:
		for i in N + 1:
			var x := lerpf(-MASK_EXT, MASK_EXT, float(i) / N)
			var z := lerpf(-MASK_EXT, MASK_EXT, float(j) / N)
			var w := g + _pb * Vector3(x, 0.0, z)
			hs.append(_fy(w) - g.y + 0.14)
	for j in N:
		for i in N:
			var q: Array = []
			for c: Vector2i in [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i + 1, j + 1), Vector2i(i, j + 1)]:
				var u := float(c.x) / N
				var v := float(c.y) / N
				q.append([Vector3(lerpf(-MASK_EXT, MASK_EXT, u), float(hs[c.y * (N + 1) + c.x]), lerpf(-MASK_EXT, MASK_EXT, v)), Vector2(u, v)])
			for k: int in [0, 1, 2, 0, 2, 3]:
				st.set_normal(Vector3.UP)
				st.set_uv(q[k][1])
				st.add_vertex(q[k][0])
	return st.commit()


## 云：一圈压扁的球（手机档少几团），从落点正上方往外拨开；云洞里一道很淡的光柱落到地上
func _build_clouds() -> void:
	_cloud_mat = ShaderMaterial.new()
	_cloud_mat.shader = SH_CLOUD
	_cloud_mat.set_shader_parameter("mode", 0)
	_cloud_mat.set_shader_parameter("under", col)
	_cloud_mat.set_shader_parameter("a", 0.0)
	var sm := SphereMesh.new()
	sm.radial_segments = 14
	sm.rings = 7
	var n := 9 if Vfx.lite else 14
	for i in n:
		var a := TAU * float(i) / float(n) + randf_range(-0.15, 0.15)
		var mi := MeshInstance3D.new()
		mi.mesh = sm
		mi.material_override = _cloud_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		var sz := randf_range(7.0, 10.0)
		mi.scale = Vector3(sz, sz * randf_range(0.3, 0.4), sz * randf_range(0.8, 1.1))
		mi.rotation.y = randf() * TAU
		var r0 := randf_range(2.0, 6.0)
		var r1 := randf_range(13.0, 19.0)
		var h := SKY_H + randf_range(-2.0, 2.5)
		_clouds.append([mi, a, r0, r1, h, false])
	# 脚下一团祥云（跟着法相降下来，底面映一点金）
	for i in (4 if Vfx.lite else 6):
		var a2 := TAU * float(i) / (4.0 if Vfx.lite else 6.0)
		var mi2 := MeshInstance3D.new()
		mi2.mesh = sm
		mi2.material_override = _cloud_mat
		mi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi2)
		var sz2 := randf_range(4.0, 5.5)
		mi2.scale = Vector3(sz2, sz2 * 0.38, sz2 * 0.9)
		mi2.rotation.y = randf() * TAU
		_clouds.append([mi2, a2, randf_range(1.5, 3.5), 0.0, randf_range(-0.4, 0.6), true])
	_shaft_mat = ShaderMaterial.new()
	_shaft_mat.shader = SH_CLOUD
	_shaft_mat.set_shader_parameter("mode", 1)
	_shaft_mat.set_shader_parameter("under", col.lerp(Color(1.0, 0.95, 0.8), 0.3))
	_shaft_mat.set_shader_parameter("a", 0.0)
	var cm := CylinderMesh.new()
	cm.top_radius = 10.5
	cm.bottom_radius = R
	cm.height = 1.0
	cm.cap_top = false
	cm.cap_bottom = false
	cm.radial_segments = 28
	cm.rings = 1
	_shaft = MeshInstance3D.new()
	_shaft.mesh = cm
	_shaft.material_override = _shaft_mat
	_shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shaft)
	_shaft.transform = Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, SKY_H + 6.0, 1.0)), Vector3.UP * (SKY_H + 6.0) * 0.5)


## 天色一暗：以落点为心的一个大球（从里面看是背面；不写深度、照常做深度测试 → 只盖住比它远的天空 / 远景）
func _build_dim() -> void:
	_dim_mat = FzFx.fx_mat(3, true, 0.0)
	_dim_mat.set_shader_parameter("col", Color(0.05, 0.025, 0.02))
	_dim_mat.render_priority = -100
	var sm := SphereMesh.new()
	sm.radius = DIM_R
	sm.height = DIM_R * 2.0
	sm.radial_segments = 24
	sm.rings = 12
	_dim = MeshInstance3D.new()
	_dim.mesh = sm
	_dim.material_override = _dim_mat
	_dim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dim.extra_cull_margin = DIM_R
	add_child(_dim)


## 落掌前的压迫：天色压暗、掌影越压越大、往里收的空间波动越来越密、屏幕扭曲越来越强
func _tick_press(dt: float) -> void:
	if _dim_mat != null:
		var a := 0.0
		if not _hit:
			a = DIM_A * _ease(_t / T_HIT)
		else:
			a = DIM_A * (1.0 - clampf((_t - T_HIT - 0.25) / 0.6, 0.0, 1.0))
		_dim_mat.set_shader_parameter("alpha", a)
		if _hit and a <= 0.0 and is_instance_valid(_dim):
			_dim.queue_free()
			_dim = null
			_dim_mat = null
	if _hit:
		return
	var u := clampf(_t / T_HIT, 0.0, 1.0)
	if is_instance_valid(_mark):
		_mark.scale = Vector3.ONE * lerpf(0.55, 1.0, _ease(u))
	FzFx.warp(g + Vector3.UP * 2.0, lerpf(0.006, 0.03, u * u))
	_pull_t -= dt
	if _pull_t <= 0.0 and u > 0.1:
		_pull_t = lerpf(0.3, 0.1, u) * (1.6 if Vfx.lite else 1.0)
		QiFx.wave(g + Vector3.UP * 0.3, lerpf(14.0, 10.0, u), col, 0.32, true, lerpf(0.04, 0.09, u))
		if u > 0.55 and not Vfx.lite:
			CgFx.ring_warp(g + Vector3.UP * (2.0 + 6.0 * u), Vector3.UP, lerpf(8.0, 5.0, u), col, 0.3, 0.05)


## 方块搭的巨掌（掌心朝下：y = 0 是掌面，指尖朝 +Z），一块一块分开、指节留缝；缓存在 Vfx.root 的 meta 上
static func palm_mesh() -> ArrayMesh:
	var c := HeroFx._cached("rulai_palm")
	if c != null:
		return c
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var th := 1.3
	HeroFx.add_box(st, Vector3(PALM[0], th * 0.5, PALM[1]), Vector3(PALM[2], th, PALM[3]))
	HeroFx.add_box(st, Vector3(PALM[0], th * 0.5, PALM[1] - PALM[3] * 0.5 - 0.9), Vector3(PALM[2] * 0.7, th * 0.9, 1.8), Basis.IDENTITY, Color(0.85, 0.85, 0.85))   # 腕
	for f: Array in FINGERS:
		var fx: float = f[0]
		var fl: float = f[1]
		var fw: float = f[2]
		var seg := [0.42, 0.33, 0.25]
		var z := F0
		for k in 3:
			var l: float = fl * float(seg[k]) - 0.12
			HeroFx.add_box(st, Vector3(fx, th * (0.45 - 0.05 * k), z + l * 0.5), Vector3(fw, th * (0.9 - 0.1 * k), l), Basis.IDENTITY, Color.WHITE if k < 2 else Color(0.9, 0.9, 0.9))
			z += l + 0.12
	var td := Vector3(THUMB[2], 0.0, THUMB[3]).normalized()
	var tb := Basis(Vector3.UP, atan2(td.x, td.z))
	var tl: float = THUMB[4]
	for k in 2:
		var l2 := tl * (0.55 if k == 0 else 0.45) - 0.1
		var p := Vector3(THUMB[0], 0.0, THUMB[1]) + td * (l2 * 0.5 + (0.0 if k == 0 else tl * 0.55))
		HeroFx.add_box(st, p + Vector3.UP * th * 0.45, Vector3(THUMB[5], th * 0.85, l2), tb, Color(0.92, 0.92, 0.92))
	return HeroFx._keep("rulai_palm", st.commit())


func _palm_spawn() -> void:
	_palm = MeshInstance3D.new()
	_palm.mesh = null      # 2026-12-01「都改成幽灵佛掌」：方块巨掌不画了，只留下面那枚发光的掌印（同一套掌形，按方块掌的位置 / 朝向摆）
	var FzFxS: GDScript = load("res://scripts/inherit/fozhang/fz_fx.gd")
	var pr := MeshInstance3D.new()
	pr.mesh = FzFxS.call("quad")
	var pm: ShaderMaterial = FzFxS.call("print_mat", col.g < 0.6, 0.0)
	pm.set_shader_parameter("glow", 0.6)
	pm.set_shader_parameter("fill", 0.9)
	pm.set_shader_parameter("halo", 0.7)
	pr.material_override = pm
	pr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pr.transform = Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0)).scaled(Vector3.ONE * 19.2), Vector3(0, -0.06, 0))
	_palm.add_child(pr)
	_palm.set_meta("print", pm)
	var bm := HeroFx.block_mat(Color.WHITE.lerp(col, 0.75), 0.0)
	bm.next_pass = HeroFx.outline_mat(Color(SHADE.r, SHADE.g, SHADE.b), 0.0, 0.12)
	_palm.material_override = bm
	_palm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_palm)
	_palm_from = _hand_xf()
	_palm.transform = _palm_from


## 巨掌跟着法相那只手：位置 = 手（前臂末端往外一截），朝向 = 掌心朝下、指尖朝放招的人，微微翘起
func _hand_xf() -> Transform3D:
	var p := Vector3.UP * (HOVER + 12.0)
	if _sk != null and _arm >= 0 and is_instance_valid(_body):
		var b := _sk.global_transform * _sk.get_bone_global_pose(_arm)
		p = to_local(b.origin)
	return Transform3D(_pb * Basis(Vector3.RIGHT, -0.55), p)


# ---------- 每帧 ----------

func _process(dt: float) -> void:
	if _done:
		return
	var cd := Combat.cdt(dt)
	_t += cd
	if _hit:
		_rt += dt
	_tick_clouds()
	_tick_body()
	_tick_mark()
	_tick_palm()
	_tick_press(cd)
	if not _hit and _t >= T_HIT:
		_impact()
	if _cine:
		_cine_tick(dt)
	if _t >= T_END and (not _cine or _rt >= FRAME + HOLD + RELEASE):
		_finish()


static func _ease(u: float) -> float:
	u = clampf(u, 0.0, 1.0)
	return 1.0 - (1.0 - u) * (1.0 - u)


func _tick_clouds() -> void:
	var part := _ease(_t / 0.75)
	var close := clampf((_t - 1.9) / 0.7, 0.0, 1.0)
	var a := clampf(_t / 0.25, 0.0, 1.0) * (1.0 - close) * 0.7
	_cloud_mat.set_shader_parameter("a", a)
	var cx := Vector3(_root0.x, 0.0, _root0.z)      # 云圈的圆心在法相身下（它从云里压出来）
	var feet := _body.position if is_instance_valid(_body) else _root0
	for c: Array in _clouds:
		var mi: MeshInstance3D = c[0]
		if not is_instance_valid(mi):
			continue
		var ang: float = c[1] + _t * 0.05
		if bool(c[5]):
			var r2 := float(c[2]) + close * 2.0
			mi.position = feet + Vector3(cos(ang) * r2, float(c[4]) - 0.6, sin(ang) * r2)
			continue
		var r := lerpf(float(c[2]), float(c[3]), part) - close * 3.0
		mi.position = cx + Vector3(cos(ang) * r, float(c[4]) + close * 2.0, sin(ang) * r)
	var sa := clampf((_t - 0.25) / 0.5, 0.0, 1.0) * (1.0 - clampf((_t - 1.4) / 0.9, 0.0, 1.0))
	_shaft_mat.set_shader_parameter("a", sa * 0.32)


func _tick_body() -> void:
	if not is_instance_valid(_body):
		return
	# 降下来（0 ~ 0.7 秒）→ 落掌后停住 → 1.6 秒起往上飘、从脚往头烧掉
	var down := _ease(_t / 0.7)
	var up := clampf((_t - 1.6) / 0.9, 0.0, 1.0)
	_body.position = _root0 + Vector3.UP * (DROP * (1.0 - down) + up * up * 5.0)
	var a := clampf(_t / 0.45, 0.0, 1.0) * 0.94
	var fl := maxf(0.0, 1.0 - absf(_t - T_HIT) / 0.25) if _t >= T_HIT - 0.05 else 0.0
	var y0 := global_position.y + _body.position.y - 1.0
	for m: ShaderMaterial in _mats:
		m.set_shader_parameter("alpha", a)
		m.set_shader_parameter("dissolve", up)
		m.set_shader_parameter("y0", y0)
		m.set_shader_parameter("y1", y0 + HEIGHT + 2.0)
		m.set_shader_parameter("flash", fl)
	if _ap != null:
		_ap.seek(_anim_t(_t), true)
	if up >= 1.0:
		_body.visible = false


## 真实时刻 → 动画时刻：0.25 秒前站着；0.25 ~ 0.85 慢慢把手抡到头顶（原动画 0 ~ 0.29）；0.85 ~ 1.0 一下砸到底（0.29 ~ 0.4）；
## 之后压着（0.4 ~ 0.8）；1.7 秒起收手
func _anim_t(t: float) -> float:
	if t < 0.25:
		return 0.0
	if t < 0.85:
		return lerpf(0.0, 0.29, _ease((t - 0.25) / 0.6))
	if t < T_HIT:
		var u := (t - 0.85) / (T_HIT - 0.85)
		return lerpf(0.29, 0.4, u * u)
	if t < 1.7:
		return lerpf(0.4, 0.8, (t - T_HIT) / 0.7)
	return lerpf(0.8, 1.25, clampf((t - 1.7) / 0.8, 0.0, 1.0))


func _tick_mark() -> void:
	if _mark_mat == null:
		return
	var k := clampf(_t / T_HIT, 0.0, 1.0)
	_mark_mat.set_shader_parameter("k", k * k)
	_mark_mat.set_shader_parameter("shade", Color(0.16, 0.04, 0.02).lerp(Color(0.04, 0.0, 0.0), k))
	_mark_mat.set_shader_parameter("ring_k", (0.35 + 0.65 * k) * (1.0 if _t < T_HIT else 0.0))
	var fade := 1.0 - clampf((_t - T_HIT - 0.15) / 0.5, 0.0, 1.0)
	_mark_mat.set_shader_parameter("fade", clampf(_t / 0.15, 0.0, 1.0) * fade)
	if fade <= 0.0 and is_instance_valid(_mark):
		_mark.queue_free()
		_mark = null
		_mark_mat = null


func _tick_palm() -> void:
	if _palm == null and _t >= 0.8 and _t < T_HIT + 0.6:
		_palm_spawn()
	if _palm == null or not is_instance_valid(_palm):
		return
	var bm := _palm.material_override as StandardMaterial3D
	var land := Transform3D(_pb, Vector3.UP * 0.1)
	var a := 0.55
	if _t < 0.85:
		# 跟着手抡上去，从小长大
		var u := _ease((_t - 0.8) / 0.05)
		var hx := _hand_xf()
		_palm.transform = Transform3D(hx.basis.scaled(Vector3.ONE * lerpf(0.35, 0.55, u)), hx.origin)
		_palm_from = _palm.transform
		a *= u
	elif _t < T_HIT:
		# 一下拍下来：从手上（还翘着）放平、长到原大，越拍越快
		var u := (_t - 0.85) / (T_HIT - 0.85)
		u = u * u
		var b0 := _palm_from.basis.orthonormalized().get_rotation_quaternion()
		var b1 := land.basis.get_rotation_quaternion()
		var sc := lerpf(_palm_from.basis.get_scale().x, 1.0, u)
		_palm.transform = Transform3D(Basis(b0.slerp(b1, u)).scaled(Vector3.ONE * sc), _palm_from.origin.lerp(land.origin, u))
	else:
		# 压在坑里停一下，再往上散
		var v := clampf((_t - T_HIT - 0.35) / 0.5, 0.0, 1.0)
		_palm.transform = Transform3D(_pb.scaled(Vector3.ONE * (1.0 + v * 0.12)), land.origin + Vector3.UP * (v * v * 4.0))
		a *= 1.0 - v
		if v >= 1.0:
			_palm.queue_free()
			_palm = null
			return
	bm.albedo_color.a = a
	if _palm.has_meta("print"):
		(_palm.get_meta("print") as ShaderMaterial).set_shader_parameter("alpha", clampf(a * 1.75, 0.0, 1.0))
	if bm.next_pass is StandardMaterial3D:
		(bm.next_pass as StandardMaterial3D).albedo_color.a = a * 0.9


# ---------- 落掌 ----------

func _impact() -> void:
	_hit = true
	last["impact_t"] = _t
	var kv := is_instance_valid(kit) and not remote
	if kv and _gen >= 0 and kit.get("_gen") != null and int(kit.get("_gen")) != _gen:
		kv = false      # 传承已经结束 / 换过一轮：只放画面
	if kv:
		var info := {"dmg": float(kit.call("units", DMG)), "kb": 30.0, "stun": 1.3, "launch": "down", "heavy": true, "brk": true, "ranged": true}
		hits = int(kit.call("hit_area", g + Vector3.UP * 1.0, R, info))
		last["hits"] = hits
		_dig()
	impact_fx(g, fwd, col)
	if is_instance_valid(_palm):
		_palm.transform = Transform3D(_pb, Vector3.UP * 0.1)
	if kv:
		var pl: Node = kit.get("player")
		var cam: Variant = pl.get("cam") if pl != null else null
		if cam != null and is_instance_valid(cam):
			cam.call("slam", 1.4)
			cam.call("add_trauma", 0.7)
		if _cine:
			Combat.hitstop(FRAME, 0.0)
		else:
			Combat.hitstop(0.12)
	Sfx.play("fist_boom", 3.0, 0.55)
	Sfx.play("quake", 0.0, 0.75)
	Sfx.play("rock_break", -2.0, 0.8)


## 五指形大坑：掌心一个大爆点 + 五道张开的指沟（场景破坏走 kit 的 blast / trench：新图里真挖、别的图只叠表现；联机由 destruct.gd 同步）。
## 新图的地形格子 2 米一格：照掌影那样并排的五指（中心距 2 米）挖出来会并成一整片，所以坑里的五指是从掌心往外张开的五道沟
## （拇指斜出去，四指扇形散开，指尖之间隔开一格以上），从上往下看是一只张开的巨掌按出来的印子
const DIG_FINGERS := [[-86.0, 3.0, 8.4], [-42.0, 3.4, 9.8], [-14.0, 3.6, 10.6], [14.0, 3.6, 10.2], [42.0, 3.4, 9.0]]   # 角度（偏离指尖方向，拇指一侧为负）, 起, 止（离掌心多远）


func _dig() -> void:
	var pc := g + fwd * 2.2       # 掌心（掌影的掌心在落点靠法相那一侧）
	kit.call("blast", Vector3(pc.x, _fy(pc) + 0.2, pc.z), 4.6, 2.4, Vector3.DOWN)
	for f: Array in DIG_FINGERS:
		var d := Basis(Vector3.UP, deg_to_rad(float(f[0]))) * (-fwd)
		var a := pc + d * float(f[1])
		var b := pc + d * float(f[2])
		kit.call("trench", Vector3(a.x, _fy(a) + 0.3, a.z), Vector3(b.x, _fy(b) + 0.3, b.z), 3.4, 2.4)


## 落掌的画面（本机 / 远端同一份）：冲击波、地面气浪、两圈拱起的石块、碎石、扬尘，指沟里冒一线金光
static func impact_fx(gp: Vector3, f: Vector3, c: Color) -> void:
	if not HeroFx.ok():
		return
	var pb := Basis(Vector3.UP.cross(-f).normalized(), Vector3.UP, -f)
	Vfx.shockwave(gp + Vector3.UP * 0.6, Vector3.UP, c, 2.2)
	QiFx.wave(gp + Vector3.UP * 0.3, 14.0, c, 0.7, false, 0.06)
	Vfx.crater(gp, 1.5)
	HeroFx.block_ring(gp, 5.5, ROCK, 12, 0.8, 2.0, 0.5)
	HeroFx.block_ring(gp, 9.5, ROCK, 18 if not Vfx.lite else 10, 0.6, 1.4, 0.35)
	Vfx.debris(gp + Vector3.UP * 0.5, Vector3.UP, ROCK, 16 if Vfx.lite else 30, 13.0, 2.0)
	Vfx.dust(gp, 14 if Vfx.lite else 26, 9.0, 2.2)
	# 全场一圈空间波动往外推：平躺的一大圈（45 米）+ 立着的一圈 + 再一拍
	QiFx.wave(gp + Vector3.UP * 0.5, 45.0, c, 1.1, false, 0.09)
	CgFx.ring_warp(gp + Vector3.UP * 2.5, Vector3.UP, 26.0, c, 0.8, 0.07)
	FzFx.later(0.18, QiFx.wave.bind(gp + Vector3.UP * 1.5, 32.0, c, 0.9, false, 0.06))
	if not Vfx.lite:
		Vfx.space_crack(gp + Vector3.UP * 3.0, c, 3.6, 6, 0.6, 0.45)
	var edge := Color.WHITE.lerp(c, 0.4)
	for fg: Array in FINGERS:
		var tip := gp + pb * Vector3(float(fg[0]), 0.4, F0 + float(fg[1]))
		Vfx.line_sparks(tip, (pb * Vector3(0.0, 0.6, 1.0)).normalized(), edge, 4 if Vfx.lite else 8, 12.0, 25.0, 0.4)


# ---------- 镜头 / 漫画帧（只有本机放招的人）----------

func _cine_begin() -> void:
	if not is_instance_valid(kit) or not AwakenCine.enabled or DisplayServer.get_name() == "headless":
		return
	var pl: Node = kit.get("player")
	if pl == null or not is_instance_valid(pl):
		return
	_cam = pl.get("cam")
	if _cam == null or not is_instance_valid(_cam) or _cam.get("cine_k") == null:
		_cam = null
		return
	_c0 = (pl as Node3D).global_position + Vector3.UP * 1.0
	var c3 := get_viewport().get_camera_3d()
	if c3 != null:
		_fov0 = c3.fov
	_cine = true
	_layer = CanvasLayer.new()
	_layer.layer = 30
	add_child(_layer)
	_mm = ShaderMaterial.new()
	_mm.shader = MANGA
	_mm.set_shader_parameter("sil", 0.0)
	_rect = ColorRect.new()
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.material = _mm
	_rect.visible = false
	_layer.add_child(_rect)
	_lab = Label.new()
	_lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lab.visible = false
	_lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lab.add_theme_font_override("font", UiStyle.brush())
	_layer.add_child(_lab)
	_ui = AwakenCine.ui_hide(get_tree())


## 机位：落掌前在放招的人侧后方高处，把法相和地上的掌影一起框进来（视线从法相胸口慢慢压到掌影）；
## 落掌：落点侧面偏高的全景 + 反白冲击帧 + 题字；之后彩色停一下看坑，再混回跟随机位
func _cine_tick(dt: float) -> void:
	if _cam == null or not is_instance_valid(_cam):
		_cine_end()
		return
	var vs := get_viewport().get_visible_rect().size
	var d := g - _c0
	d.y = 0.0
	var dist := clampf(d.length(), 6.0, 40.0)
	var eye := Vector3.ZERO
	var look := g
	var fov := 58.0
	var ck := 1.0
	var k := 0.0
	var title := false
	if not _hit:
		var u := _ease(_t / T_HIT)
		eye = _c0 - fwd * lerpf(11.0, 9.0, u) + _side * lerpf(8.0, 9.0, u) + Vector3.UP * lerpf(2.5, 4.0, u)
		var top := g + fwd * 4.0 + Vector3.UP * (HOVER + HEIGHT * 0.5)
		look = top.lerp(g + Vector3.UP * 5.0, u * u * 0.8)
		fov = lerpf(66.0, 62.0, u) - clampf(dist - 16.0, 0.0, 24.0) * 0.6
		_bar = move_toward(_bar, BAR, dt / 0.15 * BAR)
	else:
		var e0 := g + _side * (R + 9.0) - fwd * 8.0 + Vector3.UP * 9.0
		look = g + Vector3.UP * 2.5
		if _rt < FRAME:
			eye = e0
			fov = 72.0
			k = 1.0
			title = true
			_frames += 1
		elif _rt < FRAME + HOLD:
			var u2 := _ease((_rt - FRAME) / HOLD)
			eye = e0 + (e0 - g).normalized() * 2.0 * u2
			fov = lerpf(70.0, 72.0, u2)
			title = true
		else:
			var u3 := _ease((_rt - FRAME - HOLD) / RELEASE)
			var e1 := e0 + (e0 - g).normalized() * 2.0
			eye = e1 + (e1 - g).normalized() * 2.0 * u3
			fov = lerpf(72.0, _fov0, u3)
			ck = 1.0 - u3
			_bar = move_toward(_bar, 0.0, dt / 0.3 * BAR)
			title = _rt < FRAME + HOLD + 0.2
	eye = _fit(look, eye)
	var f := look - eye
	var up := Vector3.UP if absf(f.normalized().dot(Vector3.UP)) < 0.97 else Vector3.BACK
	_cam.set("cine_xf", Transform3D(Basis.looking_at(f, up), eye))
	_cam.set("cine_fov", fov)
	_cam.set("cine_k", ck)
	_mm.set_shader_parameter("k", k)
	_mm.set_shader_parameter("invert", k)
	_mm.set_shader_parameter("lines", k)
	_mm.set_shader_parameter("seed", 23.0)
	_mm.set_shader_parameter("aspect", vs.x / maxf(vs.y, 1.0))
	_mm.set_shader_parameter("bars", _bar)
	_mm.set_shader_parameter("dim", 0.0)
	var cp := Vector2(0.5, 0.55)
	if k > 0.0:
		var cam3 := get_viewport().get_camera_3d()
		if cam3 != null and not cam3.is_position_behind(g):
			cp = (cam3.unproject_position(g + Vector3.UP * 1.0) / vs).clamp(Vector2(0.15, 0.15), Vector2(0.85, 0.85))
	_mm.set_shader_parameter("center", cp)
	_rect.visible = k > 0.001 or _bar > 0.001
	_title(title, vs, k > 0.5)
	if _rt >= FRAME + HOLD + RELEASE:
		_cine_end()


## 从 look 往机位看过去，中间有东西挡着就把机位收到挡住的地方前面一点
func _fit(look: Vector3, eye: Vector3) -> Vector3:
	var w := get_world_3d()
	if w == null:
		return eye
	var q := PhysicsRayQueryParameters3D.create(look, eye)
	var hit := w.direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return eye
	var p: Vector3 = hit["position"]
	return look + (p - look) * 0.88


## 题字：竖排「如来神掌」（同神龙降世 / 觉醒演出），放在画面右侧
func _title(on: bool, vs: Vector2, inverted: bool) -> void:
	if not on:
		_lab.visible = false
		return
	var text := "如来神掌"
	var fs := int(vs.y * minf(0.2, 0.74 / float(text.length())))
	if not _lab.visible:
		_lab.text = "\n".join(text.split(""))
		_lab.add_theme_font_size_override("font_size", fs)
		_lab.add_theme_constant_override("line_spacing", -int(float(fs) * 0.16))
		_lab.add_theme_constant_override("outline_size", maxi(int(float(fs) * 0.16), 6))
		_lab.size = Vector2(float(fs) * 1.6, vs.y)
		_lab.visible = true
	_lab.position = Vector2(vs.x * 0.78 - float(fs) * 0.8, 0.0)
	var ink := Color(0.04, 0.04, 0.05)
	var fg := Color.WHITE if inverted else Color.WHITE.lerp(col, 0.6)
	var bg := ink
	var a := 1.0
	if _rt > FRAME + HOLD:
		a = clampf(1.0 - (_rt - FRAME - HOLD) / 0.2, 0.0, 1.0)
	_lab.add_theme_color_override("font_color", Color(fg, a))
	_lab.add_theme_color_override("font_outline_color", Color(bg, a))


func _cine_end() -> void:
	if not _cine:
		return
	_cine = false
	last["frames"] = _frames
	AwakenCine.ui_restore(_ui)
	if _cam != null and is_instance_valid(_cam):
		_cam.set("cine_k", 0.0)
	if is_instance_valid(_layer):
		_layer.queue_free()
	_layer = null


# ---------- 收尾 ----------

func _finish() -> void:
	if _done:
		return
	_done = true
	_cine_end()
	last["finished"] = true
	finished.emit()
	queue_free()


func _exit_tree() -> void:
	# 被提前收掉（换图 / 场景释放）：界面还回去、镜头放开，finished 照发（kit 那边别一直等）
	if not _done:
		_done = true
		_cine_end()
		last["finished"] = true
		finished.emit()


# ---------- 预热 ----------

## 交出一组节点（法相两种贴图的材质 / 掌影 / 云 / 光柱 / 巨掌各一份），调用方摆到镜头前画一帧，编好着色器（hero_fx.warm 的写法）
static func warm_nodes() -> Array:
	var out: Array = []
	var body := MODEL.instantiate() as Node3D
	_apply_body_mats(body, Color(1.0, 0.7, 0.28))
	for mi: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var sm := mi.get_surface_override_material(s) as ShaderMaterial
			if sm != null:
				sm.set_shader_parameter("alpha", 0.3)
				sm.set_shader_parameter("dissolve", 0.3)      # 烧口那一支也编进去
				sm.set_shader_parameter("y1", 1.0)
	body.scale = Vector3.ONE * 0.2
	out.append(body)
	var q := QuadMesh.new()
	q.size = Vector2(0.4, 0.4)
	q.orientation = PlaneMesh.FACE_Y
	var mm := ShaderMaterial.new()
	mm.shader = SH_MARK
	mm.set_shader_parameter("mask", MASK)
	mm.set_shader_parameter("k", 1.0)
	mm.set_shader_parameter("ring_k", 1.0)
	mm.render_priority = 1
	for i in 2:
		var cm := ShaderMaterial.new()
		cm.shader = SH_CLOUD
		cm.set_shader_parameter("mode", i)
		cm.set_shader_parameter("a", 0.3)
		var mi2 := MeshInstance3D.new()
		mi2.mesh = SphereMesh.new() if i == 0 else CylinderMesh.new()
		mi2.material_override = cm
		mi2.scale = Vector3.ONE * 0.2
		out.append(mi2)
	var mk := MeshInstance3D.new()
	mk.mesh = q
	mk.material_override = mm
	out.append(mk)
	var dm := MeshInstance3D.new()
	dm.mesh = QuadMesh.new()
	var dmm := FzFx.fx_mat(3, true, 0.2)
	dm.material_override = dmm
	dm.scale = Vector3.ONE * 0.2
	out.append(dm)
	var pm := MeshInstance3D.new()
	pm.mesh = palm_mesh()
	var bm := HeroFx.block_mat(Color(1.0, 0.85, 0.6), 0.5)
	bm.next_pass = HeroFx.outline_mat(Color(SHADE.r, SHADE.g, SHADE.b), 0.5, 0.12)
	pm.material_override = bm
	pm.scale = Vector3.ONE * 0.03
	out.append(pm)
	return out
