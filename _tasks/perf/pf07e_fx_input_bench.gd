extends SceneTree
## PF-07e 探针（R-19 剩余三项：碎块取槽、伤害飘字主题 / 重画、触控每帧取组）。窗口跑（GL Compatibility），
## 默认走新路径；加 `--pf07e-baseline` 走改前的旧路径。两档各跑一次，对比两次打印的读数。
##   1. 碎块取槽：destruct_fx 连续生成 2000 块（地面炸开 + 翻边石板，中途开一个吸引点），池会满、会顶掉；
##      统计 _slot 总耗时 / 次数，逐帧核对池账（live 与非空槽数一致；新路径另核空槽栈、落定队列），最后等全部回收。
##   2. 伤害飘字：预热把池子建满后，同一帧生成 200 个（五档轮换，带击杀印、同目标叠放），统计生成耗时；
##      之后 3 秒逐帧记标签重画次数（RichTextLabel.draw 信号）、在跑内部处理的标签数、帧时、process 耗时。
##   3. 触控（加 `--touch` 才跑）：载入主场景（main.gd 读到 --touch 建触控层），主角腾空并保持交战，放 4 个不还手的空战对手进 air_foes 组；
##      探针自己建一个触控层逐帧驱动 _refresh_views，统计每帧实际调 air_melee.vanish_cue / swat_cue（各遍历一次 air_foes 组）的次数和耗时。
## 旧路径做法：探针里写子类，只覆盖新代码里抽出来的小函数（_slot / _style / _fx_still / _vanish_cue / _swat_cue），函数体是改前原样，其余逻辑同一份。
## 截图：_shots/pf07e_<档>_*.png，缩略图 _shots/preview/pf07e_<档>_*.jpg。`--touch` 或 `--lite` 时碎块 / 飘字按手机档（Vfx.lite）。
## 末行 `PF07E RESULT pass=<bool> …`，失败退出码 1。pass 只看功能核对；新旧耗时由主控对比两次读数。

const Unl := preload("res://scripts/unlocks.gd")
const DmgPop := preload("res://scripts/dmg_pop.gd")
const TEST_SEED := 707_007
const FX_CHUNKS := 2000
const FX_PER_FRAME := 18
const POP_N := 200
const POP_WARM := 48
const POP_SEC := 3.0
const TOUCH_FRAMES := 300
const TOUCH_FOES := 4
const SHOT_DIR := "res://_shots"
const MAIN_SCENE := "res://scenes/main.tscn"


# ---------- 碎块：新 / 旧取槽（都只在取槽外面包一层计时） ----------

class NewFx extends "res://scripts/destruct_fx.gd":
	var slot_us := 0
	var slot_n := 0

	func _slot() -> int:
		var t0 := Time.get_ticks_usec()
		var i: int = super()
		slot_us += Time.get_ticks_usec() - t0
		slot_n += 1
		return i


class LegacyFx extends "res://scripts/destruct_fx.gd":
	var slot_us := 0
	var slot_n := 0

	func _slot() -> int:
		var t0 := Time.get_ticks_usec()
		var i := _scan()
		slot_us += Time.get_ticks_usec() - t0
		slot_n += 1
		return i

	# 改前的 _slot 原样：从 _next 起扫整个池，先找空的，再找落定的，全在飞就顶掉轮到的
	func _scan() -> int:
		for k in _cap:
			var i := (_next + k) % _cap
			if _st[i] == 0:
				_next = (i + 1) % _cap
				return i
		for k in _cap:
			var i2 := (_next + k) % _cap
			if _st[i2] >= 2:
				_next = (i2 + 1) % _cap
				return i2
		var i3 := _next
		_next = (_next + 1) % _cap
		return i3


# ---------- 飘字：旧路径 ----------

class LegacyPop extends "res://scripts/dmg_pop.gd":
	# 改前：每生成一个字都设 8 项主题覆盖
	func _style(r: RichTextLabel, fs: int, ol_w: int, so: int, fill: Color, ol: Color) -> void:
		r.add_theme_font_size_override("normal_font_size", fs)
		r.add_theme_constant_override("outline_size", ol_w)
		r.add_theme_color_override("font_outline_color", ol)
		r.add_theme_color_override("default_color", fill)
		r.add_theme_color_override("font_shadow_color", Color(INK, 0.92))
		r.add_theme_constant_override("shadow_offset_x", so)
		r.add_theme_constant_override("shadow_offset_y", so + 1)
		r.add_theme_constant_override("shadow_outline_size", ol_w)

	# 改前：动效停住以后标签照样每帧重画
	func _fx_still(_fx: PopFx) -> bool:
		return false


# ---------- 触控：新 / 旧提示判断（计次数 = 实际调 air_melee 的次数） ----------

class ProbeTouch extends "res://scripts/touch_controls.gd":
	var q_n := 0
	var q_us := 0

	func _vanish_cue() -> bool:
		var miss := _vanish_f != Engine.get_process_frames()
		var t0 := Time.get_ticks_usec()
		var v: bool = super()
		q_us += Time.get_ticks_usec() - t0
		if miss:
			q_n += 1
		return v

	func _swat_cue() -> bool:
		var miss := _swat_f != Engine.get_process_frames()
		var t0 := Time.get_ticks_usec()
		var v: bool = super()
		q_us += Time.get_ticks_usec() - t0
		if miss:
			q_n += 1
		return v


class LegacyTouch extends ProbeTouch:
	# 改前：每颗键都直接问 air_melee（各自 get_nodes_in_group 一次）
	func _vanish_cue() -> bool:
		var t0 := Time.get_ticks_usec()
		var v := player.air.vanish_cue()
		q_us += Time.get_ticks_usec() - t0
		q_n += 1
		return v

	func _swat_cue() -> bool:
		var t0 := Time.get_ticks_usec()
		var v := player.air.swat_cue()
		q_us += Time.get_ticks_usec() - t0
		q_n += 1
		return v


var _legacy := false
var _touch := false
var _tag := "new"
var _scene: Node3D
var _cam: Camera3D
var _draws := 0
var _notes: Array[String] = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_legacy = args.has("--pf07e-baseline")
	_touch = args.has("--touch")
	Vfx.lite = _touch or args.has("--lite")
	_tag = ("base" if _legacy else "new") + ("_lite" if Vfx.lite else "_desk")
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR + "/preview"))
	print("PF07E START mode=%s lite=%s renderer=%s window=%s" % ["baseline" if _legacy else "new", Vfx.lite,
			RenderingServer.get_current_rendering_method(), root.size])
	_build_scene()
	await process_frame
	var fx: Dictionary = await _bench_fx()
	var pop: Dictionary = await _bench_pop()
	var tc := {"ok": true, "ran": false}
	if _touch:
		tc = await _bench_touch()
	var ok := bool(fx["ok"]) and bool(pop["ok"]) and bool(tc["ok"])
	for s: String in _notes:
		print("PF07E NOTE " + s)
	var line := "PF07E RESULT pass=%s mode=%s lite=%s fx_slot_us=%d fx_slot_n=%d fx_us_per_slot=%.3f fx_frame_p50_ms=%.2f fx_frame_max_ms=%.2f" % [
			ok, "baseline" if _legacy else "new", Vfx.lite, int(fx["slot_us"]), int(fx["slot_n"]), float(fx["us_per_slot"]),
			float(fx["frame_p50"]), float(fx["frame_max"])]
	line += " pop_spawn_us=%d pop_draws=%d pop_frame_p50_ms=%.2f pop_frame_p95_ms=%.2f pop_proc_p50_ms=%.3f" % [int(pop["spawn_us"]),
			int(pop["draws"]), float(pop["frame_p50"]), float(pop["frame_p95"]), float(pop["proc_p50"])]
	if bool(tc["ran"]):
		line += " touch_q_per_frame=%.2f touch_q_max=%d touch_q_us_per_frame=%.1f touch_refresh_p50_us=%.0f touch_refresh_p95_us=%.0f touch_duel_frames=%d" % [
				float(tc["q_avg"]), int(tc["q_max"]), float(tc["q_us_avg"]), float(tc["refresh_p50"]), float(tc["refresh_p95"]), int(tc["duel"])]
	print(line)
	quit(0 if ok else 1)


func _build_scene() -> void:
	_scene = Node3D.new()
	_scene.name = "PF07E"
	root.add_child(_scene)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.72, 0.88)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.64, 0.7)
	we.environment = env
	_scene.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55.0, 30.0, 0.0)
	_scene.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80.0, 80.0)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.42, 0.46, 0.4)
	ground.material_override = gm
	_scene.add_child(ground)
	_cam = Camera3D.new()
	_scene.add_child(_cam)
	_cam.position = Vector3(0.0, 9.0, 20.0)
	_cam.look_at(Vector3(0.0, 1.0, 0.0))
	_cam.current = true


# ---------- 1 碎块取槽 ----------

func _bench_fx() -> Dictionary:
	seed(TEST_SEED)
	var fx: MultiMeshInstance3D = LegacyFx.new() if _legacy else NewFx.new()
	_scene.add_child(fx)
	await process_frame
	var cap := int(fx.call("cap"))
	var cols := [Color(0.62, 0.5, 0.38), Color(0.45, 0.6, 0.35), Color(0.72, 0.72, 0.74)]
	var frame_ms := PackedFloat64Array()
	var books := true
	var live_max := 0
	var f := 0
	var shot := false
	var well := false
	var last := Time.get_ticks_usec()
	while int(fx.get("spawned")) < FX_CHUNKS:
		var p := Vector3(randf_range(-7.0, 7.0), 0.0, randf_range(-5.0, 5.0))
		fx.call("burst", p, Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)), cols, FX_PER_FRAME, 10.0, 0.7, 1.2)
		if f % 3 == 0:
			fx.call("rim", p + Vector3(2.5, 0.0, 0.0), 2.6, cols, 1.0)
		if not well and int(fx.get("spawned")) >= FX_CHUNKS * 6 / 10:
			well = true
			fx.call("well", Vector3(0.0, 1.5, 0.0), 6.0, 40.0, 1.2)      # 顺带走一遍吸引点（吸起落定的、吞掉）的状态切换
		f += 1
		books = _fx_books(fx, cap) and books
		live_max = maxi(live_max, int(fx.get("live")))
		if not shot and int(fx.get("spawned")) >= FX_CHUNKS / 2:
			shot = true
			await _shot("fx")
		await process_frame
		var now := Time.get_ticks_usec()
		frame_ms.append(float(now - last) / 1000.0)
		last = now
	var spawned := int(fx.get("spawned"))
	var slot_n := int(fx.get("slot_n"))
	var slot_us := int(fx.get("slot_us"))
	# 等全部落定 → 缩没 → 回收（落定 1.3 s + 缩没 0.5 s，留足余量）
	var t_end := Time.get_ticks_msec() + 8000
	while int(fx.get("live")) > 0 and Time.get_ticks_msec() < t_end:
		await process_frame
		books = _fx_books(fx, cap) and books
	var drained := int(fx.get("live")) == 0
	books = _fx_books(fx, cap) and books
	var sorted := frame_ms.duplicate()
	sorted.sort()
	var res := {
		"slot_us": slot_us, "slot_n": slot_n, "us_per_slot": float(slot_us) / maxf(float(slot_n), 1.0),
		"frame_p50": _q(sorted, 0.5), "frame_max": sorted[sorted.size() - 1] if not sorted.is_empty() else 0.0,
	}
	var ok := books and drained and spawned >= FX_CHUNKS and slot_n == spawned and live_max <= cap
	print("PF07E FX cap=%d frames=%d spawned=%d slot_n=%d slot_us=%d us_per_slot=%.3f live_max=%d eaten=%d drained=%s books=%s frame_p50=%.2f frame_max=%.2f ok=%s" % [
			cap, frame_ms.size(), spawned, slot_n, slot_us, float(res["us_per_slot"]), live_max, int(fx.get("eaten")), drained, books,
			float(res["frame_p50"]), float(res["frame_max"]), ok])
	if not ok:
		_notes.append("碎块核对失败：books=%s drained=%s spawned=%d slot_n=%d live_max=%d cap=%d" % [books, drained, spawned, slot_n, live_max, cap])
	fx.queue_free()
	res["ok"] = ok
	return res


## 池账：live = 非空槽数 ≤ 池大小；新路径另核空槽栈恰好是全部空槽（不重不漏）、每个状态 ≥ 2 的槽在落定队列里恰有一条有效条目
func _fx_books(fx: Node, cap: int) -> bool:
	var st: PackedByteArray = fx.get("_st")
	var used := 0
	var rest := 0
	for i in st.size():
		if st[i] != 0:
			used += 1
		if st[i] >= 2:
			rest += 1
	var ok := used == int(fx.get("live")) and used <= cap
	if _legacy:
		return ok
	var free: PackedInt32Array = fx.get("_free")
	var fn := int(fx.get("_free_n"))
	var seen := {}
	for k in fn:
		var j := free[k]
		if st[j] != 0 or seen.has(j):
			ok = false
		seen[j] = true
	ok = ok and fn == cap - used
	var rq: PackedInt32Array = fx.get("_rq")
	var rg: PackedInt32Array = fx.get("_rg")
	var gen: PackedInt32Array = fx.get("_gen")
	var rh := int(fx.get("_rh"))
	var valid := {}
	for k in range(rh, rq.size()):
		var j2 := rq[k]
		if rg[k] == gen[j2] and st[j2] >= 2:
			if valid.has(j2):
				ok = false
			valid[j2] = true
	return ok and valid.size() == rest


# ---------- 2 伤害飘字 ----------

func _pop_tier(k: int) -> int:
	return [0, 1, 0, 2, -1, 0, 3, 1][k % 8]


func _pop_text(k: int) -> String:
	var texts := ["1165", "238", "2.35万", "97", "12.8万", "4410", "1.02亿", "58"]
	return texts[k % texts.size()]


func _pop_pos(k: int) -> Vector3:
	return Vector3(-6.0 + float(k % 7) * 2.0 + randf_range(-0.4, 0.4), 1.0 + float(k % 4) * 1.1, -2.0 + float(k % 5) * 1.2)


func _pop_opt(k: int) -> Dictionary:
	return {"key": k % 9 + 1, "kill": k % 11 == 0}


func _on_rtl_draw() -> void:
	_draws += 1


func _hook_draws(pop: Node) -> void:
	for arr: Array in [pop.get("_pool") as Array, pop.get("_live") as Array]:
		for n: Dictionary in arr:
			var r: RichTextLabel = n["rtl"]
			if not r.draw.is_connected(_on_rtl_draw):
				r.draw.connect(_on_rtl_draw)


func _bench_pop() -> Dictionary:
	seed(TEST_SEED)
	var pop: CanvasLayer = LegacyPop.new() if _legacy else DmgPop.new()
	pop.layer = 3
	root.add_child(pop)
	await process_frame
	# 预热：池子建满、各档字形画一遍、样式表建好，不算进生成耗时
	for k in POP_WARM:
		pop.call("_add", _pop_pos(k), _pop_text(k), _pop_tier(k), _pop_opt(k))
	await _wait_sec(2.2)
	_hook_draws(pop)
	seed(TEST_SEED + 1)
	var t0 := Time.get_ticks_usec()
	for k in POP_N:
		pop.call("_add", _pop_pos(k), _pop_text(k), _pop_tier(k), _pop_opt(k))
	var spawn_us := Time.get_ticks_usec() - t0
	_hook_draws(pop)
	var live0 := (pop.get("_live") as Array).size()
	var frame_ms := PackedFloat64Array()
	var proc_ms := PackedFloat64Array()
	var draws_total := 0
	var procs_total := 0
	var paused_total := 0
	var consistent := true
	var themed := true
	var shots := {"pop_in": 0.3, "pop_hold": 0.62, "pop_out": 0.95}
	var start := Time.get_ticks_usec()
	var last := start
	while Time.get_ticks_usec() - start < int(POP_SEC * 1e6):
		var d0 := _draws
		await process_frame
		var now := Time.get_ticks_usec()
		frame_ms.append(float(now - last) / 1000.0)
		last = now
		proc_ms.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		draws_total += _draws - d0
		for n: Dictionary in pop.get("_live") as Array:
			var r: RichTextLabel = n["rtl"]
			var pfx: Object = n["fx"]
			if r.is_processing_internal():
				procs_total += 1
			elif r.is_visible_in_tree():
				paused_total += 1
				# 停掉重画的只能是「已经画出终态、还没开始收尾」的
				if float(pfx.get("out")) >= 0.0 or float(pfx.get("el")) < float(pfx.get("still_at")):
					consistent = false
			if _legacy:
				themed = themed and r.has_theme_color_override("default_color")
			else:
				themed = themed and r.theme != null and not r.has_theme_color_override("default_color") and not r.has_theme_font_size_override("normal_font_size")
		var el := float(now - start) / 1e6
		for key: String in shots.keys():
			if float(shots[key]) >= 0.0 and el >= float(shots[key]):
				shots[key] = -1.0
				await _shot(key)
	var themes: int = DmgPop._themes.size() if not _legacy else 0
	var fs := frame_ms.duplicate()
	fs.sort()
	var ps := proc_ms.duplicate()
	ps.sort()
	var ok := consistent and themed and live0 > 0 and themes <= 64
	if not _legacy:
		# 新路径至少要有静止段真的停了重画，否则这一项等于没改
		ok = ok and paused_total > 0
	var res := {"spawn_us": spawn_us, "draws": draws_total, "frame_p50": _q(fs, 0.5), "frame_p95": _q(fs, 0.95), "proc_p50": _q(ps, 0.5), "ok": ok}
	print("PF07E POP n=%d live_after=%d spawn_us=%d frames=%d draws=%d proc_label_frames=%d paused_label_frames=%d frame_p50=%.2f frame_p95=%.2f frame_max=%.2f proc_p50=%.3f proc_p95=%.3f themes=%d consistent=%s themed=%s ok=%s" % [
			POP_N, live0, spawn_us, frame_ms.size(), draws_total, procs_total, paused_total, _q(fs, 0.5), _q(fs, 0.95), fs[fs.size() - 1] if not fs.is_empty() else 0.0,
			_q(ps, 0.5), _q(ps, 0.95), themes, consistent, themed, ok])
	if not ok:
		_notes.append("飘字核对失败：consistent=%s themed=%s live_after=%d paused_label_frames=%d themes=%d" % [consistent, themed, live0, paused_total, themes])
	pop.queue_free()
	return res


# ---------- 3 触控每帧取组 ----------

func _bench_touch() -> Dictionary:
	var res := {"ok": false, "ran": true, "q_avg": 0.0, "q_max": 0, "q_us_avg": 0.0, "refresh_p50": 0.0, "refresh_p95": 0.0, "duel": 0}
	_scene.queue_free()
	await process_frame
	if change_scene_to_file(MAIN_SCENE) != OK:
		_notes.append("触控：载入主场景失败")
		return res
	var main: Node = null
	var t_end := Time.get_ticks_msec() + 60000
	while Time.get_ticks_msec() < t_end:
		await process_frame
		main = current_scene
		if main != null and main.get("player") != null and main.get("touch") != null and (main.get("player") as Node).is_inside_tree():
			break
	if main == null or main.get("player") == null or main.get("touch") == null:
		_notes.append("触控：60 秒内没等到主场景的主角 / 触控层（是否带了 --touch？）")
		return res
	await _wait_sec(3.0)
	var player: Node = main.get("player")
	Unl.force(9999)
	player.call("set_realm", 2, false)
	await _wait_sec(0.4)
	if int(player.get("st")) != Player.St.AIR:
		if not bool(player.call("take_air")):
			player.call("enter_air_combat")
	await _wait_sec(0.6)
	# 不还手的空战对手：真 AirFoe（走 main._air_foe），放远一点，只为让 air_foes 组里有人可遍历
	var pp: Vector3 = (player as Node3D).global_position
	for k in TOUCH_FOES:
		var a := TAU * float(k) / float(TOUCH_FOES)
		main.call("_air_foe", pp + Vector3(cos(a) * 34.0, 6.0, sin(a) * 34.0), "探针对手%d" % k, false, 1, 999999.0)
	await _wait_sec(0.3)
	var group_n := get_nodes_in_group("air_foes").size()
	# 换成探针的触控层：主场景那份停掉，免得两份一起问
	var old_tc: CanvasLayer = main.get("touch")
	old_tc.set_process(false)
	old_tc.set_process_input(false)
	old_tc.visible = false
	var tc: ProbeTouch = LegacyTouch.new() if _legacy else ProbeTouch.new()
	tc.set("player", player)
	tc.set("cam", main.get("cam"))
	tc.set("font", main.get("font"))
	main.add_child(tc)
	await process_frame
	tc.set_process(false)
	tc.set_process_input(false)
	var air: Object = player.get("air")
	var refresh_us := PackedFloat64Array()
	var q_total := 0
	var q_max := 0
	var q_us_total := 0
	var duel := 0
	var shot := false
	for fr in TOUCH_FRAMES:
		await process_frame
		air.set("_engage", 5.0)
		if float(player.get("mp")) < 50.0:
			player.set("mp", 50.0)
		if int(player.get("st")) != Player.St.AIR and fr % 30 == 0:
			player.call("take_air")
		if int(player.get("st")) == Player.St.AIR and bool(air.call("engaged")):
			duel += 1
		var q0 := tc.q_n
		var u0 := tc.q_us
		var t0 := Time.get_ticks_usec()
		tc.call("_refresh_views")
		refresh_us.append(float(Time.get_ticks_usec() - t0))
		var dq := tc.q_n - q0
		q_total += dq
		q_max = maxi(q_max, dq)
		q_us_total += tc.q_us - u0
		if not shot and fr == TOUCH_FRAMES / 2:
			shot = true
			await _shot("touch")
	var rs := refresh_us.duplicate()
	rs.sort()
	var vis := 0
	for v: Control in tc.get("_views") as Array:
		vis += 1 if v.visible else 0
	res["q_avg"] = float(q_total) / float(TOUCH_FRAMES)
	res["q_max"] = q_max
	res["q_us_avg"] = float(q_us_total) / float(TOUCH_FRAMES)
	res["refresh_p50"] = _q(rs, 0.5)
	res["refresh_p95"] = _q(rs, 0.95)
	res["duel"] = duel
	var ok := duel >= TOUCH_FRAMES / 2 and (_legacy or q_max <= 2)
	res["ok"] = ok
	print("PF07E TOUCH frames=%d duel_frames=%d air_foes=%d visible_buttons=%d q_total=%d q_per_frame=%.2f q_max=%d q_us_per_frame=%.1f refresh_p50_us=%.0f refresh_p95_us=%.0f refresh_max_us=%.0f ok=%s" % [
			TOUCH_FRAMES, duel, group_n, vis, q_total, float(res["q_avg"]), q_max, float(res["q_us_avg"]), float(res["refresh_p50"]), float(res["refresh_p95"]),
			rs[rs.size() - 1] if not rs.is_empty() else 0.0, ok])
	if not ok:
		_notes.append("触控核对失败：交战帧 %d / %d，每帧最多取组 %d 次" % [duel, TOUCH_FRAMES, q_max])
	return res


# ---------- 工具 ----------

func _wait_sec(s: float) -> void:
	var end := Time.get_ticks_msec() + int(s * 1000.0)
	while Time.get_ticks_msec() < end:
		await process_frame


func _q(sorted: PackedFloat64Array, frac: float) -> float:
	if sorted.is_empty():
		return 0.0
	return sorted[clampi(ceili(float(sorted.size()) * frac) - 1, 0, sorted.size() - 1)]


func _shot(key: String) -> void:
	await RenderingServer.frame_post_draw
	var tex := root.get_texture()
	var img: Image = tex.get_image() if tex != null else null
	var base := "pf07e_%s_%s" % [_tag, key]
	if img == null or img.is_empty():
		_notes.append("截图 %s 没拿到画面（无窗口跑？）" % base)
		return
	var ok := img.save_png("%s/%s.png" % [SHOT_DIR, base]) == OK
	var w := 640
	img.resize(w, maxi(int(float(img.get_height()) * float(w) / float(img.get_width())), 1), Image.INTERPOLATE_BILINEAR)
	ok = img.save_jpg("%s/preview/%s.jpg" % [SHOT_DIR, base], 0.85) == OK and ok
	print("PF07E SHOT %s saved=%s" % [base, ok])
