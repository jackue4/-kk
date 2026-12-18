extends RefCounted
## 野怪轮流出手（2026-12-16，负责人：「攻击模式也要改一下，不要群起攻击……新手来玩也很容易被大量怪围殴死」）。
## 每个被追的人（主角 / 队友 / 诱饵）一份名单：
##   追击名额 —— 走近了同时最多几只来追，一只一只地来；没排上的站在原地盯着人。被打到的怪不看名额，一定还手；
##   出手名额 —— 同时最多几只扑上来，打完让给下一只，中间隔一口气；没轮到的在外面绕着走（raid_mob.gd 的 S.CHASE）。
## 按怪的等级分档：新手段一次只上一只、前摇长、发现得晚、追不远；往后逐档放开，最多也只有两只一起上。
## 首领、巢穴首领、野外精英不占名额也不受限。联机时谁建的怪谁算（名单在怪的主人那台机器上）。
## 全是静态函数：raid_mob.gd 直接调。故意不写 class_name。

## 到几级为止, 同时追, 同时出手, 打完隔多久（秒）, 发现距离, 最远追多远（米）, 前摇倍数
const TIERS := [
	[10, 3, 1, 1.0, 15.0, 38.0, 1.4],
	[20, 3, 1, 0.75, 18.0, 46.0, 1.25],
	[30, 4, 1, 0.5, 20.0, 52.0, 1.1],
	[50, 4, 2, 0.6, 23.0, 62.0, 1.0],
	[999, 5, 2, 0.4, 26.0, 70.0, 1.0],
]
const JOIN_GAP := 700               # 毫秒：一只接一只地追上来
const HIT_REST := 0.6               # 人刚挨了一下：下一只再多等这么久
const RING := 5.5                   # 没轮到的近战怪停在身体表面离人这么远
const RING_FAR := 10.0              # 没轮到的远程怪
const HOLD := 4000                  # 毫秒：拿到出手机会这么久还没够着人，就让出来

static var _by := {}                # 被追的人（instance id）-> {"eng": [怪], "turn": [怪], "next": 毫秒, "join": 毫秒}


static func tier(lv: int) -> Array:
	for t: Array in TIERS:
		if lv <= int(t[0]):
			return t
	return TIERS[TIERS.size() - 1]


static func _rec(key: int) -> Dictionary:
	if not _by.has(key):
		if _by.size() > 24:
			for k: int in _by.keys():
				if not is_instance_id_valid(k):
					_by.erase(k)
		_by[key] = {"eng": [], "turn": [], "next": 0, "join": 0}
	var r: Dictionary = _by[key]
	_prune(r["eng"])
	_prune(r["turn"])
	return r


static func _prune(a: Array) -> void:
	for i in range(a.size() - 1, -1, -1):
		if not is_instance_valid(a[i]) or not bool(a[i].call("is_hostile")):
			a.remove_at(i)


## 走近了想追上来：还有名额、离上一只也隔够了才行
static func may_join(key: int, lv: int) -> bool:
	var r := _rec(key)
	return (r["eng"] as Array).size() < int(tier(lv)[1]) and Time.get_ticks_msec() - int(r["join"]) > JOIN_GAP


## 追着的怪每帧报到（换了目标先从原来那份里退掉）
static func enter(mob: Node3D, key: int, old: int) -> void:
	if old != 0:
		leave(mob, old)
	var r := _rec(key)
	if not (r["eng"] as Array).has(mob):
		(r["eng"] as Array).append(mob)
		r["join"] = Time.get_ticks_msec()


static func leave(mob: Node3D, key: int) -> void:
	if _by.has(key):
		(_by[key]["eng"] as Array).erase(mob)
		(_by[key]["turn"] as Array).erase(mob)


## 要一次出手机会
static func take(mob: Node3D, key: int, lv: int) -> bool:
	var r := _rec(key)
	var tr: Array = r["turn"]
	if tr.has(mob):
		return true
	if Time.get_ticks_msec() < int(r["next"]) or tr.size() >= int(tier(lv)[2]):
		return false
	tr.append(mob)
	return true


## 打完 / 被打断 / 够不着：让出来。rest = 下一只至少再等多久（秒）
static func give(mob: Node3D, key: int, rest: float) -> void:
	if not _by.has(key):
		return
	var r: Dictionary = _by[key]
	if (r["turn"] as Array).has(mob):
		(r["turn"] as Array).erase(mob)
		r["next"] = maxi(int(r["next"]), Time.get_ticks_msec() + int(rest * 1000.0))


## 在外面绕的时候别挤成一团：离最近的同伙不到 gap 米就往反方向让（水平向量，长度 0~1）
static func apart(mob: Node3D, key: int, gap: float) -> Vector3:
	var out := Vector3.ZERO
	if not _by.has(key):
		return out
	for o: Variant in _by[key]["eng"]:
		if not is_instance_valid(o) or o == mob:
			continue
		var d: Vector3 = mob.global_position - (o as Node3D).global_position
		d.y = 0.0
		var l := d.length()
		if l < gap:
			out += (d / l if l > 0.05 else Vector3.RIGHT) * (1.0 - l / gap)
	return out.limit_length(1.0)
