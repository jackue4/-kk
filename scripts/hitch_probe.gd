extends Node
## 「场景里的东西头一回进画面才现编着色器」的卡顿探针：`-- --hitch-probe --touch`。
## 网页版用探针页传同样的参数，配 _tasks/web_probe/web_probe.py 收控制台（它把每次 linkProgram 打成 `[gl] link` 行），
## 再用 _tasks/web_probe/hitch_report.py 按下面的段标记数「每一段里现编了几个着色器、最长帧多少」。
## 和别的自检不一样：这里走的是正式游玩的开机流程（不放旧的木人桩 / 刀客 / 空战对手，照常做载入预热），
## 然后在大厅、大世界里各做一遍：静置 → 原地环视两遍 → 朝四个方向各迸一次碎块和尘土（两遍）。
## 第一遍带着「头一次」的开销，第二遍是对照。每段打印 `[hp] <<< 段名` / `[hp] >>> 段名：…`。
## `--hp-hall` 只测大厅；`--no-scene-warm` 是修之前的对照：载入预热不做「把四周画一遍」（warmup.gd 的 _sweep），
## 剑冢 Boss 身上的点光照旧亮着（boss_demon.gd，以前手机档没关）。
## `--hp-fly` 在大世界加两趟空中点攻，用同一路线对照首次绘制拖尾的开销。
## （PF-102 的 --hp-takeoff / --hp-takeoff-low 起飞探针依赖老主城的全景天空材质，2026-12-12 随老主城删了）
## 探针参数不在 raid_profile.gd 的 PLAY_ARGS 里：用的是自检存档、炼气起步、大世界出生在正中（每次看到的东西一样，才好前后对比）。
## 故意不写 class_name。

const Warm := preload("res://scripts/warmup.gd")
const Debris := preload("res://scripts/voxel_debris.gd")
const ROCK: Array = [Color(0.42, 0.43, 0.47), Color(0.32, 0.33, 0.37), Color(0.55, 0.55, 0.58)]

var m: Node                      # main.gd
var _on := false
var _last := 0
var _ms := PackedFloat32Array()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	m = get_parent()
	if OS.get_cmdline_user_args().has("--no-scene-warm"):
		# 修之前的对照：载入预热不环视；剑冢 Boss 身上那盏点光照旧亮着（以前手机档没跟着关）
		Warm.scene_sweep = false
		if m.arena != null and m.arena.boss != null and m.arena.boss._light != null:
			m.arena.boss._light.visible = true
	_run()


func _process(_dt: float) -> void:
	var now := Time.get_ticks_usec()
	if _on and _last > 0:
		_ms.append(float(now - _last) / 1000.0)
	_last = now


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


func _begin(tag: String, sample_in_process: bool = true) -> void:
	print("[hp] <<< %s" % tag)
	_ms = PackedFloat32Array()
	_last = Time.get_ticks_usec()      # 从这里起算：段里做的事是在「下一次 _process 之前的那一帧」画出来的，卡顿正好落在这一帧
	_on = sample_in_process          # 起飞探针在 process_frame 边界自行采样，让事件和完成的帧对齐。


func _end(tag: String) -> void:
	_on = false
	var a := Array(_ms)
	a.sort()
	var n := a.size()
	if n == 0:
		print("[hp] >>> %s：没有帧" % tag)
		return
	var med: float = a[n / 2]
	var long_n := 0
	var extra := 0.0
	for v: float in a:
		if v > 50.0:
			long_n += 1
			extra += v - med
	print("[hp] >>> %s：%d 帧 中位 %.1f ms 最长 %d ms ｜ 超过 50 ms 的 %d 帧，合计多花 %d ms" % [tag, n, med, int(a[n - 1]), long_n, int(extra)])


func _ground(x: float, z: float) -> float:
	return float(m.level.ground(x, z)) if m.level != null else 0.0


## 原地环视一圈（带一点俯仰）：和 main.gd 的 _spark_perf 开头那一段同样的转法
func _look(tag: String) -> void:
	var c: CameraRig = m.cam
	var lock := c.lock_turn
	c.lock_turn = false
	_begin(tag)
	for i in 48:
		c.yaw += TAU / 48.0
		c.pitch = CameraRig.PITCH_DEFAULT + 0.5 * sin(float(i) / 48.0 * TAU)
		await _wait(0.06)
	c.pitch = CameraRig.PITCH_DEFAULT
	await _wait(0.3)
	_end(tag)
	c.lock_turn = lock


## 朝四个方向各迸一次受击碎块 + 方块尘土，落在脚下的地面上
func _debris(where: String, pass_i: int) -> void:
	var c: CameraRig = m.cam
	var lock := c.lock_turn
	c.lock_turn = false
	for k in 4:
		var yaw := float(k) * PI * 0.5
		var turn := "%s 镜头转到 %d 度 · 第 %d 遍" % [where, k * 90, pass_i]
		_begin(turn)
		c.snap(yaw, CameraRig.PITCH_DEFAULT, 6.5)
		await _wait(0.6)
		_end(turn)
		var tag := "%s 碎块落地 朝向 %d 度 · 第 %d 遍" % [where, k * 90, pass_i]
		_begin(tag)
		var fwd := Basis(Vector3.UP, yaw) * Vector3.FORWARD
		var q: Vector3 = m.player.global_position + fwd * 3.0
		var gy := _ground(q.x, q.z)
		var d: Node3D = Debris.new()
		d.floor_y = gy
		Vfx.root.add_child(d)
		d.burst(Vector3(q.x, gy + 1.2, q.z), fwd, ROCK, 10, 5.0, 1.5)
		var dust: Node3D = Debris.new()
		dust.floor_y = gy
		Vfx.root.add_child(dust)
		dust.dust(Vector3(q.x, gy, q.z), 10, 4.0, 1.5)
		await _wait(1.4)
		_end(tag)
	c.lock_turn = lock


func _scene(where: String) -> void:
	_begin("%s 静置 2 秒" % where)
	await _wait(2.0)
	_end("%s 静置 2 秒" % where)
	await _look("%s 环视 · 第 1 遍" % where)
	await _look("%s 环视 · 第 2 遍" % where)
	await _debris(where, 1)
	await _debris(where, 2)


func _fly_trail_in_view(player: Player) -> bool:
	# 飞扑运镜比光带出网格早，先确认主角这一次的拖尾已经可以被当前相机绘制。
	if not player.has_meta(&"fly_trail"):
		return false
	var ref := player.get_meta(&"fly_trail") as WeakRef
	var trail := ref.get_ref() as MeshInstance3D if ref != null else null
	if not is_instance_valid(trail) or not trail.is_visible_in_tree():
		return false
	if trail.mesh == null or trail.mesh.get_surface_count() == 0:
		return false
	var camera := get_viewport().get_camera_3d()
	return is_instance_valid(camera) and (camera.cull_mask & trail.layers) != 0 \
			and camera.is_position_in_frustum(trail.to_global(trail.get_aabb().get_center()))


func _fly_pass(player: Player, tag: String) -> void:
	var tree := get_tree()
	var last_draw := Engine.get_frames_drawn()
	var first_draw := -1
	var deadline := Time.get_ticks_msec() + 15000
	_begin(tag)
	# 和 fight_feat_selftest.gd 一样只调点攻入口，拖尾由实际突进创建，所以首编会落在段内。
	player.air.press_attack()
	while true:
		await tree.process_frame
		if not is_instance_valid(player):
			break
		var drawn := Engine.get_frames_drawn()
		if drawn > last_draw:
			last_draw = drawn
			if first_draw < 0 and _fly_trail_in_view(player):
				first_draw = drawn
				deadline = Time.get_ticks_msec() + 15000
			if first_draw >= 0 and drawn - first_draw >= 30:
				# 这一轮 _process 才会记下刚画完那帧的耗时，等它采完再收段。
				await _wait(0.0)
				break
		if Time.get_ticks_msec() >= deadline:
			break
	_end(tag)
	if first_draw < 0:
		print("[hp] %s 未采到可见拖尾的绘制帧" % tag)
	elif last_draw - first_draw < 30:
		print("[hp] %s 拖尾出现后只采到 %d 个绘制帧" % [tag, last_draw - first_draw])
	else:
		print("[hp] %s 拖尾出现后采到 %d 个绘制帧" % [tag, last_draw - first_draw])


func _fly() -> void:
	print("[hp] fly_trail 预热=%s" % Warm.SWEEP.has("res://shaders/fly_trail.gdshader"))
	var player: Player = m.player
	var c: CameraRig = m.cam
	# 结丹才有空战，炼虚点攻会直接缩地；取拳档避免测试存档里的法诀接管点攻。
	player.set_realm(2, false)
	player.init_weapon("fist")
	if not player.enter_air_combat():
		print("[hp] 飞扑未执行：主角未能进入空战")
		return
	var level: Node3D = m.level
	var at: Vector3 = level.spawn_point()
	at.z -= 28.0
	at.y = maxf(at.y, _ground(at.x, at.z)) + 30.0
	# 正式探针没有老演示的木人，只在飞扑路线建一个，摆放和首次绘制都留在段外。
	var dummy: Node3D = (load("res://scripts/air_foe.gd") as GDScript).new()
	dummy.player = player
	dummy.display_name = "陪练木人"
	dummy.ai_enabled = false
	dummy.style = 1
	dummy.hp_max = 99999.0
	dummy.position = level.to_local(at)
	level.add_child(dummy)
	var lock_turn := c.lock_turn
	c.lock_turn = true
	await _wait(0.8)
	for tag: String in ["大世界 首次飞扑", "大世界 第二次飞扑"]:
		if not is_instance_valid(player) or not is_instance_valid(dummy) or not is_instance_valid(c):
			break
		dummy.demo_reset(at)
		m._spark_setup(dummy, 28.0, 8.0)
		await _wait(0.5)
		if not is_instance_valid(player) or not is_instance_valid(dummy) or not is_instance_valid(c):
			break
		if not player.is_air_combat() or player.air.state != Player.AirMelee.A.IDLE or player.has_meta(&"fly_trail"):
			print("[hp] %s 未执行：空战未就绪或旧拖尾尚未回收" % tag)
			break
		c.lock = dummy
		await _fly_pass(player, tag)
		# 高帧率下 30 帧可能早于收招，等主角待机且拖尾回收，避免热对照接上前一招。
		var settled: bool = await m._wait_until(func() -> bool:
			return not is_instance_valid(player) or (player.air.state == Player.AirMelee.A.IDLE and not player.has_meta(&"fly_trail")),
			2.0)
		if not settled:
			print("[hp] %s 收招或拖尾回收超时" % tag)
			break
	if is_instance_valid(player):
		if is_instance_valid(dummy) and player.air.target == dummy:
			player.air.target = null
	if is_instance_valid(c):
		c.lock_turn = lock_turn
		if is_instance_valid(dummy) and c.lock == dummy:
			c.lock = null
			c.duel = false
	if is_instance_valid(dummy):
		dummy.queue_free()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var t_boot := Time.get_ticks_msec()
	_begin("开机（大厅载入 + 预热）")
	# 等开机预热做完、黑幕退掉（没开预热的话等 3 秒就算）
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 180000:
		await get_tree().process_frame
		if Warm.done and m.level_ui._fade.color.a <= 0.01:
			break
		if not bool(m._warm) and Time.get_ticks_msec() - t0 > 3000:
			break
	_end("开机（大厅载入 + 预热）")
	print("[hp] 渲染器 %s  手机画质档=%s  3D 缩放 %.2f  窗口 %s  预热=%s  环视预热=%s  相机归位=%s" % [RenderingServer.get_current_rendering_method(), m._mobile,
			get_viewport().scaling_3d_scale, get_window().size, m._warm, Warm.scene_sweep, get_viewport().get_camera_3d() == m.cam.cam])
	print("[hp] 大厅开机到能玩 %d ms，其中预热 %d ms（分项见上面的 [warm] 行）" % [Time.get_ticks_msec() - t_boot, Warm.last_ms])
	await _scene("大厅")
	if not args.has("--hp-hall"):
		var t1 := Time.get_ticks_msec()
		_begin("进大世界（载入 + 预热）")
		m.level_ui.mode = "solo"
		await m._enter_level("city")      # 2026-12-10 木兰草原下线，换涩谷
		_end("进大世界（载入 + 预热）")
		print("[hp] 进大世界到能玩 %d ms，其中预热 %d ms（分项见上面的 [warm] 行）" % [Time.get_ticks_msec() - t1, Warm.last_ms])
		if m.level != null:
			m._raid_immortal()
			await _scene("大世界")
			# 原有分段先完整跑完，保持未选择飞扑时的路线和日志可与旧版对比。
			if args.has("--hp-fly"):
				await _fly()
	print("[hp] DONE")
	if not OS.has_feature("web"):
		get_tree().quit()
