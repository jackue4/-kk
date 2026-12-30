extends Node3D
## 涩谷关卡的街景：广告（大屏 / 广告牌 / 竖招牌）、路灯、红绿灯、电线杆 + 电线、行道树、斑马线 / 车道线、屋顶设备、停着的车。
## 全是 MultiMesh（一类一次绘制）；摆点是烘焙出的（meta.json 的 props），车是按车道线现摆的。
## 广告图：assets/city/shibuya/ads/ 下 wide_00..23.png（512×256）+ tall_00..15.png（128×512），启动时拼成一张图集。
##   现在是占位图（_tasks/tokyo/tools/make_ads.py 生成），美术出图后同名替换即可。
## 破坏：on_blast 把球里的灯杆 / 树 / 车 / 广告打飞或打掉；on_cut（楼塌了）把那栋楼断口以上的广告交给坍塌体（take_boards）。
## 故意不写 class_name：用 preload 引用。

const CityArt := preload("res://scripts/city_harbor/palette.gd")
const StreetBins := preload("res://scripts/city_harbor/street_bins.gd")
var _streets: StreetBins
# 共享参数解析结果，避免各入口在组合对照时选到不同路径。
const PerfFlags := preload("res://scripts/perf_flags.gd")
const Beat := preload("res://scripts/perf_kit/pk_beat.gd")
# 建场已先加载同一份涩谷数据脚本，点位取高用类型化调用，避免每个实例再按字符串派发。
const CityData := preload("res://scripts/city/city_data.gd")
# PF-182：近树视锥筛选、远处停车不投影、广告牌整张画、视野微变不重排，随建场读一次，一起回退。
var _beat := Beat.new(2)
var _pf182_base := PerfFlags.baseline("PF-182", OS.get_cmdline_user_args())
const SH_BOARD := preload("res://shaders/city/city_board.gdshader")
const CityLite := preload("res://scripts/city/city_lite.gd")
const Cel := preload("res://scripts/city/city_cel.gd")
const ADS := "res://assets/city/shibuya/ads/"
## PF-55m：广告图集离线烘好（_tasks/perf/pf55m_bake_atlas.py：40 张广告图原样拼，和下面 _build_atlas 逐像素相同），
## 放涩谷内容包、导入成 Basis Universal + mipmap。显存 2048² RGBA8 + mip ≈ 21.3 MB → BC7 / ASTC 约 5.3 MB（BC1 / ETC1 约 2.7 MB）。
## 网页版运行时 Image.compress 不可用（官方导出模板不带 etcpak / astcenc / basisu 编码器，只带 Basis 转码器），所以只能离线烘。
## 包里没有烘好的图（还没烘、或包没就绪）照旧现拼；--pf55m-baseline 强制现拼（截图 / 显存对照）。
const ATLAS_PACK := "map_shibuya"
const ATLAS_BAKED := "textures/boards_atlas.png"

const PROP_SHADER := """
shader_type spatial;
// 顶点色 rgb = 颜色，a < 1 = 自发光（1 - a）× 12（红绿灯亮的那盏、灯罩）
// 12-09 晚起两段式三渲二光照（scripts/city/city_cel.gd 的说明）；树冠 / 灯杆这些圆的东西明暗交界有一窄条网点
#define CEL_SOFT 0.22
#include "res://shaders/city/hb_cap.gdshaderinc"
#include "res://shaders/cel/cel_light.gdshaderinc"
uniform bool srgb_in = true;
// PF-52c：Web / 手机档的远树用这一份着色器的另一个材质（只改 uniform，不新增着色器变体）：
// 实例离镜头超过 lod_far - lod_fade 开始往树根缩，到 lod_far 缩没（逐棵缩，不整格跳）。lod_far = 0（默认、桌面档）整段跳过。
// 远树不投影，只走主画面，镜头位置直接取 INV_VIEW_MATRIX；MODEL_MATRIX 已含 MultiMesh 实例和镜像偏移。
uniform float lod_far = 0.0;
uniform float lod_fade = 1.0;
void vertex() {
	if (lod_far > 0.0) {
		float dist = distance(MODEL_MATRIX[3].xyz, INV_VIEW_MATRIX[3].xyz);
		VERTEX *= clamp((lod_far - dist) / max(lod_fade, 0.001), 0.0, 1.0);
	}
}
void fragment() {
	vec3 c = srgb_in ? pow(COLOR.rgb, vec3(2.2)) : COLOR.rgb;
	ALBEDO = c;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
	EMISSION = c * (1.0 - COLOR.a) * 12.0;
	HB_CAP
}
"""

var shadow_cap:=preload("res://scripts/city_harbor/shadow_cap.gd").new()
var world: Node3D
var extra: Object = null           # CL-01 街边小件 / 车流 / 行人（city_life/cl_life.gd 建好后挂上）：炸到、楼塌、复原时跟着走
var board_mat: ShaderMaterial
## PF-55m：烘好的是 CompressedTexture2D（Basis），现拼的是 ImageTexture
var atlas: Texture2D

var _boards: MultiMesh
var _board_info: Array = []        # [楼号, 世界变换, custom, 在不在]
var _frames: MultiMesh
var contact_revision := 0
var _kinds := {}                   # 名字 → {mm, pts: [位置], alive: PackedByteArray}
var _cars: MultiMesh
# SCN-05 保留原顺序和物理状态。屏幕上只交给引擎一段连续、可见的停车实例。
const ParkingContact := preload("res://scripts/city_harbor/parking_contact.gd")
var parking_contact: ParkingContact
var _garage: MultiMeshInstance3D
var _garage_far: MultiMeshInstance3D
var _parking_cone := -2.
var _parking: MultiMesh
var _parking_eye := Vector3.INF
var _parking_dir := Vector3.ZERO
var _parking_cut := 0.0
var _parking_near := 0.0
var _car_st: Array = []            # [{p, v, w, q, fly, yaw}]
## PF-52d：有没有正在飞的车。原来每帧把所有车的字典都翻一遍（绝大多数时候一辆都没飞）；没飞的车本来就跳过，画面不变。
## --pf52d-baseline 照旧每帧遍历（探针对照）。
var _cars_flying := false:
	set(v):
		_cars_flying = v
		_flock.clear()      # 又有车被掀起来（撞车那边也会直接写这个）：重新找一遍是哪几辆
var _flock := PackedInt32Array()   # 手机：正在飞的是哪几辆，不用每帧翻全城
var _park_slot := PackedInt32Array()      # 每辆停车在 _parking 里第几格，-1 = 没出图
var _park_redo := false            # 有车刚起飞、刚落定或飞进了画面，名单要重排
# 总开关与单项对照需共用PF-52d 的取值。
var _cars_scan_base := PerfFlags.baseline("PF-52d")
var _roof: MultiMesh
var _roof_info: Array = []         # [楼号, 位置]
## 2026-12-11 PK-01（origin/develop 合并进来）：按楼归组，塌一栋只碰这栋的牌子 / 框 / 屋顶机组（原来每次扫全城）。建完一次（_build_bld_index）
var _board_of := {}                # 楼号 → [牌子下标]
var _frame_of := {}                # 楼号 → [框下标]
var _roof_of := {}                 # 楼号 → [屋顶机组下标]
var _rng := RandomNumberGenerator.new()
var _prop_mat: ShaderMaterial
var signal_material: ShaderMaterial
## 12-09 晚循环世界：街景铺满一格（1920 米）后，一种道具一整张 MultiMesh 盖全图、永远剔不掉 → 建完按 CELL 米切成格子
## （每格一张、节点放在格子中心，看不见 / 太远的格子直接不画），小东西远了不画、树远了换低模。
## 原来那张（主表）留着记账、不进场景；藏掉一个实例一律走 _hide()（主表和格子一起改）
const CELL := 240.0
var _cells := {}                   # 主表 MultiMesh → {g: [[格子的 MultiMesh（近 / 远低模）]], ci: 实例在第几格, li: 格子里第几个}


# 黑场仍要给渲染和遮罩留时间；按小批次查钟，避免每个实例都读墙钟。
const BUILD_SLICE_US := 40_000
const BUILD_CHECK_EVERY := 128


class _BuildSlices:
	var tree: SceneTree
	var started := Time.get_ticks_usec()
	var wait_us := 0
	var max_work_us := 0
	var batches := 1
	# 五类街景的格号在生成点位时已经确定。只在这次建场内按主表暂存，分格逐类取走，不让格内编号常驻两份。
	var split_kinds := false
	var kind_buckets := {}

	# 整张图集可能一次同步转码就超过预算。各段用同一个工作时钟，跨帧时扣除等待，
	# 避免把等待绘制算成解码，或把上一个阶段的时间算到下一个阶段。
	var section_start := started
	var work := {}

	func finish(label: String) -> void:
		if tree == null:
			return
		var now := Time.get_ticks_usec() - wait_us
		work[label] = now - section_start
		section_start = now

	func over_budget(reserve_us := 2000) -> bool:
		# 给下一个 128 项小批、格子提交或整图调用留余量，不能等已超过 40 毫秒才让帧。
		return tree != null and Time.get_ticks_usec() - started + reserve_us >= BUILD_SLICE_US

	func mark_work() -> int:
		var now := Time.get_ticks_usec()
		max_work_us = maxi(max_work_us, now - started)
		return now

	func next_frame() -> void:
		# 等帧时间单独累计，PF-55 的道具工作耗时才能继续和历史读数对比。
		var before := mark_work()
		await tree.process_frame
		started = Time.get_ticks_usec()
		wait_us += started - before
		batches += 1


func build(tree: SceneTree = null) -> int:
	var slices := _BuildSlices.new()
	# 单独关闭道具分帧，用同一分层地图包和 PF-55 的其余阶段做黑场对照。
	# 总开关与单项对照需共用PF-55b 的取值。
	if tree != null and not PerfFlags.baseline("PF-55b"):
		slices.tree = tree
		# 全部格子就绪后一起显示，避免黑场内反复绘制半成品。
		hide()
		set_process(false)
	_rng.seed = 909
	if Cel.baseline():
		var sh := Shader.new()
		sh.code = PROP_SHADER
		_prop_mat = ShaderMaterial.new()
		_prop_mat.shader = sh
		_prop_mat.set_shader_parameter("srgb_in", not Cel.compat())
	else:
		# PF-55i：并进 city_cel 的合并着色器（原 PROP_SHADER 留作 --pf55i-baseline 对照）：
		# 顶点色 × 1、自发光 ×12、交界网点 0.22，与原着色器同一套公式；远树 lod_far 照旧只改 uniform
		_prop_mat = Cel.unified_mat()
		_prop_mat.set_shader_parameter("use_vcol", true)
		_prop_mat.set_shader_parameter("glow_k", 12.0)
		_prop_mat.set_shader_parameter("cel_soft", 0.22)
	var data: Object = world.get("d")
	var pr: Dictionary = data.call("props")
	# 串行等待各类，保留广告、树、屋顶和车原来的随机数消费顺序。
	slices.finish("准备")
	await _build_atlas(slices)
	slices.finish("图集")
	await _build_boards(pr.get("boards", []), slices)
	slices.finish("广告")
	# PF-52b：包里有烘好的路面漆就画进地面着色器，不再建 4.6 万个贴地实例；旧包 / 对照开关照旧建
	if not await _bind_road_paint(slices):
		# 精简表没有完整标线；只有贴图失败才补读，旧实例仍用原始行和顺序。
		var markings: Dictionary = data.call("marking_props")
		await _build_markings(markings.get("stripes", []), markings.get("dashes", []), slices)
	slices.finish("路面漆")
	# 点位尚在手中时直接写爆破查询格，省下建场最后一轮按种类重扫。全部完成才开放索引。
	_blast_kind_grid = {}
	var args := OS.get_cmdline_user_args()
	slices.split_kinds = not args.has("--city-nocell")
	await _build_kind("lamp", _lamp_mesh(), pr.get("lamps", []), slices)
	await _build_kind("signal", _signal_mesh(), pr.get("signals", []), slices)
	await _build_kind("pole", _pole_mesh(), pr.get("poles", []), slices)
	# 手机近树本来就要保留世界变换。在首次写主表时存下同一个值，分格不再跨引擎回读。
	# 对照、桌面和不切格的入口仍不分配这张表，分格直接沿用同一次判定。
	var lite_trees := bool(world.get("mobile")) and not args.has("--city-nocell") and not PerfFlags.baseline("PF-52c", args)
	var trees: Array = pr.get("trees", [])
	if not trees.is_empty():
		await _build_kind("tree", _tree_mesh(), trees, slices, lite_trees)
	var hedges: Array = pr.get("hedges", [])
	if not hedges.is_empty():
		await _build_kind("hedge", _hedge_mesh(), hedges, slices)
	await _build_wires(pr.get("poles", []), slices)
	await _build_roof(pr.get("roof", []), slices)
	# 烘焙仅排除 360 米以外肯定不用的行，保留原顺序和运行时筛选，车的位置与随机数不变。
	await _build_cars(pr.get("car_dashes", pr.get("dashes", [])), slices)
	slices.finish("街景")
	await _cellize_all(slices, args, lite_trees)
	slices.finish("分格")
	await _build_bld_index(slices)
	_blast_ready = true
	slices.finish("索引")
	if slices.tree != null:
		if slices.over_budget():
			await slices.next_frame()
		show()
		set_process(true)
		slices.mark_work()
		slices.finish("显示")
		print("[city] 道具分帧：%d 批，工作最长=%.2f ms｜分项微秒=%s｜等帧微秒=%d" % [
			slices.batches, slices.max_work_us / 1000.0, slices.work, slices.wait_us])
	return slices.wait_us


## 藏掉主表 mm 的第 i 个实例（切了格子的话格子里那个也藏）
func _hide(mm: MultiMesh, i: int) -> void:
	var z := Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO)
	var t0 := mm.get_instance_transform(i)
	if t0.basis.get_scale().length_squared() > 1.0e-6:      # 藏之前的样子记下来，restore() 放回去（已经藏着的不记）
		if not _hidden.has(mm):
			_hidden[mm] = {}
		(_hidden[mm] as Dictionary)[i] = t0
		if _kinds.has("tree") and mm==_kinds["tree"]["mm"]:
			var foot:=Vector2(t0.origin.x,t0.origin.z)
			shadow_cap.lower(Rect2(foot-Vector2.ONE*4.8,Vector2.ONE*9.6),t0.origin.y)
		contact_revision += 1
	mm.set_instance_transform(i, z)
	if _streets != null:
		_streets.dirty = true
	if mm == _tree_master:
		if _tree_vista:
			_tree_vista.set_instance_transform(i,z)
		_tree_dirty = true      # PF-52c：近处整模表里可能有这棵，下一帧重排
	var c: Variant = _cells.get(mm)
	if c != null and not c.has("stream"):
		var li: int = (c["li"] as PackedInt32Array)[i]
		for cm: MultiMesh in (c["g"] as Array)[(c["ci"] as PackedInt32Array)[i]]:
			cm.set_instance_transform(li, z)


## 2026-12-15 场景复原（首领打完，boss_kit/bk_restore.gd）：打掉的牌子 / 灯杆 / 树 / 屋顶机组放回原处，掀飞的车回原位。没坏过 = 空操作
var _hidden := {}                  # 主表 MultiMesh → {第几个: 藏之前的变换}

func restore() -> int:
	shadow_cap.clear()
	var n := 0
	if extra != null:
		n += int(extra.call("restore"))
	for mm: MultiMesh in _hidden:
		var rows: Dictionary = _hidden[mm]
		var c: Variant = _cells.get(mm)
		for i: int in rows:
			var t: Transform3D = rows[i]
			mm.set_instance_transform(i, t)
			if mm==_tree_master and _tree_vista:
				_tree_vista.set_instance_transform(i,t)
			if c != null and not c.has("stream"):
				# 格子的节点放在格子中心：实例变换要减掉（同 _cellize）
				var ctr := Vector3((floorf(t.origin.x / CELL) + 0.5) * CELL, 0.0, (floorf(t.origin.z / CELL) + 0.5) * CELL)
				for cm: MultiMesh in (c["g"] as Array)[(c["ci"] as PackedInt32Array)[i]]:
					cm.set_instance_transform((c["li"] as PackedInt32Array)[i], Transform3D(t.basis, t.origin - ctr))
			n += 1
	if not _hidden.is_empty():
		contact_revision += 1
	_hidden.clear()
	for e: Array in _board_info:
		e[3] = true
	for name: String in _kinds:
		var alive: PackedByteArray = _kinds[name]["alive"]
		alive.fill(1)
		_kinds[name]["alive"] = alive
	if _tree_master != null:
		# PF-52c 近处整模：上面把低模格全放回来了，近处那批清空、下一帧重挑（会再把它们在低模格里藏掉）
		_tree_near_set = {}
		_tree_dirty = true
	for i in _car_st.size():
		var cs: Dictionary = _car_st[i]
		if not cs.has("p0"):
			continue
		cs["p"] = cs["p0"]
		cs["q"] = cs["q0"]
		cs["v"] = Vector3.ZERO
		cs["w"] = Vector3.ZERO
		cs["fly"] = false
		cs.erase("p0")
		cs.erase("q0")
		_cars.set_instance_transform(i, Transform3D(cs["q"], cs["p"]))
		n += 1
	if not is_inside_tree():      # 复原演出放到一半退游戏
		return n
	_update_parked(true)
	if _streets != null:
		_streets.dirty = true
		_streets.update(get_viewport().get_camera_3d(),_hidden)
	return n


## 各种道具多远不画（米）：手机近一点。树：TREE_NEAR 以内整模、以外低模（远到 TREE_FAR 不画）
const TREE_NEAR := 420.0
const TREE_FAR := 1500.0

## PF-52c（多边形方案 4.6，2026-12-10 用户同意）：Web / 手机档（world.mobile，和 Vfx.lite 同一档）树 120 米外换低模、400 米外不画。
## 桌面档仍是上面的 420 / 1500。为什么不直接把格子的可见距离改成 120：引擎按格子包围盒中心算距离，240 米格的中心
## 离镜头 120 米时，格子里最近的树可能就在脚边。所以 lite 档改成：
##   · 格子只放低模（名字不带 _lo，PF-55 探针照旧数到 3271 棵），远端按 TREE_FAR_LITE 加半条格子对角线整格剔除，
##     格内再由 PROP_SHADER 的 lod_far 逐棵在最后 TREE_FAR_FADE 米缩没；
##   · 镜头 TREE_NEAR_LITE 米内的树由一张「近处整模」MultiMesh 画（逐棵按真实距离挑，带滞回），这些树在低模格里同时藏掉。
##     挑选按镜头每移动 TREE_TICK_MOVE 米、最多每 TREE_TICK_US 一次，只查镜头周围 TREE_GRID 米的格子（约百棵）。
const TREE_NEAR_LITE := 120.0
const TREE_FAR_LITE := 400.0
const TREE_FAR_FADE := 40.0
const TREE_HYST := 12.0           # 进 120 米换整模，出 132 米才换回低模，镜头在边上晃时不来回跳
const TREE_NEAR_CAP := 192        # 近处整模最多几棵，超出的继续画低模（不报错、不扩容）
const TREE_GRID := 60.0
const TREE_TICK_MOVE := 4.0
const TREE_TICK_US := 100_000

var tree_lod := false             # 探针读：lite 档近整模 / 远低模分档在不在用
var _tree_stream: MultiMeshInstance3D
var _leaf_eye:=Vector3.INF
var _leaf_dir:=Vector3.ZERO
var _leaf_angle:=-2.
var _tree_master: MultiMesh
var _tree_vista: MultiMesh
var _tree_far_mat: ShaderMaterial
var _tree_near: MultiMeshInstance3D
var _tree_xf: Array[Transform3D] = []
var _tree_grid := {}              # 格（Vector2i）→ PackedInt32Array 主表编号
var _tree_grid_n := 0             # 循环世界一圈几格（0 = 不循环）
var _tree_grid_size := TREE_GRID
var _tree_period := 0.0
var _tree_near_set := {}          # 主表编号 → 偏移（循环世界里取离镜头最近的那份）
var _tree_cam := Vector3.INF
var _tree_tick_at := 0
var _tree_dirty := false
# PF-182：近处整模拆成两张表。主画面只画镜头圆锥里的，投影表只留影子落得进日照阴影范围的。
# 原来一张表画两趟，现在两张各画一趟，绘制次数不变，背后的树不再进主画面。
const TREE_SHADE := 80.0           # 手机日照阴影 80 米（city_level_env.gd），玩家调高阴影档时跟着放宽
const TREE_SLACK := 22.0           # 树冠大小和两次重排之间的平移都含在内，和远树同值
const TREE_SHADOW_SLACK := 45.0    # 傍晚太阳仰角约 15 度，树影近 40 米，画面外多留一圈，影子不会缺
var _tree_shade: MultiMeshInstance3D
var _near_rows: Array[Transform3D] = []
var _near_eye := Vector3.INF
var _near_dir := Vector3.ZERO
var _near_cone := -2.0
var _near_sun := 0.0


func _cellize_all(slices: _BuildSlices, args: PackedStringArray, lite_trees: bool) -> void:
	if args.has("--city-nocell"):      # 对照开关：不切格子（一种道具一整张）
		return
	var mobile := bool(world.get("mobile"))
	var k := 0.7 if mobile else 1.0
	# PF-96：手机档按实测减批次和小道具投影，同一参数回退这两项以便在相同机位对照。
	# PF-96：主控 2026-12-11 改为默认关（真机证明华为涩谷卡在 CPU，减绘制不提帧率；关小道具投影是画面取舍，用户未确认）。
	# --pf96-on 打开（留给 iPhone / 画质档位）；--pf96-baseline 照旧强制关
	# 总开关与单项对照需共用PF-96 的取值。
	var pf96 := mobile and args.has("--pf96-on") and not PerfFlags.baseline("PF-96", args)
	var data: Object = world.get("d")
	if data.get("coast") != null and float(data.get("period")) <= 0.0 and not pf96:
		_streets = StreetBins.new()
	var plan := {"lamp": 650.0, "signal": 650.0, "pole": 500.0, "hedge": 450.0, "Wires": 350.0, "RoofUnits": 900.0,
			"Markings": 600.0, "BoardFrames": 900.0, "Boards": 1300.0}
	for ch: Node in get_children():
		if not (ch is MultiMeshInstance3D):
			continue
		var nm := String(ch.name)
		if nm == "tree" and lite_trees:
			_tree_far_mat = _prop_mat.duplicate() as ShaderMaterial
			CityLite.join(_tree_far_mat)
			_tree_far_mat.set_shader_parameter("lod_far", TREE_FAR_LITE)
			_tree_far_mat.set_shader_parameter("lod_fade", TREE_FAR_FADE)
			var tmi := ch as MultiMeshInstance3D
			var tmm := tmi.multimesh          # _cellize 末尾会释放 tmi，主表先拿在手里
			var hi_mesh := tmm.mesh
			var shadow := tmi.cast_shadow
			if _streets!=null:
				# 非循环地图没有镜像。缓冲容量仍是一份原树表，只上传可见区间，保留树的原编号。
				var pool:=MultiMesh.new()
				pool.transform_format=MultiMesh.TRANSFORM_3D
				pool.mesh=_tree_mesh_lo()
				pool.instance_count=tmm.instance_count
				pool.visible_instance_count=0
				tmi.multimesh=pool
				tmi.material_override=_tree_far_mat
				tmi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				tmi.visible=false
				_tree_stream=tmi
				_cells[tmm]={"g":[[pool]],"stream":true}
			else:
				await _cellize(tmi, TREE_FAR_LITE + CELL * 0.7072, slices, null, 0.0, 0.0, _tree_mesh_lo(), _tree_far_mat)
			_build_tree_near(tmm, hi_mesh, shadow)
		elif nm == "tree":
			await _cellize(ch as MultiMeshInstance3D, 0.0, slices, _tree_mesh_lo(), TREE_NEAR * k, TREE_FAR * k)
		elif _streets != null and mobile and not _pf182_base and nm in ["Boards", "BoardFrames"]:
			# 全城牌和框合计约五千个三角，按格拆开反而多十来次绘制。主表直接留在场上画，
			# 掉牌、藏框和复原本来就写主表的原编号，不经过格内编号。
			continue
		elif _streets != null and StreetBins.RANGE.has(nm):
			var far: Mesh = _signal_mesh(true) if nm=="signal" and signal_material!=null else null
			_streets.track(ch as MultiMeshInstance3D,mobile,"",far)
			if slices.over_budget():
				await slices.next_frame()
		elif plan.has(nm):
			var mi := ch as MultiMeshInstance3D
			# 这几类投影在近景重复提交整格实例；关闭源节点投影，格子和循环镜像会继承。
			if pf96 and nm in ["lamp", "signal", "pole", "hedge", "BoardFrames", "RoofUnits"]:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# 广告面、框和屋顶设备每实例图元少，合邻格省提交；密集道具继续用细格保留剔除粒度。
			var cell_size := CELL * 2.0 if pf96 and nm in ["Boards", "BoardFrames", "RoofUnits"] else CELL
			await _cellize(mi, float(plan[nm]) * k, slices, null, 0.0, 0.0, null, null, cell_size)


## mesh_only / mat_only（PF-52c，lite 档的树）：格子只放这一种网格、用这一个材质，按远处低模处理（不投影）
func _cellize(mi: MultiMeshInstance3D, vis_end: float, slices: _BuildSlices, lo_mesh: Mesh = null, lo_at := 0.0, lo_end := 0.0,
		mesh_only: Mesh = null, mat_only: Material = null, cell_size := CELL) -> void:
	var mm := mi.multimesh
	var n := mm.instance_count
	if n == 0:
		return
	# 同一主表的通道开关在分格时不变，避免每个实例反复跨脚本读取引擎属性。
	var colors := mm.use_colors
	var custom := mm.use_custom_data
	# 五类街景的爆破点就是主表变换原点。按同一主表取点分桶，避免只为坐标回读整份变换。
	var kind: Dictionary = _kinds.get(String(mi.name), {})
	# 字典取值是 Variant，显式写出布尔类型以免导出时推断失败。
	var use_points: bool = kind.get("mm") == mm
	var points: PackedVector3Array = kind["pts"] if use_points else PackedVector3Array()
	# 广告牌和屋顶设备建场时已按主表顺序保存变换或位置。若提前隐藏过实例，仍以主表为准。
	var board_source := mm == _boards and _board_info.size() == n and not _hidden.has(mm)
	var roof_source := mm == _roof and _roof_info.size() == n and not _hidden.has(mm)
	# 只有同一主表和同一格宽才复用初建分桶。广告、路面等仍在此处取当前变换，不改变提前隐藏的处理。
	var cache_tree := mesh_only != null and mi.name == &"tree"
	var buckets: Dictionary = slices.kind_buckets.get(mm, {}) if use_points and cell_size == CELL else {}
	slices.kind_buckets.erase(mm)
	if buckets.is_empty():
		# 路面漆主表有数万项，分桶扫描本身也要让帧。
		for i in n:
			if i % BUILD_CHECK_EVERY == 0 and slices.over_budget():
				await slices.next_frame()
			var o: Vector3
			if use_points:
				o = points[i]
			elif board_source:
				o = ((_board_info[i] as Array)[1] as Transform3D).origin
			elif roof_source:
				o = (_roof_info[i] as Array)[1]
			else:
				o = mm.get_instance_transform(i).origin
			# 分桶和格心使用同一网格尺度，主表编号仍映射回对应格内实例。
			var key := Vector2i(floori(o.x / cell_size), floori(o.z / cell_size))
			# 每格只有首项需要建数组，其余项一次查找即可追加，避免每个实例都查两遍字典。
			var bucket: Variant = buckets.get(key)
			if bucket == null:
				buckets[key] = [i]
			else:
				(bucket as Array).append(i)
	var ci := PackedInt32Array()
	ci.resize(n)
	var li := PackedInt32Array()
	li.resize(n)
	var groups: Array = []
	var meshes: Array = [mm.mesh] if lo_mesh == null else [mm.mesh, lo_mesh]
	if mesh_only != null:
		meshes = [mesh_only]
	# 仍按首次遇到的格子和原实例顺序写索引，破坏按主表编号就能找到同一实例。
	for key: Vector2i in buckets:
		if slices.over_budget():
			await slices.next_frame()
		var idx: Array = buckets[key]
		var ctr := Vector3((float(key.x) + 0.5) * cell_size, 0.0, (float(key.y) + 0.5) * cell_size)
		# 同格各级的原点和索引相同。世界平移只移动原点，省去逐实例拆出旋转缩放再重建变换。
		var offset := -ctr
		var group_id := groups.size()
		var g: Array = []
		for lv in meshes.size():
			var cm := MultiMesh.new()
			cm.transform_format = MultiMesh.TRANSFORM_3D
			cm.use_colors = colors
			cm.use_custom_data = custom
			cm.mesh = meshes[lv]
			cm.instance_count = idx.size()
			# 密集格也要检查预算；格子节点等整张 MultiMesh 写齐后再挂树。
			for j in idx.size():
				if j % BUILD_CHECK_EVERY == 0 and slices.over_budget():
					await slices.next_frame()
				var i: int = idx[j]
				var t: Transform3D
				if cache_tree:
					t = _tree_xf[i]
				elif board_source:
					t = (_board_info[i] as Array)[1]
				else:
					t = mm.get_instance_transform(i)
				cm.set_instance_transform(j, t.translated(offset))
				if colors:
					cm.set_instance_color(j, mm.get_instance_color(i))
				if custom:
					# 完整广告主表的自定义值与掉牌时使用的值同源，避免逐张回读。其他主表仍按实际通道复制。
					var data: Color = (_board_info[i] as Array)[2] if board_source else mm.get_instance_custom_data(i)
					cm.set_instance_custom_data(j, data)
				if lv == 0:
					ci[i] = group_id
					li[i] = j
			var cmi := MultiMeshInstance3D.new()
			cmi.multimesh = cm
			cmi.material_override = mi.material_override if mat_only == null else mat_only
			cmi.cast_shadow = mi.cast_shadow if mesh_only == null else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			cmi.position = ctr
			cmi.name = "%s_%d_%d%s" % [mi.name, key.x, key.y, "_lo" if lv == 1 else ""]
			if lo_mesh == null:
				cmi.visibility_range_end = vis_end
			elif lv == 0:
				cmi.visibility_range_end = lo_at
			else:
				cmi.visibility_range_begin = lo_at
				cmi.visibility_range_end = lo_end
				cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(cmi)
			g.append(cm)
		groups.append(g)
	_cells[mm] = {"g": groups, "ci": ci, "li": li}
	remove_child(mi)
	mi.queue_free()


## PF-52c：世界变换和查找格已在摆放、分桶时按原编号建好，这里只挂近树容器。
## 运行时只改这张小表（≤ TREE_NEAR_CAP 个实例）的前缀，不新建节点、不新建材质。
func _build_tree_near(mm: MultiMesh, hi_mesh: Mesh, shadow: GeometryInstance3D.ShadowCastingSetting) -> void:
	if not _cells.has(mm) or not _kinds.has("tree"):
		return
	# 挂在普通 Node3D 下面：镜像只索引道具的直接子几何体，PF-55 探针也只数直接子节点，近处整模不会被复制或多数一遍。
	var holder := Node3D.new()
	holder.name = "TreeNearRoot"
	add_child(holder)
	var nm := MultiMesh.new()
	nm.transform_format = MultiMesh.TRANSFORM_3D
	nm.mesh = hi_mesh
	nm.instance_count = TREE_NEAR_CAP
	nm.visible_instance_count = 0
	_tree_near = MultiMeshInstance3D.new()
	_tree_near.name = "TreeNear"
	_tree_near.multimesh = nm
	_tree_near.material_override = _prop_mat
	_tree_near.cast_shadow = shadow
	holder.add_child(_tree_near)
	if not _pf182_base:
		# 镜头脚本的次序是 20，演出机位最晚到 30。排在它们后面，按这一帧最终的机位筛，快速转镜头也不会晚一帧才补树。
		process_priority = 40
		if shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			var cast := MultiMesh.new()
			cast.transform_format = MultiMesh.TRANSFORM_3D
			cast.mesh = hi_mesh
			cast.instance_count = TREE_NEAR_CAP
			cast.visible_instance_count = 0
			_tree_shade = MultiMeshInstance3D.new()
			_tree_shade.name = "TreeShade"
			_tree_shade.multimesh = cast
			_tree_shade.material_override = _prop_mat
			_tree_shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			holder.add_child(_tree_shade)
			_tree_near.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tree_master = mm
	tree_lod = true
	_tree_dirty = true


## 给高空的两三角树冠保留主表的编号。只在进场复制一次，爆炸和还原按编号改同一棵。
func tree_vista() -> MultiMesh:
	if _tree_vista or not _tree_master or _tree_period>0.0:
		return _tree_vista
	var poses:=_tree_master.buffer
	if poses.size()!=_tree_master.instance_count*12:
		return null
	_tree_vista=MultiMesh.new()
	_tree_vista.transform_format=MultiMesh.TRANSFORM_3D
	_tree_vista.mesh=QuadMesh.new()
	_tree_vista.instance_count=_tree_master.instance_count
	_tree_vista.buffer=poses
	_tree_vista.custom_aabb=AABB(Vector3(-970.,-24.,-970.),Vector3(1940.,128.,1940.))
	return _tree_vista


func _tree_key(x: float, z: float) -> Vector2i:
	if _tree_grid_n <= 0:
		return Vector2i(floori(x / _tree_grid_size), floori(z / _tree_grid_size))
	var h := _tree_period * 0.5
	return Vector2i(posmod(floori((x + h) / _tree_grid_size), _tree_grid_n), posmod(floori((z + h) / _tree_grid_size), _tree_grid_n))


## 低模格里第 i 棵的变换：主表变换平移到格子中心（和 _cellize 同一算法）
func _tree_cell_xf(i: int) -> Transform3D:
	var t := _tree_xf[i]
	var ctr := Vector3((floorf(t.origin.x / CELL) + 0.5) * CELL, 0.0, (floorf(t.origin.z / CELL) + 0.5) * CELL)
	return Transform3D(t.basis, t.origin - ctr)


# 低模沿用原 400 米末端渐隐。相机转动和移动的滞回包含在圆锥外扩与 20 米的边界中。
# 只在近档交接、毁坏复原或离开上次覆盖范围时重排。非循环的低档才会进来。
func _compact_trees() -> void:
	var cam:=get_viewport().get_camera_3d()
	if cam==null or not _tree_master:
		return
	var eye:=to_local(cam.global_position)
	var aim:=-cam.global_basis.z
	var cone:=StreetBins.frustum_cos(cam)
	if eye.distance_squared_to(_leaf_eye)<121. and StreetBins.holds(_leaf_angle,_leaf_dir,cone,aim,.979,_pf182_base):
		return
	_leaf_dir=aim
	_leaf_eye=eye
	_leaf_angle=cone
	var pool:=_tree_stream.multimesh
	var living:PackedByteArray=_kinds["tree"]["alive"]
	const D := TREE_FAR_LITE+14.
	var start:=_tree_key(eye.x-D,eye.z-D)
	var end:=_tree_key(eye.x+D,eye.z+D)
	var count:=0
	var dxz:=Vector2(aim.x,aim.z)
	var half:=_tree_grid_size*.5
	for z in range(start.y,end.y+1):
		for x in range(start.x,end.x+1):
			var records:Variant=_tree_grid.get(Vector2i(x,z))
			if records==null:
				continue
			var center:=Vector2(x*_tree_grid_size+half-eye.x,z*_tree_grid_size+half-eye.z)
			if center.length_squared()>(D+half*1.415)*(D+half*1.415):
				continue
			if center.dot(dxz)< -half*1.42-23.-absf(aim.y)*(absf(eye.y)+128.) and cone>=0.:
				continue
			for i in records as PackedInt32Array:
				if not living[i] or _tree_near_set.has(i):
					continue
				var p:=_tree_xf[i].origin-eye
				var r2:=p.length_squared()
				if r2>D*D or p.dot(aim)<sqrt(r2)*cone-22.:
					continue
				pool.set_instance_transform(count,_tree_xf[i])
				count+=1
	pool.visible_instance_count=count
	_tree_stream.visible=count>0
	if count:
		_tree_stream.custom_aabb=AABB(eye-Vector3.ONE*440.,Vector3.ONE*880.)


func _tick_tree_lod() -> void:
	if not tree_lod or not is_instance_valid(_tree_near):
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cp := to_local(cam.global_position)
	var now := Time.get_ticks_usec()
	if not _tree_dirty and (cp.distance_squared_to(_tree_cam) < TREE_TICK_MOVE * TREE_TICK_MOVE or now - _tree_tick_at < TREE_TICK_US):
		return
	_tree_dirty = false
	_tree_cam = cp
	_tree_tick_at = now
	var kd: Dictionary = _kinds["tree"]
	var pts: PackedVector3Array = kd["pts"]
	var alive: PackedByteArray = kd["alive"]
	var cells: Dictionary = _cells[_tree_master]
	var groups: Array = cells["g"]
	var ci: PackedInt32Array = cells.get("ci",PackedInt32Array())
	var li: PackedInt32Array = cells.get("li",PackedInt32Array())
	# 镜头折回本格后查周围几格；循环世界里每棵取离镜头最近的那份（偏移整周期）
	var reach := TREE_NEAR_LITE + TREE_HYST
	var want := {}
	var lo := _tree_key(cp.x - reach, cp.z - reach)
	var span := ceili(reach * 2.0 / _tree_grid_size) + 1
	for gx in span:
		for gz in span:
			var key := Vector2i(lo.x + gx, lo.y + gz)
			if _tree_grid_n > 0:
				key = Vector2i(posmod(key.x, _tree_grid_n), posmod(key.y, _tree_grid_n))
			var ids: Variant = _tree_grid.get(key)
			if ids == null:
				continue
			for i: int in ids as PackedInt32Array:
				if alive[i] == 0 or want.has(i) or want.size() >= TREE_NEAR_CAP:
					continue
				var p := pts[i]
				var off := Vector3.ZERO
				if _tree_period > 0.0:
					off.x = roundf((cp.x - p.x) / _tree_period) * _tree_period
					off.z = roundf((cp.z - p.z) / _tree_period) * _tree_period
				var lim := TREE_NEAR_LITE + (TREE_HYST if _tree_near_set.has(i) else 0.0)
				if (p + off).distance_squared_to(cp) < lim * lim:
					want[i] = off
	# 离开近处的还给低模格（被打掉的保持藏着），新进来的在低模格里藏掉
	var zero := Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO)
	for i: int in _tree_near_set:
		if _tree_stream==null and not want.has(i) and alive[i] != 0:
			(groups[ci[i]][0] as MultiMesh).set_instance_transform(li[i], _tree_cell_xf(i))
	for i: int in want:
		if _tree_stream==null and not _tree_near_set.has(i):
			(groups[ci[i]][0] as MultiMesh).set_instance_transform(li[i], zero)
	_tree_near_set = want
	_leaf_eye=Vector3.INF
	if not _pf182_base:
		_near_rows.clear()
		for i: int in want:
			var pose := _tree_xf[i]
			pose.origin += want[i] as Vector3
			_near_rows.append(pose)
		_near_eye = Vector3.INF
		return
	var nm := _tree_near.multimesh
	var j := 0
	var box := AABB()
	for i: int in want:
		var t := _tree_xf[i]
		t.origin += want[i] as Vector3
		nm.set_instance_transform(j, t)
		box = AABB(t.origin, Vector3.ZERO) if j == 0 else box.expand(t.origin)
		j += 1
	nm.visible_instance_count = j
	# 树高约 7 米、冠宽约 5 米；包围盒跟着这批树走，剔除才有效
	_tree_near.custom_aabb = box.grow(8.0) if j > 0 else AABB(cp, Vector3.ONE)


## 日照阴影照多远。手机默认 80 米，画质「高」会拉到 230 米（quality.gd 的 _set_shadow），稳帧还会收放，按当前值取。
func _sun_reach() -> float:
	var sun := world.get_parent().get("sun") as DirectionalLight3D
	return maxf(TREE_SHADE, sun.directional_shadow_max_distance) if sun != null else TREE_SHADE


## PF-182：近处整模名单仍由 _tick_tree_lod 按距离定（低模避让照旧），这里只决定哪几棵交给主画面、哪几棵交给阴影。
func _show_near_trees() -> void:
	if _pf182_base or not tree_lod or not is_instance_valid(_tree_near):
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var eye := to_local(cam.global_position)
	var aim := -cam.global_basis.z
	var cone := StreetBins.frustum_cos(cam)
	var lit := _sun_reach()
	var seen := _tree_near.multimesh
	var cast: MultiMesh = null
	if _tree_shade != null:
		cast = _tree_shade.multimesh
		# 海岸、樱丘和氛围会给近树换网格和材质，投影跟着用同一份。镜头不动时也要换，所以排在下面的沿用判断之前。
		if cast.mesh != seen.mesh:
			cast.mesh = seen.mesh
		if _tree_shade.material_override != _tree_near.material_override:
			_tree_shade.material_override = _tree_near.material_override
	if lit == _near_sun and eye.distance_squared_to(_near_eye) < 16.0 and StreetBins.holds(_near_cone, _near_dir, cone, aim, 0.978, false):
		return
	_near_eye = eye
	_near_dir = aim
	_near_cone = cone
	_near_sun = lit
	# 身后的树影子也会落进画面，日照阴影范围内的全留。更远的只留画面附近的。
	var keep2 := (lit + 2.0) * (lit + 2.0)
	var n := 0
	var m := 0
	var box := AABB()
	var dark := AABB()
	for pose: Transform3D in _near_rows:
		var v := pose.origin - eye
		var r2 := v.length_squared()
		var edge := sqrt(r2) * cone - v.dot(aim)      # 越大越靠画面外，负数在外扩的圆锥里
		if edge <= TREE_SLACK:
			seen.set_instance_transform(n, pose)
			box = AABB(pose.origin, Vector3.ZERO) if n == 0 else box.expand(pose.origin)
			n += 1
		if cast != null and (r2 < keep2 or edge <= TREE_SHADOW_SLACK):
			cast.set_instance_transform(m, pose)
			dark = AABB(pose.origin, Vector3.ZERO) if m == 0 else dark.expand(pose.origin)
			m += 1
	seen.visible_instance_count = n
	_tree_near.visible = n > 0
	if n > 0:
		_tree_near.custom_aabb = box.grow(8.0)
	if cast != null:
		cast.visible_instance_count = m
		_tree_shade.visible = m > 0
		if m > 0:
			_tree_shade.custom_aabb = dark.grow(8.0)


# ---------- 广告 ----------

func _build_atlas(slices: _BuildSlices) -> void:
	# 印刷、灯箱、电视共用一个数组，各张广告独立缩小，远看不会混入相邻广告。
	var flags := OS.get_cmdline_user_args()
	var tree := get_tree() if is_inside_tree() else Engine.get_main_loop() as SceneTree
	var content: Node = tree.root.get_node_or_null("Content") if tree != null else null
	if not flags.has("--pf55m-baseline") and not flags.has("--pf62b-baseline") and content != null and bool(content.call("is_ready", ATLAS_PACK)):
		var book := CityArt.fetch(content, "textures/hb_channel.png", "TextureLayered") as TextureLayered
		if book != null and book.get_layers() == 48:
			board_mat = ShaderMaterial.new()
			board_mat.shader = CityLite.pick(SH_BOARD)
			CityLite.join(board_mat)
			board_mat.set_shader_parameter("channel", book)
			board_mat.set_shader_parameter("on_air", true)
			return
	# PF-55m：先取涩谷内容包里烘好的 Basis 图集（自带 mipmap），取不到才现拼
	# 总开关与单项对照需共用PF-55m 的取值。
	if not PerfFlags.baseline("PF-55m"):
		var baked := _baked_atlas()
		if baked != null:
			atlas = baked
			board_mat = ShaderMaterial.new()
			board_mat.shader = CityLite.pick(SH_BOARD)
			CityLite.join(board_mat)
			board_mat.set_shader_parameter("atlas", atlas)
			return
	var img := Image.create_empty(2048, 2048, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.1, 0.1, 0.12))
	# 每张图拼完后可让帧，保留原图集布局和纹理采样方式。
	for i in 24:
		if slices.over_budget():
			await slices.next_frame()
		var src := _load_img(ADS + "wide_%02d.png" % i)
		if src != null:
			src.resize(512, 256, Image.INTERPOLATE_BILINEAR)
			img.blit_rect(src, Rect2i(0, 0, 512, 256), Vector2i((i % 4) * 512, (i / 4) * 256))
	for i in 16:
		if slices.over_budget():
			await slices.next_frame()
		var src := _load_img(ADS + "tall_%02d.png" % i)
		if src != null:
			src.resize(128, 512, Image.INTERPOLATE_BILINEAR)
			img.blit_rect(src, Rect2i(0, 0, 128, 512), Vector2i(i * 128, 1536))
	# mipmap 与纹理上传都是整张图的引擎调用，各自占一个黑场批次。
	if slices.tree != null:
		await slices.next_frame()
	img.generate_mipmaps()
	if slices.tree != null:
		await slices.next_frame()
	atlas = ImageTexture.create_from_image(img)
	board_mat = ShaderMaterial.new()
	board_mat.shader = CityLite.pick(SH_BOARD)
	CityLite.join(board_mat)
	board_mat.set_shader_parameter("atlas", atlas)


## PF-62b：进场已持有内容包，图集直接取用；下载失败时留给调用方现拼，避免建场时重复请求。
## 经自动加载节点 /root/Content 调用，供 --check-only 和 -s 自检脚本共用。
func _baked_atlas() -> Texture2D:
	var tree: SceneTree = get_tree() if is_inside_tree() else Engine.get_main_loop() as SceneTree
	var content: Node = tree.root.get_node_or_null("Content") if tree != null else null
	if content == null:
		return null
	# 迁包后不能由总开关跳过持包，仅保留显式的 PF-62b 旧对照。
	var legacy: bool = PerfFlags.baseline("PF-62b")
	if legacy:
		# 对照旧的检查顺序，保留没有挂载资源时直接现拼的行为。
		var path: String = String(content.call("path", ATLAS_PACK, ATLAS_BAKED))
		if path.is_empty() or not ResourceLoader.exists(path):
			return null
		if not bool(content.call("ensure", ATLAS_PACK)):
			content.call("release", ATLAS_PACK)
			return null
	elif not bool(content.call("is_ready", ATLAS_PACK)):
		return null
	var t: Texture2D = content.call("load_res", ATLAS_PACK, ATLAS_BAKED, "Texture2D") as Texture2D
	if legacy:
		content.call("release", ATLAS_PACK)
	# 尺寸不对（换了图集布局没重烘）就不用，免得 cell_uv 对不上
	if t != null and (t.get_width() != 2048 or t.get_height() != 2048):
		push_warning("[city] 烘好的广告图集尺寸 %dx%d 不是 2048²，改为现拼" % [t.get_width(), t.get_height()])
		return null
	return t


func _load_img(path: String) -> Image:
	if not ResourceLoader.exists(path):
		# 美术刚换进来、还没导入：直接读文件（只在编辑器 / 源码目录下有效）
		if FileAccess.file_exists(path):
			var raw := Image.load_from_file(ProjectSettings.globalize_path(path))
			if raw != null:
				raw.convert(Image.FORMAT_RGBA8)
			return raw
		return null
	var t := load(path) as Texture2D
	if t == null:
		return null
	var im := t.get_image()
	if im == null:
		return null
	if im.is_compressed():
		im.decompress()
	im.convert(Image.FORMAT_RGBA8)
	return im


func _build_boards(list: Array, slices: _BuildSlices) -> void:
	# 掉牌记录已经按绘制顺序持有变换和自定义值，直接读取本次新增段，避免同时维护两张临时表。
	var first := _board_info.size()
	var fr: Array[Transform3D] = []
	var screen := 0
	# 竖牌的两面与框必须按原摆点顺序生成，楼体掉牌按这个顺序查找。
	_frame_owner.clear()
	for i in list.size():
		if i % BUILD_CHECK_EVERY == 0 and slices.over_budget():
			await slices.next_frame()
		var e: Array = list[i]
		var b := int(e[0])
		_frame_owner.append(b)      # 一行摆点正好一个框
		var p := Vector3(float(e[1]), float(e[2]), float(e[3]))
		var nrm := Vector3(float(e[4]), 0.0, float(e[5])).normalized()
		var w := float(e[6])
		var h := float(e[7])
		var kind := int(e[8])
		var ad := int(e[9])
		var bright := 1.0
		if kind == 0 and board_mat.get_shader_parameter("channel") != null:
			# 同一栋的相邻大屏错开节目，相位只作转场抖动。
			ad = (7 * screen + 4) % 20
			screen += 1
		if kind == 2:
			# 竖招牌：垂直于墙伸出去，两面都有
			var along := Vector3.UP.cross(nrm).normalized()
			# 摆点在墙外 0.15 米；框的里沿插进墙 2 厘米。原来牌子离墙半米、没有支架，看着是悬空的（SCN-13）
			var c := p + nrm * (w * 0.5 - 0.1)
			for sgn: float in [1.0, -1.0]:
				var z := along * sgn
				# 只算原来实际写入变换的朝向，去掉被下一行覆盖的一次归一化。
				var bs := Basis(Vector3.UP.cross(z).normalized(), Vector3.UP, z)
				var t := Transform3D(bs.scaled_local(Vector3(w, h, 1.0)), c + z * 0.11)
				_board_info.append([b, t, Color(float(ad), 2.0, _rng.randf(), bright), true])
			fr.append(Transform3D(Basis(Vector3.UP.cross(along).normalized(), Vector3.UP, along).scaled_local(Vector3(w + 0.15, h + 0.15, 0.12)), c))
			continue
		var bs2 := Basis(Vector3.UP.cross(nrm).normalized(), Vector3.UP, nrm)
		# 精品楼的壁柱外皮正好在 0.2 米、线条在 0.06 / 0.16 米：画面放 0.27、框前脸放 0.1，都隔开 4 厘米以上（SCN-11）
		var t2 := Transform3D(bs2.scaled_local(Vector3(w, h, 1.0)), p + nrm * 0.27)
		_board_info.append([b, t2, Color(float(ad), float(kind), _rng.randf(), bright), true])
		# 框做深一点、插进墙里：斜立面是 1 米一级的台阶，牌子贴在最外沿，框把后面的空当挡住
		var fw := 0.25 if kind != 0 else 0.6
		fr.append(Transform3D(bs2.scaled_local(Vector3(w + fw, h + fw, 1.4)), p - nrm * 0.6))
	_boards = MultiMesh.new()
	_boards.transform_format = MultiMesh.TRANSFORM_3D
	_boards.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	_boards.mesh = q
	var count := _board_info.size() - first
	_boards.instance_count = count
	for i in count:
		if i % BUILD_CHECK_EVERY == 0 and slices.over_budget():
			await slices.next_frame()
		var info: Array = _board_info[first + i]
		_boards.set_instance_transform(i, info[1])
		_boards.set_instance_custom_data(i, info[2])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _boards
	mi.material_override = board_mat
	mi.name = "Boards"
	add_child(mi)
	_frames = MultiMesh.new()
	_frames.transform_format = MultiMesh.TRANSFORM_3D
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	_frames.mesh = bm
	_frames.instance_count = fr.size()
	for i in fr.size():
		if i % BUILD_CHECK_EVERY == 0 and slices.over_budget():
			await slices.next_frame()
		_frames.set_instance_transform(i, fr[i])
	var fm := MultiMeshInstance3D.new()
	fm.multimesh = _frames
	fm.material_override = Cel.flat(Color(0.30, 0.32, 0.36))
	fm.name = "BoardFrames"
	add_child(fm)


## 楼塌了：断口以上的广告交给坍塌体（返回一张 MultiMesh，变换是世界坐标）。主表里藏掉
func take_boards(b: int, cut_y: float, _pivot: Vector3) -> MultiMesh:
	var got: Array = []
	for i: int in _board_of.get(b, []):
		var e: Array = _board_info[i]
		if bool(e[3]) and (e[1] as Transform3D).origin.y > cut_y:
			e[3] = false
			got.append(e)
			_hide(_boards, i)
	_hide_frames_of(b, cut_y)
	if got.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _boards.mesh
	mm.instance_count = got.size()
	for i in got.size():
		mm.set_instance_transform(i, got[i][1])
		mm.set_instance_custom_data(i, got[i][2])
	return mm


var _frame_owner := PackedInt32Array()    # 和 _frames 一一对应：楼号

func _hide_frames_of(b: int, cut_y: float) -> void:
	# 框和牌子是同一个顺序建的（竖招牌两块牌子一个框）：按位置找最近的牌子的楼
	if _frames == null:
		return
	for i: int in _frame_of.get(b, []):
		var t := _frames.get_instance_transform(i)
		if t.origin.y > cut_y and t.basis.get_scale().length() >= 0.001:
			_hide(_frames, i)


func on_cut(b: int, cut_y: float) -> void:
	if extra != null:
		extra.call("on_cut", b, cut_y)
	for i: int in _roof_of.get(b, []):
		var e: Array = _roof_info[i]
		if (e[1] as Vector3).y > cut_y - 0.5:
			_hide(_roof, i)


## PK-01（origin/develop）：牌子 / 框 / 屋顶机组按楼归组。框的楼号和原来 _hide_frames_of 的判法一样（框朝里退 0.6 米查楼号），建完时框都还在，结果相同。
## origin/develop 同时把 on_blast 改成 DkProps 空间索引；本地 PF-53d 已经有同目的的 XZ 网格索引（保 _rng 顺序、带对照开关），合并时保留 PF-53d、不建 DkProps
func _build_bld_index(slices: _BuildSlices) -> void:
	# 收尾索引也共用建场预算。招牌按主表原序一次写入楼号和爆破格，避免最后一批再扫一遍。
	_board_of = {}
	_frame_of = {}
	_roof_of = {}
	_blast_board_grid = {}
	_blast_board_reach = 0.0
	for i in _board_info.size():
		if i % BUILD_CHECK_EVERY == 0 and slices.over_budget():
			await slices.next_frame()
		_index_board(i)
		var bb := int((_board_info[i] as Array)[0])
		if not _board_of.has(bb):
			_board_of[bb] = []
		(_board_of[bb] as Array).append(i)
	if _frames != null:
		# 楼号按摆点表记，不再从框的位置反查：竖招牌的框朝向是顺着墙的，反查会落到楼外，楼塌了框还挂在空中（SCN-13）
		for i in _frames.instance_count:
			if i % BUILD_CHECK_EVERY == 0 and slices.over_budget():
				await slices.next_frame()
			var fb := _frame_owner[i]
			if not _frame_of.has(fb):
				_frame_of[fb] = []
			(_frame_of[fb] as Array).append(i)
	for i in _roof_info.size():
		if i % BUILD_CHECK_EVERY == 0 and slices.over_budget():
			await slices.next_frame()
		var rb := int((_roof_info[i] as Array)[0])
		if not _roof_of.has(rb):
			_roof_of[rb] = []
		(_roof_of[rb] as Array).append(i)


## PF-53d：爆炸查询的 XZ 网格索引。招牌按变换原点、道具按点位各落一格；只在建道具时建一次，
## 之后被炸只改 e[3] / alive，不改网格。查询取爆炸球外接框盖到的格子，候选编号排序后按旧顺序判定，
## 判定式、_rng 调用顺序和碎片完全不变。--pf53d-baseline（或探针改 blast_scan_base）走旧的全量扫描对照。
const BLAST_CELL := 32.0
# 总开关与单项对照需共用PF-53d 的取值。
var blast_scan_base := PerfFlags.baseline("PF-53d")
var _blast_ready := false
var _blast_board_grid := {}        # 格（Vector2i）→ PackedInt32Array 招牌编号（升序）
var _blast_board_reach := 0.0      # 招牌判定半径里超出 r 的最大部分（maxf(half.x, half.y) * 0.7）
var _blast_kind_grid := {}         # 种类名 → {格（Vector2i）→ PackedInt32Array 点位编号（升序）}


func _blast_key(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / BLAST_CELL), floori(z / BLAST_CELL))


# 每个新格单独建表。已有格返回同一份紧凑数组，原位追加即可，免去近树和爆破索引反复写回同一个键。
func _index_put(grid: Dictionary, key: Vector2i, i: int) -> void:
	var old: Variant = grid.get(key)
	var ids: PackedInt32Array = old if old != null else PackedInt32Array()
	ids.append(i)
	if old == null:
		grid[key] = ids


# 建场和即时重建必须用同一半径与同一原点，否则受损招牌可能在格子边界漏掉。
func _index_board(i: int) -> void:
	var t: Transform3D = (_board_info[i] as Array)[1]
	var half := t.basis.get_scale() * 0.5
	_blast_board_reach = maxf(_blast_board_reach, maxf(half.x, half.y) * 0.7)
	_index_put(_blast_board_grid, _blast_key(t.origin.x, t.origin.z), i)


func _build_blast_index() -> void:
	_blast_board_grid = {}
	_blast_board_reach = 0.0
	for i in _board_info.size():
		_index_board(i)
	_blast_kind_grid = {}
	for name: String in _kinds:
		var pts: PackedVector3Array = (_kinds[name] as Dictionary)["pts"]
		var grid := {}
		for i in pts.size():
			_index_put(grid, _blast_key(pts[i].x, pts[i].z), i)
		_blast_kind_grid[name] = grid
	_blast_ready = true


## 外接框 [c - reach, c + reach] 盖到的格子里的编号，升序（和全量扫描同一顺序）
func _blast_cands(grid: Dictionary, c: Vector3, reach: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	# 非有限的爆点 / 负半径：旧判定一个也打不中；r 无穷大：旧判定全中
	if not c.is_finite() or is_nan(reach) or reach < 0.0:
		return out
	# 判定用 32 位浮点（Vector2 / Vector3），外接框多放 1 厘米，候选只多不少，判定结果不受影响
	reach += 0.01
	var span := ceilf(2.0 * reach / BLAST_CELL) + 2.0
	if is_inf(reach) or span * span > float(grid.size()):
		# 爆炸比整张图的格子还多：直接把所有格子倒出来，结果一样
		for key: Vector2i in grid:
			out.append_array(grid[key] as PackedInt32Array)
	else:
		var lo := _blast_key(c.x - reach, c.z - reach)
		var hi := _blast_key(c.x + reach, c.z + reach)
		for gx in range(lo.x, hi.x + 1):
			for gz in range(lo.y, hi.y + 1):
				var list: Variant = grid.get(Vector2i(gx, gz))
				if list != null:
					out.append_array(list as PackedInt32Array)
	out.sort()
	return out


## 招牌被炸：判定之后的效果（全量扫描和索引两条路共用，_rng 消费顺序不变）
func _blast_board_hit(i: int, e: Array, t: Transform3D, half: Vector3, c: Vector3, dir: Vector3, deb: Node) -> void:
	e[3] = false
	_hide(_boards, i)
	var ad_c := Color.from_hsv(_rng.randf(), 0.6, 1.0)
	var n := int(clampf(half.x * half.y * 1.5, 4.0, 22.0))
	for k in n:
		var p := t.origin + t.basis.x.normalized() * _rng.randf_range(-half.x, half.x) + Vector3.UP * _rng.randf_range(-half.y, half.y)
		var v := (p - c).normalized() * _rng.randf_range(4.0, 12.0) + dir * 4.0 + Vector3(0, _rng.randf_range(1, 5), 0)
		var s := _rng.randf_range(0.5, 1.4)
		deb.call("piece", p, v, Vector3(s, s * 0.6, 0.08), ad_c.lerp(Color(0.1, 0.1, 0.1), _rng.randf() * 0.6), false, 0.8 if int((e[2] as Color).g) == 0 else 0.0)


## 道具点被炸：判定之后的效果（两条路共用）
func _blast_prop_hit(name: String, mm: MultiMesh, i: int, p2: Vector3, c: Vector3, deb: Node) -> void:
	_hide(mm, i)
	var green := name == "tree" or name == "hedge"
	var col := Color(0.28, 0.52, 0.2) if green else Color(0.6, 0.62, 0.64)
	for k in 6:
		var pp := p2 + Vector3(0, _rng.randf_range(0.5, 6.0), 0)
		deb.call("piece", pp, (pp - c).normalized() * _rng.randf_range(5, 12) + Vector3(0, 3, 0), Vector3(0.3, _rng.randf_range(0.8, 2.2), 0.3) if not green else Vector3.ONE * _rng.randf_range(0.6, 1.3), col)


## 爆点附近：广告牌碎成发光的碎片、灯杆 / 树 / 红绿灯打掉（碎块）、车掀飞
func on_blast(c: Vector3, r: float, dir: Vector3, power: float) -> void:
	if extra != null:
		extra.call("on_blast", c, r, dir, power)
	var deb: Node = world.get("debris")
	if not _blast_ready and not blast_scan_base:
		_build_blast_index()
	if blast_scan_base:
		# 旧路径：所有招牌、所有道具点全量扫描（判定式与下面索引路径逐字相同）
		for i in _board_info.size():
			var e: Array = _board_info[i]
			if not bool(e[3]):
				continue
			var t: Transform3D = e[1]
			var half := t.basis.get_scale() * 0.5
			if t.origin.distance_to(c) < r + maxf(half.x, half.y) * 0.7:
				_blast_board_hit(i, e, t, half, c, dir, deb)
		for name: String in _kinds:
			var kd: Dictionary = _kinds[name]
			var pts: PackedVector3Array = kd["pts"]
			var alive: PackedByteArray = kd["alive"]
			var mm: MultiMesh = kd["mm"]
			for i in pts.size():
				if alive[i] == 0:
					continue
				var p2 := pts[i]
				if Vector2(p2.x - c.x, p2.z - c.z).length() < r + 0.8 and c.y - p2.y < r + 6.0 and p2.y - c.y < r:
					alive[i] = 0
					_blast_prop_hit(name, mm, i, p2, c, deb)
			kd["alive"] = alive
	else:
		for i: int in _blast_cands(_blast_board_grid, c, r + _blast_board_reach):
			var e: Array = _board_info[i]
			if not bool(e[3]):
				continue
			var t: Transform3D = e[1]
			var half := t.basis.get_scale() * 0.5
			if t.origin.distance_to(c) < r + maxf(half.x, half.y) * 0.7:
				_blast_board_hit(i, e, t, half, c, dir, deb)
		for name: String in _kinds:
			var kd: Dictionary = _kinds[name]
			var grid: Dictionary = _blast_kind_grid.get(name, {})
			var pts: PackedVector3Array = kd["pts"]
			var alive: PackedByteArray = kd["alive"]
			var mm: MultiMesh = kd["mm"]
			for i: int in _blast_cands(grid, c, r + 0.8):
				if alive[i] == 0:
					continue
				var p2 := pts[i]
				if Vector2(p2.x - c.x, p2.z - c.z).length() < r + 0.8 and c.y - p2.y < r + 6.0 and p2.y - c.y < r:
					alive[i] = 0
					_blast_prop_hit(name, mm, i, p2, c, deb)
			kd["alive"] = alive
	for i in _car_st.size():
		var cs: Dictionary = _car_st[i]
		var cp: Vector3 = cs["p"]
		var dd := cp.distance_to(c)
		if dd < r + 3.0:
			if not cs.has("p0"):      # 原来停在哪：restore() 用
				cs["p0"] = cs["p"]
				cs["q0"] = cs["q"]
			var k2 := clampf(1.0 - dd / (r + 3.0), 0.2, 1.0) * clampf(power, 0.5, 2.0)
			var v2 := ((cp - c).normalized() + Vector3(0, 0.9, 0)).normalized() * 18.0 * k2 + dir * 6.0
			cs["v"] = (cs["v"] as Vector3) + v2
			cs["w"] = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * 5.0 * k2
			cs["fly"] = true
			_cars_flying = true


## plain：联机默认图没有城市生活，车还是本脚本的平涂模型，远处外壳也得用同一套颜色（海岸那份靠贴图分层上色）。
func setup_visible_cars(plain := false) -> void:
	var mi := get_node_or_null("Cars") as MultiMeshInstance3D
	if mi == null or _cars == null or _cars.instance_count == 0 or _parking != null:
		return
	# CL-01 移完车位后再绑定，滤掉没找到安全车位、移交专车模型的地下记录。
	_parking=MultiMesh.new()
	_parking.transform_format=MultiMesh.TRANSFORM_3D
	_parking.use_colors=true
	_parking.mesh=_cars.mesh
	_parking.instance_count=_cars.instance_count
	_parking.visible_instance_count=0
	mi.multimesh=_parking
	var lite := bool(world.get("mobile"))
	_garage=mi
	if lite and _streets!=null:
		var shell: ArrayMesh = _car_mesh_lo() if plain else preload("res://scripts/city_harbor/distance_mesh.gd").parked(get_node_or_null("/root/Content"))
		if shell:
			var far:=MultiMesh.new()
			far.transform_format=MultiMesh.TRANSFORM_3D
			far.use_colors=true
			far.mesh=shell
			far.instance_count=_parking.instance_count
			far.visible_instance_count=0
			_garage_far=MultiMeshInstance3D.new()
			_garage_far.name="Cars_distant"
			_garage_far.multimesh=far
			_garage_far.material_override=mi.material_override
			# 默认日照阴影只到 80 米，外壳从 86 米起才用。近处的车仍走原模型投影，阴影拉远的画质档由 _update_parked 打开。
			_garage_far.cast_shadow=mi.cast_shadow if _pf182_base else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_garage_far.visible=false
			add_child(_garage_far)
	_parking_cut = 255.0*255.0 if lite else 445.0*445.0
	_parking_near = 85.0*85.0 if lite else 132.0*132.0
	_update_parked(true)


func _update_parked(force: bool) -> void:
	if _parking==null or not is_inside_tree():
		return
	var cam := get_viewport().get_camera_3d()
	if cam==null:
		return
	if _garage_far!=null and not _pf182_base:
		# 画质「高」的日照阴影照得到外壳，关掉会让 86 米外的车没影子。改画质时镜头可能不动，所以每帧对一次。
		var shade := _garage.cast_shadow if _sun_reach()>86.0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if _garage_far.cast_shadow!=shade:
			_garage_far.cast_shadow=shade
	var eye := cam.global_position
	var forward := -cam.global_basis.z
	var cone:=StreetBins.frustum_cos(cam)
	if not force and eye.distance_squared_to(_parking_eye)<25.0 and StreetBins.holds(_parking_cone,_parking_dir,cone,forward,.985,_pf182_base):
		return
	_parking_cone=cone
	_parking_eye=eye
	_parking_dir=forward
	var feet: Array[Transform3D] = []
	var dims := _parking.mesh.get_aabb().size
	var stretch := Vector3(dims.x*1.46,1.,dims.z*1.30)
	var count := 0
	var far_count := 0
	var fore := AABB()
	var back := AABB()
	_park_slot.resize(_car_st.size())
	_park_slot.fill(-1)
	for i in _car_st.size():
		var state: Dictionary = _car_st[i]
		var p: Vector3 = state["p"]
		if p.y < -300.0:
			continue
		var delta := p-eye
		var d2 := delta.length_squared()
		if d2>_parking_cut or (d2>_parking_near and delta.dot(forward)<sqrt(d2)*cone-9.0):
			continue
		if parking_contact!=null and d2<96.*96. and not bool(state["fly"]):
			var base: Basis = state["q"]
			if base.y.y<.8:
				base = Basis(Vector3.UP,base.get_euler().y)
			feet.append(Transform3D(base.scaled_local(stretch),p+Vector3.UP*.034))
		if _garage_far!=null and d2>86.*86. and not bool(state["fly"]):
			_garage_far.multimesh.set_instance_transform(far_count,Transform3D(state["q"],p))
			_garage_far.multimesh.set_instance_color(far_count,state["tint"])
			back=back.expand(p) if far_count else AABB(p,Vector3.ZERO)
			far_count+=1
			continue
		fore=fore.expand(p) if count else AABB(p,Vector3.ZERO)
		_parking.set_instance_transform(count,Transform3D(state["q"],p))
		_parking.set_instance_color(count,state["tint"])
		_park_slot[i]=count
		count+=1
	_parking.visible_instance_count=count
	_garage.visible=count>0
	if count:
		_garage.custom_aabb=fore.grow(3.3)
	if _garage_far!=null:
		_garage_far.multimesh.visible_instance_count=far_count
		_garage_far.visible=far_count>0
		if far_count:
			_garage_far.custom_aabb=back.grow(3.3)
	if parking_contact!=null:
		parking_contact.stationary("street",feet)


var _lean := -1                    # 手机档，第一帧问一次
var _rest_dir := Vector3.ZERO
var _rest_eye := Vector3.INF


## 手机：只挪正在飞的那几辆，停着的名单不动
func _shift_parked(cam: Camera3D) -> void:
	if _parking == null or cam == null:
		return
	var eye := cam.global_position
	var forward := -cam.global_basis.z
	for i in _flock:
		var cs: Dictionary = _car_st[i]
		if not bool(cs["fly"]):
			continue
		var p: Vector3 = cs["p"]
		var slot := _park_slot[i] if i < _park_slot.size() else -1
		if slot >= 0:
			_parking.set_instance_transform(slot, Transform3D(cs["q"], p))
			var box := _garage.custom_aabb
			if not box.encloses(AABB(p - Vector3.ONE * 3.0, Vector3.ONE * 6.0)):
				_garage.custom_aabb = box.merge(AABB(p, Vector3.ZERO).grow(6.0))
			continue
		var delta := p - eye
		var d2 := delta.length_squared()
		if p.y >= -300.0 and d2 <= _parking_cut and (d2 <= _parking_near or delta.dot(forward) >= sqrt(d2) * _parking_cone - 9.0):
			_park_redo = true


## 手机档隔一帧挑一次。镜头转得快、窜得快，或者有东西刚打掉的时候不歇。
## 弱机由 _beat 隔帧，不能再叠一层：它每次都落在单数帧时，站着不动就一直轮不到，换画质、换树的影子对不上
func _may_rest() -> bool:
	if _lean < 0:
		_lean = int(bool(world.get("mobile")) and not _pf182_base)
	if _lean == 0 or Beat.slow():
		return false
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return false
	var dir := -cam.global_basis.z
	var eye := cam.global_position
	if (Engine.get_process_frames() & 1) == 1 and dir.dot(_rest_dir) > 0.9985 and eye.distance_squared_to(_rest_eye) < 4.0 \
			and not _tree_dirty and not (_streets != null and _streets.dirty):
		return true
	_rest_dir = dir
	_rest_eye = eye
	return false


func _process(dt: float) -> void:
	if shadow_cap.dirty:
		shadow_cap.send(world)
	# 没有车在飞的时候，挑哪些街具和树要画，隔帧一次。名单外扩得比一帧转过的角度宽
	if not _cars_flying:
		dt = _beat.due(dt)
		if dt < 0.0 or _may_rest():
			return
	if _streets != null:
		var sun := world.get_parent().get("sun") as DirectionalLight3D
		_streets.shade_reach = sun.directional_shadow_max_distance if sun != null else INF
		_streets.update(get_viewport().get_camera_3d(),_hidden)
	_tick_tree_lod()
	_show_near_trees()
	if _tree_stream!=null:
		_compact_trees()
	if not _cars_flying and not _cars_scan_base:
		_update_parked(false)
		return
	dt = minf(dt, 1.0 / 30.0)
	var any_fly := false
	var few := _lean == 1
	if not few:
		_flock.clear()
	if _flock.is_empty():
		_park_redo = true
		for i in _car_st.size():
			if bool((_car_st[i] as Dictionary)["fly"]):
				_flock.append(i)
	for i in _flock:
		var cs: Dictionary = _car_st[i]
		if not bool(cs["fly"]):
			continue
		any_fly = true
		var v: Vector3 = cs["v"]
		v.y -= 24.0 * dt
		var p: Vector3 = (cs["p"] as Vector3) + v * dt
		var w: Vector3 = cs["w"]
		var q: Basis = cs["q"]
		if w.length_squared() > 1e-4:
			q = (Basis(w.normalized(), w.length() * dt) * q).orthonormalized()
		var fy: float = world.call("floor_at", p.x, p.z, p.y + 0.5)
		if p.y < fy:
			p.y = fy
			if v.y < -4.0:
				v = Vector3(v.x * 0.5, -v.y * 0.3, v.z * 0.5)
				w *= 0.5
			else:
				v = Vector3.ZERO
				w = Vector3.ZERO
				cs["fly"] = false
				_park_redo = true
				# 落定：翻回到「随便哪面朝上」的一个稳定姿态
				q = Basis(Vector3.UP, q.get_euler().y) if absf(q.y.y) > 0.5 else q
		cs["v"] = v
		cs["w"] = w
		cs["p"] = p
		cs["q"] = q
		_cars.set_instance_transform(i, Transform3D(q, p))
	if few and any_fly:
		_update_parked(_park_redo)
		if _park_redo:
			_park_redo = false
		else:
			_shift_parked(get_viewport().get_camera_3d())
		return
	# 这一帧落定的车下一帧才确认全停，多扫一帧无妨
	_cars_flying = any_fly
	_update_parked(any_fly)


# ---------- 斑马线 / 车道线 ----------

## PF-52b：true = 路面漆走地面着色器（探针读它）
var road_paint := false


## 把 road_paint.bin 绑到地面材质（world.mat_ground，地面格和循环镜像共用这一个材质，绑一次全城生效）。
## 不建 Markings 是为了同时省掉道具阶段最大的一类（46,386 个实例的变换、按 240 米切格复制、两份 MultiMesh 缓冲）和绘制。
## --pf52b-baseline（本卡对照）、--pf55-baseline（PF-55 旧包对照要还原改前全貌）或旧包没有烘焙文件时返回 false，调用方照旧建实例。
func _bind_road_paint(slices: _BuildSlices) -> bool:
	var args := OS.get_cmdline_user_args()
	# 总开关与单项对照需共用PF-52b、PF-55 的取值。
	if PerfFlags.baseline("PF-52b", args) or PerfFlags.baseline("PF-55", args):
		return false
	var mat := world.get("mat_ground") as ShaderMaterial
	if mat == null:
		return false
	# 读盘解压和两次独立上传都可能吃掉本批剩余额度，不能只在整段前看一次。
	if slices.over_budget(12000):
		await slices.next_frame()
	var paint: Dictionary = world.get("d").call("load_road_paint")
	slices.finish("漆解压")
	if paint.is_empty():
		return false
	# PF-182：精简地面按「一行 1024 项、最多八种线型」写死了取数，烘焙格式变了就退回实例，不画错。
	if mat.shader != null and mat.shader.has_meta("lite_of") and (int(paint["data_w"]) != 1024 or (paint["sizes"] as PackedVector2Array).size() > 8):
		push_warning("[city] 路面漆的格式和精简地面对不上，退回实例")
		return false
	# 索引和数据仍由地面材质共同持有，两者齐备后才启用标线。
	if slices.over_budget(4000):
		await slices.next_frame()
	var sizes: PackedVector2Array = paint["sizes"]
	var packed: Array[Vector4] = [Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]
	for i in sizes.size():
		var v := packed[i / 2]
		if i % 2 == 0:
			v.x = sizes[i].x
			v.y = sizes[i].y
		else:
			v.z = sizes[i].x
			v.w = sizes[i].y
		packed[i / 2] = v
	var index_tex := ImageTexture.create_from_image(paint["index"])
	if slices.over_budget(4000):
		await slices.next_frame()
	mat.set_shader_parameter("paint_idx", index_tex)
	mat.set_shader_parameter("paint_data", ImageTexture.create_from_image(paint["data"]))
	mat.set_shader_parameter("paint_cell", float(paint["cell"]))
	mat.set_shader_parameter("paint_span", float(paint["span"]))
	mat.set_shader_parameter("paint_grid", int(paint["grid"]))
	mat.set_shader_parameter("paint_w", int(paint["data_w"]))
	for i in 4:
		mat.set_shader_parameter("paint_sz%d" % i, packed[i])
	# 可见距离沿用原 Markings 的 600 米（手机 ×0.7，见 _cellize_all）
	mat.set_shader_parameter("paint_far", 600.0 * (0.7 if bool(world.get("mobile")) else 1.0))
	mat.set_shader_parameter("paint_on", true)
	road_paint = true
	print("[city] 路面漆走烘焙贴图：%d 项 / 索引 %d² / 单格最多 %d 条 / 文件 %d 字节（不建 Markings 实例）" % [
		int(paint["entries"]), int(paint["grid"]), int(paint["max_count"]), int(paint["file_bytes"])])
	return true


func _build_markings(stripes: Array, dashes: Array, slices: _BuildSlices) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	# 漆是贴地的一张面（不要盒子：路面按 2 米网格起伏，盒子的侧面会露出来像一块块白砖）
	var bm := PlaneMesh.new()
	bm.size = Vector2.ONE
	mm.mesh = bm
	mm.instance_count = stripes.size() + dashes.size()
	var i := 0
	var d: Object = world.get("d")
	# 两类路面漆共用递增编号，续帧时仍从同一个实例位置接着写。
	for rows: Array in [stripes, dashes]:
		for e: Array in rows:
			if i % BUILD_CHECK_EVERY == 0 and slices.over_budget():
				await slices.next_frame()
			var x := float(e[0])
			var z := float(e[2])
			var y := float(d.call("height", x, z))
			var bs := Basis(Vector3.UP, float(e[3])).scaled_local(Vector3(float(e[5]), 1.0, float(e[4])))
			mm.set_instance_transform(i, Transform3D(bs, Vector3(x, y + 0.03, z)))
			i += 1
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	var sh := Shader.new()
	sh.code = PAINT_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("srgb_in", RenderingServer.get_current_rendering_method() != "gl_compatibility")
	m.render_priority = 1
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.name = "Markings"
	add_child(mi)


## 路面的漆：白、磨损（车轮压过的地方淡一截、零星掉漆）、离地很近要往镜头拉一点防闪
const PAINT_SHADER := """
shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/cel/cel_light.gdshaderinc"
uniform bool srgb_in = true;
varying vec3 wp;
float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	// 12-09 晚：三渲二平涂 —— 磨损画成硬边的一块块淡斑，不要细碎的渐变
	float w = vn(wp.xz * 1.3) * 0.6 + vn(wp.xz * 5.1 + 3.0) * 0.4;
	vec3 c = vec3(0.95, 0.95, 0.94);
	c = mix(c, vec3(0.78, 0.78, 0.80), step(0.72, w) * 0.6);
	if (vn(wp.xz * 7.0) > 0.9) { c = mix(c, vec3(0.42, 0.43, 0.46), 0.4); }
	ALBEDO = srgb_in ? pow(c, vec3(2.2)) : c;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
"""


# ---------- 灯杆 / 红绿灯 / 电线杆 / 树 ----------

func _build_kind(name: String, mesh: ArrayMesh, list: Array, slices: _BuildSlices, cache_tree := false) -> void:
	if list.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = list.size()
	var pts := PackedVector3Array()
	pts.resize(list.size())
	var blast_grid := {}
	var d := world.get("d") as CityData
	var tree_kind := name == "tree"
	var hedge_kind := name == "hedge"
	# 同一路段反复使用相同朝向，只在这类道具摆放期间按原角度复用旋转基，避免逐件计算三角函数。
	var rotations: Dictionary[float, Basis] = {}
	# 这五类共用固定显示格宽，手机近树也须按主表顺序登记，不能等按显示格重排后才插入。
	var split := slices.split_kinds
	var buckets := {}
	if cache_tree:
		_tree_xf.resize(list.size())
		_tree_period = d.period
		if _tree_period > 0.0:
			_tree_grid_n = maxi(1, roundi(_tree_period / TREE_GRID))
			_tree_grid_size = _tree_period / float(_tree_grid_n)
	var tree_half := _tree_period * 0.5 if _tree_grid_n > 0 else 0.0
	# 树等高数量道具也按原下标续建，让点位和破坏记录一一对应。
	for i in list.size():
		if i % BUILD_CHECK_EVERY == 0 and slices.over_budget():
			await slices.next_frame()
		var e: Array = list[i]
		var x := float(e[0])
		var z := float(e[2])
		var p := Vector3(x, d.height(x, z), z)
		var yaw := _rng.randf() * TAU if tree_kind else float(e[3])
		var basis: Basis
		if tree_kind:
			# 每株树仍在原行取一次随机角度，第四列的等比尺寸也不参与复用。
			basis = Basis(Vector3.UP, yaw).scaled(Vector3.ONE * float(e[3]))
		else:
			var cached_basis: Variant = rotations.get(yaw)
			if cached_basis == null:
				basis = Basis(Vector3.UP, yaw)
				rotations[yaw] = basis
			else:
				basis = cached_basis
			# 同向绿篱的长度可以不同，只缩放当前实例的副本。
			if hedge_kind:
				basis = basis.scaled_local(Vector3(1.0, 1.0, float(e[4])))
		# 格心偏移只用于格内实例，缓存需和主表共用未经平移的世界变换。
		var transform_world := Transform3D(basis, p)
		mm.set_instance_transform(i, transform_world)
		# 点位和原表共享同一 Vector3 精度，直接按原序建格，不提前消费后续类别的随机数。
		pts[i] = p
		_index_put(blast_grid, _blast_key(p.x, p.z), i)
		# 使用与 pts 一致的单精度世界点，省掉分格阶段整表回读。按首次出现顺序建格，格内编号仍递增。
		if split:
			var key := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
			var bucket: Variant = buckets.get(key)
			if bucket == null:
				buckets[key] = [i]
			else:
				(bucket as Array).append(i)
		if cache_tree:
			_tree_xf[i] = transform_world
			var near_key := Vector2i(floori((p.x + tree_half) / _tree_grid_size), floori((p.z + tree_half) / _tree_grid_size))
			if _tree_grid_n > 0 and (near_key.x < 0 or near_key.y < 0 or near_key.x >= _tree_grid_n or near_key.y >= _tree_grid_n):
				near_key = _tree_key(p.x, p.z)
			# 近树和爆破索引都按主表编号追加，已有格子不用再构造空表。
			_index_put(_tree_grid, near_key, i)
	if split:
		slices.kind_buckets[mm] = buckets
	_blast_kind_grid[name] = blast_grid
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _prop_mat
	if name == "signal":
		signal_material = _street_material("signal")
		if signal_material != null:
			mi.material_override = signal_material
	mi.name = name
	add_child(mi)
	var alive := PackedByteArray()
	alive.resize(list.size())
	alive.fill(1)
	_kinds[name] = {"mm": mm, "pts": pts, "alive": alive}


## 电线：同一条路上相邻两根电线杆（30 米内）之间拉三根，带下垂
func _build_wires(list: Array, slices: _BuildSlices) -> void:
	var xs: Array[Transform3D] = []
	# 杆头按单精度坐标取高，直接调用城市数据，不能拿未量化摆点的高度代替。
	var d := world.get("d") as CityData
	# 每对相邻杆的线段连续生成，续帧不打断同一对的线段顺序。
	for i in range(1, list.size()):
		if i % BUILD_CHECK_EVERY == 0 and slices.over_budget():
			await slices.next_frame()
		var a: Array = list[i - 1]
		var b: Array = list[i]
		var pa := Vector3(float(a[0]), 0, float(a[2]))
		var pb := Vector3(float(b[0]), 0, float(b[2]))
		var dist := pa.distance_to(pb)
		if dist > 32.0 or dist < 4.0:
			continue
		pa.y = d.height(pa.x, pa.z)
		pb.y = d.height(pb.x, pb.z)
		for hgt: float in [9.6, 9.25, 8.1]:
			var segs := 5
			# 相邻线段共用端点，上一段终点就是下一段起点，避免重复插值和下垂计算。
			var q0 := pa + Vector3(0, hgt, 0)
			for k in segs:
				var t1 := float(k + 1) / float(segs)
				var q1 := pa.lerp(pb, t1) + Vector3(0, hgt - 0.9 * sin(PI * t1) * dist / 30.0, 0)
				var dv := q1 - q0
				var ln := dv.length()
				var z := dv / ln
				var xax := Vector3.UP.cross(z).normalized()
				var yax := z.cross(xax).normalized()
				xs.append(Transform3D(Basis(xax, yax, z).scaled_local(Vector3(0.035, 0.035, ln)), (q0 + q1) * 0.5))
				q0 = q1
	if xs.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	mm.mesh = bm
	mm.instance_count = xs.size()
	for i in xs.size():
		if i % BUILD_CHECK_EVERY == 0 and slices.over_budget():
			await slices.next_frame()
		mm.set_instance_transform(i, xs[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = Cel.flat(Color(0.16, 0.16, 0.20))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.name = "Wires"
	add_child(mi)


func _build_roof(list: Array, slices: _BuildSlices) -> void:
	var cols := [Color(0.88, 0.89, 0.90), Color(0.86, 0.84, 0.80), Color(0.72, 0.77, 0.83)]      # SCN-12：屋顶设备浅灰白，不压暗屋面
	_roof = MultiMesh.new()
	_roof.transform_format = MultiMesh.TRANSFORM_3D
	_roof.use_colors = true
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	_roof.mesh = bm
	_roof.instance_count = list.size()
	# 屋顶设备按原顺序取颜色随机数，楼号索引也随实例一同写入。
	for i in list.size():
		if i % BUILD_CHECK_EVERY == 0 and slices.over_budget():
			await slices.next_frame()
		var e: Array = list[i]
		var p := Vector3(float(e[1]), float(e[2]) + float(e[5]) * 0.5, float(e[3]))
		_roof.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(float(e[4]), float(e[5]), float(e[6]))), p))
		_roof.set_instance_color(i, (cols[int(e[7])] as Color).darkened(_rng.randf() * 0.06))
		_roof_info.append([int(e[0]), p])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _roof
	var ac := _street_material("ac")
	mi.material_override = ac if ac != null else Cel.flat(Color(1.08, 1.08, 1.08), {"vcol": true})
	mi.name = "RoofUnits"
	add_child(mi)


## 停着的车：沿主路车道线（路口 360 米内）隔一段摆一辆，偏到车道里
func _build_cars(dashes: Array, slices: _BuildSlices) -> void:
	var picks: Array = []
	# 先按原顺序筛完车位，再随机朝向和颜色，保持两轮随机数的顺序。
	for i in dashes.size():
		if i % BUILD_CHECK_EVERY == 0 and slices.over_budget():
			await slices.next_frame()
		var e: Array = dashes[i]
		# 短标线一定不停车，先排除可省掉多数坐标转换和求长，随机数仍只在两项检查都通过后取。
		if float(e[4]) < 4.0:
			continue
		var x := float(e[0])
		var z := float(e[2])
		# 路口一圈是空的（录像里怪兽来了、路口疏散了，车都停在外面的路上）
		var dl := Vector2(x, z).length()
		if dl > 360.0 or dl < 70.0:
			continue
		if _rng.randf() > 0.13:
			continue
		picks.append(e)
	var mesh := _car_mesh()
	_cars = MultiMesh.new()
	_cars.transform_format = MultiMesh.TRANSFORM_3D
	_cars.use_colors = true
	_cars.mesh = mesh
	_cars.instance_count = picks.size()
	var paint := [Color(0.05, 0.05, 0.06), Color(0.93, 0.93, 0.92), Color(0.92, 0.75, 0.15), Color(0.15, 0.45, 0.3), Color(0.6, 0.62, 0.66), Color(0.55, 0.08, 0.1), Color(0.2, 0.3, 0.55)]
	# 车位偏移后仍按原坐标取高，只去掉逐车的动态方法查找。
	var d := world.get("d") as CityData
	for i in picks.size():
		if i % BUILD_CHECK_EVERY == 0 and slices.over_budget():
			await slices.next_frame()
		var e: Array = picks[i]
		var yaw := float(e[3]) + (PI if _rng.randf() < 0.5 else 0.0)
		# 偏移和车身用同一朝向，避免每辆车重复求一次旋转基。
		var q := Basis(Vector3.UP, yaw)
		var p := Vector3(float(e[0]), 0, float(e[2])) + q.x * 1.9
		p.y = d.height(p.x, p.z)
		_cars.set_instance_transform(i, Transform3D(q, p))
		var tint: Color = paint[_rng.randi() % paint.size()]
		_cars.set_instance_color(i, tint)
		_car_st.append({"p": p, "v": Vector3.ZERO, "w": Vector3.ZERO, "q": q, "fly": false, "tint": tint})
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _cars
	# 车：漆面一个硬边的高光点 + 受光侧一道亮边（动画里车的画法）
	mi.material_override = Cel.flat(Color(1.0, 1.0, 1.0), {"vcol": true, "spec": 0.7, "rim": 0.35})
	mi.custom_aabb = AABB(Vector3(-600, -50, -600), Vector3(1200, 300, 1200))
	mi.name = "Cars"
	add_child(mi)


# ---------- 小模型（基本体拼起来，顶点色）----------

class _Kit:
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()

	func add(m: PrimitiveMesh, xf: Transform3D, c: Color) -> void:
		var a := m.get_mesh_arrays()
		var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var base := pos.size()
		# 同一零件共用变换和颜色，整段交给引擎处理，避免脚本逐顶点求位置、追加颜色。
		# 仍对每条法线做原归一化，保持组合件接缝和原光照。
		pos.append_array(xf * p)
		var colors := PackedColorArray()
		colors.resize(p.size())
		colors.fill(c)
		col.append_array(colors)
		var bs := xf.basis
		for normal: Vector3 in n:
			nrm.append((bs * normal).normalized())
		# 第一件没有顶点偏移，可以直接沿用原索引。
		if base == 0:
			idx.append_array(ix)
		else:
			for i in ix:
				idx.append(base + i)

	# 两条有厚度的投影轮廓，供远处细杆使用。
	func beam(start: Vector3, end: Vector3, a: Vector3, b: Vector3, ink: Color) -> void:
		for d: Vector3 in [a,b,-a,-b]:
			var offset:=pos.size()
			var n:=(end-start).cross(d).normalized()
			for pt: Vector3 in [start-d,start+d,end+d,end-d]:
				pos.append(pt)
				nrm.append(n)
				col.append(ink)
			for i: int in [0,1,2,0,2,3]:
				idx.append(offset+i)


	func box(size: Vector3, at: Vector3, c: Color) -> void:
		var b := BoxMesh.new()
		b.size = size
		add(b, Transform3D(Basis(), at), c)

	func sph(r: float, at: Vector3, c: Color, seg := 7, rg := 4) -> void:
		var m := SphereMesh.new()
		m.radius = r
		m.height = r * 1.7
		m.radial_segments = seg
		m.rings = rg
		add(m, Transform3D(Basis(), at), c)

	func boxr(size: Vector3, at: Vector3, bs: Basis, c: Color) -> void:
		var b := BoxMesh.new()
		b.size = size
		add(b, Transform3D(bs, at), c)

	func cylr(r: float, h: float, at: Vector3, bs: Basis, c: Color, seg := 8) -> void:
		var m := CylinderMesh.new()
		m.top_radius = r
		m.bottom_radius = r
		m.height = h
		m.radial_segments = seg
		m.rings = 0
		add(m, Transform3D(bs, at), c)

	func cyl(r: float, h: float, at: Vector3, c: Color, seg := 8) -> void:
		var m := CylinderMesh.new()
		m.top_radius = r
		m.bottom_radius = r
		m.height = h
		m.radial_segments = seg
		m.rings = 0
		add(m, Transform3D(Basis(), at), c)

	func mesh() -> ArrayMesh:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = pos
		arr[Mesh.ARRAY_NORMAL] = nrm
		arr[Mesh.ARRAY_COLOR] = col
		arr[Mesh.ARRAY_INDEX] = idx
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		return am


func _lamp_mesh() -> ArrayMesh:
	var k := _Kit.new()
	var grey := Color(0.58, 0.6, 0.62)
	k.cyl(0.11, 8.0, Vector3(0, 4.0, 0), grey)
	k.box(Vector3(0.12, 0.12, 2.0), Vector3(0, 7.9, 0.95), grey)
	k.box(Vector3(0.45, 0.16, 0.8), Vector3(0, 7.8, 1.9), grey)
	k.box(Vector3(0.36, 0.04, 0.66), Vector3(0, 7.70, 1.9), Color(1.0, 0.97, 0.9, 0.9))
	return k.mesh()


func _street_material(label: String) -> ShaderMaterial:
	var content := get_node_or_null("/root/Content")
	if content == null or not bool(content.call("is_ready","map_shibuya")):
		return null
	var sh: Shader = content.call("load_res","map_shibuya","shaders/hb_"+label+".gdshader","Shader")
	if sh == null:
		return null
	var sm := ShaderMaterial.new()
	sm.shader = CityLite.pick(sh)
	CityLite.join(sm)
	sm.set_shader_parameter("cel_band",1.)
	if label=="ac":
		var t: Texture2D = CityArt.fetch(content, "textures/hb_market.png", "Texture2D") as Texture2D
		if t == null:
			return null
		sm.set_shader_parameter("market",t)
	return sm


func _signal_mesh(distant := false) -> ArrayMesh:
	# 安装臂指向路口对角，灯面顺转 45° 对正相邻车道。
	# 同向的两处路角装相反的灯，正好给进城和出城各一组。
	var k := _Kit.new()
	var metal := Color(.50,.535,.563)
	var body := Color(.255,.285,.323)
	var rim := Color(.675,.698,.69)
	var turn := Basis(Vector3.UP,-PI*.25)
	var face := Vector3(0,5.90,3.330)
	var walk := Vector3(0,3.1,.272)
	if distant:
		# 远景保留正背面、原镜片高度及安装位置。横杆的对角投影仍有宽度。
		k.beam(Vector3.ZERO,Vector3(0,6.55,0),Vector3(.111,0,0),Vector3(0,0,.111),metal)
		k.beam(Vector3(0,6.44,0),Vector3(0,6.44,3.33),Vector3(0,.065,0),Vector3(.056,0,0),metal)
		k.beam(Vector3(0,6.1,3.33),Vector3(0,6.44,3.33),Vector3(.067,0,0),Vector3(0,0,.067),metal)
		k.boxr(Vector3(1.322,.467,.263),face,turn,body)
		k.boxr(Vector3(.45,.871,.267),walk,turn,body)
		return k.mesh()
	k.cyl(.111,6.55,Vector3(0,3.275,0),metal,7)
	k.cyl(.162,.205,Vector3(0,.1025,0),body,7)
	k.box(Vector3(.114,.121,3.428),Vector3(0,6.44,1.685),metal)
	k.box(Vector3(.125,.396,.125),Vector3(0,6.262,3.33),metal)
	k.boxr(Vector3(1.322,.467,.263),face,turn,body)
	k.boxr(Vector3(1.368,.05,.407),face+turn*Vector3(0,.236,.067),turn,rim)
	k.boxr(Vector3(.45,.871,.267),walk,turn,body)
	k.boxr(Vector3(.473,.061,.376),walk+turn*Vector3(0,.438,.058),turn,metal)
	# 顶檐、检修后盖和夹箍。镜片与行人图案随原街道时钟切换。
	k.boxr(Vector3(1.13,.34,.061),face+turn*Vector3(0,0,-.156),turn,metal)
	for x in [-.4,0.,.4]:
		k.boxr(Vector3(.352,.024,.168),face+turn*Vector3(x,.182,.207),turn,body)
	k.boxr(Vector3(.42,.022,.10),walk+turn*Vector3(0,0,.17),turn,body)
	return k.mesh()


func _pole_mesh() -> ArrayMesh:
	var k := _Kit.new()
	var conc := Color(0.66, 0.65, 0.62)
	k.cyl(0.18, 11.0, Vector3(0, 5.5, 0), conc)
	k.box(Vector3(1.8, 0.12, 0.12), Vector3(0, 9.6, 0), Color(0.4, 0.4, 0.42))
	k.box(Vector3(1.2, 0.1, 0.1), Vector3(0, 8.1, 0), Color(0.4, 0.4, 0.42))
	k.cyl(0.32, 0.9, Vector3(0.45, 7.2, 0), Color(0.55, 0.57, 0.58), 10)
	k.box(Vector3(0.36, 0.5, 0.1), Vector3(0, 2.6, 0.2), Color(0.9, 0.75, 0.2))
	return k.mesh()


## 行道树（对照录像）：细树干 + 几团圆鼓鼓的树冠，亮的黄绿 → 深绿，朝上的团偏亮
func _tree_mesh() -> ArrayMesh:
	var k := _Kit.new()
	k.cyl(0.14, 3.6, Vector3(0, 1.8, 0), Color(0.34, 0.27, 0.2), 6)
	k.cyl(0.06, 1.6, Vector3(0.35, 3.6, 0.1), Color(0.34, 0.27, 0.2), 5)
	var r := RandomNumberGenerator.new()
	r.seed = 5
	for i in 7:
		var s := r.randf_range(1.3, 2.0)
		var p := Vector3(r.randf_range(-1.2, 1.2), r.randf_range(3.9, 6.0), r.randf_range(-1.2, 1.2))
		var up := clampf((p.y - 3.9) / 2.1, 0.0, 1.0)
		var g := Color(0.34, 0.60, 0.26).lerp(Color(0.56, 0.78, 0.34), up * 0.7 + r.randf() * 0.3)
		k.sph(s, p, g)
	return k.mesh()


## 远处的树（TREE_NEAR 以外）：同样的树干 + 三团大一点的低模树冠（~80 三角形，整模 ~560）
func _tree_mesh_lo() -> ArrayMesh:
	var k := _Kit.new()
	k.cyl(0.16, 3.8, Vector3(0, 1.9, 0), Color(0.34, 0.27, 0.2), 4)
	k.sph(2.1, Vector3(0.0, 5.3, 0.0), Color(0.52, 0.75, 0.32), 6, 3)
	k.sph(1.7, Vector3(-0.9, 4.5, 0.6), Color(0.40, 0.65, 0.28), 5, 3)
	k.sph(1.6, Vector3(0.9, 4.6, -0.5), Color(0.42, 0.67, 0.28), 5, 3)
	return k.mesh()


func _hedge_mesh() -> ArrayMesh:
	var k := _Kit.new()
	# 单位长度 1 米（沿 z），实例按长度拉
	k.box(Vector3(1.25, 0.42, 1.0), Vector3(0, 0.21, 0), Color(0.78, 0.77, 0.74))
	k.box(Vector3(1.05, 0.55, 0.98), Vector3(0, 0.66, 0), Color(0.36, 0.62, 0.26))
	k.box(Vector3(0.95, 0.16, 0.96), Vector3(0, 0.98, 0), Color(0.48, 0.73, 0.32))
	return k.mesh()


## 小轿车：车身（实例色）+ 一圈深色车窗 + 斜的前后挡风 + 车顶 + 保险杠 / 灯 / 轮子
func _car_mesh() -> ArrayMesh:
	var k := _Kit.new()
	var white := Color(1, 1, 1)
	var glass := Color(0.22, 0.34, 0.46)
	var dark := Color(0.13, 0.13, 0.14)
	# 车身下半截：中间高、前后两头低一点（引擎盖 / 后备箱）
	k.box(Vector3(1.74, 0.52, 4.3), Vector3(0, 0.62, 0), white)
	k.box(Vector3(1.70, 0.16, 1.1), Vector3(0, 0.94, 1.55), white)
	k.box(Vector3(1.70, 0.14, 0.8), Vector3(0, 0.93, -1.72), white)
	# 车舱：深色窗带 + 车顶，前后挡风斜着
	k.box(Vector3(1.56, 0.44, 1.9), Vector3(0, 1.1, -0.3), glass)
	k.box(Vector3(1.46, 0.07, 1.62), Vector3(0, 1.35, -0.35), white)
	k.boxr(Vector3(1.5, 0.05, 0.75), Vector3(0, 1.1, 0.88), Basis(Vector3.RIGHT, -0.62), glass)
	k.boxr(Vector3(1.5, 0.05, 0.6), Vector3(0, 1.1, -1.42), Basis(Vector3.RIGHT, 0.75), glass)
	# 腰线
	k.box(Vector3(1.76, 0.03, 3.6), Vector3(0, 0.78, 0), Color(0.75, 0.75, 0.75))
	# 保险杠
	k.box(Vector3(1.70, 0.26, 0.16), Vector3(0, 0.44, 2.18), dark)
	k.box(Vector3(1.70, 0.26, 0.16), Vector3(0, 0.44, -2.18), dark)
	# 灯 / 后视镜
	for sx: float in [-0.62, 0.62]:
		k.box(Vector3(0.36, 0.12, 0.05), Vector3(sx, 0.78, 2.16), Color(1, 0.97, 0.88))
		k.box(Vector3(0.34, 0.12, 0.05), Vector3(sx, 0.8, -2.16), Color(0.85, 0.08, 0.08))
		k.box(Vector3(0.12, 0.1, 0.16), Vector3(sx * 1.45, 1.0, 0.75), white)
	# 轮子（横着的圆柱）+ 轮毂。手机 / 网页档：8 边、不要轮毂（七百辆车一共少画 16 万个三角形，隔着几米看不出来，2026-12-11 PK-01）
	var lite := bool(world.get("mobile"))
	for sx: float in [-0.80, 0.80]:
		for sz: float in [-1.38, 1.38]:
			if lite:
				k.cylr(0.33, 0.24, Vector3(sx, 0.33, sz), Basis(Vector3.BACK, PI * 0.5), Color(0.09, 0.09, 0.09), 8)
				continue
			k.cylr(0.33, 0.24, Vector3(sx, 0.33, sz), Basis(Vector3.BACK, PI * 0.5), Color(0.06, 0.06, 0.06), 12)
			k.cylr(0.18, 0.25, Vector3(sx, 0.33, sz), Basis(Vector3.BACK, PI * 0.5), Color(0.55, 0.56, 0.58), 8)
	return k.mesh()


## 86 米外的平涂停车：灯、后视镜和单个车轮只剩一两个像素，只留车身、车窗、车顶和底盘暗带，颜色照近处那套。
func _car_mesh_lo() -> ArrayMesh:
	var k := _Kit.new()
	k.box(Vector3(1.74, 0.62, 4.34), Vector3(0, 0.69, 0), Color(1, 1, 1))
	k.box(Vector3(1.54, 0.40, 2.50), Vector3(0, 1.12, -0.28), Color(0.22, 0.34, 0.46))
	k.box(Vector3(1.46, 0.07, 1.62), Vector3(0, 1.35, -0.35), Color(1, 1, 1))
	k.box(Vector3(1.66, 0.36, 3.30), Vector3(0, 0.20, 0), Color(0.09, 0.09, 0.09))
	return k.mesh()
