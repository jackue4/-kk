extends RefCounted
## boss_kit 特效库（2026-12-09 从涩谷 Boss 的 cb_fx.gd 抽出来；说明 _tasks/boss_kit/README.md）。
## 手法照负责人给的 Relink 视频（天降光柱 + 硬边预警圈、地面裂开透光、扩散的巨环、花瓣火团），画法走项目的动漫硬边风：
## 色阶硬切 + 墨线、镂空不半透明（着色器在 shaders/boss_kit/）。
## · 颜色走调色板：setup(父节点, {"core", "body", "deep", "ink", "hot"}) —— 下一个 Boss 换一套颜色就是另一种属性的特效；
## · 所有节点挂在 root 下（Boss 建、Boss 删掉一起没），动画按战斗时间走（Combat.cdt：顿帧时一起停）；
## · 同一时间只有一场 Boss 战（root / 调色板是静态的）。
## 12-09 第二版：「发出来的波是一个椭圆形，不是圆柱的效果，圆柱波的特效也不好看」→ wave() 改成有体积的圆柱波（判定带 + 速度线 + 两侧白边 +
## 内壁压暗 + 贴地一圈），横扫的预警换成立体预警筒 warn_cyl() + 刀幕 sweep()，光柱 beam() 换成五档芯 + 外圈往下流的速度线，晶体压深 + 墨描边。
## 12-10 PF-51c：特效节点、网格节点、材质走复用池（见下面「池」一节），不再每次新建、用完 queue_free。外观、时长、数量、判定都不变。
## 命令行 --pf51c-baseline = 回到改前（每次新建、到点删），对照测量用。
## 故意不写 class_name：const BkFx := preload("res://scripts/boss_kit/bk_fx.gd")。

# 共享参数解析结果，避免各入口在组合对照时选到不同路径。
const PerfFlags := preload("res://scripts/perf_flags.gd")
const Combat := preload("res://scripts/combat.gd")
const Threat := preload("res://scripts/boss_aid/ba_threat.gd")      # 2026-12-15 BA-01 助战的 AI 照着预警圈躲
const ComicHit := preload("res://scripts/comic_hit.gd")
const SH_TELE := preload("res://shaders/boss_kit/bk_tele.gdshader")
const SH_CYL := preload("res://shaders/boss_kit/bk_cyl.gdshader")
const SH_GRING := preload("res://shaders/boss_kit/bk_gring.gdshader")
const SH_WARN := preload("res://shaders/boss_kit/bk_warn.gdshader")
const SH_SWEEP := preload("res://shaders/boss_kit/bk_sweep.gdshader")
const SH_BEAM := preload("res://shaders/boss_kit/bk_beam.gdshader")
const SH_CRACK := preload("res://shaders/boss_kit/bk_crack.gdshader")
const SH_CRYSTAL := preload("res://shaders/boss_kit/bk_crystal.gdshader")
const SH_HULL := preload("res://shaders/boss_kit/bk_hull.gdshader")
const SH_RIFT := preload("res://shaders/boss_kit/bk_rift.gdshader")
const SH_PETAL := preload("res://shaders/boss_kit/bk_petal.gdshader")

## 默认调色板（晶渊巨像的品红 / 紫）
const PAL_DEFAULT := {
	"core": Color(1.0, 0.95, 0.99),      # 白芯
	"body": Color(1.0, 0.22, 0.72),      # 本色
	"deep": Color(0.58, 0.28, 1.0),      # 暗部 / 梢
	"ink": Color(0.16, 0.04, 0.22),      # 墨线
	"hot": Color(1.0, 0.95, 0.98),       # 预警的前沿 / 呼吸
	"c_lit": Color(1.0, 0.42, 0.85),     # 晶体三档
	"c_mid": Color(0.76, 0.13, 0.6),
	"c_dark": Color(0.3, 0.07, 0.44),
}

static var root: Node3D = null
static var pal: Dictionary = PAL_DEFAULT.duplicate()
static var lite := false                 # 手机档：少画速度线 / 不套晶体描边 / 少踢碎块
static var _tube_m: ArrayMesh = null
static var _crystal_m: ArrayMesh = null
static var _plane_m: PlaneMesh = null
static var _quad_m: QuadMesh = null
## PF-51c 统计（探针按帧取差）：bk_fx 自己 new 了多少节点（Fx / MeshInstance3D / Node3D）、多少 ShaderMaterial
static var made_nodes := 0
static var made_mats := 0
static var _uni: Dictionary = {}         # 着色器 -> 它的 uniform 名单（复位材质用）
static var _shard_m: ShaderMaterial = null   # 碎晶共用材质（参数整段不变）；换 Boss（setup）时按新调色板重建
static var _bolt_m: Array = []               # 晶矢共用的 [头, 尾] 材质（参数整段不变）；同上


# PF-124：普通档和轻量档分别留两倍 / 一倍原碎晶空闲上限。峰值超过槽数时沿用原池，不能抢走尚未消失的画面。
static var _ring: _ShardRing
# 总开关与单项对照需共用PF-124 的取值。
static var _shard_baseline := PerfFlags.baseline("PF-124")
# 修复会改变贴地圈的高度和退场效果，未确认观感前维持旧版，供同机位对照。
static var _ground_fix := OS.get_cmdline_user_args().has("--pf124-ground-ring")


# 碎晶同材质、同寿命，按出生顺序回收即可。CPU 环形槽无需搬移，GPU 可见段从零连续写入，避免空洞被重复绘制。
class _ShardRing extends MultiMeshInstance3D:
	var head := 0
	var active := 0
	var high := 0
	var reused := 0
	var overflow := 0
	var emitted := 0
	var positions := PackedVector3Array()
	var velocities := PackedVector3Array()
	var spins := PackedVector3Array()
	var angles := PackedVector3Array()
	var sizes := PackedFloat32Array()
	var ages := PackedFloat64Array()

	func reserve(capacity: int) -> void:
		positions.resize(capacity)
		velocities.resize(capacity)
		spins.resize(capacity)
		angles.resize(capacity)
		sizes.resize(capacity)
		ages.resize(capacity)
		set_process(false)

	func push_shard(at: Vector3, velocity: Vector3, spin: Vector3, size: float) -> bool:
		var capacity := sizes.size()
		if active >= capacity:
			overflow += 1
			return false
		var idx := (head + active) % capacity
		positions[idx] = at
		velocities[idx] = velocity
		spins[idx] = spin
		angles[idx] = Vector3.ZERO
		sizes[idx] = size
		ages[idx] = 0.0
		# 与原 _go 一致，出生时变换为单位基，第一次战斗步再应用翻滚和缩放。
		multimesh.set_instance_transform(active, Transform3D(Basis.IDENTITY, at))
		if active == 0:
			set_process(true)
		active += 1
		high = maxi(active, high)
		if emitted >= capacity:
			reused += 1
		emitted += 1
		return true

	func _process(dt: float) -> void:
		# 碎晶随战斗顿帧停止，世界平移则由父特效根统一带走，不能在此再加一遍偏移。
		var step := Combat.cdt(dt)
		if step <= 0.0:
			return
		var n := 0
		var cap := sizes.size()
		for j in active:
			var idx := (head + j) % cap
			var age := ages[idx] + step
			if age >= 1.0:
				continue
			ages[idx] = age
			var v := velocities[idx]
			v.y -= 30.0 * step
			velocities[idx] = v
			positions[idx] += v * step
			angles[idx] += spins[idx] * step
			var s := sizes[idx] * clampf((1.0 - age) / 0.4, 0.0, 1.0)
			var basis3 := Basis.from_euler(angles[idx]).scaled_local(Vector3(s, s * 1.6, s))
			multimesh.set_instance_transform(n, Transform3D(basis3, positions[idx]))
			n += 1
		if n != active:
			head = (head + active - n) % cap
			active = n
			multimesh.visible_instance_count = n
			if n == 0:
				set_process(false)


## 一个按战斗时间跑的特效节点：每帧调 tick(node, t, dt)，到 life 秒自己结束（life <= 0 = 不自己结束）。
## PF-51c：结束 = 回池（隐藏、停 process、复位变换 / meta / 回调 / Tween，留在特效根下等下次取用）；池满、关了池、
## 或者是通用 run() 节点又被出招方挂了自己的子节点（不知道怎么复位）时才 queue_free。出招方自己 queue_free 的照旧直接释放。
class Fx extends Node3D:
	static var count := 0        # 自检 / 统计：现在在用的特效节点数（PF-51c 起池里空闲的不算）
	## PF-51c：池。false = 改前行为（--pf51c-baseline）
	# 总开关与单项对照需共用PF-51c 的取值。
	static var pool_on: bool = not PerfFlags.baseline("PF-51c")
	static var pools: Dictionary = {}    # 种类 -> 空闲节点数组（不写类型：里面可能有随特效根一起释放掉的）
	static var home: Node3D = null       # 特效根（setup 时填）
	const CAP_DEF := 24                  # 每种空闲上限；超出的直接释放（不抢在用的：那会让特效提前消失、改了数量）
	const CAP := {"shard": 96, "spike": 96}
	var t := 0.0
	var life := 1.0
	var tick: Callable
	var kind := ""               # 池的种类（"" = 通用 run()）
	var on := false              # 在用（算进 count）
	var tws: Array[Tween] = []   # 挂在本节点上的 Tween（火瓣），回池时掐掉

	func _notification(what: int) -> void:
		# 在用时被释放（出招方 queue_free、特效根整个删掉）：从 count 里扣掉
		if what == NOTIFICATION_PREDELETE and on:
			on = false
			count -= 1

	func _process(dt: float) -> void:
		if not on:
			return
		var cdt: float = Combat.cdt(dt)
		t += cdt
		# PF-51b / R-40：回调失效就结束本特效，不再调用（否则捕获的对象已释放时每帧报一条 Lambda capture … was freed）。
		# GDScript 拿不到匿名函数捕获的变量，所以只能判三样：回调本身、回调所属对象（成员函数里写的匿名函数是那个对象），
		# 以及出招方用 set_meta("watch", [节点…]) 登记的捕获节点。没有回调（Callable()）的特效照旧只按 life 计时。
		# PF-51c：结束走 finish()（回池时清掉回调和 meta，旧 tick 不会再被调用）。
		if not tick.is_null():
			var alive := tick.is_valid()
			if alive:
				var owner_obj: Object = tick.get_object()
				if owner_obj != null and not is_instance_valid(owner_obj):
					alive = false
			if alive and has_meta("watch"):
				for w: Variant in get_meta("watch") as Array:
					if not is_instance_valid(w):
						alive = false
						break
			if not alive:
				finish()
				return
			tick.call(self, t, cdt)
		if life > 0.0 and t >= life:
			finish()

	## 结束本特效：回池或释放。复位清单：回调、Tween、meta（watch / r / heat / reach / open…）、可见、process、父节点、自身变换；
	## 子网格节点的变换 / 可见 / 裁剪边距和材质参数在下次取用时按那一招重设（_slot / _mat_of）。
	func finish() -> void:
		if not on or is_queued_for_deletion():
			return
		on = false
		count -= 1
		for tw: Tween in tws:
			if tw != null and tw.is_valid():
				tw.kill()
		tws.clear()
		tick = Callable()
		if not pools.has(kind):
			pools[kind] = []
		var arr: Array = pools[kind]
		if not pool_on or home == null or not is_instance_valid(home) or not home.is_inside_tree() \
				or (kind == "" and get_child_count() > 0) or arr.size() >= int(CAP.get(kind, CAP_DEF)):
			queue_free()
			return
		for k: StringName in get_meta_list():
			remove_meta(k)
		set_process(false)
		visible = false
		var par := get_parent()
		if par == null:
			home.add_child(self)
		elif par != home:
			reparent(home, false)
		transform = Transform3D.IDENTITY
		arr.append(self)


static func live() -> int:
	# 统计仍按画面片数，既有探针的峰值可以直接与单节点版比较。
	return Fx.count + (_ring.active if is_instance_valid(_ring) else 0)


## PF-51c：池的现状（探针 / 自检用）：在用、空闲（按种类）、累计新建节点 / 材质
static func pool_stats() -> Dictionary:
	var idle := 0
	var kinds := {}
	for k: String in Fx.pools:
		var nk := 0
		for v: Variant in Fx.pools[k] as Array:
			if is_instance_valid(v):
				nk += 1
		kinds[k] = nk
		idle += nk
	# 空闲池口径是特效根下的可复用节点个数，整批碎晶只有一个节点。
	var shards_info := {}
	if is_instance_valid(_ring):
		if _ring.active == 0:
			idle += 1
			kinds["shard_ring"] = 1
		shards_info = {"active": _ring.active, "capacity": _ring.sizes.size(), "high": _ring.high,
			"reused": _ring.reused, "overflow": _ring.overflow, "emitted": _ring.emitted}
	return {"on": Fx.pool_on, "active": live(), "idle": idle, "kinds": kinds, "made_nodes": made_nodes, "made_mats": made_mats,
		"shards": shards_info}


## Boss 建好时调：特效根挂在 parent 下（top_level，世界坐标），换上这个 Boss 的调色板
static func setup(parent: Node, palette := {}, is_lite := false) -> void:
	pal = PAL_DEFAULT.duplicate()
	for k: String in palette:
		pal[k] = palette[k]
	lite = is_lite
	# 复用同一根换首领时也不能沿用上场的实例材质或活动槽。
	if is_instance_valid(_ring):
		_ring.queue_free()
	_ring = null
	# PF-51c：共用材质带着调色板 / 档位，换 Boss 就重建
	_shard_m = null
	_bolt_m = []
	if root != null and is_instance_valid(root):
		return
	root = Node3D.new()
	root.name = "BkFx"
	root.top_level = true
	parent.add_child(root)
	root.global_transform = Transform3D.IDENTITY
	Fx.home = root
	Fx.pools = {}


static func clear() -> void:
	if root != null and is_instance_valid(root):
		root.queue_free()
	root = null
	# PF-51c：池里的节点挂在特效根下，跟着一起释放；这里只丢引用
	Fx.home = null
	Fx.pools = {}
	_ring = null
	_shard_m = null
	_bolt_m = []


static func ok() -> bool:
	return root != null and is_instance_valid(root) and root.is_inside_tree()


static func c(key: String) -> Color:
	return pal.get(key, PAL_DEFAULT.get(key, Color.WHITE))


static func run(life: float, tick: Callable, pos := Vector3.ZERO) -> Fx:
	return _go(_take(""), life, tick, pos)


static func mat(sh: Shader, params := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	made_mats += 1
	m.shader = sh
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	return m


## 四色（core / body / deep / ink）都填好的材质：wave / sweep / beam / gring 共用
static func mat4(sh: Shader, params := {}) -> ShaderMaterial:
	return mat(sh, _p4(params))


static func _p4(params: Dictionary) -> Dictionary:
	var p := {"core": c("core"), "body": c("body"), "deep": c("deep"), "ink": c("ink")}
	for k: String in params:
		p[k] = params[k]
	return p


static func mesh_node(mesh: Mesh, m: Material, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	made_nodes += 1
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 2.0
	parent.add_child(mi)
	return mi


## 晶体材质（三档 + 尖端白光），桌面档套一层墨描边（next_pass）。改 glow / cut 用 crystal_set
static func crystal_mat(glow := 0.0, outline := 0.14) -> ShaderMaterial:
	var m := mat(SH_CRYSTAL, {"glow": glow, "lit": c("c_lit"), "mid": c("c_mid"), "dark": c("c_dark"), "hot": c("core")})
	if not lite and outline > 0.0:
		m.next_pass = mat(SH_HULL, {"ink": c("ink"), "w": outline})
	return m


static func crystal_set(m: ShaderMaterial, key: String, v: float) -> void:
	m.set_shader_parameter(key, v)
	if key == "cut" and m.next_pass is ShaderMaterial:
		(m.next_pass as ShaderMaterial).set_shader_parameter("cut", v)


# ---------- 池（PF-51c） ----------
# 每种特效一个池，池里是整套（Fx + 它的网格子节点 + 各自的材质），取出来按这一招重设参数。
# 材质按「着色器 + 这一招的参数」重设：先把这份着色器的 uniform 全部清回默认（set_shader_parameter(名, null)），再填这一招的值，
# 所以上一次逐帧改过的 t / fill / life / cut / burn… 不会带过来。参数整段不变的（碎晶、晶矢）全场共用一份材质。

## 取一个 kind 种类的 Fx（池里有就拿池里的，没有就新建）；还没开始跑，接着用 _go 开跑。
## 按最老复用（先回池的先取）：刚回池的最后才被复用，给同一帧里还攥着旧引用的出招方（_live_fx、弱引用驱动）留余地
static func _take(kind: String) -> Fx:
	if Fx.pool_on and Fx.pools.has(kind):
		var arr: Array = Fx.pools[kind]
		while not arr.is_empty():
			var v: Variant = arr.pop_front()
			if is_instance_valid(v):
				var n := v as Fx
				if n != null and not n.is_queued_for_deletion() and n.get_parent() == root:
					return n
	var nn := Fx.new()
	made_nodes += 1
	nn.kind = kind
	return nn


## 开跑：填 life / tick，挂到特效根最后（处理 / 绘制顺序和改前新建时一样），摆到 pos
static func _go(n: Fx, life: float, tick: Callable, pos: Vector3) -> Fx:
	n.t = 0.0
	n.life = life
	n.tick = tick
	if ok():
		if n.get_parent() == root:
			root.move_child(n, -1)
			n.visible = true
			n.set_process(true)
		elif n.get_parent() == null:
			root.add_child(n)
		n.global_position = pos
		if not n.on:
			n.on = true
			Fx.count += 1
	return n


## holder 的第 idx 个子节点（网格节点）：池里拿回来的复位变换 / 可见 / 裁剪边距；还没有就新建（同 mesh_node，材质由 _mat_of 填）
static func _slot(holder: Node3D, idx: int, mesh: Mesh) -> MeshInstance3D:
	if idx < holder.get_child_count():
		var mi := holder.get_child(idx) as MeshInstance3D
		if mi != null:
			mi.transform = Transform3D.IDENTITY
			mi.visible = true
			mi.extra_cull_margin = 2.0
			if mi.mesh != mesh:
				mi.mesh = mesh
			return mi
	return mesh_node(mesh, null, holder)


## holder 的第 idx 个子节点（空的 Node3D 挂点）：复位变换 / 可见；还没有就新建
static func _hold(holder: Node3D, idx: int) -> Node3D:
	if idx < holder.get_child_count():
		var p := holder.get_child(idx) as Node3D
		if p != null:
			p.transform = Transform3D.IDENTITY
			p.visible = true
			return p
	var np := Node3D.new()
	made_nodes += 1
	holder.add_child(np)
	return np


## 网格节点的材质：没有就新建（同 mat），有就按这一招复位
static func _mat_of(mi: MeshInstance3D, sh: Shader, params: Dictionary) -> ShaderMaterial:
	var m := mi.material_override as ShaderMaterial
	if m == null:
		m = mat(sh, params)
		mi.material_override = m
	else:
		_reset(m, sh, params)
	return m


## 材质复位：这份着色器的 uniform 先全部清回默认（没在 params 里的），再填 params
static func _reset(m: ShaderMaterial, sh: Shader, params: Dictionary) -> void:
	if m.shader != sh:
		m.shader = sh
	for u: String in _uniforms(sh):
		if not params.has(u):
			m.set_shader_parameter(u, null)
	for k: String in params:
		m.set_shader_parameter(k, params[k])


static func _uniforms(sh: Shader) -> PackedStringArray:
	if _uni.has(sh):
		return _uni[sh]
	var out := PackedStringArray()
	for u: Dictionary in sh.get_shader_uniform_list():
		out.append(str(u["name"]))
	_uni[sh] = out
	return out


## 晶体材质（同 crystal_mat），池里的按这一招复位；档位变了（lite）描边跟着加 / 摘
static func _crystal_of(mi: MeshInstance3D, glow: float, outline: float) -> ShaderMaterial:
	var m := _mat_of(mi, SH_CRYSTAL, {"glow": glow, "lit": c("c_lit"), "mid": c("c_mid"), "dark": c("c_dark"), "hot": c("core")})
	if not lite and outline > 0.0:
		var hp := {"ink": c("ink"), "w": outline}
		if m.next_pass is ShaderMaterial:
			_reset(m.next_pass as ShaderMaterial, SH_HULL, hp)
		else:
			m.next_pass = mat(SH_HULL, hp)
	elif m.next_pass != null:
		m.next_pass = null
	return m


## 碎晶共用材质（glow 0.4、无描边，整段不改参数）
static func _shard_mat() -> ShaderMaterial:
	if _shard_m == null:
		_shard_m = crystal_mat(0.4, 0.0)
	return _shard_m


# ---------- 网格（第一次用到时搭，之后共用） ----------

## 半径 1、高 0~1 的开口圆筒（UV.x 绕一圈、UV.y 下 → 上），法线朝外
static func tube() -> ArrayMesh:
	if _tube_m != null:
		return _tube_m
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 96
	for i in n:
		var a0 := TAU * float(i) / float(n)
		var a1 := TAU * float(i + 1) / float(n)
		var p0 := Vector3(cos(a0), 0.0, sin(a0))
		var p1 := Vector3(cos(a1), 0.0, sin(a1))
		var u0 := float(i) / float(n)
		var u1 := float(i + 1) / float(n)
		var quad := [[p0, u0, 0.0], [p1, u1, 0.0], [p1 + Vector3.UP, u1, 1.0], [p0, u0, 0.0], [p1 + Vector3.UP, u1, 1.0], [p0 + Vector3.UP, u0, 1.0]]
		for q: Array in quad:
			var p: Vector3 = q[0]
			st.set_normal(Vector3(p.x, 0.0, p.z).normalized())
			st.set_uv(Vector2(float(q[1]), float(q[2])))
			st.add_vertex(p)
	_tube_m = st.commit()
	return _tube_m


## 切面晶体：六棱柱（底 0、肩 0.72）+ 尖顶 1，半径 1；平面法线（每个面一个法线）
static func crystal() -> ArrayMesh:
	if _crystal_m != null:
		return _crystal_m
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 6
	var rs := [1.0, 0.86, 1.0, 0.9, 1.0, 0.82]
	var bot: Array[Vector3] = []
	var sh: Array[Vector3] = []
	for i in n:
		var a := TAU * float(i) / float(n) + 0.3
		var r: float = rs[i]
		bot.append(Vector3(cos(a) * r * 0.8, 0.0, sin(a) * r * 0.8))
		sh.append(Vector3(cos(a) * r, 0.72, sin(a) * r))
	var tip := Vector3(0.06, 1.0, -0.04)
	for i in n:
		var j := (i + 1) % n
		_tri(st, bot[i], bot[j], sh[j])
		_tri(st, bot[i], sh[j], sh[i])
		_tri(st, sh[i], sh[j], tip)
	_crystal_m = st.commit()
	return _crystal_m


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, cc: Vector3) -> void:
	# 外法线：从中轴往外（绕序按 Godot 的正面 = 顺时针，必要时翻过来）
	var nrm := (cc - a).cross(b - a).normalized()
	var mid := (a + b + cc) / 3.0
	if nrm.dot(Vector3(mid.x, 0.0, mid.z) + Vector3(0.0, maxf(mid.y - 0.72, 0.0), 0.0)) < 0.0:
		nrm = -nrm
		var tmp := b
		b = cc
		cc = tmp
	for p: Vector3 in [a, b, cc]:
		st.set_normal(nrm)
		st.add_vertex(p)


static func plane() -> PlaneMesh:
	if _plane_m == null:
		_plane_m = PlaneMesh.new()
		_plane_m.size = Vector2(2.0, 2.0)
	return _plane_m


static func quad() -> QuadMesh:
	if _quad_m == null:
		_quad_m = QuadMesh.new()
		_quad_m.size = Vector2(1.0, 1.0)
		_quad_m.center_offset = Vector3(0.0, 0.5, 0.0)
	return _quad_m


# ---------- 预警 ----------

## 地面圆形预警：r 米、dur 秒填满（填满 = 砸下来）。opts：sx / sz 椭圆、yaw、kind（0 预警 / 1 影子 / 2 只画圈）、col、hold（填满后再留多久）
## 返回节点：可以提前删（招被打断）
static func tele(pos: Vector3, r: float, dur: float, opts := {}) -> Fx:
	var n := _take("tele")
	var mi := _slot(n, 0, plane())
	var m := _mat_of(mi, SH_TELE, {"col": opts.get("col", c("body")), "ink": c("ink"), "hot": c("hot"), "kind": float(opts.get("kind", 0)), "hatch": clampf(r * 1.3, 8.0, 40.0)})
	var hold := float(opts.get("hold", 0.08))
	_go(n, dur + hold, func(nd: Fx, t: float, _dt: float) -> void:
		m.set_shader_parameter("fill", clampf(t / maxf(dur, 0.01), 0.0, 1.0))
		m.set_shader_parameter("t", t)
		if t > dur:
			nd.scale = Vector3.ONE * (1.0 + (t - dur) / maxf(hold, 0.01) * 0.06), pos + Vector3(0.0, 0.22, 0.0))
	mi.scale = Vector3(r * float(opts.get("sx", 1.0)), 1.0, r * float(opts.get("sz", 1.0)))
	mi.rotation.y = float(opts.get("yaw", 0.0))
	if int(opts.get("kind", 0)) != 2:
		Threat.disc(pos, r, dur, n)
	return n


## 立体预警筒：以 cen 为心、半径 r、离地 y0 ~ y1（世界高度）的一圈，dur 秒从下往上涨满（涨满 = 打下来）。横扫 / 「这一圈这个高度别待」用
static func warn_cyl(cen: Vector3, r: float, y0: float, y1: float, dur: float) -> Fx:
	var n := _take("warn")
	var mi := _slot(n, 0, tube())
	var m := _mat_of(mi, SH_WARN, {"col": c("body"), "hot": c("hot"), "ink": c("ink"), "ribs": clampf(TAU * r / 5.0, 16.0, 64.0),
			"rim": clampf(1.2 / maxf(y1 - y0, 1.0), 0.02, 0.2)})
	_go(n, dur, func(nd: Fx, t: float, _dt: float) -> void:
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("fill", clampf(t / maxf(dur, 0.01), 0.0, 1.0))
		var u := clampf(t / 0.18, 0.0, 1.0)
		var e := 1.0 - pow(1.0 - u, 3.0)
		nd.scale = Vector3(r * (0.7 + 0.3 * e), 1.0, r * (0.7 + 0.3 * e)), Vector3(cen.x, 0.0, cen.z))
	mi.position.y = y0
	mi.scale = Vector3(1.0, maxf(y1 - y0, 0.5), 1.0)
	Threat.cyl(cen, r, y0, y1, dur, n)
	return n


# ---------- 圆柱波 ----------

## 往外推的圆柱波：从 r0 开始每秒长 v 米、life 秒；h = 打得到人的那段高度（实心判定带），上面再蹿一截速度线撑体积（不判定）。
## 地面波：cen.y = 墙底；opts.air = true：空中环，cen.y = 环的中线，判定带上下各 h/2，速度线往上下两边。
## opts：vis（画出来的总高 / h，默认地面 2.6、空中 1.7）、flare（筒口外张）、ground（贴地一圈，地面波默认开）、kick（墙脚踢碎晶，默认开）。
## 当前半径写在节点的 meta "r" 里（出招的那边按它判中）
static func wave(cen: Vector3, r0: float, v: float, h: float, life: float, opts := {}) -> Fx:
	var air := bool(opts.get("air", false))
	var vis := float(opts.get("vis", 1.7 if air else 2.6))
	var hv := h * vis
	var r_mid := r0 + v * life * 0.5
	var want_ground := bool(opts.get("ground", not air))
	var n := _take("wave_g" if want_ground else "wave")
	# 火舌：一圈按周长每 4.5 米一列、八成的列有、根部占一列的九成宽（几乎连成一圈）—— 细了远看只剩一根根针、撑不起墙（12-09 小样 fx_lab 里比的）
	var cols := clampf(TAU * r_mid / (4.5 if not lite else 6.0), 18.0, 120.0)
	var mi := _slot(n, 0, tube())
	var m := _mat_of(mi, SH_CYL, _p4({"mirror": 1.0 if air else 0.0, "solid": 1.0 / vis, "flare": float(opts.get("flare", 0.06 if air else 0.12)),
			"cols": cols, "teeth": clampf(TAU * r_mid / 4.0, 20.0, 120.0), "density": 0.6 if lite else 0.8, "streak_w": 0.45, "grow": 0.0}))
	var gm: ShaderMaterial = null
	var kick := bool(opts.get("kick", not air)) and not lite
	var st := {"kick": 0.0}
	# GDScript 的闭包按值捕获局部变量，必须先创建材质再建回调。旧画面保留着色器默认带宽和寿命。
	if want_ground:
		var gholder := _hold(n, 1)
		var gi := _slot(gholder, 0, plane())
		var ground_mat := _mat_of(gi, SH_GRING, _p4({"teeth": clampf(TAU * r_mid / 5.0, 16.0, 90.0)}))
		gi.position.y = 0.25
		if _ground_fix:
			gm = ground_mat
	var tk := func(nd: Fx, t: float, _dt: float) -> void:
		var r := r0 + v * t
		nd.set_meta("r", r)
		var lf := clampf((life - t) / 0.4, 0.0, 1.0)
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("life", lf)
		m.set_shader_parameter("grow", clampf(t / 0.16, 0.0, 1.0))
		# 起势：前 0.08 秒判定带从矮往上蹿（略过冲）
		var u := clampf(t / 0.08, 0.0, 1.0)
		var pop := u * (1.0 + 0.15 * sin(u * PI))
		nd.scale = Vector3(r, maxf(hv * pop, 0.01), r)
		if gm != null:
			gm.set_shader_parameter("life", lf)
			gm.set_shader_parameter("band", clampf(5.0 / maxf(r, 1.0), 0.03, 0.6))
			var gn := nd.get_child(1) as Node3D
			gn.scale = Vector3.ONE / Vector3(1.0, maxf(hv * pop, 0.01), 1.0)
		# 墙脚踢起碎晶：按走过的距离放（不按时间），每 9 米两三块
		if kick and r >= float(st["kick"]) and t < life - 0.3:
			st["kick"] = r + 9.0
			for i in 2:
				var a := randf() * TAU
				shards(nd.global_position + Vector3(cos(a) * r, 0.3, sin(a) * r), 0.7, 2, 0.8)
	_go(n, life, tk, cen)
	n.set_meta("r", r0)
	if air:
		mi.position.y = -0.5
	mi.extra_cull_margin = 8.0
	Threat.wave(cen, r0, v, h, life, bool(opts.get("air", false)), n)
	return n


## 回旋横扫的刀幕：以 cen 为心、半径 r、y0 ~ y1（世界高度）的一圈帘子，刀头从 from_dir（水平方向）那一侧起转一整圈（dir 1 / -1 = 转向），dur 秒
static func sweep(cen: Vector3, r: float, y0: float, y1: float, from_dir: Vector3, dur := 0.32, dir := 1.0) -> Fx:
	var n := _take("sweep")
	var mi := _slot(n, 0, tube())
	var m := _mat_of(mi, SH_SWEEP, _p4({"trail": 0.0, "dirn": 1.0 if dir >= 0.0 else -1.0}))
	var u0 := fposmod(atan2(from_dir.z, from_dir.x) / TAU, 1.0)
	var life := dur + 0.24
	_go(n, life, func(nd: Fx, t: float, _dt: float) -> void:
		var k := clampf(t / dur, 0.0, 1.0)
		var e := 1.0 - pow(1.0 - k, 2.2)
		var head := u0 + dir * e * 1.02
		m.set_shader_parameter("head", head)
		m.set_shader_parameter("t", t)
		# 拖尾：转的时候越拖越长（最长 0.4 圈），转完从尾巴往刀头收掉
		var tr := 0.4 * minf(e * 1.6, 1.0)
		if t > dur:
			tr *= clampf(1.0 - (t - dur) / 0.24, 0.0, 1.0)
		m.set_shader_parameter("trail", tr)
		var rr := r * (0.92 + 0.12 * e)
		nd.scale = Vector3(rr, 1.0, rr), Vector3(cen.x, 0.0, cen.z))
	mi.position.y = y0
	mi.scale = Vector3(1.0, maxf(y1 - y0, 0.5), 1.0)
	mi.extra_cull_margin = 8.0
	return n


# ---------- 光柱 ----------

## 天上砸下来的光柱：pos = 落点（地面），r 粗细；芯（五档）+ 外圈往下流的速度线 + 落地一圈矮波 + 火瓣 + 焦痕
static func beam(pos: Vector3, r: float, top := 220.0) -> void:
	var n := _take("beam")
	var mi := _slot(n, 0, tube())
	var m := _mat_of(mi, SH_BEAM, _p4({"bands": clampf(top / 14.0, 6.0, 24.0)}))
	_go(n, 0.55, func(nd: Fx, t: float, _dt: float) -> void:
		m.set_shader_parameter("t", t)
		var k := 1.0 - smoothstep(0.14, 0.55, t)
		m.set_shader_parameter("k", k)
		var u := clampf(t / 0.05, 0.0, 1.0)
		var w := r * 0.5 * (0.35 + 0.85 * u - 0.2 * clampf((t - 0.05) / 0.1, 0.0, 1.0))
		nd.scale = Vector3(w, top, w), pos)
	# 外圈速度线：一圈往下砸的竖线（只有速度线，没有判定带），读得出是根柱子而不是一块白板
	var sn := _take("beam_s")
	var smi := _slot(sn, 0, tube())
	var sm := _mat_of(smi, SH_CYL, _p4({"solid": 0.0, "flow": -1.0, "flare": 0.0, "cols": clampf(TAU * r / 2.2, 14.0, 48.0), "density": 0.5 if lite else 0.62,
			"streak_w": 0.16, "grow": 1.0}))
	_go(sn, 0.42, func(nd: Fx, t: float, _dt: float) -> void:
		sm.set_shader_parameter("t", t * 1.6)
		sm.set_shader_parameter("life", clampf((0.42 - t) / 0.3, 0.0, 1.0))
		var rr := r * (0.85 + 0.35 * clampf(t / 0.2, 0.0, 1.0))
		nd.scale = Vector3(rr, top * 0.55, rr), pos)
	wave(pos, r * 0.6, r * 4.0, 1.6, 0.45, {"vis": 2.2, "kick": false})
	petals(pos, r * 0.75, 3 if lite else 5)
	scorch(pos, r * 1.15)


## 地面一圈焦痕（硬边圈，0.9 秒缩没）
static func scorch(pos: Vector3, r: float) -> void:
	var n := _take("scorch")
	var mi := _slot(n, 0, plane())
	var m := _mat_of(mi, SH_TELE, {"col": c("body"), "ink": c("ink"), "hot": c("hot"), "kind": 2.0, "rim_w": 0.16, "hatch": 12.0})
	_go(n, 0.9, func(nd: Fx, t: float, _dt: float) -> void:
		m.set_shader_parameter("t", t)
		var sc := 1.0 + 0.5 * minf(t / 0.15, 1.0) - maxf(t - 0.5, 0.0) * 2.4
		nd.scale = Vector3(maxf(sc, 0.01), 1.0, maxf(sc, 0.01)), pos + Vector3(0.0, 0.25, 0.0))
	mi.scale = Vector3(r, 1.0, r)


## 花瓣火团：cnt 片竖着的火瓣围一圈往外翻开，梢部一截截烧掉
## PF-51c：火瓣挂在同一个根下整套回池；这次用不到的多余火瓣隐藏
static func petals(pos: Vector3, size: float, cnt := 7) -> void:
	var root_n := _go(_take("petals"), 0.75, Callable(), pos)
	for i in cnt:
		var a := TAU * float(i) / float(cnt) + randf() * 0.4
		var p := _hold(root_n, i)
		var mi := _slot(p, 0, quad())
		var m := _mat_of(mi, SH_PETAL, {"seed": randf(), "core": c("core"), "body": c("body"), "tip": c("deep"), "ink": c("ink")})
		p.rotation.y = a
		var h := size * randf_range(1.1, 1.6)
		var lean := randf_range(0.35, 0.7)
		var tw := root_n.create_tween()
		root_n.tws.append(tw)
		mi.scale = Vector3(size * 0.6, h * 0.2, 1.0)
		tw.set_parallel(true)
		tw.tween_property(mi, "scale", Vector3(size * 0.75, h, 1.0), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(mi, "rotation:x", -lean, 0.3)
		tw.tween_method(func(v: float) -> void: m.set_shader_parameter("burn", v), 0.0, 1.0, 0.5).set_delay(0.2)
	for i in range(cnt, root_n.get_child_count()):
		var extra := root_n.get_child(i) as Node3D
		if extra != null:
			extra.visible = false
	# 中心一团白芯星芒（共用命中星芒）
	ComicHit.burst(pos + Vector3(0.0, size * 0.5, 0.0), c("body"), true, size * 0.55)


# ---------- 地缝 / 晶刺 ----------

## 一条贴地的地缝：from 起往 dir 裂 len 米、宽 w；返回节点，调 set_meta("heat", 0~1) / ("reach", 0~1) 控制
static func crack(from: Vector3, dir: Vector3, len: float, w: float, life: float) -> Fx:
	var n := _take("crack")
	var mi := _slot(n, 0, plane())
	var m := _mat_of(mi, SH_CRACK, {"len": len, "heat": 0.0, "reach": 0.0, "core": c("core"), "body": c("body"), "ink": c("ink")})
	_go(n, life, func(nd: Fx, t: float, _dt: float) -> void:
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("heat", float(nd.get_meta("heat", 0.0)))
		m.set_shader_parameter("reach", float(nd.get_meta("reach", 1.0))), from + Vector3(0.0, 0.2, 0.0))
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	# 方片 UV.x 沿 +X：转到 dir，再往前挪半条
	mi.rotation.y = atan2(-d.z, d.x)
	mi.scale = Vector3(len * 0.5, 1.0, w * 0.5)
	mi.position = d * len * 0.5
	n.set_meta("heat", 0.0)
	n.set_meta("reach", 0.0)
	return n


## 一根晶刺：从 pos 的地里 0.12 秒顶出来（略过冲、白热），停 hold 秒，再碎成几块镂空。h 高、r 粗，tilt 往 dir 歪；根上一圈小矮波
static func spike(pos: Vector3, h: float, r: float, hold: float, dir := Vector3.ZERO, tilt := 0.25) -> Fx:
	var n := _take("spike")
	var mi := _slot(n, 0, crystal())
	var m := _crystal_of(mi, 1.0, 0.12)
	var life := 0.12 + hold + 0.35
	_go(n, life, func(nd: Fx, t: float, _dt: float) -> void:
		var u := clampf(t / 0.12, 0.0, 1.0)
		var grow := 1.0 + 0.18 * sin(u * PI) if u < 1.0 else 1.0
		nd.scale = Vector3(r, h * u * grow, r)
		m.set_shader_parameter("glow", maxf(1.0 - t * 3.5, 0.0))
		if t > 0.12 + hold:
			crystal_set(m, "cut", (t - 0.12 - hold) / 0.35), pos)
	n.scale = Vector3(r, 0.01, r)
	if dir.length_squared() > 1e-4:
		var side := Vector3(dir.x, 0.0, dir.z).normalized().cross(Vector3.UP)
		n.basis = Basis(side, -tilt) * Basis(Vector3.UP, randf() * TAU)
		n.scale = Vector3(r, 0.01, r)
	return n


static func shard_instances_enabled() -> bool:
	return Fx.pool_on and not _shard_baseline


# 普通 Mesh 与 MultiMesh 在兼容渲染器编译不同变体，黑幕样本必须与实战使用完全相同的网格和实例布局。
static func _shard_layout(node: MultiMeshInstance3D, capacity: int, m: ShaderMaterial) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = crystal()
	mm.instance_count = capacity
	mm.visible_instance_count = 0
	node.multimesh = mm
	node.material_override = m
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.extra_cull_margin = 2.0


static func warm_shard_sample(parent: Node3D, slot: Vector3, size := 0.065) -> void:
	# 黑幕发生在 setup 之前，临时样本不占用战斗环、不碰随机序列，随原有样本父节点回收。
	var sample := MultiMeshInstance3D.new()
	made_nodes += 1
	_shard_layout(sample, 1, crystal_mat(0.4, 0.0))
	sample.multimesh.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3(size, size * 1.6, size)), slot))
	sample.multimesh.visible_instance_count = 1
	parent.add_child(sample)


## 晶体碎块：从 pos 往外迸 cnt 块，带重力翻滚，1 秒内缩没（城里碎块 1 秒消失的规矩）。一次迸的共用一个材质
## PF-51c：碎块节点走池；材质参数整段不变，全场共用一份（--pf51c-baseline 时照旧一次迸一份）
static func shards(pos: Vector3, size: float, cnt: int, up := 1.0) -> void:
	if not ok():
		return
	var m: ShaderMaterial = _shard_mat() if Fx.pool_on else crystal_mat(0.4, 0.0)
	# 同批出生位置只换算一次；保留每片原来的随机调用顺序，满槽时继续走 PF-51c 旧池。
	var instanced := shard_instances_enabled() and cnt > 0
	var at := Vector3.ZERO
	if instanced:
		if not is_instance_valid(_ring):
			var cap := int(Fx.CAP["shard"]) * (1 if lite else 2)
			_ring = _ShardRing.new()
			made_nodes += 1
			_shard_layout(_ring, cap, m)
			root.add_child(_ring)
			_ring.reserve(cap)
		at = root.to_local(pos)
	for i in cnt:
		var v := Vector3(randf_range(-1.0, 1.0), randf_range(0.4, 1.2) * up, randf_range(-1.0, 1.0)).normalized() * size * randf_range(5.0, 11.0)
		var spin := Vector3(randf_range(-6.0, 6.0), randf_range(-6.0, 6.0), randf_range(-6.0, 6.0))
		var s0 := size * randf_range(0.25, 0.6)
		if instanced and _ring.push_shard(at, v, spin, s0):
			continue
		var st := {"v": v}
		var n := _take("shard")
		var mi := _slot(n, 0, crystal())
		mi.material_override = m
		_go(n, 1.0, func(nd: Fx, t: float, dt: float) -> void:
			var vv: Vector3 = st["v"]
			vv.y -= 30.0 * dt
			st["v"] = vv
			nd.position += vv * dt
			nd.rotation += spin * dt
			var k := clampf((1.0 - t) / 0.4, 0.0, 1.0)
			nd.scale = Vector3(s0, s0 * 1.6, s0) * k, pos)
	if instanced:
		_ring.multimesh.visible_instance_count = _ring.active


# ---------- 天上的裂隙 ----------

## 异界裂隙（面朝下的大方片，size 米长）。返回节点：set_meta("open", 0~1) 控制张开
static func rift(pos: Vector3, size: float) -> Fx:
	var n := _take("rift")
	var mi := _slot(n, 0, plane())
	var m := _mat_of(mi, SH_RIFT, {"open": 0.0})
	_go(n, -1.0, func(nd: Fx, t: float, _dt: float) -> void:
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("open", float(nd.get_meta("open", 0.0))), pos)
	n.set_meta("open", 0.0)
	mi.scale = Vector3(size * 0.5, 1.0, size * 0.22)
	mi.rotation.y = 0.6
	return n


## 预热：每种特效在 pos 摆一个很小、很快消失的（登场演出里砸地那一下盖着），让第一次放冲击波 / 裂缝 / 晶刺 / 预警筒时不卡着色器编译
static func prewarm(pos: Vector3) -> void:
	if not ok():
		return
	tele(pos, 1.0, 0.2)
	tele(pos, 1.0, 0.2, {"kind": 1})
	tele(pos, 1.0, 0.2, {"kind": 2})
	warn_cyl(pos, 1.5, pos.y, pos.y + 1.0, 0.2)
	wave(pos, 0.5, 1.0, 0.5, 0.2)
	wave(pos, 0.5, 1.0, 0.5, 0.2, {"air": true})
	sweep(pos, 1.0, pos.y, pos.y + 1.0, Vector3.FORWARD, 0.1)
	crack(pos, Vector3.FORWARD, 2.0, 0.5, 0.2)
	spike(pos, 0.5, 0.2, 0.1)
	var b := bolt_node()
	b.global_position = pos + Vector3.UP
	b.scale = Vector3.ONE * 0.05
	# 独立使用通用套件时也要画实例变体，借用晶矢的生命周期，不增加常驻样本。
	if shard_instances_enabled():
		warm_shard_sample(b, Vector3.RIGHT * 2.0, 1.0)
	# PF-51c：计时节点到点回池、不再出树（原来接 tree_exiting 删晶矢），改成最后一帧自己删
	run(0.25, func(_nd: Node3D, t: float, _dt: float) -> void:
		if t >= 0.25 and is_instance_valid(b):
			b.queue_free()).set_meta("watch", [b])


## 晶矢（追踪弹）：一颗细长晶体（尖朝 -Z）+ 后面一根拖尾，由出招方每帧摆位置 / 朝向
## PF-51c：节点由出招方 queue_free（不回池）；头 / 尾材质参数整段不变，全场共用一份（--pf51c-baseline 时照旧每颗新建）
static func bolt_node() -> Node3D:
	var n := Node3D.new()
	made_nodes += 1
	if ok():
		root.add_child(n)
	var m: ShaderMaterial
	var tm: ShaderMaterial
	if Fx.pool_on:
		if _bolt_m.is_empty():
			_bolt_m = [crystal_mat(0.35, 0.1), mat4(SH_BEAM, {"k": 0.85, "bands": 6.0})]
		m = _bolt_m[0]
		tm = _bolt_m[1]
	else:
		m = crystal_mat(0.35, 0.1)
		tm = mat4(SH_BEAM, {"k": 0.85, "bands": 6.0})
	var head := mesh_node(crystal(), m, n)
	head.rotation.x = -PI * 0.5
	head.scale = Vector3(0.55, 2.4, 0.55)
	head.position.z = 1.2
	var tail := mesh_node(tube(), tm, n)
	tail.rotation.x = PI * 0.5
	tail.scale = Vector3(0.22, 6.0, 0.22)
	tail.position.z = 1.4
	return n


## 一圈往外扩、往上的空间波动片 + 星芒（落地 / 破绽 / 阶段转换的通用强调，不铺满屏）
static func boom(pos: Vector3, r: float, col := Color(0, 0, 0, 0)) -> void:
	var cc := c("body") if col.a <= 0.0 else col
	Vfx.space_ring(pos, r, cc, 0.55, 0.06)
	ComicHit.burst(pos + Vector3(0.0, r * 0.15, 0.0), cc, true, clampf(r * 0.18, 1.2, 4.5))
