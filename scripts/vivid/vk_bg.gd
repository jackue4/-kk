extends Control
## 「晴空漫画」局外全屏页的底：浅灰蓝底 + 淡网格 + 稀疏的「+」记号，左边一大块斜切的皇家蓝（人物 / 主图压在上面），
## 蓝块右缘一道粉、一道黄绿；蓝块里斜纹网点 + 一行巨大的淡英文水印（慢慢漂）；右上一行英文小字、左下「///」、右下三色块。
## 参考图：CITY SIGNAL 的角色属性 / 战斗关卡页。
## 参数：block（蓝块的范围，局部坐标；size 为 0 = 不画）、watermark（水印字）、code（右上小字）、block_col。
## 故意不写 class_name：const VKBg := preload("res://scripts/vivid/vk_bg.gd")。

const VK := preload("res://scripts/vivid/vk.gd")

var block := Rect2()
var block_col := VK.BLUE
var block_col_b := Color("5d8bff")
var watermark := ""
var code := ""
var grid := 64.0
var dim := 0.0                     # 整体压一层（弹窗时）
var corner_deco := true            # 左下「///」、右下三色块（页面底下排满东西时关掉）
var base_a := 1.0                  # 底色不透明度（<1 = 底下垫着的东西（拍下来的场景）隐约透出来）
var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(dt: float) -> void:
	_t += dt
	queue_redraw()


func _draw() -> void:
	var s := size
	draw_rect(Rect2(Vector2.ZERO, s), Color(VK.BG, base_a))
	# 顶上一抹更白（像参考图的光）
	VK.fill_vgrad(self, PackedVector2Array([Vector2.ZERO, Vector2(s.x, 0.0), Vector2(s.x, s.y * 0.5), Vector2(0.0, s.y * 0.5)]), Color(1, 1, 1, 0.65), Color(1, 1, 1, 0.0))
	# 网格
	var x := fmod(-_t * 4.0, grid)
	while x < s.x:
		draw_line(Vector2(x, 0.0), Vector2(x, s.y), VK.GRID, 1.0)
		x += grid
	var y := 0.0
	while y < s.y:
		draw_line(Vector2(0.0, y), Vector2(s.x, y), VK.GRID, 1.0)
		y += grid
	# 稀疏的十字
	var gx := grid * 4.0
	var ix := 0
	var cx := fmod(-_t * 4.0, grid) + grid * 2.0
	while cx < s.x:
		var cy := grid * (2.0 if ix % 2 == 0 else 6.0)
		while cy < s.y:
			VK.cross(self, Vector2(cx, cy), 7.0, Color(VK.INK, 0.22), 1.5)
			cy += grid * 8.0
		cx += gx
		ix += 1
	# 蓝块
	# 解锁演出从零宽展开，斜切超过当前宽度会造成四边形自交。至少保留一像素底边。
	if block.size.x > 1.0 and block.size.y > 0.0:
		var b := block
		var d := minf(b.size.y * 0.12, b.size.x - 1.0)
		var pts := PackedVector2Array([b.position, Vector2(b.end.x, b.position.y), Vector2(b.end.x - d, b.end.y), Vector2(b.position.x, b.end.y)])
		VK.fill_vgrad(self, pts, block_col_b, block_col)
		# 斜纹
		var st := 26.0
		var k := fmod(_t * 10.0, st)
		var xx := b.position.x - b.size.y + k
		while xx < b.end.x:
			var ln := PackedVector2Array([Vector2(xx, b.end.y), Vector2(xx + b.size.y * 0.6, b.position.y), Vector2(xx + b.size.y * 0.6 + 2.0, b.position.y), Vector2(xx + 2.0, b.end.y)])
			VK.fill_clip(self, ln, pts, Color(1, 1, 1, 0.05))
			xx += st
		# 网点（右下角渐隐）
		var hr := Rect2(b.position + Vector2(b.size.x * 0.5, b.size.y * 0.55), Vector2(b.size.x * 0.5, b.size.y * 0.45))
		_halftone_clip(hr, pts)
		# 水印
		if watermark != "":
			var f := VK.title()
			var fs := int(clampf(b.size.y * 0.3, 80.0, 260.0))
			var wx := b.position.x + 30.0 + sin(_t * 0.25) * 20.0
			VK.text(self, f, watermark, wx, b.position.y + b.size.y * 0.24, fs, Color(1, 1, 1, 0.13))
		# 右缘：粉 + 黄绿
		var pk := PackedVector2Array([Vector2(b.end.x, b.position.y), Vector2(b.end.x + 16.0, b.position.y), Vector2(b.end.x + 16.0 - d, b.end.y), Vector2(b.end.x - d, b.end.y)])
		VK.fill(self, pk, VK.PINK)
		var lm := PackedVector2Array([Vector2(b.end.x + 22.0, b.position.y), Vector2(b.end.x + 28.0, b.position.y), Vector2(b.end.x + 28.0 - d * 0.3, b.position.y + b.size.y * 0.3), Vector2(b.end.x + 22.0 - d * 0.3, b.position.y + b.size.y * 0.3)])
		VK.fill(self, lm, VK.LIME)
		# 顶边一条深一点的蓝线
		draw_line(b.position, Vector2(b.end.x, b.position.y), VK.BLUE_D, 3.0)
	# 右上英文小字 + 长线
	if code != "":
		var f2 := VK.title()
		var tw := VK.text(self, f2, code, s.x - 40.0, 36.0, 15, Color(VK.INK, 0.35), 2)
		draw_line(Vector2(s.x - 52.0 - tw - 260.0, 36.0), Vector2(s.x - 52.0 - tw, 36.0), Color(VK.INK, 0.15), 1.0)
	# 左下 ///、右下三色块
	if corner_deco:
		VK.slashes(self, Vector2(42.0, s.y - 46.0), 26.0, 3, [VK.BLUE, VK.BLUE, VK.BLUE])
		VK.tri_squares(self, Vector2(s.x - 128.0, s.y - 38.0), 11.0)
	if dim > 0.0:
		draw_rect(Rect2(Vector2.ZERO, s), Color(0.08, 0.1, 0.18, dim))


func _halftone_clip(r: Rect2, clip: PackedVector2Array) -> void:
	var step := 16.0
	var y := r.position.y
	var row := 0
	while y < r.end.y:
		var x := r.position.x + (step * 0.5 if row % 2 == 1 else 0.0)
		while x < r.end.x:
			var u := ((x - r.position.x) / r.size.x) * 0.6 + ((y - r.position.y) / r.size.y) * 0.4
			var rad := step * 0.42 * u * u
			if rad > 0.6 and Geometry2D.is_point_in_polygon(Vector2(x, y), clip):
				draw_circle(Vector2(x, y), rad, Color(1, 1, 1, 0.1))
			x += step
		y += step
		row += 1
