extends "res://scripts/academy/ac_page.gd"
## 学院排行榜（2026-12-11）：左边一张「我」的卡（名次、段位、战力、战绩），右边一列可滚的榜单。数据在 ac_data.gd。
## 故意不写 class_name：用 load 引用。

const Profile := preload("res://scripts/raid_profile.gd")
const ROW := 78.0
const STATS: Array = [["arena_wins", "擂台胜场"], ["kills", "击败怪物"], ["pk_kills", "击败同学"], ["out", "成功撤离"]]

var _rows: Array = []
var _me: Dictionary = {}


func _init() -> void:
	title = "学院排行榜"
	en = "RANKING"


func _fill() -> void:
	_rows = Data.ranking(hub)
	for r: Dictionary in _rows:
		if bool(r["me"]):
			_me = r
	var left := _drawer(body, Rect2(0.0, 0.0, 470.0, BODY.y), _draw_me)
	var right := _drawer(body, Rect2(506.0, 0.0, 974.0, BODY.y), _draw_panel)
	var sc := ScrollContainer.new()
	sc.position = Vector2(20.0, 20.0)
	sc.size = Vector2(934.0, BODY.y - 40.0)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.mouse_filter = Control.MOUSE_FILTER_STOP
	sc.add_to_group("touch_ui")
	right.add_child(sc)
	var list := Control.new()
	list.custom_minimum_size = Vector2(916.0, ROW * _rows.size())
	list.mouse_filter = Control.MOUSE_FILTER_PASS
	list.draw.connect(_draw_rows.bind(list))
	sc.add_child(list)
	VKFx.slide_in(left, Vector2(-50.0, 0.0), 0.0, 0.3)
	VKFx.slide_in(right, Vector2(50.0, 0.0), 0.04, 0.3)
	# 一打开就滚到自己附近
	await get_tree().process_frame
	if is_instance_valid(sc) and not _me.is_empty():
		sc.scroll_vertical = int(maxf(0.0, (float(_me["no"]) - 5.0) * ROW))


func _draw_me(c: Control) -> void:
	var r := Rect2(Vector2.ZERO, c.size)
	VKSoft.shadow(c, r, 28.0, 0.0, 22.0, Color(VK.BLUE, 0.28), Vector2(0, 10))
	VKSoft.face(c, r, 28.0, 0.0, Color("5b80ff"), Color("2448e0"), 0.0)
	if _me.is_empty():
		return
	var f := VK.title()
	VK.text(c, VK.body(), "我的名次", 40.0, 56.0, 26, Color(1, 1, 1, 0.8))
	var w := VK.text(c, f, str(int(_me["no"])), 36.0, 150.0, 132, VK.WHITE)
	VK.text(c, f, "/ %d" % _rows.size(), 36.0 + w + 16.0, 184.0, 34, Color(1, 1, 1, 0.65))
	var nm := str(_me["name"])
	VK.text(c, f, nm, 40.0, 262.0, VK.fit_fs(f, nm, 44, 390.0), VK.WHITE)
	VK.text(c, VK.body(), str(_me["rank"]), 40.0, 310.0, 25, Color(1, 1, 1, 0.85))
	VK.text(c, VK.body(), "战力", 290.0, 310.0, 22, Color(1, 1, 1, 0.7), 2)
	VK.text(c, f, str(_me["pw"]), 432.0, 309.0, VK.fit_fs(f, str(_me["pw"]), 38, 132.0), VK.YELLOW, 2)
	# 战绩：白底四格
	var box := Rect2(16.0, 352.0, c.size.x - 32.0, c.size.y - 368.0)
	VKSoft.face(c, box, 20.0, 0.0, VK.WHITE, Color("f3f6fd"), 0.0)
	var st: Dictionary = Profile.data().get("stats", {})
	var cw := box.size.x * 0.5
	var ch := box.size.y * 0.5
	for i in STATS.size():
		var p := box.position + Vector2(cw * float(i % 2), ch * floorf(float(i) / 2.0))
		VK.text(c, f, str(int(st.get(STATS[i][0], 0))), p.x + cw * 0.5, p.y + ch * 0.42, 54, VK.BLUE, 1)
		VK.text(c, VK.body(), str(STATS[i][1]), p.x + cw * 0.5, p.y + ch * 0.76, 22, VK.SOFT, 1)
	c.draw_line(box.position + Vector2(cw, 24.0), box.position + Vector2(cw, box.size.y - 24.0), VK.LINE, 2.0)
	c.draw_line(box.position + Vector2(24.0, ch), box.position + Vector2(box.size.x - 24.0, ch), VK.LINE, 2.0)


func _draw_panel(c: Control) -> void:
	VKSoft.panel(c, Rect2(Vector2.ZERO, c.size), 28.0)


func _draw_rows(c: Control) -> void:
	var f := VK.title()
	for i in _rows.size():
		var r: Dictionary = _rows[i]
		var no := int(r["no"])
		var mine := bool(r["me"])
		var b := Rect2(0.0, float(i) * ROW, c.size.x - 4.0, ROW - 10.0)
		var mid := b.get_center().y
		if mine:
			VKSoft.face(c, b, 16.0, 0.0, Color("ff63a5"), VK.PINK, 0.12)
		else:
			VKSoft.fill_v(c, VKSoft.rr(b, 16.0), VKSoft.TILE, VKSoft.TILE)
		var bc: Color = [Color("ffcf2e"), Color("b9c8e6"), Color("f2a061")][no - 1] if no <= 3 else Color(0, 0, 0, 0)
		if no <= 3:
			VKSoft.fill_v(c, VKSoft.rr(Rect2(14.0, mid - 25.0, 60.0, 50.0), 14.0), bc.lightened(0.2), bc)
		VK.text(c, f, str(no), 44.0, mid, 34, VK.WHITE if no <= 3 or mine else VK.SOFT, 1)
		var x := 100.0
		x += VK.text(c, f, str(r["name"]), x, mid, 31, VK.WHITE if mine else VK.INK) + 14.0
		var tag := "学院 NPC" if bool(r["npc"]) else ("在线" if bool(r["online"]) and not mine else "")
		if tag != "":
			var tw := VK.text_w(VK.body(), tag, 17) + 20.0
			var tc := Color("17c98a") if tag == "在线" else Color("a9b3c8")
			VKSoft.fill_v(c, VKSoft.rr(Rect2(x, mid - 14.0, tw, 28.0), 9.0), tc, tc)
			VK.text(c, VK.body(), tag, x + tw * 0.5, mid, 17, VK.WHITE, 1)
		VK.text(c, VK.body(), str(r["rank"]), 560.0, mid, 24, Color(1, 1, 1, 0.9) if mine else VK.SOFT)
		VK.text(c, f, str(r["pw"]), b.end.x - 26.0, mid, 34, VK.WHITE if mine else VK.BLUE, 2)
