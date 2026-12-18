extends RefCounted
## 备战页改版（星空总览 + 装备详情，2026-12-10）的数据口：界面只认这里的接口，不直接碰存档 / 装备逻辑。
## 2026-12-10 晚接上真数据（用户：「装备系统应该做完了，你接入真实的数据」）：
##   · 装备 = 存档里的那份字典（raid_profile.gd 的 stash() / gear()，字段见 scripts/gear/gear.gd 头注释），界面只读；
##   · 穿 / 脱 / 鉴定走 Profile.equip / unequip / identify（局内锁、等级不够、未鉴定、仓库满了都由它们拦，原因原样返回给界面弹提示）；
##   · 主词条 / 副词条 / 套装的字走 Gear.main_line / sub_lines / set_lines；属性汇总走 Gear.stats / fx（固定值按人物等级折）；
##   · 人物光身攻 / 血 / 防走 combat_stats 的 atk / hp / def(等级)；战力和老备战页同一个算法（CS.power(境界, 等级, Gear.fx(身上, 等级))）。
## 2026-12-14 传承（用户：「备战这里，装备漏掉了传承，把传承也补进去」）：当第六个「部位」inherit 接进来——
##   · 一枚传承 = 一个小字典 {kind: "inh", uid: "inh:<id>", id, slot: "inherit", name}（现拼的，存档里没有这个字典；界面照装备一样拿 uid 找）；
##   · 身上那件 = 本命传承（inherit_store.gd 的 bound）；格子里列手里有灵丹的 + 本命那枚（同老备战页 inh_grid_ids）；
##   · 右下按钮：本命 =「养成」（开传承界面的养成页）、别的 =「吃下」（InheritStore.bind：花一份灵丹、替换本命要先确认）、没开放的 =「传承未启」；
##   · 传承不进战力（combat_stats.power 不算它），属性面板多一行「传承伤害」（本命熟练度给的伤害加成，0 不列）。
## 2026-12-14 分解 / 批量分解：装备 → 分五阶的传承碎片（为什么给它、给多少见下面「分解」一节的注释）。
## 不写存档以外的状态：界面每次问都现读，别处（局内结算、老备战页）改了存档这里也是新的。
## 故意不写 class_name：const BayData := preload("res://scripts/gear_bay/bay_data.gd")，BayData.new()。

const D := preload("res://scripts/gear/gear_defs.gd")
const Gear := preload("res://scripts/gear/gear.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const CS := preload("res://scripts/combat_stats.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const NumFmt := preload("res://scripts/num_fmt.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")
const Defs := preload("res://scripts/inherit/inherit_defs.gd")

## 传承这一「部位」的键（轨道上第六颗、详情页第六个页签、仓库的筛选）
const INH := "inherit"
const INH_PREFIX := "inh:"

const ICON_DIR := "res://assets/ui/gear/"
## 总览右上角列哪些属性、按什么顺序（治疗 / 伤害加成几行只在不为 0 时列）
const STAT_ROWS: Array[String] = ["hp", "atk", "def", "crit_rate", "crit_dmg", "energy", "morph", "heal", "dmg_fist", "dmg_sword", "dmg_spell", "dmg_morph", "inh_dmg"]
const ROW_NAMES := {"hp": "生命", "atk": "攻击", "def": "防御", "crit_rate": "暴击率", "crit_dmg": "暴击伤害", "energy": "能量回复",
		"morph": "变身充能", "heal": "治疗加成", "dmg_fist": "拳伤害", "dmg_sword": "剑伤害", "dmg_spell": "法术伤害", "dmg_morph": "变身伤害",
		"inh_dmg": "传承伤害"}
const ROW_ICON := {"hp": "heart", "atk": "sword", "def": "shield", "crit_rate": "star", "crit_dmg": "flame", "energy": "wave",
		"morph": "power", "heal": "plus", "dmg_fist": "fist", "dmg_sword": "sword", "dmg_spell": "fajue", "dmg_morph": "inherit", "inh_dmg": "inherit"}
const OPTIONAL_ROWS: Array[String] = ["heal", "dmg_fist", "dmg_sword", "dmg_spell", "dmg_morph", "inh_dmg"]
## 详情卡底下的一句话（按部位；未鉴定 / 等级不够时换成说明）
const BLURB := {"badge": "别在胸前的识别章，扛得住一记重拳。", "glove": "指节加了配重，出拳更沉。",
		"watch": "表盘里跑着一圈看不见的读数。", "core": "掌心大的能量芯，摸上去是温的。", "goggle": "镜片上一直滚着瞄准线。"}

var source := "profile"
var _icons := {}                 # 路径 → Texture2D（没有图 = null）


# ====================================================================
# 读
# ====================================================================

## 五个装备部位 + 传承
func slots() -> Array[String]:
	var out: Array[String] = D.SLOTS.duplicate()
	out.append(INH)
	return out


static func slot_name(slot: String) -> String:
	return "传承" if slot == INH else str(D.SLOT_NAMES.get(slot, slot))


static func slot_en(slot: String) -> String:
	return "LEGACY" if slot == INH else str(D.SLOT_EN.get(slot, slot.to_upper()))


## 部位没有剪影图时（传承）画哪个程序图标
static func slot_icon(slot: String) -> String:
	return "inherit" if slot == INH else ""


## 这是一枚传承（不是装备）
static func is_inh(it: Dictionary) -> bool:
	return str(it.get("kind", "")) == "inh"


static func inh_id(it: Dictionary) -> String:
	return str(it.get("id", "")) if is_inh(it) else ""


## 一枚传承的小字典（界面照装备一样拿 uid 找）；不认识 / 没得到 = {}
static func inh_item(id: String) -> Dictionary:
	if id == "" or not Defs.has(id) or not Store.is_owned(id):
		return {}
	return {"kind": "inh", "uid": INH_PREFIX + id, "id": id, "slot": INH, "name": Defs.name_of(id)}


static func q_name(t: int) -> String:
	return D.Q_NAMES[clampi(t, 0, D.Q_NAMES.size() - 1)]


static func q_col(t: int) -> Color:
	return VK.q_col(t)


## 这件的部位 / 品质 / 强化等级 / 唯一号（界面别直接读字典的键：老存档的坏字段由 Gear 兜底）
static func slot_of(it: Dictionary) -> String:
	if it.is_empty():
		return ""
	return INH if is_inh(it) else Gear.slot_of(it)


## 品质（装备 0..4）/ 品阶（传承 0..5 凡灵玄天神帝）
static func tier_of(it: Dictionary) -> int:
	return Defs.tier_of(inh_id(it)) if is_inh(it) else Gear.q_of(it)


## 这件的颜色（装备 = 品质色，传承 = 品阶色）
static func col_of(it: Dictionary) -> Color:
	return Defs.tier_col(tier_of(it)) if is_inh(it) else q_col(tier_of(it))


## 装备 = 强化等级；传承 = 熟练等级
static func lv_of(it: Dictionary) -> int:
	return Store.lv(inh_id(it)) if is_inh(it) else Gear.lv(it)


static func uid_of(it: Dictionary) -> String:
	return str(it.get("uid", ""))


## 大数写短（12.3万 / 4.56亿）；小于一万写整数
static func fmt_big(v: float) -> String:
	return NumFmt.fmt(v)


## 人物等级（固定值词条按它折、战力按它算；和老备战页同一个取法）
static func plv() -> int:
	return int(Profile.cult(Profile.realm())[0])


## 身上 + 仓库里的所有装备（存档里的字典本身）
func _all() -> Array:
	var out: Array = []
	for key: String in ["gear", "stash"]:
		for v: Variant in (Profile.data()[key] as Array):
			if v is Dictionary and Gear.is_gear(v) and uid_of(v) != "":
				out.append(v)
	return out


## 所有装备 + 传承（仓库页用）：先按部位（传承在最后）、再按品质高到低、等级高到低
func items() -> Array:
	var out := _all()
	out.sort_custom(_by_slot_then_rank)
	out.append_array(inh_list())
	return out


## 某个部位的装备（详情页左边那一格格）：穿着的那件排最前，然后品质高到低、已鉴定在前、等级高到低
func list(slot: String) -> Array:
	if slot == INH:
		return inh_list()
	var out: Array = []
	for it: Dictionary in _all():
		if Gear.slot_of(it) == slot:
			out.append(it)
	out.sort_custom(_by_rank)
	return out


## 格子里列哪几枚传承：手里有灵丹的（或永久的）+ 本命那枚（0 份也列）。本命排第一，其余品阶高的在前、同阶按名录顺序（同老备战页）
func inh_list() -> Array:
	var bid := Store.bound_id_raw()
	var ids: Array = []
	for id: String in Store.owned_ids():
		if Store.cnt(id) > 0 or Store.perm(id) or id == bid:
			ids.append(id)
	ids.sort_custom(func(a: String, b: String) -> bool:
		if (a == bid) != (b == bid):
			return a == bid
		if Defs.tier_of(a) != Defs.tier_of(b):
			return Defs.tier_of(a) > Defs.tier_of(b)
		return Defs.index_of(a) < Defs.index_of(b))
	var out: Array = []
	for id: String in ids:
		out.append(inh_item(id))
	return out


func find(uid: String) -> Dictionary:
	if uid == "":
		return {}
	if uid.begins_with(INH_PREFIX):
		return inh_item(uid.substr(INH_PREFIX.length()))
	for it: Dictionary in _all():
		if uid_of(it) == uid:
			return it
	return {}


func worn_uid(slot: String) -> String:
	return uid_of(worn_item(slot))


## 身上这个部位的那件；传承 = 本命传承（存档里记着、也还拥有）
func worn_item(slot: String) -> Dictionary:
	if slot == INH:
		return inh_item(Store.bound_id_raw())
	return Profile.worn(slot)


func is_worn(it: Dictionary) -> bool:
	return not it.is_empty() and uid_of(it) != "" and worn_uid(slot_of(it)) == uid_of(it)


func worn_list() -> Array:
	var out: Array = []
	for v: Variant in Profile.gear():
		if v is Dictionary and Gear.is_gear(v):
			out.append(v)
	return out


func is_unid(it: Dictionary) -> bool:
	return not it.is_empty() and not is_inh(it) and Gear.unid(it)


func is_locked(it: Dictionary) -> bool:
	return not it.is_empty() and not is_inh(it) and Gear.locked(it)


## 穿这件要的人物等级；够了 = 0
func need_lv(it: Dictionary) -> int:
	if it.is_empty() or is_inh(it):
		return 0
	var need := Gear.ilv(it)
	return need if plv() < need else 0


# ====================================================================
# 写（都走 raid_profile.gd；返回 {ok, err, from 战力, to 战力}）
# ====================================================================

## 穿上（同部位原来那件脱回仓库）
func equip(uid: String) -> Dictionary:
	var i := Profile.find_uid("stash", uid)
	if i < 0:
		return {"ok": false, "err": "没有这件"}
	var p0 := power()
	var err := Profile.equip(i)
	if err != "":
		return {"ok": false, "err": err}
	return {"ok": true, "err": "", "from": p0, "to": power()}


func unequip(slot: String) -> Dictionary:
	var j := Profile.worn_index(slot)
	if j < 0:
		return {"ok": false, "err": "这个部位没穿"}
	var p0 := power()
	var err := Profile.unequip(j)
	if err != "":
		return {"ok": false, "err": err}
	return {"ok": true, "err": "", "from": p0, "to": power()}


## 鉴定仓库里的这件（花灵石；普通 / 精良不要钱）
func identify(uid: String) -> Dictionary:
	var i := Profile.find_uid("stash", uid)
	if i < 0:
		return {"ok": false, "err": "没有这件"}
	var err := Profile.identify(i)
	return {"ok": err == "", "err": err}


## 吃下一枚传承（花一份灵丹绑成本命）。force = 界面问过「替换当前本命」了。
## 返回 {ok, err, replace（要替换别的本命、还没问过 → 界面弹确认再带 force 调）}
func bind(uid: String, force := false) -> Dictionary:
	# 联机绑定要带上确认时的原本命，禁止从旧页面绕过账号互斥和二次确认。
	if Profile.is_remote():
		return {"ok": false, "err": "请通过联机备战页绑定", "replace": false}
	var id := uid.substr(INH_PREFIX.length()) if uid.begins_with(INH_PREFIX) else ""
	var err := Store.bind(id, force)
	return {"ok": err == "", "err": err, "replace": err != "" and Store.last_replace}


## 吃下要替换本命时的确认文案（同老备战页 / 图鉴）
func bind_confirm_text(uid: String) -> String:
	var it := find(uid)
	var id := inh_id(it)
	var old := Store.bound_id_raw()
	var cost := Store.bind_cost(id)
	return "%s「%s」\n吃下「%s」%s\n要换回「%s」得再花它一份灵丹" % [Defs.BIND_HINT, Defs.name_of(old), Defs.name_of(id),
			("（永久传承，不花灵丹）" if cost == 0 else "花一份灵丹（剩 ×%d）" % (Store.cnt(id) - cost)), Defs.name_of(old)]


## 右下大按钮：{act（equip / unequip / identify / bind / grow / raid / closed / ""）, text, sub 小字, kind 颜色}
func action_of(it: Dictionary) -> Dictionary:
	if it.is_empty():
		return {"act": "", "text": "", "sub": "", "kind": "pink"}
	if is_inh(it):
		return _inh_action(it)
	if is_worn(it):
		return {"act": "unequip", "text": "卸下", "sub": "", "kind": "blue"}
	if Gear.unid(it):
		var c := Gear.ident_cost(it)
		return {"act": "identify", "text": "鉴定", "sub": "免费" if c <= 0 else "%s 灵石" % fmt_big(c), "kind": "lime"}
	var n := need_lv(it)
	return {"act": "equip", "text": "装备", "sub": ("要 Lv.%d" % n) if n > 0 else "", "kind": "pink"}


## 传承的按钮：本命 = 养成；没开放 = 传承未启；历练中 = 灰着说原因；别的 = 吃下（没灵丹时小字写出来，点了照样由 bind 拦）
func _inh_action(it: Dictionary) -> Dictionary:
	var id := inh_id(it)
	var bound := is_worn(it)
	if Profile.in_raid():
		return {"act": "raid", "text": "养成" if bound else "吃下", "sub": "历练中", "kind": "white"}
	if bound:
		return {"act": "grow", "text": "养成", "sub": "", "kind": "blue"}
	if not Defs.playable(id):
		return {"act": "closed", "text": "传承未启", "sub": "", "kind": "white"}
	var sub := "永久传承" if Store.perm(id) else ("花 1 份灵丹" if Store.can_use(id) else "没有灵丹")
	return {"act": "bind", "text": "吃下", "sub": sub, "kind": "pink"}


## 按钮不能用时点了弹的那句（raid / closed）
static func inh_block_reason(act: String) -> String:
	match act:
		"raid":
			return Store.LOCK_EQUIP
		"closed":
			return "传承未启，暂不能吃下"
	return ""


# ====================================================================
# 分解（2026-12-14，用户：「装备这里加入一个分解 + 批量分解的流程，分解后获取的资源，你根据当前的游戏来判断给什么好」）
# 给「传承碎片」（分五阶，InheritStore.add_shards），不给灵石：
#   · 坊市「出售」已经是 装备 → 灵石，再给灵石就是换个名字的出售；灵石本来就缺出口（docs/02「少了布阵这个大出口」），不该再加入口；
#   · 强化素材现在没有入口（新页不放强化），给了也花不出去；
#   · 碎片是传承「合成」的货币，分五阶正好对上装备五档品质 —— 卖 = 灵石、分解 = 碎片，玩家有得选，垃圾件接上传承养成这条长线。
# 量按「补一成到三成、不顶掉掉落」定（掉落每小时约 253 片，Defs.DROPS）：普通 / 精良 → 凡阶、稀有 → 灵阶、史诗 → 玄阶、传说 → 天阶；
#   神阶只从首领 / 掉落来，分解不出。强化过的每 4 级多 1 片。数先这么定，负责人要调只改下面三个数。
# 不能分解：身上穿着的、上了锁的、历练中（局内）、传承本身。
# ====================================================================

const SALV_TIER: Array[int] = [0, 0, 1, 2, 3]      # 品质（普通..传说）→ 给哪一阶的碎片
const SALV_N: Array[int] = [1, 3, 2, 2, 1]         # 品质 → 给几片
const SALV_LV_STEP := 4                            # 强化每满这么多级多 1 片
const SHARD_TIERS := 5                             # 碎片五阶（凡 灵 玄 天 神；帝阶不掉碎片）


## 一件分解出来的：[碎片品阶, 片数]；不是装备 = [-1, 0]
static func salvage_yield(it: Dictionary) -> Array:
	if it.is_empty() or is_inh(it):
		return [-1, 0]
	var q := clampi(Gear.q_of(it), 0, SALV_TIER.size() - 1)
	return [SALV_TIER[q], SALV_N[q] + floori(float(Gear.lv(it)) / float(SALV_LV_STEP))]


## 这件为什么不能分解（"" = 能）
func salvage_block(it: Dictionary) -> String:
	if it.is_empty():
		return "没有这件"
	if is_inh(it):
		return "传承不能分解"
	if Profile.in_raid():
		return Profile.RAID_LOCK
	if is_worn(it):
		return "身上穿着的，先卸下再分解"
	if is_locked(it):
		return "上了锁的装备不能分解"
	return ""


## 详情页「分解」按钮：{show 显示不显示, sub 小字（能分 = 给什么；不能 = 原因）}。穿着的、传承不显示
func salvage_view(it: Dictionary) -> Dictionary:
	if it.is_empty() or is_inh(it) or is_worn(it):
		return {"show": false, "sub": ""}
	if is_locked(it):
		return {"show": true, "sub": "已上锁"}
	var y := salvage_yield(it)
	return {"show": true, "sub": "%s ×%d" % [shard_name(int(y[0])), int(y[1])]}


## 一批分解出来一共多少：[凡, 灵, 玄, 天, 神]（不能分的不算）
func salvage_sum(uids: Array) -> Array:
	var out: Array = []
	out.resize(SHARD_TIERS)
	out.fill(0)
	for u: Variant in uids:
		var it := find(str(u))
		if it.is_empty() or salvage_block(it) != "":
			continue
		var y := salvage_yield(it)
		out[int(y[0])] = int(out[int(y[0])]) + int(y[1])
	return out


static func shard_name(t: int) -> String:
	return Defs.shard_name(t)


static func shard_col(t: int) -> Color:
	return Defs.shard_col(t)


## 碎片图标（mats/shard_<t>.png）。注意：这几张带 mipmap，直接 draw_texture_rect 会画成白块（12-14 实测，传承界面也一律用 TextureRect 摆它）——要用 TextureRect
static func shard_icon(t: int) -> Texture2D:
	return Defs.shard_icon(t)


## 碎片在白底（详情卡）上的字色：本阶色压深
static func shard_ink(t: int) -> Color:
	return Defs.tier_col(t).darkened(0.4)


## 「凡阶碎片 ×12、灵阶碎片 ×4」（sum = salvage_sum 的结果；mark = "×" 或 "+"）
static func shards_text(sum: Array, mark := "×", sep := "、") -> String:
	var parts: PackedStringArray = []
	for t in sum.size():
		if int(sum[t]) > 0:
			parts.append("%s %s%d" % [shard_name(t), mark, int(sum[t])])
	return sep.join(parts)


## 分解前要不要问一句：单件普通 / 精良、没强化过的直接分；稀有起、强化过的、批量的都问
func salvage_needs_ask(uids: Array) -> bool:
	if uids.size() != 1:
		return true
	var it := find(str(uids[0]))
	return not it.is_empty() and (Gear.q_of(it) >= 2 or Gear.lv(it) > 0)


## 确认框的字：件数 + 得到什么 + 提醒（含高品质 / 强化过的）
func salvage_confirm_text(uids: Array) -> String:
	var n := 0
	var hi := 0
	var up := 0
	for u: Variant in uids:
		var it := find(str(u))
		if it.is_empty() or salvage_block(it) != "":
			continue
		n += 1
		if Gear.q_of(it) >= 3:
			hi += 1
		if Gear.lv(it) > 0:
			up += 1
	var head := ""
	if n == 1:
		var it1 := find(str(uids[0]))
		head = "分解「%s」？" % str(it1.get("name", ""))
	else:
		head = "分解这 %d 件装备？" % n
	var s := "%s\n得到 %s" % [head, shards_text(salvage_sum(uids))]
	var warn: PackedStringArray = []
	if n == 1:
		# 单件：直接说这件（「这件是史诗、强化到 +8」）
		var one := find(str(uids[0]))
		if Gear.q_of(one) >= 3:
			warn.append("是%s" % q_name(Gear.q_of(one)))
		if Gear.lv(one) > 0:
			warn.append("强化到 +%d" % Gear.lv(one))
		if not warn.is_empty():
			s += "\n这件%s，分解后就没了" % "、".join(warn)
		return s
	if hi > 0:
		warn.append("史诗以上 %d 件" % hi)
	if up > 0:
		warn.append("强化过的 %d 件" % up)
	if not warn.is_empty():
		s += "\n里面有%s，分解后就没了" % "、".join(warn)
	return s


## 分解：从仓库拿掉、碎片记进传承存档，存一次盘。不能分的跳过（一件都没分成就返回最后一个原因）。
## 返回 {ok, err, n 分了几件, shards [凡, 灵, 玄, 天, 神]}
func salvage(uids: Array) -> Dictionary:
	var got: Array = []
	got.resize(SHARD_TIERS)
	got.fill(0)
	# 远端仓库和碎片均来自同一笔确认快照，不在本地先删装备或预发收益。
	if Profile.is_remote():
		return {"ok": false, "err": "请通过联机备战页分解", "n": 0, "shards": got}
	if Profile.in_raid():
		return {"ok": false, "err": Profile.RAID_LOCK, "n": 0, "shards": got}
	var want := {}
	for u: Variant in uids:
		want[str(u)] = true
	var err := ""
	var n := 0
	var s := Profile.stash()
	for i in range(s.size() - 1, -1, -1):
		var v: Variant = s[i]
		if not (v is Dictionary) or not Gear.is_gear(v) or not want.has(uid_of(v)):
			continue
		var it: Dictionary = v
		var why := salvage_block(it)
		if why != "":
			err = why
			continue
		var y := salvage_yield(it)
		got[int(y[0])] = int(got[int(y[0])]) + int(y[1])
		s.remove_at(i)
		n += 1
	if n == 0:
		# 身上穿着的不在仓库里：上面的循环碰不到，这里补一句原因
		if err == "":
			for u: Variant in uids:
				var w := find(str(u))
				if not w.is_empty():
					err = salvage_block(w)
					break
		return {"ok": false, "err": err if err != "" else "没有能分解的装备", "n": 0, "shards": got}
	for t in SHARD_TIERS:
		if int(got[t]) > 0:
			Store.add_shards(t, int(got[t]), false)
	Profile.save()
	return {"ok": true, "err": "", "n": n, "shards": got}


## 仓库里某个筛选下能分解的装备（批量分解的格子；穿着的、传承不列，上了锁的列出来但选不了）
func salvage_list(filter: String) -> Array:
	var out: Array = []
	for it: Dictionary in items():
		if is_inh(it) or is_worn(it):
			continue
		if filter == "all" or slot_of(it) == filter:
			out.append(it)
	return out


# ====================================================================
# 展示
# ====================================================================

func icon(it: Dictionary) -> Texture2D:
	if it.is_empty():
		return null
	if is_inh(it):
		return _tex(str(Defs.entry(inh_id(it)).get("icon", "")))
	var sl := Gear.slot_of(it)
	var st := Gear.set_of(it)
	if st != "":
		var t := _tex(ICON_DIR + "item_%s_%s.png" % [st, sl])
		if t != null:
			return t
	return _tex(ICON_DIR + "item_plain_%s.png" % sl)


static func slot_tex_path(slot: String) -> String:
	return "" if slot == INH else ICON_DIR + "slot_%s.png" % slot


func slot_tex(slot: String) -> Texture2D:
	return _tex(slot_tex_path(slot))


func _tex(path: String) -> Texture2D:
	if path == "":
		return null
	if not _icons.has(path):
		_icons[path] = load(path) as Texture2D if ResourceLoader.exists(path) else null
	return _icons[path]


static func stat_label(k: String) -> String:
	return Gear.stat_label(k)


static func stat_icon(k: String) -> String:
	return Gear.stat_icon(k)


static func is_flat(k: String) -> bool:
	return D.FLAT.has(k)


## 详情卡题头第二行：部位 · 品质 · 装备等级（传承：传承 · 品阶 · 类型）
func card_sub(it: Dictionary) -> String:
	if it.is_empty():
		return ""
	if is_inh(it):
		var id := inh_id(it)
		var tn := Defs.type_name(Defs.type_of(id))
		return "传承 · %s%s" % [Defs.tier_name(Defs.tier_of(id)), (" · " + tn) if tn != "" else ""]
	return "%s · %s · Lv.%d" % [slot_name(Gear.slot_of(it)), q_name(Gear.q_of(it)), Gear.ilv(it)]


## [图标, 名字, 值]（未鉴定 = [star, 主词条, 未鉴定]；传承 = 熟练等级）
func main_line(it: Dictionary) -> Array:
	if it.is_empty():
		return []
	if is_inh(it):
		return ["inherit", "熟练等级", "Lv %d" % Store.lv(inh_id(it))]
	return Gear.main_line(it)


## [[图标, 名字, 值, 这条一共落了几次（1 = 初始，每多一次 = 被强化过一次）]]；未鉴定 = []
func sub_lines(it: Dictionary) -> Array:
	var out: Array = []
	if it.is_empty() or is_inh(it):
		return out
	for v: Variant in Gear.sub_lines(it):
		var sl: Array = v
		var r: Variant = sl[3]
		out.append([sl[0], sl[1], sl[2], (r as Array).size() if r is Array else 1])
	return out


## 套装：{id, name, col, have 身上几件（这件穿着就算上它）, lines [[2, 说明, 生效], [4, 说明, 生效]]}；散件 = {}
func set_info(it: Dictionary) -> Dictionary:
	if it.is_empty() or is_inh(it):
		return {}
	var sid := Gear.set_of(it)
	if sid == "":
		return {}
	var worn := worn_list()
	return {"id": sid, "name": Gear.set_label(sid), "col": Gear.set_col(sid), "have": _worn_count(sid, worn),
			"lines": Gear.set_lines(it, worn)}


func blurb(it: Dictionary) -> String:
	if it.is_empty():
		return ""
	if is_inh(it):
		return _inh_blurb(it)
	if Gear.unid(it):
		return "还没鉴定：鉴定后才知道词条，鉴定过的才能穿。"
	var n := need_lv(it)
	if n > 0:
		return "人物到 Lv.%d 才能穿（现在 Lv.%d）。" % [n, plv()]
	return str(BLURB.get(Gear.slot_of(it), ""))


func _inh_blurb(it: Dictionary) -> String:
	var id := inh_id(it)
	if not Defs.playable(id):
		return "这枚传承还没开放，暂不能吃下。"
	if is_worn(it):
		return "本命传承：局内化身用的就是它。熟练度越高伤害越高，「养成」里看熟练和觉醒。"
	if not Store.can_use(id):
		return Defs.NO_COPY_HINT
	var old := Store.bound_id_raw()
	if old != "" and Store.is_owned(old):
		return "吃下会替换现在的本命「%s」（要换回得再花它一份灵丹）。" % Defs.name_of(old)
	return "吃下就成为本命传承。"


## 传承的熟练进度 0..1（详情卡的进度条）
func inh_frac(it: Dictionary) -> float:
	return Store.lv_frac(inh_id(it)) if is_inh(it) else 0.0


## 传承的份数标签：永久 / 灵丹 ×N
func inh_copies(it: Dictionary) -> String:
	var id := inh_id(it)
	if id == "":
		return ""
	return "永久" if Store.perm(id) else "灵丹 ×%d" % Store.cnt(id)


## 传承的四招：[{key, name, open 解锁了, awake 觉醒了, unlock 解锁等级}]；没开放的传承 = []
func inh_skills(it: Dictionary) -> Array:
	var id := inh_id(it)
	var out: Array = []
	if id == "" or not Defs.playable(id):
		return out
	for i in 4:
		var sr: Dictionary = Defs.skill_row(id, i)
		var aw := Store.skill_awakened(id, i)
		var nm := str(sr["awake_name"]) if aw and str(sr["awake_name"]) != "" else str(sr["name"])
		out.append({"key": str(sr["key"]), "name": nm, "open": Store.skill_unlocked(id, i), "awake": aw, "unlock": int(sr["unlock"])})
	return out


## 总览轨道上球下面那行字：部位 + 强化等级；传承 = 传承 · 名字
func orb_label(slot: String) -> String:
	var it := worn_item(slot)
	if slot == INH:
		return "传承" + (" · " + str(it["name"]) if not it.is_empty() else "")
	return slot_name(slot) + ("  +%d" % lv_of(it) if not it.is_empty() else "")


## 身上这一套生效的套装：[{name, col, n, text}]（2 件、4 件各一行）
func active_sets() -> Array:
	var worn := worn_list()
	var out: Array = []
	for sid: String in D.SET_IDS:
		var n := _worn_count(sid, worn)
		if n < 2:
			continue
		var s: Dictionary = D.SETS[sid]
		out.append({"name": str(s["name"]), "col": s["col"] as Color, "n": 2, "text": str(s["two"])})
		if n >= 4:
			out.append({"name": str(s["name"]), "col": s["col"] as Color, "n": 4, "text": str(s["four"])})
	return out


static func _worn_count(sid: String, worn: Array) -> int:
	var n := 0
	for v: Variant in worn:
		if v is Dictionary and Gear.set_of(v) == sid and not Gear.unid(v):
			n += 1
	return n


## 人物属性（总览右上角）：[{k, icon, name, val 总值的字, add 装备加了多少的字（没加 = ""）}]
func stats() -> Array:
	var lv := plv()
	var worn := worn_list()
	var s: Dictionary = Gear.stats(worn, lv)
	var fx: Dictionary = Gear.fx(worn, lv)
	var out: Array = []
	for k: String in STAT_ROWS:
		var val := 0.0
		var add := 0.0
		var flat := false
		match k:
			"hp":
				flat = true
				val = CS.hp(lv)
				add = val * (float(s["hp_pct"]) + float(s["hp_flat"]))
			"atk":
				flat = true
				val = CS.atk(lv)
				add = val * minf(float(s["atk_pct"]) + float(s["atk_flat"]), CS.GEAR_ATK_CAP)
			"def":
				flat = true
				val = CS.def(lv)
				add = val * float(s["def_pct"])
			"crit_rate", "crit_dmg":
				add = float(s.get(k, 0.0))
				val = float(fx.get(k, 0.0)) - add
			"energy", "morph":
				add = float(s.get(k, 0.0))
				val = 1.0
			"inh_dmg":
				# 本命传承的熟练度加成（不是装备给的：写成总值，不写绿字）
				var bid := Store.bound_id()
				val = Store.dmg_mult(bid) - 1.0 if bid != "" else 0.0
				if val > 0.0005:
					out.append({"k": k, "icon": str(ROW_ICON[k]), "name": str(ROW_NAMES[k]), "val": "+%.1f%%" % (val * 100.0), "add": ""})
				continue
			_:
				add = float(s.get(k, 0.0))
		if OPTIONAL_ROWS.has(k) and is_zero_approx(add):
			continue
		var vs := ""
		var ad := ""
		if flat:
			vs = fmt_big(val + add)
			ad = ("+" + fmt_big(add)) if add >= 0.5 else ""
		else:
			vs = "%.1f%%" % ((val + add) * 100.0)
			ad = ("+%.1f%%" % (add * 100.0)) if add > 0.0005 else ""
		out.append({"k": k, "icon": str(ROW_ICON.get(k, "star")), "name": str(ROW_NAMES.get(k, k)), "val": vs, "add": ad})
	return out


## 战力：和老备战页、玩家牌同一个算法
func power() -> int:
	var r := Profile.realm()
	var lv := int(Profile.cult(r)[0])
	return int(roundf(CS.power(r, lv, Gear.fx(worn_list(), lv))))


# ====================================================================
# 排序
# ====================================================================

func _rank_key(it: Dictionary) -> int:
	# 穿着的最前；然后品质、已鉴定、强化等级、装备等级
	return (1 if is_worn(it) else 0) * 10000000 + Gear.q_of(it) * 100000 + (0 if Gear.unid(it) else 1) * 10000 \
			+ Gear.lv(it) * 100 + mini(Gear.ilv(it), 99)


func _by_rank(a: Dictionary, b: Dictionary) -> bool:
	var ka := _rank_key(a)
	var kb := _rank_key(b)
	if ka != kb:
		return ka > kb
	return uid_of(a) < uid_of(b)


func _by_slot_then_rank(a: Dictionary, b: Dictionary) -> bool:
	var sa := Gear.slot_index(a)
	var sb := Gear.slot_index(b)
	if sa != sb:
		return sa < sb
	return _by_rank(a, b)
