extends Node3D
## 涩谷 × DK 通用场景破坏的接线（2026-12-10，DK-01 第 8 节）。city_level 建好 city_world 以后建它（2026-12-12 起是唯一的楼体破坏路径，老体素系统已删）。
## · 栅格：dk_src_city 从 CityData 填（核心区能拆的 380 栋，±576 米），DK 楼号 = 涩谷楼号。
## · 画：完整楼网格挨打的块换 city_bldg_dk（DK_HIDE），DK 体素四边形用 city_dk（DK_QUAD，颜色 / 花纹和涩谷楼同一套）。
##   循环世界：DK 四边形在 8 个邻格各多画一份（dk_render.mirrors，近的那几份才建），邻格的楼网格也换 DK 材质（截断 / 换块跟着主格）；
##   坍塌的下落动画只在主格画（邻格离人最近也有三四百米，那份直接截断）。
## · 碰撞：city_world.solid_* 在打过的列按 DK 体素答（city_world.dk）；塌了的楼 cut 跟着 DK 同步。
## · 坍塌演出（DK 的 collapse_begin / collapse_end）：屋顶上的东西藏掉、广告牌跟着楼倒、瓦砾堆按下落进度从地里长出来（可踩）、
##   落定 1 秒后沉没删掉（12-09 用户：碎块 1 秒消失不存留）；镜头震、倒下去扫到邻楼砸坑（最多 6 下）、收尾一圈尘浪在通用的 dk_show.gd；
##   断口封顶由 DK 自己做（截断那一层的块重排出「断面」），不再铺老的封顶片。
## 故意不写 class_name：用 preload 引用。

const DkGrid := preload("res://scripts/destruct_kit/dk_grid.gd")
const DkWorld := preload("res://scripts/destruct_kit/dk_world.gd")
const DkLevel := preload("res://scripts/destruct_kit/dk_level.gd")
const DkSrcCity := preload("res://scripts/destruct_kit/dk_src_city.gd")
# 预热和实战共用本图的着色器，保留 City.SH_QUAD 的读取接口，不能在主包编译时读取地图文件。
const CityWarm := preload("res://scripts/warmup.gd")
static var SH_QUAD: Shader:
	get:
		return CityWarm.city_shader("city_dk.gdshader")
static var SH_BLDG_DK: Shader:
	get:
		return CityWarm.city_shader("city_bldg_dk.gdshader")
const Cel := preload("res://scripts/city/city_cel.gd")

const HALF_M := 576              # DK 管 ±576 米（核心区能拆的楼都在 ±522 米以内）
const CHIP_LIFE := Vector2(0.55, 0.95)   # 碎块寿命（秒）：12-09 用户「1 秒后消失」
const BIG_LIFE := 0.95
const HEAP_KEEP := 1.0           # 瓦砾堆落定多久开始沉（12-09 用户：碎块 1 秒消失不存留）
const HEAP_SINK := 0.45
const MIRROR_RANGE := 1400.0     # 邻格的 DK 块画多远（雾 1500 米）
const HEAP_BUDGET_US := 2000     # 瓦砾堆（可踩高度表 + 方块）分帧搭：每帧最多花这么多（手机档 1.2 毫秒）；开塌先抖 0.35 秒，一般抖完就搭好

var level: Node3D                # city_level
var world: Node3D                # city_world
var d: Object                    # CityData
var dk: DkWorld
var show: Node                   # dk_show.gd：通用坍塌演出
var g: DkGrid
var mat_dk: ShaderMaterial       # 完整楼的 DK 变体（换块 / 截断）
var _opts := {}                  # 给 DkLevel.attach 的那张表（reset() 换新的 DK 世界时再用）
# 沉没后按容量归还。同一世界复用盒网格并限制缓存尾部，巨型瓦砾仍按实际数量画完。
var _heap_pool := {}
var _heap_mesh := BoxMesh.new()
var _heap_epoch := 0
var extra_intact: Array = []     # HR 精品楼（scripts/city_hero/hr_build.gd）等外挂的完整楼网格：[MeshInstance3D, DK 材质]，reset() 换新 DK 世界时一起接上
var _tab_at := -1                # 楼的颜色 / 样式表是第几帧取的
var _tab_col := PackedColorArray()
var _tab_sty := PackedByteArray()
var _live := {}                  # 楼号 → 坍塌演出状态
var _rng := RandomNumberGenerator.new()
# 同一楼体基线只绑定一次房间种子，不能把同一批重放当成本机新炸点。
# 联机只按已经核验的楼体事件播放，演出不得再触发本地连锁。
var _authority := false
var _room_seed := -1
var _last_seq := 0
var _last_tick := 0
var stats := {"collapses": 0, "heaps": 0, "boards": 0, "begin_max_us": 0, "end_max_us": 0, "proc_max_us": 0, "heap_max_us": 0, "heap_late": 0, "resets": 0, "reset_ms": 0.0}


func _init() -> void:
	name = "CityDk"


static func _compat() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


# 黑场先完成 GPU 栅格；房间仍可同步提交已准备好的图，不让第一次爆点等待协程。
func build_sliced(lv: Node3D) -> bool:
	var pixels := await DkSrcCity.prepare_room(lv.get("data"), HALF_M, self)
	if pixels.is_empty() or not is_inside_tree() or is_queued_for_deletion():
		return false
	await get_tree().process_frame
	if not is_inside_tree() or is_queued_for_deletion():
		return false
	build(lv, false, pixels)
	pixels.clear()
	# 普通关卡也共享分批建池，黑场路径在放行角色前完成全部批次。
	while not dk.pool_ready:
		await get_tree().process_frame
		if not is_inside_tree() or is_queued_for_deletion():
			return false
		dk.pool_ready = dk.render.prealloc_step(1600)
	return true


## 建 DK：lv = city_level（要有 world / data / mobile）
func build(lv: Node3D, from_room := false, prepared := PackedByteArray()) -> void:
	_authority = from_room
	var t0 := Time.get_ticks_msec()
	level = lv
	world = lv.get("world")
	d = lv.get("data")
	_rng.seed = 20261210
	g = DkGrid.new()
	# 联机复用加载阶段已分帧过滤的栅格，第一发只挂表现节点。
	DkSrcCity.fill(g, d, HALF_M, prepared)
	# 只有同步对照入口未提前裁图；其余入口直接交给 GPU，CPU 不再持有这份裁剪副本。
	if prepared.is_empty():
		prepared.resize(g.r_w * g.r_h * 2)
		for j in g.r_h:
			for i in g.r_w:
				prepared.encode_u16((j * g.r_w + i) * 2, g._pixel(i, j))
	var bid_img := Image.create_from_data(g.r_w, g.r_h, false, Image.FORMAT_RG8, prepared)
	var bid_tex := ImageTexture.create_from_image(bid_img)
	var srgb := not _compat()
	var bdata: Texture2D = world.get("_bdata_tex")
	var mb: ShaderMaterial = world.get("mat_bldg")
	var signs: Variant = mb.get_shader_parameter("signs")
	var qp := {"srgb_in": srgb, "bdata": bdata, "dk_bid": bid_tex, "dk_r0": Vector2i(g.r_x0, g.r_z0), "dk_rsz": Vector2i(g.r_w, g.r_h)}
	if mb.get_shader_parameter("hb_book") != null:
		qp["hb_book"] = mb.get_shader_parameter("hb_book")
		qp["hb_stock"] = true
	if signs != null:
		qp["signs"] = signs
	mat_dk = ShaderMaterial.new()
	mat_dk.shader = SH_BLDG_DK
	CityWarm.CityLite.join(mat_dk)
	preload("res://scripts/city_harbor/finish.gd").dress(mat_dk)
	var front: Variant = mb.get_shader_parameter("front_t")
	if front != null:
		qp["front_t"] = front
		qp["front_on"] = 1.0
		mat_dk.set_shader_parameter("front_t",front)
		mat_dk.set_shader_parameter("front_on",1.0)
	var echo: Variant = mb.get_shader_parameter("hb_echo")
	if echo != null:
		qp["hb_echo"]=echo
		qp["hb_echo_m"]=.5
		mat_dk.set_shader_parameter("hb_echo",echo)
		mat_dk.set_shader_parameter("hb_echo_m",.5)
	var center: Variant = mb.get_shader_parameter("hb_center")
	if center != null:
		qp["hb_center"] = center
		qp["hb_center_on"] = 1.0
		mat_dk.set_shader_parameter("hb_center",center)
		mat_dk.set_shader_parameter("hb_center_on",1.0)
	mat_dk.set_shader_parameter("bdata", bdata)
	mat_dk.set_shader_parameter("srgb_in", srgb)
	if signs != null:
		mat_dk.set_shader_parameter("signs", signs)
	# PF-112：破坏换材质时沿用完好楼的窗格距离，否则挖洞瞬间会切回另一套远窗效果。
	var win: Variant = mb.get_shader_parameter("far_win")
	qp["far_win"] = win if win is Vector2 else Vector2.ZERO
	mat_dk.set_shader_parameter("far_win", qp["far_win"])
	var P := float(d.get("period"))
	# 完整楼：核心区的格子（外圈格子里没有能拆的楼）登记进去，挨打的那几块才换 DK 材质
	var ints: Array = []
	for e: Dictionary in (world.get("_tiles_core") as Array):
		ints.append(e["mi"])
	# 通用接线（dk_level.gd）：档位 / 钩子 / 邻格复制体 / 坍塌演出（震镜头、尘浪、倒下去砸邻楼）都在那边；这里只剩涩谷自己的（广告牌、瓦砾堆）
	_opts = {
		"grid": g, "quad_shader": SH_QUAD, "quad_params": qp, "intact": ints, "intact_mat": mat_dk, "mobile": bool(lv.get("mobile")),
		"split": mat_dk.shader.has_meta("lite_of") and not OS.get_cmdline_user_args().has("--bs-dk-split=off"),
		"floor": func(x: float, z: float, y: float) -> float: return float(lv.call("floor_at", x, z, y)),
		"solid": func(p: Vector3) -> bool: return bool(world.call("solid_at", p)),
		"ground": func(x: float, z: float) -> float: return float(d.call("height", x, z)),
		"color": _color, "dust": Color(0.76, 0.72, 0.66), "chip_life": CHIP_LIFE, "big_life": BIG_LIFE,
		"period": P if not OS.get_cmdline_user_args().has("--city-nomirror") else 0.0, "mirror_range": MIRROR_RANGE,
		"show": {"shake": true, "wave": true, "chain": not _authority, "ground": func(x: float, z: float) -> float: return float(d.call("height", x, z)),
			"near": func(at: Vector3, cp: Vector3) -> Vector3: return d.call("near", at, cp), "wrap": func(p: Vector3) -> Vector3: return d.call("wrap", p)}}
	_attach()
	print("[city-dk] 涩谷接上 DK（%d ms）" % (Time.get_ticks_msec() - t0))


func _attach() -> void:
	var w: DkWorld = DkLevel.attach(self, _opts)
	dk = w
	for e: Array in extra_intact:
		if is_instance_valid(e[0]):
			w.add_intact(e[0], e[1])
	w.room_authority = _authority
	show = w.get_node("DkShow")
	world.call("use_dk", w, mat_dk)
	w.collapse_begin.connect(_on_begin)
	w.collapse_end.connect(_on_end)


## 2026-12-15 全城楼复原（首领打完，boss_kit/bk_restore.gd）。做法同 tt_boss/tb_dk.gd 的 reset()：DK 没有「复原」，
## 楼网格的材质换回去、整个 DkWorld 删掉换一个新的（占地栅格 / 部件表是现成的，不重扫全城）；截断高、瓦砾堆、跟着倒的广告牌一起清。
## 没坏过 = 空操作，返回 false
func reset() -> bool:
	# 无楼命中的历史也会消耗操作序号，换基线时一并释放。
	_room_seed = -1
	_last_seq = 0
	_last_tick = 0
	if g.col_dmg.is_empty() and dk.blasts_pending() == 0 and dk.collapses_pending() == 0 and _live.is_empty():
		return false
	var t0 := Time.get_ticks_usec()
	# 上轮沉没回调不应清掉重置后同号楼的新高度。
	_heap_epoch += 1
	var old := dk
	for e: Array in (old.get("_intact") as Array):      # [楼网格, 平时的材质, DK 材质, 包围盒, 换过没]
		if is_instance_valid(e[0]):
			(e[0] as MeshInstance3D).material_override = e[1]
	for b: int in _live:
		for k: String in ["boards", "heap"]:
			var n: Variant = (_live[b] as Dictionary)[k]
			if n != null and is_instance_valid(n):
				(n as Node).queue_free()
	_live.clear()
	for c: Node in world.get_children():
		if String(c.name).begins_with("Rubble"):
			c.queue_free()
	world.call("clear_damage")
	var ng := DkGrid.new()
	for f: String in ["r_x0", "r_z0", "r_w", "r_h", "raster", "raster_stride", "raster_offset", "raster_core", "p_base", "p_top", "p_floor", "p_bld", "p_style", "b_top", "b_rect", "cy_min", "cy_max"]:
		ng.set(f, g.get(f))
	ng.setup()
	g = ng
	_opts["grid"] = g
	_opts["quad_params"] = old.quad_params      # 氛围预设（city_mood）灌进去的参数也在里面
	var lk := old.load_k
	var su := old.soft_us
	var pr := old.process_priority
	old.set_process(false)
	remove_child(old)
	old.queue_free()
	_attach()
	dk.load_k = lk
	dk.soft_us = su
	dk.process_priority = pr
	stats["resets"] = int(stats["resets"]) + 1
	stats["reset_ms"] = float(Time.get_ticks_usec() - t0) / 1000.0
	return true


## 碎块颜色：一半外墙色（玻璃幕墙出玻璃片，a = 0）、一半混凝土 / 室内
func _color(part: int) -> Color:
	# 一帧要问几十次，两张表一帧只取一回
	var fr := Engine.get_process_frames()
	if fr != _tab_at:
		_tab_at = fr
		_tab_col = d.get("b_col")
		_tab_sty = d.get("b_style")
	var cols := _tab_col
	var sty := _tab_sty
	var c := cols[part] if part > 0 and part < cols.size() else Color(0.7, 0.68, 0.64)
	var st := int(sty[part]) if part > 0 and part < sty.size() else 1
	return DkLevel.chip_color(c, st == 0 or st == 2 or st == 4)


# ---------- 破坏入口（city_level 的 dx_city_blast / dx_city_trench 转进来） ----------

func blast(pos: Vector3, r: float, power: float, dir: Vector3, quiet: bool) -> bool:
	return dk.blast(d.call("wrap", pos), clampf(r, 0.8, 18.0), power, dir, quiet)


# 仅供已验证版本和恢复轮次的下行接线。两个小端 u32 按字节做 FNV-1a，与服务端表现种子相同。
static func replay_seed(room_seed: int, seq: int) -> int:
	if room_seed < 0 or room_seed > 0xffffffff or seq <= 0 or seq > 0xffffffff:
		return -1
	var h := 2166136261
	for value: int in [room_seed, seq]:
		for shift in range(0, 32, 8):
			h = ((h ^ ((value >> shift) & 255)) * 16777619) & 0xffffffff
	return h & 0x3fffffff


# 同房重连会重发历史。保留已挖的洞和在途队列，换房或历史退回时才重建。
func room_apply(batch: Dictionary, tick: int) -> bool:
	if not _authority:
		return false
	if batch.full and _room_seed >= 0 and (_room_seed != int(batch.seed) or int(batch.last) < _last_seq):
		reset()
	if _room_seed < 0 and not begin_replay(int(batch.seed), 0, 0):
		return false
	dk.room_tick = tick
	for row: Array in batch.blasts:
		if int(row[1]) <= _last_seq:
			continue
		if not replay_blast(int(row[1]), int(batch.tick), row[2], row[3], row[4], row[5], bool(row[6]) or bool(batch.full)):
			return false
	# 块变化也消费操作号，晚到的历史原件不能二次挖洞。
	_last_seq = int(batch.last)
	_last_tick = int(batch.tick)
	for b: int in batch.cuts:
		var cut: Array = batch.cuts[b]
		dk.room_cut(b, float(cut[3]) * 8.0, batch.falls.get(cut[1], []))
	return true


func begin_replay(room_seed: int, last_seq: int, last_tick: int) -> bool:
	if not is_instance_valid(dk) or _room_seed >= 0 or room_seed < 0 or room_seed > 0xffffffff \
			or last_seq < 0 or last_seq > 0xffffffff or last_tick < 0 or last_tick > 0xffffffff:
		return false
	_room_seed = room_seed
	_last_seq = last_seq
	_last_tick = last_tick
	return true


func replay_blast(seq: int, tick: int, pos: Vector3, r: float, power: float, dir: Vector3, quiet: bool) -> bool:
	# 楼列差分和截断也占序号，外层核对整批连续性，这里只处理原始爆点。无楼命中仍然消费原操作。
	if _room_seed < 0 or seq <= _last_seq or seq > 0xffffffff or tick < _last_tick or tick > 0xffffffff \
			or not is_instance_valid(dk) or not pos.is_finite() or not dir.is_finite() \
			or not is_finite(r) or r < 0.8 or r > 18.0 or not is_finite(power) or power < 0.3 or power > 4.0 \
			or pos.x < -HALF_M or pos.x >= HALF_M or pos.z < -HALF_M or pos.z >= HALF_M \
			or pos.y + r * DkGrid.REACH < -8.0 or pos.y - r * DkGrid.REACH > 224.0 \
			or (dir != Vector3.ZERO and absf(dir.length() - 1.0) > 0.007):
		return false
	_last_seq = seq
	_last_tick = tick
	dk.blast(pos, r, power, dir, quiet, replay_seed(_room_seed, seq))
	return true


func trench(from: Vector3, to: Vector3, width: float, power: float) -> void:
	var a: Vector3 = d.call("wrap", from)
	dk.trench(a, a + (to - from), width, power)


# 联机未建 DK 时只借核心楼体的材质参数。无需挖孔，用一格空楼号代替真实栅格，着色器仍取本地图包中的正式程序。
static func warm_room_draws(host: Node3D, eye: Camera3D, guard: Callable, geometry: Node3D, mobile: bool) -> Dictionary:
	var source := geometry.get("mat_bldg") as ShaderMaterial
	if source == null or eye == null or not guard.is_valid() or not bool(guard.call()):
		return {}
	var building := ShaderMaterial.new()
	building.shader = SH_BLDG_DK
	CityWarm.CityLite.join(building)
	var params := {"srgb_in": not _compat(), "bdata": geometry.get("_bdata_tex")}
	for key: String in ["signs", "far_win"]:
		var value: Variant = source.get_shader_parameter(key)
		if value != null:
			params[key] = value
	for key: String in params:
		building.set_shader_parameter(key, params[key])
	# 楼号为零，截断分支不读任何实战页。仍绑定正确的数组采样器，避免兼容渲染器使用空纹理。
	var cols := Texture2DArray.new()
	var layers: Array[Image] = [Image.create(1, 1, false, Image.FORMAT_RGBA8)]
	if cols.create_from_images(layers) != OK:
		return {}
	building.set_shader_parameter("dk_cols", cols)
	building.set_shader_parameter("dk_cut", ImageTexture.create_from_image(layers[0]))
	params["dk_bid"] = ImageTexture.create_from_image(Image.create(1, 1, false, Image.FORMAT_RG8))
	params["dk_rsz"] = Vector2i.ONE
	return DkWorld.warm_draws(host, eye, guard, building, SH_QUAD, params, not mobile)


## 外挂的完整楼网格（HR 精品楼）：平时材质要已经挂在 material_override 上（DK 复原时换回的就是它）
func add_extra_intact(mi: MeshInstance3D, mat: ShaderMaterial) -> void:
	extra_intact.append([mi, mat])
	dk.add_intact(mi, mat)


func warm(at: Vector3) -> void:
	dk.warm(at)
	# 外挂完整楼（HR 精品楼）的平时版和 DK 版也在镜头前摆一帧（同一套材质只摆一次），第一次挨打别现编着色器
	var seen := {}
	for e: Array in extra_intact:
		var src := e[0] as MeshInstance3D
		if not is_instance_valid(src) or seen.has(e[1]):
			continue
		seen[e[1]] = true
		var c := src.mesh.get_aabb().get_center()
		for m: Material in [src.material_override, e[1]]:
			var s := MeshInstance3D.new()
			s.mesh = src.mesh
			s.material_override = m
			s.scale = Vector3.ONE * 0.01
			s.position = at - c * 0.01
			s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(s)
			get_tree().create_timer(0.4).timeout.connect(s.queue_free)
	# 瓦砾堆的材质（顶点色卡通）也在镜头前摆一帧：第一次塌的时候别现编着色器
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE * 0.3
	mm.mesh = bm
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D(Basis(), at))
	mm.set_instance_color(0, Color(0.6, 0.58, 0.55))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = Cel.flat(Color(1.0, 1.0, 1.0), {"vcol": true})
	add_child(mi)
	get_tree().create_timer(0.4).timeout.connect(mi.queue_free)


# ---------- 坍塌演出 ----------

func _rect(b: int) -> Rect2:
	var rc := g.b_rect
	return Rect2(float(rc[b * 4]), float(rc[b * 4 + 1]), float(rc[b * 4 + 2] - rc[b * 4] + 1), float(rc[b * 4 + 3] - rc[b * 4 + 1] + 1))


func _on_begin(b: int, cut: float, anim: bool) -> void:
	var t0 := Time.get_ticks_usec()
	_begin(b, cut, anim)
	stats["begin_max_us"] = maxi(int(stats["begin_max_us"]), Time.get_ticks_usec() - t0)


func _begin(b: int, cut: float, anim: bool) -> void:
	stats["collapses"] = int(stats["collapses"]) + 1
	# 碰撞：这栋楼截断（DK 下一帧才真截断，碰撞先认）
	var cv: PackedFloat32Array = world.get("cut")
	if cut < cv[b]:
		cv[b] = cut
		world.set("cut", cv)
		# 镜头没动时会沿用上一帧的遮挡结果，截断高变了要让它重算
		world.set("geo_rev", int(world.get("geo_rev")) + 1)
	var props: Node = world.get("props")
	var top := minf(float(g.p_top[b]), float(g.b_cut[b]))
	var rc := _rect(b)
	var ctr := rc.get_center()
	var h := maxf(top - cut, 1.0)
	var st := {"cut": cut, "top": top, "ctr": ctr, "ext": rc.size * 0.5, "h": h, "anim": anim, "rub_t": 0.0,
		"heap": null, "heap_h": clampf(h * 0.2, 2.0, 22.0), "boards": null}
	var mm: MultiMesh = null
	if props != null:
		mm = props.call("take_boards", b, cut, Vector3(ctr.x, cut, ctr.y))
		props.call("on_cut", b, cut)
		# 同一层的远处太阳投影不能穿过已经落下的楼顶。
		props.get("shadow_cap").lower(rc,cut)
	if anim:
		if mm != null and mm.instance_count > 0:
			var bn := MultiMeshInstance3D.new()
			bn.multimesh = mm
			bn.material_override = (props.get("board_mat") as ShaderMaterial).duplicate()
			(bn.material_override as ShaderMaterial).set_shader_parameter("clip_y", cut - 0.3)
			bn.name = "DkBoards%d" % b
			add_child(bn)
			st["boards"] = bn
			stats["boards"] = int(stats["boards"]) + mm.instance_count
		# 瓦砾堆：可踩高度表和方块都分帧搭（_heap_work），大楼一次搭完要十几毫秒
		var plan: Dictionary = world.call("rubble_plan", b, cut, float(st["heap_h"]))
		st["plan"] = plan
		var box: PackedInt32Array = d.get("b_box")
		var area := (box[b * 4 + 2] - box[b * 4] + 9) * (box[b * 4 + 3] - box[b * 4 + 1] + 9)
		var step := 1.3 if area < 2500 else 1.8          # 同原老系统的 city_collapse（已删）：1.3 / 1.8 米一个落点（手机档再稀 1.4 倍）
		if dk.tier != 0:
			step *= 1.4
		st["hb"] = {"i": 0, "buf": PackedFloat32Array(), "cnt": 0, "keep": 1.0 / (step * step), "made": false}
	_live[b] = st


func _on_end(b: int, cut: float) -> void:
	var t0 := Time.get_ticks_usec()
	_end(b, cut)
	stats["end_max_us"] = maxi(int(stats["end_max_us"]), Time.get_ticks_usec() - t0)


func _end(b: int, cut: float) -> void:
	var st: Variant = _live.get(b)
	_live.erase(b)
	if st == null:
		return
	var s: Dictionary = st
	var bn: Variant = s["boards"]
	if bn != null and is_instance_valid(bn):
		(bn as Node).queue_free()
	if not bool(s["anim"]):
		return
	var heap_h := float(s["heap_h"])
	# 落地了还没搭完（很少：手机档 + 一次塌好几栋）：这一帧补完
	if not bool((s["hb"] as Dictionary)["made"]):
		stats["heap_late"] = int(stats["heap_late"]) + 1
		if _authority and dk.ledger:
			# PF-182：联机时瓦砾堆只是外观（可踩高度由房间给），搭到哪算哪，不为它停一帧。它只留一秒多
			var hb: Dictionary = s["hb"]
			s["heap"] = _make_heap(b, hb["buf"], int(hb["cnt"]), heap_h)
			hb["made"] = true
		else:
			_heap_step(b, s, Time.get_ticks_usec() + 1000000000)
	world.call("rubble_apply", s["plan"], 1.0)
	var heap: Variant = s["heap"]
	if heap != null and is_instance_valid(heap):
		(heap as Node3D).position.y = 0.0
	# 瓦砾堆 HEAP_KEEP 秒后沉进地里删掉，可踩高度一起清
	var tw := create_tween()
	tw.tween_interval(HEAP_KEEP)
	if heap != null and is_instance_valid(heap):
		tw.tween_property(heap as Node3D, "position:y", -heap_h * 1.15 - 1.0, HEAP_SINK).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	# 重置可能发生在堆下沉期间。绑定堆的生命周期，不把已释放的堆捕获到回调里。
	var heap_id := 0
	if heap != null and is_instance_valid(heap):
		heap_id = (heap as Node).get_instance_id()
		tw.bind_node(heap as Node)
	tw.tween_callback(_retire_heap.bind(b,heap_id,_heap_epoch))


func _retire_heap(b: int, heap_id: int, epoch: int) -> void:
	if epoch != _heap_epoch:
		return
	world.call("rubble_clear", b)
	if heap_id != 0 and is_instance_id_valid(heap_id):
		var pile := instance_from_id(heap_id) as MultiMeshInstance3D
		if pile != null:
			var mm := pile.multimesh
			pile.hide()
			pile.multimesh = null
			pile.queue_free()
			if mm != null and mm.instance_count <= 8192:
				var bucket: Array = _heap_pool.get(mm.instance_count, [])
				if bucket.size() < (1 if dk.low_memory else 2):
					bucket.append(mm)
					_heap_pool[mm.instance_count] = bucket


func _process(dt: float) -> void:
	if _live.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	_tick(dt)
	stats["proc_max_us"] = maxi(int(stats["proc_max_us"]), Time.get_ticks_usec() - t0)


func _tick(dt: float) -> void:
	# 瓦砾堆分帧搭（所有在塌的楼共用一份预算）
	var th := Time.get_ticks_usec()
	# PF-182：瓦砾和爆破、上传共用整帧预算。返回 0 是这一帧要截断楼，整段让开（瓦砾计划一次至少会做一行）
	var deadline := dk.deco_until(HEAP_BUDGET_US if dk.tier == 0 else HEAP_BUDGET_US * 3 / 5)
	if deadline > 0:
		for b: int in _live.keys():
			var s0: Dictionary = _live[b]
			if bool(s0["anim"]) and not bool((s0["hb"] as Dictionary)["made"]):
				_heap_step(b, s0, deadline)
				if Time.get_ticks_usec() >= deadline:
					break
	var heap_us := Time.get_ticks_usec() - th
	dk.deco_done(heap_us)
	stats["heap_max_us"] = maxi(int(stats["heap_max_us"]), heap_us)
	for b: int in _live.keys():
		var s: Dictionary = _live[b]
		if not bool(s["anim"]):
			continue
		var fs := dk.fall_state(b)
		if fs.is_empty():
			continue
		var xf: Transform3D = fs["xf"]
		var k := clampf((float(fs["t"]) - DkWorld.SHAKE_T) / maxf(float(fs["dur"]) - DkWorld.SHAKE_T, 0.1), 0.0, 1.0)
		var bn: Variant = s["boards"]
		if bn != null and is_instance_valid(bn):
			(bn as Node3D).transform = xf
		var heap: Variant = s["heap"]
		var heap_h := float(s["heap_h"])
		if heap != null and is_instance_valid(heap):
			(heap as Node3D).position.y = lerpf(-heap_h * 1.05, 0.0, clampf(k * 1.15, 0.0, 1.0))
		# 瓦砾可踩高度：按塌下去多少往上长（0.2 秒一次）
		s["rub_t"] = float(s["rub_t"]) - dt
		if float(s["rub_t"]) <= 0.0 and k > 0.0:
			s["rub_t"] = 0.2
			if bool((s["plan"] as Dictionary)["done"]):
				world.call("rubble_apply", s["plan"], k)


## 瓦砾堆分帧搭：先往下算可踩高度表（city_world.rubble_plan_step），算出来的格子接着撒方块（同原老系统 city_collapse._build_heap 的堆形，
## 不再逐格查楼号 / 地形）；都做完建 MultiMesh（实例缓冲一次写好），挂在 city_world 下（名字 Rubble<楼号>），整堆从地下往上升
func _heap_step(b: int, s: Dictionary, deadline: int) -> void:
	var plan: Dictionary = s["plan"]
	var hb: Dictionary = s["hb"]
	var pdone := bool(world.call("rubble_plan_step", plan, deadline))
	var base: PackedFloat32Array = plan["base"]
	var fp: PackedFloat32Array = plan["fp"]
	var ins: PackedByteArray = plan["in"]
	var cx: PackedInt32Array = plan["x"]
	var cz: PackedInt32Array = plan["z"]
	var n := base.size()
	var i := int(hb["i"])
	# 字典里先松手，否则一写就把已经搭好的几十万个数整份复制一遍，每帧一次
	var buf: PackedFloat32Array = hb["buf"]
	hb["buf"] = null
	var cnt := int(hb["cnt"])
	var o := cnt * 16
	var keep := float(hb["keep"])
	var heap_h := float(s["heap_h"])
	var col: Color = (d.get("b_col") as PackedColorArray)[b]
	while i < n:
		if (i & 15) == 0 and Time.get_ticks_usec() >= deadline:
			break
		var fi := fp[i]
		var bi := base[i]
		var inside := ins[i] == 1
		var px0 := float(cx[i])
		var pz0 := float(cz[i])
		i += 1
		if fi <= 0.065 or _rng.randf() > keep:       # 0.065 = 0.02^0.7（原来 f ≤ 0.02 不放）
			continue
		var px := px0 + _rng.randf()
		var pz := pz0 + _rng.randf()
		var hh := heap_h * fi * _rng.randf_range(0.75, 1.25)
		var layers := clampi(int(hh / 1.6) + 1, 1, 4)
		for l in layers:
			var sz := _rng.randf_range(0.8, 2.6) * (1.0 if inside else 0.75)
			var y := bi + hh * (1.0 - float(l) / float(layers)) - sz * 0.3
			var bs := Basis.from_euler(Vector3(_rng.randf_range(-0.6, 0.6), _rng.randf_range(0, TAU), _rng.randf_range(-0.6, 0.6)))
			bs = bs.scaled_local(Vector3(sz, sz * _rng.randf_range(0.35, 0.8), sz * _rng.randf_range(0.6, 1.2)))
			var r := _rng.randf()
			var c := col.darkened(_rng.randf_range(0.0, 0.3)) if r < 0.4 else Color(0.6, 0.58, 0.55).darkened(_rng.randf_range(0.0, 0.35))
			if r > 0.93:
				c = Color(0.35, 0.33, 0.3)
			# MultiMesh 缓冲：每个实例 3×4 变换（按行）+ 颜色 4 个数
			# 成倍预留、按位写，不为每块拼一个临时数组
			if o + 16 > buf.size():
				buf.resize(maxi(buf.size() * 2, 4096))
			buf[o] = bs.x.x
			buf[o + 1] = bs.y.x
			buf[o + 2] = bs.z.x
			buf[o + 3] = px
			buf[o + 4] = bs.x.y
			buf[o + 5] = bs.y.y
			buf[o + 6] = bs.z.y
			buf[o + 7] = y
			buf[o + 8] = bs.x.z
			buf[o + 9] = bs.y.z
			buf[o + 10] = bs.z.z
			buf[o + 11] = pz
			buf[o + 12] = c.r
			buf[o + 13] = c.g
			buf[o + 14] = c.b
			buf[o + 15] = c.a
			o += 16
			cnt += 1
	hb["i"] = i
	hb["buf"] = buf
	hb["cnt"] = cnt
	if pdone and i >= n:
		hb["made"] = true
		s["heap"] = _make_heap(b, buf, cnt, heap_h)
		hb["buf"] = PackedFloat32Array()


func _make_heap(b: int, buf: PackedFloat32Array, cnt: int, heap_h: float) -> Node3D:
	if cnt == 0:
		return null
	# 池按二次幂分档，实例可见数仍等于原计划，尾部填零避免复用上一栋的碎块。
	var cap := maxi(64, nearest_po2(cnt)) if cnt <= 8192 else cnt
	var bucket: Array = _heap_pool.get(cap, [])
	var mm: MultiMesh
	if bucket.is_empty():
		mm = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _heap_mesh
		mm.instance_count = cap
	else:
		mm = bucket.pop_back()
		stats["heap_reused"] = int(stats.get("heap_reused", 0)) + 1
	buf.resize(cap * 16)
	mm.buffer = buf
	mm.visible_instance_count = cnt
	var heap := MultiMeshInstance3D.new()
	heap.multimesh = mm
	heap.material_override = Cel.flat(Color(1.0, 1.0, 1.0), {"vcol": true})
	heap.position.y = -heap_h * 1.05
	heap.name = "Rubble%d" % b
	if dk.tier != 0:
		heap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(heap)
	stats["heaps"] = int(stats["heaps"]) + 1
	return heap


func stats_text() -> String:
	return "%s · 演出：塌 %d、瓦砾堆 %d、连锁砸坑 %d、跟着倒的广告 %d" % [dk.stats_text(), int(stats["collapses"]), int(stats["heaps"]), int((show.get("stats") as Dictionary)["chain"]) if show != null else 0, int(stats["boards"])]
