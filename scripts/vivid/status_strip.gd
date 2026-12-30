extends Control
## 关卡里的底部状态条（2026-12-17 负责人给的参考图重做：「圆润带描边，细小的效果，简约好看，不要用现在的倒角这套……
##   经验条（切换不同武器的时候，经验值也要对应切换）作为最长的值放在底部，上面显示血条 + 蓝条」）。
##   上一排：圆形等级章（深灰圆片 + 白色等级数，外面一圈细弧 = 这一级修为攒了多少）→ 气血条（白，掉到三成变红）→ 灵力条（蓝）；
##   最底下一根最长的细条 = 手里那把武器的经验（weapon_xp/wx.gd），换武器跟着切；条上写「拳  3 级   120 / 336」。
##   三根条都是 slim_bar.gd（胶囊、深色细描边、两头小尖角），数字压在条正中（白字墨描边、比条高）。
## player_plate.gd 在底部模式下建它、每帧 feed()；整块大小 = player_plate.BOT_SIZE（hud.gd 照那个摆到底部正中，觉醒条摆在 BOT_AWK）。
## 故意不写 class_name：const StatusStrip := preload("res://scripts/vivid/status_strip.gd")。

const VK := preload("res://scripts/vivid/vk.gd")
const FontCache := preload("res://scripts/pf104_font_cache.gd")
const HudPen := preload("res://scripts/vivid/hud_pen.gd")
const SlimBar := preload("res://scripts/vivid/slim_bar.gd")
const WX := preload("res://scripts/weapon_xp/wx.gd")
const HeroDefs := preload("res://scripts/hero_defs.gd")

const BADGE_C := Vector2(18.0, 37.0)
const BADGE_R := 17.0
const HP_R := Rect2(50.0, 32.0, 344.0, 10.0)
const MP_R := Rect2(414.0, 32.0, 180.0, 10.0)
const XP_R := Rect2(8.0, 70.0, 586.0, 7.0)
const HP_COL := Color(0.97, 0.98, 1.0)
const HP_LOW := Color("ff4a5c")
const MP_A := Color("3f8cff")
const MP_B := Color("74c6ff")
const XP_A := Color("7fb80e")      # 压深一点：字压在上面要认得出
const XP_B := Color("c4e335")
const BADGE_FACE := Color(0.17, 0.18, 0.23, 0.9)

var hp: Control
var mp: Control
var xp: Control
var lv := 1                    # 修为等级（等级章上的数）
var cult_k := 0.0              # 这一级修为进度（等级章外圈）
var _wid := ""
var _wlv := -1
var _wx := -1.0
var _pop := 0.0                # 等级章弹一下
var _ring_col := VK.LIME
var _sig := Vector3i(-1, -1, -1)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp = _bar(HP_R, HP_COL, HP_COL)
	hp.set("lag_col", Color(1.0, 0.42, 0.42, 0.9))
	mp = _bar(MP_R, MP_A, MP_B)
	mp.set("text_fs", 17)
	xp = _bar(XP_R, XP_A, XP_B)
	xp.set("text_fs", 15)
	xp.set("lag_col", Color(1, 1, 1, 0.7))
	hp.set("text_fs", 22)
	# 等级和各条数值不变也要重取被回收的字形。仅回厅清理时刷新，不破坏逐帧去重。
	add_to_group(FontCache.REDRAW_GROUP)
	for bar: Control in [hp, mp, xp]:
		bar.add_to_group(FontCache.REDRAW_GROUP)


func _bar(r: Rect2, a: Color, b: Color) -> Control:
	var s := SlimBar.new()
	s.position = r.position
	s.size = r.size
	s.set("col", a)
	s.set("col2", b)
	add_child(s)
	return s


## 每帧（player_plate 调）。hp_t / mp_t = 已经拼好的「当前 / 上限」字
var _xp_tag := []


func feed(hp_k: float, hp_t: String, mp_k: float, mp_t: String, mp_low: bool, c_lv: int, c_k: float, weapon: String) -> void:
	hp.call("set_value", hp_k)
	var low := hp_k < 0.3
	hp.set("lag_col", Color(1.0, 0.86, 0.8, 0.92) if low else Color(1.0, 0.42, 0.42, 0.9))      # 红条上的残影用浅色、白条上用红
	hp.set("col", HP_LOW if low else HP_COL)
	hp.set("col2", HP_LOW.lightened(0.25) if low else HP_COL)
	hp.set("pulse", 1.0 if low and hp_k > 0.0 else 0.0)
	_set_text(hp, hp_t)
	mp.call("set_value", mp_k, false)
	var mc := MP_A.lerp(VK.RED, 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.02)) if mp_low else MP_A
	if mc != mp.get("col"):
		mp.set("col", mc)
		mp.queue_redraw()
	_set_text(mp, mp_t)
	# 武器经验：换了武器直接对上（闪一下）；同一把涨了 → 条追上去，升级先涨满再从头
	var st := WX.state(weapon)
	var wl := int(st[0])
	var wx := float(st[1])
	var wk := WX.ratio(weapon)
	if weapon != _wid:
		_wid = weapon
		xp.call("snap", wk)
		xp.call("flash", 0.8)
		_pop = maxf(_pop, 0.6)
	elif wl > _wlv and _wlv > 0:
		xp.call("snap", 1.0)
		xp.call("flash", 1.0)
		xp.call("set_value", wk, false)
	elif absf(wx - _wx) > 0.001:
		xp.call("set_value", wk, false)
		if wx > _wx:
			xp.call("flash", 0.5)
	_wlv = wl
	_wx = wx
	var tag := [weapon, wl, int(wx)]
	if tag != _xp_tag:
		_xp_tag = tag
		var nm := str(HeroDefs.weapon(weapon).get("name", "拳"))
		if wl >= WX.MAX_LV:
			_set_text(xp, "%s  %d 级  满了" % [nm, wl])
		else:
			_set_text(xp, "%s  %d 级   %d / %d" % [nm, wl, int(wx), WX.need(wl)])
	# 等级章：等级变了弹一下
	if c_lv != lv and lv > 0 and c_lv > lv:
		_pop = 1.0
	lv = c_lv
	cult_k = clampf(c_k, 0.0, 1.0)
	var sig := Vector3i(lv, roundi(cult_k * 200.0), roundi(_pop * 40.0))
	if sig != _sig:
		_sig = sig
		queue_redraw()


func _set_text(b: Control, t: String) -> void:
	if str(b.get("text")) != t:
		b.set("text", t)
		b.queue_redraw()


## 修为飘字飞进身体那一下（player_plate.xp_pulse 转过来）：外圈亮一下
func pulse(col: Color) -> void:
	_ring_col = col
	_pop = maxf(_pop, 0.45)
	queue_redraw()


func _process(dt: float) -> void:
	if _pop > 0.0:
		_pop = maxf(_pop - dt * 2.4, 0.0)
		queue_redraw()


func _draw() -> void:
	var pen := HudPen.Pen.new()
	var c := BADGE_C
	var r := BADGE_R * (1.0 + 0.12 * sin(minf(_pop, 1.0) * PI))
	pen.circle(c, r + 2.2, SlimBar.EDGE)
	pen.circle(c, r, BADGE_FACE)
	# 外圈细弧：这一级修为（底槽淡、攒到的黄绿；刚涨过亮一下）
	pen.band(c, r + 2.6, r + 4.4, 0.0, TAU, Color(0, 0, 0, 0.45))
	if cult_k > 0.002:
		var rc := VK.LIME.lerp(_ring_col, minf(_pop * 1.5, 1.0))
		pen.band(c, r + 2.6, r + 4.4, -PI * 0.5, -PI * 0.5 + TAU * cult_k, rc)
	pen.band(c, r - 1.6, r - 0.4, 0.0, TAU, Color(1, 1, 1, 0.16))
	var fs := 20 if lv < 100 else 16
	pen.text(VK.title(), str(lv), c.x, c.y, fs, Color.WHITE, 1, 4, VK.INK)
	pen.flush(self)
