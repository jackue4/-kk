extends "res://scripts/metro/mt_pane.gd"
## UI-01 备战 · 搭配：一眼看完身上这一套，三大块各有主角。
##   左 蓝牌子：玩家的 3D 小像踩在一张白票上，票面写战力和四条主要属性，点一下翻面看全部属性和套装效果
##   中 深蓝展台：本命传承立在正中，背后一行它的名字慢慢滚过去；点卡去养成
##   右 一张浅灰纸：上面三张武器卡，拿着的那张宽；底下五个部位一格一件，外加一格套装。卡和格子同一种圆角、同一道缝
## 进场：左右两半从两边推进来，卡落下来晃两下，右边的格子一格格拍上去，最后人从票后面跳上来。
## 数都在 _read() 里读一次存着，画的时候不碰账号。故意不写 class_name。

const Data := preload("res://scripts/loadout/lo_data.gd")
const Doll := preload("res://scripts/ex/hero_doll.gd")
const HeroDefs := preload("res://scripts/hero_defs.gd")
const Unl := preload("res://scripts/unlocks.gd")
const Realm := preload("res://scripts/realm.gd")
const Inh := preload("res://scripts/inherit/inherit_defs.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")
const Gear := preload("res://scripts/gear/gear.gd")
const WxSk := preload("res://scripts/weapon_xp/wx_skill.gd")
const Ws := preload("res://scripts/weapon_skin/ws.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const Trade := preload("res://scripts/economy/trade.gd")
const NumFmt := preload("res://scripts/num_fmt.gd")

const ARMS: Array[String] = ["fist", "sword", "fajue"]
const ARM_NAME := {"fist": "拳", "sword": "剑", "fajue": "魔法"}
const EDGE := 16.0               # 纸上的东西离纸边多远
const GAP := 10.0                # 卡和卡、格子和格子之间的缝
const LEAN := 40.0               # 武器卡的斜边上下错开多少，全屏只有这一处斜的
const PAPER := Color("dfe2e9")   # 右边那张纸
const OFF := Color("d2d6e0")     # 没开放的卡
const OFF_INK := Color("6f768c")
const ASPECT := 400.0 / 848.0    # 吊卡宽比高
const HOLE := 0.055              # 挂孔中心在卡高的几成
const SIDE := 142.0              # 卡右边那排技能连缝占多宽
const PLATE := Rect2(0.03, 0.865, 0.94, 0.12)      # 卡面上那块白牌子
const DOLL_FOV := 22.6           # 小像自带的镜头四周留得太空，拉近一点

var s := {}                      # 这一版账号里要画的东西，见 _read
var _flip := false               # 票翻到背面了
var _bw := 380.0                 # 左边多宽，连刘海
var _sw := 540.0                 # 展台多宽
var _rx := 920.0                 # 右边从哪儿开始
var _uw := 648.0                 # 纸上能摆多宽：两头各去掉 EDGE
var _cut := 0.0                  # 最右边那一列有多宽在刘海底下，图和字往左让
var _wh := 316.0                 # 武器卡多高
var _rows := 2                   # 票正面写几行属性：屏高就多写两行
var _ty := 400.0                 # 票从多高开始
var _dh := 424.0                 # 小像多高
var _left: Control
var _mid: Control
var _right: Control
var _type: Type
var _card: Cell
var _discs: Array[Cell] = []
var _plate: Cell
var _arms: Array[Cell] = []
var _pics: Array[Cell] = []      # 武器图单独一块，跟着宽窄变大变小
var _tiles: Array[Cell] = []
var _front: Cell
var _back: Cell
var _name: Cell                  # 名牌：等级，点了去等级页
var _num: Cell                   # 战力那个数
var _plus: Cell                  # 票上头冒出来的 +123
var _num_tw: Tween
var _plus_tw: Tween
var _shown := 0.0                # 票上现在写的战力
var _doll: Doll
var _doll_t := 0.0
var _came := false               # 进场开始了
var _flipping := false
var _turning := false            # 手指在转小像
var _pressed: Cell


# ====================================================================
# 数据
# ====================================================================

func _read() -> void:
	var lv := Data.plv()
	var stash := Profile.stash()
	var on := {}
	for it: Dictionary in Profile.gear():
		on[Gear.slot_of(it)] = it
	var unid := 0
	for it: Dictionary in stash:
		if Gear.is_gear(it) and Gear.unid(it):
			unid += 1
	var id := Store.bound_id()
	var arms := {}
	for w in ARMS:
		var u := str(HeroDefs.weapon(w)["unl"])
		arms[w] = {"lv": WxSk.lv(w), "k": WxSk.WX.ratio(w), "need": 0 if u == "" or Unl.has(u) else Unl.lv_of(u)}
	var sets: Array = []
	for k: String in Data.D.SET_IDS:
		var n := on.values().filter(func(it: Dictionary) -> bool: return Gear.set_of(it) == k and not Gear.unid(it)).size()
		if n >= 2:
			sets.append({"n": n}.merged(Data.D.SETS[k]))
	s = {"lv": lv, "realm": str(Realm.LIST[Profile.realm()]["name"]), "power": Data.power(), "stats": Data.stats(), "sets": sets,
			"worn": on, "better": Data.better(stash), "unid": unid, "weapon": Profile.weapon(), "arms": arms, "skin": Ws.worn(), "kit": Trade.kit_ok(),
			"id": id, "own": Store.owned_ids().size(), "open": Unl.has("inherit")}
	if id != "":
		var t := Inh.tier_of(id)
		s.merge({"tier": t, "ilv": Store.lv(id), "k": Store.lv_frac(id), "cnt": Store.cnt(id), "aw": Store.aw(id), "wake": Store.can_awaken(id), "feed": Store.train_max(id),
				"shut": 0 if Unl.tier_open(t) else Unl.lv_of(str(Unl.TIER_ID[mini(t, 4)]))})
	s["say"] = _todo()


## 页脚那句：眼下最值得去弄的一件事
func _todo() -> String:
	if bool(s["kit"]):
		return "身上空空，先把补给领了"
	if str(s["id"]) != "" and bool(s["wake"]):
		return "碎片够了，%s能觉醒了" % Inh.name_of(str(s["id"]))
	for slot: String in Data.SLOTS:
		if (s["better"] as Dictionary).has(slot):
			return "背包里躺着更好的%s" % Gear.slot_name(slot)
	if int(s["unid"]) > 0:
		return "%d 件装备还没鉴定" % int(s["unid"])
	if str(s["id"]) != "" and int(s["feed"]) > 0:
		return "多出来 %d 份，能喂给%s" % [int(s["feed"]), Inh.name_of(str(s["id"]))]
	if str(s["id"]) == "" and bool(s["open"]):
		return "先挑一枚传承带上" if int(s["own"]) > 0 else "还差一枚传承，先去抽"
	var w := str(s["weapon"])
	var next := WxSk.next_stage(int(s["arms"][w]["lv"]))
	if WxSk.has_skills(w) and not next.is_empty():
		return "%s再练 %d 级，升%s" % [ARM_NAME[w], int(next["lv"]) - int(s["arms"][w]["lv"]), str(next["name"])]
	return "都备齐了，出门吧"


func note() -> String:
	return str(s["say"])


func dots() -> Array:
	return ["gear"] if int(s["unid"]) > 0 or not (s["better"] as Dictionary).is_empty() else []


func actions() -> Array:
	var out: Array = []
	if not bool(s["open"]):
		out.append(["", "%d 级开放传承" % Unl.lv_of("inherit"), "off", 260.0])
	elif str(s["id"]) != "":
		out.append(["grow", "养成", "main", 220.0, 1 if bool(s["wake"]) or int(s["feed"]) > 0 else 0])
	elif int(s["own"]) > 0:
		out.append(["grow", "挑一枚", "main", 220.0])
	else:
		out.append(["draw", "去抽", "main", 220.0])
	if bool(s["kit"]):
		out.append(["kit", "领补给", "go", 200.0])
	return out


func keep() -> Dictionary:
	return {"flip": _flip}


# ====================================================================
# 摆
# ====================================================================

func build(arg: Dictionary) -> void:
	_read()
	_flip = bool(arg.get("flip", false))
	var more := size.x - 1600.0 - inset * 2.0
	_bw = 380.0 + inset
	_sw = 540.0 + more * 0.4
	_rx = _bw + _sw
	_uw = size.x - _rx - EDGE * 2.0
	_cut = maxf(inset - EDGE, 0.0)
	_wh = roundf(size.y * 0.47) - EDGE
	_rows = clampi(2 + int((size.y - 704.0) / 100.0), 2, 4)
	_ty = size.y - 154.0 - 70.0 * float(_rows)
	_dh = minf(_ty + 26.0, 494.0)
	# 三块各装一个框：进场时整块推进来。左边压着中间，最后加。一帧只画一块，所以三张底先摆，藏着的最后摆
	_mid = _group()
	_right = _group()
	_left = _group()
	add(_paint_board, Rect2(0.0, 0.0, _bw, size.y), _left)
	# 左右两块压着展台的那边是圆角，展台多铺一截垫在圆角底下
	add(func(pen: HK.Pen, sz: Vector2, _c: Cell) -> void: K.box(pen, Rect2(Vector2.ZERO, sz), K.STAGE), Rect2(_bw - K.SHEET, 0.0, _sw + K.SHEET * 2.0, size.y), _mid)
	add(func(pen: HK.Pen, sz: Vector2, _c: Cell) -> void: K.soft4(pen, Rect2(Vector2.ZERO, sz), PAPER, K.SHEET, 0.0, 0.0, K.SHEET), Rect2(_rx, 0.0, size.x - _rx, size.y), _right)
	_build_right()
	_build_mid()
	_build_left()


func _group() -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	return c


## 挂在别的格子上、自己不用点的一块：跟着它一起排队、一起画
func _sub(paint: Callable, r: Rect2, to: Cell) -> Cell:
	var c := Cell.new()
	c.paint = paint
	c.position = r.position
	c.home = r.position
	c.size = r.size
	c.pivot_offset = r.size * 0.5
	to.add_child(c)
	return c


func _build_mid() -> void:
	# 大字只滚一行实心的。原来还有一行描边的：线只有一像素粗，压在技能名后头像划痕，手机上断成点
	_type = Type.new()
	_type.size = Vector2(_sw, size.y * 0.3)
	_type.position = Vector2(_bw, size.y * 0.3)
	_mid.add_child(_type)
	_name_type()
	var h := minf(size.y * 0.78, (_sw - 210.0) / ASPECT)
	var w := roundf(h * ASPECT)
	var x := _bw + roundf((_sw - w - SIDE) * 0.5)
	# 卡和底下的等级条当成一块，摆在展台正中
	_card = add(_paint_card, Rect2(x, roundf((size.y - h - 74.0) * 0.5), w, h), _mid)
	_card.pivot_offset = Vector2(w * 0.5, h * HOLE)
	_seat()
	var step := (h - 30.0) / 4.0
	for i in 4:
		var c := add(_paint_disc, Rect2(x + w + 14.0, _card.position.y + 30.0 + step * float(i), SIDE - 14.0, 114.0), _mid)
		c.i = i
		c.pivot_offset = Vector2(c.size.x * 0.5, 40.0)
		_discs.append(c)
	_plate = add(_paint_plate, Rect2(x, _card.position.y + h + 20.0, w + SIDE - 14.0, 54.0), _mid)
	_plate.pivot_offset = _plate.size * 0.5
	_load_card()


func _build_right() -> void:
	var strip := Control.new()     # 裁着三张武器卡的框
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.clip_contents = true
	strip.position = Vector2(_rx + EDGE, EDGE)
	strip.size = Vector2(_uw, _wh)
	_right.add_child(strip)
	for i in 3:
		_arms.append(add(_paint_arm, Rect2(), strip))
		_arms[i].i = i
		_pics.append(_sub(_paint_pic, Rect2(), _arms[i]))
		_pics[i].i = i
	# 最右边那张一直铺到框外头，框的右边两个角拿纸色盖成圆的
	add(func(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
		K.bite(pen, Vector2(sz.x, 0.0), 1, K.SOFT, PAPER)
		K.bite(pen, sz, 2, K.SOFT, PAPER), Rect2(Vector2.ZERO, strip.size), strip)
	_lay_arms()
	var top := EDGE + _wh + GAP
	var t := Vector2((_uw - GAP * 2.0) / 3.0, (size.y - top - EDGE - GAP) * 0.5)
	for i in 6:
		var o := Vector2(_rx + EDGE, top) + (t + Vector2(GAP, GAP)) * Vector2(i % 3, floorf(i / 3.0))
		var c := add(_paint_slot if i < 5 else _paint_sets, Rect2(o, t), _right)
		c.i = i
		c.e = t.x - (_cut if i % 3 == 2 else 0.0)      # 图和字能用多宽
		c.pivot_offset = t * 0.5
		_tiles.append(c)


func _build_left() -> void:
	_front = add(_paint_front, Rect2(inset + 24.0, _ty, _bw - inset - 48.0, size.y - _ty - 24.0), _left)
	_num = _sub(_paint_num, Rect2(24.0, 34.0, 280.0, 72.0), _front)
	_num.pivot_offset = Vector2(60.0, 36.0)
	_name = add(_paint_name, Rect2(inset + 14.0, _ty - 38.0, 100.0, 60.0), _left)
	_fit_name()
	_front.pivot_offset = _front.size * 0.5
	_back = add(_paint_back, Rect2(), _left)
	_fit_back()
	_face()
	_plus = add(_paint_plus, Rect2(_bw - 156.0, _ty - 78.0, 150.0, 48.0), _left)
	_plus.visible = false
	_shown = float(s["power"])
	# 建小像要三四十毫秒。盖着转场的、改窗口大小的这时候没人看，排队建好；从别的屏回来的等进场停稳了再建，见 enter
	page.call("late", func() -> void:
		if not _came:
			_make_doll())


## 名牌：几级、什么段位，字多长牌子多长
func _fit_name() -> void:
	_name.size.x = 26.0 + K.width(str(int(s["lv"])), 36) + 4.0 + K.width("级", 20) + 10.0 + K.width(str(s["realm"]), 20) + 50.0
	_name.pivot_offset = _name.size * 0.5
	_name.queue_redraw()


## 背面有几行就多高，贴着底往上长
func _fit_back() -> void:
	var h := minf(110.0 + 36.0 * float((s["stats"] as Array).size()) + _sets_h(_front.size.x - 46.0), size.y - 40.0)
	_back.position = Vector2(_front.position.x, size.y - h - 24.0)
	_back.size = Vector2(_front.size.x, h)
	_back.pivot_offset = _back.size * 0.5


func _face() -> void:
	_front.visible = not _flip
	_name.visible = not _flip
	_back.visible = _flip


func _make_doll() -> void:
	if _doll != null:
		return
	_doll = Doll.new()
	_doll.size = Vector2(_bw - inset, _dh)
	_doll.position = Vector2(inset, _ty + 26.0 - _dh)
	_doll.modulate.a = 0.0
	_left.add_child(_doll)
	_left.move_child(_doll, 1)
	_doll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 它自己每帧都渲染，这里停掉，由 tick 一秒推它二三十下
	_doll.set_process(false)
	var cam := _doll.get("_cam") as Camera3D
	cam.fov = DOLL_FOV
	cam.v_offset = 0.09          # 头上的羽毛也要装得下
	_light()
	# 架子这一帧，人下一帧
	page.call("late", func() -> void:
		_dress()
		_step_doll(0.0)
		if _came:
			_doll_in(0.0)
		else:
			_doll.modulate.a = 1.0)


## 换成现在这位。石台、光环那些每换一次都要重新收掉
func _dress() -> void:
	_doll.set_hero(Profile.hero())
	_bare()


## 人从票后面跳上来
func _doll_in(wait: float) -> void:
	M.from(_doll, Vector2(0.0, 170.0), 0.26, wait, true)
	M.show(_doll, 0.05, wait)


## 石台、光环、脚下的影子都不要：人直接踩在票上。手里的剑是垂着的，大半截压在票后面，只露个黑柄，也收掉
func _bare() -> void:
	((_doll.get("_rig") as Object).get("holder") as Node3D).visible = false
	for c in (_doll.get("_slot") as Node).get_children():
		if c is MeshInstance3D:
			(c as MeshInstance3D).visible = false


## 它原来站在暗底上，灯打得亮；这里压一档，白衣服白头发才留得住层次
func _light() -> void:
	for c in (_doll.get("_vp") as Node).get_children():
		if c is DirectionalLight3D:
			(c as DirectionalLight3D).light_energy *= 0.62


func _step_doll(dt: float) -> void:
	_doll.call("_process", dt)
	(_doll.get("_vp") as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE


func tick(dt: float) -> bool:
	if _doll != null and _doll.hero_id != "":
		_doll_t += dt
		if _doll_t > (0.05 if Vfx.lite else 0.032):
			_step_doll(_doll_t)
			_doll_t = 0.0
	return super(dt)


# ---------------------------------------------------------------- 吊卡
## 旁边有四个技能时靠左让一让；空卡位旁边什么都没有，摆正中
func _seat() -> void:
	_card.position.x = _bw + roundf((_sw - _card.size.x - (SIDE if str(s["id"]) != "" else 0.0)) * 0.5)
	_card.home = _card.position


func cards_ready() -> void:
	_load_card()


func _load_card() -> void:
	var id := str(s["id"])
	if id != "" and bool(page.call("cards")) and MArt.card_held(id) == null:
		page.call("late", func() -> void:
			MArt.card(id)
			_card.queue_redraw())


func _name_type() -> void:
	var id := str(s["id"])
	_type.visible = id != ""           # 没带传承就空着，不拿字去填
	if id != "":
		_type.setup(Inh.name_of(id) + "／", roundi(size.y * 0.23), K.STAGE.lerp(MArt.tint(id), 0.24), 34.0)


# ---------------------------------------------------------------- 武器卡
func _sel() -> int:
	return maxi(ARMS.find(str(s["weapon"])), 0)


## 第 i 张在半高处从哪儿开始、多宽（框里的坐标）
func _arm_x(i: int) -> Vector2:
	var thin := roundf((_uw - GAP * 2.0) * 0.205)
	var wide := _uw - GAP * 2.0 - thin * 2.0
	var x := 0.0
	for j in i:
		x += (wide if j == _sel() else thin) + GAP
	return Vector2(x, wide if i == _sel() else thin)


## 第 i 张在高 y 的地方的正中（自己的坐标）。第一张左边是直的，最后一张右边是直的
func _arm_mid(i: int, y: float) -> float:
	var off := LEAN * (0.5 - y / _wh)
	var w := _arm_x(i).y - (_cut * 0.4 if i == 2 else 0.0)
	return LEAN * 0.5 * signf(i) + (w + (off if i > 0 else 0.0) + (off if i < 2 else 0.0)) * 0.5


## 每张都一直铺到框外头，被下一张盖住；换武器时只挪位置。图也按新的大小先画好，再从老样子缩放过来
func _lay_arms() -> void:
	for i in 3:
		var q := _arm_x(i)
		var c := _arms[i]
		var on := i == _sel()
		c.position = Vector2(q.x - (LEAN * 0.5 if i > 0 else 0.0), 0.0)
		c.home = c.position
		c.size = Vector2(_uw * 2.0 - c.position.x, _wh)
		c.e = {"w": q.y, "on": on}
		c.queue_redraw()
		var p := _pics[i]
		# 魔法两个字宽，图小一点、往右下让一让
		var side := minf(_wh * (0.86 if i == 2 else 0.92), q.y * 0.86) if on else minf(_wh * 0.5, q.y * 1.02)
		var y := _wh * ((0.55 if i == 2 else 0.47) if on else 0.38)
		var mid := Vector2(lerpf(_arm_mid(i, y), q.y, (0.48 if i == 2 else 0.3) if on else 0.0), y)
		p.size = Vector2(side, side)
		p.position = mid - p.size * 0.5
		p.home = p.position
		p.pivot_offset = p.size * 0.5
		p.queue_redraw()


func _slide_arms() -> void:
	var was: Array = []
	for i in 3:
		was.append([_arms[i].position + _arms[i].slip, _pics[i].position + _pics[i].slip + _pics[i].pivot_offset, _pics[i].size.x * _pics[i].zoom.x])
	_lay_arms()
	for i in 3:
		M.from(_arms[i], was[i][0] - _arms[i].position, 0.3)
		var p := _pics[i]
		M.from(p, was[i][1] - p.position - p.pivot_offset, 0.3)
		var k: float = was[i][2] / p.size.x
		M.pop(p, Vector2(k, k), 0.36)


# ====================================================================
# 动
# ====================================================================

func enter(_dir: int, wait := 0.0) -> void:
	_came = true
	M.from(_left, Vector2(-_rx, 0.0), 0.22, wait)
	M.from(_mid, Vector2(-_rx, 0.0), 0.24, wait + 0.02)
	M.from(_right, Vector2(size.x - _rx, 0.0), 0.24, wait + 0.02)
	_drop(wait + 0.2)
	for i in 4:
		M.pop(_discs[i], Vector2.ZERO, 0.18, wait + 0.3 + 0.03 * float(i))
	M.pop(_plate, Vector2(0.0, 1.0), 0.18, wait + 0.34)
	for i in 3:
		M.from(_arms[i], Vector2(260.0 + 160.0 * float(i), 0.0), 0.26, wait + 0.08 + 0.04 * float(i))
		M.pop(_pics[i], Vector2(0.6, 0.6), 0.24, wait + 0.2 + 0.04 * float(i))
	for i in 6:
		var t := wait + 0.2 + 0.03 * float(i)
		M.pop(_tiles[i], Vector2(1.2, 1.2), 0.16, t, false)
		M.show(_tiles[i], 0.05, t)
	var paper := _back if _flip else _front
	M.from(paper, Vector2(0.0, paper.size.y + 40.0), 0.26, wait + 0.14, true)
	M.pop(_name, Vector2(0.0, 1.0), 0.16, wait + 0.34)
	if _doll != null:
		_doll_in(wait + 0.28)
	else:
		M.after(self, wait + 0.54, func() -> void: page.call("late", _make_doll))


## 落下来，挂住，绕着挂钩晃两下
func _drop(wait: float) -> void:
	_card.slip = Vector2(0.0, -_card.size.y - 60.0)
	_card.turn = -0.05
	var a := M.tw(_card)
	a.tween_property(_card, "slip", Vector2(0.0, 7.0), 0.13).set_delay(wait).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	a.tween_property(_card, "slip", Vector2.ZERO, 0.1).set_ease(Tween.EASE_OUT)
	_sway(wait + 0.13, 0.075)


func _sway(wait: float, k: float) -> void:
	var b := M.tw(_card)
	b.tween_property(_card, "turn", k, 0.09).set_delay(wait).set_trans(Tween.TRANS_SINE)
	b.tween_property(_card, "turn", -k * 0.55, 0.11).set_trans(Tween.TRANS_SINE)
	b.tween_property(_card, "turn", 0.0, 0.09).set_trans(Tween.TRANS_SINE)


## 去养成页：卡在那边接着飞，这里的先收走
func leave(to: String) -> bool:
	if to == "grow":
		_card.visible = false
	return false


func sync(_r: Dictionary) -> void:
	var was := s
	_read()
	if was["weapon"] != s["weapon"]:
		Sfx.play("ui_equip", -8.0)
		_slide_arms()
		# 换人也要重建，等武器卡挪完
		M.after(self, 0.36, func() -> void: page.call("late", func() -> void:
			if _doll != null and _doll.hero_id != "":
				_dress()))
	elif was["arms"] != s["arms"] or was["skin"] != s["skin"]:
		_lay_arms()
	for i in 6:
		var a: Variant = was["sets"] if i == 5 else (was["worn"] as Dictionary).get(Data.SLOTS[i], {})
		var b: Variant = s["sets"] if i == 5 else (s["worn"] as Dictionary).get(Data.SLOTS[i], {})
		_tiles[i].queue_redraw()
		if a != b:
			M.pop(_tiles[i], Vector2(1.14, 1.14), 0.28)
	_fit_back()
	_fit_name()
	if was["id"] != s["id"]:
		_seat()
		_name_type()
		_load_card()
		_drop(0.0)
	for c: Cell in [_card, _plate, _front, _back] + _discs:
		c.queue_redraw()
	if was["power"] != s["power"]:
		_roll(float(s["power"]) - float(was["power"]))


## 战力滚到新的数，弹一下，涨跌多少冒在旁边
func _roll(d: float) -> void:
	if _num_tw != null:
		_num_tw.kill()
	_num_tw = M.tw(_num)
	_num_tw.tween_method(func(v: float) -> void:
		_shown = v
		_num.queue_redraw(), _shown, float(s["power"]), 0.45).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	M.pop(_num, Vector2(1.2, 1.2), 0.36)
	_plus.e = d
	_plus.queue_redraw()
	if _plus_tw != null:
		_plus_tw.kill()
	_plus.visible = true
	_plus.modulate.a = 1.0
	M.from(_plus, Vector2(0.0, 26.0), 0.28, 0.0, true)
	_plus_tw = M.tw(_plus)
	_plus_tw.tween_property(_plus, "modulate:a", 0.0, 0.3).set_delay(1.7)
	_plus_tw.tween_callback(_plus.hide)
	Sfx.play("ui_count", -10.0)


## 票翻面：两面都画好了，到了最窄的那一刻换过来
func _turn_over() -> void:
	if _flipping:
		return
	_flipping = true
	_flip = not _flip
	var from := _front if _flip else _back
	var to := _back if _flip else _front
	Sfx.play("ui_tab", -10.0)
	var t := M.tw(from)
	t.tween_property(from, "zoom", Vector2(0.0, 1.04), 0.11).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	t.tween_callback(func() -> void:
		from.zoom = Vector2.ONE
		page.call("paint_now", to)
		_face()
		if not _flip:
			M.pop(_name, Vector2(0.0, 1.0), 0.2, 0.06)
		M.pop(to, Vector2(0.0, 1.04), 0.22).tween_callback(func() -> void: _flipping = false))


# ====================================================================
# 点
# ====================================================================

func tap(id: String, _p: Vector2) -> bool:
	var p := id.split(":")
	match p[0]:
		"grow":
			_grow("stats")
		"skill":
			_grow("skills", int(p[1]))
		"draw":
			page.call("leave_to", "inherit")
		"rank":
			page.call("go", "rank", {}, 1)
		"kit":
			_kit()
		"flip":
			_turn_over()
		"arm":
			_arm(p[1])
		"slot":
			var it: Dictionary = (s["worn"] as Dictionary).get(p[1], {})
			page.call("go", "gear", {"uid": Data.uid_of(it)} if not it.is_empty() else {"slot": p[1]})
		"sets":
			page.call("go", "gear", {})
		_:
			return false
	return true


func _grow(tab: String, sel := 0) -> void:
	var id := str(s["id"])
	if not bool(s["open"]):
		page.call("deny", "%d 级开放传承" % Unl.lv_of("inherit"))
		return
	if id == "":
		if int(s["own"]) == 0:
			page.call("leave_to", "inherit")
			return
		id = str(Store.owned_ids()[0])
	page.call("go", "grow", {"id": id, "tab": tab, "sel": sel, "from": Rect2(_card.position, _card.size)})


func _arm(id: String) -> void:
	var need := int(s["arms"][id]["need"])
	if need > 0:
		page.call("deny", "%s %d 级开放" % [ARM_NAME[id], need])
	elif id == str(s["weapon"]):
		page.call("go", "arms", {"id": id})
	else:
		# 服务端点头要一会儿，先抖一下，让人知道点着了
		M.pop(_pics[ARMS.find(id)], Vector2(1.18, 1.18), 0.24)
		page.call("run", "weapon", [id])


func _kit() -> void:
	var items: Array = []
	for slot: String in ["badge", "glove"]:
		items.append(Item.plain(Gear.slot_name(slot), MArt.icon(Gear.icon_name({"kind": "gear", "slot": slot, "set": ""})), VK.q_col(0)))
	page.call("deal", {"title": "救急补给", "word": "补给／", "yes": "领了", "kind": "go", "items": items,
			"lock": func(_n: int) -> String: return "" if Trade.kit_ok() else Trade.say("KIT_UNAVAILABLE"),
			"send": func(_n: int) -> Array: return ["take_kit", []],
			"ok": func(_r: Dictionary) -> Dictionary: return {"title": "穿上了！"}})


## 按下去缩一点；武器卡是一张叠一张的，缩了会露馅，只缩上面那幅图
func hover(id: String) -> void:
	var c := _cell_of(id) if int(page.call("hot", id)) == 2 else null
	if c == _pressed:
		return
	for q: Cell in [_pressed, c]:
		if q == null:
			continue
		if q in _arms:
			M.press(_pics[_arms.find(q)], q == c)
		elif q == _card:
			if q == c:
				_sway(0.0, 0.03)
		else:
			M.press(q, q == c)
	_pressed = c


func _cell_of(id: String) -> Cell:
	var p := id.split(":")
	match p[0]:
		"grow":
			return _card
		"skill":
			return _discs[int(p[1])]
		"rank":
			return _name
		"flip":
			return _back if _flip else _front
		"arm":
			return _arms[ARMS.find(p[1])]
		"slot":
			return _tiles[Data.SLOTS.find(p[1])]
		"sets":
			return _tiles[5]
	return null


# 横着拨人，让他转着看
func pull(p: Vector2, d: Vector2) -> bool:
	if _doll == null or not Rect2(_doll.position, _doll.size).has_point(p):
		return super(p, d)
	_turning = true
	_doll.set("_drag", true)
	_doll.yaw = wrapf(_doll.yaw + d.x / _doll.size.x * 5.0, -PI, PI)
	return true


func let_go(v: Vector2) -> void:
	if _turning:
		_turning = false
		_doll.set("_drag", false)
		_doll.set("_idle", 0.0)
	super(v)


# ====================================================================
# 画：左
# ====================================================================

func _paint_board(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var rim := Cap.rr4(Rect2(Vector2.ZERO, sz), 0.0, K.SHEET, K.SHEET, 0.0)
	pen.poly(rim, VK.ACCENT)
	pen.flush(c)
	var hd := sz.y * 0.8
	K.cut(c, rim, Rect2(sz.x - hd, sz.y - hd, hd, hd), MArt.sheet(), MArt.print_at("half"), Color(1, 1, 1, 0.12))
	# 人背后一个大圆，印歪了一版橙的
	var w := sz.x - inset
	var rad := minf(w * 0.44, _dh * 0.43)
	var o := Vector2(inset + w * 0.5 + 6.0, _ty - _dh * 0.45)
	pen.circle(o + Vector2(-11.0, 11.0), rad, K.HOT)
	pen.circle(o, rad, K.STAGE)


## 别在票角上的名牌
func _paint_name(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var r := Rect2(Vector2.ZERO, sz)
	pen.poly(Cap.rr(r, 999.0), K.WIRE)
	pen.poly(Cap.rr(r.grow(-2.0), 999.0), K.BLACK)
	var y := sz.y * 0.5
	var x := 30.0 + K.flat(pen, str(int(s["lv"])), 26.0, y, 36)
	x += K.flat(pen, "级", x, y + 4.0, 20) + 10.0
	K.flat(pen, str(s["realm"]), x, y + 3.0, 20, K.ACC_L)
	pen.draw_polyline(PackedVector2Array([Vector2(sz.x - 30.0, y - 8.0), Vector2(sz.x - 22.0, y), Vector2(sz.x - 30.0, y + 8.0)]), K.TXT_SUB, 4.0)
	c.hits.append(["rank", r.grow(4.0)])


## 票：右上角一颗小圆钮，点哪儿都翻面
func _paper(pen: HK.Pen, sz: Vector2) -> void:
	var shape := Cap.rr(Rect2(Vector2.ZERO, sz), K.SOFT + 4.0)
	pen.poly(Transform2D(0.0, Vector2(6.0, 7.0)) * shape, Color(K.BLACK, 0.18))
	pen.poly(shape, K.HEAD)
	var o := Vector2(sz.x - 32.0, 32.0)
	pen.circle(o, 20.0, K.ROW_A)
	pen.band(o, 6.6, 10.0, -0.2, 4.4, VK.ACCENT)
	pen.poly(PackedVector2Array([o + Vector2(2.6, -1.0), o + Vector2(14.0, -1.0), o + Vector2(8.3, -8.6)]), VK.ACCENT)


func _paint_front(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	_paper(pen, sz)
	for i in mini(_rows * 2, (s["stats"] as Array).size()):
		var e: Dictionary = s["stats"][i]
		var x := 24.0 + (sz.x * 0.5 - 8.0) * float(i % 2)
		var y := 132.0 + 70.0 * floorf(i / 2.0)
		K.flat(pen, str(e["name"]), x, y, 20, K.INK_SUB)
		K.flat(pen, str(e["val"]).replace(".0%", "%"), x, y + 31.0, 28, K.INK)
	c.hits.append(["flip", Rect2(Vector2.ZERO, sz)])


func _paint_num(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	var t := NumFmt.fmt(_shown)
	var w := pen.text(VK.big(Cap.font(), t), t, 0.0, sz.y * 0.5, 62, K.INK)
	K.flat(pen, "战力", w + 10.0, sz.y * 0.5 + 15.0, 20, K.INK_SUB)


func _paint_plus(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	if c.e == null:
		return
	var d := float(c.e)
	var t := ("+" if d > 0.0 else "−") + NumFmt.fmt(absf(d))
	var w := K.width(t, 24) + 34.0
	var r := Rect2(sz.x - w, 2.0, w, sz.y - 6.0)
	pen.poly(Transform2D(0.0, Vector2(4.0, 4.0)) * Cap.rr(r, 999.0), K.BLACK)
	pen.poly(Cap.rr(r, 999.0), K.HEAD)
	K.flat(pen, t, r.get_center().x, r.get_center().y, 24, VK.ACCENT if d > 0.0 else K.INK_SUB, 1)


func _paint_back(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	_paper(pen, sz)
	K.flat(pen, "全部属性", 24.0, 36.0, 28, K.INK)
	var list: Array = s["stats"]
	var low := _sets_h(sz.x - 46.0)
	var h := (sz.y - 90.0 - low) / float(list.size())
	for i in list.size():
		var e: Dictionary = list[i]
		var y := 66.0 + h * (float(i) + 0.5)
		K.flat(pen, str(e["name"]), 24.0, y, 20, K.INK_SUB)
		var w := K.flat(pen, str(e["val"]).replace(".0%", "%"), sz.x - 22.0, y, 21, K.INK, 2)
		K.flat(pen, str(e["add"]), sz.x - 32.0 - w, y, 18, VK.ACCENT, 2)
	_sets(pen, Rect2(24.0, sz.y - low - 14.0, sz.x - 46.0, low))
	c.hits.append(["flip", Rect2(Vector2.ZERO, sz)])


## 一套写哪几行：[字, 生效没有]
func _set_rows(e: Dictionary, w: float) -> Array:
	var out: Array = []
	for k: Array in [[2, "two"], [4, "four"]]:
		var on := int(e["n"]) >= int(k[0])
		for line in K.wrap(("" if on else "%d 件 " % int(k[0])) + str(e[k[1]]), 19, w, 3):
			out.append([line, on])
	return out


func _sets_h(w: float) -> float:
	var h := 0.0
	for e: Dictionary in s["sets"]:
		h += 46.0 + 26.0 * float(_set_rows(e, w).size())
	return maxf(h, 70.0)


## 背面底下的套装：名字、凑了几件、两件和四件各是什么效果
func _sets(pen: HK.Pen, r: Rect2) -> void:
	var y := r.position.y + 14.0
	for e: Dictionary in s["sets"]:
		_pips(pen, e, r.position.x + K.flat(pen, str(e["name"]), r.position.x, y, 25, K.INK) + 22.0, y, Color(K.INK_SUB, 0.35))
		y += 32.0
		for row: Array in _set_rows(e, r.size.x):
			K.flat(pen, str(row[0]), r.position.x, y, 19, K.INK if row[1] else K.INK_SUB)
			y += 26.0
		y += 14.0
	if (s["sets"] as Array).is_empty():
		K.flat(pen, "套装", r.position.x, r.end.y - 48.0, 25, K.INK)
		K.flat(pen, "同一套穿两件就有加成", r.position.x, r.end.y - 16.0, 20, K.INK_SUB)


## 一套四件，凑了几件点亮几颗
func _pips(pen: HK.Pen, e: Dictionary, x: float, y: float, off: Color) -> void:
	for i in 4:
		pen.circle(Vector2(x + 20.0 * float(i), y), 7.0, e["col"] if i < int(e["n"]) else off)


# ====================================================================
# 画：中
# ====================================================================


func _paint_card(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var r := Rect2(Vector2.ZERO, sz)
	var id := str(s["id"])
	var rad := sz.x * 0.17
	if id == "":
		_paint_empty(pen, r, rad)
		c.hits.append(["grow", r])
		return
	var t := MArt.card_held(id)
	if t != null:
		pen.draw_texture_rect(t, r, false)
	else:
		pen.poly(Cap.rr(r, rad), MArt.tint(id))
		pen.icon(MArt.skill(id), Vector2(0.5, 0.62) * sz, sz.x * 0.66)
	pen.flush(c)
	var p := Rect2(PLATE.position * sz, PLATE.size * sz)
	if t == null:
		pen.poly(Cap.rr(p, 14.0), K.HEAD)
	var tier := int(s["tier"])
	var gap := p.size.y * 0.17
	var b := Rect2(p.position + Vector2(gap, gap), Vector2.ONE * (p.size.y - gap * 2.0))
	pen.poly(Cap.rr(b, gap), [K.BLACK, K.BLACK, VK.ACCENT, K.HOT, K.GO, K.GO][clampi(tier, 0, 5)])
	K.flat(pen, Inh.tier_name(tier).left(1), b.get_center().x, b.get_center().y, 23, Color.WHITE if tier < 3 else K.INK, 1)
	K.fit(pen, Inh.name_of(id), (b.end.x + p.end.x) * 0.5 - 1.0, p.get_center().y, 29, p.end.x - b.end.x - 18.0, K.INK, 1)
	if int(s["shut"]) > 0:
		var w := K.width("%d 级能用" % int(s["shut"]), 22) + 62.0
		# 跨在牌子上沿，和养成页「多几份」同一个位置，图案整张露着
		var q := Rect2(sz.x * 0.5 - w * 0.5, p.position.y - 32.0, w, 44.0)
		pen.poly(Cap.rr(q, 999.0), K.BLACK)
		K.icon(pen, "lock", q.position + Vector2(25.0, 22.0), 22.0, K.GO, K.BLACK)
		K.flat(pen, "%d 级能用" % int(s["shut"]), q.position.x + 43.0, q.get_center().y, 22)
	c.hits.append(["grow", r])


func _paint_empty(pen: HK.Pen, r: Rect2, rad: float) -> void:
	var rim := Cap.rr(r.grow(-3.0), rad)
	pen.poly(rim, Color(1, 1, 1, 0.05))
	K.stamp(pen, "blister", Rect2(r.get_center() - Vector2(r.size.x, r.size.x) * 0.45 - Vector2(0.0, r.size.y * 0.1), Vector2(r.size.x, r.size.x) * 0.9), r, Color(1, 1, 1, 0.16))
	# 一圈虚线
	var run := 0.0
	for i in rim.size():
		var a := rim[i]
		var b := rim[(i + 1) % rim.size()]
		var n := maxi(ceili(a.distance_to(b) / 6.0), 1)
		for j in n:
			var q := a.lerp(b, float(j) / float(n))
			var e := a.lerp(b, float(j + 1) / float(n))
			if fposmod(run, 30.0) < 18.0:
				pen.draw_line(q, e, K.ACC_L, 4.0)
			run += q.distance_to(e)
	var y := r.position.y + r.size.y * 0.7
	K.flat(pen, "传承还空着", r.get_center().x, y, 30, Color.WHITE, 1)
	var line := "挑一枚带上" if int(s["own"]) > 0 else ("抽传承、探索、\n打首领都能弄到" if bool(s["open"]) else "%d 级开放" % Unl.lv_of("inherit"))
	var rows := line.split("\n")
	for i in rows.size():
		K.flat(pen, rows[i], r.get_center().x, y + 40.0 + 30.0 * float(i), 22, Color("a9b4d6"), 1)


## 技能：觉醒了的填卡的颜色，能用的白，没解锁的灰带级数。字和名字跟养成的技能页一样，都写没觉醒时的
func _paint_disc(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var id := str(s["id"])
	if id == "":
		return
	var o := Vector2(sz.x * 0.5, 38.0)
	var open := Store.skill_unlocked(id, c.i)
	var wake := Store.skill_awakened(id, c.i)
	var col := MArt.tint(id)
	var face := col if wake else (K.HEAD if open else Color("2b3564"))
	pen.circle(o + Vector2(3.0, 4.0), 36.0, K.BLACK)
	pen.circle(o, 36.0, face)
	if wake:
		pen.band(o, 31.0, 33.5, 0.0, TAU, Color(1, 1, 1, 0.65))
	if open:
		var ink := K.INK if not wake or col.get_luminance() > 0.45 else Color.WHITE
		K.flat(pen, Inh.skill_glyph(id, c.i), o.x, o.y, 34, ink, 1)
	else:
		K.fit(pen, "%d 级" % Inh.unlock_of(id, c.i), o.x, o.y, 23, 64.0, Color("a9b4d6"), 1)
	K.fit(pen, str(Inh.skill_row(id, c.i)["name"]), o.x, 93.0, 21, sz.x, Color.WHITE if open else Color("a9b4d6"), 1)
	c.hits.append(["skill:%d" % c.i, Rect2(Vector2.ZERO, sz)])


func _paint_plate(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	if str(s["id"]) == "":
		return
	var y := sz.y * 0.5
	pen.poly(Cap.rr(Rect2(Vector2.ZERO, sz), 999.0), K.BLACK)
	var a := 26.0 + K.flat(pen, "%d 级" % int(s["ilv"]), 26.0, y, 26) + 18.0
	var tx := "%d 份" % int(s["cnt"])
	var b := sz.x - 24.0 - K.width(tx, 22)
	K.flat(pen, tx, b, y, 22, K.TXT_SUB)
	var bar := Rect2(a, y - 6.0, b - 18.0 - a, 12.0)
	pen.poly(Cap.rr(bar, 999.0), Color("2c3459"))
	pen.poly(Cap.rr(Rect2(bar.position, Vector2(maxf(bar.size.x * float(s["k"]), 12.0), 12.0)), 999.0), VK.ACCENT)


# ====================================================================
# 画：右
# ====================================================================

func _paint_arm(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var id := ARMS[c.i]
	var a: Dictionary = s["arms"][id]
	var on := bool(c.e["on"])
	var w := float(c.e["w"])
	var l := LEAN if c.i > 0 else 0.0
	var shut := int(a["need"]) > 0
	var shape := Cap.rr4(Rect2(Vector2.ZERO, sz), K.SOFT, 0.0, 0.0, K.SOFT)
	if c.i > 0:
		_seam(pen, l, sz)
		shape = K.ease_corners(PackedVector2Array([Vector2(l, 0.0), Vector2(sz.x, 0.0), Vector2(sz.x, sz.y), Vector2(0.0, sz.y)]), K.SOFT + 4.0)
	pen.poly(shape, VK.ACCENT if on else (OFF if shut else K.HEAD))
	c.hits.append(["arm:" + id, Rect2(l * 0.5, 0.0, w, sz.y)])
	if not on:
		var x := _arm_mid(c.i, sz.y - 82.0)
		var x2 := _arm_mid(c.i, sz.y - 42.0)
		if shut:
			K.icon(pen, "lock", Vector2(x, sz.y - 84.0), 32.0, OFF_INK, OFF)
			K.fit(pen, "%d 级开放" % int(a["need"]), x2, sz.y - 42.0, 21, _arm_x(c.i).y - 16.0, OFF_INK, 1)
			return
		var plain := not WxSk.has_skills(id)      # 魔法的武器等级什么都不加，不写，名字往下落一点
		K.flat(pen, str(ARM_NAME[id]), _arm_mid(c.i, sz.y - 62.0) if plain else x, sz.y - (62.0 if plain else 82.0), 34, K.INK, 1)
		if not plain:
			K.flat(pen, "%d 级" % int(a["lv"]), x2, sz.y - 42.0, 22, K.INK_SUB, 1)
		return
	pen.flush(c)
	K.cut(c, shape, Rect2((l + LEAN) * 0.5 + w - sz.y * 0.98, sz.y * 0.02, sz.y, sz.y), MArt.sheet(), MArt.print_at("half"), Color(1, 1, 1, 0.16))
	# 字顺着左边那道斜边往下排
	var edge := func(y: float) -> float: return l * (1.0 - y / sz.y) + 26.0
	var nm := str(ARM_NAME[id])
	pen.text(VK.big(Cap.font(), nm), nm, edge.call(70.0), 70.0, 92 if nm.length() == 1 else 68, Color.WHITE)
	if not WxSk.has_skills(id):
		return
	K.flat(pen, WxSk.stage_name(int(a["lv"])), edge.call(sz.y - 97.0), sz.y - 97.0, 21, Color("d5e0ff"))
	K.flat(pen, "%d 级" % int(a["lv"]), edge.call(sz.y - 63.0), sz.y - 63.0, 34)
	var bar := Rect2(edge.call(sz.y - 28.0), sz.y - 34.0, 100.0, 12.0)
	pen.poly(Cap.rr(bar, 999.0), Color(K.BLACK, 0.45))
	pen.poly(Cap.rr(Rect2(bar.position, Vector2(maxf(bar.size.x * float(a["k"]), 12.0), 12.0)), 999.0), Color.WHITE)


## 和前一张之间的缝：先铺一层纸色，再把前一张右边那两个角也盖成圆的
func _seam(pen: HK.Pen, l: float, sz: Vector2) -> void:
	var a := Vector2(l - GAP, 0.0)
	var b := Vector2(-GAP, sz.y)
	pen.poly(PackedVector2Array([a, Vector2(sz.x, 0.0), sz, b]), PAPER)
	var q := K.SOFT + 4.0
	for e: Array in [[a, a - Vector2(q, 0.0), a + (b - a).normalized() * q], [b, b + (a - b).normalized() * q, b - Vector2(q, 0.0)]]:
		var o: Vector2 = e[0]
		var p := PackedVector2Array([o])
		for j in 8:
			var k := float(j) / 7.0
			p.append((e[1] as Vector2).lerp(o, k).lerp(o.lerp(e[2], k), k))
		pen.poly(p, PAPER)


func _paint_pic(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var id := ARMS[c.i]
	var r := Rect2(Vector2.ZERO, sz)
	if id == "sword" and int(s["arms"][id]["need"]) == 0:
		# 剑后面甩一道现在这套剑光的颜色
		var sk: Dictionary = Ws.SKINS[s["skin"]]
		_slash(pen, sz, sk["low"], 1.0)
		_slash(pen, sz, sk["col"], 0.78)
		_slash(pen, sz, sk["hi"], 0.3)
		pen.flush(c)
	pen.draw_texture_rect(MArt.weapon(id), r, false, Color(0.32, 0.35, 0.46, 0.45) if int(s["arms"][id]["need"]) > 0 else Color.WHITE)
	if id == "sword" and id == str(s["weapon"]):
		pen.flush(c)
		var nm := str(Ws.SKINS[s["skin"]]["name"])
		# 贴着这张右边的斜边，摆在右下角
		var q := Rect2(0.0, _wh - 56.0 - c.position.y, K.width(nm, 21) + 48.0, 40.0)
		q.position.x = _arm_x(1).y + LEAN * 36.0 / _wh - 16.0 - q.size.x - c.position.x
		pen.poly(Cap.rr(q, 999.0), K.BLACK)
		pen.circle(q.position + Vector2(21.0, 20.0), 8.0, Ws.SKINS[s["skin"]]["col"])
		K.flat(pen, nm, q.position.x + 35.0, q.get_center().y, 21)


## 一弯刀光，k 是多厚
func _slash(pen: HK.Pen, sz: Vector2, col: Color, k: float) -> void:
	var o := Vector2(0.42, 0.42) * sz
	var up := PackedVector2Array()
	var low := PackedVector2Array()
	for i in 25:
		var t := float(i) / 24.0
		var d := Vector2.from_angle(lerpf(-0.75, 1.75, t))
		var th := sin(PI * t) * 0.13 * sz.x * k
		up.append(o + d * (0.46 * sz.x + th * 0.35))
		low.append(o + d * (0.46 * sz.x - th * 0.65))
	low.reverse()
	up.append_array(low.slice(1, 24))
	pen.poly(up, col)


func _paint_slot(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var slot := str(Data.SLOTS[c.i])
	var it: Dictionary = (s["worn"] as Dictionary).get(slot, {})
	var r := Rect2(Vector2.ZERO, sz)
	var w := sz.x
	var rim := Cap.rr(r, K.SOFT)
	var x := 18.0
	pen.poly(rim, K.HEAD)
	if it.is_empty():
		var d := minf(sz.y * 0.7, w * 0.6)
		K.stamp(pen, str(MArt.OF_SLOT[slot]), Rect2(minf(float(c.e), w - 8.0) - d, sz.y * 0.4 - d * 0.5, d, d), r, Color(K.PRINT_L, 0.13))
		x += K.flat(pen, "空着", x, sz.y - 26.0, 21, K.INK_SUB)
	else:
		var e := Item.of(it)
		var col: Color = e["col"]
		var d := minf(sz.y * 0.86, w * 0.74)
		pen.poly(K.inside(PackedVector2Array([Vector2(w, sz.y * 0.1), sz, Vector2(w * 0.24, sz.y)]), rim), Color(col, 0.22))
		pen.icon(e["tex"], Vector2(minf(w * 0.62, float(c.e) - d * 0.48), sz.y * 0.44), d)
		pen.flush(c)
		pen.poly(K.inside(K.rect(Rect2(0.0, sz.y - 7.0, w, 7.0)), rim), col)
		x += K.flat(pen, "%d 级" % int(e["ilv"]), x, sz.y - 27.0, 21, K.INK_SUB)
		if str(e["mark"]) != "":
			# 牌子贴着左上角，圆角和格子的一样；画法同 Item.tile
			var mw := K.width(str(e["mark"]), 25) + 24.0
			K.soft4(pen, Rect2(0.0, 0.0, mw, 38.0), K.BLACK, K.SOFT, 0.0, K.SOFT * 0.8, 0.0)
			K.flat(pen, str(e["mark"]), mw * 0.5, 19.0, 25, Color.WHITE, 1)
	K.flat(pen, Gear.slot_name(slot), 18.0, sz.y - 57.0, 27, K.INK)
	if (s["better"] as Dictionary).has(slot):
		# 仓库里有更好的：黑圆黄三角，装备页格子左下也是这一个
		var q := 14.0
		var o := Vector2(x + 9.0 + q, sz.y - 27.0)
		pen.circle(o, q, K.BLACK)
		q *= 0.6
		pen.poly(PackedVector2Array([o + Vector2(-q, q * 0.75), o + Vector2(q, q * 0.75), o + Vector2(0.0, -q * 0.85)]), K.GO)
	c.hits.append(["slot:" + slot, r])


func _paint_sets(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var r := Rect2(Vector2.ZERO, sz)
	K.soft(pen, r, K.PANEL)
	c.hits.append(["sets", r])
	var w := float(c.e) - 30.0
	var sub := Color("c3cae4")
	var sets: Array = s["sets"]
	if sets.is_empty():
		K.flat(pen, "套装", 18.0, sz.y - 56.0, 27)
		K.fit(pen, "同套两件有加成", 18.0, sz.y - 25.0, 21, w, sub)
		return
	# 一套：名字在上，效果和还差几件在下，跟旁边的格子对齐；两套就一上一下。四件的效果翻到票背面看
	for i in sets.size():
		var e: Dictionary = sets[i]
		var y := 34.0 if i == 0 else sz.y - 56.0
		_pips(pen, e, 40.0 + K.flat(pen, str(e["name"]), 18.0, y, 27), y, Color("4a5480"))
		if sets.size() > 1:
			K.fit(pen, str(e["two"]), 18.0, y + 31.0, 21, w, sub)
			continue
		K.fit(pen, str(e["two"]), 18.0, sz.y - 56.0, 23, w)
		var n := int(e["n"])
		K.fit(pen, "再穿 %d 件更强" % (4 - n) if n < 4 else "四件效果也开了", 18.0, sz.y - 25.0, 21, w, sub)
