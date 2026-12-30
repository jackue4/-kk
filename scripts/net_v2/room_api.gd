extends MultiplayerAPIExtension
## NET-01 房间版联机的远程调用口：只装在 room_net.gd 自己的节点路径上，把 net.gd 现有的 .rpc() / .rpc_id() 接过来交给房间发。
## 收到的消息由 room_net 核对完参数，先把 sender 写成对方编号再调本地方法，所以 net.gd 里的 get_remote_sender_id() 照旧能用。
## 别的节点（擂台那套 ENet）不受影响。故意不写 class_name。

const LOCAL_TOO := [&"_roster", &"_granted", &"_ex_boss_owner"]      # net.gd 里标了 call_local 的

var owner: WeakRef
var sender := 0


func _poll() -> Error:
	return OK


func _rpc(peer: int, object: Object, method: StringName, args: Array) -> Error:
	var net: Object = owner.get_ref() if owner != null else null
	if net == null or object != net:
		return ERR_UNAVAILABLE
	if LOCAL_TOO.has(method):
		var was := sender
		sender = int(net.get("my_id"))
		net.callv(method, args)
		sender = was
	return int(net.call("outgoing", peer, method, args)) as Error


func _get_remote_sender_id() -> int:
	return sender


func _get_unique_id() -> int:
	var net: Object = owner.get_ref() if owner != null else null
	return int(net.get("my_id")) if net != null else 1


func _get_peer_ids() -> PackedInt32Array:
	var out := PackedInt32Array()
	var net: Object = owner.get_ref() if owner != null else null
	if net != null:
		for id: int in (net.get("players") as Dictionary).keys():
			if id != int(net.get("my_id")):
				out.append(id)
	return out


func _object_configuration_add(_object: Object, _config: Variant) -> Error:
	return OK


func _object_configuration_remove(_object: Object, _config: Variant) -> Error:
	return OK


func _set_multiplayer_peer(_peer: MultiplayerPeer) -> void:
	pass


func _get_multiplayer_peer() -> MultiplayerPeer:
	return null
