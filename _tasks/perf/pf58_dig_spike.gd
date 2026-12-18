extends SceneTree
## PF-71 涩谷地面爆破 G0：前置小验证 PV-G1～G3（方案 docs/性能优化/涩谷地面爆破方案.md §9.1）。全部用假数据，不载涩谷、不改正式文件。
## 窗口跑（主控执行；_tasks/ 不进导出包；headless 直接判 fail 退出）。在 游戏源码/ 下：
##   godot_console --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 -s res://_tasks/perf/pf58_dig_spike.gd
##   godot_console --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 -s res://_tasks/perf/pf58_dig_spike.gd -- --web-tier
## 参数（都在 `--` 之后）：
##   --web-tier            按网页档跑（同 main._apply_mobile_tier：不开 MSAA、3D 按 720 线双线性放大）
##   --pf71-rounds=N       计时轮数（默认 5；各模式按轮交替，抵消温漂）
##   --pf71-frames=N       每轮每模式采样帧数（默认 60，前面另丢 15 帧）
##   --pf71-limit=S        总时限秒数（默认 300），到点判 fail 并退出
##
## 流程（垂直同步关、max_fps = 0，帧时只看相对差）：
##   PV-G3  CPU 整数挖坑：按方案 §3.4 的碗面算法，2 m 格点、64 m 分页（32 × 32）、整数厘米，一步 = 一页里 8 行（≤ 256 格点），
##          每步之间隔一帧（同正式的分帧）。新页第一次分配（算 32 × 32 个 T）、缩略层（8 × 8）各算一步，单独计时。
##          一个事件的所有页算完后同一帧提交：换页 + Image + update_layer（E 层 2 KB + 缩略层 128 B），计「提交」耗时；
##          FNV-1a 校验另计。另测 9 页同帧提交（方案的上限）和单次 update_layer(2 KB) 的平均耗时。
##          假地形 1 m 网格 1024²（u16 厘米 + 5000），假下限场 M 512²（大部分 = 底板，散布一些「楼」格 M = T）。
##   PV-G1  地面块着色器（pf58_dig_spike_ground.gdshader）在顶点阶段用 VERTEX_ID 和 texelFetch(sampler2DArray) 下压：
##          1. 功能：用判读色画一帧回读——人造坑（中心 16 m 内压到 −8 m）处 R 高、平地 R 低；G = VERTEX_ID / 4225 在块内随行号增大；
##             不读纹理的变体也要画得出来、且看不到坑。都对才算「可用」。
##          2. 计时：近景 4 块 2 m 地面块（4,737 顶点 / 块，同正式）铺满画面，off（不读纹理）/ thumb（只读缩略层 1 次，无坑）/
##             full（全部有坑，每顶点 6 次读）三种交替；远景 64 块（全可挖区）同样三种，折算回每 4 块。
##   PV-G2  4000 × 4000 m 底板四边形（2 个三角形，高 −13.55 m，和地面同一着色器、plate_mode）：
##          1. 回读：地面铺满时底板一个像素都不该露出；把地面藏起来时底板要满屏（证明它确实画了，只是被深度挡掉）。
##          2. 计时：none（无底板）/ default / first（render_priority −1，先画）/ last（render_priority +1，后画）/
##             sortoff（sorting_offset −100000，排序上当成最远）交替。
## 末行：PF71 RESULT pv_g1=<ok|fail>:<4 块全读的 GPU 增量 ms> pv_g2=<ok|fail>:<推荐设置下有无底板的差 ms> pv_g3=<单步最大 ms>/<提交最大 ms> timer=<gpu|frame> tier=<web|desktop>
##   GPU 增量取「近景直接测」和「远景折算」两者的较大值；兼容渲染器给不出 GPU 时间（全 0）时改用帧间隔，timer=frame。
##   通过线（§9.1）：pv_g1 可用且 ≤ 0.5 ms；pv_g2 被挡住且 ≤ 0.2 ms；pv_g3 单步 ≤ 1 ms、提交 ≤ 1.5 ms。
## 判读截图：res://_shots/pf71_<tier>_{check,plate,pits}.png，缩略图在 res://_shots/preview/ 同名 .jpg。
## 注意：桌面原生读数不等于网页 wasm / 手机读数，网页、手机要另跑；GDScript 在 wasm 下通常慢几倍。故意不写 class_name。

const SHADER_PATH := "res://_tasks/perf/pf58_dig_spike_ground.gdshader"
const SHOT_DIR := "res://_shots"
const SETTLE := 15

# ---- 方案 §3.3 共享参数（厘米） ----
const LAT_CM := 200
const ORIGIN_CM := -51200          # 格点 0 = −512 m
const PLATE_CM := -1350
const K_RC_PM := 800
const RC_MAX_CM := 3200
const K_D_PM := 400
const D_MAX_CM := 1000
const R_MIN_CM := 300
const PERIOD_CM := 192000          # 涩谷循环周期 1920 m
const G_LO := 5                    # |x| < 504 m → 格点号 5..507
const G_HI := 507
const PLATE_Y := -13.5

# ---- 假地形 ----
const TW := 1024                   # 1 m 像素，覆盖 −513..510 m
const TOFF := 513

# 事件：x = 爆心 x（厘米），y = 爆心 z（厘米），z = 半径 r（厘米）。爆心高度取当时地面（含坑）。
const G3_EVENTS: Array[Vector3i] = [
	Vector3i(0, 0, 4000), Vector3i(0, 0, 4000), Vector3i(0, 0, 4000), Vector3i(0, 0, 4000), Vector3i(0, 0, 4000), Vector3i(0, 0, 4000),
	Vector3i(-6000, -2000, 1600), Vector3i(5000, 2000, 1600), Vector3i(3000, -3000, 1600), Vector3i(-3000, 3500, 1600),
	Vector3i(6400, -6400, 1600), Vector3i(-6400, 0, 1600), Vector3i(-6400, 0, 1600), Vector3i(5000, 9000, 1600),
	Vector3i(2000, 1000, 800), Vector3i(-1000, -2500, 800), Vector3i(-4500, 4000, 800), Vector3i(7000, 3000, 800), Vector3i(1000, -4000, 800),
	Vector3i(-50000, -50000, 4000), Vector3i(49000, 30000, 1600), Vector3i(-20000, 15000, 4000), Vector3i(1000, 1000, 250),
	Vector3i(0, 0, 4000), Vector3i(0, 0, 4000),
]

var _args := OS.get_cmdline_user_args()
var _web := false
var _rounds := 5
var _frames := 60
var _limit := 300.0
var _done := false
var _timer := "gpu"
var _vp := RID()

var _scene: Node3D
var _cam: Camera3D
var _tiles: Array[MeshInstance3D] = []
var _near: Array[MeshInstance3D] = []
var _plate: MeshInstance3D
var _sh_off: Shader
var _sh_read: Shader
var _mat_off: ShaderMaterial
var _mat_thumb: ShaderMaterial
var _mat_full: ShaderMaterial
var _mat_check: ShaderMaterial
var _mat_check_off: ShaderMaterial
var _mat_pits: ShaderMaterial
var _mat_plate: ShaderMaterial

# ---- PV-G3 数据 ----
var _terr := PackedByteArray()
var _m := PackedByteArray()
var _pages := {}                   # 页号 → PackedByteArray(2048)，u16 厘米（相对底板），0xFFFF = 未挖
var _tpages := {}                  # 页号 → PackedInt32Array(1024)，T − 底板（厘米）
var _stage := PackedByteArray()    # 正在算的那一页的暂存副本
var _tex_e: Texture2DArray
var _tex_th: Texture2DArray
var _step_us := PackedFloat64Array()
var _step_pts_max := 0
var _alloc_us := PackedFloat64Array()
var _thumb_us := PackedFloat64Array()
var _commit_us := PackedFloat64Array()
var _commit_pages_max := 0
var _fnv_us := PackedFloat64Array()
var _ev_applied := 0
var _ev_skipped := 0
var _pts_changed := 0

# ---- 结果 ----
var _g1_ok := false
var _g1_ms := -1.0
var _g2_ok := false
var _g2_ms := -1.0
var _g3_step := -1.0
var _g3_commit := -1.0
var _g3_pass := false


func _initialize() -> void:
	_web = _args.has("--web-tier")
	for a: String in _args:
		if a.begins_with("--pf71-rounds="):
			_rounds = clampi(int(a.get_slice("=", 1)), 1, 50)
		elif a.begins_with("--pf71-frames="):
			_frames = clampi(int(a.get_slice("=", 1)), 10, 2000)
		elif a.begins_with("--pf71-limit="):
			_limit = clampf(float(a.get_slice("=", 1)), 30.0, 3600.0)
	create_timer(_limit, true, false, true).timeout.connect(_on_deadline)
	_run.call_deferred()


func _on_deadline() -> void:
	_finish("reason=timeout limit_s=%.0f" % _limit)


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		_finish("reason=headless（要窗口跑）")
		return
	if not _setup():
		_finish("reason=setup（着色器或场景没建起来）")
		return
	await _frames_n(10)
	print("PF71 SETUP ", JSON.stringify({"tier": _tier(), "renderer": RenderingServer.get_current_rendering_method(),
		"adapter": RenderingServer.get_video_adapter_name(), "window": [root.size.x, root.size.y],
		"scale3d": root.scaling_3d_scale, "msaa3d": root.msaa_3d, "rounds": _rounds, "frames": _frames}))

	await _pv_g3()
	if _done:
		return
	await _pv_g1()
	if _done:
		return
	await _pv_g2()
	if _done:
		return
	# 收尾：G3 挖出的坑正常着色截一张，给人看坑形
	_set_view(false)
	_plate.visible = false
	for t: MeshInstance3D in _near:
		t.material_override = _mat_pits
	await _frames_n(8)
	_save_shot(await _grab(), "pits")
	_finish("done")


func _finish(note: String) -> void:
	if _done:
		return
	_done = true
	print("PF71 NOTE ", note)
	print("PF71 RESULT pv_g1=%s:%.3f pv_g2=%s:%.3f pv_g3=%.3f/%.3f timer=%s tier=%s" % [
		"ok" if _g1_ok else "fail", _g1_ms, "ok" if _g2_ok else "fail", _g2_ms, _g3_step, _g3_commit, _timer, _tier()])
	quit(0 if (_g1_ok and _g2_ok and _g3_pass) else 1)


func _tier() -> String:
	return "web" if _web else "desktop"


# ================= 场景 =================

func _setup() -> bool:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	if _web:
		root.msaa_3d = Viewport.MSAA_DISABLED
		root.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		root.scaling_3d_scale = clampf(720.0 / maxf(float(root.size.y), 1.0), 0.33, 1.0)
	_vp = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vp, true)
	# 背景纯蓝：判读色里地面 B = 0、底板 B = 1 且 R = 1，回读时能分开天空 / 地面 / 底板
	RenderingServer.set_default_clear_color(Color(0.0, 0.0, 1.0))

	var base := load(SHADER_PATH) as Shader
	if base == null or not base.code.contains("shader_type spatial;"):
		return false
	_sh_off = base
	_sh_read = Shader.new()
	_sh_read.code = base.code.replace("shader_type spatial;", "shader_type spatial;\n#define DIG_READ")

	var empty_e := _tex_const(32, 0xFFFF)
	var empty_th := _tex_const(8, 0xFFFF)
	# full：每个格点都「挖过」，坑底 = 底板上 1 m → 所有顶点走 6 次读的路径
	var full_e := _tex_const(32, 100)
	var full_th := _tex_const(8, 100)
	_mat_off = _mk_mat(_sh_off, empty_e, empty_th, 0)
	_mat_thumb = _mk_mat(_sh_read, empty_e, empty_th, 0)
	_mat_full = _mk_mat(_sh_read, full_e, full_th, 0)
	var chk := _check_pages()
	_mat_check = _mk_mat(_sh_read, chk[0] as Texture2DArray, chk[1] as Texture2DArray, 1)
	_mat_check_off = _mk_mat(_sh_off, empty_e, empty_th, 1)
	_tex_e = _tex_const(32, 0xFFFF)
	_tex_th = _tex_const(8, 0xFFFF)
	_mat_pits = _mk_mat(_sh_read, _tex_e, _tex_th, 0)
	_mat_plate = _mk_mat(_sh_read, empty_e, empty_th, 0)
	_mat_plate.set_shader_parameter("plate_mode", true)

	_scene = Node3D.new()
	root.add_child(_scene)
	_cam = Camera3D.new()
	_cam.fov = 60.0
	_cam.near = 0.5
	_cam.far = 3000.0
	_scene.add_child(_cam)
	_cam.make_current()
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, 30.0, 0.0)
	sun.shadow_enabled = false
	_scene.add_child(sun)

	var mesh := _tile_mesh()
	for a in 8:
		for b in 8:
			var x0 := -512 + 128 * a
			var z0 := -512 + 128 * b
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.position = Vector3(float(x0) + 64.0, 0.0, float(z0) + 64.0)
			mi.material_override = _mat_off
			_scene.add_child(mi)
			_tiles.append(mi)
			if (x0 == -128 or x0 == 0) and (z0 == -128 or z0 == 0):
				_near.append(mi)
	var pm := PlaneMesh.new()
	pm.size = Vector2(4000.0, 4000.0)
	_plate = MeshInstance3D.new()
	_plate.mesh = pm
	_plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_plate.position = Vector3(0.0, PLATE_Y - 0.05, 0.0)
	_plate.material_override = _mat_plate
	_plate.visible = false
	_scene.add_child(_plate)
	_set_view(false)
	return _near.size() == 4


func _mk_mat(sh: Shader, e: Texture2DArray, th: Texture2DArray, debug: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("dig_e", e)
	m.set_shader_parameter("dig_thumb", th)
	m.set_shader_parameter("plate_y", PLATE_Y)
	m.set_shader_parameter("skirt_from", 4225)
	m.set_shader_parameter("debug_view", debug)
	return m


## 近景：4 块 2 m 地面块铺满画面（俯角约 70°）；远景：64 块全可挖区俯视
func _set_view(bulk: bool) -> void:
	for t: MeshInstance3D in _tiles:
		t.visible = bulk or _near.has(t)
	if bulk:
		_cam.look_at_from_position(Vector3(0.0, 900.0, 60.0), Vector3.ZERO)
	else:
		_cam.look_at_from_position(Vector3(0.0, 70.0, 40.0), Vector3(0.0, 0.0, 15.0))


## 假地形：按 128 m 周期，块边上两侧对得上，所以 64 块共用一份网格
func _fh(x: float, z: float) -> float:
	return 1.5 + 0.8 * sin(TAU * x / 128.0) * cos(TAU * z / 64.0) + 0.5 * sin(TAU * z / 128.0 + 1.0)


## 同正式 _ground_tile：65 × 65 顶点 + 四边裙边（下垂 1.5 m）= 4,737 顶点，裙边从 4,225 号起
func _tile_mesh() -> ArrayMesh:
	var n := 64
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	pos.resize((n + 1) * (n + 1))
	nrm.resize((n + 1) * (n + 1))
	for j in n + 1:
		for i in n + 1:
			var x := float(i) * 2.0
			var z := float(j) * 2.0
			pos[i + j * (n + 1)] = Vector3(x - 64.0, _fh(x, z), z - 64.0)
			var hx := _fh(x + 1.0, z) - _fh(x - 1.0, z)
			var hz := _fh(x, z + 1.0) - _fh(x, z - 1.0)
			nrm[i + j * (n + 1)] = Vector3(-hx, 2.0, -hz).normalized()
	var idx := PackedInt32Array()
	for j in n:
		for i in n:
			var a := i + j * (n + 1)
			var b := a + 1
			var c := a + n + 1
			var e := c + 1
			idx.append_array(PackedInt32Array([a, b, c, b, e, c]))
	var edges: Array[Vector2i] = []
	for i in n:
		edges.append(Vector2i(i, i + 1))
		edges.append(Vector2i(n * (n + 1) + i + 1, n * (n + 1) + i))
		edges.append(Vector2i((i + 1) * (n + 1), i * (n + 1)))
		edges.append(Vector2i(i * (n + 1) + n, (i + 1) * (n + 1) + n))
	for e2: Vector2i in edges:
		var base := pos.size()
		pos.append(pos[e2.x] - Vector3(0.0, 1.5, 0.0))
		pos.append(pos[e2.y] - Vector3(0.0, 1.5, 0.0))
		nrm.append(nrm[e2.x])
		nrm.append(nrm[e2.y])
		idx.append_array(PackedInt32Array([e2.x, base, e2.y, e2.y, base, base + 1]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	# 同方案 §5.2「包围盒」：下沿到底板，压下去的块不被视锥剔除
	am.custom_aabb = AABB(Vector3(-66.0, PLATE_Y - 2.0, -66.0), Vector3(132.0, 20.0 - PLATE_Y, 132.0))
	return am


# ================= 纹理 =================

func _tex_const(side: int, v: int) -> Texture2DArray:
	var b := PackedByteArray()
	b.resize(side * side * 2)
	for k in side * side:
		b.encode_u16(k * 2, v)
	var img := Image.create_from_data(side, side, false, Image.FORMAT_RG8, b)
	var imgs: Array[Image] = []
	for layer in 256:
		imgs.append(img)
	var t := Texture2DArray.new()
	if t.create_from_images(imgs) != OK:
		push_error("[pf71] Texture2DArray 建不起来")
	return t


func _tex_pages(pages: Dictionary, side: int) -> Texture2DArray:
	var blank := PackedByteArray()
	blank.resize(side * side * 2)
	blank.fill(255)
	var imgs: Array[Image] = []
	for layer in 256:
		var b: PackedByteArray = pages[layer] if pages.has(layer) else blank
		imgs.append(Image.create_from_data(side, side, false, Image.FORMAT_RG8, b))
	var t := Texture2DArray.new()
	if t.create_from_images(imgs) != OK:
		push_error("[pf71] Texture2DArray 建不起来")
	return t


func _ff_page() -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(2048)
	b.fill(255)
	return b


## 判读用人造坑：(0, 0) 周围 16 m 内的格点压到 −8 m（E = 550），跨 4 页（0 m 正好是页界）
func _check_pages() -> Array:
	var pages := {}
	for dj in range(-8, 9):
		for di in range(-8, 9):
			if di * di + dj * dj > 64:
				continue
			var i := 256 + di
			var j := 256 + dj
			var page := (j / 32) * 16 + i / 32
			if not pages.has(page):
				pages[page] = _ff_page()
			var b: PackedByteArray = pages[page]
			b.encode_u16(((j % 32) * 32 + i % 32) * 2, 550)
			pages[page] = b
	var thumbs := {}
	for page: int in pages.keys():
		thumbs[page] = _thumb_of(pages[page] as PackedByteArray)
	return [_tex_pages(pages, 32), _tex_pages(thumbs, 8)]


## 缩略层 8 × 8：每格管本页 4 × 4 个格点（着色器按 lp / 4 取），取这 4 × 4 再往外 1 圈（6 × 6，本页内）的最小值，
## 这样顶点和它的 4 个邻点只要有一个挖过，门槛就开。注：方案 §3.6 写的是「8 m 点周围 5 × 5」，那是给远景 8 m 网格用的口径，
## 两种用途的取法不同，G4 要定下来（可以各存一层，或远景也按这里的格子取）。跨页的邻点探针里不管。
func _thumb_of(b: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(128)
	for ty in 8:
		for tx in 8:
			var m := 0xFFFF
			for ly in range(maxi(ty * 4 - 1, 0), mini(ty * 4 + 5, 32)):
				for lx in range(maxi(tx * 4 - 1, 0), mini(tx * 4 + 5, 32)):
					m = mini(m, b.decode_u16((ly * 32 + lx) * 2))
			out.encode_u16((ty * 8 + tx) * 2, m)
	return out


# ================= PV-G3 =================

func _pv_g3() -> void:
	var t0 := Time.get_ticks_msec()
	_gen_fake_data()
	print("PF71 G3 fake_data_ms=%d terr_px=%d m_pts=%d" % [Time.get_ticks_msec() - t0, TW * TW, 512 * 512])
	_set_view(false)
	for t: MeshInstance3D in _near:
		t.material_override = _mat_pits
	await _frames_n(5)
	for ev: Vector3i in G3_EVENTS:
		await _dig_event(ev.x, ev.y, ev.z)
		if _done:
			return

	# 9 页同帧提交（方案 §6.1 的上限）：拿 0..8 号页（z ≈ −512 m，画面外）按原样重传，不改数据
	var c9 := PackedFloat64Array()
	var img_e := Image.create_from_data(32, 32, false, Image.FORMAT_RG8, _ff_page())
	var src9: Array[PackedByteArray] = []
	var th9: Array[PackedByteArray] = []
	for layer in 9:
		var b9: PackedByteArray = _pages[layer] if _pages.has(layer) else _ff_page()
		src9.append(b9)
		th9.append(_thumb_of(b9))
	for rep in 5:
		var s := Time.get_ticks_usec()
		for layer in 9:
			_tex_e.update_layer(Image.create_from_data(32, 32, false, Image.FORMAT_RG8, src9[layer]), layer)
			_tex_th.update_layer(Image.create_from_data(8, 8, false, Image.FORMAT_RG8, th9[layer]), layer)
		c9.append(float(Time.get_ticks_usec() - s))
		await process_frame
	# 单次 update_layer(2 KB) 平均：同一层连传 100 次（只量主线程调用本身）
	var s1 := Time.get_ticks_usec()
	for k in 100:
		_tex_e.update_layer(img_e, 0)
	var upd_avg := float(Time.get_ticks_usec() - s1) / 100.0
	if _pages.has(0):
		_tex_e.update_layer(Image.create_from_data(32, 32, false, Image.FORMAT_RG8, _pages[0] as PackedByteArray), 0)
	await process_frame

	var st := _sorted(_step_us)
	_g3_step = _max(_step_us) / 1000.0
	_g3_commit = maxf(_max(_commit_us), _max(c9)) / 1000.0
	var others := maxf(_max(_alloc_us), _max(_thumb_us)) / 1000.0
	_g3_pass = _g3_step <= 1.0 and _g3_commit <= 1.5 and _step_us.size() > 0
	var total := PackedByteArray()
	for page in 256:
		if _pages.has(page):
			total.append_array(_pages[page] as PackedByteArray)
	print("PF71 G3 events=%d applied=%d skipped=%d pages=%d pts_changed=%d steps=%d step_pts_max=%d" % [
		G3_EVENTS.size(), _ev_applied, _ev_skipped, _pages.size(), _pts_changed, _step_us.size(), _step_pts_max])
	print("PF71 G3 step_us p50=%.1f p95=%.1f max=%.1f | alloc_us p50=%.1f max=%.1f (n=%d) | thumb_us p50=%.1f max=%.1f (n=%d)" % [
		_q(st, 0.5), _q(st, 0.95), _max(_step_us), _q(_sorted(_alloc_us), 0.5), _max(_alloc_us), _alloc_us.size(),
		_q(_sorted(_thumb_us), 0.5), _max(_thumb_us), _thumb_us.size()])
	print("PF71 G3 commit_us p50=%.1f max=%.1f pages_max=%d (n=%d) | commit9_us max=%.1f | update_layer_2KB_avg_us=%.2f | fnv_us/event p50=%.1f max=%.1f" % [
		_q(_sorted(_commit_us), 0.5), _max(_commit_us), _commit_pages_max, _commit_us.size(), _max(c9), upd_avg,
		_q(_sorted(_fnv_us), 0.5), _max(_fnv_us)])
	print("PF71 G3 pass=%s step_ms=%.3f commit_ms=%.3f alloc_or_thumb_ms=%.3f all_pages_fnv=%d" % [
		_g3_pass, _g3_step, _g3_commit, others, _fnv(total)])


func _gen_fake_data() -> void:
	_terr.resize(TW * TW * 2)
	var ax := PackedFloat64Array()
	var bz := PackedFloat64Array()
	var cz := PackedFloat64Array()
	for p in TW:
		var w := float(p - TOFF) + 0.5
		ax.append(sin(TAU * w / 128.0))
		bz.append(cos(TAU * w / 64.0))
		cz.append(sin(TAU * w / 128.0 + 1.0))
	for pz in TW:
		var row := pz * TW
		for px in TW:
			var h := 1.5 + 0.8 * ax[px] * bz[pz] + 0.5 * cz[pz]
			_terr.encode_u16((row + px) * 2, int(roundf(h * 100.0)) + 5000)
	# 下限场 M：默认 = 底板（0）；每 64 格点里一块 14 × 12 的「楼」不可挖（M = T）
	_m.resize(512 * 512 * 2)
	_m.fill(0)
	for j in 512:
		if j % 64 < 40 or j % 64 >= 52:
			continue
		for i in 512:
			if i % 64 >= 20 and i % 64 < 34:
				_m.encode_u16((j * 512 + i) * 2, _t_rel(i, j))


## 方案 §3.2：T = floor(四个相邻 1 m 像素之和 / 4) − 5000，再减底板（厘米）
func _t_rel(i: int, j: int) -> int:
	var x := -512 + 2 * i
	var z := -512 + 2 * j
	var p0 := x + TOFF - 1
	var r0 := (z + TOFF - 1) * TW
	var r1 := (z + TOFF) * TW
	var s := _terr.decode_u16((r0 + p0) * 2) + _terr.decode_u16((r0 + p0 + 1) * 2) \
		+ _terr.decode_u16((r1 + p0) * 2) + _terr.decode_u16((r1 + p0 + 1) * 2)
	return s / 4 - 5000 - PLATE_CM


func _ground_rel(i: int, j: int) -> int:
	var page := (j / 32) * 16 + i / 32
	if _pages.has(page):
		var e := (_pages[page] as PackedByteArray).decode_u16(((j % 32) * 32 + i % 32) * 2)
		if e != 0xFFFF:
			return e
	return _t_rel(i, j)


## 新页第一次分配：算这一页 32 × 32 个 T（作为单独一步）
func _alloc_page(page: int) -> void:
	var t := PackedInt32Array()
	t.resize(1024)
	var pi0 := (page % 16) * 32
	var pj0 := (page / 16) * 32
	for lj in 32:
		var z := -512 + 2 * (pj0 + lj)
		var r0 := (z + TOFF - 1) * TW
		var r1 := (z + TOFF) * TW
		for li in 32:
			var p0 := -512 + 2 * (pi0 + li) + TOFF - 1
			var s := _terr.decode_u16((r0 + p0) * 2) + _terr.decode_u16((r0 + p0 + 1) * 2) \
				+ _terr.decode_u16((r1 + p0) * 2) + _terr.decode_u16((r1 + p0 + 1) * 2)
			t[lj * 32 + li] = s / 4 - 5000 - PLATE_CM
	_tpages[page] = t


## 一个事件：方案 §3.4。按页号、行、列升序；一步 = 一页里 8 行（≤ 256 格点），步与步之间隔一帧；全部页算完后同一帧提交
func _dig_event(cx_in: int, cz_in: int, r: int) -> void:
	if r < R_MIN_CM:
		_ev_skipped += 1
		return
	var rc := mini(_fdiv(r * K_RC_PM, 1000), RC_MAX_CM)
	var d := mini(_fdiv(r * K_D_PM, 1000), D_MAX_CM)
	var cx := _fold(cx_in)
	var cz := _fold(cz_in)
	# 爆心钳在当时地面上（相对底板，厘米）：探针取最近格点，正式版由服务端用 groundAt 求
	var cyr := _ground_rel(clampi(_fdiv(cx - ORIGIN_CM + LAT_CM / 2, LAT_CM), 0, 511), clampi(_fdiv(cz - ORIGIN_CM + LAT_CM / 2, LAT_CM), 0, 511))
	var i_lo := maxi(_cdiv(cx - rc - ORIGIN_CM, LAT_CM), G_LO)
	var i_hi := mini(_fdiv(cx + rc - ORIGIN_CM, LAT_CM), G_HI)
	var j_lo := maxi(_cdiv(cz - rc - ORIGIN_CM, LAT_CM), G_LO)
	var j_hi := mini(_fdiv(cz + rc - ORIGIN_CM, LAT_CM), G_HI)
	if i_lo > i_hi or j_lo > j_hi:
		_ev_skipped += 1
		return
	_ev_applied += 1
	var rc2 := rc * rc
	var staged := {}
	for pj in range(j_lo / 32, j_hi / 32 + 1):
		for pi in range(i_lo / 32, i_hi / 32 + 1):
			var page := pj * 16 + pi
			if not _tpages.has(page):
				var sa := Time.get_ticks_usec()
				_alloc_page(page)
				_alloc_us.append(float(Time.get_ticks_usec() - sa))
				await process_frame
			_stage = (_pages[page] as PackedByteArray).duplicate() if _pages.has(page) else _ff_page()
			var t_rel: PackedInt32Array = _tpages[page]
			var r0 := maxi(j_lo, pj * 32)
			var r1 := mini(j_hi, pj * 32 + 31)
			var c0 := maxi(i_lo, pi * 32)
			var c1 := mini(i_hi, pi * 32 + 31)
			var cs := pj * 32 + ((r0 - pj * 32) / 8) * 8
			var changed := 0
			while cs <= r1:
				var a := maxi(r0, cs)
				var b := mini(r1, cs + 7)
				var s := Time.get_ticks_usec()
				changed += _dig_rows(t_rel, pi * 32, pj * 32, a, b, c0, c1, cx, cz, cyr, rc2, d)
				_step_us.append(float(Time.get_ticks_usec() - s))
				_step_pts_max = maxi(_step_pts_max, (b - a + 1) * (c1 - c0 + 1))
				cs += 8
				await process_frame
				if _done:
					return
			if changed > 0:
				staged[page] = _stage
				_pts_changed += changed
	if staged.is_empty():
		return
	var thumbs := {}
	for page: int in staged.keys():
		var s := Time.get_ticks_usec()
		thumbs[page] = _thumb_of(staged[page] as PackedByteArray)
		_thumb_us.append(float(Time.get_ticks_usec() - s))
		await process_frame
	# 提交帧：换入 CPU 页 + 两层 update_layer，同一帧做完
	var sc := Time.get_ticks_usec()
	for page: int in staged.keys():
		var buf: PackedByteArray = staged[page]
		_pages[page] = buf
		_tex_e.update_layer(Image.create_from_data(32, 32, false, Image.FORMAT_RG8, buf), page)
		_tex_th.update_layer(Image.create_from_data(8, 8, false, Image.FORMAT_RG8, thumbs[page] as PackedByteArray), page)
	_commit_us.append(float(Time.get_ticks_usec() - sc))
	_commit_pages_max = maxi(_commit_pages_max, staged.size())
	var sf := Time.get_ticks_usec()
	for page: int in staged.keys():
		_fnv(staged[page] as PackedByteArray)
	_fnv_us.append(float(Time.get_ticks_usec() - sf))
	await process_frame


## 碗面：f = (cy − 底板) − D + fdiv(D·d², Rc²)，钳在 M 上；比现值低才写。改的是 _stage（这一页的暂存副本）
func _dig_rows(t_rel: PackedInt32Array, pi0: int, pj0: int, a: int, b: int, c0: int, c1: int,
		cx: int, cz: int, cyr: int, rc2: int, d: int) -> int:
	var changed := 0
	var top := cyr - d
	for j in range(a, b + 1):
		var dz := ORIGIN_CM + LAT_CM * j - cz
		var dz2 := dz * dz
		if dz2 >= rc2:
			continue
		var lrow := (j - pj0) * 32 - pi0
		var mrow := j * 512
		for i in range(c0, c1 + 1):
			var dx := ORIGIN_CM + LAT_CM * i - cx
			var d2 := dx * dx + dz2
			if d2 >= rc2:
				continue
			var f := top + (d * d2) / rc2      # d·d² ≥ 0，整数除法向零取整 = 向下取整
			var m := _m.decode_u16((mrow + i) * 2)
			if f < m:
				f = m
			var li := lrow + i
			var e := _stage.decode_u16(li * 2)
			var g := e if e != 0xFFFF else t_rel[li]
			if f < g:
				_stage.encode_u16(li * 2, f)
				changed += 1
	return changed


func _fdiv(a: int, b: int) -> int:
	var q := a / b
	if a % b != 0 and ((a < 0) != (b < 0)):
		q -= 1
	return q


func _cdiv(a: int, b: int) -> int:
	return -_fdiv(-a, b)


func _posmod(a: int, b: int) -> int:
	return a - _fdiv(a, b) * b


func _fold(c: int) -> int:
	return _posmod(c + PERIOD_CM / 2, PERIOD_CM) - PERIOD_CM / 2


func _fnv(b: PackedByteArray) -> int:
	var h := 2166136261
	for x: int in b:
		h = ((h ^ x) * 16777619) & 0xFFFFFFFF
	return h


# ================= PV-G1 =================

func _pv_g1() -> void:
	_plate.visible = false
	_set_view(false)
	# 1. 功能：先画不读纹理的变体，再画读纹理的变体（人造坑），都用判读色回读
	for t: MeshInstance3D in _near:
		t.material_override = _mat_check_off
	await _frames_n(8)
	var img_off := await _grab()
	for t: MeshInstance3D in _near:
		t.material_override = _mat_check
	await _frames_n(8)
	var img := await _grab()
	_save_shot(img, "check")
	var fo := _fractions(img_off)
	var fr := _fractions(img)
	var pit := _px(img, Vector3(0.0, -8.0, 0.0)).r
	var flat := _px(img, Vector3(40.0, _fh(40.0, 30.0), 30.0)).r
	var pit_off := _px(img_off, Vector3(0.0, _fh(0.0, 0.0), 0.0)).r
	var vid_a := _px(img, Vector3(20.0, _fh(20.0, 4.0), 4.0)).g     # 块 (0,0) 第 2 行 → VERTEX_ID / 4225 ≈ 0.03
	var vid_b := _px(img, Vector3(20.0, _fh(20.0, 36.0), 36.0)).g   # 第 18 行 → ≈ 0.28
	var func_ok := fo.x < 0.02 and fr.x < 0.02 and pit > 0.5 and flat < 0.1 and pit_off < 0.1 and vid_b - vid_a > 0.15
	print("PF71 G1 CHECK func_ok=%s sky_off=%.4f sky_read=%.4f pit_r=%.3f flat_r=%.3f pit_r_off=%.3f vid_g=%.3f→%.3f pit_frac=%.4f" % [
		func_ok, fo.x, fr.x, pit, flat, pit_off, vid_a, vid_b, fr.z])

	# 2. 计时：先每种都画一遍（着色器第一次用时才编译），再交替采样
	for m: String in ["off", "thumb", "full"]:
		_apply_g1(m)
		await _frames_n(10)
	_set_view(false)
	var near := await _bench(_apply_g1, PackedStringArray(["off", "thumb", "full"]))
	if _done:
		return
	_timer = "gpu" if _any_pos(near["g"] as Dictionary) else "frame"
	_set_view(true)
	for t: MeshInstance3D in _tiles:
		t.material_override = _mat_off
	await _frames_n(10)
	var bulk := await _bench(_apply_g1, PackedStringArray(["off", "thumb", "full"]))
	if _done:
		return
	_set_view(false)
	var key := "rg" if _timer == "gpu" else "rf"
	var n_full := _delta(near, key, "full", "off")
	var n_thumb := _delta(near, key, "thumb", "off")
	var b_full := _delta(bulk, key, "full", "off")
	var b_thumb := _delta(bulk, key, "thumb", "off")
	_print_modes("G1 NEAR(4 块)", near)
	_print_modes("G1 BULK(64 块)", bulk)
	var per4 := b_full * 4.0 / 64.0
	_g1_ms = maxf(n_full, per4)
	_g1_ok = func_ok and _g1_ms <= 0.5
	print("PF71 G1 timer=%s near_full_ms=%.3f near_thumb_ms=%.3f bulk_full_ms=%.3f bulk_thumb_ms=%.3f bulk_full_per4_ms=%.4f bulk_thumb_per4_ms=%.4f headline_ms=%.3f budget_ok=%s" % [
		_timer, n_full, n_thumb, b_full, b_thumb, per4, b_thumb * 4.0 / 64.0, _g1_ms, _g1_ms <= 0.5])


func _apply_g1(m: String) -> void:
	var mat := _mat_off
	if m == "thumb":
		mat = _mat_thumb
	elif m == "full":
		mat = _mat_full
	for t: MeshInstance3D in _tiles:
		t.material_override = mat


# ================= PV-G2 =================

func _pv_g2() -> void:
	_set_view(false)
	# 1. 回读：地面（判读色、带人造坑）铺满时底板不该露出；把地面藏起来时底板要满屏
	for t: MeshInstance3D in _near:
		t.material_override = _mat_check
	_mat_plate.set_shader_parameter("debug_view", 1)
	_plate.visible = true
	await _frames_n(8)
	var img := await _grab()
	_save_shot(img, "plate")
	var f1 := _fractions(img)
	for t: MeshInstance3D in _near:
		t.visible = false
	await _frames_n(8)
	var f2 := _fractions(await _grab())
	for t: MeshInstance3D in _near:
		t.visible = true
	_mat_plate.set_shader_parameter("debug_view", 0)
	var hidden_ok := f1.y < 0.002 and f1.x < 0.02 and f2.y > 0.9
	print("PF71 G2 CHECK hidden_ok=%s plate_frac_covered=%.4f sky_frac=%.4f plate_frac_alone=%.4f" % [hidden_ok, f1.y, f1.x, f2.y])

	# 2. 计时：地面用 thumb 变体（正式口径：读缩略层、无坑），底板几种排序交替
	for t: MeshInstance3D in _near:
		t.material_override = _mat_thumb
	var modes := PackedStringArray(["none", "default", "first", "last", "sortoff"])
	for m: String in modes:
		_apply_g2(m)
		await _frames_n(10)
	var res := await _bench(_apply_g2, modes)
	if _done:
		return
	_apply_g2("none")
	var key := "rg" if _timer == "gpu" else "rf"
	_print_modes("G2", res)
	var d_def := _delta(res, key, "default", "none")
	var d_first := _delta(res, key, "first", "none")
	var d_last := _delta(res, key, "last", "none")
	var d_sort := _delta(res, key, "sortoff", "none")
	var best := "last" if d_last <= d_sort else "sortoff"
	_g2_ms = minf(d_last, d_sort)
	_g2_ok = hidden_ok and _g2_ms <= 0.2
	print("PF71 G2 timer=%s default_ms=%.3f first_ms=%.3f last_ms=%.3f sortoff_ms=%.3f best=%s budget_ok=%s" % [
		_timer, d_def, d_first, d_last, d_sort, best, _g2_ms <= 0.2])


func _apply_g2(m: String) -> void:
	_plate.visible = m != "none"
	_mat_plate.render_priority = -1 if m == "first" else (1 if m == "last" else 0)
	_plate.sorting_offset = -100000.0 if m == "sortoff" else 0.0


# ================= 计时 / 回读工具 =================

## 各模式按轮交替：每轮每模式先丢 SETTLE 帧（GPU 计时有几帧延迟），再采 _frames 帧；返回每轮中位数和全部样本
func _bench(apply: Callable, modes: PackedStringArray) -> Dictionary:
	var rg := {}
	var rf := {}
	var allg := {}
	var allf := {}
	for m: String in modes:
		rg[m] = PackedFloat64Array()
		rf[m] = PackedFloat64Array()
		allg[m] = PackedFloat64Array()
		allf[m] = PackedFloat64Array()
	for r in _rounds:
		for m: String in modes:
			apply.call(m)
			await _frames_n(SETTLE)
			var g := PackedFloat64Array()
			var f := PackedFloat64Array()
			var prev := Time.get_ticks_usec()
			for k in _frames:
				await process_frame
				var now := Time.get_ticks_usec()
				f.append(float(now - prev) / 1000.0)
				prev = now
				g.append(RenderingServer.viewport_get_measured_render_time_gpu(_vp))
			if _done:
				return {}
			var a: PackedFloat64Array = rg[m]
			a.append(_q(_sorted(g), 0.5))
			rg[m] = a
			var b: PackedFloat64Array = rf[m]
			b.append(_q(_sorted(f), 0.5))
			rf[m] = b
			var ag: PackedFloat64Array = allg[m]
			ag.append_array(g)
			allg[m] = ag
			var af: PackedFloat64Array = allf[m]
			af.append_array(f)
			allf[m] = af
	return {"rg": rg, "rf": rf, "g": allg, "f": allf}


## 每轮（模式 − 基线）的中位数，抵消轮间温漂
func _delta(res: Dictionary, key: String, m: String, base: String) -> float:
	if res.is_empty():
		return -1.0
	var tab: Dictionary = res[key]
	var a: PackedFloat64Array = tab[m]
	var b: PackedFloat64Array = tab[base]
	var d := PackedFloat64Array()
	for i in mini(a.size(), b.size()):
		d.append(a[i] - b[i])
	return _q(_sorted(d), 0.5)


func _print_modes(tag: String, res: Dictionary) -> void:
	if res.is_empty():
		return
	var g: Dictionary = res["g"]
	var f: Dictionary = res["f"]
	for m: String in g.keys():
		var gs := _sorted(g[m] as PackedFloat64Array)
		var fs := _sorted(f[m] as PackedFloat64Array)
		print("PF71 %s mode=%s n=%d gpu_p50=%.3f gpu_p95=%.3f frame_p50=%.3f frame_p95=%.3f" % [
			tag, m, gs.size(), _q(gs, 0.5), _q(gs, 0.95), _q(fs, 0.5), _q(fs, 0.95)])


func _any_pos(d: Dictionary) -> bool:
	for m: String in d.keys():
		for v: float in (d[m] as PackedFloat64Array):
			if v > 0.0:
				return true
	return false


func _frames_n(n: int) -> void:
	for i in n:
		await process_frame


func _grab() -> Image:
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


## 世界点 → 回读图上的像素颜色（按可见矩形折算，适配 canvas_items 拉伸和 3D 缩放）
func _px(img: Image, w: Vector3) -> Color:
	var sp := _cam.unproject_position(w)
	var vr := root.get_visible_rect().size
	var x := clampi(int(sp.x / maxf(vr.x, 1.0) * float(img.get_width())), 0, img.get_width() - 1)
	var y := clampi(int(sp.y / maxf(vr.y, 1.0) * float(img.get_height())), 0, img.get_height() - 1)
	return img.get_pixel(x, y)


## 判读色占比：x = 天空（纯蓝），y = 底板（R 高 B 高），z = 坑（R 高 B 低）
func _fractions(img: Image) -> Vector3:
	var n := 0
	var sky := 0
	var plate := 0
	var pit := 0
	for y in range(2, img.get_height() - 2, 6):
		for x in range(2, img.get_width() - 2, 6):
			var c := img.get_pixel(x, y)
			n += 1
			if c.b > 0.5:
				if c.r > 0.6:
					plate += 1
				elif c.r < 0.3:
					sky += 1
			elif c.r > 0.5:
				pit += 1
	var k := 1.0 / float(maxi(n, 1))
	return Vector3(float(sky) * k, float(plate) * k, float(pit) * k)


func _save_shot(img: Image, name: String) -> void:
	if img == null or img.is_empty():
		return
	var tag := "pf71_%s_%s" % [_tier(), name]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR + "/preview"))
	img.save_png(ProjectSettings.globalize_path("%s/%s.png" % [SHOT_DIR, tag]))
	var pv := img.duplicate() as Image
	pv.convert(Image.FORMAT_RGB8)
	pv.resize(640, maxi(int(640.0 * float(img.get_height()) / float(maxi(img.get_width(), 1))), 1))
	pv.save_jpg(ProjectSettings.globalize_path("%s/preview/%s.jpg" % [SHOT_DIR, tag]), 0.85)


func _sorted(a: PackedFloat64Array) -> PackedFloat64Array:
	var s := a.duplicate()
	s.sort()
	return s


func _q(s: PackedFloat64Array, q: float) -> float:
	if s.is_empty():
		return -1.0
	return s[clampi(int(q * float(s.size() - 1) + 0.5), 0, s.size() - 1)]


func _max(a: PackedFloat64Array) -> float:
	var m := -1.0
	for v: float in a:
		m = maxf(m, v)
	return m
