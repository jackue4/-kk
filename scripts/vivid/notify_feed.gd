extends Control
## 右上角提示队列（2026-12-09）：击败敌人 / 获得资源。
## 用户原话：「击败敌人，跟资源获取的提示，改为右上角显示，用富文本+icon的形式显示，不要底图，排成对列，显示完依次向上移动消失」。
## 做法：
##   · 一条 = 图标 + 一段富文本（RichTextLabel，bbcode 上色；名字用得意黑粗体），没有底板——字靠粗墨描边 + 一道软投影压在 3D 画面上；
##   · 排成一列，整列右对齐贴在小地图 / 信息牌下面；新的接在最下面（从右边滑进来带一点回弹）；
##   · 每条亮 LIFE 秒后往上飘、淡掉；最老的先走，后面的一条一条接着走（相邻两条至少隔 GAP_OUT 秒），剩下的跟着往上补位；
##   · 同一种东西（同 key）还亮着时再来：不另起一条，数字 ×N 跳一下，计时往回拨一点。
## raid_hud.gd 建它、每帧摆 anchor（右上角）；push() 由 raid_hud.feed / kill_note / note 调。故意不写 class_name：preload 引用。

const VK := preload("res://scripts/vivid/vk.gd")
const HK := preload("res://scripts/vivid/hud_kit_raid.gd")
const VKIcons := preload("res://scripts/vivid/vk_icons.gd")
const HudPen := preload("res://scripts/vivid/hud_pen.gd")

const LIFE := 3.2          # 一条亮多久（从进场算起）
const GAP_OUT := 0.26      # 依次离场：相邻两条离场至少隔这么久
const GAP_RUSH := 0.08     # 条数超了被挤走的：间隔短一点
const OUT_T := 0.42        # 离场动画（往上飘 + 淡掉）
const RISE := 38.0         # 离场往上飘多远
const IN_T := 0.3          # 进场动画

var touch := false
var cap := 5               # 同时最多几条（多了最老的提前走）
var anchor := Vector2.ZERO # 整列右上角（右对齐的右沿 x、第一条的上沿 y）
var n_pushed := 0          # 自检用：一共起过几条（合并的不算）

var _rows: Array = []      # 老的在前：{node, rtl, icon, key, n, mk, t, out, y, bump}
var _font_px := 22


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font_px = 24 if touch else 22


## 起一条（或并进还亮着的同 key 那条）。
## mk = func(n: int) -> String，按数量给出整段 bbcode；icon = Texture2D 或 VKIcons 的名字（String，配 icol 两色）
func push(key: String, mk: Callable, n: int, icon: Variant, icol := [VK.PINK, VK.WHITE]) -> void:
	if key != "":
		for e: Dictionary in _rows:
			if str(e["key"]) == key and float(e["out"]) < 0.0:
				e["n"] = int(e["n"]) + n
				(e["rtl"] as RichTextLabel).text = (e["mk"] as Callable).call(int(e["n"]))
				e["t"] = minf(float(e["t"]), 0.5)
				e["bump"] = 1.0
				return
	var row := Control.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.modulate.a = 0.0
	add_child(row)
	var isz := 46.0 if touch else 40.0
	var ic: Control
	if icon is Texture2D:
		var tr := TextureRect.new()
		tr.texture = icon
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic = tr
	else:
		ic = _DrawIcon.new()
		ic.set("icon", str(icon))
		ic.set("ca", icol[0])
		ic.set("cb", icol[1])
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ic.size = Vector2(isz, isz)
	row.add_child(ic)
	var rtl := RichTextLabel.new()
	rtl.bbcode_enabled = true
	rtl.fit_content = true
	rtl.autowrap_mode = TextServer.AUTOWRAP_OFF
	rtl.scroll_active = false
	rtl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rtl.clip_contents = false
	rtl.add_theme_font_size_override("normal_font_size", _font_px)
	rtl.add_theme_font_size_override("bold_font_size", _font_px + 4)
	rtl.add_theme_font_override("bold_font", VK.title())
	rtl.add_theme_color_override("default_color", VK.WHITE)
	rtl.add_theme_color_override("font_outline_color", HK.OUT)
	rtl.add_theme_constant_override("outline_size", 7 if touch else 6)
	rtl.add_theme_color_override("font_shadow_color", Color(0.05, 0.06, 0.12, 0.45))
	rtl.add_theme_constant_override("shadow_offset_x", 0)
	rtl.add_theme_constant_override("shadow_offset_y", 3)
	rtl.add_theme_constant_override("shadow_outline_size", 9 if touch else 8)
	rtl.text = mk.call(n)
	row.add_child(rtl)
	_rows.append({"node": row, "rtl": rtl, "icon": ic, "key": key, "n": n, "mk": mk, "t": 0.0, "out": -1.0, "y": -1.0, "bump": 0.0})
	n_pushed += 1
	# 太多了：最老的那几条提前走（照样一条一条走，只是间隔缩短成 GAP_RUSH）
	var live := 0
	for e: Dictionary in _rows:
		if _waiting(e):
			live += 1
	var i := 0
	while live > cap and i < _rows.size():
		var e: Dictionary = _rows[i]
		if _waiting(e):
			e["t"] = LIFE
			e["rush"] = true
			live -= 1
		i += 1


## 「击败 X」一条（骷髅图标；kind 0 普通 / 1 精英 / 2 首领 / 3 修士；extra = 后面一小段灰字）。
## 大世界（raid_hud.kill_note）和万仙斗法场（brawl_level）共用这一个写法，同名的并成 ×N
func kill(nm: String, kind := 0, extra := "") -> void:
	if nm == "":
		return
	var tagc: Array = [VK.SKY, VK.ORANGE, VK.YELLOW, Color("8fd0ff")]
	var tag: Array = ["", "精英 ", "首领 ", ""]
	var k2 := clampi(kind, 0, 3)
	if nm.begins_with("精英·"):
		nm = nm.substr(3)
		k2 = maxi(k2, 1)
	var tc: Color = tagc[k2]
	var pre := "[color=%s]击败[/color] " % _hx(VK.SKY)
	var t0 := "" if tag[k2] == "" else "[color=%s]%s[/color]" % [_hx(tc), tag[k2]]
	var ex := "" if extra == "" else "  [color=#ffffffd0]%s[/color]" % extra
	var mk := func(k: int) -> String:
		return pre + t0 + "[b]%s[/b]" % nm + ("" if k <= 1 else " [color=%s][b]×%d[/b][/color]" % [_hx(VK.YELLOW), k]) + ex
	push("kill|%s|%d|%s" % [nm, k2, extra], mk, 1, "skull", [VK.WHITE if k2 == 0 else tc, VK.INK])


static func _hx(c: Color) -> String:
	return "#" + c.to_html(false)


## 还没到点走的那条（亮着、计时没满）
static func _waiting(e: Dictionary) -> bool:
	return float(e["out"]) < 0.0 and float(e["t"]) < LIFE


## 同 key 的那条还亮着（没开始离场）
func has_live(key: String) -> bool:
	for e: Dictionary in _rows:
		if str(e["key"]) == key and float(e["out"]) < 0.0:
			return true
	return false


## 同 key 那条现在的字（去掉 bbcode；key 空 = 最新那条）；没有 = ""（自检用）
func text_of(key: String) -> String:
	for i in range(_rows.size() - 1, -1, -1):
		var e: Dictionary = _rows[i]
		if key == "" or str(e["key"]) == key:
			return (e["rtl"] as RichTextLabel).get_parsed_text()
	return ""


## 现在这一列占的地方（没有条 = 空 Rect2）
func extent() -> Rect2:
	var r := Rect2()
	var first := true
	for e: Dictionary in _rows:
		var rn: Control = e["node"]
		var rr := Rect2(rn.position, rn.size)
		r = rr if first else r.merge(rr)
		first = false
	return r


## 现在还在屏幕上的条数（含正在离场的）
func count() -> int:
	return _rows.size()


func _process(dt: float) -> void:
	if _rows.is_empty():
		return
	var gap := 6.0 if touch else 4.0
	var y := anchor.y
	var prev_ok := true      # 上一条（更老的）已经走开 GAP_OUT 秒了（或者没有上一条）
	var i := 0
	while i < _rows.size():
		var e: Dictionary = _rows[i]
		var row: Control = e["node"]
		var rtl: RichTextLabel = e["rtl"]
		var ic: Control = e["icon"]
		var t := float(e["t"]) + dt
		e["t"] = t
		var out := float(e["out"])
		if out >= 0.0:
			out += dt
		elif t >= LIFE and prev_ok:
			out = 0.0      # 到时间、且上一条已经走开 GAP_OUT 秒：轮到它
		e["out"] = out
		prev_ok = out >= (GAP_RUSH if bool(e.get("rush", false)) else GAP_OUT)
		if out >= OUT_T:
			row.queue_free()
			_rows.remove_at(i)
			continue
		# 排版：图标在左、字在右，整条右对齐到 anchor.x
		# 字只在起条、并数字时变：进场和弹那一下照旧每帧量，之后宽高不会再动
		var wh: Vector2 = e.get("wh", Vector2.ZERO)
		if wh.x <= 0.0 or t < 0.6 or float(e["bump"]) > 0.0:
			var tw := rtl.get_content_width()
			var th := maxf(rtl.get_content_height(), float(_font_px) + 8.0)
			var isz := ic.size.x
			var now := Vector2(isz + 8.0 + tw, maxf(isz, th))
			if now != wh:
				wh = now
				e["wh"] = now
				row.size = now
				row.pivot_offset = Vector2(now.x, now.y * 0.5)
				ic.position = Vector2(0.0, (now.y - isz) * 0.5)
				rtl.position = Vector2(isz + 8.0, (now.y - th) * 0.5)
				rtl.size = Vector2(tw + 4.0, th)
		var w := wh.x
		var h := wh.y
		# 竖直位置：离场的那条从自己原来的位置往上飘（不占位）；其余的往上补位
		var ry: float = float(e["y"])
		if out >= 0.0:
			var k := out / OUT_T
			var ke := k * k * (3.0 - 2.0 * k)
			row.position = Vector2(roundf(anchor.x - w), roundf(ry - RISE * ke))
			row.modulate.a = 1.0 - ke
			row.scale = Vector2.ONE
		else:
			ry = y if ry < 0.0 else lerpf(ry, y, 1.0 - exp(-14.0 * dt))
			e["y"] = ry
			y += h + gap
			var a := clampf(t / 0.12, 0.0, 1.0)
			var dx := 70.0 * (1.0 - HK.out_back(t / IN_T, 1.6))
			var s := 1.0
			var bump := float(e["bump"])
			if bump > 0.0:
				s += 0.12 * bump
				e["bump"] = maxf(bump - dt * 5.0, 0.0)
			# 停稳了的几条位置、透明度都不变，不重写
			var put := Vector4(roundf(anchor.x - w + dx), roundf(ry), a, s)
			if put != e.get("put"):
				e["put"] = put
				row.position = Vector2(put.x, put.y)
				row.modulate.a = a
				row.scale = Vector2(s, s)
		i += 1


## 程序画的小图标（击败 = 骷髅…），描一圈墨边好压在画面上
class _DrawIcon extends Control:
	var icon := "skull"
	var ca := Color.WHITE
	var cb := Color.BLACK

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var o := r.grow(-size.x * 0.06)
		var pen := HudPen.Pen.new()      # 攒在一起一次画完：原来一条「击败」就是 84 次绘制，打起来占整屏的一大半
		# 墨色外轮廓：往四周错 2 像素各画一遍墨色
		for d: Vector2 in [Vector2(-2, 0), Vector2(2, 0), Vector2(0, -2), Vector2(0, 2), Vector2(0, 3)]:
			VKIcons.draw(pen, icon, Rect2(o.position + d, o.size), HK.OUT, HK.OUT)
		VKIcons.draw(pen, icon, o, ca, cb)
		pen.flush(self)
