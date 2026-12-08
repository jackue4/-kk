extends CanvasLayer
## 雷劫：大境界突破前要渡的一关（raid_manager.gd 在经验攒满、要跨大境界时调起）。
## 2026-12-03 演出重做（用户给了一段参考视频：打坐的人身周一股股青白的灵气盘成旋涡、一拍拍往里收，收尾飞出「突破成功」四个金字）：
##   「玩家飞到半空中打坐，镜头正对着突破的玩家，周围有灵气波动，随着突破等级越高，这个特效越强，然后天劫落下……走正常的玩法流程，
##    突破成功后，游戏场景虚化，屏幕出现一个抽奖动画……停留在玩家突破的新等级……有非常小的概率越级突破1级」
## 流程：
##   1. 开场（INTRO 秒）：主角升到半空、盘腿打坐，镜头从身后绕到正面对着他；身周的空间扭起来（qi_vortex.gd，只有空间波动，档位 = realm_to，越高越强），
##      三拍空间波动从外面收到身上（BEATS）；聚完气（GATHER）天色才压暗、劫云在头顶盘成旋涡，镜头绕到身后低机位仰拍
##   2. 渡劫：一道道天雷劈下来。每道雷来之前屏幕上亮出一个「挡」字圆钮，外圈一道红环往里收，
##      收到底之前点它（触屏点圆钮 / 鼠标点 / 键盘按攻击键）就挡下这道雷；收到最后四成才点 = 完美。
##      连着挡算连击；没点到，雷就劈在身上（掉气血、断连击）。失误超过「劫数」就渡劫失败。
##   3. 收尾：失败 —— 被最后一道雷劈落。成功 —— 劫云散开、灵气往外一荡、镜头绕回正面，「渡劫成功」四个金字从身上飞出来；
##      REEL_AT 秒后场景虚化、转「破境定阶」转轮（break_reel.gd）：所有等级飞快地转、越来越慢、朝「越级」那格蹭过去又滑回来，停在新等级上。
##      LEAP_P 的概率真的越级（多升一层，leap = true，调用方在 finished 里读）。转轮收场、场景淡回来的那一刻才发 finished（调用方这时真正突破，
##      升阶特效正好在画面回来时放），人落回地面。
## 段位越高越难、越花（realm_to = 要突破到的境界下标 1~7）：
##   · 雷的道数 = 2 + 段位（3~9 道），红环收得更快、间隔更短；化神起会两道一起来；炼虚起最后一道是要连点三下的巨雷
##   · 雷色：筑基 青白 / 结丹 金 / 元婴 紫 / 化神 赤 / 炼虚 五行轮换 / 合体 幽紫 / 大乘 紫金
##   · 元婴起（「元婴之后」）：身后升起一尊半透明的化身法相（越高越大）、头顶劫云更大并多出天环异象，
##     每道雷都带空间波动和空间破碎，破碎的范围随段位扩大（合体、大乘铺满全屏）
## 期间主角停止处理（不吃别的输入、不被打），镜头由这里接管；结束后还原。时间按真实时间走。
## 故意不写 class_name：用 preload 引用。

signal finished(success: bool, perfect: int, total: int)

const VK := preload("res://scripts/vivid/vk.gd")          # 2026-12-08 界面换「晴空漫画」（_tasks/vivid/STYLE.md）
const OKit := preload("res://scripts/vivid/overlay_kit.gd")
const Sfx := preload("res://scripts/sfx.gd")

const QiVortex := preload("res://scripts/qi_vortex.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const BreakReel := preload("res://scripts/break_reel.gd")

const INTRO := 4.4
const GATHER := 3.1       # 开场的前这么多秒是「升空打坐 + 聚气」，之后劫云才压上来
const BEATS: Array[float] = [1.3, 1.95, 2.6]      # 聚气的三拍（一拍比一拍重）
const OUTRO := 2.4        # 失败 / 旁观的收尾
const REEL_AT := 1.25     # 渡劫成功后这么久，定阶转轮出场
const EXIT := 0.95        # 转轮收场后人落回地面、镜头绕回身后交还
const LEAP_P := 0.03      # 越级突破（多升一层）的概率
const PLAY_A := 0.325     # 渡劫机位：在身后偏右这么多弧度
const PLAY_R := 10.02
## 盘腿打坐的关节转角（和 hub_hall.gd 的 _sit 一样）
const SIT := {"leg_l": Vector3(1.45, 0.0, -0.62), "shin_l": Vector3(-2.25, 0.0, 0.0), "leg_r": Vector3(1.45, 0.0, 0.62), "shin_r": Vector3(-2.25, 0.0, 0.0),
		"arm_l": Vector3(0.55, 0.0, -0.22), "fore_l": Vector3(0.75, 0.0, 0.0), "arm_r": Vector3(0.55, 0.0, 0.22), "fore_r": Vector3(0.75, 0.0, 0.0)}
const BTN_R := 62.0
const NAMES := ["", "三九雷劫", "金丹雷劫", "紫霄雷劫", "焚天火劫", "五行雷劫", "裂空雷劫", "九天紫金雷劫"]
const COLS: Array[Color] = [Color.WHITE, Color(0.72, 0.9, 1.0), Color(1.0, 0.84, 0.4), Color(0.72, 0.45, 1.0),
		Color(1.0, 0.42, 0.2), Color(0.4, 1.0, 0.6), Color(0.55, 0.32, 0.98), Color(1.0, 0.86, 0.5)]
const FIVE: Array[Color] = [Color(1.0, 0.86, 0.4), Color(0.25, 1.0, 0.45), Color(0.25, 0.55, 1.0), Color(1.0, 0.28, 0.15), Color(0.85, 0.62, 0.3)]

## 有雷劫在进行（main.gd 据此让触屏层让出触摸）
static var running := false

var player: Player
var cam: CameraRig
var realm_to := 1
## 联机：net_cb = 把「开始 / 每道雷 / 结束」报出去的回调（渡劫的人填）；
## spectate = 旁观模式（别人在渡劫，这里只在他的木偶 subject 头上放表现：不接管镜头、不出界面、不吃输入，雷按网络事件落）
var net_cb := Callable()
var spectate := false
var subject: Node3D = null
var demo_auto := -1.0     # >= 0：自检用，自动点，每道雷有这么大的概率点中
var demo_leap := -1       # 自检用：0 = 一定不越级，1 = 一定越级；-1 = 按 LEAP_P 掷（命令行 --force-leap 也是一定越级）
var leap := false         # 这次越级了（多升一层）：成功时在 finished 发出之前定好，调用方在回调里读
var storm := 0.0          # 0~1：天色该压多暗（raid_manager.gd 读）

var _t := 0.0
var _phase := 0           # 0 开场 1 渡劫 2 收尾 3 定阶转轮 4 转轮收场后落地
var _t2 := 0.0
var _t3 := 0.0
var _qi: Node3D           # 身周的空间波动（qi_vortex.gd）
var _qi_p := 0.0
var _flare := 0.0         # 挡下一道雷：旋涡鼓一下
var _line := 0.3          # 身上的描边要多亮
var _line_k := 0.0
var _line_set := 0.0
var dim_k := 1.0          # 雷劫自己把画面上半压暗多少（主城的天不会变色）；大世界那边天色自己会压，raid_manager 调小
var _beat := 0
var _storm_on := false
var _reel: CanvasLayer    # 定阶转轮（break_reel.gd）
var _sit_k := 0.0
var _pose0 := {}          # 打坐前各关节的转角
var _hero_y := 0.0
var _cloth_on := true
var _sched: Array = []    # {at, win, taps, pos}
var _next := 0
var _live: Array = []     # {pos, t, win, left, taps, idx}
var _total := 0
var _done := 0
var _combo := 0
var _best := 0
var _perfect := 0
var _missed := 0
var _allow := 1
var _success := false
var _emitted := false
var _root: Control
var _base := Vector3.ZERO
var _yaw0 := 0.0
var _cloud: MeshInstance3D
var _ring: MeshInstance3D
var _avatar: Node3D
var _msg := ""
var _msg_t := 0.0
var _msg_col := Color.WHITE
var _amb := 0.0
var _old_mouse := Input.MOUSE_MODE_VISIBLE
var _old_r := 0.95
var _last_tap := 0


func _ready() -> void:
	layer = 30
	if subject == null:
		subject = player
	if spectate:
		_ready_spectate()
		return
	running = true
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.draw.connect(_draw)
	add_child(_root)
	_base = player.global_position
	_yaw0 = cam.yaw
	player.velocity = Vector3.ZERO
	player.process_mode = Node.PROCESS_MODE_DISABLED
	_old_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_old_r = cam.impact_r
	# 空间破碎的范围：元婴起逐级扩大
	cam.impact_r = 0.95 if realm_to < 3 else 1.1 + 0.35 * float(realm_to - 3)
	_build_schedule()
	var col := _col(0)
	# 头顶的劫云旋涡（元婴起更大，外面再套一圈天环）
	var big := realm_to >= 3
	_cloud = Vfx.halo_disc(col, 1.0, 1.0 if realm_to == 5 else 0.0)
	if big:
		_ring = Vfx.halo_disc(Color.WHITE.lerp(col, 0.5), 1.0, 1.0 if realm_to >= 5 else 0.0)
	_lift_wave()
	Sfx.play("ascend", -3.0, 0.5)
	player.face_now(_yaw0)      # 背对原来的跟随镜头：开场镜头绕到正面，渡劫时回到身后
	_pose_init()
	_spawn_qi()
	if net_cb.is_valid():
		net_cb.call(0, realm_to, 0)


## 旁观：只建劫云（和天环），其余靠网络事件
func _ready_spectate() -> void:
	_base = subject.global_position
	_total = 99
	var col := _col(0)
	_cloud = Vfx.halo_disc(col, 1.0, 1.0 if realm_to == 5 else 0.0)
	if realm_to >= 3:
		_ring = Vfx.halo_disc(Color.WHITE.lerp(col, 0.5), 1.0, 1.0 if realm_to >= 5 else 0.0)
	_lift_wave()
	_spawn_qi()


## 旁观：渡劫的人那边落了一道雷（bits：位 0 挡下 · 位 1 完美 · 位 2 巨雷）
func remote_bolt(idx: int, bits: int) -> void:
	if is_instance_valid(subject):
		_bolt_fx(idx, (bits & 1) != 0, (bits & 2) != 0, (bits & 4) != 0)
		_done += 1


## 旁观：渡劫的人那边结束了
func remote_finish(ok: bool) -> void:
	if _phase < 2 and is_instance_valid(subject):
		_finish(ok)


func _exit_tree() -> void:
	if not spectate:
		running = false
	for n: Variant in [_cloud, _ring, _avatar, _qi]:
		if n != null and is_instance_valid(n):
			(n as Node).queue_free()


# ---------- 空间波动 / 打坐 ----------

## 起身离地：脚下一圈空间波动荡开（2026-12-03 晚：原来是 Vfx.takeoff_burst 的彩丝 —— 用户只要空间波动）
func _lift_wave() -> void:
	if QiFx.ok():
		QiFx.wave(_base + Vector3(0.0, 0.15, 0.0), 5.0 + 0.8 * float(realm_to), Color.WHITE.lerp(_col(0), 0.4), 0.7, false, 0.07)

func _spawn_qi() -> void:
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return
	var q := QiVortex.new()
	q.set("tier", realm_to)
	q.set("tint", _col(0))
	q.set("lite", Vfx.lite)
	Vfx.root.add_child(q)
	_qi = q


## 旋涡跟着人、浓淡按阶段走：开场聚起来 → 渡劫时收一点（雷要看得清）、挡下一道鼓一下 → 成功往外一荡 → 落地散掉
func _tick_qi(dt: float) -> void:
	if _qi == null or not is_instance_valid(_qi):
		return
	_flare = maxf(_flare - dt * 1.4, 0.0)
	var want := 0.0
	match _phase:
		0:
			want = smoothstep(0.45, 1.9, _t)
		1:
			want = 0.62 + _flare
		2:
			want = 1.3 if _success else 0.0
		3:
			want = 0.9
	_qi_p = lerpf(_qi_p, want, 1.0 - exp(-(5.0 if want > _qi_p else 2.6) * dt))
	_qi.global_position = subject.global_position + Vector3(0.0, 0.22, 0.0)
	_qi.set("power", _qi_p)
	_qi.call("tick", dt)
	# 身上一圈雷色的描边（整身发光会把人染成一片白，看不清是谁）：聚气时一拍比一拍亮，落地时收掉
	var want_line := _line if _phase < 2 or (_success and _phase < 4) else 0.0
	_line_k = move_toward(_line_k, want_line, dt * 2.5)
	var hero: Variant = subject.get("hero")
	if is_instance_valid(hero) and hero.has_method("set_outline") and absf(_line_k - _line_set) > 0.01:
		_line_set = _line_k
		hero.call("set_outline", _line_k, Color.WHITE.lerp(_col(0), 0.55))
	# 聚气的三拍
	while _phase == 0 and _beat < BEATS.size() and _t >= BEATS[_beat]:
		_qi.call("pulse", 0.4 + 0.3 * float(_beat), true)
		_line = 0.45 + 0.27 * float(_beat)
		if not spectate:
			Sfx.play("ascend", -13.0 + 3.0 * float(_beat), 0.72 + 0.14 * float(_beat))
			cam.add_trauma(0.05 + 0.03 * float(_beat) + 0.01 * float(realm_to))
		_beat += 1


func _line_off() -> void:
	var hero: Variant = subject.get("hero") if is_instance_valid(subject) else null
	if is_instance_valid(hero) and hero.has_method("set_outline") and _line_set > 0.0:
		hero.call("set_outline", 0.0, _col(0))
	_line_set = 0.0


func _pose_init() -> void:
	var hero: Node3D = player.hero
	if hero == null:
		return
	# 升小境界的那一下整身发光可能正亮着，主角一停就定在那儿（大世界里连升几层再起劫：打坐的人是一片白）——先收掉
	if hero.has_method("set_glow"):
		hero.call("set_glow", 0.0, Color.WHITE)
	for _i in 3:
		hero.call("animate", 0.1, 0.0, 0.0, false, false)
	for key: String in SIT.keys():
		var n := hero.get(key) as Node3D
		if n != null:
			_pose0[key] = n.rotation
	_hero_y = hero.position.y
	var cloth: Variant = hero.get("cloth")
	if is_instance_valid(cloth):
		_cloth_on = bool(cloth.visible)


## k = 0 站着 … 1 盘腿坐好。主角这会儿是停掉的（process_mode），蒙皮模型的骨骼要这里替它摆一遍
func _pose_apply(k: float, dt: float) -> void:
	var hero: Node3D = player.hero
	if hero == null or _pose0.is_empty():
		return
	var e := k * k * (3.0 - 2.0 * k)
	for key: String in _pose0.keys():
		var n := hero.get(key) as Node3D
		if n != null:
			n.rotation = (_pose0[key] as Vector3).lerp(SIT[key], e)
	hero.position.y = _hero_y - 0.42 * e
	var cloth: Variant = hero.get("cloth")
	if is_instance_valid(cloth):
		cloth.visible = _cloth_on and e < 0.5
	var skin: Variant = hero.get("skin")
	if is_instance_valid(skin):
		skin.call("_body_tick", dt)


func _col(i: int) -> Color:
	return FIVE[i % 5] if realm_to == 5 else COLS[realm_to]


func _sky() -> Vector3:
	return _base + Vector3(0.0, 34.0 + 3.0 * float(realm_to), 0.0)


func _pc() -> Vector3:
	return subject.global_position + Vector3(0.0, 0.95, 0.0)


func _build_schedule() -> void:
	var r := realm_to
	var n := 2 + r
	var k := float(r - 1) / 6.0
	var win := lerpf(1.3, 0.66, k)
	var gap := lerpf(1.2, 0.6, k)
	var t := INTRO + 0.3
	var last_pos := Vector2(0.5, 0.45)
	for i in n:
		var last := i == n - 1
		var taps := 3 if last and r >= 5 else 1
		last_pos = _rand_pos(last_pos)
		_sched.append({"at": t, "win": win * (1.8 if taps > 1 else 1.0), "taps": taps, "pos": last_pos})
		if r >= 4 and i % 3 == 1 and not last:
			# 化神起：双雷，几乎同时落下
			last_pos = _rand_pos(last_pos)
			_sched.append({"at": t + 0.14, "win": win, "taps": 1, "pos": last_pos})
		t += gap
	_total = _sched.size()
	_allow = maxi(1, int(floorf(float(n) / 3.0)))


## 圆钮的位置（屏幕比例）：避开四周的界面，和上一个隔开一点
func _rand_pos(prev: Vector2) -> Vector2:
	var p := prev
	for _i in 12:
		p = Vector2(randf_range(0.24, 0.76), randf_range(0.26, 0.66))
		if p.distance_to(prev) > 0.2:
			break
	return p


# ---------- 输入 ----------

func _input(e: InputEvent) -> void:
	if spectate or _phase != 1:
		return
	var hit := -1
	if e is InputEventScreenTouch and (e as InputEventScreenTouch).pressed:
		hit = _target_at((e as InputEventScreenTouch).position)
	elif e is InputEventMouseButton and (e as InputEventMouseButton).pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		hit = _target_at((e as InputEventMouseButton).position)
	elif (e.is_action_pressed("attack") or e.is_action_pressed("jump")) and not e.is_echo():
		hit = 0 if not _live.is_empty() else -1   # 键盘：挡最早落下的那一道
	else:
		return
	get_viewport().set_input_as_handled()
	var now := Time.get_ticks_msec()
	if hit >= 0 and now - _last_tap > 45:   # 鼠标模拟触摸时同一下会来两个事件
		_last_tap = now
		_tap(hit)


func _target_at(pos: Vector2) -> int:
	var vs := _root.size
	var best := -1
	var bd := BTN_R * 1.35
	for i in _live.size():
		var d := pos.distance_to((_live[i]["pos"] as Vector2) * vs)
		if d < bd:
			bd = d
			best = i
	return best


func _tap(i: int) -> void:
	var b: Dictionary = _live[i]
	b["left"] = int(b["left"]) - 1
	var to := _pc() + Vector3.UP * 1.6
	if int(b["left"]) > 0:
		# 巨雷：还要再点
		Vfx.blade_clash(to, Vector3.UP, 0.7)
		Sfx.play("block", -4.0, 1.2)
		cam.add_trauma(0.15)
		return
	var perfect := float(b["t"]) >= float(b["win"]) * 0.6
	_live.remove_at(i)
	_resolve(int(b["idx"]), true, perfect, int(b["taps"]) > 1)


# ---------- 每道雷的结算 ----------

func _resolve(idx: int, blocked: bool, perfect: bool, giant: bool) -> void:
	_done += 1
	if net_cb.is_valid():
		net_cb.call(1, idx, (1 if blocked else 0) | (2 if perfect else 0) | (4 if giant else 0))
	_bolt_fx(idx, blocked, perfect, giant)
	if blocked:
		_combo += 1
		_flare = 0.45
		_best = maxi(_best, _combo)
		if perfect:
			_perfect += 1
		_say("完美" if perfect else "抵挡", VK.LIME if perfect else VK.WHITE)
	else:
		_combo = 0
		_missed += 1
		player.melee.hp = maxf(player.melee.hp - 14.0, 5.0)
		_say("失误", VK.RED)
		if _missed > _allow:
			_finish(false)
			return
	if _done >= _total and _phase == 1:
		_finish(true)


## 一道雷的表现（渡劫的人和旁观的人都走这里；镜头的震动 / 破碎只给渡劫的人自己）
func _bolt_fx(idx: int, blocked: bool, perfect: bool, giant: bool) -> void:
	var r := realm_to
	var col := _col(idx)
	var edge := Color.WHITE.lerp(col, 0.4)
	var from := _sky() + Vector3(randf_range(-6.0, 6.0), 0.0, randf_range(-6.0, 6.0))
	var pc := _pc()
	var w := (0.2 + 0.035 * float(r)) * (1.8 if giant else 1.0)
	if blocked:
		var to := pc + Vector3.UP * 1.6
		Vfx.lightning(from, to, col, w, 0.3, 10)
		Vfx.lightning(from + Vector3(2.0, 0.0, -1.5), to, edge, w * 0.4, 0.24, 8)
		Vfx.shockwave(to, Vector3.UP, edge, 1.4 + 0.3 * float(r))
		Vfx.blade_clash(to, Vector3.UP, 1.0)
		Vfx.line_sparks(to, Vector3.UP, edge, 10 + 2 * r, 16.0, 170.0, 0.4)
		Vfx.flash_light(to, col, 2.5, 12.0, 0.25)
		if perfect:
			Vfx.glint(to, edge, 2.4)
		if not spectate:
			Sfx.play("perfect" if perfect else "block", -2.0, 1.0 + 0.04 * float(_combo))
			Sfx.play("slam", -7.0, 1.3)
			cam.add_trauma(0.25 + 0.04 * float(r))
		subject.get("hero").set_flash(0.6)
		if r >= 3:
			# 元婴起：挡下来的一瞬间，空间跟着一荡、碎一下
			Vfx.warp_pos = to
			Vfx.warp_k = maxf(Vfx.warp_k, (0.014 + 0.005 * float(r)) * (1.6 if giant else 1.0))
			if not spectate:
				cam.impact((0.3 + 0.06 * float(r)) * (1.5 if giant else 1.0))
			if is_instance_valid(_avatar):
				_avatar_pulse()
	else:
		Vfx.lightning(from, pc, col, w * 1.2, 0.34, 10)
		Vfx.thunder(pc, col, 1.0 + 0.15 * float(r))
		Vfx.fire_explode(pc, Vector3.DOWN, true)
		if not spectate:
			Sfx.play("hit_heavy", 0.0, 0.8)
			cam.add_trauma(0.6)
			cam.impact(0.5 if r < 3 else 0.8)
		subject.get("hero").set_flash(1.0)


func _say(s: String, c: Color) -> void:
	_msg = s
	_msg_col = c
	_msg_t = 0.7


func _finish(ok: bool) -> void:
	_phase = 2
	_t2 = 0.0
	_success = ok
	_live.clear()
	if net_cb.is_valid():
		net_cb.call(2, 1 if ok else 0, 0)
	var pc := _pc()
	var col := _col(0)
	if ok and not spectate:
		leap = realm_to < 7 and ((randf() < LEAP_P) if demo_leap < 0 else demo_leap > 0)
		if realm_to < 7 and OS.get_cmdline_user_args().has("--force-leap"):
			leap = true
	if ok and _qi != null and is_instance_valid(_qi):
		_qi.call("pulse", 1.0, false)      # 灵气往外一荡
	if ok:
		# 元婴成功后马上接结婴过场，这里的通用破境闪光会盖住开场的乌云
		# 2026-12-03 晚：原来这里是天环 + Vfx.breakthrough（彩丝 / 细环 / 星芒）—— 用户只要空间波动：
		# 身上鼓出一个扭曲画面的气罩 + 几层往外荡的波动，全屏再跟着一荡
		if not (realm_to == 3 and not spectate):
			QiFx.swell(pc, Color.WHITE.lerp(col, 0.5), 0.8 + 0.1 * float(realm_to))
			if QiFx.ok():
				QiFx.wave(pc + Vector3(0.0, 1.4, 0.0), 6.0 + 1.5 * float(realm_to), Color.WHITE.lerp(col, 0.4), 0.8, false, 0.07, 0.08, 0.4 if Vfx.lite else 0.7)
			Vfx.warp_pos = pc
			Vfx.warp_k = 0.022 + 0.008 * float(realm_to)
			if not spectate:
				Sfx.play("ascend", 0.0, 0.9)
				if realm_to >= 3:
					cam.impact(1.0)
	else:
		Vfx.thunder(pc, col, 2.0)
		if not spectate:
			Sfx.play("slam", 0.0, 0.6)
			cam.impact(0.9)


# ---------- 化身法相（元婴起） ----------

func _avatar_scale() -> float:
	return 2.6 + 0.9 * float(realm_to - 3)


func _spawn_avatar() -> void:
	var col := _col(0)
	_avatar = Vfx._ghost_node(subject.get("visual"), Color.WHITE.lerp(col, 0.65), 0.0, subject.global_position)
	_avatar.scale = Vector3.ONE * 0.6
	var s := _avatar_scale()
	var tw := _avatar.create_tween().set_parallel(true)
	tw.tween_property(_avatar, "scale", Vector3.ONE * s, 0.9).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_avatar.get_meta("mat"), "albedo_color:a", 0.3, 0.6)
	Vfx.sky_ring(subject.global_position + Vector3.UP * 1.0, col, 3.0 * s, 0.8, 0.0)
	if not spectate:
		Sfx.play("ascend", -5.0, 0.7)


func _avatar_pulse() -> void:
	var m: StandardMaterial3D = _avatar.get_meta("mat")
	m.albedo_color.a = 0.6
	var tw := _avatar.create_tween()
	tw.tween_property(m, "albedo_color:a", 0.3, 0.3)


# ---------- 每帧 ----------

func _process(delta: float) -> void:
	var dt := minf(delta / maxf(Engine.time_scale, 0.05), 0.05)
	_t += dt
	_msg_t -= dt
	var r := realm_to
	var col := _col(_done)
	if not is_instance_valid(subject):
		queue_free()      # 旁观的那个人掉线了
		return
	# 主角托到半空（元婴起托得更高）、盘腿坐下；旁观时对方的位置本来就是同步过来的，不用管
	var lift := (4.0 + 0.6 * float(r)) * smoothstep(0.0, 1.5, _t)
	var sit := 1.0 if _t > 0.4 else 0.0
	if _phase >= 2:
		_t2 += dt
		if not _success:
			lift *= 1.0 - smoothstep(0.0, 0.5, _t2)
			sit = 0.0
		elif spectate:
			if _t2 > OUTRO - 0.6:
				lift *= 1.0 - smoothstep(OUTRO - 0.6, OUTRO, _t2)
		elif _phase == 4:
			lift *= 1.0 - smoothstep(0.0, EXIT, _t3)
			sit = 0.0
	if not spectate:
		_sit_k = move_toward(_sit_k, sit, dt / 0.6)
		player.global_position = _base + Vector3.UP * (lift + sin(_t * 1.5) * 0.07 * _sit_k)
		_pose_apply(_sit_k, dt)
		storm = smoothstep(GATHER - 0.3, GATHER + 1.0, _t) if _phase < 2 else 1.0 - smoothstep(0.3, OUTRO, _t2)
		if not _storm_on and _t >= GATHER - 0.1:
			# 聚完气，劫云压上来
			_storm_on = true
			Sfx.play("slam", -6.0, 0.6)
			cam.add_trauma(0.18)
	_tick_qi(dt)
	# 劫云：聚完气才盘出来，越转越大；收尾时散开
	var cr := (10.0 + 3.0 * float(r)) * smoothstep(GATHER - 0.5, INTRO + 0.5, _t)
	var ca := 0.9
	if _phase == 2:
		cr *= 1.0 + _t2 * (0.9 if _success else 0.2)
		ca = 0.9 * (1.0 - smoothstep(0.2, 1.6, _t2))
	_place_disc(_cloud, _sky(), cr, ca, _t * (0.9 + 0.15 * float(r)))
	if _ring != null:
		_place_disc(_ring, _sky() - Vector3.UP * 5.0, cr * 1.7, ca * 0.6, -_t * 0.5)
	if r >= 3 and _avatar == null and _t >= GATHER + 0.5:
		_spawn_avatar()
	if is_instance_valid(_avatar):
		_avatar.global_position = subject.global_position - Basis(Vector3.UP, _yaw0) * Vector3(0.0, 0.0, -0.4 * _avatar_scale())
		if _phase == 2 and _t2 > 0.3 and _success:
			# 成功：法相缩回本体
			_avatar.scale = _avatar.scale.lerp(Vector3.ONE, 1.0 - exp(-6.0 * dt))
			(_avatar.get_meta("mat") as StandardMaterial3D).albedo_color.a = 0.3 * (1.0 - smoothstep(0.3, 1.4, _t2))
	# 云里的闷雷
	_amb -= dt
	if _amb <= 0.0 and _phase < 2 and _t > GATHER + 0.3:
		_amb = randf_range(0.12, 0.4) / (1.0 + 0.15 * float(r))
		var a := randf() * TAU
		var p0 := _sky() + Vector3(cos(a), 0.0, sin(a)) * cr * randf_range(0.2, 0.9)
		var p1 := p0 + Vector3(randf_range(-6.0, 6.0), randf_range(-5.0, -1.0), randf_range(-6.0, 6.0))
		Vfx.lightning(p0, p1, Color.WHITE.lerp(col, 0.6), 0.07, 0.14, 5)
		if r >= 3 and randf() < 0.25:
			Vfx.warp_pos = p1
			Vfx.warp_k = maxf(Vfx.warp_k, 0.006 + 0.002 * float(r))
	if spectate:
		# 旁观：没有镜头、界面和出雷的时间表；结束后收尾完就走，太久没消息（对方那边出了岔子）也走
		if _phase == 0 and _t >= INTRO:
			_phase = 1
		if (_phase == 2 and _t2 >= OUTRO) or _t > 90.0:
			_line_off()
			queue_free()
		return
	_tick_cam(dt)
	match _phase:
		0:
			if _t >= INTRO:
				_phase = 1
		1:
			_tick_bolts(dt)
		2:
			if _success:
				if _t2 >= REEL_AT:
					_start_reel()
			else:
				if not _emitted and _t2 >= 0.55:
					_emitted = true
					finished.emit(_success, _perfect, _total)
				if _t2 >= OUTRO:
					_end()
		4:
			_t3 += dt
			if _t3 >= EXIT:
				_end()
	_root.queue_redraw()


# ---------- 定阶转轮 ----------

func _start_reel() -> void:
	_phase = 3
	var rl := BreakReel.new()
	rl.set("realm_to", realm_to)
	rl.set("leap", leap)
	rl.set("perfect", _perfect)
	rl.set("total", _total)
	rl.set("best", _best)
	rl.set("cam", cam)
	rl.connect("closing", _on_reel_closing)
	rl.connect("done", _on_reel_done)
	add_child(rl)
	_reel = rl


## 转轮开始淡出、场景要回来了：这时才真正突破（调用方换境界，升阶特效正好在画面回来时放）
func _on_reel_closing() -> void:
	if _emitted:
		return
	_emitted = true
	if leap:
		# 越级：再鼓一次更大的气罩、空间荡得更远（2026-12-03 晚：原来是天上金环 + 彩丝，用户只要空间波动）
		var gold := Color(1.0, 0.84, 0.42)
		var pc := _pc()
		QiFx.swell(pc, gold, 1.3 + 0.15 * float(realm_to))
		if QiFx.ok():
			QiFx.wave(pc - Vector3(0.0, 1.2, 0.0), (12.0 + float(realm_to)) if Vfx.lite else (18.0 + 3.0 * float(realm_to)), gold, 1.1, false, 0.09, 0.15,
					0.4 if Vfx.lite else 0.8)
		Vfx.warp_pos = pc
		Vfx.warp_k = 0.05 + 0.008 * float(realm_to)
		cam.add_trauma(0.45)
	finished.emit(true, _perfect, _total)


func _on_reel_done() -> void:
	if is_instance_valid(_reel):
		_reel.queue_free()
	_reel = null
	if realm_to == 3:
		_end()      # 元婴：人放回地面，镜头马上交给结婴过场
		return
	_phase = 4
	_t3 = 0.0


func _place_disc(d: MeshInstance3D, pos: Vector3, rad: float, alpha: float, spin: float) -> void:
	if d == null:
		return
	Vfx.orient_disc(d, pos, Vector3.DOWN, maxf(rad, 0.01))
	var m := d.material_override as ShaderMaterial
	m.set_shader_parameter("open", 1.0)
	m.set_shader_parameter("alpha", alpha)
	m.set_shader_parameter("spin", spin)


func _tick_bolts(dt: float) -> void:
	while _next < _sched.size() and _t >= float(_sched[_next]["at"]):
		var s: Dictionary = _sched[_next]
		_live.append({"pos": s["pos"], "t": 0.0, "win": s["win"], "left": s["taps"], "taps": s["taps"], "idx": _next,
				"auto": demo_auto >= 0.0 and randf() < demo_auto})
		_next += 1
		Sfx.play("swing_heavy", -8.0, 0.5)
		# 雷落之前，云里先亮一下
		Vfx.glint(_sky() + Vector3(randf_range(-5.0, 5.0), -1.0, randf_range(-5.0, 5.0)), _col(_next), 3.0)
	var i := 0
	while i < _live.size():
		var b: Dictionary = _live[i]
		b["t"] = float(b["t"]) + dt
		var win: float = b["win"]
		if bool(b["auto"]) and float(b["t"]) >= win * (0.72 if int(b["taps"]) == 1 else 0.3 + 0.2 * float(int(b["taps"]) - int(b["left"]))):
			_tap(i)
			if _phase != 1:
				return
			continue
		if float(b["t"]) >= win:
			_live.remove_at(i)
			_resolve(int(b["idx"]), false, false, int(b["taps"]) > 1)
			if _phase != 1:
				return
			continue
		i += 1


## 机位用「绕着人的极坐标」写：a = 从身后（原来跟随镜头那边）往右绕过去的角度（PI = 正面）、rad 多远、h 比人的胸口高多少
func _orbit(pc: Vector3, a: float, rad: float, h: float) -> Vector3:
	var back := Basis(Vector3.UP, _yaw0) * Vector3(0.0, 0.0, 1.0)
	var side := Basis(Vector3.UP, _yaw0) * Vector3(1.0, 0.0, 0.0)
	return pc + (back * cos(a) + side * sin(a)) * rad + Vector3.UP * h


## 正面机位离人多远：旋涡越大（档位越高）站得越远，整圈灵气都要进画
func _front_r() -> float:
	return 5.0 + 0.62 * lerpf(3.6, 6.6, clampf(float(realm_to - 1) / 6.0, 0.0, 1.0))


## 运镜：开场从身后绕到正面、对着打坐的人慢慢推近（聚气）→ 劫云压上来时继续绕到身后低机位仰拍（主角在画面下方、劫云在上方）
## → 渡劫 → 成功：绕回正面（转轮在这个画面上虚化）/ 失败：拉远
func _tick_cam(dt: float) -> void:
	var pc := _pc()
	var fr := _front_r()
	var fh := 2.1 + 0.2 * float(realm_to)
	var a := PLAY_A
	var rad := PLAY_R
	var h := -1.6
	var look_h := 5.5
	var fov := 68.0
	var k := 1.0
	if _phase == 0:
		if _t < 1.5:
			var e := smoothstep(0.0, 1.5, _t)
			a = lerpf(0.0, PI, e)
			rad = lerpf(7.5, fr * 1.12, e)
			h = lerpf(1.6, fh + 0.4, e)
			look_h = lerpf(0.6, 0.25, e)
			fov = lerpf(60.0, 46.0, e)
		elif _t < GATHER:
			var e2 := (_t - 1.5) / (GATHER - 1.5)
			a = PI + 0.1 * sin(e2 * PI)
			rad = lerpf(fr * 1.12, fr * 0.95, e2)
			h = lerpf(fh + 0.4, fh, e2)
			look_h = 0.25
			fov = lerpf(46.0, 44.0, e2)
		else:
			var e3 := smoothstep(GATHER, INTRO, _t)
			a = lerpf(PI, TAU + PLAY_A, e3)
			rad = lerpf(fr * 0.95, PLAY_R, e3)
			h = lerpf(fh, -1.6, e3)
			look_h = lerpf(0.25, 5.5, e3 * e3)
			fov = lerpf(44.0, 68.0, e3)
		k = smoothstep(0.0, 0.4, _t)
	elif _phase == 1:
		a = PLAY_A + sin(_t * 0.35) * 0.06
	elif _success and not spectate:
		var e4 := smoothstep(0.0, 1.0, _t2)
		a = lerpf(PLAY_A, PI, e4)
		rad = lerpf(PLAY_R, fr, e4) - 0.5 * smoothstep(1.0, 6.0, _t2)
		h = lerpf(-1.6, fh, e4)
		look_h = lerpf(5.5, 0.3, e4)
		fov = lerpf(68.0, 46.0, e4)
		if _phase == 4:
			# 落地：从正面绕回身后（跟随镜头就在那边），绕过去了再交还，不从人身上穿过去
			var e5 := smoothstep(0.0, EXIT * 0.85, _t3)
			a = lerpf(PI, TAU, e5)
			rad = lerpf(rad, 7.5, e5)
			h = lerpf(fh, 1.8, e5)
			look_h = lerpf(0.3, 0.6, e5)
			fov = lerpf(46.0, 60.0, e5)
			k = 1.0 - smoothstep(EXIT * 0.55, EXIT, _t3)
	else:
		var u2 := clampf(_t2 / OUTRO, 0.0, 1.0)
		rad = PLAY_R + 3.0 * u2
		look_h = lerpf(5.5, 0.0, smoothstep(0.0, 0.5, u2))
		k = 1.0 - smoothstep(OUTRO - 0.5, OUTRO, _t2)
	var eye := _orbit(pc, a, rad, h)
	var f := pc + Vector3.UP * look_h - eye
	cam.cine_xf = Transform3D(Basis.looking_at(f, Vector3.UP), eye)
	cam.cine_fov = fov
	cam.cine_k = k
	if dt > 0.0 and _phase == 1:
		cam.add_trauma(0.004 * float(realm_to))


func _end() -> void:
	cam.cine_k = 0.0
	cam.impact_r = _old_r
	player.global_position = _base + Vector3.UP * 0.05
	player.velocity = Vector3.ZERO
	_line_off()
	_sit_k = 0.0
	_pose_apply(0.0, 0.016)
	if is_instance_valid(_reel):
		_reel.queue_free()
	player.process_mode = Node.PROCESS_MODE_INHERIT
	Input.mouse_mode = _old_mouse
	# 人已经放回地面，再把镜头交给结婴过场（set_realm 时雷劫还没结束，那边会先跳过）
	if _success and realm_to == 3 and not spectate:
		player._start_yuan_cine()
	queue_free()


# ---------- 界面 ----------
## 2026-12-08 换成「晴空漫画」（局内暗底那一套：压在 3D 画面上的字 = 白字墨描边、深色斜切片）：
##   顶上一枚墨色斜签写劫名（左边一道劫色竖条、右边粉 / 黄绿两道斜块、底下英文小字），下面一排斜切小块是劫数（还剩的粉色、丢掉的空框）；
##   「挡」= 白色圆钮（墨描边 + 硬投影，进了完美区整个变黄绿），外圈往里收的环粉色 → 进完美区变黄绿；
##   判定字（完美 / 抵挡 / 失误）从大砸下来带描边残影；连击 = 大号斜体数字 + 粉色「COMBO」签；
##   成功：「渡劫成功」四个黄字从人身上飞出来排成弧（黄绿残影）；失败：红字逐个砸下 + 墨签写「修为倒退，稳固后再来」。
func _draw() -> void:
	var vs := _root.size
	var tf := VK.title()
	var bf := VK.body()
	var k := vs.y / 720.0
	# 劫云压上来：画面上半压一层暗青（不闪，跟着 storm 慢慢进出）
	var dk := storm * dim_k
	if dk > 0.01:
		var c0 := Color(0.04, 0.05, 0.12, 0.52 * dk)
		var c1 := Color(0.04, 0.05, 0.12, 0.1 * dk)
		_root.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(vs.x, 0.0), Vector2(vs.x, vs.y), Vector2(0.0, vs.y)]), PackedColorArray([c0, c0, c1, c1]))
	# 顶上：劫名 · 第几道 · 劫数（还能失误几次）
	var title: String = "%s　第 %d / %d 道" % [NAMES[realm_to], mini(_done + (0 if _live.is_empty() else 1), _total), _total] if _phase > 0 else NAMES[realm_to]
	var ta := clampf(_t / 0.8, 0.0, 1.0)
	var gather := false
	if _phase == 0:
		# 聚气时写「凝神聚气 · 冲击 X 期」，劫云压上来了换成劫名
		if _t < GATHER:
			title = "凝神聚气 · 冲击%s期" % str(Realm.LIST[clampi(realm_to, 0, 7)]["name"])
			ta = minf(ta, 1.0 - smoothstep(GATHER - 0.35, GATHER, _t))
			gather = true
		else:
			ta = smoothstep(GATHER, GATHER + 0.35, _t)
	elif _phase >= 3 or (_phase == 2 and _success):
		ta = 1.0 - smoothstep(0.0, 0.4, _t2)      # 成功：题头让开，给四个金字和转轮
	if ta > 0.01:
		_draw_head(vs, k, tf, title, ta, gather)
	if _phase == 1:
		var lives := _allow + 1 - _missed
		var n := _allow + 1
		var pw := 26.0 * k
		var ph := 14.0 * k
		var gap := 8.0 * k
		var x0 := vs.x * 0.5 - (float(n) * pw + float(n - 1) * gap) * 0.5
		for i in n:
			# 劫数：一排斜切小块，还剩的粉色实心，丢掉的只剩一圈白边
			var r := Rect2(Vector2(x0 + float(i) * (pw + gap), 112.0 * k), Vector2(pw, ph))
			var pts := VK.para(r)
			if i < lives:
				VK.fill(_root, VK.shift(pts, Vector2(2.0, 3.0) * k), Color(VK.INK, 0.8))
				VK.fill(_root, pts, VK.PINK)
			else:
				VK.fill(_root, pts, Color(VK.INK, 0.45))
				VK.outline(_root, pts, Color(1, 1, 1, 0.7), 1.5 * k)
		var hint := "雷落之前点「挡」" if demo_auto < 0.0 else "（自检：自动点击）"
		VK.text(_root, bf, hint, vs.x * 0.5, 150.0 * k, int(21.0 * k), VK.WHITE, 1, int(6.0 * k), VK.INK)
	# 圆钮
	var rr := BTN_R * k
	for b: Dictionary in _live:
		var c := (b["pos"] as Vector2) * vs
		var u := clampf(float(b["t"]) / float(b["win"]), 0.0, 1.0)
		var bc := _col(int(b["idx"]))
		var perfect := u >= 0.6
		# 白圆钮 + 墨描边 + 实色硬投影；进了完美区整个变黄绿（「现在点！」），里面一圈劫色细线
		var pop := 1.0 + 0.18 * (1.0 - OKit.out_back(clampf(float(b["t"]) / 0.18, 0.0, 1.0), 2.4))
		var r0 := rr * minf(OKit.out_back(clampf(float(b["t"]) / 0.16, 0.0, 1.0), 2.0), pop)
		_root.draw_circle(c + Vector2(5.0, 6.0) * k, r0, Color(VK.INK, 0.55), true, -1.0, true)
		_root.draw_circle(c, r0, VK.LIME if perfect else VK.WHITE, true, -1.0, true)
		_root.draw_arc(c, r0, 0.0, TAU, 56, VK.INK, 5.0 * k, true)
		_root.draw_arc(c, r0 - 11.0 * k, 0.0, TAU, 48, Color(bc.darkened(0.25), 0.8), 2.0 * k, true)
		# 往里收的环：粉 → 进了完美区变黄绿（底下垫一道墨线，压在亮天上也看得清）
		var orad := lerpf(rr * 2.7, rr, u)
		var oc := VK.LIME if perfect else VK.PINK
		_root.draw_arc(c, orad, 0.0, TAU, 64, Color(VK.INK, 0.7), 9.0 * k, true)
		_root.draw_arc(c, orad, 0.0, TAU, 64, oc, 5.0 * k, true)
		var txt := "挡" if int(b["taps"]) == 1 else "×%d" % int(b["left"])
		var f2 := int(rr * (0.95 if txt.length() == 1 else 0.72))
		VK.text(_root, tf, txt, c.x, c.y, f2, VK.INK, 1)
	# 连击 / 判定
	if _phase == 1 and _combo >= 2:
		var cp := Vector2(vs.x * 0.8, vs.y * 0.27)
		var cw := VK.text(_root, tf, str(_combo), cp.x, cp.y, int(72.0 * k), VK.WHITE, 2, int(10.0 * k), VK.INK)
		VK.text(_root, tf, "连", cp.x + 8.0 * k, cp.y + 10.0 * k, int(36.0 * k), VK.LIME, 0, int(7.0 * k), VK.INK)
		var tg := VK.tag(_root, Vector2(cp.x - cw, cp.y + 40.0 * k), "COMBO", VK.PINK, VK.WHITE, int(16.0 * k))
		VK.slashes(_root, Vector2(cp.x - cw + tg.x + 6.0 * k, cp.y + 40.0 * k), 26.0 * k, 3, [VK.LIME, VK.LIME, VK.LIME])
	if _msg_t > 0.0 and _phase == 1:
		# 判定字：从大砸下来带描边残影，最后 0.2 秒缩没（不做半透明淡出）
		var lt := 0.7 - _msg_t
		var sc := 1.0 - OKit.out_cubic(clampf((lt - 0.5) / 0.2, 0.0, 1.0))
		if sc > 0.01:
			var mc := Vector2(vs.x * 0.5, vs.y * 0.8)
			var xf := Transform2D(0.0, Vector2(sc, sc), 0.0, mc) * Transform2D(0.0, -mc)
			OKit.stamp_draw(_root, tf, _msg, mc, int(64.0 * k), _msg_col, VK.INK, int(10.0 * k), lt, VK.PINK if _msg_col == VK.LIME else VK.LIME, 1.9, 0.22, xf)
			_root.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# 结果
	if _phase >= 2 and _success:
		_draw_success(vs, k, tf)
	elif _phase == 2:
		var hide := 1.0 - OKit.out_cubic(clampf((_t2 - (OUTRO - 0.4)) / 0.4, 0.0, 1.0))
		if hide <= 0.01:
			return
		var cc := Vector2(vs.x * 0.5, vs.y * 0.3)
		var xf2 := Transform2D(0.0, Vector2(1.0, hide), 0.0, cc) * Transform2D(0.0, -cc)
		_root.draw_set_transform_matrix(xf2)
		OKit.kinetic_draw(_root, tf, "渡劫失败", cc, int(110.0 * k), VK.RED, VK.INK, int(13.0 * k), _t2, 0.08, VK.WHITE, 2.2, xf2)
		var sa := clampf((_t2 - 0.45) / 0.2, 0.0, 1.0)
		if sa > 0.0:
			var sub := "修为倒退，稳固后再来"
			var f6 := int(24.0 * k)
			var sw := VK.text_w(bf, sub, f6) + 60.0 * k
			var sr := Rect2(Vector2(cc.x - sw * 0.5, cc.y + 70.0 * k + 16.0 * k * (1.0 - OKit.out_cubic(sa))), Vector2(sw, 44.0 * k))
			OKit.plate(_root, sr, Color(VK.INK, sa), Color(VK.RED, sa), Vector2(5.0, 6.0) * k)
			VK.text(_root, bf, sub, sr.get_center().x, sr.get_center().y, f6, Color(VK.WHITE, sa), 1)
		_root.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 顶上的劫名签：墨底斜签（左边劫色竖条），后面粉 / 黄绿两道斜块，底下一行英文小字；从上面滑下来
func _draw_head(vs: Vector2, k: float, tf: Font, title: String, ta: float, gather: bool) -> void:
	var fs := int(38.0 * k)
	var h := 60.0 * k
	var w := VK.text_w(tf, title, fs) + 70.0 * k
	var y := 30.0 * k - 26.0 * k * (1.0 - OKit.out_cubic(ta))
	var r := Rect2(Vector2(vs.x * 0.5 - w * 0.5, y), Vector2(w, h))
	var pts := VK.para(r)
	var col := Color.WHITE.lerp(_col(_done), 0.6)
	VK.fill(_root, VK.shift(pts, Vector2(5.0, 6.0) * k), Color(VK.BLUE if gather else VK.PINK, 0.9 * ta))
	VK.fill(_root, pts, Color(VK.INK, 0.92 * ta))
	VK.fill(_root, VK.para(Rect2(r.position, Vector2(12.0 * k + h * VK.SKEW, h))), Color(VK.LIME if gather else col, ta))
	var sx := r.end.x + 8.0 * k
	VK.fill(_root, VK.para(Rect2(Vector2(sx, y), Vector2(h * 0.2 + h * VK.SKEW, h))), Color(VK.PINK, ta))
	VK.fill(_root, VK.para(Rect2(Vector2(sx + h * 0.28, y), Vector2(h * 0.12 + h * VK.SKEW, h))), Color(VK.LIME, ta))
	VK.text(_root, tf, title, r.get_center().x + 8.0 * k, r.get_center().y, fs, Color(VK.WHITE, ta), 1)
	var en := ("GATHER // REALM %02d" % realm_to) if gather else ("TRIBULATION // %02d" % realm_to)
	VK.text(_root, tf, en, r.position.x + 8.0 * k, r.end.y + 14.0 * k, int(15.0 * k), Color(1, 1, 1, 0.75 * ta), 0, int(4.0 * k), Color(VK.INK, 0.6 * ta))


## 渡劫成功：「渡劫成功」四个黄字从人身上飞出来，一个接一个落到头顶排成一道弧（参考视频里的做法），落位时一圈黄绿描边残影往外扩；转轮出场时让开。
## 字号是固定的，飞出来的由小到大靠画布缩放（换字号会现画字形）
func _draw_success(vs: Vector2, k: float, tf: Font) -> void:
	var fade := 1.0 - smoothstep(REEL_AT - 0.1, REEL_AT + 0.25, _t2)
	if fade <= 0.01:
		return
	var from := vs * Vector2(0.5, 0.56)
	var c3 := get_viewport().get_camera_3d()
	if c3 != null and not c3.is_position_behind(_pc()):
		from = c3.unproject_position(_pc())
	var word := "渡劫成功"
	var f5 := int(118.0 * k)
	var base := (tf.get_ascent(f5) - tf.get_descent(f5)) * 0.5
	for i in 4:
		var u := clampf((_t2 - 0.08 * float(i)) / 0.42, 0.0, 1.0)
		if u <= 0.0:
			continue
		var e := 1.0 + 2.4 * pow(u - 1.0, 3.0) + 1.4 * pow(u - 1.0, 2.0)      # 冲过头一点再收回来
		var off := float(i) - 1.5
		var slot := Vector2(vs.x * 0.5 + off * 150.0 * k, vs.y * 0.27 + absf(off) * absf(off) * 14.0 * k)
		var ch := word.substr(i, 1)
		var w := tf.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, f5).x
		var a := minf(u * 3.0, 1.0) * fade
		var p := Vector2(-w * 0.5, base)
		# 落位的残影（u 到 1 之后 0.4 秒）
		var g := (_t2 - 0.08 * float(i) - 0.42) / 0.4
		if g > 0.0 and g < 1.0:
			_root.draw_set_transform(slot, 0.0, Vector2.ONE * (1.0 + 0.45 * OKit.out_cubic(g)))
			_root.draw_string_outline(tf, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, f5, int(6.0 * k), Color(VK.LIME, 0.9 * (1.0 - g) * fade))
		_root.draw_set_transform(from.lerp(slot, e), (1.0 - e) * 0.5 * off, Vector2.ONE * lerpf(0.25, 1.0, e))
		_root.draw_string_outline(tf, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, f5, int(14.0 * k), Color(VK.INK, a))
		_root.draw_string(tf, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, f5, Color(VK.YELLOW.lerp(Color.WHITE, (1.0 - u) * 0.8), a))
	_root.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
