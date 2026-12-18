extends Node
## 苍鸿（剑）技能重构（2026-12-14，_tasks/sword_skills/DESIGN.md）两个大招的镜头。只有放招的人自己看得到；`--no-awk-cine` 一并关掉。
##   mode "sea"  平时 R「无量剑海」—— 负责人点名：「普通状态下的大招释放时候，镜头拉远，要给一个电影级别的特写，给角色加超多飞剑的特写」。
##       贴脸的近景（人起手、身后的剑一柄柄亮起来）→ 一个绕到身后上方的升降拉远，把整个剑阵亮出来 → 定在身后高处的远景看万剑齐发
##       （这一段镜头不动：招式怎么放镜头都稳）→ 混回跟随机位。
##   mode "gate" 觉醒 R「一剑开天门」（2026-12-14 第二版）—— 正面的低机位仰拍（人在画面下方，巨剑在头顶一截截凝出来，越仰越高）→
##       斜前方贴地的大远景定住不动：整柄巨剑立着、烧白、一瞬朝着镜头这边劈到底 → 砸到底的那一下画面停住，屏幕层（cg_screen.gd）黑闪 / 视野猛地放大再弹回 /
##       折射环 / 幻视重影 + 题字 → 身后高处看那一大片炸开 → 混回。
##       负责人：「技能放完后，镜头也没恢复」—— 第一版这一场的时钟只靠招式时钟推，招式比这一场先结束，时钟就停在半路、镜头永远不还。
##       现在时钟自己走（招式放着的时候跟招式对齐），到点一定混回；被打断时技能脚本调 hold_end() 马上还。
## 做法照 cg_ult_cine.gd：每帧算机位写进 camera_rig 的 cine_xf / cine_fov / cine_k；黑边 / 冲击帧过 shaders/manga_frame.gdshader。
## 机位都相对起手那一刻的位置算（人被打歪了镜头也不跟着晃）。时刻：sea 用自己的钟 + 技能脚本的 hold_end()；gate 自己的钟 + 技能脚本 set_t() 对齐。
## 故意不写 class_name。

const CineTitle := preload("res://scripts/vivid/cine_title.gd")
const SHADER := preload("res://shaders/manga_frame.gdshader")
const Gate := preload("res://scripts/heroes/cg_gate.gd")
const ScreenFx := preload("res://scripts/heroes/cg_screen.gd")

const BAR := 0.08
const SEA_CLOSE := 0.5        # 近景停多久
const SEA_PULL := 0.95        # 拉远用多久
const SEA_HOLD_MAX := 5.0
# 目标离得远（2026-12-14 深夜，负责人：「当玩家飞远后，就看不到技能释放命中的表现了」）：原来的远景是从高处俯拍人和剑阵，
# 几十米外的目标根本不在画面里。离目标超过 SEA_FAR_AT 米时，剑阵凝完之后镜头降到人身后、顺着剑飞的方向望过去：
# 人和剑阵在画面下半，远处挨打的在上半，视野收窄一点把远处拉近
const SEA_FAR_AT := 30.0
const SEA_FAR_TURN := 0.75    # 从俯拍转到身后用多久
const SEA_FAR_FOV := 46.0
const RELEASE := 0.55
const GATE_AFTER := 0.3       # 开天门：砸到底之后侧面的远景再留多久才切到身后（第四版：水墨帧闪完就切 —— 身后正对着落点，那一蓬光的根在画面正下方，和参考视频一个取景）
const GATE_END := 2.05        # 开天门：砸到底之后多久开始混回

static var played := 0        # 自检用

var player: Player
var air: Node
var mode := "sea"
var title := ""
var sub := "剑诀"
var col := Color(0.45, 0.8, 1.0)
var reach := 9.0              # sea：剑阵最外圈多远（远景按它退）
var look_at := Vector3.INF    # sea：远景看向哪（目标堆的中心；INF = 身前）

var t := 0.0
var _sync := -1               # 哪一帧技能脚本给过招式时钟（那一帧自己不走）
var _scr: CanvasLayer = null  # gate：屏幕层效果
var _side_k := 1.0            # gate：侧面的远景架在哪一边（1 右 / -1 左；右边有墙就换左边）
var _shk := 0.0               # gate：镜头这会儿震多重（每帧衰减）
var _beat_i := 0              # gate：震到第几下了
var _hit_at := Vector3.INF    # gate：砸在哪
var _c := Vector3.ZERO
var _fwd := Vector3.FORWARD
var _right := Vector3.RIGHT
var _layer: CanvasLayer
var _rect: ColorRect
var _mat: ShaderMaterial
var _ttl: Control
var _bar := 0.0
var _end_at := -1.0           # 开始混回的时刻（< 0 = 还没到）
var _look := Vector3.ZERO


func _ready() -> void:
	process_priority = 20
	_c = player.center()
	_fwd = air._fwd()
	_fwd = Vector3(_fwd.x, 0.0, _fwd.z).normalized() if Vector2(_fwd.x, _fwd.z).length_squared() > 1e-6 else Vector3.FORWARD
	_right = _fwd.cross(Vector3.UP).normalized()
	_layer = CanvasLayer.new()
	_layer.layer = 30
	add_child(_layer)
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("sil", 0.0)
	_rect = ColorRect.new()
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.material = _mat
	_layer.add_child(_rect)
	_ttl = CineTitle.new()
	_layer.add_child(_ttl)
	played += 1
	_look = _c + _fwd * 6.0
	if mode == "gate":
		if player.solid_hit(_c, _gate_side_eye(1.0), 0.4, 0.5, 0.0) != Vector3.INF and player.solid_hit(_c, _gate_side_eye(-1.0), 0.4, 0.5, 0.0) == Vector3.INF:
			_side_k = -1.0
		_scr = ScreenFx.new()
		_scr.set("keep", true)
		_scr.set("tint", Color(1.0, 0.2, 0.3))
		add_child(_scr)
	_apply(0.0)


func _exit_tree() -> void:
	if is_instance_valid(player) and player.cam != null:
		player.cam.cine_k = 0.0


## gate：招式时钟（招式放着的时候每帧给；不给的那些帧自己走）
func set_t(v: float) -> void:
	t = maxf(t, v)
	_sync = Engine.get_process_frames()


## gate：砸到底了（技能脚本判定的那一帧调）。at = 砸在哪
func hit(at: Vector3) -> void:
	_hit_at = at
	_shk = 1.6
	if is_instance_valid(_scr):
		_scr.call("impact", at, 0.85, false)      # 第六版：水墨帧挪到地爆天星前面那一下


## 这一场到此为止：开始混回跟随机位
func hold_end() -> void:
	if _end_at < 0.0:
		_end_at = t


func _gate_side_eye(k: float) -> Vector3:
	return _c + _fwd * 30.0 + _right * 26.0 * k + Vector3.UP * 1.5


func _alive() -> bool:
	return is_instance_valid(player) and not player.dead and player.st == Player.St.AIR and not player.ult.active


func _process(dt: float) -> void:
	if not _alive():
		queue_free()
		return
	if Engine.get_process_frames() - _sync > 1:      # 技能脚本这一帧 / 上一帧给过招式时钟：不自己走
		t += dt
	if mode == "sea" and _end_at < 0.0 and t >= SEA_CLOSE + SEA_PULL + SEA_HOLD_MAX:
		_end_at = t
	if mode == "gate" and _end_at < 0.0 and t >= Gate.T_HIT + GATE_END:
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


## 机位别进墙 / 进地：不行就往人身上收，再不行这一拍不接管镜头
func _fit(c: Vector3, eye: Vector3) -> Vector3:
	for sk: float in [1.0, 0.72, 0.48]:
		var e := c + (eye - c) * sk
		var fy := -1e9
		if player.cam.floor_fn.is_valid():
			fy = float(player.cam.floor_fn.call(e.x, e.z))
		e.y = maxf(e.y, fy + 0.35)
		if player.solid_hit(c, e, 0.4, 0.5, 0.0) == Vector3.INF:
			return e
	return Vector3.INF


## 绕着人的机位：ang 从正前方往右量，rad 多远，h 多高
func _orbit(ang: float, rad: float, h: float) -> Vector3:
	return _c + (_fwd * cos(ang) + _right * sin(ang)) * rad + Vector3.UP * h


func _apply(dt: float) -> void:
	var cam := player.cam
	var vs := get_viewport().get_visible_rect().size
	var eye := _c
	var look := _c
	var fov := 50.0
	var roll := 0.0
	var k := 0.0
	var inv := 0.0
	var lines := 0.0
	var dim := 0.0
	var ck := 1.0
	var show_title := false
	var bars := true
	if mode == "sea":
		var far := maxf(reach, 6.0) * 1.12 + 5.5
		var wide_look: Vector3 = _c + _fwd * 6.0 + Vector3.UP * 1.2
		if look_at != Vector3.INF:
			# 远景往目标那边偏一点（最多看到身前 14 米），人和剑阵始终在画面里
			var to := look_at - _c
			to.y = 0.0
			wide_look = _c + to.limit_length(14.0) * 0.6 + Vector3.UP * 1.2
		if t < SEA_CLOSE:
			# 贴脸的近景：右前方略低，慢慢推
			var u := t / SEA_CLOSE
			eye = _orbit(0.42, lerpf(4.7, 4.1, u), lerpf(0.5, 0.75, u))
			look = _c + Vector3.UP * 0.45
			fov = lerpf(46.0, 42.0, u)
			roll = -0.07
			dim = 0.25 * clampf(t / 0.15, 0.0, 1.0)
		elif t < SEA_CLOSE + SEA_PULL:
			# 升降拉远：从右前方绕到右后上方
			var u2 := _ease((t - SEA_CLOSE) / SEA_PULL)
			eye = _orbit(lerpf(0.42, 2.72, u2), lerpf(4.1, far, u2 * u2 * 0.6 + u2 * 0.4), lerpf(0.75, far * 0.52, u2))
			look = (_c + Vector3.UP * 0.45).lerp(wide_look, u2)
			fov = lerpf(42.0, 62.0, u2)
			roll = lerpf(-0.07, 0.0, u2)
			dim = 0.25 * (1.0 - u2)
			show_title = t > SEA_CLOSE + 0.2
		else:
			# 定住：身后高处的远景
			eye = _orbit(2.72, far, far * 0.52)
			look = wide_look
			fov = 62.0
			show_title = false
			var tv := (look_at - _c) if look_at != Vector3.INF else Vector3.ZERO
			tv.y = 0.0
			if tv.length() > SEA_FAR_AT:
				var u3 := _ease((t - SEA_CLOSE - SEA_PULL) / SEA_FAR_TURN)
				var td := tv.normalized()
				var eye2 := _c - td * far * 0.95 + td.cross(Vector3.UP) * far * 0.3 + Vector3.UP * far * 0.36
				# 看向人和目标之间、偏目标那一头
				var look2 := eye2 + ((_c - eye2).normalized() * 0.42 + (look_at - eye2).normalized() * 0.58).normalized() * 30.0
				eye = eye.lerp(eye2, u3)
				look = look.lerp(look2, u3)
				fov = lerpf(62.0, SEA_FAR_FOV, u3)
		if _end_at >= 0.0:
			ck = 1.0 - _ease((t - _end_at) / RELEASE)
			bars = false
			show_title = false
	else:
		var th := Gate.T_HIT
		var tj := Gate.T_JET
		var cut := tj - 0.05
		var tension := 0.0
		var surge := 0.0
		var grade := 0.0
		var amp := 0.1          # 震一下镜头挪多远（米）：近景小、远景大
		# 一段一段的震（第五版，负责人：「镜头也有震动，整体手感要强」）：蓄力三段、两次喷射各一下，一下比一下重。
		# [时刻, 震多重, 屏幕波动多强, 带不带水墨帧]（点燃和二段喷射前各闪一下水墨帧，照视频一）
		# 第六版：长光波冲上天一下；劈完一静之后，地爆天星前闪水墨帧、炸开的那一下最重
		var tb := Gate.T_BURST
		var ctr := (_hit_at - Vector3.UP * 2.0) if _hit_at != Vector3.INF else _c + _fwd * Gate.AOE_AT
		var near := _c + Vector3.UP * 1.3
		var high := _c + Vector3.UP * 6.0
		var beats: Array = [[Gate.T_S1, 0.4, 0.3, false, near], [Gate.T_S2, 0.6, 0.42, false, near], [Gate.T_IGN, 0.9, 0.6, true, near], [tj, 1.1, 0.6, false, high],
				[Gate.T_JET2 - 0.05, 1.5, 0.85, true, high], [Gate.T_BEAT, 0.7, 0.45, false, _c + Vector3.UP * 12.0], [tb - 0.1, 0.3, 1.0, true, ctr + Vector3.UP * 4.0],
				[tb, 2.6, 0.0, false, ctr]]
		while _beat_i < beats.size() and t >= float(beats[_beat_i][0]) and _end_at < 0.0:
			var bt: Array = beats[_beat_i]
			_beat_i += 1
			_shk = maxf(_shk, float(bt[1]))
			if is_instance_valid(_scr) and float(bt[2]) > 0.0:
				_scr.call("impact", bt[4], float(bt[2]), bool(bt[3]))
		# 喷着的时候一直抖
		if t >= tj and t < Gate.T_FORMED and _end_at < 0.0:
			_shk = maxf(_shk, 0.3 if t < Gate.T_JET2 else 0.45)
		if t < cut:
			# 蓄：正面的低机位。不是匀速推 —— 每过一段往里顶一截、压低一截
			var st := _ease((t - Gate.T_S1) / 0.12) + _ease((t - Gate.T_S2) / 0.12) + _ease((t - Gate.T_IGN) / 0.12)
			eye = _c + _fwd * (9.6 - 0.9 * st) + _right * (3.8 - 0.5 * st) * _side_k + Vector3.UP * (1.3 - 0.4 * st)
			look = _c + Vector3.UP * (1.1 + 0.35 * st)
			fov = 46.0 + 3.0 * st
			roll = 0.05 * _side_k
			tension = 0.15 * st
			surge = 0.3 * st
		elif t < th + GATE_AFTER:
			# 斜前方贴地的大远景：一段喷射镜头跟着仰起来、视野放开；二段喷射再仰一截、再放开一截；
			# 凝成以后往里收一点 → 烧白、往后一引 → 朝着镜头这边甩下来 → 在眼前劈开
			var u4 := _ease((t - cut) / 0.4)
			var u8 := _ease((t - Gate.T_JET2) / 0.3)
			var u6 := clampf((t - Gate.T_FORMED) / (th - Gate.T_FORMED), 0.0, 1.0)
			var u7 := _ease((t - th) / 0.25)
			eye = _gate_side_eye(_side_k)
			look = _c + _fwd * lerpf(lerpf(3.0, 10.0, u4), 20.0, u7) + Vector3.UP * lerpf(lerpf(4.0, 12.0, u4) + 4.0 * u8, 8.0, u7)
			fov = lerpf(60.0, 80.0, u4) + 6.0 * u8 - 6.0 * u6 + 8.0 * u7
			# 甩下去的时候地平线歪过来（第十二版，照图一）：剑光从左下斜着劈满整个画面
			roll = lerpf(-0.03, 0.13, _ease((t - Gate.T_BEAT) / 0.3) * (1.0 - u7)) * _side_k
			amp = 0.8
			show_title = t >= th and _end_at < 0.0
			if t < th:
				tension = 0.45 + 0.55 * _ease(u6)
				surge = 0.3 * (1.0 - _ease((t - Gate.T_FORMED) / 0.2)) + 0.3 * _ease((t - Gate.T_BEAT) / 0.12)
		else:
			# 身后高处：正对着那道劈开的口子和落点的火柱（招式名这时已经收了：后面是看伤害数字的时候，别挡着）
			# 第六版：人身后的低机位，落点在画面正中。静的那一拍慢慢往里推、视野收窄（绷着）；
			# 地爆天星炸开的那一下视野猛地放开、镜头跟着火柱仰起来、往后退，一直震半秒
			var ug := clampf((t - th - GATE_AFTER) / (tb - th - GATE_AFTER), 0.0, 1.0)
			var ub := _ease((t - tb) / 0.16)
			var us := _ease((t - tb) / 1.3)
			# 第十二版：火柱立起来以后多退一截、抬高一点，张开的根、绕着的光圈和四周的星星一起收进画面
			eye = _c - _fwd * (lerpf(13.0, 11.5, ug) + 12.0 * us) + _right * 6.5 * _side_k + Vector3.UP * (lerpf(6.6, 5.8, ug) + 3.2 * us)
			look = ctr + Vector3.UP * (lerpf(3.0, 2.0, ug) + 13.0 * ub - 5.0 * us)      # 跟着火柱仰上去，再落回来把火柱的根收进画面
			fov = lerpf(64.0, 56.0, ug) + 18.0 * ub * (1.0 - 0.4 * _ease((t - tb - 0.2) / 0.9))
			amp = 0.7
			if t < tb:
				tension = 0.7 * ug
				surge = 0.35 * ug
			elif _end_at < 0.0:
				surge = 0.7 * (1.0 - _ease((t - tb) / 0.5))
				if t < tb + 0.55:
					_shk = maxf(_shk, 0.7)
		if _end_at >= 0.0:
			ck = 1.0 - _ease((t - _end_at) / RELEASE)
			bars = false
			tension = 0.0
		# 震：每帧随机挪一点，很快收住（只在这一场戏的机位上震，跟随机位不受影响）
		_shk *= exp(-dt * 5.5)
		if _shk > 0.01 and _end_at < 0.0:
			var sv := (_right * randf_range(-1.0, 1.0) + Vector3.UP * randf_range(-1.0, 1.0)) * _shk * amp
			eye += sv
			look += sv * 0.6
			roll += randf_range(-1.0, 1.0) * _shk * 0.012
		# 砸下去的那一下整屏往赤 / 品红上靠，随即退掉（余势的火柱衬在暗紫里）
		if t >= th:
			grade = maxf(0.6 * _ease((t - th) / 0.08) * (1.0 - _ease((t - th - 0.12) / 0.25)), 0.6 * _ease((t - tb) / 0.05) * (1.0 - _ease((t - tb - 0.15) / 0.5)))
		if is_instance_valid(_scr):
			_scr.set("tension", tension)
			_scr.set("surge", surge)
			_scr.set("grade", grade)
			if _hit_at == Vector3.INF:
				_scr.set("world", _c + Vector3.UP * (1.4 if t < cut else 10.0))
	_bar = move_toward(_bar, BAR if bars else 0.0, dt / 0.18 * BAR)
	var fit := _fit(_c, eye)
	if fit == Vector3.INF:
		cam.cine_k = 0.0
	else:
		cam.cine_xf = _xf(fit, look, roll)
		cam.cine_fov = fov
		cam.cine_k = ck
	_mat.set_shader_parameter("k", k)
	_mat.set_shader_parameter("invert", inv)
	_mat.set_shader_parameter("lines", lines)
	_mat.set_shader_parameter("seed", 9.0)
	_mat.set_shader_parameter("center", Vector2(0.5, 0.55))
	_mat.set_shader_parameter("aspect", vs.x / maxf(vs.y, 1.0))
	_mat.set_shader_parameter("bars", _bar)
	_mat.set_shader_parameter("dim", dim)
	_mat.set_shader_parameter("dim_tint", Color(col.r * 0.4, col.g * 0.5, col.b))
	_rect.visible = k > 0.001 or _bar > 0.001 or dim > 0.001
	_title_show(show_title, vs, inv > 0.5, k)


func _title_show(on: bool, vs: Vector2, inverted: bool, k: float) -> void:
	if not on or title == "":
		if bool(_ttl.call("shown")):
			_ttl.call("out", 0.2)
		return
	if not bool(_ttl.call("shown")):
		var scene := get_tree().current_scene
		var touch_on := scene != null and scene.get("touch") != null
		# 题字靠哪边：触屏右边是按钮、一律靠左；开天门炸开的那一片在镜头架的那一侧，题字让到另一侧
		var left := touch_on or (mode == "gate" and _side_k > 0.0)
		_ttl.call("play", title, {"sub": sub, "en": "BLADE //", "col": col, "cx": vs.x * (0.21 if left else 0.8),
				"manga": k >= 0.5, "inverted": inverted, "speed": 2.0})
	_ttl.call("set_mode", k >= 0.5, inverted)
