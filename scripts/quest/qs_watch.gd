extends RefCounted
## NQ-01 新手任务 · 看玩家做了什么。只读现成的状态和 player.melee.combat_event，不往共用大文件里加东西；
## 看到一件就发 did(动作名)，记不记次数由 qs_ctl.gd 定。动作名见 qs_defs.gd 的 acts。
## 故意不写 class_name：const Watch := preload("res://scripts/quest/qs_watch.gd")。

signal did(act: String)

const Mob := preload("res://scripts/raid_mob.gd")

const POLL := 0.1
const THREAT_R := 16.0        # 这么近的怪正在抬手 / 出招时闪一下，才算「闪开」
const THREAT_T := 0.25        # 先闪、怪紧跟着抬手也算
const SKILL_T := 2.8          # 放完技能这么久内有怪掉血 = 打中了
const SKILL_R := 45.0
const COMBO_N := 3             # 连着打中这么多下算一套（不等最后那记重击：新手面前的小怪常常没挨到就倒了；换个目标接着打也算）
const COMBO_GAP := 1.6
const NEAR_KILL := 25.0       # 怪倒在这么近、又不是别人杀的，也算我参与了
const HOT_R := 30.0            # 这么近、正追着我的怪：任务收尾前要先打掉

var main: Node
var player: Player
var raid: Node = null

var _t := 0.0
var _dash := false
var _dash_t := 0.0
var _hit := {}                # 我打中过的怪（instance_id）
var _pack := {}               # 交过手的那几群怪（instance_id → 怪）：打中过、或者在我跟前出过手的（不管打谁：AI 修士也会来抢怪，玩家眼里就是有怪没死），连同一个刷怪点里的同伴
var _known := {}              # 接过 died 的怪
var _combo := 0
var _combo_ms := 0
var _bag_n := -1
var _bag_open := false
var _scans := -1
var _eat := -1
var _ride := false
var _out := -1
var _site := {}
var _sk_t := 0.0
var _sk_fruit := false
var _sk_hp := {}              # 放技能那一刻周围的怪 → 血量


func setup(m: Node) -> void:
	main = m
	player = m.get("player")
	player.melee.combat_event.connect(_on_combat)


func on_level(r: Node) -> void:
	raid = r
	_hit.clear()
	_pack.clear()
	_known.clear()
	_sk_hp.clear()
	_sk_t = 0.0
	_site = {}
	_bag_n = -1
	_bag_open = false
	_scans = -1
	_eat = int(player.fruit.get("eat_n")) if player.fruit != null else -1


func _raid_on() -> bool:
	return is_instance_valid(raid) and raid.is_inside_tree()


func step(dt: float, outs: int) -> void:
	if not is_instance_valid(player):
		return
	# 闪避：起手那一帧起的四分之一秒里，近处有怪正在抬手 / 出招
	var ds := player.is_dashing()
	if ds and not _dash:
		_dash_t = THREAT_T
	_dash = ds
	if _dash_t > 0.0:
		_dash_t -= dt
		if _threat():
			_dash_t = 0.0
			did.emit("dodge")
	_t -= dt
	if _t > 0.0:
		return
	_t = POLL
	# 撤离成功：战绩里的次数涨了
	if _out >= 0 and outs > _out:
		did.emit("extract")
	_out = outs
	var veh: Variant = main.get("_veh")
	var ride := is_instance_valid(veh) and bool(veh.get("driving"))
	if ride and not _ride:
		did.emit("ride")
	_ride = ride
	if not _raid_on():
		return
	if player.fruit != null:
		var eat := int(player.fruit.get("eat_n"))
		if _eat >= 0 and eat > _eat:
			did.emit("trial")
			did.emit("fruit")
		_eat = eat
	var hud: Variant = raid.get("hud")
	if is_instance_valid(hud):
		var op := bool(hud.call("bag_open"))
		if op and not _bag_open:
			did.emit("bag")
		_bag_open = op
	var ss: Variant = raid.get("shenshi")
	if is_instance_valid(ss):
		var sc := int(ss.get("scans"))
		if _scans >= 0 and sc > _scans:
			did.emit("scan")
		_scans = sc
	var n := (raid.get("bag") as Array).size()
	if _bag_n >= 0 and n > _bag_n:
		did.emit("pick")
	_bag_n = n
	# 搜点：我正在翻的那个翻完了
	if not _site.is_empty() and bool(_site["done"]):
		_site = {}
		did.emit("search")
	var se: Variant = raid.get("search")
	if se != null:
		var ac: Dictionary = se.get("active")
		if not ac.is_empty():
			_site = ac
		elif not _site.is_empty() and float(_site["prog"]) <= 0.0:
			_site = {}
	_step_skill()
	_hook_mobs()


func _threat() -> bool:
	if not _raid_on():
		return false
	var p := player.global_position
	for m: Variant in _mobs():
		if int(m.get("state")) in [Mob.S.WIND, Mob.S.STRIKE] and (m as Node3D).global_position.distance_to(p) < THREAT_R:
			return true
	return false


## 我名下的怪 + 联机时别人名下的怪（木偶）
func _mobs() -> Array:
	var out: Array = []
	for m: Variant in (raid.get("_mobs") as Array) + (raid.get("_puppets") as Dictionary).values():
		if is_instance_valid(m) and bool(m.call("is_alive")):
			out.append(m)
	return out


## 和 m 交上手了：它和同一个刷怪点里现在活着的同伴都记下来（之后才复活的不算，不然永远清不完）。
## 精英不记：小怪任务里碰上了可以绕开走，指定要打精英的任务自己会数
func _engage(m: Node3D) -> void:
	if bool(m.get("boss")) or _pack.has(m.get_instance_id()):
		return
	_pack[m.get_instance_id()] = m
	var cd := int(m.get_meta("camp", -1))
	if cd < 0:
		return
	for o: Node3D in _mobs():
		var oc := int(o.get_meta("camp", -1))
		if oc >= 0 and oc / 8 == cd / 8:      # 编号 = 刷怪点 × 8 + 第几只（raid_camps.code）
			_pack[o.get_instance_id()] = o


## 正追着我 / 打我（追别人的、别人名下的不算）
func _hot(m: Node3D) -> bool:
	return bool(m.call("is_hostile")) and not bool(m.get("puppet")) and not bool(m.call("_target_valid")) \
			and m.global_position.distance_to(player.global_position) < HOT_R


## 还没清掉的怪。whole = 打怪任务：交过手的那几群要全倒下；否则只看正追着我的
func left(whole: bool) -> Array:
	var out: Array = []
	if not _raid_on():
		return out
	for m: Node3D in _mobs():
		if bool(m.get("boss")):
			continue
		if _hot(m) or whole and _pack.has(m.get_instance_id()) and not bool(m.get("elite")):
			out.append(m)
	return out


## 换下一条任务：早先交过手、现在已经不搭理我的不再惦记
func fresh() -> void:
	for id: int in _pack.keys():
		var m: Variant = _pack[id]
		if not is_instance_valid(m) or not bool(m.call("is_alive")) or not _hot(m):
			_pack.erase(id)


func _hook_mobs() -> void:
	for m: Node3D in _mobs():
		var id := m.get_instance_id()
		if int(m.get("state")) in [Mob.S.WIND, Mob.S.STRIKE] and m.global_position.distance_to(player.global_position) < THREAT_R:
			_engage(m)
		if not _known.has(id):
			_known[id] = true
			if m.has_signal("died"):
				m.connect("died", _on_died)


func _on_died(m: Node3D) -> void:
	var id := m.get_instance_id()
	_known.erase(id)
	var mine := _hit.has(id)
	_hit.erase(id)
	if not mine and (bool(m.get("slain_by_rival")) or m.global_position.distance_to(player.global_position) > NEAR_KILL):
		return
	_engage(m)
	did.emit("kill")
	if bool(m.get("elite")):
		did.emit("elite")


func _step_skill() -> void:
	if _sk_t <= 0.0:
		return
	_sk_t -= POLL
	for m: Variant in _sk_hp.keys():
		if not is_instance_valid(m) or float(m.get("hp")) < float(_sk_hp[m]) - 0.5:
			if is_instance_valid(m):
				_hit[(m as Node).get_instance_id()] = true
				_engage(m)
			_sk_t = 0.0
			did.emit("fruit_hit" if _sk_fruit else "skill")
			break
	if _sk_t <= 0.0:
		_sk_hp.clear()


func _on_combat(kind: String, info: Dictionary) -> void:
	if not _raid_on():
		return
	match kind:
		"air_hit":
			var t: Variant = info.get("t")
			if is_instance_valid(t):
				_hit[(t as Node).get_instance_id()] = true
				if t is Mob:
					_engage(t)
			if bool(info.get("layer", false)):
				did.emit("fruit_hit")
			var now := Time.get_ticks_msec()
			_combo = _combo + 1 if now - _combo_ms < int(COMBO_GAP * 1000.0) else 1
			_combo_ms = now
			if _combo >= COMBO_N:
				_combo = 0
				did.emit("combo")
		"air_skill":
			_sk_t = SKILL_T
			_sk_fruit = player.fruit != null and bool(player.fruit.get("active"))
			_sk_hp.clear()
			for m: Node3D in _mobs():
				if m.global_position.distance_to(player.global_position) < SKILL_R:
					_sk_hp[m] = float(m.get("hp"))
