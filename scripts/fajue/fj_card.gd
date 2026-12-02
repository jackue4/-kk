extends Control
## 法诀 · 捡到功法时屏幕左边滑进来的一张卡：图标 | 品阶 · 类别 / 名字 / 一句说明 / 「未入库」。
## 挂在大世界界面（raid_hud._root）下；fj_world.gd 建、往里塞。一次最多叠三张，旧的往下让、到时间淡出。
## 图标先用占位图（fj_world.tex：assets/fajue/drops/<id>.png 有就用，没有退回卷轴图），以后换成正式的卡面。
## 故意不写 class_name：const FjCard := preload("res://scripts/fajue/fj_card.gd")。

const FjLoot := preload("res://scripts/fajue/fj_loot.gd")

const W := 400.0
const H := 112.0
const GAP := 10.0
const HOLD := 2.8          # 停留几秒（稀有的多停一秒）
const MAX_N := 3

var touch := false
var _cards: Array = []     # [{node, t, hold, y}]


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## it = 大世界里的物品（fj_world.item_of 造的）；tex = 图标；left = 身上一共背着几件（含这件）
func push(it: Dictionary, tex: Texture2D, left: int) -> void:
	var fj := {"k": str(it.get("kind", "fj_item")).trim_prefix("fj_"), "id": str(it.get("id", ""))}
	var t := clampi(FjLoot.tier_of(fj), 0, 3)
	var col: Color = FjLoot.TIER_COL[t]
	var rare := t >= 2 or str(fj["k"]) != "item"
	var card := Panel.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.size = Vector2(W, H)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.05, 0.07, 0.9)
	sb.border_color = Color(col, 0.95)
	sb.set_border_width_all(2)
	sb.border_width_left = 6
	sb.set_corner_radius_all(10)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 6
	card.add_theme_stylebox_override("panel", sb)
	add_child(card)
	# 图标：底下一团品阶色的光
	var glow := Panel.new()
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gs := StyleBoxFlat.new()
	gs.bg_color = Color(col, 0.18)
	gs.set_corner_radius_all(44)
	glow.add_theme_stylebox_override("panel", gs)
	glow.position = Vector2(14.0, 12.0)
	glow.size = Vector2(88.0, 88.0)
	card.add_child(glow)
	var ic := TextureRect.new()
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ic.texture = tex
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.position = Vector2(18.0, 16.0)
	ic.size = Vector2(80.0, 80.0)
	card.add_child(ic)
	# 还是占位卷轴图（这一条没有自己的图）时：图标上压一个本条的字，靠这个字认；有自己的图（图里已经有字）就不压
	var placeholder := tex == null or tex.resource_path.ends_with("icon_ex_scroll.png")
	var gl := _lbl(FjLoot.glyph_of(fj), 30, Color(1.0, 0.97, 0.9))
	gl.visible = placeholder
	gl.add_theme_color_override("font_outline_color", Color(col.darkened(0.55), 1.0))
	gl.add_theme_constant_override("outline_size", 8)
	gl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	gl.position = Vector2(18.0, 16.0)
	gl.size = Vector2(80.0, 80.0)
	card.add_child(gl)
	var x0 := 114.0
	var head := _lbl("%s阶 · %s" % [FjLoot.TIER_NAMES[t], FjLoot.kind_of(fj)], 16, col.lightened(0.2))
	head.position = Vector2(x0, 10.0)
	card.add_child(head)
	var nm := _lbl(FjLoot.name_of(fj), 26, Color(1.0, 0.96, 0.88))
	nm.position = Vector2(x0, 30.0)
	card.add_child(nm)
	var tip := _lbl(FjLoot.tip_of(fj), 14, Color(0.82, 0.8, 0.76))
	tip.position = Vector2(x0, 64.0)
	tip.size = Vector2(W - x0 - 12.0, 20.0)
	tip.clip_text = true
	tip.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	card.add_child(tip)
	var foot := _lbl("未入库 · 身上共 %d 件 · 撤离才算你的" % left, 14, Color(1.0, 0.62, 0.48))
	foot.position = Vector2(x0, 86.0)
	card.add_child(foot)
	card.modulate.a = 0.0
	_cards.push_front({"node": card, "t": 0.0, "hold": HOLD + (1.0 if rare else 0.0), "y": -1.0})
	while _cards.size() > (MAX_N - 1 if touch else MAX_N):      # 触屏只叠两张（第三张会压到左下的摇杆）
		var old: Dictionary = _cards.pop_back()
		(old["node"] as Node).queue_free()


func _lbl(text: String, fs: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	return l


func count() -> int:
	return _cards.size()


func _process(dt: float) -> void:
	var vs := get_viewport_rect().size
	# 左边、屏幕中线略上（桌面左边是空的；触屏左上是玩家牌和提示、左下是摇杆，中间这一段空着）
	var x := 24.0
	var y0 := vs.y * (0.27 if touch else 0.36)
	var i := _cards.size() - 1
	while i >= 0:
		var c: Dictionary = _cards[i]
		c["t"] = float(c["t"]) + dt
		var t := float(c["t"])
		var hold := float(c["hold"])
		var node: Control = c["node"]
		if t > hold + 0.35:
			node.queue_free()
			_cards.remove_at(i)
		i -= 1
	for j in _cards.size():
		var c: Dictionary = _cards[j]
		var t := float(c["t"])
		var node: Control = c["node"]
		var ty := y0 + float(j) * (H + GAP)
		c["y"] = ty if float(c["y"]) < 0.0 else lerpf(float(c["y"]), ty, 1.0 - exp(-14.0 * dt))
		var u := clampf(t / 0.28, 0.0, 1.0)
		var ein := 1.0 - pow(1.0 - u, 3.0)
		var out := clampf((t - float(c["hold"])) / 0.35, 0.0, 1.0)
		node.position = Vector2(x - (1.0 - ein) * (W * 0.6) - out * 40.0, float(c["y"]))
		node.modulate.a = ein * (1.0 - out)
