extends VBoxContainer
## GM「资源」页（2026-12-18 用户：「快速给游戏账号加货币，抽卡等游戏内资源」）。
##   · 灵石（Profile "lingshi"：坊市 / 鉴定 / 强化 / 储物戒都花它）；
##   · 启灵（抽卡）材料 兽骨 / 灵晶 / 古魂（inherit_store mats；一抽 = Defs.DRAW_COST）、各阶传承碎片、传承份数；
##   · 装备：按玩家等级往仓库发一整套已鉴定的传说装备。
## 改的是本机存档（xiuxian_profile.json；带 -- 参数开的是测试存档）。面板只在编辑器 / pf58_debug 包里有。
## 【注意】这些资源现在都在客户端存档里；服务端接管（服务端改造专项）后，这里要改成发服务端 GM 指令，不能再直接写本地档。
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
	P.note(self, "灵石")
	var r := P.row(self)
	for n: int in [1000, 10000, 100000, 1000000]:
		P.btn(r, "+%s" % NumFmt.fmt(n), func() -> void:
			Profile.add_lingshi(n)
			_done("灵石 +%s" % NumFmt.fmt(n)))
	P.btn(r, "清零", func() -> void:
		Profile.add_lingshi(-Profile.lingshi())
		_done("灵石清零"))
	P.note(self, "启灵（抽卡）材料：一抽 = %s" % _cost_text(1))
	var r2 := P.row(self)
	for n: int in [1, 10, 100]:
		P.btn(r2, "+%d 抽的材料" % n, func() -> void:
			var d := {}
			for k: String in Defs.DRAW_COST:
				d[k] = int(Defs.DRAW_COST[k]) * n
			Store.add_mats(d)
			_done("加了 %d 抽的材料（%s）" % [n, _cost_text(n)]))
	var r3 := P.row(self)
	for m: Array in Defs.MATS:
		var k := str(m[0])
		P.btn(r3, "%s +100" % str(m[1]), func() -> void:
			Store.add_mats({k: 100})
			_done("%s +100" % str(m[1])))
	P.btn(r3, "材料清零", func() -> void:
		var d := {}
		for m: Array in Defs.MATS:
			d[str(m[0])] = -Store.mat(str(m[0]))
		Store.add_mats(d)
		_done("三种材料清零"))
	P.note(self, "传承碎片（合成指定传承用）")
	var r4 := P.row(self)
	var nt := (Store.data()["shard_tiers"] as Array).size()
	for t in nt:
		P.btn(r4, "%s +1000" % Defs.tier_name(t), func() -> void:
			Store.add_shards(t, 1000)
			_done("%s碎片 +1000" % Defs.tier_name(t)))
	P.btn(r4, "每阶 +1000", func() -> void:
		for t2 in nt:
			Store.add_shards(t2, 1000, false)
		Profile.save()
		_done("每阶碎片 +1000"))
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


func _cost_text(n: int) -> String:
	var parts: Array[String] = []
	for k: String in Defs.DRAW_COST:
		parts.append("%s ×%d" % [Defs.mat_name(k), int(Defs.DRAW_COST[k]) * n])
	return "、".join(parts)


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
	var mats: Array[String] = []
	for m: Array in Defs.MATS:
		mats.append("%s %s" % [str(m[1]), NumFmt.fmt(Store.mat(str(m[0])))])
	var sh: Array[String] = []
	var arr: Array = Store.shard_arr()
	for t in arr.size():
		sh.append("%s%s" % [Defs.TIERS[t]["short"], NumFmt.fmt(int(arr[t]))])
	_info.text = "灵石 %s　仓库 %d/%d 格\n%s　（可抽 %d 次）\n碎片 %s" % [NumFmt.fmt(Profile.lingshi()), Profile.stash_slots(), Profile.STASH_CAP,
			"　".join(mats), _draws_left(), " ".join(sh)]


func _draws_left() -> int:
	var n := 1 << 30
	for k: String in Defs.DRAW_COST:
		n = mini(n, Store.mat(k) / maxi(int(Defs.DRAW_COST[k]), 1))
	return n
