extends Node3D
## 东京铁塔首领「烛阴」的遗藏（2026-12-15 TB-LT）。用户原话：「京东这关的飞龙boss打完好像没有投放奖励，你根据这关的难度，投放对应程度的奖励」。
## tb_director._on_won 建它、挂在关卡下，调 drop()；跟关卡一起删。
##
## 2026-12-15 TK-RAID 起东京有搜打撤了（scripts/tokyo_raid/）：level.raid 在跑时，掷法不变，东西撒进管理器的地面掉落
##（走近拾取进背包、撤离才带得走，同涩谷），修为 / 击杀也走管理器；下面「扮管理器 + 当场入库」那套只在没挂搜打撤时用（--tt-no-raid、--ttb 自检）。
##
## 为什么要这一层：东京铁塔原来是只逛的图（main.TOUR_LEVELS），没有搜打撤管理器 raid_manager，也就没有背包、拾取面板和撤离。
## 掷什么照全项目活动首领的同一套规则 raid_kit/rk_loot.event_boss（涩谷晶渊巨像用的）：本节点扮成它要的那个「管理器」
##（geo / _loot / _inh_roll / _rng / spill / add_insight …），规则改了这里跟着变。
##
## 等级：段位 = 主角段位夹在领域者 ~ 规则者（和首领的血量 tb_boss.setup_hp 同一个夹法），等级 = 主角等级夹进那个段位的 10 级 → Lv41 ~ 70。
## 件数：event_boss 在这个段位 = 装备 11 + 杂项 9 + 传承两次 + 功法两次，修为 40 只同级怪；
##   这场三个阶段还带大招，比涩谷那场难，再加一份「龙皇珍藏」：史诗起的首领装备 1 件 + 传承一次，修为再 +40 只（见 EXTRA_*）。
## 入库：这关没有撤离，打赢那一刻就全部记进存档（仓库满了折灵石，规则同 raid_profile.end_raid），地上的是表现：
##   走近了自己吸过来、右上角报「获得」。没捡就走 / 掉线也不会丢。
## 联机：每个参与的人在自己这边各爆一份（同涩谷）。故意不写 class_name。

const Data := preload("res://scripts/raid_data.gd")
const Items := preload("res://scripts/raid_items.gd")
const Prog := preload("res://scripts/progression.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const Gear := preload("res://scripts/gear/gear.gd")
const Rules := preload("res://scripts/raid_kit/rk_rules.gd")
const Loot := preload("res://scripts/raid_kit/rk_loot.gd")
const Pickup := preload("res://scripts/raid_pickup.gd")
const LootOrb := preload("res://scripts/loot_orb.gd")
const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const FjWorld := preload("res://scripts/fajue/fj_world.gd")
const FjStore := preload("res://scripts/fajue/fj_store.gd")
const UiStyle := preload("res://scripts/ui_style.gd")
const NumFmt := preload("res://scripts/num_fmt.gd")
const Sfx := preload("res://scripts/sfx.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const HK := preload("res://scripts/vivid/hud_kit_raid.gd")
const HKN := preload("res://scripts/vivid/hud_kit_raid_nodes.gd")
const NoteFeed := preload("res://scripts/vivid/notify_feed.gd")

const RANK_LO := 4               # 领域者（同 tb_boss.REALM_LO）
const RANK_HI := 6               # 规则者（同 tb_boss.REALM_HI）
const EXTRA_Q := 3               # 龙皇珍藏那件装备的最低品质（3 = 史诗档）
const EXTRA_XP := 40.0           # 比涩谷那场多给的修为（只数同级怪）
const XP_CAP := 0.15              # 修为封顶 = 搜打撤每局上限的 15% = 自己段位 120 只怪（够段位的人 80 只同级怪碰不到；段位不够的人进来打赢也只拿自己段位的量）
const PICK_R := 5.0              # 水平这么近就吸过来
const PICK_UP := 14.0            # 人在掉落物上面多高也吸得到（空战 / 飞着的时候）
const TITLE_AT := 0.6            # 场景复原完才爆遗藏（tb_director._on_won），「击破」大字早播完了
const PICK_GAP := 0.11           # 站在一堆里：一件接一件吸，别一帧全飞过来


## rk_loot / fj_world 只问等级带和深度：整片场子一个等级
class OneLevel extends RefCounted:
	var ri := 3
	var dep := 0.0

	func region_of(_p: Vector3) -> int:
		return ri

	func depth_of(_ri: int, _p: Vector3) -> float:
		return dep


# rk_loot.event_boss / fj_world.roll 会来读写的几个字段（名字不能改）
var geo: RefCounted = null
var map_id := "tokyo_tower"
var kills := 0
var hud: Variant = null          # 留空：那边的播报写着「撤离才能带走」，这关没有撤离，播报在 _say_title 自己放
var _rng := RandomNumberGenerator.new()

var raid: Node = null            # 在跑的搜打撤管理器（没有就 null：当场入库）
var level: Node3D = null
var player: Player = null
var cam: CameraRig = null
var mobile := false

var lv := 0                      # 按几级给的
var items_all: Array = []        # 爆了哪些（自检）
var booked := {"stash": 0, "sold": 0, "sold_value": 0, "inh": 0, "fj": 0}      # 入库的账（自检）
var xp_got := 0.0
var n_picked := 0
var _pk: Array = []
var _orbs: Node = null
var _ui: CanvasLayer = null
var _root: Control = null
var _note: Control = null
var _band: Control = null
var _title_t := -1.0
var _gap := 0.0
var _realm_to := -1


## 首领倒在 pos：掷、入库、炸一地。返回爆了几件
func drop(pos: Vector3, boss_name: String) -> int:
	_rng.randomize()
	var rank := clampi(player.realm_idx, RANK_LO, RANK_HI)
	lv = Prog.boss_level(rank, Profile.lv())
	var at: Array = Rules.place(float(lv))
	var g := OneLevel.new()
	g.ri = int(at[0])
	g.dep = float(at[1])
	geo = g
	var rd: Variant = level.get("raid")
	if rd != null and is_instance_valid(rd) and bool((rd as Node).get("running")):
		raid = rd
		return _drop_raid(pos, boss_name, g)
	_orbs = LootOrb.new()
	_orbs.set("player", player)
	_orbs.set("on_arrive", _on_orb)
	add_child(_orbs)
	_build_ui()
	var base := pos
	base.y = float(level.call("ground", pos.x, pos.z))
	Loot.event_boss(self, level, base, base, boss_name, _rng)
	_treasure(base, g.ri, g.dep)
	add_insight(lv, EXTRA_XP, base, 2, g.ri)
	_book()
	_title_t = TITLE_AT
	print("[ttb-loot] %s 遗藏 %d 件（Lv%d）：仓库 %d、折灵石 %d 件（%d）、传承 %d 堆、功法 %d；修为 +%s" % [boss_name, items_all.size(), lv,
			int(booked["stash"]), int(booked["sold"]), int(booked["sold_value"]), int(booked["inh"]), int(booked["fj"]), NumFmt.fmt(xp_got)])
	return items_all.size()


## 搜打撤进行中：同一套掷法，撒进管理器的地面掉落
func _drop_raid(pos: Vector3, boss_name: String, g: OneLevel) -> int:
	var base := pos
	base.y = float(level.call("ground", pos.x, pos.z))
	Loot.event_boss(self, level, base, base, boss_name, _rng)
	_treasure(base, g.ri, g.dep)
	add_insight(lv, EXTRA_XP, base + Vector3.UP * 8.0, 2, g.ri, false, 14.0)
	raid.set("kills", int(raid.get("kills")) + kills)
	var h: Variant = raid.get("hud")
	if h != null and is_instance_valid(h):
		(h as Node).call("banner", "%s的遗藏" % boss_name, "%d 件宝物散落一地 · 撤离才能带走" % items_all.size(), Color(1.0, 0.84, 0.36))
		(h as Node).call("note", "[b]%s[/b]：散落 [color=#ffd23c][b]%d[/b][/color] 件" % [boss_name, items_all.size()], "chest", Color(1.0, 0.8, 0.3))
	print("[ttb-loot] %s 遗藏 %d 件（Lv%d）：撒在地上，撤离才带得走" % [boss_name, items_all.size(), lv])
	return items_all.size()


## 龙皇珍藏：一件史诗起的首领装备 + 传承一次，落在倒下的正中间
func _treasure(base: Vector3, ri: int, dep: float) -> void:
	var q := maxi(Gear.roll_q("boss", Gear.band_of(lv), _rng), EXTRA_Q)
	var pool: Array = Gear.D.REGION_SETS[clampi(ri, 0, Gear.D.REGION_SETS.size() - 1)]
	var st: String = str(pool[_rng.randi() % pool.size()]) if not pool.is_empty() else ""      # 空的 = Gear.make 在八套里随机
	var it: Dictionary = Gear.make(q, "", st, lv, true, _rng)
	it["value"] = int(roundf(float(it["value"]) * Prog.value_mult(dep)))
	var list: Array = [it]
	list.append_array(_inh_roll("boss_lair", ri, 0.0))
	spill(base + Vector3.UP * 2.2, list, base)


# ====================================================================
# 扮管理器：rk_loot.event_boss 调的几个（写法同 raid_manager 的同名函数）
# ====================================================================

func _loot(ri: int, n: int, bonus: float, depth := 0.0) -> Array:
	var out := Data.roll_loot(ri, n, _rng, bonus, depth)
	var k := Prog.value_mult(depth)
	for it: Dictionary in out:
		it["value"] = int(roundf(float(it["value"]) * k))
	return out


func _inh_roll(src: String, ri: int, _luck: float) -> Array:
	var out: Array = []
	var d := InhDefs.roll_drop(src, _rng, clampi(ri, 0, 4))
	for mk: Array in InhDefs.MATS:
		var n := int(d.get(mk[0], 0))
		if n > 0:
			out.append(InhDefs.mat_item(str(mk[0]), n))
	var sa: Array = d.get("shards", [])
	for t in sa.size():
		if int(sa[t]) > 0:
			out.append(InhDefs.shard_item(t, int(sa[t])))
	return out


## 一口修为：当场进存档。段位不够的人按 XP_CAP 封顶（原先按每局上限封，共鸣者一场就涨本段位的 74%）；段位太高的照天道压制打折
func add_insight(mob_lv: int, k: float, from: Vector3, kind: int, ri: int, rival := false, inh_k := -1.0) -> float:
	if raid != null:
		return float(raid.call("add_insight", mob_lv, k, from, kind, ri, rival, inh_k))
	var v := Prog.insight(mob_lv, k, ri) * (Prog.SUPPRESS_GAIN if Prog.suppress_gap(player.realm_idx, ri) > 0 else 1.0)
	v = minf(v, maxf(Prog.insight_cap(player.realm_idx) * XP_CAP - xp_got, 0.0))
	if v <= 0.0:
		return 0.0
	var r: Dictionary = Prog.profile_add_xp(v)
	xp_got += float(r["used"])
	if Profile.realm() > player.realm_idx:
		_realm_to = Profile.realm()
	return float(r["used"])


## 一件件从 from 炸出来，落在 center 周围；落点在塔脚 / 断塔 / 楼里的往主角那边挪出来
func spill(from: Vector3, items: Array, center := Vector3.INF) -> void:
	if items.is_empty():
		return
	var c0 := center if center.is_finite() else from
	if raid != null:
		items_all.append_array(items)
		var c1 := _land_at(c0)      # 堆在塔脚 / 楼里的话整堆往主角那边挪
		raid.call("spill", c1 + (from - c0), items, c1)
		return
	var n := items.size()
	var best := 0
	var a0 := _rng.randf() * TAU
	for i in n:
		var it: Dictionary = items[i]
		items_all.append(it)
		best = maxi(best, int(it.get("tier", 0)))
		var a := a0 + float(i) / float(n) * TAU + _rng.randf_range(-0.25, 0.25)
		var dist := _rng.randf_range(2.0, 3.6) + 0.15 * float(mini(n, 8))
		var pk: Node3D = Pickup.new()
		pk.set("item", it)
		pk.set("grace", 999.0)
		add_child(pk)
		_pk.append(pk)
		pk.call("launch_to", from + Vector3(sin(a), 0.0, cos(a)) * 0.3, _land_at(c0 + Vector3(sin(a), 0.0, cos(a)) * dist),
				_rng.randf_range(0.95, 1.15), _rng.randf_range(2.4, 3.4))
	var col: Color = Data.TIER_COLORS[clampi(best, 0, 4)]
	Vfx.takeoff_burst(c0, col, 1.0)
	Vfx.shockwave(from, Vector3.UP, col, 0.9)
	Vfx.glint(from, col, 1.2)
	Sfx.play_at("loot_burst", from, -2.0, 1.0, 30.0, 160.0)


func _land_at(p: Vector3) -> Vector3:
	var to := Vector3(player.global_position.x, 0.0, player.global_position.z)
	var q := p
	for i in 12:
		q = p.lerp(Vector3(to.x, p.y, to.z), float(i) / 12.0)
		q.y = float(level.call("ground", q.x, q.z))
		if not bool(level.call("solid_at", q + Vector3.UP * 1.0)):
			break
	return q


# ====================================================================
# 入库
# ====================================================================

func _book() -> void:
	var d := Profile.data()
	var stash: Array = d["stash"]
	var order := items_all.duplicate()
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:      # 仓库快满时先装品质高的（同品质先装装备），剩下的才折灵石
		return int(a.get("tier", 0)) * 2 + int(str(a.get("kind", "")) == "gear") > int(b.get("tier", 0)) * 2 + int(str(b.get("kind", "")) == "gear"))
	for src: Dictionary in order:
		var kind := str(src.get("kind", ""))
		var n := maxi(int(src.get("n", 1)), 1)
		if kind == InhDefs.KIND_SHARD:
			InhStore.add_shards(clampi(int(src.get("tier", 0)), 0, 4), n, false)
			booked["inh"] = int(booked["inh"]) + 1
		elif kind == InhDefs.KIND_MAT:
			InhStore.add_mats({str(src.get("id", "")): n}, false)
			booked["inh"] = int(booked["inh"]) + 1
		elif FjWorld.is_fj(src):
			FjStore.bank(FjWorld.fj_of(src), false)
			booked["fj"] = int(booked["fj"]) + 1
		elif Profile.stash_fits(src, 1, stash):
			var keep := src.duplicate(true)
			if Gear.is_gear(keep) and Gear.unid(keep) and Gear.q_of(keep) <= Gear.D.AUTO_IDENT_MAX_Q:
				Gear.identify(keep)      # 普通 / 精良入库就自动鉴定（同 end_raid）
			stash.append(keep)
			booked["stash"] = int(booked["stash"]) + 1
		else:
			var v := int(src.get("value", 0))
			d["lingshi"] = int(d["lingshi"]) + v
			booked["sold"] = int(booked["sold"]) + 1
			booked["sold_value"] = int(booked["sold_value"]) + v
	Profile.add_stat("kills", kills)      # 里面会存盘


# ====================================================================
# 拾取（只是表现：东西已经入库了）
# ====================================================================

func _process(dt: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	if _title_t > 0.0:
		_title_t -= dt
		if _title_t <= 0.0:
			_say_title()
	if _note != null:
		var vs := _root.size
		_note.set("anchor", Vector2(vs.x - (244.0 if mobile else 28.0), 96.0 if mobile else 150.0))      # 手机让开右上的触屏按钮
	if _realm_to > player.realm_idx and not player.dead and not player.ult.active and not (player.st == Player.St.AIR and player.air.in_clash()):
		var to := _realm_to
		_realm_to = -1
		player.set_realm(to, not (to >= 3 and player.realm_idx < 3))      # 跨过超限者那一步带全屏演出，这关不放
		_line("修为圆满 · 突破至[b]%s[/b]" % str(Realm.LIST[to]["name"]), "chest", VK.YELLOW)
	if player.dead or _pk.is_empty():
		return
	_gap -= dt
	if _gap > 0.0:
		return
	var pc := player.center()
	var best: Node3D = null      # 先吸最近的：跑着经过时别漏了脚边的
	var bd := PICK_R
	for i in range(_pk.size() - 1, -1, -1):
		var pk: Node3D = _pk[i]
		if not is_instance_valid(pk):
			_pk.remove_at(i)
			continue
		var p := pk.global_position
		var d := Vector2(p.x - pc.x, p.z - pc.z).length()
		if float(pk.get("grace")) > 0.0 or d > bd or pc.y - p.y > PICK_UP or p.y - pc.y > 4.0:
			continue
		bd = d
		best = pk
	if best != null:
		_pk.erase(best)
		_take(best)
		_gap = PICK_GAP


func _take(pk: Node3D) -> void:
	var it: Dictionary = pk.get("item")
	n_picked += 1
	_orbs.call("launch", pk.global_position + Vector3.UP * 0.6, _col(it), it, clampi(int(it.get("tier", 0)), 0, 4))
	pk.set_process(false)
	var tw := pk.create_tween()
	tw.tween_property(pk, "scale", Vector3.ONE * 0.05, 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(pk.queue_free)


static func _col(it: Dictionary) -> Color:
	var t := clampi(int(it.get("tier", 0)), 0, 4)
	match str(it.get("kind", "")):
		InhDefs.KIND_SHARD:
			return InhDefs.shard_col(t)
		InhDefs.KIND_MAT:
			return InhDefs.mat_col(str(it.get("id", "")))
	return Data.TIER_COLORS[t]


# ====================================================================
# 提示
# ====================================================================

func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 11
	add_child(_ui)
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_root)
	_note = NoteFeed.new()
	_note.set("touch", mobile)
	_note.set("cap", 4 if mobile else 6)
	_root.add_child(_note)
	_band = HKN.BandTitle.new()
	_band.set("y_frac", 0.2)
	_band.set("fs_base", 50.0)
	_band.set("hold", 3.0)
	_band.set("eng", "REWARD")
	_root.add_child(_band)


func _say_title() -> void:
	_band.call("play", "龙皇遗藏", Color(1.0, 0.84, 0.36), "%d 件散落一地 · 已全部入库，走近即可拾取" % items_all.size(), "")
	if xp_got > 0.0:
		_line("修为 [color=%s][b]+%s[/b][/color]" % [_hex(VK.YELLOW), NumFmt.fmt(xp_got)], "chest", VK.LIME)
	if int(booked["sold"]) > 0:
		_line("仓库满了：%d 件折成 [color=%s][b]%d[/b][/color] 灵石" % [int(booked["sold"]), _hex(VK.YELLOW), int(booked["sold_value"])], "chest", VK.PINK)


func _line(bb: String, icon: Variant, col: Color) -> void:
	_note.call("push", "", func(_k: int) -> String: return bb, 1, icon, [col, VK.INK])


## 光圈飞到身上：「获得 名字 ×N」（写法同 raid_hud.feed）。一次四十多件，按类并行：装备按品质并、碎片五阶并、功法并，
## 别的按名字——右边最多十来条，不然铺到底（手机上压住技能键）
func _on_orb(it: Dictionary) -> void:
	var nm := str(it.get("name", ""))
	var tier := clampi(int(it.get("tier", 0)), 0, 4)
	var key := "%s|%d" % [nm, tier]
	var col := _col(it)
	var kind := str(it.get("kind", ""))
	if kind == "gear":
		nm = "%s装备" % str(Data.TIER_NAMES[tier])
		key = "gear|%d" % tier
	elif kind == InhDefs.KIND_SHARD:
		nm = InhDefs.shard_name()
		key = "shard"
		col = InhDefs.shard_col(3)
	elif FjWorld.is_fj(it):
		nm = "功法"
		key = "fj"
	var ncol := _hex(VK.WHITE if tier < 1 and kind != InhDefs.KIND_SHARD else HK.vivid(col))
	_note.call("push", key, func(k: int) -> String:
		return "[color=%s]获得[/color] [b][color=%s]%s[/color][/b] [color=%s][b]×%d[/b][/color]" % [_hex(VK.LIME), ncol, nm, _hex(VK.YELLOW), k],
		maxi(int(it.get("n", 1)), 1), UiStyle.icon(Items.icon_name(it)))


static func _hex(c: Color) -> String:
	return "#" + c.to_html(false)
