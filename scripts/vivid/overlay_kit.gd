extends RefCounted
## 全屏流程 / 演出类界面（撤离结算 / 定阶转轮 / 境界横幅 / 全屏播报 / 择境入境 / 载入页 / 渡劫读条）共用的小工具（2026-12-08「晴空漫画」换风格，规范 _tasks/vivid/STYLE.md）。
## vk.gd / vk_fx.gd 是几个人同时在用的公共库（不改），这里只放「自己在 _draw 里画的演出」要用的东西：
##   · 缓动：out_back / out_cubic / elastic
##   · 画在 _draw 里的大字：stamp_draw（从大砸下来 + 描边残影往外扩）、kinetic_draw（一行字逐个砸进来）。
##     按调用方自己的时钟走（真实时间、「点一下跳过」能直接拨到终点）—— VKFx.stamp / kinetic 是建 Label + Tween 的，时钟被拨到终点时 Tween 还在慢慢走，
##     而且结算 / 转轮这种一页几十个字的演出，用一个节点画全部比几十个 Label 省
##   · rings_draw / burst_draw：同心圆扩散、漫画放射线（同 VKFx.rings / burst 的样子，但按调用方的时钟画）
##   · photo：把一张图（拍下来的场景）按 cover 方式填进一块凸多边形（斜切蓝块里的「主图」）
##   · plate：一块带硬投影的平行四边形（漫画贴纸那种，不糊）
##   · Confetti：三色斜片 + 四角星的小粒子层（一个节点画全部；没粒子时不重画）
## 故意不写 class_name：const OKit := preload("res://scripts/vivid/overlay_kit.gd")。

const VK := preload("res://scripts/vivid/vk.gd")


# ---------------------------------------------------------------- 缓动
static func out_back(x: float, s := 1.9) -> float:
	var y := clampf(x, 0.0, 1.0) - 1.0
	return 1.0 + (s + 1.0) * y * y * y + s * y * y


static func out_cubic(x: float) -> float:
	var u := 1.0 - clampf(x, 0.0, 1.0)
	return 1.0 - u * u * u


## 弹性：过冲两三下再停住
static func elastic(x: float) -> float:
	if x <= 0.0:
		return 0.0
	if x >= 1.0:
		return 1.0
	return pow(2.0, -10.0 * x) * sin((x * 10.0 - 0.75) * TAU / 3.0) + 1.0


# ---------------------------------------------------------------- 画在 _draw 里的大字
## 一段字从 k0 倍大砸到原样（过冲一下），落下那一刻一份 ghost 色的描边残影往外扩散淡掉。lt = 这段字自己的时钟（< 0 = 还没出来）。
## center = 字的中心；xf = 调用方外面套着的变换（画完还原成它）
static func stamp_draw(ci: CanvasItem, f: Font, s: String, center: Vector2, fs: int, col: Color, oc: Color, ow: int, lt: float,
		ghost := VK.LIME, k0 := 1.9, dur := 0.26, xf := Transform2D.IDENTITY) -> void:
	if lt < 0.0 or s == "" or f == null:
		return
	var e := clampf(lt / dur, 0.0, 1.0)
	var sc := lerpf(k0, 1.0, out_back(e, 2.2))
	var a := clampf(lt / 0.07, 0.0, 1.0) * col.a
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var base := Vector2(-w * 0.5, (f.get_ascent(fs) - f.get_descent(fs)) * 0.5)
	# 残影：落定前一点开始，往外扩 1.45 倍、淡掉
	var g := (lt - dur * 0.7) / 0.42
	if g > 0.0 and g < 1.0 and ghost.a > 0.0:
		var gs := 1.0 + 0.45 * out_cubic(g)
		ci.draw_set_transform_matrix(xf * Transform2D(0.0, Vector2(gs, gs), 0.0, center))
		ci.draw_string_outline(f, base, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(int(float(fs) * 0.05), 3), Color(ghost, ghost.a * 0.9 * (1.0 - g)))
	ci.draw_set_transform_matrix(xf * Transform2D(0.0, Vector2(sc, sc), 0.0, center))
	if ow > 0:
		ci.draw_string_outline(f, base, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ow, Color(oc, oc.a * a))
	ci.draw_string(f, base, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(col, a))
	ci.draw_set_transform_matrix(xf)


## 一行大字逐个砸进来（每个字隔 step 秒），以 center 为中心排开；返回整行宽
static func kinetic_draw(ci: CanvasItem, f: Font, s: String, center: Vector2, fs: int, col: Color, oc: Color, ow: int, lt: float,
		step := 0.07, ghost := VK.LIME, k0 := 2.2, xf := Transform2D.IDENTITY) -> float:
	if f == null:
		return 0.0
	var total := VK.text_w(f, s, fs)
	var x := center.x - total * 0.5
	var i := 0
	for ch in s:
		var w := VK.text_w(f, ch, fs)
		stamp_draw(ci, f, ch, Vector2(x + w * 0.5, center.y), fs, col, oc, ow, lt - step * float(i), ghost, k0, 0.26, xf)
		x += w
		i += 1
	return total


## 一行字什么时候全部落定（kinetic_draw 的时钟）
static func kinetic_len(s: String, step := 0.07) -> float:
	return step * float(maxi(s.length() - 1, 0)) + 0.26


# ---------------------------------------------------------------- 圈 / 放射线（按调用方的时钟）
## 同心圆扩散：u = 0..1（第一圈）；n 圈错开 gap（以 u 计）
static func rings_draw(ci: CanvasItem, c: Vector2, r0: float, r1: float, u: float, col: Color, w := 6.0, n := 3, gap := 0.2) -> void:
	for i in n:
		var v := (u - gap * float(i)) / maxf(1.0 - gap * float(n - 1), 0.05)
		if v <= 0.0 or v >= 1.0:
			continue
		var e := out_cubic(v)
		ci.draw_arc(c, lerpf(r0, r1, e), 0.0, TAU, 72, Color(col, col.a * (1.0 - v)), maxf(w * (1.0 - v * 0.6), 1.0), true)


## 漫画放射线：u = 0..1；尖刺从 r0 往外长、转一点、淡掉
static func burst_draw(ci: CanvasItem, c: Vector2, r0: float, r1: float, u: float, col: Color, n := 22, seed_ := 1) -> void:
	if u <= 0.0 or u >= 1.0:
		return
	var e := 1.0 - pow(1.0 - u, 2.5)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	for i in n:
		var a := TAU * float(i) / float(n) + rng.randf_range(-0.08, 0.08) + u * 0.15
		var len_k := rng.randf_range(0.6, 1.0)
		var ri := lerpf(r0, r1 * 0.55, e)
		var ro := lerpf(r0 * 1.4, r1 * len_k, e)
		var wd := rng.randf_range(0.025, 0.05) * (1.0 - u * 0.5)
		ci.draw_colored_polygon(PackedVector2Array([c + Vector2.from_angle(a - wd) * ri, c + Vector2.from_angle(a) * ro, c + Vector2.from_angle(a + wd) * ri]),
				Color(col, col.a * (1.0 - u)))


# ---------------------------------------------------------------- 块
## 带硬投影的平行四边形（投影是实色 / 半透明的整块错位，不糊）。返回这块的四个点
static func plate(ci: CanvasItem, r: Rect2, fill: Color, shadow := Color(0, 0, 0, 0), off := Vector2(5, 6), k := VK.SKEW) -> PackedVector2Array:
	var pts := VK.para(r, k)
	if shadow.a > 0.0:
		VK.fill(ci, VK.shift(pts, off), shadow)
	VK.fill(ci, pts, fill)
	return pts


## 一张图按 cover（铺满、居中裁掉多余）填进凸多边形 pts；tint 乘在图上
static func photo(ci: CanvasItem, tex: Texture2D, pts: PackedVector2Array, tint := Color.WHITE) -> void:
	if tex == null or pts.size() < 3:
		return
	var x0 := INF
	var y0 := INF
	var x1 := -INF
	var y1 := -INF
	for p in pts:
		x0 = minf(x0, p.x)
		y0 = minf(y0, p.y)
		x1 = maxf(x1, p.x)
		y1 = maxf(y1, p.y)
	var bw := maxf(x1 - x0, 1.0)
	var bh := maxf(y1 - y0, 1.0)
	var ts := tex.get_size()
	var ta := ts.x / maxf(ts.y, 1.0)
	var ba := bw / bh
	# 图的哪一块（UV）对上包围盒：宽的图裁左右、高的图裁上下
	var u0 := Vector2.ZERO
	var us := Vector2.ONE
	if ta > ba:
		us.x = ba / ta
		u0.x = (1.0 - us.x) * 0.5
	else:
		us.y = ta / ba
		u0.y = (1.0 - us.y) * 0.5
	var uvs := PackedVector2Array()
	uvs.resize(pts.size())
	for i in pts.size():
		uvs[i] = u0 + Vector2((pts[i].x - x0) / bw, (pts[i].y - y0) / bh) * us
	ci.draw_colored_polygon(pts, tint, uvs, tex)


## 斜纹（一块多边形里一道道细白斜线）：off = 滚动的相位（像素）
static func stripes(ci: CanvasItem, clip: PackedVector2Array, r: Rect2, step: float, off: float, col: Color, w := 2.0) -> void:
	var xx := r.position.x - r.size.y + fmod(off, step)
	while xx < r.end.x:
		var ln := PackedVector2Array([Vector2(xx, r.end.y), Vector2(xx + r.size.y * 0.6, r.position.y), Vector2(xx + r.size.y * 0.6 + w, r.position.y), Vector2(xx + w, r.end.y)])
		VK.fill_clip(ci, ln, clip, col)
		xx += step


# ---------------------------------------------------------------- 粒子
## 小粒子层：kind 0 = 三色斜片（翻着落）、1 = 实心四角星（不发光）。step(dt) 推，空了就不重画
class Confetti:
	extends Node2D
	var parts: Array = []      # {kind, pos, vel, t, life, size, col, rot, spin}
	var grav := 900.0

	## 一把斜片往外崩（cols 轮着用）
	func chips(at: Vector2, n: int, power := 1.0, cols: Array = []) -> void:
		var cs: Array = cols if not cols.is_empty() else [VK.BLUE, VK.PINK, VK.LIME, VK.YELLOW]
		for i in n:
			var a := TAU * (float(i) + randf() * 0.7) / float(maxi(n, 1))
			var sp := randf_range(260.0, 620.0) * power
			parts.append({"kind": 0, "pos": at, "vel": Vector2(cos(a), sin(a) * 0.85 - 0.35) * sp, "t": 0.0, "life": randf_range(0.55, 0.9),
					"size": randf_range(7.0, 12.0) * clampf(power, 0.6, 1.6), "col": cs[i % cs.size()], "rot": randf() * TAU, "spin": randf_range(-9.0, 9.0)})

	## 几颗四角星往外飘
	func sparks(at: Vector2, n: int, col: Color, power := 1.0) -> void:
		for i in n:
			var a := TAU * (float(i) + randf() * 0.6) / float(maxi(n, 1))
			parts.append({"kind": 1, "pos": at, "vel": Vector2.from_angle(a) * randf_range(170.0, 330.0) * power, "t": 0.0, "life": randf_range(0.4, 0.62),
					"size": randf_range(8.0, 13.0) * power, "col": col, "rot": randf() * TAU, "spin": randf_range(-5.0, 5.0)})

	func step(dt: float) -> void:
		if parts.is_empty():
			return
		var i := parts.size() - 1
		while i >= 0:
			var p: Dictionary = parts[i]
			var t: float = float(p["t"]) + dt
			if t >= float(p["life"]):
				parts.remove_at(i)
				i -= 1
				continue
			p["t"] = t
			var v: Vector2 = p["vel"]
			if int(p["kind"]) == 0:
				v = v * exp(-2.2 * dt) + Vector2(0.0, grav * dt)
			else:
				v = v * exp(-5.0 * dt)
			p["vel"] = v
			p["pos"] = (p["pos"] as Vector2) + v * dt
			p["rot"] = float(p["rot"]) + float(p["spin"]) * dt
			i -= 1
		queue_redraw()

	func _draw() -> void:
		for p: Dictionary in parts:
			var e := float(p["t"]) / float(p["life"])
			var col: Color = p["col"]
			var pos: Vector2 = p["pos"]
			var sz: float = p["size"]
			var rot: float = p["rot"]
			if int(p["kind"]) == 0:
				# 斜片：翻转（宽度跟着 cos 变）+ 平行四边形
				var wk := absf(cos(rot)) * 0.8 + 0.2
				var hx := Vector2(cos(rot * 0.3), sin(rot * 0.3)) * sz * wk
				var hy := Vector2(-sin(rot * 0.3), cos(rot * 0.3)) * sz * 0.55
				var sk := hx * 0.35
				draw_colored_polygon(PackedVector2Array([pos - hx - hy + sk, pos + hx - hy + sk, pos + hx + hy - sk, pos - hx + hy - sk]),
						Color(col, col.a * minf((1.0 - e) * 2.5, 1.0)))
			else:
				var s := sz * (1.0 - e * e) * (0.6 + 0.4 * minf(e * 6.0, 1.0))
				if s < 1.0:
					continue
				var pts := PackedVector2Array()
				for j in 8:
					var rr := s if j % 2 == 0 else s * 0.3
					pts.append(pos + Vector2.from_angle(rot + TAU * float(j) / 8.0) * rr)
				draw_colored_polygon(pts, Color(col, col.a * (1.0 - e)))
