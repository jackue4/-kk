extends SceneTree
## PF-51c 通用 Boss 特效池化探针（看帧时要窗口，主控跑；headless 也能跑，只是帧时不作数）。
## 同一套 Boss 全招式序列按战斗时间放满 30 s，再空闲 5 s：
##   登场晶陨 + 裂隙 → 崩山锤（含二段冲击）→ 回旋横扫 → 晶脉裂地（五道）→ 天坠晶柱（十根）→ 晶矢齐射（十二颗）→ 界环扩散（地面 + 两道空中）
##   → 压城坠击 → 晶渊崩界起 / 收（四根界钉，探针里只撑 2 s）→ 击碎；全程每 0.6 s 踩一步碎块。
## 只调 BkFx，招式里的调用照抄 cb_boss / bk_boss / cb_director（含出招方自己挂的网格、自己 queue_free 的晶矢和计时节点、
## 预警跟随、地缝弱引用驱动、预警圈 reparent 到界钉下）；判定、拆楼、声音、Vfx 星芒 / 空间波动（Vfx.root 为空时不画）不在这里。
## 运行（在 xiuxian-RPG 目录）：
##   改后（池化）：Godot_console --path 游戏源码 --script res://_tasks/perf/pf51c_boss_fx_pool.gd
##   改前对照：    Godot_console --path 游戏源码 --script res://_tasks/perf/pf51c_boss_fx_pool.gd -- --pf51c-baseline
##   网页档：前面加 --rendering-method gl_compatibility；手机档减量：-- --lite（可和 --pf51c-baseline 同用）
## 每帧记：帧时、bk_fx 新建节点数 / ShaderMaterial 数（BkFx.made_nodes / made_mats 取差）、在用特效数、特效根直接子节点数；
## 每 30 帧数一次特效根下全部节点（含池里空闲的）。池化档另做复位检查（材质参数清回默认、变换 / meta / 回调复位、旧回调不再执行）。
## 末行：PF51C RESULT mode=pool|baseline tier=desktop|lite ... ok=true|false

const BkFx := preload("res://scripts/boss_kit/bk_fx.gd")
const Combat := preload("res://scripts/combat.gd")

const ACTIVE_US := 30_000_000
const IDLE_US := 5_000_000
const TEST_SEED := 51_003
const S := 11.0                  # 巨像放大倍数（bk_boss 默认 s）
const ULT_HOLD := 2.0            # 晶渊崩界撑多久（实战 14 s，探针压短，好在 30 s 里放全一轮）
const CYCLE := 30.5
const MAG := Color(1.0, 0.24, 0.66)

var host: Node3D
var lite := false
var clock := 0.0
var jobs: Array = []             # [战斗时间, Callable]
var live_fx: Array = []          # 同 bk_boss._live_fx：招被打断就收掉的预警
var track_tele: Node3D = null    # 同 cb_boss._track_tele
var anchors: Array = []          # 界钉网格节点
var tethers: Array = []
var rift: Node3D = null
var rift_t := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	lite = args.has("--lite")
	var pooled := BkFx.Fx.pool_on
	var windowed := DisplayServer.get_name() != "headless"
	Engine.max_fps = 60
	if windowed:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var cam := Camera3D.new()
	cam.far = 3000.0
	root.add_child(cam)
	cam.position = Vector3(0.0, 70.0, 170.0)
	cam.look_at(Vector3(0.0, 15.0, 0.0))
	cam.make_current()
	host = Node3D.new()
	host.name = "PF51CHost"
	root.add_child(host)
	print("PF51C setup engine=%s renderer=%s windowed=%s mode=%s tier=%s seed=%d max_fps=%d" % [
		Engine.get_version_info()["string"], RenderingServer.get_current_rendering_method(), windowed,
		"pool" if pooled else "baseline", "lite" if lite else "desktop", TEST_SEED, Engine.max_fps])

	# 先把每种特效画一遍（编着色器），再换一个全新的特效根（池是空的，同开战），从零计数
	BkFx.setup(host, {}, lite)
	_prime()
	for i in 3:
		await RenderingServer.frame_post_draw
	await _wait_real(2_500_000)
	BkFx.clear()
	await process_frame
	await process_frame
	var leftover := BkFx.live()
	BkFx.setup(host, {}, lite)
	BkFx.made_nodes = 0
	BkFx.made_mats = 0
	seed(TEST_SEED)

	var frame_ms := PackedFloat64Array()
	var new_nodes := PackedInt32Array()
	var new_mats := PackedInt32Array()
	var peak_active := 0
	var peak_children := 0
	var peak_total := 0
	var frames := 0
	var cycles := 0
	var start := Time.get_ticks_usec()
	var last := start
	var last_nodes := 0
	var last_mats := 0
	var next_cycle := 0.0
	while true:
		await process_frame
		var now := Time.get_ticks_usec()
		if frames > 0:
			frame_ms.append(float(now - last) / 1000.0)
			new_nodes.append(BkFx.made_nodes - last_nodes)
			new_mats.append(BkFx.made_mats - last_mats)
		last_nodes = BkFx.made_nodes
		last_mats = BkFx.made_mats
		var dt := float(now - last) / 1_000_000.0 if frames > 0 else 0.0
		last = now
		frames += 1
		if now - start >= ACTIVE_US:
			break
		clock += Combat.cdt(dt)
		if clock >= next_cycle:
			_cycle(cycles == 0)
			cycles += 1
			next_cycle += CYCLE
		_follow(dt)
		_run_jobs()
		peak_active = maxi(peak_active, BkFx.live())
		peak_children = maxi(peak_children, BkFx.root.get_child_count())
		if frames % 30 == 0:
			peak_total = maxi(peak_total, _count(BkFx.root))
	var made_nodes_total := BkFx.made_nodes
	var made_mats_total := BkFx.made_mats

	# 已经排上的招先放完（掉帧时战斗时钟比真实时间慢，最多再等 20 s），然后空闲 5 s：不再出新招，裂隙常驻
	var drain_start := Time.get_ticks_usec()
	while not jobs.is_empty() and Time.get_ticks_usec() - drain_start < 20_000_000:
		await process_frame
		clock += Combat.cdt(get_root().get_process_delta_time())
		_follow(0.0)
		_run_jobs()
	var pending := jobs.size()
	var idle_start := Time.get_ticks_usec()
	while Time.get_ticks_usec() - idle_start < IDLE_US:
		await process_frame
		clock += Combat.cdt(get_root().get_process_delta_time())
		_follow(0.0)
		_run_jobs()
	var st := BkFx.pool_stats()
	var idle_active := BkFx.live()
	var idle_children := BkFx.root.get_child_count()
	var idle_total := _count(BkFx.root)
	var idle_new_nodes := BkFx.made_nodes - made_nodes_total
	var reset_ok := true
	if pooled:
		reset_ok = await _reset_check()

	frame_ms.sort()
	new_nodes.sort()
	new_mats.sort()
	# 空闲后只剩裂隙（life = -1，常驻）在用；池化档特效根下 = 池里空闲 + 裂隙
	var drained := idle_active == 1 and leftover == 0 and pending == 0
	if pooled:
		drained = drained and idle_children == int(st["idle"]) + 1
	else:
		drained = drained and idle_children == 1
	var ok := drained and reset_ok
	print("PF51C frames=%d cycles=%d frame_ms p50=%.2f p95=%.2f p99=%.2f max=%.2f" % [
		frame_ms.size(), cycles, _pct(frame_ms, 0.5), _pct(frame_ms, 0.95), _pct(frame_ms, 0.99), _pct(frame_ms, 1.0)])
	print("PF51C new_nodes_per_frame peak=%d p95=%d total=%d | new_mats_per_frame peak=%d p95=%d total=%d" % [
		_ipct(new_nodes, 1.0), _ipct(new_nodes, 0.95), made_nodes_total, _ipct(new_mats, 1.0), _ipct(new_mats, 0.95), made_mats_total])
	print("PF51C peak active_fx=%d root_children=%d root_nodes_total=%d" % [peak_active, peak_children, peak_total])
	print("PF51C idle_5s active_fx=%d root_children=%d root_nodes_total=%d pool_idle=%d new_nodes_while_idle=%d kinds=%s" % [
		idle_active, idle_children, idle_total, int(st["idle"]), idle_new_nodes, str(st["kinds"])])
	print("PF51C RESULT mode=%s tier=%s renderer=%s windowed=%s p95_ms=%.2f max_ms=%.2f node_peak=%d node_p95=%d mat_peak=%d mat_p95=%d nodes_total=%d mats_total=%d peak_active=%d pool_idle=%d idle_nodes=%d drained=%s reset_ok=%s ok=%s" % [
		"pool" if pooled else "baseline", "lite" if lite else "desktop", RenderingServer.get_current_rendering_method(), windowed,
		_pct(frame_ms, 0.95), _pct(frame_ms, 1.0), _ipct(new_nodes, 1.0), _ipct(new_nodes, 0.95), _ipct(new_mats, 1.0), _ipct(new_mats, 0.95),
		made_nodes_total, made_mats_total, peak_active, int(st["idle"]), idle_total, drained, reset_ok, ok])
	BkFx.clear()
	quit(0 if ok else 1)


# ---------- 工具 ----------

func _wait_real(us: int) -> void:
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < us:
		await process_frame


func _at(delay: float, fn: Callable) -> void:
	jobs.append([clock + delay, fn])


func _run_jobs() -> void:
	var i := 0
	while i < jobs.size():
		var j: Array = jobs[i]
		if clock >= float(j[0]):
			jobs.remove_at(i)
			(j[1] as Callable).call()
			continue
		i += 1


## 每帧跟着走的：压城坠击的影子跟着 Boss（cb_boss._track_tele）、裂隙张开（cb_director._intro_tick）
func _follow(dt: float) -> void:
	if track_tele != null and is_instance_valid(track_tele):
		track_tele.global_position = Vector3(sin(clock) * 2.0, 0.22, cos(clock) * 2.0)
	if rift != null and is_instance_valid(rift):
		rift_t += dt
		rift.set_meta("open", clampf(rift_t / 1.4, 0.0, 1.0))


func _count(n: Node) -> int:
	var k := 1
	for ch in n.get_children():
		k += _count(ch)
	return k


func _pct(a: PackedFloat64Array, q: float) -> float:
	if a.is_empty():
		return 0.0
	return a[clampi(int(ceil(q * float(a.size()))) - 1, 0, a.size() - 1)]


func _ipct(a: PackedInt32Array, q: float) -> int:
	if a.is_empty():
		return 0
	return a[clampi(int(ceil(q * float(a.size()))) - 1, 0, a.size() - 1)]


func _player() -> Vector3:
	return Vector3(cos(clock * 0.3) * 35.0, 0.0, sin(clock * 0.3) * 35.0)


func _n(desktop: int, mobile: int) -> int:
	return mobile if lite else desktop


# ---------- 预热：每种画一个 ----------

func _prime() -> void:
	var p := Vector3(0.0, 0.0, 40.0)
	BkFx.tele(p, 3.0, 0.3)
	BkFx.tele(p, 3.0, 0.3, {"kind": 1})
	BkFx.tele(p, 3.0, 0.3, {"kind": 2})
	BkFx.warn_cyl(p, 4.0, 0.0, 4.0, 0.3)
	BkFx.wave(p, 2.0, 4.0, 2.0, 0.4)
	BkFx.wave(p, 2.0, 4.0, 2.0, 0.4, {"air": true})
	BkFx.sweep(p, 4.0, 0.0, 4.0, Vector3.RIGHT, 0.2)
	BkFx.beam(p, 3.0, 40.0)
	BkFx.crack(p, Vector3.FORWARD, 8.0, 2.0, 0.4)
	BkFx.spike(p, 3.0, 1.0, 0.2)
	BkFx.shards(p + Vector3.UP, 1.0, 3)
	var rf := BkFx.rift(p + Vector3.UP * 20.0, 20.0)
	rf.set_meta("open", 1.0)
	var b := BkFx.bolt_node()
	b.global_position = p + Vector3.UP * 3.0
	BkFx.run(0.4, func(_nd: Node3D, t: float, _dt: float) -> void:
		if t >= 0.4 and is_instance_valid(b):
			b.queue_free()).set_meta("watch", [b])


# ---------- 招式序列 ----------

func _cycle(first: bool) -> void:
	if first:
		rift = BkFx.rift(Vector3.UP * 150.0, 300.0)
		rift.rotation.y = randf() * TAU
		rift_t = 0.0
	_meteor()
	_at(1.0, _smash)
	_at(3.8, _sweep)
	_at(6.2, _vein)
	_at(9.8, _pillars)
	_at(15.2, _bolts)
	_at(18.2, _ring)
	_at(20.6, _slam)
	_at(26.5, _ult_begin)
	_at(26.5 + ULT_HOLD, _ult_end)
	_at(29.5, _shatter)
	for k in int(CYCLE / 0.6):
		_at(float(k) * 0.6, func() -> void:
			var a := randf() * TAU
			BkFx.shards(Vector3(cos(a), 0.0, sin(a)) * S * randf_range(0.6, 1.2), 1.0, _n(4, 2), 0.6))


## 同 bk_boss._shock：圆柱波 + 每帧判一圈的计时节点
func _shock(c: Vector3, r0: float, v: float, h := 3.6, life := 1.15) -> void:
	BkFx.wave(c, r0, v, h, life)
	var st := {"next": 0.0}
	BkFx.run(life, func(_nd: Node3D, t: float, _dt: float) -> void:
		var r := r0 + v * t
		if r >= float(st["next"]):
			st["next"] = r + 6.0)


## 同 bk_boss._impact_fx（boom 是 Vfx 的，不在这里）
func _impact_fx(p: Vector3, r: float) -> void:
	BkFx.shards(p + Vector3.UP * 1.0, 1.6, _n(11, 6))
	BkFx.petals(p, r * 0.7, _n(8, 6))
	BkFx.scorch(p, r * 1.1)


func _meteor() -> void:
	var spot := Vector3(20.0, 0.0, 20.0)
	var top := spot + Vector3.UP * 140.0
	var fall := 0.7
	var n := BkFx.run(fall, func(nd: Node3D, t: float, _dt: float) -> void:
		var u := clampf(t / fall, 0.0, 1.0)
		nd.global_position = top.lerp(spot, u * u)
		nd.rotation = Vector3(0.6, t * 6.0, 0.3), top)
	var mi := BkFx.mesh_node(BkFx.crystal(), BkFx.crystal_mat(0.5, 0.3), n)
	mi.scale = Vector3(7.0, 18.0, 7.0)
	mi.rotation.x = PI
	var tm := BkFx.mat4(BkFx.SH_BEAM, {"k": 0.9, "bands": 14.0})
	var tail := BkFx.run(fall + 0.1, func(nd: Node3D, t: float, _dt: float) -> void:
		var u := clampf(t / fall, 0.0, 1.0)
		var y := lerpf(top.y, spot.y, u * u)
		nd.global_position = Vector3(spot.x, y, spot.z)
		nd.scale = Vector3(5.0 * (1.0 - u * 0.3), top.y - y + 0.1, 5.0)
		tm.set_shader_parameter("t", t), top)
	BkFx.mesh_node(BkFx.tube(), tm, tail)


func _smash() -> void:
	var imp := Vector3(0.51, 0.0, -2.70) * S
	var t_imp := 1.28
	var r := 0.95 * S
	live_fx.append(BkFx.tele(imp, r, t_imp))
	_at(t_imp, func() -> void:
		live_fx.clear()
		_shock(imp, r * 0.6, 40.0)
		_impact_fx(imp, r))
	_at(t_imp + 0.42, func() -> void: _shock(imp, r * 0.5, 34.0))


func _sweep() -> void:
	var R := 3.05 * S
	var y1 := 1.95 * S
	var t0 := 0.84 / 0.9
	live_fx.append(BkFx.warn_cyl(Vector3.ZERO, R, 0.0, y1, t0))
	live_fx.append(BkFx.tele(Vector3.ZERO, R, t0))
	_at(t0, func() -> void:
		live_fx.clear()
		BkFx.sweep(Vector3.ZERO, R, 0.2 * S, y1, Vector3.RIGHT, 0.3, -1.0)
		BkFx.wave(Vector3.UP * (1.25 * S), R * 0.7, R * 1.6, 3.0, 0.4, {"air": true, "vis": 2.0}))


func _vein() -> void:
	var d := Vector3(0.0, 0.0, 1.0)
	var offs: Array[float] = [0.0, -0.62, 0.62, -1.25, 1.25]
	var t_imp := 0.78 / 0.8
	var L := 78.0
	for i in 5:
		var dir := d.rotated(Vector3.UP, offs[i])
		var from := dir * 0.85 * S
		var ck := BkFx.crack(from, dir, L, 5.5, t_imp + 2.6)
		live_fx.append(ck)
		var ck_ref: WeakRef = weakref(ck)
		BkFx.run(t_imp + 2.6, func(nd: Node3D, t: float, _dt: float) -> void:
			var ckn := ck_ref.get_ref() as Node3D
			if ckn == null:
				nd.queue_free()
				return
			ckn.set_meta("reach", clampf(t / 0.4, 0.0, 1.0))
			var heat := 0.45 * clampf(t / t_imp, 0.0, 1.0)
			if t >= t_imp:
				heat = 1.0 if t < t_imp + 1.5 else maxf(1.0 - (t - t_imp - 1.5) / 0.6, 0.02)
			ckn.set_meta("heat", heat))
		_at(t_imp, func() -> void:
			live_fx.erase(ck)
			_vein_wave(from, dir, L))
	_at(t_imp, func() -> void: _impact_fx(Vector3(0.0, 0.0, 0.5 * S), 0.7 * S))


func _vein_wave(from: Vector3, dir: Vector3, L: float) -> void:
	var step := 4.5
	for j in int(L / step):
		_at(float(j) * step / 58.0, func() -> void:
			var p := from + dir * (float(j) + 0.5) * step
			BkFx.spike(p + dir.cross(Vector3.UP) * randf_range(-1.0, 1.0), randf_range(7.0, 10.5), randf_range(1.5, 2.1), 1.0, dir, 0.32)
			if j % 3 == 0 and not lite:
				BkFx.wave(p, 1.2, 16.0, 1.0, 0.28, {"vis": 2.4, "kick": false}))


func _pillars() -> void:
	for i in 10:
		_at(0.45 + float(i) * 0.36, func() -> void:
			var p := _player()
			if i % 2 == 1:
				p += Vector3(6.0, 0.0, 4.0)
			BkFx.tele(p, 6.5, 1.05)
			if i % 2 == 0:
				BkFx.tele(p + Vector3.UP * 12.0, 6.5, 1.05, {"kind": 2})
			_at(1.05, func() -> void: BkFx.beam(p, 6.5)))


func _bolts() -> void:
	var n := 12
	for i in n:
		_at(0.25 + float(i) * 0.05, func() -> void: _bolt(i, n))


## 同 cb_boss._bolt：晶矢节点出招方自己删，计时节点用 watch 判活
func _bolt(i: int, n: int) -> void:
	var u := float(i) / float(maxi(n - 1, 1)) * 2.0 - 1.0
	var p0 := Vector3(u * 1.5 * S, 1.2 * S, 0.6 * S)
	var b := BkFx.bolt_node()
	b.global_position = p0
	var st := {"v": Vector3.ZERO, "go": 0.7 + float(i) * 0.09}
	var bolt_fx := BkFx.run(4.6, func(nd: Node3D, t: float, dt: float) -> void:
		if not is_instance_valid(b):
			nd.queue_free()
			return
		var aim := _player() + Vector3.UP
		var bp := b.global_position
		var v: Vector3 = st["v"]
		if t < float(st["go"]):
			b.global_position = p0 + Vector3.UP * sin(t * 6.0 + float(i)) * 0.4
			return
		if v == Vector3.ZERO:
			v = (aim - bp).normalized() * 50.0
		elif t - float(st["go"]) < 0.85:
			var want := (aim - bp).normalized() * 50.0
			v = v.slerp(want, clampf(2.2 * dt, 0.0, 1.0)) if v.normalized().dot(want.normalized()) > -0.95 else v
		st["v"] = v
		bp += v * dt
		b.global_position = bp
		if v.length_squared() > 0.1:
			b.basis = Basis.looking_at(v.normalized(), Vector3.UP if absf(v.normalized().y) < 0.98 else Vector3.FORWARD)
		if bp.distance_to(aim) < 1.8 or bp.y < 0.3 or t > 4.4:
			BkFx.shards(bp, 0.5, 3)
			b.queue_free()
			nd.queue_free())
	bolt_fx.set_meta("watch", [b])


func _ring() -> void:
	var hs: Array[float] = [-1.0, 9.5, 18.0]
	var r0 := 0.9 * S
	for h: float in hs:
		var hy := 0.3 if h < 0.0 else h
		live_fx.append(BkFx.tele(Vector3(0.0, hy, 0.0), r0, 0.8, {"kind": 2}))
	_at(0.8, func() -> void:
		live_fx.clear()
		for h: float in hs:
			_ring_emit(h, r0))


func _ring_emit(h: float, r0: float) -> void:
	var v := 24.0
	var life := 4.2
	var st := {"next": 0.0}
	if h < 0.0:
		BkFx.wave(Vector3.ZERO, r0, v, 2.6, life)
	else:
		BkFx.wave(Vector3(0.0, h, 0.0), r0, v, 4.0, life, {"air": true, "vis": 1.5})
	BkFx.run(life, func(_nd: Node3D, t: float, _dt: float) -> void:
		var r := r0 + v * t
		if r >= float(st["next"]) and r < 90.0:
			st["next"] = r + 7.0)


func _slam() -> void:
	var tl := BkFx.tele(Vector3(0.0, 0.22, 0.0), 1.1 * S, 2.25, {"kind": 1, "col": MAG, "hold": 0.6})
	track_tele = tl
	live_fx.append(tl)
	_at(0.5, func() -> void:
		_impact_fx(Vector3.ZERO, 0.8 * S)
		_shock(Vector3.ZERO, 0.6 * S, 30.0, 3.0))
	_at(2.27, func() -> void:
		live_fx.clear()
		track_tele = null
		var r := 1.1 * S
		_shock(Vector3.ZERO, r * 0.85, 44.0)
		_at(0.3, func() -> void: _shock(Vector3.ZERO, r * 0.6, 30.0))
		_impact_fx(Vector3.ZERO, r * 1.2))


## 同 cb_boss._ult_begin：界钉（出招方挂的晶体网格 + reparent 进来的预警圈）+ 光索（出招方挂的圆筒网格）+ 光索驱动（弱引用）
func _ult_begin() -> void:
	anchors.clear()
	tethers.clear()
	var core := Vector3(0.0, 1.6 * S, 0.0)
	for i in 4:
		var a := PI * 0.25 + PI * 0.5 * float(i)
		var ap := Vector3(sin(a), 0.0, cos(a)) * 52.0 + Vector3.UP * (32.0 + 7.0 * float(i % 2))
		var mesh := BkFx.run(-1.0, func(nd: Node3D, t: float, _dt: float) -> void:
			nd.rotation.y = t * 0.8
			nd.scale = Vector3.ONE * (1.0 + 0.04 * sin(t * 5.0)), ap)
		var cm := BkFx.crystal_mat(0.25, 0.22)
		var mi := BkFx.mesh_node(BkFx.crystal(), cm, mesh)
		mi.scale = Vector3(2.6, 9.0, 2.6)
		mi.position.y = 4.5
		mi.rotation.x = PI
		var tl := BkFx.tele(ap, 6.0, ULT_HOLD + 1.0, {"kind": 2})
		tl.reparent(mesh)
		anchors.append(mesh)
		var tm := BkFx.mat4(BkFx.SH_BEAM, {"k": 0.7, "bands": 10.0})
		var teth := BkFx.run(-1.0, Callable(), ap)
		var tmi := BkFx.mesh_node(BkFx.tube(), tm, teth)
		var teth_ref: WeakRef = weakref(teth)
		var tmi_ref: WeakRef = weakref(tmi)
		BkFx.run(ULT_HOLD + 2.0, func(nd: Node3D, t: float, _dt: float) -> void:
			var tn := teth_ref.get_ref() as Node3D
			var tmn := tmi_ref.get_ref() as Node3D
			if tn == null or tmn == null:
				nd.queue_free()
				return
			tm.set_shader_parameter("t", t)
			var dd := core - ap
			var l := dd.length()
			if l < 0.1:
				return
			tn.global_transform = Transform3D(Basis.looking_at(dd / l, Vector3.UP if absf(dd.y / l) < 0.98 else Vector3.FORWARD) * Basis(Vector3.RIGHT, -PI * 0.5), ap)
			tmn.scale = Vector3(0.35, l, 0.35))
		tethers.append(teth)


## 同 cb_boss._ult_end（没碎完那一支）：出招方删界钉 / 光索，碎块 + 一整圈巨波 + 火瓣
func _ult_end() -> void:
	for n in tethers:
		if is_instance_valid(n):
			(n as Node).queue_free()
	tethers.clear()
	for n in anchors:
		if is_instance_valid(n):
			BkFx.shards((n as Node3D).global_position, 1.8, 8)
			(n as Node).queue_free()
	anchors.clear()
	BkFx.wave(Vector3.ZERO, 6.0, 260.0, 90.0, 0.9, {"vis": 1.3, "kick": false})
	BkFx.petals(Vector3.ZERO, 26.0, 10)


## 同 cb_boss._on_shatter：一大圈碎块 + 五根光柱
func _shatter() -> void:
	BkFx.shards(Vector3.UP * S, 4.0, _n(36, 16), 1.4)
	for i in 5:
		var a := randf() * TAU
		BkFx.beam(Vector3(sin(a), 0.0, cos(a)) * randf_range(0.0, 14.0), randf_range(3.0, 6.0))


# ---------- 复位检查（池化档） ----------

## 从池里取回来的东西不带上一次的状态：材质逐帧参数清回默认、变换 / meta / 可见 / process 复位；回池后旧回调不再执行
func _reset_check() -> bool:
	var ok := true
	var made0 := BkFx.made_nodes
	var mats0 := BkFx.made_mats
	# 1 预警圈：上一次逐帧写过 fill / t、末段放大过节点
	var n := BkFx.tele(Vector3(0.0, 0.0, 30.0), 2.0, 0.1)
	var m := (n.get_child(0) as MeshInstance3D).material_override as ShaderMaterial
	var c1 := m.get_shader_parameter("fill") == null and m.get_shader_parameter("t") == null \
			and n.scale.is_equal_approx(Vector3.ONE) and n.visible and n.is_processing() and n.get_meta_list().is_empty()
	# 2 晶刺：上一次写过 glow / cut（描边 next_pass 也写过 cut），节点歪过、缩过
	var sp := BkFx.spike(Vector3(5.0, 0.0, 30.0), 3.0, 1.0, 0.1)
	var sm := (sp.get_child(0) as MeshInstance3D).material_override as ShaderMaterial
	var c2 := sm.get_shader_parameter("cut") == null and is_equal_approx(float(sm.get_shader_parameter("glow")), 1.0)
	if not lite:
		c2 = c2 and sm.next_pass is ShaderMaterial and (sm.next_pass as ShaderMaterial).get_shader_parameter("cut") == null
	# 3 地缝：meta 只剩这一招设的 heat / reach，没有上一次的 watch / r
	var ck := BkFx.crack(Vector3(-5.0, 0.0, 30.0), Vector3.FORWARD, 8.0, 2.0, 0.1)
	var metas := ck.get_meta_list()
	var c3 := metas.size() == 2 and ck.has_meta("heat") and ck.has_meta("reach") and float(ck.get_meta("reach")) == 0.0
	# 上面三招都该从池里取（不新建节点 / 材质），否则 1–3 查的是新节点，不作数
	var from_pool := BkFx.made_nodes == made0 and BkFx.made_mats == mats0
	# 4 旧回调：回池后不再被调用（同一个节点被下一招取走后也只跑新回调）
	var hits := {"old": 0, "new": 0}
	var a := BkFx.run(0.05, func(_nd: Node3D, _t: float, _dt: float) -> void: hits["old"] = int(hits["old"]) + 1)
	a.set_meta("watch", [host])
	while is_instance_valid(a) and a.on:
		await process_frame
	var old_after_end := int(hits["old"])
	var b := BkFx.run(0.3, func(_nd: Node3D, _t: float, _dt: float) -> void: hits["new"] = int(hits["new"]) + 1)
	for i in 5:
		await process_frame
	var reused := is_instance_valid(a) and a == b
	var c4 := int(hits["old"]) == old_after_end and old_after_end > 0 and int(hits["new"]) > 0 \
			and (not reused or not b.has_meta("watch"))
	print("PF51C reset from_pool=%s tele=%s spike=%s crack_meta=%s old_tick_stopped=%s (generic_node_reused=%s)" % [
		from_pool, c1, c2, c3, c4, reused])
	ok = from_pool and c1 and c2 and c3 and c4
	await _wait_real(600_000)
	return ok
