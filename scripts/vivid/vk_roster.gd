extends RefCounted
## 「胶片竖列」名册卡（2026-12-08，传承养成页 / 法诀页的左列共用一个画法；现在只有法诀页在用）。
## 用户原话：「养成这块的管理做的很不好，也不方便管理，一次只能看到一张卡片，点一下张才能切换，我希望左侧有个预览，能简单看到三-4个即可，
## 可以通过左侧这个列表快速切换到其它的传承去养成」。参考图：闪域兔姬那张（左边竖着一列头像卡，选中的大一号、往右探出来、一枚荧光箭头指向中间），
## 绝区零式的名册（选中的那个带色签）。规范见 _tasks/vivid/ROSTER_PAGES.md。
## 12-08 晚改圆润版（用户：「不要用这种直角，做点倒角，圆润一点，卡片底下的投影也很假」）：圆角卡 + 羽化软影 + 上亮下暗的釉面 + 细淡边；
## 选中 = 身后一团本色软光 + 2 像素黄绿边 + 左缘一颗黄绿圆头竖签 + 右缘一颗黄绿圆点（替掉以前的粉色错位硬影和尖三角箭头）。画法底层见 vk_soft.gd。
## 这里只画「一张卡」的静态部分：底、左边的图块（图往上探出一点，像贴纸）、选中的标记。卡里的字由调用方自己画（card() 返回字区）。
## 故意不写 class_name：const VKRoster := preload("res://scripts/vivid/vk_roster.gd")。

const VK := preload("res://scripts/vivid/vk.gd")
const VKSoft := preload("res://scripts/vivid/vk_soft.gd")


## r = 这张卡的框（选中时放大 / 右移由调用方算好）。opt：
##   accent: Color   图块底色（品阶色 / 类别色），选中时身后那团软光也是它
##   tex: Texture2D  图块里的图（等比塞进去、底边对齐，往上探出 pop）
##   sel: float      0..1 选中程度（补间时给中间值）
##   dark: bool      暗底版（压在星空 / 3D 场景上：深色玻璃面 + 白字）
##   dim: bool       没得到 / 锁着：图压成剪影、图块发灰
##   art_w: float    图块宽（默认 = 高 × 0.9）
##   pop: float      图往上探出多少像素（默认 高 × 0.14）
##   glyph: String   没有图时图块正中写一个字（法诀的诀谱用）
## 返回 {"text": Rect2 字区, "art": Rect2 图块}
static func card(ci: CanvasItem, r: Rect2, opt := {}) -> Dictionary:
	var sel := clampf(float(opt.get("sel", 0.0)), 0.0, 1.0)
	var dark := bool(opt.get("dark", false))
	var dim := bool(opt.get("dim", false))
	var acc: Color = opt.get("accent", VK.BLUE)
	var k := VKSoft.K
	var d := r.size.y * k
	var rad := minf(14.0, r.size.y * 0.22)
	# 选中：身后一团本色软光（比错位色块柔，星空上也看得出是「亮起来」）
	if sel > 0.01:
		VKSoft.soft(ci, r.get_center() + Vector2(0.0, 4.0), r.size * Vector2(0.64, 0.95), Color(acc, 0.36 * sel))
	# 软影：选中的浮起来一点（影子更大、更开）
	var sh := Color(0.0, 0.0, 0.0, lerpf(0.36, 0.44, sel)) if dark else Color(VKSoft.SHADOW, lerpf(0.16, 0.24, sel))
	VKSoft.shadow(ci, r, rad, k, lerpf(10.0, 16.0, sel), sh, Vector2(0.0, lerpf(5.0, 8.0, sel)))
	var body: PackedVector2Array
	if dark:
		var base := VK.GLASS.lerp(VK.GLASS_HI, sel)
		body = VKSoft.face(ci, r, rad, k, Color(base.lightened(0.08), base.a), Color(base.darkened(0.25), base.a), 0.07, Color(1.0, 1.0, 1.0, 0.15), 1.2)
	else:
		body = VKSoft.face(ci, r, rad, k, VK.WHITE, Color("f5f7fb"), 0.0, VKSoft.EDGE, 1.5)
	# 图块：左边一块圆角色块（竖直渐变 + 上半一层釉光），没得到的发灰
	var aw := float(opt.get("art_w", r.size.y * 0.9))
	var ar := Rect2(r.position + Vector2(7.0 + d * 0.15, 7.0), Vector2(aw, r.size.y - 14.0))
	var arad := minf(10.0, ar.size.y * 0.24)
	var apts := VKSoft.rr(ar, arad, k)
	var a0 := acc.lightened(0.28)
	var a1 := acc.darkened(0.12)
	if dim:
		a0 = a0.lerp(Color(0.62, 0.66, 0.74), 0.75)
		a1 = a1.lerp(Color(0.42, 0.46, 0.55), 0.75)
	VKSoft.fill_v(ci, apts, a0, a1)
	var gl := ar.grow(4.0)
	gl.size.y = ar.size.y * 0.48 + 4.0
	VK.fill_clip(ci, PackedVector2Array([gl.position, Vector2(gl.end.x, gl.position.y), gl.end, Vector2(gl.position.x, gl.end.y)]), apts, Color(1, 1, 1, 0.14))
	var tex: Texture2D = opt.get("tex", null)
	if tex != null:
		var pop := float(opt.get("pop", r.size.y * 0.14))
		var bx := Rect2(ar.position + Vector2(-2.0, -pop), ar.size + Vector2(4.0, pop - 2.0))
		var ts := tex.get_size()
		var s := minf(bx.size.x / maxf(ts.x, 1.0), bx.size.y / maxf(ts.y, 1.0))
		var ds := ts * s
		var dst := Rect2(Vector2(bx.position.x + (bx.size.x - ds.x) * 0.5, bx.end.y - ds.y), ds)
		var mod := Color(0.16, 0.19, 0.3, 0.88) if dim else Color(1, 1, 1)
		ci.draw_texture_rect(tex, dst, false, mod)
	elif str(opt.get("glyph", "")) != "":
		var g := str(opt["glyph"])
		var gfs := int(ar.size.y * 0.5)
		VK.text(ci, VK.title(), g, ar.get_center().x + d * 0.1, ar.get_center().y, gfs, Color(1, 1, 1, 0.55 if dim else 1.0), 1, 3, Color(acc.darkened(0.55), 0.7))
	VK.outline(ci, apts, Color(0, 0, 0, 0.3) if dark else Color(VK.INK, 0.18), 1.2)
	if sel > 0.01:
		# 选中：2 像素黄绿边（白卡上用墨）+ 左缘一颗黄绿圆头竖签 + 右缘一颗黄绿圆点（指向中间那块）
		VK.outline(ci, body, Color(VK.LIME if dark else VK.INK, sel), 2.0)
		var bh := r.size.y - 26.0
		VK.fill(ci, VKSoft.rr(Rect2(r.position + Vector2(-3.0, 13.0), Vector2(6.0 + bh * k, bh)), 3.0, k), Color(VK.LIME, sel))
		var tip := Vector2(r.end.x - d * 0.5 + 6.0 + 6.0 * sel, r.get_center().y)
		VKSoft.soft(ci, tip, Vector2(15.0, 15.0), Color(VK.LIME, 0.5 * sel))
		ci.draw_circle(tip, 6.5, Color(VK.LIME, sel), true, -1.0, true)
		ci.draw_circle(tip + Vector2(-1.8, -1.8), 2.0, Color(1, 1, 1, 0.75 * sel), true, -1.0, true)
	var tx := ar.end.x + d * 0.5 + 14.0
	return {"text": Rect2(Vector2(tx, r.position.y + 6.0), Vector2(maxf(r.end.x - d - tx - 10.0, 10.0), r.size.y - 12.0)), "art": ar}


## 名册上下的小翻页钮：圆角小片（软影 + 釉面）+ 圆头 V 形箭头。hot = 按着 / 悬停；off = 到头了（压淡、没影子）
static func pager(ci: CanvasItem, r: Rect2, up: bool, hot := false, off := false, dark := false) -> void:
	var k := VKSoft.K
	var rad := minf(12.0, r.size.y * 0.3)
	var dn := 2.0 if hot else 0.0
	var fr := Rect2(r.position + Vector2(0.0, dn), r.size)
	if not off:
		VKSoft.shadow(ci, r, rad, k, 10.0 if not hot else 6.0, Color(0, 0, 0, 0.36) if dark else VKSoft.SHADOW, Vector2(0.0, 5.0 if not hot else 2.0))
	var a := 0.45 if off else 1.0
	if hot:
		VKSoft.face(ci, fr, rad, k, Color(VK.INK2, a), Color(VK.INK, a), 0.06, Color(VK.LIME, 0.6), 1.5)
	elif dark:
		VKSoft.face(ci, fr, rad, k, Color(VK.GLASS_HI.lightened(0.08), VK.GLASS_HI.a * a), Color(VK.GLASS_HI.darkened(0.2), VK.GLASS_HI.a * a), 0.07 * a, Color(1, 1, 1, 0.15 * a), 1.2)
	else:
		VKSoft.face(ci, fr, rad, k, Color(VK.WHITE, a), Color(Color("eef1f7"), a), 0.0, VKSoft.EDGE, 1.5)
	var c := fr.get_center()
	var s := minf(fr.size.y * 0.22, 10.0)
	var fg := VK.WHITE if (hot or dark) else VK.INK
	_chevron(ci, c, s, up, Color(fg, 0.35 if off else 1.0), 4.0)


## 圆头 V 形箭头（线段 + 每个点补一颗圆，不出尖角）
static func _chevron(ci: CanvasItem, c: Vector2, s: float, up: bool, col: Color, w: float) -> void:
	var dy := -1.0 if up else 1.0
	var pts := PackedVector2Array([c + Vector2(-s, -dy * s * 0.5), c + Vector2(0.0, dy * s * 0.5), c + Vector2(s, -dy * s * 0.5)])
	ci.draw_polyline(pts, col, w, true)
	for p in pts:
		ci.draw_circle(p, w * 0.5, col, true, -1.0, true)
