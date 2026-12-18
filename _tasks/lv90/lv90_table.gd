extends SceneTree
## 2026-12-10 LV-90：把现在代码里的 90 级数值打成 Markdown 表（直接读 progression.gd / combat_stats.gd / gear_defs.gd，表和代码不会对不上）。
## 用法（无界面）：
##   Godot_console --headless --path . -s res://_tasks/lv90/lv90_table.gd            打到控制台
##   Godot_console --headless --path . -s res://_tasks/lv90/lv90_table.gd -- out.md  另存一份
## 输出的几张表抄进仓库 xiuxian-RPG/docs/数值/90级数值表.md（那份文档的第 2 ~ 5、9 节）。
## 时间估算的口径：老曲线 life_sim 实测「普通玩家到大乘（老 22 级）16 小时」，前 7 个段位每段要杀的怪数和老表一样，按老表每段的局数比例摊；
## 超越者 / 神格者按「每分钟有效杀怪」外推（同一个口径在前 7 段上校准过，见 _rate_h）。

const Prog := preload("res://scripts/progression.gd")
const CS := preload("res://scripts/combat_stats.gd")
const Realm := preload("res://scripts/realm.gd")
const GearD := preload("res://scripts/gear/gear_defs.gd")
const NumFmt := preload("res://scripts/num_fmt.gd")

## 老表（三级一境）普通玩家到各境界第一级的累计小时（life_sim 2026-12-04：筑基 0.2 / 结丹 0.9 / 元婴 1.9 / 化神 3.4 / 炼虚 5.9 / 合体 9.9 / 大乘 16.0）
const OLD_CUM_H := [0.0, 0.2, 0.9, 1.9, 3.4, 5.9, 9.9, 16.0]

var _out := PackedStringArray()


func _initialize() -> void:
	_title("一、段位总表")
	_line("| 段位 | 等级 | 本段总修为 | 每级修为（首级 → 末级） | 常打的怪 | 每段要杀（只） | 本段约（小时） | 累计到下一段（小时） | 离线每小时 |")
	_line("| --- | --- | --- | --- | --- | --- | --- | --- | --- |")
	var cum := 0.0
	for r in Prog.REALMS:
		var lo := r * Prog.LV_PER_REALM + 1
		var hi := Prog.top_lv(r)
		var tot := Prog.realm_total(r)
		var ml: int = Prog.REALM_MOB_LV[r]
		var kx := Prog.insight(ml, 1.0, Prog.REALM_REGION[r])
		var kills := tot / kx
		var h := _rank_hours(r, kills)
		cum += h
		_line("| %s | %d ~ %d | %s | %s → %s | Lv.%d · 每只 %s | %d | %.1f | %.1f | %s |" % [
			Realm.LIST[r]["name"], lo, hi, NumFmt.fmt(tot), NumFmt.fmt(Prog.xp_need(lo)), NumFmt.fmt(Prog.xp_need(mini(hi, Prog.MAX_LV - 1))),
			ml, NumFmt.fmt(kx), roundi(kills), h, cum, NumFmt.fmt(Prog.offline_rate(r) * 3600.0)])
	_line("")
	_line("（每段要杀 = 本段总修为 ÷ 常打的怪一只的修为；精英 ×3、首领 ×14 另算。小时数是普通玩家口径，含跑图 / 搜点 / 撤离 / 死亡，离线收益另加约两成）")

	_title("二、逐级表（主角光身属性 / 修为 / 同级怪）")
	_line("| 等级 | 段位 | 升下一级要的修为 | 主角攻 | 主角血 | 主角防 | 同级普通怪血 | 同级怪攻 | 同级怪几下打死（招式单位） | 同级怪一下掉主角几成血 | 杀一只同级怪的修为 | 升一级要杀几只 |")
	_line("| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |")
	for l in range(1, Prog.MAX_LV + 1):
		var r := Prog.realm_of(l)
		var ri := _band_ri(l)
		var sh := CS.mob_s_hp(ri, l)
		var sa := CS.mob_s_atk(ri, l)
		var mhp := 48.0 * CS.HP_CONV * sh
		var matk := 9.6 * CS.ATK_CONV * sa
		var unit := CS.atk(l) * CS.hit_factor(l, sa)
		var bar := CS.to_bar(matk, l, 0.0, sa)
		var kx := Prog.insight(l, 1.0, ri)
		var need := Prog.xp_need(l) if l < Prog.MAX_LV else 0.0
		_line("| %d | %s | %s | %s | %s | %s | %s | %s | %.2f | %.1f%% | %s | %s |" % [l, Realm.LIST[r]["name"],
			NumFmt.fmt(need) if need > 0.0 else "满级", NumFmt.fmt(CS.atk(l)), NumFmt.fmt(CS.hp(l)), NumFmt.fmt(CS.def(l)),
			NumFmt.fmt(mhp), NumFmt.fmt(matk), mhp / unit, bar, NumFmt.fmt(kx), str(roundi(need / kx)) if need > 0.0 else "—"])

	_title("三、等级带（raid 的区域槽位 ri）")
	_line("| ri | 名字 | 等级 | 段位档 | 不压制的最高段位 | 掉的套装 | 现在投放在 |")
	_line("| --- | --- | --- | --- | --- | --- | --- |")
	var where := ["涩谷外城（1~10）、中城（11~20）", "涩谷内城、旧金山外圈（南边街区 / 码头）", "旧金山中圈（普雷西迪奥 / 克里西场）", "旧金山内圈（Fort Point / 金门大桥 / 马林岬）", "（以后的新图：支配者 ~ 神格者）"]
	for ri in 5:
		var b: Array = Prog.REGION_TAG_BAND[ri]
		var sets: Array = GearD.REGION_SETS[ri]
		var sn := PackedStringArray()
		for s: String in sets:
			sn.append(str((GearD.SETS[s] as Dictionary)["name"]))
		var lo := Prog.mob_level(ri, 0.0)
		var hi := Prog.mob_level(ri, 1.0)
		_line("| %d | %s | %d ~ %d | %s ~ %s | %s | %s | %s |" % [ri, ["觉醒区", "共鸣区", "超限区", "领域区", "支配区"][ri], lo, hi,
			Realm.LIST[int(b[0])]["name"], Realm.LIST[int(b[1])]["name"], Realm.LIST[Prog.REGION_REALM_MAX[ri]]["name"],
			" / ".join(sn) if sn.size() > 0 else "八套都掉", where[ri]])

	_title("四、装备品质概率（按怪物等级所在段位）")
	for src: String in ["mob", "elite", "boss"]:
		_line("")
		_line("**%s**" % {"mob": "普通怪 / 普通搜点", "elite": "精英 / 敌对学员 / 好搜点", "boss": "首领 / 宝库 / Boss 活动"}[src])
		_line("")
		_line("| 段位 | 等级 | 普通 | 精良 | 稀有 | 史诗 | 传说 |")
		_line("| --- | --- | --- | --- | --- | --- | --- |")
		var rows: Array = GearD.Q_TABLE[src]
		for r in rows.size():
			var row: Array = rows[r]
			_line("| %s | %d ~ %d | %s | %s | %s | %s | %s |" % [Realm.LIST[r]["name"], r * 10 + 1, r * 10 + 10, row[0], row[1], row[2], row[3], row[4]])

	_title("五、以后的新图（支配者 ~ 神格者）直接拿来投放")
	_line("| 段位 | 等级 | 建议的图 | ri | 深度 → 等级 | 怪血（档首 → 档尾，×普通兽 2960） | 怪攻（档首 → 档尾，×736） | 杀一只（档中） | 掉落品质档 |")
	_line("| --- | --- | --- | --- | --- | --- | --- | --- | --- |")
	for r in range(5, Prog.REALMS):
		var lo := r * 10 + 1
		var hi := r * 10 + 10
		var d0 := float(lo - 51) / 39.0
		var d1 := float(hi - 51) / 39.0
		_line("| %s | %d ~ %d | 第 %d 张新图（一张图一个段位，或两段拼一张） | 4 | %.3f ~ %.3f | %s → %s | %s → %s | %s | Q_TABLE 第 %d 行 |" % [
			Realm.LIST[r]["name"], lo, hi, r - 4, d0, d1, NumFmt.fmt(CS.mob_s_hp(4, lo)), NumFmt.fmt(CS.mob_s_hp(4, hi)),
			NumFmt.fmt(CS.mob_s_atk(4, lo)), NumFmt.fmt(CS.mob_s_atk(4, hi)), NumFmt.fmt(Prog.insight(r * 10 + 5, 1.0, 4)), r + 1])

	_title("六、老存档换算（VER 5 → 6，Prog.from_old）")
	_line("| 老等级 | 老境界 | 老这一级修为 50% 时 → 新等级 | 只换等级（装备 ilv） |")
	_line("| --- | --- | --- | --- |")
	for ol: int in [1, 2, 3, 4, 6, 7, 9, 10, 13, 16, 19, 22, 24, 30, 50, 99]:
		var nx: Array = Prog.from_old(ol, Prog.old_xp_need(ol) * 0.5)
		_line("| %d | %s | Lv.%d（%s） | Lv.%d |" % [ol, ["炼气", "筑基", "结丹", "元婴", "化神", "炼虚", "合体", "大乘"][Prog.old_realm_of(ol)],
			int(nx[0]), Realm.LIST[Prog.realm_of(int(nx[0]))]["name"], Prog.lv_from_old(ol)])

	_check()
	var txt := "\n".join(_out)
	print(txt)
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		var f := FileAccess.open(args[0], FileAccess.WRITE)
		if f != null:
			f.store_string(txt + "\n")
	quit()


## 等级 l 在现有的等级带里属于哪个 ri（逐级表用）
func _band_ri(l: int) -> int:
	if l <= 20:
		return 0
	if l <= 50:
		return 1 + int((l - 21) / 10)
	return 4


## 本段的小时数：前 7 段按老表每境的小时（每段要杀的怪数一样）；超越者 / 神格者按每小时有效杀怪外推（取前 7 段最后两段的平均速率）
func _rank_hours(r: int, kills: float) -> float:
	if r < 7:
		return float(OLD_CUM_H[r + 1]) - float(OLD_CUM_H[r])
	return kills / _rate_h()


func _rate_h() -> float:
	var k := 0.0
	var h := 0.0
	for r in [5, 6]:
		k += Prog.realm_total(r) / Prog.insight(Prog.REALM_MOB_LV[r], 1.0, Prog.REALM_REGION[r])
		h += float(OLD_CUM_H[r + 1]) - float(OLD_CUM_H[r])
	return k / h


func _check() -> void:
	var bad := 0
	# 1) 前 8 段的总修为 = 老表各境界的总量（误差 < 0.5%）
	for r in 8:
		var old := 0.0
		for l in range(r * 3 + 1, r * 3 + 4):
			old += Prog.old_xp_need(l)
		var now := Prog.realm_total(r)
		if absf(now / old - 1.0) > 0.005:
			bad += 1
			push_error("段位 %d 总修为 %f ≠ 老表 %f" % [r, now, old])
	# 2) 每段第 1 级的 G = 老表每境第 1 级（量级不跳）
	for r in 8:
		var g_new := CS.G(r * 10 + 1)
		var g_old := pow(1.374, float(r * 3)) * pow(2.0, float(r))
		if absf(g_new / g_old - 1.0) > 0.01:
			bad += 1
			push_error("段位 %d 首级 G %f ≠ 老表 %f" % [r, g_new, g_old])
	# 3) 怪等级 = 带的范围；档 = 段位
	for ri in 5:
		for i in 21:
			var l := Prog.mob_level(ri, float(i) / 20.0)
			if Prog.mob_tag(ri, l) != Prog.realm_of(l):
				bad += 1
				push_error("ri %d 深度 %.2f → Lv.%d 档 %d ≠ 段位 %d" % [ri, float(i) / 20.0, l, Prog.mob_tag(ri, l), Prog.realm_of(l)])
	# 4) add_xp 从 1 级一路加满到 90
	var res: Array = Prog.add_xp(1, 0.0, 1.0e30)
	if int(res[0]) != Prog.MAX_LV:
		bad += 1
		push_error("add_xp 加不满：%s" % str(res))
	_line("")
	_line("自检：%s" % ("通过" if bad == 0 else "失败 %d 项" % bad))


func _title(t: String) -> void:
	_line("")
	_line("## " + t)
	_line("")


func _line(s: String) -> void:
	_out.append(s)
