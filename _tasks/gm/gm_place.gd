extends VBoxContainer
## GM「场景」页：传送到这张图的各个点、在准星处炸一下。地点由关卡的 gm_places() 给（[[名字, 怎么去], …]），
## 原来各张图测试场景里的数字键 / J K L / F2~F7 都并到这里。故意不写 class_name。

const P := preload("res://_tasks/gm/gm_pages.gd")

var panel: Node
var host: Node
var level: Node


static func can(_host: Node, lv: Node) -> bool:
	return lv.has_method("gm_places")


func setup(p: Node) -> void:
	panel = p
	host = p.get("_host")
	level = p.get("_level")
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	P.note(self, "传送（房间里有别人时不能用）")
	var r := P.row(self)
	for d: Array in level.call("gm_places"):
		P.btn(r, str(d[0]), go.bind(d[1] as Callable))
	if level.has_method("gm_blast"):
		P.note(self, "破坏（炸画面正中对着的地方）")
		var r2 := P.row(self)
		P.btn(r2, "小炸", blast.bind(false))
		P.btn(r2, "大炸", blast.bind(true))


func go(fn: Callable) -> void:
	if not P.alone(host):
		return
	var v: Variant = host.get("_veh")
	if is_instance_valid(v) and bool((v as Node).get("driving")):
		panel.call("close_panel")
		(v as Node).call("leave", true)
	fn.call()
	(host.get("player") as Node3D).set("velocity", Vector3.ZERO)


func blast(big: bool) -> void:
	if P.alone(host):
		level.call("gm_blast", big)
