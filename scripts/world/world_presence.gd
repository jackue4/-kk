extends Node3D
## 常驻世界的「在场」（2026-12-10）：给没有搜打撤管理器（raid_manager）的常驻关卡（旧金山）用，让 net.gd 有个「世界」可挂。
## 用户：「对局内的玩家随时进入退出游戏，都是在同一个关卡内」——同一张图里的人互相看得见：
##   · net.gd 每秒 15 次发自己的位置 / 动作，别人在这里是 remote_player 木偶（挂在这个节点下）；
##   · 只做在场：没有怪、没有掉落、不 PvP（打在别人木偶上不结算）、不同步地形破坏。
## main._enter_level 进常驻图、关卡自己没建 raid 时挂上（名字 "WorldPresence"，跟关卡一起删）；**不塞进 level.raid**
## （main 认 level.raid 当搜打撤管理器：暖身 / 小地图 / 陨落都会走那套）。
## net.gd 换人撑联机（_migrate）时会先 leave_world 再 enter_world(这个节点)，这里不用管。
## 下面这些方法名 / 参数是 net.gd 对「世界」的调用约定（和 raid_manager 的 net_* 同名），全部留空。
## 故意不写 class_name：用 preload 引用。

const Profile := preload("res://scripts/raid_profile.gd")

var net: Node = null
var player: Player = null
var lv := 1                       # net.gd 状态包里带的修为等级（别人头顶的等级牌）
## net.gd 的 _dig / _world_dug 会走 raid.level.remote_blast / raid.level.world：指回自己（下面的空方法接住），没有 dig / dug_table 就跳过
var level: Node = null
var world: Node = null
var _lv_t := 0.0


func _init() -> void:
	level = self
	world = self


func _ready() -> void:
	_refresh_lv()
	if net != null and is_instance_valid(net) and (bool(net.get("active")) or bool(net.get("migrating"))):
		net.call("enter_world", self)


func _exit_tree() -> void:
	if net != null and is_instance_valid(net) and net.get("raid") == self:
		net.call("leave_world")


func _process(dt: float) -> void:
	_lv_t -= dt
	if _lv_t <= 0.0:
		_lv_t = 2.0
		_refresh_lv()


func _refresh_lv() -> void:
	if player != null and is_instance_valid(player):
		lv = int((Profile.cult(player.realm_idx) as Array)[0])


# ---------- net.gd 的调用约定（全空） ----------

func net_mob_batch() -> Array:
	return []


func net_ally_batch() -> Array:
	return []


func net_drop_list() -> Array:
	return []


func net_find_mob(_owner_id: int, _nid: int) -> Node3D:
	return null


func net_announce(_title: String, _line: String) -> void:
	pass


func remote_blast(_pos: Vector3, _radius: float) -> void:
	pass


func net_mob_attack(_owner_id: int, _nid: int, _dmg: float, _heavy: bool, _dir: Vector3) -> void:
	pass


func net_drop(_nid: String, _pos: Vector3, _item: Dictionary, _items: Array, _title: String) -> void:
	pass


func net_granted(_nid: String, _mine: bool) -> void:
	pass


func net_mob_apply(_owner_id: int, _batch: Array) -> void:
	pass


func net_ally_apply(_owner_id: int, _batch: Array) -> void:
	pass


func net_take_hit(_src: Variant, _from: int, _dmg: float, _dir: Vector3, _kb: float, _heavy: bool, _launch: String, _ranged: bool) -> void:
	pass


func net_mob_take(_from: int, _nid: int, _dmg: float, _dir: Vector3, _heavy: bool, _launch: String, _kb: float) -> void:
	pass


func net_mob_died(_owner_id: int, _nid: int, _pos: Vector3, _lv: int, _xp_k: float, _lair: int, _share: bool) -> void:
	pass


## remote_player.gd：打在别人的木偶上（这里不结算）
func net_deal_hit(_puppet: Node3D, _peer: int, _info: Dictionary) -> void:
	pass
