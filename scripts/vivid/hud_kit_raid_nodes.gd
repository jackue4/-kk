extends RefCounted
## 局内 HUD 会动的零件（2026-12-08「晴空漫画」换风格，暗底那一身；静态画法在 hud_kit_raid.gd，规范见 _tasks/vivid/STYLE.md）。
## 全都按真实时间走（慢动作 / 暂停里照样动完），只在动的时候开 _process / 重画，动完就停（手机网页别让一堆节点每帧重画）。
##   Strip      一条提示（raid_hud.toast / toast_icon、斗法场播报）：深色斜条 + 左边一道彩条 + 白字，从侧面滑进来（带回弹），到时候往外滑走淡掉
##   BandTitle  一行大字播报：墨色斜带从左擦进来（前沿一块黄绿），字一个个从大砸下来（实色硬投影 + 一圈描边残影往外扩），
##              下面一枚深色副标题签、右上角一枚粉色印签；停一会儿整块往上飘、色带从左往右收掉
##   AreaTitle  进区域 / Boss 登场的题名（BandTitle 换个位置 + 英文小字），接口照 realm_banner.gd：show_realm(字, 色, 副标题, 印) + _text/_col/_sub/_seal
##              （space_jump.gd 落地后会按这几个字段再放一遍）
##   InfoCard   大世界右上角的信息牌：在哪 · 妖兽几期 · 深度 / 禁地倒计时（粗斜体大数字 + 10 格分段条，最后三分钟变粉、最后 10 秒跳）/ 本局修为
## 故意不写 class_name：const HKN := preload("res://scripts/vivid/hud_kit_raid_nodes.gd")，HKN.Strip.new() …

const VK := preload("res://scripts/vivid/vk.gd")
const HK := preload("res://scripts/vivid/hud_kit_raid.gd")


# ====================================================================
# 提示条
# ====================================================================
class Strip:
	extends Control
	var text := ""
	var col := Color.WHITE
	var tex: Texture2D = null
	var from_left := false
	var life := 3.0
	var fs := 20
	var _t := 0.0
	var _last := 0
	var _tw := 0.0

	## s 字；c 语义色（左边彩条，字略带一点）；left = 从左边滑进来（触屏在玩家牌下面那一列）；icon = 字前面的物品图
	func setup(s: String, c: Color, size_fs: int, left: bool, icon: Texture2D = null, secs := 3.0) -> void:
		text = s
		col = HK.vivid(c)
		fs = size_fs
		from_left = left
		tex = icon
		life = secs
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_tw = VK.text_w(VK.body(), s, fs)
		var h := float(fs) + 20.0
		var ic := (h + 2.0) if tex != null else 0.0
		custom_minimum_size = Vector2(_tw + ic + h * HK.K * 2.0 + 40.0, h)
		size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if left else Control.SIZE_SHRINK_END

	func _process(_dt: float) -> void:
		var us := Time.get_ticks_usec()
		var dt := clampf(float(us - _last) * 1e-6, 0.0, 0.1) if _last > 0 else 0.0
		_last = us
		_t += dt
		if _t >= life + 0.45:
			set_process(false)
			queue_free()
			return
		# 只有进场 / 退场在动：中间那段不重画
		if _t < 0.4 or _t > life:
			queue_redraw()

	func _draw() -> void:
		var e := clampf(_t / 0.34, 0.0, 1.0)
		var q := clampf((_t - life) / 0.42, 0.0, 1.0)
		var dir := -1.0 if from_left else 1.0
		var a := clampf(_t / 0.1, 0.0, 1.0) * (1.0 - q)
		if a <= 0.005:
			return
		var off := dir * (80.0 * (1.0 - HK.out_back(e)) + 60.0 * q * q)
		var r := Rect2(Vector2(off, 0.0), size)
		HK.glass(self, r, col, HK.K, a, 0.18, 6.0)
		var x := r.position.x + size.y * HK.K + 18.0
		if tex != null:
			var s := size.y - 10.0
			draw_texture_rect(tex, Rect2(Vector2(x, 5.0), Vector2(s, s)), false, Color(1, 1, 1, a))
			x += s + 6.0
		VK.text(self, VK.body(), text, x, size.y * 0.5, fs, Color(Color.WHITE.lerp(col, 0.18), a))


# ====================================================================
# 一行大字播报（色带 + 一个个砸下来的字）
# ====================================================================
class BandTitle:
	extends Control
	var x_frac := 0.5
	var y_frac := 0.18
	var size_k := 1.0
	var fs_base := 70.0
	var hold := 2.4            # 字砸完以后停多久
	var eng := ""              # 色带左上的英文小字（装饰）
	var top_px := -1.0         # >= 0：色带上沿摆在这个高度（像素）而不按 y_frac——屏幕顶部的播报用（raid_hud 每帧按首领血条给）
	var x_lo := 0.0            # x_hi > x_lo 时色带左右不越过这两条线（避开左上玩家牌 / 右上小地图）
	var x_hi := 0.0
	var _text := ""
	var _sub := ""
	var _seal := ""
	var _col := Color.WHITE
	var _t := -1.0
	var _last := 0

	func _init() -> void:
		visible = false
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		process_mode = Node.PROCESS_MODE_ALWAYS
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		set_process(false)

	func play(text: String, col: Color, sub := "", seal := "") -> void:
		_text = text
		_col = col
		_sub = sub
		_seal = seal
		_t = 0.0
		_last = 0
		visible = true
		set_process(true)
		queue_redraw()

	## 正在放（自检 / 调用方判断用）
	func busy() -> bool:
		return _t >= 0.0

	func _t_done() -> float:
		return 0.16 + 0.07 * float(_text.length()) + 0.22

	## 色带的位置（不含收尾上飘）：x 夹在 x_lo..x_hi 里，top_px >= 0 时上沿贴 top_px
	func band_rect() -> Rect2:
		var vs := size
		var k := clampf(vs.y / 900.0, 0.6, 1.6) * size_k
		var fs := int(fs_base * k)
		var tw := VK.text_w(VK.title(), _text, fs)
		var bh := float(fs) * 1.32
		var bw := tw + 160.0 * k
		var cx := vs.x * x_frac
		if x_hi > x_lo:
			var ext := extent_w()      # 副标题签可能比色带宽：右边按两者里更宽的那个让
			cx = clampf(cx, x_lo + bw * 0.5, maxf(x_hi - ext + bw * 0.5, x_lo + bw * 0.5))
		cx = clampf(cx, bw * 0.5 + 12.0, vs.x - bw * 0.5 - 12.0)
		var cy := top_px + bh * 0.5 if top_px >= 0.0 else vs.y * y_frac
		return Rect2(Vector2(cx - bw * 0.5, cy - bh * 0.5), Vector2(bw, bh))

	## 整块从色带左端算起要占多宽（色带 / 往右错开的副标题签，取宽的）
	func extent_w() -> float:
		var k := clampf(size.y / 900.0, 0.6, 1.6) * size_k
		var bw := VK.text_w(VK.title(), _text, int(fs_base * k)) + 160.0 * k
		if _sub == "":
			return bw
		return maxf(bw, 28.0 * k + VK.text_w(VK.body(), _sub, int(22.0 * k)) + 52.0 * k)

	## 正在放时整块（色带 + 副标题签）的下沿，没在放 = -1（顶部的获得提示排在它下面）
	func bottom() -> float:
		if _t < 0.0 or _text == "":
			return -1.0
		var k := clampf(size.y / 900.0, 0.6, 1.6) * size_k
		var b := band_rect().end.y
		if _sub != "":
			b += 8.0 * k + 22.0 * k + 16.0 * k
		return b

	func _t_out() -> float:
		return _t_done() + hold

	func _process(_dt: float) -> void:
		var us := Time.get_ticks_usec()
		var dt := clampf(float(us - _last) * 1e-6, 0.0, 0.1) if _last > 0 else 0.0
		_last = us
		_t += dt
		if _t >= _t_out() + 0.5:
			_t = -1.0
			visible = false
			set_process(false)
		queue_redraw()

	func _draw() -> void:
		if _t < 0.0 or _text == "":
			return
		var vs := size
		var k := clampf(vs.y / 900.0, 0.6, 1.6) * size_k
		var f := VK.title()
		var fs := int(fs_base * k)
		var tw := VK.text_w(f, _text, fs)
		var bh := float(fs) * 1.32
		var bw := tw + 160.0 * k
		var brc := band_rect()
		var cx := brc.get_center().x
		var cy := brc.get_center().y
		var acc := HK.vivid(_col)
		# 收尾：整块往上飘 + 淡出，色带从左往右收掉
		var q := clampf((_t - _t_out()) / 0.5, 0.0, 1.0)
		var qa := 1.0 - q * q
		var lift := -28.0 * k * HK.out_cubic(q)
		var x0 := cx - bw * 0.5
		var y0 := cy - bh * 0.5 + lift
		# ① 色带：0 → 0.26 秒从左擦进来；右端跟一块黄绿斜块
		var e := HK.out_cubic(_t / 0.26)
		var xa := x0 + bw * HK.out_cubic(q)
		var xb := x0 + bw * e
		if xb - xa > 2.0:
			var br := Rect2(Vector2(xa, y0), Vector2(xb - xa, bh))
			var pts := VK.para(br, VK.SKEW)
			VK.fill(self, VK.shift(pts, Vector2(7.0, 8.0) * k), Color(acc, 0.9 * qa))
			VK.fill(self, pts, Color(VK.INK, 0.9 * qa))
			var sh := maxf(5.0 * k, 3.0)
			VK.fill_clip(self, VK.para(Rect2(Vector2(xa - bh, y0), Vector2(xb - xa + bh * 2.0, sh)), VK.SKEW), pts, Color(VK.LIME, qa))
			VK.fill_clip(self, VK.para(Rect2(Vector2(xa - bh, y0 + bh - sh * 0.8), Vector2(xb - xa + bh * 2.0, sh * 0.8)), VK.SKEW), pts, Color(1, 1, 1, 0.22 * qa))
			# 左端一道蓝竖条（题签的记号）
			VK.fill_clip(self, VK.para(Rect2(Vector2(xa, y0), Vector2(bh * VK.SKEW + 8.0 * k, bh)), VK.SKEW), pts, Color(VK.BLUE, qa))
			if e < 1.0:
				VK.fill(self, VK.para(Rect2(Vector2(xb - 20.0 * k, y0), Vector2(20.0 * k + bh * VK.SKEW, bh)), VK.SKEW), Color(VK.LIME, qa))
		# ② 英文小字（装饰）
		if eng != "":
			var ea := clampf((_t - 0.2) / 0.2, 0.0, 1.0) * qa
			VK.text(self, f, eng, x0 + bh * VK.SKEW + 6.0 * k, y0 - 13.0 * k, int(16.0 * k), Color(1, 1, 1, 0.85 * ea), 0, int(4.0 * k), Color(VK.INK, 0.8 * ea))
		# ③ 字：一个个从 1.9 倍砸下来；实色硬投影（语义色）；砸到以后一圈描边残影往外扩
		var x := cx - tw * 0.5
		var ow := maxi(int(9.0 * k), 4)
		for i in _text.length():
			var ch := _text[i]
			var cw := VK.text_w(f, ch, fs)
			var lt := _t - 0.16 - 0.07 * float(i)
			if lt > 0.0:
				var s := lerpf(1.9, 1.0, HK.out_back(lt / 0.24, 2.2))
				var a := clampf(lt / 0.06, 0.0, 1.0) * qa
				var c := Vector2(x + cw * 0.5, cy + lift)
				draw_set_transform(c, 0.0, Vector2(s, s))
				VK.text(self, f, ch, 5.0 * k, 6.0 * k, fs, Color(acc, a), 1, ow, Color(acc, a))
				VK.text(self, f, ch, 0.0, 0.0, fs, Color(1, 1, 1, a), 1, ow, Color(VK.INK, a))
				var g := (lt - 0.18) / 0.42
				if g > 0.0 and g < 1.0:
					var gs := 1.0 + 0.55 * HK.out_cubic(g)
					draw_set_transform(c, 0.0, Vector2(s * gs, s * gs))
					VK.text(self, f, ch, 0.0, 0.0, fs, Color(0, 0, 0, 0), 1, maxi(int(3.0 * k), 2), Color(VK.LIME, 0.85 * (1.0 - g) * qa))
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			x += cw
		# ④ 副标题：色带下面一枚深色签，0.35 秒起从左滑出来
		if _sub != "":
			var sa := clampf((_t - 0.34) / 0.2, 0.0, 1.0) * qa
			if sa > 0.0:
				var sfs := int(22.0 * k)
				var sw := VK.text_w(VK.body(), _sub, sfs) + 52.0 * k
				var sr := Rect2(Vector2(x0 + 28.0 * k - 30.0 * k * (1.0 - HK.out_back(sa)), y0 + bh + 8.0 * k), Vector2(sw, float(sfs) + 16.0 * k))
				HK.glass(self, sr, acc, HK.K, sa, 0.2, 5.0 * k)
				VK.text(self, VK.body(), _sub, sr.position.x + sr.size.y * HK.K + 18.0 * k, sr.get_center().y, sfs, Color(1, 1, 1, sa))
		# ⑤ 印：色带右上角一枚粉色斜签，字砸完时弹进来
		if _seal != "":
			var lt2 := _t - _t_done() + 0.12
			if lt2 > 0.0:
				var ss := lerpf(1.8, 1.0, HK.out_back(lt2 / 0.22, 2.4))
				var sa2 := clampf(lt2 / 0.06, 0.0, 1.0) * qa
				var sfs2 := int((26.0 if _seal.length() <= 1 else 20.0) * k)
				var sh2 := float(sfs2) + 14.0 * k
				var sw2 := HK.chip_w(_seal, sfs2, sh2)
				var sc := Vector2(x0 + bw - sw2 * 0.35, y0 - sh2 * 0.35)
				draw_set_transform(sc, -0.08, Vector2(ss, ss))
				VK.fill(self, VK.shift(VK.para(Rect2(Vector2(-sw2 * 0.5, -sh2 * 0.5), Vector2(sw2, sh2))), Vector2(3, 4) * k), Color(VK.INK, 0.8 * sa2))
				HK.chip(self, Vector2(-sw2 * 0.5, -sh2 * 0.5), _seal, VK.PINK, sfs2, sh2, sa2)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 进区域 / Boss 登场的题名：接口照 realm_banner.gd（show_realm + _text / _col / _sub / _seal），space_jump.gd 落地后会再放一遍
class AreaTitle:
	extends BandTitle

	func _init() -> void:
		super()
		x_frac = 0.66
		y_frac = 0.3
		fs_base = 80.0
		hold = 2.6
		eng = "AREA // ENTER"

	func show_realm(text: String, col: Color, sub := "", seal := "境") -> void:
		play(text, col, sub, seal)


# ====================================================================
# 大世界右上角的信息牌
# ====================================================================
class InfoCard:
	extends Control
	var touch := false
	var total := 1200.0
	var _where := ""
	var _tag := ""
	var _danger := false
	var _depth := ""
	var _left := 0.0
	var _rot := ""
	var _ins := ""
	var _extra := ""
	var _sig := ""
	var _last := 0
	var _t := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_process(false)

	func _fs(desk: int, tch: int) -> int:
		return tch if touch else desk

	## 每帧调；字 / 秒数变了才重新排版、重画（最后 10 秒一直重画：倒计时在跳）
	func set_data(where: String, tag: String, danger: bool, depth: String, left: float, rot: String, ins: String, extra: String) -> void:
		_left = left
		var sig := "%s|%s|%s|%s|%d|%s|%s|%s" % [where, tag, danger, depth, int(ceilf(left)), rot, ins, extra]
		set_process(left <= 10.5 and left > 0.0)
		if sig == _sig:
			return
		_sig = sig
		_where = where
		_tag = tag
		_danger = danger
		_depth = depth
		_rot = rot
		_ins = ins
		_extra = extra
		_relayout()
		queue_redraw()

	func _process(_dt: float) -> void:
		var us := Time.get_ticks_usec()
		var dt := clampf(float(us - _last) * 1e-6, 0.0, 0.1) if _last > 0 else 0.0
		_last = us
		_t += dt
		queue_redraw()

	func _rows() -> Array:
		# [行高, 行宽]
		var ft := VK.title()
		var fb := VK.body()
		var w1 := VK.text_w(ft, _where, _fs(25, 28))
		if _tag != "":
			w1 += 12.0 + HK.chip_w(_tag, _fs(16, 18), float(_fs(16, 18)) + 10.0)
		if _depth != "":
			w1 += 12.0 + VK.text_w(fb, _depth, _fs(18, 21))
		var w2 := HK.chip_w("禁地", _fs(16, 18), float(_fs(16, 18)) + 10.0) + 10.0 + VK.text_w(ft, "00:00", _fs(42, 46)) + 14.0 + _seg_w()
		var w3 := VK.text_w(fb, _ins + _tail(), _fs(18, 21))
		return [w1, w2, w3]

	## 第三行修为后面跟的：阵轮转 + 功法 / 天道压制 / 房间（信息牌要窄：中上方还要放 Boss 条）
	func _tail() -> String:
		var t := ""
		if _rot != "":
			t += "　" + _rot
		if _extra != "":
			t += "　" + _extra
		return t

	func _seg_w() -> float:
		return 10.0 * 13.0 + 9.0 * 4.0 + 6.0

	func _relayout() -> void:
		var ws := _rows()
		var w := maxf(maxf(float(ws[0]), float(ws[1])), float(ws[2]))
		var h := 10.0 + 30.0 + 46.0 + float(_fs(24, 27)) + 12.0
		custom_minimum_size = Vector2(w + 30.0 + h * HK.K, h)
		size = custom_minimum_size

	## 斜边在 y 处的左缘（字从这儿往右排）
	func _lx(y: float) -> float:
		return size.y * HK.K * (1.0 - y / maxf(size.y, 1.0)) + 16.0

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		HK.glass(self, r, VK.PINK if _danger else VK.BLUE, HK.K, 1.0, 0.2, 6.0)
		var ft := VK.title()
		var fb := VK.body()
		# 第一行：在哪 · 妖兽几期（危险 = 粉）· 深度
		var y1 := 10.0 + 15.0
		var x := _lx(y1)
		x += VK.text(self, ft, _where, x, y1, _fs(25, 28), VK.WHITE) + 12.0
		if _tag != "":
			var th := float(_fs(16, 18)) + 10.0
			x += HK.chip(self, Vector2(x, y1 - th * 0.5), _tag, VK.PINK if _danger else VK.BLUE, _fs(16, 18), th) + 12.0
		if _depth != "":
			VK.text(self, fb, _depth, x, y1, _fs(18, 21), Color(1, 1, 1, 0.72))
		# 第二行：「禁地」黄绿签 + 粗斜体倒计时（最后三分钟变粉、最后 10 秒每秒跳一下）+ 10 格分段条
		var y2 := 10.0 + 30.0 + 23.0
		x = _lx(y2)
		var th2 := float(_fs(16, 18)) + 10.0
		var hot := _left < 180.0
		var last10 := _left <= 10.0 and _left > 0.0
		x += HK.chip(self, Vector2(x, y2 - th2 * 0.5), "禁地", VK.PINK if hot else VK.LIME, _fs(16, 18), th2) + 10.0
		var cfs := _fs(42, 46)
		var clock := HK.mmss(_left)
		var cw := VK.text_w(ft, clock, cfs)
		var ccol := VK.PINK if hot else VK.WHITE
		if last10:
			var ph := _left - floorf(_left)
			var s := 1.0 + 0.3 * pow(ph, 5.0)
			draw_set_transform(Vector2(x + cw * 0.5, y2), 0.0, Vector2(s, s))
			VK.text(self, ft, clock, 3.0, 4.0, cfs, VK.INK, 1, 6, VK.INK)
			VK.text(self, ft, clock, 0.0, 0.0, cfs, ccol.lerp(VK.WHITE, 0.4 * pow(ph, 3.0)), 1, 6, VK.INK)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			VK.text(self, ft, clock, x, y2, cfs, ccol, 0, 4, VK.INK)
		x += VK.text_w(ft, "00:00", cfs) + 14.0
		# 10 格（一格 = 总时长的十分之一，20 分钟就是一格两分钟）；最后三分钟落在的格子是粉的，正在走的那格是黄绿（前沿）
		var segs := 10
		var per := total / float(segs)
		var sh := 18.0
		for i in segs:
			var sr := Rect2(Vector2(x + float(i) * 17.0, y2 - sh * 0.5 + 2.0), Vector2(13.0, sh))
			var fill := clampf(_left / per - float(i), 0.0, 1.0)
			VK.fill(self, VK.para(sr, 0.3), Color(1, 1, 1, 0.14), false)
			if fill > 0.0:
				var c := VK.PINK if float(i) * per < 180.0 else (VK.LIME if fill < 1.0 else VK.WHITE)
				if last10:
					c = VK.PINK.lerp(VK.WHITE, 0.5 + 0.5 * sin(_t * 18.0))
				var fr := Rect2(Vector2(sr.position.x, sr.end.y - sh * fill), Vector2(sr.size.x, sh * fill))
				VK.fill_clip(self, VK.para(Rect2(fr.position - Vector2(sh, 0.0), Vector2(fr.size.x + sh * 2.0, fr.size.y)), 0.0), VK.para(sr, 0.3), c)
		# 第三行：本局修为（浅青）+ 阵轮转 / 功法 / 天道压制 / 房间（淡白）
		var y3 := 10.0 + 30.0 + 46.0 + float(_fs(24, 27)) * 0.5
		x = _lx(y3)
		var w3 := VK.text(self, fb, _ins, x, y3, _fs(18, 21), Color(VK.TEAL.lerp(VK.WHITE, 0.45), 1.0))
		var tail := _tail()
		if tail != "":
			VK.text(self, fb, tail, x + w3, y3, _fs(18, 21), Color(1, 1, 1, 0.72))


# ====================================================================
# 身死结算页的底（亮面，和 raid_result_fx 撤离成功那页一个调子：浅底 + 白卡 + 黑题签 + 黄绿 / 粉点缀）
# ====================================================================
## 全屏：浅灰蓝底淡进来盖住场景，几块大斜色块从两边擦进来（左上粉、右下墨、黄绿细条跟着），
## 背后一行极淡的英文大字。动完（0.7 秒）就不再重画
class ResultBack:
	extends Control
	var eng := "MISSION FAILED"
	var accent := VK.PINK
	var _t := 0.0
	var _last := 0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP      # 盖住场景，点不到后面
		process_mode = Node.PROCESS_MODE_ALWAYS
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func _process(_dt: float) -> void:
		var us := Time.get_ticks_usec()
		var dt := clampf(float(us - _last) * 1e-6, 0.0, 0.1) if _last > 0 else 0.0
		_last = us
		_t += dt
		queue_redraw()
		if _t > 0.75:
			set_process(false)

	## 一块从 from 方向擦进来的斜块：r 终点，u 0 → 1
	func _block(r: Rect2, u: float, from_left: bool, col: Color) -> void:
		if u <= 0.0:
			return
		var e := HK.out_cubic(u)
		var w := r.size.x * e
		var rr := Rect2(Vector2(r.position.x if from_left else r.end.x - w, r.position.y), Vector2(w, r.size.y))
		VK.fill(self, VK.para(rr, 0.42), col)

	func _draw() -> void:
		var vs := size
		var k := clampf(vs.y / 900.0, 0.6, 1.6)
		var a := clampf(_t / 0.22, 0.0, 1.0)
		draw_rect(Rect2(Vector2.ZERO, vs), Color(VK.BG, 0.95 * a))
		# 背后的英文大字（极淡，压在色块下面）
		var f := VK.title()
		var efs := int(170.0 * k)
		VK.text(self, f, eng, vs.x * 0.5, vs.y * 0.5, efs, Color(VK.INK, 0.045 * a), 1)
		# 左上：粉色大斜块 + 两道黄绿细条；右下：墨色斜块 + 一道蓝细条
		_block(Rect2(Vector2(-vs.x * 0.08, vs.y * 0.06), Vector2(vs.x * 0.46, 120.0 * k)), (_t - 0.04) / 0.36, true, Color(accent, 0.92))
		_block(Rect2(Vector2(-vs.x * 0.08, vs.y * 0.06 + 132.0 * k), Vector2(vs.x * 0.34, 12.0 * k)), (_t - 0.14) / 0.34, true, VK.LIME)
		_block(Rect2(Vector2(-vs.x * 0.08, vs.y * 0.06 + 152.0 * k), Vector2(vs.x * 0.22, 6.0 * k)), (_t - 0.2) / 0.34, true, VK.INK)
		_block(Rect2(Vector2(vs.x * 0.6, vs.y - 170.0 * k), Vector2(vs.x * 0.48, 110.0 * k)), (_t - 0.1) / 0.38, false, Color(VK.INK, 0.94))
		_block(Rect2(Vector2(vs.x * 0.72, vs.y - 188.0 * k), Vector2(vs.x * 0.36, 10.0 * k)), (_t - 0.2) / 0.34, false, VK.BLUE)
		_block(Rect2(Vector2(vs.x * 0.8, vs.y - 46.0 * k), Vector2(vs.x * 0.3, 12.0 * k)), (_t - 0.26) / 0.34, false, VK.LIME)
		# 右上一串小方块 + 左下一排斜杠（装饰的节奏点）
		if _t > 0.3:
			var da := clampf((_t - 0.3) / 0.2, 0.0, 1.0)
			for i in 3:
				draw_rect(Rect2(Vector2(vs.x - 60.0 * k - float(i) * 20.0 * k, 40.0 * k), Vector2(12.0, 12.0) * k), Color([VK.PINK, VK.LIME, VK.BLUE][i], da))
			for i in 5:
				var x := 40.0 * k + float(i) * 16.0 * k
				VK.fill(self, VK.para(Rect2(Vector2(x, vs.y - 70.0 * k), Vector2(8.0 * k, 34.0 * k)), 0.42), Color(VK.INK, 0.5 * da))
