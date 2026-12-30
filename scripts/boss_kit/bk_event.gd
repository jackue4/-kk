extends Node
## boss_kit：活动首领「随机降临」的通用时间线 + 顶部播报（2026-12-15 从涩谷的 cb_event.gd 抽出来；用户：「这关的 boss，也要跟涉谷一样，按时间随机出现」）。
## 用它的：涩谷晶渊巨像 city_boss/cb_event.gd、东京铁塔烛阴 tt_boss/tb_event.gd、金门大桥渊瞳 sf_boss/se_event.gd —— 子类在 _init() 里填下面「每只首领自己的」那几个字段。
## 挂在导演（bk_director 的子类）下，跟关卡一起删；导演要覆盖 _event_allows() / _can_start() 来问 allows()。
## 只管「什么时候允许开打」和播报；开打 / 登场演出 / 胜负 / 退场仍是 boss_kit 导演那套：
##   · 进图 FIRST_CHECK 秒后开始掷：每 ROLL_EVERY 秒掷一次、CHANCE 概率中（期望进图两分来钟出一次预警）；
##   · 中了 → 屏幕中上方一行大字播报（HKN.BandTitle）+ 顶部倒计时条 WARN 秒（最后 10 秒数字变粉、跳动；2026-12-22 换成统一倒计时 cap_timer.gd）；
##   · 倒计时到 0 = 降临：OPEN 秒的窗口内，人到场中（导演的 wake_r）就开打；倒下 / 跑远退场后，窗口没过还会再来；
##     窗口里没在打的时候顶部条换成「已降临 · 离去倒计时」，打起来就收掉（让位给 Boss 血条）；
##   · 打赢 / 窗口过了没人来 → 冷却 COOL 秒后重新开始掷。
## 试玩：`-- <flag>[=秒]` 进图 3 秒就中、倒计时按给的秒数（默认 60）；自检 `-- <flag>-test` 挂 test_path。导演的 auto 关着时（Boss 招式自检）不掷。
## 联机：只有权威（boss_kit/bk_net.gd：房里在场的人里 peer id 最小的）掷骰；每次换段、外加每秒一次把时间线发给别人
## （bk_net 的 "bkv"：[段, 本段秒数, 预警长度, 是否「已离去」]），别人那边照着走，大家同一时刻看到同一条倒计时。
## 故意不写 class_name。

## 导演（bk_director.gd）的 state 取值，和那边的 enum D 一一对应，改一处要改两处（boss_kit 自检会比对）。
## PF-182：原来为了这几个数整个 preload 导演，联机进图会把导演、老联机通道和助战一起现编，K20 上要多等一秒多
enum D { WAIT, INTRO, FIGHT, WON, OUT }
const VK := preload("res://scripts/vivid/vk.gd")
const HK := preload("res://scripts/vivid/hud_kit_raid.gd")
const HKN := preload("res://scripts/vivid/hud_kit_raid_nodes.gd")
const HudPen := preload("res://scripts/vivid/hud_pen.gd")
const Cap := preload("res://scripts/vivid/cap.gd")
const CapTimer := preload("res://scripts/vivid/cap_timer.gd")
const Sfx := preload("res://scripts/sfx.gd")

const FIRST_CHECK := 30.0     # 进图多久开始掷
const ROLL_EVERY := 40.0      # 多久掷一次
const CHANCE := 0.4           # 每次中的概率
const WARN := 60.0            # 预警倒计时
const OPEN := 180.0           # 降临后的窗口
const COOL := 240.0           # 一场活动结束后多久再掷

enum E { IDLE, WARN, OPEN, COOL }

# ---------- 每只首领自己的（子类 _init 里填） ----------
var boss_name := "首领"
var snd_warn := "horn"      # 预警那一声（涩谷换成 boss_cg_arrive）
var where := "场中"
var warn_tip := "迎战或尽早撤离"
var flag := ""                # 试玩 / 自检的命令行开关，例 "--cb-event"
var test_path := ""           # `<flag>-test` 挂的自检脚本
var clear_on_warn := false    # 上一场打赢留下的场面（碎掉的 Boss、断塔）什么时候收：false = 降临那一刻，true = 预警开始时

var dir: Node = null
var phase := E.IDLE
var rolls := 0                # 自检用：掷了几次
var events := 0               # 自检用：出了几次预警

var _t := 0.0                 # 本阶段计时
var _roll := FIRST_CHECK      # 距下次掷
var _warn_len := WARN
var _force := -1.0            # <flag>：>= 0 时进图这么多秒必中
var _wins0 := 0
var _gone := 0.0              # 「已离去」还显示多久
var _layer: CanvasLayer
var _c: Control
var _timer: CapTimer
var _band: Control
var _show := 0.0
var _sig := ""
var _beat := 0.0              # 联机：权威多久发一次时间线


func _ready() -> void:
	var test := false
	for a: String in OS.get_cmdline_user_args():
		if flag != "" and (a == flag or a.begins_with(flag + "=")):
			_force = 3.0
			var p := a.split("=")
			if p.size() > 1 and p[1].is_valid_float():
				_warn_len = maxf(p[1].to_float(), 1.0)
		test = test or (flag != "" and a == flag + "-test")
	if test:
		_roll = 1e9        # 自检自己点火，不掷
		var tn: Node = (load(test_path) as GDScript).new()
		tn.set("ev", self)
		add_child(tn)
	_layer = CanvasLayer.new()
	_layer.layer = 11
	add_child(_layer)
	_c = Control.new()
	_c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_c.draw.connect(_draw)
	_layer.add_child(_c)
	_timer = CapTimer.new()
	_timer.visible = false
	_layer.add_child(_timer)
	_band = HKN.BandTitle.new()
	_band.set("y_frac", 0.26)
	_band.set("hold", 2.6)
	_band.set("eng", "WARNING")
	_layer.add_child(_band)
	var bn: Variant = dir.get("bn") if dir != null else null
	if bn != null:
		(bn as Node).connect("event_in", net_sync)


## 联机：我是不是镜像（不掷骰、照权威的时间线走）
func _mirror() -> bool:
	var bn: Variant = dir.get("bn") if dir != null else null
	return bn != null and (bool((bn as Node).call("mirror")) or _room())


## 房间联机：时间线全由服务端发，谁都不掷、不自己换段（指挥者也一样）
func _room() -> bool:
	var bn: Variant = dir.get("bn") if dir != null else null
	return bn != null and bool((bn as Node).call("room"))


## 权威：把时间线发出去（换段时 reliable，每秒一次心跳不保证到达）
func _sync_out(reliable := true) -> void:
	var bn: Variant = dir.get("bn") if dir != null else null
	if bn != null:
		(bn as Node).call("send_event", [phase, _t, _warn_len, 1 if _gone > 0.0 else 0], reliable)


## 镜像：收到权威的时间线（bk_net 的 event_in）
func net_sync(d: Array) -> void:
	if d.size() < 4 or not _mirror():
		return
	var ph := int(d[0])
	_warn_len = maxf(float(d[2]), 1.0)
	if ph != phase and _room() and float(d[1]) > 3.0:
		_catch_up(ph)
	elif ph != phase:
		match ph:
			E.WARN:
				_begin_warn()
			E.OPEN:
				_begin_open()
			E.COOL:
				_to_cool(int(d[3]) == 1)
			_:
				phase = E.IDLE
	if absf(_t - float(d[1])) > 0.4 or ph != phase:
		_t = float(d[1])


## 半路进图：这一段早就开始了，不补那一行大字和号角，倒计时条照走
func _catch_up(ph: int) -> void:
	phase = ph as E
	if ph == E.OPEN:
		_wins0 = int(dir.get("wins"))
		_clear_old()
		dir.set("_st", maxf(float(dir.get("_st")), float(dir.get("wake_delay")) + 0.1))


## 导演的 _can_start 问这里：只有降临窗口里才开打
func allows() -> bool:
	return phase == E.OPEN


## 预警 / 窗口还剩几秒（自检 / 别的界面用；不在这两段返回 -1）
func left() -> float:
	if phase == E.WARN:
		return maxf(_warn_len - _t, 0.0)
	if phase == E.OPEN:
		return maxf(OPEN - _t, 0.0)
	return -1.0


## 立刻开始预警（自检 / 调试用）
func trigger(warn := -1.0) -> void:
	if warn > 0.0:
		_warn_len = warn
	_begin_warn()


func _process(delta: float) -> void:
	var dt := minf(delta, 0.1)
	if dir == null or not is_instance_valid(dir):
		return
	var ds := int(dir.get("state"))
	var fighting := ds == D.INTRO or ds == D.FIGHT
	_t += dt
	match phase:
		E.IDLE:
			if bool(dir.get("auto")) and not _mirror():
				if _force >= 0.0:
					if _t >= _force:
						_force = -1.0
						_begin_warn()
				else:
					_roll -= dt
					if _roll <= 0.0:
						_roll = ROLL_EVERY
						rolls += 1
						if randf() < CHANCE:
							_begin_warn()
		E.WARN:
			if _t >= _warn_len and not _room():
				_begin_open()
		E.OPEN:
			if _room():
				pass
			elif int(dir.get("wins")) > _wins0:
				_to_cool(false)
			elif _t >= OPEN and not fighting:
				_to_cool(true)
		E.COOL:
			if _t >= COOL and not _mirror():
				phase = E.IDLE
				_t = 0.0
				_roll = ROLL_EVERY
				_sync_out()
	if not _mirror():
		_beat -= dt
		if _beat <= 0.0:
			_beat = 1.0
			_sync_out(false)
	_gone = maxf(_gone - dt, 0.0)
	var on := phase == E.WARN or (phase == E.OPEN and not fighting) or _gone > 0.0
	_show = move_toward(_show, 1.0 if on else 0.0, dt * (2.6 if on else 3.2))
	_place_timer()
	var sig := "%d|%d|%.3f|%s|%d|%d" % [phase, int(ceilf(left())), _show, _gone > 0.0, int(_c.size.x), int(_c.size.y)]
	if sig != _sig:
		_sig = sig
		_c.queue_redraw()


func _begin_warn() -> void:
	phase = E.WARN
	_t = 0.0
	_gone = 0.0
	events += 1
	if clear_on_warn:
		_clear_old()
	_sync_out()
	_band.call("play", "%s 来袭" % boss_name, VK.RED, "%d 秒后降临 · %s" % [int(_warn_len), where], "警")
	Sfx.play(snd_warn, 1.0, 1.0 if snd_warn != "horn" else 0.6)
	print("[boss-event] 预警 %d 秒（第 %d 次掷）" % [int(_warn_len), rolls])


func _begin_open() -> void:
	phase = E.OPEN
	_t = 0.0
	_sync_out()
	_wins0 = int(dir.get("wins"))
	_clear_old()
	dir.set("_st", maxf(float(dir.get("_st")), float(dir.get("wake_delay")) + 0.1))
	# 人已经在场中 = 下一帧就开打，登场演出自己有题名 + 血条：这里不再叠一行大字
	if not bool(dir.call("_can_start")):
		_band.call("play", "%s 降临" % boss_name, VK.RED, "%s · 靠近即开战" % where, "临")
	Sfx.play(snd_warn, 2.0, 0.95 if snd_warn != "horn" else 0.5)
	print("[boss-event] 降临，窗口 %d 秒" % int(OPEN))


## 上一场打赢后导演停在 WON / OUT（只打一次的老规矩）：清掉倒下的 Boss，放回 WAIT，人到场中就开打。
## 导演有 event_clear() 就叫它（东京铁塔：断塔、拆掉的楼复原）
func _clear_old() -> void:
	var ds := int(dir.get("state"))
	if ds != D.WON and ds != D.OUT:
		return
	var b: Variant = dir.get("boss")
	if b != null and is_instance_valid(b):
		(b as Node).queue_free()
	dir.set("boss", null)
	dir.set("state", D.WAIT)
	if dir.has_method("event_clear"):
		dir.call("event_clear")


func _to_cool(gone: bool) -> void:
	phase = E.COOL
	_t = 0.0
	if gone:
		_gone = 3.5
	_sync_out()
	print("[boss-event] 结束（%s），冷却 %d 秒" % ["没人来，已离去" if gone else "已击破", int(COOL)])


# ---------------------------------------------------------------- 顶部倒计时条

## 牌子的位置（从屏幕上沿滑下来）
func _plate(k: float) -> Rect2:
	var vs := _c.size
	var w := minf(620.0 * k, vs.x * 0.52)
	var h := 70.0 * k
	var y := lerpf(-h - 24.0 * k, 14.0 * k, HK.out_back(_show, 1.4))
	return Rect2(roundf((vs.x - w) * 0.5), roundf(y), roundf(w), roundf(h))


## 倒计时是单独的节点：数字每帧走，牌子一秒才重画一次
func _place_timer() -> void:
	var lft := left()
	_timer.visible = _show > 0.002 and lft >= 0.0
	if not _timer.visible:
		return
	var k := clampf(_c.size.y / 900.0, 0.6, 1.6)
	var r := _plate(k)
	_timer.warn = 10.0 if phase == E.WARN else 0.0
	_timer.fit(roundf(34.0 * k), true)
	_timer.position = Vector2(roundf(r.end.x - 26.0 * k - _timer.size.x), roundf(r.get_center().y - _timer.size.y * 0.5))
	_timer.modulate.a = clampf(_show * 1.6, 0.0, 1.0)
	_timer.set_left(lft)


## 黑胶囊牌子：左红签「BOSS」、中间两行字、右边倒计时、底下一根带圆头的红色余量线
func _draw() -> void:
	if _show <= 0.002:
		return
	var k := clampf(_c.size.y / 900.0, 0.6, 1.6)
	var r := _plate(k)
	var h := r.size.y
	var a := clampf(_show * 1.6, 0.0, 1.0)
	var pen := HudPen.Pen.new()
	Cap.pill(pen, r, a, 0.74)
	var gone := _gone > 0.0 and phase == E.COOL
	var warn := phase == E.WARN
	var lft := left()
	var pad := 12.0 * k
	var pr := Rect2(r.position + Vector2(pad, pad), Vector2(104.0 * k, h - pad * 2.0))
	Cap.tag(pen, pr, "BOSS", int(23.0 * k), Cap.OFF if gone else Cap.HOT, a)
	var tx := pr.end.x + 16.0 * k
	var te := (_timer.position.x if _timer.visible else r.end.x - 14.0 * k) - 14.0 * k
	var tw := maxf(te - tx, 40.0)
	var t1 := "%s 即将降临" % boss_name
	var t2 := "%s · %s" % [where, warn_tip]
	if phase == E.OPEN:
		t1 = "%s 已降临" % boss_name
		t2 = "%s · 靠近即开战" % where
	elif gone:
		t1 = "%s 已离去" % boss_name
		t2 = "下一次降临 时间未知"
	var f := Cap.font()
	Cap.text(pen, t1, tx, r.position.y + h * 0.29, VK.fit_fs(f, t1, int(25.0 * k), tw, 14), Color(1, 1, 1, a))
	Cap.text(pen, t2, tx, r.position.y + h * 0.59, VK.fit_fs(f, t2, int(16.0 * k), tw, 11), Color(1, 1, 1, 0.8 * a))
	if lft >= 0.0:
		var th := maxf(roundf(4.0 * k), 3.0)
		var lr := Rect2(tx, r.position.y + h * 0.84 - th * 0.5, tw, th)
		pen.poly(Cap.rr(lr, 99.0), Color(1, 1, 1, 0.16 * a))
		var q := clampf(lft / (_warn_len if warn else OPEN), 0.0, 1.0)
		if q * tw > th:
			pen.poly(Cap.rr(Rect2(lr.position, Vector2(q * tw, th)), 99.0), Color(Cap.HOT, a))
		pen.circle(Vector2(lr.position.x + q * tw, lr.get_center().y), th * 1.25, Color(Cap.HOT, a))
	pen.flush(_c)
