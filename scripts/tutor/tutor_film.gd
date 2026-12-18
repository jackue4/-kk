extends Node
## 新手教学「主城与星球」那一页的介绍片（2026-12-08）。用户原话：「你录制一个自由视角即可，介绍一下每个星球，然后将这段视频，放在新手教学里面」
## 「你现在这样的录制方式飞过去，会飞到中间的斗法场，用自由相机录制即可」——
## 所以不让主角飞：主角站在南口不动，镜头走 CameraRig 的演出机位（cine_xf / cine_k = 1）自己飞：
## 主城仰望 → 木兰草原 → 沙海古墟 → 天工秘所 → 试剑台 → 拉高俯瞰全部，每颗星真实画面上画圈 + 标注（tutor_ui.set_sky，明亮卡通风），顶上一行说明。
## 2026-12-10 星球只剩涩谷 / 旧金山 / 试剑台三颗（hub_planets.gd），机位表跟着改了；assets/tutor/planets.ogv 要照上面的录法重录一遍才对得上。
## 录法：`python _tasks/tutor_film/rec.py`（Godot --write-movie 录 AVI → ffmpeg 转 assets/tutor/planets.ogv），开机参数 `-- --tutor-film`。
## tutor_hub.gd 带 --tutor-film 时 load 它。故意不写 class_name。

const TutorUI := preload("res://scripts/tutor/tutor_ui.gd")
const Planets := preload("res://scripts/hub_planets.gd")
const SKY_SCALE := 1.7          # 片子在教学卡里缩到约 0.6 倍播：标注录大一点

## 机位：[看哪颗（-1 = 全部只写名字）, 过去用时, 停留, 说明, 小字, 机位类型]
## 机位类型：spawn 南口仰望 / planet 那颗星的近景 / over 主城上空俯瞰
const KEYS := [
	[-1, 0.0, 2.8, "抬头看：主城上空悬着三颗星球", "每颗星球都是一片历练之地", "spawn"],
	[0, 3.0, 2.8, "涩谷", "觉醒者就能去 · 你的第一站", "planet"],
	[1, 3.2, 2.5, "旧金山", "觉醒者就能去 · 金门大桥", "planet"],
	[2, 3.4, 2.5, "试剑台", "领域者开放", "planet"],
	[0, 3.6, 3.2, "随时飞进去，随时回来", "在主城起飞，朝星球飞过去，靠近就会进入", "back"],
]

var main: Node
var ui: CanvasLayer
var _hub: Node
var _planets: Node3D
var _cam: CameraRig
var _player: Player
var _seg := 0                  # 正在去 / 停在第几个机位
var _t := 0.0
var _eyes: Array[Vector3] = []
var _looks: Array[Vector3] = []
var _fovs: Array[float] = []
var _go := false
var _wait := 0.0
var _hidden: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(dt: float) -> void:
	if not _go:
		_hub = main.get("hub")
		_player = main.get("player")
		if _hub == null or not bool(_hub.get("active")) or _player == null or _player.process_mode == Node.PROCESS_MODE_DISABLED or bool(main.get("_switching")):
			return
		_wait += dt
		if _wait < 2.0:
			return
		_start()
		return
	_tick(dt)


func _pw(i: int) -> Vector3:
	return _planets.to_global(Planets.PLANETS[i]["pos"])


func _start() -> void:
	_go = true
	_planets = _hub.get("planets")
	_cam = main.get("cam")
	# 只要真实场景：主城界面、触屏按钮、星球自己的 3D 名字牌都藏起来；主角站着不动
	for c: Node in main.get_children():
		if c is CanvasLayer and (c as CanvasLayer).visible:
			(c as CanvasLayer).visible = false
			_hidden.append(c)
	for lb: Variant in _planets.get("_labels"):
		(lb as Node3D).visible = false
	_player.process_mode = Node.PROCESS_MODE_DISABLED
	ui = TutorUI.new()
	ui.name = "FilmUI"
	ui.set("sky_scale", SKY_SCALE)
	add_child(ui)
	# 算机位
	var sp := _player.global_position
	var hub_c := _planets.global_position
	for k: Array in KEYS:
		var i := int(k[0])
		var kind := str(k[5])
		var eye := Vector3.ZERO
		var look := Vector3.ZERO
		var fov := 62.0
		match kind:
			"spawn":
				# 南口上空 45 米往北看：主城在下半屏、木兰草原悬在正前方（别贴地拍，正前方是斗法场的门）
				var m := _pw(0)
				var back := Vector3(sp.x - m.x, 0.0, sp.z - m.z).normalized()
				eye = sp + back * 30.0 + Vector3.UP * 45.0
				look = m + Vector3.DOWN * 90.0
				fov = 64.0
			"planet":
				var pp := _pw(i)
				var r := float(Planets.PLANETS[i]["r"])
				# 从主城上空那一侧看过去：星球在画面偏左一点，右边留给标注
				var from := (hub_c + Vector3.UP * 260.0 - pp).normalized()
				var side := from.cross(Vector3.UP).normalized()
				eye = pp + from * r * 3.4 + Vector3.UP * r * 0.5
				look = pp - side * r * 0.55
				fov = 58.0
			"back":
				# 收尾回到木兰草原、换个角度、拉远一点，留出顶上的说明
				var pb := _pw(i)
				var rb := float(Planets.PLANETS[i]["r"])
				var fb := (hub_c + Vector3.UP * 40.0 - pb).normalized()
				eye = pb + fb * rb * 5.0 + Vector3.UP * rb * 0.3 + fb.cross(Vector3.UP).normalized() * rb * 1.2
				look = pb + Vector3.DOWN * rb * 0.35
				fov = 60.0
		_eyes.append(eye)
		_looks.append(look)
		_fovs.append(fov)
	_cam.cine_fov = _fovs[0]
	_cam.cine_xf = Transform3D(Basis.looking_at(_looks[0] - _eyes[0], Vector3.UP), _eyes[0])
	_cam.cine_k = 1.0
	_seg = 0
	_t = 0.0
	print("[tutor-film] 开拍，共 %.1f 秒 frame=%d" % [total(), Engine.get_frames_drawn()])


static func total() -> float:
	var s := 0.0
	for k: Array in KEYS:
		s += float(k[1]) + float(k[2])
	return s


func _tick(dt: float) -> void:
	_t += dt
	var k: Array = KEYS[_seg]
	var go := float(k[1])
	var hold := float(k[2])
	var eye := _eyes[_seg]
	var look := _looks[_seg]
	var fov := _fovs[_seg]
	var arrived := _t >= go
	if not arrived and _seg > 0:
		var u := _t / go
		var s := u * u * u * (u * (u * 6.0 - 15.0) + 10.0)      # smootherstep：起落都柔
		var e0 := _eyes[_seg - 1]
		eye = e0.lerp(_eyes[_seg], s) + Vector3.UP * sin(PI * s) * 160.0      # 微微拱起，别从星球之间直线穿
		look = _looks[_seg - 1].lerp(_looks[_seg], s)
		fov = lerpf(_fovs[_seg - 1], _fovs[_seg], s)
	elif arrived:
		# 停留时镜头慢慢往前推一点（不呆板）
		var h := clampf((_t - go) / maxf(hold, 0.01), 0.0, 1.0)
		eye = eye.lerp(look, 0.035 * h)
	_cam.cine_fov = fov
	_cam.cine_xf = Transform3D(Basis.looking_at(look - eye, Vector3.UP), eye)
	_cam.cine_k = 1.0
	# 标注：到了那颗才出气泡；路上只写名字
	var hot := int(k[0]) if (arrived or _t > go * 0.75) and str(k[5]) == "planet" else -1
	# 2026-12-08 用户：「视频上面不要文字描述」—— 只留正在讲的那颗星上的金圈，名字 / 说明都不叠（KEYS 里的字只当注释，写在卡片右边）
	ui.call("set_sky", _marks(hot).filter(func(m: Dictionary) -> bool: return bool(m["hot"])).map(func(m: Dictionary) -> Dictionary:
		m["t"] = ""
		m["s"] = ""
		return m), "", "")
	if _t >= go + hold:
		_seg += 1
		_t = 0.0
		if _seg >= KEYS.size():
			_finish()


func _sub_of(i: int) -> String:
	for k: Array in KEYS:
		if int(k[0]) == i and str(k[5]) == "planet":
			return str(k[4])
	return ""


func _marks(hot: int) -> Array:
	var out: Array = []
	var c3 := _cam.cam
	var vs := get_viewport().get_visible_rect().size
	for i in Planets.PLANETS.size():
		var p3 := _pw(i)
		if c3.is_position_behind(p3):
			continue
		var p := c3.unproject_position(p3)
		if p.x < -120.0 or p.y < -120.0 or p.x > vs.x + 120.0 or p.y > vs.y + 120.0:
			continue
		var e := c3.unproject_position(p3 + c3.global_transform.basis.x * float(Planets.PLANETS[i]["r"]))
		out.append({"p": p, "r": p.distance_to(e), "t": str(Planets.PLANETS[i]["name"]), "s": _sub_of(i), "ok": true, "hot": i == hot})
	return out


func _finish() -> void:
	print("[tutor-film] 拍完")
	set_process(false)
	await get_tree().create_timer(0.2, true, false, true).timeout
	get_tree().quit()
