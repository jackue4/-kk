extends VBoxContainer
## GM「角色」页：换主角模型 / 大小 / 走跑动画（做事的是 scripts/char_lab/char_lab.gd），测试模式下还能改境界。故意不写 class_name。

const P := preload("res://_tasks/gm/gm_pages.gd")
const HeroSkin := preload("res://scripts/hero_skin.gd")

var host: Node
var lab: Node
var _btns := {}
var _realm: Array[Button] = []
var _size_l: Label
var _size_s: HSlider
var _nat: CheckButton
var _info: Label


static func can(h: Node, _level: Node) -> bool:
	return h.has_node("CharLab")


func setup(p: Node) -> void:
	host = p.get("_host")
	lab = host.get_node("CharLab")
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	P.note(self, "主角模型（只有自己看得到）")
	var r := P.row(self)
	for m: Array in lab.get("MODELS"):
		var key := str(m[0])
		if key != "" and not HeroSkin.SKINS.has(key):
			continue
		_btns[key] = P.btn(r, str(m[1]), func() -> void:
			lab.call("pick", key)
			sync())
	P.btn(self, "和原来的主角来回对比", func() -> void:
		lab.call("compare")
		sync())
	_size_l = P.note(self, "")
	_size_s = HSlider.new()
	_size_s.min_value = 0.6
	_size_s.max_value = 1.4
	_size_s.step = 0.05
	_size_s.focus_mode = Control.FOCUS_NONE
	_size_s.custom_minimum_size.y = 34.0
	_size_s.value_changed.connect(func(v: float) -> void:
		lab.call("set_scale_k", v)
		sync())
	add_child(_size_s)
	_nat = P.check(self, "待机 / 跑步用模型自带动画", HeroSkin.native_on, func(on: bool) -> void: HeroSkin.native_on = on)
	_info = P.note(self, "")
	# 正式存档里境界只靠修为涨，这里只给自检 / 演示（带测试参数开的）用
	if bool(preload("res://scripts/raid_profile.gd").test_mode()):
		P.note(self, "境界（只在测试模式出现）")
		var r2 := P.row(self)
		for i in Realm.count():
			_realm.append(P.btn(r2, str(Realm.LIST[i]["name"]), func() -> void:
				host.call("gm_set_realm", i)
				sync()))
	sync()


func sync() -> void:
	var cur := str(lab.get("cur"))
	for k: String in _btns:
		P.mark(_btns[k], k == cur)
	var k2 := float(lab.get("scale_k"))
	_size_l.text = "大小 ×%.2f" % k2
	_size_s.set_value_no_signal(k2)
	_size_s.editable = cur != ""
	_nat.set_pressed_no_signal(HeroSkin.native_on)
	_info.text = str(lab.call("info"))
	var pl: Node = host.get("player")
	for i in _realm.size():
		P.mark(_realm[i], i == int(pl.get("realm_idx")))
