extends RefCounted
## GM 面板（F10）里的页签清单（2026-12-17，负责人：「现在 gm 太多了，有点分散，按键也容易冲突」→ 全部收进一个面板，只占 F10 一个键）。
## 面板本体 = _tasks/bigmap/map_debug_panel.gd（开关 / 放鼠标 / 停主角 / 记住上次的页签），它自带「技能 / 画面 / 性能」三页，其余的页在这里登记。
## 加新 GM：写一个 extends VBoxContainer 的页脚本（setup(panel) + 可选 sync()），在 PAGES 加一行。**不要再占新的快捷键。**
## 故意不写 class_name。

## [页签名, 脚本]：脚本里 static func can(host, level) -> bool 决定这张图有没有这一页
const PAGES := [
	["载具", "res://_tasks/gm/gm_car.gd"],
	["场景", "res://_tasks/gm/gm_place.gd"],
	["角色", "res://_tasks/gm/gm_role.gd"],
	["时段", "res://_tasks/city_tod/tod_gm.gd"],
	["画风", "res://_tasks/gm/gm_cel.gd"],
	["Boss", "res://_tasks/gm/gm_boss.gd"],      # 2026-12-18：出现时机 / 阶段 / 血量 / 击杀
	["成长", "res://_tasks/gm/gm_grow.gd"],      # 2026-12-18：玩家等级 / 武器等级 / 技能（传承）等级
	["资源", "res://_tasks/gm/gm_res.gd"],       # 2026-12-18：灵石 / 启灵材料 / 碎片 / 传承 / 装备
]


static func build(panel: Node, host: Node, level: Node) -> void:
	for d: Array in PAGES:
		var sc := load(str(d[1])) as GDScript
		if sc == null or not bool(sc.call("can", host, level)):
			continue
		panel.call("lazy_page", str(d[0]), sc)


## 一排会自动换行的按钮
static func row(parent: Control) -> HFlowContainer:
	var r := HFlowContainer.new()
	r.add_theme_constant_override("h_separation", 8)
	r.add_theme_constant_override("v_separation", 8)
	parent.add_child(r)
	return r


## 不抢键盘焦点：不然开车时按空格会变成「再点一次这个按钮」
static func btn(parent: Control, text: String, fn: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(fn)
	parent.add_child(b)
	return b


static func check(parent: Control, text: String, on: bool, fn: Callable) -> CheckButton:
	var b := CheckButton.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.button_pressed = on
	b.toggled.connect(fn)
	parent.add_child(b)
	return b


static func note(parent: Control, text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l


## 选中的那个按钮标黄
static func mark(b: Button, on: bool) -> void:
	b.modulate = Color(1.0, 0.82, 0.35) if on else Color.WHITE


## 没联机，或者房间里只有自己：能传送、能炸
static func alone(host: Node) -> bool:
	var net: Variant = host.get("net")
	return not is_instance_valid(net) or not bool((net as Node).get("active")) or ((net as Node).get("players") as Dictionary).size() <= 1
