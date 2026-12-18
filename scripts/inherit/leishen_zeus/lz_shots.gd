extends RefCounted
## 雷神宙斯 · 雷矢的飞行和判定（2026-12-14 全远程重构，DESIGN_v3_ranged.md）。
## lz_m1r 持有一个（_init(kit, player)，每帧 tick(战斗时钟)）；lz_skr 经 kit.ask("m1", "shoot", [opts]) 借同一个。
## 两种飞法：
##   · dart（缺省）：限转向的追踪弹。每帧按位移一小段一小段走，扫到的敌人各判一次（过「同一组同一目标最多几下」的小账）；
##     不贯穿的打中就没；带 burst 的在第一个命中点 / 落地点爆开一圈。墙和地面挡得住。
##   · lob：沿一条定好的路（直线 / 弧线）飞 sec 秒，路上不判，到点爆开一圈（落雷雨、雷遁的七支、矛翼齐射）。
## 判定不依赖画面节点（画面只是跟着演，lz_rfx 不可用也照打）。存敌人一律 WeakRef。传承结束 clear() 全收。
## 自检：stat 计数；tally[组名] = {"n": 打中几下, "u": 合计底数, "ids": {目标: 几下}}；log = [[名字, kit.now(), 附带]]。
## 故意不写 class_name。

const IDS := preload("res://scripts/inherit/leishen_zeus/lz_ids.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const Combat := preload("res://scripts/combat.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Rfx := preload("res://scripts/inherit/leishen_zeus/lz_rfx.gd")

const STEP := 1.2                # 一小段最多走多远（米）
const CAP_LIFE := 6.0            # 一组的小账留多久（真实秒）
const LOG_MAX := 200
const LEAD_V := 14.0      # 提前量只认这么快以内的速度（横移 / 飞行约 10 米 / 秒；击退那一下不算）
const GROUND_NEAR := 1.3         # 爆点离地不到这么高 = 画面贴到地上

var kit: Variant = null
var player: Variant = null
var stat := {"fired": 0, "hit": 0, "burst": 0, "ground": 0, "fizzle": 0}
var tally := {}
var log: Array = []

var on_land := Callable()        # (kind "hit" / "land", 位置, 方向, tag, 觉醒, 有没有爆开)：雷矢到头了报一声（矛阵插矛用）

var _shots: Array = []
var _caps := {}                  # 组名 -> {"t": 过期时刻, 目标 id: 几下}
var _serial := 0


func _init(k: Variant = null, p: Variant = null) -> void:
	kit = k
	player = p


func begin() -> void:
	clear()
	stat = {"fired": 0, "hit": 0, "burst": 0, "ground": 0, "fizzle": 0}
	tally = {}
	log = []


func clear() -> void:
	for s: Dictionary in _shots:
		Rfx.dart_end(_vis(s))
	_shots.clear()
	_caps.clear()


func count() -> int:
	return _shots.size()


## 新开一组（一次出手一组）：返回组名，拿去填 fire 的 key
func group(tag: String) -> String:
	_serial += 1
	var key := "%s#%d" % [tag, _serial]
	_caps[key] = {"t": float(kit.now()) + CAP_LIFE}
	tally[key] = {"n": 0, "u": 0.0, "ids": {}}
	if tally.size() > 48:
		tally.erase(tally.keys()[0])
	return key


## 附近有没有真人（有 = 雷矢放慢、少拐弯：闪现 / 横向疾行躲得掉）
func real_near(t: Variant = null) -> bool:
	return bool(kit.is_real(t)) or not (kit.reals_near(IDS.RN_RANGE + 6.0) as Array).is_empty()


func _note(name: String, data: Variant) -> void:
	if log.size() >= LOG_MAX:
		log.pop_front()
	log.append([name, float(kit.now()), data])


static func _vis(s: Dictionary) -> Variant:
	var w: Variant = s.get("vis")
	var n: Variant = (w as WeakRef).get_ref() if w is WeakRef else null
	return n if IDS.ok(n) else null


## 提前量：按目标这一刻的速度（封顶 LEAD_V：别被击退那一下带偏）估它在雷矢飞到时的位置
static func lead_point(t: Node3D, from: Vector3, speed: float) -> Vector3:
	var p: Vector3 = Proj.aim_of(t)
	var v: Variant = t.call("velocity") if t.has_method("velocity") else t.get("velocity")
	if v is Vector3:
		p += (v as Vector3).limit_length(LEAD_V) * (p.distance_to(from) / maxf(speed, 1.0))
	return p


static func _tgt(s: Dictionary) -> Node3D:
	var w: Variant = s.get("target")
	var n: Variant = (w as WeakRef).get_ref() if w is WeakRef else null
	if IDS.ok(n) and n is Node3D and Proj.alive(n):
		return n as Node3D
	return null


static func _info(h: Variant) -> Dictionary:
	if h is Dictionary:
		return (h as Dictionary).duplicate()
	return (IDS.RHIT.get(str(h), {"u": 0.1, "heavy": false, "kb": 0.0}) as Dictionary).duplicate()


# ================================================================ 出手

## 放一支。o 的键（都有缺省）：
##   mode "dart" / "lob" · from 出手点 · dir 初始方向 · target 追谁（Node3D / null）· aw
##   dart：speed · turn（度 / 秒，0 = 直飞）· turn_max（度，0 = 不限：整支一共最多拐这么多，出手时故意偏开的角度另算）· range · r / r_real 判定半径 ·
##         lead = true 朝「飞到时他会在哪」飞（提前量；一路上也按这个修正）· hit（IDS.RHIT 的键或整个 info）· key / cap 小账 · pierce ·
##         heavy（命中画面用重的）· size 画面大小 · burst = {r, hit, key, cap, fx (IDS.RB_STRIKE / RB_LAND), stop, trauma, crater} ·
##         burst_only = true 碰到人不算直击、就地爆那一圈
##   lob：to 落点 · sec 飞多久 · arc（true = 弧线）· burst（同上，必填）
##   delay 过多久才出手（战斗时钟）· tag 自检用的名字 · quiet = true 不画炸膛以外的出手残光
## 返回序号
func fire(o: Dictionary) -> int:
	_serial += 1
	var from: Vector3 = o["from"] if o.get("from") is Vector3 else (player.center() as Vector3)
	var dir: Vector3 = o["dir"] if o.get("dir") is Vector3 else (player.air._fwd() as Vector3)
	dir = dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD
	var tg: Variant = o.get("target")
	var s := {
		"id": _serial, "mode": str(o.get("mode", "dart")), "tag": str(o.get("tag", "")), "aw": bool(o.get("aw", kit.aw())),
		"from": from, "pos": from, "dir": dir, "s": 0.0, "t": 0.0, "delay": maxf(float(o.get("delay", 0.0)), 0.0), "live": false,
		"target": weakref(tg) if IDS.ok(tg) else null,
		"speed": float(o.get("speed", IDS.RN_SPEED)), "turn": deg_to_rad(float(o.get("turn", 0.0))), "range": float(o.get("range", IDS.RN_RANGE)),
		"r": float(o.get("r", IDS.RN_R)), "r_real": float(o.get("r_real", IDS.RN_R_REAL)),
		"hit": o.get("hit", "n1"), "key": str(o.get("key", "")), "cap": int(o.get("cap", 1)), "pierce": bool(o.get("pierce", false)),
		"heavy": bool(o.get("heavy", false)), "size": float(o.get("size", 1.0)), "burst": o.get("burst"), "bursted": false,
		"burst_only": bool(o.get("burst_only", false)) and o.get("burst") is Dictionary,
		"to": o.get("to", from + dir * 10.0), "sec": maxf(float(o.get("sec", 0.2)), 0.02), "arc": bool(o.get("arc", false)),
		"seen": {}, "hits": 0, "vis": null, "quiet": bool(o.get("quiet", false)),
		"turn_max": 0.0, "turned": 0.0, "lead": bool(o.get("lead", false)), "mute": bool(o.get("mute", false)),
	}
	# 总拐弯余量 = 出手时故意张开的角度（要收回来）+ turn_max
	var tmax := deg_to_rad(maxf(float(o.get("turn_max", 0.0)), 0.0))
	if tmax > 0.0:
		if IDS.ok(tg) and tg is Node3D:
			var aim0: Vector3 = lead_point(tg as Node3D, from, float(s["speed"])) if bool(s["lead"]) else Proj.aim_of(tg as Node3D)
			var wv0: Vector3 = aim0 - from
			if wv0.length_squared() > 0.04:
				tmax += dir.angle_to(wv0.normalized())
		s["turn_max"] = tmax
	_shots.append(s)
	stat["fired"] = int(stat["fired"]) + 1
	if float(s["delay"]) <= 0.0:
		_launch(s)
	return _serial


## 真正离手：建画面、发联机画面号
func _launch(s: Dictionary) -> void:
	s["live"] = true
	var aw := bool(s["aw"])
	var from: Vector3 = s["pos"]
	var dir: Vector3 = s["dir"]
	var size := float(s["size"])
	var vis: Variant = Rfx.dart(size, aw)
	s["vis"] = weakref(vis) if IDS.ok(vis) else null
	if str(s["mode"]) == "lob":
		var to: Vector3 = s["to"]
		var arc := bool(s["arc"])
		if arc:
			s["ctrl"] = Rfx.arc_ctrl(from, to)
			Rfx.dart_at(vis, from, (s["ctrl"] as Vector3) - from)
		else:
			Rfx.dart_at(vis, from, to - from)
		var b: Variant = s["burst"]
		var br := float((b as Dictionary).get("r", 2.0)) if b is Dictionary else 2.0
		if arc:
			kit.fx_send(IDS.FX_THROW, from, to - from, IDS.roll(IDS.THROW_ARC2, int(float(s["sec"]) * 50.0), aw))
		else:
			kit.fx_send(IDS.FX_THROW, from, to - from, IDS.roll(IDS.THROW_FALL, int(br * 10.0), aw))
		return
	Rfx.dart_at(vis, from, dir)
	var t := _tgt(s)
	var end := Proj.aim_of(t) if t != null else from + dir * float(s["range"])
	if not bool(s["quiet"]):
		Rfx.tracer(from, end if t != null else from + dir * minf(float(s["range"]), 26.0), size, aw)
	if bool(s["mute"]):
		return      # 陪射的小矛：不单独发画面包（远端看主矢 + 命中）
	kit.fx_send(IDS.FX_THROW, from, end - from, IDS.roll(IDS.THROW_HEAVY if bool(s["heavy"]) else IDS.THROW_DART, int(float(s["speed"]) * 0.5), aw))


# ================================================================ 每帧

func tick(cdt: float) -> void:
	if not _caps.is_empty():
		var now := float(kit.now())
		for key: String in _caps.keys():
			if float((_caps[key] as Dictionary)["t"]) < now:
				_caps.erase(key)
	if _shots.is_empty() or cdt <= 0.0:
		return
	var i := 0
	while i < _shots.size():
		var s: Dictionary = _shots[i]
		var done := false
		if not bool(s["live"]):
			s["delay"] = float(s["delay"]) - cdt
			if float(s["delay"]) <= 0.0:
				_launch(s)
		elif str(s["mode"]) == "lob":
			done = _tick_lob(s, cdt)
		else:
			done = _advance(s, float(s["speed"]) * cdt)
		if done:
			Rfx.dart_end(_vis(s))
			_shots.remove_at(i)
		else:
			i += 1


func _tick_lob(s: Dictionary, cdt: float) -> bool:
	s["t"] = float(s["t"]) + cdt
	var sec := float(s["sec"])
	var k := clampf(float(s["t"]) / sec, 0.0, 1.0)
	var from: Vector3 = s["from"]
	var to: Vector3 = s["to"]
	var p := from.lerp(to, k)
	var d := to - from
	if bool(s["arc"]):
		var c: Vector3 = s["ctrl"]
		p = Rfx.arc_pos(from, c, to, k)
		var q := Rfx.arc_pos(from, c, to, minf(k + 0.03, 1.0))
		d = q - p if k < 0.97 else to - c
	s["pos"] = p
	if d.length_squared() > 0.0001:
		s["dir"] = d.normalized()
	Rfx.dart_at(_vis(s), p, s["dir"])
	if k < 1.0:
		return false
	_burst(s, to, false)
	return true


## 线段 a → b 先碰到的墙 / 地面；没有 = INF
func _stop_between(a: Vector3, b: Vector3) -> Vector3:
	var wall: Vector3 = player.solid_hit(a, b, 0.4)
	if wall.is_finite():
		return wall
	var fb := float(kit.floor_y(b))
	if b.y > fb:
		return Vector3.INF
	var ha := a.y - float(kit.floor_y(a))
	var hb := b.y - fb
	var k := clampf(ha / maxf(ha - hb, 0.0001), 0.0, 1.0) if ha > 0.0 else 0.0
	var p := a.lerp(b, k)
	p.y = float(kit.floor_y(p))
	return p


func _advance(s: Dictionary, dist: float) -> bool:
	var left := dist
	var guard := 0
	var speed := maxf(float(s["speed"]), 1.0)
	var turn := float(s["turn"])
	var tmax := float(s.get("turn_max", 0.0))
	var lead := bool(s.get("lead", false))
	while left > 0.0005 and guard < 64:
		guard += 1
		var step := minf(left, STEP)
		var a: Vector3 = s["pos"]
		var d: Vector3 = s["dir"]
		if turn > 0.0:
			var t := _tgt(s)
			if t != null:
				var aim: Vector3 = lead_point(t, a, speed) if lead else Proj.aim_of(t)
				var wv := aim - a
				if wv.length_squared() > 0.04:
					var want := wv.normalized()
					var ang := d.angle_to(want)
					if ang > 0.0005:
						var da := minf(turn * (step / speed), ang)
						if tmax > 0.0:
							da = minf(da, tmax - float(s.get("turned", 0.0)))
						if da > 0.00001:
							d = d.slerp(want, minf(da / ang, 1.0)).normalized()
							s["dir"] = d
							s["turned"] = float(s.get("turned", 0.0)) + da
		var b := a + d * step
		var stop := _stop_between(a, b)
		var e := stop if stop.is_finite() else b
		if _strike(s, a, e):
			return true
		s["pos"] = e
		s["s"] = float(s["s"]) + a.distance_to(e)
		if stop.is_finite():
			_ground(s, stop)
			return true
		if float(s["s"]) >= float(s["range"]):
			stat["fizzle"] = int(stat["fizzle"]) + 1
			Rfx.fizzle(e, bool(s["aw"]))
			return true
		left -= step
	Rfx.dart_at(_vis(s), s["pos"], s["dir"])
	return false


func _cap_ok(key: String, id: int, cap: int) -> bool:
	if key == "":
		return true
	var c: Variant = _caps.get(key)
	return not (c is Dictionary) or int((c as Dictionary).get(id, 0)) < cap


func _cap_add(key: String, id: int) -> void:
	if key == "":
		return
	if not _caps.has(key):
		_caps[key] = {"t": float(kit.now()) + CAP_LIFE}
	var c: Dictionary = _caps[key]
	c[id] = int(c.get(id, 0)) + 1
	if tally.has(key):
		var tl: Dictionary = tally[key]
		tl["n"] = int(tl["n"]) + 1
		tl["u"] = float(tl["u"]) + float((kit.last_hit as Dictionary).get("u", 0.0))
		var ids: Dictionary = tl["ids"]
		ids[id] = int(ids.get(id, 0)) + 1


## a → b 这一小段扫到的敌人各判一下。返回 true = 这一支到此为止（打中了、不贯穿）
func _strike(s: Dictionary, a: Vector3, b: Vector3) -> bool:
	var cands: Array = kit.seg_targets(a, b, float(s["r"]))
	if cands.is_empty():
		return false
	var seen: Dictionary = s["seen"]
	var d: Vector3 = s["dir"]
	var aw := bool(s["aw"])
	var narrow: Array = []
	var narrow_got := false
	for e: Variant in cands:
		if not IDS.ok(e):
			continue
		var id := int((e as Object).get_instance_id())
		if seen.has(id):
			continue
		if bool(kit.is_real(e)):
			if not narrow_got:
				narrow_got = true
				narrow = kit.seg_targets(a, b, float(s["r_real"]))
			if not narrow.has(e):
				continue
		seen[id] = true
		if bool(s["burst_only"]):
			# 碰到人就地爆开，直击不另算（伤害全在那一圈里）
			var bp := Proj.aim_of(e as Node3D)
			s["hits"] = int(s["hits"]) + 1
			_note("touch", {"tag": s["tag"], "id": id, "s": float(s["s"])})
			_burst(s, bp, true)
			s["pos"] = bp
			return true
		if not _cap_ok(str(s["key"]), id, int(s["cap"])):
			continue      # 这一组在他身上已经吃满：穿过去，不算
		var info := _info(s["hit"])
		info["dir"] = d
		var res := int(kit.hit(e, info))
		if res < 0:
			continue      # 保护 / 无敌 / 队友：穿过去
		_cap_add(str(s["key"]), id)
		s["hits"] = int(s["hits"]) + 1
		stat["hit"] = int(stat["hit"]) + 1
		var cp := Proj.aim_of(e as Node3D)
		var heavy := bool(s["heavy"])
		Rfx.hit(cp, d, 1 if heavy else 0, aw)
		kit.fx_send(IDS.FX_MELEE, cp, d, IDS.roll(IDS.RB_HIT_HEAVY if heavy else IDS.RB_HIT, 1 if str(s["tag"]) == "recall" else 0, aw))
		Combat.hitstop(IDS.RN_LIGHT_STOP)
		Sfx.play("hit_heavy" if heavy else "hit", -6.0 if heavy else -9.0, 1.0 if heavy else 1.25)
		if player.cam != null:
			player.cam.add_trauma(0.12 if heavy else 0.04)
		_note("hit", {"tag": s["tag"], "id": id, "res": res, "s": float(s["s"])})
		if s["burst"] is Dictionary and not bool(s["bursted"]):
			_burst(s, cp, true)
		else:
			_tell("hit", cp, d, s, false)
		if not bool(s["pierce"]):
			s["pos"] = cp
			return true
	return false


## 打在地上 / 墙上
func _ground(s: Dictionary, p: Vector3) -> void:
	stat["ground"] = int(stat["ground"]) + 1
	if s["burst"] is Dictionary and not bool(s["bursted"]):
		_burst(s, p, true)
		return
	Rfx.hit(p, s["dir"], 0, bool(s["aw"]))
	_tell("land", p, s["dir"], s, false)
	_note("ground", {"tag": s["tag"], "s": float(s["s"])})


func _tell(kind: String, p: Vector3, d: Vector3, s: Dictionary, burst: bool) -> void:
	if on_land.is_valid():
		on_land.call(kind, p, d, str(s["tag"]), bool(s["aw"]), burst)


## 爆开一圈（c = 命中点 / 落点）。net = 要不要另发画面号（lob 的落点画面远端跟着矢自己画，不用发）
func _burst(s: Dictionary, c: Vector3, net: bool) -> void:
	var b: Variant = s["burst"]
	if not (b is Dictionary):
		return
	s["bursted"] = true
	var bd := b as Dictionary
	var r := float(bd.get("r", 2.0))
	var aw := bool(s["aw"])
	var key := str(bd.get("key", ""))
	var cap := int(bd.get("cap", 1))
	var got := 0
	# 贴地的落点爆是一根矮柱子（地面往上 r 米、最多 2.4 米），不是埋在地里的半个球：站在旁边的人按水平距离算
	var fy0 := float(kit.floor_y(c))
	var top := c + Vector3.UP * minf(r, 2.4) if c.y - fy0 <= GROUND_NEAR else c
	for e: Variant in kit.seg_targets(c, top, r):
		if not IDS.ok(e):
			continue
		var id := int((e as Object).get_instance_id())
		if not _cap_ok(key, id, cap):
			continue
		var info := _info(bd.get("hit", "n4"))
		var dv := Proj.aim_of(e as Node3D) - c
		if not (info.get("dir") is Vector3):
			info["dir"] = dv.normalized() if dv.length_squared() > 0.01 else (s["dir"] as Vector3)
		if int(kit.hit(e, info)) >= 0:
			_cap_add(key, id)
			got += 1
	stat["burst"] = int(stat["burst"]) + 1
	stat["hit"] = int(stat["hit"]) + got
	# ---- 画面：贴地的落在地面上
	var fy := float(kit.floor_y(c))
	var near := c.y - fy <= GROUND_NEAR
	var gp := Vector3(c.x, fy, c.z) if near else c
	var big := int(bd.get("fx", IDS.RB_STRIKE)) == IDS.RB_LAND
	var d: Vector3 = s["dir"]
	if big:
		Rfx.land(gp, d, r, aw)
	else:
		Rfx.strike(gp, r * 1.9, aw, Vector3.ZERO, near)
	if net:
		kit.fx_send(IDS.FX_MELEE, gp, d if near else d * 2.0, IDS.roll(IDS.RB_LAND if big else IDS.RB_STRIKE, int(r * 10.0), aw))
	var stop := float(bd.get("stop", 0.0))
	if stop > 0.0:
		Combat.hitstop(stop)
	var crater := float(bd.get("crater", 0.0))
	if crater > 0.0 and near:
		kit.blast(gp, crater, 1.0, d)
	var trauma := float(bd.get("trauma", 0.0))
	if trauma > 0.0 and player.cam != null:
		var near_k := clampf(1.0 - (c.distance_to(player.center()) - 12.0) / 30.0, 0.0, 1.0)
		player.cam.add_trauma(trauma * near_k)
	Sfx.play("fist_boom" if big else "hit_heavy", -7.0 if big else -11.0, 1.05 if big else 1.35)
	if big:
		Sfx.play("thunder", -9.0, 1.2)
	_tell("land" if near else "hit", gp, d, s, true)
	_note("burst", {"tag": s["tag"], "n": got, "at": c, "r": r})
