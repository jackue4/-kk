extends RefCounted
## UI-01 大厅里「备战」那颗钮要不要红点：有传承能觉醒，有没鉴定的，或者仓库里有现在就能穿又更强的装备。
## hud 每 0.6 秒问一次 step()。账号没变就是上次的答案；变了先抄一份仓库（连服务端时是整份复制），再一次比几件，
## 不在一帧里把几十件全算完。故意不写 class_name。

const Data := preload("res://scripts/loadout/lo_data.gd")
const CHUNK := 6

var _rev := -1
var _todo: Array = []            # 还没比过的装备
var _on := false


func step() -> bool:
	var act: Object = Data.Profile.remote_actions()
	var rev := int(act.call("view_revision")) if act != null else 0
	if rev != _rev or (act == null and _todo.is_empty()):      # 单机没有版本号，比完一轮就从头再来
		_rev = rev
		_look()
	elif not _todo.is_empty():
		var part := _todo.slice(0, CHUNK)
		_todo = _todo.slice(CHUNK)
		if not Data.better(part).is_empty():
			_on = true
			_todo.clear()
		elif _todo.is_empty():
			_on = false
	return _on


func _look() -> void:
	_todo = []
	# 觉醒碎片全部传承共用，只看本命那枚，免得一够就常亮
	if Data.Store.bound_id() != "" and Data.Store.can_awaken(Data.Store.bound_id()):
		_on = true
		return
	var lv := Data.plv()
	for it: Dictionary in Data.Profile.stash():
		if not Data.Gear.is_gear(it):
			continue
		if Data.Gear.unid(it):
			_on = true
			_todo = []
			return
		if Data.Gear.ilv(it) <= lv:
			_todo.append(it)
	if _todo.is_empty():
		_on = false
