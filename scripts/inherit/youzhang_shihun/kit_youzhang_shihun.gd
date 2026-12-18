extends "res://scripts/inherit/kit_inherit.gd"
## 上古传承「幽瘴噬魂」的技能脚本（2026-12-02，灵阶 · 魂；设计 _tasks/inherit/youzhang_shihun/DESIGN.md）。
## fruit_layer 吃下去时把 player.kit 换成它（节点名 YouzhangShihunKit），air_melee._layer_moves = def_youzhang_shihun.DEF.moves。
## 招式都是 "show"：出手那一下（_layer_fx 的 phase "hit"）由这里算判定、放画面、发联机画面。
##
## 核心：瘴雾（ys_cloud.gd，本机建一份 local，对面 remote_fx 再建一份只画 + 遮眼）。最多 4 团（再放顶掉最老的）。
##   雾里的敌人：每秒 0.05（瘴海 0.08）只扣血不打断（chip），一团雾里最多 5~6 下；本机给他们挂透视描边（借神识的影子网格）；
##   对面那一端他自己的屏幕：边缘压暗 + 10 米外蒙灰（ys_veil.gd，只他本机）。
##   你在自己的雾里：移速 ×1.25 ×（1 + 0.05 × 魂）、镜头收一点（cam_req fov −4、lag 0.12）、屏幕淡紫、身后瘴影残像、第 17 位（远端木偶冒雾）。
##   魂食 0~5（绕身小骷髅）：Z 打中雾里的人 +1、英雄 M1 打中雾里的人每 2 下 +1（听 combat_event "air_hit"）；R 全放出去。
##   E 瘴弹     弧线 26 米/秒、20 米：直接砸中 0.6（远程，护体能拨），落地 / 撞人炸 4.5 米雾 5 秒（觉醒：三颗扇形、每颗 0.45、5 米雾 6 秒）
##   Z 噬魂爪   前摇 0.25（方向在出手那一刻定死）→ 0.16 秒扑 7 米 → 0.42 一抓：0.65；雾里 +0.2、魂 +1、E / Q 冷却 −1.5
##              （觉醒：抓中自动接左手第二抓，往回拖 3 米，每下 0.6、各 +1 魂）
##   Q 瘴域     起手 0.4（身周的雾往里卷）→ 以自己为中心 8 米雾 6 秒（觉醒瘴海：12 米 8 秒、0.08/秒、遮眼更重）
##   R 魂潮     每颗魂一只鬼头（14 米/秒、拐弯 5 弧度/秒、先追雾里的人）0.22；0 颗魂时一只 0.3；每颗魂回 2% 气血（真人 1%）
##   终结 百鬼夜噬：人化雾（0.2）→ 瘴流飞到目标头顶（0.45）→ 6 米大骷髅成形张嘴（0.45 ~ 0.9，0.6 起锁定落点、地上预警圈）→ 0.95 咬下、1.11 判定：
##              2.1 + 0.1 × 魂（≤ 2.6）、破防、往上打飞；原地留 10 米雾 6 秒；放完 finish_all
## 延时的判定都走 _after（认 _gen、用战斗时钟）。号段 1240~1269（inherit_defs.fx_range，名录下标定死）。故意不写 class_name。

const Def := preload("res://scripts/inherit/youzhang_shihun/def_youzhang_shihun.gd")
const Look := preload("res://scripts/inherit/youzhang_shihun/look_youzhang_shihun.gd")
const YsFx := preload("res://scripts/inherit/youzhang_shihun/ys_fx.gd")
const YsBody := preload("res://scripts/inherit/youzhang_shihun/ys_body.gd")
const YsCloud := preload("res://scripts/inherit/youzhang_shihun/ys_cloud.gd")
const YsVeil := preload("res://scripts/inherit/youzhang_shihun/ys_veil.gd")
const YsHead := preload("res://scripts/inherit/youzhang_shihun/ys_head.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")

const FX0 := 1240
const FX_EAT := FX0 + 0         # 吃下去：pos 人，roll 1000 = 觉醒配色
const FX_END := FX0 + 1         # 传承结束：pos 人
const FX_LOB := FX0 + 2         # 瘴弹：pos 出手点 / dir 落点方向 / roll 距离 × 10 + 10000 × 觉醒
const FX_CLOUD := FX0 + 3       # 雾：pos 雾心 / roll 半径 × 10 + 1000 × 秒 + 10000 ×（觉醒 1 + 瘴海 2 + 大炸 4）+ 100000 × 编号
const FX_CLOUD_END := FX0 + 4   # 雾提前散：roll 编号
const FX_CLAW := FX0 + 5        # 鬼爪：pos 人 / dir 扑的方向 / roll 距离 × 10 + 1000 × 觉醒 + 500 = 第二抓（左手）
const FX_REND := FX0 + 6        # 扯魂 / 鬼头命中：pos 被打的人 / dir 指向我 / roll 0 爪 · 1 鬼头 + 1000 × 觉醒
const FX_SOULS := FX0 + 7       # 魂食数：pos 人 / roll 颗数（变了才发）
const FX_SKULL := FX0 + 8       # 一只鬼头：pos 出手点 / dir 初始方向 / roll 序号 + 1000 × 觉醒
const FX_AWK := FX0 + 9         # 觉醒开场：pos 人 / roll 半径
const FX_FIN_GATHER := FX0 + 10 # 终结化雾：pos 放招的人 / dir 指向咬合点 / roll 距离
const FX_FIN_BITE := FX0 + 11   # 终结咬下：pos 咬合点 / roll 半径

## 每招 [平时, 觉醒] 的招式 id
const MV := [["ys8_e", "ys8_ae"], ["ys8_z", "ys8_az"], ["ys8_q", "ys8_aq"], ["ys8_r", "ys8_ar"]]

# ---- 雾 ----
const CLOUD_MAX := 4
const CHIP_U := 0.05
const AQ_CHIP_U := 0.08
const CHIP_GAP := 1.0
const FOG_MOVE := 1.25
const SOUL_MOVE := 0.05
const SOUL_MAX := 5
const XRAY_MAX := 10
const XRAY_MAX_LITE := 6
# ---- E 瘴弹 / 万瘴弹 ----
const E_U := 0.6
const LOB_SPEED := 26.0
const LOB_RANGE := 20.0
const LOB_HIT_R := 1.1
const E_R := 4.5
const E_LIFE := 5.0
const E_CHIPS := 5
const AE_U := 0.45
const AE_R := 5.0
const AE_LIFE := 6.0
const AE_YAW := [0.38, 0.0, -0.38]
const AE_SPREAD := 5.5          # 侧边两颗落在中间那颗左右多远（三团连成一片）
# ---- Z 噬魂爪 / 噬魂连爪 ----
const Z_U := 0.65
const Z_FOG_BONUS := 0.2
const Z_WIND := 0.25
const Z_HIT := 0.42
const Z_DASH := 7.0
const Z_REACH := 1.8            # 扑到头后爪再往前够多远
const Z_W := 1.25               # 抓的宽度（半径）
const Z_STEAL := 1.5
const AZ_U := 0.6
const AZ_GAP := 0.3
const AZ_PULL := 3.0
# ---- Q 瘴域 / 瘴海 ----
const Q_R := 8.0
const Q_LIFE := 6.0
const Q_CHIPS := 6
const AQ_R := 12.0
const AQ_LIFE := 8.0
const AQ_CHIPS := 6
# ---- R 魂潮 ----
const R_U := 0.22
const R_EMPTY_U := 0.3
const R_HEAL := 2.0             # 每颗魂回几个点（气血上限 100 = 2%）
const R_HEAL_PVP := 1.0
const R_RANGE := 30.0
const HEAD_HIT_R := 1.0
# ---- 终结 百鬼夜噬 ----
const F_RANGE := 22.0
const F_AHEAD := 9.0
const F_U := 2.1
const F_PER := 0.1
const F_R := 4.5
const F_FLOW := 0.45            # 瘴流飞过去
const F_GROW := 0.45            # 骷髅长大张嘴
const F_LOCK := 0.6             # 这之后落点不再跟人
const F_BITE := 0.95            # 开始往下咬
const F_DROP := 0.16
const F_CLOUD_R := 10.0
const F_SKULL_H := 3.4          # 大骷髅在咬合点上方多高
const F_SKULL_S := 5.0          # 大骷髅多宽（米）
const F_CLOUD_LIFE := 6.0
# ---- 觉醒开场 ----
const AWK_R := 8.0
const AWK_U := 0.3

var souls := 0
var _m1_n := 0
var _evs: Array = []            # [剩几秒, _gen, Callable]
var _lobs: Array = []           # {from, to, arc, dur, t, aw, wr, r, life, u, chips, big, gen}
var _clouds: Array = []         # {wr, cid, u, cap, chip: {iid: [acc, n]}}
var _heads: Array = []          # {wr, u, aw, gen}
var _claw := {}                 # Z：{dir, len, from, aw, gen, done}
var _fin := {}                  # 终结：{t, wr, at, aw, locked, sk, gen, souls}
var _xr := {}                   # instance_id -> {wr, k}
var _cid := 0
var self_fog := false
var _fog_k := 0.0
var _ghost_t := 0.0
var _vapor := 1.0               # 终结化雾：本机身体透明度（1 = 原样）
var _vapor_set := 1.0
var _conn := false


# ---------- 出招 ----------

func _cast(i: int, aw: bool) -> bool:
	if _locked() or i < 0 or i > 3:
		return false
	var air := player.air
	return air.kit_move(str(MV[i][1 if aw else 0]), _pick(), false, true)


## 出招认谁：正在交战的目标（26 米内活着）优先，没有再自动索敌
func _pick() -> Node3D:
	var t: Node3D = player.air.target
	if t != null and is_instance_valid(t) and Proj.alive(t) and Proj.aim_of(t).distance_to(player.center()) <= 26.0:
		return t
	return player.air.pick_target()


func _layer_fx(tag: String, phase: String, id: String, _data: Dictionary) -> void:
	var aw := move_aw(id)
	if phase == "start":
		_on_start(tag, id, aw)
		return
	if phase != "hit":
		return
	match tag:
		"eat":
			_eat_hit(aw)
		"awk":
			_awk_hit()
		"e":
			_e(id == "ys8_ae")
		"z":
			_z_hit()
		"q":
			_q(id == "ys8_aq")
		"r":
			if id == "ys8_ar":
				_fin_cast()
			else:
				_r()


## 起手：Z 定死扑的方向、凝爪；Q 身周的雾往里卷；R 魂往掌心聚
func _on_start(tag: String, id: String, aw: bool) -> void:
	var b := _body()
	match tag:
		"z":
			_z_start(id == "ys8_az", aw)
		"q":
			var c := player.center()
			var r := AQ_R if id == "ys8_aq" else Q_R
			QiFx.wave(c, r * 0.8, YsFx.glow(aw), 0.38, true, 0.05)
			YsFx.ring(c - Vector3.UP * 0.4, Vector3.UP, r * 0.8, 0.6, 0.38, aw, 0.4)
			if b != null:
				b.call("gather", 0.4)
		"r":
			if b != null:
				b.call("gather", 0.3)
			QiFx.wave(player.center(), 3.0, YsFx.glow(aw), 0.26, true, 0.04)
		"e":
			QiFx.wave(player.center(), 2.2, YsFx.glow(aw), 0.2, true, 0.035)


# ---------- 吃下去 / 觉醒开场 ----------

func _eat_hit(aw: bool) -> void:
	var c := player.global_position + Vector3.UP * 0.4
	_eat_fx(c, aw)
	HeroFx.send(player, FX_EAT, c, Vector3.UP, 1000.0 if aw else 0.0)


static func _eat_fx(c: Vector3, aw: bool) -> void:
	if not YsFx.ok():
		return
	YsFx.burst(c, 3.2, aw)
	YsFx.ring(c - Vector3.UP * 0.3, Vector3.UP, 0.8, 4.0, 0.42, aw, 0.6)
	YsFx.sfx("elem_ghost_cast", -4.0, 0.86)


## 登场演出里的特效（def.cine_fx 指名）
func intro_cine(_cine: Node) -> void:
	if player == null or player.hero == null:
		return
	var c := player.global_position + Vector3.UP * 0.3
	YsFx.burst(c, 4.0, _look_aw(), true)
	YsFx.ring(c, Vector3.UP, 1.0, 6.0, 0.6, _look_aw(), 0.7, 0.2)


func _awk_hit() -> void:
	var c := player.center()
	YsFx.awk_burst(c, AWK_R, true)
	HeroFx.send(player, FX_AWK, c, Vector3.UP, AWK_R)
	for e: Node3D in _foes_in(c, AWK_R):
		var d := Proj.aim_of(e) - c
		d.y = 0.0
		_strike(e, AWK_U, {"kb": 6.0, "stun": 0.4, "pstun": 0.3, "dir": d.normalized() if d.length_squared() > 0.01 else Vector3.FORWARD})
	_spawn_cloud(c, 6.0, 3.0, true, false, CHIP_U, 3, false)
	_cam(0.2, 5.0, 0.0)
	_st("awk", 1)


# ---------- E 瘴弹 / 万瘴弹 ----------

func _e(aw: bool) -> void:
	var from := _hand_p()
	var t: Node3D = player.air.target
	var c := player.center()
	var base_to: Vector3
	if t != null and Proj.alive(t) and Proj.aim_of(t).distance_to(c) <= LOB_RANGE + 2.0:
		base_to = Proj.aim_of(t)
	else:
		var f := aim_dir(t)
		base_to = c + f * LOB_RANGE
	var fl := base_to - c
	fl.y = 0.0
	var side := fl.normalized().cross(Vector3.UP) if fl.length_squared() > 0.01 else Vector3.RIGHT
	var n := 3 if aw else 1
	for k in n:
		var to := base_to
		if aw:
			to = base_to - side * AE_SPREAD * (float(k) - 1.0)
		var d := to - from
		if d.length() > LOB_RANGE:
			to = from + d.normalized() * LOB_RANGE
		var gy := floor_y(to)
		to.y = maxf(to.y, gy + 0.3)
		var dist := from.distance_to(to)
		var dur := maxf(dist / LOB_SPEED, 0.3)
		var kk := k
		var to2 := to
		_after(0.11 * float(k), func() -> void: _lob_one(from, to2, dur, aw, kk))
	_st("e_cast", 1)


func _lob_one(from: Vector3, to: Vector3, dur: float, aw: bool, _k: int) -> void:
	var r := AE_R if aw else E_R
	var node := YsFx.lob(from, to, dur, aw, r)
	var dist := from.distance_to(to)
	HeroFx.send(player, FX_LOB, from, (to - from).normalized(), round(dist * 10.0) + (10000.0 if aw else 0.0))
	_lobs.append({"from": from, "to": to, "arc": YsFx.arc_h(dist), "dur": dur, "t": 0.0, "aw": aw, "wr": weakref(node) if node != null else null,
			"r": r, "life": AE_LIFE if aw else E_LIFE, "u": AE_U if aw else E_U, "chips": E_CHIPS, "gen": _gen})
	Sfx.play("elem_ghost_cast", -11.0, 0.94)


func _lobs_tick(cdt: float) -> void:
	for k in range(_lobs.size() - 1, -1, -1):
		var L: Dictionary = _lobs[k]
		if int(L["gen"]) != _gen:
			_lobs.remove_at(k)
			continue
		L["t"] = float(L["t"]) + cdt
		var u := clampf(float(L["t"]) / float(L["dur"]), 0.0, 1.0)
		var p := YsFx.arc_at(L["from"], L["to"], float(L["arc"]), u)
		var hit: Node3D = null
		for e: Node3D in _foes():
			if Proj.aim_of(e).distance_to(p) <= LOB_HIT_R + Proj.body_r(e):
				hit = e
				break
		var ground := u > 0.3 and p.y <= floor_y(p) + 0.15
		if hit == null and not ground and u < 1.0:
			continue
		_lobs.remove_at(k)
		var nd: Node3D = (L["wr"] as WeakRef).get_ref() as Node3D if L["wr"] != null else null
		YsFx.lob_pop(nd)
		var at := p
		if hit != null:
			var dd := (Proj.aim_of(hit) - player.center())
			if _strike(hit, float(L["u"]), {"kb": 4.0, "stun": 0.35, "pstun": 0.3, "ranged": true, "dir": dd.normalized() if dd.length_squared() > 0.01 else Vector3.FORWARD}):
				YsFx.hit_ring(Proj.aim_of(hit), dd.normalized(), bool(L["aw"]), true)
				_st("e_direct", 1)
				stat["e_hit_ms"] = Time.get_ticks_msec()
			else:
				_st("e_blocked", 1)
		elif u >= 1.0:
			at = L["to"]
		var c := at
		var gy := floor_y(at)
		if at.y - gy < 1.2:
			c = Vector3(at.x, gy + float(L["r"]) * 0.45, at.z)      # 贴地炸的雾往上鼓（雾心抬到半个雾高）
		_spawn_cloud(c, float(L["r"]), float(L["life"]), bool(L["aw"]), false, CHIP_U, int(L["chips"]), false)
		_st("e_burst", 1)


# ---------- 雾 ----------

func _spawn_cloud(c: Vector3, r: float, life: float, aw: bool, heavy: bool, chip_u: float, cap: int, big: bool) -> Node3D:
	# 最多 4 团：顶掉最老的
	_clouds = _clouds.filter(func(cd: Dictionary) -> bool:
		var n: Node = (cd["wr"] as WeakRef).get_ref() as Node
		return n != null and is_instance_valid(n) and not bool(n.get("ending")))
	while _clouds.size() >= CLOUD_MAX:
		var old: Dictionary = _clouds.pop_front()
		var on: Node = (old["wr"] as WeakRef).get_ref() as Node
		if on != null:
			on.call("end_now")
			HeroFx.send(player, FX_CLOUD_END, (on as Node3D).global_position, Vector3.UP, float(old["cid"]))
	_cid = (_cid + 1) % 100
	var gy := floor_y(c)
	var n := YsCloud.spawn(c, r, life, aw, heavy, true, _cid, gy)
	if n == null:
		return null
	_clouds.append({"wr": weakref(n), "cid": _cid, "u": chip_u, "cap": cap, "chip": {}})
	YsFx.burst(c, minf(r, 8.0), aw, big or r >= 8.0)
	var flags := (1 if aw else 0) + (2 if heavy else 0) + (4 if big or r >= 8.0 else 0)
	HeroFx.send(player, FX_CLOUD, c, Vector3.UP, round(r * 10.0) + 1000.0 * floorf(life) + 10000.0 * float(flags) + 100000.0 * float(_cid))
	_st("cloud_n", 1)
	return n


## 本机的雾里有没有这一点
func in_fog(p: Vector3, br := 0.3) -> bool:
	for cd: Dictionary in _clouds:
		var n: Node = (cd["wr"] as WeakRef).get_ref() as Node
		if n != null and is_instance_valid(n) and bool(n.call("contains", p, br)):
			return true
	return false


func foe_in_fog(e: Node3D) -> bool:
	return e != null and is_instance_valid(e) and in_fog(Proj.aim_of(e), Proj.body_r(e))


func _clouds_tick(cdt: float, dt: float) -> void:
	var live: Array = []
	for cd: Dictionary in _clouds:
		var n: Node = (cd["wr"] as WeakRef).get_ref() as Node
		if n != null and is_instance_valid(n) and not bool(n.get("ending")):
			live.append(cd)
	_clouds = live
	# 瘴蚀：雾里每秒一下（只扣血不打断），一团雾里每人最多 cap 下
	var in_now := {}
	for cd: Dictionary in _clouds:
		var n: Node = (cd["wr"] as WeakRef).get_ref() as Node
		var ch: Dictionary = cd["chip"]
		for e: Node3D in _foes():
			var iid := e.get_instance_id()
			if not bool(n.call("contains", Proj.aim_of(e), Proj.body_r(e))):
				continue
			in_now[iid] = e
			var rec: Array = ch.get(iid, [CHIP_GAP * 0.5, 0])      # 进雾 0.5 秒第一下、之后每秒一下（5 秒的雾正好 5 下）
			rec[0] = float(rec[0]) + cdt
			if float(rec[0]) >= CHIP_GAP and int(rec[1]) < int(cd["cap"]):
				rec[0] = float(rec[0]) - CHIP_GAP
				rec[1] = int(rec[1]) + 1
				if _strike(e, float(cd["u"]), {"kb": 0.0, "stun": 0.0, "pstun": 0.0, "chip": true, "dir": Vector3.UP}):
					_st("chip_n", 1)
					if YsFx.ok():
						Vfx.hit(Proj.aim_of(e), Vector3.UP, YsFx.green(false), 0.4)
			ch[iid] = rec
	# 透视：雾里的敌人淡入描边，出雾淡出（最近的几个）
	var cap := XRAY_MAX_LITE if Vfx.lite else XRAY_MAX
	var c := player.center()
	var cand: Array = in_now.values()
	cand.sort_custom(func(a: Node3D, b: Node3D) -> bool: return Proj.aim_of(a).distance_to(c) < Proj.aim_of(b).distance_to(c))
	var want := {}
	for i in mini(cand.size(), cap):
		want[(cand[i] as Node3D).get_instance_id()] = cand[i]
	for iid: Variant in want.keys():
		if not _xr.has(iid):
			_xr[iid] = {"wr": weakref(want[iid]), "k": 0.0}
	var aw := _look_aw()
	for iid: Variant in _xr.keys():
		var rec2: Dictionary = _xr[iid]
		var e2: Node3D = (rec2["wr"] as WeakRef).get_ref() as Node3D
		if e2 == null or not is_instance_valid(e2):
			_xr.erase(iid)
			continue
		var tk := 1.0 if want.has(iid) and Proj.alive(e2) else 0.0
		rec2["k"] = move_toward(float(rec2["k"]), tk, dt / 0.25)
		YsFx.xray(e2, float(rec2["k"]), aw)
		if float(rec2["k"]) <= 0.0:
			_xr.erase(iid)
	stat["xray_n"] = _xr.size()
	# 自己在不在自己的雾里：瘴行（移速 / 镜头 / 淡紫 / 残影 / 第 17 位）
	self_fog = in_fog(player.center(), 0.2)
	_fog_k = move_toward(_fog_k, 1.0 if self_fog else 0.0, dt / 0.3)
	var b := _body()
	if b != null:
		b.call("set_shroud", self_fog)
	if self_fog:
		YsVeil.hunt()
		_ghost_t -= dt
		if _ghost_t <= 0.0 and player.velocity.length() > 2.5 and player.visual != null:
			_ghost_t = 0.12
			Vfx.body_ghost(player.visual, YsFx.glow(_look_aw()), 0.42, 0.3)
		stat["fog_t"] = float(stat.get("fog_t", 0.0)) + dt


func _clouds_end_all() -> void:
	for cd: Dictionary in _clouds:
		var n: Node = (cd["wr"] as WeakRef).get_ref() as Node
		if n != null and is_instance_valid(n):
			n.call("end_now")
			HeroFx.send(player, FX_CLOUD_END, (n as Node3D).global_position, Vector3.UP, float(cd["cid"]))
	_clouds.clear()
	for iid: Variant in _xr.keys():
		var e: Node3D = ((_xr[iid] as Dictionary)["wr"] as WeakRef).get_ref() as Node3D
		if e != null:
			YsFx.xray(e, 0.0, false)
	_xr.clear()


func move_k() -> float:
	if not self_fog:
		return 1.0
	return FOG_MOVE * (1.0 + SOUL_MOVE * float(souls))


func net_bits() -> int:
	return FORM_FLAG if self_fog else 0


func cam_req() -> Dictionary:
	if _fog_k <= 0.001:
		return {}
	return {"fov": -4.0 * _fog_k, "lag": 0.12 * _fog_k}


# ---------- Z 噬魂爪 / 噬魂连爪 ----------

func _z_start(aw: bool, look_aw: bool) -> void:
	var t: Node3D = player.air.target
	var c := player.center()
	var dir := aim_dir(t)
	var ln := Z_DASH
	if t != null and Proj.alive(t):
		var d := Proj.aim_of(t).distance_to(c)
		if d <= Z_DASH + Z_REACH + 1.0:
			ln = clampf(d - 1.5, 0.5, Z_DASH)
	_claw = {"dir": dir, "len": ln, "from": c, "aw": aw, "gen": _gen, "done": false}
	YsFx.claw(player, dir, Z_WIND, Z_HIT, look_aw)
	HeroFx.send(player, FX_CLAW, c, dir, round(ln * 10.0) + (1000.0 if look_aw else 0.0))
	Sfx.play("elem_ghost_cast", -10.0, 0.91)
	_st("z_cast", 1)


## 扑：Z_WIND ~ Z_HIT 之间按定死的方向推（招式是 root：air_melee 每帧把 drive_vel 清零，kit 的 tick 在它之后、移动之前）
func _claw_tick(dt: float) -> void:
	if _claw.is_empty() or bool(_claw["done"]) or int(_claw["gen"]) != _gen:
		return
	var air := player.air
	var mid := str(air.move_id)
	if air.state != air.A.ATTACK or not (mid == "ys8_z" or mid == "ys8_az"):
		_claw["done"] = true
		return
	var t := float(air.get("_t"))
	if t >= Z_WIND and t < Z_HIT:
		# 按「还差多远 / 还剩多久」推：低帧率时 0.17 秒的窗口只有 4~5 帧，按固定速度推会少扑一截（PvP 实测少 0.6 米 → 爪够不着）
		var dir: Vector3 = _claw["dir"]
		var ln := float(_claw["len"])
		var left := ln - (player.center() - (_claw["from"] as Vector3)).dot(dir)
		var tl := maxf(Z_HIT - t, maxf(dt, 1.0 / 120.0))
		air.drive_vel = dir * clampf(left / tl, 0.0, ln / (Z_HIT - Z_WIND) * 1.8)


func _z_hit() -> void:
	if _claw.is_empty() or int(_claw["gen"]) != _gen:
		return
	_claw["done"] = true
	var aw := bool(_claw["aw"])
	var dir: Vector3 = _claw["dir"]
	var from: Vector3 = _claw["from"]
	var c := player.center()
	var length := maxf(from.distance_to(c), float(_claw.get("len", 0.0)) * 0.9) + Z_REACH      # 被挡住少扑一点也照样够得着
	var e := _first_on_line(from, dir, length, Z_W)
	var tip := c + dir * Z_REACH
	YsFx.rake(tip, dir, _look_aw(), aw)
	if e == null:
		_st("z_miss", 1)
		return
	_claw_strike(e, dir, aw, false)
	if aw:
		var wr: WeakRef = weakref(e)
		_after(AZ_GAP - 0.12, func() -> void:
			YsFx.claw(player, dir, 0.08, 0.12, _look_aw(), 1.4, true)
			HeroFx.send(player, FX_CLAW, player.center(), dir, round(Z_REACH * 10.0) + 1000.0 + 500.0))
		_after(AZ_GAP, func() -> void:
			var n: Node3D = wr.get_ref() as Node3D
			if n == null or not Proj.alive(n):
				return
			var d2 := player.center() + dir * Z_REACH - Proj.aim_of(n)
			if d2.length() > Z_REACH + Z_W + 4.0:
				_st("z2_miss", 1)
				return
			YsFx.rake(Proj.aim_of(n), -dir, true, true)
			_claw_strike(n, dir, true, true))


## 抓中一下：雾里 +0.2 + 扯魂 + 偷冷却；觉醒每下都噬魂、第二抓往回拖 3 米
func _claw_strike(e: Node3D, dir: Vector3, aw: bool, second: bool) -> void:
	var fog := foe_in_fog(e)
	var u := (AZ_U if aw else Z_U) + (Z_FOG_BONUS if fog and not aw else 0.0)
	var ec := Proj.aim_of(e)
	var to_me := player.center() - ec
	var pd := to_me.normalized() if to_me.length_squared() > 0.01 else -dir
	# 觉醒连爪的第一下几乎不推（留在爪下等第二下往回拖）；平时一抓推开 5
	var opt := {"kb": 1.0 if aw else 5.0, "stun": 0.55 if aw else 0.5, "pstun": 0.45 if aw else 0.4, "dir": (dir + Vector3.UP * 0.12).normalized()}
	if second:
		var pull := minf(AZ_PULL, maxf(to_me.length() - 1.6, 0.0))
		opt = {"pull": true, "kb": _pull_kb(e, pull), "stun": 0.55, "pstun": 0.45, "dir": (pd + Vector3.UP * 0.1).normalized()}
		_drag(e, pd * pull, 0.2)
	if not _strike(e, u, opt):
		_st("z_blocked", 1)
		return
	_st("z_hit", 1)
	stat["z_last_u"] = u
	stat["z_fog"] = fog
	YsFx.hit_ring(ec, -pd, _look_aw(), true)
	Combat.hitstop(0.05)
	_cam(0.14, 0.0, 0.0)
	Sfx.play("punch_heavy", -6.0, 0.8)
	if fog or aw:
		YsFx.soul_rip(e, player.center(), _look_aw())
		HeroFx.send(player, FX_REND, ec, pd, 0.0 + (1000.0 if _look_aw() else 0.0))
		_soul_add(1, ec)
		if fog and not aw:
			for i in [0, 2]:
				cds[i] = maxf(cds[i] - Z_STEAL, 0.0)
				cds_aw[i] = maxf(cds_aw[i] - Z_STEAL, 0.0)
			_st("z_steal", 1)


# ---------- Q 瘴域 / 瘴海 ----------

func _q(aw: bool) -> void:
	var c := player.center()
	if aw:
		_spawn_cloud(c, AQ_R, AQ_LIFE, true, true, AQ_CHIP_U, AQ_CHIPS, true)
	else:
		_spawn_cloud(c, Q_R, Q_LIFE, _look_aw(), false, CHIP_U, Q_CHIPS, true)
	_cam(0.12, 3.0, 0.0)
	Sfx.play("elem_ghost_cast", -10.0, 0.86)
	_st("q_cast", 1)


# ---------- R 魂潮 ----------

func _r() -> void:
	var n := souls
	var from := _hand_p()
	var aw := _look_aw()
	var targets := _r_targets()
	var cnt := maxi(n, 1)
	var base := aim_dir(player.air.target)
	var side := base.cross(Vector3.UP).normalized() if absf(base.y) < 0.95 else Vector3.RIGHT
	for k in cnt:
		var spread := 0.0 if cnt == 1 else (float(k) / float(cnt - 1) - 0.5) * 1.1
		var d := (base + side * spread + Vector3.UP * 0.22).normalized()
		var tg: Node3D = targets[k % targets.size()] if not targets.is_empty() else null
		var h := YsHead.spawn(from + d * 0.5, d, aw, true, tg, 0.06 * float(k))
		if h != null:
			_heads.append({"wr": weakref(h), "u": R_U if n > 0 else R_EMPTY_U, "aw": aw, "gen": _gen})
		HeroFx.send(player, FX_SKULL, from + d * 0.5, d, float(k) + (1000.0 if aw else 0.0))
	# 回血：每颗魂 2%（真人对打 1%）
	if n > 0:
		var pvp := false
		for e: Node3D in targets:
			if bool(player.air._pvp(e)):
				pvp = true
		var heal := float(n) * (R_HEAL_PVP if pvp else R_HEAL)
		var hp0: float = player.melee.hp
		player.melee.hp = minf(hp0 + heal, player.melee.HP_MAX)
		stat["r_heal"] = float(player.melee.hp) - hp0
	stat["r_heads"] = cnt
	stat["r_souls"] = n
	_set_souls(0)
	QiFx.wave(from, 3.5, YsFx.glow(aw), 0.3, false, 0.05)
	CgFx.ring_warp(from + base * 0.8, base, 2.2, YsFx.glow(aw), 0.35, 0.05)
	YsFx.DragonBreath.needles_p(from, base, 3, YsFx.puff_pal(aw), 3.2, 0.3, 0.08, 14)
	YsFx.sfx("elem_ghost_cast", -5.0, 1.09)
	Sfx.play("elem_ghost_cast", -9.0, 0.91)
	_cam(0.12, 3.0, 0.0)
	_st("r_cast", 1)


## 鬼头追谁：雾里有人 = 一群鬼头分给雾里的人（近的先、轮着分）；雾里没人 = 全扑当前目标（没有就最近的那个）
func _r_targets() -> Array:
	var c := player.center()
	var fog: Array = []
	for e: Node3D in _foes():
		if Proj.aim_of(e).distance_to(c) <= R_RANGE + Proj.body_r(e) and foe_in_fog(e):
			fog.append(e)
	if not fog.is_empty():
		fog.sort_custom(func(a: Node3D, b: Node3D) -> bool: return Proj.aim_of(a).distance_to(c) < Proj.aim_of(b).distance_to(c))
		return fog
	var t: Node3D = player.air.target
	if t != null and Proj.alive(t) and Proj.aim_of(t).distance_to(c) <= R_RANGE + Proj.body_r(t):
		return [t]
	var n := _nearest_foe(c, R_RANGE)
	return [n] if n != null else []


func _heads_tick() -> void:
	for k in range(_heads.size() - 1, -1, -1):
		var hd: Dictionary = _heads[k]
		var h: Node3D = (hd["wr"] as WeakRef).get_ref() as Node3D
		if h == null or not is_instance_valid(h) or bool(h.get("popped")) or int(hd["gen"]) != _gen:
			if h != null and is_instance_valid(h) and int(hd["gen"]) != _gen:
				h.call("pop")
			_heads.remove_at(k)
			continue
		if float(h.get("_delay")) > 0.0:
			continue
		var p: Vector3 = h.call("pos")
		var pr: Vector3 = h.get("prev")
		for e: Node3D in _foes():
			# 按这一帧走过的线段判（低帧率时一帧飞一米多，只看终点会穿过去）
			if _seg_d(pr, p, Proj.aim_of(e)) > HEAD_HIT_R + Proj.body_r(e):
				continue
			var v: Vector3 = h.get("vel")
			if _strike(e, float(hd["u"]), {"kb": 3.0, "stun": 0.25, "pstun": 0.2, "ranged": true, "dir": v.normalized()}):
				_st("r_hits", 1)
				YsFx.soul_rip(e, player.center(), bool(hd["aw"]))
				var to_me := (player.center() - Proj.aim_of(e)).normalized()
				HeroFx.send(player, FX_REND, Proj.aim_of(e), to_me, 1.0 + (1000.0 if bool(hd["aw"]) else 0.0))
			else:
				_st("r_blocked", 1)
			h.call("pop")
			_heads.remove_at(k)
			break


# ---------- 终结 百鬼夜噬 ----------

func _fin_cast() -> void:
	Sfx.fin("youzhang_shihun", F_BITE + F_DROP)
	var c := player.center()
	var t := _nearest_foe(c, F_RANGE)
	var at: Vector3
	if t != null:
		at = Proj.aim_of(t)
	else:
		var f := player.air._fwd() as Vector3
		f.y = 0.0
		at = c + (f.normalized() if f.length_squared() > 0.01 else Vector3.FORWARD) * F_AHEAD
	_fin = {"t": 0.0, "wr": weakref(t) if t != null else null, "at": at, "aw": true, "locked": false, "sk": null, "gen": _gen,
			"souls": souls, "stage": 0}
	_vapor = 0.0
	YsFx.fin_stream(c, at, F_FLOW, true)
	var dv := at - c
	HeroFx.send(player, FX_FIN_GATHER, c, dv.normalized() if dv.length_squared() > 0.01 else Vector3.FORWARD, minf(dv.length(), 400.0))
	_cam(0.15, 0.0, 0.0)
	_st("fin_cast", 1)


func _fin_tick(dt: float) -> void:
	# 化雾的身体：淡出 / 淡回
	_vapor_tick(dt)
	if _fin.is_empty():
		return
	if int(_fin["gen"]) != _gen:
		_fin = {}
		_vapor = 1.0
		return
	_fin["t"] = float(_fin["t"]) + Combat.cdt(dt)
	var t := float(_fin["t"])
	var tw: Node3D = (_fin["wr"] as WeakRef).get_ref() as Node3D if _fin["wr"] != null else null
	if not bool(_fin["locked"]) and tw != null and Proj.alive(tw):
		_fin["at"] = Proj.aim_of(tw)
	if t >= F_LOCK:
		_fin["locked"] = true
	var at: Vector3 = _fin["at"]
	var stage := int(_fin["stage"])
	if stage == 0 and t >= F_FLOW:
		_fin["stage"] = 1
		var sk := YsFx.fin_skull(_skull_at(at), F_SKULL_S, F_GROW, true)
		_fin["sk"] = weakref(sk) if sk != null else null
		var gy := floor_y(at)
		YsFx.warn(Vector3(at.x, maxf(gy + 0.1, at.y - 1.4), at.z), F_R, F_BITE + F_DROP - F_FLOW, true)
		if Vfx.root != null and sk != null:
			Vfx.root.set_meta("ys8_fin_sk", weakref(sk))
	elif stage == 1 and t >= F_BITE:
		_fin["stage"] = 2
		var sk2: Node3D = (_fin["sk"] as WeakRef).get_ref() as Node3D if _fin["sk"] != null else null
		var gy2 := floor_y(at)
		var ground := Vector3(at.x, gy2, at.z)
		YsFx.fin_bite(sk2, ground, at + Vector3.UP * 0.6, F_R, F_DROP, true)
		HeroFx.send(player, FX_FIN_BITE, at, Vector3.UP, F_R)
	elif stage == 2 and t >= F_BITE + F_DROP:
		_fin["stage"] = 3
		_fin_land(at)
	elif stage == 3 and t >= F_BITE + F_DROP + 0.12:
		_fin = {}
		_vapor = 1.0
		finish_all()


func _fin_land(at: Vector3) -> void:
	var n := 0
	var tot := 0.0
	var sl := int(_fin.get("souls", 0))
	var u := F_U + F_PER * float(mini(sl, SOUL_MAX))
	for e: Node3D in _foes():
		var p := Proj.aim_of(e)
		var h := Vector2(p.x - at.x, p.z - at.z).length()
		if h > F_R + Proj.body_r(e) or absf(p.y - at.y) > 3.6:
			continue
		var d := p - at
		d.y = 0.0
		if _strike(e, u, {"kb": 16.0, "stun": 1.0, "pstun": 0.7, "heavy": true, "brk": true, "launch": "up",
				"dir": ((d.normalized() if d.length_squared() > 0.04 else Vector3.FORWARD) * 0.3 + Vector3.UP).normalized()}):
			n += 1
			tot += u
			YsFx.soul_rip(e, at + Vector3.UP * 3.0, true)
	_set_souls(0)
	var gy := floor_y(at)
	if at.y - gy < 3.0:
		blast(Vector3(at.x, gy, at.z), 3.6, 1.3)
	_spawn_cloud(at, F_CLOUD_R, F_CLOUD_LIFE, true, false, CHIP_U, 6, true)
	stat["fin_cloud_r"] = F_CLOUD_R
	YsFx.manga(at, 0.18)
	Combat.hitstop(0.12)
	_cam(0.55, 10.0, 0.35)
	if player.cam != null and player.cam.has_method("slam"):
		player.cam.slam(1.0)
	_st("fin_land", 1)
	stat["fin_hits"] = n
	stat["fin_u"] = tot


## 化雾：本机身体淡出 / 淡回（ghost_alpha 整棵 visual；化雾中 0、0.2 秒淡回）
func _vapor_tick(dt: float) -> void:
	var tgt := _vapor
	if absf(_vapor_set - tgt) < 0.001:
		return
	_vapor_set = move_toward(_vapor_set, tgt, dt / (0.12 if tgt < _vapor_set else 0.2))
	if player.visual != null and is_instance_valid(player.visual):
		ghost_alpha(player.visual, _vapor_set)


# ---------- 魂食 ----------

func _soul_add(n: int, from: Vector3) -> void:
	var before := souls
	_set_souls(souls + n)
	if souls > before:
		YsFx.soul_fly(from, player, 0.42, _look_aw())
		_st("soul_gain", souls - before)


func _set_souls(n: int) -> void:
	n = clampi(n, 0, SOUL_MAX)
	if n == souls:
		var b0 := _body()
		if b0 != null:
			b0.call("set_souls", n)
		return
	souls = n
	var b := _body()
	if b != null:
		b.call("set_souls", n)
	HeroFx.send(player, FX_SOULS, player.center(), Vector3.UP, float(n))
	stat["souls"] = n


## 英雄的 M1 打中雾里的人：每 2 下 +1 魂（combat_event "air_hit"，layer = false 是英雄的招）
func _on_combat(kind: String, info: Dictionary) -> void:
	if kind != "air_hit" or bool(info.get("layer", false)) or not _fruit_on():
		return
	var t: Variant = info.get("t")
	if not (t is Node3D) or not is_instance_valid(t):
		return
	if not foe_in_fog(t as Node3D):
		return
	_m1_n += 1
	_st("m1_fog", 1)
	if _m1_n % 2 == 0:
		_soul_add(1, Proj.aim_of(t as Node3D))
		YsFx.soul_rip(t as Node3D, player.center(), _look_aw())
		HeroFx.send(player, FX_REND, Proj.aim_of(t as Node3D), (player.center() - Proj.aim_of(t as Node3D)).normalized(), 0.0 + (1000.0 if _look_aw() else 0.0))


# ---------- 判定小工具 ----------

func _foes() -> Array:
	var out: Array = []
	if player == null or not player.is_inside_tree():
		return out
	for e: Node3D in Proj.targets(player.get_tree()):
		if Proj.alive(e):
			out.append(e)
	return out


func _foes_in(c: Vector3, r: float) -> Array:
	var out: Array = []
	for e: Node3D in _foes():
		if Proj.aim_of(e).distance_to(c) <= r + Proj.body_r(e):
			out.append(e)
	return out


func _nearest_foe(c: Vector3, r: float) -> Node3D:
	var best: Node3D = null
	var bd := r
	for e: Node3D in _foes():
		var d := Proj.aim_of(e).distance_to(c) - Proj.body_r(e)
		if d <= bd:
			bd = d
			best = e
	return best


## 点 q 到线段 a → b 的距离
static func _seg_d(a: Vector3, b: Vector3, q: Vector3) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 1e-8:
		return q.distance_to(a)
	return q.distance_to(a + ab * clampf((q - a).dot(ab) / l2, 0.0, 1.0))


func _near_line(e: Node3D, from: Vector3, dir: Vector3, length: float, width: float) -> bool:
	var v := Proj.aim_of(e) - from
	var along := v.dot(dir)
	if along < -1.0 or along > length + Proj.body_r(e):
		return false
	return (v - dir * along).length() <= width + Proj.body_r(e)


func _first_on_line(from: Vector3, dir: Vector3, length: float, width: float) -> Node3D:
	var best: Node3D = null
	var bd := INF
	for e: Node3D in _foes():
		if not _near_line(e, from, dir, length, width):
			continue
		var along := (Proj.aim_of(e) - from).dot(dir)
		if along < bd:
			bd = along
			best = e
	return best


## 打一下：伤害按单位（熟练倍率 _hit_one 里乘）；返回打中没有
func _strike(e: Node3D, u: float, opt: Dictionary) -> bool:
	if e == null or not Proj.alive(e):
		return false
	var d: Vector3 = opt.get("dir", Vector3.ZERO)
	if d.length_squared() < 1e-4:
		var v := Proj.aim_of(e) - player.center()
		d = v.normalized() if v.length_squared() > 0.01 else Vector3.FORWARD
	var info := {"dmg": units(u), "kb": float(opt.get("kb", 4.0)), "stun": float(opt.get("stun", 0.4)), "pstun": float(opt.get("pstun", 0.3)),
			"heavy": bool(opt.get("heavy", false)), "brk": bool(opt.get("brk", false)), "launch": str(opt.get("launch", "")), "dir": d}
	if bool(opt.get("chip", false)):
		info["chip"] = true
	if bool(opt.get("ranged", false)):
		info["ranged"] = true
	info["contact"] = Proj.aim_of(e) - d * minf(Proj.body_r(e), 0.8)
	if bool(opt.get("pull", false)) and float(info["kb"]) > 0.0 and bool(player.air._pvp(e)):
		# 真人拽人：命中包的方向写成「打过去」的方向（对方护体只认正面来的），kb 取负 = 往回拽（推力 = 方向 × kb，和原来一样）
		info["dir"] = -d
		info["kb"] = -float(info["kb"])
		info["contact"] = Proj.aim_of(e) + d * minf(Proj.body_r(e), 0.8)
	return _hit_one(e, info) >= 0


## 拉人的击退速度（同引魂铃：真人 / AI 斗法者按受击衰减反推，木桩按它自己的衰减）
func _pull_kb(e: Node3D, dist: float) -> float:
	if dist <= 0.05:
		return 0.0
	if e is EnemyDummy:
		if int((e as EnemyDummy).kind) == 0:
			return 2.0
		return 5.0 * dist if dist <= 1.8 else 9.0 + (dist - 1.8) * 0.7
	if e.has_method("pvp_peer") or e.has_method("time_to_hit"):
		return clampf(sqrt(60.0 * dist), 5.0, 26.0)
	return 3.0


var _drags: Array = []          # [WeakRef, 起点, 终点, 已过, 时长]


## 拖位置：地上的木桩、本机的野怪；联机木偶 / 真人 / 浮空桩不拖（它们靠击退）
func _drag(e: Node3D, delta: Vector3, dur: float) -> void:
	if e == null or not is_instance_valid(e) or delta.length_squared() < 0.04:
		return
	if e is EnemyDummy:
		if int((e as EnemyDummy).kind) != 0:
			return
	elif e.has_method("pvp_peer") or e.has_method("time_to_hit"):
		return
	else:
		var pv: Variant = e.get("puppet")
		if pv is bool and bool(pv):
			return
	var from := e.global_position
	var to := from + delta
	if from.y - floor_y(from) < 0.3:
		to.y = floor_y(to)
	_drags.append([weakref(e), from, to, 0.0, maxf(dur, 0.05)])


# ---------- 每帧 ----------

func _after(sec: float, fn: Callable) -> void:
	_evs.append([maxf(sec, 0.0), _gen, fn])


func _tick(dt: float) -> void:
	var cdt := Combat.cdt(dt)
	if not _evs.is_empty():
		var due: Array = []
		for k in range(_evs.size() - 1, -1, -1):
			var ev: Array = _evs[k]
			ev[0] = float(ev[0]) - cdt
			if float(ev[0]) <= 0.0:
				_evs.remove_at(k)
				due.append(ev)
		due.reverse()
		for ev: Array in due:
			if int(ev[1]) == _gen and _fruit_on():
				(ev[2] as Callable).call()
	_lobs_tick(cdt)
	_claw_tick(dt)
	_heads_tick()
	_clouds_tick(cdt, dt)
	_fin_tick(dt)
	for k in range(_drags.size() - 1, -1, -1):
		var dg: Array = _drags[k]
		var n: Node3D = (dg[0] as WeakRef).get_ref() as Node3D
		if n == null or not is_instance_valid(n):
			_drags.remove_at(k)
			continue
		dg[3] = float(dg[3]) + cdt
		var u := clampf(float(dg[3]) / float(dg[4]), 0.0, 1.0)
		n.global_position = (dg[1] as Vector3).lerp(dg[2] as Vector3, 1.0 - (1.0 - u) * (1.0 - u))
		if u >= 1.0:
			_drags.remove_at(k)


# ---------- 传承开始 / 结束（常驻外形挂在这里）----------

func on_fruit_begin() -> void:
	super.on_fruit_begin()
	_evs.clear()
	_lobs.clear()
	_heads.clear()
	_drags.clear()
	_claw = {}
	_fin = {}
	_m1_n = 0
	souls = 0
	self_fog = false
	_fog_k = 0.0
	_vapor = 1.0
	_st("eat", 1)
	Look.attach_half(player.hero, _look_aw())
	_set_souls(0)
	if not _conn and player.melee != null:
		player.melee.combat_event.connect(_on_combat)
		_conn = true


func on_fruit_end() -> void:
	# 雾不收：到时自己散（终结「原地留 10 米瘴雾 6 秒」就是在传承收掉之后；之后不再算瘴蚀 / 透视），只清透视描边
	for iid: Variant in _xr.keys():
		var xe: Node3D = ((_xr[iid] as Dictionary)["wr"] as WeakRef).get_ref() as Node3D
		if xe != null:
			YsFx.xray(xe, 0.0, false)
	_xr.clear()
	_clouds.clear()
	for hd: Dictionary in _heads:
		var h: Node3D = (hd["wr"] as WeakRef).get_ref() as Node3D
		if h != null and is_instance_valid(h):
			h.call("pop")
	_heads.clear()
	_lobs.clear()
	_evs.clear()
	_drags.clear()
	_claw = {}
	_fin = {}
	souls = 0
	self_fog = false
	_fog_k = 0.0
	_vapor = 1.0
	_vapor_set = 1.0
	if player.visual != null and is_instance_valid(player.visual):
		ghost_alpha(player.visual, 1.0)
	if _conn and player.melee != null and player.melee.combat_event.is_connected(_on_combat):
		player.melee.combat_event.disconnect(_on_combat)
	_conn = false
	Look.detach_half(player.hero, 0.25)
	HeroFx.send(player, FX_END, player.global_position, Vector3.UP, 0.0)
	_end_fx(player.center())
	super.on_fruit_end()


static func _end_fx(c: Vector3) -> void:
	if YsFx.ok():
		YsFx.puff_burst(c, 10, 2.5, 0.5, 1.2, false, 0.6, 0.6)


func _layer_awaken() -> void:
	Look.set_half_aw(player.hero, _look_aw())


func _layer_awake_end() -> void:
	Look.set_half_aw(player.hero, false)


# ---------- 小工具 ----------

func _body() -> Node3D:
	return YsBody.of(player.hero) if player != null and player.hero != null else null


func _hand_p() -> Vector3:
	var b := _body()
	if b != null:
		return b.call("hand_r_pos")
	return player.center() + aim_dir(player.air.target) * 0.7 + Vector3.UP * 0.3


func _cam(trauma: float, fov: float, impact: float) -> void:
	var cam: Node = player.cam
	if cam == null:
		return
	if trauma > 0.0 and cam.has_method("add_trauma"):
		cam.call("add_trauma", trauma)
	if fov > 0.0 and cam.has_method("fov_punch"):
		cam.call("fov_punch", fov)
	if impact > 0.0 and cam.has_method("impact"):
		cam.call("impact", impact)


func _st(k: String, add: int) -> void:
	stat[k] = int(stat.get(k, 0)) + add


# ---------- 联机画面（别人机器上）----------

static func remote_fx(kind: int, pos: Vector3, dir: Vector3, roll: float, _col: Color) -> void:
	match kind:
		FX_EAT:
			_eat_fx(pos, roll >= 1000.0)
		FX_END:
			_end_fx(pos + Vector3.UP)
		FX_LOB:
			var aw := roll >= 10000.0
			var dist := fmod(roll, 10000.0) / 10.0
			var to := pos + dir.normalized() * dist
			YsFx.lob(pos, to, maxf(dist / LOB_SPEED, 0.3), aw, AE_R if aw else E_R)
		FX_CLOUD:
			var id := int(roll / 100000.0)
			var rest := roll - float(id) * 100000.0
			var flags := int(rest / 10000.0)
			rest -= float(flags) * 10000.0
			var life := floorf(rest / 1000.0)
			var r := (rest - life * 1000.0) / 10.0
			var aw2 := (flags & 1) != 0
			var heavy := (flags & 2) != 0
			var big := (flags & 4) != 0
			var nl := YsFx.lob_near(pos, 7.0)
			if nl != null:
				YsFx.lob_pop(nl)
			YsCloud.spawn(pos, r, life, aw2, heavy, false, id, _ground_at(pos))
			YsFx.burst(pos, minf(r, 8.0), aw2, big)
		FX_CLOUD_END:
			if HeroFx.ok():
				var cl := YsCloud.find(Vfx.root.get_tree(), int(roll), false)
				if cl != null:
					cl.call("end_now")
		FX_CLAW:
			var aw3 := roll >= 1000.0
			var left := fmod(roll, 1000.0) >= 500.0
			var who := _node_near(pos, 3.0)
			if who != null:
				if left:
					YsFx.claw(who, dir, 0.08, 0.12, aw3, 1.4, true)
				else:
					YsFx.claw(who, dir, Z_WIND, Z_HIT, aw3)
				_later_rake(who, dir, aw3, 0.12 if left else Z_HIT)
		FX_REND:
			var aw4 := roll >= 1000.0
			var v := fmod(roll, 1000.0)
			var src := _node_near(pos, 2.5)
			if src != null:
				YsFx.soul_rip(src, pos + dir * 4.0, aw4)
			if v >= 0.5:
				if HeroFx.ok():
					for h: Node in Vfx.root.get_tree().get_nodes_in_group(YsHead.GROUP):
						if is_instance_valid(h) and not bool(h.get("local")) and not bool(h.get("popped")) and (h as Node3D).global_position.distance_to(pos) < 3.5:
							h.call("pop")
							break
			else:
				YsFx.hit_ring(pos, -dir, aw4, true)
		FX_SOULS:
			var who2 := _node_near(pos, 2.5)
			if who2 != null:
				var hero: Variant = who2.get("hero")
				if hero is Node3D:
					Look.set_souls(hero as Node3D, int(round(roll)))
		FX_SKULL:
			var aw5 := roll >= 1000.0
			var idx := fmod(roll, 1000.0)
			YsHead.spawn(pos, dir, aw5, false, null, 0.06 * idx)
		FX_AWK:
			YsFx.awk_burst(pos, roll, true)
		FX_FIN_GATHER:
			var at := pos + dir.normalized() * roll
			YsFx.fin_stream(pos, at, F_FLOW, true)
			var who3 := _node_near(pos, 3.0)
			if who3 != null:
				_remote_vapor(who3)
			YsFx._later(F_FLOW, func() -> void:
				var sk := YsFx.fin_skull(_skull_at(at), F_SKULL_S, F_GROW, true)
				if sk != null and Vfx.root != null:
					Vfx.root.set_meta("ys8_fin_sk", weakref(sk))
				YsFx.warn(Vector3(at.x, maxf(_ground_at(at) + 0.1, at.y - 1.4), at.z), F_R, F_BITE + F_DROP - F_FLOW, true))
		FX_FIN_BITE:
			var bw: Variant = Vfx.root.get_meta("ys8_fin_sk") if Vfx.root != null and Vfx.root.has_meta("ys8_fin_sk") else null
			var bn: Node3D = (bw as WeakRef).get_ref() as Node3D if bw is WeakRef else null
			var g := _ground_at(pos)
			YsFx.fin_bite(bn, Vector3(pos.x, g, pos.z), pos + Vector3.UP * 0.6, roll, F_DROP, true)


## 终结大骷髅放在哪：咬合点正上方 F_SKULL_H 米、往镜头反方向挪 1 米（整只骷髅在默认机位里、别糊在镜头上）
static func _skull_at(at: Vector3) -> Vector3:
	var p := at + Vector3.UP * F_SKULL_H
	var cam := Vfx.root.get_viewport().get_camera_3d() if HeroFx.ok() else null
	if cam != null:
		var away := p - cam.global_position
		away.y = 0.0
		if away.length_squared() > 0.01:
			p += away.normalized() * 1.0
	return p


## 远端：鬼爪抓下去那一下补爪痕
static func _later_rake(who: Node3D, dir: Vector3, aw: bool, at: float) -> void:
	var wr: WeakRef = weakref(who)
	YsFx._later(at, func() -> void:
		var n: Node3D = wr.get_ref() as Node3D
		if n != null and is_instance_valid(n):
			var c: Vector3 = n.call("center") if n.has_method("center") else n.global_position + Vector3.UP
			YsFx.rake(c + dir * Z_REACH, dir, aw, false))


## 远端：放终结的人化雾（木偶身体淡没 1 秒再淡回）
static func _remote_vapor(who: Node3D) -> void:
	var vis: Variant = who.get("visual")
	var body: Node3D = vis as Node3D if vis is Node3D and is_instance_valid(vis) else who
	if body == null or not body.is_inside_tree():
		return
	var wr: WeakRef = weakref(body)
	var tw := body.create_tween()
	tw.tween_method(func(a: float) -> void:
		var b: Node3D = wr.get_ref() as Node3D
		if b != null:
			ghost_alpha(b, a), 1.0, 0.0, 0.12)
	tw.tween_interval(F_BITE + F_DROP - 0.12)
	tw.tween_method(func(a: float) -> void:
		var b: Node3D = wr.get_ref() as Node3D
		if b != null:
			ghost_alpha(b, a), 0.0, 1.0, 0.2)


static func _ground_at(p: Vector3) -> float:
	if not HeroFx.ok():
		return -1e9
	var pl := Vfx.root.get_tree().get_first_node_in_group("player")
	return HeroFx.floor_y(pl, p) if pl != null else -1e9


## 远端：离 pos 最近的人（本机主角 / 联机木偶 / 野怪 / 木桩），within 米内
static func _node_near(pos: Vector3, within: float) -> Node3D:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return null
	var tree := Vfx.root.get_tree()
	var cands: Array = []
	cands.append_array(tree.get_nodes_in_group("player"))
	cands.append_array(Proj.targets(tree))
	var best: Node3D = null
	var bd := within
	for n: Variant in cands:
		if not (n is Node3D) or not is_instance_valid(n):
			continue
		var nd := n as Node3D
		var p := nd.global_position + Vector3.UP * 1.0
		if nd is EnemyDummy:
			p = (nd as EnemyDummy).aim_point()
		elif nd.has_method("center"):
			p = nd.call("center")
		var d := p.distance_to(pos)
		if d < bd:
			bd = d
			best = nd
	return best


## 预热：骷髅 / 爪 / 环 / 瘴气带 / 透视 / 气浪弧 / 瘴雾团（hero_fx.warm 按号段自动调）
static func warm_nodes() -> Array:
	return YsFx.warm_nodes()
