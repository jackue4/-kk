extends VBoxContainer
## GM「资源」页（2026-12-18 用户：「快速给游戏账号加货币，抽卡等游戏内资源」）：信用点、星钻、传承份数、一整套装备。
## 只改本机存档（xiuxian_profile.json；带 -- 参数开的是测试存档）。房间里的账号由服务端管，这一页改不了，只显示余额。
## 面板只在编辑器 / pf58_debug 包里有。
## 故意不写 class_name。

const P := preload("res://_tasks/gm/gm_pages.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")
const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const Gear := preload("res://scripts/gear/gear.gd")
const GearDefs := preload("res://scripts/gear/gear_defs.gd")
const NumFmt := preload("res://scripts/num_fmt.gd")

var host: Node
var _info: Label
var _tip: Label


static func can(_h: Node, _level: Node) -> bool:
	return true


func setup(p: Node) -> void:
	host = p.get("_host")
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_info = P.note(self, "")
	if Profile.is_remote():
		_tip = P.note(self, "房间账号由服务端管，这里不能加资源")
		sync()
		return
	P.note(self, "信用点")
	var r := P.row(self)
	for n: int in [1000, 10000, 100000, 1000000]:
		P.btn(r, "+%s" % NumFmt.fmt(n), func() -> void:
			Profile.add_lingshi(n)
			_done("信用点 +%s" % NumFmt.fmt(n)))
	P.btn(r, "清零", func() -> void:
		Profile.add_lingshi(-Profile.lingshi())
		_done("信用点清零"))
	P.note(self, "星钻（启灵一次 %d）" % Defs.PULL_PRICE)
	var r2 := P.row(self)
	for n: int in [100, 1000, 10000]:
		P.btn(r2, "+%s" % NumFmt.fmt(n), add_diamonds.bind(n))
	P.btn(r2, "清零", func() -> void: add_diamonds(-Profile.diamonds()))
	P.note(self, "传承")
	var r5 := P.row(self)
	P.btn(r5, "所有传承各 +1 份", func() -> void:
		for id: String in Defs.ids():
			Store.grant(id, 1, 0, false, mini(Store.cnt(id) + 1, Defs.MAX_CNT) if Store.is_owned(id) else 1)
		_done("所有传承各 +1 份（%d 枚）" % Defs.ids().size()))
	P.btn(r5, "所有传承满级全觉醒", func() -> void:
		for id: String in Defs.ids():
			Store.grant(id, Defs.MAX_LV, 4, false)
		_done("所有传承 Lv%d 全觉醒" % Defs.MAX_LV))
	P.note(self, "装备（发到仓库，已鉴定）")
	var r6 := P.row(self)
	for q: int in [4, 3]:
		P.btn(r6, "一套%s（%d 件）" % [Gear.q_name(q), GearDefs.SLOTS.size()], give_set.bind(q))
	_tip = P.note(self, "")
	sync()


## 本机存档加星钻（负数 = 扣），不会低于 0
func add_diamonds(n: int) -> void:
	Profile.data()["diamonds"] = maxi(Profile.diamonds() + n, 0)
	Profile.save()
	_done("星钻 %s%s" % ["+" if n >= 0 else "", NumFmt.fmt(n)])


## 按玩家等级发一整套（每个部位一件，套装随机）；仓库放不下的件不发
func give_set(q: int) -> void:
	var plv := Profile.lv()
	var n := 0
	for sl: String in GearDefs.SLOTS:
		var it := Gear.make_identified(q, sl, "", plv)
		if not Profile.stash_fits(it):
			break
		Profile.stash().append(it)
		n += 1
	Profile.save()
	_done("仓库里放了 %d 件 Lv%d %s装备%s" % [n, plv, Gear.q_name(q), "（仓库满了）" if n < GearDefs.SLOTS.size() else ""])


func _done(msg: String) -> void:
	_tip.text = "✓ " + msg
	sync()


func sync() -> void:
	_info.text = "信用点 %s　星钻 %s（可启灵 %d 次）　仓库 %d/%d 格" % [NumFmt.fmt(Profile.lingshi()), NumFmt.fmt(Profile.diamonds()),
			Profile.diamonds() / Defs.PULL_PRICE, Profile.stash_slots(), Profile.stash_cap()]
