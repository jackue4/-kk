extends SceneTree
## PF-14h（R-41，用户定方案 A）：关卡小地图静态底图烘焙工具。窗口跑（要真渲染），主控执行；_tasks/ 不进导出包。
##
## 用 scripts/vivid/level_minimap.gd 原来的实时拍摄逻辑（bake_mode 的 LevelMap：同一个 SubViewport / 正交相机 / 亮环境，
## 网页档下 PF-55h C 的环境对齐也照旧），为 LevelMap.BAKES 表里的每个关卡拍底图：
##   开 main.tscn → 等人在主城 → main._enter_level(<id>) → 等进场完、再等 SETTLE_S 秒（进场光柱散掉、楼建完）
##   → 以 (0, 0) 为中心拍 tiles × tiles 张 640 米见方的图（每张 256 像素）。每拍一张：
##       · 循环世界（涩谷）先把主角挪到这张的中心上空、停 PIN_S 秒（镜像格、远近切换跟着人走，和实拍时一样）；
##       · 主角、飞剑、怪、修士、Boss、特效先藏起来（LevelMap.hide_dynamic），拍完还原；
##   （涩谷 Boss 导演的自动开打在进场时就关掉（同 --no-boss），天色不会进 Boss 演出的暗紫；教学场的引导卡会暂停整棵树，自动收掉）
##   → 拼成一张；循环世界四边按周期折回补 pad 像素 → 存 res://content/<pack>/textures/minimap.png（RGB8 PNG）
##   → 回主城，下一个关卡。
## 预览缩略图：res://_shots/preview/pf14h_bake_<id>.jpg。
## 末行：PF14H BAKE RESULT pass=<bool> done=<id,…> failed=<id:原因,…>，每张一行 PF14H BAKE id=… file=… px=… span_m=… bytes=… ms=…
##
## 参数（都在 `--` 之后）：
##   --only=city,brawl,tutor_basic   只烘这几个（关卡 id，见 LevelMap.BAKES 的 id；默认全部）
##   --settle=<秒>                   进场后等多久再拍（默认 SETTLE_S）
## 例（建议网页档渲染器，和主发布平台一致）：
##   Godot_console.exe --path 游戏源码 --rendering-method gl_compatibility -s res://_tasks/minimap/bake_level_minimap.gd -- [--only=city]
## 烘完要跑一次 `--headless --path 游戏源码 --import` 生成 .import，运行时才认得到（ResourceLoader.exists）。
## 故意不写 class_name。

const LevelMap := preload("res://scripts/vivid/level_minimap.gd")
const MAIN_SCENE := "res://scenes/main.tscn"
const SETTLE_S := 6.0
const PIN_S := 1.2
const PIN_Y := 80.0

var _m: Node = null
var _pin := Vector3.INF          # 每帧把主角钉在这（INF = 不钉）
var _done: PackedStringArray = PackedStringArray()
var _failed: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		_finish("reason=headless（要窗口跑，底图靠真渲染）")
		return
	var args := OS.get_cmdline_user_args()
	var only := PackedStringArray()
	var settle := SETTLE_S
	for a: String in args:
		if a.begins_with("--only="):
			only = a.trim_prefix("--only=").split(",", false)
		elif a.begins_with("--settle="):
			settle = maxf(float(a.trim_prefix("--settle=")), 1.0)
	process_frame.connect(_on_frame)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	if change_scene_to_file(MAIN_SCENE) != OK:
		_finish("reason=scene")
		return
	if not await _wait_hub():
		_finish("reason=main_not_ready")
		return
	for key: String in LevelMap.BAKES.keys():
		var b: Dictionary = LevelMap.BAKES[key]
		var id := String(b["id"])
		if not only.is_empty() and not only.has(id):
			continue
		var why: String = await _bake_one(key, b, settle)
		if why.is_empty():
			_done.append(id)
		else:
			_failed.append("%s:%s" % [id, why])
		await _back_to_hub()
	_finish("")


## 每帧：钉住主角；教学场的引导卡会暂停整棵树，收掉
func _on_frame() -> void:
	if not is_instance_valid(_m):
		return
	var pl: Variant = _m.get("player")
	if _pin != Vector3.INF and pl is Node3D and is_instance_valid(pl):
		(pl as Node3D).global_position = _pin
		if "velocity" in pl:
			pl.set("velocity", Vector3.ZERO)
	_boss_auto_off()
	_unblock()


## Boss 不自动开打（同 --no-boss；导演在 _enter_level 里紧跟关卡挂上，进场期间就关掉，免得天色进演出）
var _boss_off_lv: Node = null
var _boss_off_n := 0


func _boss_auto_off() -> void:
	var lv: Variant = _m.get("level")
	if lv == null or not is_instance_valid(lv):
		_boss_off_lv = null
		_boss_off_n = 0
		return
	if lv == _boss_off_lv:
		return
	_boss_off_n += 1
	if _boss_off_n % 10 != 1:
		return
	for c: Node in (lv as Node).get_children():
		if ("boss_script" in c) and ("auto" in c):
			c.set("auto", false)
			_boss_off_lv = lv
	if _boss_off_n > 600:
		_boss_off_lv = lv


func _unblock() -> void:
	var lv: Variant = _m.get("level")
	if lv != null and is_instance_valid(lv):
		var ui: Variant = (lv as Node).get("ui")
		if ui is Node and is_instance_valid(ui) and (ui as Node).has_method("is_open") and bool((ui as Node).call("is_open")):
			(ui as Node).call("close_card", true)
	if paused:
		paused = false


func _wait_hub() -> bool:
	var deadline := Time.get_ticks_msec() + 300_000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		_m = current_scene
		if is_instance_valid(_m) and _m.get("level_ui") != null and _m.get("player") != null:
			break
	if not is_instance_valid(_m):
		return false
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if Time.get_ticks_msec() - t0 < 1500 or bool(_m.get("_switching")):
			continue
		if _m.get("level") == null:
			return true
		# 新号开机直接进了教学场：先回主城
		if Time.get_ticks_msec() - t0 > 8000:
			_m.call("_return_to_hall")
			t0 = Time.get_ticks_msec()
	return false


func _back_to_hub() -> void:
	_pin = Vector3.INF
	var deadline := Time.get_ticks_msec() + 60_000
	while Time.get_ticks_msec() < deadline and bool(_m.get("_switching")):
		await process_frame
	if _m.get("level") != null:
		_m.call("_return_to_hall")
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if _m.get("level") == null and not bool(_m.get("_switching")):
			break
	for i in 30:
		await process_frame


## 进图拍一张；返回空串 = 成功，否则是原因
func _bake_one(key: String, b: Dictionary, settle: float) -> String:
	var id := String(b["id"])
	var t_start := Time.get_ticks_msec()
	_m.call("_enter_level", id)
	var deadline := Time.get_ticks_msec() + 240_000
	var lv: Node = null
	while Time.get_ticks_msec() < deadline:
		await process_frame
		var v: Variant = _m.get("level")
		if v != null and is_instance_valid(v) and not bool(_m.get("_switching")):
			lv = v
			break
	if lv == null:
		return "enter_timeout"
	if lv.get_script() == null or (lv.get_script() as Script).resource_path != key:
		return "wrong_level(%s)" % (lv.get_script() as Script).resource_path if lv.get_script() != null else "wrong_level"
	await _wait_s(settle)
	var shooter: LevelMap = LevelMap.new()
	shooter.bake_mode = true
	shooter.host = lv
	shooter.player = _m.get("player") as Node3D
	shooter.name = "PF14hBake"
	lv.add_child(shooter)
	var tiles := int(b["tiles"])
	var pad := int(b["pad"])
	var per := float(b["period"])
	var n := tiles * LevelMap.RES
	var base := Image.create(n, n, false, Image.FORMAT_RGB8)
	for j in tiles:
		for i in tiles:
			var c := Vector3((float(i) - float(tiles - 1) * 0.5) * LevelMap.SPAN, 0.0, (float(j) - float(tiles - 1) * 0.5) * LevelMap.SPAN)
			if per > 0.0:
				_pin = Vector3(c.x, PIN_Y, c.z)
				await _wait_s(PIN_S)
			var saved: Array = shooter.hide_dynamic()
			await process_frame
			var img: Image = await shooter.shoot_image(c)
			shooter.restore_dynamic(saved)
			if img == null or img.get_width() != LevelMap.RES or img.get_height() != LevelMap.RES:
				shooter.queue_free()
				return "shot_failed(%d,%d)" % [i, j]
			base.blit_rect(img, Rect2i(0, 0, LevelMap.RES, LevelMap.RES), Vector2i(i * LevelMap.RES, j * LevelMap.RES))
	_pin = Vector3.INF
	shooter.queue_free()
	var out := base if pad <= 0 else _pad_wrap(base, pad)
	var px := LevelMap.bake_px(b)
	if out.get_width() != px:
		return "size_mismatch(%d!=%d)" % [out.get_width(), px]
	var content: Node = root.get_node_or_null("Content")
	var rel := String(b["rel"])
	var p := String(content.call("path", String(b["pack"]), rel)) if content != null else ""
	if p.is_empty():
		return "bad_path"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(p.get_base_dir()))
	if out.save_png(p) != OK:
		return "save_failed"
	var pv := out.duplicate() as Image
	if pv.get_width() > 800:
		pv.resize(800, 800, Image.INTERPOLATE_BILINEAR)
	pv.save_jpg("res://_shots/preview/pf14h_bake_%s.jpg" % id, 0.88)
	var bytes := FileAccess.get_file_as_bytes(p).size()
	print("PF14H BAKE id=%s file=%s px=%d span_m=%.0f bytes=%d ms=%d renderer=%s" % [id, p, px, LevelMap.bake_span(b), bytes,
			Time.get_ticks_msec() - t_start, RenderingServer.get_current_rendering_method()])
	return ""


## 循环世界：base 是正好一个周期的图，四边各补 pad 像素（按周期折回取对边）
func _pad_wrap(base: Image, pad: int) -> Image:
	var n := base.get_width()
	var m := n + 2 * pad
	var out := Image.create(m, m, false, Image.FORMAT_RGB8)
	for oy in [-1, 0, 1]:
		for ox in [-1, 0, 1]:
			var dx: int = pad + int(ox) * n
			var dy: int = pad + int(oy) * n
			var x0 := maxi(dx, 0)
			var y0 := maxi(dy, 0)
			var x1 := mini(dx + n, m)
			var y1 := mini(dy + n, m)
			if x1 <= x0 or y1 <= y0:
				continue
			out.blit_rect(base, Rect2i(x0 - dx, y0 - dy, x1 - x0, y1 - y0), Vector2i(x0, y0))
	return out


func _wait_s(s: float) -> void:
	var t_end := Time.get_ticks_msec() + int(s * 1000.0)
	while Time.get_ticks_msec() < t_end:
		await process_frame


func _finish(note: String) -> void:
	var ok := note.is_empty() and _failed.is_empty() and not _done.is_empty()
	print("PF14H BAKE RESULT pass=%s done=%s failed=%s %s" % [ok, ",".join(_done), ",".join(_failed), note])
	quit(0 if ok else 1)
