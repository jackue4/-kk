extends Node
## boss_kit 联机同步（2026-12-10 用户：「Boss 也做联机同步」）：一个房间里的人打的是同一只 Boss。
## 挂在导演下（bk_director._ready 建，跟导演一起删）；net 不在线 / 房里只有自己时什么都不做 = 单机照旧。
##
## 谁说了算（权威）：房里在场（没回主城）的人里 peer id 最小的那个（房主在场就是房主）。人进出房间时每个人各自重算，算出来都一样；
##   权威走了，下一个接手（他那份镜像转成真身，接着想招）。
## 权威这边：Boss 自己想招，目标 = 离它最近的活人（本机主角或别人的木偶，粘一点：新目标近两成五才换）；
##   开打 / 出招 / 碎部位 / 转阶段 / 收大招 / 倒下 / 退场都广播；每秒 8 次发状态；别人打在镜像上的伤害收进来结算（boss.net_damage）。
## 别人那边：镜像 Boss（boss.puppet），跟着权威的位置走、照消息出招；本机主角打它照样出数字，伤害发给权威。
## 招式判定各判各的：每个人只判打没打中自己（boss._hit → director.hit_player 本机主角）；拆楼各拆各的（位置一样，拆得差不多）。
## 打赢：每个人的导演各自 _on_won（涩谷：参与过的人各爆一份遗藏，只落在自己这边）。
## 活动时间线（涩谷 cb_event）也由权威掷、广播：这里收到 "bkv" 发 event_in 信号，活动自己认。
## 循环世界（涩谷 1920 米一圈、人过接缝整体平移）：收到的位置一律换成离本机参照点最近的那个像。
##
## 消息（net.send_ext，tag 都以 "bk" 开头）：
##   bks  [pos, yaw, hp, max_hp, phase, target_id, 导演状态, 走速, 开打后秒数]  权威 → 全体，不保证到达，每秒 8 次
##   bkst [落点, max_hp]          权威 → 全体：开打（镜像那边建 Boss、放登场演出）
##   bke  [kind, data, target_id] 权威 → 全体：Boss 事件（a 出招 / pb 碎部位 / ph 转阶段 / ue 收大招 / die 倒下）
##   bkr  [why]                   权威 → 全体：退场（没人在打了）
##   bkh  [part, eff, raw]        镜像 → 权威：我打在镜像上的伤害
##   bkw  []                      镜像 → 权威：我在路口边（权威那边窗口开着就开打）
##   bkv  [...]                   权威 → 全体：活动时间线
##   bkho [pos, max_hp, hp, phase] 让位的人 → 新权威：交接（权威换了人、新权威那边还没有这只 Boss，比如房主从主城回来）；
##                                 镜像 3 秒没收到状态包也会补发，新权威刚进图没收到的话靠这个兜底
## 故意不写 class_name。

signal event_in(data: Array)

const Aid := preload("res://scripts/boss_aid/ba_aid.gd")      # 2026-12-15 BA-01 AI 助战

const LegacyNet := preload("res://scripts/net.gd")
# 联机巨像只听房间事件，旧导演未获许可时不能因没有同伴就升级为本地权威。
var _legacy := false
const SEND_HZ := 8.0
const PICK_EVERY := 0.5

var dir: Node = null              # bk_director
var net: Node = null
var stat := {"tx": 0, "rx": 0, "hit_out": 0, "hit_in": 0, "ev_out": 0, "ev_in": 0, "late": 0, "promote": 0}

var _send_t := 0.0
var _pick_t := 0.0
var _wake_t := 0.0
var _woke := -1.0e9               # 权威：最近一次收到「我在路口」的时刻
var _clock := 0.0
var _hp_hi_t := 0.0               # 镜像：权威的血比我高了多久（本地先扣的血没被认，过一会儿跟上）
var _was_auth := true
var _boss_wired: Node = null
var _last_bks := 0.0              # 镜像：最近一次收到状态包
var _ho_t := 0.0


func _ready() -> void:
	_legacy = LegacyNet.legacy_allowed()
	if not _legacy:
		set_process(false)
		return
	_hook()
	_was_auth = is_auth()


## 找 net、接信号（关卡的 net 可能晚于导演设上，每帧补一次）
func _hook() -> void:
	# 导演延迟赋值也不能补挂旧信号。
	if not _legacy or net != null or dir == null:
		return
	var lv: Variant = dir.get("level")
	if lv == null:
		return
	var n: Variant = (lv as Node).get("net")
	if n == null or not is_instance_valid(n):
		return
	net = n as Node
	if net.has_signal("ext_msg"):
		net.connect("ext_msg", _on_msg)
	net.connect("roster_changed", _on_roster)


# ---------------------------------------------------------------- 谁说了算

func on() -> bool:
	return _legacy and net != null and is_instance_valid(net) and bool(net.get("active")) and (net.get("players") as Dictionary).size() > 1


func my_id() -> int:
	return int(net.get("my_id")) if net != null and is_instance_valid(net) else 1


func auth_id() -> int:
	if not on():
		return my_id()
	var best := 1 << 30
	var pl: Dictionary = net.get("players")
	for id: int in pl.keys():
		if not bool((pl[id] as Dictionary).get("away", false)):
			best = mini(best, id)
	return best if best < (1 << 30) else my_id()


func is_auth() -> bool:
	return _legacy and auth_id() == my_id()


func mirror() -> bool:
	return on() and not is_auth()


## 下面三个给房间版（bk_room.gd）改写：是不是房间联机、现在能不能开打、开打用哪份 Boss 脚本
func room() -> bool:
	return false


func may_open() -> bool:
	return true


func boss_script(plain: Script) -> Script:
	return plain


func send(tag: String, data: Array, reliable := true, to_id := 0) -> void:
	if not on():
		return
	net.call("send_ext", tag, data, reliable, to_id)
	stat["tx"] = int(stat["tx"]) + 1


# ---------------------------------------------------------------- 循环世界 / 别人

func period() -> float:
	var lv: Variant = dir.get("level") if dir != null else null
	if lv != null and (lv as Node).has_method("period"):
		return float((lv as Node).call("period"))
	return 0.0


## p 换成离 ref 最近的那个像（不循环的关卡原样返回）
func near(p: Vector3, ref: Vector3) -> Vector3:
	var P := period()
	if P <= 0.0:
		return p
	p.x += roundf((ref.x - p.x) / P) * P
	p.z += roundf((ref.z - p.z) / P) * P
	return p


func hd(a: Vector3, b: Vector3) -> float:
	var q := near(a, b)
	return Vector2(q.x - b.x, q.z - b.z).length()


## 别人的木偶（在场、活着）：[peer id, 节点]
func remotes() -> Array:
	var out: Array = []
	if not on():
		return out
	var rs: Dictionary = net.get("remotes")
	for id: int in rs.keys():
		var r: Variant = rs[id]
		if r != null and is_instance_valid(r) and bool((r as Node).call("is_alive")):
			out.append([id, r])
	return out


func node_of(id: int) -> Node3D:
	if id < -1:
		return Aid.fighter_node(id)      # 2026-12-15 BA-01：盯着第几位助战的 AI
	if id == my_id() or id <= 0:
		return null      # null = 本机主角（boss.tgt() 退回 player）
	if not on():
		return null
	var rs: Dictionary = net.get("remotes")
	var r: Variant = rs.get(id)
	return r as Node3D if r != null and is_instance_valid(r) else null


## 权威：路口边有没有别人（木偶的位置 / 最近两秒有人报过「我在路口」）
func someone_near(c: Vector3, r: float) -> bool:
	if not on():
		return false
	if _clock - _woke < 2.0:
		return true
	for e: Array in remotes():
		if hd((e[1] as Node3D).global_position, c) < r:
			return true
	return false


## 权威：Boss 身边 r 米内还有没有活人在打（本机主角或别人）
func anyone_engaged(c: Vector3, r: float) -> bool:
	var pl: Variant = dir.get("player")
	if pl != null and not bool((pl as Node).get("dead")) and hd((pl as Node3D).global_position, c) < r:
		return true
	for e: Array in remotes():
		if hd((e[1] as Node3D).global_position, c) < r:
			return true
	return false


# ---------------------------------------------------------------- 每帧

func _process(delta: float) -> void:
	_clock += delta
	_hook()
	if not on():
		if not _was_auth:
			_was_auth = true
			_retarget_role()      # 房间散了：我这只镜像转成真身（单机打完）
		return
	var auth := is_auth()
	if auth != _was_auth:
		_was_auth = auth
		_retarget_role()
	var boss: Node3D = _boss()
	var ds := int(dir.get("state"))
	var fighting := ds == 1 or ds == 2       # D.INTRO / D.FIGHT（bk_director 的枚举顺序：WAIT, INTRO, FIGHT, WON, OUT）
	if boss != null and boss != _boss_wired:
		wire(boss)
	if auth:
		if boss != null and fighting:
			_pick_t -= delta
			if _pick_t <= 0.0:
				_pick_t = PICK_EVERY
				_pick_target(boss)
			_send_t -= delta
			if _send_t <= 0.0:
				_send_t = 1.0 / SEND_HZ
				send("bks", [boss.global_position, float(boss.get("_yaw")), float(boss.get("hp")), float(boss.get("max_hp")),
						int(boss.get("phase")), int(boss.get("target_id")), ds, _speed(boss, delta), float(dir.get("_st"))], false)
	else:
		# 镜像：Boss 在打、3 秒没收到权威的状态包 → 权威那边多半没有这只 Boss（刚换了人 / 刚进图），把交接再发一遍
		_ho_t -= delta
		if boss != null and fighting and bool(boss.call("alive")) and _clock - _last_bks > 3.0 and _ho_t <= 0.0:
			_ho_t = 2.0
			_send_handoff(boss)
		# 镜像：我在路口边、活动窗口开着、还没打 → 告诉权威（他那边看得到我的木偶，这条只是保险）
		_wake_t -= delta
		if _wake_t <= 0.0 and ds == 0:
			_wake_t = 1.0
			var pl: Variant = dir.get("player")
			if pl != null and not bool((pl as Node).get("dead")) and bool(dir.call("_event_allows")) \
					and hd((pl as Node3D).global_position, dir.get("center")) < float(dir.get("wake_r")):
				send("bkw", [], true, auth_id())


var _last_pos := Vector3.INF
var _spd := 0.0


func _speed(boss: Node3D, dt: float) -> float:
	var p := boss.global_position
	if _last_pos.is_finite() and dt > 0.0:
		var v := Vector2(p.x - _last_pos.x, p.z - _last_pos.z).length() / maxf(1.0 / SEND_HZ, dt)
		_spd = v if v < 80.0 else _spd      # 过接缝整体平移那一下不算
	_last_pos = p
	return _spd


func _boss() -> Node3D:
	var b: Variant = dir.get("boss") if dir != null else null
	if b != null and is_instance_valid(b):
		return b as Node3D
	return null


## 新建的 Boss 接上信号；按身份定真身 / 镜像
func wire(boss: Node3D) -> void:
	# 外部直接创建首领时也不能挂本地受击与演出转发。
	if not _legacy:
		return
	_boss_wired = boss
	if not boss.is_connected("net_event", _on_boss_event):
		boss.connect("net_event", _on_boss_event)
	if not boss.is_connected("net_hit", _on_boss_hit):
		boss.connect("net_hit", _on_boss_hit)
	boss.set("puppet", mirror())
	boss.set("target_id", my_id())


## 权威换了人（我接手 / 我让位）：Boss 真身 ↔ 镜像
func _retarget_role() -> void:
	var boss := _boss()
	if boss == null:
		return
	var m := mirror()
	if bool(boss.get("puppet")) == m:
		return
	boss.set("puppet", m)
	if m:
		_last_bks = _clock
		var ds := int(dir.get("state"))
		if (ds == 1 or ds == 2) and bool(boss.call("alive")):
			_send_handoff(boss)
	else:
		stat["promote"] = int(stat["promote"]) + 1
		boss.set("net_pos", Vector3.INF)
		boss.set("_gap", 1.0)
		print("[bk-net] 我接手 Boss（权威走了）")


## 权威：挑目标（最近的活人，粘一点）
func _pick_target(boss: Node3D) -> void:
	if bool(boss.get_meta("ba_taunt", false)):
		return      # 2026-12-15 BA-01：这几秒盯着一位助战的 AI（ba_aid 的 taunt）
	var c := boss.global_position
	var flee := float(dir.get("flee_r"))
	var best_id := -1
	var best_d := 1.0e9
	var pl: Variant = dir.get("player")
	if pl != null and not bool((pl as Node).get("dead")):
		var d0 := hd((pl as Node3D).global_position, c)
		if d0 < flee:
			best_id = my_id()
			best_d = d0
	for e: Array in remotes():
		var d := hd((e[1] as Node3D).global_position, c)
		if d < flee and d < best_d:
			best_d = d
			best_id = int(e[0])
	if best_id < 0:
		return
	var cur := int(boss.get("target_id"))
	if cur != best_id:
		var cn: Node3D = node_of(cur) if cur != my_id() else (pl as Node3D)
		if cn != null and is_instance_valid(cn) and (cur == my_id() or bool(cn.call("is_alive"))):
			var dc := hd(cn.global_position, c)
			if dc < flee and dc < best_d * 1.25:
				return
	boss.set("target_id", best_id)
	boss.set("target", node_of(best_id))


# ---------------------------------------------------------------- 发

func _on_boss_event(kind: String, data: Array) -> void:
	if not on() or not is_auth():
		return
	var boss := _boss()
	stat["ev_out"] = int(stat["ev_out"]) + 1
	send("bke", [kind, data, int(boss.get("target_id")) if boss != null else 0])


func _on_boss_hit(part: String, eff: float, raw: float) -> void:
	if not mirror():
		return
	stat["hit_out"] = int(stat["hit_out"]) + 1
	send("bkh", [part, eff, raw], true, auth_id())


func _send_handoff(boss: Node3D) -> void:
	send("bkho", [boss.global_position, float(boss.get("max_hp")), float(boss.get("hp")), int(boss.get("phase"))], true, auth_id())


## 导演：开打了（权威）
func send_start(spot: Vector3, max_hp: float) -> void:
	if on() and is_auth():
		send("bkst", [spot, max_hp])


## 导演：退场（权威）
func send_retreat(why: String) -> void:
	if on() and is_auth():
		send("bkr", [why])


## 活动：时间线（权威）
func send_event(data: Array, reliable := true) -> void:
	if on() and is_auth():
		send("bkv", data, reliable)


# ---------------------------------------------------------------- 收

func _on_msg(from: int, tag: String, data: Array) -> void:
	# 旧的消息回调不得启动联机首领或结算击杀。
	if not _legacy or not tag.begins_with("bk") or dir == null or not is_instance_valid(dir):
		return
	stat["rx"] = int(stat["rx"]) + 1
	var boss := _boss()
	var pl: Variant = dir.get("player")
	var ref: Vector3 = (pl as Node3D).global_position if pl != null else Vector3.ZERO
	match tag:
		"bkv":
			if from == auth_id():
				event_in.emit(data)
		"bkst":
			if from != auth_id() or data.size() < 2:
				return
			dir.call("net_start", near(data[0], ref), float(data[1]), false, -1.0, 0)
		"bks":
			if from != auth_id() or data.size() < 9:
				return
			_last_bks = _clock
			_on_state(data, boss, ref)
		"bkho":
			# 交接：我是新权威、这边还没在打 → 照对方的血 / 阶段直接接上（我这只是真身，开打广播出去别人那边已在打会忽略）
			if not is_auth() or data.size() < 4:
				return
			var ds := int(dir.get("state"))
			if ds != 1 and ds != 2:
				print("[bk-net] 收到交接：接着打（血 %d / %d 阶段 %d）" % [int(data[2]), int(data[1]), int(data[3])])
				dir.call("net_start", near(data[0], ref), float(data[1]), true, float(data[2]), int(data[3]))
		"bke":
			if from != auth_id() or boss == null or data.size() < 3:
				return
			stat["ev_in"] = int(stat["ev_in"]) + 1
			var tid := int(data[2])
			boss.set("target_id", tid)
			boss.set("target", node_of(tid))
			boss.call("net_apply", str(data[0]), data[1] as Array)
		"bkr":
			if from != auth_id():
				return
			if int(dir.get("state")) == 1 or int(dir.get("state")) == 2:
				dir.call("_retreat", str(data[0]) if data.size() > 0 else "flee")
		"bkh":
			if not is_auth() or boss == null or data.size() < 3:
				return
			stat["hit_in"] = int(stat["hit_in"]) + 1
			boss.call("net_damage", str(data[0]), float(data[1]), float(data[2]))
		"bkw":
			if is_auth():
				_woke = _clock


## 镜像收状态包：位置 / 朝向 / 走速 / 目标跟上；血以权威为准（本地先扣的没被认就过一会儿跟上）；还没 Boss 就是中途加入 → 直接建、跳过登场
func _on_state(d: Array, boss: Node3D, ref: Vector3) -> void:
	var ds := int(d[6])
	if boss == null:
		var mine := int(dir.get("state"))
		if (ds == 1 or ds == 2) and mine != 1 and mine != 2:
			stat["late"] = int(stat["late"]) + 1
			dir.call("net_start", near(d[0], ref), float(d[3]), true, float(d[2]), int(d[4]))
		return
	if not bool(boss.get("puppet")):
		return
	boss.set("net_pos", near(d[0], boss.global_position))
	boss.set("net_yaw", float(d[1]))
	boss.set("_net_v", float(d[7]))
	var tid := int(d[5])
	if tid != int(boss.get("target_id")):
		boss.set("target_id", tid)
		boss.set("target", node_of(tid))
	var hp_a := float(d[2])
	var hp_l := float(boss.get("hp"))
	if hp_a < hp_l:
		boss.set("hp", hp_a)
		_hp_hi_t = 0.0
	elif hp_a > hp_l + 1.0:
		_hp_hi_t += 1.0 / SEND_HZ
		if _hp_hi_t > 0.6:
			boss.set("hp", hp_a)
			_hp_hi_t = 0.0
	else:
		_hp_hi_t = 0.0
	var ph := int(d[4])
	if ph > int(boss.get("phase")):
		boss.call("net_apply", "ph", [ph])


func _on_roster() -> void:
	if not on():
		return
	var auth := is_auth()
	if auth != _was_auth:
		_was_auth = auth
		_retarget_role()
