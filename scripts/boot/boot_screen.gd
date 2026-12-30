extends ColorRect
## 涩谷大屏（UI-BOOT-02）：Windows 开机演出 + 载入循环，盖着主场景载入，载完扎进大屏、接到游戏里。
## 画面全在 shaders/boot_signal.gdshader（和网页开机页 web/boot_shell.html 出自同一份 _tasks/boot_intro/signal.glsl），
## 这里只管时钟、文字、进度和换场。网页、无显示、带调试参数启动时不放，直接进主场景。
const Cover := preload("res://scripts/boot_cover.gd")
const MAIN := "res://scenes/main.tscn"
const SHADER := "res://shaders/boot_signal.gdshader"
const ART := "res://assets/ui/boot/%s.webp"
const FONT := "res://assets/fonts/RoundUI-Bold.subset.otf"
const PLAY_ARGS := ["--sliced", "--xiuxian-desktop", "--touch", "--web-fonts", "--warm", "--web-tier", "--keep-profile", "--boot-marks"]
const NOTICE := ["抵制不良游戏，拒绝盗版游戏。", "注意自我保护，谨防受骗上当。", "适度游戏益脑，沉迷游戏伤身。", "合理安排时间，享受健康生活。"]
const RIGHTS := "Copyright © miniwan Technology Co., Ltd. (miniwan科技有限公司)"
# 时刻和 signal.glsl 开头 //@ 那行一致，build.py 会核对
const AIR := 8.0            # 镜头开始拉远，之后是循环段
const HOME := 11.0          # 拉到头
const LOOP := 32.0
const LEAVE := 2.0
const HOLD := 7.92          # 台标停稳的那一刻：换场要卡一下，放在静止画面上最不显眼
const BAR := 9.1            # 进度条亮出来
const ASPECT := 2.41282     # 底图宽高比
const SKIP_FROM := 3.0      # 健康忠告至少让人看够这么久才能跳
const NOTICE_AT := 0.86
const NOTICE_LEN := 3.35
const NOTICE_KEYS := [[0.0, 0.0], [0.02, 0.85], [0.04, 0.25], [0.07, 1.0], [0.94, 1.0], [0.96, 0.35], [0.975, 0.8], [1.0, 0.0]]
# 大屏平面 → 底图，和 signal.glsl 开头 //# 那行一致
const PLATE_MAP := [0.114040, 0.026011, 0.603105, 0.011561, 0.081000, 0.430541, 0.044063, 0.021596, 1.0]
const PLATE := Color(0.086, 0.082, 0.094, 0.85)
const BLUE := Color("2f6bff")

var _mat: ShaderMaterial
var _font: Font
var _words: Control
var _plate: StyleBoxFlat
var _bar: StyleBoxFlat
var _clock := 0.0
var _day := 0.0             # 载入进度的慢动作版：镜头照它往大屏靠
var _target := 0.0
var _shown := 0.0
var _leave := -1.0
var _show := 0.0            # 大屏节目放到第几秒；停台时按住不动
var _shift := 0.0
var _cut := 0.0
var _hold_show := -1.0
var _cut_t := -1.0
var _lost := 0.0
var _calm := false          # 系统里开了「减少动态效果」
var _booting := false       # 正要换场，画面马上停住
var _loading := false
var _swapped := false
var _beat_at := 0
var _failed := false


func _ready() -> void:
	set_process(false)
	set_process_input(false)
	if not _should_play() or not _set_up():
		get_tree().change_scene_to_file.call_deferred(MAIN)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(_fit)
	_fit()
	await RenderingServer.frame_post_draw
	if not is_inside_tree():
		return
	_loading = ResourceLoader.load_threaded_request(MAIN, "PackedScene") == OK
	set_process_input(true)
	set_process(true)


func _should_play() -> bool:
	if OS.has_feature("web") or DisplayServer.get_name() == "headless":
		return false
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--") and arg not in PLAY_ARGS and not arg.begins_with("--server=") and not arg.begins_with("--scale3d="):
			return false
	return true


func _set_up() -> bool:
	var code := load(SHADER) as Shader
	_font = load(FONT) as Font
	if code == null or _font == null:
		return false
	_mat = ShaderMaterial.new()
	_mat.shader = code
	for n: String in ["mark", "morning", "noon", "evening", "guide", "hero", "cards"]:
		var tex := load(ART % n) as Texture2D
		if tex == null:
			return false
		_mat.set_shader_parameter("t_" + n, tex)
	material = _mat
	_calm = DisplayServer.accessibility_should_reduce_animation() == 1
	_mat.set_shader_parameter("calm", 1.0 if _calm else 0.0)
	_plate = StyleBoxFlat.new()
	_plate.bg_color = PLATE
	_plate.set_corner_radius_all(99)
	_plate.border_color = Color(0, 0, 0, 0.34)
	_bar = StyleBoxFlat.new()
	_bar.set_corner_radius_all(99)
	_words = Control.new()
	_words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_words.set_anchors_preset(Control.PRESET_FULL_RECT)
	_words.draw.connect(_draw_words)
	add_child(_words)
	_push()
	return true


func _fit() -> void:
	var k := get_viewport().get_screen_transform().get_scale()
	_mat.set_shader_parameter("res", (size * k).max(Vector2.ONE))
	_words.queue_redraw()


func _push() -> void:
	_mat.set_shader_parameter("clock", minf(_clock, 60.0))
	var loopt := 0.0 if _clock < AIR else fmod(_clock - AIR, LOOP)
	_mat.set_shader_parameter("loopt", loopt)
	_mat.set_shader_parameter("show", _show)
	_mat.set_shader_parameter("cut", _cut)
	_mat.set_shader_parameter("lost", _lost)
	_mat.set_shader_parameter("leave", maxf(_leave, 0.0))
	_camera(loopt)


## 镜头。大屏平面坐标（屏心为原点，竖 ±1）→ 屏幕的单应矩阵，拉远和贴脸两头各一个，中间按距离混，等于一台真镜头沿直线推过去。
## 和 _tasks/boot_intro/painter.js 的 bootWide() / bootCam() 是同一套算式，要改一起改
func _camera(loopt: float) -> void:
	var asp := maxf(size.x, 1.0) / maxf(size.y, 1.0)
	var wide := 0.0 if _clock < AIR else 1.0
	var lead := wide        # 「转正」的进度：离场时先把大屏摆正再撞上屏幕边，不然游戏画面会先涨过头再缩回来
	if not _calm:
		var x := pow(maxf(0.0, (_leave - 0.10) / 0.90), 1.4)
		lead = smoothstep(AIR, HOME, _clock) * (1.0 - 0.16 * smoothstep(0.0, 1.0, _day))
		wide = lead * (1.0 - smoothstep(0.0, 1.0, x))
		lead *= 1.0 - smoothstep(0.0, 1.0, x * (3.0 if asp < 1.0 else (1.3 if asp > 2.1 else 1.5)))
	var turn := TAU * loopt / LOOP
	var sway := Vector2(sin(turn * 2.0), 0.5 * sin(turn * 4.0)) * (0.0 if _calm else 0.0035)
	var s0 := minf(0.94, 2.38 / asp)
	var half := s0 * asp * 0.5 + 0.012
	var ex := ASPECT * 0.5 if half * 2.0 > ASPECT else clampf(float(PLATE_MAP[2]) + (0.0 if asp < 1.0 else 0.235 * asp * s0), half, ASPECT - half)
	var g := 0.5 / (0.97 * minf(1.0, 1.8 / asp))
	var p2 := Vector3(PLATE_MAP[6], PLATE_MAP[7], PLATE_MAP[8])
	var fx := (Vector3(PLATE_MAP[0], PLATE_MAP[1], PLATE_MAP[2]) - p2 * ex) / s0
	var fy := (Vector3(PLATE_MAP[3], PLATE_MAP[4], PLATE_MAP[5]) - p2 * 0.5) / s0
	var m0 := fy.y - fy.z * p2.y
	var m := pow(m0, wide) * pow(g, 1.0 - wide)
	var b := (pow(m0, lead) * pow(g, 1.0 - lead) - m0) / (g - m0)
	fx = fx.lerp(Vector3(g, 0.0, 0.0), b)
	fy = fy.lerp(Vector3(0.0, g, 0.0), b)
	var fz := p2.lerp(Vector3(0.0, 0.0, 1.0), b)
	var z := m / (fy.y - fy.z * fz.y)      # 不管转正到哪，屏心处的倍数都照 wide 走
	fx = fx * z + Vector3(0.0, 0.0, sway.x * wide)
	fy = fy * z + Vector3(0.0, 0.0, sway.y * wide)
	# 求逆：三行的叉乘就是逆矩阵的三列
	var c0 := fy.cross(fz)
	var c1 := fz.cross(fx)
	var c2 := fx.cross(fy)
	var det := fx.dot(c0)
	var bx := Vector3(c0.x, c1.x, c2.x) / det
	var by := Vector3(c0.y, c1.y, c2.y) / det
	var bz := Vector3(c0.z, c1.z, c2.z) / det
	# 看得见的大屏里不能露出游戏画面的边：不够就放大一点，贴脸时正好是原样
	var big := 1.0
	for corner: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(-0.5, 0.5), Vector2(0.5, 0.5)]:
		var q := Vector3(corner.x * asp, corner.y, 1.0)
		var w := bz.dot(q)
		big = maxf(big, maxf(minf(1.8, absf(bx.dot(q) / w)) * g * 2.0 / asp, minf(1.0, absf(by.dot(q) / w)) * g * 2.0))
	_mat.set_shader_parameter("wide", wide)
	_mat.set_shader_parameter("grain", 1.0 / m)
	_mat.set_shader_parameter("fit", g / big)
	_mat.set_shader_parameter("cam_x", bx)
	_mat.set_shader_parameter("cam_y", by)
	_mat.set_shader_parameter("cam_z", bz)


## 盖着的时候所有按键鼠标都吞掉：这一层挂在根的最后，输入先到这里，不会让人隔着演出就开始走、开始砍
func _input(event: InputEvent) -> void:
	if _leave >= 0.0:      # 扎进去的那两秒放行按键（提前按住方向键的人一进去就能走），鼠标和手指还拦着：画面没对正，点不准
		if _leave < 0.9 and (event is InputEventMouse or event is InputEventScreenTouch or event is InputEventScreenDrag):
			get_viewport().set_input_as_handled()
		return
	get_viewport().set_input_as_handled()
	var key := event as InputEventKey
	var click := event as InputEventMouseButton
	var touch := event as InputEventScreenTouch
	var code := key.keycode if key != null and key.pressed and not key.echo else KEY_NONE
	if _failed:
		if code in [KEY_ENTER, KEY_KP_ENTER]:
			OS.set_restart_on_exit(true, OS.get_cmdline_args())
			get_tree().quit()
		elif code == KEY_ESCAPE:
			get_tree().quit()
		return
	if code in [KEY_ESCAPE, KEY_SPACE, KEY_ENTER, KEY_KP_ENTER] or (click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT) or (touch != null and touch.pressed):
		if _clock >= SKIP_FROM and _clock < HOLD:
			_clock = HOLD


func _process(delta: float) -> void:
	var dt := minf(delta, 0.1)
	_clock += dt
	if _leave >= 0.0:
		_leave = minf(_leave + dt / LEAVE, 1.0)
	_shown = _target if _leave >= 0.0 else lerpf(_shown, _target, 1.0 - exp(-dt * 6.0))
	if _leave < 0.0:
		_day += minf((_target - _day) * (1.0 - exp(-dt * 1.3)), 0.05 * dt)      # 进度一跳一跳，镜头限速，别跟着窜
	_lost = move_toward(_lost, 1.0 if _failed else 0.0, dt * 4.0)
	_tune(dt)
	_push()
	_words.queue_redraw()
	if _leave >= 1.0:
		get_parent().queue_free()
		return
	if _swapped or _failed or _booting:
		return
	if _loading:
		var got: Array = []
		var state := ResourceLoader.load_threaded_get_status(MAIN, got)
		if state == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			if not got.is_empty():
				_target = maxf(_target, clampf(float(got[0]), 0.0, 1.0) * 0.6)
			return
		_target = maxf(_target, 0.62)
	if _clock >= HOLD:
		_enter()


## 节目时间平时跟着循环走。要换场时先把台切回校徽再停住：主场景一搭就是几秒没有新画面，停在台标上不像坏了
func _tune(dt: float) -> void:
	var free := 0.0 if _clock < AIR else fposmod(_clock - AIR + _shift, LOOP)
	if _cut_t >= 0.0:
		_cut_t += dt
		_cut = _cut_t / 0.18 if _cut_t < 0.18 else maxf(0.0, 1.0 - (_cut_t - 0.18) / 0.26)
		if _cut_t >= 0.44:
			_cut_t = -1.0
			_cut = 0.0
	if _hold_show >= 0.0 and (_cut_t < 0.0 or _cut_t >= 0.18):
		_shift = fposmod(_hold_show - (_clock - AIR), LOOP)
		free = _hold_show
	_show = free


func _enter() -> void:
	_booting = true
	if _clock >= AIR:
		_hold_show = _show if _show > 1.0 and _show < 3.3 else 2.6
		if _hold_show != _show and not _calm:
			_cut_t = 0.0
			await get_tree().create_timer(0.5, true, false, true).timeout
	var tree := get_tree()
	var cover := get_parent() as CanvasLayer
	# 「正在启动」先画上屏，再去占主线程
	await RenderingServer.frame_post_draw
	await tree.process_frame
	_swapped = true
	var next := ResourceLoader.load_threaded_get(MAIN) as PackedScene if _loading else load(MAIN) as PackedScene
	if next == null:
		return _fail("无法载入主场景 " + MAIN)
	# 演出这一层挪到根上，换场时一直盖着。等学院建齐再离场
	cover.reparent(tree.root)
	await tree.process_frame
	var err := tree.change_scene_to_packed(next)
	if err != OK:
		return _fail("进入主场景失败 " + error_string(err))
	await tree.scene_changed
	tree.root.move_child(cover, -1)
	_booting = false
	_hold_show = -1.0
	_target = 0.80
	var scene := tree.current_scene
	# 新号会接着直接进涩谷，那条流程要等主角能动才开始，所以只在留在学院时才先按住主角
	var quest: Variant = scene.get("quest_boot") if scene != null else null
	var player: Variant = scene.get("player") if scene != null else null
	var held := player is Node and (player as Node).process_mode == PROCESS_MODE_INHERIT \
			and not (is_instance_valid(quest) and str((quest as Object).get("boot_ch")) != "")
	if held:
		(player as Node).process_mode = Node.PROCESS_MODE_DISABLED
	var campus := scene.get_node_or_null("Hub/Academy/Campus") if scene != null else null
	if is_instance_valid(campus) and campus.has_signal("visuals_ready") and not campus.get("visuals_built"):
		if campus.has_method("hurry"):
			campus.call("hurry")
		var deadline := Time.get_ticks_msec() + 45000
		while is_instance_valid(campus) and not campus.get("visuals_built") and Time.get_ticks_msec() < deadline:
			await tree.process_frame
	_target = 0.86
	# 载入页、编着色器的黑幕都还在下面盖着的话接着等，进度算在同一条里
	var since := Time.get_ticks_msec()
	while is_instance_valid(scene):
		var part := Cover.wait_left(scene, Time.get_ticks_msec() - since)
		if part < 0.0:
			break
		_target = maxf(_target, 0.86 + 0.09 * part)
		await tree.process_frame
	_target = 0.95
	# 主角一动起来又要顿一下（头一回出招式、影子），也放在推镜头之前
	if held and is_instance_valid(player):
		(player as Node).process_mode = Node.PROCESS_MODE_INHERIT
	# 主场景头几帧还在编着色器、补建东西，一帧几百毫秒。等它连着跑顺十来帧再推镜头，最多等 6 秒
	var smooth := 0
	var limit := Time.get_ticks_msec() + 6000
	while _clock < HOME + 0.5 or (smooth < 12 and Time.get_ticks_msec() < limit):
		await tree.process_frame
		smooth = smooth + 1 if get_process_delta_time() < 0.04 else 0
	_target = 1.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_leave = 0.0


## 主场景搭建时整条主线程都占着，不会自己出帧。main.gd 的 _bm() 每过一段叫一次，这里借机画一帧、让进度条往前走一点。
## 底下的 3D 先别画：半成品没必要画，还会抢着编着色器
func beat() -> void:
	if not _swapped or not _booting:
		return
	var now := Time.get_ticks_msec()
	if now - _beat_at < 40:
		return
	_beat_at = now
	_target = minf(_target + 0.012, 0.79)
	_shown = _target
	RenderingServer.canvas_item_clear(_words.get_canvas_item())
	_draw_words()
	_push()
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_disable_3d(vp, true)
	RenderingServer.force_draw(true, 0.0)
	RenderingServer.viewport_set_disable_3d(vp, get_viewport().disable_3d)


func _fail(why: String) -> void:
	_failed = true
	_booting = false
	_hold_show = -1.0
	_clock = maxf(_clock, AIR)
	push_error(why)


# ---------------------------------------------------------------- 文字
## 直接写进画布，不用 draw_*：beat() 在引擎的绘制时机之外也要叫它
func _draw_words() -> void:
	var tall := size.y > size.x
	var t := (_clock - NOTICE_AT) / NOTICE_LEN
	if t > 0.0 and t < 1.0:
		_draw_notice(tall, _flicker(t))
	if _clock > SKIP_FROM and _clock < HOLD and not _booting:
		var r := _skip_rect()
		_pill(r, 1.0)
		_text(r.get_center(), "跳过", clampf(size.y * 0.022, 14.0, 24.0), Color.WHITE, 0.5)
	var a := (1.0 if _booting or _swapped else ramp(BAR, BAR + 0.4, _clock)) * (1.0 - ramp(0.0, 0.2, _leave))
	if a > 0.0:
		_draw_bar(tall, a)


func ramp(from: float, to: float, x: float) -> float:
	return clampf((x - from) / (to - from), 0.0, 1.0)


func _flicker(t: float) -> float:
	if _calm:
		return minf(ramp(0.0, 0.12, t), 1.0 - ramp(0.88, 1.0, t))
	for i in range(1, NOTICE_KEYS.size()):
		if t <= float(NOTICE_KEYS[i][0]):
			return lerpf(float(NOTICE_KEYS[i - 1][1]), float(NOTICE_KEYS[i][1]), ramp(float(NOTICE_KEYS[i - 1][0]), float(NOTICE_KEYS[i][0]), t))
	return 0.0


func _draw_notice(tall: bool, a: float) -> void:
	var fs := clampf(size.x * 0.036, 14.0, 34.0) if tall else clampf(minf(size.x * 0.0142, size.y * 0.027), 14.0, 40.0)
	var rows: Array[String] = []
	rows.assign(NOTICE if tall else [NOTICE[0] + NOTICE[1], NOTICE[2] + NOTICE[3]])
	var small := maxf(11.0, fs * 0.76)
	var y := size.y * (0.87 if tall else 0.914) - small * 0.8
	_text(Vector2(size.x * 0.5, y), RIGHTS, small, Color(0.706, 0.749, 0.839, a), 0.5)
	y -= small * 1.5 + fs * 1.1
	for i in range(rows.size() - 1, -1, -1):
		_text(Vector2(size.x * 0.5, y), rows[i], fs, Color(0.953, 0.973, 1.0, a), 0.5)
		y -= fs * 1.6


func _skip_rect() -> Rect2:
	var h := maxf(size.y * 0.05, 44.0)
	var w := h * 2.1
	return Rect2(size.x * 0.97 - w, size.y * 0.044, w, h)


func _draw_bar(tall: bool, a: float) -> void:
	var fs := clampf(size.y * 0.0235, 14.0, 34.0)
	var w := minf(size.x * 0.88, clampf(size.y * 0.68, 400.0, 1000.0))
	var h := fs * 2.5
	var r := Rect2((size.x - w) * 0.5, size.y * (0.91 if tall else 0.948) - h, w, h)
	_pill(r, a)
	var tip := "载入失败，回车重试，Esc 退出" if _failed else ("正在启动" if _booting else ("正在进入学院" if _swapped else "正在载入"))
	var mid := r.get_center().y
	var left := r.position.x + fs * 1.25
	_text(Vector2(left, mid), tip, fs, Color(1, 1, 1, a), 0.0)
	if _failed:
		return
	_text(Vector2(r.end.x - fs * 1.25, mid), "%d%%" % floori(_shown * 100.0 + 0.001), fs, Color(1, 1, 1, a), 1.0)
	var x0 := left + fs * 6.85      # 按最长的六个字留位，换提示时条子不变长短
	var x1 := r.end.x - fs * (1.25 + 2.6 + 0.85)
	var th := fs * 0.42
	_track(Rect2(x0, mid - th * 0.5, x1 - x0, th), Color(1, 1, 1, 0.18 * a))
	_track(Rect2(x0, mid - th * 0.5, maxf(th, (x1 - x0) * _shown), th), Color(BLUE, a))


func _track(r: Rect2, col: Color) -> void:
	_bar.bg_color = col
	_bar.draw(_words.get_canvas_item(), r)


func _pill(r: Rect2, a: float) -> void:
	_plate.bg_color = Color(PLATE, PLATE.a * a)
	_plate.border_color = Color(0, 0, 0, 0.34 * a)
	_plate.set_border_width_all(roundi(maxf(2.0, r.size.y * 0.06)))
	_plate.draw(_words.get_canvas_item(), r)


## at = 左 / 中 / 右（align 0 / 0.5 / 1）的竖向中点
func _text(at: Vector2, s: String, fs: float, col: Color, align: float) -> void:
	var n := roundi(fs)
	var w := _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, n).x
	var y := at.y + (_font.get_ascent(n) - _font.get_descent(n)) * 0.5
	_font.draw_string(_words.get_canvas_item(), Vector2(at.x - w * align, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, n, col)
