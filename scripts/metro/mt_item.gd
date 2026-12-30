extends RefCounted
## UI-01 公用套件：一样东西长什么样。界面不管它是装备、材料、传承还是剑光，都先变成一份「条目」再画。
## 条目 = {tex 图, name 名字, col 品质色, n 几件, sub 第二行, mark 左上小牌（+7）, kind 种类, id, unid 没鉴定, lock 上锁, worn 穿着, ink 白色剪影图染成什么色}
## 只管长相，不碰账号。故意不写 class_name。

const K := preload("res://scripts/metro/mt_kit.gd")
const MArt := preload("res://scripts/metro/mt_art.gd")
const Items := preload("res://scripts/raid_items.gd")
const Gear := preload("res://scripts/gear/gear.gd")
const GearDefs := preload("res://scripts/gear/gear_defs.gd")
const Inh := preload("res://scripts/inherit/inherit_defs.gd")
const Ws := preload("res://scripts/weapon_skin/ws.gd")
const VhOwn := preload("res://scripts/vehicle/vh_own.gd")
const HK := K.HK
const VK := K.VK
const Cap := K.Cap

## 不是装备的东西用什么颜色当底
const KIND_COL := {"herb": Color("3fb950"), "mat": Color("8a6bff"), "tool": Color("2f9bd8")}


## 背包、身上、储物戒里的一样东西
static func of(it: Dictionary, n := 1) -> Dictionary:
	var k := str(it.get("kind", ""))
	if k == "gear":
		var q := Gear.q_of(it)
		var un := Gear.unid(it)
		var lv := Gear.lv(it)
		return {"kind": k, "id": str(it.get("uid", "")), "tex": MArt.icon(Gear.icon_name(it)), "name": str(it.get("name", "")), "col": VK.q_col(q), "n": 1,
				"sub": "%s · %s · %d 级" % [Gear.slot_name(Gear.slot_of(it)), Gear.q_name(q), Gear.ilv(it)], "mark": "+%d" % lv if lv > 0 else "",
				"unid": un, "lock": Gear.locked(it), "q": q, "ilv": Gear.ilv(it), "slot": Gear.slot_of(it)}
	if k == "inh_copy":
		return skill(str(it.get("id", "")), n)
	return {"kind": k, "id": str(it.get("name", "")), "tex": MArt.prop(str(it["use"])) if k == "tool" else MArt.icon(Items.icon_name(it)), "name": str(it.get("name", "")), "col": KIND_COL.get(k, VK.ACCENT), "n": n, "sub": "", "mark": "", "q": 0}


static func skill(id: String, n := 1) -> Dictionary:
	var t := Inh.tier_of(id)
	return {"kind": "skill", "id": id, "tex": MArt.skill(id), "name": Inh.name_of(id), "col": Inh.tier_col(t), "n": n, "sub": Inh.tier_name(t), "mark": "", "q": t}


static func skin(id: String) -> Dictionary:
	var r: Dictionary = Ws.SKINS[id]
	var q := int(r["q"])
	return {"kind": "skin", "id": id, "tex": skin_tex(id), "name": str(r["name"]), "col": VhOwn.Q_COL[q], "n": 1, "sub": str(VhOwn.Q_NAME[q]), "mark": "", "q": q}


static func skin_tex(id: String) -> Texture2D:
	var p := "res://assets/weapon_skin/%s.webp" % id
	return load(p) as Texture2D if ResourceLoader.exists(p) else null


## which = lingshi 信用点 / star_diamond 星钻
static func money(which: String, n: int) -> Dictionary:
	return {"kind": "money", "id": which, "tex": MArt.icon(which), "name": "信用点" if which == "lingshi" else "星钻", "col": K.GO if which == "lingshi" else VK.ACCENT, "n": n, "sub": "", "mark": "", "q": 0}


## 没有现成条目的：自己给图、名字和颜色
static func plain(nm: String, tex: Texture2D, col: Color, n := 1, mark := "") -> Dictionary:
	return {"kind": "plain", "id": nm, "tex": tex, "name": nm, "col": col, "n": n, "sub": "", "mark": mark, "q": 0}


## 边长 s 的一格圆角多大。空格子、盖在格子上的东西都用它，叠在一起才对得齐。
## 平常不小于 K.SOFT；很小的格子再收一点，不然成了圆片
static func rad(s: float) -> float:
	return minf(clampf(s * 0.12, K.SOFT, 18.0), s * 0.24)


## 一格：浅灰底、右下一角品质色、图标、左上强化等级、右下件数。sel 0 平常 / 1 选中（黄框套橙）/ 2 勾上了（蓝框带勾）
static func tile(pen: HK.Pen, r: Rect2, d: Dictionary, sel := 0, base := K.ROW_A) -> void:
	var s := minf(r.size.x, r.size.y)
	var rd := rad(s)
	var shape := K.Cap.rr(r, rd)
	if sel == 1:
		K.soft(pen, Rect2(r.position - Vector2(2, 2), r.size + Vector2(8, 8)), K.HOT, rd + 5.0)
		K.soft(pen, r.grow(5.0), K.GO, rd + 5.0)
	elif sel == 2:
		K.soft(pen, r.grow(5.0), VK.ACCENT, rd + 5.0)
	pen.poly(shape, base if sel == 0 else Color.WHITE)
	if d.is_empty():
		return
	var col: Color = d["col"]
	var c := r.get_center()
	# 品质：右下一块斜的，浅一层再压一条实的
	pen.poly(K.inside(PackedVector2Array([Vector2(r.end.x, r.end.y - s * 0.62), r.end, Vector2(r.end.x - s * 0.62, r.end.y)]), shape), Color(col, 0.2))
	pen.poly(K.inside(K.rect(Rect2(r.position.x, r.end.y - s * 0.06, r.size.x, s * 0.06)), shape), col)
	var tex: Texture2D = d.get("tex")
	pen.icon(tex, c - Vector2(0.0, s * 0.02), s * 0.7, Color(0.25, 0.28, 0.4, 0.55) if bool(d.get("unid", false)) else d.get("ink", Color.WHITE))
	var least := 18 if s >= 100.0 else 15      # 格子放得下就不小于 18，手机上才认得出
	var mark := str(d.get("mark", ""))
	if mark != "":
		var fs := maxi(roundi(s * 0.145), least)
		var w := K.width(mark, fs) + fs * 0.9
		var h := fs * 1.5
		K.soft4(pen, Rect2(r.position, Vector2(w + 3.0, h)), K.BLACK, rd, 0.0, minf(rd * 0.8, h * 0.45), 0.0)
		K.flat(pen, mark, r.position.x + w * 0.5 + 1.0, r.position.y + h * 0.5, fs, Color.WHITE, 1)
	if bool(d.get("unid", false)):
		pen.circle(c, s * 0.19, K.BLACK)
		K.flat(pen, "?", c.x, c.y, roundi(s * 0.28), K.GO, 1)
	if bool(d.get("lock", false)):
		K.lock(pen, Vector2(r.end.x - s * 0.13, r.position.y + s * 0.13), s * 0.085)
	if bool(d.get("worn", false)):
		var fw := maxi(roundi(s * 0.12), least)
		var ww := maxf(K.width("穿着", fw) + 12.0, s * 0.3)
		var q := Rect2(r.end.x - ww, r.position.y, ww, maxf(s * 0.19, fw * 1.4))
		K.soft4(pen, q, VK.ACCENT, 0.0, rd, 0.0, minf(rd * 0.8, q.size.y * 0.45))
		K.fit(pen, "穿着", q.get_center().x, q.get_center().y, fw, q.size.x - 4.0, Color.WHITE, 1)
	var n := int(d.get("n", 1))
	if n > 1 or str(d.get("kind", "")) == "money":
		var tx := VK.fmt_int(n)
		var fs2 := maxi(roundi(s * 0.15), least)
		fs2 = VK.fit_fs(Cap.font(), tx, fs2, s - 10.0 - fs2 * 1.1, 9)      # 八九位的钱连胶囊两头一起算，别撑出格子
		var w2 := maxf(K.width(tx, fs2) + fs2 * 0.9, fs2 * 1.7)
		K.tag(pen, Vector2(r.end.x - w2 * 0.5 - 6.0, r.end.y - s * 0.05 - fs2 * 0.5 - 9.0), tx, fs2)
	if sel == 2:
		K.check(pen, Vector2(r.end.x - 4.0, r.position.y + 4.0), s * 0.1)


## 花色大牌：商店货架和到手的大图用。黑头写名字，彩底上半调网点和一枚大印花，图标压在上面。h = 黑头多高
static func poster(pen: HK.Pen, ci: CanvasItem, r: Rect2, col: Color, prt: String, tex: Texture2D, size := 0.62, off := Vector2.ZERO) -> void:
	K.box(pen, r, col.lerp(Color.WHITE, 0.12), col.lerp(K.BLACK, 0.1))
	pen.flush(ci)
	var hd := maxf(r.size.x, r.size.y) * 0.95
	K.stamp(pen, "half", Rect2(r.end - Vector2(hd * 0.86, hd * 0.8), Vector2(hd, hd)), r, Color(1, 1, 1, 0.34))
	var w := minf(r.size.x, r.size.y) * 1.25
	K.stamp(pen, prt, Rect2(r.position + Vector2(-w * 0.26, r.size.y - w * 0.84), Vector2(w, w)), r, Color(1, 1, 1, 0.2))
	pen.icon(tex, r.get_center() + off, minf(r.size.x, r.size.y) * size)
