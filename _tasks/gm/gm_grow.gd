extends VBoxContainer
## GM「成长」页（2026-12-18 用户：「玩家等级-武器等级，技能等级快速调节」）。
##   · 玩家等级 Lv1 ~ 90（9 段位 × 10 级，Prog）：直接设，段位跟着换；局内（level.raid 在跑）同步 lv / xp；
##   · 武器等级 拳 / 剑 / 法诀 各 Lv1 ~ 30（weapon_xp/wx.gd，Profile 的 "wxp"）：四个技能按武器等级 1 / 5 / 10 / 15 解锁（wx_skill.gd）；
##   · 技能等级 = 本命传承的熟练 Lv1 ~ 30 + 觉醒 0 ~ 4（inherit_store）；
##   · 两个「全开」开关只改这次运行（Unl.force / WxSk.force），不写存档。
## 改的是本机存档（xiuxian_profile.json；带 -- 参数开的是测试存档）。面板只在编辑器 / pf58_debug 包里有。故意不写 class_name。

const P := preload("res://_tasks/gm/gm_pages.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const Prog := preload("res://scripts/progression.gd")
const WX := preload("res://scripts/weapon_xp/wx.gd")
const WxSk := preload("res://scripts/weapon_xp/wx_skill.gd")
const Unl := preload("res://scripts/unlocks.gd")
const HeroDefs := preload("res://scripts/hero_defs.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")
const Defs := preload("res://scripts/inherit/inherit_defs.gd")

var host: Node
var level: Node
var _lv_l: Label
var _lv_s: HSlider
var _wx := {}               # 武器 id → [Label, HSlider]
var _inh_l: Label
var _inh_s: HSlider
var _aw: Array[Button] = []
var _unl: CheckButton
var _wfull: CheckButton


static func can(_h: Node, _level: Node) -> bool:
	return true


func setup(p: Node) -> void:
	host = p.get("_host")
	level = p.get("_level")
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# ---- 玩家等级 ----
	_lv_l = P.note(self, "")
	_lv_s = _slider(1, Prog.MAX_LV, func(v: float) -> void: set_lv(int(v)))
	var r := P.row(self)
	for d: int in [-10, -1, 1, 10]:
		P.btn(r, "%+d" % d, func() -> void: set_lv(_cur_lv() + d))
	P.btn(r, "1 级", func() -> void: set_lv(1))
	P.btn(r, "满级 %d" % Prog.MAX_LV, func() -> void: set_lv(Prog.MAX_LV))
	var r_rk := P.row(self)
	for i in Prog.REALMS:
		P.btn(r_rk, str(Realm.LIST[i]["name"]), func() -> void: set_lv(i * Prog.LV_PER_REALM + 1))
	_unl = P.check(self, "功能全开（不看玩家等级；只这次运行）", Unl._forced() >= 9999, func(on: bool) -> void:
		Unl.force(9999 if on else -1)
		sync())
	# ---- 武器等级 ----
	P.note(self, "武器等级（拳 / 剑 四招在 Lv1 / 5 / 10 / 15 解锁，Lv20 / 25 / 30 有冷却 / 觉醒加成）")
	for id: String in HeroDefs.weapon_ids():
		var l := P.note(self, "")
		var s := _slider(1, WX.MAX_LV, func(v: float) -> void: set_wlv(id, int(v)))
		var rw := P.row(self)
		for lv_v: int in [1, 5, 10, 15, 20, 25, WX.MAX_LV]:
			P.btn(rw, "Lv%d" % lv_v, func() -> void: set_wlv(id, lv_v))
		_wx[id] = [l, s]
	_wfull = P.check(self, "所有武器当满级（只这次运行，不写存档）", WxSk._forced() >= WX.MAX_LV, func(on: bool) -> void:
		WxSk.force(WX.MAX_LV if on else -1)
		sync())
	# ---- 技能等级（本命传承）----
	_inh_l = P.note(self, "")
	_inh_s = _slider(1, Defs.MAX_LV, func(v: float) -> void: set_inherit(int(v), -1))
	var ra := P.row(self)
	for a in 5:
		_aw.append(P.btn(ra, "觉醒 %d/4" % a, func() -> void: set_inherit(-1, a)))
	P.btn(self, "本命传承 满级 + 全觉醒", func() -> void: set_inherit(Defs.MAX_LV, 4))
	sync()


func _slider(lo: int, hi: int, fn: Callable) -> HSlider:
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 1
	s.focus_mode = Control.FOCUS_NONE
	s.custom_minimum_size.y = 30.0
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# 拖的时候只改字，松手才写存档（不然一路连存几十次）
	s.drag_ended.connect(func(changed: bool) -> void:
		if changed:
			fn.call(s.value))
	add_child(s)
	return s


func _cur_lv() -> int:
	return int(Profile.cult(Profile.realm())[0])


func _raid() -> Node:
	if level == null or not is_instance_valid(level):
		return null
	var rd: Variant = level.get("raid")
	return rd as Node if rd != null and is_instance_valid(rd) else null


## 玩家等级直接设成 l（往下也行）：存档段位 / 等级 / 经验清零，局内的 lv / xp 和主角境界跟上
func set_lv(l: int) -> void:
	l = clampi(l, 1, Prog.MAX_LV)
	var r := Prog.realm_of(l)
	Profile.data()["realm"] = r
	Profile.set_cult(l, 0.0)      # 自带存盘
	var rd := _raid()
	if rd != null and bool(rd.get("running")):
		rd.call("_sync_cult")
	var pl: Node = host.get("player")
	if pl != null and int(pl.get("realm_idx")) != r:
		pl.call("set_realm", r, false)
	Vfx.breakthrough((pl as Node3D).global_position, Color(0.6, 1.0, 0.8), 0.3)
	sync()


func set_wlv(id: String, l: int) -> void:
	l = clampi(l, 1, WX.MAX_LV)
	var d := Profile.data()
	var all: Variant = d.get(WX.KEY, {})
	if not (all is Dictionary):
		all = {}
	(all as Dictionary)[id] = [l, 0.0]
	d[WX.KEY] = all
	Profile.save()
	sync()


## 本命传承（没有就用默认的那枚，先发一份）：熟练等级 lv_v（-1 = 不动）、觉醒 aw_v（-1 = 不动），可以往下调
func set_inherit(lv_v: int, aw_v: int) -> void:
	var id := Store.bound_id()
	if id == "":
		id = Defs.STARTER_ID
		Store.grant(id, 1, 0, true)
	var own: Dictionary = Store.data()["owned"]
	if not (own.get(id) is Dictionary):
		Store.grant(id, 1, 0, true)
	var e: Dictionary = own[id]
	if lv_v > 0:
		e["lv"] = clampi(lv_v, 1, Defs.MAX_LV)
		e["xp"] = 0.0
	if aw_v >= 0:
		e["aw"] = clampi(aw_v, 0, 4)
	Profile.save()
	sync()


func sync() -> void:
	var l := _cur_lv()
	var forced := Unl._forced() >= 9999
	_lv_l.text = "玩家等级 Lv.%d / %d　段位：%s%s" % [l, Prog.MAX_LV, str(Realm.LIST[Prog.realm_of(l)]["name"]), "　（功能全开中）" if forced else ""]
	_lv_s.set_value_no_signal(l)
	_unl.set_pressed_no_signal(forced)
	var wf := WxSk._forced()
	for id: String in _wx:
		var pair: Array = _wx[id]
		var wl := WX.lv(id)
		var txt := "%s Lv.%d / %d　%s" % [HeroDefs.weapon_name(id), wl, WX.MAX_LV, WxSk.stage_name(wl)]
		if wf > 0:
			txt += "（现在按 Lv%d 算）" % wf
		(pair[0] as Label).text = txt
		(pair[1] as HSlider).set_value_no_signal(wl)
	_wfull.set_pressed_no_signal(wf >= WX.MAX_LV)
	var id := Store.bound_id()
	if id == "":
		_inh_l.text = "技能等级：还没有本命传承（点下面的按钮会先发一枚%s）" % Defs.name_of(Defs.STARTER_ID)
		_inh_s.set_value_no_signal(1)
		for b: Button in _aw:
			P.mark(b, false)
	else:
		_inh_l.text = "技能等级：本命传承「%s」熟练 Lv.%d / %d　觉醒 %d/4" % [Defs.name_of(id), Store.lv(id), Defs.MAX_LV, Store.aw(id)]
		_inh_s.set_value_no_signal(Store.lv(id))
		for i in _aw.size():
			P.mark(_aw[i], i == Store.aw(id))
