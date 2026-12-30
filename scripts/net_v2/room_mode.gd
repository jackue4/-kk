extends RefCounted
## NET-01：现在是不是「联机，但仗在自己机器上打」。以前房间服替玩家算战斗，暴击、助战、休战这些静态脚本见到 is_remote 就停手；
## 野外图改成本机打以后要放开，大厅和旧的服务端模拟（--server-sim）照旧停着。
## 由 room_raid.gd 进出树时设。故意不写 class_name。

static var on := false
static var local_hits := false      # 整个客户端的仗都在本机打（斗法场、试炼厅没有搜打撤管理器，也要掷暴击）；main 开机时设一次
static var _by := 0


static func enter(who: Object) -> void:
	on = true
	_by = who.get_instance_id()


## 换图时新管理器可能先进树、旧的后离开，只认最后进来的那个
static func leave(who: Object) -> void:
	if _by == who.get_instance_id():
		on = false
		_by = 0
