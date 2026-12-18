extends Node
## 拳觉醒终结「陨日」的镜头（2026-12-15）。结构照 heroes/cg_cine3.gd（开天门那一场）：每帧算机位写进 camera_rig 的 cine_xf / cine_fov / cine_k，
## 屏幕层用 heroes/cg_screen.gd。只有放招的人自己看得到；`--no-awk-cine` 一并关掉。四个机位：
##   起手 ~ T_APEX      脚边贴地仰拍：人蹬地冲天
##   T_APEX ~ T_DIVE    半空里正面的仰拍：人背后一轮太阳，蓄一段往里顶一截
##   T_DIVE ~ 砸地后一拍 侧面贴地的大远景，定住不动：流星从画面上方砸到正中
##   之后                人身后的低机位：静 → 日冕爆发时视野猛地放开、跟着火柱仰起来 → 混回跟随机位
## 时钟自己走，招式放着的时候技能脚本用 set_t 对齐；到点一定混回，被打断时技能脚本调 hold_end()。故意不写 class_name。

const CineTitle := preload("res://scripts/vivid/cine_title.gd")
const SHADER := preload("res://shaders/manga_frame.gdshader")
const Fin := preload("res://scripts/heroes/sn_fin.gd")
const ScreenFx := preload("res://scripts/heroes/cg_screen.gd")

const BAR := 0.08
const RELEASE := 0.55
const HIT_HOLD := 0.22        # 砸到地之后侧面的远景再留多久
const OUT_AT := 1.6           # 日冕爆发之后多久开始混回

static var played := 0        # 自检用

var player: Player
var title := "陨日"
var sub := "日曜"
var col := Color(1.0, 0.6, 0.2)
var c := Vector3.ZERO
var apex := Vector3.ZERO
var land := Vector3.ZERO
var fwd := Vector3.FORWARD

var t := 0.0
var _sync := -1
var _right := Vector3.RIGHT
var _k := 1.0                 # 侧面的远景架在哪一边
var _shk := 0.0
var _beat := 0
var _hit := false
var _end_at := -1.0
var _bar := 0.0
var _scr: CanvasLayer
var _rect: ColorRect
var _mat: ShaderMaterial
var _ttl: Control


func _ready() -> void:
	process_priority = 20
	_right = fwd.cross(Vector3.UP).normalized()
	var layer := CanvasLayer.new()
	layer.layer = 30
	add_child(layer)
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	for key: String in ["sil", "k", "invert", "lines", "dim"]:
		_mat.set_shader_parameter(key, 0.0)
	_rect = ColorRect.new()
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.material = _mat
	layer.add_child(_rect)
	_ttl = CineTitle.new()
	layer.add_child(_ttl)
	if player.solid_hit(land + Vector3.UP * 2.0, _side_eye(1.0), 0.4, 0.5, 0.0) != Vector3.INF and player.solid_hit(land + Vector3.UP * 2.0, _side_eye(-1.0), 0.4, 0.5, 0.0) == Vector3.INF:
		_k = -1.0
	_scr = ScreenFx.new()
	_scr.set("keep", true)
	_scr.set("tint", Color(1.0, 0.5, 0.16))
	add_child(_scr)
	played += 1
	_apply(0.0)


func _exit_tree() -> void:
	if is_instance_valid(player) and player.cam != null:
		player.cam.cine_k = 0.0


func set_t(v: float) -> void:
	t = maxf(t, v)
	_sync = Engine.get_process_frames()


## 砸到地了（技能脚本判定的那一帧调）
func hit() -> void:
	_hit = true
	_shk = 2.0
	if is_instance_valid(_scr):
		_scr.call("impact", land + Vector3.UP * 2.0, 0.9, true)


func hold_end() -> void:
	if _end_at < 0.0:
		_end_at = t


func _side_eye(k: float) -> Vector3:
	return land + _right * 27.0 * k + fwd * 9.0 + Vector3.UP * 1.8


func _process(dt: float) -> void:
	if not is_instance_valid(player) or player.dead or player.st != Player.St.AIR or player.ult.active:
		queue_free()
		return
	if Engine.get_process_frames() - _sync > 1:
		t += dt
	if _end_at < 0.0 and t >= Fin.T_BURST + OUT_AT:
		_end_at = t
	if _end_at >= 0.0 and t - _end_at >= RELEASE:
		queue_free()
		return
	_apply(dt)


static func _ease(u: float) -> float:
	u = clampf(u, 0.0, 1.0)
	return u * u * (3.0 - 2.0 * u)


static func _xf(eye: Vector3, look: Vector3, roll: float) -> Transform3D:
	var f := look - eye
	if f.length_squared() < 1e-4:
		f = Vector3.FORWARD
	var up := Vector3.UP if absf(f.normalized().dot(Vector3.UP)) < 0.97 else Vector3.BACK
	return Transform3D(Basis.looking_at(f, up) * Basis(Vector3.BACK, roll), eye)


## 机位别进墙 / 进地：不行就往看的那一点收，再不行这一拍不接管镜头
func _fit(from: Vector3, eye: Vector3) -> Vector3:
	for sk: float in [1.0, 0.72, 0.48]:
		var e := from + (eye - from) * sk
		if player.cam.floor_fn.is_valid():
			e.y = maxf(e.y, float(player.cam.floor_fn.call(e.x, e.z)) + 0.35)
		if player.solid_hit(from, e, 0.4, 0.5, 0.0) == Vector3.INF:
			return e
	return Vector3.INF


func _apply(dt: float) -> void:
	var cam := player.cam
	var me := Fin.path(t, c, apex, land)
	var eye := c
	var look := c
	var from := c
	var fov := 55.0
	var roll := 0.0
	var ck := 1.0
	var amp := 0.12
	var tension := 0.0
	var surge := 0.0
	var show_title := false
	var beats: Array = [[Fin.T_UP, 1.0, 0.45, false, c], [Fin.T_S1, 0.5, 0.35, false, apex], [Fin.T_S2, 0.8, 0.5, false, apex], [Fin.T_S3, 1.1, 0.7, false, apex], [Fin.T_DIVE, 1.1, 0.6, false, apex],
			[Fin.T_BURST - 0.07, 0.3, 1.0, true, land + Vector3.UP * 3.0], [Fin.T_BURST, 2.6, 0.0, false, land]]
	while _beat < beats.size() and t >= float(beats[_beat][0]) and _end_at < 0.0:
		var b: Array = beats[_beat]
		_beat += 1
		_shk = maxf(_shk, float(b[1]))
		if is_instance_valid(_scr) and float(b[2]) > 0.0:
			_scr.call("impact", b[4], float(b[2]), bool(b[3]))
	if t < Fin.T_APEX:
		# 脚边贴地仰拍
		var u := _ease((t - Fin.T_UP) / (Fin.T_APEX - Fin.T_UP))
		eye = c + fwd * 4.6 + _right * 2.4 * _k - Vector3.UP * 0.55
		look = (c + Vector3.UP * 0.5).lerp(me, minf(u * 1.6, 1.0))
		fov = lerpf(52.0, 72.0, u)
		roll = -0.05 * _k
	elif t < Fin.T_DIVE:
		# 半空里正面的仰拍：太阳在人背后
		var st := _ease((t - Fin.T_S1) / 0.12) + _ease((t - Fin.T_S2) / 0.12) + _ease((t - Fin.T_S3) / 0.12)
		from = apex
		eye = apex + fwd * (10.5 - 1.3 * st) + _right * 1.6 * _k - Vector3.UP * (3.0 - 0.3 * st)
		look = me + Vector3.UP * 0.5
		fov = 52.0 + 4.0 * st
		roll = 0.04 * _k * st
		tension = 0.2 * st
		surge = 0.18 * st
		show_title = t > Fin.T_S1 + 0.05
	elif t < Fin.T_HIT + HIT_HOLD:
		# 侧面贴地的大远景，定住
		var u2 := _ease((t - Fin.T_DIVE) / (Fin.T_HIT - Fin.T_DIVE))
		from = land + Vector3.UP * 2.0
		eye = _side_eye(_k)
		look = land + Vector3.UP * lerpf(12.0, 6.0, u2)
		fov = lerpf(72.0, 64.0, u2)
		amp = 0.7
		tension = 0.8 * (1.0 - _ease((t - Fin.T_HIT) / 0.1))
	else:
		# 来的那一侧、低机位正对落点：静 → 爆发
		var tb := Fin.T_BURST
		var ug := clampf((t - Fin.T_HIT - HIT_HOLD) / (tb - Fin.T_HIT - HIT_HOLD), 0.0, 1.0)
		var ub := _ease((t - tb) / 0.16)
		var us := _ease((t - tb) / 1.3)
		from = land + Vector3.UP * 2.5
		eye = land - fwd * (lerpf(25.0, 23.0, ug) + 7.0 * us) + _right * 8.0 * _k + Vector3.UP * (lerpf(6.4, 5.4, ug) + 1.8 * us)
		look = land + Vector3.UP * (lerpf(3.0, 2.0, ug) + 13.0 * ub - 5.0 * us)
		fov = lerpf(60.0, 52.0, ug) + 20.0 * ub * (1.0 - 0.4 * _ease((t - tb - 0.2) / 0.9))
		amp = 0.7
		if t < tb:
			tension = 0.7 * ug
			surge = 0.3 * ug
		elif _end_at < 0.0:
			surge = 0.7 * (1.0 - _ease((t - tb) / 0.5))
			if t < tb + 0.45:
				_shk = maxf(_shk, 0.6)
	if _end_at >= 0.0:
		ck = 1.0 - _ease((t - _end_at) / RELEASE)
		tension = 0.0
		surge = 0.0
		show_title = false
	_shk *= exp(-dt * 5.5)
	if _shk > 0.01 and _end_at < 0.0:
		var sv := (_right * randf_range(-1.0, 1.0) + Vector3.UP * randf_range(-1.0, 1.0)) * _shk * amp
		eye += sv
		look += sv * 0.6
		roll += randf_range(-1.0, 1.0) * _shk * 0.012
	if is_instance_valid(_scr):
		_scr.set("tension", tension)
		_scr.set("surge", surge)
		_scr.set("grade", 0.4 * maxf(_ease((t - Fin.T_HIT) / 0.06) * (1.0 - _ease((t - Fin.T_HIT - 0.1) / 0.2)), _ease((t - Fin.T_BURST) / 0.05) * (1.0 - _ease((t - Fin.T_BURST - 0.12) / 0.4))))
		_scr.set("world", me if t < Fin.T_HIT else land + Vector3.UP * 3.0)
	var fit := _fit(from, eye)
	if fit == Vector3.INF:
		cam.cine_k = 0.0
	else:
		cam.cine_xf = _xf(fit, look, roll)
		cam.cine_fov = fov
		cam.cine_k = ck
	_bar = move_toward(_bar, BAR if _end_at < 0.0 else 0.0, dt / 0.18 * BAR)
	var vs := get_viewport().get_visible_rect().size
	_mat.set_shader_parameter("aspect", vs.x / maxf(vs.y, 1.0))
	_mat.set_shader_parameter("bars", _bar)
	_rect.visible = _bar > 0.001
	if show_title:
		if not bool(_ttl.call("shown")):
			var scene := get_tree().current_scene
			var left := (scene != null and scene.get("touch") != null) or _k > 0.0
			_ttl.call("play", title, {"sub": sub, "en": "SOLAR //", "col": col, "cx": vs.x * (0.2 if left else 0.8), "manga": false, "inverted": false, "speed": 2.0})
	elif bool(_ttl.call("shown")):
		_ttl.call("out", 0.2)
