extends Node
## 上古传承（果实）的状态机：挂在 player 下、名 "Fruit"（player._ready 建，player.fruit）。
## 2026-11-26 化龙果实（设计 _tasks/fruit/DESIGN.md）→ 同日晚改成通用框架「上古传承」（_tasks/inherit/DESIGN.md §四 / 五 / 六 / 九）：
##   用的是存档里的本命传承（§十四：InheritStore.bound_id()；原来叫「装配」，equipped() 是老名字）；没有 → 果键不显示、吃不了。
##   吃下去 def.dur 秒（Lv20 起 +2 秒；觉醒中暂停）：player.kit 换成它的技能脚本（def.kit，extends scripts/inherit/kit_inherit.gd，
##   第一次吃时建、挂 player 下，名 def.node），air_melee._layer_moves = def.moves —— E / Z / Q / R 换成传承的四招；
##   英雄的 kit 留着、照样每帧 tick（冷却照转、世界里的账照记）。
##   熟练（吃的那一刻从存档快照）：没到解锁等级的技能锁着（slot_unlocked）；伤害 × dmg_k（PvP 加成封顶）；觉醒中只有已觉醒的槽换觉醒版（slot_awakened）。
##   结束（时间到 / 终结技放完 / 强制）：换回英雄 kit，虚弱 def.weak 秒（不能闪现，air.can_blink 看 weak_t），冷却 def.cd 秒（Lv25 起 ×0.9，从结束算）。
## 强制结束：换英雄（player.set_hero 开头）、陨落 / 重伤倒地、转光遁离开空战、关卡复位（player.force_ground / revive、main 的复位）。
## 落地（空战里碰到地面回到地面状态）不算离开：传承的招按下去照样自己腾空。
## 熟练经验（raid_manager.add_insight 调 gain_exp）：传承中（active 或虚弱期内）杀怪才给，本局攒在 run_exp，结算时 take_exp() 取走
##   （reset 不清：陨落 / 复位在结算之前也不丢）。
## 2026-11-27 §十四（照 Blox Fruits）：用的是**本命传承**（InheritStore.bound_id()：在图鉴里花一份「吃下」绑定的那枚）。
##   化龙不花任何东西、不限次数，只看冷却；身死 / 下线都不丢（§十三「每化龙一次扣一份」/ 擂台倒数挡着 / 1.2 秒内退回 全部作废）。
##   没有本命（或本命那枚未开放）→ 果键不显示。copies() 还在（= 存货份数，界面不再显示），out_of_copies() 恒假。
## `--no-fruit` 关掉（enabled = false）。故意不写 class_name。

const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const Sfx := preload("res://scripts/sfx.gd")
const AwakenCineS := preload("res://scripts/awaken_cine.gd")
const InheritCine := preload("res://scripts/inherit/inherit_cine.gd")      # 三期 §一（工作者 P）：传承登场演出（通用）
const DEFAULT_KIT := "res://scripts/heroes/kit_dragon.gd"
const Unl := preload("res://scripts/unlocks.gd")      # 2026-12-02 按等级开放：传承炼气三层开放、品阶跟境界、新号化龙试用一次

var player                  # Player
var hero_kit: Node = null   # 传承期间保存的英雄 kit（仍挂在 player 下、仍每帧 tick）
var inh_kit: Node = null    # 当前这枚传承的 kit 实例（换了装配的传承才重建）
var cur_id := ""            # 正在用的传承（传承中 / 虚弱期内；之后清空）。熟练经验记在它名下
var def: Dictionary = {}    # 它的 DEF（只读）
var active := false
var fruit_t := 0.0          # 剩余秒数（觉醒中不减）
var cd_t := 0.0             # 冷却剩余（从结束算）
var weak_t := 0.0           # 虚弱剩余
var full_dragon := false    # 终结形态进行中（化龙 = 神龙降世；网络位 128）。名字沿用化龙那版，别的传承同样用它
var enabled := true         # --no-fruit 时 false；非英雄档无效
var eat_n := 0              # 自检用：吃过几回
var last_end := ""          # 自检用：上一回怎么结束的（time / finisher / dead / downed / hero / left_air / reset / respawn）
var run_exp := {}           # 本局攒下的熟练经验 {id: 经验}（raid_manager 结算时 take_exp 取走）
## 吃的那一刻从存档快照的熟练（局内存档不动，结算才写）
var lv := 0
var aw_n := 0               # 已觉醒技能数 0..4（E Z Q R 顺序）
var _unlock: Array = [1, 5, 10, 15]
var _dmg := 1.0
var _dmg_pvp := 1.0
var _dur_full := 15.0
var _cd_full := 35.0
var _grace := 0.0
## 2026-12-07 测试开关 --inherit-forever：传承不倒计时；结束（终结 / 倒地等）后不留虚弱和冷却，马上能再吃。正式游玩没有这个参数，不受影响
# JC-069：无限时只供离线显式自检，线上不能因网页启动方式跳过传承冷却。
var _forever := Defs.cmd_args().has("--inherit-forever")
var _eq_id := ""            # 本命传承（每 0.25 秒问一次存档：按钮每帧都要问）
var _eq_t := 0.0
var awake_joined := false   # 自检用：最近这一回是不是在英雄觉醒中吃的（§五：直接进传承的觉醒状态）
var copies_used := 0        # 自检用：这个节点扣过几份（§十四 起化龙不花份数，恒 0）
var empty_presses := 0      # 自检用：没有本命还按了几回


func _init() -> void:
	name = "Fruit"
	enabled = not OS.get_cmdline_user_args().has("--no-fruit")


func _air_ok() -> bool:
	return player != null and is_instance_valid(player) and player.air != null


# ---------- 装配 / 熟练快照 ----------

## 存档里的本命传承（能用的；"" = 没有 / --no-fruit）。名字沿用「装配」那版
func equipped_id(fresh := false) -> String:
	if not enabled:
		return ""
	if fresh or _eq_t <= 0.0:
		_eq_t = 0.25
		_eq_id = Store.bound_id()
	return _eq_id


## 果键露不露：英雄档、有能用的本命传承
func has_equip() -> bool:
	return enabled and player != null and str(player.hero_id) != "" and equipped_id() != ""


## 2026-12-02 按等级开放（unlocks.gd）：「果」键怎么露 —— 0 不露 / 1 能用 / 2 露着但锁着（本命品阶高过境界：点了说几层开放）。
## 开放上古传承（炼气三层）之前：新号的本命化龙可以试用一次（钩子），用掉就不露
func btn_mode() -> int:
	if not has_equip():
		return 0
	var id := equipped_id()
	if Unl.has("inherit"):
		return 1 if Unl.tier_open(Defs.tier_of(id)) else 2
	return 1 if Unl.trial_ready(id) else 0


## 现在吃不了的原因（"" = 等级上没拦着）
func lv_block() -> String:
	var id := equipped_id()
	if id == "":
		return ""
	if Unl.has("inherit"):
		var t := Defs.tier_of(id)
		return "" if Unl.tier_open(t) else "%s传承 · %s" % [Defs.tier_name(t), Unl.tier_lock_text(t)]
	return "" if Unl.trial_ready(id) else "上古传承 · %s" % Unl.lock_text("inherit")


## 试用中（这一回是新号的化龙试用）
var trial_on := false


# ---------- 份数（§十四：只是存货，化龙不花；留着给老调用方）----------

## 本命那枚手里存着几份（界面不再显示）
func copies() -> int:
	var id := _sel_id()
	return Store.cnt(id) if id != "" else 0


func is_perm() -> bool:
	var id := _sel_id()
	return id != "" and Store.perm(id)


## §十四：化龙不花份数，永远不会「用尽」
func out_of_copies() -> bool:
	return false


## 老接口（§十三 扣一份时的数字跳动）：恒 0
func bump_k() -> float:
	return 0.0


## 当前（传承中用的那枚；不在传承中 = 装配的那枚）
func _sel_id() -> String:
	return cur_id if cur_id != "" else equipped_id()


func _sel_def() -> Dictionary:
	if cur_id != "" and not def.is_empty():
		return def
	var id := equipped_id()
	return Defs.get_def(id) if id != "" else {}


## 从存档读熟练（吃的时候、自检改了存档以后调）
func refresh(id := "") -> void:
	var i := id if id != "" else _sel_id()
	var d := Defs.get_def(i)
	lv = Store.lv(i)
	aw_n = Store.aw(i)
	_unlock = []
	for k in 4:
		_unlock.append(Store.unlock_lv(i, k))
	_dmg = Store.dmg_mult(i, false)
	_dmg_pvp = Store.dmg_mult(i, true)
	_dur_full = float(d.get("dur", 15.0)) + Store.dur_bonus(i)
	_cd_full = float(d.get("cd", 35.0)) * Store.cd_mult(i)


## 2026-12-08 新手教学场里技能全开（tutor_level.gd 进场置 true、离场还原），不看熟练
var tutor_open := false


func slot_unlocked(i: int) -> bool:
	return i >= 0 and i < 4 and (tutor_open or lv >= int(_unlock[i]))


func slot_awakened(i: int) -> bool:
	return i >= 0 and i < 4 and aw_n > i


func any_awakened() -> bool:
	return aw_n > 0


func unlock_lv(i: int) -> int:
	return int(_unlock[clampi(i, 0, 3)])


## 熟练伤害倍率（kit_inherit._hit_one / air_melee._layer_dk 乘）
func dmg_k(pvp := false) -> float:
	return _dmg_pvp if pvp else _dmg


func dur_full() -> float:
	return _dur_full


func cd_full() -> float:
	return _cd_full


# ---------- 给界面 / 联机 ----------

## 显示名（化龙）
func display_name() -> String:
	var id := _sel_id()
	return Defs.name_of(id) if id != "" else ""


## 触屏果键上的字（def.glyph；没写就取名字第一个字）
func glyph() -> String:
	var d := _sel_def()
	var g := str(d.get("glyph", ""))
	if g == "":
		var n := display_name()
		g = n.left(1) if n != "" else "果"
	return g


## 配色：key = base / aw（招式、外形）、ui / ui_aw（桌面技能框）、btn / btn_aw（触屏果键）
func pal(key: String, fb := Color(0.45, 0.82, 1.0)) -> Color:
	var p: Variant = _sel_def().get("palette")
	if p is Dictionary and (p as Dictionary).get(key) is Color:
		return (p as Dictionary)[key]
	return fb


## 招名飘字 / 键字的颜色（aw = 这一招是觉醒版）
func pal_col(aw: bool) -> Color:
	return pal("aw" if aw else "base", Color(1.0, 0.72, 0.25) if aw else Color(0.45, 0.82, 1.0))


## 觉醒开场招：传承中、有技能觉醒了 → def.awake_move（化龙 = 龙吟 dr_awk）；否则照旧英雄自己的
func awake_move(hero_am: String) -> String:
	if not active or aw_n <= 0:
		return hero_am
	var am := str(def.get("awake_move", ""))
	var mv: Variant = def.get("moves")
	return am if am != "" and mv is Dictionary and (mv as Dictionary).has(am) else hero_am


## 联机状态位（air_melee.pvp_flags 拼进去）：64 = 传承中，128 = 终结形态，第 8 位（256）起 6 位 = 名录下标 + 1（远端按它挂外形；
## 0 = 老版本没发，当化龙；+1 是为了名录第 0 枚也发得出去），第 14 位 = 外形转觉醒配色（觉醒中、有技能觉醒了；remote_player._look_aw）。
## 不改 RPC：都在原来那个 int 里
func net_bits() -> int:
	if not active:
		return 0
	var f := 64
	if full_dragon:
		f |= 128
	var idx := Defs.index_of(cur_id)
	if idx >= 0 and idx < 63:
		f |= ((idx + 1) & 63) << 8
	if aw_n > 0 and _air_ok() and player.air.awake_t > 0.0:
		f |= 1 << 14
	# 2026-11-30 金刚佛掌：传承 kit 自己的状态位（佛掌 = 第 17 位「法相中」，remote_player 交给 def.look 的 set_form 画法相）
	if inh_kit != null and is_instance_valid(inh_kit) and inh_kit.has_method("net_bits"):
		f |= int(inh_kit.call("net_bits"))
	return f


# ---------- 熟练经验（raid_manager 调）----------

## 杀了一只（xp_k = 怪的经验系数，boss = 首领，suppressed = 被境界压制）：传承中 / 虚弱期内才给。记进 run_exp，返回这一只给了多少
func gain_exp(xp_k: float, boss := false, suppressed := false) -> int:
	if cur_id == "" or not (active or weak_t > 0.0):
		return 0
	var v := Defs.kill_exp(xp_k, boss, suppressed)
	if v > 0:
		run_exp[cur_id] = float(run_exp.get(cur_id, 0.0)) + float(v)
	return v


## 取走本局攒的熟练经验 {id: 经验}（结算 / 新开一局时调）
func take_exp() -> Dictionary:
	var d := run_exp
	run_exp = {}
	return d


# ---------- 吃 / 结束 ----------

## 现在能不能吃：英雄档、装配了能用的、活着、没倒地、冷却到了、没开大罡剑阵、状态允许（同觉醒的状态表）。
## 2026-11-30 化龙三期 §五（工作者 G）：英雄觉醒中也能吃 —— 直接进传承的觉醒状态（化龙 = 驭龙，eat 里 on_awake_join）；
## 只有英雄自己的觉醒演出（AwakenCine）还在放的那一秒多不让吃（两段演出别抢镜头 / 界面）
func can_eat(confirmed_trial := false) -> bool:
	if not enabled or active or not _air_ok():
		return false
	if player.hero_id == "" or player.kit == null or player.dead or player.is_downed() or player.ult.active:
		return false
	if cd_t > 0.0 or player.is_dashing() or player.dun_active:
		return false
	if player.air.awake_t > 0.0 and _awk_cine_on():
		return false
	if equipped_id() == "":
		return false      # §十四：要有能用的本命传承
	if not confirmed_trial and lv_block() != "":
		return false      # 2026-12-02 按等级开放
	var st: int = player.st
	if st == Player.St.DIVE:
		return false
	if st != Player.St.AIR:
		return player.is_light_mode()      # 地上 / 光遁中：吃的那一下自己切进空战（同技能键的 kit._air）
	var a = player.air
	var s: int = a.state
	return s == a.A.IDLE or s == a.A.GUARD or s == a.A.GATHER or s == a.A.RUSH or s == a.A.DASH or (s == a.A.ATTACK and bool(a._hit_done))


## 英雄自己的觉醒演出（awaken_cine.gd，挂在 player 下）还在放
func _awk_cine_on() -> bool:
	for n: Node in player.get_children():
		if n.get_script() == AwakenCineS:
			return true
	return false


## 这枚传承的 kit：装配换了就把旧的收掉重建
func _kit_for(id: String, d: Dictionary) -> Node:
	if inh_kit != null and is_instance_valid(inh_kit) and str(inh_kit.get("inh_id")) == id:
		return inh_kit
	if inh_kit != null and is_instance_valid(inh_kit):
		if inh_kit.has_method("detach"):
			inh_kit.call("detach")
		inh_kit.queue_free()
	inh_kit = null
	var path := str(d.get("kit", DEFAULT_KIT))
	var ks: Variant = load(path) if ResourceLoader.exists(path) else null
	if not (ks is GDScript):
		return null
	var k: Node = (ks as GDScript).new()
	k.name = str(d.get("node", "InhKit"))
	k.set("player", player)
	k.set("inh_id", id)
	k.set("def", d)
	player.add_child(k)
	inh_kit = k
	return k


func eat() -> bool:
	if not can_eat():
		if enabled and not active and player != null and str(player.hero_id) != "" and equipped_id() == "":
			empty_presses += 1
		elif enabled and not active and player != null and str(player.hero_id) != "" and lv_block() != "":
			_lv_pop(lv_block())
		return false
	if Profile.is_remote() and not Unl.has("inherit"):
		# 点击不能播放旧本地演出。只有当前轮专属回执和已消费的本人状态同时存在才进入表现。
		var actions := Profile.remote_actions()
		if actions != null and actions.tutorial_action({"op": "trial"}):
			actions.tutorial_finished.connect(_remote_trial_result.bind(actions.pending_request_id()), CONNECT_ONE_SHOT)
		return false
	return _begin_eat(false)


func _remote_trial_result(result: Dictionary, request_id: String) -> void:
	if not bool(result.get("ok")) or result.get("op") != "trial" or result.get("requestId") != request_id:
		return
	if not is_inside_tree() or not Profile.remote_ready() or Unl.has("inherit") \
			or equipped_id(true) != Unl.TRIAL_ID or not bool(Profile.remote_tutorial().get("trial", false)) \
			or not can_eat(true):
		return
	_begin_eat(true)


func _begin_eat(confirmed_trial: bool) -> bool:
	var id := equipped_id(true)
	var d := Defs.get_def(id)
	if id == "" or d.is_empty():
		return false
	if player.st != Player.St.AIR and not player.enter_air_combat():
		return false
	var k := _kit_for(id, d)
	if k == null:
		return false
	cur_id = id
	def = d
	refresh(id)
	hero_kit = player.kit
	# 英雄 kit 的输入缓冲清掉（不然换回来那一下补放一招）；苍鸿飞光那一串收掉
	if hero_kit != null and is_instance_valid(hero_kit):
		hero_kit.set("_buf_i", -1)
		if hero_kit.has_method("_e_close"):
			hero_kit.call("_e_close")
		if hero_kit.has_method("suspend"):
			hero_kit.call("suspend")      # 排着的自动招（苍鸿听风后的归剑……）收掉
	k.set("hero_kit", hero_kit)
	k.set("def", d)
	for i in 4:
		(k.get("cds") as Array)[i] = 0.0
		(k.get("cds_aw") as Array)[i] = 0.0
	k.set("_buf_i", -1)
	k.set("_fin_pending", false)
	player.kit = k
	player.air._layer_moves = d.get("moves", {})
	trial_on = confirmed_trial or not Unl.has("inherit")
	if trial_on:
		if not Profile.is_remote():
			Unl.use_trial()      # 2026-12-02 新号的化龙试用：这一回用掉（之后「果」键藏起来，炼气三层开放上古传承再回来）
	else:
		Unl.mark_used("inherit")
	# §十四：本命传承化龙不花任何东西（能力已经绑定），只看冷却
	active = true
	full_dragon = false
	fruit_t = _dur_full + (3.0 if player != null and bool(player.get_meta("gear_sym4", false)) else 0.0)      # 2026-12-10 装备：共生 4 件变身 +3 秒
	set_meta("sym_add", 0.0)      # 共生 4 件：这一回击败敌人续了几秒（raid_manager._sym_kill）
	_grace = 0.0
	weak_t = 0.0
	eat_n += 1
	# §五（工作者 G）：英雄觉醒中吃 = 直接进传承的觉醒状态（化龙 = 驭龙）：on_fruit_begin 之前把 awake_join 告诉 kit（变身演出按它换），
	# 之后 on_awake_join（kit_inherit：觉醒槽清冷却，不再转给英雄 kit —— 英雄那边早就觉醒过了）。觉醒剩多久照旧，演出那段 kit 自己补回
	var join: bool = player.air.awake_t > 0.0
	awake_joined = join
	if "awake_join" in k:
		k.set("awake_join", join)
	Sfx.play("inh_eat", 0.0)
	if k.has_method("on_fruit_begin"):
		k.call("on_fruit_begin")
	if join and k.has_method("on_awake_join"):
		k.call("on_awake_join")
	# 三期 §一（工作者 P）：传承登场演出（通用：正面特写 + 右侧题字「传承 · 传承名」）；传承自己的登场特效走 def.cine_fx（化龙 = 巨龙登场）
	InheritCine.play(player, id, {"kit": k})
	player.melee.combat_event.emit("fruit_begin", {"pos": player.center(), "id": id, "lv": lv, "aw": aw_n, "join": join})
	return true


## 结束。reason：time / finisher / dead / downed / hero / left_air / reset / respawn（reset = 关卡复位：不留虚弱和冷却）
func end(reason := "") -> void:
	if not active:
		return
	active = false
	last_end = reason
	var id0 := cur_id
	var a = player.air if _air_ok() else null
	if a != null:
		if a.state == a.A.ATTACK and (a._layer_moves as Dictionary).has(str(a.move_id)):
			a._to_idle()
		a._layer_moves = {}
	full_dragon = false
	if inh_kit != null and is_instance_valid(inh_kit):
		Sfx.play("inh_end", -4.0)
		if inh_kit.has_method("on_fruit_end"):
			inh_kit.call("on_fruit_end")
		inh_kit.set("_buf_i", -1)
		inh_kit.set("_fin_pending", false)
	if hero_kit != null and is_instance_valid(hero_kit):
		player.kit = hero_kit
	hero_kit = null
	fruit_t = 0.0
	if reason == "reset" or _forever:
		# 关卡复位（擂台开局 / 打坐 / 换场 / 复活）：不留虚弱和冷却（§十四 化龙不花东西，复位等于这一回没发生）
		weak_t = 0.0
		cd_t = 0.0
		cur_id = ""
	else:
		weak_t = float(def.get("weak", 1.5))
		cd_t = _cd_full / (1.0 + (float(player.get_meta("gear_morph", 0.0)) if player != null else 0.0))      # 2026-12-10 装备：变身充能
	if player != null and is_instance_valid(player):
		player.melee.combat_event.emit("fruit_end", {"reason": reason, "pos": player.center(), "id": id0})
		if trial_on:
			trial_on = false
			_lv_pop("试用结束 · %s开放上古传承" % Unl.lv_name(Unl.lv_of("inherit")), 2.4)


## 头顶一行字（按到锁着的「果」/ 试用结束）。0.8 秒内只冒一次
var _pop_t := -10.0
func _lv_pop(text: String, life := 1.2) -> void:
	var now := Time.get_ticks_msec() * 0.001
	if now - _pop_t < 0.8 or player == null or Vfx.root == null or not is_instance_valid(Vfx.root):
		return
	_pop_t = now
	Sfx.play("ui_deny", -10.0)
	var l := Label3D.new()
	l.text = text
	l.font = Vfx.font
	l.font_size = 46
	l.pixel_size = 0.0075
	l.outline_size = 12
	l.modulate = Color(1.0, 0.9, 0.62)
	l.outline_modulate = Color(0.05, 0.05, 0.07, 0.9)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	Vfx.root.add_child(l)
	l.global_position = player.center() + Vector3(0, 1.7, 0)
	var t := l.create_tween()
	t.tween_property(l, "global_position", l.global_position + Vector3(0, 0.9, 0), life)
	t.parallel().tween_property(l, "modulate:a", 0.0, life * 0.5).set_delay(life * 0.5)
	t.tween_callback(l.queue_free)


## 关卡复位 / 换场：传承中就收掉，冷却 / 虚弱清零（run_exp 不清：结算还要用）
func reset() -> void:
	if active:
		end("reset")
	cd_t = 0.0
	weak_t = 0.0
	full_dragon = false
	cur_id = ""


## player._process 每帧调（技能 kit tick 之后）
func tick(dt: float) -> void:
	_eq_t -= dt
	cd_t = maxf(cd_t - dt, 0.0) if not active else cd_t
	weak_t = maxf(weak_t - dt, 0.0)
	if not active:
		if weak_t <= 0.0 and cur_id != "":
			cur_id = ""      # 虚弱也过了：熟练经验不再记给它
		return
	if not _air_ok():
		return
	# 英雄 kit 不是当前 kit 了，player._process 不会 tick 它：这里替它 tick（冷却照转、苍鸿剑痕 / 霜华寒意这些世界里的账照记）
	if hero_kit != null and is_instance_valid(hero_kit) and hero_kit != player.kit:
		hero_kit.call("tick", dt)
	if player.dead:
		end("dead")
		return
	if player.is_downed():
		end("downed")
		return
	if player.st == Player.St.FLY or player.st == Player.St.DIVE:
		end("left_air")      # 转光遁赶路 / 俯冲：离开空战
		return
	var a = player.air
	var awake: bool = a.awake_t > 0.0
	# 终结技放完（kit 调了 finish_all：end_awaken 并设 _fin_pending）：等觉醒真的收掉（air.tick 已经走过「觉醒 → 平时」那一下、
	# on_awake_end 已经发给传承 kit）再结束，避开 end_awaken 把 awake_t 设成 0.001 的两帧竞态
	if inh_kit != null and is_instance_valid(inh_kit) and bool(inh_kit.get("_fin_pending")) and not awake and not bool(a.get("_awake_was")):
		end("finisher")
		return
	if not awake and not _forever:
		fruit_t = maxf(fruit_t - dt, 0.0)
		if fruit_t <= 0.0:
			_grace += dt
			# 正在放传承的招、判定还没打出去：等这一下打出去再收（别把起手到一半的招掐掉）——最多多等 1 秒
			if a.state == a.A.ATTACK and (a._layer_moves as Dictionary).has(str(a.move_id)) and not bool(a._hit_done) and _grace < 1.0:
				return
			end("time")


## 剩余比例（按钮外圈用）
func ratio() -> float:
	return clampf(fruit_t / maxf(_dur_full, 0.01), 0.0, 1.0) if active else 0.0


func cd_ratio() -> float:
	return clampf(cd_t / maxf(_cd_full, 0.01), 0.0, 1.0)


func is_weak() -> bool:
	return weak_t > 0.0
