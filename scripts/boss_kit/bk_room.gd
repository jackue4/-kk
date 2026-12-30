extends "res://scripts/boss_kit/bk_net.gd"
## NET-01 房间版的 Boss 联机同步：bk_net 的房间写法，bk_director 见 level.net 是房间联机（有 boss_state 信号）就建这份；局域网和单机仍用 bk_net。
## 和局域网那份的差别：
## · 时间线、指挥者（auth）、气血、换段、打没打赢都听服务端的 game:boss（net 的 boss_state 信号），指挥者自己也一样；
## · 指挥者跑的就是单机那只 Boss。他和别人的命中都用 bkh 报给服务端扣血，血线和击破等服务端点头才演（hold_shift / hold_die）；
## · 换指挥者不发 bkho：每个人手里都有一只镜像，接手的直接转成真身，血和阶段以账本为准；
## · 中途进来的先照账本建好，再向指挥者要一份「碎了哪些部位、大招放过没有」（bkw ["snap"] → ey ["+", "snap", …]）。
##   还没要到就轮到自己指挥了：反过来问镜像（ey ["+", "need"] → bkw ["have", 名字, 内容]），答案到之前先不放大招。
## 房间版专用的附加事件借 "ey" 这一类走：data = ["+", 名字, 内容]，由 room_golem / room_dragon / room_eye 的 room_event 认。
## 故意不写 class_name。

const Boss := preload("res://scripts/boss_kit/bk_boss.gd")
const SERVER := 0                  # bkh 的收件人由服务端定（只转给指挥者），写谁都一样；写 1 会被 room_net 拦下
const FLUSH := 0.12               # 同一个部位的命中攒多久发一次
const SEG := 0.012                # 攒到最大气血的这么多就先发：服务端按每条封顶，几下并成一条会被多砍
const ECHO := 0.35                # 发出去这么久之内的命中，当作账本还没算进去
const LIFT := 0.9                 # 账本的血比我高了这么久才往回涨
const NEED_WAIT := 1.2            # 接手时手里没快照：最多等镜像这么久
const JOIN_WAIT := 0.7            # 镜像：账本说在打、开打消息却没来，多久后自己接上

var _atk_no := 0         # 第几招，指挥者数的
var _atk_at := 0.0       # 这一招开始时首领的战斗时钟
var _pace_t := 0.0
var kind := ""                    # 这张图的首领：golem / zhuyin / eye，别的图迟到的账本不认
var led := {}                     # 最近一份 game:boss
var fight_n := -1                 # 本地这一场是服务端的第几场：-1 没在打，0 开了还没被认
var relaying := false             # 正在结算别人的命中（助战的不走这里）

var _led_at := 0.0
var _open_n := 0
var _open_t := 0.0
var _resend := 0.0
var _absent := 0.0
var _joining := false
var _quiet := false
var _die_ok := false
var _pend := {}                   # 部位 → [本体伤害, 部位自己的伤害]
var _pend_t := 0.0
var _sent: Array = []             # [时刻, 本体伤害]
var _hi_since := -1.0
var _lag := 0.0
var _snap_t := -1.0               # ≥ 0：还在等部位快照，隔一会儿再要一次
var _snap_try := 0
var _snap_out_at := -10.0
var _have := 0                    # 接手后问来的快照只听一个人的：-1 还没人答，0 没在问
var _answering := false
var _promoted := false
var _stuck := 0.0
var _scr: Script = null


func _ready() -> void:
	kind = str(dir.get("room_id"))
	net = (dir.get("level") as Node).get("net") as Node
	net.connect("ext_msg", _on_msg)
	net.connect("roster_changed", _on_roster)
	net.connect("boss_state", _on_ledger)
	_was_auth = false
	var path := str(dir.get("room_boss"))
	if path != "":
		_scr = load(path) as Script      # 先读好，开打那一帧不现编


func room() -> bool:
	return true


## 房间版的 Boss 脚本（没填就用单机那份）
func boss_script(plain: Script) -> Script:
	return _scr if _scr != null else plain


# ---------------------------------------------------------------- 谁说了算

## 连着房间、手里有这一轮的账本。断线时 net 仍是 active，但轮次归零，重连后要等新一轮的账本
func linked() -> bool:
	return not led.is_empty() and net != null and is_instance_valid(net) and bool(net.get("active")) \
			and int(led.get("recoveryId", 0)) == int(net.get("round_id"))


## 房里只有我、又归我指挥 = false：导演走单机那条路，一步不差
func on() -> bool:
	return linked() and (not is_auth() or (net.get("players") as Dictionary).size() > 1)


func auth_id() -> int:
	return int(led.get("auth", 0)) if linked() else 0


func is_auth() -> bool:
	return linked() and auth_id() == my_id()


## 账本没到、断了线也算镜像：不许自己开打、自己想招
func mirror() -> bool:
	return not is_auth()


## 导演：现在能不能开打（窗口另由活动时间线管）
func may_open() -> bool:
	return is_auth() and int(led.get("fight", 0)) != 1 and float(led.get("wait", 0.0)) - (_clock - _led_at) <= 0.3


func send(tag: String, data: Array, reliable := true, to_id := 0) -> void:
	if not linked():
		return
	net.call("send_ext", tag, data, reliable, to_id)
	stat["tx"] = int(stat["tx"]) + 1


# ---------------------------------------------------------------- 账本

func _on_ledger(d: Dictionary) -> void:
	if str(d.get("id", kind)) != kind or dir == null or not is_instance_valid(dir):
		return
	led = d
	_led_at = _clock
	event_in.emit([int(d.get("phase", 0)), float(d.get("t", 0.0)), float(d.get("warn", 60.0)), int(d.get("gone", 0))])
	_role()
	if str(d.get("deny", "")) == "start" and fight_n == 0 and int(d.get("fight", 0)) != 1:
		_drop("sync")      # 服务端没认这次开打：收回去，过会儿再来
		return
	_reconcile(0.0)
	var boss := _boss()
	if boss != null and fight_n > 0 and fight_n == int(led.get("n", 0)) and int(led.get("fight", 0)) == 1:
		_fit_max(boss)
		_on_hp(boss, float(led.get("hp", 0.0)))


func _fighting() -> bool:
	var ds := int(dir.get("state"))
	return ds == 1 or ds == 2


## 本地这一场和账本对齐：没打的接上、散了的收掉、打赢的演击破
func _reconcile(delta: float) -> void:
	var f := int(led.get("fight", 0))
	var n := int(led.get("n", 0))
	if not _fighting():
		fight_n = -1
		if f != 1:
			_absent = 0.0
			return
		_absent += delta
		if _absent >= (0.0 if is_auth() else JOIN_WAIT):
			_absent = -0.5      # 没接成（桥还没备好之类）就隔一会儿再试
			_join()
		return
	if fight_n <= 0:
		if f == 1 and n != _open_n:
			fight_n = n
			return
		_open_t += delta
		_resend -= delta
		if _open_t > 6.0 or (_open_t > 1.0 and not is_auth()):
			_drop("sync")
		elif _resend <= 0.0 and is_auth():
			_resend = 1.5
			var b := _boss()
			if b != null:
				send("bkst", [dir.get("_spot"), float(b.get("max_hp"))])
		return
	if n == fight_n and f == 1:
		return
	if n == fight_n and f == 2:
		_finish()
		return
	_drop("flee" if n == fight_n and str(led.get("over", "")) == "flee" else "sync")


## 账本说在打、我这边没有：照账本接上（指挥者交到我手里、或者中途进来）
func _join() -> void:
	var p: Array = led.get("pos", [])
	if p.size() < 3:
		return
	_clear_old()
	var pl: Variant = dir.get("player")
	var ref: Vector3 = (pl as Node3D).global_position if pl != null else Vector3.ZERO
	var late := float(led.get("st", 99.0)) + _clock - _led_at > 1.5
	_joining = true
	dir.call("net_start", near(Vector3(float(p[0]), float(p[1]), float(p[2])), ref), float(led.get("max", 0.0)), late,
			float(led.get("hp", 0.0)), int(led.get("stage", 0)))
	_joining = false
	var boss := _boss()
	if boss == null or not _fighting():
		return
	_begun(int(led.get("n", 0)))
	if not late:
		return
	stat["late"] = int(stat["late"]) + 1
	var line := _line(boss, int(boss.get("phase")) - 1)
	# 快照到之前先猜：最后一阶、血已经打下去一截，大招多半放过了
	boss.set("ult_done", _last_phase(boss) and float(boss.get("hp")) < (line - 0.03) * float(boss.get("max_hp")))
	_snap_t = 0.0
	_snap_try = 0
	if is_auth():
		_promoted = true
		_need()


func _begun(n: int) -> void:
	fight_n = n
	_open_n = int(led.get("n", 0))
	_open_t = 0.0
	_resend = 1.5
	_absent = 0.0
	_die_ok = false
	_promoted = false
	_stuck = 0.0
	_lag = 0.0
	_hi_since = -1.0
	_snap_t = -1.0
	_have = 0
	_pend.clear()
	_sent.clear()


## 上一场倒下的 Boss 还躺着就先收走
func _clear_old() -> void:
	var ds := int(dir.get("state"))
	if ds != 3 and ds != 4:
		return
	var ev: Variant = dir.get("event")
	if ev != null and is_instance_valid(ev):
		(ev as Node).call("_clear_old")


func _drop(why: String) -> void:
	if not _fighting():
		return
	_quiet = true
	dir.call("_retreat", why)
	_quiet = false
	fight_n = -1
	_absent = 0.0


func _finish() -> void:
	var boss := _boss()
	if boss == null or not bool(boss.call("alive")):
		return
	if int(dir.get("state")) == 1:
		dir.call("_begin_fight")
	_die_ok = true
	boss.call("_die")


## 服务端按开打那个人的段位定的血量，和本地算的不一样就照它的
func _fit_max(boss: Node3D) -> void:
	var to := float(led.get("max", 0.0))
	var was := float(boss.get("max_hp"))
	if to <= 0.0 or was <= 0.0 or absf(to - was) < was * 0.002:
		return
	var k := to / was
	boss.set("max_hp", to)
	boss.set("hp", float(boss.get("hp")) * k)
	for p: Node in (boss.get("parts") as Dictionary).values():
		p.set("own_max", float(p.get("own_max")) * k)
		p.set("own_hp", float(p.get("own_hp")) * k)


## 第 i 条血线（占最大气血几成；没有这一条 = 0，i < 0 = 满血）
func _line(boss: Node3D, i: int) -> float:
	var at: Array = boss.get("phase_at")
	return 1.0 if i < 0 else (float(at[i]) if i < at.size() else 0.0)


func _last_phase(boss: Node3D) -> bool:
	return int(boss.get("phase")) >= (boss.get("phase_at") as Array).size()


## 账本的血。刚发出去的那几下算没算进去说不准，所以是一段：都算了 = base，都没算 = base 再扣掉它们。
## 我在这段里就不动；高了马上降，低了要稳住一会儿才涨回去，不然血条来回跳
func _on_hp(boss: Node3D, base: float) -> void:
	if not bool(boss.call("alive")):
		return
	for v: Array in _pend.values():
		base -= float(v[0])
	var mine := 0.0
	for e: Array in _sent:
		if _clock - float(e[0]) < ECHO:
			mine += float(e[1])
	var top := float(boss.get("max_hp"))
	var least := maxf(_line(boss, int(boss.get("phase"))) * top, 1.0)
	var most := maxf(base, least)
	least = maxf(base - mine, least)
	var hp := float(boss.get("hp"))
	if hp >= least - top * 0.0005:
		boss.set("hp", minf(hp, most))
		_hi_since = -1.0
	elif _hi_since < 0.0:
		_hi_since = _clock
	elif _clock - _hi_since > LIFT:
		boss.set("hp", least)
		_hi_since = -1.0


# ---------------------------------------------------------------- Boss 那边问的

## 指挥者打到血线：账本还没到就先卡在线上（多半只差一两百毫秒）
func hold_shift(to: int) -> bool:
	if not is_auth() or int(led.get("stage", 0)) >= to:
		return false
	_flush()
	return true


func hold_die() -> bool:
	if _die_ok:
		return false
	_flush()
	return true


## 本机打中 Boss（真身和镜像都报）
func my_hit(part: String, eff: float, raw: float) -> void:
	if eff + raw <= 0.0 or not linked():
		return
	stat["hit_out"] = int(stat["hit_out"]) + 1
	var boss := _boss()
	var cap := float(boss.get("max_hp")) * SEG if boss != null else 0.0
	if _pend.is_empty():
		_pend_t = FLUSH
	elif _pend.has(part):
		var was: Array = _pend[part]
		if maxf(float(was[0]) + eff, float(was[1]) + raw) > cap:
			_flush()
			_pend_t = FLUSH
	var v: Array = _pend.get(part, [0.0, 0.0])
	_pend[part] = [float(v[0]) + eff, float(v[1]) + raw]


## 助战打的：不算任何人的，服务端走小队自己的额度
func aid_hit(part: String, eff: float) -> void:
	if eff > 0.0 and is_auth():
		send("bkh", [part, eff, 0.0, 1], true, SERVER)
		_sent.append([_clock, eff])


func _flush() -> void:
	for part: String in _pend:
		var v: Array = _pend[part]
		send("bkh", [part, float(v[0]), float(v[1])], true, SERVER)
		_sent.append([_clock, float(v[0])])
	_pend.clear()


## 指挥者的附加事件（room_*.gd 发的）
func fire(nm: String, payload: Array) -> void:
	if _answering:
		send("bkw", ["have", nm, payload], true, auth_id())
		return
	_on_boss_event("ey", ["+", nm, payload])


# ---------------------------------------------------------------- 每帧

func _process(delta: float) -> void:
	_clock += delta
	if _pace_t > 0.0:
		_pace_t -= delta
		if _pace_t <= 0.0 and _boss() != null:
			_boss().set("net_rate", 1.0)      # 半秒没收到状态包：照常放
	if dir == null or not is_instance_valid(dir) or net == null or not is_instance_valid(net):
		return
	_role()
	if not linked():
		_pend.clear()
		return
	_reconcile(delta)
	var boss := _boss()
	if boss != null and boss != _boss_wired:
		wire(boss)
	if not _pend.is_empty():
		_pend_t -= delta
		if _pend_t <= 0.0:
			_flush()
	while not _sent.is_empty() and _clock - float(_sent[0][0]) > 1.0:
		_sent.pop_front()
	if boss != null and _fighting():
		_tick_stage(boss, delta)
	if is_auth():
		_tick_lead(boss, delta)
	else:
		_tick_wake(delta)
	if _snap_t >= 0.0 and boss != null:
		_snap_t -= delta
		if is_auth():
			pass                     # 等镜像答，到点就不等了
		elif _snap_try >= 4:
			_snap_t = -1.0
		elif _snap_t <= 0.0:
			_snap_t = 2.0
			_snap_try += 1
			send("bkw", ["snap"], true, auth_id())


func _tick_lead(boss: Node3D, delta: float) -> void:
	if boss == null or not _fighting():
		return
	_pick_t -= delta
	if _pick_t <= 0.0:
		_pick_t = PICK_EVERY
		_pick_target(boss)
	if _promoted:
		_unstick(boss, delta)
	_send_t -= delta
	if _send_t <= 0.0:
		_send_t = 1.0 / SEND_HZ
		# 只有自己也要发：服务端靠它知道 Boss 在哪、我还在不在指挥
		send("bks", [boss.global_position, float(boss.get("_yaw")), float(boss.get("hp")), float(boss.get("max_hp")),
				int(boss.get("phase")), int(boss.get("target_id")), int(dir.get("state")), _speed(boss, delta), float(dir.get("_st")),
				float(boss.get("_t")) - _atk_at if int(boss.get("state")) == Boss.S.ATTACK else -1.0, _atk_no], false)


## 换段：账本先到。指挥者照着转；镜像等指挥者的消息（免得抢在他前面、又收到他换段前出的招），迟迟不来才自己转
func _tick_stage(boss: Node3D, delta: float) -> void:
	var to := int(led.get("stage", 0))
	var st := int(boss.get("state"))
	if to <= int(boss.get("phase")) or not bool(boss.call("alive")) or st == Boss.S.RISE or int(dir.get("state")) != 2:
		_lag = 0.0
		return
	if is_auth():
		if st != Boss.S.SHIFT:
			boss.call("_shift", int(boss.get("phase")) + 1)
		return
	_lag += delta
	if _lag > 1.5:
		_lag = 0.0
		boss.call("_shift", to)


## 我在场边、窗口开着、没人开打：告诉指挥者（他看得到我的木偶，这条只是保险）
func _tick_wake(delta: float) -> void:
	_wake_t -= delta
	if _wake_t > 0.0 or int(dir.get("state")) != 0 or int(led.get("fight", 0)) == 1:
		return
	_wake_t = 1.0
	var pl: Variant = dir.get("player")
	if pl != null and not bool((pl as Node).get("dead")) and bool(dir.call("_event_allows")) \
			and hd((pl as Node3D).global_position, dir.get("center")) < float(dir.get("wake_r")):
		send("bkw", [], true, auth_id())


## 接手的那只镜像可能正卡在「等指挥者发话」上：转阶段演完没人接大招、招式没了收尾
func _unstick(boss: Node3D, delta: float) -> void:
	var st := int(boss.get("state"))
	if int(dir.get("state")) != 2:
		return
	if (st == Boss.S.SHIFT or st == Boss.S.ATTACK or st == Boss.S.DOWN) and (boss.get("_jobs") as Array).is_empty():
		_stuck += delta
		if _stuck > (1.2 if st == Boss.S.SHIFT else 6.0):
			_stuck = 0.0
			boss.call("_cancel")
			boss.set("state", Boss.S.IDLE)
			boss.set("_gap", 0.6)
		return
	_stuck = 0.0
	if _snap_t >= 0.0:
		return      # 大招放过没有还在问
	if (st == Boss.S.IDLE or st == Boss.S.MOVE) and _last_phase(boss) and not bool(boss.get("ult_done")):
		boss.call("attack", "ult")


# ---------------------------------------------------------------- 换人

func _on_roster() -> void:
	_role()


func _role() -> void:
	var a := is_auth()
	if a == _was_auth:
		return
	_was_auth = a
	_retarget_role()


func _retarget_role() -> void:
	var boss := _boss()
	if boss == null or bool(boss.get("puppet")) == mirror():
		return
	boss.set("puppet", mirror())
	boss.set("net_pos", Vector3.INF)
	if mirror():
		return
	stat["promote"] = int(stat["promote"]) + 1
	_promoted = true
	if _snap_t >= 0.0:
		_need()
	_stuck = 0.0
	_pick_t = 0.0
	_send_t = 0.0
	boss.set("_gap", maxf(float(boss.get("_gap")), 0.8))
	print("[bk-room] 我接手 Boss（血 %d 阶段 %d）" % [int(boss.get("hp")), int(boss.get("phase"))])


func wire(boss: Node3D) -> void:
	_boss_wired = boss
	if not boss.is_connected("net_event", _on_boss_event):
		boss.connect("net_event", _on_boss_event)
	if not boss.is_connected("net_hit", my_hit):
		boss.connect("net_hit", my_hit)
	boss.set("puppet", mirror())
	boss.set("target_id", my_id())


# ---------------------------------------------------------------- 发

func _on_boss_event(what: String, data: Array) -> void:
	if what == "a" and is_auth():
		_atk_no += 1
		_atk_at = float(_boss().get("_t")) if _boss() != null else 0.0
		data = data + [_atk_no]
	if not is_auth() or (net.get("players") as Dictionary).size() <= 1:
		return
	var boss := _boss()
	stat["ev_out"] = int(stat["ev_out"]) + 1
	send("bke", [what, data, int(boss.get("target_id")) if boss != null else 0])


func send_start(spot: Vector3, max_hp: float) -> void:
	if _joining or not is_auth():
		return
	_begun(0)
	send("bkst", [spot, max_hp])


func send_retreat(why: String) -> void:
	if _quiet:
		return
	if is_auth() and fight_n >= 0:
		send("bkr", [why])
	fight_n = -1
	_absent = -3.0      # 服务端收场要一点时间；别人还在打的话过几秒再以镜像接上


## 时间线由服务端发
func send_event(_data: Array, _reliable := true) -> void:
	pass


# ---------------------------------------------------------------- 收

func _on_msg(from: int, tag: String, data: Array) -> void:
	if not tag.begins_with("bk") or dir == null or not is_instance_valid(dir) or not linked():
		return
	stat["rx"] = int(stat["rx"]) + 1
	var boss := _boss()
	match tag:
		"bkh":
			if is_auth() and boss != null and data.size() >= 3:
				stat["hit_in"] = int(stat["hit_in"]) + 1
				relaying = true
				boss.call("net_damage", str(data[0]), float(data[1]), float(data[2]))
				relaying = false
			return
		"bkw":
			if is_auth():
				if data.is_empty():
					_woke = _clock
				elif str(data[0]) == "snap":
					_snap_send()
				elif str(data[0]) == "have" and data.size() >= 3 and data[2] is Array and boss != null and (_have == from or _have == -1):
					_have = from
					_extra(boss, str(data[1]), data[2])
			return
	if from != auth_id() or is_auth():
		return
	match tag:
		"bkst":
			if data.size() < 2 or fight_n == int(led.get("n", 0)) and int(led.get("fight", 0)) == 1:
				return      # 补发的，我已经在打这一场
			_drop("sync")
			_clear_old()
			var pl: Variant = dir.get("player")
			var ref: Vector3 = (pl as Node3D).global_position if pl != null else Vector3.ZERO
			dir.call("net_start", near(data[0], ref), float(data[1]), false, -1.0, 0)
			if _fighting():
				_begun(int(led.get("n", 0)) if int(led.get("fight", 0)) == 1 else 0)
		"bks":
			if data.size() >= 9 and boss != null and bool(boss.get("puppet")) and fight_n >= 0:
				_on_state(data, boss, Vector3.ZERO)
		"bke":
			if boss != null and data.size() >= 3 and data[1] is Array:
				_on_event(boss, str(data[0]), data[1], int(data[2]))
		"bkr":
			_drop(str(data[0]) if data.size() > 0 else "flee")


## 镜像收状态包：气血和阶段那两格服务端已经换成账本的
func _on_state(d: Array, boss: Node3D, _ref: Vector3) -> void:
	_last_bks = _clock
	boss.set("net_pos", near(d[0], boss.global_position))
	boss.set("net_yaw", float(d[1]))
	boss.set("_net_v", float(d[7]))
	_pace(boss, float(d[9]) if d.size() >= 11 and int(d[10]) == _atk_no else -1.0)
	_aim(boss, int(d[5]))
	led["stage"] = maxi(int(led.get("stage", 0)), int(d[4]))
	_on_hp(boss, float(d[2]))


## 首领按自己的战斗时钟走，谁打出顿帧谁那边就慢一截，一招十几秒能错开一两秒、飞出去上百米。
## 指挥者报这一招走了多久，镜像快了就慢点放、慢了就快点放。两头的消息路上一样久，正好抵掉
func _pace(boss: Node3D, his: float) -> void:
	var k := 1.0
	if his >= 0.0 and int(boss.get("state")) == Boss.S.ATTACK:
		var err := his - (float(boss.get("_t")) - _atk_at)
		if absf(err) < 4.0:
			k = clampf(1.0 + err * 2.5, 0.4, 1.8)
	boss.set("net_rate", k)
	_pace_t = 0.5


func _aim(boss: Node3D, tid: int) -> void:
	boss.set("target_id", tid)
	boss.set("target", node_of(tid))


func _on_event(boss: Node3D, what: String, d: Array, tid: int) -> void:
	stat["ev_in"] = int(stat["ev_in"]) + 1
	_aim(boss, tid)
	if what == "ey" and d.size() >= 3 and d[0] is String:
		_extra(boss, str(d[1]), d[2])
		return
	if what == "die":
		_finish()
		return
	if what == "a" and int(dir.get("state")) == 1:
		# 他那边登场演完已经出招了，我还差最后一截：掐掉直接接上
		if float(dir.get("_st")) < float(dir.get("intro_len")) - 3.0:
			return
		dir.call("_begin_fight")
	boss.call("net_apply", what, d)
	if what == "a":
		_atk_no = int(d[1]) if d.size() >= 2 else 0
		_atk_at = float(boss.get("_t"))
		boss.set("net_rate", 1.0)


func _extra(boss: Node3D, nm: String, d: Array) -> void:
	if nm == "snap":
		_snap_load(boss, d)
	elif nm == "need":
		if _snap_t < 0.0:      # 我自己也刚进来的话，答了也是错的
			_answering = true
			_snap_send()
			_answering = false
	elif boss.has_method("room_event"):
		boss.call("room_event", nm, d)


# ---------------------------------------------------------------- 中途加入：部位和大招的快照

func _need() -> void:
	_snap_t = NEED_WAIT
	_have = -1
	fire("need", [])


func _snap_send() -> void:
	var boss := _boss()
	if boss == null or not _fighting() or (_clock - _snap_out_at < 0.5 and not _answering):
		return
	_snap_out_at = _clock
	var broken: Array = []
	for c: Node in boss.get_children():
		if c.get("own_max") != null and bool(c.get("broken")):
			broken.append(str(c.name))
	fire("snap", [int(boss.get("phase")), int(boss.get("state")), 1 if bool(boss.get("ult_done")) else 0, float(boss.get("ult_left")), broken])
	if boss.has_method("room_snap"):
		boss.call("room_snap")


func _snap_load(boss: Node3D, s: Array) -> void:
	if _snap_t < 0.0 or s.size() < 5:
		return
	_snap_t = -1.0
	boss.set("ult_done", int(s[2]) == 1)
	var left := float(s[3])
	if int(s[1]) == Boss.S.ULT and left > 1.0 and boss.has_method("room_ult") and int(boss.get("state")) != Boss.S.ULT:
		if bool(boss.get("puppet")):
			boss.call("net_apply", "a", ["ult"])
		else:
			boss.call("attack", "ult")
		boss.call("room_ult", left)
	for nm: Variant in s[4]:
		var p := boss.get_node_or_null(str(nm))
		if p == null or p.get("own_max") == null or bool(p.get("broken")):
			continue
		if p.has_meta("detached"):
			boss.call("net_apply", "pb", [str(nm)])      # 召唤物碎了要连计数一起走
			continue
		p.set("broken", true)
		p.set("own_hp", 0.0)
		p.call("set_foe", false)
		if boss.has_method("room_broken"):
			boss.call("room_broken", p)
