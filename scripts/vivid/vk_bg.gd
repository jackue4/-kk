extends Control
## 局外全屏页的底（docs/10）：浅灰纸，左边一大块主题蓝圆角卡（人物 / 主图压在上面）。不再有网格、斜纹、网点、英文水印和小字。
## 参数：block（蓝块的范围，局部坐标；size 为 0 = 不画；左缘贴着屏幕时只圆右边两个角）、block_col / block_col_b（下 / 上）、dim、base_a。
## watermark / code / grid / corner_deco 是老接口，收下但不画。画面不动，参数变了才重画。
## 故意不写 class_name：const VKBg := preload("res://scripts/vivid/vk_bg.gd")。

const VK := preload("res://scripts/vivid/vk.gd")

var block := Rect2()
var block_col := VK.BLUE
var block_col_b := Color("5c93ff")
var watermark := ""
var code := ""
var grid := 64.0
var dim := 0.0                     # 整体压一层（弹窗时）
var corner_deco := true
var base_a := 1.0                  # 底色不透明度（<1 = 底下垫着的东西（拍下来的场景）隐约透出来）
var _drawn: Array = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(_dt: float) -> void:
	if _drawn != [block, block_col, block_col_b, dim, base_a]:
		queue_redraw()


func _draw() -> void:
	_drawn = [block, block_col, block_col_b, dim, base_a]
	draw_rect(Rect2(Vector2.ZERO, size), Color(VK.BG, base_a))
	if block.size.x > 1.0 and block.size.y > 1.0:
		var q := 34.0
		var ql := q if block.position.x > 1.0 else 0.0
		var pts := VK.rr4(block, ql, q, q, ql)
		VK.fill(self, VK.rr4(block.grow(4.0), ql, q + 4.0, q + 4.0, ql), Color(VK.INK, 0.14))
		VK.fill_vgrad(self, pts, block_col_b, block_col)
	if dim > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.05, 0.06, dim))
