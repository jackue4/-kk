extends VBoxContainer
## GM「载具」页：召车 / 换车 / 涂装 / 下车 / 回到路上，加上这辆车的实时数据和调校滑杆（scripts/vehicle/vh_box.gd）。
## 2026-12-17 起召车、换车、换涂装只从这里走，键盘上的 4 / Tab / R / F5 都不再占用。故意不写 class_name。

const P := preload("res://_tasks/gm/gm_pages.gd")
const Tune := preload("res://scripts/vehicle/vh_tune.gd")
const BOX := "res://scripts/vehicle/vh_box.gd"

var panel: Node
var ctl: Node
var _info: Label
var _cars := {}
var _drive: Array[Button] = []
var _box: CanvasLayer


static func can(host: Node, _level: Node) -> bool:
	var v: Variant = host.get("_veh")
	return is_instance_valid(v) and bool((v as Node).call("_level_ok"))


func setup(p: Node) -> void:
	panel = p
	ctl = (p.get("_host") as Node).get("_veh")
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_info = P.note(self, "")
	P.note(self, "召车（开着车时点 = 原地换车）")
	var r := P.row(self)
	for id: String in Tune.ORDER:
		var d: Dictionary = Tune.of(id)
		_cars[id] = P.btn(r, "%s · %s" % [d["name"], d["kind"]], summon.bind(id))
	var r2 := P.row(self)
	_drive.append(P.btn(r2, "换涂装", func() -> void: ctl.call("paint")))
	_drive.append(P.btn(r2, "回到路上", func() -> void: ctl.call("respawn")))
	_drive.append(P.btn(r2, "下车", func() -> void:
		panel.call("close_panel")
		ctl.call("leave")))
	P.note(self, "开车：W S 油门 / 刹车　A D 方向　空格 漂移　Shift 氮气　F 下车　退格 回到路上　E 喇叭\n面板开着也能接着开，边开边调。")
	_box = (load(BOX) as GDScript).new()
	_box.set("ctl", ctl)
	_box.set("into", self)
	add_child(_box)
	sync()


func summon(id: String) -> void:
	if bool(ctl.get("driving")):
		ctl.call("swap", id)
		sync()
		return
	panel.call("close_panel")      # 先把主角和鼠标还回去，再上车
	ctl.call("summon", id)


func sync() -> void:
	var on := bool(ctl.get("driving"))
	var id := str(ctl.get("car_id"))
	_info.text = "正在开：%s" % Tune.of(id)["name"] if on else "没在开车"
	for k: String in _cars:
		P.mark(_cars[k], on and k == id)
	for b: Button in _drive:
		b.disabled = not on
