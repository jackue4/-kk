extends Node
## 法诀 · 读诀：别人（联机里的真人）肩上的诀盘，在本机也画出来 —— 对面下一道是剑还是冰、这一轮还剩几发、是不是神通、
## 诀盘在不在回转（回气 = 冲上去的窗口），都看得见。斗法里「看诀出手」就靠它。
## 对方每次诀盘状态变了（出手 / 回气 / 换诀链）和每秒一次发一个 162 号画面（HeroFx.send，不可靠但够密），
## 本机按「离发送点最近的联机木偶」认人，给那个木偶挂一面诀盘（fj_wheel.gd）；3 秒收不到就收掉。
## 全场一个（挂在 Vfx.root 下，名 "FjPeers"）。故意不写 class_name。

const FjWheel := preload("res://scripts/fajue/fj_wheel.gd")
const FjDefs := preload("res://scripts/fajue/fj_defs.gd")
const NODE_NAME := "FjPeers"
const KEEP := 3.0

var _w := {}            # 木偶实例号 → {who, wheel, t}


static func inst() -> Node:
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return null
	var n := Vfx.root.get_node_or_null(NODE_NAME)
	if n == null:
		n = (load("res://scripts/fajue/fj_peers.gd") as GDScript).new()
		n.name = NODE_NAME
		Vfx.root.add_child(n)
	return n


## 诀盘状态打成一个数（和 decode_state 互逆）
static func encode_state(next_spell: String, left: int, total: int, recharging: bool, art: bool, mult: float) -> int:
	var nx := FjDefs.SPELL_ORDER.find(next_spell)
	if nx < 0:
		nx = 2
	var mq := clampi(int(roundf((mult - 1.0) * 20.0)), 0, 60)
	return nx + 3 * clampi(left, 0, 10) + 33 * clampi(total, 0, 10) + 363 * int(recharging) + 726 * int(art) + 1452 * mq


static func decode_state(code: int) -> Dictionary:
	var nx := code % 3
	var left := (code / 3) % 11
	var total := (code / 33) % 11
	var rc := (code / 363) % 2 == 1
	var art := (code / 726) % 2 == 1
	var mq := code / 1452
	return {"next": FjDefs.SPELL_ORDER[nx] if nx < 2 else "", "left": left, "total": total,
			"recharging": rc, "art": art, "mult": 1.0 + float(mq) / 20.0}


## 离 at 最近的联机木偶（6 米内）
static func puppet_near(at: Vector3, max_d := 6.0) -> Node3D:
	if Vfx.root == null:
		return null
	var best: Node3D = null
	var bd := max_d
	for n: Node in Vfx.root.get_tree().get_nodes_in_group("remote_players"):
		var r := n as Node3D
		if r == null or not r.is_inside_tree():
			continue
		var d := r.global_position.distance_to(at)
		if d < bd:
			bd = d
			best = r
	return best


## 收到一个状态包
static func on_state(pos: Vector3, dir: Vector3, code: int) -> void:
	var c := inst()
	var who := puppet_near(pos)
	if c == null or who == null:
		return
	c.call("_update", who, dir, decode_state(code))


## 对方出手了：他那面诀盘鼓一下
static func on_cast(pos: Vector3, dir: Vector3) -> void:
	var c := inst()
	var who := puppet_near(pos, 5.0)
	if c == null or who == null:
		return
	var e: Variant = (c.get("_w") as Dictionary).get(who.get_instance_id())
	if e is Dictionary and is_instance_valid((e as Dictionary)["wheel"]):
		((e as Dictionary)["wheel"] as Node).call("kick", dir, 1.0)


## 自检用：这个木偶身上有没有诀盘、现在显示的是什么
static func wheel_of(who: Node3D) -> Node3D:
	var c := inst()
	if c == null or who == null:
		return null
	var e: Variant = (c.get("_w") as Dictionary).get(who.get_instance_id())
	return (e as Dictionary)["wheel"] if e is Dictionary else null


func _update(who: Node3D, dir: Vector3, st: Dictionary) -> void:
	var id := who.get_instance_id()
	var e: Dictionary = _w.get(id, {})
	if e.is_empty() or not is_instance_valid(e.get("wheel")):
		if int(st["total"]) <= 0:
			return      # 他的诀盘收着，本来也没画
		var w: Node3D = FjWheel.new()
		w.set("who", who)
		w.set("center_fn", Callable(who, "center"))
		Vfx.root.add_child(w)
		e = {"who": who, "wheel": w, "t": 0.0, "rc": false, "aim": dir}
		_w[id] = e
	var wheel: Node3D = e["wheel"]
	e["t"] = 0.0
	e["aim"] = dir
	wheel.set("aim_fn", func() -> Vector3: return e["aim"])
	var total := int(st["total"])
	wheel.set("show_to", 1.0 if total > 0 else 0.0)
	wheel.call("set_state", total, int(st["left"]), str(st["next"]))
	wheel.call("set_mult", float(st["mult"]))
	if wheel.has_method("set_art"):
		wheel.call("set_art", bool(st["art"]))
	var rc := bool(st["recharging"])
	if rc and not bool(e["rc"]):
		wheel.call("recharge", 0.55)
	e["rc"] = rc


func _process(dt: float) -> void:
	for id: int in _w.keys():
		var e: Dictionary = _w[id]
		e["t"] = float(e["t"]) + dt
		if float(e["t"]) > KEEP or not is_instance_valid(e["who"]) or not (e["who"] as Node).is_inside_tree():
			if is_instance_valid(e["wheel"]):
				(e["wheel"] as Node).queue_free()
			_w.erase(id)
