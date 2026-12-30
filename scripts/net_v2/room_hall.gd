extends Node3D
## NET-01 联机大厅里的旁人：借野外图那条转发（room_net.gd）看到别人走动、飞、出招。只同步画面，谁也打不了谁。
## 这个节点对 room_net 来说就是「世界」：木偶挂在它下面，没有怪、掉落和首领，下面那几个接口都是空的。
## 开关自己看：人在大厅、房间就绪才报位置；进图、斗法场、试炼舱时收起来。故意不写 class_name。

const Profile := preload("res://scripts/raid_profile.gd")

var main: Node = null
var net: Node = null
var level: Node = null      # room_net 找循环地图周期用，大厅没有
var lv := 1


## main 收到大厅的基线就调：名单紧跟着基线来，要先开着才接得住
func baseline(rid: int) -> void:
	if not _mine():
		net.call("open_level", "lobby", rid)
	net.call("round_changed", rid)


func _mine() -> bool:
	return bool(net.get("active")) and str(net.get("map_id")) == "lobby"


func _in_hall() -> bool:
	var hub: Variant = main.get("hub")
	return main.get("level") == null and str(main.get("_level_id")) == "" and not bool(main.get("_switching")) \
			and is_instance_valid(hub) and bool((hub as Object).get("active")) and bool(main.get("_room_navigation"))


func _process(_dt: float) -> void:
	if not _mine():
		return
	var rid := int(main.get("_room_round"))
	if rid != int(net.get("round_id")):
		net.call("round_changed", rid)
	var on := rid > 0 and _in_hall()
	# 真离开了大厅才拆木偶；断线重连时人还在，留着等新名单。不看 live：传送门黑幕里断线时它早就关了
	if not on and is_same(net.get("raid"), self) and (main.get("level") != null or bool(main.get("_switching"))):
		net.call("set_live", false)
		net.call("leave_world")
		return
	if on == bool(net.get("live")):
		return
	if on:
		lv = Profile.lv()
		if net.get("raid") != self:
			net.call("enter_world", self)
		net.call("set_live", true)
	else:
		net.call("set_live", false)


# ---- 给 net.gd 用的接口：大厅里没有这些东西 ----

func net_drop_list() -> Array:
	return []


func net_mob_batch() -> Array:
	return []


func net_ally_batch() -> Array:
	return []


func net_find_mob(_owner_id: int, _nid: int) -> Node3D:
	return null


func net_announce(_title: String, _line: String) -> void:
	pass


func net_deal_hit(_puppet: Node3D, _peer: int, _info: Dictionary) -> void:
	pass


func net_take_hit(_src: Variant, _from: int, _dmg: float, _dir: Vector3, _kb: float, _heavy: bool, _launch: String, _ranged: bool) -> void:
	pass
